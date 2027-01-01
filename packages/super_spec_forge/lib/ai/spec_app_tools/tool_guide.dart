part of '../spec_app_tools.dart';

/// Ligne de guide (nom → rôle) de chaque outil, dans l'ordre de [declarations].
const List<(String, String)> _toolGuideLines = <(String, String)>[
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
