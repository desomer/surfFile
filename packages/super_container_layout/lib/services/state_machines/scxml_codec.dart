/// Codec bidirectionnel conforme au standard **W3C SCXML** (State Chart XML)
/// ([ScxmlCodec]) convertissant entre [StateMachineConfig] (XState v5 JSON) et
/// XML SCXML (`<scxml>`, `<datamodel>`, `<state>`, `<parallel>`, `<final>`,
/// `<transition>`, `<onentry>`, `<onexit>`, `<invoke>`, `<send>`, `<assign>`).
library;

import 'dart:convert';

import 'package:xml/xml.dart';

import '../../models/state_machines/state_machine_models.dart';

/// Codec standard W3C SCXML ↔ [StateMachineConfig].
abstract final class ScxmlCodec {
  /// Namespace XML W3C SCXML 1.0 officiel.
  static const String scxmlNamespace = 'http://www.w3.org/2005/07/scxml';

  /// Namespace d'extension non intrusif préservant les métadonnées SuperDesigner
  /// (`kind`, `tags`, `routePath`, coordonnées canvas) lors d'un aller-retour SCXML.
  static const String superDesignerNamespace =
      'https://superdesigner.dev/ns/scxml/1.0';

  /// Sérialise [machine] en document XML W3C SCXML indenté.
  static String encode(StateMachineConfig machine) {
    machine.validate();
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8"');

    final rootAttrs = <String, String>{
      'xmlns': scxmlNamespace,
      'xmlns:sd': superDesignerNamespace,
      'version': '1.0',
      'datamodel': 'ecmascript',
      'name': machine.id,
      if (machine.type != StateNodeType.parallel && machine.initial != null)
        'initial': machine.initial!,
      if (machine.name != machine.id) 'sd:title': machine.name,
      if (machine.description.isNotEmpty) 'sd:description': machine.description,
    };

    builder.element(
      'scxml',
      attributes: rootAttrs,
      nest: () {
        if (machine.context.isNotEmpty) {
          builder.element(
            'datamodel',
            nest: () {
              for (final entry in machine.context.entries) {
                builder.element(
                  'data',
                  attributes: <String, String>{
                    'id': entry.key,
                    'expr': jsonEncode(entry.value),
                  },
                );
              }
            },
          );
        }

        if (machine.guards.isNotEmpty || machine.actors.isNotEmpty) {
          builder.element(
            'sd:definitions',
            nest: () {
              for (final guard in machine.guards.values) {
                builder.element(
                  'sd:guard',
                  attributes: <String, String>{
                    'id': guard.id,
                    'kind': guard.kind.jsonName,
                    if (guard.name != guard.id) 'name': guard.name,
                    if (guard.expression.isNotEmpty)
                      'expression': guard.expression,
                    if (guard.repositoryId.isNotEmpty)
                      'repositoryId': guard.repositoryId,
                    if (guard.repositoryPath.isNotEmpty)
                      'repositoryPath': guard.repositoryPath,
                    if (guard.componentId.isNotEmpty)
                      'componentId': guard.componentId,
                    if (guard.description.isNotEmpty)
                      'description': guard.description,
                  },
                );
              }
              for (final actor in machine.actors.values) {
                builder.element(
                  'sd:actor',
                  attributes: <String, String>{
                    'id': actor.id,
                    'kind': actor.kind.jsonName,
                    if (actor.name != actor.id) 'name': actor.name,
                    if (actor.delayMs != 1200) 'delayMs': '${actor.delayMs}',
                    if (actor.datasourceId.isNotEmpty)
                      'datasourceId': actor.datasourceId,
                    if (actor.providerId.isNotEmpty)
                      'providerId': actor.providerId,
                    if (actor.operation.isNotEmpty)
                      'operation': actor.operation,
                    if (actor.jsCode.isNotEmpty) 'jsCode': actor.jsCode,
                    if (actor.mockShouldFail) 'mockShouldFail': 'true',
                    if (actor.mockErrorMessage.isNotEmpty)
                      'mockErrorMessage': actor.mockErrorMessage,
                    if (actor.mockOutput.isNotEmpty)
                      'mockOutput': jsonEncode(actor.mockOutput),
                    if (actor.description.isNotEmpty)
                      'description': actor.description,
                  },
                );
              }
            },
          );
        }

        if (machine.type == StateNodeType.parallel) {
          builder.element(
            'parallel',
            attributes: <String, String>{'id': '${machine.id}_parallel'},
            nest: () {
              for (final entry in machine.states.entries) {
                _writeStateNode(
                  builder,
                  stateId: entry.key,
                  node: entry.value,
                  position: machine.editorLayout[entry.key],
                );
              }
            },
          );
        } else {
          for (final entry in machine.states.entries) {
            _writeStateNode(
              builder,
              stateId: entry.key,
              node: entry.value,
              position: machine.editorLayout[entry.key],
            );
          }
        }
      },
    );

    return builder.buildDocument().toXmlString(pretty: true, indent: '  ');
  }

  static void _writeStateNode(
    XmlBuilder builder, {
    required String stateId,
    required StateNodeConfig node,
    StateNodePosition? position,
  }) {
    final tag = switch (node.type) {
      StateNodeType.finalNode => 'final',
      StateNodeType.parallel => 'parallel',
      StateNodeType.atomic || StateNodeType.compound => 'state',
    };

    final attrs = <String, String>{
      'id': stateId,
      if (node.type == StateNodeType.compound && node.initial != null)
        'initial': node.initial!,
      if (node.kind != StateSemanticKind.stable) 'sd:kind': node.kind.jsonName,
      if (node.tags.isNotEmpty) 'sd:tags': node.tags.join(','),
      if (node.routePath != null) 'sd:routePath': node.routePath!,
      if (node.blockingMessage != null)
        'sd:blockingMessage': node.blockingMessage!,
      if (node.cancellable) 'sd:cancellable': 'true',
      if (node.description.isNotEmpty) 'sd:description': node.description,
      if (position != null) 'sd:x': position.x.toStringAsFixed(1),
      if (position != null) 'sd:y': position.y.toStringAsFixed(1),
    };

    builder.element(
      tag,
      attributes: attrs,
      nest: () {
        // onentry : actions d'entrée + planification des délais SCXML (`after`).
        if (node.entry.isNotEmpty || node.after.isNotEmpty) {
          builder.element(
            'onentry',
            nest: () {
              for (final action in node.entry) {
                _writeAction(builder, action);
              }
              for (final delayMs in node.after.keys) {
                builder.element(
                  'send',
                  attributes: <String, String>{
                    'id': '_after_${stateId}_$delayMs',
                    'event': 'after.$delayMs.$stateId',
                    'delay': '${delayMs}ms',
                  },
                );
              }
            },
          );
        }

        // onexit : annulation des timers SCXML + actions de sortie.
        if (node.exit.isNotEmpty || node.after.isNotEmpty) {
          builder.element(
            'onexit',
            nest: () {
              for (final delayMs in node.after.keys) {
                builder.element(
                  'cancel',
                  attributes: <String, String>{
                    'sendid': '_after_${stateId}_$delayMs',
                  },
                );
              }
              for (final action in node.exit) {
                _writeAction(builder, action);
              }
            },
          );
        }

        // Transitions `always` (eventless en SCXML).
        for (final t in node.always) {
          _writeTransition(builder, t);
        }

        // Transitions `after` (événements différés).
        for (final entry in node.after.entries) {
          for (final t in entry.value) {
            _writeTransition(
              builder,
              t,
              event: 'after.${entry.key}.$stateId',
              afterDelayMs: entry.key,
            );
          }
        }

        // Transitions `on`.
        for (final entry in node.on.entries) {
          for (final t in entry.value) {
            _writeTransition(builder, t, event: entry.key);
          }
        }

        // Invocations asynchrones (`invoke` + transitions `done.invoke.<id>` / `error.execution.<id>`).
        for (final inv in node.invoke) {
          builder.element(
            'invoke',
            attributes: <String, String>{
              'id': inv.id,
              'type': 'scxml',
              'src': inv.src,
              if (inv.input.isNotEmpty) 'sd:input': jsonEncode(inv.input),
            },
          );
          for (final t in inv.onDone) {
            _writeTransition(
              builder,
              t,
              event: 'done.invoke.${inv.id}',
            );
          }
          for (final t in inv.onError) {
            _writeTransition(
              builder,
              t,
              event: 'error.execution.${inv.id}',
            );
          }
        }

        // États imbriqués.
        for (final child in node.states.entries) {
          _writeStateNode(
            builder,
            stateId: child.key,
            node: child.value,
          );
        }
      },
    );
  }

  static void _writeTransition(
    XmlBuilder builder,
    StateTransitionConfig transition, {
    String? event,
    int? afterDelayMs,
  }) {
    final attrs = <String, String>{
      if (event != null && event.isNotEmpty) 'event': event,
      if (transition.guard != null) 'cond': transition.guard!,
      if (transition.target != null) 'target': transition.target!,
      if (transition.reenter) 'type': 'external',
      if (afterDelayMs != null) 'sd:afterMs': '$afterDelayMs',
      if (transition.description.isNotEmpty)
        'sd:description': transition.description,
    };
    builder.element(
      'transition',
      attributes: attrs,
      nest: () {
        for (final action in transition.actions) {
          _writeAction(builder, action);
        }
      },
    );
  }

  static void _writeAction(XmlBuilder builder, StateActionConfig action) {
    switch (action.type) {
      case StateActionKind.assign:
        final values = action.params['values'];
        if (values is Map && values.isNotEmpty) {
          for (final entry in values.entries) {
            builder.element(
              'assign',
              attributes: <String, String>{
                'location': entry.key.toString(),
                'expr': jsonEncode(entry.value),
              },
            );
          }
          return;
        }
      case StateActionKind.sendTo:
        builder.element(
          'send',
          attributes: <String, String>{
            'target': action.params['machineId']?.toString() ?? '',
            'event': action.params['event']?.toString() ?? '',
          },
        );
        return;
      case StateActionKind.emitEvent:
        builder.element(
          'raise',
          attributes: <String, String>{
            'event': action.params['eventName']?.toString() ?? '',
          },
        );
        return;
      default:
        break;
    }
    builder.element(
      'sd:action',
      attributes: <String, String>{
        'type': action.type.jsonName,
        if (action.params.isNotEmpty) 'params': jsonEncode(action.params),
        if (action.description.isNotEmpty) 'description': action.description,
      },
    );
  }

  /// Parse un document XML W3C SCXML et retourne une [StateMachineConfig].
  static StateMachineConfig decode(String xmlText, {String? fallbackId}) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xmlText);
    } on XmlException catch (error) {
      throw FormatException('Document SCXML invalide : ${error.message}');
    }

    final root = document.rootElement;
    if (root.localName != 'scxml') {
      throw FormatException(
        'Élément racine <scxml> attendu, trouvé <${root.localName}>.',
      );
    }

    final id = _attr(root, 'name') ??
        _attr(root, 'id') ??
        fallbackId?.trim() ??
        'scxmlMachine';
    final title = _attr(root, 'title', prefix: 'sd');
    final description = _attr(root, 'description', prefix: 'sd') ?? '';
    final initial = _attr(root, 'initial');

    final context = <String, Object?>{};
    for (final dm in _childrenByLocalName(root, 'datamodel')) {
      for (final data in _childrenByLocalName(dm, 'data')) {
        final key = _attr(data, 'id');
        if (key == null || key.isEmpty) continue;
        final expr = _attr(data, 'expr') ?? data.innerText.trim();
        context[key] = _parseExprLiteral(expr);
      }
    }

    final guards = <String, StateGuardDefinition>{};
    final actors = <String, StateActorDefinition>{};
    for (final defs in _childrenByLocalName(root, 'definitions')) {
      for (final g in _childrenByLocalName(defs, 'guard')) {
        final gid = _attr(g, 'id');
        if (gid == null || gid.isEmpty) continue;
        guards[gid] = StateGuardDefinition(
          id: gid,
          name: _attr(g, 'name'),
          description: _attr(g, 'description') ?? '',
          kind: StateGuardKind.fromJson(_attr(g, 'kind')),
          expression: _attr(g, 'expression') ?? '',
          repositoryId: _attr(g, 'repositoryId') ?? '',
          repositoryPath: _attr(g, 'repositoryPath') ?? '',
          componentId: _attr(g, 'componentId') ?? '',
        );
      }
      for (final a in _childrenByLocalName(defs, 'actor')) {
        final aid = _attr(a, 'id');
        if (aid == null || aid.isEmpty) continue;
        final rawOutput = _attr(a, 'mockOutput');
        Map<String, Object?> output = const <String, Object?>{};
        if (rawOutput != null && rawOutput.isNotEmpty) {
          final parsed = _parseExprLiteral(rawOutput);
          if (parsed is Map) output = Map<String, Object?>.from(parsed);
        }
        actors[aid] = StateActorDefinition(
          id: aid,
          name: _attr(a, 'name'),
          description: _attr(a, 'description') ?? '',
          kind: StateActorKind.fromJson(_attr(a, 'kind')),
          delayMs: int.tryParse(_attr(a, 'delayMs') ?? '') ?? 1200,
          datasourceId: _attr(a, 'datasourceId') ?? '',
          providerId: _attr(a, 'providerId') ?? '',
          operation: _attr(a, 'operation') ?? '',
          jsCode: _attr(a, 'jsCode') ?? '',
          mockShouldFail: _attr(a, 'mockShouldFail') == 'true',
          mockErrorMessage: _attr(a, 'mockErrorMessage') ?? '',
          mockOutput: output,
        );
      }
    }

    final editorLayout = <String, StateNodePosition>{};
    final states = <String, StateNodeConfig>{};
    var rootType = StateNodeType.compound;

    final stateElements = root.childElements
        .where(
          (el) =>
              el.localName == 'state' ||
              el.localName == 'parallel' ||
              el.localName == 'final',
        )
        .toList(growable: false);

    // Cas racine parallèle unique encapsulant les régions.
    if (stateElements.length == 1 &&
        stateElements.first.localName == 'parallel' &&
        initial == null &&
        _attr(stateElements.first, 'id') == '${id}_parallel') {
      rootType = StateNodeType.parallel;
      for (final child in stateElements.first.childElements) {
        if (child.localName == 'state' ||
            child.localName == 'parallel' ||
            child.localName == 'final') {
          final (childId, node) = _parseStateElement(
            child,
            editorLayout: editorLayout,
            collectRootPositions: true,
          );
          states[childId] = node;
        }
      }
    } else {
      for (final el in stateElements) {
        final (stateId, node) = _parseStateElement(
          el,
          editorLayout: editorLayout,
          collectRootPositions: true,
        );
        states[stateId] = node;
      }
    }

    final resolvedInitial = rootType == StateNodeType.parallel
        ? null
        : (initial != null && states.containsKey(initial)
              ? initial
              : states.keys.firstOrNull);

    final machine = StateMachineConfig(
      id: id,
      name: title,
      description: description,
      type: rootType,
      initial: resolvedInitial,
      context: context,
      states: states,
      guards: guards,
      actors: actors,
      editorLayout: editorLayout,
    );
    machine.validate();
    return machine;
  }

  static (String, StateNodeConfig) _parseStateElement(
    XmlElement element, {
    required Map<String, StateNodePosition> editorLayout,
    required bool collectRootPositions,
  }) {
    final stateId = _attr(element, 'id') ?? 'state_${element.hashCode}';
    if (collectRootPositions) {
      final sx = double.tryParse(_attr(element, 'x', prefix: 'sd') ?? '');
      final sy = double.tryParse(_attr(element, 'y', prefix: 'sd') ?? '');
      if (sx != null && sy != null) {
        editorLayout[stateId] = StateNodePosition(sx, sy);
      }
    }

    final childStates = <String, StateNodeConfig>{};
    for (final child in element.childElements) {
      if (child.localName == 'state' ||
          child.localName == 'parallel' ||
          child.localName == 'final') {
        final (childId, childNode) = _parseStateElement(
          child,
          editorLayout: editorLayout,
          collectRootPositions: false,
        );
        childStates[childId] = childNode;
      }
    }

    final nodeType = switch (element.localName) {
      'final' => StateNodeType.finalNode,
      'parallel' => StateNodeType.parallel,
      _ => childStates.isNotEmpty
          ? StateNodeType.compound
          : StateNodeType.atomic,
    };

    // Parsing des invocations.
    final invokeById = <String, _MutableInvoke>{};
    for (final invEl in _childrenByLocalName(element, 'invoke')) {
      final src = _attr(invEl, 'src') ?? _attr(invEl, 'id') ?? 'actor';
      final invId = _attr(invEl, 'id') ?? src;
      final rawInput = _attr(invEl, 'input', prefix: 'sd');
      Map<String, Object?> input = const <String, Object?>{};
      if (rawInput != null && rawInput.isNotEmpty) {
        final parsed = _parseExprLiteral(rawInput);
        if (parsed is Map) input = Map<String, Object?>.from(parsed);
      }
      invokeById[invId] = _MutableInvoke(id: invId, src: src, input: input);
    }

    // Parsing onentry / onexit (en filtrant les <send>/<cancel> techniques de `after`).
    final scheduledAfterDelays = <String, int>{};
    final entryActions = <StateActionConfig>[];
    for (final onEntry in _childrenByLocalName(element, 'onentry')) {
      for (final child in onEntry.childElements) {
        if (child.localName == 'send') {
          final eventName = _attr(child, 'event') ?? '';
          final delayMs = _parseDelayMs(_attr(child, 'delay'));
          if (delayMs != null && eventName.isNotEmpty) {
            scheduledAfterDelays[eventName] = delayMs;
            continue;
          }
        }
        final action = _parseActionElement(child);
        if (action != null) entryActions.add(action);
      }
    }

    final exitActions = <StateActionConfig>[];
    for (final onExit in _childrenByLocalName(element, 'onexit')) {
      for (final child in onExit.childElements) {
        if (child.localName == 'cancel') continue;
        final action = _parseActionElement(child);
        if (action != null) exitActions.add(action);
      }
    }

    // Parsing des transitions.
    final on = <String, List<StateTransitionConfig>>{};
    final always = <StateTransitionConfig>[];
    final after = <int, List<StateTransitionConfig>>{};

    for (final trEl in _childrenByLocalName(element, 'transition')) {
      final event = _attr(trEl, 'event');
      final guard = _attr(trEl, 'cond');
      final target = _attr(trEl, 'target');
      final reenter = _attr(trEl, 'type') == 'external';
      final desc = _attr(trEl, 'description', prefix: 'sd') ?? '';
      final actions = <StateActionConfig>[
        for (final child in trEl.childElements) ?_parseActionElement(child),
      ];
      final transition = StateTransitionConfig(
        target: target,
        guard: guard,
        actions: actions,
        reenter: reenter,
        description: desc,
      );

      final sdAfterMs = int.tryParse(_attr(trEl, 'afterMs', prefix: 'sd') ?? '');
      if (sdAfterMs != null) {
        after.putIfAbsent(sdAfterMs, () => <StateTransitionConfig>[]).add(
          transition,
        );
        continue;
      }

      if (event == null || event.isEmpty) {
        always.add(transition);
        continue;
      }

      if (scheduledAfterDelays.containsKey(event)) {
        final delay = scheduledAfterDelays[event]!;
        after.putIfAbsent(delay, () => <StateTransitionConfig>[]).add(
          transition,
        );
        continue;
      }

      if (event.startsWith('done.invoke.')) {
        final invId = event.substring('done.invoke.'.length);
        final inv = invokeById[invId];
        if (inv != null) {
          inv.onDone.add(transition);
          continue;
        }
      }

      if (event.startsWith('error.execution.')) {
        final invId = event.substring('error.execution.'.length);
        final inv = invokeById[invId];
        if (inv != null) {
          inv.onError.add(transition);
          continue;
        }
      }

      on.putIfAbsent(event, () => <StateTransitionConfig>[]).add(transition);
    }

    final rawTags = _attr(element, 'tags', prefix: 'sd') ?? '';
    final tags = <String>[
      for (final t in rawTags.split(','))
        if (t.trim().isNotEmpty) t.trim(),
    ];

    final initialChild = _attr(element, 'initial') ??
        (nodeType == StateNodeType.compound && childStates.isNotEmpty
            ? childStates.keys.first
            : null);

    return (
      stateId,
      StateNodeConfig(
        type: nodeType,
        kind: StateSemanticKind.fromJson(_attr(element, 'kind', prefix: 'sd')),
        description: _attr(element, 'description', prefix: 'sd') ?? '',
        tags: tags,
        initial: initialChild,
        states: childStates,
        on: on,
        always: always,
        after: after,
        invoke: <StateInvokeConfig>[
          for (final inv in invokeById.values)
            StateInvokeConfig(
              id: inv.id,
              src: inv.src,
              input: inv.input,
              onDone: inv.onDone,
              onError: inv.onError,
            ),
        ],
        entry: entryActions,
        exit: exitActions,
        routePath: _attr(element, 'routePath', prefix: 'sd'),
        blockingMessage: _attr(element, 'blockingMessage', prefix: 'sd'),
        cancellable: _attr(element, 'cancellable', prefix: 'sd') == 'true',
      ),
    );
  }

  static StateActionConfig? _parseActionElement(XmlElement element) {
    switch (element.localName) {
      case 'assign':
        final loc = _attr(element, 'location');
        if (loc == null || loc.isEmpty) return null;
        final expr = _attr(element, 'expr') ?? element.innerText.trim();
        return StateActionConfig.assign(<String, Object?>{
          loc: _parseExprLiteral(expr),
        });
      case 'raise':
        final event = _attr(element, 'event') ?? '';
        if (event.isEmpty) return null;
        return StateActionConfig(
          type: StateActionKind.emitEvent,
          params: <String, Object?>{'eventName': event},
        );
      case 'send':
        final target = _attr(element, 'target') ?? '';
        final event = _attr(element, 'event') ?? '';
        if (event.isEmpty) return null;
        return StateActionConfig(
          type: StateActionKind.sendTo,
          params: <String, Object?>{'machineId': target, 'event': event},
        );
      case 'action':
        final rawType = _attr(element, 'type');
        if (rawType == null || rawType.isEmpty) return null;
        final rawParams = _attr(element, 'params');
        Map<String, Object?> params = const <String, Object?>{};
        if (rawParams != null && rawParams.isNotEmpty) {
          final parsed = _parseExprLiteral(rawParams);
          if (parsed is Map) params = Map<String, Object?>.from(parsed);
        }
        return StateActionConfig(
          type: StateActionKind.fromJson(rawType),
          params: params,
          description: _attr(element, 'description') ?? '',
        );
      default:
        return null;
    }
  }

  static Iterable<XmlElement> _childrenByLocalName(
    XmlElement parent,
    String localName,
  ) => parent.childElements.where((el) => el.localName == localName);

  static String? _attr(XmlElement el, String name, {String? prefix}) {
    for (final attr in el.attributes) {
      if (prefix != null) {
        if (attr.name.local == name &&
            (attr.name.prefix == prefix ||
                attr.name.namespaceUri == superDesignerNamespace)) {
          return attr.value;
        }
      } else if (attr.name.local == name && attr.name.prefix == null) {
        return attr.value;
      }
    }
    return null;
  }

  static int? _parseDelayMs(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.endsWith('ms')) {
      return int.tryParse(trimmed.substring(0, trimmed.length - 2).trim());
    }
    if (trimmed.endsWith('s')) {
      final sec = double.tryParse(
        trimmed.substring(0, trimmed.length - 1).trim(),
      );
      return sec == null ? null : (sec * 1000).round();
    }
    return int.tryParse(trimmed);
  }

  static Object? _parseExprLiteral(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    try {
      return jsonDecode(trimmed);
    } on FormatException {
      if (trimmed.startsWith("'") &&
          trimmed.endsWith("'") &&
          trimmed.length >= 2) {
        return trimmed.substring(1, trimmed.length - 1);
      }
      return trimmed;
    }
  }
}

class _MutableInvoke {
  _MutableInvoke({
    required this.id,
    required this.src,
    required this.input,
  });

  final String id;
  final String src;
  final Map<String, Object?> input;
  final List<StateTransitionConfig> onDone = <StateTransitionConfig>[];
  final List<StateTransitionConfig> onError = <StateTransitionConfig>[];
}
