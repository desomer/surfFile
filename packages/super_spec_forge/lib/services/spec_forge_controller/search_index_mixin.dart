part of '../spec_forge_controller.dart';

/// Orchestration de l'index de recherche hybride (SQLite FTS5 + vecteurs en
/// arrière-plan) attaché au workspace courant de [SpecForgeController].
mixin _SpecForgeSearchIndexMixin
    on _SpecForgeControllerBase, _SpecForgeWorkspaceMixin {
  /// Réglages IA complets connus du contrôleur (incluant `embeddingSettings`).
  SpecAiProviderSettings get aiProviderSettings => _aiProviderSettings;

  /// Service d'index hybride attaché au workspace actif (initialisé à la demande).
  WorkspaceSearchIndexService get searchIndexService =>
      _ensureSearchIndexService();

  /// Statut observable de l'indexation FTS5 et vectorielle du workspace.
  ValueListenable<WorkspaceIndexStatus> get searchIndexStatus =>
      _ensureSearchIndexService().status;

  /// Met à jour les réglages IA complets (incluant les paramètres d'embeddings)
  /// et notifie le service d'index hybride si la configuration vectorielle change.
  void setAiProviderSettings(SpecAiProviderSettings settings) {
    final prevEmbedding = _aiProviderSettings.embeddingSettings;
    final prevProvider = _aiProviderSettings.provider;
    final prevOpenAiUrl = _aiProviderSettings.openAiBaseUrl;
    final prevOpenAiModel = _aiProviderSettings.openAiModel;

    _aiProviderSettings = settings;
    _aiProvider = settings.provider;
    _chatRole = settings.chatRole;
    _chatLevel = settings.chatLevel;

    final embeddingChanged =
        prevEmbedding != settings.embeddingSettings ||
        prevProvider != settings.provider ||
        prevOpenAiUrl != settings.openAiBaseUrl ||
        prevOpenAiModel != settings.openAiModel;
    if (embeddingChanged) {
      _searchIndexService?.onEmbeddingSettingsChanged();
    }
    notifyListeners();
  }

  /// Exécute une recherche hybride (FTS5 + vecteurs RRF) dans tout le workspace.
  @override
  Future<HybridSearchResponse> hybridSearchWorkspace(
    HybridSearchQuery query,
  ) async {
    final service = _ensureSearchIndexService();
    return service.search(query);
  }

  /// Recherche les artefacts les plus similaires à un artefact existant ou à un texte.
  @override
  Future<HybridSearchResponse> findSimilarWorkspaceItems({
    HybridEntityKind? entityKind,
    String? entityId,
    String? code,
    String? projectId,
    String? text,
    Set<String> scopes = const <String>{},
    Set<HybridEntityKind> targetEntityKinds = const <HybridEntityKind>{},
    Set<String> projectIds = const <String>{},
    Set<String> domainIds = const <String>{},
    int limit = 10,
    double minScore = 35.0,
  }) async {
    final service = _ensureSearchIndexService();
    if (text != null && text.trim().isNotEmpty) {
      return service.findSimilarToText(
        text: text.trim(),
        scopes: scopes,
        entityKinds: targetEntityKinds,
        projectIds: projectIds,
        domainIds: domainIds,
        limit: limit,
        minScore: minScore,
      );
    }
    return service.findSimilarToEntity(
      entityKind: entityKind,
      entityId: entityId,
      code: code,
      projectId: projectId,
      scopes: scopes,
      entityKinds: targetEntityKinds,
      projectIds: projectIds,
      domainIds: domainIds,
      limit: limit,
      minScore: minScore,
    );
  }

  /// Lance une réindexation incrémentale (ou complète si [forceReembed] vaut `true`).
  Future<void> rebuildSearchIndex({
    bool forceReembed = false,
    bool awaitVectors = false,
  }) async {
    final service = _ensureSearchIndexService();
    await service.rebuildIndex(
      forceReembed: forceReembed,
      awaitVectors: awaitVectors,
    );
  }

  /// Teste la connexion au fournisseur d'embeddings actuellement actif.
  Future<EmbeddingConnectionStatus> testEmbeddingConnection() =>
      _ensureSearchIndexService().testEmbeddingConnection();

  /// Retourne les statistiques et métadonnées complètes de la base SQLite hybride.
  HybridIndexDiagnostics inspectSearchIndexDiagnostics() =>
      _ensureSearchIndexService().inspectDiagnostics();

  /// Lance immédiatement la vectorisation des fragments en attente.
  Future<void> runSearchIndexVectorPassNow() =>
      _ensureSearchIndexService().runVectorPassNow();

  /// Optimise l'index FTS5 et compacte la base SQLite (`VACUUM`).
  HybridOptimizeResult optimizeSearchIndexDatabase() =>
      _ensureSearchIndexService().optimizeAndVacuum();

  /// Exécute `PRAGMA quick_check` et le contrôle d'intégrité FTS5.
  HybridIntegrityCheckResult checkSearchIndexIntegrity() =>
      _ensureSearchIndexService().checkIntegrity();

  /// Purge uniquement les vecteurs stockés en conservant FTS5.
  void purgeSearchIndexVectors() =>
      _ensureSearchIndexService().purgeVectorsOnly();

  /// Supprime physiquement la base SQLite dérivée, la recrée et la réindexe.
  Future<void> resetSearchIndexDatabase({bool awaitVectors = false}) =>
      _ensureSearchIndexService().resetDatabaseFile(
        awaitVectors: awaitVectors,
      );

  WorkspaceSearchIndexService _ensureSearchIndexService() {
    final existing = _searchIndexService;
    if (existing != null) return existing;

    final store = useInMemorySearchIndex
        ? SqliteHybridSearchStore.inMemory()
        : SqliteHybridSearchStore(
            WorkspaceSearchIndexService.databasePathForWorkspace(
              _store.rootDirectory.path,
            ),
          );
    final provider =
        _customEmbeddingProvider ??
        RoutingEmbeddingProvider(
          settingsReader: () => _aiProviderSettings,
        );
    final service = WorkspaceSearchIndexService(
      store: store,
      embeddingProvider: provider,
      dataSource: WorkspaceIndexDataSource(
        listProjectIds: () async {
          final summaries = _recentProjects.isNotEmpty
              ? _recentProjects
              : await _store.listProjects();
          return <String>[for (final s in summaries) s.id];
        },
        loadProject: (id) async {
          if (_project?.id == id) return _project;
          return loadWorkspaceProjectById(id);
        },
        readDomainCatalog: () => _domainCatalog,
        readAdrCatalog: () => _adrCatalog,
        readCompanyGlossary: () => _companyGlossary,
        readRunCatalog: () => _runCatalog,
      ),
    );
    try {
      service.initialize();
    } catch (_) {
      // Dégradation gracieuse si SQLite ne peut pas s'ouvrir sur cet environnement.
    }
    _searchIndexService = service;
    return service;
  }

  @override
  void _rebindSearchIndexForWorkspace() {
    _searchIndexService?.dispose();
    _searchIndexService = null;
  }

  @override
  void _triggerInitialSearchIndexSync() {
    if (!enableAutoSearchIndex) return;
    final service = _ensureSearchIndexService();
    if (!service.isReady) return;
    unawaited(service.syncFullWorkspace());
  }

  @override
  void _scheduleSearchIndexProjectSync(SpecForgeProject project) {
    if (!enableAutoSearchIndex) return;
    final service = _searchIndexService;
    if (service == null || !service.isReady) return;
    service.scheduleProjectSync(project, domainCatalog: _domainCatalog);
  }

  @override
  void _scheduleSearchIndexDomainCatalogSync(DomainCatalog catalog) {
    if (!enableAutoSearchIndex) return;
    final service = _searchIndexService;
    if (service == null || !service.isReady) return;
    service.scheduleDomainCatalogSync(catalog);
  }

  @override
  void _scheduleSearchIndexAdrCatalogSync(AdrCatalog catalog) {
    if (!enableAutoSearchIndex) return;
    final service = _searchIndexService;
    if (service == null || !service.isReady) return;
    service.scheduleAdrCatalogSync(catalog, domainCatalog: _domainCatalog);
  }

  @override
  void _scheduleSearchIndexGlossarySync(CompanyGlossary glossary) {
    if (!enableAutoSearchIndex) return;
    final service = _searchIndexService;
    if (service == null || !service.isReady) return;
    service.scheduleCompanyGlossarySync(glossary);
  }

  @override
  void _scheduleSearchIndexRunCatalogSync(RunCatalog catalog) {
    if (!enableAutoSearchIndex) return;
    final service = _searchIndexService;
    if (service == null || !service.isReady) return;
    service.scheduleRunCatalogSync(catalog);
  }
}
