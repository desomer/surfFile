part of '../spec_app_tools.dart';

/// Outils Workspace : recherche, ouverture et renommage des projets du workspace.
const List<VibeToolDeclaration>
_workspaceToolDeclarations = <VibeToolDeclaration>[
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
          'description':
              'Nombre maximal de projets retournés (défaut 50, max 200).',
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
          'description':
              'Identifiant, nom ou nom de dossier du projet à inspecter.',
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
          'description':
              'Texte à placer dans la barre de recherche ("" pour vider).',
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
          'description':
              'Date de début YYYY-MM-DD (passe datePreset à "custom").',
        },
        'customEndDate': <String, Object?>{
          'type': 'string',
          'description':
              'Date de fin YYYY-MM-DD (passe datePreset à "custom").',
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
          'description':
              'Identifiant, nom ou nom de dossier du projet à ouvrir.',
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
          'description':
              'Nouveau nom court et professionnel du projet (non vide).',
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
    description: 'Recherche hybride (SQLite FTS5 BM25 + vecteurs sémantiques RRF) dans toute la mémoire du workspace SpecForge : projets, features, règles de gestion RG-xxx, exigences EXF/ENF, objets métiers, briefs découpés par lignes, domaines/services/capabilities/modèles Design, Value Objects, ADR, glossaire d’entreprise et demandes/tâches Run.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'query': <String, Object?>{
          'type': 'string',
          'description': 'Question, concept métier ou technique, code ou expression à rechercher dans le workspace.',
        },
        'scopes': <String, Object?>{
          'type': 'array',
          'items': <String, Object?>{'type': 'string'},
          'description': 'Périmètres optionnels : metadata, initiatives, vision, lexicon, requirements, eventStorming, impactAnalysis, businessObjects, exampleMapping, businessRules, ux, qa, cost, closure, briefs, design, architecture, adr, glossary, run.',
        },
        'entityKinds': <String, Object?>{
          'type': 'array',
          'items': <String, Object?>{'type': 'string'},
          'description': 'Natures fines optionnelles : business_rule, business_object, brief_chunk, ux_document, ux_route, qa_bdd_step, feature_closure, adr, domain, service, capability, design_contract, value_object, inbound_endpoint, outbound_call, use_case, saga, front_component, front_screen, front_navigation, bounded_context, context_map_relation, enterprise_capability, business_function, product, value_stream, business_process, c4_element, glossary_term, run_request, run_recurring_task…',
        },
        'projectIds': <String, Object?>{
          'type': 'array',
          'items': <String, Object?>{'type': 'string'},
          'description': 'Filtre optionnel par identifiants de projets.',
        },
        'domainIds': <String, Object?>{
          'type': 'array',
          'items': <String, Object?>{'type': 'string'},
          'description':
              'Filtre optionnel par identifiants de domaines Design.',
        },
        'mode': <String, Object?>{
          'type': 'string',
          'enum': <String>['hybrid', 'lexical', 'semantic'],
          'description': 'Mode de recherche : "hybrid" (défaut, FTS5 + vecteurs RRF), "lexical" (FTS5 seul) ou "semantic" (vecteurs uniquement).',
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
    description: 'Trouve les artefacts du workspace les plus similaires à un artefact existant (par entityKind + entityId ou code) ou à un texte libre : idéal pour détecter doublons de demandes Run, règles RG-xxx redondantes, ADR applicables ou capacités/objets réutilisables.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'entityKind': <String, Object?>{
          'type': 'string',
          'description': 'Nature de l’artefact source (ex. run_request, business_rule, adr, business_object, design_contract, glossary_term).',
        },
        'entityId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant technique de l’artefact source.',
        },
        'code': <String, Object?>{
          'type': 'string',
          'description': 'Code métier de l’artefact source (ex. RG-001, ADR-003, REQ-012) si entityId n’est pas connu.',
        },
        'projectId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant du projet source (optionnel).',
        },
        'text': <String, Object?>{
          'type': 'string',
          'description': 'Texte libre à comparer au workspace (alternatif à entityId/code).',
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
];

/// Exécuteurs des outils déclarés dans [_workspaceToolDeclarations].
Map<String, VibeToolHandler> _workspaceToolHandlers({
  required SpecForgeProject? Function() readProject,
  required Future<void> Function(SpecForgeProject updated)? onUpdateProject,
  required DomainCatalog Function()? readDomainCatalog,
  required List<SpecProjectSummary> Function()? readWorkspaceProjects,
  required Future<SpecForgeProject?> Function(String projectId)?
  onLoadWorkspaceProject,
  required ProjectSearchFilterState Function()? readProjectSearchFilters,
  required void Function(ProjectSearchFilterState next)?
  onApplyProjectSearchFilters,
  required Future<bool> Function(String projectId, {String destination})?
  onOpenWorkspaceProject,
  required RenameWorkspaceProjectCallback? onRenameWorkspaceProject,
  required DateTime Function()? readNow,
  required Future<HybridSearchResponse> Function(HybridSearchQuery query)?
  onHybridSearchWorkspace,
  required FindSimilarWorkspaceItemsCallback? onFindSimilarWorkspaceItems,
}) => <String, VibeToolHandler>{
  'list_workspace_projects': (call) async {
    final projects = readWorkspaceProjects?.call() ?? const [];
    final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
    final currentFilters =
        readProjectSearchFilters?.call() ?? ProjectSearchFilterState.initial;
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
      loadProject: onLoadWorkspaceProject ?? ((_) async => null),
      hybridSearch: onHybridSearchWorkspace,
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
      loadProject: onLoadWorkspaceProject ?? ((_) async => null),
    );
  },
  'apply_project_search_filters': (call) async {
    final projects = readWorkspaceProjects?.call() ?? const [];
    final catalog = readDomainCatalog?.call() ?? DomainCatalog.empty;
    final currentFilters =
        readProjectSearchFilters?.call() ?? ProjectSearchFilterState.initial;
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
        message: 'L’ouverture directe de projet n’est pas disponible dans ce contexte.',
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
        message: 'Indique soit "text", soit "entityId" ou "code" pour trouver des artefacts similaires.',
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
};
