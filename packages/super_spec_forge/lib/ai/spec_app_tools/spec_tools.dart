part of '../spec_app_tools.dart';

/// Outils Spec : lecture et modification du cahier des charges, des objets et des règles métier.
const List<VibeToolDeclaration> _specToolDeclarations = <VibeToolDeclaration>[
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
    description: 'Liste en lecture seule les applicatifs du catalogue Design (applications externes, Tools openSource, Fronts Web/Mobile, BFF, microservices, monolithes) par domaine applicatif ainsi que leurs capabilities et sous-capabilities.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'domainCodeOrId': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel sur un domaine applicatif par son id, domainCode ou nom.',
        },
        'kind': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel par catégorie d’applicatif (webFront, mobileApp, bff, microservice, monolith, worker, dataStore, messaging, externalApp, openSourceTool).',
        },
        'query': <String, Object?>{
          'type': 'string',
          'description': 'Recherche texte optionnelle dans le nom/code/fournisseur/description des applicatifs ou dans le nom/code/owner/description des capabilities et sous-capabilities.',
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
          'description':
              'Identifiant, serviceCode ou nom du système/service à inspecter.',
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
];

/// Exécuteurs des outils déclarés dans [_specToolDeclarations].
Map<String, VibeToolHandler> _specToolHandlers({
  required SpecForgeProject? Function() readProject,
  required Future<void> Function(SpecForgeProject updated)? onUpdateProject,
  required Future<void> Function(SpecForgeStage stage)? onNavigateStage,
  required void Function(String? objectId)? onFocusObject,
  required FocusSelectionCallback? onFocusSelection,
  required void Function(String? flowId)? onFocusEventStormFlow,
  required void Function(String? storyId)? onFocusExampleStory,
  required void Function(String query)? onFilterBusinessObjects,
  required CompanyGlossary Function()? readCompanyGlossary,
  required GlossaryGovernanceCatalog Function()? readGlossaryGovernance,
  required DomainCatalog Function()? readDomainCatalog,
  required BusinessObjectModelPreferences Function()? readModelPreferences,
  required bool Function(SpecCoherenceIssue issue)? coherenceIssueFilter,
}) => <String, VibeToolHandler>{
  'get_lexicon_and_synonyms': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final q = (call.arguments['query'] as String?)?.trim().toLowerCase() ?? '';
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
              : companyGlossary.terms.where((t) => t.matchesQuery(q)).toList());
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
    final moduleFilter = (call.arguments['moduleId'] as String?)?.trim() ?? '';
    final priorityRaw = (call.arguments['priority'] as String?)?.trim() ?? '';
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
        'nfrCount': project.cahierDesCharges.nonFunctionalRequirements.length,
        'nonFunctionalRequirements': [
          for (final n in project.cahierDesCharges.nonFunctionalRequirements)
            n.toJson(),
        ],
        'implementationStates': <String, Object?>{
          for (final entry in project.implementationStates.entries)
            entry.key: entry.value.name,
        },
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
    return _executeInspectSystemCapabilities(catalog: catalog, call: call);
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
        (call.arguments['storyIdOrCode'] as String?)?.trim().toLowerCase() ??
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
            (resolvedObj != null && r.targetObjectIds.contains(resolvedObj.id));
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
        (call.arguments['type'] as String?)?.trim().toLowerCase() ?? 'error';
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
    final attrName = (call.arguments['attributeName'] as String?)?.trim() ?? '';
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
        final match = _resolveAttributePath(targetObj.attributes, attrQuery);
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
          final match = _resolveAttributePath(candidate.attributes, attrQuery);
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
                s.id.toLowerCase() == needle || s.code.toLowerCase() == needle,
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
        onFocusSelection(objectId: resolvedId, attributePath: resolvedAttrPath);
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
};

({List<String> ids, List<String> names})? _resolveAttributePath(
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

int _countMatchingAttributes(List<BusinessAttribute> attrs, String lowerQuery) {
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

String _singularizePascal(String raw) {
  final cleaned = raw.trim();
  final singular = cleaned.endsWith('s') && cleaned.length > 2
      ? cleaned.substring(0, cleaned.length - 1)
      : cleaned;
  return _toPascal(singular);
}

String _toPascal(String input) {
  final words = input
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((w) => w.isNotEmpty);
  if (words.isEmpty) return 'ObjetMetier';
  return words.map((w) => '${w[0].toUpperCase()}${w.substring(1)}').join();
}

String _toCamel(String pascal) => pascal.isEmpty
    ? 'parent'
    : '${pascal[0].toLowerCase()}${pascal.substring(1)}';
