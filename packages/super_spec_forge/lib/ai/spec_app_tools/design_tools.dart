part of '../spec_app_tools.dart';

/// Outils Design : urbanisation, Context Map et Run.
const List<VibeToolDeclaration>
_architectureToolDeclarations = <VibeToolDeclaration>[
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
          'description':
              'Filtre optionnel par id, code ou nom de Bounded Context.',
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
          'description':
              'Inclut les capabilities inactives (false par défaut).',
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
          'description':
              'Filtre optionnel par criticité (low, medium, high, critical).',
        },
        'query': <String, Object?>{
          'type': 'string',
          'description': 'Recherche texte optionnelle.',
        },
        'includeInactive': <String, Object?>{
          'type': 'boolean',
          'description':
              'Inclut les Bounded Contexts inactifs (false par défaut).',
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
          'description':
              'Filtre optionnel par id, code ou nom de domaine applicatif.',
        },
        'boundedContextId': <String, Object?>{
          'type': 'string',
          'description':
              'Filtre optionnel par id, code ou nom de Bounded Context.',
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
    description: 'Lit le graphe « Plan interactif du SI » en cours d’affichage (mode de regroupement, profondeur sémantique L1–L6, filtres multi-sélection actifs et résolus, profil de vue actif, focus de drill-down, nœud/liaison sélectionnés, hiérarchie de nœuds visibles, liaisons remontées entre boîtes, parcours transverses et profils sauvegardés). Permet aussi d’inspecter un profil sauvegardé précis ou de simuler une profondeur / un regroupement différent en lecture seule. Le palier filtre par nature de boîte (L3 = applications, jamais d’API ; L4 = APIs, services et cas d’usage). Une application présente dans plusieurs boîtes porte le même `canonicalKey` et un `occurrencesCount` : ne la comptez qu’une fois.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'profileIdOrName': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou nom d’un profil de vue sauvegardé à charger en lecture seule à la place de la vue courante.',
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
          'description': 'Surcharge optionnelle du mode de regroupement racine : `byCapability` (Capability Map), `byCapabilityApps` (une boîte par capability L1 contenant ses applications, doublons compris), `byProduct` (fonctions et produits), `byDomain` (domaines applicatifs), `byApplication` (applications uniques à plat).',
        },
        'zoomDepth': <String, Object?>{
          'type': 'string',
          'enum': <String>['L1', 'L2', 'L3', 'L4', 'L5', 'L6'],
          'description': 'Surcharge optionnelle du palier visible : L1 domaines et capabilities, L2 Bounded Contexts, L3 applications, L4 services, APIs et cas d’usage, L5 agrégats et composants, L6 descriptions et attributs. Sans valeur, demander `byCapabilityApps` ou `byApplication` ouvre au moins L3.',
        },
        'focusNodeId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant d’un nœud du Plan sur lequel centrer le sous-arbre (drill-down).',
        },
        'includeAllDescendants': <String, Object?>{
          'type': 'boolean',
          'description': 'Si true, retourne tous les descendants sous le nœud focalisé quelle que soit la profondeur zoomDepth (false par défaut = respecte exactement ce qui est déplié à l’écran).',
        },
        'includeEdges': <String, Object?>{
          'type': 'boolean',
          'description': 'Inclut la liste des liaisons (relations DDD, dépendances, flux C4, réalisations) résolues sur les nœuds visibles (true par défaut).',
        },
        'includeFlows': <String, Object?>{
          'type': 'boolean',
          'description': 'Inclut le détail du parcours actif et la liste des parcours transverses disponibles (true par défaut).',
        },
        'includeAttributes': <String, Object?>{
          'type': 'boolean',
          'description': 'Inclut les descriptions longues et attributs détaillés des nœuds (automatiquement activé en L6, false sinon par défaut).',
        },
        'maxNodes': <String, Object?>{
          'type': 'integer',
          'description': 'Nombre maximal de nœuds retournés dans la hiérarchie (par défaut 250, max 1000).',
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
          'description':
              'Filtre optionnel (global, domain, environment, service).',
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
  // -------------------------------------------------------------------------
  // Lot 3 : Introspection Design fine
  // -------------------------------------------------------------------------
];

/// Outils Design : modèles, contrats, itérations et gouvernance.
const List<VibeToolDeclaration> _designToolDeclarations = <VibeToolDeclaration>[
  VibeToolDeclaration(
    name: 'list_value_objects',
    description: 'Liste et inspecte les Value Objects du Shared Kernel et des domaines Design (scalaires et composites, contraintes JSON Schema, règles de normalisation et exemples valides/invalides).',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'scope': <String, Object?>{
          'type': 'string',
          'description':
              'Portée : "all" (défaut), "shared" (Shared Kernel) ou "domain".',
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
          'description':
              'Filtre optionnel sur une application frontale précise.',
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
          'description':
              'Filtre optionnel des environnements sur un domaine précis.',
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
          'description':
              'Identifiant, code ou nom du domaine (défaut : domaine actif).',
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
          'description':
              'Filtre optionnel par statut (draft, approved, deprecated).',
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
          'description':
              'Recherche texte optionnelle sur les règles techniques.',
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
          'description':
              'Statut attendu sur stage (pending, inProgress, done, notDone).',
        },
        'query': <String, Object?>{
          'type': 'string',
          'description': 'Recherche texte optionnelle.',
        },
        'includeBacklog': <String, Object?>{
          'type': 'boolean',
          'description':
              'Inclut aussi les tickets du backlog Build (true par défaut).',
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
          'description':
              'Exclut les constats déjà acquittés (false par défaut).',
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
          'description':
              'Identifiant d’une session précise à inspecter en détail.',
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
];

/// Exécuteurs des outils déclarés dans [_architectureToolDeclarations] et
/// [_designToolDeclarations].
Map<String, VibeToolHandler> _designToolHandlers({
  required SpecForgeProject? Function() readProject,
  required CompanyGlossary Function()? readCompanyGlossary,
  required GlossaryGovernanceCatalog Function()? readGlossaryGovernance,
  required DomainCatalog Function()? readDomainCatalog,
  required BusinessObjectModelPreferences Function()? readModelPreferences,
  required AdrCatalog Function()? readAdrCatalog,
  required Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
  required ContextMapFocusSnapshot Function()? readContextMapFocus,
  required ArchitecturePlanViewSnapshot? Function()?
  readArchitecturePlanSnapshot,
  required FocusContextMapCallback? onFocusContextMap,
  required RunCatalog Function()? readRunCatalog,
  required RunCatalog Function()? readBuildCatalog,
  required List<WorkshopCollabSessionIndexEntry> Function()?
  readWorkshopCollabIndex,
  required Map<String, WorkshopCollabSession> Function()?
  readWorkshopCollabCache,
  required String? Function()? readActiveDesignDomainId,
  required Future<void> Function(String domainId, DomainContracts updated)?
  onUpdateDomainContracts,
}) => <String, VibeToolHandler>{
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
};
