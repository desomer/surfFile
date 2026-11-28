/// Contrôleur central d'orchestration du studio `super_backend_editor`
/// ([BackendEditorController], [BackendEditorSection]) : cycle de vie des
/// domaines, imports et ré-imports incrémentaux non destructifs, persistance
/// atomique, runtime SQLite `super_backend`, moteur QuickJS, serveur HTTP
/// local, audit de cohérence et assistant IA Gemini.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../ai/backend_editor_ai_service.dart';
import '../models/backend_coherence_issue.dart';
import '../models/backend_domain_project.dart';
import '../models/backend_overlay_config.dart';
import '../models/domain_design_spec.dart';
import '../models/json_value_utils.dart';
import '../widgets/ai/backend_ai_chat_pane.dart';
import 'backend_coherence_analyzer.dart';
import 'backend_workspace_store.dart';
import 'http/backend_domain_http_router.dart';
import 'http/backend_local_http_server.dart';
import 'importer/domain_design_diff_engine.dart';
import 'importer/domain_design_importer.dart';
import 'runtime/backend_quickjs_engine.dart';
import 'runtime/provisioned_backend_service.dart';

/// Sections principales de navigation de l'atelier `super_backend_editor`.
enum BackendEditorSection {
  /// Tableau de bord global du domaine, audit de cohérence, environnements et secrets.
  overview('Vue d’ensemble'),

  /// Exploration en lecture seule de la spécification Design et des 7 onglets hexagonaux.
  designExplorer('Design Explorer'),

  /// Atelier interactif des collections SQLite `super_backend`, politiques et seeds.
  dataStudio('Data Studio'),

  /// Éditeur et exécuteur de logique métier JavaScript QuickJS et événements du domaine.
  businessLogic('Logique QuickJS'),

  /// Console de test des endpoints REST SCRUD, CQRS, trafic HTTP et OpenAPI 3.1.
  apiPlayground('API Playground'),

  /// Pont de génération et d'export 1-clic vers `super_designer` / `super_container_layout`.
  superDesignerBridge('Pont SuperDesigner');

  const BackendEditorSection(this.label);

  /// Libellé français affiché dans la navigation du studio.
  final String label;
}

/// Contrôleur réactif orchestrant l'espace de travail, le domaine actif, les
/// services d'exécution (`ProvisionedBackendService`, `BackendQuickJsEngine`,
/// `BackendDomainHttpRouter`, `BackendLocalHttpServer`) et l'assistant IA.
class BackendEditorController extends ChangeNotifier {
  /// Crée un contrôleur `BackendEditorController`.
  BackendEditorController({
    BackendWorkspaceStore? workspaceStore,
    DomainDesignImporter? importer,
    BackendEditorAiService? aiService,
    this.useInMemorySqlite = false,
  }) : _workspaceStore = workspaceStore ?? BackendWorkspaceStore(),
       importer = importer ?? const DomainDesignImporter(),
       aiService = aiService ?? const GeminiBackendEditorAiService();

  /// Service d'import de bundles `.domain-design.json` et catalogues `SuperSpecForge`.
  final DomainDesignImporter importer;

  /// Service d'assistance IA orientée domaine Backend.
  final BackendEditorAiService aiService;

  /// Si vrai, instancie SQLite en mémoire (`:memory:`) au lieu d'un fichier sur disque
  /// (idéal pour l'isolation rapide des tests de widgets et d'intégration).
  final bool useInMemorySqlite;

  BackendWorkspaceStore _workspaceStore;
  bool _isInitializing = false;
  bool _isBusy = false;
  String? _lastError;

  List<BackendDomainProjectSummary> _domainSummaries =
      const <BackendDomainProjectSummary>[];
  BackendDomainProject? _activeProject;
  ProvisionedBackendService? _backendService;
  BackendQuickJsEngine? _quickJsEngine;
  BackendDomainHttpRouter? _httpRouter;
  BackendLocalHttpServer? _httpServer;

  List<BackendCoherenceIssue> _coherenceIssues =
      const <BackendCoherenceIssue>[];
  Map<String, int> _collectionRowCounts = const <String, int>{};
  List<BackendChatMessageEntry> _chatMessages =
      const <BackendChatMessageEntry>[];

  BackendEditorSection _activeSection = BackendEditorSection.overview;
  String? _focusedCollectionId;
  String? _focusedEndpointId;
  String? _focusedScriptPath;
  String? _pendingPlaygroundPayload;

  bool _disposed = false;
  bool _superDisposed = false;

  /// Magasin disque courant de l'espace de travail Backend.
  BackendWorkspaceStore get workspaceStore => _workspaceStore;

  /// Indique si le chargement initial de l'espace de travail est en cours.
  bool get isInitializing => _isInitializing;

  /// Indique si une opération asynchrone lourde (import, seed, serveur) est en cours.
  bool get isBusy => _isBusy;

  /// Dernier message d'erreur capturé par le contrôleur, ou `null`.
  String? get lastError => _lastError;

  /// Résumés ordonnés des domaines enregistrés dans `workspace.json`.
  List<BackendDomainProjectSummary> get domainSummaries =>
      List<BackendDomainProjectSummary>.unmodifiable(_domainSummaries);

  /// Projet de domaine actuellement ouvert dans le studio, ou `null`.
  BackendDomainProject? get activeProject => _activeProject;

  /// Service d'exécution SCRUD provisionné du domaine actif, ou `null`.
  ProvisionedBackendService? get backendService => _backendService;

  /// Moteur d'orchestration JavaScript QuickJS du domaine actif, ou `null`.
  BackendQuickJsEngine? get quickJsEngine => _quickJsEngine;

  /// Routeur HTTP métier en processus du domaine actif, ou `null`.
  BackendDomainHttpRouter? get httpRouter => _httpRouter;

  /// Serveur HTTP local `dart:io` du domaine actif, ou `null`.
  BackendLocalHttpServer? get httpServer => _httpServer;

  /// Indique si le serveur HTTP local du domaine actif est actuellement en écoute.
  bool get isHttpServerRunning => _httpServer?.isRunning ?? false;

  /// URI racine effective du serveur HTTP local s'il est démarré, ou `null`.
  Uri? get httpServerBaseUri => _httpServer?.baseUri;

  /// Diagnostics courants d'alignement entre la couche Design et l'overlay Backend.
  List<BackendCoherenceIssue> get coherenceIssues =>
      List<BackendCoherenceIssue>.unmodifiable(_coherenceIssues);

  /// Compteurs de lignes SQLite par `collectionName` pour le domaine actif.
  Map<String, int> get collectionRowCounts =>
      Map<String, int>.unmodifiable(_collectionRowCounts);

  /// Historique des messages de conversation avec l'assistant IA pour le domaine actif.
  List<BackendChatMessageEntry> get chatMessages =>
      List<BackendChatMessageEntry>.unmodifiable(_chatMessages);

  /// Section d'atelier actuellement affichée.
  BackendEditorSection get activeSection => _activeSection;

  /// Identifiant ou nom de la collection focalisée dans Data Studio, ou `null`.
  String? get focusedCollectionId => _focusedCollectionId;

  /// Identifiant de l'endpoint focalisé dans API Playground, ou `null`.
  String? get focusedEndpointId => _focusedEndpointId;

  /// Chemin relatif sous `scripts/` du script focalisé dans Logic Studio, ou `null`.
  String? get focusedScriptPath => _focusedScriptPath;

  /// Dernier payload JSON suggéré par l'IA pour pré-remplir l'API Playground, ou `null`.
  String? get pendingPlaygroundPayload => _pendingPlaygroundPayload;

  /// Efface la dernière erreur enregistrée ([lastError]).
  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    _notifySafely();
  }

  /// Charge l'index `workspace.json`, résout le domaine actif (ou le premier
  /// domaine disponible) et monte l'ensemble de son runtime.
  Future<void> initialize() async {
    if (_disposed) return;
    _isInitializing = true;
    _lastError = null;
    _notifySafely();

    try {
      await _teardownRuntime();
      final index = await _workspaceStore.loadWorkspaceIndex();
      _domainSummaries = List<BackendDomainProjectSummary>.of(index.domains);

      String? targetDomainCode = index.activeDomainCode;
      if (targetDomainCode == null ||
          !_domainSummaries.any((d) => d.domainCode == targetDomainCode)) {
        targetDomainCode = _domainSummaries.firstOrNull?.domainCode;
      }

      BackendDomainProject? loadedProject;
      if (targetDomainCode != null) {
        loadedProject = await _workspaceStore.loadProject(targetDomainCode);
        if (loadedProject == null) {
          for (final candidate in _domainSummaries) {
            if (candidate.domainCode == targetDomainCode) continue;
            loadedProject = await _workspaceStore.loadProject(
              candidate.domainCode,
            );
            if (loadedProject != null) break;
          }
        }
      }

      if (loadedProject != null) {
        if (index.activeDomainCode != loadedProject.domainCode) {
          await _workspaceStore.setActiveDomainCode(loadedProject.domainCode);
        }
        await _mountRuntimeForProject(loadedProject);
      } else {
        _clearActiveDomainState();
      }
    } on Object catch (error) {
      _lastError = error.toString();
    } finally {
      _isInitializing = false;
      _notifySafely();
    }
  }

  /// Bascule vers un nouveau dossier racine d'espace de travail [newRoot] après
  /// arrêt propre du serveur HTTP et fermeture de la base SQLite courante.
  Future<void> switchWorkspaceDirectory(Directory newRoot) async {
    if (_disposed) return;
    _isBusy = true;
    _lastError = null;
    _notifySafely();

    try {
      await _teardownRuntime();
      _clearActiveDomainState();
      _domainSummaries = const <BackendDomainProjectSummary>[];
      _workspaceStore = BackendWorkspaceStore(newRoot);
    } finally {
      _isBusy = false;
    }
    await initialize();
  }

  /// Sélectionne et monte le domaine identifié par [domainCode].
  Future<void> selectDomain(String domainCode) async {
    if (_disposed) return;
    final cleanCode = domainCode.trim();
    if (cleanCode.isEmpty) return;

    _isBusy = true;
    _lastError = null;
    _notifySafely();

    try {
      final project = await _workspaceStore.loadProject(cleanCode);
      if (project == null) {
        throw StateError(
          'Domaine « $cleanCode » introuvable dans l’espace de travail.',
        );
      }
      await _teardownRuntime();
      _focusedCollectionId = null;
      _focusedEndpointId = null;
      _focusedScriptPath = null;
      _pendingPlaygroundPayload = null;

      await _workspaceStore.setActiveDomainCode(project.domainCode);
      _domainSummaries = await _workspaceStore.listDomainSummaries();
      await _mountRuntimeForProject(project);
    } on Object catch (error) {
      _lastError = error.toString();
    } finally {
      _isBusy = false;
      _notifySafely();
    }
  }

  /// Retourne l'aperçu différentiel synchrone si [incomingSpec] correspond au
  /// [activeProject] déjà chargé en mémoire, ou `null` pour un nouveau domaine.
  DomainReimportPreview? buildReimportPreview(
    DomainDesignSpec incomingSpec, {
    required String sourceLabel,
    String notes = '',
  }) {
    final current = _activeProject;
    if (current == null ||
        current.domainCode != incomingSpec.domain.domainCode) {
      return null;
    }
    return DomainDesignDiffEngine.previewReimport(
      currentProject: current,
      nextSpec: incomingSpec,
      sourceLabel: sourceLabel,
      notes: notes,
    );
  }

  /// Prépare un [DomainReimportPreview] si le domaine de [incomingSpec] existe
  /// déjà dans l'espace de travail (actif ou sur disque), ou retourne `null`
  /// lorsqu'il s'agit d'un tout premier import de ce domaine.
  Future<DomainReimportPreview?> prepareImportOrPreview(
    DomainDesignSpec incomingSpec, {
    required String sourceLabel,
    String notes = '',
  }) async {
    final code = incomingSpec.domain.domainCode;
    if (_activeProject != null && _activeProject!.domainCode == code) {
      return DomainDesignDiffEngine.previewReimport(
        currentProject: _activeProject!,
        nextSpec: incomingSpec,
        sourceLabel: sourceLabel,
        notes: notes,
      );
    }

    final knownInIndex = _domainSummaries.any((d) => d.domainCode == code);
    final existingOnDisk = knownInIndex
        ? await _workspaceStore.loadProject(code)
        : await _tryLoadExistingProjectIfPresent(code);
    if (existingOnDisk == null) {
      return null;
    }
    return DomainDesignDiffEngine.previewReimport(
      currentProject: existingOnDisk,
      nextSpec: incomingSpec,
      sourceLabel: sourceLabel,
      notes: notes,
    );
  }

  /// Valide et applique un premier import ou un ré-import incrémental non
  /// destructif de [spec], persiste le projet et active ou recharge à chaud le domaine.
  Future<void> commitImport(
    DomainDesignSpec spec, {
    required String sourceLabel,
    String notes = '',
  }) async {
    if (_disposed) return;
    _isBusy = true;
    _lastError = null;
    _notifySafely();

    try {
      final code = spec.domain.domainCode;
      final existingProject =
          (_activeProject != null && _activeProject!.domainCode == code)
          ? _activeProject
          : await _tryLoadExistingProjectIfPresent(code);

      final BackendDomainProject nextProject;
      if (existingProject != null) {
        nextProject = DomainDesignDiffEngine.applyReimport(
          currentProject: existingProject,
          nextSpec: spec,
          sourceLabel: sourceLabel,
          notes: notes,
        );
      } else {
        nextProject = DomainDesignDiffEngine.applyInitialImport(
          spec: spec,
          sourceLabel: sourceLabel,
          notes: notes,
        );
      }

      await _workspaceStore.saveProject(nextProject);
      await _workspaceStore.setActiveDomainCode(nextProject.domainCode);
      _domainSummaries = await _workspaceStore.listDomainSummaries();

      final isHotReloadOfActive =
          _activeProject?.domainCode == nextProject.domainCode &&
          _backendService != null;
      if (isHotReloadOfActive) {
        _activeProject = nextProject;
        _backendService!.updateConfiguration(
          designSpec: nextProject.designSpec,
          overlay: nextProject.overlay,
        );
        _quickJsEngine?.updateProject(
          nextProject,
          localSecretValues: nextProject.localSecretValues,
        );
        await _refreshCountsAndCoherenceInternal();
        if (nextProject.overlay.server.autoStart &&
            _httpServer != null &&
            !_httpServer!.isRunning) {
          try {
            await _httpServer!.startFromOverlayConfig();
          } on Object catch (srvError) {
            _lastError = srvError.toString();
          }
        }
      } else {
        await _teardownRuntime();
        _focusedCollectionId = null;
        _focusedEndpointId = null;
        _focusedScriptPath = null;
        _pendingPlaygroundPayload = null;
        await _mountRuntimeForProject(nextProject);
      }
    } on Object catch (error) {
      _lastError = error.toString();
      rethrow;
    } finally {
      _isBusy = false;
      _notifySafely();
    }
  }

  /// Supprime le domaine [domainCode] de l'espace de travail après fermeture
  /// propre de son runtime s'il était actif, puis bascule sur le domaine suivant.
  Future<void> deleteDomain(String domainCode) async {
    if (_disposed) return;
    final cleanCode = domainCode.trim();
    if (cleanCode.isEmpty) return;

    _isBusy = true;
    _lastError = null;
    _notifySafely();

    try {
      final wasActive = _activeProject?.domainCode == cleanCode;
      if (wasActive) {
        await _teardownRuntime();
        _clearActiveDomainState();
      }

      await _workspaceStore.deleteProject(cleanCode);
      final index = await _workspaceStore.loadWorkspaceIndex();
      _domainSummaries = List<BackendDomainProjectSummary>.of(index.domains);

      if (wasActive && _domainSummaries.isNotEmpty) {
        final fallbackCode =
            index.activeDomainCode ?? _domainSummaries.first.domainCode;
        final fallbackProject = await _workspaceStore.loadProject(fallbackCode);
        if (fallbackProject != null) {
          await _mountRuntimeForProject(fallbackProject);
        }
      }
    } on Object catch (error) {
      _lastError = error.toString();
    } finally {
      _isBusy = false;
      _notifySafely();
    }
  }

  /// Active la section [section] et met optionnellement le focus sur une
  /// collection, un endpoint ou un script QuickJS.
  void selectSection(
    BackendEditorSection section, {
    String? collectionId,
    String? endpointId,
    String? scriptPath,
  }) {
    _activeSection = section;
    if (collectionId != null) {
      _focusedCollectionId = collectionId.trim().isEmpty
          ? null
          : collectionId.trim();
    }
    if (endpointId != null) {
      _focusedEndpointId = endpointId.trim().isEmpty ? null : endpointId.trim();
    }
    if (scriptPath != null) {
      final trimmed = scriptPath.trim();
      _focusedScriptPath = trimmed.isEmpty
          ? null
          : _normalizeScriptPathDisplay(trimmed);
    }
    _notifySafely();
  }

  /// Oriente l'utilisateur vers la section et la cible correspondant à un
  /// diagnostic [issue] de l'audit de cohérence.
  void navigateToCoherenceIssue(BackendCoherenceIssue issue) {
    switch (issue.category) {
      case BackendIssueCategory.collectionMapping:
        selectSection(
          BackendEditorSection.dataStudio,
          collectionId: issue.targetId,
        );
      case BackendIssueCategory.endpointBinding:
        selectSection(
          BackendEditorSection.apiPlayground,
          endpointId: issue.targetId,
        );
      case BackendIssueCategory.scriptMissing:
        String? resolvedScriptPath;
        final target = issue.targetId;
        final overlay = _activeProject?.overlay;
        if (target != null && overlay != null) {
          resolvedScriptPath =
              overlay.findCollectionById(target)?.invariantScriptPath ??
              overlay.findEndpointById(target)?.handlerScriptPath ??
              overlay.scripts
                  .where((s) => s.id == target)
                  .firstOrNull
                  ?.scriptPath;
        }
        selectSection(
          BackendEditorSection.businessLogic,
          scriptPath: resolvedScriptPath,
        );
      case BackendIssueCategory.contractSchema:
      case BackendIssueCategory.valueObjectRef:
        selectSection(BackendEditorSection.designExplorer);
      case BackendIssueCategory.environmentSecret:
        selectSection(BackendEditorSection.overview);
    }
  }

  /// Persiste une nouvelle [BackendOverlayConfig] et met à jour à chaud le
  /// runtime SQLite, le moteur QuickJS et les diagnostics de cohérence.
  Future<void> updateOverlay(BackendOverlayConfig nextOverlay) async {
    final current = _activeProject;
    if (_disposed || current == null) return;

    final stampedOverlay = nextOverlay.copyWith(
      updatedAt: DateTime.now().toUtc(),
    );
    stampedOverlay.validate();

    final updatedProject = current.copyWith(overlay: stampedOverlay);
    updatedProject.validate();

    await _workspaceStore.saveProject(updatedProject);
    _activeProject = updatedProject;
    _domainSummaries = await _workspaceStore.listDomainSummaries();

    _backendService?.updateConfiguration(overlay: stampedOverlay);
    _quickJsEngine?.updateProject(
      updatedProject,
      localSecretValues: updatedProject.localSecretValues,
    );

    await _refreshCountsAndCoherenceInternal();
    _notifySafely();
  }

  /// Ajoute ou met à jour une [BackendCollectionConfig] dans l'overlay du domaine actif.
  Future<void> upsertCollectionConfig(BackendCollectionConfig config) async {
    final current = _activeProject;
    if (_disposed || current == null) return;
    config.validate();

    final updatedCollections = <BackendCollectionConfig>[];
    var replaced = false;
    for (final existing in current.overlay.collections) {
      if (existing.id == config.id) {
        updatedCollections.add(config);
        replaced = true;
      } else {
        updatedCollections.add(existing);
      }
    }
    if (!replaced) {
      updatedCollections.add(config);
    }

    await updateOverlay(
      current.overlay.copyWith(collections: updatedCollections),
    );
  }

  /// Ajoute ou met à jour une [BackendEndpointConfig] dans l'overlay du domaine actif.
  Future<void> upsertEndpointConfig(BackendEndpointConfig config) async {
    final current = _activeProject;
    if (_disposed || current == null) return;
    config.validate();

    final updatedEndpoints = <BackendEndpointConfig>[];
    var replaced = false;
    for (final existing in current.overlay.endpoints) {
      if (existing.id == config.id) {
        updatedEndpoints.add(config);
        replaced = true;
      } else {
        updatedEndpoints.add(existing);
      }
    }
    if (!replaced) {
      updatedEndpoints.add(config);
    }

    await updateOverlay(current.overlay.copyWith(endpoints: updatedEndpoints));
  }

  /// Met à jour la configuration réseau [serverConfig] du serveur HTTP local
  /// (et redémarre le serveur s'il était déjà en écoute sur un autre hôte/port).
  Future<void> updateServerConfig(BackendServerConfig serverConfig) async {
    final current = _activeProject;
    if (_disposed || current == null) return;
    serverConfig.validate();

    final previousServer = current.overlay.server;
    await updateOverlay(current.overlay.copyWith(server: serverConfig));

    final liveServer = _httpServer;
    if (liveServer != null && liveServer.isRunning) {
      final hostOrPortChanged =
          previousServer.host != serverConfig.host ||
          previousServer.port != serverConfig.port;
      if (hostOrPortChanged) {
        try {
          await liveServer.start(
            host: serverConfig.host,
            port: serverConfig.port,
          );
        } on Object catch (error) {
          _lastError = error.toString();
          _notifySafely();
        }
      }
    }
  }

  /// Sélectionne l'environnement actif [envId] dans l'overlay du domaine courant.
  Future<void> selectActiveEnvironment(String? envId) async {
    final current = _activeProject;
    if (_disposed || current == null) return;
    final clean = envId?.trim();
    final nextOverlay = (clean == null || clean.isEmpty)
        ? current.overlay.copyWith(clearActiveEnvironmentId: true)
        : current.overlay.copyWith(activeEnvironmentId: clean);
    await updateOverlay(nextOverlay);
  }

  /// Enregistre (si [overrideValue] est non nul) ou supprime (si `null`) une
  /// surcharge locale de variable en clair [key] pour l'environnement [envId].
  Future<void> savePlainEnvOverride(
    String envId,
    String key,
    String? overrideValue,
  ) async {
    final current = _activeProject;
    if (_disposed || current == null) return;
    final cleanEnv = envId.trim();
    final cleanKey = key.trim();
    if (cleanEnv.isEmpty || cleanKey.isEmpty) return;

    final nextOverrides = <String, Map<String, String>>{
      for (final entry in current.overlay.environmentVariableOverrides.entries)
        entry.key: Map<String, String>.of(entry.value),
    };

    if (overrideValue == null) {
      final envMap = nextOverrides[cleanEnv];
      if (envMap != null) {
        envMap.remove(cleanKey);
        if (envMap.isEmpty) {
          nextOverrides.remove(cleanEnv);
        }
      }
    } else {
      final envMap = nextOverrides.putIfAbsent(
        cleanEnv,
        () => <String, String>{},
      );
      envMap[cleanKey] = overrideValue;
    }

    await updateOverlay(
      current.overlay.copyWith(environmentVariableOverrides: nextOverrides),
    );
  }

  /// Enregistre (si [secretValue] est non vide) ou supprime la valeur locale de
  /// test du secret [key] pour [envId] sous `.local/secrets_<domainCode>.json`.
  Future<void> saveLocalSecret(
    String envId,
    String key,
    String? secretValue,
  ) async {
    final current = _activeProject;
    if (_disposed || current == null) return;
    final cleanEnv = envId.trim();
    final cleanKey = key.trim();
    if (cleanEnv.isEmpty || cleanKey.isEmpty) return;

    final nextSecrets = <String, Map<String, String>>{
      for (final entry in current.localSecretValues.entries)
        entry.key: Map<String, String>.of(entry.value),
    };

    if (secretValue == null || secretValue.isEmpty) {
      final envMap = nextSecrets[cleanEnv];
      if (envMap != null) {
        envMap.remove(cleanKey);
        if (envMap.isEmpty) {
          nextSecrets.remove(cleanEnv);
        }
      }
    } else {
      final envMap = nextSecrets.putIfAbsent(
        cleanEnv,
        () => <String, String>{},
      );
      envMap[cleanKey] = secretValue;
    }

    await _workspaceStore.saveLocalSecrets(current.domainCode, nextSecrets);
    final updatedProject = current.copyWith(localSecretValues: nextSecrets);
    _activeProject = updatedProject;
    _quickJsEngine?.updateProject(
      updatedProject,
      localSecretValues: updatedProject.localSecretValues,
    );
    _coherenceIssues = await BackendCoherenceAnalyzer.analyzeFromStore(
      updatedProject,
      _workspaceStore,
    );
    _notifySafely();
  }

  /// Mémorise le dernier chemin d'export [path] du pont `SuperDesigner` dans l'overlay.
  Future<void> saveSuperDesignerExportPath(String path) async {
    final current = _activeProject;
    if (_disposed || current == null) return;
    final trimmed = path.trim();
    final nextOverlay = trimmed.isEmpty
        ? current.overlay.copyWith(clearSuperDesignerExportPath: true)
        : current.overlay.copyWith(superDesignerExportPath: trimmed);
    await updateOverlay(nextOverlay);
  }

  /// Recalcule les compteurs SQLite par collection et l'audit de cohérence du domaine actif.
  Future<void> refreshCountsAndCoherence() async {
    if (_disposed || _activeProject == null) return;
    await _refreshCountsAndCoherenceInternal();
    _notifySafely();
  }

  /// Génère et insère [count] entités d'amorçage conformes au contrat dans [collectionName].
  Future<void> seedCollection(
    String collectionName, {
    int count = 5,
    bool clearExisting = false,
  }) async {
    final service = _backendService;
    if (_disposed || service == null) return;

    _isBusy = true;
    _lastError = null;
    _notifySafely();

    try {
      await service.seedCollection(
        collectionName,
        count: count,
        clearExisting: clearExisting,
      );
      await _refreshCountsAndCoherenceInternal();
    } on Object catch (error) {
      _lastError = error.toString();
      rethrow;
    } finally {
      _isBusy = false;
      _notifySafely();
    }
  }

  /// Charge le code source JavaScript d'un script QuickJS par son chemin relatif [scriptPath].
  Future<String?> loadScript(String scriptPath) async {
    final current = _activeProject;
    if (_disposed || current == null) return null;
    final normalized = _sanitizeRelativeJsScriptPath(scriptPath);
    if (_quickJsEngine != null) {
      return _quickJsEngine!.readScriptSource(normalized);
    }
    return _workspaceStore.readScript(current.domainCode, normalized);
  }

  /// Sauvegarde le fichier JavaScript [jsSource] sous `scripts/<scriptPath>`,
  /// met optionnellement à jour sa liaison [binding] dans l'overlay et ré-évalue la cohérence.
  Future<void> saveScript(
    String scriptPath,
    String jsSource, {
    BackendScriptBinding? binding,
  }) async {
    final current = _activeProject;
    if (_disposed || current == null) return;

    final normalizedPath = _sanitizeRelativeJsScriptPath(scriptPath);
    await _workspaceStore.writeScript(
      current.domainCode,
      normalizedPath,
      jsSource,
    );
    _quickJsEngine?.removeInMemoryScript(normalizedPath);
    _focusedScriptPath = normalizedPath;

    if (binding != null) {
      final normalizedBinding = binding.copyWith(scriptPath: normalizedPath);
      normalizedBinding.validate();

      final updatedScripts = <BackendScriptBinding>[];
      var replaced = false;
      for (final existing in current.overlay.scripts) {
        if (existing.id == normalizedBinding.id) {
          updatedScripts.add(normalizedBinding);
          replaced = true;
        } else {
          updatedScripts.add(existing);
        }
      }
      if (!replaced) {
        updatedScripts.add(normalizedBinding);
      }
      await updateOverlay(current.overlay.copyWith(scripts: updatedScripts));
    } else {
      _coherenceIssues = await BackendCoherenceAnalyzer.analyzeFromStore(
        current,
        _workspaceStore,
      );
      _notifySafely();
    }
  }

  /// Démarre le serveur HTTP local sur `overlay.server.host` / `port` s'il est
  /// arrêté, ou l'arrête proprement s'il est déjà en écoute.
  Future<void> toggleHttpServer() async {
    final server = _httpServer;
    final current = _activeProject;
    if (_disposed || server == null || current == null) return;

    _isBusy = true;
    _lastError = null;
    _notifySafely();

    try {
      if (server.isRunning) {
        await server.stop();
      } else {
        final cfg = current.overlay.server;
        await server.start(host: cfg.host, port: cfg.port);
      }
    } on Object catch (error) {
      _lastError = error.toString();
    } finally {
      _isBusy = false;
      _notifySafely();
    }
  }

  /// Met à jour et persiste l'historique [nextMessages] de l'assistant IA dans `chats/assistant.json`.
  Future<void> updateChatMessages(
    List<BackendChatMessageEntry> nextMessages,
  ) async {
    if (_disposed) return;
    _chatMessages = List<BackendChatMessageEntry>.unmodifiable(nextMessages);
    _notifySafely();

    final current = _activeProject;
    if (current == null) return;
    await _workspaceStore.saveAssistantChat(
      current.domainCode,
      <Map<String, Object?>>[
        for (final entry in _chatMessages) entry.toJson(),
      ],
    );
  }

  /// Applique une [BackendAiSuggestion] générée par l'assistant IA (script
  /// QuickJS, entités de seed ou payload d'endpoint) et retourne un message de confirmation.
  Future<String> applyAiSuggestion(BackendAiSuggestion suggestion) async {
    final current = _activeProject;
    final service = _backendService;
    if (_disposed || current == null || service == null) {
      throw StateError('Aucun domaine actif pour appliquer la suggestion IA.');
    }
    suggestion.validate();

    if (suggestion.isQuickJsScript) {
      final resolved = _resolveScriptTargetForAiSuggestion(
        current,
        suggestion.targetId,
      );
      await saveScript(
        resolved.scriptPath,
        suggestion.codeOrJson,
        binding: resolved.newBinding,
      );
      if (resolved.updatedEndpoint != null) {
        await upsertEndpointConfig(resolved.updatedEndpoint!);
      }
      selectSection(
        BackendEditorSection.businessLogic,
        scriptPath: resolved.scriptPath,
      );
      return 'Script QuickJS enregistré sous scripts/${resolved.scriptPath}.';
    }

    if (suggestion.isSeedEntities) {
      final targetCollection = _resolveCollectionForAiSuggestion(
        current,
        service,
        suggestion.targetId,
      );
      if (targetCollection == null) {
        throw CollectionDisabledOrUnknownException(
          collectionName: suggestion.targetId,
        );
      }
      final entities = _extractSeedEntities(suggestion);
      var insertedCount = 0;
      for (final entity in entities) {
        await service.create(
          targetCollection.collectionName,
          entity,
          upsert: true,
        );
        insertedCount++;
      }
      await refreshCountsAndCoherence();
      selectSection(
        BackendEditorSection.dataStudio,
        collectionId: targetCollection.id,
      );
      return '$insertedCount entité(s) insérée(s) dans la collection « ${targetCollection.collectionName} ».';
    }

    if (suggestion.isEndpointPayload) {
      final resolvedEndpointId = _resolveEndpointIdForAiSuggestion(
        current,
        suggestion.targetId,
      );
      if (suggestion.codeOrJson.trim().isNotEmpty) {
        _pendingPlaygroundPayload = suggestion.codeOrJson;
      }
      selectSection(
        BackendEditorSection.apiPlayground,
        endpointId: resolvedEndpointId,
      );
      return 'Endpoint « $resolvedEndpointId » sélectionné dans l’API Playground.';
    }

    throw FormatException(
      'Type de suggestion IA non pris en charge : ${suggestion.kind}.',
    );
  }

  /// Arrête de manière asynchrone le serveur HTTP local, libère QuickJS et
  /// ferme proprement la connexion SQLite `super_backend`.
  Future<void> disposeAsync() async {
    _disposed = true;
    await _teardownRuntime();
  }

  @override
  void dispose() {
    _disposed = true;
    final server = _httpServer;
    final router = _httpRouter;
    final engine = _quickJsEngine;
    final service = _backendService;

    _httpServer = null;
    _httpRouter = null;
    _quickJsEngine = null;
    _backendService = null;

    server?.removeListener(_forwardRuntimeNotification);
    router?.removeListener(_forwardRuntimeNotification);
    engine?.removeListener(_forwardRuntimeNotification);

    server?.dispose();
    router?.dispose();
    engine?.dispose();
    if (service != null) {
      unawaited(service.close());
    }

    if (!_superDisposed) {
      _superDisposed = true;
      super.dispose();
    }
  }

  Future<void> _mountRuntimeForProject(BackendDomainProject project) async {
    final ProvisionedBackendService service;
    if (useInMemorySqlite) {
      service = ProvisionedBackendService.inMemory(
        designSpec: project.designSpec,
        overlay: project.overlay,
      );
    } else {
      final sqliteFile = _workspaceStore.sqliteFileFor(project.domainCode);
      await sqliteFile.parent.create(recursive: true);
      service = ProvisionedBackendService.sqliteFile(
        databasePath: sqliteFile.path,
        designSpec: project.designSpec,
        overlay: project.overlay,
      );
    }
    await service.init();

    final engine = BackendQuickJsEngine(
      backendService: service,
      workspaceStore: _workspaceStore,
      project: project,
      localSecretValues: project.localSecretValues,
    );
    service.updateConfiguration(invariantHook: engine.createInvariantHook());

    final router = BackendDomainHttpRouter(
      provisionedBackend: service,
      quickJsEngine: engine,
    );
    final server = BackendLocalHttpServer(router: router);

    engine.addListener(_forwardRuntimeNotification);
    router.addListener(_forwardRuntimeNotification);
    server.addListener(_forwardRuntimeNotification);

    _activeProject = project;
    _backendService = service;
    _quickJsEngine = engine;
    _httpRouter = router;
    _httpServer = server;

    final rawChat = await _workspaceStore.loadAssistantChat(project.domainCode);
    final loadedMessages = <BackendChatMessageEntry>[];
    for (final rawEntry in rawChat) {
      try {
        loadedMessages.add(BackendChatMessageEntry.fromJson(rawEntry));
      } on FormatException {
        // Ignore les entrées d'historique malformées.
      }
    }
    _chatMessages = List<BackendChatMessageEntry>.unmodifiable(loadedMessages);

    await _refreshCountsAndCoherenceInternal();

    if (project.overlay.server.autoStart) {
      try {
        await server.startFromOverlayConfig();
      } on Object catch (error) {
        _lastError = error.toString();
      }
    }
  }

  Future<void> _teardownRuntime() async {
    final server = _httpServer;
    final router = _httpRouter;
    final engine = _quickJsEngine;
    final service = _backendService;

    _httpServer = null;
    _httpRouter = null;
    _quickJsEngine = null;
    _backendService = null;

    server?.removeListener(_forwardRuntimeNotification);
    router?.removeListener(_forwardRuntimeNotification);
    engine?.removeListener(_forwardRuntimeNotification);

    if (server != null) {
      await server.stop();
      server.dispose();
    }
    router?.dispose();
    engine?.dispose();
    if (service != null) {
      await service.close();
    }
  }

  void _clearActiveDomainState() {
    _activeProject = null;
    _coherenceIssues = const <BackendCoherenceIssue>[];
    _collectionRowCounts = const <String, int>{};
    _chatMessages = const <BackendChatMessageEntry>[];
    _focusedCollectionId = null;
    _focusedEndpointId = null;
    _focusedScriptPath = null;
    _pendingPlaygroundPayload = null;
  }

  Future<void> _refreshCountsAndCoherenceInternal() async {
    final project = _activeProject;
    final service = _backendService;
    if (project == null) {
      _coherenceIssues = const <BackendCoherenceIssue>[];
      _collectionRowCounts = const <String, int>{};
      return;
    }
    _coherenceIssues = await BackendCoherenceAnalyzer.analyzeFromStore(
      project,
      _workspaceStore,
    );
    if (service != null) {
      _collectionRowCounts = await service.collectionRowCounts();
    } else {
      _collectionRowCounts = const <String, int>{};
    }
  }

  Future<BackendDomainProject?> _tryLoadExistingProjectIfPresent(
    String domainCode,
  ) async {
    try {
      return await _workspaceStore.loadProject(domainCode);
    } on FormatException {
      return null;
    }
  }

  void _forwardRuntimeNotification() {
    _notifySafely();
  }

  void _notifySafely() {
    if (!_disposed && !_superDisposed) {
      notifyListeners();
    }
  }

  static String _normalizeScriptPathDisplay(String rawPath) => rawPath
      .trim()
      .replaceAll('\\', '/')
      .replaceFirst(RegExp(r'^/+'), '');

  static String _sanitizeRelativeJsScriptPath(String rawPath) {
    var normalized = rawPath
        .trim()
        .replaceAll('\\', '/')
        .replaceFirst(RegExp(r'^/+'), '');
    if (normalized.toLowerCase().startsWith('scripts/') &&
        normalized.length > 'scripts/'.length) {
      normalized = normalized.substring('scripts/'.length);
    }
    if (RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
      throw FormatException(
        'Chemin de script relatif invalide : « $rawPath ».',
      );
    }
    final rawSegments = normalized.split('/');
    final cleanSegments = <String>[];
    for (final seg in rawSegments) {
      final trimmed = seg.trim();
      if (trimmed.isEmpty || trimmed == '.') continue;
      if (trimmed == '..') {
        throw FormatException(
          'Segment ".." interdit dans le chemin de script : « $rawPath ».',
        );
      }
      cleanSegments.add(trimmed);
    }
    if (cleanSegments.isEmpty) {
      cleanSegments.addAll(const <String>['generated', 'handler.js']);
    }
    var joined = cleanSegments.join('/');
    if (!joined.toLowerCase().endsWith('.js')) {
      joined = '$joined.js';
    }
    return joined;
  }

  static String _slugifyToken(String raw) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'script' : cleaned;
  }

  static ({
    String scriptPath,
    BackendScriptBinding? newBinding,
    BackendEndpointConfig? updatedEndpoint,
  })
  _resolveScriptTargetForAiSuggestion(
    BackendDomainProject project,
    String rawTargetId,
  ) {
    final trimmed = rawTargetId.trim();
    final overlay = project.overlay;
    final spec = project.designSpec;

    final matchedEndpoint = overlay.findEndpointById(trimmed);
    if (matchedEndpoint != null && !trimmed.toLowerCase().endsWith('.js')) {
      final existingPath = matchedEndpoint.handlerScriptPath;
      final path = (existingPath != null && existingPath.trim().isNotEmpty)
          ? _sanitizeRelativeJsScriptPath(existingPath)
          : 'endpoints/${_slugifyToken(matchedEndpoint.id)}.js';
      final nextEp = matchedEndpoint.handlerScriptPath == path
          ? null
          : matchedEndpoint.copyWith(handlerScriptPath: path);
      return (scriptPath: path, newBinding: null, updatedEndpoint: nextEp);
    }

    final matchedUseCase = spec.findUseCaseById(trimmed);
    if (matchedUseCase != null && !trimmed.toLowerCase().endsWith('.js')) {
      final existingBinding = overlay.scripts
          .where(
            (s) =>
                s.targetKind == BackendScriptTargetKind.useCase &&
                s.targetId == matchedUseCase.id,
          )
          .firstOrNull;
      if (existingBinding != null) {
        return (
          scriptPath: _sanitizeRelativeJsScriptPath(existingBinding.scriptPath),
          newBinding: null,
          updatedEndpoint: null,
        );
      }
      final path =
          'usecases/${_slugifyToken(matchedUseCase.code.isNotEmpty ? matchedUseCase.code : matchedUseCase.id)}.js';
      final binding = BackendScriptBinding(
        id: 'bind_uc_${_slugifyToken(matchedUseCase.id)}',
        targetKind: BackendScriptTargetKind.useCase,
        targetId: matchedUseCase.id,
        label: matchedUseCase.effectiveTitle,
        scriptPath: path,
      );
      return (scriptPath: path, newBinding: binding, updatedEndpoint: null);
    }

    return (
      scriptPath: _sanitizeRelativeJsScriptPath(trimmed),
      newBinding: null,
      updatedEndpoint: null,
    );
  }

  static BackendCollectionConfig? _resolveCollectionForAiSuggestion(
    BackendDomainProject project,
    ProvisionedBackendService service,
    String rawTargetId,
  ) {
    final direct = service.findCollection(rawTargetId);
    if (direct != null) return direct;
    final contract = project.designSpec.findContractByTechnicalName(
      rawTargetId.trim(),
    );
    if (contract != null) {
      return project.overlay.findCollectionForContract(contract.entryId);
    }
    return null;
  }

  static List<Map<String, Object?>> _extractSeedEntities(
    BackendAiSuggestion suggestion,
  ) {
    if (suggestion.entities.isNotEmpty) {
      return suggestion.entities;
    }
    final raw = suggestion.codeOrJson.trim();
    if (raw.isEmpty) return const <Map<String, Object?>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return freezeJsonMapList(decoded);
      }
      if (decoded is Map && decoded['items'] is List) {
        return freezeJsonMapList(decoded['items']);
      }
      if (decoded is Map) {
        return <Map<String, Object?>>[freezeJsonMap(decoded)];
      }
    } on FormatException {
      // Ignore un texte non-JSON.
    }
    return const <Map<String, Object?>>[];
  }

  static String _resolveEndpointIdForAiSuggestion(
    BackendDomainProject project,
    String rawTargetId,
  ) {
    final trimmed = rawTargetId.trim();
    final byId = project.overlay.findEndpointById(trimmed);
    if (byId != null) return byId.id;

    for (final ep in project.overlay.endpoints) {
      if (ep.path == trimmed || ep.useCaseId == trimmed) {
        return ep.id;
      }
    }
    return trimmed;
  }
}
