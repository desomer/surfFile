/// Panneau latéral de Chat IA dédié au Studio « États & Transitions (F4) »
/// ([StatechartAiChatPane]).
///
/// Permet de créer ou modifier les machines à états (`stateMachines`), les
/// gardes de navigation (`routeGuards`) et de les brancher directement sur les
/// pages et composants/actions existants de l'application (`behaviors` :
/// `sendStateEvent`, `bindMachineState`, `goToPage`, `goBack`, validateurs
/// `machineInState` / `machineHasTag`).
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../../ai/call_gemini.dart';
import '../../../models/component_behavior.dart';
import '../../../models/component_config.dart';
import '../../../models/state_machines/state_machine_analyzer.dart';
import '../../../models/state_machines/state_machine_models.dart';
import '../../../models/super_action_config.dart';
import '../../../models/super_value_config.dart';
import '../../../theme/appearance.dart';
import '../ai/vibe_chat_widgets.dart';
import 'statechart_auto_layout.dart';

/// Signature injectable d'un générateur de réponse IA pour [StatechartAiChatPane].
typedef StatechartAiGenerator =
    Future<String> Function(
      String prompt, {
      String? systemInstruction,
      String? staticGuide,
    });

/// Signature injectable d'un flux SSE supportant le function calling pour
/// [StatechartAiChatPane].
typedef StatechartAiStreamGenerator =
    Stream<GeminiStreamEvent> Function(
      String prompt, {
      String? systemInstruction,
      String? staticGuide,
      List<VibeToolDeclaration> tools,
      List<Map<String, Object?>>? conversationContents,
      bool enforceJsonResponse,
    });

/// Registre d'outils lecture seule exposés au Chat IA du Studio d'états
/// ([StatechartAiChatPane]) pour explorer pages, routes, composants,
/// comportements, machines à états et diagnostics.
abstract final class StatechartAiToolRegistry {
  /// Guide textuel concis injecté dans le guide statique du Studio d'états.
  static String toolsGuide() => const [
    'OUTILS D’INTROSPECTION LECTURE SEULE DISPONIBLES :',
    '1. `list_app_pages_and_routes` : liste toutes les pages, routes, shells et `routeGuards` associés.',
    '2. `list_app_components_and_behaviors` : liste/filtre les composants de l’apparence (`query`, `componentType`, `onlyWithBehaviors`) avec leurs libellés et `behaviors` courants.',
    '3. `inspect_state_machine` : lit la définition complète d’une machine à états (`machineId`) ou résume toutes les machines et `routeGuards`.',
    '4. `get_state_machine_diagnostics` : retourne les diagnostics statiques courants filtrables par `machineId` et `severity`.',
  ].join('\n');

  /// Déclarations statiques des outils lecture seule.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    VibeToolDeclaration(
      name: 'list_app_pages_and_routes',
      description:
          'Liste toutes les pages et routes de l’application (avec shells et gardes de navigation associés).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur le nom, l’identifiant ou la route.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_app_components_and_behaviors',
      description:
          'Liste les composants de l’apparence et leurs comportements (`behaviors`) courants.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur l’identifiant, le type ou le libellé.',
          },
          'componentType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par type de composant (action, value, indicator…).',
          },
          'onlyWithBehaviors': <String, Object?>{
            'type': 'boolean',
            'description': 'Ne retourne que les composants portant au moins un behavior.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_state_machine',
      description:
          'Inspecte en détail une machine à états précise (`machineId`) ou liste le résumé de toutes les machines et `routeGuards`.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'machineId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant d’une machine à états précise.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_state_machine_diagnostics',
      description:
          'Consulte les diagnostics d’analyse statique des machines à états (états transitoires non bornés, cibles ou gardes invalides).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'machineId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par machineId.',
          },
          'severity': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par gravité (error, warning, info).',
          },
        },
      },
    ),
  ];

  /// Construit un [VibeAppToolRegistry] connecté au brouillon courant du Studio.
  static VibeAppToolRegistry build({
    required Appearance Function() readAppearance,
    required AppStateMachineCatalog Function() readStateMachines,
    required Map<String, List<ComponentBehavior>> Function() readBehaviors,
    required List<StateMachineDiagnostic> Function() readDiagnostics,
  }) {
    String norm(String raw) => raw.trim().toLowerCase();
    final handlers = <String, VibeToolHandler>{
      'list_app_pages_and_routes': (call) async {
        final app = readAppearance();
        final sm = readStateMachines();
        final query = norm((call.arguments['query'] as String?) ?? '');
        final pages = <Map<String, Object?>>[
          <String, Object?>{
            'id': 'root',
            'name': 'Racine',
            'path': '/',
            'pageType': 'root',
          },
          for (final page in app.pageCatalog.pages)
            <String, Object?>{
              'id': page.id,
              'name': page.name,
              'path': page.path,
              'pageType': page.pageType.name,
              if (page.shellId != null) 'shellId': page.shellId,
            },
        ].where((p) {
          if (query.isEmpty) return true;
          return norm('${p['id']} ${p['name']} ${p['path']}').contains(query);
        }).toList();
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'pagesCount': pages.length,
            'pages': pages,
            'routeGuardsCount': sm.routeGuards.length,
            'routeGuards': [for (final g in sm.routeGuards) g.toJson()],
          },
        );
      },
      'list_app_components_and_behaviors': (call) async {
        final app = readAppearance();
        final behaviorsMap = readBehaviors();
        final query = norm((call.arguments['query'] as String?) ?? '');
        final typeFilter = norm(
          (call.arguments['componentType'] as String?) ?? '',
        );
        final onlyWithBehaviors =
            call.arguments['onlyWithBehaviors'] as bool? ?? false;

        final components = <Map<String, Object?>>[];
        for (final entry in app.components.entries) {
          final id = entry.key;
          final comp = entry.value;
          final behaviors = behaviorsMap[id] ?? const <ComponentBehavior>[];
          if (onlyWithBehaviors && behaviors.isEmpty) continue;
          if (typeFilter.isNotEmpty &&
              !norm(comp.componentType).contains(typeFilter)) {
            continue;
          }
          final label = comp is SuperActionConfig
              ? (comp.label.isNotEmpty ? comp.label : comp.tooltip)
              : (comp is SuperValueConfig
                    ? (comp.label.isNotEmpty ? comp.label : comp.initialText)
                    : '');
          if (query.isNotEmpty &&
              !norm('$id ${comp.componentType} $label').contains(query)) {
            continue;
          }
          components.add(<String, Object?>{
            'id': id,
            'componentType': comp.componentType,
            if (label.isNotEmpty) 'label': label,
            'behaviorsCount': behaviors.length,
            if (behaviors.isNotEmpty)
              'behaviors': [for (final b in behaviors) b.toCompactJson()],
          });
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'componentsCount': components.length,
            'components': components,
          },
        );
      },
      'inspect_state_machine': (call) async {
        final sm = readStateMachines();
        final machineId = (call.arguments['machineId'] as String?)?.trim() ?? '';
        if (machineId.isNotEmpty) {
          final found = sm.machines[machineId];
          if (found == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Machine à états « $machineId » introuvable.',
            );
          }
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'machineId': machineId,
              'machine': found.toCompactJson(),
              'routeGuards': [
                for (final g in sm.routeGuards)
                  if (g.machineId == machineId) g.toJson(),
              ],
            },
          );
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'machinesCount': sm.machines.length,
            'machines': [
              for (final e in sm.machines.entries)
                <String, Object?>{
                  'id': e.key,
                  'initial': e.value.initial,
                  'statesCount': e.value.states.length,
                  'stateIds': e.value.states.keys.toList(),
                },
            ],
            'routeGuardsCount': sm.routeGuards.length,
          },
        );
      },
      'get_state_machine_diagnostics': (call) async {
        final diags = readDiagnostics();
        final machineFilter = norm(
          (call.arguments['machineId'] as String?) ?? '',
        );
        final sevFilter = norm((call.arguments['severity'] as String?) ?? '');
        final matched = <Map<String, Object?>>[
          for (final d in diags)
            if ((machineFilter.isEmpty ||
                    norm(d.machineId) == machineFilter) &&
                (sevFilter.isEmpty || norm(d.severity.name) == sevFilter))
              <String, Object?>{
                'severity': d.severity.name,
                'machineId': d.machineId,
                if (d.stateId != null) 'stateId': d.stateId,
                'code': d.code,
                'message': d.message,
              },
        ];
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'diagnosticsCount': matched.length,
            'diagnostics': matched,
          },
        );
      },
    };

    return VibeAppToolRegistry([
      for (final decl in declarations)
        VibeRegisteredTool(declaration: decl, handler: handlers[decl.name]!),
    ]);
  }

  /// Formate un résumé court pour [VibeToolTrace].
  static String summarizeResult(VibeToolCall call, VibeToolResult result) {
    if (result.isError) {
      return (result.data['error'] as String?) ?? 'Erreur';
    }
    return switch (call.name) {
      'list_app_pages_and_routes' =>
        '${result.data['pagesCount'] ?? 0} page(s), ${result.data['routeGuardsCount'] ?? 0} garde(s)',
      'list_app_components_and_behaviors' =>
        '${result.data['componentsCount'] ?? 0} composant(s)',
      'inspect_state_machine' =>
        result.data['machineId'] != null
            ? 'Machine ${result.data['machineId']}'
            : '${result.data['machinesCount'] ?? 0} machine(s)',
      'get_state_machine_diagnostics' =>
        '${result.data['diagnosticsCount'] ?? 0} diagnostic(s)',
      _ => 'OK',
    };
  }
}

/// Patch structuré renvoyé par le Chat IA du Studio d'états.
@immutable
class StatechartAiPatchResult {
  /// Crée un résultat de patch IA.
  const StatechartAiPatchResult({
    required this.message,
    this.nextStateMachines,
    this.updatedBehaviors = const <String, List<ComponentBehavior>?>{},
    this.summaryBadges = const <String>[],
  });

  /// Explication en français retournée par l'assistant.
  final String message;

  /// Nouveau catalogue `stateMachines` après fusion (ou `null` si inchangé).
  final AppStateMachineCatalog? nextStateMachines;

  /// Comportements mis à jour par `componentId` (`null` = supprimer les behaviors du composant).
  final Map<String, List<ComponentBehavior>?> updatedBehaviors;

  /// Badges résumant les mutations appliquées (ex. `machine: authFlow`, `behaviors: btn_login`).
  final List<String> summaryBadges;

  /// Indique si au moins une mutation a été produite.
  bool get hasChanges =>
      nextStateMachines != null || updatedBehaviors.isNotEmpty;
}

class _AiChatMessage {
  const _AiChatMessage({
    required this.isUser,
    required this.text,
    this.badges = const <String>[],
    this.toolTraces = const <VibeToolTrace>[],
    this.isError = false,
  });

  final bool isUser;
  final String text;
  final List<String> badges;
  final List<VibeToolTrace> toolTraces;
  final bool isError;
}

/// Panneau de Chat IA dédié à gauche du Studio d'états applicatifs.
class StatechartAiChatPane extends StatefulWidget {
  /// Crée le panneau de Chat IA dédié aux machines à états et à leur câblage UI.
  const StatechartAiChatPane({
    required this.appearance,
    required this.draftStateMachines,
    required this.draftBehaviors,
    required this.selectedMachineId,
    required this.diagnostics,
    required this.onApplyPatch,
    this.aiGenerator,
    this.aiStreamGenerator,
    this.onClose,
    super.key,
  });

  /// Apparence de base (pages, composants, actions disponibles).
  final Appearance appearance;

  /// Brouillon courant des machines à états & gardes de route du Studio.
  final AppStateMachineCatalog draftStateMachines;

  /// Brouillon courant des comportements (`Appearance.behaviors` + modifications IA en attente).
  final Map<String, List<ComponentBehavior>> draftBehaviors;

  /// Identifiant de la machine actuellement sélectionnée dans le Studio.
  final String? selectedMachineId;

  /// Diagnostics d'analyse statique courants.
  final List<StateMachineDiagnostic> diagnostics;

  /// Callback appelée lorsqu'un patch IA valide est prêt à être appliqué au brouillon.
  final ValueChanged<StatechartAiPatchResult> onApplyPatch;

  /// Générateur IA injectable (prioritaire s'il est fourni).
  final StatechartAiGenerator? aiGenerator;

  /// Générateur IA streaming injectable supportant le function calling.
  final StatechartAiStreamGenerator? aiStreamGenerator;

  /// Callback optionnelle pour replier le panneau Chat IA.
  final VoidCallback? onClose;

  static const String _systemInstruction = '''
Tu es un architecte front-end expert en machines à états (XState v5 JSON / W3C SCXML), gardes de navigation et câblage UI dans SuperDesigner.
Tu réponds STRICTEMENT en JSON valide minifié (sans bloc Markdown ``` ni texte hors JSON) au format exact :
{
  "message": "explication concise en français des modifications effectuées",
  "stateMachines": {
    "machines": { "<machineId>": { ... } },
    "routeGuards": [ { ... } ]
  },
  "behaviors": {
    "<componentIdExistant>": [ { "id": "...", "event": "onTap|onBinding|...", "action": { ... } } ]
  }
}

RÈGLES STRICTES :
1. "stateMachines" est optionnel (omets-le ou mets null s'il n'y a aucune modification de machine/garde).
   - Dans "stateMachines.machines", chaque entrée ajoute/remplace la machine ; mets null pour supprimer une machine.
   - Tout état transitoire ("meta": {"kind": "transient"}) DOIT être borné (timer "after" + issues "onDone"/"onError" si "invoke").
   - Dans "stateMachines.routeGuards", utilise les routes EXACTES listées dans PAGES DE L'APPLICATION. Pour supprimer une garde existante : {"id":"<id>","delete":true}.
2. "behaviors" est optionnel (omets-le ou mets null s'il n'y a aucun branchement sur les composants).
   - Ne cible QUE des identifiants de composants RÉELLEMENT présents dans COMPOSANTS & ACTIONS DE L'APPLICATION.
   - Lorsque tu modifies "behaviors.<componentId>", réémets TOUS les comportements existants à conserver de ce composant (le tableau remplace la liste du composant).
   - Utilise :
     * {"type":"sendStateEvent","machineId":"...","eventType":"..."} sur "event":"onTap" (ou "onChanged"/"onSubmitted") pour déclencher une transition ;
     * {"type":"bindMachineState","state":"disabled|invisible|readOnly","machineId":"...","matchMode":"state|tag|transient","matchValue":"...","invert":false} sur "event":"onBinding" pour dériver l'UI de la machine ;
     * les validateurs "machineInState", "machineNotInState", "machineHasTag", "machineContextEquals" si une action dépend de l'état d'une machine ;
     * "goToPage" / "goBack" sur "event":"onTap" pour la navigation (qui passe automatiquement par les routeGuards).
3. Ne renvoie JAMAIS de clés hors "message", "stateMachines", "behaviors".
''';

  static String? _cachedGuide;

  static Future<String> _loadGuide() async {
    if (_cachedGuide != null) return _cachedGuide!;
    for (final path in const <String>[
      'STATE_MACHINE_JSON_AI_GUIDE.md',
      'packages/super_container_layout/STATE_MACHINE_JSON_AI_GUIDE.md',
    ]) {
      try {
        final content = await rootBundle.loadString(path);
        if (content.trim().isNotEmpty) {
          _cachedGuide = content;
          return content;
        }
      } catch (_) {
        // Repli sur le chemin suivant.
      }
    }
    return '';
  }

  /// Construit le contexte compact des pages, actions/composants et machines actuelles.
  static String buildApplicationContext({
    required Appearance appearance,
    required AppStateMachineCatalog draftStateMachines,
    required Map<String, List<ComponentBehavior>> draftBehaviors,
    required String? selectedMachineId,
    required List<StateMachineDiagnostic> diagnostics,
  }) {
    final buf = StringBuffer();

    // 1. Pages & routes de l'application.
    buf.writeln('PAGES DE L’APPLICATION :');
    buf.writeln('- Route racine : "/" (composant root / mainLayout)');
    for (final page in appearance.pageCatalog.pages) {
      buf.writeln(
        '- pageId="${page.id}" · nom="${page.name}" · route="${page.path}"'
        ' · type=${page.pageType.name}'
        '${page.shellId != null ? ' · shell="${page.shellId}"' : ''}',
      );
    }
    buf.writeln();

    // 2. Inventaire des composants branchables (actions, champs, indicateurs, composants avec behaviors).
    final actionEntries = <String>[];
    final fieldEntries = <String>[];
    final otherBoundEntries = <String>[];

    for (final entry in appearance.components.entries) {
      final id = entry.key;
      final comp = entry.value;
      final behaviors = draftBehaviors[id] ?? const <ComponentBehavior>[];
      final behaviorsDesc = behaviors.isEmpty
          ? ''
          : ' · behaviors=[${behaviors.map((b) => '${b.event.name}:${b.action.type}(${b.action.description})').join('; ')}]';

      if (comp is SuperActionConfig) {
        final label = comp.label.isNotEmpty
            ? comp.label
            : (comp.tooltip.isNotEmpty ? comp.tooltip : id);
        actionEntries.add('- id="$id" (SuperAction) · label="$label"$behaviorsDesc');
      } else if (comp is SuperValueConfig) {
        final label = comp.label.isNotEmpty
            ? comp.label
            : (comp.initialText.isNotEmpty ? comp.initialText : id);
        fieldEntries.add(
          '- id="$id" (SuperValue/${comp.mode.name}) · label="$label"$behaviorsDesc',
        );
      } else if (behaviors.isNotEmpty || comp.componentType == 'indicator') {
        otherBoundEntries.add(
          '- id="$id" (${comp.componentType})$behaviorsDesc',
        );
      }
    }

    buf.writeln('COMPOSANTS & ACTIONS BRANCHABLES DE L’APPLICATION :');
    if (actionEntries.isEmpty &&
        fieldEntries.isEmpty &&
        otherBoundEntries.isEmpty) {
      buf.writeln('(Aucun composant d’action ou de champ chargé dans l’apparence actuelle.)');
    } else {
      for (final line in actionEntries.take(60)) {
        buf.writeln(line);
      }
      for (final line in fieldEntries.take(60)) {
        buf.writeln(line);
      }
      for (final line in otherBoundEntries.take(30)) {
        buf.writeln(line);
      }
    }
    buf.writeln();

    // 3. Machines à états & gardes actuelles.
    buf.writeln(
      'MACHINES À ÉTATS & GARDES ACTUELLES'
      '${selectedMachineId != null ? ' (machine sélectionnée : "$selectedMachineId")' : ''} :',
    );
    buf.writeln(jsonEncode(draftStateMachines.toCompactJson()));

    // 4. Diagnostics statiques éventuels.
    if (diagnostics.isNotEmpty) {
      buf.writeln();
      buf.writeln('DIAGNOSTICS ACTUELS À CORRIGER SI DEMANDÉ :');
      for (final d in diagnostics.take(20)) {
        buf.writeln(
          '- [${d.severity.name.toUpperCase()}][${d.machineId}${d.stateId != null ? '.${d.stateId}' : ''}] '
          '${d.code} : ${d.message}',
        );
      }
    }

    return buf.toString();
  }

  /// Extrait, valide et fusionne la réponse JSON de l'IA sur les brouillons courants.
  static StatechartAiPatchResult parseAndMergeResponse({
    required String rawResponse,
    required AppStateMachineCatalog currentStateMachines,
    required Map<String, ComponentConfig> knownComponents,
  }) {
    final cleaned = _extractJsonObject(rawResponse);
    final Object? decoded;
    try {
      decoded = jsonDecode(cleaned);
    } on FormatException catch (e) {
      throw FormatException('Réponse JSON IA invalide : ${e.message}');
    }
    if (decoded is! Map) {
      throw const FormatException(
        'La réponse IA doit être un objet JSON {"message", "stateMachines", "behaviors"}.',
      );
    }

    final map = Map<String, Object?>.from(decoded);
    // Tolère aussi une enveloppe {"vibe": {"stateMachines":..., "behaviors":...}}.
    final vibePayload = map['vibe'] is Map
        ? Map<String, Object?>.from(map['vibe']! as Map)
        : map;

    final message =
        (map['message'] as String?)?.trim().isNotEmpty == true
        ? (map['message'] as String).trim()
        : 'Modifications appliquées au brouillon.';

    final badges = <String>[];

    // 1. Fusion de stateMachines.
    AppStateMachineCatalog? nextCatalog;
    final rawSm = vibePayload['stateMachines'];
    if (rawSm != null) {
      var patched = currentStateMachines.patchFromJson(rawSm);
      // Applique un auto-layout aux machines qui n'ont pas encore de positions canvas.
      final layoutedMachines = <String, StateMachineConfig>{};
      for (final entry in patched.machines.entries) {
        final machine = entry.value;
        if (machine.editorLayout.isEmpty && machine.states.isNotEmpty) {
          layoutedMachines[entry.key] = machine.copyWith(
            editorLayout: computeStatechartAutoLayout(machine),
          );
        } else {
          layoutedMachines[entry.key] = machine;
        }
      }
      patched = patched.copyWith(machines: layoutedMachines);
      if (patched != currentStateMachines) {
        nextCatalog = patched;
        if (rawSm is Map && rawSm['machines'] is Map) {
          final mKeys = (rawSm['machines'] as Map).keys
              .map((k) => k.toString())
              .toList();
          if (mKeys.isNotEmpty) {
            badges.add('Machines : ${mKeys.join(', ')}');
          }
        }
        if (rawSm is Map && rawSm['routeGuards'] is List) {
          final gCount = (rawSm['routeGuards'] as List).length;
          if (gCount > 0) {
            badges.add('$gCount garde(s) de route');
          }
        }
      }
    }

    // 2. Décodage et validation des behaviors sur les composants existants.
    final updatedBehaviors = <String, List<ComponentBehavior>?>{};
    final rawBehaviors = vibePayload['behaviors'];
    if (rawBehaviors != null) {
      if (rawBehaviors is! Map) {
        throw const FormatException(
          'La section "behaviors" doit être un objet JSON indexé par componentId.',
        );
      }
      for (final entry in rawBehaviors.entries) {
        final componentId = entry.key.toString().trim();
        if (componentId.isEmpty) continue;
        if (knownComponents.isNotEmpty &&
            !knownComponents.containsKey(componentId)) {
          throw FormatException(
            'Le composant "$componentId" référencé dans "behaviors" n’existe pas dans l’application.',
          );
        }
        if (entry.value == null) {
          updatedBehaviors[componentId] = null;
        } else if (entry.value is List) {
          final list = <ComponentBehavior>[];
          for (final item in entry.value as List) {
            if (item is! Map) {
              throw FormatException(
                'Comportement invalide pour "$componentId" : objet JSON attendu.',
              );
            }
            list.add(
              ComponentBehavior.fromJson(Map<String, dynamic>.from(item)),
            );
          }
          updatedBehaviors[componentId] = list;
        } else {
          throw FormatException(
            'La liste de comportements pour "$componentId" doit être un tableau JSON.',
          );
        }
      }
      if (updatedBehaviors.isNotEmpty) {
        badges.add(
          'Branché sur ${updatedBehaviors.length} composant(s) : '
          '${updatedBehaviors.keys.take(4).join(', ')}'
          '${updatedBehaviors.length > 4 ? '…' : ''}',
        );
      }
    }

    return StatechartAiPatchResult(
      message: message,
      nextStateMachines: nextCatalog,
      updatedBehaviors: updatedBehaviors,
      summaryBadges: badges,
    );
  }

  static String _extractJsonObject(String raw) {
    var text = raw.trim();
    final fenced = RegExp(
      r'```(?:json)?\s*([\s\S]*?)```',
      caseSensitive: false,
    ).firstMatch(text);
    if (fenced != null) {
      text = fenced.group(1)!.trim();
    }
    final firstBrace = text.indexOf('{');
    final lastBrace = text.lastIndexOf('}');
    if (firstBrace >= 0 && lastBrace > firstBrace) {
      return text.substring(firstBrace, lastBrace + 1);
    }
    return text;
  }

  @override
  State<StatechartAiChatPane> createState() => _StatechartAiChatPaneState();
}

class _StatechartAiChatPaneState extends State<StatechartAiChatPane> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<_AiChatMessage> _messages = <_AiChatMessage>[
    const _AiChatMessage(
      isUser: false,
      text:
          'Décrivez un flux applicatif, une garde de navigation ou demandez-moi '
          'de brancher vos pages et boutons existants sur vos machines à états.',
    ),
  ];
  static const int _maxToolRounds = 5;

  bool _busy = false;
  String? _activeToolStatus;
  List<VibeToolTrace> _streamingToolTraces = const <VibeToolTrace>[];

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<({String rawResponse, List<VibeToolTrace> toolTraces})>
  _runWithTools({
    required String prompt,
    required String staticGuide,
  }) async {
    final registry = StatechartAiToolRegistry.build(
      readAppearance: () => widget.appearance,
      readStateMachines: () => widget.draftStateMachines,
      readBehaviors: () => widget.draftBehaviors,
      readDiagnostics: () => widget.diagnostics,
    );
    final conversationContents = <Map<String, Object?>>[
      <String, Object?>{
        'role': 'user',
        'parts': <Map<String, Object?>>[
          <String, Object?>{'text': prompt},
        ],
      },
    ];
    final traces = <VibeToolTrace>[];
    var roundPrompt = prompt;

    for (var round = 0; round <= _maxToolRounds; round++) {
      final allowTools = round < _maxToolRounds;
      final activeTools = allowTools
          ? registry.declarations
          : const <VibeToolDeclaration>[];
      final stream = widget.aiStreamGenerator != null
          ? widget.aiStreamGenerator!(
              roundPrompt,
              systemInstruction: StatechartAiChatPane._systemInstruction,
              staticGuide: staticGuide,
              tools: activeTools,
              conversationContents: conversationContents,
              enforceJsonResponse: !allowTools,
            )
          : streamGemini(
              roundPrompt,
              systemInstruction: StatechartAiChatPane._systemInstruction,
              staticGuide: staticGuide.isEmpty ? null : staticGuide,
              speedMode: VibeAiSpeedMode.fast,
              tools: activeTools,
              conversationContents: conversationContents,
              enforceJsonResponse: !allowTools,
            );

      var accumulated = '';
      var nativeCalls = const <VibeToolCall>[];
      var rawModelParts = const <Map<String, Object?>>[];
      await for (final event in stream) {
        if (event.accumulatedText.isNotEmpty) {
          accumulated = event.accumulatedText;
        } else if (event.deltaText.isNotEmpty) {
          accumulated += event.deltaText;
        }
        if (event.functionCalls.isNotEmpty) {
          nativeCalls = event.functionCalls;
        }
        if (event.rawModelParts.isNotEmpty) {
          rawModelParts = event.rawModelParts;
        }
      }

      if (allowTools && nativeCalls.isNotEmpty) {
        conversationContents.add(<String, Object?>{
          'role': 'model',
          'parts': rawModelParts.isNotEmpty
              ? rawModelParts
              : <Map<String, Object?>>[
                  if (accumulated.trim().isNotEmpty)
                    <String, Object?>{'text': accumulated.trim()},
                  for (final c in nativeCalls)
                    <String, Object?>{'functionCall': c.toGeminiFunctionCall()},
                ],
        });
        final responseParts = <Map<String, Object?>>[];
        for (final call in nativeCalls) {
          if (mounted) {
            setState(() => _activeToolStatus = 'Outil ${call.name}…');
          }
          final res = await registry.execute(call);
          traces.add(
            VibeToolTrace(
              name: call.name,
              summary: StatechartAiToolRegistry.summarizeResult(call, res),
              isError: res.isError,
            ),
          );
          if (mounted) {
            setState(() {
              _streamingToolTraces = List<VibeToolTrace>.unmodifiable(traces);
            });
          }
          responseParts.add(<String, Object?>{
            'functionResponse': <String, Object?>{
              'name': res.name,
              'response': res.toGeminiFunctionResponsePayload(),
            },
          });
        }
        conversationContents.add(<String, Object?>{
          'role': 'user',
          'parts': responseParts,
        });
        if (mounted) {
          setState(() => _activeToolStatus = null);
        }
        roundPrompt = '';
        continue;
      }

      return (
        rawResponse: accumulated,
        toolTraces: List<VibeToolTrace>.unmodifiable(traces),
      );
    }

    throw StateError('Nombre maximal de tours d’outils atteint.');
  }

  Future<void> _sendPrompt(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _busy) return;
    _inputCtrl.clear();
    setState(() {
      _messages.add(_AiChatMessage(isUser: true, text: text));
      _busy = true;
      _activeToolStatus = null;
      _streamingToolTraces = const <VibeToolTrace>[];
    });
    _scrollToBottom();

    try {
      final baseGuide = await StatechartAiChatPane._loadGuide();
      final fullGuide = baseGuide.isEmpty
          ? StatechartAiToolRegistry.toolsGuide()
          : '$baseGuide\n\n---\n\n${StatechartAiToolRegistry.toolsGuide()}';
      final contextBlock = StatechartAiChatPane.buildApplicationContext(
        appearance: widget.appearance,
        draftStateMachines: widget.draftStateMachines,
        draftBehaviors: widget.draftBehaviors,
        selectedMachineId: widget.selectedMachineId,
        diagnostics: widget.diagnostics,
      );

      final historyLines = _messages
          .skip(1)
          .take(_messages.length > 8 ? 8 : _messages.length - 1)
          .map((m) => '${m.isUser ? 'Utilisateur' : 'Assistant'}: ${m.text}')
          .join('\n');

      final prompt =
          '$contextBlock\n\n'
          'HISTORIQUE RÉCENT :\n$historyLines\n\n'
          'DEMANDE UTILISATEUR :\n$text';

      final generator = widget.aiGenerator;
      final String rawResponse;
      List<VibeToolTrace> toolTraces = const <VibeToolTrace>[];
      if (generator != null) {
        rawResponse = await generator(
          prompt,
          systemInstruction: StatechartAiChatPane._systemInstruction,
          staticGuide: baseGuide,
        );
      } else {
        final turn = await _runWithTools(
          prompt: prompt,
          staticGuide: fullGuide,
        );
        rawResponse = turn.rawResponse;
        toolTraces = turn.toolTraces;
      }

      if (!mounted) return;
      final result = StatechartAiChatPane.parseAndMergeResponse(
        rawResponse: rawResponse,
        currentStateMachines: widget.draftStateMachines,
        knownComponents: widget.appearance.components,
      );

      if (result.hasChanges) {
        widget.onApplyPatch(result);
      }

      setState(() {
        _messages.add(
          _AiChatMessage(
            isUser: false,
            text: result.message,
            badges: result.summaryBadges,
            toolTraces: toolTraces,
          ),
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          _AiChatMessage(
            isUser: false,
            text: 'Erreur IA : $error',
            isError: true,
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activeToolStatus = null;
          _streamingToolTraces = const <VibeToolTrace>[];
        });
        _scrollToBottom();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasDiagnostics = widget.diagnostics.isNotEmpty;
    final hasMachine = widget.draftStateMachines.machines.isNotEmpty;

    return Container(
      key: const ValueKey('statechart-ai-chat-pane'),
      color: scheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // En-tête du chat IA dédié.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 17,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Assistant IA · États & Câblage',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Effacer la conversation',
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _messages.removeRange(1, _messages.length);
                        }),
                ),
                if (widget.onClose != null)
                  IconButton(
                    tooltip: 'Replier le chat IA',
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: widget.onClose,
                  ),
              ],
            ),
          ),

          // Résumé discret du contexte connecté (pages + actions).
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            color: scheme.primaryContainer.withValues(alpha: 0.28),
            child: Text(
              'Connecté à ${widget.appearance.pageCatalog.pages.length + 1} page(s) · '
              '${widget.appearance.components.values.whereType<SuperActionConfig>().length} action(s) · '
              '${widget.draftStateMachines.machines.length} machine(s)',
              style: TextStyle(
                fontSize: 10.5,
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

          // Fil de discussion.
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.all(10),
              itemCount: _messages.length + (_busy ? 1 : 0),
              itemBuilder: (context, index) {
                if (_busy && index == _messages.length) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_streamingToolTraces.isNotEmpty) ...[
                          VibeToolTracesSection(traces: _streamingToolTraces),
                          const SizedBox(height: 6),
                        ],
                        Row(
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _activeToolStatus ??
                                    'Génération des états et branchements…',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }

                final msg = _messages[index];
                final bg = msg.isError
                    ? scheme.errorContainer
                    : msg.isUser
                    ? scheme.primaryContainer
                    : scheme.surface;
                final fg = msg.isError
                    ? scheme.onErrorContainer
                    : msg.isUser
                    ? scheme.onPrimaryContainer
                    : scheme.onSurface;

                return Align(
                  alignment: msg.isUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    constraints: const BoxConstraints(maxWidth: 288),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(10),
                      border: msg.isUser
                          ? null
                          : Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText(
                          msg.text,
                          style: TextStyle(fontSize: 12, color: fg),
                        ),
                        if (msg.badges.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              for (final badge in msg.badges)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    badge,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.green.shade800,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (!msg.isUser && msg.toolTraces.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          VibeToolTracesSection(traces: msg.toolTraces),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Raccourcis de prompts rapides.
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                if (hasMachine)
                  ActionChip(
                    key: const ValueKey('statechart-ai-quick-wire'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.cable_outlined, size: 13),
                    label: const Text(
                      'Brancher aux actions',
                      style: TextStyle(fontSize: 10.5),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _sendPrompt(
                            'Analyse les pages et les boutons/champs existants et branche-les sur la machine active '
                            'avec sendStateEvent et bindMachineState (verrouillage pendant les états transitoires).',
                          ),
                  ),
                if (hasMachine)
                  ActionChip(
                    key: const ValueKey('statechart-ai-quick-guards'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.shield_outlined, size: 13),
                    label: const Text(
                      'Gardes de routes',
                      style: TextStyle(fontSize: 10.5),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _sendPrompt(
                            'Ajoute ou aligne les routeGuards (canActivate / canDeactivate) '
                            'sur les routes exactes du catalogue de pages.',
                          ),
                  ),
                if (hasDiagnostics)
                  ActionChip(
                    key: const ValueKey('statechart-ai-quick-fix'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.build_outlined, size: 13),
                    label: const Text(
                      'Corriger diagnostics',
                      style: TextStyle(fontSize: 10.5),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _sendPrompt(
                            'Corrige tous les diagnostics d’architecture détectés '
                            '(états transitoires non bornés, cibles ou gardes invalides).',
                          ),
                  ),
                if (!hasMachine)
                  ActionChip(
                    key: const ValueKey('statechart-ai-quick-auth'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.login_outlined, size: 13),
                    label: const Text(
                      'Flux connexion',
                      style: TextStyle(fontSize: 10.5),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _sendPrompt(
                            'Crée une machine de connexion bloquante multi-étapes adaptée aux pages '
                            'et branche les boutons/champs correspondants.',
                          ),
                  ),
              ],
            ),
          ),

          // Champ de saisie + bouton Envoyer.
          Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('statechart-ai-input'),
                    controller: _inputCtrl,
                    enabled: !_busy,
                    minLines: 1,
                    maxLines: 3,
                    style: const TextStyle(fontSize: 12),
                    decoration: const InputDecoration(
                      hintText:
                          'Ex: ajoute un timeout 8s et branche le bouton Valider…',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: _sendPrompt,
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  key: const ValueKey('statechart-ai-send'),
                  tooltip: 'Envoyer à l’IA',
                  visualDensity: VisualDensity.compact,
                  onPressed: _busy ? null : () => _sendPrompt(_inputCtrl.text),
                  icon: const Icon(Icons.send_rounded, size: 17),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
