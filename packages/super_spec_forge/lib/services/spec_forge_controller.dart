/// Contrôleur réactif principal du wizard `super_spec_forge` ([SpecForgeController]).
library;

import 'contract_rename_service.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;

import '../ai/adr_architect_ai.dart';
import '../ai/architecture_plan_ai.dart';
import '../ai/brief_summarizer_ai.dart';
import '../ai/company_glossary_ai.dart';
import '../ai/context_map_ai.dart';
import '../ai/glossary_governance_ai.dart';
import '../ai/cost_patch_applier.dart';
import '../ai/cost_prompt_builder.dart';
import '../ai/cost_stage_agent.dart';
import '../ai/domain_contracts_ai.dart';
import '../ai/domain_layer_ai.dart';
import '../ai/domain_layer_js_preview_ai.dart';
import '../ai/domain_management_ai.dart';
import '../ai/domain_model_ai.dart';
import '../ai/domain_selection_ai.dart';
import '../ai/frontend_design_ai.dart';
import '../ai/inbound_endpoints_ai.dart';
import '../ai/outbound_mappings_ai.dart';
import '../ai/portfolio_slicing_ai.dart';
import '../ai/project_audit_ai.dart';
import '../ai/project_search_ai.dart';
import '../ai/qa_patch_applier.dart';
import '../ai/qa_prompt_builder.dart';
import '../ai/qa_stage_agent.dart';
import '../ai/reverse_spec_import_ai.dart';
import '../ai/business_rule_detail_ai.dart';
import '../ai/run_recurring_tasks_ai.dart';
import '../ai/run_requests_ai.dart';
import '../ai/security_design_ai.dart';
import '../ai/three_amigos_ai.dart';
import '../ai/user_story_slicing_ai.dart';
import '../ai/workshop_collab_ai.dart';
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
import '../models/architecture_plan_graph.dart';
import '../models/collab/elicitation_lens.dart';
import '../models/collab/workshop_collab_session.dart';
import '../models/collab/workshop_collab_target.dart';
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
import '../models/feature_closure.dart';
import '../models/front_nocode_bridge_config.dart';
import '../models/glossary_governance.dart';
import '../models/hybrid_search_models.dart';
import '../models/implementation_state.dart';
import '../models/project_search_filters.dart';
import '../models/frontend_design_spec.dart';
import '../models/project_audit_spec.dart';
import '../models/qa/qa_coherence_issue.dart';
import '../models/qa/qa_forge_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/reverse_spec_bundle.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/run/codebase_source_root.dart';
import '../models/run/requests_backlog.dart';
import '../models/run/run_recurring_task.dart';
import '../models/run/user_story_wizard_models.dart';
import '../models/run/run_request.dart';
import '../models/run/run_requests_ui_state.dart';
import '../models/run/three_amigos_session.dart';
import '../models/spec_ai_context_snapshot.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_prism.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_feature_handoff.dart';
import '../models/impact_analysis_spec.dart';
import '../models/spec_initiative.dart';
import '../models/spec_lexicon.dart';
import '../models/spec_remaining_work.dart';
import '../models/spec_screens_scope.dart';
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
import 'brief_document_structure_extractor.dart';
import 'ai_provider_settings_controller.dart';
import 'business_object_operations.dart';
import 'business_objects_workspace_cache.dart';
import 'closed_feature_guard.dart';
import 'company_glossary_store.dart';
import 'contract_delivery_tracker.dart';
import 'context_map_moderation_tracker.dart';
import 'project_wizard_moderation_tracker.dart';
import 'cost_auto_seeder.dart';
import 'cost_coherence_analyzer.dart';
import 'cost_project_aggregator.dart';
import 'design_evolution_analyzer.dart';
import 'domain_catalog_store.dart';
import 'delivered_feature_importer.dart';
import 'domain_project_builder.dart';
import 'enterprise_rate_card_store.dart';
import 'event_storming_operations.dart';
import 'existing_change_tracker.dart';
import 'example_mapping_operations.dart';
import 'exporters/adr_markdown_exporter.dart';
import 'exporters/qa_tdd_prompt_exporter.dart';
import 'business_object_replace_engine.dart';
import 'feature_closure_engine.dart';
import 'feature_object_sync_engine.dart';
import 'frontend_design_promoter.dart';
import 'frontend_mockup_store.dart';
import 'glossary_governance_analyzer.dart';
import 'glossary_governance_store.dart';
import 'impact_analysis_engine.dart';
import 'local_codebase_links_store.dart';
import 'local_workshop_collab_store.dart';
import 'model_dictionary_store.dart';
import 'project_audit_analyzer.dart';
import 'qa_coherence_analyzer.dart';
import 'reverse_import_history_store.dart';
import 'run_catalog_store.dart';
import 'search/embedding_provider.dart';
import 'search/sqlite_hybrid_search_store.dart';
import 'search/workspace_search_index_service.dart';
import 'spec_coherence_analyzer.dart';
import 'spec_design_drift_analyzer.dart';
import 'spec_design_promoter.dart';
import 'spec_project_store.dart';
import 'spec_storage_slug.dart';
import 'spec_store_load_guard.dart';
import 'spec_workspace_store.dart';
import 'ux_coherence_analyzer.dart';
import 'ux_project_aggregator.dart';
import 'value_object_primitive_detector.dart';

/// Orchestre l'état du projet actif, l'historique Undo/Redo, la persistance et les échanges IA.

part 'spec_forge_controller/workspace_mixin.dart';
part 'spec_forge_controller/ai_core_mixin.dart';
part 'spec_forge_controller/spec_chat_mixin.dart';
part 'spec_forge_controller/ux_chat_mixin.dart';
part 'spec_forge_controller/qa_chat_mixin.dart';
part 'spec_forge_controller/cost_chat_mixin.dart';
part 'spec_forge_controller/project_mixin.dart';
part 'spec_forge_controller/portfolio_audit_mixin.dart';
part 'spec_forge_controller/security_design_mixin.dart';
part 'spec_forge_controller/design_domains_mixin.dart';
part 'spec_forge_controller/design_orchestration_mixin.dart';
part 'spec_forge_controller/design_systems_mixin.dart';
part 'spec_forge_controller/design_value_objects_mixin.dart';
part 'spec_forge_controller/design_frontend_mixin.dart';
part 'spec_forge_controller/glossary_mixin.dart';
part 'spec_forge_controller/architecture_adr_mixin.dart';
part 'spec_forge_controller/run_tasks_mixin.dart';
part 'spec_forge_controller/run_requests_mixin.dart';
part 'spec_forge_controller/feature_closure_mixin.dart';
part 'spec_forge_controller/run_requests_ai_mixin.dart';
part 'spec_forge_controller/three_amigos_mixin.dart';
part 'spec_forge_controller/workshop_collab_mixin.dart';
part 'spec_forge_controller/ai_inspection_mixin.dart';
part 'spec_forge_controller/search_index_mixin.dart';

/// État réactif interne et primitives de persistance partagés par les mixins de [SpecForgeController].
abstract class _SpecForgeControllerBase extends ChangeNotifier {
  /// Crée un contrôleur avec workspace, stores, service IA et registre d'outils injectables.
  _SpecForgeControllerBase({
    SpecProjectStore? store,
    CompanyGlossaryStore? glossaryStore,
    GlossaryGovernanceStore? glossaryGovernanceStore,
    ModelDictionaryStore? modelDictionaryStore,
    DomainCatalogStore? domainCatalogStore,
    EnterpriseRateCardStore? enterpriseRateCardStore,
    AdrCatalogStore? adrCatalogStore,
    RunCatalogStore? runCatalogStore,
    RunCatalogStore? buildBacklogStore,
    LocalCodebaseLinksStore? localCodebaseLinksStore,
    ReverseImportHistoryStore? reverseImportHistoryStore,
    LocalWorkshopCollabStore? localWorkshopCollabStore,
    SpecWorkspaceStore? workspaceStore,
    SpecAiService? aiService,
    VibeAppToolRegistry? toolRegistry,
    WorkspaceEmbeddingProvider? embeddingProvider,
    bool? useInMemorySearchIndex,
    bool? enableAutoSearchIndex,
    SpecAiProvider initialAiProvider = SpecAiProvider.gemini,
    SpecAiChatRole initialChatRole = SpecAiChatRole.general,
    SpecAiChatLevel initialChatLevel = SpecAiChatLevel.intermediate,
    SpecAiProviderSettings? initialAiProviderSettings,
    SpecForgePrism? initialPrism,
    VibeAiSpeedMode initialSpeedMode = VibeAiSpeedMode.fast,
    VibeQuestioningLevel initialQuestioningLevel =
        VibeQuestioningLevel.balanced,
  }) : useInMemorySearchIndex =
           useInMemorySearchIndex ??
           (store != null && store.runtimeType != SpecProjectStore),
       enableAutoSearchIndex =
           enableAutoSearchIndex ??
           !(store != null && store.runtimeType != SpecProjectStore),
       _hasCustomStores =
           store != null ||
           glossaryStore != null ||
           glossaryGovernanceStore != null ||
           modelDictionaryStore != null ||
           domainCatalogStore != null ||
           enterpriseRateCardStore != null ||
           adrCatalogStore != null ||
           runCatalogStore != null ||
           buildBacklogStore != null ||
           localCodebaseLinksStore != null ||
           reverseImportHistoryStore != null ||
           localWorkshopCollabStore != null,
       _workspaceStore =
           workspaceStore ??
           SpecWorkspaceStore(
             usePreferences:
                 store == null &&
                 glossaryStore == null &&
                 glossaryGovernanceStore == null &&
                 modelDictionaryStore == null &&
                 domainCatalogStore == null &&
                 enterpriseRateCardStore == null &&
                 adrCatalogStore == null &&
                 runCatalogStore == null &&
                 buildBacklogStore == null &&
                 localCodebaseLinksStore == null &&
                 reverseImportHistoryStore == null &&
                 localWorkshopCollabStore == null,
           ),
       _store = store ?? SpecProjectStore(),
       _glossaryStore =
           glossaryStore ??
           CompanyGlossaryStore((store ?? SpecProjectStore()).rootDirectory),
       _glossaryGovernanceStore =
           glossaryGovernanceStore ??
           GlossaryGovernanceStore((store ?? SpecProjectStore()).rootDirectory),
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
       _buildBacklogStore =
           buildBacklogStore ??
           RunCatalogStore.forBuildBacklog(
             (store ?? SpecProjectStore()).rootDirectory,
           ),
       _localCodebaseLinksStore =
           localCodebaseLinksStore ??
           LocalCodebaseLinksStore((store ?? SpecProjectStore()).rootDirectory),
       _reverseImportHistoryStore =
           reverseImportHistoryStore ??
           ReverseImportHistoryStore(
             (store ?? SpecProjectStore()).rootDirectory,
           ),
       _localWorkshopCollabStore =
           localWorkshopCollabStore ??
           LocalWorkshopCollabStore((store ?? SpecProjectStore()).rootDirectory),
       _customToolRegistry = toolRegistry,
       _customEmbeddingProvider = embeddingProvider,
       _aiProvider = initialAiProviderSettings?.provider ?? initialAiProvider,
       _chatRole = initialAiProviderSettings?.chatRole ?? initialChatRole,
       _chatLevel = initialAiProviderSettings?.chatLevel ?? initialChatLevel,
       _aiProviderSettings =
           initialAiProviderSettings ??
           SpecAiProviderSettings(
             provider: initialAiProvider,
             chatRole: initialChatRole,
             chatLevel: initialChatLevel,
           ),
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
  GlossaryGovernanceStore _glossaryGovernanceStore;
  ModelDictionaryStore _modelDictionaryStore;
  DomainCatalogStore _domainCatalogStore;
  EnterpriseRateCardStore _enterpriseRateCardStore;
  AdrCatalogStore _adrStore;
  RunCatalogStore _runCatalogStore;
  RunCatalogStore _buildBacklogStore;
  LocalCodebaseLinksStore _localCodebaseLinksStore;
  LocalCodebaseLinks _localCodebaseLinks = LocalCodebaseLinks.empty;
  ReverseImportHistoryStore _reverseImportHistoryStore;
  ReverseImportHistory _reverseImportHistory = ReverseImportHistory.empty;
  LocalWorkshopCollabStore _localWorkshopCollabStore;
  List<WorkshopCollabSessionIndexEntry> _workshopCollabIndex =
      const <WorkshopCollabSessionIndexEntry>[];
  WorkshopCollabCustomPresets _workshopCollabCustomPresets =
      WorkshopCollabCustomPresets.empty;
  final Map<String, WorkshopCollabSession> _workshopCollabSessionsCache =
      <String, WorkshopCollabSession>{};
  late final SpecAiService _aiService;
  final VibeAppToolRegistry? _customToolRegistry;
  final WorkspaceEmbeddingProvider? _customEmbeddingProvider;

  /// Indique si l'index hybride utilise SQLite en mémoire (`:memory:`, tests).
  final bool useInMemorySearchIndex;

  /// Active la synchronisation automatique incrémentale de l'index hybride.
  final bool enableAutoSearchIndex;
  SpecAiProviderSettings _aiProviderSettings;
  WorkspaceSearchIndexService? _searchIndexService;

  SpecWorkspaceMetadata? _workspaceMetadata;
  List<SpecWorkspaceEntry> _recentWorkspaces = const <SpecWorkspaceEntry>[];

  SpecForgeProject? _projectValue;
  SpecForgeProject? get _project => _projectValue;

  /// Toute écriture du projet ouvert passe ici : une feature close y garde son
  /// contenu, et un élément existant modifié passe à « À modifier », quelle que
  /// soit l'origine de la modification.
  set _project(SpecForgeProject? next) =>
      _projectValue = next == null ? null : _settle(next);

  SpecForgeProject _settle(SpecForgeProject next) =>
      ExistingChangeTracker.track(
        _projectValue,
        ClosedFeatureGuard.restore(_projectValue, next).project,
      );

  /// Remplace le projet sans protéger ses features closes : relecture du disque,
  /// clôture ou réouverture.
  void _replaceProject(SpecForgeProject next) => _projectValue = next;

  /// Compte les modifications refusées sur une feature close, pour que
  /// l'interface les signale.
  final ValueNotifier<int> closedFeatureRefusals = ValueNotifier<int>(0);

  /// Signale les actions refusées sur une page hors rôle.
  final ValueNotifier<int> readOnlyPageRefusals = ValueNotifier<int>(0);

  /// Vrai si la feature active est close, donc en lecture seule.
  bool get isActiveFeatureLocked =>
      _project?.activeFeature.status.isClosed ?? false;

  /// Signale un refus et retourne vrai si la feature active est close.
  bool _refuseIfActiveFeatureLocked() {
    if (!isActiveFeatureLocked) return false;
    closedFeatureRefusals.value++;
    return true;
  }

  /// Lève [ClosedFeatureLockedException] si [updated] modifie une feature close.
  /// Destiné aux agents (IA, MCP), qui doivent savoir que rien n'a été écrit.
  void ensureClosedFeaturesUntouched(SpecForgeProject updated) {
    final blocked = ClosedFeatureGuard.restore(_project, updated).blocked;
    if (blocked.isNotEmpty) throw ClosedFeatureLockedException(blocked);
  }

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

  GlossaryGovernanceCatalog _glossaryGovernance =
      GlossaryGovernanceCatalog.empty;
  List<SpecChatMessage> _glossaryGovernanceChatMessages =
      const <SpecChatMessage>[];
  final List<GlossaryGovernanceCatalog> _glossaryGovernanceUndoStack =
      <GlossaryGovernanceCatalog>[];
  final List<GlossaryGovernanceCatalog> _glossaryGovernanceRedoStack =
      <GlossaryGovernanceCatalog>[];

  BusinessObjectModelPreferences _modelPreferences =
      BusinessObjectModelPreferences.defaults;
  EnterpriseRateCard _enterpriseRateCard = EnterpriseRateCard.defaults;
  DomainCatalog _domainCatalog = DomainCatalog.empty;
  final List<DomainCatalog> _domainCatalogUndoStack = <DomainCatalog>[];
  final List<DomainCatalog> _domainCatalogRedoStack = <DomainCatalog>[];
  int _domainCatalogUndoBatchDepth = 0;
  DomainCatalog? _domainCatalogBatchSnapshot;
  AdrCatalog _adrCatalog = AdrCatalog.empty;
  List<RunRecurringTask> _runRecurringTasks = const <RunRecurringTask>[];
  RequestsBacklogRegistry _runBacklogRegistry =
      RequestsBacklogRegistry.defaultForScope(RequestsBacklogScope.run);
  RequestsBacklogRegistry _buildBacklogRegistry =
      RequestsBacklogRegistry.defaultForScope(RequestsBacklogScope.build);
  final Map<String, RunCatalog> _runBacklogCatalogsById =
      <String, RunCatalog>{};
  final Map<String, RunCatalog> _buildBacklogCatalogsById =
      <String, RunCatalog>{};
  final Map<String, List<SpecChatMessage>> _runBacklogChatsById =
      <String, List<SpecChatMessage>>{};
  final Map<String, List<SpecChatMessage>> _buildBacklogChatsById =
      <String, List<SpecChatMessage>>{};
  final Map<String, RunRequestsUiState> _runBacklogUiStatesById =
      <String, RunRequestsUiState>{};
  final Map<String, RunRequestsUiState> _buildBacklogUiStatesById =
      <String, RunRequestsUiState>{};
  final Map<String, int> _runBacklogUiRevisionsById = <String, int>{};
  final Map<String, int> _buildBacklogUiRevisionsById = <String, int>{};
  final Map<String, String?> _runBacklogLastAiAffectedById =
      <String, String?>{};
  final Map<String, String?> _buildBacklogLastAiAffectedById =
      <String, String?>{};
  RunCatalog _runCatalog = RunCatalog.empty;
  RunCatalog _buildBacklogCatalog = RunCatalog.empty;
  List<SpecChatMessage> _adrChatMessages = const <SpecChatMessage>[];
  List<SpecChatMessage> _runChatMessages = const <SpecChatMessage>[];
  List<SpecChatMessage> _runRequestsChatMessages = const <SpecChatMessage>[];
  List<SpecChatMessage> _buildBacklogChatMessages = const <SpecChatMessage>[];
  List<SpecChatMessage> _projectSearchChatMessages = const <SpecChatMessage>[];
  ProjectSearchFilterState _projectSearchFilters =
      ProjectSearchFilterState.initial;
  int _projectSearchFilterRevision = 0;
  RunRequestsUiState _runRequestsUiState = RunRequestsUiState.initial;
  int _runRequestsUiRevision = 0;
  RunRequestsUiState _buildBacklogUiState = RunRequestsUiState.initial;
  int _buildBacklogUiRevision = 0;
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
  String? _lastRunAiAffectedRequestId;
  String? _lastBuildBacklogAiAffectedRequestId;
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
  bool _sendingGlossaryGovernance = false;
  bool _sendingPortfolio = false;
  bool _summarizingBrief = false;
  String _briefSummaryStatus = '';
  bool _sendingProjectAudit = false;
  bool _sendingSecurityDesign = false;
  bool _sendingAdr = false;
  bool _sendingArchitectureChat = false;
  bool _sendingDomainManagementChat = false;
  bool _sendingRun = false;
  bool _sendingRunRequests = false;
  bool _sendingBuildBacklog = false;
  bool _sendingThreeAmigos = false;
  bool _sendingWorkshopCollab = false;
  bool _sendingProjectSearch = false;
  String? _threeAmigosActiveRequestId;
  String? _threeAmigosActiveSessionId;
  RequestsBacklogScope? _threeAmigosActiveScope;
  String _threeAmigosActiveParticipantName = '';
  String _threeAmigosActiveParticipantRole = '';
  int _threeAmigosCurrentStep = 0;
  int _threeAmigosTotalSteps = 0;
  String? _workshopCollabActiveSessionId;
  String _workshopCollabActiveActorName = '';
  String _workshopCollabActiveActorRole = '';
  int _workshopCollabCurrentStep = 0;
  int _workshopCollabTotalSteps = 0;

  /// Identifiant de la règle de gestion dont le chat « Règle détaillée » est
  /// en cours de génération IA.
  String? _sendingRuleDetailId;

  /// `domaine/entrée` du modèle dont le tour IA est en cours.
  String? _sendingDomainModelKey;

  /// Identifiant du domaine dont le chat IA catalogue « Modèles & Contrats » est en cours.
  String? _sendingDomainContractsDomainId;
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
  String? _focusedBusinessRuleId;
  String? _focusHighlightTargetKey;
  int _focusHighlightRevision = 0;
  int _consumedFocusHighlight = 0;
  String? _focusedEventStormFlowId;
  String? _focusedEventStormNodeId;
  String? _focusedExampleStoryId;
  String? _focusedJourneyId;
  String? _focusedRouteId;
  String? _focusedScreenId;
  String? _focusedDocumentId;
  UxLayoutZoneName? _focusedScreenZone;
  int _focusedScreenTabIndex = 0;
  UxWorkspaceScopeMode _uxScopeMode = UxWorkspaceScopeMode.activeFeature;
  CostWorkspaceScopeMode _costScopeMode = CostWorkspaceScopeMode.wholeProject;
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

  ArchitecturePlanViewSnapshot? _architecturePlanSnapshot;

  /// Sélection et filtre de l'arbre de chaque fiche, indexés par `domaine/entrée`.
  final Map<String, ({List<String> attributePath, String filter})>
  _domainModelFocus = {};
  bool _showDomainModelSubObjects = false;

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

  /// Filtres de catégories actifs (multi-sélection) sur la page « Systèmes & Services », indexés par `domainId`.
  final Map<String, Set<DomainSystemKind>> _systemsServicesActiveFilters =
      <String, Set<DomainSystemKind>>{};

  /// Historique de session du chat IA « Applicatifs » en mode « Tous les domaines ».
  List<SpecChatMessage> _allDomainsSystemsServicesChat =
      const <SpecChatMessage>[];
  final Map<String, double> _panelWidths = <String, double>{};
  String? _lastError;
  SpecStorageLoadFailure? _projectLoadFailure;
  final ValueNotifier<bool> _isSavingNotifier = ValueNotifier<bool>(false);
  bool get _isSaving => _isSavingNotifier.value;
  set _isSaving(bool value) => _isSavingNotifier.value = value;
  int _saveGeneration = 0;
  bool _stopRequested = false;
  StreamSubscription<GeminiStreamEvent>? _activeStreamSubscription;
  AiUsageMetrics? _activeTurnUsage;
  DateTime? _activeTurnStartedAt;
  AiUsageMetrics? _activeCallLiveUsage;
  int _activeCallStreamedChars = 0;
  Completer<void>? _activeStreamCompleter;

  SpecAiChatRole _chatRole;
  SpecAiChatLevel _chatLevel;
  SpecForgePrism _prism;

  /// Service IA actif (routeur multi-fournisseur ou service injecté).
  SpecAiService get aiService => _aiService;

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
    _searchIndexService?.dispose();
    _searchIndexService = null;
    _businessObjectsCache.dispose();
    _isSavingNotifier.dispose();
    closedFeatureRefusals.dispose();
    readOnlyPageRefusals.dispose();
    super.dispose();
  }

  final BusinessObjectsWorkspaceCache _businessObjectsCache =
      BusinessObjectsWorkspaceCache();

  /// Cache réactif partagé de l'atelier « Objets métiers » (Value Objects,
  /// analyse inter-features, diffs multi-sources, synchro 3-voies et validation
  /// JSON Schema), invalidé automatiquement dès que les modèles immuables changent.
  BusinessObjectsWorkspaceCache get businessObjectsCache =>
      _businessObjectsCache;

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

  /// Magasin disque de la Gouvernance Glossaire Design.
  GlossaryGovernanceStore get glossaryGovernanceStore =>
      _glossaryGovernanceStore;

  /// Registre de Gouvernance Glossaire (vocabulaire technique & contrats).
  GlossaryGovernanceCatalog get glossaryGovernance => _glossaryGovernance;

  /// Historique des échanges IA dédiés à la Gouvernance Glossaire.
  List<SpecChatMessage> get glossaryGovernanceChatMessages =>
      _glossaryGovernanceChatMessages;

  /// Vrai lorsqu'un tour IA de Gouvernance Glossaire est en cours.
  bool get isSendingGlossaryGovernance =>
      _isSending && _sendingGlossaryGovernance;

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

  /// Historique des échanges IA dédiés aux demandes Run.
  List<SpecChatMessage> get runRequestsChatMessages => _runRequestsChatMessages;

  /// Vrai lorsqu'un tour IA de l'assistant Demandes Run est en cours.
  bool get isSendingRunRequests => _isSending && _sendingRunRequests;

  /// Identifiant de la dernière demande Run créée ou modifiée par l'assistant IA.
  String? get lastRunAiAffectedRequestId => _lastRunAiAffectedRequestId;

  /// État UI courant de l'atelier Demandes Run (onglet, filtres, tri, sélection, Kanban, Matrice).
  RunRequestsUiState get runRequestsUiState => _runRequestsUiState;

  /// Révision incrémentée lorsque les outils IA pilotent l'interface Demandes Run.
  int get runRequestsUiRevision => _runRequestsUiRevision;

  /// Magasin disque dédié au backlog de build (`<workspace>/build_backlog/`).
  RunCatalogStore get buildBacklogStore => _buildBacklogStore;

  /// Catalogue persistant dédié au backlog de build.
  RunCatalog get buildBacklogCatalog => _buildBacklogCatalog;

  /// Historique des échanges IA dédiés au backlog de build.
  List<SpecChatMessage> get buildBacklogChatMessages =>
      _buildBacklogChatMessages;

  /// Vrai lorsqu'un tour IA de l'assistant Backlog de build est en cours.
  bool get isSendingBuildBacklog => _isSending && _sendingBuildBacklog;

  /// Identifiant de la dernière demande Build créée ou modifiée par l'IA.
  String? get lastBuildBacklogAiAffectedRequestId =>
      _lastBuildBacklogAiAffectedRequestId;

  /// État UI courant de l'atelier Backlog de build.
  RunRequestsUiState get buildBacklogUiState => _buildBacklogUiState;

  /// Révision incrémentée lorsque les outils IA pilotent l'interface Backlog de build.
  int get buildBacklogUiRevision => _buildBacklogUiRevision;

  /// Retourne le catalogue de demandes correspondant au [scope] (`run` ou `build`).
  RunCatalog requestsCatalogFor(RequestsBacklogScope scope) => switch (scope) {
    RequestsBacklogScope.run => _runCatalog,
    RequestsBacklogScope.build => _buildBacklogCatalog,
  };

  /// Retourne l'historique de chat IA correspondant au [scope].
  List<SpecChatMessage> requestsChatMessagesFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _runRequestsChatMessages,
        RequestsBacklogScope.build => _buildBacklogChatMessages,
      };

  /// Indique si un tour IA est en cours sur le backlog [scope].
  bool isSendingRequestsFor(RequestsBacklogScope scope) => switch (scope) {
    RequestsBacklogScope.run => isSendingRunRequests,
    RequestsBacklogScope.build => isSendingBuildBacklog,
  };

  /// Retourne l'identifiant de la dernière demande impactée par l'IA pour [scope].
  String? lastAiAffectedRequestIdFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _lastRunAiAffectedRequestId,
        RequestsBacklogScope.build => _lastBuildBacklogAiAffectedRequestId,
      };

  /// Retourne l'état UI courant de l'atelier pour [scope].
  RunRequestsUiState requestsUiStateFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _runRequestsUiState,
        RequestsBacklogScope.build => _buildBacklogUiState,
      };

  /// Retourne la révision UI IA courante de l'atelier pour [scope].
  int requestsUiRevisionFor(RequestsBacklogScope scope) => switch (scope) {
    RequestsBacklogScope.run => _runRequestsUiRevision,
    RequestsBacklogScope.build => _buildBacklogUiRevision,
  };

  /// Registre des backlogs (actifs et archivés) pour [scope].
  RequestsBacklogRegistry backlogRegistryFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _runBacklogRegistry,
        RequestsBacklogScope.build => _buildBacklogRegistry,
      };

  /// Liste ordonnée des backlogs pour [scope].
  List<RequestsBacklogDescriptor> backlogsFor(RequestsBacklogScope scope) =>
      backlogRegistryFor(scope).backlogs;

  /// Backlog actuellement sélectionné pour [scope].
  RequestsBacklogDescriptor activeBacklogFor(RequestsBacklogScope scope) =>
      backlogRegistryFor(scope).effectiveActiveBacklog;

  /// Retourne le [RunCatalog] stocké pour un backlog donné [backlogId] de [scope].
  RunCatalog catalogForBacklog(RequestsBacklogScope scope, String backlogId) =>
      _catalogMapFor(scope)[backlogId] ?? RunCatalog.empty;

  /// Retourne le résumé agrégé (demandes ouvertes / totales, nombre de backlogs
  /// actifs) pour les tuiles menu de [scope].
  ({int totalRequests, int openRequests, int activeBacklogsCount})
  backlogsSummaryFor(RequestsBacklogScope scope) {
    final active = backlogRegistryFor(scope).activeBacklogs;
    var total = 0;
    var open = 0;
    for (final backlog in active) {
      final cat = catalogForBacklog(scope, backlog.id);
      total += cat.requests.length;
      open += cat.openRequestsCount;
    }
    return (
      totalRequests: total,
      openRequests: open,
      activeBacklogsCount: active.length,
    );
  }

  RunCatalogStore _storeFor(RequestsBacklogScope scope) => switch (scope) {
    RequestsBacklogScope.run => _runCatalogStore,
    RequestsBacklogScope.build => _buildBacklogStore,
  };

  Map<String, RunCatalog> _catalogMapFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _runBacklogCatalogsById,
        RequestsBacklogScope.build => _buildBacklogCatalogsById,
      };

  Map<String, List<SpecChatMessage>> _chatMapFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _runBacklogChatsById,
        RequestsBacklogScope.build => _buildBacklogChatsById,
      };

  Map<String, RunRequestsUiState> _uiStateMapFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _runBacklogUiStatesById,
        RequestsBacklogScope.build => _buildBacklogUiStatesById,
      };

  Map<String, int> _uiRevisionMapFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _runBacklogUiRevisionsById,
        RequestsBacklogScope.build => _buildBacklogUiRevisionsById,
      };

  Map<String, String?> _lastAiAffectedMapFor(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => _runBacklogLastAiAffectedById,
        RequestsBacklogScope.build => _buildBacklogLastAiAffectedById,
      };

  void _setRegistryFor(
    RequestsBacklogScope scope,
    RequestsBacklogRegistry registry,
  ) {
    _storeFor(scope).ensureWritable();
    switch (scope) {
      case RequestsBacklogScope.run:
        _runBacklogRegistry = registry;
      case RequestsBacklogScope.build:
        _buildBacklogRegistry = registry;
    }
  }

  void _syncActiveBacklogCache(RequestsBacklogScope scope) {
    final active = activeBacklogFor(scope);
    final activeCat = _catalogMapFor(scope)[active.id] ?? RunCatalog.empty;
    final activeChat =
        _chatMapFor(scope)[active.id] ?? const <SpecChatMessage>[];
    final activeUi =
        _uiStateMapFor(scope)[active.id] ?? RunRequestsUiState.initial;
    final activeRev = _uiRevisionMapFor(scope)[active.id] ?? 0;
    final activeLastAi = _lastAiAffectedMapFor(scope)[active.id];

    switch (scope) {
      case RequestsBacklogScope.run:
        _runCatalog = RunCatalog(
          tasks: _runRecurringTasks,
          requests: activeCat.requests,
          kanbanWipLimits: activeCat.kanbanWipLimits,
          savedViews: activeCat.savedViews,
          updatedAt: activeCat.updatedAt,
        );
        _runRequestsChatMessages = activeChat;
        _runRequestsUiState = activeUi;
        _runRequestsUiRevision = activeRev;
        _lastRunAiAffectedRequestId = activeLastAi;
      case RequestsBacklogScope.build:
        _buildBacklogCatalog = activeCat;
        _buildBacklogChatMessages = activeChat;
        _buildBacklogUiState = activeUi;
        _buildBacklogUiRevision = activeRev;
        _lastBuildBacklogAiAffectedRequestId = activeLastAi;
    }
  }

  /// Changements appliqués par l'IA sur le lexique métier au cours du dernier
  /// tour de l'étape Lexique (filtrés sur les éléments encore présents).
  LexiconAiTurnChanges get lexiconAiTurnChanges {
    final current = _project;
    if (current == null || !_lexiconAiTurnChanges.hasChanges) {
      return LexiconAiTurnChanges.empty;
    }
    return _lexiconAiTurnChanges.intersectWith(current.lexicon);
  }

  /// Magasin disque du dictionnaire technique global.
  ModelDictionaryStore get modelDictionaryStore => _modelDictionaryStore;

  /// Préférences et règles techniques globales héritées par tous les projets.
  BusinessObjectModelPreferences get modelPreferences => _modelPreferences;

  /// Catalogue partagé des domaines fonctionnels du workspace actif.
  DomainCatalog get domainCatalog => _domainCatalog;

  /// Magasin disque du catalogue de domaines.
  DomainCatalogStore get domainCatalogStore => _domainCatalogStore;

  /// Magasin disque de la grille tarifaire TJM d'entreprise.
  EnterpriseRateCardStore get enterpriseRateCardStore =>
      _enterpriseRateCardStore;

  /// Grille tarifaire et abaques TJM d'entreprise partagés entre tous les projets.
  EnterpriseRateCard get enterpriseRateCard => _enterpriseRateCard;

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

  /// Vrai lorsqu'un résumé sémantique IA incrémental des documents de brief est en cours.
  bool get isSummarizingBrief => _isSending && _summarizingBrief;

  /// Statut lisible de la progression du résumé IA du brief.
  String get briefSummaryStatus => _briefSummaryStatus;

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

  /// Dernière erreur rencontrée, le cas échéant.
  String? get lastError => _lastError;

  List<SpecStoreLoadGuard> get _guardedStores => <SpecStoreLoadGuard>[
    _glossaryStore,
    _glossaryGovernanceStore,
    _modelDictionaryStore,
    _enterpriseRateCardStore,
    _domainCatalogStore,
    _adrStore,
    _runCatalogStore,
    _buildBacklogStore,
    _localCodebaseLinksStore,
    _reverseImportHistoryStore,
    _localWorkshopCollabStore,
  ];

  /// Contenus du workspace illisibles au dernier chargement. Les catalogues
  /// concernés refusent toute écriture jusqu'au prochain [reloadWorkspace].
  List<SpecStorageLoadFailure> get storageLoadFailures =>
      <SpecStorageLoadFailure>[
        ?_projectLoadFailure,
        for (final failure in _store.unreadableProjects)
          if (failure.path != _projectLoadFailure?.path) failure,
        for (final store in _guardedStores) ?store.loadFailure,
      ];

  /// Sauvegardes échouées, par contenu, avec de quoi les retenter.
  final Map<String, ({String description, Future<void> Function() retry})>
  _saveFailures = {};

  /// Modifications affichées mais absentes du disque, sur une ligne chacune.
  List<String> get storageSaveFailures => <String>[
    for (final failure in _saveFailures.values) failure.description,
  ];

  /// Retente les sauvegardes échouées ; un nouvel échec reste signalé.
  Future<void> retryFailedSaves() async {
    for (final failure in _saveFailures.values.toList()) {
      try {
        await failure.retry();
      } catch (_) {
        // [_trackSave] a mis à jour [storageSaveFailures].
      }
    }
  }

  /// Exécute [save] et signale son échec sous [label] avant de le relever.
  ///
  /// [key] identifie le contenu : une sauvegarde réussie efface l'échec
  /// précédent. [retry] remplace [save] si le contenu a pu changer depuis.
  /// [ioOnly] laisse à l'appelant les refus de contenu, quand la modification
  /// n'est appliquée qu'après sa sauvegarde.
  Future<T> _trackSave<T>(
    String key,
    String label,
    Future<T> Function() save, {
    Future<void> Function()? retry,
    bool ioOnly = false,
  }) async {
    try {
      final result = await save();
      if (_saveFailures.remove(key) != null) notifyListeners();
      return result;
    } on SpecStorageLockedException {
      // Déjà signalé par [storageLoadFailures].
      rethrow;
    } catch (error) {
      if (ioOnly &&
          error is! FileSystemException &&
          error is! SpecStorageReadException) {
        rethrow;
      }
      final reason = switch (error) {
        FileSystemException(:final message, :final osError) =>
          osError?.message ?? message,
        FormatException(:final message) => message,
        _ => '$error',
      };
      _saveFailures[key] = (
        description: '$label : ${reason.trim()}',
        retry: retry ?? () => _trackSave(key, label, save),
      );
      notifyListeners();
      rethrow;
    }
  }

  static String _backlogScopeLabel(RequestsBacklogScope scope) =>
      switch (scope) {
        RequestsBacklogScope.run => 'Exploitation',
        RequestsBacklogScope.build => 'Backlog de build',
      };

  /// Enregistre la liste des backlogs affichée.
  Future<void> _saveBacklogRegistry(RequestsBacklogScope scope) => _trackSave(
    '${scope.name}:registry',
    '${_backlogScopeLabel(scope)}, liste des backlogs',
    () => _storeFor(scope).saveBacklogRegistry(backlogRegistryFor(scope)),
  );

  /// Enregistre le contenu affiché de [backlog].
  Future<void> _saveBacklog(
    RequestsBacklogScope scope,
    RequestsBacklogDescriptor backlog,
  ) => _trackSave(
    '${scope.name}:catalog:${backlog.id}',
    '${_backlogScopeLabel(scope)} « ${backlog.name} »',
    () {
      final catalog = _catalogMapFor(scope)[backlog.id] ?? RunCatalog.empty;
      final store = _storeFor(scope);
      return scope == RequestsBacklogScope.run && backlog.usesRootStorage
          ? store.saveCatalog(_withRunTasks(catalog))
          : store.saveCatalogForBacklog(backlog, catalog);
    },
  );

  /// Les tâches récurrentes sont communes aux backlogs Run et tenues à part.
  RunCatalog _withRunTasks(RunCatalog catalog) => RunCatalog(
    tasks: _runRecurringTasks,
    requests: catalog.requests,
    kanbanWipLimits: catalog.kanbanWipLimits,
    savedViews: catalog.savedViews,
    updatedAt: catalog.updatedAt,
  );

  /// Vrai lorsqu'une sauvegarde disque est en cours.
  bool get isSaving => _isSavingNotifier.value;

  /// Écouteur dédié à l'indicateur de sauvegarde disque (évite de reconstruire
  /// toute l'interface du shell et l'atelier actif lors des bascules `_isSaving`).
  ValueListenable<bool> get isSavingListenable => _isSavingNotifier;

  /// Indique si un retour arrière Undo est disponible.
  bool get canUndo => _undoStack.isNotEmpty;

  /// Indique si un rétablissement Redo est disponible.
  bool get canRedo => _redoStack.isNotEmpty;

  /// Indique si un retour arrière Undo est disponible sur le catalogue Design / Urbanisme.
  bool get canUndoDomainCatalog => _domainCatalogUndoStack.isNotEmpty;

  /// Indique si un rétablissement Redo est disponible sur le catalogue Design / Urbanisme.
  bool get canRedoDomainCatalog => _domainCatalogRedoStack.isNotEmpty;

  /// Valide, persiste et publie le catalogue [updated].
  ///
  /// Lorsque [recordUndo] vaut `true` (et hors lot atomique d'un tour IA),
  /// enregistre l'état précédent dans la pile Undo du catalogue Design / Urbanisme
  /// dès qu'une modification structurelle est détectée.
  Future<void> updateDomainCatalog(
    DomainCatalog updated, {
    bool recordUndo = true,
  }) async {
    updated = ContractDeliveryTracker.track(_domainCatalog, updated);
    updated.validate();
    if (_domainCatalog == updated) return;
    _requireEditablePage();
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
    final previous = _domainCatalog;
    await _trackSave(
      'domains',
      'Domaines applicatifs',
      () => _domainCatalogStore.save(updated),
      retry: () => updateDomainCatalog(updated, recordUndo: recordUndo),
      ioOnly: true,
    );
    if (recordUndo &&
        _domainCatalogUndoBatchDepth == 0 &&
        _hasDomainCatalogStructuralChanges(previous, updated)) {
      _pushDomainCatalogUndo(previous);
    }
    _domainCatalog = updated;
    if (_activeDesignDomainId != null &&
        !updated.domains.any((d) => d.id == _activeDesignDomainId)) {
      _activeDesignDomainId = null;
    }
    _scheduleSearchIndexDomainCatalogSync(updated);
    notifyListeners();
  }

  /// Annule la dernière modification structurelle du catalogue Design / Urbanisme.
  Future<void> undoDomainCatalog() async {
    if (_isSending || _domainCatalogUndoStack.isEmpty) return;
    _requireEditablePage();
    final previous = _domainCatalogUndoStack.removeLast();
    _domainCatalogRedoStack.add(_domainCatalog);
    final restored = _preserveDomainCatalogChats(
      target: previous,
      current: _domainCatalog,
    );
    _domainCatalog = restored;
    if (_activeDesignDomainId != null &&
        !restored.domains.any((d) => d.id == _activeDesignDomainId)) {
      _activeDesignDomainId = null;
    }
    _scheduleSearchIndexDomainCatalogSync(restored);
    notifyListeners();
    await _saveDomainCatalog();
  }

  /// Rétablit la dernière modification annulée du catalogue Design / Urbanisme.
  Future<void> redoDomainCatalog() async {
    if (_isSending || _domainCatalogRedoStack.isEmpty) return;
    _requireEditablePage();
    final next = _domainCatalogRedoStack.removeLast();
    _domainCatalogUndoStack.add(_domainCatalog);
    final restored = _preserveDomainCatalogChats(
      target: next,
      current: _domainCatalog,
    );
    _domainCatalog = restored;
    if (_activeDesignDomainId != null &&
        !restored.domains.any((d) => d.id == _activeDesignDomainId)) {
      _activeDesignDomainId = null;
    }
    _scheduleSearchIndexDomainCatalogSync(restored);
    notifyListeners();
    await _saveDomainCatalog();
  }

  Future<void> _saveDomainCatalog() => _trackSave(
    'domains',
    'Domaines applicatifs',
    () => _domainCatalogStore.save(_domainCatalog),
  );

  void _pushDomainCatalogUndo(DomainCatalog snapshot) {
    _domainCatalogUndoStack.add(snapshot);
    if (_domainCatalogUndoStack.length > 40) {
      _domainCatalogUndoStack.removeAt(0);
    }
    _domainCatalogRedoStack.clear();
  }

  /// Regroupe toutes les mutations du [DomainCatalog] effectuées pendant [action]
  /// (outils IA + patch final) en un seul point Undo/Redo atomique si et
  /// seulement si la structure du catalogue a changé.
  Future<T> _runDomainCatalogUndoBatch<T>(Future<T> Function() action) async {
    if (_domainCatalogUndoBatchDepth == 0) {
      _domainCatalogBatchSnapshot = _domainCatalog;
    }
    _domainCatalogUndoBatchDepth++;
    try {
      return await action();
    } finally {
      _domainCatalogUndoBatchDepth--;
      if (_domainCatalogUndoBatchDepth == 0) {
        final snapshot = _domainCatalogBatchSnapshot;
        _domainCatalogBatchSnapshot = null;
        if (snapshot != null &&
            _hasDomainCatalogStructuralChanges(snapshot, _domainCatalog)) {
          _pushDomainCatalogUndo(snapshot);
          notifyListeners();
        }
      }
    }
  }

  bool _hasDomainCatalogStructuralChanges(
    DomainCatalog before,
    DomainCatalog after,
  ) =>
      _domainCatalogStructuralSignature(before) !=
      _domainCatalogStructuralSignature(after);

  String _domainCatalogStructuralSignature(DomainCatalog catalog) {
    final json = catalog.toJson();
    json.remove('architectureChat');
    json.remove('domainsChat');
    json.remove('sharedValueObjectsChat');
    json.remove('updatedAt');
    final rawDomains = json['domains'];
    if (rawDomains is List) {
      for (final d in rawDomains) {
        if (d is! Map) continue;
        d.remove('systemsServicesChat');
        d.remove('valueObjectsChat');
        final contracts = d['contracts'];
        if (contracts is Map) {
          contracts.remove('catalogChatMessages');
          contracts.remove('chats');
          contracts.remove('domainLayerChats');
          final emptyContracts =
              (contracts['source'] as String? ?? '').isEmpty &&
              (contracts['nodes'] as List? ?? const []).isEmpty &&
              (contracts['removed'] as List? ?? const []).isEmpty &&
              (contracts['details'] as Map? ?? const {}).isEmpty &&
              (contracts['objects'] as Map? ?? const {}).isEmpty &&
              (contracts['domainLayers'] as Map? ?? const {}).isEmpty &&
              (contracts['businessRules'] as Map? ?? const {}).isEmpty;
          if (emptyContracts) d.remove('contracts');
        }
        final uc = d['useCaseOrchestration'];
        if (uc is Map) {
          uc.remove('chatMessages');
          if (uc.isEmpty) d.remove('useCaseOrchestration');
        }
        final inb = d['inboundEndpoints'];
        if (inb is Map) {
          inb.remove('chatMessages');
          final emptyInb =
              (inb['source'] as String? ?? '').isEmpty &&
              (inb['nodes'] as List? ?? const []).isEmpty &&
              (inb['removed'] as List? ?? const []).isEmpty &&
              (inb['details'] as Map? ?? const {}).isEmpty;
          if (emptyInb) d.remove('inboundEndpoints');
        }
        final out = d['outboundMappings'];
        if (out is Map) {
          out.remove('chatMessages');
          final emptyOut =
              (out['source'] as String? ?? '').isEmpty &&
              (out['nodes'] as List? ?? const []).isEmpty &&
              (out['removed'] as List? ?? const []).isEmpty &&
              (out['details'] as Map? ?? const {}).isEmpty;
          if (emptyOut) d.remove('outboundMappings');
        }
        final fe = d['frontendDesign'];
        if (fe is Map) {
          fe.remove('designSystemChat');
          fe.remove('screensChat');
          fe.remove('navigationChat');
          if (fe.isEmpty) d.remove('frontendDesign');
        }
      }
    }
    final rawServices = json['microservices'];
    if (rawServices is List) {
      for (final s in rawServices) {
        if (s is! Map) continue;
        s.remove('capabilitiesChat');
      }
    }
    return jsonEncode(json);
  }

  DomainCatalog _preserveDomainCatalogChats({
    required DomainCatalog target,
    required DomainCatalog current,
  }) {
    final currentDomainsById = <String, FunctionalDomain>{
      for (final d in current.domains) d.id: d,
    };
    final currentServicesById = <String, Microservice>{
      for (final s in current.microservices) s.id: s,
    };
    return target.copyWith(
      architectureChat: current.architectureChat,
      domainsChat: current.domainsChat,
      sharedValueObjectsChat: current.sharedValueObjectsChat,
      domains: [
        for (final domain in target.domains)
          (() {
            final cur = currentDomainsById[domain.id];
            if (cur == null) return domain;
            final nextContracts = domain.contracts == null
                ? (cur.contracts != null &&
                          cur.contracts!.catalogChatMessages.isNotEmpty
                      ? DomainContracts.empty.withCatalogChatMessages(
                          cur.contracts!.catalogChatMessages,
                        )
                      : null)
                : (cur.contracts == null
                      ? domain.contracts
                      : domain.contracts!.withAllChatsFrom(cur.contracts!));
            final nextUc = domain.useCaseOrchestration == null
                ? (cur.useCaseOrchestration != null &&
                          cur.useCaseOrchestration!.chatMessages.isNotEmpty
                      ? UseCaseOrchestrationSpec.empty.copyWith(
                          chatMessages: cur.useCaseOrchestration!.chatMessages,
                        )
                      : null)
                : (cur.useCaseOrchestration == null
                      ? domain.useCaseOrchestration
                      : domain.useCaseOrchestration!.copyWith(
                          chatMessages: cur.useCaseOrchestration!.chatMessages,
                        ));
            final nextInb = domain.inboundEndpoints == null
                ? (cur.inboundEndpoints != null &&
                          cur.inboundEndpoints!.chatMessages.isNotEmpty
                      ? DomainInboundEndpoints.empty.withChatMessages(
                          cur.inboundEndpoints!.chatMessages,
                        )
                      : null)
                : (cur.inboundEndpoints == null
                      ? domain.inboundEndpoints
                      : domain.inboundEndpoints!.withChatMessages(
                          cur.inboundEndpoints!.chatMessages,
                        ));
            final nextOut = domain.outboundMappings == null
                ? (cur.outboundMappings != null &&
                          cur.outboundMappings!.chatMessages.isNotEmpty
                      ? DomainOutboundMappings.empty.withChatMessages(
                          cur.outboundMappings!.chatMessages,
                        )
                      : null)
                : (cur.outboundMappings == null
                      ? domain.outboundMappings
                      : domain.outboundMappings!.withChatMessages(
                          cur.outboundMappings!.chatMessages,
                        ));
            final nextFe = domain.frontendDesign == null
                ? (cur.frontendDesign != null &&
                          (cur.frontendDesign!.designSystemChat.isNotEmpty ||
                              cur.frontendDesign!.screensChat.isNotEmpty ||
                              cur.frontendDesign!.navigationChat.isNotEmpty)
                      ? FrontendDesignSpec.empty.copyWith(
                          designSystemChat:
                              cur.frontendDesign!.designSystemChat,
                          screensChat: cur.frontendDesign!.screensChat,
                          navigationChat: cur.frontendDesign!.navigationChat,
                        )
                      : null)
                : (cur.frontendDesign == null
                      ? domain.frontendDesign
                      : domain.frontendDesign!.copyWith(
                          designSystemChat:
                              cur.frontendDesign!.designSystemChat,
                          screensChat: cur.frontendDesign!.screensChat,
                          navigationChat: cur.frontendDesign!.navigationChat,
                        ));
            return domain.copyWith(
              systemsServicesChat: cur.systemsServicesChat,
              valueObjectsChat: cur.valueObjectsChat,
              contracts: nextContracts,
              useCaseOrchestration: nextUc,
              inboundEndpoints: nextInb,
              outboundMappings: nextOut,
              frontendDesign: nextFe,
            );
          })(),
      ],
      microservices: [
        for (final ms in target.microservices)
          (() {
            final cur = currentServicesById[ms.id];
            if (cur == null) return ms;
            return ms.copyWith(capabilitiesChat: cur.capabilitiesChat);
          })(),
      ],
    );
  }

  String _configurationSnapshot(DomainCatalog catalog, String environmentId) {
    final entries =
        catalog.configurationEntries
            .where((entry) => entry.environmentId == environmentId)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    return jsonEncode([for (final entry in entries) entry.toJson()]);
  }

  /// Réinitialise les sélections de focus UI liées au projet actif.
  void _clearProjectFocusState();

  /// Ferme et réattache l'index hybride lors d'un changement de dossier workspace.
  void _rebindSearchIndexForWorkspace();

  /// Lance une synchronisation incrémentale non bloquante du workspace.
  void _triggerInitialSearchIndexSync();

  /// Planifie la mise à jour incrémentale d'un projet dans l'index hybride.
  void _scheduleSearchIndexProjectSync(SpecForgeProject project);

  /// Planifie la mise à jour incrémentale du catalogue Design dans l'index hybride.
  void _scheduleSearchIndexDomainCatalogSync(DomainCatalog catalog);

  /// Planifie la mise à jour incrémentale du registre ADR dans l'index hybride.
  void _scheduleSearchIndexAdrCatalogSync(AdrCatalog catalog);

  /// Planifie la mise à jour incrémentale du glossaire d'entreprise dans l'index hybride.
  void _scheduleSearchIndexGlossarySync(CompanyGlossary glossary);

  /// Planifie la mise à jour incrémentale du catalogue Run dans l'index hybride.
  void _scheduleSearchIndexRunCatalogSync(RunCatalog catalog);

  /// Exécute une recherche hybride (FTS5 + vecteurs RRF) dans tout le workspace.
  Future<HybridSearchResponse> hybridSearchWorkspace(HybridSearchQuery query);

  /// Recherche les artefacts les plus similaires à une entité ou à un texte libre.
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
  });

  /// Profil métier actif utilisé pour calibrer les questions des chats IA.
  SpecAiChatRole get chatRole => _chatRole;

  /// Niveau d'expertise actif utilisé pour calibrer les questions des chats IA.
  SpecAiChatLevel get chatLevel => _chatLevel;

  /// Prisme actif (`Product` / `Architect` / `Dev` + niveau) transmis aux chats IA.
  SpecForgePrism get prism => _prism;

  /// Résout la lecture seule locale imposée par le rôle dans le menu.
  bool Function()? isActivePageReadOnlyForRole;

  bool get _isPageReadOnly => isActivePageReadOnlyForRole?.call() ?? false;

  bool _refusePageEdit() {
    if (!_isPageReadOnly) return false;
    readOnlyPageRefusals.value++;
    return true;
  }

  void _requireEditablePage() {
    if (_isPageReadOnly) {
      throw StateError('Cette page est en lecture seule pour le rôle actif.');
    }
  }

  /// Met à jour le projet manuellement (avec support Undo/Redo et sauvegarde automatique).
  Future<void> updateProject(
    SpecForgeProject updated, {
    bool recordUndo = true,
  }) async {
    final current = _project;
    if (current == null || current == updated) return;
    _requireEditablePage();
    final guarded = ClosedFeatureGuard.restore(current, updated);
    if (guarded.blocked.isNotEmpty) closedFeatureRefusals.value++;
    updated = guarded.project;
    if (current == updated) return;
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

  /// Renomme un projet du workspace (le projet actif par défaut si [projectId] est omis).
  ///
  /// Retourne `true` si le projet existe et porte désormais [name], ou `false`
  /// si le nom est vide ou le projet introuvable.
  Future<bool> renameProject({
    required String name,
    String? projectId,
    bool recordUndo = true,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    _requireEditablePage();
    final targetId = (projectId != null && projectId.trim().isNotEmpty)
        ? projectId.trim()
        : _project?.id;
    if (targetId == null || targetId.isEmpty) return false;

    final current = _project;
    if (current != null && current.id == targetId) {
      if (current.name == trimmed) return true;
      await updateProject(
        current.copyWith(name: trimmed),
        recordUndo: recordUndo,
      );
      return true;
    }

    final loaded = await _store.loadProject(targetId);
    if (loaded == null) return false;
    if (loaded.name == trimmed) return true;

    final updated = loaded.copyWith(
      name: trimmed,
      updatedAt: DateTime.now().toUtc(),
    );
    await _store.saveProject(updated);
    _workspaceProjectsCache[targetId] = (
      updatedAt: updated.updatedAt,
      project: updated,
    );
    final existingIdx = _recentProjects.indexWhere((s) => s.id == targetId);
    if (existingIdx >= 0) {
      final nextRecent = List<SpecProjectSummary>.from(_recentProjects);
      nextRecent[existingIdx] = _store.summaryForProject(updated);
      nextRecent.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _recentProjects = List<SpecProjectSummary>.unmodifiable(nextRecent);
      notifyListeners();
    } else {
      _recentProjects = await _store.listProjects();
      final validIds = <String>{for (final s in _recentProjects) s.id};
      _workspaceProjectsCache.removeWhere((id, _) => !validIds.contains(id));
      notifyListeners();
    }
    return true;
  }

  void _pushUndo(SpecForgeProject snapshot) {
    _undoStack.add(snapshot);
    if (_undoStack.length > 40) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  Future<void> _persistProject(SpecForgeProject project) async {
    project = _settle(project);
    final gen = ++_saveGeneration;
    _isSavingNotifier.value = true;
    try {
      try {
        await _trackSave(
          'project:${project.id}',
          'Projet « ${project.name} »',
          () => _store.saveProject(project),
          // Le projet ouvert a pu évoluer depuis l'échec.
          retry: () {
            final current = _project;
            return _persistProject(
              current != null && current.id == project.id ? current : project,
            );
          },
        );
        _projectLoadFailure = null;
      } on SpecStorageReadException catch (error) {
        _projectLoadFailure = SpecStorageLoadFailure.fromError(
          error,
          label: 'Projet',
          rootDirectory: _store.rootDirectory,
        );
        notifyListeners();
        rethrow;
      }
      _scheduleSearchIndexProjectSync(project);
      _workspaceProjectsCache[project.id] = (
        updatedAt: project.updatedAt,
        project: project,
      );
      final existingIdx = _recentProjects.indexWhere((s) => s.id == project.id);
      if (existingIdx >= 0) {
        final nextRecent = List<SpecProjectSummary>.from(_recentProjects);
        nextRecent[existingIdx] = _store.summaryForProject(project);
        nextRecent.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        _recentProjects = List<SpecProjectSummary>.unmodifiable(nextRecent);
        notifyListeners();
      } else {
        _recentProjects = await _store.listProjects();
        notifyListeners();
      }
    } finally {
      if (gen == _saveGeneration) {
        _isSavingNotifier.value = false;
      }
    }
  }
}

/// Orchestre l'état du projet actif, l'historique Undo/Redo, la persistance et les échanges IA.
class SpecForgeController extends _SpecForgeControllerBase
    with
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin,
        _SpecForgeSpecChatMixin,
        _SpecForgeUxChatMixin,
        _SpecForgeQaChatMixin,
        _SpecForgeCostChatMixin,
        _SpecForgeProjectMixin,
        _SpecForgePortfolioAuditMixin,
        _SpecForgeSecurityDesignMixin,
        _SpecForgeDesignDomainsMixin,
        _SpecForgeDesignOrchestrationMixin,
        _SpecForgeDesignSystemsMixin,
        _SpecForgeDesignValueObjectsMixin,
        _SpecForgeDesignFrontendMixin,
        _SpecForgeGlossaryMixin,
        _SpecForgeArchitectureAdrMixin,
        _SpecForgeRunTasksMixin,
        _SpecForgeRunRequestsMixin,
        _SpecForgeFeatureClosureMixin,
        _SpecForgeRunRequestsAiMixin,
        _SpecForgeThreeAmigosMixin,
        _SpecForgeWorkshopCollabMixin,
        _SpecForgeAiInspectionMixin,
        _SpecForgeSearchIndexMixin {
  /// Nombre maximal de tentatives automatiques en cas d'exception de parsing ou validation IA.
  static const int maxRecoveryAttempts = 3;

  /// Nombre maximal de tours d'appels d'outils par tentative IA.
  static const int maxToolRounds = 6;

  /// Nombre maximal de tours d'appels d'outils lorsque l'inspection d'un code
  /// source local est active (overview → search → read).
  static const int maxCodebaseToolRounds = 10;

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

  /// Clé de persistance de la largeur de la liste des jeux d'essais QA.
  static const String qaFixturesMasterPanelKey = 'qa.fixtures_master_width';

  /// Clé de persistance de la largeur de la liste des fonctionnalités Gherkin.
  static const String qaGherkinMasterPanelKey = 'qa.gherkin_master_width';

  /// Clé de persistance de la largeur de la liste des suites TDD.
  static const String qaTddMasterPanelKey = 'qa.tdd_master_width';

  /// Clé de persistance de la largeur du panneau liste des ADR.
  static const String adrMasterPanelKey = 'design.adr_master_width';

  /// Clé de persistance de la largeur de la liste des Value Objects.
  static const String valueObjectsMasterPanelKey =
      'design.value_objects_master_width';

  /// Clé de persistance de la largeur du panneau liste des domaines applicatifs.
  static const String domainManagementMasterPanelKey =
      'design.domain_management_master_width';

  /// Clé de persistance de la largeur du panneau liste des Bounded Contexts.
  static const String boundedContextsMasterPanelKey =
      'design.bounded_contexts_master_width';

  /// Clé de persistance de la largeur du panneau Chat Layout & Vue IA du Plan.
  static const String planAiChatPanelKey = 'design.plan_ai_chat_width';

  /// Clé de persistance de la largeur de l'inspecteur latéral du Plan.
  static const String planInspectorPanelKey = 'design.plan_inspector_width';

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

  /// Crée un contrôleur avec workspace, stores, service IA et registre d'outils injectables.
  SpecForgeController({
    super.store,
    super.glossaryStore,
    super.glossaryGovernanceStore,
    super.modelDictionaryStore,
    super.domainCatalogStore,
    super.enterpriseRateCardStore,
    super.adrCatalogStore,
    super.runCatalogStore,
    super.buildBacklogStore,
    super.localCodebaseLinksStore,
    super.reverseImportHistoryStore,
    super.localWorkshopCollabStore,
    super.workspaceStore,
    super.aiService,
    super.toolRegistry,
    super.embeddingProvider,
    super.useInMemorySearchIndex,
    super.enableAutoSearchIndex,
    super.initialAiProvider,
    super.initialChatRole,
    super.initialChatLevel,
    super.initialAiProviderSettings,
    super.initialPrism,
    super.initialSpeedMode,
    super.initialQuestioningLevel,
  });
}
