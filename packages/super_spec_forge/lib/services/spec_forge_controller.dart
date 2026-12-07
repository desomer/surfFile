/// Contrôleur réactif principal du wizard `super_spec_forge` ([SpecForgeController]).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;

import '../ai/adr_architect_ai.dart';
import '../ai/company_glossary_ai.dart';
import '../ai/context_map_ai.dart';
import '../ai/cost_patch_applier.dart';
import '../ai/cost_prompt_builder.dart';
import '../ai/cost_stage_agent.dart';
import '../ai/domain_layer_ai.dart';
import '../ai/domain_layer_js_preview_ai.dart';
import '../ai/domain_model_ai.dart';
import '../ai/frontend_design_ai.dart';
import '../ai/inbound_endpoints_ai.dart';
import '../ai/outbound_mappings_ai.dart';
import '../ai/portfolio_slicing_ai.dart';
import '../ai/project_audit_ai.dart';
import '../ai/project_search_ai.dart';
import '../ai/qa_patch_applier.dart';
import '../ai/qa_prompt_builder.dart';
import '../ai/qa_stage_agent.dart';
import '../ai/business_rule_detail_ai.dart';
import '../ai/run_recurring_tasks_ai.dart';
import '../ai/spec_ai_service.dart';
import '../ai/spec_app_tools.dart';
import '../ai/spec_delta_recovery.dart';
import '../ai/spec_patch_applier.dart';
import '../ai/spec_prompt_builder.dart';
import '../ai/spec_stage_agent.dart';
import '../ai/spec_stream_parser.dart';
import '../ai/system_capabilities_ai.dart';
import '../ai/systems_services_ai.dart';
import '../ai/usecase_js_preview_ai.dart';
import '../ai/usecase_orchestration_ai.dart';
import '../ai/ux_patch_applier.dart';
import '../ai/ux_prompt_builder.dart';
import '../ai/ux_stage_agent.dart';
import '../ai/value_objects_ai.dart';
import '../models/architecture_decision_record.dart';
import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/company_glossary.dart';
import '../models/cost/cost_forge_spec.dart';
import '../models/cost/cost_forge_stage.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_iteration_snapshot.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/domain_layer_spec.dart';
import '../models/enterprise_rate_card.dart';
import '../models/front_nocode_bridge_config.dart';
import '../models/project_search_filters.dart';
import '../models/frontend_design_spec.dart';
import '../models/project_audit_spec.dart';
import '../models/qa/qa_coherence_issue.dart';
import '../models/qa/qa_forge_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/run/run_recurring_task.dart';
import '../models/spec_ai_context_snapshot.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_prism.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../models/spec_lexicon.dart';
import '../models/spec_stage_chat.dart';
import '../models/system_capability.dart';
import '../models/technical_modeling_rule.dart';
import '../models/usecase_orchestration_spec.dart';
import '../models/ux/ux_coherence_issue.dart';
import '../models/ux/ux_forge_spec.dart';
import '../models/ux/ux_forge_stage.dart';
import '../models/ux/ux_screen_spec.dart';
import '../models/value_object_spec.dart';
import 'adr_catalog_store.dart';
import 'ai_provider_settings_controller.dart';
import 'business_object_operations.dart';
import 'company_glossary_store.dart';
import 'cost_auto_seeder.dart';
import 'cost_coherence_analyzer.dart';
import 'design_evolution_analyzer.dart';
import 'domain_catalog_store.dart';
import 'enterprise_rate_card_store.dart';
import 'event_storming_operations.dart';
import 'example_mapping_operations.dart';
import 'exporters/adr_markdown_exporter.dart';
import 'exporters/qa_tdd_prompt_exporter.dart';
import 'feature_object_sync_engine.dart';
import 'frontend_design_promoter.dart';
import 'frontend_mockup_store.dart';
import 'impact_analysis_engine.dart';
import 'model_dictionary_store.dart';
import 'project_audit_analyzer.dart';
import 'qa_coherence_analyzer.dart';
import 'run_catalog_store.dart';
import 'spec_coherence_analyzer.dart';
import 'spec_design_promoter.dart';
import 'spec_project_store.dart';
import 'spec_storage_slug.dart';
import 'spec_workspace_store.dart';
import 'ux_coherence_analyzer.dart';
import 'ux_project_aggregator.dart';
import 'value_object_primitive_detector.dart';

/// Orchestre l'état du projet actif, l'historique Undo/Redo, la persistance et les échanges IA.
class SpecForgeController extends ChangeNotifier {
  /// Nombre maximal de tentatives automatiques en cas d'exception de parsing ou validation IA.
  static const int maxRecoveryAttempts = 3;

  /// Nombre maximal de tours d'appels d'outils par tentative IA.
  static const int maxToolRounds = 6;

  /// Clé de persistance de la largeur du panneau gauche d'Event Storming.
  static const String eventStormingMasterPanelKey =
      'event_storming.master_width';

  /// Clé de persistance de la largeur du panneau central des Capacités fonctionnelles.
  static const String useCasesMasterPanelKey =
      'specifications.use_cases_master_width';

  /// Clé de persistance de la largeur du panneau gauche d'Example Mapping.
  static const String exampleMappingMasterPanelKey =
      'example_mapping.master_width';

  /// Clé de persistance de la largeur de l'arbre Initiatives & Features.
  static const String portfolioTreePanelKey = 'portfolio.tree_width';

  /// Clé de persistance de la largeur du panneau gauche des Parcours utilisateurs UX.
  static const String uxJourneysMasterPanelKey = 'ux.journeys_master_width';

  /// Clé de persistance de la largeur du panneau gauche des Écrans UX.
  static const String uxScreensMasterPanelKey = 'ux.screens_master_width';

  /// Crée un contrôleur avec workspace, stores, service IA et registre d'outils injectables.
  SpecForgeController({
    SpecProjectStore? store,
    CompanyGlossaryStore? glossaryStore,
    ModelDictionaryStore? modelDictionaryStore,
    DomainCatalogStore? domainCatalogStore,
    EnterpriseRateCardStore? enterpriseRateCardStore,
    AdrCatalogStore? adrCatalogStore,
    RunCatalogStore? runCatalogStore,
    SpecWorkspaceStore? workspaceStore,
    SpecAiService? aiService,
    VibeAppToolRegistry? toolRegistry,
    SpecAiProvider initialAiProvider = SpecAiProvider.gemini,
    SpecAiChatRole initialChatRole = SpecAiChatRole.general,
    SpecAiChatLevel initialChatLevel = SpecAiChatLevel.intermediate,
    SpecForgePrism? initialPrism,
    VibeAiSpeedMode initialSpeedMode = VibeAiSpeedMode.fast,
    VibeQuestioningLevel initialQuestioningLevel =
        VibeQuestioningLevel.balanced,
  }) : _hasCustomStores =
           store != null ||
           glossaryStore != null ||
           modelDictionaryStore != null ||
           domainCatalogStore != null ||
           enterpriseRateCardStore != null ||
           adrCatalogStore != null ||
           runCatalogStore != null,
       _workspaceStore =
           workspaceStore ??
           SpecWorkspaceStore(
             usePreferences:
                 store == null &&
                 glossaryStore == null &&
                 modelDictionaryStore == null &&
                 domainCatalogStore == null &&
                 enterpriseRateCardStore == null &&
                 adrCatalogStore == null &&
                 runCatalogStore == null,
           ),
       _store = store ?? SpecProjectStore(),
       _glossaryStore =
           glossaryStore ??
           CompanyGlossaryStore((store ?? SpecProjectStore()).rootDirectory),
       _modelDictionaryStore =
           modelDictionaryStore ??
           ModelDictionaryStore((store ?? SpecProjectStore()).rootDirectory),
       _domainCatalogStore =
           domainCatalogStore ??
           DomainCatalogStore((store ?? SpecProjectStore()).rootDirectory),
       _enterpriseRateCardStore =
           enterpriseRateCardStore ??
           EnterpriseRateCardStore((store ?? SpecProjectStore()).rootDirectory),
       _adrStore =
           adrCatalogStore ??
           AdrCatalogStore((store ?? SpecProjectStore()).rootDirectory),
       _runCatalogStore =
           runCatalogStore ??
           RunCatalogStore((store ?? SpecProjectStore()).rootDirectory),
       _customToolRegistry = toolRegistry,
       _aiProvider = initialAiProvider,
       _chatRole = initialChatRole,
       _chatLevel = initialChatLevel,
       _prism = initialPrism ?? SpecForgePrism.defaultPrism,
       _speedMode = initialSpeedMode,
       _questioningLevel = initialQuestioningLevel {
    _aiService =
        aiService ??
        RoutingSpecAiService(
          providerReader: () => _aiProvider,
          audienceDirectiveReader: () =>
              SpecAiProviderSettings.buildAudienceDirective(
                role: _chatRole,
                level: _chatLevel,
                prism: _prism,
              ),
        );
  }

  final bool _hasCustomStores;
  final SpecWorkspaceStore _workspaceStore;
  SpecProjectStore _store;
  CompanyGlossaryStore _glossaryStore;
  ModelDictionaryStore _modelDictionaryStore;
  DomainCatalogStore _domainCatalogStore;
  EnterpriseRateCardStore _enterpriseRateCardStore;
  AdrCatalogStore _adrStore;
  RunCatalogStore _runCatalogStore;
  late final SpecAiService _aiService;

  /// Service IA actif (routeur multi-fournisseur ou service injecté).
  SpecAiService get aiService => _aiService;
  final VibeAppToolRegistry? _customToolRegistry;

  SpecWorkspaceMetadata? _workspaceMetadata;
  List<SpecWorkspaceEntry> _recentWorkspaces = const <SpecWorkspaceEntry>[];

  SpecForgeProject? _project;
  List<SpecProjectSummary> _recentProjects = const <SpecProjectSummary>[];
  final Map<String, ({DateTime updatedAt, SpecForgeProject project})>
  _workspaceProjectsCache =
      <String, ({DateTime updatedAt, SpecForgeProject project})>{};
  final List<SpecForgeProject> _undoStack = <SpecForgeProject>[];
  final List<SpecForgeProject> _redoStack = <SpecForgeProject>[];

  CompanyGlossary _companyGlossary = CompanyGlossary.empty;
  List<SpecChatMessage> _glossaryChatMessages = const <SpecChatMessage>[];
  final List<CompanyGlossary> _glossaryUndoStack = <CompanyGlossary>[];
  final List<CompanyGlossary> _glossaryRedoStack = <CompanyGlossary>[];

  BusinessObjectModelPreferences _modelPreferences =
      BusinessObjectModelPreferences.defaults;
  EnterpriseRateCard _enterpriseRateCard = EnterpriseRateCard.defaults;
  DomainCatalog _domainCatalog = DomainCatalog.empty;
  AdrCatalog _adrCatalog = AdrCatalog.empty;
  RunCatalog _runCatalog = RunCatalog.empty;
  List<SpecChatMessage> _adrChatMessages = const <SpecChatMessage>[];
  List<SpecChatMessage> _runChatMessages = const <SpecChatMessage>[];
  List<SpecChatMessage> _projectSearchChatMessages = const <SpecChatMessage>[];
  ProjectSearchFilterState _projectSearchFilters =
      ProjectSearchFilterState.initial;
  int _projectSearchFilterRevision = 0;
  int _projectSearchOpenRevision = 0;
  int _portfolioAiUpdateRevision = 0;
  ({String projectId, String destination, int revision})?
  _projectSearchOpenRequest;
  String? _activeDesignDomainId;
  final Map<String, String?> _activeDesignBackendServiceByDomain =
      <String, String?>{};
  final Map<String, String?> _activeDesignFrontendServiceByDomain =
      <String, String?>{};
  String? _lastRunAiAffectedTaskId;
  LexiconAiTurnChanges _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
  final List<BusinessObjectModelPreferences> _modelPrefsUndoStack =
      <BusinessObjectModelPreferences>[];
  final List<BusinessObjectModelPreferences> _modelPrefsRedoStack =
      <BusinessObjectModelPreferences>[];
  final List<EnterpriseRateCard> _rateCardUndoStack = <EnterpriseRateCard>[];
  final List<EnterpriseRateCard> _rateCardRedoStack = <EnterpriseRateCard>[];

  SpecAiProvider _aiProvider;
  VibeAiSpeedMode _speedMode;
  VibeQuestioningLevel _questioningLevel;

  bool _isSending = false;
  bool _sendingGlobalQuestion = false;
  bool _sendingGlossary = false;
  bool _sendingPortfolio = false;
  bool _sendingProjectAudit = false;
  bool _sendingAdr = false;
  bool _sendingArchitectureChat = false;
  bool _sendingRun = false;
  bool _sendingProjectSearch = false;

  /// Identifiant de la règle de gestion dont le chat « Règle détaillée » est
  /// en cours de génération IA.
  String? _sendingRuleDetailId;

  /// `domaine/entrée` du modèle dont le tour IA est en cours.
  String? _sendingDomainModelKey;
  SpecForgeStage? _sendingStage;
  UxForgeStage? _sendingUxStage;
  QaForgeStage? _sendingQaStage;
  CostForgeStage? _sendingCostStage;
  String? _streamingMessage;
  String _streamingStatus = '';
  List<VibeToolTrace> _streamingToolTraces = const <VibeToolTrace>[];
  String? _focusedObjectId;
  List<String> _focusedAttributePath = const <String>[];
  String _businessObjectFilter = '';
  String? _focusedEventStormFlowId;
  String? _focusedEventStormNodeId;
  String? _focusedExampleStoryId;
  String? _focusedJourneyId;
  String? _focusedRouteId;
  String? _focusedScreenId;
  String? _focusedDocumentId;
  UxLayoutZoneName? _focusedScreenZone;
  UxWorkspaceScopeMode _uxScopeMode = UxWorkspaceScopeMode.activeFeature;
  String? _focusedFixtureId;
  String? _focusedFeatureId;
  String? _focusedScenarioId;
  String? _focusedTddSuiteId;
  String? _focusedCostProfileId;
  String? _focusedWbsItemId;
  String? _focusedRunItemId;
  String? _focusedRiskItemId;
  String? _focusedAdrId;
  AdrScope? _focusedAdrScope;
  String? _focusedAdrDomainId;
  AdrKind? _focusedAdrKind;
  AdrStatus? _focusedAdrStatus;
  AdrCategory? _focusedAdrCategory;
  String _focusedAdrSearchQuery = '';
  int _adrFocusRevision = 0;

  String _focusedContextMapStageName = 'contextMap';
  String? _focusedContextMapDomainId;
  String? _focusedContextMapBoundedContextId;
  CapabilityStrategicType? _focusedContextMapStrategicType;
  String _focusedContextMapSearchQuery = '';
  int _contextMapFocusRevision = 0;

  /// Sélection et filtre de l'arbre de chaque fiche, indexés par `domaine/entrée`.
  final Map<String, ({List<String> attributePath, String filter})>
  _domainModelFocus = {};

  /// `domaine/entrée` dont le tour IA de la couche Domain est en cours.
  String? _sendingDomainLayerKey;

  /// Onglet actif de la page Couche Domain, indexé par `domaine/entrée`.
  final Map<String, DomainLayerTab> _domainLayerActiveTab = {};

  /// `domainId` dont le tour IA « Cas d’usage & orchestration » est en cours.
  String? _sendingUseCaseDomainId;

  /// `domainId` dont le tour IA « Points d’entrée entrants » est en cours.
  String? _sendingInboundDomainId;

  /// `domainId` dont le tour IA « Mapping sortant » est en cours.
  String? _sendingOutboundDomainId;

  /// Dernier contexte IA réellement envoyé, indexé par clé de scope de chat.
  final Map<String, SpecAiContextSnapshot> _lastSentAiContexts =
      <String, SpecAiContextSnapshot>{};

  /// Onglet actif de la page « Cas d’usage & orchestration », indexé par `domainId`.
  final Map<String, UseCaseOrchestrationTab> _useCaseActiveTab = {};

  /// Cache mémoire de session des aperçus JavaScript pur générés par l'IA
  /// pour les Use Cases et Sagas (non persisté sur disque).
  final Map<String, String> _pureJsPreviewCache = <String, String>{};

  /// `domainId` dont le tour IA « Systèmes & Services » est en cours.
  String? _sendingSystemsServicesDomainId;

  /// Clé `<domainId>:<serviceId>` dont le tour IA « Capabilities » est en cours.
  String? _sendingSystemCapabilitiesKey;

  /// Clé de portée (`shared` ou `domain:<domainId>`) dont le tour IA Value Objects est en cours.
  String? _sendingValueObjectsKey;

  /// Clé `<domainId>:<mode>` dont le tour IA Conception Frontend est en cours.
  String? _sendingFrontendDesignKey;

  /// Filtre de catégorie actif sur la page « Systèmes & Services », indexé par `domainId`.
  final Map<String, DomainSystemKind?> _systemsServicesActiveFilter = {};
  final Map<String, double> _panelWidths = <String, double>{};
  String? _lastError;
  bool _isSaving = false;
  int _saveGeneration = 0;
  bool _stopRequested = false;
  StreamSubscription<GeminiStreamEvent>? _activeStreamSubscription;
  AiUsageMetrics? _activeTurnUsage;
  DateTime? _activeTurnStartedAt;
  AiUsageMetrics? _activeCallLiveUsage;
  int _activeCallStreamedChars = 0;

  /// Horodatage de démarrage du tour IA actif, ou `null` hors génération.
  DateTime? get streamingStartedAt => _isSending ? _activeTurnStartedAt : null;

  /// Instantané en temps réel des métriques IA du tour actif (cumul des
  /// sous-appels terminés + métriques partielles de l'appel en cours).
  AiUsageMetrics? get streamingLiveUsage {
    if (!_isSending) return null;
    final acc = _activeTurnUsage;
    final live = _activeCallLiveUsage;
    if (acc == null) return live;
    if (live == null) return acc;
    return acc.merge(live);
  }

  /// Nombre de caractères bruts déjà reçus sur l'appel IA en cours.
  int get streamingCharCount => _isSending ? _activeCallStreamedChars : 0;

  void _beginActiveStreamRound() {
    if (_activeTurnUsage == null) {
      _activeTurnStartedAt = DateTime.now();
    } else {
      _activeTurnStartedAt ??= DateTime.now();
    }
    _activeCallLiveUsage = null;
    _activeCallStreamedChars = 0;
  }

  void _recordActiveStreamEvent(GeminiStreamEvent event) {
    _activeTurnStartedAt ??= DateTime.now();
    if (event.accumulatedText.isNotEmpty) {
      _activeCallStreamedChars = event.accumulatedText.length;
    } else if (event.deltaText.isNotEmpty) {
      _activeCallStreamedChars += event.deltaText.length;
    }
    if (event.liveUsage case final live?) {
      _activeCallLiveUsage = live;
    }
    if (event.usage case final usage?) {
      _recordActiveTurnUsage(usage);
    }
  }

  void _recordActiveTurnUsage(AiUsageMetrics? metrics) {
    _activeCallLiveUsage = null;
    if (metrics == null) return;
    _activeTurnUsage = _activeTurnUsage == null
        ? metrics
        : _activeTurnUsage!.merge(metrics);
  }

  AiUsageMetrics? _consumeActiveTurnUsage() {
    final current = _activeTurnUsage;
    _activeTurnUsage = null;
    _activeCallLiveUsage = null;
    _activeTurnStartedAt = null;
    _activeCallStreamedChars = 0;
    return current;
  }
  Completer<void>? _activeStreamCompleter;

  @override
  void dispose() {
    _stopRequested = true;
    final sub = _activeStreamSubscription;
    _activeStreamSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final completer = _activeStreamCompleter;
    _activeStreamCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    super.dispose();
  }

  /// Gestionnaire de dossiers Workspace Git.
  SpecWorkspaceStore get workspaceStore => _workspaceStore;

  /// Dossier racine du workspace actif.
  Directory get workspaceDirectory => _store.rootDirectory;

  /// Métadonnées du workspace actif (`workspace.json`), ou `null` en mode mémoire.
  SpecWorkspaceMetadata? get workspaceMetadata => _workspaceMetadata;

  /// Liste locale des workspaces récemment ouverts.
  List<SpecWorkspaceEntry> get recentWorkspaces => _recentWorkspaces;

  /// Magasin disque associé.
  SpecProjectStore get store => _store;

  /// Magasin disque du glossaire d'entreprise.
  CompanyGlossaryStore get glossaryStore => _glossaryStore;

  /// Glossaire terminologique d'entreprise global.
  CompanyGlossary get companyGlossary => _companyGlossary;

  /// Historique des échanges IA dédiés au glossaire d'entreprise.
  List<SpecChatMessage> get glossaryChatMessages => _glossaryChatMessages;

  /// Vrai lorsqu'un tour IA du glossaire d'entreprise est en cours.
  bool get isSendingGlossary => _isSending && _sendingGlossary;

  /// Magasin disque des Architecture Decision Records (ADR).
  AdrCatalogStore get adrStore => _adrStore;

  /// Catalogue des Architecture Decision Records du workspace.
  AdrCatalog get adrCatalog => _adrCatalog;

  /// Magasin disque des tâches récurrentes Run.
  RunCatalogStore get runCatalogStore => _runCatalogStore;

  /// Catalogue des tâches récurrentes Run du workspace.
  RunCatalog get runCatalog => _runCatalog;

  /// Historique des échanges IA dédiés aux tâches récurrentes Run.
  List<SpecChatMessage> get runChatMessages => _runChatMessages;

  /// Vrai lorsqu'un tour IA de l'assistant Run est en cours.
  bool get isSendingRun => _isSending && _sendingRun;

  /// Identifiant de la dernière tâche Run créée ou modifiée par l'assistant IA.
  String? get lastRunAiAffectedTaskId => _lastRunAiAffectedTaskId;

  /// Changements appliqués par l'IA sur le lexique métier au cours du dernier
  /// tour de l'étape Lexique (filtrés sur les éléments encore présents).
  LexiconAiTurnChanges get lexiconAiTurnChanges {
    final current = _project;
    if (current == null || !_lexiconAiTurnChanges.hasChanges) {
      return LexiconAiTurnChanges.empty;
    }
    return _lexiconAiTurnChanges.intersectWith(current.lexicon);
  }

  /// Efface la surbrillance des termes de lexique ajoutés ou modifiés par l'IA
  /// au cours du dernier tour d'étape.
  void clearLexiconAiTurnChanges() {
    if (!_lexiconAiTurnChanges.hasChanges) return;
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    notifyListeners();
  }

  /// Historique des échanges IA Architecte ADR.
  List<SpecChatMessage> get adrChatMessages => _adrChatMessages;

  /// Vrai lorsqu'un tour IA Architecte ADR est en cours.
  bool get isSendingAdr => _isSending && _sendingAdr;

  /// Historique des échanges IA de l'atelier Cartographie (Capability Map, Context Map & C4).
  List<SpecChatMessage> get architectureChatMessages =>
      _domainCatalog.architectureChat;

  /// Vrai lorsqu'un tour IA Architecte Cartographie / Context Map est en cours.
  bool get isSendingArchitectureChat => _isSending && _sendingArchitectureChat;

  /// Historique des échanges IA de la vue « Recherche de projet ».
  List<SpecChatMessage> get projectSearchChatMessages =>
      _projectSearchChatMessages;

  /// Vrai lorsqu'un tour IA de recherche de projet est en cours.
  bool get isSendingProjectSearch => _isSending && _sendingProjectSearch;

  /// Filtres actifs de la page « Recherche de projet » (synchronisés avec l'UI et l'IA).
  ProjectSearchFilterState get projectSearchFilters => _projectSearchFilters;

  /// Compteur incrémenté lorsqu'un outil IA (`apply_project_search_filters`) met à jour les filtres UI.
  int get projectSearchFilterRevision => _projectSearchFilterRevision;

  /// Compteur incrémenté lorsque l'IA charge ou modifie le portefeuille
  /// d'Initiatives & Features via un `specPatch`.
  int get portfolioAiUpdateRevision => _portfolioAiUpdateRevision;

  /// Dernière demande d'ouverture de projet émise par l'outil IA `open_workspace_project`.
  ({String projectId, String destination, int revision})?
  get projectSearchOpenRequest => _projectSearchOpenRequest;

  /// Historique du chat IA du modèle [entryId] du domaine [domainId].
  List<SpecChatMessage> domainModelChat(String domainId, String entryId) =>
      _domainContractsOf(domainId)?.chats[entryId] ?? const [];

  /// Vrai lorsqu'un tour IA du modèle [entryId] du domaine [domainId] est en cours.
  bool isSendingDomainModel(String domainId, String entryId) =>
      _isSending && _sendingDomainModelKey == '$domainId/$entryId';

  /// Historique du chat IA de la couche Domain de l'entrée [entryId] du domaine [domainId].
  List<SpecChatMessage> domainLayerChat(String domainId, String entryId) =>
      _domainContractsOf(domainId)?.domainLayerChats[entryId] ?? const [];

  /// Vrai lorsqu'un tour IA de la couche Domain de [entryId] dans [domainId] est en cours.
  bool isSendingDomainLayer(String domainId, String entryId) =>
      _isSending && _sendingDomainLayerKey == '$domainId/$entryId';

  /// Onglet actif consulté sur la page Couche Domain de [entryId] dans [domainId].
  DomainLayerTab domainLayerActiveTab(String domainId, String entryId) =>
      _domainLayerActiveTab['$domainId/$entryId'] ?? DomainLayerTab.invariants;

  /// Mémorise l'onglet actif consulté sur la page Couche Domain de [entryId].
  void setDomainLayerActiveTab(
    String domainId,
    String entryId,
    DomainLayerTab tab,
  ) {
    final key = '$domainId/$entryId';
    if (_domainLayerActiveTab[key] == tab) return;
    _domainLayerActiveTab[key] = tab;
    notifyListeners();
  }

  /// Spécification « Cas d’usage & orchestration » du domaine [domainId].
  UseCaseOrchestrationSpec useCaseOrchestrationOf(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.useCaseOrchestration ??
      UseCaseOrchestrationSpec.empty;

  /// Historique du chat IA « Cas d’usage & orchestration » du domaine [domainId].
  List<SpecChatMessage> useCaseOrchestrationChat(String domainId) =>
      useCaseOrchestrationOf(domainId).chatMessages;

  /// Vrai lorsqu'un tour IA « Cas d’usage & orchestration » est en cours pour [domainId].
  bool isSendingUseCaseOrchestration(String domainId) =>
      _isSending && _sendingUseCaseDomainId == domainId;

  /// Document « Points d’entrée entrants » du domaine [domainId].
  DomainInboundEndpoints inboundEndpointsOf(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.inboundEndpoints ??
      DomainInboundEndpoints.empty;

  /// Historique du chat IA « Points d’entrée entrants » du domaine [domainId].
  List<SpecChatMessage> inboundEndpointsChat(String domainId) =>
      inboundEndpointsOf(domainId).chatMessages;

  /// Vrai lorsqu'un tour IA « Points d’entrée entrants » est en cours pour [domainId].
  bool isSendingInboundEndpoints(String domainId) =>
      _isSending && _sendingInboundDomainId == domainId;

  /// Document « Mapping sortant » du domaine [domainId].
  DomainOutboundMappings outboundMappingsOf(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.outboundMappings ??
      DomainOutboundMappings.empty;

  /// Historique du chat IA « Mapping sortant » du domaine [domainId].
  List<SpecChatMessage> outboundMappingsChat(String domainId) =>
      outboundMappingsOf(domainId).chatMessages;

  /// Vrai lorsqu'un tour IA « Mapping sortant » est en cours pour [domainId].
  bool isSendingOutboundMappings(String domainId) =>
      _isSending && _sendingOutboundDomainId == domainId;

  /// Onglet actif consulté sur la page « Cas d’usage & orchestration » de [domainId].
  UseCaseOrchestrationTab useCaseOrchestrationActiveTab(String domainId) =>
      _useCaseActiveTab[domainId] ?? UseCaseOrchestrationTab.cartography;

  /// Mémorise l'onglet actif de « Cas d’usage & orchestration » pour [domainId].
  void setUseCaseOrchestrationActiveTab(
    String domainId,
    UseCaseOrchestrationTab tab,
  ) {
    if (_useCaseActiveTab[domainId] == tab) return;
    _useCaseActiveTab[domainId] = tab;
    notifyListeners();
  }

  /// Clé de cache session pour l'aperçu JavaScript pur d'un Use Case.
  static String pureJsPreviewCacheKeyForUseCase(
    String domainId,
    String useCaseId,
  ) => '$domainId:useCase:$useCaseId';

  /// Clé de cache session pour l'aperçu JavaScript pur d'une Saga.
  static String pureJsPreviewCacheKeyForSaga(String domainId, String sagaId) =>
      '$domainId:saga:$sagaId';

  /// Clé de cache session pour l'aperçu JavaScript pur d'un modèle Couche Domain
  /// (global si [itemScope] vaut `null`, ou ciblé sur une fiche unitaire).
  static String pureJsPreviewCacheKeyForDomainLayer(
    String domainId,
    String entryId, {
    String? itemScope,
  }) => itemScope == null || itemScope.trim().isEmpty
      ? '$domainId:domainLayer:$entryId:full'
      : '$domainId:domainLayer:$entryId:${itemScope.trim()}';

  /// Retourne le code JavaScript pur mis en cache pour la session courante, ou `null`.
  String? pureJsPreviewOf(String cacheKey) => _pureJsPreviewCache[cacheKey];

  /// Enregistre en mémoire (pour la session courante uniquement) le code JavaScript
  /// pur associé à [cacheKey].
  void setPureJsPreview(String cacheKey, String code) {
    if (code.trim().isEmpty) {
      _pureJsPreviewCache.remove(cacheKey);
      return;
    }
    _pureJsPreviewCache[cacheKey] = code;
  }

  /// Diffuse en flux le code JavaScript pur généré à la demande par l'IA pour
  /// un [ApplicationUseCaseSpec] et met à jour le cache mémoire de session.
  Stream<String> streamPureJsPreviewForUseCase({
    required FunctionalDomain domain,
    required ApplicationUseCaseSpec useCase,
  }) {
    final cacheKey = pureJsPreviewCacheKeyForUseCase(domain.id, useCase.id);
    final prompt = UseCaseJsPreviewAi.buildUseCasePrompt(
      domain: domain,
      useCase: useCase,
    );
    return _streamPureJsPreview(
      cacheKey: cacheKey,
      prompt: prompt,
      systemInstruction: UseCaseJsPreviewAi.systemInstruction,
    );
  }

  /// Diffuse en flux le code JavaScript pur généré à la demande par l'IA pour
  /// une [OrchestrationSagaSpec] et met à jour le cache mémoire de session.
  Stream<String> streamPureJsPreviewForSaga({
    required FunctionalDomain domain,
    required OrchestrationSagaSpec saga,
  }) {
    final cacheKey = pureJsPreviewCacheKeyForSaga(domain.id, saga.id);
    final prompt = UseCaseJsPreviewAi.buildSagaPrompt(
      domain: domain,
      saga: saga,
    );
    return _streamPureJsPreview(
      cacheKey: cacheKey,
      prompt: prompt,
      systemInstruction: UseCaseJsPreviewAi.systemInstruction,
    );
  }

  /// Diffuse en flux le code JavaScript pur généré à la demande par l'IA pour
  /// la Couche Domain complète ou une fiche unitaire de [entry] et met à jour
  /// le cache mémoire de session.
  Stream<String> streamPureJsPreviewForDomainLayer({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    String? itemScope,
    required String prompt,
  }) {
    final cacheKey = pureJsPreviewCacheKeyForDomainLayer(
      domain.id,
      entry.id,
      itemScope: itemScope,
    );
    return _streamPureJsPreview(
      cacheKey: cacheKey,
      prompt: prompt,
      systemInstruction: DomainLayerJsPreviewAi.systemInstruction,
    );
  }

  Stream<String> _streamPureJsPreview({
    required String cacheKey,
    required String prompt,
    required String systemInstruction,
  }) async* {
    final stream = _aiService.streamTurn(
      stage: SpecForgeStage.vision,
      prompt: prompt,
      speedMode: _speedMode,
      enforceJsonResponse: false,
      systemInstructionOverride: systemInstruction,
      staticGuideOverride: '',
    );

    var accumulated = '';
    await for (final event in stream) {
      if (event.accumulatedText.isNotEmpty) {
        accumulated = event.accumulatedText;
      } else if (event.deltaText.isNotEmpty) {
        accumulated += event.deltaText;
      }
      final cleaned = UseCaseJsPreviewAi.extractJavaScriptCode(accumulated);
      if (cleaned.isNotEmpty) {
        _pureJsPreviewCache[cacheKey] = cleaned;
        yield cleaned;
      }
    }

    final finalCode = UseCaseJsPreviewAi.extractJavaScriptCode(accumulated);
    if (finalCode.isNotEmpty) {
      _pureJsPreviewCache[cacheKey] = finalCode;
    }
  }

  /// Historique du chat IA « Systèmes & Services » du domaine [domainId].
  List<SpecChatMessage> systemsServicesChat(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.systemsServicesChat ??
      const <SpecChatMessage>[];

  /// Vrai lorsqu'un tour IA « Systèmes & Services » est en cours pour [domainId].
  bool isSendingSystemsServices(String domainId) =>
      _isSending && _sendingSystemsServicesDomainId == domainId;

  static String _systemCapabilitiesKey(String domainId, String serviceId) =>
      '$domainId:$serviceId';

  static String _systemCapabilitiesContextKey(
    String domainId,
    String serviceId,
  ) => 'systemCapabilities:$domainId:$serviceId';

  /// Historique du chat IA « Capabilities » d'un système [serviceId] dans [domainId].
  List<SpecChatMessage> systemCapabilitiesChat(
    String domainId,
    String serviceId,
  ) =>
      _domainCatalog.microservices
          .where((s) => s.domainId == domainId && s.id == serviceId)
          .firstOrNull
          ?.capabilitiesChat ??
      const <SpecChatMessage>[];

  /// Vrai lorsqu'un tour IA « Capabilities » est en cours pour [domainId]/[serviceId].
  bool isSendingSystemCapabilities(String domainId, String serviceId) =>
      _isSending &&
      _sendingSystemCapabilitiesKey ==
          _systemCapabilitiesKey(domainId, serviceId);

  /// Filtre de catégorie actif sur la page « Systèmes & Services » de [domainId].
  DomainSystemKind? systemsServicesActiveFilter(String domainId) =>
      _systemsServicesActiveFilter[domainId];

  /// Mémorise le filtre de catégorie actif de « Systèmes & Services » pour [domainId].
  void setSystemsServicesActiveFilter(
    String domainId,
    DomainSystemKind? filterKind,
  ) {
    if (_systemsServicesActiveFilter[domainId] == filterKind) return;
    _systemsServicesActiveFilter[domainId] = filterKind;
    notifyListeners();
  }

  /// Chemin d'IDs de l'attribut sélectionné dans la fiche du modèle [entryId]
  /// (vide = objet entier), piloté par l'arbre ou l'outil `focus_stage_or_object`.
  List<String> domainModelAttributePath(String domainId, String entryId) =>
      _domainModelFocus['$domainId/$entryId']?.attributePath ?? const [];

  /// Filtre de l'arbre de la fiche du modèle [entryId], piloté par l'interface
  /// ou l'outil `filter_business_objects`.
  String domainModelFilter(String domainId, String entryId) =>
      _domainModelFocus['$domainId/$entryId']?.filter ?? '';

  /// Sélectionne l'attribut [attributePath] (vide = objet entier) dans la fiche.
  void focusDomainModelAttribute(
    String domainId,
    String entryId,
    List<String> attributePath,
  ) => _setDomainModelFocus(
    domainId,
    entryId,
    attributePath: List.unmodifiable(attributePath),
  );

  /// Met à jour le filtre de l'arbre de la fiche du modèle [entryId].
  void setDomainModelFilter(String domainId, String entryId, String query) =>
      _setDomainModelFocus(domainId, entryId, filter: query);

  void _setDomainModelFocus(
    String domainId,
    String entryId, {
    List<String>? attributePath,
    String? filter,
  }) {
    final key = '$domainId/$entryId';
    final current = _domainModelFocus[key];
    final next = (
      attributePath: attributePath ?? current?.attributePath ?? const [],
      filter: filter ?? current?.filter ?? '',
    );
    if (current != null &&
        listEquals(current.attributePath, next.attributePath) &&
        current.filter == next.filter) {
      return;
    }
    _domainModelFocus[key] = next;
    notifyListeners();
  }

  /// Indique si un Undo est disponible sur le glossaire d'entreprise.
  bool get canUndoGlossary => _glossaryUndoStack.isNotEmpty;

  /// Indique si un Redo est disponible sur le glossaire d'entreprise.
  bool get canRedoGlossary => _glossaryRedoStack.isNotEmpty;

  /// Magasin disque du dictionnaire technique global.
  ModelDictionaryStore get modelDictionaryStore => _modelDictionaryStore;

  /// Préférences et règles techniques globales héritées par tous les projets.
  BusinessObjectModelPreferences get modelPreferences => _modelPreferences;

  /// Catalogue partagé des domaines fonctionnels du workspace actif.
  DomainCatalog get domainCatalog => _domainCatalog;

  /// Identifiant du domaine fonctionnel actif dans l'espace Design, s'il
  /// existe toujours dans [domainCatalog], sinon `null`.
  String? get activeDesignDomainId {
    final id = _activeDesignDomainId;
    if (id == null) return null;
    return _domainCatalog.domains.any((d) => d.id == id) ? id : null;
  }

  /// Domaine fonctionnel actif dans l'espace Design (ou premier domaine du
  /// catalogue par défaut).
  FunctionalDomain? get activeDesignDomain {
    final id = activeDesignDomainId;
    if (id != null) {
      return _domainCatalog.domains.where((d) => d.id == id).firstOrNull;
    }
    return _domainCatalog.domains.firstOrNull;
  }

  /// Définit le domaine fonctionnel actif dans l'espace Design.
  void setActiveDesignDomainId(String? domainId) {
    final normalized =
        domainId != null && _domainCatalog.domains.any((d) => d.id == domainId)
        ? domainId
        : null;
    if (_activeDesignDomainId == normalized) return;
    _activeDesignDomainId = normalized;
    notifyListeners();
  }

  /// Retourne l'identifiant du service backend actif dans les vues Design
  /// « Pour le concepteur backend » pour [domainId], ou `null` pour « Domaine global ».
  String? activeDesignBackendServiceIdFor(String? domainId) {
    if (domainId == null) return null;
    final stored = _activeDesignBackendServiceByDomain[domainId];
    if (stored == null) return null;
    final services = _domainCatalog.backendServicesForDomain(domainId);
    return services.any((s) => s.id == stored) ? stored : null;
  }

  /// Définit le service backend actif dans les vues Design pour [domainId]
  /// (`null` pour « Domaine global »).
  void setActiveDesignBackendServiceId(String domainId, String? serviceId) {
    final normalized =
        serviceId != null &&
            _domainCatalog
                .backendServicesForDomain(domainId)
                .any((s) => s.id == serviceId)
        ? serviceId
        : null;
    if (_activeDesignBackendServiceByDomain[domainId] == normalized) return;
    _activeDesignBackendServiceByDomain[domainId] = normalized;
    notifyListeners();
  }

  /// Retourne l'identifiant de l'applicatif frontend actif dans les vues Design
  /// « Pour le concepteur frontend » pour [domainId], ou `null` pour « Tous les fronts ».
  String? activeDesignFrontendServiceIdFor(String? domainId) {
    if (domainId == null) return null;
    final stored = _activeDesignFrontendServiceByDomain[domainId];
    if (stored == null) return null;
    final services = _domainCatalog.frontendServicesForDomain(domainId);
    return services.any((s) => s.id == stored) ? stored : null;
  }

  /// Définit l'applicatif frontend actif dans les vues Design pour [domainId]
  /// (`null` pour « Tous les fronts »).
  void setActiveDesignFrontendServiceId(String domainId, String? serviceId) {
    final normalized =
        serviceId != null &&
            _domainCatalog
                .frontendServicesForDomain(domainId)
                .any((s) => s.id == serviceId)
        ? serviceId
        : null;
    if (_activeDesignFrontendServiceByDomain[domainId] == normalized) return;
    _activeDesignFrontendServiceByDomain[domainId] = normalized;
    notifyListeners();
  }

  /// Magasin disque du catalogue de domaines.
  DomainCatalogStore get domainCatalogStore => _domainCatalogStore;

  /// Indique si un Undo est disponible sur le dictionnaire technique.
  bool get canUndoModelPreferences => _modelPrefsUndoStack.isNotEmpty;

  /// Indique si un Redo est disponible sur le dictionnaire technique.
  bool get canRedoModelPreferences => _modelPrefsRedoStack.isNotEmpty;

  /// Magasin disque de la grille tarifaire TJM d'entreprise.
  EnterpriseRateCardStore get enterpriseRateCardStore =>
      _enterpriseRateCardStore;

  /// Grille tarifaire et abaques TJM d'entreprise partagés entre tous les projets.
  EnterpriseRateCard get enterpriseRateCard => _enterpriseRateCard;

  /// Indique si un Undo est disponible sur la grille tarifaire d'entreprise.
  bool get canUndoEnterpriseRateCard => _rateCardUndoStack.isNotEmpty;

  /// Indique si un Redo est disponible sur la grille tarifaire d'entreprise.
  bool get canRedoEnterpriseRateCard => _rateCardRedoStack.isNotEmpty;

  /// Projet actuellement ouvert, ou `null` sur l'écran d'accueil.
  SpecForgeProject? get project => _project;

  /// Liste des projets sauvegardés disponibles.
  List<SpecProjectSummary> get recentProjects => _recentProjects;

  /// Fournisseur IA actif (`Gemini`, `Claude API` ou `Claude Code CLI`).
  SpecAiProvider get aiProvider => _aiProvider;

  /// Mode de vitesse IA actif.
  VibeAiSpeedMode get speedMode => _speedMode;

  /// Niveau de questionnement actif.
  VibeQuestioningLevel get questioningLevel => _questioningLevel;

  /// Vrai pendant un tour d'appel IA en cours.
  bool get isSending => _isSending;

  /// Vrai lorsqu'une question globale du chat « Question » est en cours de traitement.
  bool get isSendingGlobalQuestion => _isSending && _sendingGlobalQuestion;

  /// Vrai lorsqu'un tour IA de découpage produit (Initiatives & Features) est en cours.
  bool get isSendingPortfolio => _isSending && _sendingPortfolio;

  /// Vrai lorsqu'un tour IA de l'étape « Revue & Audit projet » est en cours.
  bool get isSendingProjectAudit => _isSending && _sendingProjectAudit;

  /// Vrai lorsqu'un tour IA du chat « Règle détaillée » de [ruleId] est en cours.
  bool isSendingBusinessRuleDetail(String ruleId) =>
      _isSending && _sendingRuleDetailId == ruleId;

  /// Étape en cours de génération IA.
  SpecForgeStage? get sendingStage => _sendingStage;

  /// Étape UX en cours de génération IA.
  UxForgeStage? get sendingUxStage => _sendingUxStage;

  /// Vrai lorsqu'un tour IA de l'atelier UX est en cours.
  bool get isSendingUx => _isSending && _sendingUxStage != null;

  /// Étape QA en cours de génération IA.
  QaForgeStage? get sendingQaStage => _sendingQaStage;

  /// Vrai lorsqu'un tour IA de l'atelier QA est en cours.
  bool get isSendingQa => _isSending && _sendingQaStage != null;

  /// Étape FinOps / Coûts en cours de génération IA.
  CostForgeStage? get sendingCostStage => _sendingCostStage;

  /// Vrai lorsqu'un tour IA de l'atelier FinOps / Coûts est en cours.
  bool get isSendingCost => _isSending && _sendingCostStage != null;

  /// Texte streaming reçu jusqu'ici pour le message en cours.
  String? get streamingMessage => _streamingMessage;

  /// Indicateur d'activité streaming (ex. « Rédaction des questions… »).
  String get streamingStatus => _streamingStatus;

  /// Traces d'outils déjà exécutés pendant le tour en streaming courant.
  List<VibeToolTrace> get streamingToolTraces => _streamingToolTraces;

  /// Identifiant d'objet métier ciblé par un outil IA ou l'interface.
  String? get focusedObjectId => _focusedObjectId;

  /// Chemin d'IDs d'attribut focalisé dans l'objet métier courant (vide = objet racine).
  List<String> get focusedAttributePath => _focusedAttributePath;

  /// Filtre texte courant sur les objets métiers et attributs dans « Arbre & Inspecteur ».
  String get businessObjectFilter => _businessObjectFilter;

  /// Identifiant du flux Event Storming focalisé dans l'atelier.
  String? get focusedEventStormFlowId => _focusedEventStormFlowId;

  /// Identifiant de la carte Event Storming focalisée dans le flux courant.
  String? get focusedEventStormNodeId => _focusedEventStormNodeId;

  /// Identifiant du tableau Example Mapping focalisé dans l'atelier.
  String? get focusedExampleStoryId => _focusedExampleStoryId;

  /// Identifiant du parcours utilisateur focalisé dans l'atelier UX.
  String? get focusedJourneyId => _focusedJourneyId;

  /// Identifiant de la route focalisée dans l'atelier UX.
  String? get focusedRouteId => _focusedRouteId;

  /// Identifiant de l'écran focalisé dans l'atelier UX.
  String? get focusedScreenId => _focusedScreenId;

  /// Identifiant du document A4 focalisé dans l'atelier UX.
  String? get focusedDocumentId => _focusedDocumentId;

  /// Zone cardinale focalisée sur l'écran courant dans l'atelier UX.
  UxLayoutZoneName? get focusedScreenZone => _focusedScreenZone;

  /// Portée d'affichage active dans le Wizard UX (`FEAT en cours` ou `Tout le projet`).
  UxWorkspaceScopeMode get uxScopeMode => _uxScopeMode;

  /// Modifie la portée d'affichage du Wizard UX (`FEAT en cours` ↔ `Tout le projet`).
  void setUxScopeMode(UxWorkspaceScopeMode mode) {
    if (_uxScopeMode == mode) return;
    _uxScopeMode = mode;
    notifyListeners();
  }

  /// Projet effectif exposé aux ateliers du Wizard UX selon [uxScopeMode] :
  /// - en mode [UxWorkspaceScopeMode.activeFeature], retourne [project] tel quel ;
  /// - en mode [UxWorkspaceScopeMode.wholeProject], retourne la projection consolidée
  ///   de toutes les features non archivées du projet.
  SpecForgeProject? get effectiveUxProject {
    final current = _project;
    if (current == null) return null;
    return UxProjectAggregator.resolveEffectiveProject(current, _uxScopeMode);
  }

  /// Carte d'appartenance des éléments UX vers leur feature propriétaire selon [uxScopeMode].
  UxProjectOwnershipMap get uxOwnershipMap {
    final current = _project;
    if (current == null) return UxProjectOwnershipMap.empty;
    return UxProjectAggregator.buildOwnershipMap(current, mode: _uxScopeMode);
  }

  /// Projection consolidée de toutes les features non archivées du projet.
  ///
  /// Utilisée pour garantir la perméabilité inter-FEATs (références croisées
  /// objets/routes/règles/personas, audit et aperçu/export `SuperDesigner`),
  /// indépendamment du filtre d'affichage [uxScopeMode].
  SpecForgeProject? get consolidatedUxProject {
    final current = _project;
    if (current == null) return null;
    return UxProjectAggregator.buildWholeProjectProjection(current);
  }

  /// Carte d'appartenance complète des éléments consolidés vers leur feature propriétaire.
  UxProjectOwnershipMap get consolidatedUxOwnershipMap {
    final current = _project;
    if (current == null) return UxProjectOwnershipMap.empty;
    return UxProjectAggregator.buildOwnershipMap(
      current,
      mode: UxWorkspaceScopeMode.wholeProject,
    );
  }

  /// Met à jour la sélection courante dans l'atelier UX (parcours, route, écran, document et/ou zone).
  void focusUxItem({
    String? journeyId,
    String? routeId,
    String? screenId,
    String? documentId,
    UxLayoutZoneName? zone,
  }) {
    if (_focusedJourneyId == journeyId &&
        _focusedRouteId == routeId &&
        _focusedScreenId == screenId &&
        _focusedDocumentId == documentId &&
        _focusedScreenZone == zone) {
      return;
    }
    _focusedJourneyId = journeyId;
    _focusedRouteId = routeId;
    _focusedScreenId = screenId;
    _focusedDocumentId = documentId;
    _focusedScreenZone = zone;
    notifyListeners();
  }

  /// Identifiant de la fixture focalisée dans l'atelier QA.
  String? get focusedFixtureId => _focusedFixtureId;

  /// Identifiant de la feature Gherkin focalisée dans l'atelier QA.
  String? get focusedFeatureId => _focusedFeatureId;

  /// Identifiant du scénario Gherkin focalisé dans l'atelier QA.
  String? get focusedScenarioId => _focusedScenarioId;

  /// Identifiant de la suite TDD focalisée dans l'atelier QA.
  String? get focusedTddSuiteId => _focusedTddSuiteId;

  /// Met à jour la sélection courante dans l'atelier QA (fixture, feature, scénario et/ou suite TDD).
  void focusQaItem({
    String? fixtureId,
    String? featureId,
    String? scenarioId,
    String? tddSuiteId,
  }) {
    if (_focusedFixtureId == fixtureId &&
        _focusedFeatureId == featureId &&
        _focusedScenarioId == scenarioId &&
        _focusedTddSuiteId == tddSuiteId) {
      return;
    }
    _focusedFixtureId = fixtureId;
    _focusedFeatureId = featureId;
    _focusedScenarioId = scenarioId;
    _focusedTddSuiteId = tddSuiteId;
    notifyListeners();
  }

  /// Identifiant du profil TJM focalisé dans l'atelier Coûts.
  String? get focusedCostProfileId => _focusedCostProfileId;

  /// Identifiant du lot WBS focalisé dans l'atelier Coûts.
  String? get focusedWbsItemId => _focusedWbsItemId;

  /// Identifiant du poste Run OPEX focalisé dans l'atelier Coûts.
  String? get focusedRunItemId => _focusedRunItemId;

  /// Identifiant du risque budgétaire focalisé dans l'atelier Coûts.
  String? get focusedRiskItemId => _focusedRiskItemId;

  /// Met à jour la sélection courante dans l'atelier FinOps / Coûts.
  void focusCostItem({
    String? profileId,
    String? wbsItemId,
    String? runItemId,
    String? riskItemId,
  }) {
    if (_focusedCostProfileId == profileId &&
        _focusedWbsItemId == wbsItemId &&
        _focusedRunItemId == runItemId &&
        _focusedRiskItemId == riskItemId) {
      return;
    }
    _focusedCostProfileId = profileId;
    _focusedWbsItemId = wbsItemId;
    _focusedRunItemId = runItemId;
    _focusedRiskItemId = riskItemId;
    notifyListeners();
  }

  /// Identifiant de la fiche ADR actuellement sélectionnée dans l'atelier ADR.
  String? get focusedAdrId => _focusedAdrId;

  /// Filtre de portée actif dans l'atelier ADR (`null` = tous les scopes).
  AdrScope? get focusedAdrScope => _focusedAdrScope;

  /// Identifiant du domaine ciblé dans le filtre de l'atelier ADR.
  String? get focusedAdrDomainId => _focusedAdrDomainId;

  /// Filtre de nature actif dans l'atelier ADR (`null` = toutes natures).
  AdrKind? get focusedAdrKind => _focusedAdrKind;

  /// Filtre de statut actif dans l'atelier ADR (`null` = tous statuts).
  AdrStatus? get focusedAdrStatus => _focusedAdrStatus;

  /// Filtre de catégorie actif dans l'atelier ADR (`null` = toutes catégories).
  AdrCategory? get focusedAdrCategory => _focusedAdrCategory;

  /// Recherche texte active dans l'atelier ADR.
  String get focusedAdrSearchQuery => _focusedAdrSearchQuery;

  /// Compteur incrémenté lorsqu'un outil IA (`focus_adr`) pilote la sélection UI ADR.
  int get adrFocusRevision => _adrFocusRevision;

  /// Instantané complet du scope de sélection actif dans l'atelier ADR.
  AdrFocusSnapshot get adrFocusSnapshot => AdrFocusSnapshot(
    focusedAdrId: _focusedAdrId,
    activeScopeFilter: _focusedAdrScope,
    focusedDomainId: _focusedAdrDomainId,
    activeKindFilter: _focusedAdrKind,
    activeStatusFilter: _focusedAdrStatus,
    activeCategoryFilter: _focusedAdrCategory,
    activeSearchQuery: _focusedAdrSearchQuery,
  );

  /// Met à jour la fiche ADR sélectionnée et/ou les filtres de scope de l'atelier ADR.
  void focusAdr({
    String? adrId,
    bool updateAdrId = false,
    AdrScope? scope,
    bool updateScope = false,
    String? domainId,
    bool updateDomainId = false,
    AdrKind? kind,
    bool updateKind = false,
    AdrStatus? status,
    bool updateStatus = false,
    AdrCategory? category,
    bool updateCategory = false,
    String? searchQuery,
    bool updateSearchQuery = false,
    bool fromAiTool = false,
    bool notify = true,
  }) {
    final nextAdrId = updateAdrId ? adrId : (adrId ?? _focusedAdrId);
    final nextScope = updateScope ? scope : _focusedAdrScope;
    final nextDomainId = updateDomainId ? domainId : _focusedAdrDomainId;
    final nextKind = updateKind ? kind : _focusedAdrKind;
    final nextStatus = updateStatus ? status : _focusedAdrStatus;
    final nextCategory = updateCategory ? category : _focusedAdrCategory;
    final nextQuery = updateSearchQuery
        ? (searchQuery ?? '')
        : _focusedAdrSearchQuery;

    final changed =
        _focusedAdrId != nextAdrId ||
        _focusedAdrScope != nextScope ||
        _focusedAdrDomainId != nextDomainId ||
        _focusedAdrKind != nextKind ||
        _focusedAdrStatus != nextStatus ||
        _focusedAdrCategory != nextCategory ||
        _focusedAdrSearchQuery != nextQuery ||
        fromAiTool;
    if (!changed) return;

    _focusedAdrId = nextAdrId;
    _focusedAdrScope = nextScope;
    _focusedAdrDomainId = nextDomainId;
    _focusedAdrKind = nextKind;
    _focusedAdrStatus = nextStatus;
    _focusedAdrCategory = nextCategory;
    _focusedAdrSearchQuery = nextQuery;
    if (fromAiTool) {
      _adrFocusRevision++;
    }
    if (notify) {
      notifyListeners();
    }
  }

  /// Révision incrémentée à chaque changement de focus Context Map déclenché par un outil IA.
  int get contextMapFocusRevision => _contextMapFocusRevision;

  /// Instantané complet du focus et des filtres actifs dans l'atelier Context Map.
  ContextMapFocusSnapshot get contextMapFocusSnapshot =>
      ContextMapFocusSnapshot(
        stageName: _focusedContextMapStageName,
        focusedDomainId: _focusedContextMapDomainId,
        selectedBoundedContextId: _focusedContextMapBoundedContextId,
        strategicTypeFilter: _focusedContextMapStrategicType,
        searchQuery: _focusedContextMapSearchQuery,
      );

  /// Met à jour l'étape, le Bounded Context sélectionné et/ou les filtres de l'atelier Context Map.
  void focusContextMap({
    String? stageName,
    String? domainId,
    bool updateDomainId = false,
    String? boundedContextId,
    bool updateBoundedContextId = false,
    CapabilityStrategicType? strategicType,
    bool updateStrategicType = false,
    String? searchQuery,
    bool updateSearchQuery = false,
    bool fromAiTool = false,
    bool notify = true,
  }) {
    final nextStage = stageName ?? _focusedContextMapStageName;
    final nextDomainId = updateDomainId ? domainId : _focusedContextMapDomainId;
    final nextBcId = updateBoundedContextId
        ? boundedContextId
        : _focusedContextMapBoundedContextId;
    final nextStrategic = updateStrategicType
        ? strategicType
        : _focusedContextMapStrategicType;
    final nextQuery = updateSearchQuery
        ? (searchQuery ?? '')
        : _focusedContextMapSearchQuery;

    final changed =
        _focusedContextMapStageName != nextStage ||
        _focusedContextMapDomainId != nextDomainId ||
        _focusedContextMapBoundedContextId != nextBcId ||
        _focusedContextMapStrategicType != nextStrategic ||
        _focusedContextMapSearchQuery != nextQuery ||
        fromAiTool;
    if (!changed) return;

    _focusedContextMapStageName = nextStage;
    _focusedContextMapDomainId = nextDomainId;
    _focusedContextMapBoundedContextId = nextBcId;
    _focusedContextMapStrategicType = nextStrategic;
    _focusedContextMapSearchQuery = nextQuery;
    if (fromAiTool) {
      _contextMapFocusRevision++;
    }
    if (notify) {
      notifyListeners();
    }
  }

  /// Met à jour l'objet métier focalisé dans l'atelier (en réinitialisant l'attribut).
  void focusBusinessObject(String? objectId) =>
      focusBusinessSelection(objectId: objectId);

  /// Met à jour la sélection courante (objet métier + éventuel chemin d'attribut).
  void focusBusinessSelection({
    String? objectId,
    List<String> attributePath = const <String>[],
  }) {
    final normalizedPath = List<String>.unmodifiable(attributePath);
    if (_focusedObjectId == objectId &&
        listEquals(_focusedAttributePath, normalizedPath)) {
      return;
    }
    _focusedObjectId = objectId;
    _focusedAttributePath = normalizedPath;
    notifyListeners();
  }

  /// Met à jour le filtre recherche sur les objets métiers et attributs.
  void setBusinessObjectFilter(String query) {
    if (_businessObjectFilter == query) return;
    _businessObjectFilter = query;
    notifyListeners();
  }

  /// Met à jour le flux Event Storming sélectionné dans l'atelier.
  void focusEventStormFlow(String? flowId) =>
      focusEventStormSelection(flowId: flowId);

  /// Met à jour le flux et/ou la carte Event Storming sélectionnés dans l'atelier.
  void focusEventStormSelection({String? flowId, String? nodeId}) {
    if (_focusedEventStormFlowId == flowId &&
        _focusedEventStormNodeId == nodeId) {
      return;
    }
    _focusedEventStormFlowId = flowId;
    _focusedEventStormNodeId = nodeId;
    notifyListeners();
  }

  /// Met à jour le tableau Example Mapping sélectionné dans l'atelier.
  void focusExampleStory(String? storyId) {
    if (_focusedExampleStoryId == storyId) return;
    _focusedExampleStoryId = storyId;
    notifyListeners();
  }

  /// Largeur mémorisée (en pixels logiques) du panneau identifié par [key],
  /// ou `null` si la largeur par défaut s'applique.
  double? panelWidth(String key) => _panelWidths[key];

  /// Met à jour en mémoire la largeur du panneau [key] et la persiste si [persist] vaut `true`.
  void setPanelWidth(
    String key,
    double width, {
    bool persist = false,
    bool notify = false,
  }) {
    if (!width.isFinite || width <= 0) return;
    if (_panelWidths[key] == width && !persist) return;
    _panelWidths[key] = width;
    if (notify) notifyListeners();
    if (persist) {
      unawaited(persistPanelWidths());
    }
  }

  /// Persiste l'ensemble des largeurs personnalisées de panneaux dans [SpecWorkspaceStore].
  Future<void> persistPanelWidths() =>
      _workspaceStore.savePanelWidths(Map<String, double>.from(_panelWidths));

  /// Réinitialise la largeur mémorisée du panneau [key] et persiste la suppression.
  Future<void> clearPanelWidth(String key, {bool notify = false}) async {
    final removed = _panelWidths.remove(key) != null;
    if (notify && removed) notifyListeners();
    await persistPanelWidths();
  }

  /// Dernière erreur rencontrée, le cas échéant.
  String? get lastError => _lastError;

  /// Vrai lorsqu'une sauvegarde disque est en cours.
  bool get isSaving => _isSaving;

  /// Indique si un retour arrière Undo est disponible.
  bool get canUndo => _undoStack.isNotEmpty;

  /// Indique si un rétablissement Redo est disponible.
  bool get canRedo => _redoStack.isNotEmpty;

  /// Charge la liste des projets récents, les référentiels globaux et restaure optionnellement le dernier projet actif.
  Future<void> initialize({bool restoreLastProject = true}) async {
    await _loadPanelWidths();
    if (!_hasCustomStores) {
      var targetDir = await _workspaceStore.resolveInitialWorkspaceDirectory();
      try {
        _workspaceMetadata = await _workspaceStore.openWorkspace(targetDir);
      } on NonEmptyNonWorkspaceException {
        targetDir = _workspaceStore.effectiveFallbackRootDirectory;
        _workspaceMetadata = await _workspaceStore.openWorkspace(
          targetDir,
          initializeNonEmpty: true,
        );
      }
      _bindStoresForDirectory(targetDir);
      _recentWorkspaces = await _workspaceStore.listRecentWorkspaces();
    }
    await _loadWorkspaceState(restoreLastProject: restoreLastProject);
  }

  /// Ouvre un dossier Workspace Git différent et recharge tous les projets et référentiels.
  Future<void> switchWorkspace(
    Directory directory, {
    bool initializeNonEmpty = false,
    String? defaultName,
    bool restoreLastProject = true,
  }) async {
    if (_isSending) {
      throw StateError(
        'Impossible de changer de workspace pendant une génération IA en cours.',
      );
    }
    final metadata = await _workspaceStore.openWorkspace(
      directory,
      initializeNonEmpty: initializeNonEmpty,
      defaultName: defaultName,
    );
    _resetInMemoryState();
    _workspaceMetadata = metadata;
    _bindStoresForDirectory(directory);
    _recentWorkspaces = await _workspaceStore.listRecentWorkspaces();
    await _loadWorkspaceState(restoreLastProject: restoreLastProject);
  }

  /// Crée ou réinitialise un nouveau dossier Workspace Git nommé [name] et l'active.
  Future<void> createWorkspace(
    Directory directory, {
    required String name,
    bool allowNonEmpty = true,
    bool restoreLastProject = true,
  }) async {
    if (_isSending) {
      throw StateError(
        'Impossible de créer un workspace pendant une génération IA en cours.',
      );
    }
    final metadata = await _workspaceStore.createWorkspace(
      directory,
      name: name,
      allowNonEmpty: allowNonEmpty,
    );
    _resetInMemoryState();
    _workspaceMetadata = metadata;
    _bindStoresForDirectory(directory);
    _recentWorkspaces = await _workspaceStore.listRecentWorkspaces();
    await _loadWorkspaceState(restoreLastProject: restoreLastProject);
  }

  /// Rafraîchit la liste locale des workspaces récents.
  Future<void> refreshRecentWorkspaces() async {
    _recentWorkspaces = await _workspaceStore.listRecentWorkspaces();
    notifyListeners();
  }

  /// Recharge depuis le disque l'ensemble du workspace actif (projets, glossaire,
  /// dictionnaire, domaines, grille tarifaire, ADR et métadonnées).
  ///
  /// À appeler après une opération Git modifiant les fichiers sur disque
  /// (`pull`, changement de branche, annulation de modifications, etc.).
  Future<void> reloadWorkspace({bool restoreLastProject = true}) async {
    if (_isSending) {
      throw StateError(
        'Impossible de recharger le workspace pendant une génération IA en cours.',
      );
    }
    if (_isSaving) {
      throw StateError(
        'Impossible de recharger le workspace pendant une sauvegarde en cours.',
      );
    }
    final previousProjectId = _project?.id;
    final dir = workspaceDirectory;
    final metaFile = SpecWorkspaceStore.metadataFileFor(dir);
    if (await metaFile.exists()) {
      try {
        final decoded = jsonDecode(await metaFile.readAsString());
        _workspaceMetadata = SpecWorkspaceMetadata.fromJson(decoded);
      } catch (_) {
        // Conserve les métadonnées existantes si workspace.json est illisible.
      }
    }
    _resetInMemoryState();
    if (!_hasCustomStores) {
      _bindStoresForDirectory(dir);
    }
    await _loadWorkspaceState(restoreLastProject: false);
    if (previousProjectId != null) {
      final reloaded = await _store.loadProject(previousProjectId);
      if (reloaded != null) {
        _project = reloaded;
        notifyListeners();
        return;
      }
    }
    if (restoreLastProject) {
      final lastId = await _store.getLastActiveProjectId();
      if (lastId != null) {
        final loaded = await _store.loadProject(lastId);
        if (loaded != null) {
          _project = loaded;
          notifyListeners();
        }
      }
    }
  }

  /// Génère une proposition de message de commit Git (format Conventional Commits)
  /// à partir du résumé [statusSummary] (`git status --short`) et d'un extrait de diff [diffExcerpt].
  Future<String> suggestGitCommitMessage({
    required String statusSummary,
    required String diffExcerpt,
  }) async {
    final trimmedStatus = statusSummary.trim();
    final trimmedDiff = diffExcerpt.trim();
    if (trimmedStatus.isEmpty && trimmedDiff.isEmpty) {
      throw StateError(
        'Aucune modification détectée pour générer un message de commit.',
      );
    }
    final workspaceLabel =
        _workspaceMetadata?.name ??
        SpecStorageIo.fileNameOf(workspaceDirectory.path);
    final prompt = StringBuffer()
      ..writeln('Workspace SuperSpecForge : $workspaceLabel')
      ..writeln()
      ..writeln('Fichiers modifiés (`git status --short`) :')
      ..writeln(trimmedStatus.isEmpty ? '(aucun)' : trimmedStatus)
      ..writeln();
    if (trimmedDiff.isNotEmpty) {
      prompt
        ..writeln('Détails du diff :')
        ..writeln(trimmedDiff);
    }

    const systemInstruction =
        'Tu es un assistant Git concis pour un workspace SuperSpecForge. '
        'Propose UNIQUEMENT le message de commit final en français au format Conventional Commits '
        '(ex. "feat(specs): ajouter le domaine facturation", "docs(adr): documenter le choix event-driven", "chore(workspace): mettre à jour le glossaire"). '
        'Règles strictes : '
        '1) Première ligne <= 72 caractères, impératif, claire et spécifique aux changements réels. '
        '2) Corps optionnel de 2 à 4 puces courtes uniquement si plusieurs domaines/projets sont touchés. '
        '3) Aucune balise Markdown (pas de ```), aucune phrase d’introduction ni d’explication autour.';

    final stream = _aiService.streamTurn(
      stage: SpecForgeStage.vision,
      prompt: prompt.toString(),
      speedMode: _speedMode == VibeAiSpeedMode.reasoning
          ? VibeAiSpeedMode.fast
          : _speedMode,
      enforceJsonResponse: false,
      systemInstructionOverride: systemInstruction,
      staticGuideOverride: '',
    );

    var accumulated = '';
    await for (final event in stream) {
      if (event.accumulatedText.isNotEmpty) {
        accumulated = event.accumulatedText;
      } else if (event.deltaText.isNotEmpty) {
        accumulated += event.deltaText;
      }
    }

    var cleaned = accumulated.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```[a-zA-Z0-9_-]*\r?\n?'), '')
          .replaceFirst(RegExp(r'\r?\n?```$'), '')
          .trim();
    }
    if (cleaned.length >= 2 &&
        ((cleaned.startsWith('"') && cleaned.endsWith('"')) ||
            (cleaned.startsWith('«') && cleaned.endsWith('»')))) {
      cleaned = cleaned.substring(1, cleaned.length - 1).trim();
    }
    return cleaned;
  }

  void _bindStoresForDirectory(Directory directory) {
    _store = SpecProjectStore(directory);
    _glossaryStore = CompanyGlossaryStore(directory);
    _modelDictionaryStore = ModelDictionaryStore(directory);
    _domainCatalogStore = DomainCatalogStore(directory);
    _enterpriseRateCardStore = EnterpriseRateCardStore(directory);
    _adrStore = AdrCatalogStore(directory);
    _runCatalogStore = RunCatalogStore(directory);
  }

  void _clearProjectFocusState() {
    _focusedObjectId = null;
    _focusedAttributePath = const <String>[];
    _businessObjectFilter = '';
    _focusedEventStormFlowId = null;
    _focusedEventStormNodeId = null;
    _focusedExampleStoryId = null;
    _focusedJourneyId = null;
    _focusedRouteId = null;
    _focusedScreenId = null;
    _focusedDocumentId = null;
    _focusedScreenZone = null;
    _focusedFixtureId = null;
    _focusedFeatureId = null;
    _focusedScenarioId = null;
    _focusedTddSuiteId = null;
    _focusedCostProfileId = null;
    _focusedWbsItemId = null;
    _focusedRunItemId = null;
    _focusedRiskItemId = null;
    _lastSentAiContexts.removeWhere(
      (key, _) =>
          key == 'global' ||
          key == 'portfolio' ||
          key.startsWith('spec:') ||
          key.startsWith('ux:') ||
          key.startsWith('qa:') ||
          key.startsWith('cost:'),
    );
  }

  void _resetInMemoryState() {
    _project = null;
    _recentProjects = const <SpecProjectSummary>[];
    _workspaceProjectsCache.clear();
    _undoStack.clear();
    _redoStack.clear();
    _companyGlossary = CompanyGlossary.empty;
    _glossaryChatMessages = const <SpecChatMessage>[];
    _glossaryUndoStack.clear();
    _glossaryRedoStack.clear();
    _modelPreferences = BusinessObjectModelPreferences.defaults;
    _enterpriseRateCard = EnterpriseRateCard.defaults;
    _domainCatalog = DomainCatalog.empty;
    _adrCatalog = AdrCatalog.empty;
    _runCatalog = RunCatalog.empty;
    _adrChatMessages = const <SpecChatMessage>[];
    _runChatMessages = const <SpecChatMessage>[];
    _projectSearchChatMessages = const <SpecChatMessage>[];
    _projectSearchFilters = ProjectSearchFilterState.initial;
    _projectSearchFilterRevision = 0;
    _projectSearchOpenRevision = 0;
    _portfolioAiUpdateRevision = 0;
    _projectSearchOpenRequest = null;
    _lastRunAiAffectedTaskId = null;
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _focusedAdrId = null;
    _focusedAdrScope = null;
    _focusedAdrDomainId = null;
    _focusedAdrKind = null;
    _focusedAdrStatus = null;
    _focusedAdrCategory = null;
    _focusedAdrSearchQuery = '';
    _adrFocusRevision = 0;
    _activeDesignDomainId = null;
    _activeDesignBackendServiceByDomain.clear();
    _activeDesignFrontendServiceByDomain.clear();
    _modelPrefsUndoStack.clear();
    _modelPrefsRedoStack.clear();
    _rateCardUndoStack.clear();
    _rateCardRedoStack.clear();
    _clearProjectFocusState();
    _lastSentAiContexts.clear();
    _domainModelFocus.clear();
    _domainLayerActiveTab.clear();
    _sendingDomainLayerKey = null;
    _useCaseActiveTab.clear();
    _pureJsPreviewCache.clear();
    _sendingUseCaseDomainId = null;
    _systemsServicesActiveFilter.clear();
    _sendingSystemsServicesDomainId = null;
    _sendingSystemCapabilitiesKey = null;
    _sendingValueObjectsKey = null;
    _sendingFrontendDesignKey = null;
    _sendingPortfolio = false;
    _sendingProjectAudit = false;
    _sendingAdr = false;
    _sendingArchitectureChat = false;
    _sendingRun = false;
    _sendingProjectSearch = false;
    _sendingRuleDetailId = null;
    _lastError = null;
  }

  Future<void> _loadPanelWidths() async {
    final loaded = await _workspaceStore.loadPanelWidths();
    if (loaded.isEmpty) return;
    for (final entry in loaded.entries) {
      _panelWidths.putIfAbsent(entry.key, () => entry.value);
    }
  }

  Future<void> _loadWorkspaceState({required bool restoreLastProject}) async {
    _recentProjects = await _store.listProjects();
    try {
      _companyGlossary = await _glossaryStore.loadGlossary();
      _glossaryChatMessages = await _glossaryStore.loadChatMessages();
    } catch (_) {
      _companyGlossary = CompanyGlossary.empty;
      _glossaryChatMessages = const <SpecChatMessage>[];
    }
    try {
      _modelPreferences = await _modelDictionaryStore.load();
    } catch (_) {
      _modelPreferences = BusinessObjectModelPreferences.defaults;
    }
    try {
      _enterpriseRateCard = await _enterpriseRateCardStore.load();
    } catch (_) {
      _enterpriseRateCard = EnterpriseRateCard.defaults;
    }
    _domainCatalog = await _domainCatalogStore.load();
    if (restoreLastProject) {
      final lastId = await _store.getLastActiveProjectId();
      if (lastId != null) {
        final loaded = await _store.loadProject(lastId);
        if (loaded != null) {
          _project = loaded;
        }
      }
    }
    notifyListeners();
    try {
      _adrCatalog = await _adrStore.loadCatalog();
      _adrChatMessages = await _adrStore.loadChatMessages();
      if (!_adrCatalog.isEmpty || _adrChatMessages.isNotEmpty) {
        notifyListeners();
      }
    } catch (_) {
      _adrCatalog = AdrCatalog.empty;
      _adrChatMessages = const <SpecChatMessage>[];
    }
    try {
      _runCatalog = await _runCatalogStore.loadCatalog();
      _runChatMessages = await _runCatalogStore.loadChatMessages();
      if (!_runCatalog.isEmpty || _runChatMessages.isNotEmpty) {
        notifyListeners();
      }
    } catch (_) {
      _runCatalog = RunCatalog.empty;
      _runChatMessages = const <SpecChatMessage>[];
    }
  }

  /// Valide, persiste et publie le catalogue [updated].
  Future<void> updateDomainCatalog(DomainCatalog updated) async {
    updated.validate();
    if (_domainCatalog == updated) return;
    for (final environment in _domainCatalog.environments.where(
      (item) => item.status == LogicalEnvironmentStatus.archived,
    )) {
      final previousEntries = _configurationSnapshot(
        _domainCatalog,
        environment.id,
      );
      final nextEntries = _configurationSnapshot(updated, environment.id);
      if (previousEntries != nextEntries) {
        throw StateError(
          'L’environnement ${environment.environmentCode} est archivé et ses configurations sont en lecture seule.',
        );
      }
    }
    await _domainCatalogStore.save(updated);
    _domainCatalog = updated;
    if (_activeDesignDomainId != null &&
        !updated.domains.any((d) => d.id == _activeDesignDomainId)) {
      _activeDesignDomainId = null;
    }
    notifyListeners();
  }

  /// Met à jour la configuration du pont Build › Front NoCode d'un domaine.
  Future<void> updateDomainFrontNoCodeBridge(
    String domainId,
    FrontNoCodeBridgeConfig config,
  ) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    config.validate();
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(frontNoCodeBridge: config)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Met à jour le document de contrats sans modifier les autres domaines.
  Future<void> updateDomainContracts(
    String domainId,
    DomainContracts document,
  ) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(contracts: document)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Met à jour le document des points d'entrée entrants d'un domaine.
  Future<void> updateDomainInboundEndpoints(
    String domainId,
    DomainInboundEndpoints document,
  ) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(inboundEndpoints: document)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Met à jour le document de mapping sortant (ACL) d'un domaine.
  Future<void> updateDomainOutboundMappings(
    String domainId,
    DomainOutboundMappings document,
  ) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(outboundMappings: document)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Crée rapidement un système ou une application externe dans « Systèmes & Services »
  /// rattaché à [domainId] et consigne l'événement d'audit associé.
  Future<Microservice> createDomainSystemService({
    required String domainId,
    required String serviceCode,
    required String name,
    DomainSystemKind kind = DomainSystemKind.externalApp,
    String vendor = '',
    String description = '',
  }) async {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final trimmedCode = serviceCode.trim();
    if (_domainCatalog.microservices.any(
      (s) => s.domainId == domainId && s.serviceCode == trimmedCode,
    )) {
      throw const FormatException(
        'Ce code de système existe déjà dans ce domaine.',
      );
    }
    final service = Microservice(
      id: 'service_${shortid.generate()}',
      domainId: domainId,
      serviceCode: trimmedCode,
      name: name.trim(),
      kind: kind,
      vendor: vendor.trim(),
      description: description.trim(),
    );
    service.validate();
    final now = DateTime.now().toUtc();
    final audit = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: now,
      actorUsername: 'local-user',
      domainId: domainId,
      targetKey: service.serviceCode,
      actionType: DomainAuditAction.create,
      details: 'Système « ${service.name} » (${service.kind.shortLabel}) créé.',
    );
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        microservices: [..._domainCatalog.microservices, service],
        auditLog: [..._domainCatalog.auditLog, audit],
        updatedAt: now,
      ),
    );
    return service;
  }

  /// Crée et persiste un nouveau [FunctionalDomain] dans le catalogue actif.
  Future<FunctionalDomain> createFunctionalDomain({
    required String domainCode,
    required String name,
    String description = '',
    bool isActive = true,
    String? techStackId,
    bool assignDefaultTechStack = true,
  }) async {
    final trimmedCode = domainCode.trim();
    if (_domainCatalog.domains.any((d) => d.domainCode == trimmedCode)) {
      throw const FormatException('Ce code de domaine existe déjà.');
    }
    final resolvedStackId = techStackId?.trim().isNotEmpty == true
        ? techStackId!.trim()
        : (assignDefaultTechStack
              ? _domainCatalog.techStacks.firstOrNull?.id
              : null);
    final domain = FunctionalDomain(
      id: 'domain_${shortid.generate()}',
      domainCode: trimmedCode,
      name: name.trim(),
      description: description.trim(),
      isActive: isActive,
      techStackId: resolvedStackId,
    );
    domain.validate();
    final now = DateTime.now().toUtc();
    final event = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: now,
      actorUsername: 'local-user',
      domainId: domain.id,
      actionType: DomainAuditAction.create,
      details: 'Domaine créé.',
    );
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [..._domainCatalog.domains, domain],
        auditLog: [..._domainCatalog.auditLog, event],
        updatedAt: now,
      ),
    );
    return domain;
  }

  /// Promeut une sélection d'objets métiers du projet courant vers les domaines
  /// fonctionnels choisis de l'espace Design et persiste le catalogue mis à jour.
  ///
  /// Lorsque [ruleIdsByObjectId] est fourni, met aussi à jour les liaisons
  /// `targetObjectIds` des règles de gestion dans la Spec de façon atomique
  /// avant d'exécuter la promotion vers Design.
  Future<PromotionExecutionResult> promoteBusinessObjectsToDesign(
    List<ObjectPromotionChoice> choices, {
    Map<String, Set<String>>? ruleIdsByObjectId,
  }) async {
    final currentProject = _project;
    if (currentProject == null) {
      throw StateError('Aucun projet actif pour la promotion.');
    }
    final effectiveProject = ruleIdsByObjectId == null || ruleIdsByObjectId.isEmpty
        ? currentProject
        : _applyRuleLinksToProject(currentProject, ruleIdsByObjectId);
    final result = SpecDesignPromoter.promote(
      project: effectiveProject,
      catalog: _domainCatalog,
      choices: choices,
      modelPreferences: _modelPreferences,
    );
    var nextCatalog = result.updatedCatalog;
    final changedDomainIds = {
      for (final s in result.domainSummaries)
        if (s.hasChanges) s.domainId,
    };
    if (changedDomainIds.isNotEmpty &&
        nextCatalog.domains.any(
          (d) =>
              changedDomainIds.contains(d.id) &&
              d.acknowledgedSpecDriftSignature != null,
        )) {
      nextCatalog = nextCatalog.copyWith(
        domains: [
          for (final d in nextCatalog.domains)
            changedDomainIds.contains(d.id) &&
                    d.acknowledgedSpecDriftSignature != null
                ? d.copyWith(clearAcknowledgedSpecDriftSignature: true)
                : d,
        ],
      );
    }
    if (effectiveProject != currentProject) {
      await updateProject(effectiveProject);
    }
    if (nextCatalog != _domainCatalog) {
      await updateDomainCatalog(nextCatalog);
    }
    return result;
  }

  static SpecForgeProject _applyRuleLinksToProject(
    SpecForgeProject project,
    Map<String, Set<String>> ruleIdsByObjectId,
  ) {
    final objectsById = <String, BusinessObjectSpec>{
      for (final obj in project.businessObjects) obj.id: obj,
    };
    var anyChanged = false;
    final nextRules = <BusinessRuleSpec>[];
    for (final rule in project.businessRules) {
      var nextTargets = List<String>.from(rule.targetObjectIds);
      var ruleChanged = false;
      for (final entry in ruleIdsByObjectId.entries) {
        final obj = objectsById[entry.key];
        if (obj == null) continue;
        final objIdLower = obj.id.trim().toLowerCase();
        final techLower = obj.technicalName.trim().toLowerCase();
        final nameLower = obj.name.trim().toLowerCase();
        bool matchesObj(String raw) {
          final norm = raw.trim().toLowerCase();
          return norm.isNotEmpty &&
              (norm == objIdLower || norm == techLower || norm == nameLower);
        }

        final shouldLink = entry.value.contains(rule.id);
        final currentlyLinked = nextTargets.any(matchesObj);
        if (shouldLink && !currentlyLinked) {
          nextTargets.add(obj.id);
          ruleChanged = true;
        } else if (!shouldLink && currentlyLinked) {
          nextTargets = nextTargets.where((t) => !matchesObj(t)).toList();
          ruleChanged = true;
        }
      }
      if (ruleChanged) {
        anyChanged = true;
        nextRules.add(rule.copyWith(targetObjectIds: nextTargets));
      } else {
        nextRules.add(rule);
      }
    }
    return anyChanged ? project.copyWith(businessRules: nextRules) : project;
  }

  /// Mémorise (ou efface si [signature] est nul/vide) de manière persistante
  /// l'acquittement de la dérive Spec ↔ Design sur le domaine [domainId].
  Future<void> acknowledgeDomainSpecDrift(
    String domainId,
    String? signature,
  ) async {
    final normalized = signature?.trim();
    final nextValue = (normalized == null || normalized.isEmpty)
        ? null
        : normalized;
    var changed = false;
    final nextDomains = <FunctionalDomain>[
      for (final domain in _domainCatalog.domains)
        if (domain.id == domainId)
          (() {
            if (domain.acknowledgedSpecDriftSignature == nextValue) {
              return domain;
            }
            changed = true;
            return nextValue == null
                ? domain.copyWith(clearAcknowledgedSpecDriftSignature: true)
                : domain.copyWith(acknowledgedSpecDriftSignature: nextValue);
          })()
        else
          domain,
    ];
    if (!changed) return;
    await updateDomainCatalog(_domainCatalog.copyWith(domains: nextDomains));
  }

  /// Simule sans effet de bord la synchronisation d'une sélection d'objets métiers
  /// (depuis d'autres Features ou un domaine Design) dans la Feature active.
  List<FeatureObjectSyncPreview> previewBusinessObjectSyncIntoActiveFeature(
    List<FeatureObjectSyncChoice> choices,
  ) {
    final currentProject = _project;
    if (currentProject == null) {
      throw StateError('Aucun projet actif pour l’aperçu de synchronisation.');
    }
    return FeatureObjectSyncEngine.previewSync(
      project: currentProject,
      catalog: _domainCatalog,
      modelPreferences: _modelPreferences,
      choices: choices,
    );
  }

  /// Synchronise une sélection d'objets métiers (depuis d'autres Features du
  /// portefeuille ou depuis un domaine Design) dans la Feature active, enregistre
  /// un point d'annulation Undo/Redo et persiste le projet mis à jour.
  Future<FeatureObjectSyncResult> syncBusinessObjectsIntoActiveFeature(
    List<FeatureObjectSyncChoice> choices,
  ) async {
    final currentProject = _project;
    if (currentProject == null) {
      throw StateError('Aucun projet actif pour la synchronisation.');
    }
    final result = FeatureObjectSyncEngine.executeSync(
      project: currentProject,
      catalog: _domainCatalog,
      modelPreferences: _modelPreferences,
      choices: choices,
    );
    if (result.hasChanges) {
      await updateProject(result.updatedProject);
    }
    return result;
  }

  DomainContracts? _domainContractsOf(String domainId) => _domainCatalog.domains
      .where((domain) => domain.id == domainId)
      .firstOrNull
      ?.contracts;

  /// Enregistre le détail (attributs) d'un modèle du domaine [domainId] ;
  /// [object] porte l'ID de l'entrée du catalogue.
  Future<void> updateDomainModelObject(
    String domainId,
    BusinessObjectSpec object,
  ) {
    final contracts = _domainContractsOf(domainId);
    if (contracts == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    return updateDomainContracts(
      domainId,
      contracts.withModel(object.id, object: object),
    );
  }

  /// Enregistre la spécification de la couche Domain (Architecture Hexagonale)
  /// de l'entrée [entryId] du domaine [domainId].
  Future<void> updateDomainModelLayer(
    String domainId,
    String entryId,
    HexagonalDomainLayerSpec layer,
  ) {
    final contracts = _domainContractsOf(domainId);
    if (contracts == null || contracts.entryById(entryId) == null) {
      throw StateError('Le modèle sélectionné n’existe plus.');
    }
    return updateDomainContracts(
      domainId,
      contracts.withDomainLayer(entryId, layer: layer),
    );
  }

  /// Enregistre les règles de gestion (`RG-xxx`) rattachées à l'entrée
  /// [entryId] du domaine [domainId].
  Future<void> updateDomainModelBusinessRules(
    String domainId,
    String entryId,
    List<BusinessRuleSpec> rules,
  ) {
    final contracts = _domainContractsOf(domainId);
    if (contracts == null || contracts.entryById(entryId) == null) {
      throw StateError('Le modèle sélectionné n’existe plus.');
    }
    return updateDomainContracts(
      domainId,
      contracts.withBusinessRules(entryId, rules),
    );
  }

  Future<bool> _updateDomainLayerChat(
    String domainId,
    String entryId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) update,
  ) async {
    final contracts = _domainContractsOf(domainId);
    if (contracts?.entryById(entryId) == null) return false;
    await updateDomainContracts(
      domainId,
      contracts!.withDomainLayer(
        entryId,
        chat: update(contracts.domainLayerChats[entryId] ?? const []),
      ),
    );
    return true;
  }

  /// Remplace l'historique du chat d'un modèle ; `false` si l'entrée a disparu.
  Future<bool> _updateDomainModelChat(
    String domainId,
    String entryId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) update,
  ) async {
    final contracts = _domainContractsOf(domainId);
    if (contracts?.entryById(entryId) == null) return false;
    await updateDomainContracts(
      domainId,
      contracts!.withModel(
        entryId,
        chat: update(contracts.chats[entryId] ?? const []),
      ),
    );
    return true;
  }

  String _configurationSnapshot(DomainCatalog catalog, String environmentId) {
    final entries =
        catalog.configurationEntries
            .where((entry) => entry.environmentId == environmentId)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    return jsonEncode([for (final entry in entries) entry.toJson()]);
  }

  /// Rafraîchit la liste des projets sauvegardés.
  Future<void> refreshRecentProjects() async {
    _recentProjects = await _store.listProjects();
    final validIds = <String>{for (final s in _recentProjects) s.id};
    _workspaceProjectsCache.removeWhere((id, _) => !validIds.contains(id));
    notifyListeners();
  }

  /// Projets du workspace déjà disponibles en mémoire (projet actif en priorité
  /// et projets précédemment chargés depuis le store).
  List<SpecForgeProject> get cachedWorkspaceProjects {
    final result = <SpecForgeProject>[];
    final seenIds = <String>{};
    if (_project != null) {
      result.add(_project!);
      seenIds.add(_project!.id);
    }
    for (final summary in _recentProjects) {
      if (!seenIds.add(summary.id)) continue;
      final cached = _workspaceProjectsCache[summary.id];
      if (cached != null) {
        result.add(cached.project);
      }
    }
    for (final entry in _workspaceProjectsCache.entries) {
      if (seenIds.add(entry.key)) {
        result.add(entry.value.project);
      }
    }
    return List<SpecForgeProject>.unmodifiable(result);
  }

  /// Charge de façon incrémentale et met en cache l'ensemble des projets du
  /// workspace (en privilégiant toujours le projet actif en mémoire).
  Future<List<SpecForgeProject>> loadAllWorkspaceProjects() async {
    final summaries = _recentProjects.isNotEmpty
        ? _recentProjects
        : await _store.listProjects();
    if (_recentProjects.isEmpty && summaries.isNotEmpty) {
      _recentProjects = summaries;
    }

    final result = <SpecForgeProject>[];
    final seenIds = <String>{};
    if (_project != null) {
      result.add(_project!);
      seenIds.add(_project!.id);
      _workspaceProjectsCache[_project!.id] = (
        updatedAt: _project!.updatedAt,
        project: _project!,
      );
    }

    for (final summary in summaries) {
      if (!seenIds.add(summary.id)) continue;
      final cached = _workspaceProjectsCache[summary.id];
      if (cached != null && cached.updatedAt == summary.updatedAt) {
        result.add(cached.project);
        continue;
      }
      try {
        final loaded = await _store.loadProject(summary.id);
        if (loaded != null) {
          _workspaceProjectsCache[summary.id] = (
            updatedAt: summary.updatedAt,
            project: loaded,
          );
          result.add(loaded);
        }
      } catch (_) {
        // Ignore un projet illisible sans bloquer l'analyse des autres projets.
      }
    }
    return List<SpecForgeProject>.unmodifiable(result);
  }

  /// Met à jour le fournisseur IA actif (`Gemini`, `Claude API`, `Claude CLI`).
  void setAiProvider(SpecAiProvider provider) {
    if (_aiProvider == provider) return;
    _aiProvider = provider;
    notifyListeners();
  }

  SpecAiChatRole _chatRole;
  SpecAiChatLevel _chatLevel;
  SpecForgePrism _prism;

  /// Profil métier actif utilisé pour calibrer les questions des chats IA.
  SpecAiChatRole get chatRole => _chatRole;

  /// Niveau d'expertise actif utilisé pour calibrer les questions des chats IA.
  SpecAiChatLevel get chatLevel => _chatLevel;

  /// Prisme actif (`Product` / `Architect` / `Dev` + niveau) transmis aux chats IA.
  SpecForgePrism get prism => _prism;

  /// Met à jour le profil métier et/ou le niveau d'expertise des chats IA.
  void setChatAudience({SpecAiChatRole? role, SpecAiChatLevel? level}) {
    final nextRole = role ?? _chatRole;
    final nextLevel = level ?? _chatLevel;
    if (nextRole == _chatRole && nextLevel == _chatLevel) return;
    _chatRole = nextRole;
    _chatLevel = nextLevel;
    notifyListeners();
  }

  /// Met à jour le prisme actif utilisé pour calibrer le contexte des chats IA.
  void setPrism(SpecForgePrism prism) {
    if (_prism == prism) return;
    _prism = prism;
    notifyListeners();
  }

  /// Met à jour le mode de vitesse IA.
  void setSpeedMode(VibeAiSpeedMode mode) {
    if (_speedMode == mode) return;
    _speedMode = mode;
    notifyListeners();
  }

  /// Met à jour le niveau de questionnement.
  void setQuestioningLevel(VibeQuestioningLevel level) {
    if (_questioningLevel == level) return;
    _questioningLevel = level;
    notifyListeners();
  }

  /// Crée un nouveau projet à partir de [idea], le sauvegarde et lance
  /// l'étape 1 uniquement si [autoKickoff] vaut `true` (sinon l'utilisateur
  /// démarre manuellement via le bouton « Commencer » du chat d'étape).
  Future<void> createProjectFromIdea({
    required String idea,
    String? name,
    bool autoKickoff = false,
  }) async {
    final created = SpecForgeProject.fromIdea(idea: idea, name: name);
    _undoStack.clear();
    _redoStack.clear();
    _clearProjectFocusState();
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _lastError = null;
    _project = created;
    await _persistProject(created);
    notifyListeners();

    if (autoKickoff) {
      await kickoffStageIfEmpty(SpecForgeStage.vision);
    }
  }

  /// Ouvre un projet existant par son identifiant.
  Future<void> openProject(String projectId) async {
    final loaded = await _store.loadProject(projectId);
    if (loaded == null) return;
    _undoStack.clear();
    _redoStack.clear();
    _clearProjectFocusState();
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _lastError = null;
    _project = loaded;
    await _store.setLastActiveProjectId(loaded.id);
    notifyListeners();
  }

  /// Ferme le projet courant pour revenir à l'écran d'accueil.
  Future<void> closeProject() async {
    _project = null;
    _undoStack.clear();
    _redoStack.clear();
    _clearProjectFocusState();
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    _lastError = null;
    await refreshRecentProjects();
    notifyListeners();
  }

  /// Supprime un projet du disque.
  Future<void> deleteProject(String projectId) async {
    await _store.deleteProject(projectId);
    _workspaceProjectsCache.remove(projectId);
    if (_project?.id == projectId) {
      _project = null;
      _undoStack.clear();
      _redoStack.clear();
      _clearProjectFocusState();
      _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    }
    await refreshRecentProjects();
    notifyListeners();
  }

  /// Met à jour le projet manuellement (avec support Undo/Redo et sauvegarde automatique).
  Future<void> updateProject(
    SpecForgeProject updated, {
    bool recordUndo = true,
  }) async {
    final current = _project;
    if (current == null || current == updated) return;
    if (recordUndo) {
      _pushUndo(current);
    }
    if (current.activeFeatureId != updated.activeFeatureId) {
      _clearProjectFocusState();
    }
    _project = updated;
    notifyListeners();
    await _persistProject(updated);
  }

  /// Sélectionne [featureId] comme feature active du projet et réinitialise les focus d'ateliers.
  Future<void> selectActiveFeature(String featureId) async {
    if (_isSending) return;
    final current = _project;
    if (current == null || current.activeFeatureId == featureId) return;
    if (current.featureById(featureId) == null) return;
    _clearProjectFocusState();
    final next = current.selectFeature(featureId);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Crée une nouvelle initiative dans le projet actif (avec une première feature optionnelle).
  Future<SpecInitiative?> addInitiative({
    String? code,
    required String name,
    String description = '',
    String owner = '',
    String targetTimeframe = '',
    RequirementPriority priority = RequirementPriority.must,
    SpecPortfolioStatus status = SpecPortfolioStatus.draft,
    bool createInitialFeature = true,
  }) async {
    final current = _project;
    if (current == null) return null;
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return null;

    final initCode = (code != null && code.trim().isNotEmpty)
        ? code.trim()
        : current.nextInitiativeCode();
    final initialFeatures = <SpecFeatureSpec>[
      if (createInitialFeature)
        SpecFeatureSpec.create(
          code: current.nextFeatureCode(),
          name: trimmedName,
          description: description,
          priority: priority,
        ),
    ];
    final created = SpecInitiative.create(
      code: initCode,
      name: trimmedName,
      description: description,
      owner: owner,
      targetTimeframe: targetTimeframe,
      priority: priority,
      status: status,
      features: initialFeatures,
    );
    final next = current.copyWith(
      initiatives: <SpecInitiative>[...current.initiatives, created],
      activeFeatureId: initialFeatures.isNotEmpty
          ? initialFeatures.first.id
          : current.activeFeatureId,
    );
    next.validate();
    await updateProject(next);
    return created;
  }

  /// Met à jour les métadonnées d'une initiative existante.
  Future<void> updateInitiativeMetadata({
    required String initiativeId,
    String? code,
    String? name,
    String? description,
    String? owner,
    String? targetTimeframe,
    RequirementPriority? priority,
    SpecPortfolioStatus? status,
  }) async {
    final current = _project;
    if (current == null) return;
    final existing = current.initiativeById(initiativeId);
    if (existing == null) return;
    final updatedInit = existing.copyWith(
      code: code?.trim(),
      name: name != null && name.trim().isNotEmpty
          ? name.trim()
          : existing.name,
      description: description?.trim(),
      owner: owner?.trim(),
      targetTimeframe: targetTimeframe?.trim(),
      priority: priority,
      status: status,
    );
    if (updatedInit == existing) return;
    final next = current.copyWith(
      initiatives: <SpecInitiative>[
        for (final i in current.initiatives)
          if (i.id == initiativeId) updatedInit else i,
      ],
    );
    next.validate();
    await updateProject(next);
  }

  /// Supprime une initiative du projet (en conservant toujours au moins 1 initiative et 1 feature).
  Future<void> deleteInitiative(String initiativeId) async {
    final current = _project;
    if (current == null || current.initiatives.length <= 1) return;
    final remaining = <SpecInitiative>[
      for (final i in current.initiatives)
        if (i.id != initiativeId) i,
    ];
    if (remaining.isEmpty) return;
    final hasAnyFeature = remaining.any((i) => i.features.isNotEmpty);
    if (!hasAnyFeature) {
      remaining[0] = remaining[0].copyWith(
        features: <SpecFeatureSpec>[
          SpecFeatureSpec.create(
            code: 'FEAT-01',
            name: remaining[0].name,
            description: remaining[0].description,
          ),
        ],
      );
    }
    final next = current.copyWith(initiatives: remaining);
    next.validate();
    await updateProject(next);
  }

  /// Réordonne une initiative vers le haut (`delta < 0`) ou vers le bas (`delta > 0`).
  Future<void> moveInitiative(String initiativeId, int delta) async {
    final current = _project;
    if (current == null || delta == 0) return;
    final list = List<SpecInitiative>.from(current.initiatives);
    final idx = list.indexWhere((i) => i.id == initiativeId);
    if (idx < 0) return;
    final target = (idx + delta).clamp(0, list.length - 1);
    if (target == idx) return;
    final moved = list.removeAt(idx);
    list.insert(target, moved);
    await updateProject(current.copyWith(initiatives: list));
  }

  /// Ajoute une nouvelle feature à l'initiative [initiativeId] et l'active optionnellement.
  Future<SpecFeatureSpec?> addFeature({
    required String initiativeId,
    String? code,
    required String name,
    String description = '',
    String targetRelease = '',
    RequirementPriority priority = RequirementPriority.must,
    SpecPortfolioStatus status = SpecPortfolioStatus.draft,
    Set<SpecForgeStage> disabledSpecStages = const <SpecForgeStage>{},
    bool activate = true,
  }) async {
    final current = _project;
    if (current == null) return null;
    final targetInit = current.initiativeById(initiativeId);
    if (targetInit == null) return null;
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return null;

    final featCode = (code != null && code.trim().isNotEmpty)
        ? code.trim()
        : current.nextFeatureCode();
    final created = SpecFeatureSpec.create(
      code: featCode,
      name: trimmedName,
      description: description,
      targetRelease: targetRelease,
      priority: priority,
      status: status,
      disabledSpecStages: disabledSpecStages,
    );

    final nextInitiatives = <SpecInitiative>[
      for (final i in current.initiatives)
        if (i.id == initiativeId)
          i.copyWith(features: <SpecFeatureSpec>[...i.features, created])
        else
          i,
    ];
    final next = current.copyWith(
      initiatives: nextInitiatives,
      activeFeatureId: activate ? created.id : current.activeFeatureId,
    );
    next.validate();
    await updateProject(next);
    return created;
  }

  /// Met à jour les métadonnées d'une feature (et la déplace vers [targetInitiativeId] si précisé).
  Future<void> updateFeatureMetadata({
    required String featureId,
    String? targetInitiativeId,
    String? code,
    String? name,
    String? description,
    String? targetRelease,
    RequirementPriority? priority,
    SpecPortfolioStatus? status,
    Set<SpecForgeStage>? disabledSpecStages,
  }) async {
    final current = _project;
    if (current == null) return;
    final existing = current.featureById(featureId);
    final sourceInit = current.initiativeOfFeature(featureId);
    if (existing == null || sourceInit == null) return;

    final nextDesc = description?.trim() ?? existing.description;
    final nextVision =
        (existing.vision.ideaSummary.trim().isEmpty && nextDesc.isNotEmpty)
        ? existing.vision.copyWith(ideaSummary: nextDesc)
        : existing.vision;

    final updatedFeat = existing.copyWith(
      code: code?.trim(),
      name: name != null && name.trim().isNotEmpty
          ? name.trim()
          : existing.name,
      description: nextDesc,
      targetRelease: targetRelease?.trim(),
      priority: priority,
      status: status,
      disabledSpecStages: disabledSpecStages,
      vision: nextVision,
    );

    final destInitId =
        (targetInitiativeId != null &&
            current.initiativeById(targetInitiativeId) != null)
        ? targetInitiativeId
        : sourceInit.id;

    if (destInitId == sourceInit.id && updatedFeat == existing) return;

    final nextInitiatives = <SpecInitiative>[
      for (final i in current.initiatives)
        if (i.id == sourceInit.id && destInitId == sourceInit.id)
          i.copyWith(
            features: <SpecFeatureSpec>[
              for (final f in i.features)
                if (f.id == featureId) updatedFeat else f,
            ],
          )
        else if (i.id == sourceInit.id)
          i.copyWith(
            features: <SpecFeatureSpec>[
              for (final f in i.features)
                if (f.id != featureId) f,
            ],
          )
        else if (i.id == destInitId)
          i.copyWith(features: <SpecFeatureSpec>[...i.features, updatedFeat])
        else
          i,
    ];

    final next = current.copyWith(initiatives: nextInitiatives);
    next.validate();
    await updateProject(next);
  }

  /// Supprime une feature du projet (tant qu'il reste au moins une autre feature).
  Future<void> deleteFeature(String featureId) async {
    final current = _project;
    if (current == null || current.totalFeatureCount <= 1) return;
    final nextInitiatives = <SpecInitiative>[
      for (final i in current.initiatives)
        i.copyWith(
          features: <SpecFeatureSpec>[
            for (final f in i.features)
              if (f.id != featureId) f,
          ],
        ),
    ];
    final next = current.copyWith(initiatives: nextInitiatives);
    next.validate();
    await updateProject(next);
  }

  /// Réordonne une feature à l'intérieur de son initiative (`delta < 0` haut, `delta > 0` bas).
  Future<void> moveFeature(
    String initiativeId,
    String featureId,
    int delta,
  ) async {
    final current = _project;
    if (current == null || delta == 0) return;
    final init = current.initiativeById(initiativeId);
    if (init == null) return;
    final list = List<SpecFeatureSpec>.from(init.features);
    final idx = list.indexWhere((f) => f.id == featureId);
    if (idx < 0) return;
    final target = (idx + delta).clamp(0, list.length - 1);
    if (target == idx) return;
    final moved = list.removeAt(idx);
    list.insert(target, moved);
    final nextInitiatives = <SpecInitiative>[
      for (final i in current.initiatives)
        if (i.id == initiativeId) i.copyWith(features: list) else i,
    ];
    await updateProject(current.copyWith(initiatives: nextInitiatives));
  }

  /// Valide et met à jour le volet UX du projet actif (avec support Undo/Redo unifié et sauvegarde automatique).
  ///
  /// En mode [UxWorkspaceScopeMode.wholeProject], route automatiquement chaque
  /// modification/suppression vers la feature propriétaire de l'élément et rattache
  /// tout nouvel élément créé à la feature active (`AppBar`).
  Future<void> updateUxSpec(
    UxForgeSpec updatedUx, {
    bool recordUndo = true,
  }) async {
    updatedUx.validate();
    final current = _project;
    if (current == null) return;
    final SpecForgeProject next;
    if (_uxScopeMode == UxWorkspaceScopeMode.wholeProject &&
        current.totalFeatureCount > 1) {
      next = UxProjectAggregator.applyConsolidatedUxSpecToProject(
        originalProject: current,
        updatedConsolidatedUx: updatedUx,
      );
      if (next == current) return;
    } else {
      if (current.uxSpec == updatedUx) return;
      next = current.copyWith(uxSpec: updatedUx);
    }
    next.validate();
    await updateProject(next, recordUndo: recordUndo);
  }

  /// Met à jour le volet UX à partir d'un [UxForgeSpec] consolidé multi-features,
  /// quel que soit le filtre d'affichage [uxScopeMode] actif.
  Future<void> updateConsolidatedUxSpec(
    UxForgeSpec updatedConsolidatedUx, {
    bool recordUndo = true,
  }) async {
    updatedConsolidatedUx.validate();
    final current = _project;
    if (current == null) return;
    final SpecForgeProject next;
    if (current.totalFeatureCount > 1) {
      next = UxProjectAggregator.applyConsolidatedUxSpecToProject(
        originalProject: current,
        updatedConsolidatedUx: updatedConsolidatedUx,
      );
      if (next == current) return;
    } else {
      if (current.uxSpec == updatedConsolidatedUx) return;
      next = current.copyWith(uxSpec: updatedConsolidatedUx);
    }
    next.validate();
    await updateProject(next, recordUndo: recordUndo);
  }

  /// Valide et met à jour le volet QA BDD/TDD du projet actif (avec support Undo/Redo unifié et sauvegarde automatique).
  Future<void> updateQaSpec(
    QaForgeSpec updatedQa, {
    bool recordUndo = true,
  }) async {
    updatedQa.validate();
    final current = _project;
    if (current == null || current.qaSpec == updatedQa) return;
    final next = current.copyWith(qaSpec: updatedQa);
    next.validate();
    await updateProject(next, recordUndo: recordUndo);
  }

  /// Valide et met à jour le volet FinOps / Estimation de coût IT du projet actif (avec Undo/Redo et sauvegarde).
  Future<void> updateCostSpec(
    CostForgeSpec updatedCost, {
    bool recordUndo = true,
  }) async {
    updatedCost.validate();
    final current = _project;
    if (current == null || current.costSpec == updatedCost) return;
    final next = current.copyWith(costSpec: updatedCost);
    next.validate();
    await updateProject(next, recordUndo: recordUndo);
  }

  /// Pré-remplit en 1 clic de manière non destructive les lots WBS, le socle Run et les risques depuis les artefacts du projet.
  Future<CostSeedResult> seedCostFromProject() async {
    final current = _project;
    if (current == null) {
      return CostSeedResult(spec: CostForgeSpec.empty);
    }
    final seeded = CostAutoSeeder.seedFromProject(
      current,
      enterpriseRateCard: _enterpriseRateCard,
    );
    if (seeded.spec != current.costSpec) {
      await updateCostSpec(seeded.spec);
    }
    return seeded;
  }

  /// Applique la grille tarifaire d'entreprise ([enterpriseRateCard] ou [overrideCard]) au projet actif.
  Future<bool> applyEnterpriseRateCardToProject([
    EnterpriseRateCard? overrideCard,
  ]) async {
    final current = _project;
    if (current == null) return false;
    final targetCard = overrideCard ?? _enterpriseRateCard;
    final nextCost = current.costSpec.applyEnterpriseRateCard(targetCard);
    if (nextCost == current.costSpec) return false;
    await updateCostSpec(nextCost);
    return true;
  }

  /// Promeut la grille TJM et les abaques du projet actif vers la grille tarifaire d'entreprise partagée.
  Future<void> promoteProjectRateCardToEnterprise() async {
    final current = _project;
    if (current == null) return;
    await updateEnterpriseRateCard(current.costSpec.toEnterpriseRateCard());
  }

  /// Définit la langue officielle des mots-clés Gherkin (`fr` / `en`) du projet actif (annulable via Undo/Redo).
  Future<void> setGherkinLanguage(GherkinKeywordLanguage language) async {
    final current = _project;
    if (current == null || current.qaSpec.gherkinLanguage == language) return;
    await updateQaSpec(current.qaSpec.copyWith(gherkinLanguage: language));
  }

  /// Génère en 1 clic des fixtures déterministes nominales et aux bornes/invalides pour les objets métiers non couverts.
  Future<int> seedQaFixturesFromSchema() async {
    final current = _project;
    if (current == null) return 0;
    final added = QaAutoSeeder.seedFixturesFromSchema(current);
    if (added.isEmpty) return 0;
    await updateQaSpec(
      current.qaSpec.copyWith(fixtures: [...current.qaSpec.fixtures, ...added]),
    );
    return added.length;
  }

  /// Génère en 1 clic des fonctionnalités Gherkin initiales à partir des parcours UX, capacités fonctionnelles et exigences non couverts.
  Future<int> seedQaFeaturesFromSpecAndUx() async {
    final current = _project;
    if (current == null) return 0;
    final added = QaAutoSeeder.seedFeaturesFromSpecAndUx(current);
    if (added.isEmpty) return 0;
    await updateQaSpec(
      current.qaSpec.copyWith(features: [...current.qaSpec.features, ...added]),
    );
    return added.length;
  }

  /// Génère en 1 clic des suites TDD unitaires initiales à partir des règles de gestion actives non couvertes.
  Future<int> seedQaTddSuitesFromRules() async {
    final current = _project;
    if (current == null) return 0;
    final added = QaAutoSeeder.seedTddSuitesFromRules(current);
    if (added.isEmpty) return 0;
    await updateQaSpec(
      current.qaSpec.copyWith(
        tddSuites: [...current.qaSpec.tddSuites, ...added],
      ),
    );
    return added.length;
  }

  /// Calcule l'inventaire des actifs existants (domaines, services, capacités,
  /// objets métiers Design/features sœurs et Value Objects) pour la recherche d'impact.
  ImpactWorkspaceInventory computeImpactWorkspaceInventory() {
    final current = _project;
    if (current == null) {
      return const ImpactWorkspaceInventory(
        activeDomainsCount: 0,
        activeServicesCount: 0,
        activeCapabilitiesCount: 0,
        designObjectsCount: 0,
        siblingFeatureObjectsCount: 0,
        valueObjectsCount: 0,
      );
    }
    return ImpactAnalysisEngine.computeInventory(
      project: current,
      domainCatalog: _domainCatalog,
    );
  }

  /// Exécute la recherche déterministe d'impact et de similitudes d'architecture
  /// sur les domaines, services, capacités et objets métiers existants, puis
  /// fusionne le résultat dans le projet actif en préservant les décisions utilisateur.
  Future<ImpactAnalysisScanResult?> runImpactAnalysisScan() async {
    final current = _project;
    if (current == null) return null;
    final result = ImpactAnalysisEngine.analyze(
      project: current,
      domainCatalog: _domainCatalog,
    );
    var next = current.copyWith(impactAnalysis: result.spec);
    final stageState = next.stageStateFor(SpecForgeStage.impactAnalysis);
    if (stageState.status == SpecStageStatus.notStarted &&
        result.spec.hasContent) {
      next = next.withStageState(
        stageState.copyWith(status: SpecStageStatus.inProgress),
      );
    }
    await updateProject(next);
    return result;
  }

  /// Importe / synchronise en 1 clic dans l'étape 6 (Objets métiers) les constats
  /// `businessObject` validés (`accepted`) de l'étape 5 (Recherche d'impact).
  Future<ImpactBusinessObjectSyncResult?>
  applyAcceptedImpactObjectsToBusinessObjects() async {
    final current = _project;
    if (current == null) return null;
    final result = ImpactAnalysisEngine.applyAcceptedBusinessObjectsToSpec(
      project: current,
      domainCatalog: _domainCatalog,
    );
    if (result.totalAppliedCount == 0 &&
        result.updatedProject == current) {
      return result;
    }
    var next = result.updatedProject;
    final objStageState = next.stageStateFor(SpecForgeStage.businessObjects);
    if (objStageState.status == SpecStageStatus.notStarted &&
        next.businessObjects.isNotEmpty) {
      next = next.withStageState(
        objStageState.copyWith(status: SpecStageStatus.inProgress),
      );
    }
    await updateProject(next);
    return ImpactBusinessObjectSyncResult(
      updatedProject: next,
      importedObjectIds: result.importedObjectIds,
      mergedObjectIds: result.mergedObjectIds,
      createdStubObjectIds: result.createdStubObjectIds,
      skippedFindingNames: result.skippedFindingNames,
    );
  }

  /// Initialise des documents Event Storming DSL v1.0 (1 par Bounded Context)
  /// depuis le Cahier des charges et retourne le nombre de documents et d'étapes ajoutés.
  Future<({int addedDocumentsCount, int addedStepsCount})>
  seedEventStormingFromSpecifications() async {
    final current = _project;
    if (current == null) {
      return (addedDocumentsCount: 0, addedStepsCount: 0);
    }
    final res = EventStormingOperations.seedFromCahierDesCharges(current);
    if (res.addedDocumentsCount == 0 && res.addedStepsCount == 0) {
      return (addedDocumentsCount: 0, addedStepsCount: 0);
    }
    final next = current.copyWith(eventStorming: res.updated);
    await updateProject(next);
    if (_focusedEventStormFlowId == null && res.updated.documents.isNotEmpty) {
      focusEventStormFlow(res.updated.documents.first.id);
    }
    return (
      addedDocumentsCount: res.addedDocumentsCount,
      addedStepsCount: res.addedStepsCount,
    );
  }

  /// Importe ou met à jour un document Event Storming depuis du YAML `.es.yaml`.
  Future<({String documentId, String boundedContext, bool createdNew})?>
  importEventStormingYaml(String yamlContent, {String? idHint}) async {
    final current = _project;
    if (current == null) return null;
    final res = EventStormingOperations.upsertDocumentFromYaml(
      current.eventStorming,
      yamlContent,
      idHint: idHint,
    );
    final next = current.copyWith(eventStorming: res.updated);
    await updateProject(next);
    focusEventStormFlow(res.document.id);
    return (
      documentId: res.document.id,
      boundedContext: res.document.meta.boundedContext,
      createdNew: res.createdNew,
    );
  }

  /// Synthétise ou enrichit les objets métiers (et cycles de vie) à partir des
  /// agrégats, commandes et événements modélisés dans l'Event Storming.
  Future<({int createdObjectsCount, int enrichedObjectsCount})>
  generateBusinessObjectsFromEventStorming() async {
    final current = _project;
    if (current == null) {
      return (createdObjectsCount: 0, enrichedObjectsCount: 0);
    }
    final res =
        EventStormingOperations.synthesizeBusinessObjectsFromEventStorming(
          current,
        );
    if (res.project == current) {
      return (createdObjectsCount: 0, enrichedObjectsCount: 0);
    }
    await updateProject(res.project);
    return (
      createdObjectsCount: res.createdObjectsCount,
      enrichedObjectsCount: res.enrichedObjectsCount,
    );
  }

  /// Promeut la politique d'une étape Event Storming en règle de gestion `RG-xxx`.
  Future<({BusinessRuleSpec rule, bool createdNew})?>
  promoteEventStormPolicyToBusinessRule({
    required String documentId,
    required int stepNumber,
  }) async {
    final current = _project;
    if (current == null) return null;
    final res = EventStormingOperations.promotePolicyToBusinessRule(
      current,
      documentId: documentId,
      stepNumber: stepNumber,
    );
    await updateProject(res.project);
    return (rule: res.rule, createdNew: res.createdNew);
  }

  /// Initialise des tableaux Jaunes d'Example Mapping pour les objets métiers
  /// non encore couverts et retourne le nombre de tableaux créés.
  Future<int> seedExampleMappingStories() async {
    final current = _project;
    if (current == null) return 0;
    final added = ExampleMappingOperations.seedStoriesFromObjectsAndUseCases(
      current,
    );
    if (added.isEmpty) return 0;
    final next = current.copyWith(
      exampleMappings: [...current.exampleMappings, ...added],
    );
    await updateProject(next);
    if (_focusedExampleStoryId == null) {
      focusExampleStory(added.first.id);
    }
    return added.length;
  }

  /// Promeut une carte bleue d'Example Mapping en règle de gestion `RG-xxx`
  /// (ou synchronise ses exemples avec la règle déjà liée).
  Future<({BusinessRuleSpec rule, bool createdNew})?>
  promoteExampleRuleToBusinessRule({
    required String storyId,
    required String ruleId,
  }) async {
    final current = _project;
    if (current == null) return null;
    final result = ExampleMappingOperations.promoteRuleToBusinessRule(
      current,
      storyId: storyId,
      ruleId: ruleId,
    );
    await updateProject(result.project);
    return (rule: result.rule, createdNew: result.createdNew);
  }

  /// Injecte les valeurs concrètes des cartes vertes d'un tableau d'Example Mapping
  /// dans les `examples` JSON Schema des attributs correspondants de l'objet métier cible.
  Future<int> enrichBusinessObjectFromExampleMapping({
    required String storyId,
    String? exampleId,
  }) async {
    final current = _project;
    if (current == null) return 0;
    final result = ExampleMappingOperations.enrichObjectExamplesFromStory(
      current,
      storyId: storyId,
      exampleId: exampleId,
    );
    if (result.injectedValuesCount == 0) return 0;
    await updateProject(result.project);
    return result.injectedValuesCount;
  }

  /// Applique la sélection utilisateur issue de la popup de comparaison/choix
  /// pour injecter des exemples dans le schéma de l'objet métier cible.
  Future<({int injectedValuesCount, int updatedAttributesCount})>
  applyExampleInjectionSelection({
    required String storyId,
    required Map<String, List<Object?>> selectedByAttributePath,
    ExampleInjectionMode mode = ExampleInjectionMode.append,
  }) async {
    final current = _project;
    if (current == null) {
      return (injectedValuesCount: 0, updatedAttributesCount: 0);
    }
    final result = ExampleMappingOperations.applyExampleInjectionSelection(
      current,
      storyId: storyId,
      selectedByAttributePath: selectedByAttributePath,
      mode: mode,
    );
    if (result.updatedAttributesCount == 0) {
      return (injectedValuesCount: 0, updatedAttributesCount: 0);
    }
    await updateProject(result.project);
    return (
      injectedValuesCount: result.injectedValuesCount,
      updatedAttributesCount: result.updatedAttributesCount,
    );
  }

  /// Crée ou met à jour un objet métier depuis l'atelier UX (annulable en 1 clic via Undo/Redo).
  Future<void> upsertBusinessObjectFromUx(BusinessObjectSpec object) async {
    object.validate();
    final current = _project;
    if (current == null) return;
    final nextObjects = BusinessObjectOperations.upsertObject(
      current.businessObjects,
      object,
    );
    if (listEquals(nextObjects, current.businessObjects)) return;
    final next = current.copyWith(businessObjects: nextObjects);
    next.validate();
    await updateProject(next);
  }

  /// Ajoute ou met à jour un attribut (ou sous-attribut via [parentAttrPath]) sur l'objet
  /// métier [objectId] depuis l'atelier UX (annulable en 1 clic via Undo/Redo).
  Future<void> upsertBusinessAttributeFromUx({
    required String objectId,
    List<String> parentAttrPath = const <String>[],
    required BusinessAttribute attribute,
  }) async {
    attribute.validate();
    final current = _project;
    if (current == null) return;
    final targetObject =
        current.businessObjects.where((o) => o.id == objectId).firstOrNull ??
        current.findBusinessObject(objectId);
    if (targetObject == null) {
      throw StateError('Objet métier introuvable : $objectId');
    }
    final updatedObject = BusinessObjectOperations.upsertAttributeAtPath(
      targetObject,
      parentAttrPath: parentAttrPath,
      attribute: attribute,
    );
    updatedObject.validate();
    if (updatedObject == targetObject) return;
    final nextObjects = BusinessObjectOperations.replaceObject(
      current.businessObjects,
      updatedObject,
    );
    final next = current.copyWith(businessObjects: nextObjects);
    next.validate();
    await updateProject(next);
  }

  /// Crée ou met à jour une règle de gestion [rule] par identifiant depuis l'atelier UX
  /// sans supprimer aucune autre règle existante (annulable en 1 clic via Undo/Redo).
  Future<void> upsertBusinessRuleFromUx(BusinessRuleSpec rule) async {
    rule.validate();
    final current = _project;
    if (current == null) return;
    final nextRules = List<BusinessRuleSpec>.from(current.businessRules);
    final idx = nextRules.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      if (nextRules[idx] == rule) return;
      nextRules[idx] = rule;
    } else {
      nextRules.add(rule);
    }
    final next = current.copyWith(businessRules: nextRules);
    next.validate();
    await updateProject(next);
  }

  /// Annule la dernière modification structurelle.
  Future<void> undo() async {
    final current = _project;
    if (current == null || _undoStack.isEmpty) return;
    final previous = _undoStack.removeLast();
    _redoStack.add(current);
    _project = previous;
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    notifyListeners();
    await _persistProject(previous);
  }

  /// Rétablit une modification annulée.
  Future<void> redo() async {
    final current = _project;
    if (current == null || _redoStack.isEmpty) return;
    final next = _redoStack.removeLast();
    _undoStack.add(current);
    _project = next;
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    notifyListeners();
    await _persistProject(next);
  }

  /// Active ou désactive une étape de spécification optionnelle ([stage]) sur [featureId].
  Future<void> setFeatureStageEnabled({
    required String featureId,
    required SpecForgeStage stage,
    required bool enabled,
  }) async {
    if (!stage.isOptional) return;
    final current = _project;
    if (current == null) return;
    final existing = current.featureById(featureId);
    if (existing == null) return;
    final nextDisabled = Set<SpecForgeStage>.from(existing.disabledSpecStages);
    if (enabled) {
      nextDisabled.remove(stage);
    } else {
      nextDisabled.add(stage);
    }
    if (setEquals(nextDisabled, existing.disabledSpecStages)) return;
    final next = current.updateFeature(
      existing.copyWith(disabledSpecStages: nextDisabled),
    );
    next.validate();
    await updateProject(next);
  }

  /// Navigue vers [targetStage], valide optionnellement l'étape précédente et
  /// lance l'agent spécialisé de [targetStage] uniquement si [autoKickoffIfEmpty]
  /// vaut `true` et que sa conversation est vide.
  Future<void> goToStage(
    SpecForgeStage targetStage, {
    bool validateCurrent = false,
    bool autoKickoffIfEmpty = false,
  }) async {
    final current = _project;
    if (current == null || !current.isStageEnabled(targetStage)) return;
    final moved = current.moveToStage(
      targetStage,
      validateCurrentStage: validateCurrent,
    );
    if (moved != current) {
      _project = moved;
      notifyListeners();
      await _persistProject(moved);
    }
    if (autoKickoffIfEmpty &&
        !_isSending &&
        moved.stageStateFor(targetStage).messages.isEmpty) {
      await kickoffStageIfEmpty(targetStage);
    }
  }

  /// Met à jour explicitement le statut d'avancement de [stage] dans le wizard de spécification
  /// (permet notamment de clôturer ou rouvrir la dernière étape [SpecForgeStage.reviewExport]).
  Future<void> setSpecStageStatus(
    SpecForgeStage stage,
    SpecStageStatus status,
  ) async {
    final current = _project;
    if (current == null || !current.isStageEnabled(stage)) return;
    final state = current.stageStateFor(stage);
    if (state.status == status) return;
    await updateProject(
      current.withStageState(state.copyWith(status: status)),
      recordUndo: false,
    );
  }

  /// Déclenche le message initial de l'agent spécialisé si l'étape n'a aucun échange.
  Future<void> kickoffStageIfEmpty(SpecForgeStage stage) async {
    final current = _project;
    if (current == null || _isSending || !current.isStageEnabled(stage)) return;
    if (current.stageStateFor(stage).messages.isNotEmpty) return;
    final kickoffPrompt = SpecPromptBuilder.buildStageKickoffPrompt(
      current,
      stage,
      modelPreferencesOverride: _modelPreferences,
      domainCatalog: _domainCatalog,
    );
    await _runAgentTurn(
      stage: stage,
      userDisplayText: switch (stage) {
        SpecForgeStage.vision => 'Idée initiale : ${current.initialIdea}',
        SpecForgeStage.lexicon =>
          'Établir le lexique métier partagé à partir du cadrage.',
        SpecForgeStage.specifications =>
          'Démarrer le cahier d’exigence à partir du cadrage et du lexique.',
        SpecForgeStage.eventStorming =>
          'Lancer l’atelier Event Storming à partir du cahier d’exigence.',
        SpecForgeStage.impactAnalysis =>
          'Lancer la recherche d’impact parmi les domaines, services, capacités et objets métiers existants et proposer des similitudes d’architecture.',
        SpecForgeStage.businessObjects =>
          current.isStageEnabled(SpecForgeStage.eventStorming)
              ? 'Modéliser les objets métiers à partir de l’Event Storming, de la recherche d’impact et du cahier d’exigence.'
              : 'Modéliser les objets métiers à partir du cahier d’exigence et de la recherche d’impact.',
        SpecForgeStage.exampleMapping => 'Lancer l’Example Mapping pour affiner les objets métiers par des exemples concrets.',
        SpecForgeStage.businessRules =>
          'Formaliser les règles de gestion sur les objets métiers.',
        SpecForgeStage.reviewExport =>
          'Lancer l’audit de cohérence global du projet.',
      },
      promptInput: kickoffPrompt,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Envoie un message utilisateur libre (avec pièces jointes éventuelles) à l'agent de l'étape courante (ou [stageOverride]).
  Future<void> sendUserMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecForgeStage? stageOverride,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final stage = stageOverride ?? current.currentStage;
    final effectiveDisplay = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour approfondir cette étape.'
              : 'Analyse les pièces jointes et mets à jour les spécifications correspondantes.');
    await _runAgentTurn(
      stage: stage,
      userDisplayText: effectiveDisplay,
      promptInput: effectiveDisplay,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Lance une recherche ciblée de complément de lexique métier pour la feature active.
  ///
  /// Lorsque [navigateToStage] vaut `false` (par ex. depuis le référentiel transverse
  /// de niveau projet), `currentStage` de la feature active n'est pas modifié.
  Future<void> requestLexiconComplementForActiveFeature({
    bool navigateToStage = true,
  }) async {
    var current = _project;
    if (current == null || _isSending) return;
    if (navigateToStage && current.currentStage != SpecForgeStage.lexicon) {
      await goToStage(SpecForgeStage.lexicon);
      current = _project;
      if (current == null) return;
    }
    final displayText = current.hasSingleDefaultFeature
        ? 'Rechercher un complément de lexique pour le projet.'
        : 'Compléter le lexique métier pour ${current.activeFeature.displayLabel}.';
    final promptInput = SpecPromptBuilder.buildLexiconComplementPrompt(current);
    await _runAgentTurn(
      stage: SpecForgeStage.lexicon,
      userDisplayText: displayText,
      promptInput: promptInput,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  static String _buildAskUserPromptInput(
    String summary,
    Map<String, Object?> answers,
  ) {
    if (VibeAskUserRequest.extractRejectedIds(answers).isEmpty) {
      return summary;
    }
    return '$summary\n(Ne tiens pas compte des questions marquées '
        '« Question rejetée (ignorée) » et ne les repose pas.)';
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` à l'agent de l'étape (ou [stageOverride]).
  Future<void> submitAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
    SpecForgeStage? stageOverride,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = stageOverride ?? current.currentStage;
    final stageState = current.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMsg = targetMsg.copyWith(
      askUserAnswers: answers,
      askUserUsedDefaults: usedDefaults,
      askUserRequestedMore: askMore,
    );
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = updatedMsg;
    _project = current.withStageState(
      stageState.copyWith(messages: updatedMessages),
    );
    notifyListeners();

    final formattedSummary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final displaySummary = askMore
        ? '$formattedSummary\n(+ questions complémentaires demandées)'
        : formattedSummary;

    await _runAgentTurn(
      stage: stage,
      userDisplayText: displaySummary,
      promptInput: _buildAskUserPromptInput(formattedSummary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
    );
  }

  /// Ignore un questionnaire en proposant de passer directement à la génération avec hypothèses.
  Future<void> skipAskUser(
    String messageId, {
    SpecForgeStage? stageOverride,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = stageOverride ?? current.currentStage;
    final stageState = current.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = current.withStageState(
      stageState.copyWith(messages: updatedMessages),
    );
    notifyListeners();

    final formatted =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runAgentTurn(
      stage: stage,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: formatted,
      afterAskUserReply: true,
      forceFollowUpQuestions: false,
    );
  }

  /// Stoppe immédiatement la réflexion / génération IA en cours.
  void stopAiGeneration() {
    if (!_isSending) return;
    _stopRequested = true;
    debugPrint(
      '[SpecForge IA] Réflexion interrompue par l’utilisateur (${_sendingStage?.agentTitle ?? _sendingUxStage?.agentTitle ?? _sendingQaStage?.agentTitle ?? 'agent'}).',
    );
    final sub = _activeStreamSubscription;
    _activeStreamSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final completer = _activeStreamCompleter;
    _activeStreamCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  /// Relance manuellement le dernier tour en erreur sur l'étape active (ou [stageOverride]) avec contexte de correction.
  Future<void> retryLastFailedTurn({SpecForgeStage? stageOverride}) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = stageOverride ?? current.currentStage;
    final messages = current.stageStateFor(stage).messages;
    String retryInput =
        'La tentative précédente a échoué. Corrige le format JSON et applique la mise à jour demandée.';
    List<VibeChatAttachment> lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryInput = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runAgentTurn(
      stage: stage,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '$retryInput\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Efface l'historique conversationnel de l'étape active (ou de [stage]) du wizard Spec.
  Future<void> clearStageChat([SpecForgeStage? stage]) async {
    final current = _project;
    if (current == null || _isSending) return;
    final targetStage = stage ?? current.currentStage;
    final stageState = current.stageStateFor(targetStage);
    if (stageState.messages.isEmpty && !stageState.readyToAdvance) return;
    final cleared = current.withStageState(
      stageState.copyWith(
        messages: const <SpecChatMessage>[],
        readyToAdvance: false,
      ),
    );
    _lastSentAiContexts.remove(_specStageContextKey(targetStage));
    if (targetStage == SpecForgeStage.lexicon) {
      _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    }
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  /// Pose une question libre portant sur la globalité du projet dans l'onglet « Question ».
  Future<void> sendGlobalQuestion(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty) return;
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : 'Analyse les pièces jointes au regard de l’ensemble du projet.';
    await _runGlobalQuestionTurn(
      userDisplayText: effectiveText,
      questionInput: effectiveText,
      attachments: attachments,
    );
  }

  /// Relance la dernière question globale en erreur.
  Future<void> retryLastGlobalQuestion() async {
    final current = _project;
    if (current == null || _isSending) return;
    final messages = current.globalChatMessages;
    var retryText =
        'Réponds à ma dernière question sur la globalité du projet.';
    var lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].isUser) {
        retryText = (messages[i].promptText ?? messages[i].text).trim();
        lastAttachments = messages[i].attachments;
        break;
      }
    }
    await _runGlobalQuestionTurn(
      userDisplayText: 'Nouvelle tentative sur la question précédente…',
      questionInput: retryText,
      attachments: lastAttachments,
    );
  }

  /// Efface l'historique du chat global de questions sur le projet courant.
  Future<void> clearGlobalChat() async {
    final current = _project;
    if (current == null || _isSending) return;
    final cleared = current.copyWith(globalChatMessages: const []);
    _lastSentAiContexts.remove(_globalContextKey);
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  Future<void> _runGlobalQuestionTurn({
    required String userDisplayText,
    required String questionInput,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'gmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: questionInput,
      attachments: attachments,
    );

    final withUserMsg = initialProject.copyWith(
      globalChatMessages: [...initialProject.globalChatMessages, userMessage],
    );
    _project = withUserMsg;
    _isSending = true;
    _sendingGlobalQuestion = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _sendingUxStage = null;
    _sendingQaStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse transverse du projet…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    var workingProject = withUserMsg;
    var currentPrompt = SpecPromptBuilder.buildGlobalQuestionPrompt(
      project: initialProject,
      userInput: questionInput,
      companyGlossary: _companyGlossary,
    );
    final turnToolTraces = <VibeToolTrace>[];

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () => workingProject,
      writeWorkingProject: (next) => workingProject = next,
    );

    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          var roundPrompt = currentPrompt;
          final conversationContents = <Map<String, Object?>>[
            <String, Object?>{
              'role': 'user',
              'parts': GeminiRestClient.buildUserParts(
                currentPrompt,
                attachments,
              ),
            },
          ];

          for (var round = 0; round <= maxToolRounds; round++) {
            if (_stopRequested) break;
            final allowTools = round < maxToolRounds;
            parser.reset();
            var nativeCalls = const <VibeToolCall>[];
            var rawModelParts = const <Map<String, Object?>>[];

            final activeTools = allowTools
                ? registry.declarations
                : const <VibeToolDeclaration>[];
            _recordSentAiContext(
              scopeKey: _globalContextKey,
              title: 'Architecte Transverse · Questions globales',
              systemInstruction: SpecStageAgent.globalQuestionSystemInstruction,
              staticGuide: SpecForgeToolRegistry.toolsGuide(),
              prompt: currentPrompt,
              tools: activeTools,
              attachments: attachments,
              conversationContents: conversationContents,
              enforceJsonResponse: !allowTools,
            );

            final completer = Completer<void>();
            _activeStreamCompleter = completer;
            _beginActiveStreamRound();
            _activeStreamSubscription = _aiService
                .streamTurn(
                  stage: SpecForgeStage.reviewExport,
                  prompt: roundPrompt,
                  attachments: attachments,
                  speedMode: _speedMode,
                  tools: activeTools,
                  conversationContents: conversationContents,
                  enforceJsonResponse: !allowTools,
                  systemInstructionOverride:
                      SpecStageAgent.globalQuestionSystemInstruction,
                  staticGuideOverride: SpecForgeToolRegistry.toolsGuide(),
                )
                .listen(
                  (event) {
                    _recordActiveStreamEvent(event);
                    if (_stopRequested) return;
                    if (event.functionCalls.isNotEmpty) {
                      nativeCalls = event.functionCalls;
                    }
                    if (event.rawModelParts.isNotEmpty) {
                      rawModelParts = event.rawModelParts;
                    }
                    if (event.deltaText.isNotEmpty) {
                      final snap = parser.addChunk(event.deltaText);
                      _streamingMessage = snap.message;
                      if (snap.hasMarkdownDocument) {
                        _streamingStatus =
                            'Rédaction du document Markdown / Mermaid…';
                      } else if (snap.message != null) {
                        _streamingStatus = 'Rédaction de la réponse…';
                      }
                      notifyListeners();
                    }
                  },
                  onError: (Object error, StackTrace stack) {
                    _activeStreamSubscription = null;
                    if (!completer.isCompleted) {
                      completer.completeError(error, stack);
                    }
                  },
                  onDone: () {
                    _activeStreamSubscription = null;
                    if (!completer.isCompleted) {
                      completer.complete();
                    }
                  },
                  cancelOnError: true,
                );

            await completer.future;
            _activeStreamSubscription = null;
            _activeStreamCompleter = null;

            if (_stopRequested) {
              final partialText = parser.snapshot().message?.trim() ?? '';
              final stoppedMsg = SpecChatMessage(
                id: 'gmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partialText.isNotEmpty
                    ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              );
              _project = workingProject.copyWith(
                globalChatMessages: [
                  ...workingProject.globalChatMessages,
                  stoppedMsg,
                ],
              );
              await _persistProject(_project!);
              return;
            }

            List<VibeToolCall> callsToRun = nativeCalls;
            SpecAgentResponse? roundParsed;
            if (callsToRun.isEmpty && parser.rawText.trim().isNotEmpty) {
              roundParsed = SpecAgentResponse.parse(parser.rawText);
              if (roundParsed.uxPatch == null &&
                  roundParsed.qaPatch == null &&
                  roundParsed.costPatch == null &&
                  roundParsed.specPatch == null &&
                  roundParsed.toolCalls.isNotEmpty) {
                callsToRun = roundParsed.toolCalls;
              }
            }

            if (callsToRun.isNotEmpty && allowTools) {
              _streamingMessage = null;
              _streamingStatus =
                  'Outil : ${callsToRun.map((c) => c.name).join(', ')}…';
              notifyListeners();

              final results = await registry.executeAll(callsToRun);
              for (var i = 0; i < callsToRun.length; i++) {
                final call = callsToRun[i];
                final res = results[i];
                turnToolTraces.add(
                  VibeToolTrace(
                    name: call.name,
                    arguments: call.arguments,
                    isError: res.isError,
                    summary: SpecForgeToolRegistry.summarizeResult(call, res),
                  ),
                );
              }
              _streamingToolTraces = List<VibeToolTrace>.unmodifiable(
                turnToolTraces,
              );
              notifyListeners();

              conversationContents.add(<String, Object?>{
                'role': 'model',
                'parts': rawModelParts.isNotEmpty
                    ? rawModelParts
                    : <Map<String, Object?>>[
                        for (final c in callsToRun)
                          <String, Object?>{
                            'functionCall': c.toGeminiFunctionCall(),
                          },
                      ],
              });
              conversationContents.add(<String, Object?>{
                'role': 'user',
                'parts': <Map<String, Object?>>[
                  for (final r in results)
                    <String, Object?>{
                      'functionResponse': <String, Object?>{
                        'name': r.name,
                        'response': r.toGeminiFunctionResponsePayload(),
                      },
                    },
                ],
              });
              roundPrompt =
                  '$roundPrompt\n\nRÉSULTATS DES OUTILS :\n'
                  '${jsonEncode([for (final r in results) r.toJson()])}\n'
                  'Réponds maintenant au format {"message":"...","markdownDocument":null,"askUser":null,"specPatch":null} (ou renseigne "markdownDocument":{"title":"...","markdown":"..."} si un document Markdown/Mermaid est pertinent).';
              continue;
            }

            final response =
                roundParsed ?? SpecAgentResponse.parse(parser.rawText);
            final assistantMessage = SpecChatMessage(
              id: 'gmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              markdownDocument: response.markdownDocument,
            );
            _project = workingProject.copyWith(
              globalChatMessages: [
                ...workingProject.globalChatMessages,
                assistantMessage,
              ],
            );
            await _persistProject(_project!);
            return;
          }
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge Global Q&A] Tentative ${attempt + 1} : $cause',
            stack,
          );
          debugPrint(
            '[SpecForge Global Q&A] Échec tentative ${attempt + 1} : $cause',
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement {"message":"...","markdownDocument":null,"askUser":null,"specPatch":null}.';
            continue;
          }
          final errMessage = SpecChatMessage(
            id: 'gmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: 'Erreur lors de l’analyse du projet : $cause',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          _project = workingProject.copyWith(
            globalChatMessages: [
              ...workingProject.globalChatMessages,
              errMessage,
            ],
          );
          _lastError = cause;
          await _persistProject(_project!);
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingGlobalQuestion = false;
      _sendingStage = null;
      _sendingUxStage = null;
      _sendingQaStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Exécute immédiatement l'analyse de cohérence locale déterministe.
  List<SpecCoherenceIssue> runLocalCoherenceAudit() {
    final current = _project;
    if (current == null) return const <SpecCoherenceIssue>[];
    return SpecCoherenceAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
    );
  }

  /// Exécute immédiatement l'analyse déterministe de cohérence Métier↔UX sur le projet actif.
  List<UxCoherenceIssue> runLocalUxCoherenceAudit() {
    final current = _project;
    if (current == null) return const <UxCoherenceIssue>[];
    return UxCoherenceAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
    );
  }

  /// Exécute immédiatement l'analyse déterministe de couverture 360° et cohérence Métier+UX↔QA sur le projet actif.
  List<QaCoherenceIssue> runLocalQaCoherenceAudit() {
    final current = _project;
    if (current == null) return const <QaCoherenceIssue>[];
    return QaCoherenceAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
    );
  }

  /// Navigue vers l'étape UX [targetStage], valide optionnellement l'étape UX courante
  /// et amorce l'agent spécialisé de [targetStage] si [autoKickoffIfEmpty] vaut `true`
  /// et que sa conversation est vide.
  Future<void> goToUxStage(
    UxForgeStage targetStage, {
    bool validateCurrent = false,
    bool autoKickoffIfEmpty = false,
  }) async {
    final current = _project;
    if (current == null) return;
    final movedUx = current.uxSpec.moveToStage(
      targetStage,
      validateCurrentStage: validateCurrent,
    );
    var effectiveProject = current;
    if (movedUx != current.uxSpec) {
      effectiveProject = current.copyWith(uxSpec: movedUx);
      _project = effectiveProject;
      notifyListeners();
      await _persistProject(effectiveProject);
    }
    if (autoKickoffIfEmpty &&
        !_isSending &&
        effectiveProject.uxSpec.stageStateFor(targetStage).messages.isEmpty) {
      await kickoffUxStageIfEmpty(targetStage);
    }
  }

  /// Déclenche le message initial de l'agent UX spécialisé si l'étape [stage] n'a aucun échange.
  Future<void> kickoffUxStageIfEmpty(UxForgeStage stage) async {
    final current = _project;
    if (current == null || _isSending) return;
    if (current.uxSpec.stageStateFor(stage).messages.isNotEmpty) return;
    final kickoffPrompt = UxPromptBuilder.buildStageKickoffPrompt(
      current,
      stage,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: _uxScopeMode,
    );
    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: switch (stage) {
        UxForgeStage.userJourneys =>
          'Modéliser les parcours utilisateurs à partir des personas et du cahier d’exigence.',
        UxForgeStage.iaNavigation =>
          'Structurer l’architecture de navigation, les routes et la matrice d’accès.',
        UxForgeStage.appShell =>
          'Concevoir les cadres applicatifs partagés (Shells compatibles SuperDesigner) et le thème visuel.',
        UxForgeStage.screenBlueprints =>
          'Concevoir les schémas directeurs d’écrans, zones et interactions.',
        UxForgeStage.documentBlueprints =>
          'Concevoir les modèles de documents éditables A4 / PDF, sections et mentions RG.',
        UxForgeStage.uxReviewExport =>
          'Lancer l’audit de cohérence Métier↔UX et préparer l’export SuperDesigner.',
      },
      promptInput: kickoffPrompt,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Envoie un message utilisateur libre (avec pièces jointes éventuelles) à l'agent de l'étape UX courante.
  Future<void> sendUxUserMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final stage = current.uxSpec.currentStage;
    final effectiveDisplay = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour approfondir cette étape UX.'
              : 'Analyse les pièces jointes et mets à jour la spécification UX correspondante.');
    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: effectiveDisplay,
      promptInput: effectiveDisplay,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` à l'agent de l'étape UX courante.
  Future<void> submitUxAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.uxSpec.currentStage;
    final stageState = current.uxSpec.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMsg = targetMsg.copyWith(
      askUserAnswers: answers,
      askUserUsedDefaults: usedDefaults,
      askUserRequestedMore: askMore,
    );
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = updatedMsg;
    _project = current.copyWith(
      uxSpec: current.uxSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formattedSummary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final displaySummary = askMore
        ? '$formattedSummary\n(+ questions complémentaires demandées)'
        : formattedSummary;

    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: displaySummary,
      promptInput: _buildAskUserPromptInput(formattedSummary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
    );
  }

  /// Ignore un questionnaire UX en appliquant ses valeurs par défaut pour passer à la génération.
  Future<void> skipUxAskUser(String messageId) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.uxSpec.currentStage;
    final stageState = current.uxSpec.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = current.copyWith(
      uxSpec: current.uxSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formatted =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: formatted,
      afterAskUserReply: true,
      forceFollowUpQuestions: false,
    );
  }

  /// Relance manuellement le dernier tour en erreur sur l'étape UX active avec contexte de correction.
  Future<void> retryLastFailedUxTurn() async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.uxSpec.currentStage;
    final messages = current.uxSpec.stageStateFor(stage).messages;
    String retryInput =
        'La tentative précédente a échoué. Corrige le format JSON et applique la mise à jour UX demandée.';
    List<VibeChatAttachment> lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryInput = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: 'Reprise de la génération UX suite à erreur…',
      promptInput:
          '$retryInput\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Efface l'historique conversationnel de l'étape UX active (ou de [stage]) du wizard UX.
  Future<void> clearUxStageChat([UxForgeStage? stage]) async {
    final current = _project;
    if (current == null || _isSending) return;
    final targetStage = stage ?? current.uxSpec.currentStage;
    final stageState = current.uxSpec.stageStateFor(targetStage);
    if (stageState.messages.isEmpty && !stageState.readyToAdvance) return;
    final cleared = current.copyWith(
      uxSpec: current.uxSpec.withStageState(
        stageState.copyWith(
          messages: const <SpecChatMessage>[],
          readyToAdvance: false,
        ),
      ),
    );
    _lastSentAiContexts.remove(_uxStageContextKey(targetStage));
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  Future<void> _runUxAgentTurn({
    required UxForgeStage stage,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'uxmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );

    final initialStageState = initialProject.uxSpec.stageStateFor(stage);
    final withUserMsg = initialProject.copyWith(
      uxSpec: initialProject.uxSpec.withStageState(
        initialStageState.copyWith(
          status: initialStageState.status == SpecStageStatus.notStarted
              ? SpecStageStatus.inProgress
              : initialStageState.status,
          messages: [...initialStageState.messages, userMessage],
        ),
      ),
    );
    _project = withUserMsg;
    _isSending = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingUxStage = stage;
    _sendingQaStage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse par ${stage.agentTitle}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final uxAgent = UxStageAgent.forStage(stage);
    final staticGuide =
        '${uxAgent.patchSchemaGuide}\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: SpecForgeToolRegistry.uxStageToolNames)}';

    var workingProject = withUserMsg;
    final turnScopeMode = _uxScopeMode;
    final baseSnapshotBeforeTurn = initialProject;
    var currentPrompt = UxPromptBuilder.buildTurnPrompt(
      project: initialProject,
      stage: stage,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: turnScopeMode,
      focusedJourneyId: _focusedJourneyId,
      focusedRouteId: _focusedRouteId,
      focusedScreenId: _focusedScreenId,
      focusedDocumentId: _focusedDocumentId,
      focusedZone: _focusedScreenZone,
      toolNames: SpecForgeToolRegistry.uxStageToolNames,
    );

    final priorCauses = <String>[];
    final checkpointSummaries = <String>[];
    final turnToolTraces = <VibeToolTrace>[];
    var recovered = false;

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () =>
          turnScopeMode == UxWorkspaceScopeMode.wholeProject
          ? UxProjectAggregator.resolveEffectiveProject(
              workingProject,
              turnScopeMode,
            )
          : workingProject,
      writeWorkingProject: (next) {
        if (turnScopeMode == UxWorkspaceScopeMode.wholeProject &&
            workingProject.totalFeatureCount > 1) {
          workingProject = UxProjectAggregator.applyConsolidatedUxSpecToProject(
            originalProject: workingProject,
            updatedConsolidatedUx: next.uxSpec,
          );
        } else {
          workingProject = next;
        }
      },
      toolNames: SpecForgeToolRegistry.uxStageToolNames,
    );

    try {
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        debugPrint(
          '[SpecForge UX IA] Tentative ${attempt + 1}/$maxRecoveryAttempts '
          '(${stage.agentTitle}) — prompt ${currentPrompt.length} car., '
          'pièces jointes: ${attachments.length}…',
        );
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }

        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.reviewExport,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour de la spécification UX…',
            writingStatus: 'Rédaction de la réponse…',
            systemInstructionOverride: uxAgent.systemInstruction,
            staticGuideOverride: staticGuide,
            allowedToolNames: SpecForgeToolRegistry.uxStageToolNames,
            contextScopeKey: _uxStageContextKey(stage),
            contextTitle: '${stage.agentTitle} · Étape UX',
          );
          if (response == null) {
            final partialText = parser.snapshot().message?.trim() ?? '';
            if (checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            final stoppedMessage = SpecChatMessage(
              id: 'uxmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partialText.isNotEmpty
                  ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              appliedPatchSummary: checkpointSummaries.join(', '),
            );
            final currentStageState = workingProject.uxSpec.stageStateFor(
              stage,
            );
            _project = workingProject.copyWith(
              uxSpec: workingProject.uxSpec.withStageState(
                currentStageState.copyWith(
                  messages: [...currentStageState.messages, stoppedMessage],
                ),
              ),
            );
            await _persistProject(_project!);
            recovered = true;
            break;
          }
          parsedResponse = response;

          var updatedProject = workingProject;
          var patchSummary = '';
          final hasUxPatch =
              response.uxPatch != null && response.uxPatch!.isNotEmpty;
          final hasSpecPatch =
              response.specPatch != null && response.specPatch!.isNotEmpty;

          if (hasUxPatch || hasSpecPatch) {
            final UxPatchResult applied;
            if (turnScopeMode == UxWorkspaceScopeMode.wholeProject &&
                workingProject.totalFeatureCount > 1) {
              final projected = UxProjectAggregator.buildWholeProjectProjection(
                workingProject,
              );
              final uxApplied = UxPatchApplier.apply(
                projected,
                uxPatch: response.uxPatch,
                specPatch: null,
              );
              var routed = UxProjectAggregator.applyConsolidatedUxSpecToProject(
                originalProject: workingProject,
                updatedConsolidatedUx: uxApplied.project.uxSpec,
              );
              final summaryParts = <String>[
                if (uxApplied.summary.isNotEmpty) uxApplied.summary,
              ];
              if (hasSpecPatch) {
                final specApplied = UxPatchApplier.apply(
                  routed,
                  uxPatch: null,
                  specPatch: response.specPatch,
                );
                routed = specApplied.project;
                if (specApplied.summary.isNotEmpty) {
                  summaryParts.add(specApplied.summary);
                }
              }
              applied = UxPatchResult(
                project: routed,
                summary: summaryParts.join(', '),
              );
            } else {
              applied = UxPatchApplier.apply(
                workingProject,
                uxPatch: response.uxPatch,
                specPatch: response.specPatch,
              );
            }
            final didMutate = applied.project != workingProject;
            if (didMutate || checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            updatedProject = applied.project;
            patchSummary = [
              ...checkpointSummaries,
              if (didMutate && applied.summary.isNotEmpty) applied.summary,
            ].join(', ');
          } else if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
            patchSummary = checkpointSummaries.join(', ');
          }

          final assistantMessage = SpecChatMessage(
            id: 'uxmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            stageReadyToAdvance: response.stageReadyToAdvance,
          );

          final currentStageState = updatedProject.uxSpec.stageStateFor(stage);
          updatedProject = updatedProject.copyWith(
            uxSpec: updatedProject.uxSpec.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, assistantMessage],
                stageSummary: response.stageSummary.isNotEmpty
                    ? response.stageSummary
                    : currentStageState.stageSummary,
                readyToAdvance:
                    response.stageReadyToAdvance ||
                    currentStageState.readyToAdvance,
              ),
            ),
          );

          _project = updatedProject;
          await _persistProject(updatedProject);
          recovered = true;
          break;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );

          debugPrint(
            '[SpecForge UX IA] Échec tentative ${attempt + 1}/$maxRecoveryAttempts '
            '(${stage.agentTitle}) : $cause',
          );
          saveError(
            '[SpecForge UX IA] Tentative ${attempt + 1}/$maxRecoveryAttempts '
            '(${stage.name}) : $cause',
            stack,
          );

          final salvage = UxPatchApplier.salvageFailedAttempt(
            workingProject: workingProject,
            rawResponse: parser.rawText,
            decodedUxPatch: parsedResponse?.uxPatch,
            decodedSpecPatch: parsedResponse?.specPatch,
          );
          if (salvage.hasCheckpoint) {
            workingProject = salvage.checkpointProject;
            if (salvage.appliedSummary.isNotEmpty) {
              checkpointSummaries.add(salvage.appliedSummary);
            }
            _project = workingProject;
            notifyListeners();
          }

          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            debugPrint(
              salvage.hasCheckpoint
                  ? '[SpecForge UX IA] Checkpoint partiel conservé (${salvage.appliedSummary}), relance delta…'
                  : '[SpecForge UX IA] Aucun checkpoint partiel, relance corrective…',
            );

            final refreshedTurnPrompt = UxPromptBuilder.buildTurnPrompt(
              project: workingProject,
              stage: stage,
              userInput: promptInput,
              questioningLevel: _questioningLevel,
              afterAskUserReply: afterAskUserReply || salvage.hasCheckpoint,
              forceFollowUpQuestions: forceFollowUpQuestions,
              companyGlossary: _companyGlossary,
              modelPreferencesOverride: _modelPreferences,
              scopeMode: turnScopeMode,
              focusedJourneyId: _focusedJourneyId,
              focusedRouteId: _focusedRouteId,
              focusedScreenId: _focusedScreenId,
              focusedDocumentId: _focusedDocumentId,
              focusedZone: _focusedScreenZone,
              toolNames: SpecForgeToolRegistry.uxStageToolNames,
            );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: refreshedTurnPrompt,
              priorCauses: priorCauses,
              salvage: salvage,
              rawFailedResponse: parser.rawText,
            );
            continue;
          }

          if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
          }

          final failedDetail = priorCauses.length > 1
              ? priorCauses.join('\n')
              : cause;
          final errMessage = SpecChatMessage(
            id: 'uxmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text:
                'Erreur lors de l’appel à ${stage.agentTitle} '
                '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n$failedDetail',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            appliedPatchSummary: checkpointSummaries.join(', '),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          final currentStageState = workingProject.uxSpec.stageStateFor(stage);
          _project = workingProject.copyWith(
            uxSpec: workingProject.uxSpec.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, errMessage],
              ),
            ),
          );
          _lastError = cause;
          await _persistProject(_project!);
          break;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }

      if (!recovered && _lastError != null) {
        debugPrint(
          '[SpecForge UX IA] Fin du tour en erreur (${stage.agentTitle}) : $_lastError',
        );
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingUxStage = null;
      _sendingQaStage = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Navigue vers l'étape QA [targetStage], valide optionnellement l'étape QA courante
  /// et amorce l'agent spécialisé de [targetStage] si [autoKickoffIfEmpty] vaut `true`
  /// et que sa conversation est vide.
  Future<void> goToQaStage(
    QaForgeStage targetStage, {
    bool validateCurrent = false,
    bool autoKickoffIfEmpty = false,
  }) async {
    final current = _project;
    if (current == null) return;
    final movedQa = current.qaSpec.moveToStage(
      targetStage,
      validateCurrentStage: validateCurrent,
    );
    var effectiveProject = current;
    if (movedQa != current.qaSpec) {
      effectiveProject = current.copyWith(qaSpec: movedQa);
      await updateProject(effectiveProject, recordUndo: false);
    }
    if (autoKickoffIfEmpty &&
        !_isSending &&
        effectiveProject.qaSpec.stageStateFor(targetStage).messages.isEmpty) {
      await kickoffQaStageIfEmpty(targetStage);
    }
  }

  /// Déclenche le message initial de l'agent QA spécialisé si l'étape [stage] n'a aucun échange.
  Future<void> kickoffQaStageIfEmpty(QaForgeStage stage) async {
    final current = _project;
    if (current == null || _isSending) return;
    if (current.qaSpec.stageStateFor(stage).messages.isNotEmpty) return;
    final kickoffPrompt = QaPromptBuilder.buildStageKickoffPrompt(
      current,
      stage,
      modelPreferencesOverride: _modelPreferences,
    );
    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: switch (stage) {
        QaForgeStage.testFixtures => 'Concevoir les jeux d’essais déterministes et cas aux bornes à partir du modèle métier.',
        QaForgeStage.gherkinFeatures => 'Structurer les fonctionnalités et scénarios Gherkin BDD exécutables (.feature).',
        QaForgeStage.tddSuites => 'Formaliser les suites unitaires TDD Arrange / Act / Assert en progression Red → Green → Refactor.',
        QaForgeStage.qaReviewExport => 'Lancer l’audit de couverture 360° Métier+UX↔QA et préparer l’export BDD/TDD.',
      },
      promptInput: kickoffPrompt,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Envoie un message utilisateur libre (avec pièces jointes éventuelles) à l'agent de l'étape QA courante.
  Future<void> sendQaUserMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final stage = current.qaSpec.currentStage;
    final effectiveDisplay = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour approfondir cette étape QA.'
              : 'Analyse les pièces jointes et mets à jour les spécifications BDD / TDD correspondantes.');
    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: effectiveDisplay,
      promptInput: effectiveDisplay,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` à l'agent de l'étape QA courante.
  Future<void> submitQaAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.qaSpec.currentStage;
    final stageState = current.qaSpec.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMsg = targetMsg.copyWith(
      askUserAnswers: answers,
      askUserUsedDefaults: usedDefaults,
      askUserRequestedMore: askMore,
    );
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = updatedMsg;
    _project = current.copyWith(
      qaSpec: current.qaSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formattedSummary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final displaySummary = askMore
        ? '$formattedSummary\n(+ questions complémentaires demandées)'
        : formattedSummary;

    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: displaySummary,
      promptInput: _buildAskUserPromptInput(formattedSummary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
    );
  }

  /// Ignore un questionnaire QA en appliquant ses valeurs par défaut pour passer à la génération.
  Future<void> skipQaAskUser(String messageId) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.qaSpec.currentStage;
    final stageState = current.qaSpec.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = current.copyWith(
      qaSpec: current.qaSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formatted =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: formatted,
      afterAskUserReply: true,
      forceFollowUpQuestions: false,
    );
  }

  /// Relance manuellement le dernier tour en erreur sur l'étape QA active avec contexte de correction.
  Future<void> retryLastFailedQaTurn() async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.qaSpec.currentStage;
    final messages = current.qaSpec.stageStateFor(stage).messages;
    String retryInput =
        'La tentative précédente a échoué. Corrige le format JSON et applique la mise à jour QA demandée.';
    List<VibeChatAttachment> lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryInput = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: 'Reprise de la génération QA suite à erreur…',
      promptInput:
          '$retryInput\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Efface l'historique conversationnel de l'étape QA active (ou de [stage]) du wizard QA.
  Future<void> clearQaStageChat([QaForgeStage? stage]) async {
    final current = _project;
    if (current == null || _isSending) return;
    final targetStage = stage ?? current.qaSpec.currentStage;
    final stageState = current.qaSpec.stageStateFor(targetStage);
    if (stageState.messages.isEmpty && !stageState.readyToAdvance) return;
    final cleared = current.copyWith(
      qaSpec: current.qaSpec.withStageState(
        stageState.copyWith(
          messages: const <SpecChatMessage>[],
          readyToAdvance: false,
        ),
      ),
    );
    _lastSentAiContexts.remove(_qaStageContextKey(targetStage));
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  Future<void> _runQaAgentTurn({
    required QaForgeStage stage,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'qamsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );

    final initialStageState = initialProject.qaSpec.stageStateFor(stage);
    final withUserMsg = initialProject.copyWith(
      qaSpec: initialProject.qaSpec.withStageState(
        initialStageState.copyWith(
          status: initialStageState.status == SpecStageStatus.notStarted
              ? SpecStageStatus.inProgress
              : initialStageState.status,
          messages: [...initialStageState.messages, userMessage],
        ),
      ),
    );
    _project = withUserMsg;
    _isSending = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingQaStage = stage;
    _sendingUxStage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse par ${stage.agentTitle}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final qaAgent = QaStageAgent.forStage(stage);
    final staticGuide =
        '${qaAgent.patchSchemaGuide}\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: SpecForgeToolRegistry.qaStageToolNames)}';

    var workingProject = withUserMsg;
    final baseSnapshotBeforeTurn = initialProject;
    var currentPrompt = QaPromptBuilder.buildTurnPrompt(
      project: initialProject,
      stage: stage,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      focusedFixtureId: _focusedFixtureId,
      focusedFeatureId: _focusedFeatureId,
      focusedScenarioId: _focusedScenarioId,
      focusedTddSuiteId: _focusedTddSuiteId,
      toolNames: SpecForgeToolRegistry.qaStageToolNames,
    );

    final priorCauses = <String>[];
    final checkpointSummaries = <String>[];
    final turnToolTraces = <VibeToolTrace>[];
    var recovered = false;

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () => workingProject,
      writeWorkingProject: (next) => workingProject = next,
      toolNames: SpecForgeToolRegistry.qaStageToolNames,
    );

    try {
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        debugPrint(
          '[SpecForge QA IA] Tentative ${attempt + 1}/$maxRecoveryAttempts '
          '(${stage.agentTitle}) — prompt ${currentPrompt.length} car., '
          'pièces jointes: ${attachments.length}…',
        );
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }

        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.reviewExport,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des tests BDD / TDD…',
            writingStatus: 'Rédaction de la réponse…',
            systemInstructionOverride: qaAgent.systemInstruction,
            staticGuideOverride: staticGuide,
            allowedToolNames: SpecForgeToolRegistry.qaStageToolNames,
            contextScopeKey: _qaStageContextKey(stage),
            contextTitle: '${stage.agentTitle} · Étape QA',
          );
          if (response == null) {
            final partialText = parser.snapshot().message?.trim() ?? '';
            if (checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            final stoppedMessage = SpecChatMessage(
              id: 'qamsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partialText.isNotEmpty
                  ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              appliedPatchSummary: checkpointSummaries.join(', '),
            );
            final currentStageState = workingProject.qaSpec.stageStateFor(
              stage,
            );
            _project = workingProject.copyWith(
              qaSpec: workingProject.qaSpec.withStageState(
                currentStageState.copyWith(
                  messages: [...currentStageState.messages, stoppedMessage],
                ),
              ),
            );
            await _persistProject(_project!);
            recovered = true;
            break;
          }
          parsedResponse = response;

          var updatedProject = workingProject;
          var patchSummary = '';
          final hasQaPatch =
              response.qaPatch != null && response.qaPatch!.isNotEmpty;
          final hasSpecPatch =
              response.specPatch != null && response.specPatch!.isNotEmpty;

          if (hasQaPatch || hasSpecPatch) {
            final applied = QaPatchApplier.apply(
              workingProject,
              qaPatch: response.qaPatch,
              specPatch: response.specPatch,
            );
            final didMutate = applied.project != workingProject;
            if (didMutate || checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            updatedProject = applied.project;
            patchSummary = [
              ...checkpointSummaries,
              if (didMutate && applied.summary.isNotEmpty) applied.summary,
            ].join(', ');
          } else if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
            patchSummary = checkpointSummaries.join(', ');
          }

          final assistantMessage = SpecChatMessage(
            id: 'qamsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            stageReadyToAdvance: response.stageReadyToAdvance,
          );

          final currentStageState = updatedProject.qaSpec.stageStateFor(stage);
          updatedProject = updatedProject.copyWith(
            qaSpec: updatedProject.qaSpec.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, assistantMessage],
                stageSummary: response.stageSummary.isNotEmpty
                    ? response.stageSummary
                    : currentStageState.stageSummary,
                readyToAdvance:
                    response.stageReadyToAdvance ||
                    currentStageState.readyToAdvance,
              ),
            ),
          );

          _project = updatedProject;
          await _persistProject(updatedProject);
          recovered = true;
          break;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );

          debugPrint(
            '[SpecForge QA IA] Échec tentative ${attempt + 1}/$maxRecoveryAttempts '
            '(${stage.agentTitle}) : $cause',
          );
          saveError(
            '[SpecForge QA IA] Tentative ${attempt + 1}/$maxRecoveryAttempts '
            '(${stage.name}) : $cause',
            stack,
          );

          final salvage = QaPatchApplier.salvageFailedAttempt(
            workingProject: workingProject,
            rawResponse: parser.rawText,
            decodedQaPatch: parsedResponse?.qaPatch,
            decodedSpecPatch: parsedResponse?.specPatch,
          );
          if (salvage.hasCheckpoint) {
            workingProject = salvage.checkpointProject;
            if (salvage.appliedSummary.isNotEmpty) {
              checkpointSummaries.add(salvage.appliedSummary);
            }
            _project = workingProject;
            notifyListeners();
          }

          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            debugPrint(
              salvage.hasCheckpoint
                  ? '[SpecForge QA IA] Checkpoint partiel conservé (${salvage.appliedSummary}), relance delta…'
                  : '[SpecForge QA IA] Aucun checkpoint partiel, relance corrective…',
            );

            final refreshedTurnPrompt = QaPromptBuilder.buildTurnPrompt(
              project: workingProject,
              stage: stage,
              userInput: promptInput,
              questioningLevel: _questioningLevel,
              afterAskUserReply: afterAskUserReply || salvage.hasCheckpoint,
              forceFollowUpQuestions: forceFollowUpQuestions,
              companyGlossary: _companyGlossary,
              modelPreferencesOverride: _modelPreferences,
              focusedFixtureId: _focusedFixtureId,
              focusedFeatureId: _focusedFeatureId,
              focusedScenarioId: _focusedScenarioId,
              focusedTddSuiteId: _focusedTddSuiteId,
              toolNames: SpecForgeToolRegistry.qaStageToolNames,
            );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: refreshedTurnPrompt,
              priorCauses: priorCauses,
              salvage: salvage,
              rawFailedResponse: parser.rawText,
            );
            continue;
          }

          if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
          }

          final failedDetail = priorCauses.length > 1
              ? priorCauses.join('\n')
              : cause;
          final errMessage = SpecChatMessage(
            id: 'qamsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text:
                'Erreur lors de l’appel à ${stage.agentTitle} '
                '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n$failedDetail',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            appliedPatchSummary: checkpointSummaries.join(', '),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          final currentStageState = workingProject.qaSpec.stageStateFor(stage);
          _project = workingProject.copyWith(
            qaSpec: workingProject.qaSpec.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, errMessage],
              ),
            ),
          );
          _lastError = cause;
          await _persistProject(_project!);
          break;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }

      if (!recovered && _lastError != null) {
        debugPrint(
          '[SpecForge QA IA] Fin du tour en erreur (${stage.agentTitle}) : $_lastError',
        );
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingQaStage = null;
      _sendingCostStage = null;
      _sendingUxStage = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Navigue vers l'étape Coûts [targetStage], valide optionnellement l'étape courante
  /// et amorce l'agent spécialisé de [targetStage] si [autoKickoffIfEmpty] vaut `true`.
  Future<void> goToCostStage(
    CostForgeStage targetStage, {
    bool validateCurrent = false,
    bool autoKickoffIfEmpty = false,
  }) async {
    final current = _project;
    if (current == null) return;
    final movedCost = current.costSpec.moveToStage(
      targetStage,
      validateCurrentStage: validateCurrent,
    );
    var effectiveProject = current;
    if (movedCost != current.costSpec) {
      effectiveProject = current.copyWith(costSpec: movedCost);
      await updateProject(effectiveProject, recordUndo: false);
    }
    if (autoKickoffIfEmpty &&
        !_isSending &&
        effectiveProject.costSpec.stageStateFor(targetStage).messages.isEmpty) {
      await kickoffCostStageIfEmpty(targetStage);
    }
  }

  /// Déclenche le message initial de l'agent FinOps spécialisé si l'étape [stage] n'a aucun échange.
  Future<void> kickoffCostStageIfEmpty(CostForgeStage stage) async {
    final current = _project;
    if (current == null || _isSending) return;
    if (current.costSpec.stageStateFor(stage).messages.isNotEmpty) return;
    final kickoffPrompt = CostPromptBuilder.buildStageKickoffPrompt(
      current,
      stage,
      enterpriseRateCard: _enterpriseRateCard,
      modelPreferencesOverride: _modelPreferences,
    );
    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: switch (stage) {
        CostForgeStage.rateCardAssumptions => 'Calibrer les hypothèses, la grille TJM, le mode de réalisation et les gains IA du projet.',
        CostForgeStage.buildWbs => 'Chiffrer la structure de découpage Build (WBS) en jours/homme PERT et par lot MoSCoW.',
        CostForgeStage.runOpex => 'Dimensionner les coûts récurrents Run, Cloud, APIs/LLM, licences et TMA/MCO.',
        CostForgeStage.tcoReviewExport => 'Auditer les risques financiers (EMV), la cohérence du chiffrage et la synthèse TCO à 1, 3 et 5 ans.',
      },
      promptInput: kickoffPrompt,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Envoie un message utilisateur libre (avec pièces jointes éventuelles) à l'agent de l'étape Coûts courante.
  Future<void> sendCostUserMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final stage = current.costSpec.currentStage;
    final effectiveDisplay = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner cette étape de chiffrage IT.'
              : 'Analyse les pièces jointes et mets à jour le chiffrage IT correspondant.');
    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: effectiveDisplay,
      promptInput: effectiveDisplay,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` à l'agent de l'étape Coûts courante.
  Future<void> submitCostAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.costSpec.currentStage;
    final stageState = current.costSpec.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMsg = targetMsg.copyWith(
      askUserAnswers: answers,
      askUserUsedDefaults: usedDefaults,
      askUserRequestedMore: askMore,
    );
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = updatedMsg;
    _project = current.copyWith(
      costSpec: current.costSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formattedSummary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final displaySummary = askMore
        ? '$formattedSummary\n(+ questions complémentaires demandées)'
        : formattedSummary;

    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: displaySummary,
      promptInput: _buildAskUserPromptInput(formattedSummary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
    );
  }

  /// Ignore un questionnaire Coûts en appliquant ses valeurs par défaut pour passer à la génération.
  Future<void> skipCostAskUser(String messageId) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.costSpec.currentStage;
    final stageState = current.costSpec.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = current.copyWith(
      costSpec: current.costSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formatted =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: formatted,
      afterAskUserReply: true,
      forceFollowUpQuestions: false,
    );
  }

  /// Relance manuellement le dernier tour en erreur sur l'étape Coûts active avec contexte de correction.
  Future<void> retryLastFailedCostTurn() async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.costSpec.currentStage;
    final messages = current.costSpec.stageStateFor(stage).messages;
    String retryInput =
        'La tentative précédente a échoué. Corrige le format JSON et applique la mise à jour du chiffrage IT demandée.';
    List<VibeChatAttachment> lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryInput = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: 'Reprise de la génération FinOps suite à erreur…',
      promptInput:
          '$retryInput\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Efface l'historique conversationnel de l'étape Coûts active (ou de [stage]) du wizard Coûts.
  Future<void> clearCostStageChat([CostForgeStage? stage]) async {
    final current = _project;
    if (current == null || _isSending) return;
    final targetStage = stage ?? current.costSpec.currentStage;
    final stageState = current.costSpec.stageStateFor(targetStage);
    if (stageState.messages.isEmpty && !stageState.readyToAdvance) return;
    final cleared = current.copyWith(
      costSpec: current.costSpec.withStageState(
        stageState.copyWith(
          messages: const <SpecChatMessage>[],
          readyToAdvance: false,
        ),
      ),
    );
    _lastSentAiContexts.remove(_costStageContextKey(targetStage));
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  Future<void> _runCostAgentTurn({
    required CostForgeStage stage,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'costmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );

    final initialStageState = initialProject.costSpec.stageStateFor(stage);
    final withUserMsg = initialProject.copyWith(
      costSpec: initialProject.costSpec.withStageState(
        initialStageState.copyWith(
          status: initialStageState.status == SpecStageStatus.notStarted
              ? SpecStageStatus.inProgress
              : initialStageState.status,
          messages: [...initialStageState.messages, userMessage],
        ),
      ),
    );
    _project = withUserMsg;
    _isSending = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingCostStage = stage;
    _sendingQaStage = null;
    _sendingUxStage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse par ${stage.agentTitle}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final costAgent = CostStageAgent.forStage(stage);
    final staticGuide = CostPromptBuilder.buildStaticGuide(stage);

    var workingProject = withUserMsg;
    final baseSnapshotBeforeTurn = initialProject;
    var currentPrompt = CostPromptBuilder.buildTurnPrompt(
      project: initialProject,
      stage: stage,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      enterpriseRateCard: _enterpriseRateCard,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      focusedProfileId: _focusedCostProfileId,
      focusedWbsItemId: _focusedWbsItemId,
      focusedRunItemId: _focusedRunItemId,
      focusedRiskItemId: _focusedRiskItemId,
      toolNames: SpecForgeToolRegistry.costStageToolNames,
    );

    final priorCauses = <String>[];
    final checkpointSummaries = <String>[];
    final turnToolTraces = <VibeToolTrace>[];
    var recovered = false;

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () => workingProject,
      writeWorkingProject: (next) => workingProject = next,
      toolNames: SpecForgeToolRegistry.costStageToolNames,
    );

    try {
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        debugPrint(
          '[SpecForge Cost IA] Tentative ${attempt + 1}/$maxRecoveryAttempts '
          '(${stage.agentTitle}) — prompt ${currentPrompt.length} car., '
          'pièces jointes: ${attachments.length}…',
        );
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }

        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.reviewExport,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour du chiffrage FinOps…',
            writingStatus: 'Rédaction de la réponse…',
            systemInstructionOverride: costAgent.systemInstruction,
            staticGuideOverride: staticGuide,
            allowedToolNames: SpecForgeToolRegistry.costStageToolNames,
            contextScopeKey: _costStageContextKey(stage),
            contextTitle: '${stage.agentTitle} · Étape Chiffrage',
          );
          if (response == null) {
            final partialText = parser.snapshot().message?.trim() ?? '';
            if (checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            final stoppedMessage = SpecChatMessage(
              id: 'costmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partialText.isNotEmpty
                  ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              appliedPatchSummary: checkpointSummaries.join(', '),
            );
            final currentStageState = workingProject.costSpec.stageStateFor(
              stage,
            );
            _project = workingProject.copyWith(
              costSpec: workingProject.costSpec.withStageState(
                currentStageState.copyWith(
                  messages: [...currentStageState.messages, stoppedMessage],
                ),
              ),
            );
            await _persistProject(_project!);
            recovered = true;
            break;
          }
          parsedResponse = response;

          var updatedProject = workingProject;
          var patchSummary = '';
          final hasCostPatch =
              response.costPatch != null && response.costPatch!.isNotEmpty;
          final hasSpecPatch =
              response.specPatch != null && response.specPatch!.isNotEmpty;

          if (hasCostPatch || hasSpecPatch) {
            final applied = CostPatchApplier.apply(
              workingProject,
              costPatch: response.costPatch,
              specPatch: response.specPatch,
            );
            final didMutate = applied.project != workingProject;
            if (didMutate || checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            updatedProject = applied.project;
            patchSummary = [
              ...checkpointSummaries,
              if (didMutate && applied.summary.isNotEmpty) applied.summary,
            ].join(', ');
          } else if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
            patchSummary = checkpointSummaries.join(', ');
          }

          final assistantMessage = SpecChatMessage(
            id: 'costmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            stageReadyToAdvance: response.stageReadyToAdvance,
          );

          final currentStageState = updatedProject.costSpec.stageStateFor(
            stage,
          );
          updatedProject = updatedProject.copyWith(
            costSpec: updatedProject.costSpec.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, assistantMessage],
                stageSummary: response.stageSummary.isNotEmpty
                    ? response.stageSummary
                    : currentStageState.stageSummary,
                readyToAdvance:
                    response.stageReadyToAdvance ||
                    currentStageState.readyToAdvance,
              ),
            ),
          );

          _project = updatedProject;
          await _persistProject(updatedProject);
          recovered = true;
          break;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );

          debugPrint(
            '[SpecForge Cost IA] Échec tentative ${attempt + 1}/$maxRecoveryAttempts '
            '(${stage.agentTitle}) : $cause',
          );
          saveError(
            '[SpecForge Cost IA] Tentative ${attempt + 1}/$maxRecoveryAttempts '
            '(${stage.name}) : $cause',
            stack,
          );

          final salvage = CostPatchApplier.salvageFailedAttempt(
            workingProject: workingProject,
            rawResponse: parser.rawText,
            decodedCostPatch: parsedResponse?.costPatch,
            decodedSpecPatch: parsedResponse?.specPatch,
          );
          if (salvage.hasCheckpoint) {
            workingProject = salvage.checkpointProject;
            if (salvage.appliedSummary.isNotEmpty) {
              checkpointSummaries.add(salvage.appliedSummary);
            }
            _project = workingProject;
            notifyListeners();
          }

          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            final refreshedTurnPrompt = CostPromptBuilder.buildTurnPrompt(
              project: workingProject,
              stage: stage,
              userInput: promptInput,
              questioningLevel: _questioningLevel,
              afterAskUserReply: afterAskUserReply || salvage.hasCheckpoint,
              forceFollowUpQuestions: forceFollowUpQuestions,
              enterpriseRateCard: _enterpriseRateCard,
              companyGlossary: _companyGlossary,
              modelPreferencesOverride: _modelPreferences,
              focusedProfileId: _focusedCostProfileId,
              focusedWbsItemId: _focusedWbsItemId,
              focusedRunItemId: _focusedRunItemId,
              focusedRiskItemId: _focusedRiskItemId,
              toolNames: SpecForgeToolRegistry.costStageToolNames,
            );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: refreshedTurnPrompt,
              priorCauses: priorCauses,
              salvage: salvage,
              rawFailedResponse: parser.rawText,
            );
            continue;
          }

          if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
          }

          final failedDetail = priorCauses.length > 1
              ? priorCauses.join('\n')
              : cause;
          final errMessage = SpecChatMessage(
            id: 'costmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text:
                'Erreur lors de l’appel à ${stage.agentTitle} '
                '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n$failedDetail',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            appliedPatchSummary: checkpointSummaries.join(', '),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          final currentStageState = workingProject.costSpec.stageStateFor(
            stage,
          );
          _project = workingProject.copyWith(
            costSpec: workingProject.costSpec.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, errMessage],
              ),
            ),
          );
          _lastError = cause;
          await _persistProject(_project!);
          break;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }

      if (!recovered && _lastError != null) {
        debugPrint(
          '[SpecForge Cost IA] Fin du tour en erreur (${stage.agentTitle}) : $_lastError',
        );
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingCostStage = null;
      _sendingQaStage = null;
      _sendingUxStage = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<void> _runAgentTurn({
    required SpecForgeStage stage,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'msg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );

    final initialStageState = initialProject.stageStateFor(stage);
    final withUserMsg = initialProject.withStageState(
      initialStageState.copyWith(
        status: initialStageState.status == SpecStageStatus.notStarted
            ? SpecStageStatus.inProgress
            : initialStageState.status,
        messages: [...initialStageState.messages, userMessage],
      ),
    );
    _project = withUserMsg;
    if (stage == SpecForgeStage.lexicon) {
      _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    }
    _isSending = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = stage;
    _sendingUxStage = null;
    _sendingQaStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse par ${stage.agentTitle}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    var workingProject = withUserMsg;
    final baseSnapshotBeforeTurn = initialProject;
    void syncLexiconTurnChanges(SpecLexicon nextLexicon) {
      final diff = LexiconAiTurnChanges.diff(
        before: baseSnapshotBeforeTurn.lexicon,
        after: nextLexicon,
      );
      if (stage == SpecForgeStage.lexicon || diff.hasChanges) {
        _lexiconAiTurnChanges = diff;
      }
    }
    var currentPrompt = SpecPromptBuilder.buildTurnPrompt(
      project: initialProject,
      stage: stage,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      companyGlossary: _companyGlossary,
      domainCatalog: _domainCatalog,
      modelPreferencesOverride: _modelPreferences,
      focusedObjectId: _focusedObjectId,
      focusedAttributePath: _focusedAttributePath,
      businessObjectFilter: _businessObjectFilter,
      focusedEventStormFlowId: _focusedEventStormFlowId,
      focusedEventStormNodeId: _focusedEventStormNodeId,
      focusedExampleStoryId: _focusedExampleStoryId,
    );

    final priorCauses = <String>[];
    final checkpointSummaries = <String>[];
    final turnToolTraces = <VibeToolTrace>[];
    var recovered = false;

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () => workingProject,
      writeWorkingProject: (next) => workingProject = next,
    );

    try {
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        debugPrint(
          '[SpecForge IA] Tentative ${attempt + 1}/$maxRecoveryAttempts '
          '(${stage.agentTitle}) — prompt ${currentPrompt.length} car., '
          'pièces jointes: ${attachments.length}…',
        );
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }

        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: stage,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            contextScopeKey: _specStageContextKey(stage),
            contextTitle: '${stage.agentTitle} · Étape Spec',
          );
          if (response == null) {
            final partialText = parser.snapshot().message?.trim() ?? '';
            if (checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            final stoppedMessage = SpecChatMessage(
              id: 'msg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partialText.isNotEmpty
                  ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              appliedPatchSummary: checkpointSummaries.join(', '),
            );
            final currentStageState = workingProject.stageStateFor(stage);
            _project = workingProject.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, stoppedMessage],
              ),
            );
            syncLexiconTurnChanges(_project!.lexicon);
            await _persistProject(_project!);
            recovered = true;
            break;
          }
          parsedResponse = response;

          var updatedProject = workingProject;
          var patchSummary = '';

          if (response.specPatch != null && response.specPatch!.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
            final applied = SpecPatchApplier.apply(
              workingProject,
              response.specPatch!,
              domainCatalog: _domainCatalog,
            );
            updatedProject = applied.project;
            patchSummary = [
              ...checkpointSummaries,
              if (applied.summary.isNotEmpty) applied.summary,
            ].join(', ');
          } else if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
            patchSummary = checkpointSummaries.join(', ');
          }

          final assistantMessage = SpecChatMessage(
            id: 'msg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            stageReadyToAdvance: response.stageReadyToAdvance,
          );

          final currentStageState = updatedProject.stageStateFor(stage);
          updatedProject = updatedProject.withStageState(
            currentStageState.copyWith(
              messages: [...currentStageState.messages, assistantMessage],
              stageSummary: response.stageSummary.isNotEmpty
                  ? response.stageSummary
                  : currentStageState.stageSummary,
              readyToAdvance:
                  response.stageReadyToAdvance ||
                  currentStageState.readyToAdvance,
            ),
          );

          _project = updatedProject;
          syncLexiconTurnChanges(updatedProject.lexicon);
          await _persistProject(updatedProject);
          recovered = true;
          break;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );

          debugPrint(
            '[SpecForge IA] Échec tentative ${attempt + 1}/$maxRecoveryAttempts '
            '(${stage.agentTitle}) : $cause',
          );
          saveError(
            '[SpecForge IA] Tentative ${attempt + 1}/$maxRecoveryAttempts '
            '(${stage.name}) : $cause',
            stack,
          );

          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            final salvage = SpecDeltaRecovery.salvageFailedAttempt(
              workingProject: workingProject,
              rawResponse: parser.rawText,
              decodedPatch: parsedResponse?.specPatch,
              domainCatalog: _domainCatalog,
            );
            if (salvage.hasCheckpoint) {
              workingProject = salvage.checkpointProject;
              if (salvage.appliedSummary.isNotEmpty) {
                checkpointSummaries.add(salvage.appliedSummary);
              }
              _project = workingProject;
              syncLexiconTurnChanges(workingProject.lexicon);
              notifyListeners();
              debugPrint(
                '[SpecForge IA] Checkpoint partiel conservé '
                '(${salvage.appliedSummary}), relance delta…',
              );
            } else {
              debugPrint(
                '[SpecForge IA] Aucun checkpoint partiel, relance corrective…',
              );
            }

            final refreshedTurnPrompt = SpecPromptBuilder.buildTurnPrompt(
              project: workingProject,
              stage: stage,
              userInput: promptInput,
              questioningLevel: _questioningLevel,
              afterAskUserReply: afterAskUserReply || salvage.hasCheckpoint,
              forceFollowUpQuestions: forceFollowUpQuestions,
              companyGlossary: _companyGlossary,
              domainCatalog: _domainCatalog,
              modelPreferencesOverride: _modelPreferences,
              focusedObjectId: _focusedObjectId,
              focusedAttributePath: _focusedAttributePath,
              businessObjectFilter: _businessObjectFilter,
              focusedEventStormFlowId: _focusedEventStormFlowId,
              focusedEventStormNodeId: _focusedEventStormNodeId,
              focusedExampleStoryId: _focusedExampleStoryId,
            );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: refreshedTurnPrompt,
              priorCauses: priorCauses,
              salvage: salvage,
              rawFailedResponse: parser.rawText,
            );
            continue;
          }

          if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
          }

          final failedDetail = priorCauses.length > 1
              ? priorCauses.join('\n')
              : cause;
          final errMessage = SpecChatMessage(
            id: 'msg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text:
                'Erreur lors de l’appel à ${stage.agentTitle} '
                '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n$failedDetail',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            appliedPatchSummary: checkpointSummaries.join(', '),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          final currentStageState = workingProject.stageStateFor(stage);
          _project = workingProject.withStageState(
            currentStageState.copyWith(
              messages: [...currentStageState.messages, errMessage],
            ),
          );
          syncLexiconTurnChanges(_project!.lexicon);
          _lastError = cause;
          await _persistProject(_project!);
          break;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }

      if (!recovered && _lastError != null) {
        debugPrint(
          '[SpecForge IA] Fin du tour en erreur (${stage.agentTitle}) : $_lastError',
        );
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingStage = null;
      _sendingUxStage = null;
      _sendingQaStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  VibeAppToolRegistry _buildProjectToolRegistry({
    required SpecForgeProject Function() readWorkingProject,
    required void Function(SpecForgeProject next) writeWorkingProject,
    Set<String>? toolNames,
  }) {
    if (_customToolRegistry != null) return _customToolRegistry;
    return SpecForgeToolRegistry.build(
      readProject: readWorkingProject,
      readCompanyGlossary: () => _companyGlossary,
      readDomainCatalog: () => _domainCatalog,
      readModelPreferences: () => _modelPreferences,
      readEnterpriseRateCard: () => _enterpriseRateCard,
      onUpdateProject: (updated) async {
        _pushUndo(readWorkingProject());
        writeWorkingProject(updated);
        _project = updated;
        notifyListeners();
        await _persistProject(updated);
      },
      onNavigateStage: (targetStage) async {
        final moved = readWorkingProject().moveToStage(targetStage);
        writeWorkingProject(moved);
        _project = moved;
        notifyListeners();
      },
      onFocusObject: focusBusinessObject,
      onFocusSelection: focusBusinessSelection,
      onFocusEventStormFlow: focusEventStormFlow,
      onFocusExampleStory: focusExampleStory,
      onFilterBusinessObjects: setBusinessObjectFilter,
      onRunUxCoherenceAudit: (p) =>
          UxCoherenceAnalyzer.analyze(p, companyGlossary: _companyGlossary),
      onFocusUxItem:
          ({stage, journeyId, routeId, screenId, documentId, zone}) {
            var stageChanged = false;
            final currentWorking = readWorkingProject();
            if (stage != null) {
              final movedUx = currentWorking.uxSpec.moveToStage(stage);
              if (movedUx != currentWorking.uxSpec) {
                final nextProject = currentWorking.copyWith(uxSpec: movedUx);
                writeWorkingProject(nextProject);
                _project = nextProject;
                stageChanged = true;
              }
            }
            final nextScreenId =
                screenId ?? (zone != null ? _focusedScreenId : null);
            final hadFocusChange =
                _focusedJourneyId != journeyId ||
                _focusedRouteId != routeId ||
                _focusedScreenId != nextScreenId ||
                _focusedDocumentId != documentId ||
                _focusedScreenZone != zone;
            if (hadFocusChange) {
              focusUxItem(
                journeyId: journeyId,
                routeId: routeId,
                screenId: nextScreenId,
                documentId: documentId,
                zone: zone,
              );
            } else if (stageChanged) {
              notifyListeners();
            }
          },
      onRunQaCoherenceAudit: (p) =>
          QaCoherenceAnalyzer.analyze(p, companyGlossary: _companyGlossary),
      onFocusQaItem: ({stage, fixtureId, featureId, scenarioId, tddSuiteId}) {
        var stageChanged = false;
        final currentWorking = readWorkingProject();
        if (stage != null) {
          final movedQa = currentWorking.qaSpec.moveToStage(stage);
          if (movedQa != currentWorking.qaSpec) {
            final nextProject = currentWorking.copyWith(qaSpec: movedQa);
            writeWorkingProject(nextProject);
            _project = nextProject;
            stageChanged = true;
          }
        }
        final nextFeatureId =
            featureId ?? (scenarioId != null ? _focusedFeatureId : null);
        final hadFocusChange =
            _focusedFixtureId != fixtureId ||
            _focusedFeatureId != nextFeatureId ||
            _focusedScenarioId != scenarioId ||
            _focusedTddSuiteId != tddSuiteId;
        if (hadFocusChange) {
          focusQaItem(
            fixtureId: fixtureId,
            featureId: nextFeatureId,
            scenarioId: scenarioId,
            tddSuiteId: tddSuiteId,
          );
        } else if (stageChanged) {
          notifyListeners();
        }
      },
      onRunCostCoherenceAudit: CostCoherenceAnalyzer.analyze,
      onFocusCostItem: ({stage, profileId, wbsItemId, runItemId, riskItemId}) {
        var stageChanged = false;
        final currentWorking = readWorkingProject();
        if (stage != null) {
          final movedCost = currentWorking.costSpec.moveToStage(stage);
          if (movedCost != currentWorking.costSpec) {
            final nextProject = currentWorking.copyWith(costSpec: movedCost);
            writeWorkingProject(nextProject);
            _project = nextProject;
            stageChanged = true;
          }
        }
        final hadFocusChange =
            _focusedCostProfileId != profileId ||
            _focusedWbsItemId != wbsItemId ||
            _focusedRunItemId != runItemId ||
            _focusedRiskItemId != riskItemId;
        if (hadFocusChange) {
          focusCostItem(
            profileId: profileId,
            wbsItemId: wbsItemId,
            runItemId: runItemId,
            riskItemId: riskItemId,
          );
        } else if (stageChanged) {
          notifyListeners();
        }
      },
      readAdrCatalog: () => _adrCatalog,
      readAdrFocus: () => adrFocusSnapshot,
      onFocusAdr:
          ({
            adrId,
            scope,
            updateScope = false,
            domainId,
            updateDomainId = false,
            kind,
            updateKind = false,
            status,
            updateStatus = false,
            category,
            updateCategory = false,
          }) {
            focusAdr(
              adrId: adrId,
              scope: scope,
              updateScope: updateScope,
              domainId: domainId,
              updateDomainId: updateDomainId,
              kind: kind,
              updateKind: updateKind,
              status: status,
              updateStatus: updateStatus,
              category: category,
              updateCategory: updateCategory,
              fromAiTool: true,
            );
          },
      onUpdateDomainCatalog: updateDomainCatalog,
      readContextMapFocus: () => contextMapFocusSnapshot,
      onFocusContextMap:
          ({
            stageName,
            domainId,
            updateDomainId = false,
            boundedContextId,
            updateBoundedContextId = false,
            strategicType,
            updateStrategicType = false,
            searchQuery,
            updateSearchQuery = false,
          }) {
            focusContextMap(
              stageName: stageName,
              domainId: domainId,
              updateDomainId: updateDomainId,
              boundedContextId: boundedContextId,
              updateBoundedContextId: updateBoundedContextId,
              strategicType: strategicType,
              updateStrategicType: updateStrategicType,
              searchQuery: searchQuery,
              updateSearchQuery: updateSearchQuery,
              fromAiTool: true,
            );
          },
      readRunCatalog: () => _runCatalog,
      toolNames: toolNames,
    );
  }

  List<VibeToolDeclaration> _resolveEffectiveToolDeclarations(
    VibeAppToolRegistry registry,
    Set<String>? allowedToolNames,
  ) {
    if (allowedToolNames == null) return registry.declarations;
    return [
      for (final decl in registry.declarations)
        if (allowedToolNames.contains(decl.name) ||
            (!SpecForgeToolRegistry.specToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.uxToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.qaToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.costToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.adrToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.systemsCapabilitiesToolNames.contains(
                  decl.name,
                ) &&
                !SpecForgeToolRegistry.contextMapWorkshopToolNames.contains(
                  decl.name,
                ) &&
                !SpecForgeToolRegistry.designDeepReadToolNames.contains(
                  decl.name,
                ) &&
                !SpecForgeToolRegistry.runToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.projectSearchToolNames.contains(
                  decl.name,
                )))
          decl,
    ];
  }

  /// Diffuse un tour IA avec function calling : exécute les appels d'outils de
  /// [registry] (tracés dans [toolTraces] et le flux) jusqu'à la réponse JSON
  /// finale, en au plus [maxToolRounds] rounds. Partagé par les agents de la
  /// spec, de l'atelier UX, de l'atelier QA et des modèles de domaine ; renvoie `null` si
  /// l'utilisateur a arrêté la génération, [parser] conservant le texte du
  /// dernier round.
  Future<SpecAgentResponse?> _streamAgentResponse({
    required SpecStreamParser parser,
    required SpecForgeStage stage,
    required String prompt,
    required List<VibeChatAttachment> attachments,
    required VibeAppToolRegistry registry,
    required List<VibeToolTrace> toolTraces,
    String patchStatus = 'Structuration des spécifications…',
    String writingStatus = 'Rédaction en cours…',
    String? systemInstructionOverride,
    String? staticGuideOverride,
    Set<String>? allowedToolNames,
    String? contextScopeKey,
    String? contextTitle,
  }) async {
    var roundPrompt = prompt;
    final effectiveDeclarations = _resolveEffectiveToolDeclarations(
      registry,
      allowedToolNames,
    );
    final resolvedSystemInstruction =
        systemInstructionOverride ??
        GeminiSpecAiService.defaultSystemInstructionFor(stage);
    final resolvedStaticGuide =
        staticGuideOverride ?? GeminiSpecAiService.defaultStaticGuideFor(stage);
    final conversationContents = <Map<String, Object?>>[
      <String, Object?>{
        'role': 'user',
        'parts': GeminiRestClient.buildUserParts(prompt, attachments),
      },
    ];

    for (var round = 0; round <= maxToolRounds; round++) {
      if (_stopRequested) return null;
      final allowTools = round < maxToolRounds;
      final activeTools = allowTools
          ? effectiveDeclarations
          : const <VibeToolDeclaration>[];
      if (contextScopeKey != null) {
        _recordSentAiContext(
          scopeKey: contextScopeKey,
          title: contextTitle ?? stage.agentTitle,
          systemInstruction: resolvedSystemInstruction,
          staticGuide: resolvedStaticGuide,
          prompt: prompt,
          tools: activeTools,
          attachments: attachments,
          conversationContents: conversationContents,
          enforceJsonResponse: !allowTools,
        );
      }
      parser.reset();
      var nativeCalls = const <VibeToolCall>[];
      var rawModelParts = const <Map<String, Object?>>[];

      final completer = Completer<void>();
      _activeStreamCompleter = completer;
      _beginActiveStreamRound();
      _activeStreamSubscription = _aiService
          .streamTurn(
            stage: stage,
            prompt: roundPrompt,
            attachments: attachments,
            speedMode: _speedMode,
            tools: activeTools,
            conversationContents: conversationContents,
            enforceJsonResponse: !allowTools,
            systemInstructionOverride: systemInstructionOverride,
            staticGuideOverride: staticGuideOverride,
          )
          .listen(
            (event) {
              _recordActiveStreamEvent(event);
              if (_stopRequested) return;
              if (event.functionCalls.isNotEmpty) {
                nativeCalls = event.functionCalls;
              }
              if (event.rawModelParts.isNotEmpty) {
                rawModelParts = event.rawModelParts;
              }
              if (event.deltaText.isNotEmpty) {
                final snap = parser.addChunk(event.deltaText);
                _streamingMessage = snap.message;
                if (snap.hasAskUser) {
                  _streamingStatus = 'Préparation des questions…';
                } else if (snap.hasCostPatch) {
                  _streamingStatus = 'Mise à jour du chiffrage FinOps…';
                } else if (snap.hasQaPatch) {
                  _streamingStatus = 'Mise à jour des tests BDD / TDD…';
                } else if (snap.hasUxPatch || snap.hasSpecPatch) {
                  _streamingStatus = patchStatus;
                } else if (snap.message != null) {
                  _streamingStatus = writingStatus;
                }
                notifyListeners();
              }
            },
            onError: (Object error, StackTrace stack) {
              _activeStreamSubscription = null;
              if (!completer.isCompleted) {
                completer.completeError(error, stack);
              }
            },
            onDone: () {
              _activeStreamSubscription = null;
              if (!completer.isCompleted) {
                completer.complete();
              }
            },
            cancelOnError: true,
          );

      await completer.future;
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      if (_stopRequested) return null;

      List<VibeToolCall> callsToRun = nativeCalls;
      SpecAgentResponse? roundParsed;
      if (callsToRun.isEmpty && parser.rawText.trim().isNotEmpty) {
        roundParsed = SpecAgentResponse.parse(parser.rawText);
        if (roundParsed.uxPatch == null &&
            roundParsed.qaPatch == null &&
            roundParsed.costPatch == null &&
            roundParsed.specPatch == null &&
            roundParsed.toolCalls.isNotEmpty) {
          callsToRun = roundParsed.toolCalls;
        }
      }

      if (callsToRun.isEmpty || !allowTools) {
        return roundParsed ?? SpecAgentResponse.parse(parser.rawText);
      }

      _streamingMessage = null;
      _streamingStatus = 'Outil : ${callsToRun.map((c) => c.name).join(', ')}…';
      notifyListeners();

      final results = await registry.executeAll(callsToRun);
      for (var i = 0; i < callsToRun.length; i++) {
        final call = callsToRun[i];
        final res = results[i];
        final summary = SpecForgeToolRegistry.summarizeResult(call, res);
        toolTraces.add(
          VibeToolTrace(
            name: call.name,
            arguments: call.arguments,
            isError: res.isError,
            summary: summary,
          ),
        );
        debugPrint('[SpecForge IA Tool] ${call.name} -> $summary');
      }
      _streamingToolTraces = List<VibeToolTrace>.unmodifiable(toolTraces);
      notifyListeners();

      conversationContents.add(<String, Object?>{
        'role': 'model',
        'parts': rawModelParts.isNotEmpty
            ? rawModelParts
            : <Map<String, Object?>>[
                for (final c in callsToRun)
                  <String, Object?>{'functionCall': c.toGeminiFunctionCall()},
              ],
      });
      conversationContents.add(<String, Object?>{
        'role': 'user',
        'parts': <Map<String, Object?>>[
          for (final r in results)
            <String, Object?>{
              'functionResponse': <String, Object?>{
                'name': r.name,
                'response': r.toGeminiFunctionResponsePayload(),
              },
            },
        ],
      });
      roundPrompt =
          '$roundPrompt\n\nRÉSULTATS DES OUTILS (round ${round + 1}) :\n'
          '${jsonEncode([for (final r in results) r.toJson()])}\n'
          'Poursuis ou conclus maintenant avec la réponse JSON finale.';
    }
    return null;
  }

  static String _describeErrorCause(Object error) {
    if (error is FormatException) return error.message;
    if (error is ArgumentError) return error.message?.toString() ?? '$error';
    if (error is StateError) return error.message;
    return error.toString();
  }

  void _pushUndo(SpecForgeProject snapshot) {
    _undoStack.add(snapshot);
    if (_undoStack.length > 40) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  /// Met à jour le glossaire d'entreprise et le persiste sur disque.
  Future<void> updateCompanyGlossary(
    CompanyGlossary updated, {
    bool recordUndo = true,
  }) async {
    updated.validate();
    if (updated == _companyGlossary) return;
    if (recordUndo) {
      _pushGlossaryUndo(_companyGlossary);
    }
    _companyGlossary = updated;
    notifyListeners();
    await _persistGlossary(updated);
  }

  /// Ajoute ou met à jour un terme dans le glossaire d'entreprise.
  Future<void> upsertCompanyGlossaryTerm(CompanyGlossaryTerm term) =>
      updateCompanyGlossary(_companyGlossary.upsertTerm(term));

  /// Supprime un terme du glossaire d'entreprise par [termId].
  Future<void> deleteCompanyGlossaryTerm(String termId) =>
      updateCompanyGlossary(_companyGlossary.removeTerm(termId));

  /// Annule la dernière modification du glossaire d'entreprise.
  Future<void> undoCompanyGlossary() async {
    if (_glossaryUndoStack.isEmpty) return;
    final previous = _glossaryUndoStack.removeLast();
    _glossaryRedoStack.add(_companyGlossary);
    _companyGlossary = previous;
    notifyListeners();
    await _persistGlossary(previous);
  }

  /// Rétablit la dernière modification annulée du glossaire d'entreprise.
  Future<void> redoCompanyGlossary() async {
    if (_glossaryRedoStack.isEmpty) return;
    final next = _glossaryRedoStack.removeLast();
    _glossaryUndoStack.add(_companyGlossary);
    _companyGlossary = next;
    notifyListeners();
    await _persistGlossary(next);
  }

  /// Importe des termes sélectionnés du glossaire d'entreprise dans le lexique du projet actif.
  Future<({int added, int updated})> importCompanyGlossaryToProject({
    required List<String> termIds,
    bool overwriteExisting = false,
    bool includeConventions = false,
  }) async {
    final current = _project;
    if (current == null) {
      return (added: 0, updated: 0);
    }
    final wanted = termIds.toSet();
    final selected = [
      for (final t in _companyGlossary.terms)
        if (wanted.contains(t.id)) t,
    ];
    if (selected.isEmpty && !includeConventions) {
      return (added: 0, updated: 0);
    }

    final nextTerms = List<LexiconTerm>.from(current.lexicon.terms);
    var added = 0;
    var updated = 0;

    for (final cgTerm in selected) {
      final lexCandidate = cgTerm.toLexiconTerm();
      final byId = nextTerms.indexWhere((t) => t.id == lexCandidate.id);
      final idx = byId >= 0
          ? byId
          : nextTerms.indexWhere(
              (t) => t.term.toLowerCase() == lexCandidate.term.toLowerCase(),
            );
      if (idx >= 0) {
        if (overwriteExisting) {
          final existing = nextTerms[idx];
          nextTerms[idx] = lexCandidate.copyWith(id: existing.id);
          updated++;
        }
      } else {
        final existingIds = {for (final t in nextTerms) t.id};
        final safeId = existingIds.contains(lexCandidate.id)
            ? 'term_${shortid.generate()}'
            : lexCandidate.id;
        nextTerms.add(lexCandidate.copyWith(id: safeId));
        added++;
      }
    }

    var nextConventions = current.lexicon.conventions;
    if (includeConventions && _companyGlossary.conventions.isNotEmpty) {
      final seen = {for (final c in nextConventions) c.toLowerCase()};
      nextConventions = [
        ...nextConventions,
        for (final c in _companyGlossary.conventions)
          if (seen.add(c.toLowerCase())) c,
      ];
    }

    final nextLexicon = current.lexicon.copyWith(
      terms: nextTerms,
      conventions: nextConventions,
    );
    if (nextLexicon != current.lexicon) {
      await updateProject(current.copyWith(lexicon: nextLexicon));
    }
    return (added: added, updated: updated);
  }

  /// Promeut un terme du lexique projet vers le glossaire d'entreprise global.
  Future<({bool created, CompanyGlossaryTerm term})>
  promoteLexiconTermToCompanyGlossary(
    LexiconTerm term, {
    CompanyGlossaryStatus status = CompanyGlossaryStatus.approved,
    String owner = '',
    String technicalNameHint = '',
    List<String> forbiddenTerms = const <String>[],
  }) async {
    final now = DateTime.now().toUtc();
    final existingIdx = _companyGlossary.terms.indexWhere(
      (t) => t.id == term.id || t.term.toLowerCase() == term.term.toLowerCase(),
    );
    if (existingIdx >= 0) {
      final prev = _companyGlossary.terms[existingIdx];
      final merged = prev.copyWith(
        definition: term.definition.trim().isNotEmpty
            ? term.definition.trim()
            : prev.definition,
        synonyms: [...prev.synonyms, ...term.synonyms],
        forbiddenTerms: [...prev.forbiddenTerms, ...forbiddenTerms],
        domain: term.domain.trim().isNotEmpty
            ? term.domain.trim()
            : prev.domain,
        owner: owner.trim().isNotEmpty ? owner.trim() : prev.owner,
        technicalNameHint: technicalNameHint.trim().isNotEmpty
            ? technicalNameHint.trim()
            : prev.technicalNameHint,
        examples: [...prev.examples, ...term.examples],
        status: status,
        createdAt: prev.createdAt ?? now,
        updatedAt: now,
      );
      await upsertCompanyGlossaryTerm(merged);
      return (created: false, term: merged);
    }

    final newId = term.id.startsWith('cg_')
        ? term.id
        : 'cg_${shortid.generate()}';
    final createdTerm = CompanyGlossaryTerm.fromLexiconTerm(
      term,
      idOverride: newId,
      status: status,
      owner: owner,
      technicalNameHint: technicalNameHint,
      forbiddenTerms: forbiddenTerms,
      now: now,
    );
    await upsertCompanyGlossaryTerm(createdTerm);
    return (created: true, term: createdTerm);
  }

  /// Envoie un message utilisateur à l'agent IA dédié au glossaire d'entreprise.
  Future<void> sendGlossaryMessage(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty) return;
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : 'Analyse les pièces jointes et propose les termes à intégrer au glossaire d’entreprise.';
    await _runGlossaryTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` dans le chat du glossaire.
  Future<void> submitGlossaryAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
  }) async {
    if (_isSending) return;
    final idx = _glossaryChatMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = _glossaryChatMessages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMsg = targetMsg.copyWith(
      askUserAnswers: answers,
      askUserUsedDefaults: usedDefaults,
    );
    final updatedMessages = List<SpecChatMessage>.from(_glossaryChatMessages)
      ..[idx] = updatedMsg;
    _glossaryChatMessages = List<SpecChatMessage>.unmodifiable(updatedMessages);
    notifyListeners();

    final summary =
        'Arbitrage enregistré :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runGlossaryTurn(
      userDisplayText: summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: true,
    );
  }

  /// Ignore un questionnaire dans le chat du glossaire en appliquant les valeurs par défaut.
  Future<void> skipGlossaryAskUser(String messageId) async {
    if (_isSending) return;
    final idx = _glossaryChatMessages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = _glossaryChatMessages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(_glossaryChatMessages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _glossaryChatMessages = List<SpecChatMessage>.unmodifiable(updatedMessages);
    notifyListeners();

    final summary =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runGlossaryTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: summary,
      afterAskUserReply: true,
    );
  }

  /// Relance le dernier tour en erreur du chat du glossaire.
  Future<void> retryLastGlossaryTurn() async {
    if (_isSending) return;
    var retryText =
        'La tentative précédente a échoué. Corrige le format JSON et mets à jour le glossaire.';
    var lastAttachments = const <VibeChatAttachment>[];
    for (var i = _glossaryChatMessages.length - 1; i >= 0; i--) {
      if (_glossaryChatMessages[i].isUser) {
        retryText =
            (_glossaryChatMessages[i].promptText ??
                    _glossaryChatMessages[i].text)
                .trim();
        lastAttachments = _glossaryChatMessages[i].attachments;
        break;
      }
    }
    await _runGlossaryTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '$retryText\n\nNOTE DE REPRISE : renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA dédié au glossaire d'entreprise.
  Future<void> clearGlossaryChat() async {
    if (_isSending) return;
    _glossaryChatMessages = const <SpecChatMessage>[];
    _lastSentAiContexts.remove(_glossaryContextKey);
    notifyListeners();
    await _glossaryStore.saveChatMessages(_glossaryChatMessages);
  }

  /// Envoie un message utilisateur à l'agent IA de découpage produit (Initiatives & Features).
  Future<void> sendPortfolioMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecForgePrism? prism,
  }) async {
    if (_isSending || _project == null) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose des questions complémentaires pour affiner le découpage en initiatives et features.'
              : 'Analyse les pièces jointes et découpe le projet en initiatives et features.');
    await _runPortfolioTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
      prism: prism,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` dans le chat Initiatives & Features.
  Future<void> submitPortfolioAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
  }) async {
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.portfolioChatMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMessages = List<SpecChatMessage>.from(messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
      );
    _project = current.copyWith(portfolioChatMessages: updatedMessages);
    notifyListeners();

    final summary =
        'Arbitrage enregistré :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runPortfolioTurn(
      userDisplayText: summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: true,
    );
  }

  /// Ignore un questionnaire dans le chat Initiatives & Features en appliquant les valeurs par défaut.
  Future<void> skipPortfolioAskUser(String messageId) async {
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.portfolioChatMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = current.copyWith(portfolioChatMessages: updatedMessages);
    notifyListeners();

    final summary =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runPortfolioTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: summary,
      afterAskUserReply: true,
    );
  }

  /// Relance le dernier tour en erreur du chat Initiatives & Features.
  Future<void> retryLastPortfolioTurn() async {
    final current = _project;
    if (_isSending || current == null) return;
    var retryText =
        'Découpe le projet en initiatives et features structurées et renvoie un JSON valide.';
    var lastAttachments = const <VibeChatAttachment>[];
    for (var i = current.portfolioChatMessages.length - 1; i >= 0; i--) {
      final msg = current.portfolioChatMessages[i];
      if (msg.isUser) {
        retryText = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runPortfolioTurn(
      userDisplayText: 'Reprise du découpage IA suite à erreur…',
      promptInput:
          '$retryText\n\nNOTE DE REPRISE : renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA de découpage produit du projet actif.
  Future<void> clearPortfolioChat() async {
    final current = _project;
    if (_isSending ||
        current == null ||
        current.portfolioChatMessages.isEmpty) {
      return;
    }
    final next = current.copyWith(
      portfolioChatMessages: const <SpecChatMessage>[],
    );
    _lastSentAiContexts.remove(_portfolioContextKey);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Ajoute des documents de brief à l'étape 1 du wizard Initiatives & Features.
  Future<void> addBriefDocuments(List<VibeChatAttachment> documents) async {
    final current = _project;
    if (current == null || documents.isEmpty) return;
    final merged = List<VibeChatAttachment>.from(current.briefDocuments);
    for (final doc in documents) {
      final alreadyPresent = merged.any(
        (existing) =>
            existing.name == doc.name &&
            existing.mimeType == doc.mimeType &&
            existing.bytes.length == doc.bytes.length &&
            existing.textContent == doc.textContent,
      );
      if (!alreadyPresent) {
        merged.add(doc);
      }
    }
    if (merged.length == current.briefDocuments.length) return;
    final next = current.copyWith(briefDocuments: merged);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Supprime le document de brief situé à [index] dans le projet actif.
  Future<void> removeBriefDocumentAt(int index) async {
    final current = _project;
    if (current == null ||
        index < 0 ||
        index >= current.briefDocuments.length) {
      return;
    }
    final nextDocs = List<VibeChatAttachment>.from(current.briefDocuments)
      ..removeAt(index);
    final next = current.copyWith(briefDocuments: nextDocs);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Met à jour le texte de brief ([SpecForgeProject.initialIdea]) du projet actif.
  Future<void> updateProjectBriefText(String briefText) async {
    final current = _project;
    if (current == null) return;
    final normalized = briefText.trim();
    if (normalized == current.initialIdea) return;
    final next = current.copyWith(initialIdea: normalized);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  Future<void> _runPortfolioTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecForgePrism? prism,
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'pfmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
    );
    final withUserMsg = initialProject.copyWith(
      portfolioChatMessages: <SpecChatMessage>[
        ...initialProject.portfolioChatMessages,
        userMessage,
      ],
    );
    _project = withUserMsg;
    _isSending = true;
    _sendingPortfolio = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Découpage en initiatives et features…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    var currentPrompt = PortfolioSlicingAiAgent.buildTurnPrompt(
      project: withUserMsg,
      history: withUserMsg.portfolioChatMessages,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      prism: prism,
    );

    final effectiveAttachments = <VibeChatAttachment>[
      ...withUserMsg.briefDocuments,
      ...attachments,
    ];
    final turnToolTraces = <VibeToolTrace>[];
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readContextMapFocus: () => contextMapFocusSnapshot,
          readWorkspaceProjects: () => _recentProjects,
          onLoadWorkspaceProject: (projectId) => _store.loadProject(projectId),
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: PortfolioSlicingAiAgent.toolNames,
        );
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.vision,
            prompt: currentPrompt,
            attachments: effectiveAttachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Structuration des initiatives et features…',
            systemInstructionOverride: PortfolioSlicingAiAgent.systemInstruction,
            staticGuideOverride: PortfolioSlicingAiAgent.staticGuide,
            allowedToolNames: PortfolioSlicingAiAgent.toolNames,
            contextScopeKey: _portfolioContextKey,
            contextTitle: 'Découpage Produit IA',
          );

          final baseProject = _project;
          if (baseProject == null) return;
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);

          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            final stoppedMsg = SpecChatMessage(
              id: 'pfmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partial.isNotEmpty
                  ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: traces,
            );
            final stoppedProject = baseProject.copyWith(
              portfolioChatMessages: <SpecChatMessage>[
                ...baseProject.portfolioChatMessages,
                stoppedMsg,
              ],
            );
            _project = stoppedProject;
            await _persistProject(stoppedProject);
            return;
          }

          var workingProject = baseProject;
          var patchSummary = '';
          var portfolioTouchedByAi = false;
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = PortfolioSlicingAiAgent.applyPatch(
              baseProject,
              patch,
            );
            final hasInitiativesPayload =
                patch['initiatives'] is List &&
                (patch['initiatives'] as List).isNotEmpty;
            if (applied.project != baseProject) {
              _pushUndo(initialProject);
              if (applied.project.activeFeatureId !=
                  baseProject.activeFeatureId) {
                _clearProjectFocusState();
              }
              workingProject = applied.project;
              patchSummary = applied.summary;
              portfolioTouchedByAi = true;
            } else if (hasInitiativesPayload) {
              portfolioTouchedByAi = true;
            }
          }

          final assistantMsg = SpecChatMessage(
            id: 'pfmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            toolTraces: traces,
          );
          final finalProject = workingProject.copyWith(
            portfolioChatMessages: <SpecChatMessage>[
              ...workingProject.portfolioChatMessages,
              assistantMsg,
            ],
          );
          _project = finalProject;
          if (portfolioTouchedByAi) {
            _portfolioAiUpdateRevision++;
          }
          await _persistProject(finalProject);
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge Portfolio IA] Tentative ${attempt + 1} : $cause',
            stack,
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement un objet JSON valide.';
            continue;
          }
          final baseProject = _project;
          if (baseProject != null) {
            final errMsg = SpecChatMessage(
              id: 'pfmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: 'Erreur lors du découpage produit : $cause',
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            );
            final erroredProject = baseProject.copyWith(
              portfolioChatMessages: <SpecChatMessage>[
                ...baseProject.portfolioChatMessages,
                errMsg,
              ],
            );
            _project = erroredProject;
            await _persistProject(erroredProject);
          }
          _lastError = cause;
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingPortfolio = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Calcule le rapport d'audit consolidé 360° du projet actif (ou `null` si aucun projet).
  ProjectAuditReport? computeProjectAuditReport() {
    final current = _project;
    if (current == null) return null;
    return ProjectAuditAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
      domainCatalog: _domainCatalog,
    );
  }

  /// Enregistre la décision de jalon Go / Go sous réserve / No-Go de la revue projet.
  Future<void> updateProjectAuditDecision({
    required ProjectAuditDecision decision,
    String? summary,
    String? reviewerName,
  }) async {
    final current = _project;
    if (current == null) return;
    final nextAudit = current.projectAudit.copyWith(
      decision: decision,
      decisionSummary: summary?.trim(),
      reviewerName: reviewerName?.trim(),
      reviewedAt: DateTime.now().toUtc(),
    );
    nextAudit.validate();
    await updateProject(current.copyWith(projectAudit: nextAudit));
  }

  /// Bascule l'état d'acquittement d'un constat d'audit projet (déterministe ou IA).
  Future<void> toggleProjectAuditFindingAcknowledged(String findingId) async {
    final current = _project;
    final id = findingId.trim();
    if (current == null || id.isEmpty) return;
    final nextAck = Set<String>.from(current.projectAudit.acknowledgedFindingIds);
    if (!nextAck.remove(id)) {
      nextAck.add(id);
    }
    final nextAudit = current.projectAudit.copyWith(
      acknowledgedFindingIds: nextAck,
    );
    await updateProject(current.copyWith(projectAudit: nextAudit));
  }

  /// Supprime un constat persisté par l'agent Auditeur Projet IA.
  Future<void> removeProjectAuditAiFinding(String findingId) async {
    final current = _project;
    final id = findingId.trim();
    if (current == null || id.isEmpty) return;
    final nextFindings = current.projectAudit.aiFindings
        .where((f) => f.id != id)
        .toList();
    if (nextFindings.length == current.projectAudit.aiFindings.length) return;
    final nextAck = Set<String>.from(current.projectAudit.acknowledgedFindingIds)
      ..remove(id);
    final nextAudit = current.projectAudit.copyWith(
      aiFindings: nextFindings,
      acknowledgedFindingIds: nextAck,
    );
    await updateProject(current.copyWith(projectAudit: nextAudit));
  }

  /// Envoie un message utilisateur à l'agent IA « Auditeur Projet ».
  Future<void> sendProjectAuditMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_isSending || _project == null) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose des questions ciblées pour lever les zones d’ombre et risques avant chiffrage.'
              : 'Analyse les pièces jointes et réalise un audit transversal complet du projet.');
    await _runProjectAuditTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` dans le chat Revue & Audit projet.
  Future<void> submitProjectAuditAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
  }) async {
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.projectAudit.chatMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMessages = List<SpecChatMessage>.from(messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
      );
    _project = current.copyWith(
      projectAudit: current.projectAudit.copyWith(
        chatMessages: updatedMessages,
      ),
    );
    notifyListeners();

    final summary =
        'Arbitrage enregistré :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runProjectAuditTurn(
      userDisplayText: summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: true,
    );
  }

  /// Ignore un questionnaire dans le chat Revue & Audit projet en appliquant les valeurs par défaut.
  Future<void> skipProjectAuditAskUser(String messageId) async {
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.projectAudit.chatMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = current.copyWith(
      projectAudit: current.projectAudit.copyWith(
        chatMessages: updatedMessages,
      ),
    );
    notifyListeners();

    final summary =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runProjectAuditTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: summary,
      afterAskUserReply: true,
    );
  }

  /// Relance le dernier tour en erreur du chat Revue & Audit projet.
  Future<void> retryLastProjectAuditTurn() async {
    final current = _project;
    if (_isSending || current == null) return;
    var retryText =
        'Réalise un audit transversal complet du projet et renvoie un JSON valide.';
    var lastAttachments = const <VibeChatAttachment>[];
    final messages = current.projectAudit.chatMessages;
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryText = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runProjectAuditTurn(
      userDisplayText: 'Reprise de l’audit IA suite à erreur…',
      promptInput:
          '$retryText\n\nNOTE DE REPRISE : renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Revue & Audit projet (conserve la décision et les constats).
  Future<void> clearProjectAuditChat() async {
    final current = _project;
    if (_isSending ||
        current == null ||
        current.projectAudit.chatMessages.isEmpty) {
      return;
    }
    final next = current.copyWith(
      projectAudit: current.projectAudit.copyWith(
        chatMessages: const <SpecChatMessage>[],
      ),
    );
    _lastSentAiContexts.remove(_projectAuditContextKey);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  Future<void> _runProjectAuditTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'audmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
    );
    final withUserMsg = initialProject.copyWith(
      projectAudit: initialProject.projectAudit.copyWith(
        chatMessages: <SpecChatMessage>[
          ...initialProject.projectAudit.chatMessages,
          userMessage,
        ],
      ),
    );
    _project = withUserMsg;
    _isSending = true;
    _sendingProjectAudit = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Audit transversal 360° du projet…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final report = ProjectAuditAnalyzer.analyze(
      withUserMsg,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
      domainCatalog: _domainCatalog,
    );

    var currentPrompt = ProjectAuditAiAgent.buildTurnPrompt(
      project: withUserMsg,
      report: report,
      history: withUserMsg.projectAudit.chatMessages,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
    );

    final turnToolTraces = <VibeToolTrace>[];
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readContextMapFocus: () => contextMapFocusSnapshot,
          onRunUxCoherenceAudit: UxCoherenceAnalyzer.analyze,
          onRunQaCoherenceAudit: QaCoherenceAnalyzer.analyze,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: ProjectAuditAiAgent.toolNames,
        );

    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.reviewExport,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Consolidation des constats d’audit projet…',
            writingStatus: 'Rédaction du diagnostic…',
            systemInstructionOverride: ProjectAuditAiAgent.systemInstruction,
            staticGuideOverride: ProjectAuditAiAgent.staticGuide,
            allowedToolNames: ProjectAuditAiAgent.toolNames,
            contextScopeKey: _projectAuditContextKey,
            contextTitle: 'Auditeur Projet IA',
          );

          final baseProject = _project;
          if (baseProject == null) return;
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);

          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            final stoppedMsg = SpecChatMessage(
              id: 'audmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partial.isNotEmpty
                  ? '$partial\n\n[Audit IA interrompu par l’utilisateur.]'
                  : 'Audit IA interrompu par l’utilisateur.',
              toolTraces: traces,
            );
            final stoppedProject = baseProject.copyWith(
              projectAudit: baseProject.projectAudit.copyWith(
                chatMessages: <SpecChatMessage>[
                  ...baseProject.projectAudit.chatMessages,
                  stoppedMsg,
                ],
              ),
            );
            _project = stoppedProject;
            await _persistProject(stoppedProject);
            return;
          }

          var workingProject = baseProject;
          var patchSummary = '';
          if (response.specPatch != null && response.specPatch!.isNotEmpty) {
            final applied = ProjectAuditAiAgent.applyPatch(
              baseProject,
              response.specPatch!,
            );
            if (applied.project != baseProject) {
              _pushUndo(initialProject);
              workingProject = applied.project;
              patchSummary = applied.summary;
            }
          }

          final assistantMsg = SpecChatMessage(
            id: 'audmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            toolTraces: traces,
          );
          final finalProject = workingProject.copyWith(
            projectAudit: workingProject.projectAudit.copyWith(
              chatMessages: <SpecChatMessage>[
                ...workingProject.projectAudit.chatMessages,
                assistantMsg,
              ],
            ),
          );
          _project = finalProject;
          await _persistProject(finalProject);
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge ProjectAudit IA] Tentative ${attempt + 1} : $cause',
            stack,
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement un objet JSON valide.';
            continue;
          }
          final baseProject = _project;
          if (baseProject != null) {
            final errMsg = SpecChatMessage(
              id: 'audmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: 'Échec de l’audit IA : $cause',
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            );
            final erroredProject = baseProject.copyWith(
              projectAudit: baseProject.projectAudit.copyWith(
                chatMessages: <SpecChatMessage>[
                  ...baseProject.projectAudit.chatMessages,
                  errMsg,
                ],
              ),
            );
            _project = erroredProject;
            await _persistProject(erroredProject);
          }
          _lastError = cause;
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingProjectAudit = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<void> _runGlossaryTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final baseGlossary = _companyGlossary;
    final userMessage = SpecChatMessage(
      id: 'cgmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
    );
    _glossaryChatMessages = List<SpecChatMessage>.unmodifiable([
      ..._glossaryChatMessages,
      userMessage,
    ]);
    _isSending = true;
    _sendingGlossary = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse du glossaire d’entreprise…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    var currentPrompt = CompanyGlossaryAiAgent.buildTurnPrompt(
      glossary: baseGlossary,
      history: _glossaryChatMessages,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
    );

    final turnToolTraces = <VibeToolTrace>[];
    final effectiveTools = _project != null
        ? CompanyGlossaryAiAgent.toolNames
        : CompanyGlossaryAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readWorkspaceProjects: () => _recentProjects,
          onLoadWorkspaceProject: (projectId) => _store.loadProject(projectId),
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveTools,
        );

    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.lexicon,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour du glossaire…',
            systemInstructionOverride: CompanyGlossaryAiAgent.systemInstruction,
            staticGuideOverride: CompanyGlossaryAiAgent.staticGuide,
            allowedToolNames: effectiveTools,
            contextScopeKey: _glossaryContextKey,
            contextTitle: 'Assistant Glossaire IA',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);

          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            final stoppedMsg = SpecChatMessage(
              id: 'cgmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partial.isNotEmpty
                  ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: traces,
            );
            _glossaryChatMessages = List<SpecChatMessage>.unmodifiable([
              ..._glossaryChatMessages,
              stoppedMsg,
            ]);
            await _glossaryStore.saveChatMessages(_glossaryChatMessages);
            return;
          }

          var patchSummary = '';
          if (response.specPatch != null && response.specPatch!.isNotEmpty) {
            final applied = CompanyGlossaryAiAgent.applyPatch(
              _companyGlossary,
              response.specPatch!,
            );
            if (applied.glossary != _companyGlossary) {
              _pushGlossaryUndo(_companyGlossary);
              _companyGlossary = applied.glossary;
              patchSummary = applied.summary;
              await _persistGlossary(_companyGlossary);
            }
          }

          final assistantMsg = SpecChatMessage(
            id: 'cgmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            toolTraces: traces,
          );
          _glossaryChatMessages = List<SpecChatMessage>.unmodifiable([
            ..._glossaryChatMessages,
            assistantMsg,
          ]);
          await _glossaryStore.saveChatMessages(_glossaryChatMessages);
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge Glossaire IA] Tentative ${attempt + 1} : $cause',
            stack,
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement un objet JSON valide.';
            continue;
          }
          final errMsg = SpecChatMessage(
            id: 'cgmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: 'Erreur lors de l’analyse du glossaire : $cause',
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          _glossaryChatMessages = List<SpecChatMessage>.unmodifiable([
            ..._glossaryChatMessages,
            errMsg,
          ]);
          _lastError = cause;
          await _glossaryStore.saveChatMessages(_glossaryChatMessages);
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingGlossary = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Envoie un message à l'agent IA du modèle [entryId] du domaine [domainId] ;
  /// [requestsMoreQuestions] demande des questions complémentaires (« + Questions »).
  Future<void> sendDomainModelMessage(
    String domainId,
    String entryId,
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour approfondir ce modèle.'
              : 'Analyse les pièces jointes et propose les attributs du modèle.');
    await _runDomainModelTurn(
      domainId,
      entryId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat d'un modèle de domaine ;
  /// [askMore] enchaîne sur des questions complémentaires.
  Future<void> submitDomainModelAskUserAnswers(
    String domainId,
    String entryId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = domainModelChat(
      domainId,
      entryId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runDomainModelTurn(
      domainId,
      entryId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat d'un modèle en appliquant les valeurs par défaut.
  Future<void> skipDomainModelAskUser(
    String domainId,
    String entryId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = domainModelChat(
      domainId,
      entryId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runDomainModelTurn(
      domainId,
      entryId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat d'un modèle de domaine.
  Future<void> retryLastDomainModelTurn(String domainId, String entryId) async {
    if (_isSending) return;
    final lastUser = domainModelChat(domainId, entryId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour le modèle.',
      ),
    );
    await _runDomainModelTurn(
      domainId,
      entryId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA d'un modèle de domaine.
  Future<void> clearDomainModelChat(String domainId, String entryId) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_domainModelContextKey(domainId, entryId));
    await _updateDomainModelChat(domainId, entryId, (_) => const []);
  }

  /// Tour IA sur le détail d'un modèle, avec les mêmes mécanismes que l'étape
  /// Objets métier (outils, traces, scope sélectionné, reprises automatiques)
  /// appliqués au projet temporaire de la fiche. Le document est relu à
  /// chaque écriture : une saisie DSL pendant la réponse n'est pas écrasée,
  /// et une entrée supprimée entre-temps termine le tour sans rien enregistrer.
  Future<void> _runDomainModelTurn(
    String domainId,
    String entryId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final contracts = _domainContractsOf(domainId);
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return;
    final domainName = _domainCatalog.domains
        .firstWhere((d) => d.id == domainId)
        .name;

    SpecForgeProject? readModelProject() {
      final current = _domainContractsOf(domainId);
      final currentEntry = current?.entryById(entryId);
      if (current == null || currentEntry == null) return null;
      return DomainModelAiAgent.modelProject(
        current,
        currentEntry,
        domainId: domainId,
        modelPreferences: _modelPreferences,
      );
    }

    String buildPrompt(
      DomainContracts document,
      JsonNode target, {
      required bool afterReply,
    }) => DomainModelAiAgent.buildTurnPrompt(
      domainName: domainName,
      domainId: domainId,
      contracts: document,
      entry: target,
      history: document.chats[entryId] ?? const <SpecChatMessage>[],
      userInput: promptInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
      valueObjects: _domainCatalog.resolvedValueObjectsForDomain(domainId),
      focusedAttributePath: domainModelAttributePath(domainId, entryId),
      filter: domainModelFilter(domainId, entryId),
    );

    var currentPrompt = buildPrompt(
      contracts,
      entry,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'dmmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateDomainModelChat(domainId, entryId, (chat) => [...chat, message]);

    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: readModelProject,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (updated) async {
            final object = updated.businessObjects
                .where((o) => o.id == entryId)
                .firstOrNull;
            if (object != null) {
              await updateDomainModelObject(domainId, object);
            }
          },
          onNavigateStage: (_) async {},
          onFocusObject: (objectId) {
            if (objectId == entryId) {
              focusDomainModelAttribute(domainId, entryId, const []);
            }
          },
          onFocusSelection: ({objectId, attributePath = const <String>[]}) {
            if (objectId == entryId) {
              focusDomainModelAttribute(domainId, entryId, attributePath);
            }
          },
          onFilterBusinessObjects: (query) =>
              setDomainModelFilter(domainId, entryId, query),
          toolNames: DomainModelAiAgent.toolNames,
          coherenceIssueFilter: DomainModelAiAgent.coherenceIssueFilterFor(
            entryId,
          ),
        );

    _isSending = true;
    _sendingDomainModelKey = '$domainId/$entryId';
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse du modèle ${entry.name}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateDomainModelChat(
        domainId,
        entryId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.businessObjects,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des attributs…',
            systemInstructionOverride: DomainModelAiAgent.systemInstruction,
            staticGuideOverride: DomainModelAiAgent.staticGuide,
            contextScopeKey: _domainModelContextKey(domainId, entryId),
            contextTitle: 'Assistant IA · ${entry.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'dmmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          final current = _domainContractsOf(domainId);
          final currentEntry = current?.entryById(entryId);
          if (current == null || currentEntry == null) return;
          var next = current;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = DomainModelAiAgent.applyPatch(
              current.objectFor(currentEntry),
              patch,
              referenceTargets: current.referenceTargetsOf(currentEntry),
              valueObjects: _domainCatalog.valueObjectsForDomain(domainId),
            );
            final appliedRules = DomainModelAiAgent.applyBusinessRulesPatch(
              current.businessRulesFor(currentEntry),
              patch,
              objectId: entryId,
            );
            final parts = <String>[
              if (applied.summary.isNotEmpty) applied.summary,
              if (appliedRules.summary.isNotEmpty) appliedRules.summary,
            ];
            if (applied.summary.isNotEmpty) {
              next = next.withModel(entryId, object: applied.object);
            }
            if (appliedRules.summary.isNotEmpty) {
              next = next.withBusinessRules(entryId, appliedRules.rules);
            }
            patchSummary = parts.join(', ');
          }
          final assistantMessage = SpecChatMessage(
            id: 'dmmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainContracts(
            domainId,
            next.withModel(
              entryId,
              chat: [...?next.chats[entryId], assistantMessage],
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Modèle IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final document = _domainContractsOf(domainId);
          final target = document?.entryById(entryId);
          final project = readModelProject();
          if (attempt < maxRecoveryAttempts - 1 &&
              isValidationError &&
              document != null &&
              target != null &&
              project != null) {
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                document,
                target,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                project,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'dmmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant du modèle '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingDomainModelKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Envoie un message à l'agent IA de la couche Domain de l'entrée [entryId] du domaine [domainId].
  Future<void> sendDomainLayerMessage(
    String domainId,
    String entryId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final activeTab = domainLayerActiveTab(domainId, entryId);
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner la couche Domain (${activeTab.label}).'
              : 'Analyse les pièces jointes et propose les éléments de la couche Domain.');
    await _runDomainLayerTurn(
      domainId,
      entryId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat de la couche Domain.
  Future<void> submitDomainLayerAskUserAnswers(
    String domainId,
    String entryId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = domainLayerChat(
      domainId,
      entryId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runDomainLayerTurn(
      domainId,
      entryId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat de la couche Domain en appliquant les valeurs par défaut.
  Future<void> skipDomainLayerAskUser(
    String domainId,
    String entryId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = domainLayerChat(
      domainId,
      entryId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runDomainLayerTurn(
      domainId,
      entryId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat de la couche Domain.
  Future<void> retryLastDomainLayerTurn(String domainId, String entryId) async {
    if (_isSending) return;
    final lastUser = domainLayerChat(domainId, entryId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour la couche Domain.',
      ),
    );
    await _runDomainLayerTurn(
      domainId,
      entryId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA de la couche Domain d'un modèle.
  Future<void> clearDomainLayerChat(String domainId, String entryId) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_domainLayerContextKey(domainId, entryId));
    await _updateDomainLayerChat(domainId, entryId, (_) => const []);
  }

  Future<void> _runDomainLayerTurn(
    String domainId,
    String entryId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final contracts = _domainContractsOf(domainId);
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return;
    final domainName = _domainCatalog.domains
        .firstWhere((d) => d.id == domainId)
        .name;

    SpecForgeProject? readModelProject() {
      final current = _domainContractsOf(domainId);
      final currentEntry = current?.entryById(entryId);
      if (current == null || currentEntry == null) return null;
      return DomainModelAiAgent.modelProject(
        current,
        currentEntry,
        domainId: domainId,
        modelPreferences: _modelPreferences,
      );
    }

    String buildPrompt(
      DomainContracts document,
      JsonNode target, {
      required bool afterReply,
    }) => DomainLayerAiAgent.buildTurnPrompt(
      domainName: domainName,
      contracts: document,
      entry: target,
      activeTab: domainLayerActiveTab(domainId, entryId),
      history: document.domainLayerChats[entryId] ?? const <SpecChatMessage>[],
      userInput: promptInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      domainId: domainId,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
    );

    var currentPrompt = buildPrompt(
      contracts,
      entry,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'dlmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateDomainLayerChat(domainId, entryId, (chat) => [...chat, message]);

    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: readModelProject,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: DomainLayerAiAgent.toolNames,
        );

    _isSending = true;
    _sendingDomainLayerKey = '$domainId/$entryId';
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Conception de la couche Domain (${entry.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateDomainLayerChat(
        domainId,
        entryId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.businessRules,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour de la couche Domain…',
            systemInstructionOverride: DomainLayerAiAgent.systemInstruction,
            staticGuideOverride: DomainLayerAiAgent.staticGuide,
            contextScopeKey: _domainLayerContextKey(domainId, entryId),
            contextTitle: 'Architecte Domain · ${entry.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'dlmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          final current = _domainContractsOf(domainId);
          final currentEntry = current?.entryById(entryId);
          if (current == null || currentEntry == null) return;
          var next = current;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = DomainLayerAiAgent.applyPatch(
              current.domainLayerFor(currentEntry),
              patch,
              modelObject: current.objectFor(currentEntry),
            );
            if (applied.summary.isNotEmpty) {
              next = next.withDomainLayer(entryId, layer: applied.layer);
              patchSummary = applied.summary;
            }
          }
          final assistantMessage = SpecChatMessage(
            id: 'dlmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainContracts(
            domainId,
            next.withDomainLayer(
              entryId,
              chat: [...?next.domainLayerChats[entryId], assistantMessage],
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Domain Layer IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final document = _domainContractsOf(domainId);
          final target = document?.entryById(entryId);
          final project = readModelProject();
          if (attempt < maxRecoveryAttempts - 1 &&
              isValidationError &&
              document != null &&
              target != null &&
              project != null) {
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                document,
                target,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                project,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'dlmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Couche Domain '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingDomainLayerKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Enregistre la spécification « Cas d’usage & orchestration » du domaine [domainId].
  Future<void> updateUseCaseOrchestration(
    String domainId,
    UseCaseOrchestrationSpec spec,
  ) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    spec.validate();
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(useCaseOrchestration: spec)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<bool> _updateUseCaseOrchestrationChat(
    String domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) update,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final current =
        domain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;
    await updateUseCaseOrchestration(
      domainId,
      current.copyWith(chatMessages: update(current.chatMessages)),
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Cas d’usage & orchestration » pour [domainId].
  Future<void> sendUseCaseOrchestrationMessage(
    String domainId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final activeTab = useCaseOrchestrationActiveTab(domainId);
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner « ${activeTab.label} ».'
              : 'Analyse les pièces jointes et complète les cas d’usage et Sagas.');
    await _runUseCaseOrchestrationTurn(
      domainId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Cas d’usage & orchestration ».
  Future<void> submitUseCaseOrchestrationAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = useCaseOrchestrationChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runUseCaseOrchestrationTurn(
      domainId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Cas d’usage & orchestration » avec les valeurs par défaut.
  Future<void> skipUseCaseOrchestrationAskUser(
    String domainId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = useCaseOrchestrationChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runUseCaseOrchestrationTurn(
      domainId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Cas d’usage & orchestration ».
  Future<void> retryLastUseCaseOrchestrationTurn(String domainId) async {
    if (_isSending) return;
    final lastUser = useCaseOrchestrationChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et complète les cas d’usage et Sagas.',
      ),
    );
    await _runUseCaseOrchestrationTurn(
      domainId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Cas d’usage & orchestration » d'un domaine.
  Future<void> clearUseCaseOrchestrationChat(String domainId) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_useCaseContextKey(domainId));
    await _updateUseCaseOrchestrationChat(domainId, (_) => const []);
  }

  Future<void> _runUseCaseOrchestrationTurn(
    String domainId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt(FunctionalDomain domain, {required bool afterReply}) =>
        UseCaseOrchestrationAiAgent.buildTurnPrompt(
          domain: domain,
          catalog: _domainCatalog,
          activeTab: useCaseOrchestrationActiveTab(domainId),
          history:
              domain.useCaseOrchestration?.chatMessages ??
              const <SpecChatMessage>[],
          userInput: promptInput,
          modelPreferences: _modelPreferences,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
          adrCatalog: _adrCatalog,
        );

    var currentPrompt = buildPrompt(
      initialDomain,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'ucmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateUseCaseOrchestrationChat(domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? UseCaseOrchestrationAiAgent.toolNames
        : UseCaseOrchestrationAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingUseCaseDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Conception des Use Cases & Sagas (${initialDomain.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateUseCaseOrchestrationChat(
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des Use Cases & Sagas…',
            systemInstructionOverride:
                UseCaseOrchestrationAiAgent.systemInstruction,
            staticGuideOverride: UseCaseOrchestrationAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _useCaseContextKey(domainId),
            contextTitle: 'Architecte Use Cases · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'ucmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          final currentDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (currentDomain == null) return;
          var nextSpec =
              currentDomain.useCaseOrchestration ??
              UseCaseOrchestrationSpec.empty;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final previousUseCaseIds = {for (final u in nextSpec.useCases) u.id};
            final previousSagaIds = {for (final s in nextSpec.sagas) s.id};
            final applied = UseCaseOrchestrationAiAgent.applyPatch(
              nextSpec,
              patch,
            );
            var patchedSpec = applied.spec;
            final activeServiceId = activeDesignBackendServiceIdFor(domainId);
            if (activeServiceId != null) {
              patchedSpec = patchedSpec.copyWith(
                useCases: [
                  for (final u in patchedSpec.useCases)
                    if (!previousUseCaseIds.contains(u.id) && u.serviceId == null)
                      u.copyWith(serviceId: activeServiceId)
                    else
                      u,
                ],
                sagas: [
                  for (final s in patchedSpec.sagas)
                    if (!previousSagaIds.contains(s.id) && s.serviceId == null)
                      s.copyWith(serviceId: activeServiceId)
                    else
                      s,
                ],
              );
            }
            nextSpec = patchedSpec;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'ucmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateUseCaseOrchestration(
            domainId,
            nextSpec.copyWith(
              chatMessages: [...nextSpec.chatMessages, assistantMessage],
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge UseCase Orchestration IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (attempt < maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestDomain.name,
                  name: latestDomain.name,
                  id: 'uc_retry_$domainId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'ucmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Cas d’usage & orchestration '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingUseCaseDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Set<String> _inboundExternalTypesFor(FunctionalDomain domain) {
    final types = <String>{};
    final contracts = domain.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          types.add(DomainContracts.technicalNameOf(entry));
          types.add(entry.name);
        }
      }
    }
    for (final vo in _domainCatalog.resolvedValueObjectsForDomain(domain.id)) {
      types.add(vo.spec.technicalName);
    }
    return types;
  }

  Future<bool> _updateInboundEndpointsChat(
    String domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> current) transform,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final current = domain.inboundEndpoints ?? DomainInboundEndpoints.empty;
    await updateDomainInboundEndpoints(
      domainId,
      current.withChatMessages(transform(current.chatMessages)),
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Points d’entrée entrants » pour [domainId].
  Future<void> sendInboundEndpointsMessage(
    String domainId,
    String text, {
    String? focusedEndpointId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner la conception des routes API.'
              : 'Analyse les pièces jointes et propose ou complète les routes API.');
    await _runInboundEndpointsTurn(
      domainId,
      focusedEndpointId: focusedEndpointId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Points d’entrée entrants ».
  Future<void> submitInboundEndpointsAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    String? focusedEndpointId,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = inboundEndpointsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runInboundEndpointsTurn(
      domainId,
      focusedEndpointId: focusedEndpointId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Points d’entrée entrants » avec les valeurs par défaut.
  Future<void> skipInboundEndpointsAskUser(
    String domainId,
    String messageId, {
    String? focusedEndpointId,
  }) async {
    if (_isSending) return;
    final target = inboundEndpointsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runInboundEndpointsTurn(
      domainId,
      focusedEndpointId: focusedEndpointId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Points d’entrée entrants ».
  Future<void> retryLastInboundEndpointsTurn(
    String domainId, {
    String? focusedEndpointId,
  }) async {
    if (_isSending) return;
    final lastUser = inboundEndpointsChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text:
            'La tentative précédente a échoué. Corrige le format JSON et propose les routes API.',
      ),
    );
    await _runInboundEndpointsTurn(
      domainId,
      focusedEndpointId: focusedEndpointId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Points d’entrée entrants » d'un domaine.
  Future<void> clearInboundEndpointsChat(String domainId) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_inboundContextKey(domainId));
    await _updateInboundEndpointsChat(domainId, (_) => const []);
  }

  Future<void> _runInboundEndpointsTurn(
    String domainId, {
    String? focusedEndpointId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt(FunctionalDomain domain, {required bool afterReply}) =>
        InboundEndpointsAiAgent.buildTurnPrompt(
          domain: domain,
          catalog: _domainCatalog,
          history:
              domain.inboundEndpoints?.chatMessages ??
              const <SpecChatMessage>[],
          userInput: promptInput,
          modelPreferences: _modelPreferences,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedEndpointId: focusedEndpointId,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
          adrCatalog: _adrCatalog,
        );

    var currentPrompt = buildPrompt(
      initialDomain,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'inbmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateInboundEndpointsChat(domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? InboundEndpointsAiAgent.toolNames
        : InboundEndpointsAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingInboundDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Conception des routes API entrantes (${initialDomain.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateInboundEndpointsChat(
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des routes API entrantes…',
            systemInstructionOverride:
                InboundEndpointsAiAgent.systemInstruction,
            staticGuideOverride: InboundEndpointsAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _inboundContextKey(domainId),
            contextTitle: 'Architecte API · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'inbmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          final currentDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (currentDomain == null) return;
          var nextDoc =
              currentDomain.inboundEndpoints ?? DomainInboundEndpoints.empty;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final previousEndpointIds = {
              for (final ep in nextDoc.endpoints) ep.id,
            };
            final applied = InboundEndpointsAiAgent.applyPatch(
              nextDoc,
              patch,
              externalTypes: _inboundExternalTypesFor(currentDomain),
            );
            var patchedDoc = applied.document;
            final activeServiceId = activeDesignBackendServiceIdFor(domainId);
            if (activeServiceId != null) {
              for (final ep in patchedDoc.endpoints) {
                if (!previousEndpointIds.contains(ep.id)) {
                  final existingDetail = patchedDoc.detailsFor(ep.id);
                  if (existingDetail.serviceId == null) {
                    patchedDoc = patchedDoc.withDetails(
                      ep.id,
                      existingDetail.copyWith(serviceId: activeServiceId),
                    );
                  }
                }
              }
            }
            nextDoc = patchedDoc;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'inbmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainInboundEndpoints(
            domainId,
            nextDoc.withChatMessages([
              ...nextDoc.chatMessages,
              assistantMessage,
            ]),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Inbound Endpoints IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (attempt < maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestDomain.name,
                  name: latestDomain.name,
                  id: 'inb_retry_$domainId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'inbmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Points d’entrée entrants '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingInboundDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<bool> _updateOutboundMappingsChat(
    String domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> current) transform,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final current = domain.outboundMappings ?? DomainOutboundMappings.empty;
    await updateDomainOutboundMappings(
      domainId,
      current.withChatMessages(transform(current.chatMessages)),
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Mapping sortant » pour [domainId].
  Future<void> sendOutboundMappingsMessage(
    String domainId,
    String text, {
    String? focusedCallId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner les appels externes et le mapping Modèle ↔ API.'
              : 'Analyse les pièces jointes et propose les appels d’API externes et leur mapping ACL.');
    await _runOutboundMappingsTurn(
      domainId,
      focusedCallId: focusedCallId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Mapping sortant ».
  Future<void> submitOutboundMappingsAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    String? focusedCallId,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = outboundMappingsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runOutboundMappingsTurn(
      domainId,
      focusedCallId: focusedCallId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Mapping sortant » avec les valeurs par défaut.
  Future<void> skipOutboundMappingsAskUser(
    String domainId,
    String messageId, {
    String? focusedCallId,
  }) async {
    if (_isSending) return;
    final target = outboundMappingsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runOutboundMappingsTurn(
      domainId,
      focusedCallId: focusedCallId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Mapping sortant ».
  Future<void> retryLastOutboundMappingsTurn(
    String domainId, {
    String? focusedCallId,
  }) async {
    if (_isSending) return;
    final lastUser = outboundMappingsChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text:
            'La tentative précédente a échoué. Corrige le format JSON et propose les appels externes et leurs mappings.',
      ),
    );
    await _runOutboundMappingsTurn(
      domainId,
      focusedCallId: focusedCallId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Mapping sortant » d'un domaine.
  Future<void> clearOutboundMappingsChat(String domainId) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_outboundContextKey(domainId));
    await _updateOutboundMappingsChat(domainId, (_) => const []);
  }

  Future<void> _runOutboundMappingsTurn(
    String domainId, {
    String? focusedCallId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt(FunctionalDomain domain, {required bool afterReply}) =>
        OutboundMappingsAiAgent.buildTurnPrompt(
          domain: domain,
          catalog: _domainCatalog,
          history:
              domain.outboundMappings?.chatMessages ??
              const <SpecChatMessage>[],
          userInput: promptInput,
          modelPreferences: _modelPreferences,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedCallId: focusedCallId,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
          adrCatalog: _adrCatalog,
        );

    var currentPrompt = buildPrompt(
      initialDomain,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'outmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateOutboundMappingsChat(domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? OutboundMappingsAiAgent.toolNames
        : OutboundMappingsAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingOutboundDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Conception des mappings sortants & ACL (${initialDomain.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateOutboundMappingsChat(
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des appels externes & mappings ACL…',
            systemInstructionOverride:
                OutboundMappingsAiAgent.systemInstruction,
            staticGuideOverride: OutboundMappingsAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _outboundContextKey(domainId),
            contextTitle: 'Architecte Outbound & ACL · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'outmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          final currentDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (currentDomain == null) return;
          var nextDoc =
              currentDomain.outboundMappings ?? DomainOutboundMappings.empty;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final previousCallIds = {for (final c in nextDoc.calls) c.id};
            final applied = OutboundMappingsAiAgent.applyPatch(
              nextDoc,
              patch,
              domain: currentDomain,
              catalog: _domainCatalog,
              externalTypes: _inboundExternalTypesFor(currentDomain),
            );
            var patchedDoc = applied.document;
            final activeServiceId = activeDesignBackendServiceIdFor(domainId);
            if (activeServiceId != null) {
              for (final call in patchedDoc.calls) {
                if (!previousCallIds.contains(call.id)) {
                  final existingDetail = patchedDoc.detailsFor(call.id);
                  if (existingDetail.serviceId == null) {
                    patchedDoc = patchedDoc.withDetails(
                      call.id,
                      existingDetail.copyWith(serviceId: activeServiceId),
                    );
                  }
                }
              }
            }
            nextDoc = patchedDoc;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'outmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainOutboundMappings(
            domainId,
            nextDoc.withChatMessages([
              ...nextDoc.chatMessages,
              assistantMessage,
            ]),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Outbound Mappings IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (attempt < maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestDomain.name,
                  name: latestDomain.name,
                  id: 'out_retry_$domainId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'outmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Mapping sortant '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingOutboundDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<bool> _updateSystemsServicesChat(
    String domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) update,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final nextMessages = update(domain.systemsServicesChat);
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final item in _domainCatalog.domains)
            if (item.id == domainId)
              item.copyWith(systemsServicesChat: nextMessages)
            else
              item,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Systèmes & Services » pour [domainId].
  Future<void> sendSystemsServicesMessage(
    String domainId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final filterKind = systemsServicesActiveFilter(domainId);
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner les '
                    '${filterKind == null ? 'applicatifs du domaine applicatif' : filterKind.pluralLabel.toLowerCase()}.'
              : 'Analyse les pièces jointes et complète les applicatifs du domaine applicatif.');
    await _runSystemsServicesTurn(
      domainId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Systèmes & Services ».
  Future<void> submitSystemsServicesAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = systemsServicesChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runSystemsServicesTurn(
      domainId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Systèmes & Services » avec les valeurs par défaut.
  Future<void> skipSystemsServicesAskUser(
    String domainId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = systemsServicesChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runSystemsServicesTurn(
      domainId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Systèmes & Services ».
  Future<void> retryLastSystemsServicesTurn(String domainId) async {
    if (_isSending) return;
    final lastUser = systemsServicesChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et complète la cartographie Applicatifs.',
      ),
    );
    await _runSystemsServicesTurn(
      domainId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Systèmes & Services » d'un domaine.
  Future<void> clearSystemsServicesChat(String domainId) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_systemsServicesContextKey(domainId));
    await _updateSystemsServicesChat(domainId, (_) => const []);
  }

  Future<void> _runSystemsServicesTurn(
    String domainId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt(FunctionalDomain domain, {required bool afterReply}) =>
        SystemsServicesAiAgent.buildTurnPrompt(
          domain: domain,
          catalog: _domainCatalog,
          activeFilterKind: systemsServicesActiveFilter(domainId),
          history: domain.systemsServicesChat,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
          adrCatalog: _adrCatalog,
        );

    var currentPrompt = buildPrompt(
      initialDomain,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'sysmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateSystemsServicesChat(domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? SystemsServicesAiAgent.toolNames
        : SystemsServicesAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingSystemsServicesDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Cartographie Applicatifs (${initialDomain.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateSystemsServicesChat(
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des Applicatifs…',
            systemInstructionOverride: SystemsServicesAiAgent.systemInstruction,
            staticGuideOverride: SystemsServicesAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _systemsServicesContextKey(domainId),
            contextTitle: 'Architecte Urbaniste · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'sysmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          final currentDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (currentDomain == null) return;
          var nextCatalog = _domainCatalog;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = SystemsServicesAiAgent.applyPatch(
              nextCatalog,
              domainId: domainId,
              patch: patch,
            );
            nextCatalog = applied.catalog;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'sysmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainCatalog(
            nextCatalog.copyWith(
              domains: [
                for (final item in nextCatalog.domains)
                  if (item.id == domainId)
                    item.copyWith(
                      systemsServicesChat: [
                        ...item.systemsServicesChat,
                        assistantMessage,
                      ],
                    )
                  else
                    item,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Applicatifs IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (attempt < maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestDomain.name,
                  name: latestDomain.name,
                  id: 'sys_retry_$domainId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'sysmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Applicatifs '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingSystemsServicesDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<bool> _updateSystemCapabilitiesChat(
    String domainId,
    String serviceId,
    List<SpecChatMessage> Function(List<SpecChatMessage> current) update,
  ) async {
    final service = _domainCatalog.microservices
        .where((s) => s.domainId == domainId && s.id == serviceId)
        .firstOrNull;
    if (service == null) return false;
    final nextMessages = update(service.capabilitiesChat);
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        microservices: [
          for (final item in _domainCatalog.microservices)
            if (item.id == serviceId && item.domainId == domainId)
              item.copyWith(capabilitiesChat: nextMessages)
            else
              item,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Capabilities & Sous-capabilities » pour
  /// le système [serviceId] du domaine [domainId].
  Future<void> sendSystemCapabilitiesMessage(
    String domainId,
    String serviceId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner les capabilities et sous-capabilities de ce système.'
              : 'Analyse les pièces jointes et complète les capabilities et sous-capabilities de ce système.');
    await _runSystemCapabilitiesTurn(
      domainId,
      serviceId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Capabilities ».
  Future<void> submitSystemCapabilitiesAskUserAnswers(
    String domainId,
    String serviceId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = systemCapabilitiesChat(domainId, serviceId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runSystemCapabilitiesTurn(
      domainId,
      serviceId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Capabilities » avec les valeurs par défaut.
  Future<void> skipSystemCapabilitiesAskUser(
    String domainId,
    String serviceId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = systemCapabilitiesChat(domainId, serviceId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runSystemCapabilitiesTurn(
      domainId,
      serviceId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Capabilities ».
  Future<void> retryLastSystemCapabilitiesTurn(
    String domainId,
    String serviceId,
  ) async {
    if (_isSending) return;
    final lastUser = systemCapabilitiesChat(domainId, serviceId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text:
            'La tentative précédente a échoué. Corrige le format JSON et complète les capabilities et sous-capabilities.',
      ),
    );
    await _runSystemCapabilitiesTurn(
      domainId,
      serviceId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Capabilities » pour [serviceId].
  Future<void> clearSystemCapabilitiesChat(
    String domainId,
    String serviceId,
  ) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(
      _systemCapabilitiesContextKey(domainId, serviceId),
    );
    await _updateSystemCapabilitiesChat(domainId, serviceId, (_) => const []);
  }

  Future<void> _runSystemCapabilitiesTurn(
    String domainId,
    String serviceId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final initialService = _domainCatalog.microservices
        .where((s) => s.domainId == domainId && s.id == serviceId)
        .firstOrNull;
    if (initialDomain == null || initialService == null) return;

    String buildPrompt(
      FunctionalDomain domain,
      Microservice service, {
      required bool afterReply,
    }) => SystemCapabilitiesAiAgent.buildTurnPrompt(
      domain: domain,
      service: service,
      catalog: _domainCatalog,
      history: service.capabilitiesChat,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );

    var currentPrompt = buildPrompt(
      initialDomain,
      initialService,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'capmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateSystemCapabilitiesChat(
          domainId,
          serviceId,
          (chat) => [...chat, message],
        );

    final activeProject = _project;
    final activeTools = activeProject != null
        ? SystemCapabilitiesAiAgent.toolNames
        : SystemCapabilitiesAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingSystemCapabilitiesKey = _systemCapabilitiesKey(domainId, serviceId);
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Cartographie des capabilities (${initialService.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateSystemCapabilitiesChat(
        domainId,
        serviceId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des capabilities…',
            systemInstructionOverride:
                SystemCapabilitiesAiAgent.systemInstruction,
            staticGuideOverride: SystemCapabilitiesAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _systemCapabilitiesContextKey(domainId, serviceId),
            contextTitle: 'Architecte Capacitaire · ${initialService.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'capmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var nextCatalog = _domainCatalog;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = SystemCapabilitiesAiAgent.applyPatch(
              nextCatalog,
              domainId: domainId,
              serviceId: serviceId,
              patch: patch,
            );
            nextCatalog = applied.catalog;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'capmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainCatalog(
            nextCatalog.copyWith(
              microservices: [
                for (final item in nextCatalog.microservices)
                  if (item.id == serviceId && item.domainId == domainId)
                    item.copyWith(
                      capabilitiesChat: [
                        ...item.capabilitiesChat,
                        assistantMessage,
                      ],
                    )
                  else
                    item,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Capabilities IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          final latestService = _domainCatalog.microservices
              .where((s) => s.domainId == domainId && s.id == serviceId)
              .firstOrNull;
          if (attempt < maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null &&
              latestService != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestService.name,
                  name: latestService.name,
                  id: 'cap_retry_$serviceId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                latestService,
                afterReply: afterAskUserReply,
              ),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'capmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Capabilities '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingSystemCapabilitiesKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Interroge l'IA pour proposer des Capabilities et/ou Sous-capabilities
  /// sélectionnables sans modifier le catalogue tant que l'utilisateur n'a pas validé.
  Future<CapabilityDiscoveryResult> discoverSystemCapabilitiesProposals(
    String domainId,
    String serviceId, {
    String? parentCapabilityId,
    String? userGuidance,
    ValueChanged<String>? onStatus,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final service = _domainCatalog.microservices
        .where((s) => s.domainId == domainId && s.id == serviceId)
        .firstOrNull;
    if (domain == null || service == null) {
      throw const FormatException('Domaine ou système introuvable.');
    }
    final parentCap = parentCapabilityId == null
        ? null
        : service.capabilities
              .where((c) => c.id == parentCapabilityId)
              .firstOrNull;

    final prompt = SystemCapabilitiesAiAgent.buildDiscoveryPrompt(
      domain: domain,
      service: service,
      catalog: _domainCatalog,
      parentCapability: parentCap,
      userGuidance: userGuidance,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );

    onStatus?.call(
      parentCap == null
          ? 'Analyse de « ${service.name} » et proposition de capabilities…'
          : 'Proposition de sous-capabilities pour « ${parentCap.name} »…',
    );

    final stream = _aiService.streamTurn(
      stage: SpecForgeStage.specifications,
      prompt: prompt,
      speedMode: _speedMode,
      enforceJsonResponse: true,
      systemInstructionOverride:
          SystemCapabilitiesAiAgent.discoverySystemInstruction,
      staticGuideOverride: SystemCapabilitiesAiAgent.discoverySchemaGuide,
    );

    var accumulated = '';
    await for (final event in stream) {
      if (event.accumulatedText.isNotEmpty) {
        accumulated = event.accumulatedText;
      } else if (event.deltaText.isNotEmpty) {
        accumulated += event.deltaText;
      }
      if (accumulated.isNotEmpty) {
        onStatus?.call('Structuration des propositions IA…');
      }
    }

    return SystemCapabilitiesAiAgent.parseDiscoveryResponse(
      accumulated,
      catalog: _domainCatalog,
      domainId: domainId,
      serviceId: serviceId,
      parentCapabilityId: parentCap?.id,
    );
  }

  /// Applique et persiste les [selectedProposals] validées par l'utilisateur.
  Future<SystemCapabilitiesPatchResult> applySystemCapabilityProposals(
    String domainId,
    String serviceId,
    List<CapabilityProposal> selectedProposals,
  ) async {
    final applied = SystemCapabilitiesAiAgent.applyProposals(
      _domainCatalog,
      domainId: domainId,
      serviceId: serviceId,
      selectedProposals: selectedProposals,
    );
    if (applied.hasChanges) {
      await updateDomainCatalog(applied.catalog);
    }
    return applied;
  }

  static String _valueObjectsScopeKey(
    ValueObjectScope scope,
    String? domainId,
  ) => scope == ValueObjectScope.shared ? 'shared' : 'domain:${domainId ?? ''}';

  /// Retourne l'historique du chat IA du catalogue des Value Objects pour [scope]/[domainId].
  List<SpecChatMessage> valueObjectsChat({
    required ValueObjectScope scope,
    String? domainId,
  }) {
    if (scope == ValueObjectScope.shared) {
      return _domainCatalog.sharedValueObjectsChat;
    }
    return _domainCatalog.domains
            .where((d) => d.id == domainId)
            .firstOrNull
            ?.valueObjectsChat ??
        const <SpecChatMessage>[];
  }

  /// Indique si un tour IA Value Objects est en cours pour [scope]/[domainId].
  bool isSendingValueObjects({
    required ValueObjectScope scope,
    String? domainId,
  }) =>
      _isSending &&
      _sendingValueObjectsKey == _valueObjectsScopeKey(scope, domainId);

  /// Crée ou met à jour un [ValueObjectSpec] dans la portée [scope] (`shared` ou `domain`).
  Future<void> upsertValueObject(
    ValueObjectSpec vo, {
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    vo.validate();
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      final list = List<ValueObjectSpec>.from(
        _domainCatalog.sharedValueObjects,
      );
      final idx = list.indexWhere((item) => item.id == vo.id);
      if (idx >= 0) {
        list[idx] = vo;
      } else {
        list.add(vo);
      }
      await updateDomainCatalog(
        _domainCatalog.copyWith(sharedValueObjects: list, updatedAt: now),
      );
      return;
    }
    if (domainId == null ||
        !_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw FormatException('Domaine introuvable : $domainId');
    }
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId)
              d.copyWith(
                valueObjects: [
                  for (final item in d.valueObjects)
                    if (item.id == vo.id) vo else item,
                  if (!d.valueObjects.any((item) => item.id == vo.id)) vo,
                ],
              )
            else
              d,
        ],
        updatedAt: now,
      ),
    );
  }

  /// Supprime le Value Object [voId] de la portée [scope]/[domainId].
  Future<void> deleteValueObject(
    String voId, {
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          sharedValueObjects: [
            for (final vo in _domainCatalog.sharedValueObjects)
              if (vo.id != voId) vo,
          ],
          updatedAt: now,
        ),
      );
      return;
    }
    if (domainId == null) return;
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId)
              d.copyWith(
                valueObjects: [
                  for (final vo in d.valueObjects)
                    if (vo.id != voId) vo,
                ],
              )
            else
              d,
        ],
        updatedAt: now,
      ),
    );
  }

  /// Importe une sélection de [presets] (en ignorant les doublons de `technicalName`)
  /// dans la portée [scope]/[domainId] et retourne le nombre d'ajouts effectifs.
  Future<int> importValueObjectPresets(
    List<ValueObjectSpec> presets, {
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    final existing = scope == ValueObjectScope.shared
        ? _domainCatalog.sharedValueObjects
        : (_domainCatalog.domains
                  .where((d) => d.id == domainId)
                  .firstOrNull
                  ?.valueObjects ??
              const <ValueObjectSpec>[]);
    final takenTech = {for (final v in existing) v.technicalName.toLowerCase()};
    final takenIds = {
      for (final v in existing) v.id,
      for (final v in _domainCatalog.sharedValueObjects) v.id,
    };
    final toAdd = <ValueObjectSpec>[];
    for (final preset in presets) {
      if (!takenTech.add(preset.technicalName.toLowerCase())) continue;
      var id = preset.id;
      if (takenIds.contains(id)) {
        id = 'vo_${shortid.generate()}';
      }
      takenIds.add(id);
      toAdd.add(preset.copyWith(id: id));
    }
    if (toAdd.isEmpty) return 0;
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          sharedValueObjects: [...existing, ...toAdd],
          updatedAt: now,
        ),
      );
    } else if (domainId != null) {
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          domains: [
            for (final d in _domainCatalog.domains)
              if (d.id == domainId)
                d.copyWith(valueObjects: [...d.valueObjects, ...toAdd])
              else
                d,
          ],
          updatedAt: now,
        ),
      );
    }
    return toAdd.length;
  }

  /// Déplace un Value Object [voId] entre le Shared Kernel et un domaine.
  Future<void> moveValueObjectScope(
    String voId, {
    required ValueObjectScope fromScope,
    String? fromDomainId,
    required ValueObjectScope toScope,
    String? toDomainId,
  }) async {
    if (fromScope == toScope && fromDomainId == toDomainId) return;
    final sourceList = fromScope == ValueObjectScope.shared
        ? _domainCatalog.sharedValueObjects
        : (_domainCatalog.domains
                  .where((d) => d.id == fromDomainId)
                  .firstOrNull
                  ?.valueObjects ??
              const <ValueObjectSpec>[]);
    final target = sourceList.where((v) => v.id == voId).firstOrNull;
    if (target == null) return;

    var nextShared = List<ValueObjectSpec>.from(
      _domainCatalog.sharedValueObjects,
    );
    var nextDomains = List<FunctionalDomain>.from(_domainCatalog.domains);

    if (fromScope == ValueObjectScope.shared) {
      nextShared = [
        for (final v in nextShared)
          if (v.id != voId) v,
      ];
    } else {
      nextDomains = [
        for (final d in nextDomains)
          if (d.id == fromDomainId)
            d.copyWith(
              valueObjects: [
                for (final v in d.valueObjects)
                  if (v.id != voId) v,
              ],
            )
          else
            d,
      ];
    }

    if (toScope == ValueObjectScope.shared) {
      nextShared.add(target);
    } else {
      if (toDomainId == null || !nextDomains.any((d) => d.id == toDomainId)) {
        throw FormatException('Domaine cible introuvable : $toDomainId');
      }
      nextDomains = [
        for (final d in nextDomains)
          if (d.id == toDomainId)
            d.copyWith(valueObjects: [...d.valueObjects, target])
          else
            d,
      ];
    }

    await updateDomainCatalog(
      _domainCatalog.copyWith(
        sharedValueObjects: nextShared,
        domains: nextDomains,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Crée (ou réutilise) [valueObject] dans [scope] et remplace atomiquement
  /// l'attribut à [attributePath] du modèle [entryId] par ce Value Object.
  Future<void> promoteAttributeToValueObject({
    required String domainId,
    required String entryId,
    required List<String> attributePath,
    required ValueObjectSpec valueObject,
    required ValueObjectScope scope,
    bool createIfMissing = true,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final contracts = domain?.contracts;
    final entry = contracts?.entryById(entryId);
    if (domain == null || contracts == null || entry == null) return;

    var catalog = _domainCatalog;
    var effectiveVoId = valueObject.id;

    if (createIfMissing) {
      valueObject.validate();
      final existingList = scope == ValueObjectScope.shared
          ? catalog.sharedValueObjects
          : domain.valueObjects;
      final existingSameTech = existingList
          .where(
            (v) =>
                v.id == valueObject.id ||
                v.technicalName.toLowerCase() ==
                    valueObject.technicalName.toLowerCase(),
          )
          .firstOrNull;
      if (existingSameTech != null) {
        effectiveVoId = existingSameTech.id;
      } else if (scope == ValueObjectScope.shared) {
        catalog = catalog.copyWith(
          sharedValueObjects: [...catalog.sharedValueObjects, valueObject],
        );
      } else {
        catalog = catalog.copyWith(
          domains: [
            for (final d in catalog.domains)
              if (d.id == domainId)
                d.copyWith(valueObjects: [...d.valueObjects, valueObject])
              else
                d,
          ],
        );
      }
    }

    final currentObject = contracts.objectFor(entry);
    final updatedObject = ValueObjectPrimitiveDetector.replaceAttributeAtPath(
      currentObject,
      attributePath,
      valueObjectId: effectiveVoId,
    );
    final updatedContracts = contracts.withModel(
      entryId,
      object: updatedObject,
    );
    await updateDomainCatalog(
      catalog.copyWith(
        domains: [
          for (final d in catalog.domains)
            if (d.id == domainId)
              d.copyWith(contracts: updatedContracts)
            else
              d,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Remplace l'attribut à [attributePath] du modèle [entryId] par un VO existant [valueObjectId].
  Future<void> replaceAttributeWithExistingValueObject({
    required String domainId,
    required String entryId,
    required List<String> attributePath,
    required String valueObjectId,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final contracts = domain?.contracts;
    final entry = contracts?.entryById(entryId);
    if (domain == null || contracts == null || entry == null) return;
    final updatedObject = ValueObjectPrimitiveDetector.replaceAttributeAtPath(
      contracts.objectFor(entry),
      attributePath,
      valueObjectId: valueObjectId,
    );
    await updateDomainModelObject(domainId, updatedObject);
  }

  static String _truncateAuditDetails(String raw) =>
      raw.length <= 2000 ? raw : '${raw.substring(0, 1997)}...';

  /// Analyse l'évolution et les impacts transitifs des artefacts Design de [domainId]
  /// vis-à-vis de sa baseline active (ou de [baselineOverride] s'il est fourni).
  DomainEvolutionReport analyzeDomainEvolution(
    String domainId, {
    DomainIterationSnapshot? baselineOverride,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      return DomainEvolutionReport(
        domainId: domainId,
        baseline: baselineOverride,
      );
    }
    return DesignEvolutionAnalyzer.analyzeDomain(
      domain: domain,
      catalog: _domainCatalog,
      baselineOverride: baselineOverride,
    );
  }

  /// Capture un nouveau jalon d'itération ([DomainIterationSnapshot]) pour [domainId],
  /// l'active optionnellement comme baseline et consigne l'opération dans le journal d'audit.
  Future<DomainIterationSnapshot> createDomainIterationSnapshot(
    String domainId, {
    required String label,
    String notes = '',
    bool activateAsBaseline = true,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final nextIterationNumber =
        domain.iterationSnapshots
            .map((s) => s.iterationNumber)
            .fold<int>(0, (a, b) => a > b ? a : b) +
        1;
    final existingIds = {for (final s in domain.iterationSnapshots) s.id};
    var snapshotId = 'snap_${shortid.generate()}';
    while (existingIds.contains(snapshotId)) {
      snapshotId = 'snap_${shortid.generate()}';
    }
    final now = DateTime.now().toUtc();
    final snapshot = DomainIterationSnapshot.capture(
      id: snapshotId,
      iterationNumber: nextIterationNumber,
      label: label.trim(),
      notes: notes.trim(),
      createdAt: now,
      domain: domain,
      catalog: _domainCatalog,
    );
    final updatedDomain = domain.copyWith(
      iterationSnapshots: [...domain.iterationSnapshots, snapshot],
      activeBaselineSnapshotId: activateAsBaseline
          ? snapshot.id
          : domain.activeBaselineSnapshotId,
    );
    final event = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: now,
      actorUsername: 'local-user',
      domainId: domain.id,
      actionType: DomainAuditAction.create,
      targetKey: snapshot.id,
      details: _truncateAuditDetails(
        'Jalon d’itération #${snapshot.iterationNumber} « ${snapshot.label} » capturé '
        '(${snapshot.valueObjects.length} VO, ${snapshot.models.length} modèle(s), '
        '${snapshot.useCases.length} UC, ${snapshot.sagas.length} Saga(s))'
        '${activateAsBaseline ? ' [baseline active]' : ''}.',
      ),
    );
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId) updatedDomain else d,
        ],
        auditLog: [..._domainCatalog.auditLog, event],
        updatedAt: now,
      ),
    );
    return snapshot;
  }

  /// Définit (ou désactive lorsque [snapshotId] vaut `null`) le jalon d'itération
  /// servant de baseline active sur le domaine [domainId].
  Future<void> setActiveBaselineSnapshot(
    String domainId,
    String? snapshotId,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final cleanId = snapshotId?.trim();
    final effectiveId = (cleanId == null || cleanId.isEmpty) ? null : cleanId;
    if (effectiveId != null &&
        !domain.iterationSnapshots.any((s) => s.id == effectiveId)) {
      throw FormatException(
        'Snapshot de baseline introuvable dans ${domain.domainCode} : $effectiveId',
      );
    }
    if (domain.activeBaselineSnapshotId == effectiveId) return;
    final updatedDomain = effectiveId == null
        ? domain.copyWith(clearActiveBaselineSnapshotId: true)
        : domain.copyWith(activeBaselineSnapshotId: effectiveId);
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId) updatedDomain else d,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Supprime le snapshot d'itération [snapshotId] du domaine [domainId].
  ///
  /// Si ce snapshot était la baseline active, bascule automatiquement sur le
  /// dernier jalon restant (ou désactive la baseline s'il n'en reste aucun).
  Future<void> deleteDomainIterationSnapshot(
    String domainId,
    String snapshotId,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final target = domain.iterationSnapshots
        .where((s) => s.id == snapshotId)
        .firstOrNull;
    if (target == null) return;

    final remaining = [
      for (final s in domain.iterationSnapshots)
        if (s.id != snapshotId) s,
    ];
    String? nextBaselineId = domain.activeBaselineSnapshotId;
    var clearBaseline = false;
    if (domain.activeBaselineSnapshotId == snapshotId) {
      if (remaining.isEmpty) {
        nextBaselineId = null;
        clearBaseline = true;
      } else {
        var latest = remaining.first;
        for (final candidate in remaining.skip(1)) {
          if (candidate.iterationNumber > latest.iterationNumber ||
              (candidate.iterationNumber == latest.iterationNumber &&
                  !candidate.createdAt.isBefore(latest.createdAt))) {
            latest = candidate;
          }
        }
        nextBaselineId = latest.id;
      }
    }

    final now = DateTime.now().toUtc();
    final updatedDomain = domain.copyWith(
      iterationSnapshots: remaining,
      activeBaselineSnapshotId: nextBaselineId,
      clearActiveBaselineSnapshotId: clearBaseline,
    );
    final event = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: now,
      actorUsername: 'local-user',
      domainId: domain.id,
      actionType: DomainAuditAction.delete,
      targetKey: target.id,
      details: _truncateAuditDetails(
        'Jalon d’itération #${target.iterationNumber} « ${target.label} » supprimé.',
      ),
    );
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId) updatedDomain else d,
        ],
        auditLog: [..._domainCatalog.auditLog, event],
        updatedAt: now,
      ),
    );
  }

  /// Met à jour (ou fait défiler lorsque [status] vaut `null`) le statut
  /// d'avancement de l'étape [stage] sur le Value Object [voId].
  Future<void> updateValueObjectStageStatus({
    required String voId,
    required ValueObjectScope scope,
    String? domainId,
    required ContractStage stage,
    ContractStatus? status,
  }) async {
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      final target = _domainCatalog.sharedValueObjects
          .where((v) => v.id == voId)
          .firstOrNull;
      if (target == null) {
        throw StateError('Value Object partagé introuvable : $voId');
      }
      final resolvedStatus =
          status ?? nextContractStatus(target.statusOf(stage));
      final nextStates = Map<ContractStage, ContractStatus>.from(target.states)
        ..[stage] = resolvedStatus;
      final updatedVo = target.copyWith(states: nextStates);
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          sharedValueObjects: [
            for (final v in _domainCatalog.sharedValueObjects)
              if (v.id == voId) updatedVo else v,
          ],
          updatedAt: now,
        ),
      );
      return;
    }

    final domain = domainId == null
        ? null
        : _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final target = domain.valueObjects.where((v) => v.id == voId).firstOrNull;
    if (target == null) {
      throw StateError(
        'Value Object introuvable dans ${domain.domainCode} : $voId',
      );
    }
    final resolvedStatus = status ?? nextContractStatus(target.statusOf(stage));
    final nextStates = Map<ContractStage, ContractStatus>.from(target.states)
      ..[stage] = resolvedStatus;
    final updatedVo = target.copyWith(states: nextStates);
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId)
              d.copyWith(
                valueObjects: [
                  for (final v in d.valueObjects)
                    if (v.id == voId) updatedVo else v,
                ],
              )
            else
              d,
        ],
        updatedAt: now,
      ),
    );
  }

  /// Met à jour la version sémantique `x.y.z` d'un artefact Design ([ValueObjectSpec],
  /// [ContractDetails], [ApplicationUseCaseSpec] ou [OrchestrationSagaSpec]) sans
  /// altérer ses indicateurs d'avancement ([ContractStage]).
  Future<void> applyDesignArtifactVersionBump({
    required String domainId,
    required DesignArtifactKind kind,
    required String artifactId,
    required String newVersion,
    ValueObjectScope? valueObjectScope,
  }) async {
    final cleanVersion = newVersion.trim();
    if (!ContractDetails.versionPattern.hasMatch(cleanVersion)) {
      throw FormatException(
        'La version doit être au format x.y.z : $newVersion',
      );
    }
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    final now = DateTime.now().toUtc();

    switch (kind) {
      case DesignArtifactKind.valueObject:
        final resolvedScope =
            valueObjectScope ??
            (domain.valueObjects.any((v) => v.id == artifactId)
                ? ValueObjectScope.domain
                : ValueObjectScope.shared);
        if (resolvedScope == ValueObjectScope.shared) {
          final target = _domainCatalog.sharedValueObjects
              .where((v) => v.id == artifactId)
              .firstOrNull;
          if (target == null) {
            throw StateError('Value Object partagé introuvable : $artifactId');
          }
          if (target.version == cleanVersion) return;
          final updatedVo = target.copyWith(version: cleanVersion);
          final event = AuditLogEntry(
            id: 'audit_${shortid.generate()}',
            recordedAt: now,
            actorUsername: 'local-user',
            domainId: domain.id,
            actionType: DomainAuditAction.update,
            targetKey: target.id,
            details: _truncateAuditDetails(
              'Version du Value Object partagé « ${target.technicalName} » '
              'incrémentée : v${target.version} → v$cleanVersion.',
            ),
          );
          await updateDomainCatalog(
            _domainCatalog.copyWith(
              sharedValueObjects: [
                for (final v in _domainCatalog.sharedValueObjects)
                  if (v.id == artifactId) updatedVo else v,
              ],
              auditLog: [..._domainCatalog.auditLog, event],
              updatedAt: now,
            ),
          );
          return;
        }

        final target = domain.valueObjects
            .where((v) => v.id == artifactId)
            .firstOrNull;
        if (target == null) {
          throw StateError(
            'Value Object introuvable dans ${domain.domainCode} : $artifactId',
          );
        }
        if (target.version == cleanVersion) return;
        final updatedVo = target.copyWith(version: cleanVersion);
        final event = AuditLogEntry(
          id: 'audit_${shortid.generate()}',
          recordedAt: now,
          actorUsername: 'local-user',
          domainId: domain.id,
          actionType: DomainAuditAction.update,
          targetKey: target.id,
          details: _truncateAuditDetails(
            'Version du Value Object « ${target.technicalName} » '
            'incrémentée : v${target.version} → v$cleanVersion.',
          ),
        );
        await updateDomainCatalog(
          _domainCatalog.copyWith(
            domains: [
              for (final d in _domainCatalog.domains)
                if (d.id == domainId)
                  d.copyWith(
                    valueObjects: [
                      for (final v in d.valueObjects)
                        if (v.id == artifactId) updatedVo else v,
                    ],
                  )
                else
                  d,
            ],
            auditLog: [..._domainCatalog.auditLog, event],
            updatedAt: now,
          ),
        );

      case DesignArtifactKind.model:
        final contracts = domain.contracts;
        final node = contracts?.entryById(artifactId);
        if (contracts == null || node == null) {
          throw StateError('Entrée de contrat introuvable : $artifactId');
        }
        final prevDetail =
            contracts.details[node.id] ?? ContractDetails.defaults;
        if (prevDetail.version == cleanVersion) return;
        final nextDetail = prevDetail.copyWith(version: cleanVersion);
        final nextContracts = contracts.edit(node, node.type, nextDetail);
        final event = AuditLogEntry(
          id: 'audit_${shortid.generate()}',
          recordedAt: now,
          actorUsername: 'local-user',
          domainId: domain.id,
          actionType: DomainAuditAction.update,
          targetKey: node.id,
          details: _truncateAuditDetails(
            'Version du modèle « ${node.name} » incrémentée : '
            'v${prevDetail.version} → v$cleanVersion.',
          ),
        );
        await updateDomainCatalog(
          _domainCatalog.copyWith(
            domains: [
              for (final d in _domainCatalog.domains)
                if (d.id == domainId)
                  d.copyWith(contracts: nextContracts)
                else
                  d,
            ],
            auditLog: [..._domainCatalog.auditLog, event],
            updatedAt: now,
          ),
        );

      case DesignArtifactKind.useCase:
        final orchestration = domain.useCaseOrchestration;
        final target = orchestration?.useCases
            .where((uc) => uc.id == artifactId)
            .firstOrNull;
        if (orchestration == null || target == null) {
          throw StateError('Use Case introuvable : $artifactId');
        }
        if (target.version == cleanVersion) return;
        final updatedUc = target.copyWith(version: cleanVersion);
        final nextOrchestration = orchestration.copyWith(
          useCases: [
            for (final uc in orchestration.useCases)
              if (uc.id == artifactId) updatedUc else uc,
          ],
        );
        final event = AuditLogEntry(
          id: 'audit_${shortid.generate()}',
          recordedAt: now,
          actorUsername: 'local-user',
          domainId: domain.id,
          actionType: DomainAuditAction.update,
          targetKey: target.id,
          details: _truncateAuditDetails(
            'Version du Use Case « ${target.name} » incrémentée : '
            'v${target.version} → v$cleanVersion.',
          ),
        );
        await updateDomainCatalog(
          _domainCatalog.copyWith(
            domains: [
              for (final d in _domainCatalog.domains)
                if (d.id == domainId)
                  d.copyWith(useCaseOrchestration: nextOrchestration)
                else
                  d,
            ],
            auditLog: [..._domainCatalog.auditLog, event],
            updatedAt: now,
          ),
        );

      case DesignArtifactKind.saga:
        final orchestration = domain.useCaseOrchestration;
        final target = orchestration?.sagas
            .where((s) => s.id == artifactId)
            .firstOrNull;
        if (orchestration == null || target == null) {
          throw StateError('Saga introuvable : $artifactId');
        }
        if (target.version == cleanVersion) return;
        final updatedSaga = target.copyWith(version: cleanVersion);
        final nextOrchestration = orchestration.copyWith(
          sagas: [
            for (final s in orchestration.sagas)
              if (s.id == artifactId) updatedSaga else s,
          ],
        );
        final event = AuditLogEntry(
          id: 'audit_${shortid.generate()}',
          recordedAt: now,
          actorUsername: 'local-user',
          domainId: domain.id,
          actionType: DomainAuditAction.update,
          targetKey: target.id,
          details: _truncateAuditDetails(
            'Version de la Saga « ${target.name} » incrémentée : '
            'v${target.version} → v$cleanVersion.',
          ),
        );
        await updateDomainCatalog(
          _domainCatalog.copyWith(
            domains: [
              for (final d in _domainCatalog.domains)
                if (d.id == domainId)
                  d.copyWith(useCaseOrchestration: nextOrchestration)
                else
                  d,
            ],
            auditLog: [..._domainCatalog.auditLog, event],
            updatedAt: now,
          ),
        );
    }
  }

  Future<bool> _updateValueObjectsChat(
    ValueObjectScope scope,
    String? domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) transform,
  ) async {
    final now = DateTime.now().toUtc();
    if (scope == ValueObjectScope.shared) {
      await updateDomainCatalog(
        _domainCatalog.copyWith(
          sharedValueObjectsChat: transform(
            _domainCatalog.sharedValueObjectsChat,
          ),
          updatedAt: now,
        ),
      );
      return true;
    }
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId)
              d.copyWith(valueObjectsChat: transform(d.valueObjectsChat))
            else
              d,
        ],
        updatedAt: now,
      ),
    );
    return true;
  }

  /// Envoie un message à l'agent IA du Catalogue des Value Objects.
  Future<void> sendValueObjectsMessage({
    required ValueObjectScope scope,
    String? domainId,
    required String text,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions pour concevoir et affiner les Value Objects hexagonaux.'
              : 'Analyse les pièces jointes et complète le catalogue des Value Objects.');
    await _runValueObjectsTurn(
      scope: scope,
      domainId: domainId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Value Objects.
  Future<void> submitValueObjectsAskUserAnswers({
    required ValueObjectScope scope,
    String? domainId,
    required String messageId,
    required Map<String, Object?> answers,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = valueObjectsChat(
      scope: scope,
      domainId: domainId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runValueObjectsTurn(
      scope: scope,
      domainId: domainId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Value Objects en appliquant les valeurs par défaut.
  Future<void> skipValueObjectsAskUser({
    required ValueObjectScope scope,
    String? domainId,
    required String messageId,
  }) async {
    if (_isSending) return;
    final target = valueObjectsChat(
      scope: scope,
      domainId: domainId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runValueObjectsTurn(
      scope: scope,
      domainId: domainId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Value Objects.
  Future<void> retryLastValueObjectsTurn({
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    if (_isSending) return;
    final lastUser = valueObjectsChat(scope: scope, domainId: domainId)
        .lastWhere(
          (m) => m.isUser,
          orElse: () => SpecChatMessage(
            id: '',
            isUser: true,
            text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour le catalogue des Value Objects.',
          ),
        );
    await _runValueObjectsTurn(
      scope: scope,
      domainId: domainId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat Value Objects pour [scope]/[domainId].
  Future<void> clearValueObjectsChat({
    required ValueObjectScope scope,
    String? domainId,
  }) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(
      _valueObjectsContextKey(scope: scope, domainId: domainId),
    );
    await _updateValueObjectsChat(scope, domainId, (_) => const []);
  }

  Future<void> _runValueObjectsTurn({
    required ValueObjectScope scope,
    String? domainId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialDomain = scope == ValueObjectScope.domain
        ? _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull
        : null;
    if (scope == ValueObjectScope.domain && initialDomain == null) return;

    String buildPrompt({required bool afterReply}) {
      final currentDomain = scope == ValueObjectScope.domain
          ? _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull
          : null;
      return ValueObjectsAiAgent.buildTurnPrompt(
        catalog: _domainCatalog,
        scope: scope,
        domain: currentDomain,
        history: valueObjectsChat(scope: scope, domainId: domainId),
        userInput: promptInput,
        modelPreferences: _modelPreferences,
        questioningLevel: _questioningLevel,
        afterAskUserReply: afterReply,
        forceFollowUpQuestions: forceFollowUpQuestions,
        activeProject: _project,
        companyGlossary: _companyGlossary,
      );
    }

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'vomsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateValueObjectsChat(scope, domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? ValueObjectsAiAgent.toolNames
        : ValueObjectsAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingValueObjectsKey = _valueObjectsScopeKey(scope, domainId);
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = scope == ValueObjectScope.shared
        ? 'Conception des Value Objects (Shared Kernel)…'
        : 'Conception des Value Objects (${initialDomain!.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateValueObjectsChat(
        scope,
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;

      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.businessObjects,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour du catalogue des Value Objects…',
            systemInstructionOverride: ValueObjectsAiAgent.systemInstruction,
            staticGuideOverride: ValueObjectsAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _valueObjectsContextKey(
              scope: scope,
              domainId: domainId,
            ),
            contextTitle: scope == ValueObjectScope.shared
                ? 'Architecte Value Objects · Shared Kernel'
                : 'Architecte Value Objects · ${initialDomain!.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'vomsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var nextCatalog = _domainCatalog;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final previousDomainVoIds =
                scope == ValueObjectScope.domain && domainId != null
                ? {
                    for (final vo
                        in nextCatalog.domains
                                .where((d) => d.id == domainId)
                                .firstOrNull
                                ?.valueObjects ??
                            const <ValueObjectSpec>[])
                      vo.id,
                  }
                : const <String>{};
            final applied = ValueObjectsAiAgent.applyPatch(
              nextCatalog,
              scope: scope,
              domainId: domainId,
              patch: patch,
            );
            var patchedCatalog = applied.catalog;
            final activeServiceId = scope == ValueObjectScope.domain
                ? activeDesignBackendServiceIdFor(domainId)
                : null;
            if (activeServiceId != null && domainId != null) {
              patchedCatalog = patchedCatalog.copyWith(
                domains: [
                  for (final d in patchedCatalog.domains)
                    if (d.id == domainId)
                      d.copyWith(
                        valueObjects: [
                          for (final vo in d.valueObjects)
                            if (!previousDomainVoIds.contains(vo.id) &&
                                vo.serviceId == null)
                              vo.copyWith(serviceId: activeServiceId)
                            else
                              vo,
                        ],
                      )
                    else
                      d,
                ],
              );
            }
            nextCatalog = patchedCatalog;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'vomsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          if (scope == ValueObjectScope.shared) {
            await updateDomainCatalog(
              nextCatalog.copyWith(
                sharedValueObjectsChat: [
                  ...nextCatalog.sharedValueObjectsChat,
                  assistantMessage,
                ],
                updatedAt: DateTime.now().toUtc(),
              ),
            );
          } else {
            await updateDomainCatalog(
              nextCatalog.copyWith(
                domains: [
                  for (final item in nextCatalog.domains)
                    if (item.id == domainId)
                      item.copyWith(
                        valueObjectsChat: [
                          ...item.valueObjectsChat,
                          assistantMessage,
                        ],
                      )
                    else
                      item,
                ],
                updatedAt: DateTime.now().toUtc(),
              ),
            );
          }
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Value Objects IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: initialDomain?.name ?? 'Shared Kernel',
                  name: initialDomain?.name ?? 'Shared Kernel',
                  id: 'vo_retry_${domainId ?? 'shared'}',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'vomsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Value Objects '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingValueObjectsKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Conception Frontend de domaine (Design System, Composants, Écrans, Maquettes & IA)
  // ---------------------------------------------------------------------------

  static String _frontendDesignScopeKey(
    String domainId,
    FrontendDesignWorkspaceMode mode,
  ) => '$domainId:${mode.name}';

  /// Magasin local de maquettes visuelles ancré sur le [workspaceDirectory] actif.
  FrontendMockupStore get frontendMockupStore =>
      FrontendMockupStore(workspaceDirectory);

  /// Retourne la spécification Frontend du domaine [domainId] ([FrontendDesignSpec.empty] si absente).
  FrontendDesignSpec frontendDesignForDomain(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.frontendDesign ??
      FrontendDesignSpec.empty;

  /// Retourne l'historique du chat IA Frontend pour [domainId] et l'atelier [mode].
  List<SpecChatMessage> frontendDesignChat({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
  }) {
    final spec = frontendDesignForDomain(domainId);
    return switch (mode) {
      FrontendDesignWorkspaceMode.designSystem => spec.designSystemChat,
      FrontendDesignWorkspaceMode.screensAndForms => spec.screensChat,
      FrontendDesignWorkspaceMode.navigationAndGuards => spec.navigationChat,
    };
  }

  /// Indique si un tour IA de conception Frontend est en cours pour [domainId] et [mode].
  bool isSendingFrontendDesign({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
  }) =>
      _isSending &&
      _sendingFrontendDesignKey == _frontendDesignScopeKey(domainId, mode);

  /// Valide et persiste la spécification Frontend [nextSpec] sur le domaine [domainId].
  Future<void> updateFrontendDesign(
    String domainId,
    FrontendDesignSpec nextSpec,
  ) async {
    nextSpec.validate();
    final existingDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (existingDomain == null) {
      throw FormatException('Domaine introuvable : $domainId');
    }
    final previousMockups = <FrontendMockupSnapshot>[
      if (existingDomain.frontendDesign != null) ...[
        for (final c in existingDomain.frontendDesign!.components) ...c.mockups,
        for (final s in existingDomain.frontendDesign!.screens) ...s.mockups,
      ],
    ];
    final now = DateTime.now().toUtc();
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final d in _domainCatalog.domains)
            if (d.id == domainId) d.copyWith(frontendDesign: nextSpec) else d,
        ],
        updatedAt: now,
      ),
    );
    if (previousMockups.isNotEmpty) {
      final store = frontendMockupStore;
      for (final snapshot in previousMockups) {
        await store.deleteSnapshotFileIfUnreferenced(snapshot, _domainCatalog);
      }
    }
  }

  /// Met à jour les tokens du Design System Frontend du domaine [domainId].
  Future<void> updateFrontendTokens(
    String domainId,
    FrontendDesignTokensSpec tokens,
  ) async {
    tokens.validate();
    final current = frontendDesignForDomain(domainId);
    await updateFrontendDesign(domainId, current.copyWith(tokens: tokens));
  }

  /// Crée ou met à jour un composant UI [component] dans le Design System du domaine [domainId].
  Future<void> upsertFrontendComponent(
    String domainId,
    FrontendUiComponentSpec component,
  ) async {
    component.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendUiComponentSpec>.from(current.components);
    final idx = list.indexWhere((item) => item.id == component.id);
    if (idx >= 0) {
      list[idx] = component;
    } else {
      list.add(component);
    }
    await updateFrontendDesign(domainId, current.copyWith(components: list));
  }

  /// Supprime le composant UI [componentId] du domaine [domainId] et nettoie ses maquettes orphelines.
  Future<void> deleteFrontendComponent(
    String domainId,
    String componentId,
  ) async {
    final current = frontendDesignForDomain(domainId);
    final removed = current.componentById(componentId);
    if (removed == null) return;
    final nextComponents = <FrontendUiComponentSpec>[
      for (final item in current.components)
        if (item.id != componentId) item,
    ];
    final nextScreens = <FrontendScreenDesignSpec>[
      for (final screen in current.screens)
        if (screen.slots.any((slot) => slot.componentId == componentId))
          screen.copyWith(
            slots: [
              for (final slot in screen.slots)
                if (slot.componentId == componentId)
                  slot.copyWith(clearComponentId: true)
                else
                  slot,
            ],
          )
        else
          screen,
    ];
    await updateFrontendDesign(
      domainId,
      current.copyWith(components: nextComponents, screens: nextScreens),
    );
    final store = frontendMockupStore;
    for (final mockup in removed.mockups) {
      await store.deleteSnapshotFileIfUnreferenced(mockup, _domainCatalog);
    }
  }

  /// Crée ou met à jour un écran Frontend [screen] dans le domaine [domainId].
  Future<void> upsertFrontendScreen(
    String domainId,
    FrontendScreenDesignSpec screen,
  ) async {
    screen.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendScreenDesignSpec>.from(current.screens);
    final idx = list.indexWhere((item) => item.id == screen.id);
    if (idx >= 0) {
      list[idx] = screen;
    } else {
      list.add(screen);
    }
    await updateFrontendDesign(domainId, current.copyWith(screens: list));
  }

  /// Supprime l'écran Frontend [screenId] du domaine [domainId] et nettoie ses maquettes orphelines.
  Future<void> deleteFrontendScreen(String domainId, String screenId) async {
    final current = frontendDesignForDomain(domainId);
    final removed = current.screenById(screenId);
    if (removed == null) return;
    final nextScreens = <FrontendScreenDesignSpec>[
      for (final item in current.screens)
        if (item.id != screenId) item,
    ];
    final nextRoutes = <FrontendRouteSpec>[
      for (final route in current.navigation.routes)
        if (route.linkedScreenId == screenId)
          route.copyWith(clearLinkedScreenId: true)
        else
          route,
    ];
    await updateFrontendDesign(
      domainId,
      current.copyWith(
        screens: nextScreens,
        navigation: current.navigation.copyWith(routes: nextRoutes),
      ),
    );
    final store = frontendMockupStore;
    for (final mockup in removed.mockups) {
      await store.deleteSnapshotFileIfUnreferenced(mockup, _domainCatalog);
    }
  }

  /// Met à jour la spécification complète de navigation Frontend du domaine [domainId].
  Future<void> updateFrontendNavigation(
    String domainId,
    FrontendNavigationSpec navigation,
  ) async {
    navigation.validate();
    final current = frontendDesignForDomain(domainId);
    await updateFrontendDesign(
      domainId,
      current.copyWith(navigation: navigation),
    );
  }

  /// Crée ou met à jour un shell applicatif [shell] dans le domaine [domainId].
  Future<void> upsertFrontendShell(
    String domainId,
    FrontendShellSpec shell,
  ) async {
    shell.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendShellSpec>.from(current.navigation.shells);
    final idx = list.indexWhere((s) => s.id == shell.id);
    if (idx >= 0) {
      list[idx] = shell;
    } else {
      list.add(shell);
    }
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(shells: list),
    );
  }

  /// Supprime le shell [shellId] et détache ses références sur les routes du domaine.
  Future<void> deleteFrontendShell(String domainId, String shellId) async {
    final current = frontendDesignForDomain(domainId);
    if (current.navigation.shellById(shellId) == null) return;
    final nextShells = <FrontendShellSpec>[
      for (final s in current.navigation.shells)
        if (s.id != shellId) s,
    ];
    final nextRoutes = <FrontendRouteSpec>[
      for (final r in current.navigation.routes)
        if (r.shellId == shellId) r.copyWith(clearShellId: true) else r,
    ];
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(shells: nextShells, routes: nextRoutes),
    );
  }

  /// Crée ou met à jour une route Frontend [route] dans le domaine [domainId].
  Future<void> upsertFrontendRoute(
    String domainId,
    FrontendRouteSpec route,
  ) async {
    route.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendRouteSpec>.from(current.navigation.routes);
    final idx = list.indexWhere((r) => r.id == route.id);
    if (idx >= 0) {
      list[idx] = route;
    } else {
      list.add(route);
    }
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(routes: list),
    );
  }

  /// Supprime la route [routeId] et nettoie les références parentales, shells et politique d'erreur.
  Future<void> deleteFrontendRoute(String domainId, String routeId) async {
    final current = frontendDesignForDomain(domainId);
    if (current.navigation.routeById(routeId) == null) return;
    final nextRoutes = <FrontendRouteSpec>[
      for (final r in current.navigation.routes)
        if (r.id != routeId)
          (r.parentRouteId == routeId ? r.copyWith(parentRouteId: '') : r),
    ];
    final nextShells = <FrontendShellSpec>[
      for (final s in current.navigation.shells)
        s.copyWith(
          homeRouteId: s.homeRouteId == routeId ? '' : s.homeRouteId,
          postLoginRouteId: s.postLoginRouteId == routeId
              ? ''
              : s.postLoginRouteId,
        ),
    ];
    final nextGuards = <FrontendRouteGuardSpec>[
      for (final g in current.navigation.guards)
        g.redirectRouteId == routeId ? g.copyWith(redirectRouteId: '') : g,
    ];
    final policy = current.navigation.errorPolicy;
    final nextPolicy = policy.copyWith(
      notFoundRouteId: policy.notFoundRouteId == routeId
          ? ''
          : policy.notFoundRouteId,
      forbiddenRouteId: policy.forbiddenRouteId == routeId
          ? ''
          : policy.forbiddenRouteId,
      unauthorizedRedirectRouteId: policy.unauthorizedRedirectRouteId == routeId
          ? ''
          : policy.unauthorizedRedirectRouteId,
    );
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(
        shells: nextShells,
        routes: nextRoutes,
        guards: nextGuards,
        errorPolicy: nextPolicy,
      ),
    );
  }

  /// Crée ou met à jour un guard de navigation [guard] dans le domaine [domainId].
  Future<void> upsertFrontendGuard(
    String domainId,
    FrontendRouteGuardSpec guard,
  ) async {
    guard.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendRouteGuardSpec>.from(current.navigation.guards);
    final idx = list.indexWhere((g) => g.id == guard.id);
    if (idx >= 0) {
      list[idx] = guard;
    } else {
      list.add(guard);
    }
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(guards: list),
    );
  }

  /// Supprime le guard [guardId] et le retire de toutes les routes du domaine.
  Future<void> deleteFrontendGuard(String domainId, String guardId) async {
    final current = frontendDesignForDomain(domainId);
    if (current.navigation.guardById(guardId) == null) return;
    final nextGuards = <FrontendRouteGuardSpec>[
      for (final g in current.navigation.guards)
        if (g.id != guardId) g,
    ];
    final nextRoutes = <FrontendRouteSpec>[
      for (final r in current.navigation.routes)
        if (r.guardIds.contains(guardId))
          r.copyWith(
            guardIds: [
              for (final id in r.guardIds)
                if (id != guardId) id,
            ],
          )
        else
          r,
    ];
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(guards: nextGuards, routes: nextRoutes),
    );
  }

  /// Active ou désactive le guard [guardId] sur la route [routeId] (matrice Routes × Guards).
  Future<void> toggleFrontendRouteGuard(
    String domainId, {
    required String routeId,
    required String guardId,
  }) async {
    final current = frontendDesignForDomain(domainId);
    final route = current.navigation.routeById(routeId);
    if (route == null) return;
    final nextGuardIds = List<String>.from(route.guardIds);
    if (nextGuardIds.contains(guardId)) {
      nextGuardIds.remove(guardId);
    } else {
      nextGuardIds.add(guardId);
    }
    await upsertFrontendRoute(
      domainId,
      route.copyWith(guardIds: nextGuardIds),
    );
  }

  /// Crée ou met à jour un deep link [deepLink] dans le domaine [domainId].
  Future<void> upsertFrontendDeepLink(
    String domainId,
    FrontendDeepLinkSpec deepLink,
  ) async {
    deepLink.validate();
    final current = frontendDesignForDomain(domainId);
    final list = List<FrontendDeepLinkSpec>.from(current.navigation.deepLinks);
    final idx = list.indexWhere((d) => d.id == deepLink.id);
    if (idx >= 0) {
      list[idx] = deepLink;
    } else {
      list.add(deepLink);
    }
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(deepLinks: list),
    );
  }

  /// Supprime le deep link [deepLinkId] du domaine [domainId].
  Future<void> deleteFrontendDeepLink(
    String domainId,
    String deepLinkId,
  ) async {
    final current = frontendDesignForDomain(domainId);
    final nextLinks = <FrontendDeepLinkSpec>[
      for (final d in current.navigation.deepLinks)
        if (d.id != deepLinkId) d,
    ];
    if (nextLinks.length == current.navigation.deepLinks.length) return;
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(deepLinks: nextLinks),
    );
  }

  /// Met à jour la politique d'erreurs de navigation (404/403/401/500) du domaine [domainId].
  Future<void> updateFrontendNavigationErrorPolicy(
    String domainId,
    FrontendNavigationErrorPolicy policy,
  ) async {
    policy.validate();
    final current = frontendDesignForDomain(domainId);
    await updateFrontendNavigation(
      domainId,
      current.navigation.copyWith(errorPolicy: policy),
    );
  }

  /// Enregistre atomiquement des octets d'image [bytes] dans le magasin de maquettes du workspace.
  Future<FrontendMockupSnapshot> attachFrontendMockupFromBytes({
    required Uint8List bytes,
    required String label,
    String fileName = 'mockup.png',
    String mimeType = 'image/png',
  }) => frontendMockupStore.saveFromBytes(
    bytes: bytes,
    label: label,
    fileName: fileName,
    mimeType: mimeType,
  );

  /// Convertit et persiste une pièce jointe [attachment] en [FrontendMockupSnapshot] local.
  Future<FrontendMockupSnapshot> attachFrontendMockupFromAttachment(
    VibeChatAttachment attachment, {
    String? label,
  }) => frontendMockupStore.saveFromAttachment(attachment, label: label);

  /// Promeut de manière non destructive la Spec UX du projet actif vers la conception Frontend de [domainId].
  Future<FrontendPromotionResult?> promoteActiveUxToFrontendDesign({
    required String domainId,
    String? targetApplicationId,
  }) async {
    final currentProject = _project;
    if (currentProject == null) return null;
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw FormatException('Domaine introuvable : $domainId');
    }
    final currentSpec = frontendDesignForDomain(domainId);
    final result = FrontendDesignPromoter.promoteFromProject(
      project: currentProject,
      current: currentSpec,
      targetApplicationId: targetApplicationId,
    );
    if (result.updatedSpec != currentSpec) {
      await updateFrontendDesign(domainId, result.updatedSpec);
    }
    return result;
  }

  Future<bool> _updateFrontendDesignChat(
    String domainId,
    FrontendDesignWorkspaceMode mode,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) transform,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final current = domain.frontendDesign ?? FrontendDesignSpec.empty;
    final nextSpec = switch (mode) {
      FrontendDesignWorkspaceMode.designSystem => current.copyWith(
        designSystemChat: transform(current.designSystemChat),
      ),
      FrontendDesignWorkspaceMode.screensAndForms => current.copyWith(
        screensChat: transform(current.screensChat),
      ),
      FrontendDesignWorkspaceMode.navigationAndGuards => current.copyWith(
        navigationChat: transform(current.navigationChat),
      ),
    };
    await updateFrontendDesign(domainId, nextSpec);
    return true;
  }

  /// Envoie un message (et d'éventuelles maquettes jointes ou référencées) à l'Architecte Frontend IA.
  Future<void> sendFrontendDesignMessage({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    required String text,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    List<FrontendMockupSnapshot> referencedMockups =
        const <FrontendMockupSnapshot>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final store = frontendMockupStore;
    final mergedAttachments = <VibeChatAttachment>[...attachments];
    final loadedMockupLabels = <String>[];
    for (final snapshot in referencedMockups) {
      final loaded = await store.toChatAttachment(snapshot);
      if (loaded == null) continue;
      final alreadyIncluded = mergedAttachments.any(
        (existing) =>
            (existing.path != null && existing.path == loaded.path) ||
            (existing.name == loaded.name &&
                listEquals(existing.bytes, loaded.bytes)),
      );
      if (!alreadyIncluded) {
        mergedAttachments.add(loaded);
      }
      loadedMockupLabels.add('${snapshot.label} (${snapshot.id})');
    }
    if (_isSending) return;

    final trimmed = text.trim();
    if (trimmed.isEmpty &&
        mergedAttachments.isEmpty &&
        !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? switch (mode) {
                  FrontendDesignWorkspaceMode.designSystem =>
                    'Pose-moi des questions pour concevoir et affiner le Design System et les composants UI.',
                  FrontendDesignWorkspaceMode.screensAndForms =>
                    'Pose-moi des questions pour concevoir et affiner les écrans, vues et formulaires Frontend.',
                  FrontendDesignWorkspaceMode.navigationAndGuards =>
                    'Pose-moi des questions pour concevoir et affiner les shells, routes typées, guards et deep links.',
                }
              : 'Analyse visuellement les maquettes jointes et complète le Design System, les composants UI et/ou les écrans Frontend.');
    final promptInput = loadedMockupLabels.isEmpty
        ? effectiveText
        : '$effectiveText\n\nMaquettes référencées jointes : ${loadedMockupLabels.join(', ')}';

    await _runFrontendDesignTurn(
      domainId: domainId,
      mode: mode,
      targetApplicationId: targetApplicationId,
      userDisplayText: effectiveText,
      promptInput: promptInput,
      attachments: mergedAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Conception Frontend.
  Future<void> submitFrontendDesignAskUserAnswers({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    required String messageId,
    required Map<String, Object?> answers,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = frontendDesignChat(
      domainId: domainId,
      mode: mode,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runFrontendDesignTurn(
      domainId: domainId,
      mode: mode,
      targetApplicationId: targetApplicationId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Conception Frontend en appliquant ses valeurs par défaut.
  Future<void> skipFrontendDesignAskUser({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    required String messageId,
  }) async {
    if (_isSending) return;
    final target = frontendDesignChat(
      domainId: domainId,
      mode: mode,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runFrontendDesignTurn(
      domainId: domainId,
      mode: mode,
      targetApplicationId: targetApplicationId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Conception Frontend.
  Future<void> retryLastFrontendDesignTurn({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
  }) async {
    if (_isSending) return;
    final lastUser = frontendDesignChat(domainId: domainId, mode: mode)
        .lastWhere(
          (m) => m.isUser,
          orElse: () => SpecChatMessage(
            id: '',
            isUser: true,
            text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour la conception Frontend.',
          ),
        );
    await _runFrontendDesignTurn(
      domainId: domainId,
      mode: mode,
      targetApplicationId: targetApplicationId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat Conception Frontend pour [domainId] et [mode].
  Future<void> clearFrontendDesignChat({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
  }) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_frontendDesignContextKey(domainId, mode));
    await _updateFrontendDesignChat(domainId, mode, (_) => const []);
  }

  Future<void> _runFrontendDesignTurn({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt({required bool afterReply}) {
      final currentDomain = _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull;
      if (currentDomain == null) return '';
      return FrontendDesignAiAgent.buildTurnPrompt(
        catalog: _domainCatalog,
        domain: currentDomain,
        mode: mode,
        targetApplicationId: targetApplicationId,
        history: frontendDesignChat(domainId: domainId, mode: mode),
        userInput: promptInput,
        modelPreferences: _modelPreferences,
        questioningLevel: _questioningLevel,
        afterAskUserReply: afterReply,
        forceFollowUpQuestions: forceFollowUpQuestions,
        activeProject: _project,
        companyGlossary: _companyGlossary,
        adrCatalog: _adrCatalog,
      );
    }

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'femsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateFrontendDesignChat(domainId, mode, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? FrontendDesignAiAgent.toolNames
        : FrontendDesignAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingFrontendDesignKey = _frontendDesignScopeKey(domainId, mode);
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = switch (mode) {
      FrontendDesignWorkspaceMode.designSystem =>
        'Conception Design System & Composants (${initialDomain.name})…',
      FrontendDesignWorkspaceMode.screensAndForms =>
        'Conception Écrans & Formulaires (${initialDomain.name})…',
      FrontendDesignWorkspaceMode.navigationAndGuards =>
        'Conception Navigation, Shell & Guards (${initialDomain.name})…',
    };
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      final started = await _updateFrontendDesignChat(
        domainId,
        mode,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;

      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour de la conception Frontend…',
            systemInstructionOverride:
                FrontendDesignAiAgent.systemInstructionFor(mode),
            staticGuideOverride: FrontendDesignAiAgent.staticGuideFor(mode),
            allowedToolNames: activeTools,
            contextScopeKey: _frontendDesignContextKey(domainId, mode),
            contextTitle:
                'Architecte Frontend (${mode.label}) · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'femsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var nextSpec = frontendDesignForDomain(domainId);
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = FrontendDesignAiAgent.applyPatch(
              current: nextSpec,
              patch: patch,
              defaultApplicationId: targetApplicationId,
            );
            nextSpec = applied.updatedSpec;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'femsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          final finalSpec = switch (mode) {
            FrontendDesignWorkspaceMode.designSystem => nextSpec.copyWith(
              designSystemChat: [
                ...nextSpec.designSystemChat,
                assistantMessage,
              ],
            ),
            FrontendDesignWorkspaceMode.screensAndForms => nextSpec.copyWith(
              screensChat: [...nextSpec.screensChat, assistantMessage],
            ),
            FrontendDesignWorkspaceMode.navigationAndGuards => nextSpec.copyWith(
              navigationChat: [...nextSpec.navigationChat, assistantMessage],
            ),
          };
          await updateFrontendDesign(domainId, finalSpec);
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Frontend Design IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: initialDomain.name,
                  name: initialDomain.name,
                  id: 'fe_retry_$domainId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'femsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Architecte Frontend '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingFrontendDesignKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  void _pushGlossaryUndo(CompanyGlossary snapshot) {
    _glossaryUndoStack.add(snapshot);
    if (_glossaryUndoStack.length > 40) {
      _glossaryUndoStack.removeAt(0);
    }
    _glossaryRedoStack.clear();
  }

  Future<void> _persistGlossary(CompanyGlossary glossary) async {
    final gen = ++_saveGeneration;
    _isSaving = true;
    notifyListeners();
    try {
      await _glossaryStore.saveGlossary(glossary);
    } finally {
      if (gen == _saveGeneration) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }

  /// Met à jour les préférences et règles techniques globales puis persiste sur disque.
  Future<void> updateModelPreferences(
    BusinessObjectModelPreferences updated, {
    bool recordUndo = true,
  }) async {
    updated.validate();
    if (updated == _modelPreferences) return;
    if (recordUndo) {
      _modelPrefsUndoStack.add(_modelPreferences);
      if (_modelPrefsUndoStack.length > 40) {
        _modelPrefsUndoStack.removeAt(0);
      }
      _modelPrefsRedoStack.clear();
    }
    _modelPreferences = updated;
    notifyListeners();
    await _persistModelPreferences(updated);
  }

  /// Ajoute ou met à jour une règle technique dans le dictionnaire global.
  Future<void> upsertTechnicalRule(TechnicalModelingRule rule) {
    rule.validate();
    final rules = List<TechnicalModelingRule>.from(
      _modelPreferences.technicalRules,
    );
    final idx = rules.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      rules[idx] = rule;
    } else {
      rules.add(rule);
    }
    return updateModelPreferences(
      _modelPreferences.copyWith(technicalRules: rules),
    );
  }

  /// Supprime une règle technique du dictionnaire global par [ruleId].
  Future<void> deleteTechnicalRule(String ruleId) {
    final next = _modelPreferences.technicalRules
        .where((r) => r.id != ruleId)
        .toList();
    return updateModelPreferences(
      _modelPreferences.copyWith(technicalRules: next),
    );
  }

  /// Réinitialise le dictionnaire technique et les préférences globales par défaut.
  Future<void> resetModelPreferencesToDefaults() =>
      updateModelPreferences(BusinessObjectModelPreferences.defaults);

  /// Annule la dernière modification du dictionnaire technique global.
  Future<void> undoModelPreferences() async {
    if (_modelPrefsUndoStack.isEmpty) return;
    final previous = _modelPrefsUndoStack.removeLast();
    _modelPrefsRedoStack.add(_modelPreferences);
    _modelPreferences = previous;
    notifyListeners();
    await _persistModelPreferences(previous);
  }

  /// Rétablit la dernière modification annulée du dictionnaire technique global.
  Future<void> redoModelPreferences() async {
    if (_modelPrefsRedoStack.isEmpty) return;
    final next = _modelPrefsRedoStack.removeLast();
    _modelPrefsUndoStack.add(_modelPreferences);
    _modelPreferences = next;
    notifyListeners();
    await _persistModelPreferences(next);
  }

  /// Convertit rétroactivement les identifiants/énums du projet actif selon les règles globales.
  Future<bool> applyModelCaseToActiveProject({
    bool applyAttributeCase = true,
    bool applyEnumCase = true,
  }) async {
    final current = _project;
    if (current == null || current.businessObjects.isEmpty) return false;
    final attrCase = applyAttributeCase
        ? _modelPreferences.attributeCase
        : null;
    final enumCase = applyEnumCase ? _modelPreferences.enumCase : null;
    if (attrCase == null && enumCase == null) return false;

    List<BusinessAttribute> convertAttrs(List<BusinessAttribute> list) {
      final used = <String>{};
      return [
        for (final attr in list)
          () {
            final base = attrCase != null
                ? attrCase.formatIdentifier(attr.name)
                : attr.name;
            var candidate = base;
            var suffix = 2;
            while (!used.add(candidate)) {
              candidate = '${base}_$suffix';
              suffix++;
            }
            final nextEnumValues =
                enumCase != null && attr.enumValues.isNotEmpty
                ? [for (final v in attr.enumValues) enumCase.formatValue(v)]
                : attr.enumValues;
            return attr.copyWith(
              name: candidate,
              enumValues: nextEnumValues,
              children: attr.children.isEmpty
                  ? const []
                  : convertAttrs(attr.children),
            );
          }(),
      ];
    }

    final updatedObjects = [
      for (final obj in current.businessObjects)
        obj.copyWith(
          attributes: convertAttrs(obj.attributes),
          relations: attrCase == null
              ? obj.relations
              : [
                  for (final rel in obj.relations)
                    rel.copyWith(name: attrCase.formatIdentifier(rel.name)),
                ],
          lifecycleStates: enumCase == null
              ? obj.lifecycleStates
              : [
                  for (final st in obj.lifecycleStates)
                    st.copyWith(name: enumCase.formatValue(st.name)),
                ],
          lifecycleTransitions: enumCase == null
              ? obj.lifecycleTransitions
              : [
                  for (final tr in obj.lifecycleTransitions)
                    tr.copyWith(
                      fromState: enumCase.formatValue(tr.fromState),
                      toState: enumCase.formatValue(tr.toState),
                    ),
                ],
        ),
    ];

    if (listEquals(updatedObjects, current.businessObjects)) return false;
    await updateProject(current.copyWith(businessObjects: updatedObjects));
    return true;
  }

  Future<void> _persistModelPreferences(
    BusinessObjectModelPreferences prefs,
  ) async {
    final gen = ++_saveGeneration;
    _isSaving = true;
    notifyListeners();
    try {
      await _modelDictionaryStore.save(prefs);
    } finally {
      if (gen == _saveGeneration) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }

  /// Met à jour la grille tarifaire TJM d'entreprise et la persiste sur disque.
  Future<void> updateEnterpriseRateCard(
    EnterpriseRateCard updated, {
    bool recordUndo = true,
  }) async {
    updated.validate();
    if (updated == _enterpriseRateCard) return;
    if (recordUndo) {
      _rateCardUndoStack.add(_enterpriseRateCard);
      if (_rateCardUndoStack.length > 40) {
        _rateCardUndoStack.removeAt(0);
      }
      _rateCardRedoStack.clear();
    }
    _enterpriseRateCard = updated;
    notifyListeners();
    await _persistEnterpriseRateCard(updated);
  }

  /// Réinitialise la grille tarifaire TJM d'entreprise aux valeurs par défaut.
  Future<void> resetEnterpriseRateCardToDefaults() =>
      updateEnterpriseRateCard(EnterpriseRateCard.defaults);

  /// Annule la dernière modification de la grille tarifaire d'entreprise.
  Future<void> undoEnterpriseRateCard() async {
    if (_rateCardUndoStack.isEmpty) return;
    final previous = _rateCardUndoStack.removeLast();
    _rateCardRedoStack.add(_enterpriseRateCard);
    _enterpriseRateCard = previous;
    notifyListeners();
    await _persistEnterpriseRateCard(previous);
  }

  /// Rétablit la dernière modification annulée de la grille tarifaire d'entreprise.
  Future<void> redoEnterpriseRateCard() async {
    if (_rateCardRedoStack.isEmpty) return;
    final next = _rateCardRedoStack.removeLast();
    _rateCardUndoStack.add(_enterpriseRateCard);
    _enterpriseRateCard = next;
    notifyListeners();
    await _persistEnterpriseRateCard(next);
  }

  Future<void> _persistEnterpriseRateCard(EnterpriseRateCard card) async {
    final gen = ++_saveGeneration;
    _isSaving = true;
    notifyListeners();
    try {
      await _enterpriseRateCardStore.save(card);
    } finally {
      if (gen == _saveGeneration) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }

  Future<void> _persistProject(SpecForgeProject project) async {
    final gen = ++_saveGeneration;
    _isSaving = true;
    notifyListeners();
    try {
      await _store.saveProject(project);
      _workspaceProjectsCache[project.id] = (
        updatedAt: project.updatedAt,
        project: project,
      );
      _recentProjects = await _store.listProjects();
    } finally {
      if (gen == _saveGeneration) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }

  // ===========================================================================
  // Inspection du contexte IA (aperçu en direct + dernier envoi réel)
  // ===========================================================================

  static const String _previewPlaceholderUserInput =
      '<Votre prochain message utilisateur>';
  static const String _globalContextKey = 'global';
  static const String _portfolioContextKey = 'portfolio';
  static const String _projectAuditContextKey = 'project_audit';
  static const String _glossaryContextKey = 'glossary';
  static const String _adrContextKey = 'adr';
  static const String _runContextKey = 'run';
  static const String _projectSearchContextKey = 'project_search';

  static String _ruleDetailContextKey(String ruleId) => 'ruleDetail:$ruleId';

  String _specStageContextKey(SpecForgeStage stage) =>
      'spec:${_project?.activeFeatureId ?? 'default'}:${stage.name}';
  String _uxStageContextKey(UxForgeStage stage) =>
      'ux:${_project?.activeFeatureId ?? 'default'}:${_uxScopeMode.name}:${stage.name}';
  String _qaStageContextKey(QaForgeStage stage) =>
      'qa:${_project?.activeFeatureId ?? 'default'}:${stage.name}';
  String _costStageContextKey(CostForgeStage stage) =>
      'cost:${_project?.activeFeatureId ?? 'default'}:${stage.name}';
  static String _domainModelContextKey(String domainId, String entryId) =>
      'domainModel:$domainId/$entryId';
  static String _domainLayerContextKey(String domainId, String entryId) =>
      'domainLayer:$domainId/$entryId';
  static String _useCaseContextKey(String domainId) => 'useCase:$domainId';
  static String _inboundContextKey(String domainId) => 'inbound:$domainId';
  static String _outboundContextKey(String domainId) => 'outbound:$domainId';
  static String _systemsServicesContextKey(String domainId) =>
      'systemsServices:$domainId';
  String _valueObjectsContextKey({
    required ValueObjectScope scope,
    String? domainId,
  }) => 'valueObjects:${_valueObjectsScopeKey(scope, domainId)}';
  static String _frontendDesignContextKey(
    String domainId,
    FrontendDesignWorkspaceMode mode,
  ) => 'frontendDesign:${_frontendDesignScopeKey(domainId, mode)}';

  void _recordSentAiContext({
    required String scopeKey,
    required String title,
    required String systemInstruction,
    required String staticGuide,
    required String prompt,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    List<Map<String, Object?>> conversationContents =
        const <Map<String, Object?>>[],
    required bool enforceJsonResponse,
  }) {
    _lastSentAiContexts[scopeKey] = SpecAiContextSnapshot(
      scopeKey: scopeKey,
      title: title,
      isLivePreview: false,
      capturedAt: DateTime.now().toUtc(),
      speedMode: _speedMode,
      questioningLevel: _questioningLevel,
      enforceJsonResponse: enforceJsonResponse,
      systemInstruction: systemInstruction,
      audienceDirective: SpecAiProviderSettings.buildAudienceDirective(
        role: _chatRole,
        level: _chatLevel,
        prism: _prism,
      ),
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
      attachments: [
        for (final a in attachments)
          SpecAiContextAttachmentSummary.fromAttachment(a),
      ],
      conversationContents: conversationContents,
    );
  }

  List<VibeToolDeclaration> _previewToolDeclarations({
    Set<String>? toolNames,
    Set<String>? allowedToolNames,
    bool requireActiveProject = false,
  }) {
    if (requireActiveProject &&
        _project == null &&
        _customToolRegistry == null) {
      return const <VibeToolDeclaration>[];
    }
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readEnterpriseRateCard: () => _enterpriseRateCard,
          readAdrCatalog: () => _adrCatalog,
          readAdrFocus: () => adrFocusSnapshot,
          readContextMapFocus: () => contextMapFocusSnapshot,
          readRunCatalog: () => _runCatalog,
          readWorkspaceProjects: () => _recentProjects,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: toolNames,
        );
    return _resolveEffectiveToolDeclarations(registry, allowedToolNames);
  }

  SpecAiContextInspection _buildInspection({
    required String scopeKey,
    required String title,
    required String systemInstruction,
    required String staticGuide,
    required String prompt,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    bool? enforceJsonResponse,
  }) {
    final preview = SpecAiContextSnapshot(
      scopeKey: scopeKey,
      title: title,
      isLivePreview: true,
      capturedAt: DateTime.now().toUtc(),
      speedMode: _speedMode,
      questioningLevel: _questioningLevel,
      enforceJsonResponse: enforceJsonResponse ?? tools.isEmpty,
      systemInstruction: systemInstruction,
      audienceDirective: SpecAiProviderSettings.buildAudienceDirective(
        role: _chatRole,
        level: _chatLevel,
        prism: _prism,
      ),
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
    );
    return SpecAiContextInspection(
      preview: preview,
      lastSent: _lastSentAiContexts[scopeKey],
    );
  }

  /// Inspecte le contexte IA complet de l'étape active (ou [stage]) du wizard Spec.
  SpecAiContextInspection? inspectSpecStageAiContext([SpecForgeStage? stage]) {
    final current = _project;
    if (current == null) return null;
    final targetStage = stage ?? current.currentStage;
    final prompt = SpecPromptBuilder.buildTurnPrompt(
      project: current,
      stage: targetStage,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      companyGlossary: _companyGlossary,
      domainCatalog: _domainCatalog,
      modelPreferencesOverride: _modelPreferences,
      focusedObjectId: _focusedObjectId,
      focusedAttributePath: _focusedAttributePath,
      businessObjectFilter: _businessObjectFilter,
      focusedEventStormFlowId: _focusedEventStormFlowId,
      focusedEventStormNodeId: _focusedEventStormNodeId,
      focusedExampleStoryId: _focusedExampleStoryId,
    );
    final tools = _previewToolDeclarations();
    return _buildInspection(
      scopeKey: _specStageContextKey(targetStage),
      title: '${targetStage.agentTitle} · Étape Spec',
      systemInstruction: GeminiSpecAiService.defaultSystemInstructionFor(
        targetStage,
      ),
      staticGuide: GeminiSpecAiService.defaultStaticGuideFor(targetStage),
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat global de questions transverses.
  SpecAiContextInspection? inspectGlobalQuestionAiContext() {
    final current = _project;
    if (current == null) return null;
    final prompt = SpecPromptBuilder.buildGlobalQuestionPrompt(
      project: current,
      userInput: _previewPlaceholderUserInput,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations();
    return _buildInspection(
      scopeKey: _globalContextKey,
      title: 'Architecte Transverse · Questions globales',
      systemInstruction: SpecStageAgent.globalQuestionSystemInstruction,
      staticGuide: SpecForgeToolRegistry.toolsGuide(),
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet de l'étape UX active (ou [stage]).
  SpecAiContextInspection? inspectUxStageAiContext([UxForgeStage? stage]) {
    final current = _project;
    if (current == null) return null;
    final targetStage = stage ?? current.uxSpec.currentStage;
    final uxAgent = UxStageAgent.forStage(targetStage);
    final staticGuide =
        '${uxAgent.patchSchemaGuide}\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: SpecForgeToolRegistry.uxStageToolNames)}';
    final prompt = UxPromptBuilder.buildTurnPrompt(
      project: current,
      stage: targetStage,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: _uxScopeMode,
      focusedJourneyId: _focusedJourneyId,
      focusedRouteId: _focusedRouteId,
      focusedScreenId: _focusedScreenId,
      focusedDocumentId: _focusedDocumentId,
      focusedZone: _focusedScreenZone,
      toolNames: SpecForgeToolRegistry.uxStageToolNames,
    );
    final tools = _previewToolDeclarations(
      toolNames: SpecForgeToolRegistry.uxStageToolNames,
      allowedToolNames: SpecForgeToolRegistry.uxStageToolNames,
    );
    return _buildInspection(
      scopeKey: _uxStageContextKey(targetStage),
      title: '${targetStage.agentTitle} · Étape UX',
      systemInstruction: uxAgent.systemInstruction,
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet de l'étape QA active (ou [stage]).
  SpecAiContextInspection? inspectQaStageAiContext([QaForgeStage? stage]) {
    final current = _project;
    if (current == null) return null;
    final targetStage = stage ?? current.qaSpec.currentStage;
    final qaAgent = QaStageAgent.forStage(targetStage);
    final staticGuide =
        '${qaAgent.patchSchemaGuide}\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: SpecForgeToolRegistry.qaStageToolNames)}';
    final prompt = QaPromptBuilder.buildTurnPrompt(
      project: current,
      stage: targetStage,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      focusedFixtureId: _focusedFixtureId,
      focusedFeatureId: _focusedFeatureId,
      focusedScenarioId: _focusedScenarioId,
      focusedTddSuiteId: _focusedTddSuiteId,
      toolNames: SpecForgeToolRegistry.qaStageToolNames,
    );
    final tools = _previewToolDeclarations(
      toolNames: SpecForgeToolRegistry.qaStageToolNames,
      allowedToolNames: SpecForgeToolRegistry.qaStageToolNames,
    );
    return _buildInspection(
      scopeKey: _qaStageContextKey(targetStage),
      title: '${targetStage.agentTitle} · Étape QA',
      systemInstruction: qaAgent.systemInstruction,
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet de l'étape Chiffrage FinOps active (ou [stage]).
  SpecAiContextInspection? inspectCostStageAiContext([CostForgeStage? stage]) {
    final current = _project;
    if (current == null) return null;
    final targetStage = stage ?? current.costSpec.currentStage;
    final costAgent = CostStageAgent.forStage(targetStage);
    final staticGuide = CostPromptBuilder.buildStaticGuide(targetStage);
    final prompt = CostPromptBuilder.buildTurnPrompt(
      project: current,
      stage: targetStage,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      enterpriseRateCard: _enterpriseRateCard,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      focusedProfileId: _focusedCostProfileId,
      focusedWbsItemId: _focusedWbsItemId,
      focusedRunItemId: _focusedRunItemId,
      focusedRiskItemId: _focusedRiskItemId,
      toolNames: SpecForgeToolRegistry.costStageToolNames,
    );
    final tools = _previewToolDeclarations(
      toolNames: SpecForgeToolRegistry.costStageToolNames,
      allowedToolNames: SpecForgeToolRegistry.costStageToolNames,
    );
    return _buildInspection(
      scopeKey: _costStageContextKey(targetStage),
      title: '${targetStage.agentTitle} · Étape Chiffrage',
      systemInstruction: costAgent.systemInstruction,
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat de découpage Produit (Initiatives & Features).
  SpecAiContextInspection? inspectPortfolioAiContext({SpecForgePrism? prism}) {
    final current = _project;
    if (current == null) return null;
    final prompt = PortfolioSlicingAiAgent.buildTurnPrompt(
      project: current,
      history: current.portfolioChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      prism: prism,
    );
    final tools = _previewToolDeclarations(
      toolNames: PortfolioSlicingAiAgent.toolNames,
      allowedToolNames: PortfolioSlicingAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: _portfolioContextKey,
      title: 'Découpage Produit IA',
      systemInstruction: PortfolioSlicingAiAgent.systemInstruction,
      staticGuide: PortfolioSlicingAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Revue & Audit projet ».
  SpecAiContextInspection? inspectProjectAuditAiContext() {
    final current = _project;
    if (current == null) return null;
    final report = ProjectAuditAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
      domainCatalog: _domainCatalog,
    );
    final prompt = ProjectAuditAiAgent.buildTurnPrompt(
      project: current,
      report: report,
      history: current.projectAudit.chatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
    final tools = _previewToolDeclarations(
      toolNames: ProjectAuditAiAgent.toolNames,
      allowedToolNames: ProjectAuditAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: _projectAuditContextKey,
      title: 'Auditeur Projet IA',
      systemInstruction: ProjectAuditAiAgent.systemInstruction,
      staticGuide: ProjectAuditAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat Glossaire d'entreprise.
  SpecAiContextInspection inspectGlossaryAiContext() {
    final prompt = CompanyGlossaryAiAgent.buildTurnPrompt(
      glossary: _companyGlossary,
      history: _glossaryChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
    );
    final effectiveTools = _project != null
        ? CompanyGlossaryAiAgent.toolNames
        : CompanyGlossaryAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: effectiveTools,
      allowedToolNames: effectiveTools,
    );
    return _buildInspection(
      scopeKey: _glossaryContextKey,
      title: 'Assistant Glossaire IA',
      systemInstruction: CompanyGlossaryAiAgent.systemInstruction,
      staticGuide: CompanyGlossaryAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet de la fiche d'un modèle/contrat de domaine.
  SpecAiContextInspection? inspectDomainModelAiContext(
    String domainId,
    String entryId,
  ) {
    final contracts = _domainContractsOf(domainId);
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return null;
    final domainName =
        _domainCatalog.domains
            .where((d) => d.id == domainId)
            .firstOrNull
            ?.name ??
        domainId;
    final prompt = DomainModelAiAgent.buildTurnPrompt(
      domainName: domainName,
      domainId: domainId,
      contracts: contracts,
      entry: entry,
      history: contracts.chats[entryId] ?? const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
      valueObjects: _domainCatalog.resolvedValueObjectsForDomain(domainId),
      focusedAttributePath: domainModelAttributePath(domainId, entryId),
      filter: domainModelFilter(domainId, entryId),
    );
    final tools = _previewToolDeclarations(
      toolNames: DomainModelAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: _domainModelContextKey(domainId, entryId),
      title: 'Assistant IA · ${entry.name}',
      systemInstruction: DomainModelAiAgent.systemInstruction,
      staticGuide: DomainModelAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Couche Domain » d'un modèle.
  SpecAiContextInspection? inspectDomainLayerAiContext(
    String domainId,
    String entryId,
  ) {
    final contracts = _domainContractsOf(domainId);
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return null;
    final domainName =
        _domainCatalog.domains
            .where((d) => d.id == domainId)
            .firstOrNull
            ?.name ??
        domainId;
    final prompt = DomainLayerAiAgent.buildTurnPrompt(
      domainName: domainName,
      contracts: contracts,
      entry: entry,
      activeTab: domainLayerActiveTab(domainId, entryId),
      history: contracts.domainLayerChats[entryId] ?? const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      domainId: domainId,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
    );
    final tools = _previewToolDeclarations(
      toolNames: DomainLayerAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: _domainLayerContextKey(domainId, entryId),
      title: 'Architecte Domain · ${entry.name}',
      systemInstruction: DomainLayerAiAgent.systemInstruction,
      staticGuide: DomainLayerAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Cas d’usage & orchestration » d'un domaine.
  SpecAiContextInspection? inspectUseCaseOrchestrationAiContext(
    String domainId,
  ) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = UseCaseOrchestrationAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      activeTab: useCaseOrchestrationActiveTab(domainId),
      history:
          domain.useCaseOrchestration?.chatMessages ??
          const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? UseCaseOrchestrationAiAgent.toolNames
        : UseCaseOrchestrationAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _useCaseContextKey(domainId),
      title: 'Architecte Use Cases · ${domain.name}',
      systemInstruction: UseCaseOrchestrationAiAgent.systemInstruction,
      staticGuide: UseCaseOrchestrationAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Points d’entrée entrants » d'un domaine.
  SpecAiContextInspection? inspectInboundEndpointsAiContext(
    String domainId, {
    String? focusedEndpointId,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = InboundEndpointsAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      history:
          domain.inboundEndpoints?.chatMessages ?? const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedEndpointId: focusedEndpointId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? InboundEndpointsAiAgent.toolNames
        : InboundEndpointsAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _inboundContextKey(domainId),
      title: 'Architecte API · ${domain.name}',
      systemInstruction: InboundEndpointsAiAgent.systemInstruction,
      staticGuide: InboundEndpointsAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Mapping sortant » d'un domaine.
  SpecAiContextInspection? inspectOutboundMappingsAiContext(
    String domainId, {
    String? focusedCallId,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = OutboundMappingsAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      history:
          domain.outboundMappings?.chatMessages ?? const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedCallId: focusedCallId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? OutboundMappingsAiAgent.toolNames
        : OutboundMappingsAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _outboundContextKey(domainId),
      title: 'Architecte Outbound & ACL · ${domain.name}',
      systemInstruction: OutboundMappingsAiAgent.systemInstruction,
      staticGuide: OutboundMappingsAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Systèmes & Services » d'un domaine.
  SpecAiContextInspection? inspectSystemsServicesAiContext(String domainId) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = SystemsServicesAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      activeFilterKind: systemsServicesActiveFilter(domainId),
      history: domain.systemsServicesChat,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final tools = _previewToolDeclarations(
      toolNames: _project != null
          ? SystemsServicesAiAgent.toolNames
          : SystemsServicesAiAgent.workspaceToolNames,
      allowedToolNames: _project != null
          ? SystemsServicesAiAgent.toolNames
          : SystemsServicesAiAgent.workspaceToolNames,
    );
    return _buildInspection(
      scopeKey: _systemsServicesContextKey(domainId),
      title: 'Architecte Urbaniste · ${domain.name}',
      systemInstruction: SystemsServicesAiAgent.systemInstruction,
      staticGuide: SystemsServicesAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Capabilities » d'un système.
  SpecAiContextInspection? inspectSystemCapabilitiesAiContext(
    String domainId,
    String serviceId,
  ) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final service = _domainCatalog.microservices
        .where((s) => s.domainId == domainId && s.id == serviceId)
        .firstOrNull;
    if (domain == null || service == null) return null;
    final prompt = SystemCapabilitiesAiAgent.buildTurnPrompt(
      domain: domain,
      service: service,
      catalog: _domainCatalog,
      history: service.capabilitiesChat,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final tools = _previewToolDeclarations(
      toolNames: _project != null
          ? SystemCapabilitiesAiAgent.toolNames
          : SystemCapabilitiesAiAgent.workspaceToolNames,
      allowedToolNames: _project != null
          ? SystemCapabilitiesAiAgent.toolNames
          : SystemCapabilitiesAiAgent.workspaceToolNames,
    );
    return _buildInspection(
      scopeKey: _systemCapabilitiesContextKey(domainId, serviceId),
      title: 'Architecte Capacitaire · ${service.name}',
      systemInstruction: SystemCapabilitiesAiAgent.systemInstruction,
      staticGuide: SystemCapabilitiesAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Value Objects » (Shared Kernel ou Domaine).
  SpecAiContextInspection? inspectValueObjectsAiContext({
    required ValueObjectScope scope,
    String? domainId,
  }) {
    final domain = scope == ValueObjectScope.domain
        ? _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull
        : null;
    if (scope == ValueObjectScope.domain && domain == null) return null;
    final prompt = ValueObjectsAiAgent.buildTurnPrompt(
      catalog: _domainCatalog,
      scope: scope,
      domain: domain,
      history: valueObjectsChat(scope: scope, domainId: domainId),
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    final activeTools = _project != null
        ? ValueObjectsAiAgent.toolNames
        : ValueObjectsAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _valueObjectsContextKey(scope: scope, domainId: domainId),
      title: scope == ValueObjectScope.shared
          ? 'Architecte Value Objects · Shared Kernel'
          : 'Architecte Value Objects · ${domain!.name}',
      systemInstruction: ValueObjectsAiAgent.systemInstruction,
      staticGuide: ValueObjectsAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Conception Frontend » d'un domaine.
  SpecAiContextInspection? inspectFrontendDesignAiContext({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = FrontendDesignAiAgent.buildTurnPrompt(
      catalog: _domainCatalog,
      domain: domain,
      mode: mode,
      targetApplicationId: targetApplicationId,
      history: frontendDesignChat(domainId: domainId, mode: mode),
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? FrontendDesignAiAgent.toolNames
        : FrontendDesignAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _frontendDesignContextKey(domainId, mode),
      title: 'Architecte Frontend (${mode.label}) · ${domain.name}',
      systemInstruction: FrontendDesignAiAgent.systemInstructionFor(mode),
      staticGuide: FrontendDesignAiAgent.staticGuideFor(mode),
      prompt: prompt,
      tools: tools,
    );
  }

  // ---------------------------------------------------------------------------
  // Gouvernance des Architecture Decision Records (ADR)
  // ---------------------------------------------------------------------------

  /// Valide, persiste et publie le catalogue ADR [updated].
  Future<void> updateAdrCatalog(AdrCatalog updated) async {
    updated.validate();
    if (_adrCatalog == updated) return;
    await _adrStore.saveCatalog(updated);
    _adrCatalog = updated;
    notifyListeners();
  }

  /// Crée ou met à jour [record] dans le catalogue ADR (en gérant le remplacement
  /// éventuel d'ADR antérieurs via `supersedesIds`).
  Future<ArchitectureDecisionRecord> upsertAdr(
    ArchitectureDecisionRecord record,
  ) async {
    final now = DateTime.now().toUtc();
    final existingIdx = _adrCatalog.records.indexWhere(
      (r) => r.id == record.id,
    );
    final effectiveNumber = existingIdx >= 0
        ? _adrCatalog.records[existingIdx].number
        : (record.number >= 1 &&
                  !_adrCatalog.records.any((r) => r.number == record.number)
              ? record.number
              : _adrCatalog.nextNumber);
    final normalized = record.copyWith(
      number: effectiveNumber,
      decidedAt: record.status == AdrStatus.accepted
          ? (record.decidedAt ?? now)
          : record.decidedAt,
      createdAt: existingIdx >= 0
          ? (_adrCatalog.records[existingIdx].createdAt ??
                record.createdAt ??
                now)
          : (record.createdAt ?? now),
      updatedAt: now,
    );
    normalized.validate();

    final working = List<ArchitectureDecisionRecord>.from(_adrCatalog.records);
    if (existingIdx >= 0) {
      working[existingIdx] = normalized;
    } else {
      working.add(normalized);
    }

    for (final targetId in normalized.supersedesIds) {
      if (targetId == normalized.id) continue;
      final idx = working.indexWhere((r) => r.id == targetId);
      if (idx >= 0 &&
          (working[idx].status != AdrStatus.superseded ||
              working[idx].supersededById != normalized.id)) {
        working[idx] = working[idx].copyWith(
          status: AdrStatus.superseded,
          supersededById: normalized.id,
          updatedAt: now,
        );
      }
    }

    await updateAdrCatalog(AdrCatalog(records: working, updatedAt: now));
    return normalized;
  }

  /// Supprime l'ADR [adrId] et nettoie les liens `supersededById`/`supersedesIds` orphelins.
  Future<void> deleteAdr(String adrId) async {
    final now = DateTime.now().toUtc();
    if (_focusedAdrId == adrId) {
      _focusedAdrId = null;
    }
    final nextRecords = <ArchitectureDecisionRecord>[
      for (final r in _adrCatalog.records)
        if (r.id != adrId)
          r.copyWith(
            clearSupersededById: r.supersededById == adrId,
            supersedesIds: [
              for (final s in r.supersedesIds)
                if (s != adrId) s,
            ],
          ),
    ];
    await updateAdrCatalog(AdrCatalog(records: nextRecords, updatedAt: now));
  }

  /// Marque [oldAdrId] comme remplacé par un nouvel ADR créé à partir de [replacement].
  Future<ArchitectureDecisionRecord> supersedeAdr(
    String oldAdrId,
    ArchitectureDecisionRecord replacement,
  ) async {
    final nextSupersedes = <String>{
      ...replacement.supersedesIds,
      oldAdrId,
    }.toList();
    return upsertAdr(replacement.copyWith(supersedesIds: nextSupersedes));
  }

  /// Exporte le registre ADR en Markdown MADR dans `<workspace>/docs/adr` (ou [outputDirectory]).
  Future<AdrMarkdownExportResult> exportAdrsMarkdown({
    Directory? outputDirectory,
  }) {
    final sep = Platform.pathSeparator;
    final targetDir =
        outputDirectory ??
        Directory('${workspaceDirectory.path}${sep}docs${sep}adr');
    return AdrMarkdownExporter.exportToDirectory(
      targetDir,
      _adrCatalog,
      domainCatalog: _domainCatalog,
    );
  }

  Future<void> _setAdrChatMessages(List<SpecChatMessage> next) async {
    _adrChatMessages = List<SpecChatMessage>.unmodifiable(next);
    await _adrStore.saveChatMessages(_adrChatMessages);
    notifyListeners();
  }

  /// Envoie un message à l'Architecte IA ADR.
  Future<void> sendAdrMessage(
    String text, {
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions d’arbitrage architectural complémentaires.'
              : 'Analyse les pièces jointes et propose ou mets à jour les ADR pertinents.');
    await _runAdrTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      focusedDomainId: focusedDomainId,
      focusedAdrId: focusedAdrId,
      activeScopeFilter: activeScopeFilter,
      hasExplicitScopeFilter: hasExplicitScopeFilter,
      activeKindFilter: activeKindFilter,
      hasExplicitKindFilter: hasExplicitKindFilter,
      activeStatusFilter: activeStatusFilter,
      hasExplicitStatusFilter: hasExplicitStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      hasExplicitCategoryFilter: hasExplicitCategoryFilter,
      activeSearchQuery: activeSearchQuery,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat ADR.
  Future<void> submitAdrAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = _adrChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runAdrTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      focusedDomainId: focusedDomainId,
      focusedAdrId: focusedAdrId,
      activeScopeFilter: activeScopeFilter,
      hasExplicitScopeFilter: hasExplicitScopeFilter,
      activeKindFilter: activeKindFilter,
      hasExplicitKindFilter: hasExplicitKindFilter,
      activeStatusFilter: activeStatusFilter,
      hasExplicitStatusFilter: hasExplicitStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      hasExplicitCategoryFilter: hasExplicitCategoryFilter,
      activeSearchQuery: activeSearchQuery,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat ADR avec les valeurs par défaut.
  Future<void> skipAdrAskUser(
    String messageId, {
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
  }) async {
    if (_isSending) return;
    final target = _adrChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runAdrTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      focusedDomainId: focusedDomainId,
      focusedAdrId: focusedAdrId,
      activeScopeFilter: activeScopeFilter,
      hasExplicitScopeFilter: hasExplicitScopeFilter,
      activeKindFilter: activeKindFilter,
      hasExplicitKindFilter: hasExplicitKindFilter,
      activeStatusFilter: activeStatusFilter,
      hasExplicitStatusFilter: hasExplicitStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      hasExplicitCategoryFilter: hasExplicitCategoryFilter,
      activeSearchQuery: activeSearchQuery,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat ADR.
  Future<void> retryLastAdrTurn({
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
  }) async {
    if (_isSending) return;
    final lastUser = _adrChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour les ADR.',
      ),
    );
    await _runAdrTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      focusedDomainId: focusedDomainId,
      focusedAdrId: focusedAdrId,
      activeScopeFilter: activeScopeFilter,
      hasExplicitScopeFilter: hasExplicitScopeFilter,
      activeKindFilter: activeKindFilter,
      hasExplicitKindFilter: hasExplicitKindFilter,
      activeStatusFilter: activeStatusFilter,
      hasExplicitStatusFilter: hasExplicitStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      hasExplicitCategoryFilter: hasExplicitCategoryFilter,
      activeSearchQuery: activeSearchQuery,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Architecte ADR.
  Future<void> clearAdrChat() async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_adrContextKey);
    await _setAdrChatMessages(const <SpecChatMessage>[]);
  }

  Future<void> _runAdrTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (focusedAdrId != null ||
        focusedDomainId != null ||
        hasExplicitScopeFilter ||
        hasExplicitKindFilter ||
        hasExplicitStatusFilter ||
        hasExplicitCategoryFilter ||
        activeSearchQuery != null) {
      focusAdr(
        adrId: focusedAdrId,
        updateAdrId: focusedAdrId != null,
        scope: activeScopeFilter,
        updateScope: hasExplicitScopeFilter,
        domainId: focusedDomainId,
        updateDomainId: focusedDomainId != null || hasExplicitScopeFilter,
        kind: activeKindFilter,
        updateKind: hasExplicitKindFilter,
        status: activeStatusFilter,
        updateStatus: hasExplicitStatusFilter,
        category: activeCategoryFilter,
        updateCategory: hasExplicitCategoryFilter,
        searchQuery: activeSearchQuery,
        updateSearchQuery: activeSearchQuery != null,
        notify: false,
      );
    }

    String buildPrompt({required bool afterReply}) =>
        AdrArchitectAiAgent.buildTurnPrompt(
          adrCatalog: _adrCatalog,
          domainCatalog: _domainCatalog,
          history: _adrChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedDomainId: _focusedAdrDomainId ?? focusedDomainId,
          focusedAdrId: _focusedAdrId ?? focusedAdrId,
          activeScopeFilter: hasExplicitScopeFilter
              ? _focusedAdrScope
              : (activeScopeFilter ?? _focusedAdrScope),
          activeKindFilter: hasExplicitKindFilter
              ? _focusedAdrKind
              : (activeKindFilter ?? _focusedAdrKind),
          activeStatusFilter: hasExplicitStatusFilter
              ? _focusedAdrStatus
              : (activeStatusFilter ?? _focusedAdrStatus),
          activeCategoryFilter: hasExplicitCategoryFilter
              ? _focusedAdrCategory
              : (activeCategoryFilter ?? _focusedAdrCategory),
          activeSearchQuery: activeSearchQuery ?? _focusedAdrSearchQuery,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'adrmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) =>
        _setAdrChatMessages([..._adrChatMessages, message]);

    final activeProject = _project;
    final effectiveAdrTools = activeProject != null
        ? AdrArchitectAiAgent.toolNames
        : AdrArchitectAiAgent.adrWorkspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readAdrFocus: () => adrFocusSnapshot,
          onFocusAdr:
              ({
                adrId,
                scope,
                updateScope = false,
                domainId,
                updateDomainId = false,
                kind,
                updateKind = false,
                status,
                updateStatus = false,
                category,
                updateCategory = false,
              }) {
                focusAdr(
                  adrId: adrId,
                  scope: scope,
                  updateScope: updateScope,
                  domainId: domainId,
                  updateDomainId: updateDomainId,
                  kind: kind,
                  updateKind: updateKind,
                  status: status,
                  updateStatus: updateStatus,
                  category: category,
                  updateCategory: updateCategory,
                  fromAiTool: true,
                );
              },
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveAdrTools,
        );

    _isSending = true;
    _sendingAdr = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Arbitrage & rédaction ADR…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _setAdrChatMessages([
        for (final message in _adrChatMessages)
          if (message.id == answered?.id) answered! else message,
        userMessage,
      ]);

      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour du registre ADR…',
            systemInstructionOverride: AdrArchitectAiAgent.systemInstruction,
            staticGuideOverride: AdrArchitectAiAgent.staticGuide,
            allowedToolNames: effectiveAdrTools,
            contextScopeKey: _adrContextKey,
            contextTitle: 'Architecte ADR',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'adrmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = AdrArchitectAiAgent.applyPatch(
              _adrCatalog,
              domainCatalog: _domainCatalog,
              patch: patch,
            );
            await updateAdrCatalog(applied.catalog);
            patchSummary = applied.summary;
          }
          await append(
            SpecChatMessage(
              id: 'adrmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: traces,
              askUser: response.askUser,
              appliedPatchSummary: patchSummary,
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge ADR IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: 'ADR Architecture',
                  name: 'ADR',
                  id: 'adr_retry',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'adrmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Architecte ADR '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingAdr = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Architecte ADR ».
  SpecAiContextInspection inspectAdrAiContext({
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
  }) {
    final effectiveAdrTools = _project != null
        ? AdrArchitectAiAgent.toolNames
        : AdrArchitectAiAgent.adrWorkspaceToolNames;
    final prompt = AdrArchitectAiAgent.buildTurnPrompt(
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
      history: _adrChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedDomainId: focusedDomainId ?? _focusedAdrDomainId,
      focusedAdrId: focusedAdrId ?? _focusedAdrId,
      activeScopeFilter: hasExplicitScopeFilter
          ? activeScopeFilter
          : (activeScopeFilter ?? _focusedAdrScope),
      activeKindFilter: hasExplicitKindFilter
          ? activeKindFilter
          : (activeKindFilter ?? _focusedAdrKind),
      activeStatusFilter: hasExplicitStatusFilter
          ? activeStatusFilter
          : (activeStatusFilter ?? _focusedAdrStatus),
      activeCategoryFilter: hasExplicitCategoryFilter
          ? activeCategoryFilter
          : (activeCategoryFilter ?? _focusedAdrCategory),
      activeSearchQuery: activeSearchQuery ?? _focusedAdrSearchQuery,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations(
      toolNames: effectiveAdrTools,
      allowedToolNames: effectiveAdrTools,
    );
    return _buildInspection(
      scopeKey: _adrContextKey,
      title: 'Architecte ADR',
      systemInstruction: AdrArchitectAiAgent.systemInstruction,
      staticGuide: AdrArchitectAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  // ---------------------------------------------------------------------------
  // Chat IA de l'atelier Cartographie · Capability Map, Context Map & Modèle C4
  // ---------------------------------------------------------------------------

  static const String _architectureContextKey = 'architecture_context_map';

  Future<void> _setArchitectureChatMessages(List<SpecChatMessage> next) async {
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        architectureChat: List<SpecChatMessage>.unmodifiable(next),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Envoie un message à l'Architecte IA Cartographie (Capability Map, Context Map & C4).
  Future<void> sendArchitectureChatMessage(
    String text, {
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions d’urbanisme et de découpage DDD complémentaires.'
              : 'Analyse les pièces jointes et enrichis la Capability Map, le Context Map et le Modèle C4.');
    await _runArchitectureTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Cartographie / Context Map.
  Future<void> submitArchitectureAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = architectureChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runArchitectureTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Cartographie avec les valeurs par défaut.
  Future<void> skipArchitectureAskUser(
    String messageId, {
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
  }) async {
    if (_isSending) return;
    final target = architectureChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runArchitectureTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Cartographie.
  Future<void> retryLastArchitectureTurn({
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
  }) async {
    if (_isSending) return;
    final lastUser = architectureChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text:
            'La tentative précédente a échoué. Corrige le format JSON et mets à jour la cartographie.',
      ),
    );
    await _runArchitectureTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Cartographie.
  Future<void> clearArchitectureChat() async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_architectureContextKey);
    await _setArchitectureChatMessages(const <SpecChatMessage>[]);
  }

  Future<void> _runArchitectureTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required String activeTabLabel,
    String? focusedDomainId,
    String? focusedBoundedContextId,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    String buildPrompt({required bool afterReply}) =>
        ContextMapAiAgent.buildTurnPrompt(
          domainCatalog: _domainCatalog,
          history: architectureChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          activeTabLabel: activeTabLabel,
          focusedDomainId: focusedDomainId,
          focusedBoundedContextId: focusedBoundedContextId,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'archmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) =>
        _setArchitectureChatMessages([...architectureChatMessages, message]);

    final effectiveTools = _project != null
        ? ContextMapAiAgent.toolNames
        : ContextMapAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateDomainCatalog: updateDomainCatalog,
          readContextMapFocus: () => contextMapFocusSnapshot,
          onFocusContextMap:
              ({
                stageName,
                domainId,
                updateDomainId = false,
                boundedContextId,
                updateBoundedContextId = false,
                strategicType,
                updateStrategicType = false,
                searchQuery,
                updateSearchQuery = false,
              }) {
                focusContextMap(
                  stageName: stageName,
                  domainId: domainId,
                  updateDomainId: updateDomainId,
                  boundedContextId: boundedContextId,
                  updateBoundedContextId: updateBoundedContextId,
                  strategicType: strategicType,
                  updateStrategicType: updateStrategicType,
                  searchQuery: searchQuery,
                  updateSearchQuery: updateSearchQuery,
                  fromAiTool: true,
                );
              },
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveTools,
        );

    _isSending = true;
    _sendingArchitectureChat = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Cartographie SI & Context Map…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _setArchitectureChatMessages([
        for (final message in architectureChatMessages)
          if (message.id == answered?.id) answered! else message,
        userMessage,
      ]);

      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour Context Map & C4…',
            systemInstructionOverride: ContextMapAiAgent.systemInstruction,
            staticGuideOverride: ContextMapAiAgent.staticGuide,
            allowedToolNames: effectiveTools,
            contextScopeKey: _architectureContextKey,
            contextTitle: 'Architecte Context Map & C4',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'archmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = ContextMapAiAgent.applyPatch(
              _domainCatalog,
              patch: patch,
            );
            await updateDomainCatalog(applied.catalog);
            patchSummary = applied.summary;
          }
          await append(
            SpecChatMessage(
              id: 'archmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: traces,
              askUser: response.askUser,
              appliedPatchSummary: patchSummary,
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Context Map IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: 'Cartographie Context Map',
                  name: 'Context Map',
                  id: 'context_map_retry',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'archmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Architecte Context Map '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingArchitectureChat = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Architecte Context Map & C4 ».
  SpecAiContextInspection inspectArchitectureAiContext({
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
  }) {
    final effectiveTools = _project != null
        ? ContextMapAiAgent.toolNames
        : ContextMapAiAgent.workspaceToolNames;
    final prompt = ContextMapAiAgent.buildTurnPrompt(
      domainCatalog: _domainCatalog,
      history: architectureChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations(
      toolNames: effectiveTools,
      allowedToolNames: effectiveTools,
    );
    return _buildInspection(
      scopeKey: _architectureContextKey,
      title: 'Architecte Context Map & C4',
      systemInstruction: ContextMapAiAgent.systemInstruction,
      staticGuide: ContextMapAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  // ---------------------------------------------------------------------------
  // Gestion des tâches récurrentes Run & diagrammes d'Ishikawa IT
  // ---------------------------------------------------------------------------

  /// Valide, persiste et publie le catalogue Run [updated].
  Future<void> updateRunCatalog(RunCatalog updated) async {
    updated.validate();
    if (_runCatalog == updated) return;
    await _runCatalogStore.saveCatalog(updated);
    _runCatalog = updated;
    notifyListeners();
  }

  /// Crée ou met à jour une tâche récurrente Run [task] et la persiste.
  Future<RunRecurringTask> upsertRunTask(RunRecurringTask task) async {
    final now = DateTime.now().toUtc();
    final existing = _runCatalog.taskById(task.id);
    final effectiveCode = task.code.trim().isNotEmpty
        ? task.code.trim()
        : (existing?.code.trim().isNotEmpty == true
              ? existing!.code
              : _runCatalog.nextCode());
    final normalized = task.copyWith(
      code: effectiveCode,
      createdAt: existing?.createdAt ?? task.createdAt,
      updatedAt: now,
    );
    normalized.validate();
    await updateRunCatalog(_runCatalog.upsertTask(normalized));
    return normalized;
  }

  /// Supprime la tâche récurrente identifiée par [taskId].
  Future<void> deleteRunTask(String taskId) async {
    if (_runCatalog.taskById(taskId) == null) return;
    await updateRunCatalog(_runCatalog.deleteTask(taskId));
  }

  /// Active ou met en pause la tâche récurrente [taskId].
  Future<RunRecurringTask?> toggleRunTaskEnabled(String taskId) async {
    final existing = _runCatalog.taskById(taskId);
    if (existing == null) return null;
    final updated = existing.copyWith(
      enabled: !existing.enabled,
      updatedAt: DateTime.now().toUtc(),
    );
    await updateRunCatalog(_runCatalog.upsertTask(updated));
    return updated;
  }

  /// Enregistre une exécution de la tâche [taskId] dans son suivi d'usage.
  Future<RunRecurringTask?> recordRunTaskExecution(
    String taskId, {
    String? notes,
  }) async {
    final existing = _runCatalog.taskById(taskId);
    if (existing == null) return null;
    final now = DateTime.now().toUtc();
    final nextUsage = existing.usage.copyWith(
      executionCount: existing.usage.executionCount + 1,
      lastExecutedAt: now,
      lastExecutionNotes: notes?.trim() ?? existing.usage.lastExecutionNotes,
    );
    final updated = existing.copyWith(usage: nextUsage, updatedAt: now);
    await updateRunCatalog(_runCatalog.upsertTask(updated));
    return updated;
  }

  /// Amorçage de 3 tâches récurrentes SRE/IT de référence si elles sont absentes.
  Future<int> seedDefaultRunTasks() async {
    final existingCodes = {
      for (final task in _runCatalog.tasks) task.code.trim().toUpperCase(),
    };
    final now = DateTime.now().toUtc();
    final templates = <RunRecurringTask>[
      RunRecurringTask(
        id: 'run_task_tls_secrets',
        code: 'RUN-001',
        title: 'Contrôle des certificats TLS & expiration des secrets',
        description:
            'Vérifier la validité des certificats TLS Ingress/API, la rotation des clés JWT/API et l’état des renouvellements cert-manager.',
        cadence: RunTaskCadence.weekly,
        scheduleExpression: 'Tous les lundis 08:00 UTC',
        priority: RunTaskPriority.critical,
        usage: const RunTaskUsage(
          kind: RunTaskUsageKind.securityCompliance,
          purposeSummary:
              'Éviter les coupures brutales HTTPS/API et l’expiration silencieuse des secrets inter-services.',
          expectedOutcome:
              'Aucun certificat à moins de 21 jours d’expiration et 100 % des secrets synchronisés.',
          executionMode: RunTaskExecutionMode.semiAutomated,
          estimatedDurationMinutes: 15,
          ownerRole: 'SRE / Sécurité',
        ),
        scope: RunTaskScope(
          level: RunTaskScopeLevel.environment,
          environmentIds: [
            for (final env in _domainCatalog.environments) env.id,
          ],
          itLayers: const [
            ItScopeLayer.network,
            ItScopeLayer.security,
            ItScopeLayer.infrastructure,
          ],
          scopeNotes: 'Ingress TLS, passerelles API et coffres de secrets.',
        ),
        ishikawa: ItIshikawaDiagram(
          problemEffect: 'Panne TLS / Erreurs 503 & rejet d’authentification',
          nodes: const [
            ItIshikawaActionNode(
              id: 'ish_tls_1',
              category: ItIshikawaCategory.infrastructure,
              cause: 'Challenge ACME bloqué par pare-feu ou DNS',
              actionTitle: 'Vérifier la résolution DNS & les ports 80/443',
              actionKind: ItIshikawaActionKind.diagnostic,
              risk: ItIshikawaActionRisk.safe,
              commandOrProcedure:
                  'kubectl describe certificate -A ; openssl s_client -connect api:443',
            ),
            ItIshikawaActionNode(
              id: 'ish_tls_2',
              category: ItIshikawaCategory.configuration,
              cause: 'Secret TLS monté non rechargé par le proxy',
              actionTitle: 'Forcer le rechargement du contrôleur Ingress',
              actionKind: ItIshikawaActionKind.remediation,
              risk: ItIshikawaActionRisk.moderate,
              commandOrProcedure:
                  'kubectl rollout restart deployment/ingress-nginx-controller',
            ),
            ItIshikawaActionNode(
              id: 'ish_tls_3',
              category: ItIshikawaCategory.dependenciesSecurity,
              cause: 'Token API externe ou clé OAuth proche d’expiration',
              actionTitle: 'Effectuer la rotation double-clé sans coupure',
              actionKind: ItIshikawaActionKind.remediation,
              risk: ItIshikawaActionRisk.high,
              commandOrProcedure:
                  'Générer clé secondaire -> déployer env -> révoquer ancienne clé',
            ),
            ItIshikawaActionNode(
              id: 'ish_tls_4',
              category: ItIshikawaCategory.operationsHuman,
              cause: 'Alerte d’expiration absente ou routée vers un canal mort',
              actionTitle: 'Configurer l’alerte Prometheus J-30 / J-14 / J-7',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.safe,
              automated: true,
              commandOrProcedure:
                  'probe_ssl_earliest_cert_expiry - time() < 86400 * 21',
            ),
          ],
        ),
        createdAt: now,
        updatedAt: now,
      ),
      RunRecurringTask(
        id: 'run_task_db_pool_health',
        code: 'RUN-002',
        title: 'Santé Base de données, requêtes lentes & pool de connexions',
        description:
            'Analyser les requêtes lentes, la fragmentation d’index, les verrous longs et la saturation du pool de connexions.',
        cadence: RunTaskCadence.daily,
        scheduleExpression: 'Tous les jours 07:30 UTC',
        priority: RunTaskPriority.high,
        usage: const RunTaskUsage(
          kind: RunTaskUsageKind.incidentPrevention,
          purposeSummary:
              'Prévenir les timeouts API en cascade causés par l’épuisement des connexions SQL ou des verrous.',
          expectedOutcome:
              'Utilisation du pool < 75 %, 0 requête bloquante > 30s, latence p95 nominale.',
          executionMode: RunTaskExecutionMode.semiAutomated,
          estimatedDurationMinutes: 20,
          ownerRole: 'DBA / Backend SRE',
        ),
        scope: RunTaskScope(
          level: RunTaskScopeLevel.domain,
          domainIds: [for (final d in _domainCatalog.domains) d.id],
          itLayers: const [
            ItScopeLayer.database,
            ItScopeLayer.backend,
            ItScopeLayer.observability,
          ],
          scopeNotes: 'Bases PostgreSQL principales et pools PgBouncer.',
        ),
        ishikawa: ItIshikawaDiagram(
          problemEffect: 'Saturation pool SQL & timeouts HTTP 504',
          nodes: const [
            ItIshikawaActionNode(
              id: 'ish_db_1',
              category: ItIshikawaCategory.data,
              cause: 'Verrous longs ou transactions idle in transaction',
              actionTitle: 'Lister les sessions bloquantes (pg_stat_activity)',
              actionKind: ItIshikawaActionKind.diagnostic,
              risk: ItIshikawaActionRisk.safe,
              commandOrProcedure:
                  "SELECT pid, state, wait_event, query FROM pg_stat_activity WHERE state <> 'idle';",
            ),
            ItIshikawaActionNode(
              id: 'ish_db_2',
              category: ItIshikawaCategory.software,
              cause: 'Requête N+1 ou connexion non fermée après exception',
              actionTitle: 'Activer le timeout de requête & inspecter les traces APM',
              actionKind: ItIshikawaActionKind.remediation,
              risk: ItIshikawaActionRisk.moderate,
              commandOrProcedure: 'SET statement_timeout = \'15s\';',
            ),
            ItIshikawaActionNode(
              id: 'ish_db_3',
              category: ItIshikawaCategory.data,
              cause: 'Index manquant ou statistiques périmées',
              actionTitle: 'Lancer ANALYZE et créer l’index CONCURRENTLY',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.moderate,
              commandOrProcedure: 'VACUUM ANALYZE;',
            ),
            ItIshikawaActionNode(
              id: 'ish_db_4',
              category: ItIshikawaCategory.configuration,
              cause: 'Taille max_connections sous-dimensionnée par pod',
              actionTitle: 'Ajuster le ratio pool applicatif / replicas',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.safe,
            ),
          ],
        ),
        createdAt: now,
        updatedAt: now,
      ),
      RunRecurringTask(
        id: 'run_task_disk_dlq_hygiene',
        code: 'RUN-003',
        title: 'Hygiène stockage, rétention logs & files Dead-Letter (DLQ)',
        description:
            'Surveiller la croissance des volumes persistants, purger les artefacts expirés et rejouer ou analyser les messages en DLQ.',
        cadence: RunTaskCadence.weekly,
        scheduleExpression: 'Vendredi 14:00 UTC',
        priority: RunTaskPriority.medium,
        usage: const RunTaskUsage(
          kind: RunTaskUsageKind.maintenance,
          purposeSummary:
              'Empêcher la saturation disque des nœuds/brokers et éviter la perte silencieuse d’événements métier en DLQ.',
          expectedOutcome:
              'Disques < 70 % d’occupation et 0 message non traité en DLQ > 24h.',
          executionMode: RunTaskExecutionMode.automated,
          estimatedDurationMinutes: 25,
          ownerRole: 'Plateforme / Ops',
        ),
        scope: RunTaskScope(
          level: RunTaskScopeLevel.global,
          itLayers: const [
            ItScopeLayer.infrastructure,
            ItScopeLayer.messaging,
            ItScopeLayer.observability,
          ],
          scopeNotes: 'Clusters Kubernetes, brokers Kafka/RabbitMQ et stockage objet.',
        ),
        ishikawa: ItIshikawaDiagram(
          problemEffect: 'Disque plein (DiskPressure) & backlog messages bloqués',
          nodes: const [
            ItIshikawaActionNode(
              id: 'ish_dlq_1',
              category: ItIshikawaCategory.infrastructure,
              cause: 'Logs verbeux DEBUG oubliés en production',
              actionTitle: 'Vérifier l’occupation des PVC et top répertoires',
              actionKind: ItIshikawaActionKind.diagnostic,
              risk: ItIshikawaActionRisk.safe,
              commandOrProcedure: 'df -h ; du -sh /var/log/* | sort -h',
            ),
            ItIshikawaActionNode(
              id: 'ish_dlq_2',
              category: ItIshikawaCategory.data,
              cause: 'Messages empoisonnés (poison pill) en boucle',
              actionTitle: 'Isoler les payloads en DLQ et corriger le schéma',
              actionKind: ItIshikawaActionKind.remediation,
              risk: ItIshikawaActionRisk.moderate,
            ),
            ItIshikawaActionNode(
              id: 'ish_dlq_3',
              category: ItIshikawaCategory.dependenciesSecurity,
              cause: 'Service consommateur rejetant les appels (429 / 503)',
              actionTitle: 'Activer backoff exponentiel & circuit-breaker',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.safe,
            ),
            ItIshikawaActionNode(
              id: 'ish_dlq_4',
              category: ItIshikawaCategory.operationsHuman,
              cause: 'Absence de politique de rétention automatique (ILM/TTL)',
              actionTitle: 'Appliquer la politique de rétention 30j sur les index',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.safe,
              automated: true,
            ),
          ],
        ),
        createdAt: now,
        updatedAt: now,
      ),
    ];

    var nextCatalog = _runCatalog;
    var added = 0;
    for (final template in templates) {
      if (nextCatalog.taskById(template.id) != null) {
        continue;
      }
      final codeConflict = existingCodes.contains(template.code.toUpperCase());
      final effective = codeConflict
          ? template.copyWith(code: nextCatalog.nextCode())
          : template;
      existingCodes.add(effective.code.toUpperCase());
      nextCatalog = nextCatalog.upsertTask(effective);
      added++;
    }
    if (added > 0) {
      await updateRunCatalog(nextCatalog);
    }
    return added;
  }

  Future<void> _setRunChatMessages(List<SpecChatMessage> next) async {
    _runChatMessages = List<SpecChatMessage>.unmodifiable(next);
    await _runCatalogStore.saveChatMessages(_runChatMessages);
    notifyListeners();
  }

  /// Envoie un message à l'Assistant SRE & Run pour créer ou modifier des tâches récurrentes.
  Future<void> sendRunMessage(
    String text, {
    String? focusedTaskId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour cadrer la tâche récurrente Run et son diagramme d’Ishikawa IT.'
              : 'Analyse les pièces jointes et propose ou mets à jour les tâches récurrentes Run correspondantes.');
    await _runRunTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      focusedTaskId: focusedTaskId,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Run.
  Future<void> submitRunAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String? focusedTaskId,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = _runChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runRunTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      focusedTaskId: focusedTaskId,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Run avec les valeurs par défaut.
  Future<void> skipRunAskUser(
    String messageId, {
    String? focusedTaskId,
  }) async {
    if (_isSending) return;
    final target = _runChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runRunTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      focusedTaskId: focusedTaskId,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Run.
  Future<void> retryLastRunTurn({String? focusedTaskId}) async {
    if (_isSending) return;
    final lastUser = _runChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text:
            'La tentative précédente a échoué. Corrige le format JSON et mets à jour les tâches récurrentes Run.',
      ),
    );
    await _runRunTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      focusedTaskId: focusedTaskId,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Run.
  Future<void> clearRunChat() async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_runContextKey);
    await _setRunChatMessages(const <SpecChatMessage>[]);
  }

  Future<void> _runRunTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    String? focusedTaskId,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    String buildPrompt({required bool afterReply}) =>
        RunRecurringTasksAiAgent.buildTurnPrompt(
          runCatalog: _runCatalog,
          domainCatalog: _domainCatalog,
          history: _runChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedTaskId: focusedTaskId,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'runmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) =>
        _setRunChatMessages([..._runChatMessages, message]);

    final activeProject = _project;
    final allowedTools = activeProject != null
        ? RunRecurringTasksAiAgent.toolNames
        : RunRecurringTasksAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readRunCatalog: () => _runCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: allowedTools,
        );

    _isSending = true;
    _sendingRun = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Conception tâche Run & Ishikawa IT…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _setRunChatMessages([
        for (final message in _runChatMessages)
          if (message.id == answered?.id) answered! else message,
        userMessage,
      ]);

      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des tâches récurrentes Run…',
            systemInstructionOverride:
                RunRecurringTasksAiAgent.systemInstruction,
            staticGuideOverride: RunRecurringTasksAiAgent.staticGuide,
            allowedToolNames: allowedTools,
            contextScopeKey: _runContextKey,
            contextTitle: 'Assistant SRE & Run',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'runmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = RunRecurringTasksAiAgent.applyPatch(
              _runCatalog,
              domainCatalog: _domainCatalog,
              patch: patch,
            );
            if (applied.lastAffectedTaskId != null) {
              _lastRunAiAffectedTaskId = applied.lastAffectedTaskId;
            }
            await updateRunCatalog(applied.catalog);
            patchSummary = applied.summary;
          }
          await append(
            SpecChatMessage(
              id: 'runmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: traces,
              askUser: response.askUser,
              appliedPatchSummary: patchSummary,
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Run IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: 'Run SRE',
                  name: 'Run',
                  id: 'run_retry',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'runmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Assistant Run '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingRun = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Assistant SRE & Run ».
  SpecAiContextInspection inspectRunAiContext({String? focusedTaskId}) {
    final allowedTools = _project != null
        ? RunRecurringTasksAiAgent.toolNames
        : RunRecurringTasksAiAgent.workspaceToolNames;
    final prompt = RunRecurringTasksAiAgent.buildTurnPrompt(
      runCatalog: _runCatalog,
      domainCatalog: _domainCatalog,
      history: _runChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedTaskId: focusedTaskId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations(
      toolNames: allowedTools,
      allowedToolNames: allowedTools,
    );
    return _buildInspection(
      scopeKey: _runContextKey,
      title: 'Assistant SRE & Run',
      systemInstruction: RunRecurringTasksAiAgent.systemInstruction,
      staticGuide: RunRecurringTasksAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  // ===========================================================================
  // Chat IA de la page « Recherche de projet / évolution »
  // ===========================================================================

  /// Met à jour les filtres actifs de la page « Recherche de projet ».
  ///
  /// Lorsque [fromAiTool] vaut `true`, incrémente [projectSearchFilterRevision]
  /// pour que `ProjectSearchView` synchronise immédiatement ses champs de saisie.
  void updateProjectSearchFilters(
    ProjectSearchFilterState filters, {
    bool fromAiTool = false,
    bool notify = true,
  }) {
    final changed = _projectSearchFilters != filters;
    _projectSearchFilters = filters;
    if (fromAiTool) {
      _projectSearchFilterRevision++;
    }
    if (notify && (changed || fromAiTool)) {
      notifyListeners();
    }
  }

  /// Envoie un message à l'Assistant IA de recherche de projets.
  Future<void> sendProjectSearchMessage(
    String text, {
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions courtes pour affiner ma recherche de projet.'
              : 'Analyse les pièces jointes et trouve les projets correspondants.');
    await _runProjectSearchTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      activeFilters: activeFilters,
      nowProvider: nowProvider,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `askUser` du chat de recherche de projets.
  Future<void> submitProjectSearchAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = _projectSearchChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runProjectSearchTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      activeFilters: activeFilters,
      nowProvider: nowProvider,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire `askUser` du chat de recherche de projets avec les valeurs par défaut.
  Future<void> skipProjectSearchAskUser(
    String messageId, {
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
  }) async {
    if (_isSending) return;
    final target = _projectSearchChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runProjectSearchTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      activeFilters: activeFilters,
      nowProvider: nowProvider,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat de recherche de projets.
  Future<void> retryLastProjectSearchTurn({
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
  }) async {
    if (_isSending) return;
    final lastUser = _projectSearchChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text:
            'La tentative précédente a échoué. Corrige le format JSON et réponds à ma recherche.',
      ),
    );
    await _runProjectSearchTurn(
      userDisplayText: 'Reprise de la recherche suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      activeFilters: activeFilters,
      nowProvider: nowProvider,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA de recherche de projets.
  void clearProjectSearchChat() {
    if (_isSending) return;
    _lastSentAiContexts.remove(_projectSearchContextKey);
    _projectSearchChatMessages = const <SpecChatMessage>[];
    notifyListeners();
  }

  void _setProjectSearchChatMessages(List<SpecChatMessage> next) {
    _projectSearchChatMessages = List<SpecChatMessage>.unmodifiable(next);
    notifyListeners();
  }

  Future<void> _runProjectSearchTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (activeFilters != null) {
      updateProjectSearchFilters(activeFilters, notify: false);
    }
    final clock = nowProvider ?? DateTime.now;
    String buildPrompt({required bool afterReply}) =>
        ProjectSearchAiAgent.buildTurnPrompt(
          projects: _recentProjects,
          domainCatalog: _domainCatalog,
          activeFilters: _projectSearchFilters,
          history: _projectSearchChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          now: clock(),
          activeProject: _project,
          companyGlossary: _companyGlossary,
          forceFollowUpQuestions: forceFollowUpQuestions,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'psmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    void append(SpecChatMessage message) =>
        _setProjectSearchChatMessages([..._projectSearchChatMessages, message]);

    const effectiveTools = ProjectSearchAiAgent.toolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readAdrFocus: () => adrFocusSnapshot,
          readWorkspaceProjects: () => _recentProjects,
          onLoadWorkspaceProject: (projectId) => _store.loadProject(projectId),
          readProjectSearchFilters: () => _projectSearchFilters,
          onApplyProjectSearchFilters: (next) =>
              updateProjectSearchFilters(next, fromAiTool: true),
          onOpenWorkspaceProject:
              (projectId, {destination = 'activate'}) async {
                await openProject(projectId);
                if (_project?.id != projectId) return false;
                _projectSearchOpenRequest = (
                  projectId: projectId,
                  destination: destination,
                  revision: ++_projectSearchOpenRevision,
                );
                notifyListeners();
                return true;
              },
          readNow: clock,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveTools,
        );

    _isSending = true;
    _sendingProjectSearch = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Recherche dans les projets du workspace…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    _setProjectSearchChatMessages([
      for (final message in _projectSearchChatMessages)
        if (message.id == answered?.id) answered! else message,
      userMessage,
    ]);

    try {
      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Application des filtres de recherche…',
            systemInstructionOverride: ProjectSearchAiAgent.systemInstruction,
            staticGuideOverride: ProjectSearchAiAgent.staticGuide,
            allowedToolNames: effectiveTools,
            contextScopeKey: _projectSearchContextKey,
            contextTitle: 'Assistant Recherche de Projets',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            append(
              SpecChatMessage(
                id: 'psmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Recherche IA interrompue par l’utilisateur.]'
                    : 'Recherche IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;
          append(
            SpecChatMessage(
              id: 'psmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: traces,
              askUser: response.askUser,
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge ProjectSearch IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: 'Recherche de projets',
                  name: 'Recherche',
                  id: 'project_search_retry',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          append(
            SpecChatMessage(
              id: 'psmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Assistant Recherche de Projets '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingProjectSearch = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Assistant Recherche de Projets ».
  SpecAiContextInspection inspectProjectSearchAiContext({
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
  }) {
    final effectiveFilters = activeFilters ?? _projectSearchFilters;
    final prompt = ProjectSearchAiAgent.buildTurnPrompt(
      projects: _recentProjects,
      domainCatalog: _domainCatalog,
      activeFilters: effectiveFilters,
      history: _projectSearchChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      now: (nowProvider ?? DateTime.now)(),
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    const allowedTools = ProjectSearchAiAgent.toolNames;
    final tools = _previewToolDeclarations(
      toolNames: allowedTools,
      allowedToolNames: allowedTools,
    );
    return _buildInspection(
      scopeKey: _projectSearchContextKey,
      title: 'Assistant Recherche de Projets',
      systemInstruction: ProjectSearchAiAgent.systemInstruction,
      staticGuide: ProjectSearchAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  // ===========================================================================
  // Règle détaillée d'une règle de gestion (chat IA + Markdown + pièces jointes)
  // ===========================================================================

  /// Règle de gestion [ruleId] du projet actif (ou `null`).
  BusinessRuleSpec? businessRuleById(String ruleId) =>
      _project?.businessRules.where((r) => r.id == ruleId).firstOrNull;

  /// Remplace la règle de même identifiant que [rule] dans le projet actif.
  ///
  /// [recordUndo] vaut `false` pour les écritures techniques (historique du
  /// chat) afin de ne pas polluer la pile d'annulation.
  Future<void> updateBusinessRule(
    BusinessRuleSpec rule, {
    bool recordUndo = true,
  }) async {
    final current = _project;
    if (current == null) return;
    final index = current.businessRules.indexWhere((r) => r.id == rule.id);
    if (index < 0 || current.businessRules[index] == rule) return;
    final rules = List<BusinessRuleSpec>.of(current.businessRules);
    rules[index] = rule;
    await updateProject(
      current.copyWith(businessRules: rules),
      recordUndo: recordUndo,
    );
  }

  /// Met à jour la spécification Markdown détaillée de la règle [ruleId].
  Future<void> updateBusinessRuleDetailedSpec(
    String ruleId,
    String markdown,
  ) async {
    final rule = businessRuleById(ruleId);
    if (rule == null || rule.detailedSpec == markdown) return;
    await updateBusinessRule(rule.copyWith(detailedSpec: markdown));
  }

  /// Ajoute [attachments] aux pièces jointes de la règle [ruleId] (un fichier
  /// de même nom est remplacé) et retourne le nombre de fichiers ajoutés.
  Future<int> addBusinessRuleDetailAttachments(
    String ruleId,
    List<VibeChatAttachment> attachments,
  ) async {
    final rule = businessRuleById(ruleId);
    if (rule == null || attachments.isEmpty) return 0;
    final merged = _mergeRuleAttachments(rule.detailAttachments, attachments);
    await updateBusinessRule(rule.copyWith(detailAttachments: merged));
    return attachments.length;
  }

  /// Retire la pièce jointe [name] de la règle [ruleId].
  Future<void> removeBusinessRuleDetailAttachment(
    String ruleId,
    String name,
  ) async {
    final rule = businessRuleById(ruleId);
    if (rule == null) return;
    final next = [
      for (final a in rule.detailAttachments)
        if (a.name != name) a,
    ];
    if (next.length == rule.detailAttachments.length) return;
    await updateBusinessRule(rule.copyWith(detailAttachments: next));
  }

  static List<VibeChatAttachment> _mergeRuleAttachments(
    List<VibeChatAttachment> existing,
    List<VibeChatAttachment> added,
  ) {
    final byName = <String, VibeChatAttachment>{
      for (final a in existing) a.name: a,
    };
    for (final a in added) {
      byName[a.name] = a;
    }
    return byName.values.toList();
  }

  Future<void> _setRuleDetailChatMessages(
    String ruleId,
    List<SpecChatMessage> next,
  ) async {
    final rule = businessRuleById(ruleId);
    if (rule == null) return;
    await updateBusinessRule(
      rule.copyWith(detailChatMessages: next),
      recordUndo: false,
    );
  }

  /// Envoie un message au chat IA « Règle détaillée » de la règle [ruleId].
  ///
  /// Les [attachments] du message sont aussi ajoutés aux pièces jointes de la
  /// règle, qui sont toutes transmises à l'IA à chaque tour.
  Future<void> sendBusinessRuleDetailMessage(
    String ruleId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending || businessRuleById(ruleId) == null) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour préciser la règle détaillée.'
              : 'Analyse les pièces jointes et rédige ou complète la règle détaillée.');
    if (attachments.isNotEmpty) {
      await addBusinessRuleDetailAttachments(ruleId, attachments);
    }
    await _runRuleDetailTurn(
      ruleId: ruleId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      messageAttachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Règle détaillée ».
  Future<void> submitBusinessRuleDetailAskUserAnswers(
    String ruleId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = businessRuleById(
      ruleId,
    )?.detailChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runRuleDetailTurn(
      ruleId: ruleId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Règle détaillée » (valeurs par défaut).
  Future<void> skipBusinessRuleDetailAskUser(
    String ruleId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = businessRuleById(
      ruleId,
    )?.detailChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runRuleDetailTurn(
      ruleId: ruleId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Règle détaillée ».
  Future<void> retryLastBusinessRuleDetailTurn(String ruleId) async {
    if (_isSending) return;
    final rule = businessRuleById(ruleId);
    if (rule == null) return;
    final lastUser = rule.detailChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text:
            'La tentative précédente a échoué. Corrige le format JSON et mets à jour la règle détaillée.',
      ),
    );
    await _runRuleDetailTurn(
      ruleId: ruleId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat « Règle détaillée » de la règle [ruleId].
  Future<void> clearBusinessRuleDetailChat(String ruleId) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_ruleDetailContextKey(ruleId));
    await _setRuleDetailChatMessages(ruleId, const <SpecChatMessage>[]);
  }

  Future<void> _runRuleDetailTurn({
    required String ruleId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> messageAttachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialRule = businessRuleById(ruleId);
    final initialProject = _project;
    if (initialRule == null || initialProject == null) return;

    String buildPrompt({required bool afterReply}) {
      final project = _project ?? initialProject;
      final rule = businessRuleById(ruleId) ?? initialRule;
      return BusinessRuleDetailAiAgent.buildTurnPrompt(
        project: project,
        rule: rule,
        history: rule.detailChatMessages,
        userInput: promptInput,
        questioningLevel: _questioningLevel,
        afterAskUserReply: afterReply,
        forceFollowUpQuestions: forceFollowUpQuestions,
        companyGlossary: _companyGlossary,
      );
    }

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final attachments = List<VibeChatAttachment>.unmodifiable(
      initialRule.detailAttachments,
    );
    final userMessage = SpecChatMessage(
      id: 'rulemsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: messageAttachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) async {
      final rule = businessRuleById(ruleId);
      if (rule == null) return;
      await _setRuleDetailChatMessages(ruleId, [
        ...rule.detailChatMessages,
        message,
      ]);
    }

    const allowedTools = BusinessRuleDetailAiAgent.projectToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: allowedTools,
        );

    _isSending = true;
    _sendingRuleDetailId = ruleId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Rédaction de la règle détaillée…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _setRuleDetailChatMessages(ruleId, [
        for (final message in initialRule.detailChatMessages)
          if (message.id == answered?.id) answered! else message,
        userMessage,
      ]);

      for (var attempt = 0; attempt < maxRecoveryAttempts; attempt++) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/$maxRecoveryAttempts)…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.businessRules,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour de la règle détaillée…',
            systemInstructionOverride:
                BusinessRuleDetailAiAgent.systemInstruction,
            staticGuideOverride: BusinessRuleDetailAiAgent.staticGuide,
            allowedToolNames: allowedTools,
            contextScopeKey: _ruleDetailContextKey(ruleId),
            contextTitle: 'Règle détaillée ${initialRule.code}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'rulemsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var patchSummary = '';
          final patch = response.specPatch;
          final currentRule = businessRuleById(ruleId);
          if (patch != null && patch.isNotEmpty && currentRule != null) {
            final applied = BusinessRuleDetailAiAgent.applyPatch(
              currentRule,
              patch,
            );
            if (applied.hasChanges) {
              await updateBusinessRule(applied.rule);
              patchSummary = applied.summary;
            }
          }
          await append(
            SpecChatMessage(
              id: 'rulemsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: traces,
              askUser: response.askUser,
              appliedPatchSummary: patchSummary,
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Règle détaillée IA] Tentative ${attempt + 1}/$maxRecoveryAttempts : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < maxRecoveryAttempts - 1 && isValidationError) {
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                _project ?? initialProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'rulemsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de la rédaction de la règle détaillée '
                  '(${attempt + 1}/$maxRecoveryAttempts tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingRuleDetailId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Règle détaillée » de [ruleId].
  SpecAiContextInspection? inspectBusinessRuleDetailAiContext(String ruleId) {
    final project = _project;
    final rule = businessRuleById(ruleId);
    if (project == null || rule == null) return null;
    final prompt = BusinessRuleDetailAiAgent.buildTurnPrompt(
      project: project,
      rule: rule,
      history: rule.detailChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      companyGlossary: _companyGlossary,
    );
    const allowedTools = BusinessRuleDetailAiAgent.projectToolNames;
    final tools = _previewToolDeclarations(
      toolNames: allowedTools,
      allowedToolNames: allowedTools,
    );
    return _buildInspection(
      scopeKey: _ruleDetailContextKey(ruleId),
      title: 'Règle détaillée ${rule.code}',
      systemInstruction: BusinessRuleDetailAiAgent.systemInstruction,
      staticGuide: BusinessRuleDetailAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }
}
