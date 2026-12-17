/// Service d'orchestration de l'index hybride (SQLite FTS5 + vecteurs en
/// arrière-plan) attaché à un workspace `super_spec_forge`
/// ([WorkspaceSearchIndexService]).
///
/// Responsabilités :
/// - ouvrir/fermer `<workspaceRoot>/.local/search_index.sqlite` (ou `:memory:` en test) ;
/// - synchroniser incrémentalement par empreinte les projets, briefs, domaines,
///   ADR, glossaire d'entreprise et catalogue Run ;
/// - planifier la vectorisation par lots débouncés en arrière-plan sans jamais
///   bloquer l'UI ni re-vectoriser les fragments inchangés ;
/// - exposer [search], [findSimilarToDoc], [findSimilarToEntity], [findSimilarToText],
///   [rebuildIndex] et un [ValueListenable] [status] observable par l'UI.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/architecture_decision_record.dart';
import '../../models/company_glossary.dart';
import '../../models/domain_catalog.dart';
import '../../models/hybrid_search_models.dart';
import '../../models/run/run_recurring_task.dart';
import '../../models/spec_forge_project.dart';
import 'embedding_provider.dart';
import 'sqlite_hybrid_search_store.dart';
import 'workspace_document_extractor.dart';

/// Fournisseur de snapshot complet du workspace pour la synchronisation initiale
/// ou une réindexation globale.
class WorkspaceIndexDataSource {
  /// Crée une source de données injectable.
  const WorkspaceIndexDataSource({
    required this.listProjectIds,
    required this.loadProject,
    required this.readDomainCatalog,
    required this.readAdrCatalog,
    required this.readCompanyGlossary,
    required this.readRunCatalog,
  });

  /// Retourne tous les identifiants de projets présents dans le workspace.
  final Future<List<String>> Function() listProjectIds;

  /// Charge un projet complet par son identifiant.
  final Future<SpecForgeProject?> Function(String projectId) loadProject;

  /// Lit le catalogue Design courant.
  final DomainCatalog Function() readDomainCatalog;

  /// Lit le registre ADR courant.
  final AdrCatalog Function() readAdrCatalog;

  /// Lit le glossaire d'entreprise courant.
  final CompanyGlossary Function() readCompanyGlossary;

  /// Lit le catalogue Run courant.
  final RunCatalog Function() readRunCatalog;
}

/// Orchestrateur asynchrone de l'index hybride d'un workspace.
class WorkspaceSearchIndexService {
  /// Crée le service rattaché à un [SqliteHybridSearchStore] et un [embeddingProvider].
  WorkspaceSearchIndexService({
    required this.store,
    required this.embeddingProvider,
    this.dataSource,
    this.vectorBatchSize = 24,
    this.debounceDuration = const Duration(milliseconds: 550),
  });

  /// Construit le chemin standard `<workspaceRoot>/.local/search_index.sqlite`.
  static String databasePathForWorkspace(String workspaceRoot) {
    final sep = Platform.pathSeparator;
    final clean = workspaceRoot.endsWith(sep)
        ? workspaceRoot.substring(0, workspaceRoot.length - 1)
        : workspaceRoot;
    return '$clean$sep.local${sep}search_index.sqlite';
  }

  /// Store SQLite sous-jacent.
  final SqliteHybridSearchStore store;

  /// Fournisseur (ou routeur) d'embeddings vectoriels.
  final WorkspaceEmbeddingProvider embeddingProvider;

  /// Source de données workspace pour la synchronisation complète / réindexation.
  final WorkspaceIndexDataSource? dataSource;

  /// Nombre maximal de fragments envoyés dans un même lot d'embeddings.
  final int vectorBatchSize;

  /// Délai de regroupement avant exécution des mutations incrémentales.
  final Duration debounceDuration;

  final ValueNotifier<WorkspaceIndexStatus> _status =
      ValueNotifier<WorkspaceIndexStatus>(WorkspaceIndexStatus.initial);

  /// Statut observable de l'indexation FTS5 et vectorielle.
  ValueListenable<WorkspaceIndexStatus> get status => _status;

  /// Dernier statut instantané.
  WorkspaceIndexStatus get currentStatus => _status.value;

  /// Vrai si le store SQLite est ouvert et opérationnel.
  bool get isReady => !_disposed && store.isOpen;

  bool _disposed = false;
  int _generation = 0;
  Timer? _debounceTimer;
  Future<void>? _activeVectorLoop;
  bool _vectorPassRequested = false;

  final Map<String, List<HybridDocumentChunk>> _pendingSourceChunks =
      <String, List<HybridDocumentChunk>>{};

  /// Ouvre la base SQLite (sans bloquer sur les vecteurs) et publie les compteurs initiaux.
  void initialize() {
    if (_disposed) return;
    if (!store.isOpen) {
      store.open();
    }
    _refreshStatus(phase: WorkspaceIndexPhase.idle, clearError: true);
  }

  /// Synchronise l'intégralité du workspace de manière incrémentale (FTS5 immédiat,
  /// puis vectorisation en arrière-plan des fragments nouveaux ou modifiés).
  Future<void> syncFullWorkspace({
    bool forceReembed = false,
    bool awaitVectors = false,
  }) async {
    if (_disposed) return;
    initialize();
    final ds = dataSource;
    if (ds == null) return;

    final gen = ++_generation;
    _setStatus(
      _status.value.copyWith(
        phase: WorkspaceIndexPhase.indexingFts,
        clearError: true,
      ),
    );

    try {
      if (forceReembed) {
        store.clearAllVectors();
      }
      final activeSources = <String>{
        WorkspaceDocumentExtractor.domainsSourceKey,
        WorkspaceDocumentExtractor.adrsSourceKey,
        WorkspaceDocumentExtractor.glossarySourceKey,
        WorkspaceDocumentExtractor.runSourceKey,
      };

      final domainCatalog = ds.readDomainCatalog();
      store.syncSource(
        WorkspaceDocumentExtractor.domainsSourceKey,
        WorkspaceDocumentExtractor.extractDomainCatalog(domainCatalog),
      );
      store.syncSource(
        WorkspaceDocumentExtractor.adrsSourceKey,
        WorkspaceDocumentExtractor.extractAdrCatalog(
          ds.readAdrCatalog(),
          domainCatalog: domainCatalog,
        ),
      );
      store.syncSource(
        WorkspaceDocumentExtractor.glossarySourceKey,
        WorkspaceDocumentExtractor.extractCompanyGlossary(
          ds.readCompanyGlossary(),
        ),
      );
      store.syncSource(
        WorkspaceDocumentExtractor.runSourceKey,
        WorkspaceDocumentExtractor.extractRunCatalog(ds.readRunCatalog()),
      );

      final projectIds = await ds.listProjectIds();
      for (final projectId in projectIds) {
        if (_disposed || gen != _generation) return;
        final srcKey = WorkspaceDocumentExtractor.projectSourceKey(projectId);
        activeSources.add(srcKey);
        final project = await ds.loadProject(projectId);
        if (_disposed || gen != _generation) return;
        if (project != null) {
          store.syncSource(
            srcKey,
            WorkspaceDocumentExtractor.extractProject(
              project,
              domainCatalog: domainCatalog,
            ),
          );
        }
      }

      if (_disposed || gen != _generation) return;
      store.pruneSourcesNotIn(activeSources);
      _refreshStatus(
        phase: WorkspaceIndexPhase.idle,
        lastIndexedAt: DateTime.now().toUtc(),
        clearError: true,
      );

      if (awaitVectors) {
        await runVectorPassNow();
      } else {
        _scheduleVectorPass();
      }
    } catch (e) {
      if (_disposed) return;
      _refreshStatus(
        phase: WorkspaceIndexPhase.error,
        lastError: '$e',
      );
    }
  }

  /// Synchronise immédiatement un projet (FTS5) et planifie la vectorisation de son delta.
  void indexProjectNow(
    SpecForgeProject project, {
    DomainCatalog? domainCatalog,
    bool triggerVectors = true,
  }) {
    if (_disposed) return;
    initialize();
    store.syncSource(
      WorkspaceDocumentExtractor.projectSourceKey(project.id),
      WorkspaceDocumentExtractor.extractProject(
        project,
        domainCatalog: domainCatalog,
      ),
    );
    _refreshStatus(
      phase: WorkspaceIndexPhase.idle,
      lastIndexedAt: DateTime.now().toUtc(),
      clearError: true,
    );
    if (triggerVectors) {
      _scheduleVectorPass();
    }
  }

  /// Synchronise immédiatement le catalogue Design (FTS5) et planifie les vecteurs.
  void indexDomainCatalogNow(
    DomainCatalog catalog, {
    bool triggerVectors = true,
  }) {
    if (_disposed) return;
    initialize();
    store.syncSource(
      WorkspaceDocumentExtractor.domainsSourceKey,
      WorkspaceDocumentExtractor.extractDomainCatalog(catalog),
    );
    _refreshStatus(
      phase: WorkspaceIndexPhase.idle,
      lastIndexedAt: DateTime.now().toUtc(),
      clearError: true,
    );
    if (triggerVectors) _scheduleVectorPass();
  }

  /// Synchronise immédiatement le registre ADR (FTS5) et planifie les vecteurs.
  void indexAdrCatalogNow(
    AdrCatalog catalog, {
    DomainCatalog? domainCatalog,
    bool triggerVectors = true,
  }) {
    if (_disposed) return;
    initialize();
    store.syncSource(
      WorkspaceDocumentExtractor.adrsSourceKey,
      WorkspaceDocumentExtractor.extractAdrCatalog(
        catalog,
        domainCatalog: domainCatalog,
      ),
    );
    _refreshStatus(
      phase: WorkspaceIndexPhase.idle,
      lastIndexedAt: DateTime.now().toUtc(),
      clearError: true,
    );
    if (triggerVectors) _scheduleVectorPass();
  }

  /// Synchronise immédiatement le glossaire d'entreprise (FTS5) et planifie les vecteurs.
  void indexCompanyGlossaryNow(
    CompanyGlossary glossary, {
    bool triggerVectors = true,
  }) {
    if (_disposed) return;
    initialize();
    store.syncSource(
      WorkspaceDocumentExtractor.glossarySourceKey,
      WorkspaceDocumentExtractor.extractCompanyGlossary(glossary),
    );
    _refreshStatus(
      phase: WorkspaceIndexPhase.idle,
      lastIndexedAt: DateTime.now().toUtc(),
      clearError: true,
    );
    if (triggerVectors) _scheduleVectorPass();
  }

  /// Synchronise immédiatement le catalogue Run (FTS5) et planifie les vecteurs.
  void indexRunCatalogNow(
    RunCatalog catalog, {
    bool triggerVectors = true,
  }) {
    if (_disposed) return;
    initialize();
    store.syncSource(
      WorkspaceDocumentExtractor.runSourceKey,
      WorkspaceDocumentExtractor.extractRunCatalog(catalog),
    );
    _refreshStatus(
      phase: WorkspaceIndexPhase.idle,
      lastIndexedAt: DateTime.now().toUtc(),
      clearError: true,
    );
    if (triggerVectors) _scheduleVectorPass();
  }

  /// Planifie (avec debounce) la ré-indexation d'un projet après sauvegarde.
  void scheduleProjectSync(
    SpecForgeProject project, {
    DomainCatalog? domainCatalog,
  }) {
    if (_disposed) return;
    _queueSourceSync(
      WorkspaceDocumentExtractor.projectSourceKey(project.id),
      WorkspaceDocumentExtractor.extractProject(
        project,
        domainCatalog: domainCatalog,
      ),
    );
  }

  /// Planifie (avec debounce) la ré-indexation du catalogue Design.
  void scheduleDomainCatalogSync(DomainCatalog catalog) {
    if (_disposed) return;
    _queueSourceSync(
      WorkspaceDocumentExtractor.domainsSourceKey,
      WorkspaceDocumentExtractor.extractDomainCatalog(catalog),
    );
  }

  /// Planifie (avec debounce) la ré-indexation du registre ADR.
  void scheduleAdrCatalogSync(
    AdrCatalog catalog, {
    DomainCatalog? domainCatalog,
  }) {
    if (_disposed) return;
    _queueSourceSync(
      WorkspaceDocumentExtractor.adrsSourceKey,
      WorkspaceDocumentExtractor.extractAdrCatalog(
        catalog,
        domainCatalog: domainCatalog,
      ),
    );
  }

  /// Planifie (avec debounce) la ré-indexation du glossaire d'entreprise.
  void scheduleCompanyGlossarySync(CompanyGlossary glossary) {
    if (_disposed) return;
    _queueSourceSync(
      WorkspaceDocumentExtractor.glossarySourceKey,
      WorkspaceDocumentExtractor.extractCompanyGlossary(glossary),
    );
  }

  /// Planifie (avec debounce) la ré-indexation du catalogue Run.
  void scheduleRunCatalogSync(RunCatalog catalog) {
    if (_disposed) return;
    _queueSourceSync(
      WorkspaceDocumentExtractor.runSourceKey,
      WorkspaceDocumentExtractor.extractRunCatalog(catalog),
    );
  }

  /// Notifie le service que les réglages IA/embeddings ont changé (re-déclenche
  /// la vectorisation si un nouveau modèle est actif).
  void onEmbeddingSettingsChanged() {
    if (_disposed || !store.isOpen) return;
    _refreshStatus(phase: WorkspaceIndexPhase.idle, clearError: true);
    _scheduleVectorPass();
  }

  /// Reconstruit l'index complet (et force la re-vectorisation si [forceReembed]).
  Future<void> rebuildIndex({
    bool forceReembed = false,
    bool awaitVectors = false,
  }) async {
    if (_disposed) return;
    initialize();
    if (forceReembed) {
      store.clearAll();
    }
    await syncFullWorkspace(
      forceReembed: forceReembed,
      awaitVectors: awaitVectors,
    );
  }

  /// Exécute immédiatement la passe de vectorisation des fragments en attente.
  Future<void> runVectorPassNow() async {
    if (_disposed || !store.isOpen) return;
    final modelKey = embeddingProvider.modelKey.trim();
    if (modelKey.isEmpty || !embeddingProvider.isConfigured) {
      _refreshStatus(phase: WorkspaceIndexPhase.idle, clearError: true);
      return;
    }
    final available = await embeddingProvider.isAvailable();
    if (_disposed || !store.isOpen) return;
    if (!available) {
      _refreshStatus(phase: WorkspaceIndexPhase.idle, clearError: true);
      return;
    }

    final gen = _generation;
    store.purgeVectorsForOtherModels(modelKey);

    try {
      while (!_disposed && store.isOpen && gen == _generation) {
        final batch = store.listPendingVectorDocuments(
          modelKey: modelKey,
          limit: vectorBatchSize.clamp(1, 64),
        );
        if (batch.isEmpty) break;
        _refreshStatus(
          phase: WorkspaceIndexPhase.indexingVectors,
          clearError: true,
        );

        final texts = <String>[for (final item in batch) item.text];
        final vectors = await embeddingProvider.embedTexts(
          texts,
          taskType: EmbeddingTaskType.document,
        );
        if (_disposed || !store.isOpen || gen != _generation) return;
        if (vectors.length != batch.length) {
          throw StateError(
            'Le fournisseur d’embeddings a retourné ${vectors.length} vecteurs pour ${batch.length} documents.',
          );
        }
        final map = <String, Float32List>{
          for (var i = 0; i < batch.length; i++) batch[i].docId: vectors[i],
        };
        store.upsertVectors(modelKey: modelKey, vectorsByDocId: map);
      }

      if (_disposed || !store.isOpen) return;
      _refreshStatus(
        phase: WorkspaceIndexPhase.idle,
        lastIndexedAt: DateTime.now().toUtc(),
        clearError: true,
      );
    } catch (e) {
      if (_disposed || !store.isOpen) return;
      // Erreur non bloquante : FTS5 reste 100 % utilisable.
      _refreshStatus(
        phase: WorkspaceIndexPhase.error,
        lastError: '$e',
      );
    }
  }

  /// Exécute une recherche hybride (FTS5 + vecteurs RRF) avec repli gracieux FTS5 seul.
  Future<HybridSearchResponse> search(HybridSearchQuery query) async {
    if (_disposed) return HybridSearchResponse.empty;
    initialize();
    _flushPendingSyncsNow();

    final modelKey = embeddingProvider.modelKey.trim();
    Float32List? queryVector;
    if (query.mode != HybridSearchMode.lexical &&
        modelKey.isNotEmpty &&
        query.query.trim().isNotEmpty) {
      final st = store.stats(modelKey: modelKey);
      if (st.vectorizedDocs > 0 && await embeddingProvider.isAvailable()) {
        try {
          final vecs = await embeddingProvider.embedTexts(
            <String>[query.query.trim()],
            taskType: EmbeddingTaskType.query,
          );
          if (vecs.isNotEmpty) {
            queryVector = vecs.first;
          }
        } catch (_) {
          // Repli silencieux sur FTS5 seul si l'endpoint d'embeddings échoue à la volée.
          queryVector = null;
        }
      }
    }

    return store.search(
      query,
      queryVector: queryVector,
      modelKey: modelKey,
    );
  }

  /// Recherche les artefacts les plus similaires à un document déjà indexé [docId].
  Future<HybridSearchResponse> findSimilarToDoc({
    required String docId,
    Set<String> scopes = const <String>{},
    Set<HybridEntityKind> entityKinds = const <HybridEntityKind>{},
    Set<String> projectIds = const <String>{},
    Set<String> domainIds = const <String>{},
    Set<String> excludeDocIds = const <String>{},
    int limit = 10,
    double minScore = 35.0,
  }) async {
    if (_disposed) return HybridSearchResponse.empty;
    initialize();
    _flushPendingSyncsNow();

    final modelKey = embeddingProvider.modelKey.trim();
    final sourceDoc = store.getDocumentById(docId, modelKey: modelKey);
    if (sourceDoc == null) return HybridSearchResponse.empty;

    Float32List? vector = sourceDoc.vector;
    if (vector == null &&
        modelKey.isNotEmpty &&
        await embeddingProvider.isAvailable()) {
      try {
        final vecs = await embeddingProvider.embedTexts(
          <String>[sourceDoc.embeddingText],
          taskType: EmbeddingTaskType.query,
        );
        if (vecs.isNotEmpty) vector = vecs.first;
      } catch (_) {
        vector = null;
      }
    }

    final queryText = '${sourceDoc.title} ${sourceDoc.body}'.trim();
    final clipped = queryText.length <= 320
        ? queryText
        : queryText.substring(0, 320);

    return store.search(
      HybridSearchQuery(
        query: clipped,
        scopes: scopes,
        entityKinds: entityKinds,
        projectIds: projectIds,
        domainIds: domainIds,
        excludeDocIds: <String>{docId, ...excludeDocIds},
        mode: HybridSearchMode.hybrid,
        limit: limit,
        minScore: minScore,
      ),
      queryVector: vector,
      modelKey: modelKey,
    );
  }

  /// Recherche les artefacts les plus similaires à une entité identifiée par
  /// `(entityKind, entityId)` ou `code`.
  Future<HybridSearchResponse> findSimilarToEntity({
    HybridEntityKind? entityKind,
    String? entityId,
    String? code,
    String? projectId,
    Set<String> scopes = const <String>{},
    Set<HybridEntityKind> entityKinds = const <HybridEntityKind>{},
    Set<String> projectIds = const <String>{},
    Set<String> domainIds = const <String>{},
    int limit = 10,
    double minScore = 35.0,
  }) async {
    if (_disposed) return HybridSearchResponse.empty;
    initialize();
    _flushPendingSyncsNow();

    final docId = store.findDocId(
      entityKind: entityKind,
      entityId: entityId,
      code: code,
      projectId: projectId,
    );
    if (docId == null) return HybridSearchResponse.empty;
    return findSimilarToDoc(
      docId: docId,
      scopes: scopes,
      entityKinds: entityKinds,
      projectIds: projectIds,
      domainIds: domainIds,
      limit: limit,
      minScore: minScore,
    );
  }

  /// Recherche les artefacts les plus similaires à un texte libre [text].
  Future<HybridSearchResponse> findSimilarToText({
    required String text,
    Set<String> scopes = const <String>{},
    Set<HybridEntityKind> entityKinds = const <HybridEntityKind>{},
    Set<String> projectIds = const <String>{},
    Set<String> domainIds = const <String>{},
    Set<String> excludeDocIds = const <String>{},
    int limit = 10,
    double minScore = 30.0,
  }) => search(
    HybridSearchQuery(
      query: text,
      scopes: scopes,
      entityKinds: entityKinds,
      projectIds: projectIds,
      domainIds: domainIds,
      excludeDocIds: excludeDocIds,
      mode: HybridSearchMode.hybrid,
      limit: limit,
      minScore: minScore,
    ),
  );

  /// Teste la connexion au fournisseur d'embeddings actuellement routé.
  Future<EmbeddingConnectionStatus> testEmbeddingConnection() =>
      embeddingProvider.testConnection();

  /// Retourne un rapport complet des statistiques et métadonnées de la base SQLite.
  HybridIndexDiagnostics inspectDiagnostics() {
    if (_disposed) return HybridIndexDiagnostics.empty;
    initialize();
    _flushPendingSyncsNow();
    return store.inspectDiagnostics(
      modelKey: embeddingProvider.modelKey,
      providerLabel: embeddingProvider.displayLabel,
    );
  }

  /// Optimise l'index FTS5, force un checkpoint WAL et exécute `VACUUM`.
  HybridOptimizeResult optimizeAndVacuum() {
    if (_disposed) {
      return const HybridOptimizeResult(
        sizeBeforeBytes: 0,
        sizeAfterBytes: 0,
        freelistBefore: 0,
        freelistAfter: 0,
        durationMs: 0,
      );
    }
    initialize();
    _flushPendingSyncsNow();
    final res = store.optimizeAndVacuum();
    _refreshStatus(phase: WorkspaceIndexPhase.idle, clearError: true);
    return res;
  }

  /// Vérifie l'intégrité structurelle de SQLite (`PRAGMA quick_check`) et FTS5.
  HybridIntegrityCheckResult checkIntegrity() {
    if (_disposed) {
      return const HybridIntegrityCheckResult(
        isOk: false,
        sqliteMessage: 'Service arrêté',
        ftsOk: false,
        durationMs: 0,
      );
    }
    initialize();
    _flushPendingSyncsNow();
    return store.checkIntegrity();
  }

  /// Supprime uniquement les vecteurs stockés (conserve intact l'index FTS5).
  void purgeVectorsOnly() {
    if (_disposed) return;
    initialize();
    _generation++;
    store.clearAllVectors();
    _refreshStatus(phase: WorkspaceIndexPhase.idle, clearError: true);
  }

  /// Ferme et supprime physiquement `.local/search_index.sqlite`, recrée une
  /// base vierge et relance une synchronisation incrémentale complète.
  Future<void> resetDatabaseFile({bool awaitVectors = false}) async {
    if (_disposed) return;
    _generation++;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _pendingSourceChunks.clear();
    store.deleteDatabaseFiles();
    store.open();
    _refreshStatus(phase: WorkspaceIndexPhase.idle, clearError: true);
    await syncFullWorkspace(
      forceReembed: false,
      awaitVectors: awaitVectors,
    );
  }

  void _queueSourceSync(String sourceKey, List<HybridDocumentChunk> chunks) {
    _pendingSourceChunks[sourceKey] = chunks;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      if (_disposed) return;
      _flushPendingSyncsNow();
      _scheduleVectorPass();
    });
  }

  void _flushPendingSyncsNow() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (_pendingSourceChunks.isEmpty || !store.isOpen) return;
    final entries = Map<String, List<HybridDocumentChunk>>.from(
      _pendingSourceChunks,
    );
    _pendingSourceChunks.clear();
    for (final entry in entries.entries) {
      store.syncSource(entry.key, entry.value);
    }
    _refreshStatus(
      phase: WorkspaceIndexPhase.idle,
      lastIndexedAt: DateTime.now().toUtc(),
      clearError: true,
    );
  }

  void _scheduleVectorPass() {
    if (_disposed || !store.isOpen) return;
    if (_activeVectorLoop != null) {
      _vectorPassRequested = true;
      return;
    }
    _activeVectorLoop = _drainVectorLoop();
  }

  Future<void> _drainVectorLoop() async {
    try {
      do {
        _vectorPassRequested = false;
        await runVectorPassNow();
      } while (_vectorPassRequested && !_disposed && store.isOpen);
    } finally {
      _activeVectorLoop = null;
    }
  }

  void _refreshStatus({
    required WorkspaceIndexPhase phase,
    DateTime? lastIndexedAt,
    String? lastError,
    bool clearError = false,
  }) {
    if (_disposed || !store.isOpen) return;
    final modelKey = embeddingProvider.modelKey.trim();
    final st = store.stats(modelKey: modelKey);
    _setStatus(
      _status.value.copyWith(
        phase: phase,
        totalDocs: st.totalDocs,
        vectorizedDocs: st.vectorizedDocs,
        pendingVectorDocs: st.pendingVectorDocs,
        modelKey: modelKey,
        providerLabel: embeddingProvider.displayLabel,
        vectorsActive: modelKey.isNotEmpty && st.vectorizedDocs > 0,
        lastIndexedAt: lastIndexedAt,
        lastError: lastError,
        clearError: clearError,
      ),
    );
  }

  void _setStatus(WorkspaceIndexStatus next) {
    if (_disposed || _status.value == next) return;
    _status.value = next;
  }

  /// Libère les timers, annule les lots en cours et ferme SQLite proprement.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _pendingSourceChunks.clear();
    store.close();
    _status.dispose();
  }
}
