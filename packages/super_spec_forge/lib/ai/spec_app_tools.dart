/// Registre des outils IA métier et de diagnostic pour `super_spec_forge` ([SpecForgeToolRegistry]).
///
/// Réutilise les contrats [VibeAppToolRegistry], [VibeToolDeclaration],
/// [VibeToolCall] et [VibeToolResult] de `super_container_layout`.
library;

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/architecture_decision_record.dart';
import '../models/architecture_plan_graph.dart';
import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/collab/workshop_collab_session.dart';
import '../models/company_glossary.dart';
import '../models/cost/cost_coherence_issue.dart';
import '../models/cost/cost_forge_spec.dart';
import '../models/cost/cost_forge_stage.dart';
import '../models/cost/cost_run_item_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/enterprise_rate_card.dart';
import '../models/event_storming_spec.dart';
import '../models/glossary_governance.dart';
import '../models/hybrid_search_models.dart';
import '../models/project_search_filters.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../models/spec_origin_baseline.dart';
import '../models/system_capability.dart';
import '../models/value_object_spec.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_coherence_issue.dart';
import '../models/qa/qa_forge_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/run/codebase_source_root.dart';
import '../models/run/run_recurring_task.dart';
import '../models/ux/ux_coherence_issue.dart';
import '../models/ux/ux_forge_stage.dart';
import '../models/ux/ux_screen_spec.dart';
import '../services/cost_auto_seeder.dart';
import '../services/cost_calculator.dart';
import '../services/cost_coherence_analyzer.dart';
import '../services/cost_project_aggregator.dart';
import '../services/exporters/event_storming_dsl_codec.dart';
import '../services/feature_object_sync_engine.dart';
import '../services/qa_test_report_importer.dart';
import '../services/reverse_import_approval_controller.dart';
import '../services/reverse_import_history_store.dart';
import '../services/spec_coherence_analyzer.dart';
import '../services/spec_project_store.dart';
import '../services/spec_schema_dsl_bridge.dart';
import '../services/ux_project_aggregator.dart';
import 'brief_documents_tools.dart';
import 'codebase_read_tools.dart';
import 'design_architecture_tools.dart';
import 'design_backend_crud_tools.dart';
import 'project_search_tools.dart';
import 'reverse_automation_tools.dart';
import 'run_requests_tools.dart';

export 'design_architecture_tools.dart' show ContextMapFocusSnapshot;
export 'run_requests_tools.dart' show RunRequestsToolActions;

part 'spec_app_tools/adr_tools.dart';
part 'spec_app_tools/cost_tools.dart';
part 'spec_app_tools/design_tools.dart';
part 'spec_app_tools/qa_tools.dart';
part 'spec_app_tools/spec_catalog_queries.dart';
part 'spec_app_tools/spec_tools.dart';
part 'spec_app_tools/tool_guide.dart';
part 'spec_app_tools/tool_helpers.dart';
part 'spec_app_tools/tool_summaries.dart';
part 'spec_app_tools/ux_tools.dart';
part 'spec_app_tools/workspace_tools.dart';

/// Cible un objet métier et, au besoin, un de ses attributs.
typedef FocusSelectionCallback = void Function({
  String? objectId,
  List<String> attributePath,
});

/// Cible un élément de l’atelier UX.
typedef FocusUxItemCallback = void Function({
  UxForgeStage? stage,
  String? journeyId,
  String? routeId,
  String? screenId,
  String? documentId,
  UxLayoutZoneName? zone,
});

/// Cible un élément de l’atelier QA.
typedef FocusQaItemCallback = void Function({
  QaForgeStage? stage,
  String? fixtureId,
  String? featureId,
  String? scenarioId,
  String? tddSuiteId,
});

/// Cible un élément de l’atelier Coûts.
typedef FocusCostItemCallback = void Function({
  CostForgeStage? stage,
  String? profileId,
  String? wbsItemId,
  String? runItemId,
  String? riskItemId,
});

/// Cible une fiche ADR et règle les filtres de son atelier.
typedef FocusAdrCallback = void Function({
  String? adrId,
  AdrScope? scope,
  bool updateScope,
  String? domainId,
  bool updateDomainId,
  AdrKind? kind,
  bool updateKind,
  AdrStatus? status,
  bool updateStatus,
  AdrCategory? category,
  bool updateCategory,
});

/// Cible un élément de la Context Map et règle ses filtres.
typedef FocusContextMapCallback = void Function({
  String? stageName,
  String? domainId,
  bool updateDomainId,
  String? boundedContextId,
  bool updateBoundedContextId,
  CapabilityStrategicType? strategicType,
  bool updateStrategicType,
  String? searchQuery,
  bool updateSearchQuery,
});

/// Renomme un projet du workspace et rend compte du résultat.
typedef RenameWorkspaceProjectCallback =
    Future<
      ({bool renamed, String previousName, String newName, String projectId})
    >
    Function({String? projectId, required String newName});

/// Recherche les artefacts similaires dans l’index hybride.
typedef FindSimilarWorkspaceItemsCallback =
    Future<HybridSearchResponse> Function({
      HybridEntityKind? entityKind,
      String? entityId,
      String? code,
      String? projectId,
      String? text,
      Set<String> scopes,
      Set<HybridEntityKind> targetEntityKinds,
      Set<String> projectIds,
      Set<String> domainIds,
      int limit,
      double minScore,
    });

/// Instantané immuable de la sélection et des filtres actifs dans l'atelier ADR.
@immutable
class AdrFocusSnapshot {
  /// Construit un instantané du scope actif de l'atelier ADR.
  const AdrFocusSnapshot({
    this.focusedAdrId,
    this.activeScopeFilter,
    this.focusedDomainId,
    this.activeKindFilter,
    this.activeStatusFilter,
    this.activeCategoryFilter,
    this.activeSearchQuery = '',
  });

  /// Identifiant de la fiche ADR actuellement sélectionnée.
  final String? focusedAdrId;

  /// Filtre de portée actif dans l'atelier (`null` = tous les scopes).
  final AdrScope? activeScopeFilter;

  /// Identifiant du domaine ciblé lorsque le filtre Domaine est actif.
  final String? focusedDomainId;

  /// Filtre de nature actif (`functional` ou `build`, `null` = toutes).
  final AdrKind? activeKindFilter;

  /// Filtre de statut actif (`null` = tous).
  final AdrStatus? activeStatusFilter;

  /// Filtre de catégorie actif (`null` = toutes).
  final AdrCategory? activeCategoryFilter;

  /// Requête de recherche plein texte active dans la barre de filtre.
  final String activeSearchQuery;
}

/// Construit et documente les outils exposés aux agents IA de `super_spec_forge`.
abstract final class SpecForgeToolRegistry {
  /// Ensemble des outils dédiés à la gouvernance des ADR (disponibles même sans projet Spec actif).
  static const Set<String> adrToolNames = <String>{'inspect_adr', 'focus_adr'};

  /// Ensemble des outils dédiés à la recherche, l'exploration multi-projets et
  /// le pilotage de la page « Recherche de projet » (disponibles même sans projet Spec actif).
  static const Set<String> projectSearchToolNames = <String>{
    'list_workspace_projects',
    'search_across_projects',
    'inspect_workspace_project',
    'apply_project_search_filters',
    'open_workspace_project',
    'rename_workspace_project',
  };

  /// Ensemble des outils de recherche hybride (SQLite FTS5 + vecteurs sémantiques)
  /// et de détection d'artefacts similaires dans le workspace SpecForge
  /// (lecture seule, disponibles même sans projet Spec actif).
  static const Set<String> hybridSearchToolNames = <String>{
    'semantic_search_workspace',
    'find_similar_workspace_items',
  };

  /// Ensemble des outils d'inspection du catalogue Design Systèmes, Services &
  /// Capabilities (disponibles même sans projet Spec actif).
  static const Set<String> systemsCapabilitiesToolNames = <String>{
    'list_domain_systems_and_capabilities',
    'inspect_system_capabilities',
  };

  /// Ensemble des outils d'introspection en lecture/audit de la cartographie
  /// Business Capabilities, Context Map DDD & Modèle C4 (disponibles sans projet Spec actif).
  static const Set<String> contextMapReadToolNames = <String>{
    'list_business_capabilities',
    'get_context_map_overview',
    'inspect_bounded_context',
    'get_c4_architecture',
    'get_interactive_plan_graph',
    'run_context_map_coherence_audit',
  };

  /// Ensemble complet des outils de l'atelier Urbanisation & Context Map
  /// (lecture/audit + synchronisation déterministe + pilotage UI).
  static const Set<String> contextMapWorkshopToolNames = <String>{
    ...contextMapReadToolNames,
    'sync_context_map_from_catalog',
    'focus_context_map_item',
  };

  /// Ensemble des outils d'introspection fine de l'espace Design & Build
  /// (Value Objects, Couche Domain, Use Cases/Sagas/Cartographie, Endpoints,
  /// Outbound ACL, Frontend Design, audit navigation Frontend, Stacks &
  /// Environnements, Catalogue Contrats, Itérations et Items Build).
  static const Set<String> designDeepReadToolNames = <String>{
    'list_value_objects',
    'inspect_domain_layer',
    'list_design_use_cases',
    'list_design_endpoints',
    'list_design_outbound_mappings',
    'get_frontend_design_overview',
    'run_frontend_navigation_audit',
    'list_tech_stacks_and_environments',
    'inspect_domain_contracts_catalog',
    'list_domain_iterations',
    'list_build_design_items',
  };

  /// Ensemble des outils transverses en lecture seule du workspace
  /// (Glossaire d'entreprise & gouvernance, préférences/règles de modélisation,
  /// sessions collaboratives Party Mode / Three Amigos & User Stories).
  static const Set<String> workspaceGovernanceReadToolNames = <String>{
    'get_company_glossary',
    'get_modeling_preferences_and_rules',
    'list_collab_sessions_and_stories',
  };

  /// Ensemble unifié d'introspection applicative en lecture seule (Design
  /// profond + gouvernance & sessions du workspace).
  static const Set<String> appBrowseReadToolNames = <String>{
    ...designDeepReadToolNames,
    ...workspaceGovernanceReadToolNames,
  };

  /// Ensemble des outils d'inspection Run (tâches récurrentes & demandes).
  static const Set<String> runToolNames = <String>{
    'list_run_tasks',
    'inspect_run_task',
    'list_run_requests',
    'inspect_run_request',
  };

  /// Ensemble des outils de pilotage UI et d'actions dédiés uniquement aux demandes Run.
  static const Set<String> runRequestActionToolNames =
      RunRequestsToolExecutor.actionToolNames;

  /// Ensemble complet des outils demandes Run (lecture + pilotage UI + actions).
  static const Set<String> runRequestAllToolNames =
      RunRequestsToolExecutor.allRequestToolNames;

  /// Ensemble des 5 outils d'inspection fichiers en lecture seule d'un code source local.
  static const Set<String> codebaseFileToolNames =
      CodebaseReadToolExecutor.fileToolNames;

  /// Ensemble des 2 outils Git en lecture seule sur un dépôt local attaché.
  static const Set<String> codebaseGitToolNames =
      CodebaseReadToolExecutor.gitToolNames;

  /// Ensemble complet des 7 outils lecture seule de code source local.
  static const Set<String> codebaseReadToolNames =
      CodebaseReadToolExecutor.allToolNames;

  /// Outils lecture seule d'automatisation Reverse Spec, Reverse Design Backend & Modération.
  static const Set<String> reverseAutomationReadOnlyToolNames =
      ReverseAutomationToolExecutor.readOnlyToolNames;

  /// Outils renvoyant des consignes d'audit complètes en parties Markdown.
  static const Set<String> reversePromptToolNames = <String>{
    'prepare_reverse_spec_audit',
    'prepare_reverse_design_backend_audit',
    'prepare_reverse_design_front_audit',
  };

  /// Outils d'écriture d'automatisation Reverse Spec, Reverse Design Backend & Modération.
  static const Set<String> reverseAutomationMutatingToolNames =
      ReverseAutomationToolExecutor.mutatingToolNames;

  /// Ensemble complet des outils d'automatisation Reverse Spec, Backend & Modération.
  static const Set<String> reverseAutomationToolNames =
      ReverseAutomationToolExecutor.allToolNames;

  /// Outils CRUD directs sur les 5 volets Backend Design.
  static const Set<String> designBackendCrudOnlyToolNames =
      DesignBackendCrudToolExecutor.backendCrudToolNames;

  /// Outil CRUD sur les règles de gestion Spec (`RG-xxx`).
  static const Set<String> specRuleCrudToolNames =
      DesignBackendCrudToolExecutor.specRuleCrudToolNames;

  /// Ensemble complet des outils CRUD directs Design Backend & Règles métier.
  static const Set<String> designBackendCrudToolNames =
      DesignBackendCrudToolExecutor.allToolNames;

  /// Ensemble des 3 outils lecture seule d'exploration économique des documents
  /// de brief du projet (`list_brief_documents`, `search_brief_documents`,
  /// `read_brief_document`).
  static const Set<String> briefDocumentToolNames =
      BriefDocumentsToolExecutor.toolNames;

  /// Ensemble des outils du wizard de spécification métier.
  static const Set<String> specToolNames = <String>{
    ...briefDocumentToolNames,
    ...appBrowseReadToolNames,
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'get_impact_analysis',
    'inspect_business_object',
    'list_sibling_features_business_objects',
    'list_design_domain_models',
    'list_domain_systems_and_capabilities',
    'inspect_system_capabilities',
    'list_business_capabilities',
    'get_context_map_overview',
    'get_interactive_plan_graph',
    'inspect_bounded_context',
    'inspect_adr',
    'get_example_mapping',
    'get_business_rules',
    'get_project_audit_report',
    'get_debug_entries',
    'run_coherence_audit',
    'validate_yaml_light_schema',
    'extract_array_to_business_object',
    'focus_stage_or_object',
    'filter_business_objects',
    'rename_workspace_project',
  };

  /// Ensemble des 4 outils dédiés au volet de conception UX.
  static const Set<String> uxToolNames = <String>{
    'get_ux_overview',
    'inspect_ux_screen',
    'run_ux_coherence_audit',
    'focus_ux_item',
  };

  /// Ensemble recommandé d'outils pour les 4 agents du wizard UX (outils UX + introspection Spec/Design en lecture/audit).
  static const Set<String> uxStageToolNames = <String>{
    ...briefDocumentToolNames,
    ...appBrowseReadToolNames,
    'get_ux_overview',
    'inspect_ux_screen',
    'run_ux_coherence_audit',
    'focus_ux_item',
    'list_business_capabilities',
    'get_context_map_overview',
    'get_interactive_plan_graph',
    'inspect_adr',
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'inspect_business_object',
    'list_sibling_features_business_objects',
    'list_design_domain_models',
    'list_domain_systems_and_capabilities',
    'inspect_system_capabilities',
    'get_business_rules',
    'get_project_audit_report',
    'run_coherence_audit',
    'get_debug_entries',
    'rename_workspace_project',
  };

  /// Ensemble des 4 outils dédiés au volet QA BDD/Gherkin & TDD.
  static const Set<String> qaToolNames = <String>{
    'get_qa_overview',
    'inspect_qa_artifact',
    'run_qa_coherence_audit',
    'focus_qa_item',
  };

  /// Ensemble recommandé d'outils pour les 4 agents du wizard QA (outils QA + introspection UX, Design & Spec en lecture/audit).
  static const Set<String> qaStageToolNames = <String>{
    ...briefDocumentToolNames,
    ...appBrowseReadToolNames,
    'get_qa_overview',
    'inspect_qa_artifact',
    'run_qa_coherence_audit',
    'focus_qa_item',
    'get_ux_overview',
    'inspect_ux_screen',
    'run_ux_coherence_audit',
    'inspect_adr',
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'inspect_business_object',
    'list_sibling_features_business_objects',
    'list_design_domain_models',
    'list_domain_systems_and_capabilities',
    'inspect_system_capabilities',
    'get_example_mapping',
    'get_business_rules',
    'get_project_audit_report',
    'run_coherence_audit',
    'get_debug_entries',
    'rename_workspace_project',
  };

  /// Ensemble des 7 outils dédiés au volet FinOps & Chiffrage.
  static const Set<String> costToolNames = <String>{
    'get_cost_overview',
    'inspect_cost_item',
    'run_cost_coherence_audit',
    'seed_cost_from_project',
    'simulate_cost_scenario',
    'get_enterprise_rate_card',
    'focus_cost_item',
  };

  /// Ensemble recommandé d'outils pour les 4 agents du wizard FinOps & Chiffrage (outils Coûts + introspection Spec/UX/QA/Design en lecture/audit).
  static const Set<String> costStageToolNames = <String>{
    ...briefDocumentToolNames,
    ...appBrowseReadToolNames,
    'get_cost_overview',
    'inspect_cost_item',
    'run_cost_coherence_audit',
    'seed_cost_from_project',
    'simulate_cost_scenario',
    'get_enterprise_rate_card',
    'focus_cost_item',
    'get_impact_analysis',
    'list_business_capabilities',
    'get_context_map_overview',
    'get_interactive_plan_graph',
    'inspect_adr',
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'inspect_business_object',
    'list_sibling_features_business_objects',
    'list_design_domain_models',
    'list_domain_systems_and_capabilities',
    'inspect_system_capabilities',
    'get_example_mapping',
    'get_business_rules',
    'get_project_audit_report',
    'get_ux_overview',
    'inspect_ux_screen',
    'get_qa_overview',
    'inspect_qa_artifact',
    'run_coherence_audit',
    'get_debug_entries',
    'rename_workspace_project',
  };

  /// Guide succinct injecté dans le guide statique des agents, restreint aux
  /// outils [toolNames] lorsqu'il est fourni (numérotation recalculée).
  static String toolsGuide({Set<String>? toolNames}) {
    final lines = [
      for (final (name, role) in _toolGuideLines)
        if (toolNames == null || toolNames.contains(name)) '`$name` : $role',
    ];
    return [
      'OUTILS D\'INTROSPECTION, VALIDATION ET ACTION DISPONIBLES :',
      for (var i = 0; i < lines.length; i++) '${i + 1}. ${lines[i]}',
      'Utilise ces outils à bon escient avant de conclure lorsque tu as besoin de vérifier des détails, valider un schéma ou auditer la cohérence.',
    ].join('\n');
  }

  /// Déclarations statiques des outils (Spec, UX, QA et FinOps/Coûts) exposés au modèle Gemini.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    ..._specToolDeclarations,
    ..._uxToolDeclarations,
    ..._qaToolDeclarations,
    ..._costToolDeclarations,
    ..._adrToolDeclarations,
    ..._workspaceToolDeclarations,
    ..._architectureToolDeclarations,
    ...RunRequestsToolExecutor.declarations,
    ..._designToolDeclarations,
    ...BriefDocumentsToolExecutor.declarations,
    ...CodebaseReadToolExecutor.declarations,
    ...ReverseAutomationToolExecutor.declarations,
    ...DesignBackendCrudToolExecutor.declarations,
  ];

  /// Construit un [VibeAppToolRegistry] connecté au projet courant et aux callbacks de mutation/navigation.
  ///
  /// [toolNames] restreint les outils enregistrés ; lorsqu'il est omis, les
  /// outils UX, QA et/ou Coûts sont activés dès que [includeUxTools],
  /// [includeQaTools] ou [includeCostTools] vaut `true` ou qu'un callback
  /// correspondant est fourni.
  static VibeAppToolRegistry build({
    required SpecForgeProject? Function() readProject,
    Future<void> Function(SpecForgeProject updated)? onUpdateProject,
    Future<void> Function(SpecForgeStage stage)? onNavigateStage,
    void Function(String? objectId)? onFocusObject,
    FocusSelectionCallback? onFocusSelection,
    void Function(String? flowId)? onFocusEventStormFlow,
    void Function(String? storyId)? onFocusExampleStory,
    void Function(String query)? onFilterBusinessObjects,
    CompanyGlossary Function()? readCompanyGlossary,
    GlossaryGovernanceCatalog Function()? readGlossaryGovernance,
    DomainCatalog Function()? readDomainCatalog,
    BusinessObjectModelPreferences Function()? readModelPreferences,
    EnterpriseRateCard? Function()? readEnterpriseRateCard,
    List<UxCoherenceIssue> Function(SpecForgeProject project)?
    onRunUxCoherenceAudit,
    FocusUxItemCallback? onFocusUxItem,
    List<QaCoherenceIssue> Function(SpecForgeProject project)?
    onRunQaCoherenceAudit,
    FocusQaItemCallback? onFocusQaItem,
    List<CostCoherenceIssue> Function(SpecForgeProject project)?
    onRunCostCoherenceAudit,
    FocusCostItemCallback? onFocusCostItem,
    AdrCatalog Function()? readAdrCatalog,
    AdrFocusSnapshot Function()? readAdrFocus,
    FocusAdrCallback? onFocusAdr,
    List<SpecProjectSummary> Function()? readWorkspaceProjects,
    Future<SpecForgeProject?> Function(String projectId)?
    onLoadWorkspaceProject,
    ProjectSearchFilterState Function()? readProjectSearchFilters,
    void Function(ProjectSearchFilterState next)? onApplyProjectSearchFilters,
    Future<bool> Function(String projectId, {String destination})?
    onOpenWorkspaceProject,
    RenameWorkspaceProjectCallback? onRenameWorkspaceProject,
    Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
    ContextMapFocusSnapshot Function()? readContextMapFocus,
    ArchitecturePlanViewSnapshot? Function()? readArchitecturePlanSnapshot,
    FocusContextMapCallback? onFocusContextMap,
    RunCatalog Function()? readRunCatalog,
    RunCatalog Function()? readBuildCatalog,
    List<WorkshopCollabSessionIndexEntry> Function()? readWorkshopCollabIndex,
    Map<String, WorkshopCollabSession> Function()? readWorkshopCollabCache,
    RunRequestsToolActions? runRequestsActions,
    String? Function()? readActiveDesignDomainId,
    Future<void> Function(String domainId, DomainContracts updated)?
    onUpdateDomainContracts,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
    DateTime Function()? readNow,
    Set<String>? toolNames,
    bool? includeUxTools,
    bool? includeQaTools,
    bool? includeCostTools,
    bool? includeAdrTools,
    bool? includeProjectSearchTools,
    bool? includeHybridSearchTools,
    bool? includeContextMapTools,
    bool? includeDesignDeepTools,
    bool? includeRunTools,
    bool? includeRunRequestActionTools,
    bool? includeCodebaseTools,
    bool? includeReverseAutomationTools,
    bool? includeDesignBackendCrudTools,
    ReverseImportHistory Function()? readReverseImportHistory,
    Future<void> Function(SavedReverseImportEntry entry)? onRecordReverseImport,
    Future<SpecForgeProject> Function(SpecForgeProject imported)?
    onImportReverseSpecProject,
    Future<DomainCatalog> Function(DomainCatalog updated)?
    onImportReverseSpecDesignCatalog,
    ReverseImportApprovalController? reverseImportApprovals,
    void Function(String domainId)? onSelectActiveDesignDomain,
    void Function(String domainId, String? serviceId)?
    onSelectActiveDesignBackendService,
    Future<void> Function({
      required ReverseSpecArtifactKind kind,
      required String artifactId,
      required ReverseSpecModerationStatus status,
      String? reviewerNote,
      String? featureId,
    })?
    onModerateProjectArtifact,
    Future<void> Function(
      Set<ReverseSpecArtifactKind> kinds, {
      bool allFeatures,
    })?
    onApproveAllProjectArtifacts,
    Future<void> Function(
      Set<ReverseSpecArtifactKind> kinds, {
      bool allFeatures,
    })?
    onClearApprovedProjectArtifacts,
    Future<void> Function({
      required ReverseSpecArtifactKind kind,
      required String artifactId,
      String? featureId,
    })?
    onDismissProjectArtifact,
    Future<void> Function({
      required ReverseSpecArtifactKind kind,
      required String artifactId,
      required ReverseSpecModerationStatus status,
      String? reviewerNote,
    })?
    onModerateDesignArtifact,
    Future<void> Function(Set<ReverseSpecArtifactKind> kinds)?
    onApproveAllDesignArtifacts,
    Future<void> Function(Set<ReverseSpecArtifactKind> kinds)?
    onClearApprovedDesignArtifacts,
    Future<void> Function({
      required ReverseSpecArtifactKind kind,
      required String artifactId,
    })?
    onDismissDesignArtifact,
    Future<HybridSearchResponse> Function(HybridSearchQuery query)?
    onHybridSearchWorkspace,
    FindSimilarWorkspaceItemsCallback? onFindSimilarWorkspaceItems,
    bool Function(SpecCoherenceIssue issue)? coherenceIssueFilter,
  }) {
    final handlers = <String, VibeToolHandler>{
      ..._specToolHandlers(
        readProject: readProject,
        onUpdateProject: onUpdateProject,
        onNavigateStage: onNavigateStage,
        onFocusObject: onFocusObject,
        onFocusSelection: onFocusSelection,
        onFocusEventStormFlow: onFocusEventStormFlow,
        onFocusExampleStory: onFocusExampleStory,
        onFilterBusinessObjects: onFilterBusinessObjects,
        readCompanyGlossary: readCompanyGlossary,
        readGlossaryGovernance: readGlossaryGovernance,
        readDomainCatalog: readDomainCatalog,
        readModelPreferences: readModelPreferences,
        coherenceIssueFilter: coherenceIssueFilter,
      ),
      ..._uxToolHandlers(
        readProject: readProject,
        onRunUxCoherenceAudit: onRunUxCoherenceAudit,
        onFocusUxItem: onFocusUxItem,
      ),
      ..._qaToolHandlers(
        readProject: readProject,
        onRunQaCoherenceAudit: onRunQaCoherenceAudit,
        onFocusQaItem: onFocusQaItem,
      ),
      ..._costToolHandlers(
        readProject: readProject,
        onUpdateProject: onUpdateProject,
        readEnterpriseRateCard: readEnterpriseRateCard,
        onRunCostCoherenceAudit: onRunCostCoherenceAudit,
        onFocusCostItem: onFocusCostItem,
      ),
      ..._adrToolHandlers(
        readDomainCatalog: readDomainCatalog,
        readAdrCatalog: readAdrCatalog,
        readAdrFocus: readAdrFocus,
        onFocusAdr: onFocusAdr,
      ),
      ..._workspaceToolHandlers(
        readProject: readProject,
        onUpdateProject: onUpdateProject,
        readDomainCatalog: readDomainCatalog,
        readWorkspaceProjects: readWorkspaceProjects,
        onLoadWorkspaceProject: onLoadWorkspaceProject,
        readProjectSearchFilters: readProjectSearchFilters,
        onApplyProjectSearchFilters: onApplyProjectSearchFilters,
        onOpenWorkspaceProject: onOpenWorkspaceProject,
        onRenameWorkspaceProject: onRenameWorkspaceProject,
        readNow: readNow,
        onHybridSearchWorkspace: onHybridSearchWorkspace,
        onFindSimilarWorkspaceItems: onFindSimilarWorkspaceItems,
      ),
      ..._designToolHandlers(
        readProject: readProject,
        readCompanyGlossary: readCompanyGlossary,
        readGlossaryGovernance: readGlossaryGovernance,
        readDomainCatalog: readDomainCatalog,
        readModelPreferences: readModelPreferences,
        readAdrCatalog: readAdrCatalog,
        onUpdateDomainCatalog: onUpdateDomainCatalog,
        readContextMapFocus: readContextMapFocus,
        readArchitecturePlanSnapshot: readArchitecturePlanSnapshot,
        onFocusContextMap: onFocusContextMap,
        readRunCatalog: readRunCatalog,
        readBuildCatalog: readBuildCatalog,
        readWorkshopCollabIndex: readWorkshopCollabIndex,
        readWorkshopCollabCache: readWorkshopCollabCache,
        readActiveDesignDomainId: readActiveDesignDomainId,
        onUpdateDomainContracts: onUpdateDomainContracts,
      ),
      if (runRequestsActions != null)
        ...RunRequestsToolExecutor.buildExecutors(
          actions: runRequestsActions,
          readDomainCatalog: () =>
              readDomainCatalog?.call() ?? DomainCatalog.empty,
          readAdrCatalog: () => readAdrCatalog?.call() ?? AdrCatalog.empty,
        )
      else
        for (final name in RunRequestsToolExecutor.actionToolNames)
          name: (call) async => VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Outil Demandes Run indisponible hors de l’atelier Demandes & Triage Run.',
          ),
      ...BriefDocumentsToolExecutor.buildExecutors(
        readProject: readProject,
        hybridSearch: onHybridSearchWorkspace,
      ),
      ...CodebaseReadToolExecutor.buildExecutors(roots: codebaseRoots),
    };

    ReverseAutomationToolExecutor.register(
      handlers,
      readProject: readProject,
      readWorkspaceProjects: readWorkspaceProjects,
      onLoadWorkspaceProject: onLoadWorkspaceProject,
      readDomainCatalog: readDomainCatalog ?? () => DomainCatalog.empty,
      readCompanyGlossary: readCompanyGlossary,
      readReverseImportHistory: readReverseImportHistory,
      onRecordReverseImport: onRecordReverseImport,
      onImportReverseSpecProject: onImportReverseSpecProject,
      onImportReverseSpecDesignCatalog: onImportReverseSpecDesignCatalog,
      reverseImportApprovals: reverseImportApprovals,
      onUpdateDomainCatalog: onUpdateDomainCatalog,
      readActiveDesignDomainId: readActiveDesignDomainId,
      onSelectActiveDesignDomain: onSelectActiveDesignDomain,
      onSelectActiveDesignBackendService: onSelectActiveDesignBackendService,
      onModerateProjectArtifact: onModerateProjectArtifact,
      onApproveAllProjectArtifacts: onApproveAllProjectArtifacts,
      onClearApprovedProjectArtifacts: onClearApprovedProjectArtifacts,
      onDismissProjectArtifact: onDismissProjectArtifact,
      onModerateDesignArtifact: onModerateDesignArtifact,
      onApproveAllDesignArtifacts: onApproveAllDesignArtifacts,
      onClearApprovedDesignArtifacts: onClearApprovedDesignArtifacts,
      onDismissDesignArtifact: onDismissDesignArtifact,
    );

    DesignBackendCrudToolExecutor.register(
      handlers,
      readProject: readProject,
      onUpdateProject: onUpdateProject,
      readDomainCatalog: readDomainCatalog ?? () => DomainCatalog.empty,
      onUpdateDomainCatalog: onUpdateDomainCatalog,
      readActiveDesignDomainId: readActiveDesignDomainId,
      readGlossaryGovernance: readGlossaryGovernance,
      readReverseImportHistory: readReverseImportHistory,
    );

    final enableUx =
        includeUxTools ??
        (onRunUxCoherenceAudit != null || onFocusUxItem != null);
    final enableQa =
        includeQaTools ??
        (onRunQaCoherenceAudit != null || onFocusQaItem != null);
    final enableCost =
        includeCostTools ??
        (onRunCostCoherenceAudit != null || onFocusCostItem != null);
    final enableAdr =
        includeAdrTools ??
        (readAdrCatalog != null || readAdrFocus != null || onFocusAdr != null);
    final enableProjectSearch =
        includeProjectSearchTools ??
        (readWorkspaceProjects != null ||
            onApplyProjectSearchFilters != null ||
            onOpenWorkspaceProject != null);
    final enableHybridSearch =
        includeHybridSearchTools ??
        (onHybridSearchWorkspace != null ||
            onFindSimilarWorkspaceItems != null);
    final enableContextMap =
        includeContextMapTools ??
        (readContextMapFocus != null ||
            onFocusContextMap != null ||
            onUpdateDomainCatalog != null);
    final enableDesignDeep =
        includeDesignDeepTools ?? (readDomainCatalog != null);
    final enableRun = includeRunTools ?? (readRunCatalog != null);
    final enableRunRequestActions =
        includeRunRequestActionTools ?? (runRequestsActions != null);
    final enableCodebase =
        includeCodebaseTools ?? codebaseRoots.any((r) => r.existsOnDisk);
    final hasGitRoot = codebaseRoots.any((r) => r.existsOnDisk && r.isGitRepo);
    final enableReverseAutomation = includeReverseAutomationTools ?? false;
    final enableDesignBackendCrud = includeDesignBackendCrudTools ?? false;
    final effectiveNames =
        toolNames ??
        <String>{
          ...specToolNames,
          ...workspaceGovernanceReadToolNames,
          if (enableUx) ...uxToolNames,
          if (enableQa) ...qaToolNames,
          if (enableCost) ...costToolNames,
          if (enableAdr) ...adrToolNames,
          if (enableProjectSearch) ...projectSearchToolNames,
          if (enableHybridSearch) ...hybridSearchToolNames,
          if (enableContextMap) ...contextMapWorkshopToolNames,
          if (enableDesignDeep) ...designDeepReadToolNames,
          if (enableRun) ...runToolNames,
          if (enableRunRequestActions) ...runRequestActionToolNames,
          if (enableCodebase) ...codebaseFileToolNames,
          if (enableCodebase && hasGitRoot) ...codebaseGitToolNames,
          if (enableReverseAutomation) ...reverseAutomationToolNames,
          if (enableDesignBackendCrud) ...designBackendCrudToolNames,
        };

    return VibeAppToolRegistry([
      for (final decl in declarations)
        if (effectiveNames.contains(decl.name))
          VibeRegisteredTool(declaration: decl, handler: handlers[decl.name]!),
    ]);
  }

  /// Formate un résumé concis pour l'affichage dans [VibeToolTrace] côté chat.
  static String summarizeResult(VibeToolCall call, VibeToolResult result) =>
      _summarizeToolResult(call, result);

  /// Calcule via [CostCalculator] un résumé financier JSON complet ([CostForgeSpec])
  /// couvrant les lots Build (MVP, V1, Cible, Total) avec ventilation par discipline, le Run 1/3/5 ans, les risques EMV et le TCO 1/3/5 ans.
  static Map<String, Object?> buildCostSummaryJson(CostForgeSpec cost) {
    final calc = CostCalculator.compute(cost);
    return <String, Object?>{
      'currency': calc.currency.code,
      'mvpLot': _lotSummaryToJson(calc.mvpLot),
      'v1Lot': _lotSummaryToJson(calc.v1Lot),
      'fullLot': _lotSummaryToJson(calc.fullLot),
      'allLot': _lotSummaryToJson(calc.allLot),
      'monthlyRunYear1': _round2(calc.monthlyRunYear1),
      'yearlyRunYear1': _round2(calc.yearlyRunYear1),
      'yearlyRunYear2': _round2(calc.yearlyRunYear2),
      'yearlyRunYear3': _round2(calc.yearlyRunYear3),
      'cumulativeRun3Years': _round2(calc.cumulativeRun3Years),
      'cumulativeRun5Years': _round2(calc.cumulativeRun5Years),
      'riskEmvDays': _round2(calc.riskEmvDays),
      'riskEmvCost': _round2(calc.riskEmvCost),
      'tco1Year': _round2(calc.tco1Year),
      'tco3Years': _round2(calc.tco3Years),
      'tco5Years': _round2(calc.tco5Years),
    };
  }
}
