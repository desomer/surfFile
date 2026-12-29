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
  static const Set<String> adrToolNames = <String>{
    'inspect_adr',
    'focus_adr',
  };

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

  /// Ligne de guide (nom → rôle) de chaque outil, dans l'ordre de [declarations].
  static const List<(String, String)> _toolGuideLines = <(String, String)>[
    (
      'get_lexicon_and_synonyms',
      'recherche les termes canoniques, définitions et synonymes rejetés dans le lexique métier.',
    ),
    (
      'get_requirements_summary',
      'liste les modules, exigences fonctionnelles (EXF), capacités fonctionnelles et exigences non fonctionnelles (ENF).',
    ),
    (
      'get_event_storming',
      'lit les Bounded Contexts et flux Event Storming (événements domaine, commandes, acteurs, agrégats, politiques, read models et hotspots).',
    ),
    (
      'get_impact_analysis',
      'lit l\'analyse d\'impact (impacts sur domaines applicatifs, applicatifs, capacités et objets métiers existants, similitudes d\'architecture et risques).',
    ),
    (
      'inspect_business_object',
      'lit le détail complet d\'un objet métier (sous-objets, attributs, compteur N/200, tableaux, relations, cycle de vie, YAML Light).',
    ),
    (
      'list_sibling_features_business_objects',
      'liste et inspecte en lecture seule les objets métiers définis dans les autres features non archivées du projet (attributs complets, cycle de vie et dépendances RG/UX/QA des features validées).',
    ),
    (
      'list_design_domain_models',
      'liste et inspecte en lecture seule les modèles et objets métiers déjà conçus dans les domaines applicatifs actifs de l\'espace Design (attributs projetés au format Spec, Value Objects référencés, cycle de vie et origine Spec).',
    ),
    (
      'list_domain_systems_and_capabilities',
      'liste en lecture seule les applicatifs (applications externes, outils open-source, fronts, BFF, microservices, monolithes) par domaine applicatif Design ainsi que leurs capabilities et sous-capabilities (filtrables par domaine applicatif, catégorie, type stratégique, maturité ou recherche texte).',
    ),
    (
      'inspect_system_capabilities',
      'inspecte en détail l\'arbre complet des capabilities et sous-capabilities d\'un applicatif précis (descriptions, classification Core/Supporting/Generic, maturité, équipe responsable et applicatifs liés résolus).',
    ),
    (
      'get_example_mapping',
      'lit les tableaux d\'Example Mapping (Story jaune, règles bleues, exemples verts et questions rouges), filtrables par objet métier ou code EM-xxx.',
    ),
    (
      'get_business_rules',
      'liste les règles de gestion RG-xxx existantes (filtrables par objet ou catégorie).',
    ),
    (
      'get_debug_entries',
      'consulte les derniers journaux et erreurs capturés dans la console debug.',
    ),
    (
      'run_coherence_audit',
      'exécute l\'analyse de cohérence inter-étapes et signale références cassées ou dépassements > 200.',
    ),
    (
      'validate_yaml_light_schema',
      'valide un bloc YAML Light via Yaml2JsonSchemasParser et vérifie les règles <= 200 attributs / <= 200 lignes/tableau.',
    ),
    (
      'extract_array_to_business_object',
      'extrait un tableau imbriqué vers un nouvel objet métier dédié relié en 1:N.',
    ),
    (
      'focus_stage_or_object',
      'bascule l\'interface sur une étape du wizard et sélectionne éventuellement un objet métier cible et/ou un attribut précis (`attributePath`, ex. `statut` ou `adresseLivraison.codePostal`).',
    ),
    (
      'filter_business_objects',
      'filtre les objets métiers et attributs affichés dans « Arbre & Inspecteur » (ou efface le filtre avec `query: ""`).',
    ),
    (
      'get_ux_overview',
      'synthétise les parcours utilisateurs (`JRN-xxx`), le shell applicatif, le thème visuel Material 3, les routes (`UxRouteNode`) et les écrans (`SCR-xxx`).',
    ),
    (
      'inspect_ux_screen',
      'lit le détail complet d\'un écran UX (`UxScreenSpec`) ou d\'un parcours utilisateur (`UxJourneySpec`) par identifiant, code (`SCR-001` / `JRN-001`), `routeId` ou nom.',
    ),
    (
      'run_ux_coherence_audit',
      'exécute l\'audit de cohérence et de traçabilité Métier↔UX (personas, EXF, capacités fonctionnelles, routes, objets/attributs et règles `RG-xxx`).',
    ),
    (
      'focus_ux_item',
      'positionne l\'atelier UX sur une étape, un parcours (`journeyId`), une route (`routeId`), un écran (`screenId`) et/ou une zone (`zone`).',
    ),
    (
      'get_qa_overview',
      'synthétise les jeux d\'essais (`FIX-xxx`), les features et scénarios Gherkin (`BDD-xxx` / `SCN-xxx`), les suites et cas TDD (`TDD-xxx` / `TC-xxx`) et la langue Gherkin active (`fr` / `en`).',
    ),
    (
      'inspect_qa_artifact',
      'lit le détail complet d\'une fixture (`QaFixtureSpec`), d\'une feature ou d\'un scénario Gherkin (`GherkinFeatureSpec` / `GherkinScenarioSpec`) ou d\'une suite TDD (`TddTestSuiteSpec`) par identifiant, code (`FIX-001`, `BDD-001`, `SCN-001`, `TDD-001`) ou nom/titre.',
    ),
    (
      'run_qa_coherence_audit',
      'exécute l\'audit de couverture 360° et de cohérence Métier+UX↔QA (couverture `EXF-xxx` / `RG-xxx`, variables `<var>` d\'Exemples Gherkin, erreurs attendues TDD et références croisées).',
    ),
    (
      'focus_qa_item',
      'positionne l\'atelier QA sur une étape (`stage`), une fixture (`fixtureId`), une feature (`featureId`), un scénario (`scenarioId`) et/ou une suite TDD (`tddSuiteId`).',
    ),
    (
      'get_cost_overview',
      'synthétise le volet FinOps & Chiffrage : hypothèses TJM, Build WBS CAPEX (MVP / V1 / Cible, PERT & P80, ventilation par discipline, traçabilité et artefacts non chiffrés), Run OPEX 1/3/5 ans, risques EMV, TCO 1/3/5 ans et diagnostics.',
    ),
    (
      'inspect_cost_item',
      'lit le détail complet d\'un profil TJM (`PRF-xxx`), d\'un lot Build WBS (`WBS-xxx`), d\'un poste Run OPEX (`RUN-xxx`) ou d\'un risque budgétaire (`RSK-xxx`) par identifiant, code ou nom/titre.',
    ),
    (
      'run_cost_coherence_audit',
      'exécute l\'audit déterministe FinOps (`CostCoherenceAnalyzer`) et liste les anomalies filtrables par étape (`stage`) ainsi que les artefacts projet non encore chiffrés.',
    ),
    (
      'seed_cost_from_project',
      'lance ou prévisualise (`dryRun: true`) l\'amorçage déterministe et non destructif (`CostAutoSeeder`) des lots WBS, du socle Run OPEX et des risques Hotspots depuis les artefacts du projet.',
    ),
    (
      'simulate_cost_scenario',
      'simule sans modifier le projet un scénario FinOps « what-if » via `CostCalculator` (mode delivery, activation/multiplicateur IA, multiplicateur TJM, ratios transverses, croissance Run, exclusion de priorités MoSCoW, grille d\'entreprise) et calcule les écarts exacts Build/Run/TCO.',
    ),
    (
      'get_enterprise_rate_card',
      'consulte la grille tarifaire d\'entreprise de référence (`EnterpriseRateCard`) et compare ses TJM, devise et mode de delivery avec les hypothèses actives du projet.',
    ),
    (
      'focus_cost_item',
      'positionne l\'atelier FinOps & Chiffrage sur une étape (`stage`), un profil TJM (`profileId`), un lot WBS (`wbsItemId`), un poste Run (`runItemId`) et/ou un risque (`riskItemId`).',
    ),
    (
      'inspect_adr',
      'lit le détail complet d\'un Architecture Decision Record (`ADR-xxxx` : contexte, options MADR, décision, portée `workspace`/`domain`, nature `functional`/`build`, stack, couches `buildLayers`, impacts systèmes, règles d\'application, relations `supersedes`) ainsi que le scope de sélection actif, ou filtre le registre ADR.',
    ),
    (
      'focus_adr',
      'positionne l\'atelier ADR sur une fiche précise (`idOrCode`) et/ou ajuste les filtres de scope (`scope`: `all`|`workspace`|`domain`, `domainId`, `kind`, `status`, `category`).',
    ),
    (
      'list_workspace_projects',
      'liste et filtre tous les projets du workspace avec leurs domaines applicatifs impactés résolus, dates, étapes, livrables, compteurs et filtres actifs.',
    ),
    (
      'search_across_projects',
      'effectue une recherche plein texte et structurée en profondeur dans le contenu interne de tous les projets du workspace (vision, lexique, exigences EXF/ENF, Event Storming, analyse d\'impact, objets métiers et attributs, Example Mapping, règles RG, UX, QA, Coûts, initiatives/features).',
    ),
    (
      'inspect_workspace_project',
      'inspecte en détail un projet précis du workspace (actif ou non, sans changer le projet ouvert) : initiatives/features, vision, lexique, exigences, Event Storming, impacts, objets métiers, règles RG, UX, QA et Coûts.',
    ),
    (
      'apply_project_search_filters',
      'met à jour en direct les filtres, le tri et/ou la sélection ciblée (`matchedProjectIds`) de la page « Recherche de projet » (ou réinitialise tout avec `reset: true`).',
    ),
    (
      'open_workspace_project',
      'active et ouvre un projet du workspace (`destination`: `activate`, `wizard` ou `initiatives`) lorsque l\'utilisateur demande explicitement de l\'ouvrir.',
    ),
    (
      'rename_workspace_project',
      'renomme le projet actif ou un projet du workspace identifié par `projectIdOrName` lorsque l\'utilisateur le demande explicitement.',
    ),
    (
      'semantic_search_workspace',
      'effectue une recherche hybride (SQLite FTS5 BM25 + vecteurs sémantiques RRF) sur tout le workspace SpecForge (projets, briefs, domaines, services, capabilities, modèles Design, Value Objects, ADR, glossaire et Run) pour retrouver des artefacts même quand le vocabulaire diverge.',
    ),
    (
      'find_similar_workspace_items',
      'trouve les artefacts du workspace les plus similaires à une entité existante (RG, ADR, objet métier, demande Run, capacité…) ou à un texte libre afin de repérer doublons, réutilisations ou décisions applicables.',
    ),
    (
      'list_business_capabilities',
      'liste en lecture seule les Business Capabilities d\'entreprise L1/L2 de la Capability Map (classification Core/Supporting/Generic, maturité, ownerTeam, domaines et Bounded Contexts liés).',
    ),
    (
      'get_context_map_overview',
      'synthétise le Context Map DDD du workspace : Bounded Contexts, relations stratégiques (OHS/PL, ACL, CS, CF, SK, Partnership…) et dépendances techniques inter-contextes / externes.',
    ),
    (
      'inspect_bounded_context',
      'lit la fiche complète d\'un Bounded Context (Owner Team, langage ubiquitaire, Business Capabilities, applicatifs, APIs exposées, Events publiés, relations amont/aval, dépendances et conteneurs C4).',
    ),
    (
      'get_c4_architecture',
      'consulte le Modèle C4 du workspace (acteurs Person/Person_Ext, conteneurs L2 rattachés aux Bounded Contexts et flux C4Relation).',
    ),
    (
      'get_interactive_plan_graph',
      'lit le graphe « Plan interactif du SI » actuellement affiché (mode de regroupement, profondeur L1–L6, filtres multi-sélection résolus, profil actif, hiérarchie de nœuds visibles, arêtes remontées, parcours et profils sauvegardés).',
    ),
    (
      'sync_context_map_from_catalog',
      'exécute ou prévisualise (`dryRun: true`) la synchronisation déterministe non destructive de la Capability Map, des Bounded Contexts, APIs, Events, dépendances et C4 depuis le catalogue Design et le projet actif.',
    ),
    (
      'run_context_map_coherence_audit',
      'exécute l\'audit déterministe de cohérence de la cartographie (capabilities sans BC, BC sans owner/applicatifs, couplage sharedDatabase/BBoM/Conformist sur Core, cycles de dépendances, écarts C4).',
    ),
    (
      'focus_context_map_item',
      'pilote l\'atelier « Urbanisation & Context Map » (étape `capabilityMap|boundedContexts|contextMap|applications|c4Model`, filtre domaine, classification stratégique, recherche et sélection d\'un Bounded Context).',
    ),
    (
      'list_run_tasks',
      'liste et filtre les tâches récurrentes d\'exploitation Run (cadence, priorité, usage, scope, couches IT et nombre d\'actions Ishikawa IT).',
    ),
    (
      'inspect_run_task',
      'lit le détail complet d\'une tâche récurrente Run (`RUN-xxx`) avec son usage, son scope résolu (domaines, environnements, applicatifs) et son diagramme d\'Ishikawa IT par axe.',
    ),
    (
      'list_run_requests',
      'liste et filtre les demandes Run (`Incident`, `Defect`, `Product Enhancement`, `Technical Enhancement`, `Technical Debt`, `Architecture`, `AI Initiative`) par type, statut, impact business/technique, complexité, risque et périmètre.',
    ),
    (
      'inspect_run_request',
      'lit la fiche complète d\'une demande Run (`REQ-xxx`) avec sa qualification (`impact`, `complexity`, `risk`), son périmètre SI résolu et ses liens (tâches Run, ADR, Spec).',
    ),
    ...RunRequestsToolExecutor.guideEntries,
    (
      'list_value_objects',
      'liste et inspecte les Value Objects du Shared Kernel et/ou des domaines Design (scalaires et composites, contraintes JSON Schema, normalisations et exemples).',
    ),
    (
      'inspect_domain_layer',
      'lit la couche Domain Hexagonale d\'un modèle Design (Invariants, State changing, Query, Policy Services, Factory, Domain events, Persistence policy) ou résume tous les modèles documentés.',
    ),
    (
      'list_design_use_cases',
      'liste ou inspecte en détail (`idOrCode`, `kind`: `all|useCase|saga|cartography`) les Use Cases CQRS (10 sections, ports, événements), Sagas distribuées (diagramme Mermaid, matrice de compensations) et la cartographie par Bounded Context des domaines Design.',
    ),
    (
      'list_design_endpoints',
      'liste les points d\'entrée entrants (REST OpenAPI & AsyncAPI SUBSCRIBE/RECEIVE) des domaines Design avec sécurité, opération et schémas DSL optionnels.',
    ),
    (
      'list_design_outbound_mappings',
      'liste les appels sortants externes (REST & AsyncAPI PUBLISH/SEND), ports sortants, résilience et règles de mapping Anti-Corruption Layer (ACL) des domaines Design.',
    ),
    (
      'get_frontend_design_overview',
      'consulte la conception Frontend Design d\'un ou plusieurs domaines (tokens Design System, composants UI, écrans/formulaires, shells, routes, guards, deep links et politique d\'erreur).',
    ),
    (
      'run_frontend_navigation_audit',
      'exécute l\'audit statique de navigation Frontend (`FrontendNavigationDiagnostics`) : références cassées, routes sans guard, boucles de redirection et risques d\'open-redirect.',
    ),
    (
      'list_tech_stacks_and_environments',
      'liste les profils de stacks techniques (`BuildTechStackProfile`) et les environnements logiques par domaine du catalogue Design.',
    ),
    (
      'inspect_domain_contracts_catalog',
      'inspecte en lecture seule le catalogue « Modèles & Contrats » d’un domaine (rubriques, types DSL, titres, versions, services, états design/validation/code/delivery, complétude attributs/Couche Domain/RG et dérives Spec).',
    ),
    (
      'update_domain_contract_states',
      'met à jour directement les états d’avancement (`design`, `validation`, `code`, `delivery` → `pending`|`inProgress`|`done`), la version sémantique et/ou le service backend d’un ou plusieurs contrats (ciblage par nom/id ou en masse par rubrique, type, service ou tout le domaine).',
    ),
    (
      'audit_domain_contracts_catalog',
      'exécute un audit structurel et de gouvernance du catalogue « Modèles & Contrats » (titres manquants, objets sans attributs, Couches Domain absentes, modèles sans DTOs, types suspects, états incohérents, services inconnus, dérives Spec et violations Glossaire).',
    ),
    (
      'get_company_glossary',
      'consulte le Glossaire d’entreprise (termes canoniques, définitions, synonymes, termes interdits) et les règles de gouvernance terminologique (anti-synonymes toxiques).',
    ),
    (
      'get_modeling_preferences_and_rules',
      'consulte les préférences de modélisation d’objets métiers (langues, casse, clés étrangères, audit, profil régional) et le dictionnaire de règles techniques actives.',
    ),
    (
      'list_domain_iterations',
      'liste ou inspecte les snapshots d’itérations historisés par domaine Design (baseline active, modèles, Value Objects, Use Cases et Sagas figés).',
    ),
    (
      'list_build_design_items',
      'liste les items de suivi Build par domaine (Value Objects, Modèles, Use Cases, Sagas, Composants/Écrans/Routes/Guards Frontend et leur avancement conception/validation/code/livraison) ainsi que le backlog Build.',
    ),
    (
      'get_project_audit_report',
      'consulte le rapport d’audit qualité transversal du projet actif (score de maturité, décision recommandée, constats locaux et IA filtrables par gravité/catégorie).',
    ),
    (
      'list_collab_sessions_and_stories',
      'liste les sessions collaboratives passées (Party Mode, Élicitation avancée, Three Amigos) et les User Stories du backlog Build/Run.',
    ),
    ...BriefDocumentsToolExecutor.guideLines,
    ...CodebaseReadToolExecutor.guideEntries,
    ...ReverseAutomationToolExecutor.guideEntries,
    ...DesignBackendCrudToolExecutor.guideEntries,
  ];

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
    VibeToolDeclaration(
      name: 'get_lexicon_and_synonyms',
      description: 'Consulte le lexique métier (termes canoniques, définitions, synonymes à unifier, conventions).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Filtre texte optionnel sur le terme, la définition ou un synonyme.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_requirements_summary',
      description: 'Liste les modules, exigences fonctionnelles (EXF), capacités fonctionnelles et exigences non fonctionnelles (ENF) du cahier d’exigence.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'moduleId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par identifiant de module.',
          },
          'priority': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par priorité MoSCoW (must, should, could, wont).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_event_storming',
      description: 'Consulte les documents Event Storming DSL v1.0 (1 document .es.yaml par Bounded Context : meta, catalog ACT/AGG/EXT, flow d’étapes avec triggered_by, policy, read_model, command, domain_event/outcomes, hotspots et backlog).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'documentIdOrContext': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par identifiant, fichier .es.yaml ou nom de Bounded Context.',
          },
          'onlyOpenHotspots': <String, Object?>{
            'type': 'boolean',
            'description': 'Retourne uniquement les Bounded Contexts ayant au moins un hotspot ouvert (false par défaut).',
          },
          'includeYaml': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut le rendu YAML .es.yaml de chaque document filtré (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_impact_analysis',
      description: 'Consulte les constats de Recherche d’impact (domaines, services, capacités, objets métiers existants), les similitudes d’architecture proposées et les risques de la feature active (ou de toutes les features dans le wizard Coûts en portée « Tout le projet »).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'targetKind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par catégorie de cible (domain, service, capability, businessObject).',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par statut de décision (proposed, accepted, rejected).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_business_object',
      description: 'Retourne le détail complet d’un objet métier (sous-objets, compteur N/200 attributs, tableaux imbriqués, relations, cycle de vie et YAML Light optionnel), ou la liste synthétique si objectIdOrName est omis.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'objectIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, nom technique ou nom métier de l’objet à inspecter.',
          },
          'includeYaml': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut la représentation YAML Light du projet ou de l’objet (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_sibling_features_business_objects',
      description: 'Liste et inspecte en lecture seule les objets métiers définis dans les autres features non archivées du projet afin d’assurer la réutilisation canonique des identifiants/noms techniques et de connaître les artefacts (RG-xxx, écrans UX, fixtures QA) des features validées qui en dépendent.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par id, technicalName ou nom métier (correspondance exacte ou sous-chaîne insensible à la casse).',
          },
          'featureCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel vers une feature sœur spécifique par son identifiant ou son code (ex. "FEAT-01").',
          },
          'includeFullAttributes': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut la définition complète des attributs, le cycle de vie et la liste usedByValidatedFeatureArtifacts (true par défaut lorsque query est non vide, false sinon).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_design_domain_models',
      description: 'Liste et inspecte en lecture seule les modèles et contrats déjà conçus dans les domaines fonctionnels actifs de l’espace Design du workspace, projetés au format Spec (avec résolution des Value Objects scalaires et composites) pour permettre leur réutilisation canonique.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par id, technicalName, nom métier ou nom d’attribut.',
          },
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel vers un domaine Design actif par son id, domainCode ou nom.',
          },
          'includeDtosAndMessages': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut également les DTO et messages d’événements en plus des model, part et component (false par défaut).',
          },
          'includeFullAttributes': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les attributs complets projetés au format Spec, le cycle de vie, le type/version Design, le résumé specOrigin et les ValueObjectSpec référencés (true par défaut lorsque query est non vide, false sinon).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_domain_systems_and_capabilities',
      description:
          'Liste en lecture seule les applicatifs du catalogue Design (applications externes, Tools openSource, Fronts Web/Mobile, BFF, microservices, monolithes) par domaine applicatif ainsi que leurs capabilities et sous-capabilities.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre optionnel sur un domaine applicatif par son id, domainCode ou nom.',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre optionnel par catégorie d’applicatif (webFront, mobileApp, bff, microservice, monolith, worker, dataStore, messaging, externalApp, openSourceTool).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description':
                'Recherche texte optionnelle dans le nom/code/fournisseur/description des applicatifs ou dans le nom/code/owner/description des capabilities et sous-capabilities.',
          },
          'strategicType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur les capabilities par type stratégique DDD (core, supporting, generic).',
          },
          'maturity': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur les capabilities par maturité (target, existing, evolving, decommissioning).',
          },
          'includeCapabilities': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut la liste des capabilities et sous-capabilities de chaque système (true par défaut).',
          },
          'includeInactive': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les domaines, systèmes et capabilities inactifs (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_system_capabilities',
      description: 'Lit l’arbre détaillé des capabilities et sous-capabilities d’un système/service du catalogue Design (descriptions complètes, type stratégique Core/Supporting/Generic, maturité, owner et systèmes liés résolus).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['serviceIdOrCode'],
        'properties': <String, Object?>{
          'serviceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, serviceCode ou nom du système/service à inspecter.',
          },
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur le domaine parent pour lever toute ambiguïté.',
          },
          'capabilityIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel pour ne détailler qu’une capability précise (par id, code ou nom) et ses sous-capabilities.',
          },
          'includeInactive': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les capabilities et sous-capabilities inactives (true par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_example_mapping',
      description: 'Consulte les tableaux d’Example Mapping à 4 couleurs (stories jaunes, règles bleues, exemples verts et questions rouges), filtrables par objet métier, code EM-xxx ou questions ouvertes.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'objectId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par identifiant ou nom technique d’objet métier cible.',
          },
          'storyIdOrCode': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre optionnel par identifiant ou code EM-xxx de story.',
          },
          'onlyOpenQuestions': <String, Object?>{
            'type': 'boolean',
            'description': 'Ne retourne que les stories contenant au moins une question rouge ouverte (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_business_rules',
      description: 'Liste les règles de gestion RG-xxx existantes, filtrables par objet cible ou catégorie.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'objectId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par identifiant ou nom technique d’objet cible.',
          },
          'category': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (validation, calculation, stateTransition, permission, trigger).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_debug_entries',
      description: 'Lit les derniers journaux et erreurs capturés dans la console debug (debugEntries).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'type': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre optionnel : error, log ou all (error par défaut).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Filtre texte optionnel dans le message ou la pile.',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description':
                'Nombre maximal d’entrées retournées (1..50, 20 par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'run_coherence_audit',
      description: 'Exécute l’analyse de cohérence statique inter-étapes sur l’ensemble du projet (références cassées, états manquants, limites > 200).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{},
      },
    ),
    VibeToolDeclaration(
      name: 'validate_yaml_light_schema',
      description: 'Valide un schéma YAML « JSON Schemas Light » via Yaml2JsonSchemasParser et vérifie les règles <= 200 attributs et <= 200 lignes par tableau.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'yaml': <String, Object?>{
            'type': 'string',
            'description': 'Source YAML Light à parser et valider.',
          },
        },
        'required': <String>['yaml'],
      },
    ),
    VibeToolDeclaration(
      name: 'extract_array_to_business_object',
      description: 'Extrait un attribut tableau d’un objet métier vers un nouvel objet métier dédié relié en 1:N (recommandé dès > 200 lignes fonctionnelles).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'objectId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou nom technique de l’objet parent.',
          },
          'attributeName': <String, Object?>{
            'type': 'string',
            'description': 'Nom de l’attribut tableau à extraire.',
          },
          'newObjectName': <String, Object?>{
            'type': 'string',
            'description': 'Nom du nouvel objet métier dédié (optionnel).',
          },
        },
        'required': <String>['objectId', 'attributeName'],
      },
    ),
    VibeToolDeclaration(
      name: 'focus_stage_or_object',
      description: 'Positionne l’interface du wizard sur une étape donnée et sélectionne éventuellement un objet métier ainsi qu’un attribut (ou sous-attribut) dans l’inspecteur.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Nom de l’étape (lexicon, vision, specifications, eventStorming, impactAnalysis, businessObjects, exampleMapping, businessRules, reviewExport).',
          },
          'objectId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, nom technique ou nom métier de l’objet à sélectionner (optionnel).',
          },
          'attributePath': <String, Object?>{
            'type': 'string',
            'description': 'Nom ou chemin pointé de l’attribut à sélectionner dans l’objet (ex. "statut" ou "adresseLivraison.codePostal").',
          },
          'eventStormFlowId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code ES-xxx du flux Event Storming à sélectionner (optionnel).',
          },
          'exampleStoryId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code EM-xxx du tableau Example Mapping à sélectionner (optionnel).',
          },
        },
        'required': <String>['stage'],
      },
    ),
    VibeToolDeclaration(
      name: 'filter_business_objects',
      description: 'Filtre l’arbre des objets métiers et attributs dans « Arbre & Inspecteur » selon une requête texte, ou efface le filtre si query est vide.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Mot-clé de filtre sur nom d’objet, alias, nom d’attribut ou type (chaîne vide pour tout réafficher).',
          },
        },
        'required': <String>['query'],
      },
    ),
    VibeToolDeclaration(
      name: 'get_ux_overview',
      description: 'Retourne un aperçu synthétique du volet UX : parcours utilisateurs (JRN-xxx), shell applicatif, thème visuel Material 3, catalogue des routes (UxRouteNode), écrans (SCR-xxx) et documents (DOC-xxx), pour la feature active ou tout le projet.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'personaId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par identifiant de persona.',
          },
          'wholeProject': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, consolide les livrables UX de toutes les features du projet (défaut: false = feature active).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_ux_screen',
      description: 'Inspecte le détail complet d’un écran UX (UxScreenSpec) ou d’un parcours utilisateur (UxJourneySpec) par identifiant, code (SCR-001 / JRN-001), routeId ou nom.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code (SCR-001 / JRN-001), routeId ou nom de l’écran ou du parcours UX à inspecter.',
          },
          'screenId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler un écran UX.',
          },
          'journeyId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler un parcours UX.',
          },
          'routeId': <String, Object?>{
            'type': 'string',
            'description': 'Alias optionnel de idOrCode pour cibler l’écran associé à une route.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'run_ux_coherence_audit',
      description: 'Exécute le contrôle de cohérence et de traçabilité Métier↔UX (parcours, routes, cadres applicatifs, écrans, attributs métiers et règles RG-xxx).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par étape UX (userJourneys, iaNavigation, appShell, screenBlueprints, documentBlueprints, uxReviewExport).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'focus_ux_item',
      description: 'Bascule l’atelier UX sur une étape donnée et sélectionne éventuellement un parcours (journeyId), une route (routeId), un cadre applicatif (shellId), un écran (screenId) et/ou une zone cardinale (zone).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Étape UX cible (userJourneys, iaNavigation, appShell, screenBlueprints, documentBlueprints, uxReviewExport).',
          },
          'journeyId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code JRN-xxx du parcours à sélectionner (optionnel).',
          },
          'routeId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou chemin "/..." de la route à sélectionner (optionnel).',
          },
          'shellId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou nom du cadre applicatif (UxShellSpec) à sélectionner (optionnel).',
          },
          'screenId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code SCR-xxx ou routeId de l’écran à sélectionner (optionnel).',
          },
          'zone': <String, Object?>{
            'type': 'string',
            'description': 'Zone cardinale de l’écran à sélectionner (north, west, center, east, south).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_qa_overview',
      description: 'Retourne un aperçu synthétique du volet QA BDD/TDD : langue Gherkin active (fr / en), jeux d’essais (FIX-xxx), features et scénarios Gherkin (BDD-xxx / SCN-xxx), et suites/cas TDD (TDD-xxx / TC-xxx) avec leur état : `existing` (déjà dans le code, voir testRef) ou `missing` (à écrire), et le dernier résultat connu (`lastRun`).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'featureIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Feature du projet (id, code FEAT-xxx ou nom) ; feature active si omis.',
          },
          'presence': <String, Object?>{
            'type': 'string',
            'description': 'Ne liste que les cas TDD dans cet état : "existing" ou "missing" (tests à écrire).',
          },
          'objectId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par identifiant ou nom technique d’objet métier cible.',
          },
          'moduleId': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre optionnel par identifiant de module fonctionnel.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_qa_artifact',
      description: 'Inspecte le détail complet d’une fixture QA (QaFixtureSpec), d’une feature ou d’un scénario Gherkin (GherkinFeatureSpec / GherkinScenarioSpec), ou d’une suite TDD (TddTestSuiteSpec) par identifiant, code (FIX-001, BDD-001, SCN-001, TDD-001) ou nom/titre.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'featureIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Feature du projet (id, code FEAT-xxx ou nom) ; feature active si omis.',
          },
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code (FIX-001, BDD-001, SCN-001, TDD-001, TC-001) ou nom/titre de l’artefact QA à inspecter.',
          },
          'fixtureId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler une fixture QA.',
          },
          'featureId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler une feature Gherkin.',
          },
          'scenarioId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler un scénario Gherkin.',
          },
          'tddSuiteId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler une suite TDD.',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Indice optionnel de type d’artefact (fixture, feature, scenario, tddSuite).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'run_qa_coherence_audit',
      description: 'Exécute le contrôle de couverture 360° et de cohérence Métier+UX↔QA (couverture EXF/RG, variables <var> des plans de scénarios Gherkin, erreurs attendues TDD et références croisées).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par étape QA (testFixtures, gherkinFeatures, tddSuites, qaReviewExport).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'focus_qa_item',
      description: 'Bascule l’atelier QA sur une étape donnée et sélectionne éventuellement une fixture (fixtureId), une feature Gherkin (featureId), un scénario (scenarioId) et/ou une suite TDD (tddSuiteId).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Étape QA cible (testFixtures, gherkinFeatures, tddSuites, qaReviewExport).',
          },
          'fixtureId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code FIX-xxx de la fixture à sélectionner (optionnel).',
          },
          'featureId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code BDD-xxx de la feature Gherkin à sélectionner (optionnel).',
          },
          'scenarioId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code SCN-xxx du scénario Gherkin à sélectionner (optionnel).',
          },
          'tddSuiteId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code TDD-xxx de la suite TDD à sélectionner (optionnel).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_cost_overview',
      description: 'Retourne la synthèse complète du volet FinOps & Chiffrage : hypothèses TJM, totaux Build WBS CAPEX (MVP / V1 / Cible, PERT espéré & P80, Classique vs IA), coûts Run OPEX (mensuel, années 1..3, cumul 3/5 ans), provision risques EMV, TCO 1/3/5 ans et diagnostics de cohérence.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'priority': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des lots WBS listés par priorité MoSCoW (must, should, could, wont).',
          },
          'discipline': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des lots WBS par discipline (backend, frontendUx, dataModel, integration, qaTesting, devSecOps, projectManagement).',
          },
          'category': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des postes Run par catégorie OPEX (cloudInfra, databaseStorage, thirdPartyApi, aiTokensLlm, saasLicenses, supportTma, securityCompliance).',
          },
          'moduleId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des lots WBS par identifiant de module fonctionnel.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_cost_item',
      description: 'Inspecte le détail complet et les métriques calculées d’un profil TJM (CostProfileRate), d’un lot Build WBS (CostWbsItemSpec), d’un poste Run OPEX (CostRunItemSpec) ou d’un risque budgétaire (CostRiskItemSpec) par identifiant, code (PRF-xxx, WBS-001, RUN-001, RSK-001) ou nom/titre.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code (PRF-xxx, WBS-001, RUN-001, RSK-001) ou nom/titre de l’élément FinOps à inspecter.',
          },
          'profileId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler un profil TJM.',
          },
          'wbsItemId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler un lot Build WBS.',
          },
          'runItemId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler un poste Run OPEX.',
          },
          'riskItemId': <String, Object?>{
            'type': 'string',
            'description':
                'Alias optionnel de idOrCode pour cibler un risque budgétaire.',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description':
                'Indice optionnel du type d’élément (profile, wbs, run, risk).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'run_cost_coherence_audit',
      description: 'Exécute l’audit déterministe FinOps (CostCoherenceAnalyzer) : exigences Must/Should non chiffrées, écrans UX non chiffrés, profils TJM invalides ou nuls, absence de Run Prod/MCO, hotspots Event Storming non provisionnés, plus le bilan des artefacts non couverts.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par étape FinOps (rateCardAssumptions, buildWbs, runOpex, tcoReviewExport).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'seed_cost_from_project',
      description: 'Amorçage déterministe, idempotent et non destructif (CostAutoSeeder) des lots Build WBS (EXF, objets métiers, écrans UX, features BDD, suites TDD, ENF sécurité/scalabilité/conformité), du socle Run OPEX (si vide) et des risques EMV issus des hotspots Event Storming.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'dryRun': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, prévisualise les éléments qui seraient ajoutés et le TCO projeté sans modifier le projet (false par défaut).',
          },
          'applyEnterpriseRateCard': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, réaligne les profils/TJM et abaques sur la grille tarifaire d’entreprise avant l’amorçage (false par défaut : appliquée automatiquement uniquement si le WBS est vide et sans hypothèses personnalisées).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'simulate_cost_scenario',
      description: 'Simule en lecture seule un scénario FinOps « what-if » via CostCalculator sans modifier le projet et retourne la synthèse baseline, la synthèse simulée et les écarts absolus/relatifs (Build, P80, Run, Risques EMV, TCO 1/3/5 ans).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'deliveryMode': <String, Object?>{
            'type': 'string',
            'description': 'Mode de delivery simulé (inHouse, timeAndMaterials, fixedPrice, hybrid).',
          },
          'aiEnabled': <String, Object?>{
            'type': 'boolean',
            'description': 'Active ou désactive les gains d’ingénierie assistée par IA dans la simulation.',
          },
          'aiGainMultiplier': <String, Object?>{
            'type': 'number',
            'description': 'Multiplicateur appliqué aux pourcentages de gains IA par discipline (ex. 0.5 pour réduire les gains de moitié, borné dans [0, 2]).',
          },
          'rateMultiplier': <String, Object?>{
            'type': 'number',
            'description': 'Multiplicateur appliqué aux TJM internes et externes de tous les profils (ex. 1.15 pour +15 %, borné dans [0.1, 5]).',
          },
          'projectManagementPct': <String, Object?>{
            'type': 'number',
            'description': 'Ratio transverse Pilotage / PM simulé (0..200 %).',
          },
          'architectureDevOpsPct': <String, Object?>{
            'type': 'number',
            'description': 'Ratio transverse Architecture / DevSecOps simulé (0..200 %).',
          },
          'transverseQaPct': <String, Object?>{
            'type': 'number',
            'description': 'Ratio transverse QA / Recette simulé (0..200 %).',
          },
          'contingencyPct': <String, Object?>{
            'type': 'number',
            'description': 'Provision pour aléas simulée (0..200 %).',
          },
          'runGrowthDeltaPct': <String, Object?>{
            'type': 'number',
            'description': 'Variation (en points de %) ajoutée au taux de croissance annuelle de chaque poste Run OPEX (ex. 5 ou -5).',
          },
          'excludePriorities': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Priorités MoSCoW à exclure des lots WBS simulés (ex. ["could", "wont"]).',
          },
          'includeDisabledRunItems': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, active temporairement les postes Run OPEX actuellement désactivés (options facultatives) dans la simulation.',
          },
          'useEnterpriseRateCard': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, simule le chiffrage avec la grille tarifaire d’entreprise (EnterpriseRateCard).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_enterprise_rate_card',
      description: 'Consulte la grille tarifaire d’entreprise de référence (EnterpriseRateCard : devise, TJM internes/externes, abaques T-shirt, ratios transverses, gains IA) et la compare aux hypothèses actives du projet.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'compareWithProject': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut le différentiel détaillé avec les profils et hypothèses du projet actif (true par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'focus_cost_item',
      description: 'Bascule l’atelier FinOps & Chiffrage sur une étape donnée et sélectionne éventuellement un profil TJM (profileId), un lot WBS (wbsItemId), un poste Run OPEX (runItemId) ou un risque budgétaire (riskItemId).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Étape Coûts cible (rateCardAssumptions, buildWbs, runOpex, tcoReviewExport).',
          },
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code générique (PRF-xxx, WBS-xxx, RUN-xxx, RSK-xxx) de l’élément à sélectionner (optionnel).',
          },
          'profileId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code PRF-xxx du profil TJM à sélectionner (optionnel).',
          },
          'wbsItemId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code WBS-xxx du lot Build WBS à sélectionner (optionnel).',
          },
          'runItemId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code RUN-xxx du poste Run OPEX à sélectionner (optionnel).',
          },
          'riskItemId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou code RSK-xxx du risque budgétaire à sélectionner (optionnel).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_adr',
      description: 'Lit le détail complet d’un Architecture Decision Record (id, ADR-xxxx ou titre) avec son scope résolu (portée workspace/domain, domaine rattaché, nature functional/build, stack technique, couches buildLayers, impacts systèmes, relations supersedes) ainsi que le scope de sélection courant, ou filtre la liste des ADR.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant (adr_xxx), code (ADR-0001) ou titre de l’ADR à inspecter en détail (optionnel — omettre pour lister/filtrer ou lire uniquement le scope courant).',
          },
          'scope': <String, Object?>{
            'type': 'string',
            'description': 'Filtre de portée ("workspace" ou "domain") lorsqu’aucun idOrCode n’est fourni.',
          },
          'domainId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine fonctionnel pour filtrer les ADR.',
          },
          'includeWorkspace': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut aussi les ADR transverses workspace lorsque domainId est renseigné (false par défaut).',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre de nature ("functional" ou "build").',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description': 'Filtre de statut ("proposed", "accepted", "rejected", "deprecated", "superseded").',
          },
          'category': <String, Object?>{
            'type': 'string',
            'description': 'Filtre de catégorie ("architecture", "integration", "data", "security", "infrastructure", "frontend", "stack", "governance").',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche plein texte sur le code, le titre, la décision, les tags ou les impacts.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'focus_adr',
      description: 'Sélectionne une fiche ADR (idOrCode) dans l’atelier ADR et/ou ajuste les filtres de portée (scope: all|workspace|domain), de domaine (domainId), de nature (kind), de statut (status) ou de catégorie (category) afin de cibler le scope privilégié.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant (adr_xxx), code (ADR-0001) ou titre de la fiche ADR à sélectionner (optionnel).',
          },
          'scope': <String, Object?>{
            'type': 'string',
            'description': 'Filtre de portée de l’atelier ("all", "workspace" ou "domain").',
          },
          'domainId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine fonctionnel à filtrer (lorsque scope="domain").',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre de nature ("all", "functional" ou "build").',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description': 'Filtre de statut ("all", "proposed", "accepted", "rejected", "deprecated", "superseded").',
          },
          'category': <String, Object?>{
            'type': 'string',
            'description': 'Filtre de catégorie ("all", "architecture", "integration", "data", "security", "infrastructure", "frontend", "stack", "governance").',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_workspace_projects',
      description: 'Liste et filtre tous les projets / évolutions du workspace avec leurs domaines applicatifs impactés résolus, dates, étape du wizard, compteurs de livrables (objets, RG, UX, QA, Coûts, features) et état courant des filtres.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Filtre texte optionnel sur le nom, l’idée, la feature active, le domaine impacté ou l’identifiant.',
          },
          'dateTarget': <String, Object?>{
            'type': 'string',
            'description': 'Champ de date ciblé ("updatedAt" ou "createdAt").',
          },
          'datePreset': <String, Object?>{
            'type': 'string',
            'description': 'Préréglage temporel ("all", "today", "last7Days", "last30Days", "last90Days", "thisYear", "custom").',
          },
          'startDate': <String, Object?>{
            'type': 'string',
            'description': 'Date de début incluse au format YYYY-MM-DD (active automatiquement datePreset="custom").',
          },
          'endDate': <String, Object?>{
            'type': 'string',
            'description': 'Date de fin incluse au format YYYY-MM-DD (active automatiquement datePreset="custom").',
          },
          'domainIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Liste d’identifiants, codes ou noms de domaines applicatifs impactés (ou "unassigned" pour les projets sans domaine lié).',
          },
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Étape du Wizard Spec (vision, lexicon, specifications, eventStorming, impactAnalysis, businessObjects, exampleMapping, businessRules, reviewExport).',
          },
          'deliverables': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Filtres de livrables requis ("hasObjects", "hasRules", "hasUx", "hasQa", "hasCost", "multiFeature").',
          },
          'sortOrder': <String, Object?>{
            'type': 'string',
            'description': 'Ordre de tri ("updatedDesc", "updatedAsc", "createdDesc", "nameAsc", "nameDesc", "objectsDesc").',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de projets retournés (défaut 50, max 200).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'search_across_projects',
      description: 'Recherche plein texte et structurée en profondeur dans le contenu interne de tous les projets du workspace (vision/cadrage, lexique, cahier d’exigence EXF/ENF/use cases, Event Storming, analyse d’impact, objets métiers et attributs, Example Mapping, règles RG-xxx, parcours/écrans UX, fixtures/Gherkin/TDD QA, lots WBS/Run/risques Coûts, initiatives et features).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Expression ou mot-clé recherché (insensible à la casse et aux accents).',
          },
          'keywords': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Liste optionnelle de mots-clés ou synonymes complémentaires (ex. ["facture", "invoice", "avoir"]).',
          },
          'matchAllKeywords': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, tous les termes/mots-clés doivent apparaître dans le même projet (AND). Par défaut false (OR, idéal pour les synonymes).',
          },
          'scopes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Périmètres d’artefacts ciblés parmi : metadata, initiatives, vision, lexicon, requirements, eventStorming, impactAnalysis, businessObjects, exampleMapping, businessRules, ux, qa, cost. Omettre pour tout fouiller.',
          },
          'projectIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Restreint optionnellement la recherche à une liste précise d’identifiants ou noms de projets.',
          },
          'maxMatchesPerProject': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal d’extraits retournés par projet (défaut 8, max 25).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_workspace_project',
      description: 'Lit la fiche détaillée d’un projet précis du workspace (actif ou non, sans modifier le projet ouvert) afin de comparer, résumer ou vérifier ses initiatives, features, objets métiers, règles RG, exigences, Event Storming, impacts, écrans UX, tests QA ou chiffrage IT.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'projectIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, nom ou nom de dossier du projet à inspecter.',
          },
          'sections': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Sections détaillées à inclure (initiatives, vision, lexicon, requirements, eventStorming, impactAnalysis, businessObjects, exampleMapping, businessRules, ux, qa, cost). Omettre pour une synthèse complète.',
          },
          'featureIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur une feature précise (id, code ou nom) pour les projets multi-features.',
          },
        },
        'required': <String>['projectIdOrName'],
      },
    ),
    VibeToolDeclaration(
      name: 'apply_project_search_filters',
      description: 'Pilote directement les filtres, le tri et/ou une sélection ciblée de projets dans l’interface « Recherche de projet » afin que l’utilisateur voie immédiatement les résultats correspondants.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'reset': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, réinitialise tous les filtres existants avant d’appliquer les autres paramètres fournis.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Texte à placer dans la barre de recherche ("" pour vider).',
          },
          'dateTarget': <String, Object?>{
            'type': 'string',
            'description': 'Champ temporel ("updatedAt" ou "createdAt").',
          },
          'datePreset': <String, Object?>{
            'type': 'string',
            'description': 'Préréglage de date ("all", "today", "last7Days", "last30Days", "last90Days", "thisYear", "custom").',
          },
          'customStartDate': <String, Object?>{
            'type': 'string',
            'description': 'Date de début YYYY-MM-DD (passe datePreset à "custom").',
          },
          'customEndDate': <String, Object?>{
            'type': 'string',
            'description': 'Date de fin YYYY-MM-DD (passe datePreset à "custom").',
          },
          'domainIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Domaines applicatifs à filtrer (id, code, nom, ou "unassigned"). Passer [] pour effacer le filtre de domaines.',
          },
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Étape du Wizard Spec (ou "all" / "" pour effacer).',
          },
          'deliverables': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Livrables requis ("hasObjects", "hasRules", "hasUx", "hasQa", "hasCost", "multiFeature"). Passer [] pour effacer.',
          },
          'sortOrder': <String, Object?>{
            'type': 'string',
            'description': 'Critère de tri ("updatedDesc", "updatedAsc", "createdDesc", "nameAsc", "nameDesc", "objectsDesc").',
          },
          'matchedProjectIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Restreint l’affichage à une sélection précise d’identifiants de projets (idéal après search_across_projects). Passer [] pour retirer la sélection IA.',
          },
          'shortlistLabel': <String, Object?>{
            'type': 'string',
            'description': 'Libellé court affiché sur la puce de sélection IA (ex. "Contient Facture").',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'open_workspace_project',
      description: 'Active et ouvre un projet du workspace dans l’application (à utiliser uniquement lorsque l’utilisateur demande explicitement d’ouvrir ou de basculer vers un projet).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'projectIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, nom ou nom de dossier du projet à ouvrir.',
          },
          'destination': <String, Object?>{
            'type': 'string',
            'description': 'Vue cible après activation : "activate" (accueil Spec, défaut), "wizard" (Wizard Spec), ou "initiatives" (Initiatives & Features).',
          },
        },
        'required': <String>['projectIdOrName'],
      },
    ),
    VibeToolDeclaration(
      name: 'rename_workspace_project',
      description: 'Renomme un projet du workspace (le projet actif si projectIdOrName est omis). À utiliser uniquement lorsque l’utilisateur demande explicitement de renommer un projet.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'newName': <String, Object?>{
            'type': 'string',
            'description': 'Nouveau nom court et professionnel du projet (non vide).',
          },
          'projectIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, nom actuel ou nom de dossier du projet à renommer (optionnel si un projet est déjà actif).',
          },
        },
        'required': <String>['newName'],
      },
    ),
    VibeToolDeclaration(
      name: 'semantic_search_workspace',
      description:
          'Recherche hybride (SQLite FTS5 BM25 + vecteurs sémantiques RRF) dans toute la mémoire du workspace SpecForge : projets, features, règles de gestion RG-xxx, exigences EXF/ENF, objets métiers, briefs découpés par lignes, domaines/services/capabilities/modèles Design, Value Objects, ADR, glossaire d’entreprise et demandes/tâches Run.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description':
                'Question, concept métier ou technique, code ou expression à rechercher dans le workspace.',
          },
          'scopes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description':
                'Périmètres optionnels : metadata, initiatives, vision, lexicon, requirements, eventStorming, impactAnalysis, businessObjects, exampleMapping, businessRules, ux, qa, cost, briefs, design, adr, glossary, run.',
          },
          'entityKinds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description':
                'Natures fines optionnelles : business_rule, business_object, brief_chunk, adr, domain, service, capability, design_contract, value_object, glossary_term, run_request, run_recurring_task…',
          },
          'projectIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Filtre optionnel par identifiants de projets.',
          },
          'domainIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Filtre optionnel par identifiants de domaines Design.',
          },
          'mode': <String, Object?>{
            'type': 'string',
            'enum': <String>['hybrid', 'lexical', 'semantic'],
            'description':
                'Mode de recherche : "hybrid" (défaut, FTS5 + vecteurs RRF), "lexical" (FTS5 seul) ou "semantic" (vecteurs uniquement).',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de résultats (défaut 15, max 50).',
          },
          'minScore': <String, Object?>{
            'type': 'number',
            'description': 'Score minimal sur 100 (défaut 18).',
          },
        },
        'required': <String>['query'],
      },
    ),
    VibeToolDeclaration(
      name: 'find_similar_workspace_items',
      description:
          'Trouve les artefacts du workspace les plus similaires à un artefact existant (par entityKind + entityId ou code) ou à un texte libre : idéal pour détecter doublons de demandes Run, règles RG-xxx redondantes, ADR applicables ou capacités/objets réutilisables.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'entityKind': <String, Object?>{
            'type': 'string',
            'description':
                'Nature de l’artefact source (ex. run_request, business_rule, adr, business_object, design_contract, glossary_term).',
          },
          'entityId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant technique de l’artefact source.',
          },
          'code': <String, Object?>{
            'type': 'string',
            'description':
                'Code métier de l’artefact source (ex. RG-001, ADR-003, REQ-012) si entityId n’est pas connu.',
          },
          'projectId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant du projet source (optionnel).',
          },
          'text': <String, Object?>{
            'type': 'string',
            'description':
                'Texte libre à comparer au workspace (alternatif à entityId/code).',
          },
          'targetEntityKinds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Filtre optionnel sur les natures d’artefacts cibles.',
          },
          'scopes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Filtre optionnel sur les périmètres cibles.',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de résultats (défaut 10, max 30).',
          },
          'minScore': <String, Object?>{
            'type': 'number',
            'description': 'Score minimal sur 100 (défaut 35).',
          },
        },
      },
    ),
    // -------------------------------------------------------------------------
    // Lot 1 : Business Capabilities, Context Map DDD & Modèle C4
    // -------------------------------------------------------------------------
    VibeToolDeclaration(
      name: 'list_business_capabilities',
      description: 'Liste en lecture seule les Business Capabilities d’entreprise L1/L2 de la Capability Map (classification stratégique Core/Supporting/Generic, maturité, équipe propriétaire, domaines et Bounded Contexts liés).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par id, domainCode ou nom de domaine applicatif.',
          },
          'boundedContextId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par id, code ou nom de Bounded Context.',
          },
          'parentCapabilityId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par id, code ou nom d’une capability L1 parente pour lister ses sous-capabilities L2.',
          },
          'strategicType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par classification stratégique DDD (core, supporting, generic).',
          },
          'maturity': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par maturité (target, existing, evolving, decommissioning).',
          },
          'ownerTeam': <String, Object?>{
            'type': 'string',
            'description': 'Filtre texte optionnel sur l’équipe propriétaire.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche plein texte optionnelle sur le code, le nom, la description ou l’ownerTeam.',
          },
          'includeInactive': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les capabilities inactives (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_context_map_overview',
      description: 'Synthétise le Context Map DDD du workspace : Bounded Contexts, relations stratégiques DDD (OHS/PL, ACL, CS, CF, SK, Partnership, Separate Ways, BBoM) et dépendances techniques inter-contextes / externes.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par id, domainCode ou nom de domaine applicatif.',
          },
          'strategicType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des Bounded Contexts par type stratégique (core, supporting, generic).',
          },
          'relationType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des relations par pattern DDD (partnership, sharedKernel, customerSupplier, conformist, antiCorruptionLayer, openHostService, publishedLanguage, ohsPublishedLanguage, separateWays, bigBallOfMud).',
          },
          'dependencyMode': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par mode technique (syncApi, asyncEvent, sharedDatabase, batchFile, librarySdk).',
          },
          'criticality': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par criticité (low, medium, high, critical).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
          'includeInactive': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les Bounded Contexts inactifs (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_bounded_context',
      description: 'Lit la fiche détaillée complète d’un Bounded Context (Owner Team, langage ubiquitaire, Business Capabilities liées, applicatifs résolus, APIs exposées, Events publiés, relations DDD amont/aval, dépendances entrantes/sortantes et conteneurs C4).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['idOrCode'],
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code kebab-case ou nom du Bounded Context à inspecter.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_c4_architecture',
      description: 'Consulte le Modèle C4 du workspace (acteurs Person/Person_Ext, conteneurs L2 rattachés aux Bounded Contexts / applicatifs et flux orientés C4Relation).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par id, code ou nom de domaine applicatif.',
          },
          'boundedContextId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par id, code ou nom de Bounded Context.',
          },
          'containerKind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par type de conteneur C4 (webApp, mobileApp, bff, apiService, worker, database, messageBroker, cache, externalSystem).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur les acteurs, conteneurs et technologies.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_interactive_plan_graph',
      description:
          'Lit le graphe « Plan interactif du SI » en cours d’affichage (mode de regroupement, profondeur sémantique L1–L6, filtres multi-sélection actifs et résolus, profil de vue actif, focus de drill-down, nœud/liaison sélectionnés, hiérarchie de nœuds visibles, liaisons remontées entre boîtes, parcours transverses et profils sauvegardés). Permet aussi d’inspecter un profil sauvegardé précis ou de simuler une profondeur / un regroupement différent en lecture seule. Le palier filtre par nature de boîte (L3 = applications, jamais d’API ; L4 = APIs, services et cas d’usage). Une application présente dans plusieurs boîtes porte le même `canonicalKey` et un `occurrencesCount` : ne la comptez qu’une fois.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'profileIdOrName': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant ou nom d’un profil de vue sauvegardé à charger en lecture seule à la place de la vue courante.',
          },
          'groupingMode': <String, Object?>{
            'type': 'string',
            'enum': <String>[
              'byCapability',
              'byCapabilityApps',
              'byProduct',
              'byDomain',
              'byApplication',
            ],
            'description':
                'Surcharge optionnelle du mode de regroupement racine : `byCapability` (Capability Map), `byCapabilityApps` (une boîte par capability L1 contenant ses applications, doublons compris), `byProduct` (fonctions et produits), `byDomain` (domaines applicatifs), `byApplication` (applications uniques à plat).',
          },
          'zoomDepth': <String, Object?>{
            'type': 'string',
            'enum': <String>['L1', 'L2', 'L3', 'L4', 'L5', 'L6'],
            'description':
                'Surcharge optionnelle du palier visible : L1 domaines et capabilities, L2 Bounded Contexts, L3 applications, L4 services, APIs et cas d’usage, L5 agrégats et composants, L6 descriptions et attributs. Sans valeur, demander `byCapabilityApps` ou `byApplication` ouvre au moins L3.',
          },
          'focusNodeId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant d’un nœud du Plan sur lequel centrer le sous-arbre (drill-down).',
          },
          'includeAllDescendants': <String, Object?>{
            'type': 'boolean',
            'description':
                'Si true, retourne tous les descendants sous le nœud focalisé quelle que soit la profondeur zoomDepth (false par défaut = respecte exactement ce qui est déplié à l’écran).',
          },
          'includeEdges': <String, Object?>{
            'type': 'boolean',
            'description':
                'Inclut la liste des liaisons (relations DDD, dépendances, flux C4, réalisations) résolues sur les nœuds visibles (true par défaut).',
          },
          'includeFlows': <String, Object?>{
            'type': 'boolean',
            'description':
                'Inclut le détail du parcours actif et la liste des parcours transverses disponibles (true par défaut).',
          },
          'includeAttributes': <String, Object?>{
            'type': 'boolean',
            'description':
                'Inclut les descriptions longues et attributs détaillés des nœuds (automatiquement activé en L6, false sinon par défaut).',
          },
          'maxNodes': <String, Object?>{
            'type': 'integer',
            'description':
                'Nombre maximal de nœuds retournés dans la hiérarchie (par défaut 250, max 1000).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'sync_context_map_from_catalog',
      description: 'Synchronise de manière déterministe, idempotente et non destructive la Capability Map, les Bounded Contexts, les APIs exposées, les Events publiés, les dépendances et le Modèle C4 depuis le DomainCatalog et le projet Spec actif.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'dryRun': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, prévisualise uniquement les ajouts sans modifier le catalogue (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'run_context_map_coherence_audit',
      description: 'Exécute l’audit déterministe d’urbanisme et de cohérence sur la Capability Map, les Bounded Contexts, le Context Map DDD et le Modèle C4 (références cassées, capabilities/BC orphelins, couplages sharedDatabase/BBoM/Conformist sur Core, cycles de dépendances, écarts C4).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'scope': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par couche (capabilityMap, boundedContexts, contextMap, c4Model).',
          },
          'severity': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par gravité (error, warning, info).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'focus_context_map_item',
      description: 'Pilote l’atelier « Urbanisation & Context Map » : change d’étape du wizard (capabilityMap, boundedContexts, contextMap, applications, c4Model), filtre par domaine/classification stratégique/recherche ou sélectionne un Bounded Context.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Étape cible (capabilityMap, boundedContexts, contextMap, applications, c4Model).',
          },
          'domainId': <String, Object?>{
            'type': 'string',
            'description': 'Domaine applicatif à filtrer (id, code ou nom ; "all" ou "" pour tout afficher).',
          },
          'boundedContextId': <String, Object?>{
            'type': 'string',
            'description': 'Bounded Context à sélectionner (id, code ou nom ; "" pour désélectionner).',
          },
          'strategicType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre stratégique (core, supporting, generic, ou "all" pour effacer).',
          },
          'searchQuery': <String, Object?>{
            'type': 'string',
            'description': 'Requête texte dans la barre de recherche de l’atelier ("" pour effacer).',
          },
        },
      },
    ),
    // -------------------------------------------------------------------------
    // Lot 2 : Tâches récurrentes Run & Ishikawa IT
    // -------------------------------------------------------------------------
    VibeToolDeclaration(
      name: 'list_run_tasks',
      description: 'Liste et filtre les tâches récurrentes d’exploitation Run du workspace (cadence, priorité, usage, scope, couches IT et diagramme d’Ishikawa IT).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'cadence': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (continuous, hourly, daily, weekly, monthly, quarterly, onIncident).',
          },
          'priority': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (critical, high, medium, low).',
          },
          'usageKind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (incidentPrevention, maintenance, monitoringAudit, securityCompliance, capacityFinOps, backupRecovery).',
          },
          'scopeLevel': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (global, domain, environment, service).',
          },
          'domainId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine ciblé.',
          },
          'serviceId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par applicatif ciblé.',
          },
          'itLayer': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par couche IT (infrastructure, network, database, messaging, backend, frontend, security, observability).',
          },
          'enabled': <String, Object?>{
            'type': 'boolean',
            'description': 'Filtre optionnel sur les tâches actives (true) ou en pause (false).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_run_task',
      description: 'Lit la fiche complète d’une tâche récurrente Run (id, code RUN-xxx ou titre) avec son usage, son scope résolu (domaines, environnements, applicatifs) et toutes les actions de son diagramme d’Ishikawa IT.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['idOrCode'],
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code (RUN-001) ou titre de la tâche Run à inspecter.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_run_requests',
      description: 'Liste et filtre les demandes Run du workspace (type, statut, impact business/technique, complexité, risque, domaine, applicatif, recherche texte), triées par score de priorisation.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'type': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (incident, defect, productEnhancement, technicalEnhancement, technicalDebt, architecture, aiInitiative).',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (newRequest, triage, qualified, planned, inProgress, resolved, rejected).',
          },
          'businessImpact': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur impact.business (low, medium, high, critical).',
          },
          'technicalImpact': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur impact.technical (low, medium, high, critical).',
          },
          'complexity': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (low, medium, high).',
          },
          'risk': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel (low, medium, high).',
          },
          'domainId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine ciblé.',
          },
          'serviceId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par applicatif ciblé.',
          },
          'onlyBlocked': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, ne retourne que les demandes actuellement bloquées par une autre demande ouverte.',
          },
          'onlySlaBreached': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, ne retourne que les demandes ouvertes en dépassement de SLA.',
          },
          'minStagnantDays': <String, Object?>{
            'type': 'integer',
            'description': 'Si renseigné, ne retourne que les demandes ouvertes stagnantes dans leur statut courant depuis au moins N jours.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_run_request',
      description: 'Lit la fiche complète d’une demande Run (id, code REQ-xxx ou titre) avec sa qualification impact/complexity/risk, son périmètre SI résolu et ses liens (tâches Run, ADR, Spec).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['idOrCode'],
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code (REQ-001) ou titre de la demande Run à inspecter.',
          },
        },
      },
    ),
    ...RunRequestsToolExecutor.declarations,
    // -------------------------------------------------------------------------
    // Lot 3 : Introspection Design fine
    // -------------------------------------------------------------------------
    VibeToolDeclaration(
      name: 'list_value_objects',
      description: 'Liste et inspecte les Value Objects du Shared Kernel et des domaines Design (scalaires et composites, contraintes JSON Schema, règles de normalisation et exemples valides/invalides).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'scope': <String, Object?>{
            'type': 'string',
            'description': 'Portée : "all" (défaut), "shared" (Shared Kernel) ou "domain".',
          },
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur un domaine Design précis.',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par forme (scalar ou composite).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur technicalName, nom, catégorie ou description.',
          },
          'includeDetails': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut le JSON complet (schemaConstraints, fields, examples, normalisations ; true par défaut si query est non vide).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_domain_layer',
      description: 'Inspecte la couche Domain Hexagonale d’un modèle Design (Invariants, State changing, Query, Policy Services, Factory, Domain events, Persistence policy) ou liste la synthèse de tous les modèles documentés si modelIdOrName est omis.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine Design.',
          },
          'modelIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, nom technique ou titre du modèle Design à inspecter.',
          },
          'tab': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel d’un onglet précis (businessRules/rg, invariants, stateChanging, query, policyServices, factory, domainEvents, persistencePolicy).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_design_use_cases',
      description: 'Liste ou inspecte en détail les Use Cases CQRS (10 sections, ports entrant/sortants, événements, erreurs, scénarios Given/When/Then), les Sagas distribuées (diagramme Mermaid, matrice de compensations) et la cartographie par Bounded Context de l’espace Design.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine Design.',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel de section : "all" (défaut), "useCase", "saga" ou "cartography".',
          },
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code (UC-001, SAGA-001) ou nom d’un Use Case ou d’une Saga pour en lire le détail complet.',
          },
          'cqrsType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des Use Cases par nature CQRS (command ou query).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
          'includeDetails': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les 10 sections complètes (true par défaut si idOrCode est renseigné).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_design_endpoints',
      description: 'Liste les points d’entrée entrants (API REST OpenAPI et canaux AsyncAPI SUBSCRIBE/RECEIVE) conçus dans les domaines Design.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine Design.',
          },
          'method': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par méthode HTTP ou AsyncAPI (GET, POST, PUT, PATCH, DELETE, SUBSCRIBE, RECEIVE).',
          },
          'group': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par groupe / ressource.',
          },
          'serviceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par applicatif porteur.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur le chemin, titre, operationId ou messageName.',
          },
          'includeSchemas': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les sources YAML DSL requestSource et responsesSource (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_design_outbound_mappings',
      description: 'Liste les appels sortants externes (REST et AsyncAPI PUBLISH/SEND), ports sortants, politiques de résilience et règles de mapping Anti-Corruption Layer (ACL) des domaines Design.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine Design.',
          },
          'targetService': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par applicatif/système cible (id, code ou nom).',
          },
          'method': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par méthode (GET, POST, PUT, PATCH, DELETE, PUBLISH, SEND).',
          },
          'group': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par groupe.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur le chemin, le port sortant ou le système cible.',
          },
          'includeMappings': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut le détail des tables requestMappings, responseMappings et errorMappings (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_frontend_design_overview',
      description: 'Consulte la conception Frontend Design d’un ou plusieurs domaines (tokens Design System, composants UI atomiques, écrans/formulaires, shells, routes typées, guards, deep links et politique d’erreur).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine Design.',
          },
          'section': <String, Object?>{
            'type': 'string',
            'description': 'Section ciblée : "all" (défaut), "tokens", "components", "screens" ou "navigation".',
          },
          'applicationId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par application frontale (id, serviceCode ou nom).',
          },
          'idOrName': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom d’un écran ou composant précis pour en lire le détail complet.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'run_frontend_navigation_audit',
      description: 'Exécute l’analyse statique de cohérence de navigation Frontend (FrontendNavigationDiagnostics) : références cassées entre shells/routes/écrans/guards, boucles de redirection, routes sans protection et risques d’open-redirect.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur un domaine Design.',
          },
          'applicationId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur une application frontale précise.',
          },
          'severity': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par gravité (error, warning, info).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_tech_stacks_and_environments',
      description: 'Liste les profils de stacks techniques configurés dans le workspace (Backend, Monolithe, BFF, Front Web, Front Mobile et leurs couches Build) ainsi que les environnements logiques par domaine.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des environnements sur un domaine précis.',
          },
          'stackType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des stacks (backendService, monolith, bff, frontWeb, frontMobile).',
          },
          'environmentStatus': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel des environnements (active, deprecated, archived).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_domain_contracts_catalog',
      description: 'Inspecte le catalogue « Modèles & Contrats » d’un domaine applicatif (rubriques, types DSL, titres, versions, services backend, états d’avancement design/validation/code/delivery, complétude attributs/Couche Domain/RG et dérives Spec ↔ Design) avec filtres multi-critères.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine applicatif (défaut : domaine actif).',
          },
          'group': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par rubrique DSL (ex. models, components, dto, message).',
          },
          'type': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par type DSL (model, part, component, createxdto, updatexdto, xresponsedto, xlistitemdto, xquerydto, eventxpayloaddto, eventxenvelopedto, flatfile).',
          },
          'serviceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par service backend (id, serviceCode, nom, ou "global" pour les contrats partagés).',
          },
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Étape de cycle de vie à filtrer (design, validation, code, delivery), à combiner avec status.',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description': 'Statut recherché (pending, inProgress, done).',
          },
          'onlyMissingDomainLayer': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, retourne uniquement les contrats éligibles (model/part/component) sans Couche Domain.',
          },
          'onlyDrifted': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, retourne uniquement les contrats présentant une dérive amont Spec ↔ Design.',
          },
          'includeAttributesSummary': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, inclut la liste synthétique des attributs de chaque contrat retourné.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Filtre texte optionnel sur le nom, le chemin, le titre ou la description.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'update_domain_contract_states',
      description: 'Modifie directement les états d’avancement (design, validation, code, delivery → pending|inProgress|done), la version sémantique (x.y.z) et/ou le service backend d’un ou plusieurs contrats du catalogue (ciblage nominal ou en masse par rubrique, type, service ou tout le domaine).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine (défaut : domaine actif).',
          },
          'contracts': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Liste de noms, chemins (ex. dto.CreateCustomerProfileDto) ou IDs de contrats à mettre à jour.',
          },
          'matchGroup': <String, Object?>{
            'type': 'string',
            'description': 'Filtre en masse par rubrique DSL (models, components, dto, message).',
          },
          'matchType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre en masse par type DSL (model, part, component, createxdto, etc.).',
          },
          'matchService': <String, Object?>{
            'type': 'string',
            'description': 'Filtre en masse par service backend existant (id, serviceCode, nom, ou "global").',
          },
          'applyToAll': <String, Object?>{
            'type': 'boolean',
            'description': 'Met à jour tous les contrats du domaine si true (sans autre filtre).',
          },
          'states': <String, Object?>{
            'type': 'object',
            'description': 'Étapes à mettre à jour (fusion partielle ; les étapes omises restent inchangées).',
            'properties': <String, Object?>{
              'design': <String, Object?>{
                'type': 'string',
                'enum': ['pending', 'inProgress', 'done'],
              },
              'validation': <String, Object?>{
                'type': 'string',
                'enum': ['pending', 'inProgress', 'done'],
              },
              'code': <String, Object?>{
                'type': 'string',
                'enum': ['pending', 'inProgress', 'done'],
              },
              'delivery': <String, Object?>{
                'type': 'string',
                'enum': ['pending', 'inProgress', 'done'],
              },
            },
          },
          'version': <String, Object?>{
            'type': 'string',
            'description': 'Nouvelle version sémantique optionnelle (format x.y.z, ex. 1.0.0).',
          },
          'serviceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Nouveau service backend associé (id, serviceCode, nom, ou "global" pour partager sur tout le domaine).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'audit_domain_contracts_catalog',
      description: 'Audite le catalogue « Modèles & Contrats » d’un domaine : titres manquants, contrats sans attributs, Couches Domain absentes, modèles sans DTOs, types DSL suspects, états incohérents, services inconnus, dérives Spec ↔ Design et violations de Gouvernance Glossaire.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine applicatif (défaut : domaine actif).',
          },
          'serviceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur un service backend précis.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_company_glossary',
      description: 'Consulte le Glossaire d’entreprise (termes canoniques, définitions, synonymes, termes interdits) et les règles de gouvernance terminologique anti-synonymes toxiques.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur les termes, définitions, synonymes ou règles.',
          },
          'domain': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine métier.',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par statut (draft, approved, deprecated).',
          },
          'includeGovernance': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les règles de gouvernance terminologique (true par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_modeling_preferences_and_rules',
      description: 'Consulte les préférences de modélisation d’objets métiers (langues, casse, clés étrangères, audit, profil régional) et le dictionnaire des règles techniques.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'onlyActive': <String, Object?>{
            'type': 'boolean',
            'description': 'Ne retourne que les règles techniques activées (false par défaut).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur les règles techniques.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_domain_iterations',
      description: 'Liste ou inspecte les snapshots d’itérations historisés par domaine Design (baseline active, modèles, Value Objects, Use Cases et Sagas figés).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine Design.',
          },
          'iterationIdOrNumber': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, numéro ou libellé d’une itération précise à inspecter.',
          },
          'includeDetails': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut la liste des modèles, VOs, Use Cases et Sagas figés dans le snapshot.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_build_design_items',
      description: 'Liste les items de suivi Build par domaine (Value Objects, Modèles, Use Cases, Sagas, Composants/Écrans/Routes/Guards Frontend et leur avancement par étape) ainsi que le backlog Build.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainCodeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par domaine Design.',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par nature (valueObject, model, useCase, saga, uiComponent, frontScreen, frontRoute, frontGuard).',
          },
          'stage': <String, Object?>{
            'type': 'string',
            'description': 'Étape à filtrer avec status (design, validation, code, delivery).',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description': 'Statut attendu sur stage (pending, inProgress, done, notDone).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
          'includeBacklog': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut aussi les tickets du backlog Build (true par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_project_audit_report',
      description: 'Consulte le rapport d’audit qualité transversal du projet Spec actif (score de maturité, décision recommandée et constats locaux + IA).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'severity': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par gravité (blocker, critical, warning, info).',
          },
          'category': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par catégorie de constat.',
          },
          'onlyOpen': <String, Object?>{
            'type': 'boolean',
            'description': 'Exclut les constats déjà acquittés (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_collab_sessions_and_stories',
      description: 'Liste les sessions collaboratives passées (Party Mode, Élicitation avancée, Three Amigos) et les User Stories du backlog Build/Run.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel : "all" (défaut), "partyMode", "elicitation", "threeAmigos" ou "userStories".',
          },
          'sessionId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant d’une session précise à inspecter en détail.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
          'includeDetails': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut la synthèse ou les tours détaillés lorsqu’ils sont disponibles.',
          },
        },
      },
    ),
    ...BriefDocumentsToolExecutor.declarations,
    ...CodebaseReadToolExecutor.declarations,
    ...ReverseAutomationToolExecutor.declarations,
    ...DesignBackendCrudToolExecutor.declarations,
  ];

  /// Crée un [VibeAppToolRegistry] complet incluant par défaut les outils Spec, UX, QA et Coûts.
  static VibeAppToolRegistry create({
    required SpecForgeProject? Function() readProject,
    Future<void> Function(SpecForgeProject updated)? onUpdateProject,
    Future<void> Function(SpecForgeStage stage)? onNavigateStage,
    void Function(String? objectId)? onFocusObject,
    void Function({String? objectId, List<String> attributePath})?
    onFocusSelection,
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
    void Function({
      UxForgeStage? stage,
      String? journeyId,
      String? routeId,
      String? screenId,
      String? documentId,
      UxLayoutZoneName? zone,
    })?
    onFocusUxItem,
    List<QaCoherenceIssue> Function(SpecForgeProject project)?
    onRunQaCoherenceAudit,
    void Function({
      QaForgeStage? stage,
      String? fixtureId,
      String? featureId,
      String? scenarioId,
      String? tddSuiteId,
    })?
    onFocusQaItem,
    List<CostCoherenceIssue> Function(SpecForgeProject project)?
    onRunCostCoherenceAudit,
    void Function({
      CostForgeStage? stage,
      String? profileId,
      String? wbsItemId,
      String? runItemId,
      String? riskItemId,
    })?
    onFocusCostItem,
    AdrCatalog Function()? readAdrCatalog,
    AdrFocusSnapshot Function()? readAdrFocus,
    void Function({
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
    })?
    onFocusAdr,
    List<SpecProjectSummary> Function()? readWorkspaceProjects,
    Future<SpecForgeProject?> Function(String projectId)?
    onLoadWorkspaceProject,
    ProjectSearchFilterState Function()? readProjectSearchFilters,
    void Function(ProjectSearchFilterState next)? onApplyProjectSearchFilters,
    Future<bool> Function(String projectId, {String destination})?
    onOpenWorkspaceProject,
    Future<
      ({
        bool renamed,
        String previousName,
        String newName,
        String projectId,
      })
    >
    Function({String? projectId, required String newName})?
    onRenameWorkspaceProject,
    Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
    ContextMapFocusSnapshot Function()? readContextMapFocus,
    ArchitecturePlanViewSnapshot? Function()? readArchitecturePlanSnapshot,
    void Function({
      String? stageName,
      String? domainId,
      bool updateDomainId,
      String? boundedContextId,
      bool updateBoundedContextId,
      CapabilityStrategicType? strategicType,
      bool updateStrategicType,
      String? searchQuery,
      bool updateSearchQuery,
    })?
    onFocusContextMap,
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
    bool includeUxTools = true,
    bool includeQaTools = true,
    bool includeCostTools = true,
    bool includeAdrTools = false,
    bool includeProjectSearchTools = false,
    bool includeContextMapTools = false,
    bool? includeDesignDeepTools,
    bool includeRunTools = false,
    bool includeRunRequestActionTools = false,
    bool includeCodebaseTools = false,
    bool includeReverseAutomationTools = false,
    bool includeDesignBackendCrudTools = false,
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
    bool Function(SpecCoherenceIssue issue)? coherenceIssueFilter,
  }) => build(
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
    readEnterpriseRateCard: readEnterpriseRateCard,
    onRunUxCoherenceAudit: onRunUxCoherenceAudit,
    onFocusUxItem: onFocusUxItem,
    onRunQaCoherenceAudit: onRunQaCoherenceAudit,
    onFocusQaItem: onFocusQaItem,
    onRunCostCoherenceAudit: onRunCostCoherenceAudit,
    onFocusCostItem: onFocusCostItem,
    readAdrCatalog: readAdrCatalog,
    readAdrFocus: readAdrFocus,
    onFocusAdr: onFocusAdr,
    readWorkspaceProjects: readWorkspaceProjects,
    onLoadWorkspaceProject: onLoadWorkspaceProject,
    readProjectSearchFilters: readProjectSearchFilters,
    onApplyProjectSearchFilters: onApplyProjectSearchFilters,
    onOpenWorkspaceProject: onOpenWorkspaceProject,
    onRenameWorkspaceProject: onRenameWorkspaceProject,
    onUpdateDomainCatalog: onUpdateDomainCatalog,
    readActiveDesignDomainId: readActiveDesignDomainId,
    onUpdateDomainContracts: onUpdateDomainContracts,
    readContextMapFocus: readContextMapFocus,
    readArchitecturePlanSnapshot: readArchitecturePlanSnapshot,
    onFocusContextMap: onFocusContextMap,
    readRunCatalog: readRunCatalog,
    readBuildCatalog: readBuildCatalog,
    readWorkshopCollabIndex: readWorkshopCollabIndex,
    readWorkshopCollabCache: readWorkshopCollabCache,
    runRequestsActions: runRequestsActions,
    codebaseRoots: codebaseRoots,
    readNow: readNow,
    toolNames: toolNames,
    includeUxTools: includeUxTools,
    includeQaTools: includeQaTools,
    includeCostTools: includeCostTools,
    includeAdrTools: includeAdrTools,
    includeProjectSearchTools: includeProjectSearchTools,
    includeContextMapTools: includeContextMapTools,
    includeDesignDeepTools: includeDesignDeepTools,
    includeRunTools: includeRunTools,
    includeRunRequestActionTools: includeRunRequestActionTools,
    includeCodebaseTools: includeCodebaseTools,
    includeReverseAutomationTools: includeReverseAutomationTools,
    includeDesignBackendCrudTools: includeDesignBackendCrudTools,
    readReverseImportHistory: readReverseImportHistory,
    onRecordReverseImport: onRecordReverseImport,
    onImportReverseSpecProject: onImportReverseSpecProject,
    onImportReverseSpecDesignCatalog: onImportReverseSpecDesignCatalog,
    reverseImportApprovals: reverseImportApprovals,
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
    coherenceIssueFilter: coherenceIssueFilter,
  );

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
    void Function({String? objectId, List<String> attributePath})?
    onFocusSelection,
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
    void Function({
      UxForgeStage? stage,
      String? journeyId,
      String? routeId,
      String? screenId,
      String? documentId,
      UxLayoutZoneName? zone,
    })?
    onFocusUxItem,
    List<QaCoherenceIssue> Function(SpecForgeProject project)?
    onRunQaCoherenceAudit,
    void Function({
      QaForgeStage? stage,
      String? fixtureId,
      String? featureId,
      String? scenarioId,
      String? tddSuiteId,
    })?
    onFocusQaItem,
    List<CostCoherenceIssue> Function(SpecForgeProject project)?
    onRunCostCoherenceAudit,
    void Function({
      CostForgeStage? stage,
      String? profileId,
      String? wbsItemId,
      String? runItemId,
      String? riskItemId,
    })?
    onFocusCostItem,
    AdrCatalog Function()? readAdrCatalog,
    AdrFocusSnapshot Function()? readAdrFocus,
    void Function({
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
    })?
    onFocusAdr,
    List<SpecProjectSummary> Function()? readWorkspaceProjects,
    Future<SpecForgeProject?> Function(String projectId)?
    onLoadWorkspaceProject,
    ProjectSearchFilterState Function()? readProjectSearchFilters,
    void Function(ProjectSearchFilterState next)? onApplyProjectSearchFilters,
    Future<bool> Function(String projectId, {String destination})?
    onOpenWorkspaceProject,
    Future<
      ({
        bool renamed,
        String previousName,
        String newName,
        String projectId,
      })
    >
    Function({String? projectId, required String newName})?
    onRenameWorkspaceProject,
    Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
    ContextMapFocusSnapshot Function()? readContextMapFocus,
    ArchitecturePlanViewSnapshot? Function()? readArchitecturePlanSnapshot,
    void Function({
      String? stageName,
      String? domainId,
      bool updateDomainId,
      String? boundedContextId,
      bool updateBoundedContextId,
      CapabilityStrategicType? strategicType,
      bool updateStrategicType,
      String? searchQuery,
      bool updateSearchQuery,
    })?
    onFocusContextMap,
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
    })?
    onFindSimilarWorkspaceItems,
    bool Function(SpecCoherenceIssue issue)? coherenceIssueFilter,
  }) {
    final handlers = <String, VibeToolHandler>{
      'get_lexicon_and_synonyms': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final q =
            (call.arguments['query'] as String?)?.trim().toLowerCase() ?? '';
        final terms = q.isEmpty
            ? project.lexicon.terms
            : project.lexicon.terms.where((t) {
                return t.term.toLowerCase().contains(q) ||
                    t.definition.toLowerCase().contains(q) ||
                    t.synonyms.any((s) => s.toLowerCase().contains(q));
              }).toList();
        final companyGlossary = readCompanyGlossary?.call();
        final companyTerms = companyGlossary == null
            ? const <CompanyGlossaryTerm>[]
            : (q.isEmpty
                  ? companyGlossary.terms
                  : companyGlossary.terms
                        .where((t) => t.matchesQuery(q))
                        .toList());
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'termCount': terms.length,
            'terms': [
              for (final t in terms)
                () {
                  final match = companyGlossary?.matchLexiconTerm(t);
                  return <String, Object?>{
                    ...t.toJson(),
                    'existsInCompanyGlossary': match != null,
                    if (match != null)
                      'companyGlossaryMatch': <String, Object?>{
                        'kind': match.kind.name,
                        'id': match.term.id,
                        'term': match.term.term,
                        'status': match.term.status.name,
                      },
                  };
                }(),
            ],
            'ambiguousTerms': project.lexicon.ambiguousTerms,
            'conventions': project.lexicon.conventions,
            if (companyGlossary != null && companyGlossary.hasContent)
              'companyGlossary': <String, Object?>{
                'termCount': companyTerms.length,
                'terms': [for (final t in companyTerms) t.toJson()],
                'conventions': companyGlossary.conventions,
                'ambiguousTerms': companyGlossary.ambiguousTerms,
              },
          },
        );
      },
      'get_requirements_summary': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final moduleFilter =
            (call.arguments['moduleId'] as String?)?.trim() ?? '';
        final priorityRaw =
            (call.arguments['priority'] as String?)?.trim() ?? '';
        final priorityFilter = priorityRaw.isEmpty
            ? null
            : RequirementPriority.fromJson(priorityRaw);
        final reqs = project.cahierDesCharges.functionalRequirements.where((r) {
          if (moduleFilter.isNotEmpty && r.moduleId != moduleFilter) {
            return false;
          }
          if (priorityFilter != null && r.priority != priorityFilter) {
            return false;
          }
          return true;
        }).toList();

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'moduleCount': project.cahierDesCharges.modules.length,
            'modules': [
              for (final m in project.cahierDesCharges.modules) m.toJson(),
            ],
            'functionalRequirementCount': reqs.length,
            'functionalRequirements': [for (final r in reqs) r.toJson()],
            'useCaseCount': project.cahierDesCharges.useCases.length,
            'useCases': [
              for (final u in project.cahierDesCharges.useCases) u.toJson(),
            ],
            'nfrCount':
                project.cahierDesCharges.nonFunctionalRequirements.length,
            'nonFunctionalRequirements': [
              for (final n
                  in project.cahierDesCharges.nonFunctionalRequirements)
                n.toJson(),
            ],
            'implementationStates': <String, Object?>{
              for (final entry in project.implementationStates.entries)
                entry.key: entry.value.name,
            },
          },
        );
      },
      'get_impact_analysis': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final impact = project.impactAnalysis;
        final kindFilter = (call.arguments['targetKind'] as String?)
            ?.trim()
            .toLowerCase();
        final statusFilter = (call.arguments['status'] as String?)
            ?.trim()
            .toLowerCase();
        final findings = [
          for (final f in impact.findings)
            if ((kindFilter == null ||
                    kindFilter.isEmpty ||
                    f.targetKind.name.toLowerCase() == kindFilter) &&
                (statusFilter == null ||
                    statusFilter.isEmpty ||
                    f.status.name.toLowerCase() == statusFilter))
              f.toJson(),
        ];
        final similarities = [
          for (final s in impact.similarities)
            if (statusFilter == null ||
                statusFilter.isEmpty ||
                s.status.name.toLowerCase() == statusFilter)
              s.toJson(),
        ];
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'summary': impact.summary,
            'findingCount': findings.length,
            'similarityCount': similarities.length,
            'riskCount': impact.risks.length,
            'findings': findings,
            'similarities': similarities,
            'risks': impact.risks,
          },
        );
      },
      'get_event_storming': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final es = project.eventStorming;
        final docQuery =
            ((call.arguments['documentIdOrContext'] ??
                        call.arguments['boundedContextId'] ??
                        call.arguments['flowIdOrCode'])
                    as String?)
                ?.trim()
                .toLowerCase() ??
            '';
        final onlyOpenHotspots = call.arguments['onlyOpenHotspots'] == true;
        final includeYaml = call.arguments['includeYaml'] == true;

        final docs = es.documents.where((d) {
          if (docQuery.isNotEmpty &&
              d.id.toLowerCase() != docQuery &&
              d.fileName.toLowerCase() != docQuery &&
              !d.meta.boundedContext.toLowerCase().contains(docQuery)) {
            return false;
          }
          if (onlyOpenHotspots && d.openHotspotCount == 0) {
            return false;
          }
          return true;
        }).toList();

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'dslVersion': EventStormDocument.currentDslVersion,
            'documentCount': docs.length,
            'totalStepCount': es.totalStepCount,
            'totalEventCount': es.totalEventCount,
            'openHotspotCount': es.openHotspotCount,
            'documents': [
              for (final d in docs)
                <String, Object?>{
                  'id': d.id,
                  'fileName': d.fileName,
                  ...d.toDslJson(),
                  if (includeYaml) 'yaml': EventStormingDslCodec.toYaml(d),
                },
            ],
          },
        );
      },
      'inspect_business_object': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final targetKey =
            (call.arguments['objectIdOrName'] as String?)?.trim() ?? '';
        final includeYaml = call.arguments['includeYaml'] == true;
        if (targetKey.isEmpty) {
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'objectCount': project.businessObjects.length,
              'objects': [
                for (final o in project.businessObjects)
                  <String, Object?>{
                    'id': o.id,
                    'name': o.name,
                    'technicalName': o.technicalName,
                    'totalAttributeCount': o.totalAttributeCount,
                    'maxAttributes': BusinessObjectSpec.maxAttributesPerObject,
                    'relationCount': o.relations.length,
                  },
              ],
              if (includeYaml)
                'yamlLight': SpecSchemaDslBridge.toYamlLight(project),
            },
          );
        }
        final found = project.findBusinessObject(targetKey);
        if (found == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Objet métier introuvable : $targetKey',
          );
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'object': found.toJson(),
            'totalAttributeCount': found.totalAttributeCount,
            'maxAttributes': BusinessObjectSpec.maxAttributesPerObject,
            if (includeYaml)
              'yamlLight': SpecSchemaDslBridge.toYamlLight(
                project.copyWith(businessObjects: [found]),
              ),
          },
        );
      },
      'list_sibling_features_business_objects': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        return _executeListSiblingFeaturesBusinessObjects(project, call);
      },
      'list_design_domain_models': (call) async {
        final project = readProject();
        final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
        final modelPrefs =
            readModelPreferences?.call() ??
            project?.businessObjectModelPreferences ??
            BusinessObjectModelPreferences.defaults;
        return _executeListDesignDomainModels(
          project: project,
          catalog: catalog,
          modelPreferences: modelPrefs,
          call: call,
        );
      },
      'list_domain_systems_and_capabilities': (call) async {
        final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
        return _executeListDomainSystemsAndCapabilities(
          catalog: catalog,
          call: call,
        );
      },
      'inspect_system_capabilities': (call) async {
        final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
        return _executeInspectSystemCapabilities(
          catalog: catalog,
          call: call,
        );
      },
      'get_example_mapping': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final objKey = (call.arguments['objectId'] as String?)?.trim() ?? '';
        final resolvedObj = objKey.isEmpty
            ? null
            : project.findBusinessObject(objKey);
        final storyKey =
            (call.arguments['storyIdOrCode'] as String?)
                ?.trim()
                .toLowerCase() ??
            '';
        final onlyOpenQuestions = call.arguments['onlyOpenQuestions'] == true;

        final stories = project.exampleMappings.where((s) {
          if (objKey.isNotEmpty) {
            final directMatch =
                s.targetObjectId == objKey ||
                (resolvedObj != null && s.targetObjectId == resolvedObj.id) ||
                s.rules.any(
                  (r) =>
                      r.targetObjectIds.contains(objKey) ||
                      (resolvedObj != null &&
                          r.targetObjectIds.contains(resolvedObj.id)),
                );
            if (!directMatch) return false;
          }
          if (storyKey.isNotEmpty &&
              s.id.toLowerCase() != storyKey &&
              s.code.toLowerCase() != storyKey &&
              !s.title.toLowerCase().contains(storyKey)) {
            return false;
          }
          if (onlyOpenQuestions && s.openQuestionCount == 0) {
            return false;
          }
          return true;
        }).toList();

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'storyCount': stories.length,
            'openQuestionCount': stories.fold<int>(
              0,
              (sum, s) => sum + s.openQuestionCount,
            ),
            'exampleCount': stories.fold<int>(
              0,
              (sum, s) => sum + s.totalExampleCount,
            ),
            'stories': [for (final s in stories) s.toJson()],
          },
        );
      },
      'get_business_rules': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final objKey = (call.arguments['objectId'] as String?)?.trim() ?? '';
        final resolvedObj = objKey.isEmpty
            ? null
            : project.findBusinessObject(objKey);
        final catRaw = (call.arguments['category'] as String?)?.trim() ?? '';
        final catFilter = catRaw.isEmpty
            ? null
            : BusinessRuleCategory.fromJson(catRaw);

        final rules = project.businessRules.where((r) {
          if (objKey.isNotEmpty) {
            final targetMatch =
                r.targetObjectIds.contains(objKey) ||
                (resolvedObj != null &&
                    r.targetObjectIds.contains(resolvedObj.id));
            if (!targetMatch) return false;
          }
          if (catFilter != null && r.category != catFilter) return false;
          return true;
        }).toList();

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'ruleCount': rules.length,
            'rules': [for (final r in rules) r.toAiJson()],
          },
        );
      },
      'get_debug_entries': (call) async {
        final rawType =
            (call.arguments['type'] as String?)?.trim().toLowerCase() ??
            'error';
        final DebugEntryType? typeFilter = switch (rawType) {
          'error' || 'errors' => DebugEntryType.error,
          'log' || 'logs' => DebugEntryType.log,
          _ => null,
        };
        final query =
            (call.arguments['query'] as String?)?.trim().toLowerCase() ?? '';
        final rawLimit = call.arguments['limit'];
        final limit = (rawLimit is num ? rawLimit.toInt() : 20).clamp(1, 50);

        final filtered = debugEntries.where((entry) {
          if (typeFilter != null && entry.type != typeFilter) return false;
          if (query.isNotEmpty &&
              !entry.message.toLowerCase().contains(query) &&
              !(entry.stackTrace?.toLowerCase().contains(query) ?? false)) {
            return false;
          }
          return true;
        }).toList();
        final recent = filtered.reversed.take(limit).toList();
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'totalEntries': debugEntries.length,
            'returnedCount': recent.length,
            'entries': [
              for (final e in recent)
                <String, Object?>{
                  'timestamp': e.timestamp.toIso8601String(),
                  'type': e.type.name,
                  'message': e.message.length > 500
                      ? '${e.message.substring(0, 500)}…'
                      : e.message,
                  if (e.stackTrace != null) 'stackTrace': e.stackTrace,
                },
            ],
          },
        );
      },
      'run_coherence_audit': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final issues = [
          for (final issue in SpecCoherenceAnalyzer.analyze(
            project,
            companyGlossary: readCompanyGlossary?.call(),
            glossaryGovernance: readGlossaryGovernance?.call(),
            modelPreferences: readModelPreferences?.call(),
          ))
            if (coherenceIssueFilter?.call(issue) ?? true) issue,
        ];
        final errorCount = issues
            .where((i) => i.severity == CoherenceSeverity.error)
            .length;
        final warningCount = issues
            .where((i) => i.severity == CoherenceSeverity.warning)
            .length;
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'issueCount': issues.length,
            'errorCount': errorCount,
            'warningCount': warningCount,
            'issues': [for (final i in issues) i.toJson()],
          },
        );
      },
      'validate_yaml_light_schema': (call) async {
        final yaml = (call.arguments['yaml'] as String?) ?? '';
        if (yaml.trim().isEmpty) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Le paramètre "yaml" est requis.',
          );
        }
        try {
          final parsedNodes = Yaml2JsonSchemasParser().parse(yaml);
          final objects = SpecSchemaDslBridge.fromYamlLight(
            yaml,
            existing: readProject()?.businessObjects ?? const [],
          );
          final warnings = <String>[
            for (final o in objects)
              if (o.exceedsMaxAttributes)
                'L’objet « ${o.name} » (${o.technicalName}) totalise ${o.totalAttributeCount} attributs (seuil recommandé : ${BusinessObjectSpec.maxAttributesPerObject}).',
          ];
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'valid': true,
              'rootNodeCount': parsedNodes.length,
              'objectCount': objects.length,
              if (warnings.isNotEmpty) 'warnings': warnings,
              'objects': [
                for (final o in objects)
                  <String, Object?>{
                    'technicalName': o.technicalName,
                    'totalAttributeCount': o.totalAttributeCount,
                    'maxAttributes': BusinessObjectSpec.maxAttributesPerObject,
                    if (o.exceedsMaxAttributes) 'exceedsMaxAttributes': true,
                  },
              ],
            },
          );
        } on FormatException catch (e) {
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            isError: true,
            data: <String, Object?>{'valid': false, 'error': e.message},
          );
        }
      },
      'extract_array_to_business_object': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final objKey = (call.arguments['objectId'] as String?)?.trim() ?? '';
        final attrName =
            (call.arguments['attributeName'] as String?)?.trim() ?? '';
        final parent = project.findBusinessObject(objKey);
        if (parent == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Objet métier introuvable : $objKey',
          );
        }
        final attr = parent.attributes
            .where((a) => a.name == attrName && a.isArray)
            .firstOrNull;
        if (attr == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'Attribut tableau "$attrName" introuvable sur ${parent.technicalName}.',
          );
        }
        final customName =
            (call.arguments['newObjectName'] as String?)?.trim() ?? '';
        final techName = customName.isNotEmpty
            ? _toPascal(customName)
            : _singularizePascal(attr.name);
        final newId = 'obj_${shortid.generate()}';
        final newAttributes = attr.children.isNotEmpty
            ? [
                ...attr.children,
                BusinessAttribute(
                  id: 'attr_${shortid.generate()}',
                  name: '${_toCamel(parent.technicalName)}Id',
                  type: BusinessAttributeType.reference,
                  required: true,
                  referenceObjectId: parent.id,
                ),
              ]
            : [
                BusinessAttribute(
                  id: 'attr_${shortid.generate()}',
                  name: 'libelle',
                  type: BusinessAttributeType.string,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'attr_${shortid.generate()}',
                  name: '${_toCamel(parent.technicalName)}Id',
                  type: BusinessAttributeType.reference,
                  required: true,
                  referenceObjectId: parent.id,
                ),
              ];
        final newObj = BusinessObjectSpec(
          id: newId,
          name: techName,
          technicalName: techName,
          description:
              'Objet métier dédié extrait du tableau ${parent.technicalName}.${attr.name}.',
          attributes: newAttributes,
        );
        final updatedParent = parent.copyWith(
          attributes: parent.attributes.where((a) => a.id != attr.id).toList(),
          relations: [
            ...parent.relations,
            BusinessRelation(
              id: 'rel_${shortid.generate()}',
              name: attr.name,
              targetObjectId: newId,
              cardinality: BusinessRelationCardinality.oneToMany,
              required: attr.required,
              description: attr.description,
            ),
          ],
        );
        final nextObjects = [
          for (final o in project.businessObjects)
            if (o.id == updatedParent.id) updatedParent else o,
          newObj,
        ];
        if (onUpdateProject != null) {
          await onUpdateProject(project.copyWith(businessObjects: nextObjects));
        }
        onFocusObject?.call(newId);
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'extractedObjectId': newId,
            'technicalName': techName,
            'relationOnParent': '${parent.technicalName}.${attr.name}',
          },
        );
      },
      'focus_stage_or_object': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final stageName = (call.arguments['stage'] as String?)?.trim() ?? '';
        final stage = stageName.isEmpty
            ? project.currentStage
            : SpecForgeStage.fromJson(stageName);
        if (onNavigateStage != null) {
          await onNavigateStage(stage);
        }
        final objKey = (call.arguments['objectId'] as String?)?.trim() ?? '';
        final attrQuery =
            (call.arguments['attributePath'] as String?)?.trim() ?? '';
        String? resolvedId;
        BusinessObjectSpec? targetObj;
        if (objKey.isNotEmpty) {
          targetObj = project.findBusinessObject(objKey);
          if (targetObj == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Objet métier introuvable : $objKey',
            );
          }
          resolvedId = targetObj.id;
        }
        var resolvedAttrPath = const <String>[];
        String? resolvedAttrDotPath;
        if (attrQuery.isNotEmpty) {
          if (targetObj != null) {
            final match = _resolveAttributePath(
              targetObj.attributes,
              attrQuery,
            );
            if (match == null) {
              return VibeToolResult.error(
                callId: call.id,
                name: call.name,
                message:
                    'Attribut "$attrQuery" introuvable sur ${targetObj.technicalName}.',
              );
            }
            resolvedAttrPath = match.ids;
            resolvedAttrDotPath =
                '${targetObj.technicalName}.${match.names.join('.')}';
          } else {
            for (final candidate in project.businessObjects) {
              final match = _resolveAttributePath(
                candidate.attributes,
                attrQuery,
              );
              if (match != null) {
                targetObj = candidate;
                resolvedId = candidate.id;
                resolvedAttrPath = match.ids;
                resolvedAttrDotPath =
                    '${candidate.technicalName}.${match.names.join('.')}';
                break;
              }
            }
            if (resolvedAttrPath.isEmpty) {
              return VibeToolResult.error(
                callId: call.id,
                name: call.name,
                message: 'Attribut "$attrQuery" introuvable dans le modèle.',
              );
            }
          }
        }
        final flowQuery =
            (call.arguments['eventStormFlowId'] as String?)?.trim() ?? '';
        String? resolvedFlowId;
        if (flowQuery.isNotEmpty) {
          final foundDoc = project.eventStorming.findDocument(flowQuery);
          if (foundDoc == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Document Event Storming introuvable : $flowQuery',
            );
          }
          resolvedFlowId = foundDoc.id;
          onFocusEventStormFlow?.call(resolvedFlowId);
        }
        final storyQuery =
            (call.arguments['exampleStoryId'] as String?)?.trim() ?? '';
        String? resolvedStoryId;
        if (storyQuery.isNotEmpty) {
          final needle = storyQuery.toLowerCase();
          final foundStory = project.exampleMappings
              .where(
                (s) =>
                    s.id.toLowerCase() == needle ||
                    s.code.toLowerCase() == needle,
              )
              .firstOrNull;
          if (foundStory == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Tableau Example Mapping introuvable : $storyQuery',
            );
          }
          resolvedStoryId = foundStory.id;
          onFocusExampleStory?.call(resolvedStoryId);
        }
        if (resolvedId != null) {
          if (onFocusSelection != null) {
            onFocusSelection(
              objectId: resolvedId,
              attributePath: resolvedAttrPath,
            );
          } else {
            onFocusObject?.call(resolvedId);
          }
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'stage': stage.name,
            'focusedObjectId': ?resolvedId,
            'focusedEventStormFlowId': ?resolvedFlowId,
            'focusedExampleStoryId': ?resolvedStoryId,
            if (resolvedAttrPath.isNotEmpty)
              'focusedAttributePath': resolvedAttrPath,
            'focusedAttribute': ?resolvedAttrDotPath,
          },
        );
      },
      'filter_business_objects': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final query = (call.arguments['query'] as String?)?.trim() ?? '';
        onFilterBusinessObjects?.call(query);
        final lower = query.toLowerCase();
        var matchingObjects = 0;
        var matchingAttributes = 0;
        for (final obj in project.businessObjects) {
          final objMatches =
              lower.isEmpty ||
              obj.name.toLowerCase().contains(lower) ||
              obj.technicalName.toLowerCase().contains(lower) ||
              obj.description.toLowerCase().contains(lower);
          final attrHits = _countMatchingAttributes(obj.attributes, lower);
          if (objMatches || attrHits > 0) {
            matchingObjects++;
            matchingAttributes += attrHits;
          }
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'query': query,
            'matchingObjectCount': matchingObjects,
            'matchingAttributeCount': matchingAttributes,
          },
        );
      },
      'get_ux_overview': (call) async {
        final rawProject = readProject();
        if (rawProject == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final wholeProject = call.arguments['wholeProject'] == true;
        final project = wholeProject
            ? UxProjectAggregator.buildWholeProjectProjection(rawProject)
            : rawProject;
        final ux = project.uxSpec;
        final personaFilter =
            (call.arguments['personaId'] as String?)?.trim() ?? '';
        final journeys = personaFilter.isEmpty
            ? ux.journeys
            : ux.journeys.where((j) => j.personaId == personaFilter).toList();
        final routes = personaFilter.isEmpty
            ? ux.navigation.routes
            : ux.navigation.routes
                  .where(
                    (r) =>
                        r.allowedPersonaIds.isEmpty ||
                        r.allowedPersonaIds.contains(personaFilter),
                  )
                  .toList();
        final screens = personaFilter.isEmpty
            ? ux.screens
            : ux.screens
                  .where(
                    (s) =>
                        s.personaIds.isEmpty ||
                        s.personaIds.contains(personaFilter),
                  )
                  .toList();
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'scope': wholeProject ? 'wholeProject' : 'activeFeature',
            'activeFeature': <String, Object?>{
              'id': rawProject.activeFeature.id,
              'code': rawProject.activeFeature.code,
              'name': rawProject.activeFeature.name,
              'displayLabel': rawProject.activeFeature.displayLabel,
            },
            'totalFeatureCount': rawProject.totalFeatureCount,
            'currentUxStage': ux.currentStage.name,
            'hasContent': ux.hasContent,
            'journeyCount': journeys.length,
            'journeys': [
              for (final j in journeys)
                <String, Object?>{
                  'id': j.id,
                  'code': j.code,
                  'name': j.name,
                  'personaId': j.personaId,
                  'channel': j.channel.name,
                  'stepCount': j.steps.length,
                  'useCaseIds': j.useCaseIds,
                  'requirementIds': j.requirementIds,
                },
            ],
            'shell': <String, Object?>{
              'shellPattern': ux.navigation.shellPattern.name,
              'hasAppBar': ux.navigation.hasAppBar,
              'hasBreadcrumbs': ux.navigation.hasBreadcrumbs,
              'hasGlobalSearch': ux.navigation.hasGlobalSearch,
              'homeRouteId': ux.navigation.homeRouteId,
              if (ux.navigation.rootShellId.isNotEmpty)
                'rootShellId': ux.navigation.rootShellId,
            },
            'shellCount': ux.navigation.shells.length,
            'shells': [for (final s in ux.navigation.shells) s.toJson()],
            'visualTheme': ux.navigation.visualTheme.toJson(),
            'routeCount': routes.length,
            'routes': [for (final r in routes) r.toJson()],
            'screenCount': screens.length,
            'screens': [
              for (final s in screens)
                <String, Object?>{
                  'id': s.id,
                  'code': s.code,
                  'name': s.name,
                  'routeId': s.routeId,
                  'pattern': s.pattern.name,
                  'primaryObjectId': s.primaryObjectId,
                  'zoneCount': s.zones.length,
                  'actionCount': s.actions.length,
                },
            ],
            'documentCount': ux.documents.length,
            'documents': [
              for (final d in ux.documents)
                <String, Object?>{
                  'id': d.id,
                  'code': d.code,
                  'name': d.name,
                  'routeId': d.routeId,
                  'orientation': d.orientation.name,
                  'defaultFileName': d.effectiveFileName,
                  'primaryObjectId': d.primaryObjectId,
                  'sectionCount': d.sections.length,
                },
            ],
            'coherenceIssueCount': ux.coherenceIssues.length,
          },
        );
      },
      'inspect_ux_screen': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final ux = project.uxSpec;
        String readArg(List<String> keys) {
          for (final key in keys) {
            final v = call.arguments[key];
            if (v is String && v.trim().isNotEmpty) return v.trim();
          }
          return '';
        }

        final needle = readArg(const <String>[
          'idOrCode',
          'screenId',
          'documentId',
          'journeyId',
          'routeId',
          'target',
          'id',
          'code',
          'name',
        ]);

        if (needle.isEmpty) {
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'screenCount': ux.screens.length,
              'documentCount': ux.documents.length,
              'journeyCount': ux.journeys.length,
              'screens': [
                for (final s in ux.screens)
                  <String, Object?>{
                    'id': s.id,
                    'code': s.code,
                    'name': s.name,
                    'routeId': s.routeId,
                    'pattern': s.pattern.name,
                  },
              ],
              'documents': [
                for (final d in ux.documents)
                  <String, Object?>{
                    'id': d.id,
                    'code': d.code,
                    'name': d.name,
                    'routeId': d.routeId,
                    'orientation': d.orientation.name,
                  },
              ],
              'journeys': [
                for (final j in ux.journeys)
                  <String, Object?>{
                    'id': j.id,
                    'code': j.code,
                    'name': j.name,
                    'personaId': j.personaId,
                  },
              ],
            },
          );
        }

        final preferJourney =
            call.arguments['journeyId'] is String &&
            (call.arguments['journeyId'] as String).trim().isNotEmpty;

        if (preferJourney) {
          final journey = ux.findJourney(needle);
          if (journey != null) {
            return VibeToolResult(
              callId: call.id,
              name: call.name,
              data: <String, Object?>{
                'kind': 'journey',
                'journey': journey.toJson(),
              },
            );
          }
        }

        var screen = ux.findScreen(needle);
        if (screen == null) {
          final matchedRoute = ux.navigation.findRoute(needle);
          if (matchedRoute != null) {
            screen = ux.findScreen(matchedRoute.id);
          }
        }
        if (screen != null) {
          final linkedRoute = screen.routeId.isNotEmpty
              ? ux.navigation.findRoute(screen.routeId)
              : null;
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'screen',
              'screen': screen.toJson(),
              if (linkedRoute != null) 'route': linkedRoute.toJson(),
            },
          );
        }

        final doc = ux.findDocument(needle);
        if (doc != null) {
          final linkedRoute = doc.routeId.isNotEmpty
              ? ux.navigation.findRoute(doc.routeId)
              : null;
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'document',
              'document': doc.toJson(),
              if (linkedRoute != null) 'route': linkedRoute.toJson(),
            },
          );
        }

        final journey = ux.findJourney(needle);
        if (journey != null) {
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'journey',
              'journey': journey.toJson(),
            },
          );
        }

        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Écran, document ou parcours UX introuvable : $needle',
        );
      },
      'run_ux_coherence_audit': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final allIssues = onRunUxCoherenceAudit != null
            ? onRunUxCoherenceAudit(project)
            : project.uxSpec.coherenceIssues;
        final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
        final stageFilter = stageRaw.isEmpty
            ? null
            : UxForgeStage.fromJson(stageRaw);
        final issues = stageFilter == null
            ? allIssues
            : allIssues.where((i) => i.stage == stageFilter).toList();
        final errorCount = issues
            .where((i) => i.severity == CoherenceSeverity.error)
            .length;
        final warningCount = issues
            .where((i) => i.severity == CoherenceSeverity.warning)
            .length;
        final infoCount = issues
            .where((i) => i.severity == CoherenceSeverity.info)
            .length;
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'issueCount': issues.length,
            'errorCount': errorCount,
            'warningCount': warningCount,
            'infoCount': infoCount,
            'issues': [for (final i in issues) i.toJson()],
          },
        );
      },
      'focus_ux_item': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final ux = project.uxSpec;
        final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
        final journeyRaw =
            (call.arguments['journeyId'] as String?)?.trim() ?? '';
        final routeRaw = (call.arguments['routeId'] as String?)?.trim() ?? '';
        final shellRaw = (call.arguments['shellId'] as String?)?.trim() ?? '';
        final screenRaw = (call.arguments['screenId'] as String?)?.trim() ?? '';
        final docRaw = (call.arguments['documentId'] as String?)?.trim() ?? '';
        final zoneRaw = (call.arguments['zone'] as String?)?.trim() ?? '';

        UxForgeStage? resolvedStage = stageRaw.isEmpty
            ? null
            : UxForgeStage.fromJson(stageRaw);
        final resolvedJourneyId = journeyRaw.isEmpty
            ? null
            : (ux.findJourney(journeyRaw)?.id ?? journeyRaw);
        final resolvedRouteId = routeRaw.isEmpty
            ? null
            : (ux.navigation.findRoute(routeRaw)?.id ?? routeRaw);
        final resolvedShellId = shellRaw.isEmpty
            ? null
            : (ux.navigation.findShell(shellRaw)?.id ?? shellRaw);
        final resolvedScreenId = screenRaw.isEmpty
            ? null
            : (ux.findScreen(screenRaw)?.id ?? screenRaw);
        final resolvedDocId = docRaw.isEmpty
            ? null
            : (ux.findDocument(docRaw)?.id ?? docRaw);
        final UxLayoutZoneName? resolvedZone = zoneRaw.isEmpty
            ? null
            : UxLayoutZoneName.fromJson(zoneRaw);

        if (resolvedStage == null) {
          if (resolvedDocId != null) {
            resolvedStage = UxForgeStage.documentBlueprints;
          } else if (resolvedScreenId != null || resolvedZone != null) {
            resolvedStage = UxForgeStage.screenBlueprints;
          } else if (resolvedShellId != null) {
            resolvedStage = UxForgeStage.appShell;
          } else if (resolvedRouteId != null) {
            resolvedStage = UxForgeStage.iaNavigation;
          } else if (resolvedJourneyId != null) {
            resolvedStage = UxForgeStage.userJourneys;
          }
        }

        onFocusUxItem?.call(
          stage: resolvedStage,
          journeyId: resolvedJourneyId,
          routeId: resolvedRouteId,
          screenId: resolvedScreenId,
          documentId: resolvedDocId,
          zone: resolvedZone,
        );

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            if (resolvedStage != null) 'stage': resolvedStage.name,
            'focusedJourneyId': ?resolvedJourneyId,
            'focusedRouteId': ?resolvedRouteId,
            'focusedShellId': ?resolvedShellId,
            'focusedDocumentId': ?resolvedDocId,
            'focusedScreenId': ?resolvedScreenId,
            if (resolvedZone != null) 'focusedZone': resolvedZone.name,
          },
        );
      },
      'get_qa_overview': (call) async {
        var project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final featureRef =
            (call.arguments['featureIdOrCode'] as String?)?.trim() ?? '';
        if (featureRef.isNotEmpty) {
          final wanted = featureRef.toLowerCase();
          final feature = project.allFeatures
              .where(
                (f) =>
                    f.id.toLowerCase() == wanted ||
                    f.code.trim().toLowerCase() == wanted ||
                    f.name.trim().toLowerCase() == wanted,
              )
              .firstOrNull;
          if (feature == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Feature introuvable : $featureRef',
            );
          }
          project = project.copyWith(activeFeatureId: feature.id);
        }
        final qa = project.qaSpec;
        final objFilter = (call.arguments['objectId'] as String?)?.trim() ?? '';
        final resolvedObj = objFilter.isEmpty
            ? null
            : project.findBusinessObject(objFilter);
        final moduleFilter =
            (call.arguments['moduleId'] as String?)?.trim() ?? '';

        bool matchesObject(String candidateObjectId) {
          if (objFilter.isEmpty) return true;
          final lower = candidateObjectId.toLowerCase();
          if (lower == objFilter.toLowerCase()) return true;
          if (resolvedObj != null) {
            return lower == resolvedObj.id.toLowerCase() ||
                lower == resolvedObj.technicalName.toLowerCase() ||
                lower == resolvedObj.name.toLowerCase();
          }
          return false;
        }

        final fixtures = objFilter.isEmpty
            ? qa.fixtures
            : qa.fixtures
                  .where((f) => matchesObject(f.businessObjectId))
                  .toList();
        final features = moduleFilter.isEmpty
            ? qa.features
            : qa.features
                  .where(
                    (f) =>
                        f.moduleId.toLowerCase() == moduleFilter.toLowerCase(),
                  )
                  .toList();
        final presenceFilter = TddTestPresence.tryFromJson(
          call.arguments['presence'],
        );
        List<TddTestCaseSpec> casesOf(TddTestSuiteSpec suite) => [
          for (final c in suite.cases)
            if (presenceFilter == null || c.presence == presenceFilter) c,
        ];
        final suites = qa.tddSuites.where((s) {
          if (presenceFilter != null && casesOf(s).isEmpty) return false;
          if (objFilter.isNotEmpty && !matchesObject(s.targetObjectId)) {
            return false;
          }
          if (moduleFilter.isNotEmpty &&
              s.moduleId.toLowerCase() != moduleFilter.toLowerCase()) {
            return false;
          }
          return true;
        }).toList();

        final scenarioCount = features.fold<int>(
          0,
          (sum, f) => sum + f.scenarios.length,
        );
        final tddCaseCount = suites.fold<int>(
          0,
          (sum, s) => sum + casesOf(s).length,
        );
        int countPresence(TddTestPresence? presence) => suites.fold<int>(
          0,
          (sum, s) => sum + casesOf(s).where((c) => c.presence == presence).length,
        );

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'featureId': project.activeFeature.id,
            'featureCode': project.activeFeature.code,
            'currentQaStage': qa.currentStage.name,
            'gherkinLanguage': qa.gherkinLanguage.name,
            'gherkinHeader': qa.gherkinLanguage.gherkinHeader,
            'hasContent': qa.hasContent,
            'fixtureCount': fixtures.length,
            'fixtures': [
              for (final f in fixtures)
                <String, Object?>{
                  'id': f.id,
                  'code': f.code,
                  'name': f.name,
                  'kind': f.kind.name,
                  'businessObjectId': f.businessObjectId,
                  'personaId': f.personaId,
                  'businessRuleIds': f.businessRuleIds,
                  'expectedValid': f.expectedValid,
                  if (f.completeness != null)
                    'completeness': f.completeness!.name,
                  if (f.sourceRef.isNotEmpty) 'sourceRef': f.sourceRef,
                },
            ],
            'featureCount': features.length,
            'scenarioCount': scenarioCount,
            'features': [
              for (final f in features)
                <String, Object?>{
                  'id': f.id,
                  'code': f.code,
                  'title': f.title,
                  'moduleId': f.moduleId,
                  'personaId': f.personaId,
                  'tags': f.tags,
                  'backgroundStepCount': f.backgroundSteps.length,
                  'scenarioCount': f.scenarios.length,
                  'scenarios': [
                    for (final sc in f.scenarios)
                      <String, Object?>{
                        'id': sc.id,
                        'code': sc.code,
                        'title': sc.title,
                        'isOutline': sc.isOutline,
                        'tags': sc.tags,
                        'stepCount': sc.steps.length,
                        'lastRun': ?qa.testRuns[sc.id]?.toJson(),
                        'requirementIds': sc.requirementIds,
                        'useCaseIds': sc.useCaseIds,
                        'businessRuleIds': sc.businessRuleIds,
                        'journeyIds': sc.journeyIds,
                        'screenIds': sc.screenIds,
                        'fixtureIds': sc.fixtureIds,
                      },
                  ],
                },
            ],
            'tddSuiteCount': suites.length,
            'tddCaseCount': tddCaseCount,
            'tddExistingCaseCount': countPresence(TddTestPresence.existing),
            'tddMissingCaseCount': countPresence(TddTestPresence.missing),
            'tddUnknownCaseCount': countPresence(null),
            'tddSuites': [
              for (final s in suites)
                <String, Object?>{
                  'id': s.id,
                  'code': s.code,
                  'name': s.name,
                  'layer': s.layer.name,
                  'targetObjectId': s.targetObjectId,
                  'moduleId': s.moduleId,
                  'caseCount': casesOf(s).length,
                  'cases': [
                    for (final c in casesOf(s))
                      <String, Object?>{
                        'id': c.id,
                        'code': c.code,
                        'order': c.order,
                        'title': c.title,
                        'fixtureId': c.fixtureId,
                        'outcomeKind': c.outcomeKind.name,
                        if (c.presence != null) 'presence': c.presence!.name,
                        if (c.testRef.isNotEmpty) 'testRef': c.testRef,
                        'lastRun': ?qa
                            .testRuns[QaTestReportImporter.caseKey(s.id, c.id)]
                            ?.toJson(),
                        'businessRuleIds': c.businessRuleIds,
                        'requirementIds': c.requirementIds,
                        'screenIds': c.screenIds,
                      },
                  ],
                },
            ],
            'coherenceIssueCount': qa.coherenceIssues.length,
          },
        );
      },
      'inspect_qa_artifact': (call) async {
        var project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final featureRef =
            (call.arguments['featureIdOrCode'] as String?)?.trim() ?? '';
        if (featureRef.isNotEmpty) {
          final wanted = featureRef.toLowerCase();
          final feature = project.allFeatures
              .where(
                (f) =>
                    f.id.toLowerCase() == wanted ||
                    f.code.trim().toLowerCase() == wanted ||
                    f.name.trim().toLowerCase() == wanted,
              )
              .firstOrNull;
          if (feature == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Feature introuvable : $featureRef',
            );
          }
          project = project.copyWith(activeFeatureId: feature.id);
        }
        final qa = project.qaSpec;
        String readArg(List<String> keys) {
          for (final key in keys) {
            final v = call.arguments[key];
            if (v is String && v.trim().isNotEmpty) return v.trim();
          }
          return '';
        }

        final needle = readArg(const <String>[
          'idOrCode',
          'fixtureId',
          'featureId',
          'scenarioId',
          'tddSuiteId',
          'target',
          'id',
          'code',
          'name',
          'title',
        ]);

        if (needle.isEmpty) {
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'gherkinLanguage': qa.gherkinLanguage.name,
              'fixtureCount': qa.fixtures.length,
              'featureCount': qa.features.length,
              'scenarioCount': qa.totalScenarioCount,
              'tddSuiteCount': qa.tddSuites.length,
              'tddCaseCount': qa.totalTddCaseCount,
              'fixtures': [
                for (final f in qa.fixtures)
                  <String, Object?>{
                    'id': f.id,
                    'code': f.code,
                    'name': f.name,
                    'kind': f.kind.name,
                  },
              ],
              'features': [
                for (final f in qa.features)
                  <String, Object?>{
                    'id': f.id,
                    'code': f.code,
                    'title': f.title,
                    'scenarioCount': f.scenarios.length,
                  },
              ],
              'tddSuites': [
                for (final s in qa.tddSuites)
                  <String, Object?>{
                    'id': s.id,
                    'code': s.code,
                    'name': s.name,
                    'layer': s.layer.name,
                    'caseCount': s.cases.length,
                  },
              ],
            },
          );
        }

        final kindHint =
            (call.arguments['kind'] as String?)?.trim().toLowerCase() ?? '';
        final preferFixture =
            kindHint == 'fixture' ||
            (call.arguments['fixtureId'] is String &&
                (call.arguments['fixtureId'] as String).trim().isNotEmpty);
        final preferFeature =
            kindHint == 'feature' ||
            (call.arguments['featureId'] is String &&
                (call.arguments['featureId'] as String).trim().isNotEmpty);
        final preferScenario =
            kindHint == 'scenario' ||
            (call.arguments['scenarioId'] is String &&
                (call.arguments['scenarioId'] as String).trim().isNotEmpty);
        final preferSuite =
            kindHint == 'tddsuite' ||
            kindHint == 'tdd_suite' ||
            kindHint == 'suite' ||
            kindHint == 'tdd' ||
            (call.arguments['tddSuiteId'] is String &&
                (call.arguments['tddSuiteId'] as String).trim().isNotEmpty);

        VibeToolResult? tryFixture() {
          final fixture = qa.findFixture(needle);
          if (fixture == null) return null;
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'fixture',
              'fixture': fixture.toJson(),
            },
          );
        }

        VibeToolResult? tryFeature() {
          final feature = qa.findFeature(needle);
          if (feature == null) return null;
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'feature',
              'gherkinLanguage': qa.gherkinLanguage.name,
              'feature': feature.toJson(),
            },
          );
        }

        VibeToolResult? tryScenario() {
          final matched = _findScenarioInQa(qa, needle);
          if (matched == null) return null;
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'scenario',
              'gherkinLanguage': qa.gherkinLanguage.name,
              'feature': matched.feature.toJson(),
              'scenario': matched.scenario.toJson(),
            },
          );
        }

        VibeToolResult? tryTddSuite() {
          final suite = qa.findTddSuite(needle);
          if (suite != null) {
            return VibeToolResult(
              callId: call.id,
              name: call.name,
              data: <String, Object?>{
                'kind': 'tddSuite',
                'tddSuite': suite.toJson(),
              },
            );
          }
          final matchedCase = _findTddCaseInQa(qa, needle);
          if (matchedCase != null) {
            return VibeToolResult(
              callId: call.id,
              name: call.name,
              data: <String, Object?>{
                'kind': 'tddSuite',
                'tddSuite': matchedCase.suite.toJson(),
                'matchedCase': matchedCase.testCase.toJson(),
              },
            );
          }
          return null;
        }

        final resolvers = <VibeToolResult? Function()>[
          if (preferFixture) tryFixture,
          if (preferFeature) tryFeature,
          if (preferScenario) tryScenario,
          if (preferSuite) tryTddSuite,
          tryFixture,
          tryFeature,
          tryScenario,
          tryTddSuite,
        ];

        for (final resolve in resolvers) {
          final found = resolve();
          if (found != null) return found;
        }

        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Artefact QA introuvable : $needle',
        );
      },
      'run_qa_coherence_audit': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final allIssues = onRunQaCoherenceAudit != null
            ? onRunQaCoherenceAudit(project)
            : project.qaSpec.coherenceIssues;
        final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
        final stageFilter = stageRaw.isEmpty
            ? null
            : QaForgeStage.fromJson(stageRaw);
        final issues = stageFilter == null
            ? allIssues
            : allIssues.where((i) => i.stage == stageFilter).toList();
        final errorCount = issues
            .where((i) => i.severity == CoherenceSeverity.error)
            .length;
        final warningCount = issues
            .where((i) => i.severity == CoherenceSeverity.warning)
            .length;
        final infoCount = issues
            .where((i) => i.severity == CoherenceSeverity.info)
            .length;
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'issueCount': issues.length,
            'errorCount': errorCount,
            'warningCount': warningCount,
            'infoCount': infoCount,
            'issues': [for (final i in issues) i.toJson()],
          },
        );
      },
      'focus_qa_item': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final qa = project.qaSpec;
        final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
        final fixtureRaw =
            (call.arguments['fixtureId'] as String?)?.trim() ?? '';
        final featureRaw =
            (call.arguments['featureId'] as String?)?.trim() ?? '';
        final scenarioRaw =
            (call.arguments['scenarioId'] as String?)?.trim() ?? '';
        final tddSuiteRaw =
            (call.arguments['tddSuiteId'] as String?)?.trim() ?? '';

        QaForgeStage? resolvedStage = stageRaw.isEmpty
            ? null
            : QaForgeStage.fromJson(stageRaw);
        final resolvedFixtureId = fixtureRaw.isEmpty
            ? null
            : (qa.findFixture(fixtureRaw)?.id ?? fixtureRaw);
        var resolvedFeatureId = featureRaw.isEmpty
            ? null
            : (qa.findFeature(featureRaw)?.id ?? featureRaw);

        String? resolvedScenarioId;
        if (scenarioRaw.isNotEmpty) {
          final matched = _findScenarioInQa(qa, scenarioRaw);
          if (matched != null) {
            resolvedScenarioId = matched.scenario.id;
            resolvedFeatureId ??= matched.feature.id;
          } else {
            resolvedScenarioId = scenarioRaw;
          }
        }

        final resolvedTddSuiteId = tddSuiteRaw.isEmpty
            ? null
            : (qa.findTddSuite(tddSuiteRaw)?.id ??
                  _findTddCaseInQa(qa, tddSuiteRaw)?.suite.id ??
                  tddSuiteRaw);

        if (resolvedStage == null) {
          if (resolvedTddSuiteId != null) {
            resolvedStage = QaForgeStage.tddSuites;
          } else if (resolvedFeatureId != null || resolvedScenarioId != null) {
            resolvedStage = QaForgeStage.gherkinFeatures;
          } else if (resolvedFixtureId != null) {
            resolvedStage = QaForgeStage.testFixtures;
          }
        }

        onFocusQaItem?.call(
          stage: resolvedStage,
          fixtureId: resolvedFixtureId,
          featureId: resolvedFeatureId,
          scenarioId: resolvedScenarioId,
          tddSuiteId: resolvedTddSuiteId,
        );

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            if (resolvedStage != null) 'stage': resolvedStage.name,
            'focusedFixtureId': ?resolvedFixtureId,
            'focusedFeatureId': ?resolvedFeatureId,
            'focusedScenarioId': ?resolvedScenarioId,
            'focusedTddSuiteId': ?resolvedTddSuiteId,
          },
        );
      },
      'get_cost_overview': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final cost = project.costSpec;
        final priorityRaw =
            (call.arguments['priority'] as String?)?.trim() ?? '';
        final disciplineRaw =
            (call.arguments['discipline'] as String?)?.trim() ?? '';
        final categoryRaw =
            (call.arguments['category'] as String?)?.trim() ?? '';
        final moduleRaw = (call.arguments['moduleId'] as String?)?.trim() ?? '';

        final priorityFilter = priorityRaw.isEmpty
            ? null
            : RequirementPriority.fromJson(priorityRaw);
        final disciplineFilter = disciplineRaw.isEmpty
            ? null
            : CostDiscipline.fromJson(disciplineRaw);
        final categoryFilter = categoryRaw.isEmpty
            ? null
            : CostRunCategory.fromJson(categoryRaw);

        final filteredWbs = cost.wbsItems.where((w) {
          if (priorityFilter != null && w.priority != priorityFilter) {
            return false;
          }
          if (disciplineFilter != null && w.discipline != disciplineFilter) {
            return false;
          }
          if (moduleRaw.isNotEmpty && w.moduleId != moduleRaw) {
            return false;
          }
          return true;
        }).toList();

        final filteredRuns = cost.runItems.where((r) {
          if (categoryFilter != null && r.category != categoryFilter) {
            return false;
          }
          return true;
        }).toList();

        final issues = onRunCostCoherenceAudit != null
            ? onRunCostCoherenceAudit(project)
            : CostCoherenceAnalyzer.analyze(project);
        final summary = buildCostSummaryJson(cost);
        final uncovered = CostAutoSeeder.findUncoveredArtifacts(project);
        final isWholeProjectView =
            project.totalFeatureCount > 1 &&
            identical(project.costSpec, project.projectCostSpec);
        final mutualization = isWholeProjectView
            ? CostProjectAggregator.buildMutualizationReport(
                project,
              ).toAiJson(project)
            : null;

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'costScopeMode': isWholeProjectView
                ? CostWorkspaceScopeMode.wholeProject.name
                : CostWorkspaceScopeMode.activeFeature.name,
            'mutualization': ?mutualization,
            'currentCostStage': cost.currentStage.name,
            'currency': cost.currency.code,
            'hoursPerDay': cost.hoursPerDay,
            'deliveryMode': cost.deliveryMode.name,
            'targetUsersCount': cost.targetUsersCount,
            'profileCount': cost.profiles.length,
            'wbsItemCount': filteredWbs.length,
            'totalWbsItemCount': cost.wbsItems.length,
            'runItemCount': filteredRuns.length,
            'totalRunItemCount': cost.runItems.length,
            'riskItemCount': cost.riskItems.length,
            'coherenceIssueCount': issues.length,
            'summary': summary,
            'uncoveredArtifacts': uncovered.toJson(),
            'transverseRatios': cost.transverseRatios.toJson(),
            'aiProductivity': cost.aiProductivity.toJson(),
            if (cost.assumptionsNotes.isNotEmpty)
              'assumptionsNotes': cost.assumptionsNotes,
            'profiles': [
              for (final p in cost.profiles)
                <String, Object?>{
                  'id': p.id,
                  'code': p.code,
                  'name': p.name,
                  'seniority': p.seniority,
                  'discipline': p.discipline.name,
                  'internalDailyRate': p.internalDailyRate,
                  'externalDailyRate': p.externalDailyRate,
                  'effectiveDailyRate': _round2(
                    p.effectiveDailyRate(cost.deliveryMode),
                  ),
                },
            ],
            'wbsItems': [
              for (final w in filteredWbs)
                <String, Object?>{
                  'id': w.id,
                  'code': w.code,
                  'title': w.title,
                  'discipline': w.discipline.name,
                  'priority': w.priority.name,
                  'profileId': w.profileId,
                  'tshirtSize': w.tshirtSize.name,
                  'expectedDays': _round2(w.expectedDays),
                  'aiEligible': w.aiEligible,
                  if (w.origin.isNotEmpty) 'origin': w.origin,
                  if (w.moduleId.isNotEmpty) 'moduleId': w.moduleId,
                  if (w.requirementIds.isNotEmpty)
                    'requirementIds': w.requirementIds,
                  if (w.businessObjectIds.isNotEmpty)
                    'businessObjectIds': w.businessObjectIds,
                  if (w.uxScreenIds.isNotEmpty) 'uxScreenIds': w.uxScreenIds,
                  if (w.qaFeatureIds.isNotEmpty) 'qaFeatureIds': w.qaFeatureIds,
                  if (w.tddSuiteIds.isNotEmpty) 'tddSuiteIds': w.tddSuiteIds,
                  if (w.impactFindingIds.isNotEmpty)
                    'impactFindingIds': w.impactFindingIds,
                  if (w.featureIds.isNotEmpty) 'featureIds': w.featureIds,
                  if (w.isSharedCore) 'isSharedCore': w.isSharedCore,
                },
            ],
            'runItems': [
              for (final r in filteredRuns)
                <String, Object?>{
                  'id': r.id,
                  'code': r.code,
                  'name': r.name,
                  'category': r.category.name,
                  'environment': r.environment.name,
                  'billingCycle': r.billingCycle.name,
                  'monthlyCost': _round2(r.monthlyCost),
                  'yearlyCost': _round2(r.yearlyCost),
                  'annualGrowthPct': r.annualGrowthPct,
                  'enabled': r.enabled,
                },
            ],
            'riskItems': [
              for (final r in cost.riskItems)
                <String, Object?>{
                  'id': r.id,
                  'code': r.code,
                  'title': r.title,
                  'probabilityPct': r.probabilityPct,
                  'expectedDays': _round2(r.expectedDays),
                  'expectedFixedCost': _round2(r.expectedFixedCost),
                  'profileId': r.profileId,
                  if (r.linkedHotspotId.isNotEmpty)
                    'linkedHotspotId': r.linkedHotspotId,
                },
            ],
            'coherenceIssues': [for (final i in issues) i.toJson()],
          },
        );
      },
      'inspect_cost_item': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final cost = project.costSpec;

        String readArg(List<String> keys) {
          for (final key in keys) {
            final v = call.arguments[key];
            if (v is String && v.trim().isNotEmpty) return v.trim();
          }
          return '';
        }

        final needle = readArg(const <String>[
          'idOrCode',
          'wbsItemId',
          'runItemId',
          'riskItemId',
          'profileId',
          'target',
          'id',
          'code',
          'name',
          'title',
        ]);

        if (needle.isEmpty) {
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'currency': cost.currency.code,
              'profileCount': cost.profiles.length,
              'wbsItemCount': cost.wbsItems.length,
              'runItemCount': cost.runItems.length,
              'riskItemCount': cost.riskItems.length,
              'profiles': [
                for (final p in cost.profiles)
                  <String, Object?>{
                    'id': p.id,
                    'code': p.code,
                    'name': p.name,
                    'discipline': p.discipline.name,
                  },
              ],
              'wbsItems': [
                for (final w in cost.wbsItems)
                  <String, Object?>{
                    'id': w.id,
                    'code': w.code,
                    'title': w.title,
                    'priority': w.priority.name,
                  },
              ],
              'runItems': [
                for (final r in cost.runItems)
                  <String, Object?>{
                    'id': r.id,
                    'code': r.code,
                    'name': r.name,
                    'category': r.category.name,
                  },
              ],
              'riskItems': [
                for (final r in cost.riskItems)
                  <String, Object?>{
                    'id': r.id,
                    'code': r.code,
                    'title': r.title,
                  },
              ],
            },
          );
        }

        final kindHint =
            (call.arguments['kind'] as String?)?.trim().toLowerCase() ?? '';
        final preferProfile =
            kindHint == 'profile' ||
            kindHint == 'rate' ||
            (call.arguments['profileId'] is String &&
                (call.arguments['profileId'] as String).trim().isNotEmpty);
        final preferWbs =
            kindHint == 'wbs' ||
            kindHint == 'wbsitem' ||
            kindHint == 'build' ||
            (call.arguments['wbsItemId'] is String &&
                (call.arguments['wbsItemId'] as String).trim().isNotEmpty);
        final preferRun =
            kindHint == 'run' ||
            kindHint == 'runitem' ||
            kindHint == 'opex' ||
            (call.arguments['runItemId'] is String &&
                (call.arguments['runItemId'] as String).trim().isNotEmpty);
        final preferRisk =
            kindHint == 'risk' ||
            kindHint == 'riskitem' ||
            (call.arguments['riskItemId'] is String &&
                (call.arguments['riskItemId'] as String).trim().isNotEmpty);

        VibeToolResult? tryWbs() {
          final wbs = cost.findWbsItem(needle);
          if (wbs == null) return null;
          final profile =
              cost.findProfile(wbs.profileId) ??
              cost.resolveProfileForDiscipline(wbs.discipline);
          final dailyRate = profile.effectiveDailyRate(cost.deliveryMode);
          final gainPct = (cost.aiProductivity.enabled && wbs.aiEligible)
              ? cost.aiProductivity.gainPctFor(wbs.discipline)
              : 0.0;
          final aiExpectedDays = wbs.expectedDays * (1.0 - gainPct / 100.0);
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'wbs',
              'currency': cost.currency.code,
              'wbsItem': wbs.toJson(),
              'computed': <String, Object?>{
                'profileName': profile.name,
                'effectiveDailyRate': _round2(dailyRate),
                'expectedDays': _round2(wbs.expectedDays),
                'stdDevDays': _round2(wbs.stdDevDays),
                'classicExpectedCost': _round2(wbs.expectedDays * dailyRate),
                'aiGainPct': gainPct,
                'aiExpectedDays': _round2(aiExpectedDays),
                'aiExpectedCost': _round2(aiExpectedDays * dailyRate),
              },
            },
          );
        }

        VibeToolResult? tryRun() {
          final run = cost.findRunItem(needle);
          if (run == null) return null;
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'run',
              'currency': cost.currency.code,
              'runItem': run.toJson(),
              'computed': <String, Object?>{
                'monthlyCostYear1': _round2(run.monthlyCost),
                'yearlyCostYear1': _round2(run.yearlyCostForYear(1)),
                'yearlyCostYear2': _round2(run.yearlyCostForYear(2)),
                'yearlyCostYear3': _round2(run.yearlyCostForYear(3)),
                'cumulative3Years': _round2(
                  run.yearlyCostForYear(1) +
                      run.yearlyCostForYear(2) +
                      run.yearlyCostForYear(3),
                ),
                'cumulative5Years': _round2(
                  run.yearlyCostForYear(1) +
                      run.yearlyCostForYear(2) +
                      run.yearlyCostForYear(3) +
                      run.yearlyCostForYear(4) +
                      run.yearlyCostForYear(5),
                ),
              },
            },
          );
        }

        VibeToolResult? tryRisk() {
          final risk = cost.findRiskItem(needle);
          if (risk == null) return null;
          final profile =
              cost.findProfile(risk.profileId) ??
              cost.resolveProfileForDiscipline(CostDiscipline.backend);
          final dailyRate = profile.effectiveDailyRate(cost.deliveryMode);
          final emvCost =
              risk.expectedDays * dailyRate + risk.expectedFixedCost;
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'risk',
              'currency': cost.currency.code,
              'riskItem': risk.toJson(),
              'computed': <String, Object?>{
                'profileName': profile.name,
                'effectiveDailyRate': _round2(dailyRate),
                'expectedDays': _round2(risk.expectedDays),
                'expectedFixedCost': _round2(risk.expectedFixedCost),
                'emvTotalCost': _round2(emvCost),
              },
            },
          );
        }

        VibeToolResult? tryProfile() {
          final profile = cost.findProfile(needle);
          if (profile == null) return null;
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'kind': 'profile',
              'currency': cost.currency.code,
              'profile': profile.toJson(),
              'effectiveDailyRate': _round2(
                profile.effectiveDailyRate(cost.deliveryMode),
              ),
            },
          );
        }

        final resolvers = <VibeToolResult? Function()>[
          if (preferWbs) tryWbs,
          if (preferRun) tryRun,
          if (preferRisk) tryRisk,
          if (preferProfile) tryProfile,
          tryWbs,
          tryRun,
          tryRisk,
          tryProfile,
        ];

        for (final resolve in resolvers) {
          final found = resolve();
          if (found != null) return found;
        }

        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Élément FinOps introuvable : $needle',
        );
      },
      'run_cost_coherence_audit': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final allIssues = onRunCostCoherenceAudit != null
            ? onRunCostCoherenceAudit(project)
            : CostCoherenceAnalyzer.analyze(project);
        final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
        final stageFilter = stageRaw.isEmpty
            ? null
            : CostForgeStage.fromJson(stageRaw);
        final issues = stageFilter == null
            ? allIssues
            : allIssues.where((i) => i.stage == stageFilter).toList();
        final errorCount = issues
            .where((i) => i.severity == CoherenceSeverity.error)
            .length;
        final warningCount = issues
            .where((i) => i.severity == CoherenceSeverity.warning)
            .length;
        final infoCount = issues
            .where((i) => i.severity == CoherenceSeverity.info)
            .length;
        final uncovered = CostAutoSeeder.findUncoveredArtifacts(project);
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            if (stageFilter != null) 'stageFilter': stageFilter.name,
            'issueCount': issues.length,
            'errorCount': errorCount,
            'warningCount': warningCount,
            'infoCount': infoCount,
            'issues': [for (final i in issues) i.toJson()],
            'uncoveredArtifacts': uncovered.toJson(),
          },
        );
      },
      'seed_cost_from_project': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final dryRun = call.arguments['dryRun'] == true;
        final applyRateCard =
            call.arguments['applyEnterpriseRateCard'] == true;
        final enterpriseCard =
            readEnterpriseRateCard?.call() ?? EnterpriseRateCard.defaults;

        var workingProject = project;
        if (applyRateCard) {
          workingProject = workingProject.copyWith(
            costSpec: workingProject.costSpec.applyEnterpriseRateCard(
              enterpriseCard,
            ),
          );
        }

        final beforeWbsCount = workingProject.costSpec.wbsItems.length;
        final beforeRunCount = workingProject.costSpec.runItems.length;
        final beforeRiskCount = workingProject.costSpec.riskItems.length;

        final isWholeProjectView =
            project.totalFeatureCount > 1 &&
            identical(project.costSpec, project.projectCostSpec);
        final mutualReport = isWholeProjectView
            ? CostProjectAggregator.buildMutualizationReport(project)
            : null;
        final seeded = CostAutoSeeder.seedFromProject(
          workingProject,
          enterpriseRateCard: enterpriseCard,
          mutualizationReport: mutualReport,
        );
        final updatedProject = workingProject.copyWith(costSpec: seeded.spec);
        final hasSpecChanges = updatedProject.costSpec != project.costSpec;
        var applied = false;
        if (!dryRun && hasSpecChanges && onUpdateProject != null) {
          seeded.spec.validate();
          await onUpdateProject(updatedProject);
          applied = true;
        }

        final addedWbsItems = seeded.spec.wbsItems.skip(beforeWbsCount).toList();
        final addedRunItems = seeded.spec.runItems.skip(beforeRunCount).toList();
        final addedRiskItems = seeded.spec.riskItems
            .skip(beforeRiskCount)
            .toList();

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'dryRun': dryRun,
            'applied': applied,
            'enterpriseRateCardApplied': applyRateCard,
            'addedWbsCount': seeded.addedWbsCount,
            'addedRunCount': seeded.addedRunCount,
            'addedRiskCount': seeded.addedRiskCount,
            'totalAdded': seeded.totalAdded,
            'addedWbsItems': [
              for (final w in addedWbsItems)
                <String, Object?>{
                  'id': w.id,
                  'code': w.code,
                  'title': w.title,
                  'discipline': w.discipline.name,
                  'priority': w.priority.name,
                  'tshirtSize': w.tshirtSize.name,
                  'expectedDays': _round2(w.expectedDays),
                },
            ],
            'addedRunItems': [
              for (final r in addedRunItems)
                <String, Object?>{
                  'id': r.id,
                  'code': r.code,
                  'name': r.name,
                  'category': r.category.name,
                  'environment': r.environment.name,
                  'monthlyCost': _round2(r.monthlyCost),
                },
            ],
            'addedRiskItems': [
              for (final r in addedRiskItems)
                <String, Object?>{
                  'id': r.id,
                  'code': r.code,
                  'title': r.title,
                  'probabilityPct': r.probabilityPct,
                  'expectedDays': _round2(r.expectedDays),
                  if (r.linkedHotspotId.isNotEmpty)
                    'linkedHotspotId': r.linkedHotspotId,
                },
            ],
            'summary': buildCostSummaryJson(seeded.spec),
            'remainingUncoveredArtifacts':
                CostAutoSeeder.findUncoveredArtifacts(updatedProject).toJson(),
          },
        );
      },
      'simulate_cost_scenario': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final baselineSpec = project.costSpec;
        var simSpec = baselineSpec;
        final appliedOverrides = <String, Object?>{};

        if (call.arguments['useEnterpriseRateCard'] == true) {
          final enterpriseCard =
              readEnterpriseRateCard?.call() ?? EnterpriseRateCard.defaults;
          simSpec = simSpec.applyEnterpriseRateCard(enterpriseCard);
          appliedOverrides['useEnterpriseRateCard'] = true;
        }

        final deliveryModeRaw =
            (call.arguments['deliveryMode'] as String?)?.trim() ?? '';
        if (deliveryModeRaw.isNotEmpty) {
          final mode = CostDeliveryMode.fromJson(deliveryModeRaw);
          simSpec = simSpec.copyWith(deliveryMode: mode);
          appliedOverrides['deliveryMode'] = mode.name;
        }

        final rawRateMult = call.arguments['rateMultiplier'];
        if (rawRateMult is num && rawRateMult.isFinite) {
          final mult = rawRateMult.toDouble().clamp(0.1, 5.0);
          simSpec = simSpec.copyWith(
            profiles: [
              for (final p in simSpec.profiles)
                p.copyWith(
                  internalDailyRate: _round2(p.internalDailyRate * mult),
                  externalDailyRate: _round2(p.externalDailyRate * mult),
                ),
            ],
          );
          appliedOverrides['rateMultiplier'] = _round2(mult);
        }

        var nextAi = simSpec.aiProductivity;
        var aiModified = false;
        final rawAiEnabled = call.arguments['aiEnabled'];
        if (rawAiEnabled is bool) {
          nextAi = nextAi.copyWith(enabled: rawAiEnabled);
          appliedOverrides['aiEnabled'] = rawAiEnabled;
          aiModified = true;
        }
        final rawAiMult = call.arguments['aiGainMultiplier'];
        if (rawAiMult is num && rawAiMult.isFinite) {
          final mult = rawAiMult.toDouble().clamp(0.0, 2.0);
          nextAi = nextAi.copyWith(
            backendGainPct: (nextAi.backendGainPct * mult).clamp(0.0, 80.0),
            frontendUxGainPct: (nextAi.frontendUxGainPct * mult).clamp(
              0.0,
              80.0,
            ),
            dataIntegrationGainPct: (nextAi.dataIntegrationGainPct * mult)
                .clamp(0.0, 80.0),
            qaTestingGainPct: (nextAi.qaTestingGainPct * mult).clamp(0.0, 80.0),
            devSecOpsGainPct: (nextAi.devSecOpsGainPct * mult).clamp(0.0, 80.0),
            pmSpecsGainPct: (nextAi.pmSpecsGainPct * mult).clamp(0.0, 80.0),
          );
          appliedOverrides['aiGainMultiplier'] = _round2(mult);
          aiModified = true;
        }
        if (aiModified) {
          simSpec = simSpec.copyWith(aiProductivity: nextAi);
        }

        var nextRatios = simSpec.transverseRatios;
        var ratiosModified = false;
        final rawPm = call.arguments['projectManagementPct'];
        if (rawPm is num && rawPm.isFinite) {
          final v = rawPm.toDouble().clamp(0.0, 200.0);
          nextRatios = nextRatios.copyWith(projectManagementPct: v);
          appliedOverrides['projectManagementPct'] = _round2(v);
          ratiosModified = true;
        }
        final rawArch = call.arguments['architectureDevOpsPct'];
        if (rawArch is num && rawArch.isFinite) {
          final v = rawArch.toDouble().clamp(0.0, 200.0);
          nextRatios = nextRatios.copyWith(architectureDevOpsPct: v);
          appliedOverrides['architectureDevOpsPct'] = _round2(v);
          ratiosModified = true;
        }
        final rawQa = call.arguments['transverseQaPct'];
        if (rawQa is num && rawQa.isFinite) {
          final v = rawQa.toDouble().clamp(0.0, 200.0);
          nextRatios = nextRatios.copyWith(transverseQaPct: v);
          appliedOverrides['transverseQaPct'] = _round2(v);
          ratiosModified = true;
        }
        final rawCont = call.arguments['contingencyPct'];
        if (rawCont is num && rawCont.isFinite) {
          final v = rawCont.toDouble().clamp(0.0, 200.0);
          nextRatios = nextRatios.copyWith(contingencyPct: v);
          appliedOverrides['contingencyPct'] = _round2(v);
          ratiosModified = true;
        }
        if (ratiosModified) {
          simSpec = simSpec.copyWith(transverseRatios: nextRatios);
        }

        final rawExclude = call.arguments['excludePriorities'];
        if (rawExclude is List && rawExclude.isNotEmpty) {
          final excluded = <RequirementPriority>{
            for (final entry in rawExclude)
              if (entry is String && entry.trim().isNotEmpty)
                RequirementPriority.fromJson(entry),
          };
          if (excluded.isNotEmpty) {
            simSpec = simSpec.copyWith(
              wbsItems: [
                for (final w in simSpec.wbsItems)
                  if (!excluded.contains(w.priority)) w,
              ],
            );
            appliedOverrides['excludePriorities'] = [
              for (final p in excluded) p.name,
            ];
          }
        }

        final includeDisabledRuns =
            call.arguments['includeDisabledRunItems'] == true;
        final rawGrowthDelta = call.arguments['runGrowthDeltaPct'];
        final hasGrowthDelta =
            rawGrowthDelta is num && rawGrowthDelta.isFinite;
        if (includeDisabledRuns || hasGrowthDelta) {
          final growthDelta = hasGrowthDelta ? rawGrowthDelta.toDouble() : 0.0;
          simSpec = simSpec.copyWith(
            runItems: [
              for (final r in simSpec.runItems)
                r.copyWith(
                  enabled: includeDisabledRuns ? true : r.enabled,
                  annualGrowthPct: (r.annualGrowthPct + growthDelta).clamp(
                    -50.0,
                    500.0,
                  ),
                ),
            ],
          );
          if (includeDisabledRuns) {
            appliedOverrides['includeDisabledRunItems'] = true;
          }
          if (hasGrowthDelta) {
            appliedOverrides['runGrowthDeltaPct'] = _round2(growthDelta);
          }
        }

        final baseCalc = CostCalculator.compute(baselineSpec);
        final simCalc = CostCalculator.compute(simSpec);

        Map<String, Object?> deltaMetric(double baseVal, double simVal) {
          final diff = simVal - baseVal;
          final pct = baseVal.abs() > 1e-6 ? (diff / baseVal) * 100.0 : 0.0;
          return <String, Object?>{
            'baseline': _round2(baseVal),
            'simulated': _round2(simVal),
            'delta': _round2(diff),
            'deltaPct': _round2(pct),
          };
        }

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'currency': simSpec.currency.code,
            'appliedOverrides': appliedOverrides,
            'baseline': buildCostSummaryJson(baselineSpec),
            'simulated': buildCostSummaryJson(simSpec),
            'deltas': <String, Object?>{
              'mvpCost': deltaMetric(
                baseCalc.mvpLot.effectiveTotalCost,
                simCalc.mvpLot.effectiveTotalCost,
              ),
              'v1Cost': deltaMetric(
                baseCalc.v1Lot.effectiveTotalCost,
                simCalc.v1Lot.effectiveTotalCost,
              ),
              'fullBuildDays': deltaMetric(
                baseCalc.fullLot.effectiveTotalDays,
                simCalc.fullLot.effectiveTotalDays,
              ),
              'fullBuildCost': deltaMetric(
                baseCalc.fullLot.effectiveTotalCost,
                simCalc.fullLot.effectiveTotalCost,
              ),
              'fullP80Cost': deltaMetric(
                baseCalc.fullLot.effectiveP80Cost,
                simCalc.fullLot.effectiveP80Cost,
              ),
              'yearlyRunYear1': deltaMetric(
                baseCalc.yearlyRunYear1,
                simCalc.yearlyRunYear1,
              ),
              'cumulativeRun3Years': deltaMetric(
                baseCalc.cumulativeRun3Years,
                simCalc.cumulativeRun3Years,
              ),
              'riskEmvCost': deltaMetric(
                baseCalc.riskEmvCost,
                simCalc.riskEmvCost,
              ),
              'tco1Year': deltaMetric(baseCalc.tco1Year, simCalc.tco1Year),
              'tco3Years': deltaMetric(baseCalc.tco3Years, simCalc.tco3Years),
              'tco5Years': deltaMetric(baseCalc.tco5Years, simCalc.tco5Years),
            },
          },
        );
      },
      'get_enterprise_rate_card': (call) async {
        final workspaceCard = readEnterpriseRateCard?.call();
        final card = workspaceCard ?? EnterpriseRateCard.defaults;
        final compareWithProject =
            call.arguments['compareWithProject'] != false;
        final project = readProject();

        Map<String, Object?>? comparison;
        if (compareWithProject && project != null) {
          final cost = project.costSpec;
          final profileDiffs = <Map<String, Object?>>[];
          final missingInProject = <Map<String, Object?>>[];
          final matchedProjectIds = <String>{};

          for (final entProfile in card.profiles) {
            final projProfile =
                cost.findProfile(entProfile.id) ??
                cost.findProfile(entProfile.code);
            if (projProfile == null) {
              missingInProject.add(<String, Object?>{
                'id': entProfile.id,
                'code': entProfile.code,
                'name': entProfile.name,
                'discipline': entProfile.discipline.name,
              });
              continue;
            }
            matchedProjectIds.add(projProfile.id);
            final internalDelta =
                projProfile.internalDailyRate - entProfile.internalDailyRate;
            final externalDelta =
                projProfile.externalDailyRate - entProfile.externalDailyRate;
            if (internalDelta.abs() > 0.01 || externalDelta.abs() > 0.01) {
              profileDiffs.add(<String, Object?>{
                'id': projProfile.id,
                'code': projProfile.code,
                'name': projProfile.name,
                'projectInternalDailyRate': projProfile.internalDailyRate,
                'enterpriseInternalDailyRate': entProfile.internalDailyRate,
                'internalDelta': _round2(internalDelta),
                'projectExternalDailyRate': projProfile.externalDailyRate,
                'enterpriseExternalDailyRate': entProfile.externalDailyRate,
                'externalDelta': _round2(externalDelta),
              });
            }
          }

          final extraInProject = <Map<String, Object?>>[
            for (final p in cost.profiles)
              if (!matchedProjectIds.contains(p.id))
                <String, Object?>{
                  'id': p.id,
                  'code': p.code,
                  'name': p.name,
                  'discipline': p.discipline.name,
                  'internalDailyRate': p.internalDailyRate,
                  'externalDailyRate': p.externalDailyRate,
                },
          ];

          final currencyDiff = cost.currency != card.currency;
          final deliveryModeDiff =
              cost.deliveryMode != card.defaultDeliveryMode;
          final ratiosDiff = cost.transverseRatios != card.transverseRatios;
          final aiDiff = cost.aiProductivity != card.aiProductivity;
          comparison = <String, Object?>{
            'hasDivergence':
                currencyDiff ||
                deliveryModeDiff ||
                ratiosDiff ||
                aiDiff ||
                profileDiffs.isNotEmpty ||
                missingInProject.isNotEmpty ||
                extraInProject.isNotEmpty,
            'currencyDiff': currencyDiff
                ? <String, Object?>{
                    'project': cost.currency.code,
                    'enterprise': card.currency.code,
                  }
                : null,
            'deliveryModeDiff': deliveryModeDiff
                ? <String, Object?>{
                    'project': cost.deliveryMode.name,
                    'enterprise': card.defaultDeliveryMode.name,
                  }
                : null,
            'transverseRatiosDiffer': ratiosDiff,
            'aiProductivityDiffers': aiDiff,
            'profileRateDiffs': profileDiffs,
            'missingProfilesInProject': missingInProject,
            'extraProfilesInProject': extraInProject,
          };
        }

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'source': workspaceCard != null ? 'workspace' : 'defaults',
            'rateCard': card.toJson(),
            'averageDailyRate': _round2(
              card.averageDailyRate(card.defaultDeliveryMode),
            ),
            'projectComparison': ?comparison,
          },
        );
      },
      'focus_cost_item': (call) async {
        final project = readProject();
        if (project == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Aucun projet actif.',
          );
        }
        final cost = project.costSpec;
        final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
        final genericRaw =
            (call.arguments['idOrCode'] as String?)?.trim() ?? '';
        final profileRaw =
            (call.arguments['profileId'] as String?)?.trim() ?? '';
        final wbsRaw = (call.arguments['wbsItemId'] as String?)?.trim() ?? '';
        final runRaw = (call.arguments['runItemId'] as String?)?.trim() ?? '';
        final riskRaw = (call.arguments['riskItemId'] as String?)?.trim() ?? '';

        CostForgeStage? resolvedStage = stageRaw.isEmpty
            ? null
            : CostForgeStage.fromJson(stageRaw);
        String? resolvedProfileId = profileRaw.isEmpty
            ? null
            : (cost.findProfile(profileRaw)?.id ?? profileRaw);
        String? resolvedWbsItemId = wbsRaw.isEmpty
            ? null
            : (cost.findWbsItem(wbsRaw)?.id ?? wbsRaw);
        String? resolvedRunItemId = runRaw.isEmpty
            ? null
            : (cost.findRunItem(runRaw)?.id ?? runRaw);
        String? resolvedRiskItemId = riskRaw.isEmpty
            ? null
            : (cost.findRiskItem(riskRaw)?.id ?? riskRaw);

        if (genericRaw.isNotEmpty) {
          final matchedWbs = cost.findWbsItem(genericRaw);
          final matchedRun = matchedWbs == null
              ? cost.findRunItem(genericRaw)
              : null;
          final matchedRisk = (matchedWbs == null && matchedRun == null)
              ? cost.findRiskItem(genericRaw)
              : null;
          final matchedProfile =
              (matchedWbs == null && matchedRun == null && matchedRisk == null)
              ? cost.findProfile(genericRaw)
              : null;
          if (matchedWbs != null) {
            resolvedWbsItemId ??= matchedWbs.id;
          } else if (matchedRun != null) {
            resolvedRunItemId ??= matchedRun.id;
          } else if (matchedRisk != null) {
            resolvedRiskItemId ??= matchedRisk.id;
          } else if (matchedProfile != null) {
            resolvedProfileId ??= matchedProfile.id;
          }
        }

        if (resolvedStage == null) {
          if (resolvedRiskItemId != null) {
            resolvedStage = CostForgeStage.tcoReviewExport;
          } else if (resolvedRunItemId != null) {
            resolvedStage = CostForgeStage.runOpex;
          } else if (resolvedWbsItemId != null) {
            resolvedStage = CostForgeStage.buildWbs;
          } else if (resolvedProfileId != null) {
            resolvedStage = CostForgeStage.rateCardAssumptions;
          }
        }

        onFocusCostItem?.call(
          stage: resolvedStage,
          profileId: resolvedProfileId,
          wbsItemId: resolvedWbsItemId,
          runItemId: resolvedRunItemId,
          riskItemId: resolvedRiskItemId,
        );

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            if (resolvedStage != null) 'stage': resolvedStage.name,
            'focusedProfileId': ?resolvedProfileId,
            'focusedWbsItemId': ?resolvedWbsItemId,
            'focusedRunItemId': ?resolvedRunItemId,
            'focusedRiskItemId': ?resolvedRiskItemId,
          },
        );
      },
      'inspect_adr': (call) async {
        final adrCatalog = readAdrCatalog?.call() ?? AdrCatalog.empty;
        final domainCatalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
        final focusSnapshot = readAdrFocus?.call();
        final currentSelection = _buildAdrCurrentSelectionJson(
          focus: focusSnapshot,
          adrCatalog: adrCatalog,
          domainCatalog: domainCatalog,
        );

        final idOrCode =
            (call.arguments['idOrCode'] as String?)?.trim() ?? '';
        if (idOrCode.isNotEmpty) {
          final record = adrCatalog.findRecord(idOrCode);
          if (record == null) {
            final available = adrCatalog.records
                .map((r) => '${r.code} (${r.id})')
                .join(', ');
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message:
                  'Aucun ADR ne correspond à "$idOrCode". '
                  '${available.isEmpty ? 'Le catalogue ADR est vide.' : 'Disponibles : $available.'}',
            );
          }
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'adr': <String, Object?>{
                'code': record.code,
                ...record.toJson(),
              },
              'resolvedScope': _buildAdrResolvedScopeJson(
                record,
                domainCatalog: domainCatalog,
                adrCatalog: adrCatalog,
              ),
              'currentSelection': currentSelection,
            },
          );
        }

        final scopeRaw = (call.arguments['scope'] as String?)?.trim() ?? '';
        final domainRaw =
            (call.arguments['domainId'] as String?)?.trim() ?? '';
        final includeWorkspace =
            call.arguments['includeWorkspace'] as bool? ?? false;
        final kindRaw = (call.arguments['kind'] as String?)?.trim() ?? '';
        final statusRaw = (call.arguments['status'] as String?)?.trim() ?? '';
        final categoryRaw =
            (call.arguments['category'] as String?)?.trim() ?? '';
        final query = (call.arguments['query'] as String?)?.trim() ?? '';

        final filterScope =
            scopeRaw.isEmpty || scopeRaw.toLowerCase() == 'all'
            ? null
            : AdrScope.fromJson(scopeRaw);
        final resolvedDomain = _resolveDomainInCatalog(
          domainCatalog,
          domainRaw,
        );
        final filterDomainId = resolvedDomain?.id ??
            (domainRaw.isEmpty ? null : domainRaw);
        final filterKind = kindRaw.isEmpty || kindRaw.toLowerCase() == 'all'
            ? null
            : AdrKind.fromJson(kindRaw);
        final filterStatus =
            statusRaw.isEmpty || statusRaw.toLowerCase() == 'all'
            ? null
            : AdrStatus.fromJson(statusRaw);
        final filterCategory =
            categoryRaw.isEmpty || categoryRaw.toLowerCase() == 'all'
            ? null
            : AdrCategory.fromJson(categoryRaw);

        final matching = adrCatalog.records.where((r) {
          if (filterScope != null && r.scope != filterScope) return false;
          if (filterDomainId != null) {
            final matchesDomain =
                r.scope == AdrScope.domain && r.domainId == filterDomainId;
            final matchesWorkspace =
                includeWorkspace && r.scope == AdrScope.workspace;
            if (!matchesDomain && !matchesWorkspace) return false;
          }
          if (filterKind != null && r.kind != filterKind) return false;
          if (filterStatus != null && r.status != filterStatus) return false;
          if (filterCategory != null && r.category != filterCategory) {
            return false;
          }
          if (query.isNotEmpty && !r.matchesQuery(query)) return false;
          return true;
        }).toList();

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'recordCount': matching.length,
            'totalCatalogCount': adrCatalog.records.length,
            'currentSelection': currentSelection,
            'records': <Object?>[
              for (final r in matching)
                <String, Object?>{
                  'id': r.id,
                  'code': r.code,
                  'number': r.number,
                  'title': r.title,
                  'status': r.status.name,
                  'statusLabel': r.status.label,
                  'resolvedScope': _buildAdrResolvedScopeJson(
                    r,
                    domainCatalog: domainCatalog,
                    adrCatalog: adrCatalog,
                  ),
                  if (r.decision.isNotEmpty) 'decision': r.decision,
                  if (r.tags.isNotEmpty) 'tags': r.tags,
                },
            ],
          },
        );
      },
      'focus_adr': (call) async {
        final adrCatalog = readAdrCatalog?.call() ?? AdrCatalog.empty;
        final domainCatalog = readDomainCatalog?.call() ?? DomainCatalog.empty;

        final idOrCode =
            (call.arguments['idOrCode'] as String?)?.trim() ?? '';
        ArchitectureDecisionRecord? resolvedAdr;
        if (idOrCode.isNotEmpty) {
          resolvedAdr = adrCatalog.findRecord(idOrCode);
          if (resolvedAdr == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Aucun ADR ne correspond à "$idOrCode".',
            );
          }
        }

        final hasScopeArg = call.arguments.containsKey('scope');
        final scopeRaw = (call.arguments['scope'] as String?)?.trim() ?? '';
        final updateScope = hasScopeArg && scopeRaw.isNotEmpty;
        final AdrScope? targetScope = !updateScope
            ? null
            : (scopeRaw.toLowerCase() == 'all' ||
                      scopeRaw.toLowerCase() == 'tous'
                  ? null
                  : AdrScope.fromJson(scopeRaw));

        final hasDomainArg = call.arguments.containsKey('domainId');
        final domainRaw =
            (call.arguments['domainId'] as String?)?.trim() ?? '';
        FunctionalDomain? resolvedDomain;
        if (domainRaw.isNotEmpty &&
            domainRaw.toLowerCase() != 'all' &&
            domainRaw.toLowerCase() != 'null') {
          resolvedDomain = _resolveDomainInCatalog(domainCatalog, domainRaw);
          if (resolvedDomain == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Aucun domaine ne correspond à "$domainRaw".',
            );
          }
        } else if (targetScope == AdrScope.domain &&
            resolvedAdr?.domainId != null) {
          resolvedDomain = _resolveDomainInCatalog(
            domainCatalog,
            resolvedAdr!.domainId!,
          );
        }
        final updateDomainId =
            hasDomainArg ||
            (updateScope && targetScope != AdrScope.domain) ||
            (targetScope == AdrScope.domain && resolvedDomain != null);
        final String? targetDomainId = targetScope == AdrScope.workspace
            ? null
            : resolvedDomain?.id;

        final kindRaw = (call.arguments['kind'] as String?)?.trim() ?? '';
        final updateKind = kindRaw.isNotEmpty;
        final AdrKind? targetKind =
            !updateKind || kindRaw.toLowerCase() == 'all'
            ? null
            : AdrKind.fromJson(kindRaw);

        final statusRaw = (call.arguments['status'] as String?)?.trim() ?? '';
        final updateStatus = statusRaw.isNotEmpty;
        final AdrStatus? targetStatus =
            !updateStatus || statusRaw.toLowerCase() == 'all'
            ? null
            : AdrStatus.fromJson(statusRaw);

        final categoryRaw =
            (call.arguments['category'] as String?)?.trim() ?? '';
        final updateCategory = categoryRaw.isNotEmpty;
        final AdrCategory? targetCategory =
            !updateCategory || categoryRaw.toLowerCase() == 'all'
            ? null
            : AdrCategory.fromJson(categoryRaw);

        onFocusAdr?.call(
          adrId: resolvedAdr?.id,
          scope: targetScope,
          updateScope: updateScope,
          domainId: targetDomainId,
          updateDomainId: updateDomainId,
          kind: targetKind,
          updateKind: updateKind,
          status: targetStatus,
          updateStatus: updateStatus,
          category: targetCategory,
          updateCategory: updateCategory,
        );

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            if (resolvedAdr != null) ...<String, Object?>{
              'focusedAdrId': resolvedAdr.id,
              'focusedAdrCode': resolvedAdr.code,
              'focusedAdrTitle': resolvedAdr.title,
              'resolvedScope': _buildAdrResolvedScopeJson(
                resolvedAdr,
                domainCatalog: domainCatalog,
                adrCatalog: adrCatalog,
              ),
            },
            if (updateScope)
              'activeScopeFilter': targetScope?.name ?? 'all',
            if (updateDomainId && targetDomainId != null)
              'focusedDomainId': targetDomainId,
            if (updateKind) 'activeKindFilter': targetKind?.name ?? 'all',
            if (updateStatus) 'activeStatusFilter': targetStatus?.name ?? 'all',
            if (updateCategory)
              'activeCategoryFilter': targetCategory?.name ?? 'all',
          },
        );
      },
      'list_workspace_projects': (call) async {
        final projects = readWorkspaceProjects?.call() ?? const [];
        final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
        final currentFilters =
            readProjectSearchFilters?.call() ??
            ProjectSearchFilterState.initial;
        final now = (readNow ?? DateTime.now)();
        return ProjectSearchToolExecutor.executeListWorkspaceProjects(
          call: call,
          projects: projects,
          catalog: catalog,
          activeProject: readProject(),
          currentFilters: currentFilters,
          now: now,
        );
      },
      'search_across_projects': (call) async {
        final projects = readWorkspaceProjects?.call() ?? const [];
        final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
        return ProjectSearchToolExecutor.executeSearchAcrossProjects(
          call: call,
          projects: projects,
          catalog: catalog,
          activeProject: readProject(),
          loadProject:
              onLoadWorkspaceProject ?? ((_) async => null),
          hybridSearch: onHybridSearchWorkspace,
        );
      },
      'semantic_search_workspace': (call) async {
        if (onHybridSearchWorkspace == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'L’index hybride du workspace n’est pas actif dans ce contexte.',
          );
        }
        final rawQuery = (call.arguments['query'] as String?)?.trim() ?? '';
        if (rawQuery.isEmpty) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Le paramètre "query" est obligatoire et non vide.',
          );
        }
        Set<String> readStrings(Object? raw) {
          if (raw is! List) return const <String>{};
          return <String>{
            for (final item in raw)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          };
        }

        final rawKinds = readStrings(call.arguments['entityKinds']);
        final entityKinds = <HybridEntityKind>{
          for (final k in rawKinds)
            if (HybridEntityKind.tryFromId(k) != null)
              HybridEntityKind.tryFromId(k)!,
        };
        final rawLimit = call.arguments['limit'];
        final limit = rawLimit is num ? rawLimit.toInt().clamp(1, 50) : 15;
        final rawMinScore = call.arguments['minScore'];
        final minScore = rawMinScore is num
            ? rawMinScore.toDouble().clamp(0.0, 100.0)
            : 18.0;
        final response = await onHybridSearchWorkspace(
          HybridSearchQuery(
            query: rawQuery,
            scopes: readStrings(call.arguments['scopes']),
            entityKinds: entityKinds,
            projectIds: readStrings(call.arguments['projectIds']),
            domainIds: readStrings(call.arguments['domainIds']),
            mode: HybridSearchMode.fromId(call.arguments['mode'] as String?),
            limit: limit,
            minScore: minScore,
          ),
        );
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'query': response.query,
            'effectiveMode': response.effectiveMode.id,
            'usedVectors': response.usedVectors,
            if (response.modelKey.isNotEmpty) 'modelKey': response.modelKey,
            'totalIndexedDocs': response.totalIndexedDocs,
            'totalVectorizedDocs': response.totalVectorizedDocs,
            'durationMs': response.durationMs,
            'hitCount': response.hits.length,
            'hits': <Object?>[for (final h in response.hits) h.toToolJson()],
          },
        );
      },
      'find_similar_workspace_items': (call) async {
        if (onFindSimilarWorkspaceItems == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'L’index hybride du workspace n’est pas actif dans ce contexte.',
          );
        }
        Set<String> readStrings(Object? raw) {
          if (raw is! List) return const <String>{};
          return <String>{
            for (final item in raw)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          };
        }

        final entityKind = HybridEntityKind.tryFromId(
          call.arguments['entityKind'] as String?,
        );
        final entityId = (call.arguments['entityId'] as String?)?.trim();
        final code = (call.arguments['code'] as String?)?.trim();
        final projectId = (call.arguments['projectId'] as String?)?.trim();
        final text = (call.arguments['text'] as String?)?.trim();
        if ((text == null || text.isEmpty) &&
            (entityId == null || entityId.isEmpty) &&
            (code == null || code.isEmpty)) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'Indique soit "text", soit "entityId" ou "code" pour trouver des artefacts similaires.',
          );
        }
        final targetKinds = <HybridEntityKind>{
          for (final k in readStrings(call.arguments['targetEntityKinds']))
            if (HybridEntityKind.tryFromId(k) != null)
              HybridEntityKind.tryFromId(k)!,
        };
        final rawLimit = call.arguments['limit'];
        final limit = rawLimit is num ? rawLimit.toInt().clamp(1, 30) : 10;
        final rawMinScore = call.arguments['minScore'];
        final minScore = rawMinScore is num
            ? rawMinScore.toDouble().clamp(0.0, 100.0)
            : 35.0;
        final response = await onFindSimilarWorkspaceItems(
          entityKind: entityKind,
          entityId: entityId,
          code: code,
          projectId: projectId,
          text: text,
          scopes: readStrings(call.arguments['scopes']),
          targetEntityKinds: targetKinds,
          limit: limit,
          minScore: minScore,
        );
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'effectiveMode': response.effectiveMode.id,
            'usedVectors': response.usedVectors,
            'durationMs': response.durationMs,
            'hitCount': response.hits.length,
            'items': <Object?>[for (final h in response.hits) h.toToolJson()],
          },
        );
      },
      'inspect_workspace_project': (call) async {
        final projects = readWorkspaceProjects?.call() ?? const [];
        final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
        return ProjectSearchToolExecutor.executeInspectWorkspaceProject(
          call: call,
          projects: projects,
          catalog: catalog,
          activeProject: readProject(),
          loadProject:
              onLoadWorkspaceProject ?? ((_) async => null),
        );
      },
      'apply_project_search_filters': (call) async {
        final projects = readWorkspaceProjects?.call() ?? const [];
        final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
        final currentFilters =
            readProjectSearchFilters?.call() ??
            ProjectSearchFilterState.initial;
        final now = (readNow ?? DateTime.now)();
        return ProjectSearchToolExecutor.executeApplyProjectSearchFilters(
          call: call,
          projects: projects,
          catalog: catalog,
          activeProject: readProject(),
          currentFilters: currentFilters,
          onApplyFilters: onApplyProjectSearchFilters ?? ((_) {}),
          now: now,
        );
      },
      'open_workspace_project': (call) async {
        final projects = readWorkspaceProjects?.call() ?? const [];
        final opener = onOpenWorkspaceProject;
        if (opener == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'L’ouverture directe de projet n’est pas disponible dans ce contexte.',
          );
        }
        return ProjectSearchToolExecutor.executeOpenWorkspaceProject(
          call: call,
          projects: projects,
          onOpenProject: opener,
        );
      },
      'rename_workspace_project': (call) async {
        final projects = readWorkspaceProjects?.call() ?? const [];
        final active = readProject();
        final renamer =
            onRenameWorkspaceProject ??
            (onUpdateProject != null
                ? ({String? projectId, required String newName}) async {
                    final current = readProject();
                    if (current == null ||
                        (projectId != null &&
                            projectId.isNotEmpty &&
                            projectId != current.id)) {
                      return (
                        renamed: false,
                        previousName: '',
                        newName: newName,
                        projectId: projectId ?? '',
                      );
                    }
                    final trimmed = newName.trim();
                    if (trimmed.isEmpty) {
                      return (
                        renamed: false,
                        previousName: current.name,
                        newName: '',
                        projectId: current.id,
                      );
                    }
                    final previousName = current.name;
                    if (previousName != trimmed) {
                      await onUpdateProject(current.copyWith(name: trimmed));
                    }
                    return (
                      renamed: true,
                      previousName: previousName,
                      newName: trimmed,
                      projectId: current.id,
                    );
                  }
                : null);
        if (renamer == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'Le renommage de projet n’est pas disponible dans ce contexte.',
          );
        }
        return ProjectSearchToolExecutor.executeRenameWorkspaceProject(
          call: call,
          projects: projects,
          activeProject: active,
          onRenameProject: renamer,
        );
      },
      'list_business_capabilities': (call) async =>
          DesignArchitectureToolExecutor.executeListBusinessCapabilities(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'get_context_map_overview': (call) async =>
          DesignArchitectureToolExecutor.executeGetContextMapOverview(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            focus: readContextMapFocus?.call(),
          ),
      'inspect_bounded_context': (call) async =>
          DesignArchitectureToolExecutor.executeInspectBoundedContext(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'get_c4_architecture': (call) async =>
          DesignArchitectureToolExecutor.executeGetC4Architecture(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'get_interactive_plan_graph': (call) async =>
          DesignArchitectureToolExecutor.executeGetInteractivePlanGraph(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            snapshot: readArchitecturePlanSnapshot?.call(),
          ),
      'sync_context_map_from_catalog': (call) async =>
          DesignArchitectureToolExecutor.executeSyncContextMapFromCatalog(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            activeProject: readProject(),
            onUpdateDomainCatalog: onUpdateDomainCatalog,
          ),
      'run_context_map_coherence_audit': (call) async =>
          DesignArchitectureToolExecutor.executeRunContextMapCoherenceAudit(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'focus_context_map_item': (call) async =>
          DesignArchitectureToolExecutor.executeFocusContextMapItem(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            onFocusContextMap: onFocusContextMap,
          ),
      'list_run_tasks': (call) async =>
          DesignArchitectureToolExecutor.executeListRunTasks(
            call: call,
            runCatalog: readRunCatalog?.call() ?? RunCatalog.empty,
            domainCatalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'inspect_run_task': (call) async =>
          DesignArchitectureToolExecutor.executeInspectRunTask(
            call: call,
            runCatalog: readRunCatalog?.call() ?? RunCatalog.empty,
            domainCatalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'list_run_requests': (call) async =>
          DesignArchitectureToolExecutor.executeListRunRequests(
            call: call,
            runCatalog: readRunCatalog?.call() ?? RunCatalog.empty,
            domainCatalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'inspect_run_request': (call) async =>
          DesignArchitectureToolExecutor.executeInspectRunRequest(
            call: call,
            runCatalog: readRunCatalog?.call() ?? RunCatalog.empty,
            domainCatalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            adrCatalog: readAdrCatalog?.call(),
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
            message:
                'Outil Demandes Run indisponible hors de l’atelier Demandes & Triage Run.',
          ),
      'list_value_objects': (call) async =>
          DesignArchitectureToolExecutor.executeListValueObjects(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'inspect_domain_layer': (call) async =>
          DesignArchitectureToolExecutor.executeInspectDomainLayer(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'list_design_use_cases': (call) async =>
          DesignArchitectureToolExecutor.executeListDesignUseCases(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'list_design_endpoints': (call) async =>
          DesignArchitectureToolExecutor.executeListDesignEndpoints(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'list_design_outbound_mappings': (call) async =>
          DesignArchitectureToolExecutor.executeListDesignOutboundMappings(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'get_frontend_design_overview': (call) async =>
          DesignArchitectureToolExecutor.executeGetFrontendDesignOverview(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'run_frontend_navigation_audit': (call) async =>
          DesignArchitectureToolExecutor.executeRunFrontendNavigationAudit(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'list_tech_stacks_and_environments': (call) async =>
          DesignArchitectureToolExecutor.executeListTechStacksAndEnvironments(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'inspect_domain_contracts_catalog': (call) async =>
          DesignArchitectureToolExecutor.executeInspectDomainContractsCatalog(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            activeDomainId: readActiveDesignDomainId?.call(),
            activeProject: readProject(),
          ),
      'update_domain_contract_states': (call) async =>
          DesignArchitectureToolExecutor.executeUpdateDomainContractStates(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            onUpdateDomainContracts: onUpdateDomainContracts,
            onUpdateDomainCatalog: onUpdateDomainCatalog,
            activeDomainId: readActiveDesignDomainId?.call(),
          ),
      'audit_domain_contracts_catalog': (call) async =>
          DesignArchitectureToolExecutor.executeAuditDomainContractsCatalog(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            activeDomainId: readActiveDesignDomainId?.call(),
            activeProject: readProject(),
            glossaryGovernance: readGlossaryGovernance?.call(),
          ),
      'get_company_glossary': (call) async =>
          DesignArchitectureToolExecutor.executeGetCompanyGlossary(
            call: call,
            glossary: readCompanyGlossary?.call() ?? CompanyGlossary.empty,
            governance: readGlossaryGovernance?.call(),
          ),
      'get_modeling_preferences_and_rules': (call) async =>
          DesignArchitectureToolExecutor.executeGetModelingPreferencesAndRules(
            call: call,
            preferences:
                readModelPreferences?.call() ??
                BusinessObjectModelPreferences.defaults,
          ),
      'list_domain_iterations': (call) async =>
          DesignArchitectureToolExecutor.executeListDomainIterations(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
          ),
      'list_build_design_items': (call) async =>
          DesignArchitectureToolExecutor.executeListBuildDesignItems(
            call: call,
            catalog: readDomainCatalog?.call() ?? DomainCatalog.empty,
            buildCatalog: readBuildCatalog?.call(),
          ),
      'get_project_audit_report': (call) async =>
          DesignArchitectureToolExecutor.executeGetProjectAuditReport(
            call: call,
            project: readProject(),
            companyGlossary: readCompanyGlossary?.call(),
            modelPreferences: readModelPreferences?.call(),
            domainCatalog: readDomainCatalog?.call(),
          ),
      'list_collab_sessions_and_stories': (call) async =>
          DesignArchitectureToolExecutor.executeListCollabSessionsAndStories(
            call: call,
            collabIndex:
                readWorkshopCollabIndex?.call() ??
                const <WorkshopCollabSessionIndexEntry>[],
            collabSessionsCache:
                readWorkshopCollabCache?.call() ??
                const <String, WorkshopCollabSession>{},
            runCatalog: readRunCatalog?.call(),
            buildCatalog: readBuildCatalog?.call(),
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
  static String summarizeResult(VibeToolCall call, VibeToolResult result) {
    final data = result.data;
    if (result.isError) {
      final err = data['error'];
      return err is String && err.trim().isNotEmpty ? err.trim() : 'Erreur';
    }
    switch (call.name) {
      case 'get_lexicon_and_synonyms':
        return '${data['termCount'] ?? 0} terme(s) lu(s)';
      case 'get_requirements_summary':
        return '${data['functionalRequirementCount'] ?? 0} EXF, ${data['useCaseCount'] ?? 0} capacité(s) fonctionnelle(s)';
      case 'get_event_storming':
        return '${data['documentCount'] ?? 0} contexte(s), ${data['totalStepCount'] ?? 0} étape(s), ${data['openHotspotCount'] ?? 0} hotspot(s) ouvert(s)';
      case 'get_impact_analysis':
        return '${data['findingCount'] ?? 0} impact(s), ${data['similarityCount'] ?? 0} similitude(s)';
      case 'inspect_business_object':
        if (data['object'] is Map) {
          final obj = data['object'] as Map;
          return '${obj['technicalName']} (${data['totalAttributeCount'] ?? 0}/200 attr.)';
        }
        return '${data['objectCount'] ?? 0} objet(s) métier(s)';
      case 'list_sibling_features_business_objects':
        return '${data['objectCount'] ?? 0} objet(s) métier trouvé(s) dans les features sœurs';
      case 'list_design_domain_models':
        final modelCount = data['modelCount'] ?? 0;
        final domainCount =
            data['matchedDomainCount'] ?? data['activeDomainCount'] ?? 0;
        final domainSuffix = domainCount is num && domainCount > 1
            ? 'domaines'
            : 'domaine';
        return '$modelCount modèle(s) Design trouvé(s) dans $domainCount $domainSuffix';
      case 'list_domain_systems_and_capabilities':
        final sysCount = data['systemCount'] ?? 0;
        final capCount = data['capabilityCount'] ?? 0;
        final subCount = data['subCapabilityCount'] ?? 0;
        final domCount = data['domainCount'] ?? 0;
        return '$sysCount système(s), $capCount cap. ($subCount sous-cap.) dans $domCount domaine(s)';
      case 'inspect_system_capabilities':
        if (data['system'] is Map) {
          final sys = data['system'] as Map;
          return '${sys['name'] ?? sys['serviceCode'] ?? 'Système'} (${data['capabilityCount'] ?? 0} cap., ${data['subCapabilityCount'] ?? 0} sous-cap.)';
        }
        return '${data['capabilityCount'] ?? 0} capability(ies)';
      case 'get_example_mapping':
        return '${data['storyCount'] ?? 0} story(ies), ${data['exampleCount'] ?? 0} exemple(s), ${data['openQuestionCount'] ?? 0} question(s) ouverte(s)';
      case 'get_business_rules':
        return '${data['ruleCount'] ?? 0} règle(s) RG';
      case 'get_debug_entries':
        return '${data['returnedCount'] ?? 0} entrée(s) debug';
      case 'run_coherence_audit':
        return '${data['issueCount'] ?? 0} point(s) (${data['errorCount'] ?? 0} erreur(s))';
      case 'validate_yaml_light_schema':
        return data['valid'] == true
            ? 'YAML valide (${data['objectCount'] ?? 0} objet(s))'
            : 'YAML invalide';
      case 'extract_array_to_business_object':
        return 'Extrait vers ${data['technicalName'] ?? 'objet dédié'}';
      case 'focus_stage_or_object':
        if (data['focusedAttribute'] is String) {
          return 'Sélection : ${data['focusedAttribute']}';
        }
        return 'Focus sur ${data['stage'] ?? 'étape'}';
      case 'filter_business_objects':
        final q = (data['query'] as String?) ?? '';
        if (q.isEmpty) return 'Filtre réinitialisé';
        return 'Filtre "$q" (${data['matchingObjectCount'] ?? 0} obj.)';
      case 'get_ux_overview':
        return '${data['journeyCount'] ?? 0} parcours, ${data['routeCount'] ?? 0} route(s), ${data['screenCount'] ?? 0} écran(s)';
      case 'inspect_ux_screen':
        if (data['screen'] is Map) {
          final scr = data['screen'] as Map;
          return 'Écran ${scr['code'] ?? ''} — ${scr['name'] ?? ''}'.trim();
        }
        if (data['journey'] is Map) {
          final jrn = data['journey'] as Map;
          return 'Parcours ${jrn['code'] ?? ''} — ${jrn['name'] ?? ''}'.trim();
        }
        return '${data['screenCount'] ?? 0} écran(s), ${data['journeyCount'] ?? 0} parcours';
      case 'run_ux_coherence_audit':
        return '${data['issueCount'] ?? 0} point(s) UX (${data['errorCount'] ?? 0} erreur(s))';
      case 'focus_ux_item':
        if (data['focusedScreenId'] is String) {
          final z = data['focusedZone'];
          return z is String
              ? 'Focus écran ${data['focusedScreenId']} ($z)'
              : 'Focus écran ${data['focusedScreenId']}';
        }
        if (data['focusedRouteId'] is String) {
          return 'Focus route ${data['focusedRouteId']}';
        }
        if (data['focusedJourneyId'] is String) {
          return 'Focus parcours ${data['focusedJourneyId']}';
        }
        return 'Focus UX ${data['stage'] ?? 'atelier'}';
      case 'get_qa_overview':
        return '${data['fixtureCount'] ?? 0} fixture(s), ${data['featureCount'] ?? 0} feature(s) (${data['scenarioCount'] ?? 0} scén.), ${data['tddSuiteCount'] ?? 0} suite(s) TDD';
      case 'inspect_qa_artifact':
        if (data['fixture'] is Map) {
          final fix = data['fixture'] as Map;
          return 'Fixture ${fix['code'] ?? ''} — ${fix['name'] ?? ''}'.trim();
        }
        if (data['scenario'] is Map) {
          final sc = data['scenario'] as Map;
          return 'Scénario ${sc['code'] ?? ''} — ${sc['title'] ?? ''}'.trim();
        }
        if (data['feature'] is Map) {
          final feat = data['feature'] as Map;
          return 'Feature ${feat['code'] ?? ''} — ${feat['title'] ?? ''}'
              .trim();
        }
        if (data['tddSuite'] is Map) {
          final suite = data['tddSuite'] as Map;
          return 'Suite ${suite['code'] ?? ''} — ${suite['name'] ?? ''}'.trim();
        }
        return '${data['fixtureCount'] ?? 0} fixture(s), ${data['featureCount'] ?? 0} feature(s), ${data['tddSuiteCount'] ?? 0} suite(s) TDD';
      case 'run_qa_coherence_audit':
        return '${data['issueCount'] ?? 0} point(s) QA (${data['errorCount'] ?? 0} erreur(s))';
      case 'focus_qa_item':
        if (data['focusedTddSuiteId'] is String) {
          return 'Focus suite TDD ${data['focusedTddSuiteId']}';
        }
        if (data['focusedScenarioId'] is String) {
          return 'Focus scénario ${data['focusedScenarioId']}';
        }
        if (data['focusedFeatureId'] is String) {
          return 'Focus feature ${data['focusedFeatureId']}';
        }
        if (data['focusedFixtureId'] is String) {
          return 'Focus fixture ${data['focusedFixtureId']}';
        }
        return 'Focus QA ${data['stage'] ?? 'atelier'}';
      case 'get_cost_overview':
        return '${data['wbsItemCount'] ?? 0} lot(s) WBS, ${data['runItemCount'] ?? 0} poste(s) Run, ${data['riskItemCount'] ?? 0} risque(s)';
      case 'inspect_cost_item':
        if (data['wbsItem'] is Map) {
          final wbs = data['wbsItem'] as Map;
          return 'Lot ${wbs['code'] ?? ''} — ${wbs['title'] ?? ''}'.trim();
        }
        if (data['runItem'] is Map) {
          final run = data['runItem'] as Map;
          return 'Poste ${run['code'] ?? ''} — ${run['name'] ?? ''}'.trim();
        }
        if (data['riskItem'] is Map) {
          final rsk = data['riskItem'] as Map;
          return 'Risque ${rsk['code'] ?? ''} — ${rsk['title'] ?? ''}'.trim();
        }
        if (data['profile'] is Map) {
          final prf = data['profile'] as Map;
          return 'Profil ${prf['code'] ?? ''} — ${prf['name'] ?? ''}'.trim();
        }
        return '${data['wbsItemCount'] ?? 0} WBS, ${data['runItemCount'] ?? 0} Run, ${data['riskItemCount'] ?? 0} risque(s)';
      case 'run_cost_coherence_audit':
        return '${data['issueCount'] ?? 0} point(s) FinOps (${data['errorCount'] ?? 0} erreur(s))';
      case 'seed_cost_from_project':
        final prefix = data['dryRun'] == true ? 'Aperçu amorçage' : 'Amorçage';
        return '$prefix : +${data['addedWbsCount'] ?? 0} WBS, +${data['addedRunCount'] ?? 0} Run, +${data['addedRiskCount'] ?? 0} risque(s)';
      case 'simulate_cost_scenario':
        final deltas = data['deltas'];
        if (deltas is Map && deltas['tco3Years'] is Map) {
          final tco3 = deltas['tco3Years'] as Map;
          final pct = tco3['deltaPct'];
          return 'Simulation TCO 3 ans : ${pct is num && pct >= 0 ? '+' : ''}${pct ?? 0} %';
        }
        return 'Simulation FinOps calculée';
      case 'get_enterprise_rate_card':
        final cmp = data['projectComparison'];
        if (cmp is Map && cmp['hasDivergence'] == true) {
          return 'Grille entreprise lue (écarts détectés avec le projet)';
        }
        return 'Grille tarifaire d’entreprise lue';
      case 'focus_cost_item':
        if (data['focusedWbsItemId'] is String) {
          return 'Focus lot WBS ${data['focusedWbsItemId']}';
        }
        if (data['focusedRunItemId'] is String) {
          return 'Focus poste Run ${data['focusedRunItemId']}';
        }
        if (data['focusedRiskItemId'] is String) {
          return 'Focus risque ${data['focusedRiskItemId']}';
        }
        if (data['focusedProfileId'] is String) {
          return 'Focus profil ${data['focusedProfileId']}';
        }
        return 'Focus Coûts ${data['stage'] ?? 'atelier'}';
      case 'inspect_adr':
        if (data['adr'] is Map) {
          final adr = data['adr'] as Map;
          return '${adr['code'] ?? ''} — ${adr['title'] ?? ''}'.trim();
        }
        return '${data['recordCount'] ?? 0} ADR lu(s)';
      case 'focus_adr':
        if (data['focusedAdrCode'] is String) {
          return 'Focus ${data['focusedAdrCode']} — ${data['focusedAdrTitle'] ?? ''}'
              .trim();
        }
        return 'Focus scope ADR (${data['activeScopeFilter'] ?? 'atelier'})';
      case 'list_workspace_projects':
        return '${data['matchedCount'] ?? 0} projet(s) sur ${data['totalCount'] ?? 0}';
      case 'search_across_projects':
        return '${data['matchedProjectCount'] ?? 0} projet(s), ${data['totalHitCount'] ?? 0} correspondance(s)';
      case 'semantic_search_workspace':
        final modeLabel = data['usedVectors'] == true ? 'Hybride' : 'FTS5';
        return '${data['hitCount'] ?? 0} résultat(s) ($modeLabel, ${data['durationMs'] ?? 0} ms)';
      case 'find_similar_workspace_items':
        return '${data['hitCount'] ?? 0} artefact(s) similaire(s)';
      case 'inspect_workspace_project':
        if (data['project'] is Map) {
          final proj = data['project'] as Map;
          return '${proj['name'] ?? proj['id'] ?? 'Projet'} (${proj['objectCount'] ?? 0} obj., ${proj['ruleCount'] ?? 0} RG)';
        }
        return 'Projet inspecté';
      case 'apply_project_search_filters':
        final resetPrefix = data['reset'] == true ? 'Filtres réinitialisés · ' : '';
        return '$resetPrefix${data['visibleCount'] ?? 0} projet(s) affiché(s)';
      case 'open_workspace_project':
        return 'Ouverture de « ${data['projectName'] ?? ''} » (${data['destinationLabel'] ?? 'Spec'})';
      case 'rename_workspace_project':
        return data['unchanged'] == true
            ? 'Nom inchangé (« ${data['newName'] ?? ''} »)'
            : 'Renommé : « ${data['previousName'] ?? ''} » → « ${data['newName'] ?? ''} »';
      case 'list_business_capabilities':
        return '${data['matchedCount'] ?? 0} Business Capability(s) (${data['l1Count'] ?? 0} L1, ${data['l2Count'] ?? 0} L2)';
      case 'get_context_map_overview':
        if (data['counts'] is Map) {
          final c = data['counts'] as Map;
          return '${c['boundedContexts'] ?? 0} BC, ${c['relations'] ?? 0} relation(s), ${c['dependencies'] ?? 0} dépendance(s)';
        }
        return 'Context Map lu';
      case 'inspect_bounded_context':
        if (data['boundedContext'] is Map) {
          final bc = data['boundedContext'] as Map;
          return '${bc['name'] ?? bc['code'] ?? 'BC'} (${bc['strategicType'] ?? ''})';
        }
        return 'Bounded Context inspecté';
      case 'get_c4_architecture':
        return '${data['actorsCount'] ?? 0} acteur(s), ${data['containersCount'] ?? 0} conteneur(s), ${data['relationsCount'] ?? 0} flux C4';
      case 'get_interactive_plan_graph':
        final vs = data['viewState'] is Map ? data['viewState'] as Map : null;
        final sum = data['summary'] is Map ? data['summary'] as Map : null;
        final mode = vs?['groupingModeLabel'] ?? 'Plan';
        final depth = vs?['zoomDepth'] ?? 'L1';
        final nodes = sum?['returnedNodesCount'] ?? 0;
        final edges = sum?['visibleEdgesCount'] ?? 0;
        return '$mode ($depth) · $nodes nœud(s), $edges liaison(s)';
      case 'sync_context_map_from_catalog':
        final prefix = data['dryRun'] == true ? '[Aperçu] ' : '';
        return '$prefix${data['summary'] ?? 'Synchronisé'}';
      case 'run_context_map_coherence_audit':
        return '${data['totalIssues'] ?? 0} constat(s) (${data['errorCount'] ?? 0} err., ${data['warningCount'] ?? 0} avert.)';
      case 'focus_context_map_item':
        return 'Focus Context Map (${data['stage'] ?? 'filtres mis à jour'})';
      case 'list_run_tasks':
        return '${data['matchedCount'] ?? 0} tâche(s) Run sur ${data['totalCount'] ?? 0}';
      case 'inspect_run_task':
        if (data['task'] is Map) {
          final t = data['task'] as Map;
          return '${t['code'] ?? ''} ${t['title'] ?? 'Tâche Run'}'.trim();
        }
        return 'Tâche Run inspectée';
      case 'list_run_requests':
        return '${data['matchedCount'] ?? 0} demande(s) Run sur ${data['totalCount'] ?? 0}';
      case 'inspect_run_request':
        if (data['request'] is Map) {
          final r = data['request'] as Map;
          return '${r['code'] ?? ''} ${r['title'] ?? 'Demande Run'}'.trim();
        }
        return 'Demande Run inspectée';
      case 'list_value_objects':
        return '${data['matchedCount'] ?? 0} Value Object(s)';
      case 'inspect_domain_layer':
        if (data['technicalName'] != null) {
          return 'Domain Layer ${data['technicalName']}';
        }
        return '${data['count'] ?? 0} modèle(s) avec Couche Domain';
      case 'list_design_use_cases':
        return '${data['useCasesCount'] ?? 0} Use Case(s), ${data['sagasCount'] ?? 0} Saga(s)';
      case 'list_design_endpoints':
        return '${data['count'] ?? 0} point(s) d’entrée';
      case 'list_design_outbound_mappings':
        return '${data['count'] ?? 0} appel(s) sortant(s)';
      case 'get_frontend_design_overview':
        return '${data['domainsCount'] ?? 0} domaine(s) Frontend';
      case 'run_frontend_navigation_audit':
        return '${data['totalIssues'] ?? 0} diagnostic(s) navigation (${data['errorCount'] ?? 0} err.)';
      case 'list_tech_stacks_and_environments':
        return '${data['techStacksCount'] ?? 0} stack(s), ${data['environmentsCount'] ?? 0} environnement(s)';
      case 'inspect_domain_contracts_catalog':
        return '${data['matchedCount'] ?? 0}/${data['totalContracts'] ?? 0} contrat(s) inspecté(s)';
      case 'update_domain_contract_states':
        return '${data['updatedCount'] ?? 0} état(s) de contrat mis à jour';
      case 'audit_domain_contracts_catalog':
        return 'Audit catalogue : ${data['issueCount'] ?? 0} point(s) sur ${data['totalContracts'] ?? 0} contrat(s)';
      case 'get_company_glossary':
        return '${data['matchedTermsCount'] ?? 0}/${data['totalTermsCount'] ?? 0} terme(s) glossaire';
      case 'get_modeling_preferences_and_rules':
        return '${data['matchedRulesCount'] ?? 0}/${data['totalRulesCount'] ?? 0} règle(s) technique(s)';
      case 'list_domain_iterations':
        return '${data['iterationsCount'] ?? 0} itération(s) Design';
      case 'list_build_design_items':
        return '${data['itemsCount'] ?? 0} item(s) Build';
      case 'get_project_audit_report':
        return 'Audit projet : ${data['readinessScore'] ?? 0}/100 (${data['findingsCount'] ?? 0} constat(s))';
      case 'list_collab_sessions_and_stories':
        return '${data['collabSessionsCount'] ?? 0} session(s) collab, ${data['threeAmigosSessionsCount'] ?? 0} Three Amigos, ${data['userStoriesCount'] ?? 0} US';
      case 'prepare_reverse_spec_audit':
        return 'Prompt Reverse Spec prêt (${data['outputDirectory'] ?? 'reverse-spec'})';
      case 'prepare_reverse_design_backend_audit':
        return 'Prompt Reverse Design Backend prêt (${data['outputDirectory'] ?? 'reverse-design-backend'})';
      case 'validate_and_preview_reverse_spec_bundle':
        return '${(data['boundedContexts'] as List?)?.length ?? 0} BC validé(s)';
      case 'validate_and_preview_reverse_design_backend_bundle':
        return data['valid'] == true
            ? 'Bundle Backend valide'
            : '${(data['errors'] as List?)?.length ?? 0} erreur(s) bloquante(s)';
      case 'import_reverse_spec_bundle':
        return data['imported'] == false
            ? 'En attente de votre accord dans SpecForge'
            : 'Projet importé : ${data['projectName'] ?? ''}';
      case 'import_reverse_design_backend_bundle':
        return '${data['domainName'] ?? 'Domaine'} : ${data['summary'] ?? 'importé'}';
      case 'prepare_reverse_design_front_audit':
        return 'Prompt Reverse Design Front prêt (${data['outputDirectory'] ?? 'reverse-design-front'})';
      case 'validate_and_preview_reverse_design_front_bundle':
        return data['valid'] == true
            ? 'Audit Front valide'
            : '${data['errorsCount'] ?? 0} erreur(s) bloquante(s)';
      case 'import_reverse_design_front_bundle':
        return '${data['domainName'] ?? 'Domaine'} : ${data['summary'] ?? 'importé'}';
      case 'list_changes_since_reverse_audit':
        return data['upToDate'] == true
            ? 'Audit à jour'
            : '${data['changedFilesCount'] ?? 0} fichier(s) modifié(s), ${data['impactedCount'] ?? 0} constat(s) à revoir';
      case 'compare_reverse_spec_backend_objects':
        return '${data['gapsCount'] ?? 0} modèle(s) Backend sans objet Spec';
      case 'list_saved_reverse_imports':
        return '${data['count'] ?? 0} dossier(s) mémorisé(s)';
      case 'replay_reverse_import':
        return data['dryRun'] == true
            ? '[Aperçu rejeu] ${data['kind'] ?? ''}'
            : 'Rejeu effectué (${data['sourceLocation'] ?? ''})';
      case 'sync_reverse_design_backend_directory':
        return '${(data['writtenFiles'] as List?)?.length ?? 0} fichier(s) synchronisé(s)';
      case 'sync_reverse_spec_directory':
        return '${(data['updatedFiles'] as List?)?.length ?? 0} fichier(s) reverse-spec mis à jour';
      case 'list_moderation_queue':
        return '${data['totalPending'] ?? 0} en attente, ${data['matchedCount'] ?? 0} affiché(s)';
      case 'moderate_reverse_spec_artifacts':
        return 'Modération ${data['action'] ?? ''} (${data['processedCount'] ?? 'OK'})';
      case 'upsert_design_value_object':
      case 'delete_design_value_object':
      case 'upsert_design_contract_model':
      case 'upsert_design_use_case_or_saga':
      case 'upsert_design_inbound_endpoint':
      case 'upsert_design_outbound_mapping':
      case 'upsert_spec_business_rule':
      case 'update_qa_test_presence':
      case 'import_qa_test_report':
        return (data['summary'] as String?)?.trim().isNotEmpty == true
            ? data['summary'] as String
            : 'CRUD ${call.name} OK';
    }
    return BriefDocumentsToolExecutor.summarizeResult(result) ??
        CodebaseReadToolExecutor.summarizeResult(result) ??
        RunRequestsToolExecutor.summarizeResult(result) ??
        'OK';
  }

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

  static Map<String, Object?> _lotSummaryToJson(CostLotSummary lot) =>
      <String, Object?>{
        'itemCount': lot.itemCount,
        'wbsOptimisticDays': _round2(lot.wbsOptimisticDays),
        'wbsExpectedDays': _round2(lot.wbsExpectedDays),
        'wbsPessimisticDays': _round2(lot.wbsPessimisticDays),
        'wbsP80Days': _round2(lot.wbsP80Days),
        'transverseDays': _round2(lot.transverseDays),
        'contingencyDays': _round2(lot.contingencyDays),
        'classicTotalDays': _round2(lot.classicTotalDays),
        'classicTotalCost': _round2(lot.classicTotalCost),
        'aiWbsExpectedDays': _round2(lot.aiWbsExpectedDays),
        'aiTransverseDays': _round2(lot.aiTransverseDays),
        'aiContingencyDays': _round2(lot.aiContingencyDays),
        'aiTotalDays': _round2(lot.aiTotalDays),
        'aiTotalCost': _round2(lot.aiTotalCost),
        'effectiveTotalDays': _round2(lot.effectiveTotalDays),
        'effectiveTotalCost': _round2(lot.effectiveTotalCost),
        'effectiveP80Cost': _round2(lot.effectiveP80Cost),
        'aiSavedDays': _round2(lot.aiSavedDays),
        'aiSavedCost': _round2(lot.aiSavedCost),
        'byDiscipline': <String, Object?>{
          for (final entry in lot.byDiscipline.entries)
            entry.key.name: <String, Object?>{
              'itemCount': entry.value.itemCount,
              'classicExpectedDays': _round2(entry.value.classicExpectedDays),
              'aiExpectedDays': _round2(entry.value.aiExpectedDays),
              'classicCost': _round2(entry.value.classicCost),
              'aiCost': _round2(entry.value.aiCost),
              'savedDays': _round2(entry.value.savedDays),
              'savedCost': _round2(entry.value.savedCost),
            },
        },
      };

  static double _round2(double value) =>
      value.isFinite ? (value * 100.0).roundToDouble() / 100.0 : 0.0;

  static FunctionalDomain? _resolveDomainInCatalog(
    DomainCatalog catalog,
    String idOrCodeOrName,
  ) {
    final trimmed = idOrCodeOrName.trim();
    if (trimmed.isEmpty) return null;
    for (final d in catalog.domains) {
      if (d.id == trimmed) return d;
    }
    final lower = trimmed.toLowerCase();
    for (final d in catalog.domains) {
      if (d.domainCode.toLowerCase() == lower ||
          d.name.toLowerCase() == lower) {
        return d;
      }
    }
    return null;
  }

  static Map<String, Object?> _buildAdrResolvedScopeJson(
    ArchitectureDecisionRecord adr, {
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
  }) {
    final domain = adr.scope == AdrScope.domain && adr.domainId != null
        ? domainCatalog.domains
              .where((d) => d.id == adr.domainId)
              .firstOrNull
        : null;
    final domainStack = domain == null
        ? null
        : domainCatalog.techStackForDomain(domain);
    final buildStack = adr.kind == AdrKind.build && adr.techStackId != null
        ? domainCatalog.techStacks
              .where((s) => s.id == adr.techStackId)
              .firstOrNull
        : null;
    final impactedServices = <Map<String, Object?>>[
      for (final svcId in adr.allImpactedServiceIds)
        () {
          final svc = domainCatalog.microservices
              .where((s) => s.id == svcId)
              .firstOrNull;
          return <String, Object?>{
            'id': svcId,
            if (svc != null) ...<String, Object?>{
              'code': svc.serviceCode,
              'name': svc.name,
              'kind': svc.kind.name,
              'domainId': svc.domainId,
            },
          };
        }(),
    ];
    return <String, Object?>{
      'scope': adr.scope.name,
      'scopeLabel': adr.scope.label,
      if (adr.scope == AdrScope.domain)
        'domain': <String, Object?>{
          'id': adr.domainId,
          if (domain != null) ...<String, Object?>{
            'code': domain.domainCode,
            'name': domain.name,
            if (domainStack != null)
              'defaultTechStack': <String, Object?>{
                'id': domainStack.id,
                'code': domainStack.code,
                'name': domainStack.name,
                'stackType': domainStack.stackType.name,
              },
          },
        },
      'kind': adr.kind.name,
      'kindLabel': adr.kind.label,
      if (adr.kind == AdrKind.functional)
        'effectiveBuildLayers': [
          for (final l in ArchitectureDecisionRecord.functionalBuildLayers)
            l.name,
        ],
      if (adr.kind == AdrKind.build) ...<String, Object?>{
        'techStack': adr.techStackId == null
            ? null
            : <String, Object?>{
                'id': adr.techStackId,
                if (buildStack != null) ...<String, Object?>{
                  'code': buildStack.code,
                  'name': buildStack.name,
                  'stackType': buildStack.stackType.name,
                  'stackTypeLabel': buildStack.stackType.label,
                },
              },
        'buildLayers': <Object?>[
          for (final layer in adr.buildLayers)
            <String, Object?>{
              'name': layer.name,
              'slug': layer.slug,
              'label': buildStack != null
                  ? layer.labelFor(buildStack.stackType)
                  : layer.label,
            },
        ],
      },
      'category': adr.category.name,
      'categoryLabel': adr.category.label,
      if (impactedServices.isNotEmpty) 'impactedServices': impactedServices,
      if (adr.supersedesIds.isNotEmpty)
        'supersedes': [
          for (final prevId in adr.supersedesIds)
            adrCatalog.recordById(prevId)?.code ?? prevId,
        ],
      if (adr.supersededById != null)
        'supersededBy':
            adrCatalog.recordById(adr.supersededById)?.code ??
            adr.supersededById,
    };
  }

  static Map<String, Object?> _buildAdrCurrentSelectionJson({
    required AdrFocusSnapshot? focus,
    required AdrCatalog adrCatalog,
    required DomainCatalog domainCatalog,
  }) {
    final selectedAdr = adrCatalog.findRecord(focus?.focusedAdrId);
    final filterDomain = focus?.focusedDomainId == null
        ? null
        : domainCatalog.domains
              .where((d) => d.id == focus!.focusedDomainId)
              .firstOrNull;
    return <String, Object?>{
      'activeScopeFilter': focus?.activeScopeFilter?.name ?? 'all',
      if (focus?.focusedDomainId != null)
        'focusedDomain': <String, Object?>{
          'id': focus!.focusedDomainId,
          if (filterDomain != null) ...<String, Object?>{
            'code': filterDomain.domainCode,
            'name': filterDomain.name,
          },
        },
      if (focus?.activeKindFilter != null)
        'activeKindFilter': focus!.activeKindFilter!.name,
      if (focus?.activeStatusFilter != null)
        'activeStatusFilter': focus!.activeStatusFilter!.name,
      if (focus?.activeCategoryFilter != null)
        'activeCategoryFilter': focus!.activeCategoryFilter!.name,
      if (focus != null && focus.activeSearchQuery.trim().isNotEmpty)
        'activeSearchQuery': focus.activeSearchQuery.trim(),
      'selectedAdr': selectedAdr == null
          ? null
          : <String, Object?>{
              'id': selectedAdr.id,
              'code': selectedAdr.code,
              'number': selectedAdr.number,
              'title': selectedAdr.title,
              'status': selectedAdr.status.name,
              'statusLabel': selectedAdr.status.label,
              'resolvedScope': _buildAdrResolvedScopeJson(
                selectedAdr,
                domainCatalog: domainCatalog,
                adrCatalog: adrCatalog,
              ),
            },
    };
  }

  static ({GherkinFeatureSpec feature, GherkinScenarioSpec scenario})?
  _findScenarioInQa(QaForgeSpec qa, String idOrCodeOrTitle) {
    final needle = idOrCodeOrTitle.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final feature in qa.features) {
      for (final sc in feature.scenarios) {
        if (sc.id.toLowerCase() == needle ||
            (sc.code.isNotEmpty && sc.code.toLowerCase() == needle)) {
          return (feature: feature, scenario: sc);
        }
      }
    }
    for (final feature in qa.features) {
      for (final sc in feature.scenarios) {
        if (sc.title.toLowerCase() == needle) {
          return (feature: feature, scenario: sc);
        }
      }
    }
    return null;
  }

  static ({TddTestSuiteSpec suite, TddTestCaseSpec testCase})? _findTddCaseInQa(
    QaForgeSpec qa,
    String idOrCodeOrTitle,
  ) {
    final needle = idOrCodeOrTitle.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final suite in qa.tddSuites) {
      for (final c in suite.cases) {
        if (c.id.toLowerCase() == needle ||
            (c.code.isNotEmpty && c.code.toLowerCase() == needle)) {
          return (suite: suite, testCase: c);
        }
      }
    }
    for (final suite in qa.tddSuites) {
      for (final c in suite.cases) {
        if (c.title.toLowerCase() == needle) {
          return (suite: suite, testCase: c);
        }
      }
    }
    return null;
  }

  static ({List<String> ids, List<String> names})? _resolveAttributePath(
    List<BusinessAttribute> attrs,
    String rawQuery,
  ) {
    final segments = rawQuery
        .split('.')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (segments.isEmpty) return null;

    ({List<String> ids, List<String> names})? matchPath(
      List<BusinessAttribute> list,
      List<String> remaining,
    ) {
      final headLower = remaining.first.toLowerCase();
      for (final a in list) {
        if (a.id.toLowerCase() == headLower ||
            a.name.toLowerCase() == headLower) {
          if (remaining.length == 1) {
            return (ids: [a.id], names: [a.name]);
          }
          final child = matchPath(a.children, remaining.sublist(1));
          if (child != null) {
            return (ids: [a.id, ...child.ids], names: [a.name, ...child.names]);
          }
        }
      }
      return null;
    }

    final exact = matchPath(attrs, segments);
    if (exact != null) return exact;

    if (segments.length == 1) {
      final needle = segments.first.toLowerCase();
      ({List<String> ids, List<String> names})? searchRec(
        List<BusinessAttribute> list,
      ) {
        for (final a in list) {
          if (a.id.toLowerCase() == needle || a.name.toLowerCase() == needle) {
            return (ids: [a.id], names: [a.name]);
          }
          final sub = searchRec(a.children);
          if (sub != null) {
            return (ids: [a.id, ...sub.ids], names: [a.name, ...sub.names]);
          }
        }
        return null;
      }

      return searchRec(attrs);
    }
    return null;
  }

  static int _countMatchingAttributes(
    List<BusinessAttribute> attrs,
    String lowerQuery,
  ) {
    var count = 0;
    for (final a in attrs) {
      final matches =
          lowerQuery.isEmpty ||
          a.name.toLowerCase().contains(lowerQuery) ||
          a.type.name.toLowerCase().contains(lowerQuery) ||
          a.type.dslKeyword.toLowerCase().contains(lowerQuery) ||
          a.description.toLowerCase().contains(lowerQuery);
      if (matches) count++;
      count += _countMatchingAttributes(a.children, lowerQuery);
    }
    return count;
  }

  static String _singularizePascal(String raw) {
    final cleaned = raw.trim();
    final singular = cleaned.endsWith('s') && cleaned.length > 2
        ? cleaned.substring(0, cleaned.length - 1)
        : cleaned;
    return _toPascal(singular);
  }

  static String _toPascal(String input) {
    final words = input
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((w) => w.isNotEmpty);
    if (words.isEmpty) return 'ObjetMetier';
    return words.map((w) => '${w[0].toUpperCase()}${w.substring(1)}').join();
  }

  static String _toCamel(String pascal) => pascal.isEmpty
      ? 'parent'
      : '${pascal[0].toLowerCase()}${pascal.substring(1)}';

  static VibeToolResult _executeListDomainSystemsAndCapabilities({
    required DomainCatalog catalog,
    required VibeToolCall call,
  }) {
    final domainFilter =
        (call.arguments['domainCodeOrId'] as String?)?.trim() ?? '';
    final kindRaw = (call.arguments['kind'] as String?)?.trim() ?? '';
    final query = (call.arguments['query'] as String?)?.trim() ?? '';
    final strategicRaw =
        (call.arguments['strategicType'] as String?)?.trim() ?? '';
    final maturityRaw = (call.arguments['maturity'] as String?)?.trim() ?? '';
    final includeCapabilities =
        call.arguments['includeCapabilities'] is bool
            ? call.arguments['includeCapabilities'] as bool
            : true;
    final includeInactive = call.arguments['includeInactive'] == true;

    DomainSystemKind? kindFilter;
    if (kindRaw.isNotEmpty) {
      try {
        kindFilter = DomainSystemKind.fromJson(kindRaw);
      } on FormatException catch (e) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: e.message,
        );
      }
    }

    CapabilityStrategicType? strategicFilter;
    if (strategicRaw.isNotEmpty) {
      try {
        strategicFilter = CapabilityStrategicType.fromJson(strategicRaw);
      } on FormatException catch (e) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: e.message,
        );
      }
    }

    CapabilityMaturity? maturityFilter;
    if (maturityRaw.isNotEmpty) {
      try {
        maturityFilter = CapabilityMaturity.fromJson(maturityRaw);
      } on FormatException catch (e) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: e.message,
        );
      }
    }

    final domainNeedle = domainFilter.toLowerCase();
    final queryFolded = _foldLatinAccentsLower(query);

    bool matchesText(String text) =>
        queryFolded.isEmpty ||
        _foldLatinAccentsLower(text).contains(queryFolded);

    final serializedDomains = <Map<String, Object?>>[];
    var totalSystems = 0;
    var totalCaps = 0;
    var totalSubs = 0;

    for (final domain in catalog.domains) {
      if (!includeInactive && !domain.isActive) continue;
      if (domainNeedle.isNotEmpty &&
          domain.id.toLowerCase() != domainNeedle &&
          domain.domainCode.toLowerCase() != domainNeedle &&
          domain.name.toLowerCase() != domainNeedle &&
          !domain.name.toLowerCase().contains(domainNeedle)) {
        continue;
      }

      final domainServices = catalog.microservices
          .where((s) => s.domainId == domain.id)
          .toList();
      final serviceById = <String, Microservice>{
        for (final s in domainServices) s.id: s,
      };
      final serializedSystems = <Map<String, Object?>>[];

      for (final svc in domainServices) {
        if (!includeInactive && !svc.isActive) continue;
        if (kindFilter != null && svc.kind != kindFilter) continue;

        final systemMatchesQuery =
            queryFolded.isEmpty ||
            matchesText(svc.name) ||
            matchesText(svc.serviceCode) ||
            matchesText(svc.vendor) ||
            matchesText(svc.description);

        final matchingCaps = <Map<String, Object?>>[];
        var svcSubCount = 0;

        for (final cap in svc.capabilities) {
          if (!includeInactive && !cap.isActive) continue;

          final visibleSubs = <SystemSubCapability>[
            for (final sub in cap.subCapabilities)
              if (includeInactive || sub.isActive) sub,
          ];
          final matchingSubs = <SystemSubCapability>[
            for (final sub in visibleSubs)
              if ((strategicFilter == null ||
                      sub.strategicType == strategicFilter) &&
                  (maturityFilter == null || sub.maturity == maturityFilter) &&
                  (systemMatchesQuery ||
                      matchesText(sub.name) ||
                      matchesText(sub.code) ||
                      matchesText(sub.owner) ||
                      matchesText(sub.description)))
                sub,
          ];

          final capMatchesFilters =
              (strategicFilter == null ||
                  cap.strategicType == strategicFilter) &&
              (maturityFilter == null || cap.maturity == maturityFilter);
          final capMatchesQuery =
              systemMatchesQuery ||
              matchesText(cap.name) ||
              matchesText(cap.code) ||
              matchesText(cap.owner) ||
              matchesText(cap.description);

          if ((capMatchesFilters && capMatchesQuery) ||
              matchingSubs.isNotEmpty) {
            final subsToEmit =
                (strategicFilter != null ||
                    maturityFilter != null ||
                    (!systemMatchesQuery && queryFolded.isNotEmpty))
                ? (matchingSubs.isNotEmpty ? matchingSubs : visibleSubs)
                : visibleSubs;
            svcSubCount += subsToEmit.length;
            matchingCaps.add(<String, Object?>{
              'id': cap.id,
              'code': cap.code,
              'name': cap.name,
              'strategicType': cap.strategicType.name,
              'maturity': cap.maturity.name,
              if (cap.owner.isNotEmpty) 'owner': cap.owner,
              'isActive': cap.isActive,
              if (cap.linkedSystemIds.isNotEmpty)
                'linkedSystems': [
                  for (final linkedId in cap.linkedSystemIds)
                    if (serviceById[linkedId] != null)
                      <String, Object?>{
                        'id': linkedId,
                        'serviceCode': serviceById[linkedId]!.serviceCode,
                        'name': serviceById[linkedId]!.name,
                      },
                ],
              'subCapabilityCount': subsToEmit.length,
              'subCapabilities': [
                for (final sub in subsToEmit)
                  <String, Object?>{
                    'id': sub.id,
                    'code': sub.code,
                    'name': sub.name,
                    'strategicType': sub.strategicType.name,
                    'maturity': sub.maturity.name,
                    'isActive': sub.isActive,
                  },
              ],
            });
          }
        }

        final hasCapabilityFilter =
            strategicFilter != null || maturityFilter != null;
        if (hasCapabilityFilter && matchingCaps.isEmpty) continue;
        if (!systemMatchesQuery && matchingCaps.isEmpty) continue;

        final stack = catalog.techStackForService(svc);
        totalSystems++;
        totalCaps += matchingCaps.length;
        totalSubs += svcSubCount;
        serializedSystems.add(<String, Object?>{
          'id': svc.id,
          'serviceCode': svc.serviceCode,
          'name': svc.name,
          'kind': svc.kind.name,
          'kindLabel': svc.kind.label,
          if (svc.vendor.isNotEmpty) 'vendor': svc.vendor,
          if (stack != null)
            'techStack': <String, Object?>{
              'id': stack.id,
              'code': stack.code,
              'name': stack.name,
            },
          if (svc.description.isNotEmpty) 'description': svc.description,
          'isActive': svc.isActive,
          'capabilityCount': matchingCaps.length,
          'subCapabilityCount': svcSubCount,
          if (includeCapabilities) 'capabilities': matchingCaps,
        });
      }

      if (serializedSystems.isNotEmpty ||
          (queryFolded.isEmpty &&
              kindFilter == null &&
              strategicFilter == null &&
              maturityFilter == null)) {
        serializedDomains.add(<String, Object?>{
          'id': domain.id,
          'domainCode': domain.domainCode,
          'name': domain.name,
          'isActive': domain.isActive,
          'systemCount': serializedSystems.length,
          'systems': serializedSystems,
        });
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'domainCount': serializedDomains.length,
        'systemCount': totalSystems,
        'capabilityCount': totalCaps,
        'subCapabilityCount': totalSubs,
        if (domainFilter.isNotEmpty) 'domainCodeOrId': domainFilter,
        if (kindFilter != null) 'kind': kindFilter.name,
        if (strategicFilter != null) 'strategicType': strategicFilter.name,
        if (maturityFilter != null) 'maturity': maturityFilter.name,
        if (query.isNotEmpty) 'query': query,
        'domains': serializedDomains,
      },
    );
  }

  static VibeToolResult _executeInspectSystemCapabilities({
    required DomainCatalog catalog,
    required VibeToolCall call,
  }) {
    final serviceQuery =
        (call.arguments['serviceIdOrCode'] as String?)?.trim() ?? '';
    if (serviceQuery.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le paramètre "serviceIdOrCode" est requis.',
      );
    }
    final domainFilter =
        (call.arguments['domainCodeOrId'] as String?)?.trim() ?? '';
    final capFilter =
        (call.arguments['capabilityIdOrCode'] as String?)?.trim() ?? '';
    final includeInactive = call.arguments['includeInactive'] is bool
        ? call.arguments['includeInactive'] as bool
        : true;

    final domainNeedle = domainFilter.toLowerCase();
    final matchedDomains = domainNeedle.isEmpty
        ? catalog.domains
        : catalog.domains
              .where(
                (d) =>
                    d.id.toLowerCase() == domainNeedle ||
                    d.domainCode.toLowerCase() == domainNeedle ||
                    d.name.toLowerCase() == domainNeedle,
              )
              .toList();
    final allowedDomainIds = matchedDomains.map((d) => d.id).toSet();

    final needleLower = serviceQuery.toLowerCase();
    final needleFolded = _foldLatinAccentsLower(serviceQuery);
    final candidates = catalog.microservices
        .where((s) => allowedDomainIds.contains(s.domainId))
        .toList();

    Microservice? target = candidates
        .where(
          (s) =>
              s.id == serviceQuery ||
              s.serviceCode.toLowerCase() == needleLower ||
              s.name.toLowerCase() == needleLower,
        )
        .firstOrNull;
    target ??= candidates
        .where(
          (s) =>
              _foldLatinAccentsLower(s.name).contains(needleFolded) ||
              s.serviceCode.toLowerCase().contains(needleLower),
        )
        .firstOrNull;

    if (target == null) {
      final available = candidates
          .take(20)
          .map((s) => '${s.serviceCode} (${s.name})')
          .join(', ');
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Système ou service introuvable pour "$serviceQuery". '
            '${available.isEmpty ? 'Aucun système déclaré.' : 'Disponibles : $available.'}',
      );
    }

    final domain = catalog.domains.firstWhere((d) => d.id == target!.domainId);
    final siblingById = <String, Microservice>{
      for (final s in catalog.microservices)
        if (s.domainId == domain.id) s.id: s,
    };
    final stack = catalog.techStackForService(target);

    List<Map<String, Object?>> resolveLinked(List<String> ids) => [
      for (final id in ids)
        if (siblingById[id] != null)
          <String, Object?>{
            'id': id,
            'serviceCode': siblingById[id]!.serviceCode,
            'name': siblingById[id]!.name,
            'kind': siblingById[id]!.kind.name,
          },
    ];

    final capNeedle = capFilter.toLowerCase();
    final serializedCaps = <Map<String, Object?>>[];
    var subTotal = 0;

    for (final cap in target.capabilities) {
      if (!includeInactive && !cap.isActive) continue;
      if (capNeedle.isNotEmpty &&
          cap.id.toLowerCase() != capNeedle &&
          cap.code.toLowerCase() != capNeedle &&
          cap.name.toLowerCase() != capNeedle &&
          !cap.name.toLowerCase().contains(capNeedle)) {
        continue;
      }
      final subs = [
        for (final sub in cap.subCapabilities)
          if (includeInactive || sub.isActive) sub,
      ];
      subTotal += subs.length;
      serializedCaps.add(<String, Object?>{
        'id': cap.id,
        'code': cap.code,
        'name': cap.name,
        'description': cap.description,
        'strategicType': cap.strategicType.name,
        'strategicTypeLabel': cap.strategicType.label,
        'maturity': cap.maturity.name,
        'maturityLabel': cap.maturity.label,
        'owner': cap.owner,
        'isActive': cap.isActive,
        'linkedSystems': resolveLinked(cap.linkedSystemIds),
        'subCapabilityCount': subs.length,
        'subCapabilities': [
          for (final sub in subs)
            <String, Object?>{
              'id': sub.id,
              'code': sub.code,
              'name': sub.name,
              'description': sub.description,
              'strategicType': sub.strategicType.name,
              'strategicTypeLabel': sub.strategicType.label,
              'maturity': sub.maturity.name,
              'maturityLabel': sub.maturity.label,
              'owner': sub.owner,
              'isActive': sub.isActive,
              'linkedSystems': resolveLinked(sub.linkedSystemIds),
            },
        ],
      });
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'domain': <String, Object?>{
          'id': domain.id,
          'domainCode': domain.domainCode,
          'name': domain.name,
          if (domain.description.isNotEmpty) 'description': domain.description,
        },
        'system': <String, Object?>{
          'id': target.id,
          'serviceCode': target.serviceCode,
          'name': target.name,
          'kind': target.kind.name,
          'kindLabel': target.kind.label,
          if (target.vendor.isNotEmpty) 'vendor': target.vendor,
          if (stack != null)
            'techStack': <String, Object?>{
              'id': stack.id,
              'code': stack.code,
              'name': stack.name,
            },
          if (target.description.isNotEmpty) 'description': target.description,
          'isActive': target.isActive,
        },
        'capabilityCount': serializedCaps.length,
        'subCapabilityCount': subTotal,
        'capabilities': serializedCaps,
      },
    );
  }

  static VibeToolResult _executeListSiblingFeaturesBusinessObjects(
    SpecForgeProject project,
    VibeToolCall call,
  ) {
    final query = (call.arguments['query'] as String?)?.trim() ?? '';
    final featureFilter =
        (call.arguments['featureCodeOrId'] as String?)?.trim() ?? '';
    final rawIncludeFull = call.arguments['includeFullAttributes'];
    final includeFullAttributes = rawIncludeFull is bool
        ? rawIncludeFull
        : query.isNotEmpty;

    final allNonArchivedSiblings = <SpecFeatureSpec>[
      for (final f in project.allFeatures)
        if (f.id != project.activeFeatureId &&
            f.effectiveStatus != SpecPortfolioStatus.archived)
          f,
    ];

    final featureFilterLower = featureFilter.toLowerCase();
    final scopedSiblings = featureFilterLower.isEmpty
        ? allNonArchivedSiblings
        : allNonArchivedSiblings
              .where(
                (f) =>
                    f.id.toLowerCase() == featureFilterLower ||
                    f.code.trim().toLowerCase() == featureFilterLower ||
                    f.name.trim().toLowerCase() == featureFilterLower ||
                    f.displayLabel.toLowerCase() == featureFilterLower,
              )
              .toList();

    final validatedSiblings = <SpecFeatureSpec>[
      for (final f in allNonArchivedSiblings)
        if (f.effectiveStatus == SpecPortfolioStatus.validated) f,
    ];

    final groups = <_SiblingToolObjectGroup>[];
    for (final feature in scopedSiblings) {
      for (final obj in feature.businessObjects) {
        final objIdLower = obj.id.trim().toLowerCase();
        final techLower = obj.technicalName.trim().toLowerCase();
        _SiblingToolObjectGroup? existing;
        for (final group in groups) {
          if (group.matchesIdentity(objIdLower, techLower)) {
            existing = group;
            break;
          }
        }
        if (existing == null) {
          groups.add(_SiblingToolObjectGroup.initial(feature, obj));
        } else {
          existing.addDefinition(feature, obj);
        }
      }
    }

    final queryLower = query.toLowerCase();
    final queryFolded = _foldLatinAccentsLower(query);
    final filteredGroups = queryLower.isEmpty
        ? groups
        : groups.where((g) => g.matchesQuery(queryLower, queryFolded)).toList();

    final activeObjects = project.activeFeature.businessObjects;
    final serializedObjects = <Map<String, Object?>>[
      for (final group in filteredGroups)
        group.toToolJson(
          activeObjects: activeObjects,
          validatedSiblings: validatedSiblings,
          includeFullAttributes: includeFullAttributes,
        ),
    ];

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'activeFeatureId': project.activeFeatureId,
        'activeFeatureLabel': project.activeFeature.displayLabel,
        'siblingFeatureCount': scopedSiblings.length,
        'includeFullAttributes': includeFullAttributes,
        if (query.isNotEmpty) 'query': query,
        if (featureFilter.isNotEmpty) 'featureCodeOrId': featureFilter,
        'objectCount': serializedObjects.length,
        'objects': serializedObjects,
      },
    );
  }

  static VibeToolResult _executeListDesignDomainModels({
    required SpecForgeProject? project,
    required DomainCatalog catalog,
    required BusinessObjectModelPreferences modelPreferences,
    required VibeToolCall call,
  }) {
    final query = (call.arguments['query'] as String?)?.trim() ?? '';
    final domainFilter =
        (call.arguments['domainCodeOrId'] as String?)?.trim() ?? '';
    final includeDtosAndMessages =
        call.arguments['includeDtosAndMessages'] == true;
    final rawIncludeFull = call.arguments['includeFullAttributes'];
    final includeFullAttributes = rawIncludeFull is bool
        ? rawIncludeFull
        : query.isNotEmpty;

    final activeDomains = <FunctionalDomain>[
      for (final d in catalog.domains)
        if (d.isActive) d,
    ];

    final domainFilterLower = domainFilter.toLowerCase();
    final domainFilterFolded = _foldLatinAccentsLower(domainFilter);
    final scopedDomains = domainFilterLower.isEmpty
        ? activeDomains
        : activeDomains.where((d) {
            if (d.id.toLowerCase() == domainFilterLower ||
                d.domainCode.toLowerCase() == domainFilterLower ||
                d.name.trim().toLowerCase() == domainFilterLower) {
              return true;
            }
            if (domainFilterFolded.isNotEmpty &&
                _foldLatinAccentsLower(d.name) == domainFilterFolded) {
              return true;
            }
            return false;
          }).toList();

    final queryLower = query.toLowerCase();
    final queryFolded = _foldLatinAccentsLower(query);
    final activeObjects =
        project?.activeFeature.businessObjects ?? const <BusinessObjectSpec>[];

    final matchedDomainIds = <String>{};
    final serializedModels = <Map<String, Object?>>[];

    for (final domain in scopedDomains) {
      final candidates = FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
        domain: domain,
        catalog: catalog,
        modelPreferences: modelPreferences,
        includeDtosAndMessages: includeDtosAndMessages,
      );
      final contracts = domain.contracts;

      for (final candidate in candidates) {
        final projectedObj = candidate.rawObject;
        final entry = contracts?.entryById(candidate.sourceEntryId);
        final details = contracts?.details[candidate.sourceEntryId];
        final designObj = entry != null ? contracts?.objectFor(entry) : null;

        if (queryLower.isNotEmpty &&
            !_designCandidateMatchesQuery(
              candidate: candidate,
              projectedObj: projectedObj,
              designObj: designObj,
              queryLower: queryLower,
              queryFolded: queryFolded,
            )) {
          continue;
        }

        matchedDomainIds.add(domain.id);
        final objIdLower = projectedObj.id.trim().toLowerCase();
        final objTechLower = projectedObj.technicalName.trim().toLowerCase();
        final presentInActive = activeObjects.any(
          (o) =>
              o.id.trim().toLowerCase() == objIdLower ||
              o.technicalName.trim().toLowerCase() == objTechLower,
        );

        serializedModels.add(<String, Object?>{
          'id': projectedObj.id,
          'designEntryId': candidate.sourceEntryId,
          'technicalName': projectedObj.technicalName,
          'name': projectedObj.name,
          if (projectedObj.description.isNotEmpty)
            'description': projectedObj.description,
          'contractType': candidate.contractType,
          'version': details?.version ?? '0.0.1',
          'aggregateRoot': projectedObj.aggregateRoot,
          'domainId': domain.id,
          'domainCode': domain.domainCode,
          'domainName': domain.name,
          'presentInActiveFeature': presentInActive,
          'totalAttributeCount': projectedObj.totalAttributeCount,
          'relationCount': projectedObj.relations.length,
          if (details?.specOrigin != null)
            'specOrigin': _summarizeDesignSpecOrigin(details!.specOrigin!),
          if (!includeFullAttributes) ...<String, Object?>{
            'attributeSummary': <String>[
              for (final a in projectedObj.attributes)
                '${a.name}: ${a.type.dslKeyword}${a.isArray ? '[]' : ''}${a.required ? '!' : ''}',
            ],
            if (projectedObj.lifecycleStates.isNotEmpty)
              'lifecycleStateNames': <String>[
                for (final s in projectedObj.lifecycleStates) s.name,
              ],
          } else ...<String, Object?>{
            'attributes': <Map<String, Object?>>[
              for (final a in projectedObj.attributes)
                _serializeDesignProjectedAttribute(a),
            ],
            if (projectedObj.relations.isNotEmpty)
              'relations': <Map<String, Object?>>[
                for (final r in projectedObj.relations) r.toJson(),
              ],
            'lifecycleStates': <Map<String, Object?>>[
              for (final s in projectedObj.lifecycleStates) s.toJson(),
            ],
            if (projectedObj.lifecycleTransitions.isNotEmpty)
              'lifecycleTransitions': <Map<String, Object?>>[
                for (final t in projectedObj.lifecycleTransitions) t.toJson(),
              ],
            'referencedValueObjects': _collectReferencedValueObjectsJson(
              designAttributes: designObj?.attributes ?? const [],
              domain: domain,
              catalog: catalog,
            ),
          },
        });
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        if (project != null) ...<String, Object?>{
          'activeFeatureId': project.activeFeatureId,
          'activeFeatureLabel': project.activeFeature.displayLabel,
        },
        'activeDomainCount': scopedDomains.length,
        'matchedDomainCount': matchedDomainIds.length,
        'includeDtosAndMessages': includeDtosAndMessages,
        'includeFullAttributes': includeFullAttributes,
        if (query.isNotEmpty) 'query': query,
        if (domainFilter.isNotEmpty) 'domainCodeOrId': domainFilter,
        'modelCount': serializedModels.length,
        'models': serializedModels,
      },
    );
  }

  static bool _designCandidateMatchesQuery({
    required FeatureObjectSyncCandidate candidate,
    required BusinessObjectSpec projectedObj,
    required BusinessObjectSpec? designObj,
    required String queryLower,
    required String queryFolded,
  }) {
    bool tokenMatches(String raw) {
      if (raw.isEmpty) return false;
      final lower = raw.toLowerCase();
      if (lower.contains(queryLower)) return true;
      if (queryFolded.isNotEmpty &&
          _foldLatinAccentsLower(raw).contains(queryFolded)) {
        return true;
      }
      return false;
    }

    if (tokenMatches(projectedObj.id) ||
        tokenMatches(candidate.sourceEntryId) ||
        tokenMatches(projectedObj.technicalName) ||
        tokenMatches(projectedObj.name)) {
      return true;
    }

    bool attrsMatch(List<BusinessAttribute> attrs) {
      for (final attr in attrs) {
        if (tokenMatches(attr.name) ||
            tokenMatches(attr.id) ||
            tokenMatches(attr.valueObjectId)) {
          return true;
        }
        if (attr.children.isNotEmpty && attrsMatch(attr.children)) {
          return true;
        }
      }
      return false;
    }

    if (attrsMatch(projectedObj.attributes)) return true;
    if (designObj != null && attrsMatch(designObj.attributes)) return true;
    return false;
  }

  static Map<String, Object?> _summarizeDesignSpecOrigin(
    SpecOriginBaseline origin,
  ) => <String, Object?>{
    'projectId': origin.projectId,
    if (origin.projectName.isNotEmpty) 'projectName': origin.projectName,
    'specObjectId': origin.specObjectId,
    'promotedAt': origin.promotedAt.toUtc().toIso8601String(),
    if (origin.featuresSummaryLabel.isNotEmpty)
      'featuresSummaryLabel': origin.featuresSummaryLabel,
    if (origin.contributingFeatures.isNotEmpty)
      'contributingFeatures': <Map<String, Object?>>[
        for (final c in origin.contributingFeatures) c.toJson(),
      ],
  };

  static Map<String, Object?> _serializeDesignProjectedAttribute(
    BusinessAttribute a,
  ) => <String, Object?>{
    'id': a.id,
    'name': a.name,
    'type': a.type.name,
    'required': a.required,
    if (a.nullable) 'nullable': a.nullable,
    if (a.unique) 'unique': a.unique,
    'isArray': a.isArray,
    if (a.estimatedMaxRows != null) 'estimatedMaxRows': a.estimatedMaxRows,
    if (a.defaultValue != null) 'defaultValue': a.defaultValue,
    'enumValues': a.enumValues,
    if (a.referenceObjectId.isNotEmpty)
      'referenceObjectId': a.referenceObjectId,
    'description': a.description,
    if (a.constraints.isNotEmpty) 'constraints': a.constraints,
    'schemaConstraints': a.schemaConstraints.toJson(),
    'children': <Map<String, Object?>>[
      for (final c in a.children) _serializeDesignProjectedAttribute(c),
    ],
  };

  static List<Map<String, Object?>> _collectReferencedValueObjectsJson({
    required List<BusinessAttribute> designAttributes,
    required FunctionalDomain domain,
    required DomainCatalog catalog,
  }) {
    if (designAttributes.isEmpty) return const <Map<String, Object?>>[];
    final resolvedByVoId = <String, ResolvedValueObject>{};
    final usedPathsByVoId = <String, List<String>>{};
    final visitedVoIds = <String>{};

    ResolvedValueObject? lookupVo(String rawVoId) {
      final needle = rawVoId.trim();
      if (needle.isEmpty) return null;
      final found = catalog.findValueObject(needle, domainId: domain.id);
      if (found != null) return found;
      final lower = needle.toLowerCase();
      for (final vo in domain.valueObjects) {
        if (vo.id.toLowerCase() == lower ||
            vo.technicalName.toLowerCase() == lower) {
          return ResolvedValueObject(
            spec: vo,
            scope: ValueObjectScope.domain,
            domainId: domain.id,
          );
        }
      }
      return null;
    }

    void inspectAttributes(List<BusinessAttribute> attrs, String prefix) {
      for (final attr in attrs) {
        final attrPath = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
        if (attr.type == BusinessAttributeType.valueObject ||
            attr.valueObjectId.trim().isNotEmpty) {
          final resolved = lookupVo(attr.valueObjectId);
          if (resolved != null) {
            final voId = resolved.spec.id;
            resolvedByVoId[voId] = resolved;
            final paths = usedPathsByVoId.putIfAbsent(voId, () => <String>[]);
            if (!paths.contains(attrPath)) {
              paths.add(attrPath);
            }
            if (visitedVoIds.add(voId) &&
                resolved.spec.kind == ValueObjectKind.composite &&
                resolved.spec.fields.isNotEmpty) {
              inspectAttributes(resolved.spec.fields, attrPath);
            }
          }
        }
        if (attr.children.isNotEmpty) {
          inspectAttributes(attr.children, attrPath);
        }
      }
    }

    inspectAttributes(designAttributes, '');

    return <Map<String, Object?>>[
      for (final entry in resolvedByVoId.entries)
        () {
          final vo = entry.value.spec;
          return <String, Object?>{
            'id': vo.id,
            'technicalName': vo.technicalName,
            'name': vo.name,
            if (vo.description.isNotEmpty) 'description': vo.description,
            'scope': entry.value.scope.name,
            'kind': vo.kind.name,
            'version': vo.version,
            if (vo.kind == ValueObjectKind.scalar) ...<String, Object?>{
              'primitiveType': vo.primitiveType.name,
              if (vo.enumValues.isNotEmpty) 'enumValues': vo.enumValues,
              if (vo.schemaConstraints.isNotEmpty)
                'schemaConstraints': vo.schemaConstraints.toJson(),
              if (vo.normalizationRules.isNotEmpty)
                'normalizationRules': vo.normalizationRules,
            } else ...<String, Object?>{
              'fields': <Map<String, Object?>>[
                for (final f in vo.fields) f.toJson(),
              ],
              if (vo.crossFieldRules.isNotEmpty)
                'crossFieldRules': vo.crossFieldRules,
            },
            'usedByAttributes':
                usedPathsByVoId[entry.key] ?? const <String>[],
          };
        }(),
    ];
  }

  static String _foldLatinAccentsLower(String input) {
    const accents = <String, String>{
      'à': 'a',
      'á': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'å': 'a',
      'æ': 'ae',
      'ç': 'c',
      'è': 'e',
      'é': 'e',
      'ê': 'e',
      'ë': 'e',
      'ì': 'i',
      'í': 'i',
      'î': 'i',
      'ï': 'i',
      'ñ': 'n',
      'ò': 'o',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ø': 'o',
      'œ': 'oe',
      'ù': 'u',
      'ú': 'u',
      'û': 'u',
      'ü': 'u',
      'ý': 'y',
      'ÿ': 'y',
    };
    final lower = input.trim().toLowerCase();
    final buf = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      buf.write(accents[ch] ?? ch);
    }
    return buf.toString();
  }
}

class _SiblingToolObjectGroup {
  _SiblingToolObjectGroup._(this.canonicalObject, this._canonicalIsValidated);

  factory _SiblingToolObjectGroup.initial(
    SpecFeatureSpec feature,
    BusinessObjectSpec object,
  ) {
    final isVal = feature.effectiveStatus == SpecPortfolioStatus.validated;
    final group = _SiblingToolObjectGroup._(object, isVal);
    group._register(feature, object);
    return group;
  }

  BusinessObjectSpec canonicalObject;
  bool _canonicalIsValidated;

  final Set<String> _objectIdsLower = <String>{};
  final Set<String> _technicalNamesLower = <String>{};
  final Set<String> _namesLower = <String>{};
  final Set<String> _foldedTokens = <String>{};
  final List<(SpecFeatureSpec, BusinessObjectSpec)> _definitions =
      <(SpecFeatureSpec, BusinessObjectSpec)>[];

  bool matchesIdentity(String objectIdLower, String technicalNameLower) =>
      (objectIdLower.isNotEmpty && _objectIdsLower.contains(objectIdLower)) ||
      (technicalNameLower.isNotEmpty &&
          _technicalNamesLower.contains(technicalNameLower));

  bool matchesQuery(String queryLower, String queryFolded) {
    for (final id in _objectIdsLower) {
      if (id.contains(queryLower)) return true;
    }
    for (final tech in _technicalNamesLower) {
      if (tech.contains(queryLower)) return true;
    }
    for (final name in _namesLower) {
      if (name.contains(queryLower)) return true;
    }
    if (queryFolded.isNotEmpty) {
      for (final token in _foldedTokens) {
        if (token.contains(queryFolded)) return true;
      }
    }
    return false;
  }

  void addDefinition(SpecFeatureSpec feature, BusinessObjectSpec object) {
    final isVal = feature.effectiveStatus == SpecPortfolioStatus.validated;
    if (isVal && !_canonicalIsValidated) {
      canonicalObject = object;
      _canonicalIsValidated = true;
    }
    _register(feature, object);
  }

  void _register(SpecFeatureSpec feature, BusinessObjectSpec object) {
    final idLower = object.id.trim().toLowerCase();
    final techLower = object.technicalName.trim().toLowerCase();
    final nameLower = object.name.trim().toLowerCase();
    if (idLower.isNotEmpty) {
      _objectIdsLower.add(idLower);
      _foldedTokens.add(SpecForgeToolRegistry._foldLatinAccentsLower(idLower));
    }
    if (techLower.isNotEmpty) {
      _technicalNamesLower.add(techLower);
      _foldedTokens.add(
        SpecForgeToolRegistry._foldLatinAccentsLower(techLower),
      );
    }
    if (nameLower.isNotEmpty) {
      _namesLower.add(nameLower);
      _foldedTokens.add(
        SpecForgeToolRegistry._foldLatinAccentsLower(nameLower),
      );
    }
    _definitions.add((feature, object));
  }

  List<(SpecFeatureSpec, BusinessObjectSpec)> get _orderedDefinitions =>
      <(SpecFeatureSpec, BusinessObjectSpec)>[
        for (final entry in _definitions)
          if (entry.$1.effectiveStatus == SpecPortfolioStatus.validated) entry,
        for (final entry in _definitions)
          if (entry.$1.effectiveStatus != SpecPortfolioStatus.validated) entry,
      ];

  List<BusinessAttribute> get mergedAttributes => _mergeAttributeLists([
    for (final (_, obj) in _orderedDefinitions) obj.attributes,
  ]);

  static List<BusinessAttribute> _mergeAttributeLists(
    Iterable<List<BusinessAttribute>> sources,
  ) {
    final indexByName = <String, int>{};
    final merged = <BusinessAttribute>[];
    for (final list in sources) {
      for (final attr in list) {
        final key = attr.name.toLowerCase();
        final existingIdx = indexByName[key];
        if (existingIdx == null) {
          indexByName[key] = merged.length;
          merged.add(attr);
        } else if (attr.children.isNotEmpty) {
          final existing = merged[existingIdx];
          final combinedChildren = _mergeAttributeLists(
            <List<BusinessAttribute>>[existing.children, attr.children],
          );
          if (combinedChildren.length != existing.children.length) {
            merged[existingIdx] = existing.copyWith(children: combinedChildren);
          }
        }
      }
    }
    return merged;
  }

  List<BusinessRelation> get mergedRelations {
    final seen = <String>{};
    final merged = <BusinessRelation>[];
    for (final (_, obj) in _orderedDefinitions) {
      for (final rel in obj.relations) {
        if (seen.add(rel.name.toLowerCase())) {
          merged.add(rel);
        }
      }
    }
    return merged;
  }

  List<LifecycleState> get mergedLifecycleStates {
    final seen = <String>{};
    final merged = <LifecycleState>[];
    for (final (_, obj) in _orderedDefinitions) {
      for (final state in obj.lifecycleStates) {
        if (seen.add(state.name.toLowerCase())) {
          merged.add(state);
        }
      }
    }
    return merged;
  }

  List<LifecycleTransition> get mergedLifecycleTransitions {
    final seen = <String>{};
    final merged = <LifecycleTransition>[];
    for (final (_, obj) in _orderedDefinitions) {
      for (final tr in obj.lifecycleTransitions) {
        final key =
            '${tr.fromState.toLowerCase()}->${tr.toState.toLowerCase()}';
        if (seen.add(key)) {
          merged.add(tr);
        }
      }
    }
    return merged;
  }

  Map<String, Object?> toToolJson({
    required List<BusinessObjectSpec> activeObjects,
    required List<SpecFeatureSpec> validatedSiblings,
    required bool includeFullAttributes,
  }) {
    final attrs = mergedAttributes;
    final rels = mergedRelations;
    final states = mergedLifecycleStates;
    final transitions = mergedLifecycleTransitions;
    final totalAttrCount = attrs.fold<int>(
      0,
      (sum, a) => sum + a.totalAttributeCount,
    );
    final presentInActive = activeObjects.any(
      (o) => matchesIdentity(
        o.id.trim().toLowerCase(),
        o.technicalName.trim().toLowerCase(),
      ),
    );
    final hasValidatedDefinition = _definitions.any(
      (entry) => entry.$1.effectiveStatus == SpecPortfolioStatus.validated,
    );

    return <String, Object?>{
      'id': canonicalObject.id,
      'technicalName': canonicalObject.technicalName,
      'name': canonicalObject.name,
      if (canonicalObject.description.isNotEmpty)
        'description': canonicalObject.description,
      'aggregateRoot': canonicalObject.aggregateRoot,
      'presentInActiveFeature': presentInActive,
      'hasValidatedSiblingFeature': hasValidatedDefinition,
      'totalAttributeCount': totalAttrCount,
      'relationCount': rels.length,
      'definedInFeatures': <Map<String, Object?>>[
        for (final (f, obj) in _definitions)
          <String, Object?>{
            'featureId': f.id,
            if (f.code.isNotEmpty) 'code': f.code,
            'name': f.name,
            'status': f.effectiveStatus.name,
            'statusLabel': f.effectiveStatus.label,
            'objectId': obj.id,
            'technicalName': obj.technicalName,
            'attributeCount': obj.totalAttributeCount,
          },
      ],
      if (!includeFullAttributes) ...<String, Object?>{
        'attributeSummary': <String>[
          for (final a in attrs)
            '${a.name}: ${a.type.dslKeyword}${a.isArray ? '[]' : ''}${a.required ? '!' : ''}',
        ],
        if (states.isNotEmpty)
          'lifecycleStateNames': <String>[for (final s in states) s.name],
      } else ...<String, Object?>{
        'attributes': <Map<String, Object?>>[
          for (final a in attrs) _serializeFullAttribute(a),
        ],
        if (rels.isNotEmpty)
          'relations': <Map<String, Object?>>[for (final r in rels) r.toJson()],
        'lifecycleStates': <Map<String, Object?>>[
          for (final s in states) s.toJson(),
        ],
        if (transitions.isNotEmpty)
          'lifecycleTransitions': <Map<String, Object?>>[
            for (final t in transitions) t.toJson(),
          ],
        'usedByValidatedFeatureArtifacts': _collectValidatedDependentArtifacts(
          validatedSiblings,
        ),
      },
    };
  }

  Map<String, Object?> _serializeFullAttribute(BusinessAttribute a) =>
      <String, Object?>{
        'id': a.id,
        'name': a.name,
        'type': a.type.name,
        'required': a.required,
        if (a.nullable) 'nullable': a.nullable,
        if (a.unique) 'unique': a.unique,
        'isArray': a.isArray,
        if (a.estimatedMaxRows != null) 'estimatedMaxRows': a.estimatedMaxRows,
        if (a.defaultValue != null) 'defaultValue': a.defaultValue,
        'enumValues': a.enumValues,
        'referenceObjectId': a.referenceObjectId,
        if (a.valueObjectId.isNotEmpty) 'valueObjectId': a.valueObjectId,
        'description': a.description,
        if (a.constraints.isNotEmpty) 'constraints': a.constraints,
        if (a.schemaConstraints.isNotEmpty)
          'schemaConstraints': a.schemaConstraints.toJson(),
        'children': <Map<String, Object?>>[
          for (final c in a.children) _serializeFullAttribute(c),
        ],
      };

  List<Map<String, Object?>> _collectValidatedDependentArtifacts(
    List<SpecFeatureSpec> validatedSiblings,
  ) {
    final allMatchKeys = <String>{
      ..._objectIdsLower,
      ..._technicalNamesLower,
      ..._namesLower,
    };
    final dependents = <Map<String, Object?>>[];

    for (final f in validatedSiblings) {
      final featureMatchKeys = <String>{...allMatchKeys};
      for (final obj in f.businessObjects) {
        if (matchesIdentity(
          obj.id.trim().toLowerCase(),
          obj.technicalName.trim().toLowerCase(),
        )) {
          featureMatchKeys
            ..add(obj.id.trim().toLowerCase())
            ..add(obj.technicalName.trim().toLowerCase())
            ..add(obj.name.trim().toLowerCase());
        }
      }

      final featureLabel = f.code.trim().isNotEmpty ? f.code.trim() : f.name;

      for (final rule in f.businessRules) {
        final matchesTargetId = rule.targetObjectIds.any(
          (ref) => featureMatchKeys.contains(ref.trim().toLowerCase()),
        );
        final matchesTargetAttr = rule.targetAttributes.any((attrPath) {
          final dotIdx = attrPath.indexOf('.');
          if (dotIdx <= 0) return false;
          final prefix = attrPath.substring(0, dotIdx).trim().toLowerCase();
          return featureMatchKeys.contains(prefix);
        });
        if (matchesTargetId || matchesTargetAttr) {
          dependents.add(<String, Object?>{
            'kind': 'businessRule',
            'featureId': f.id,
            if (f.code.isNotEmpty) 'featureCode': f.code,
            'featureName': f.name,
            'artifactId': rule.id,
            'code': rule.code,
            'title': rule.title,
            'category': rule.category.name,
            if (rule.targetObjectIds.isNotEmpty)
              'targetObjectIds': rule.targetObjectIds,
            if (rule.targetAttributes.isNotEmpty)
              'targetAttributes': rule.targetAttributes,
            'summary': '$featureLabel · ${rule.code} — ${rule.title}',
          });
        }
      }

      for (final screen in f.uxSpec.screens) {
        final matchesPrimary = featureMatchKeys.contains(
          screen.primaryObjectId.trim().toLowerCase(),
        );
        final slotAttrs = <String>{};
        var matchesSlot = false;
        for (final zone in screen.zones) {
          for (final slot in zone.slots) {
            if (featureMatchKeys.contains(
              slot.businessObjectId.trim().toLowerCase(),
            )) {
              matchesSlot = true;
              slotAttrs.addAll(slot.attributeNames);
            }
          }
        }
        if (matchesPrimary || matchesSlot) {
          dependents.add(<String, Object?>{
            'kind': 'uxScreen',
            'featureId': f.id,
            if (f.code.isNotEmpty) 'featureCode': f.code,
            'featureName': f.name,
            'artifactId': screen.id,
            'code': screen.code,
            'title': screen.name,
            if (slotAttrs.isNotEmpty)
              'referencedAttributes': slotAttrs.toList(),
            'summary': '$featureLabel · ${screen.code} — ${screen.name}',
          });
        }
      }

      for (final fixture in f.qaSpec.fixtures) {
        if (featureMatchKeys.contains(
          fixture.businessObjectId.trim().toLowerCase(),
        )) {
          dependents.add(<String, Object?>{
            'kind': 'qaFixture',
            'featureId': f.id,
            if (f.code.isNotEmpty) 'featureCode': f.code,
            'featureName': f.name,
            'artifactId': fixture.id,
            'code': fixture.code,
            'title': fixture.name,
            if (fixture.payload.isNotEmpty)
              'payloadKeys': fixture.payload.keys.toList(),
            'summary': '$featureLabel · ${fixture.code} — ${fixture.name}',
          });
        }
      }
    }

    return dependents;
  }
}
