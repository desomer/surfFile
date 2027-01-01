part of '../spec_app_tools.dart';

/// Outils Ux : lecture, audit et navigation de l’atelier UX.
const List<VibeToolDeclaration> _uxToolDeclarations = <VibeToolDeclaration>[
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
          'description': 'Alias optionnel de idOrCode pour cibler un écran UX.',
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
];

/// Exécuteurs des outils déclarés dans [_uxToolDeclarations].
Map<String, VibeToolHandler> _uxToolHandlers({
  required SpecForgeProject? Function() readProject,
  required List<UxCoherenceIssue> Function(SpecForgeProject project)?
  onRunUxCoherenceAudit,
  required FocusUxItemCallback? onFocusUxItem,
}) => <String, VibeToolHandler>{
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
        data: <String, Object?>{'kind': 'journey', 'journey': journey.toJson()},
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
    final journeyRaw = (call.arguments['journeyId'] as String?)?.trim() ?? '';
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
};
