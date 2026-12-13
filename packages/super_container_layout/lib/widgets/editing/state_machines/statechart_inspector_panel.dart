/// Panneau inspecteur contextuel à droite ([StatechartInspectorPanel]) permettant
/// d'éditer la machine sélectionnée (`context`, `guards`, `actors`), un nœud
/// d'état (`type`, `kind`, `routePath`, `tags`, `after`, `invoke`, `on`, `entry`,
/// `exit`) ou une transition (`event`, `target`, `guard`, `actions`).
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../models/editor_page_config.dart';
import '../../../models/state_machines/state_machine_models.dart';
import 'statechart_canvas.dart';

/// Inspecteur contextuel du Studio de machines à états.
class StatechartInspectorPanel extends StatefulWidget {
  /// Crée le panneau inspecteur.
  const StatechartInspectorPanel({
    required this.machine,
    required this.pageCatalog,
    required this.selectedStateId,
    required this.selectedTransition,
    required this.onMachineChanged,
    required this.onSelectState,
    required this.onSelectTransition,
    super.key,
  });

  /// Machine en cours d'édition.
  final StateMachineConfig machine;

  /// Catalogue de pages de l'application (suggestions de `routePath`).
  final EditorPageCatalog pageCatalog;

  /// État sélectionné, ou `null`.
  final String? selectedStateId;

  /// Transition sélectionnée, ou `null`.
  final SelectedTransitionRef? selectedTransition;

  /// Callback de mise à jour immuable de la machine.
  final ValueChanged<StateMachineConfig> onMachineChanged;

  /// Change la sélection d'état.
  final ValueChanged<String?> onSelectState;

  /// Change la sélection de transition.
  final ValueChanged<SelectedTransitionRef?> onSelectTransition;

  @override
  State<StatechartInspectorPanel> createState() =>
      _StatechartInspectorPanelState();
}

class _StatechartInspectorPanelState extends State<StatechartInspectorPanel> {
  String? _contextError;

  List<String> get _knownRoutes => <String>[
    '/',
    for (final p in widget.pageCatalog.pages) p.path,
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: 340,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(left: BorderSide(color: scheme.outlineVariant)),
      ),
      child: widget.selectedTransition != null
          ? _buildTransitionInspector(context, widget.selectedTransition!)
          : (widget.selectedStateId != null &&
                widget.machine.states.containsKey(widget.selectedStateId))
          ? _buildStateInspector(context, widget.selectedStateId!)
          : _buildMachineInspector(context),
    );
  }

  Widget _buildSectionTitle(String title, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  // ---------------------------------------------------------------------------
  // 1. Inspecteur de la Machine (racine)
  // ---------------------------------------------------------------------------
  Widget _buildMachineInspector(BuildContext context) {
    final m = widget.machine;
    final stateIds = m.states.keys.toList()..sort();
    final contextJson = const JsonEncoder.withIndent('  ').convert(m.context);

    return ListView(
      key: ValueKey('inspector-machine-${m.id}'),
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            const Icon(Icons.account_tree_outlined, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Machine · ${m.id}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: ValueKey('m-name-${m.id}'),
          initialValue: m.name,
          decoration: const InputDecoration(
            labelText: 'Nom lisible',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => widget.onMachineChanged(m.copyWith(name: v)),
        ),
        const SizedBox(height: 10),
        TextFormField(
          key: ValueKey('m-desc-${m.id}'),
          initialValue: m.description,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Description',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => widget.onMachineChanged(m.copyWith(description: v)),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<StateNodeType>(
          initialValue: m.type,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Type racine',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(
              value: StateNodeType.compound,
              child: Text('Composite (état unique actif)'),
            ),
            DropdownMenuItem(
              value: StateNodeType.parallel,
              child: Text('Parallèle (régions concurrentes)'),
            ),
          ],
          onChanged: (v) {
            if (v == null) return;
            widget.onMachineChanged(
              m.copyWith(
                type: v,
                initial: v == StateNodeType.parallel
                    ? null
                    : (m.initial ?? stateIds.firstOrNull),
              ),
            );
          },
        ),
        if (m.type != StateNodeType.parallel && stateIds.isNotEmpty) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: stateIds.contains(m.initial)
                ? m.initial
                : stateIds.first,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'État initial',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            items: [
              for (final id in stateIds)
                DropdownMenuItem(value: id, child: Text(id)),
            ],
            onChanged: (v) {
              if (v != null) widget.onMachineChanged(m.copyWith(initial: v));
            },
          ),
        ],

        _buildSectionTitle('Contexte initial (JSON)'),
        TextFormField(
          key: ValueKey('m-ctx-${m.id}-${m.context.length}'),
          initialValue: contextJson,
          maxLines: 5,
          style: const TextStyle(fontFamily: 'JetBrains Mono', fontSize: 11.5),
          decoration: InputDecoration(
            isDense: true,
            border: const OutlineInputBorder(),
            errorText: _contextError,
          ),
          onChanged: (raw) {
            try {
              final decoded = jsonDecode(raw);
              if (decoded is! Map) {
                setState(() => _contextError = 'Objet JSON attendu.');
                return;
              }
              setState(() => _contextError = null);
              widget.onMachineChanged(
                m.copyWith(context: Map<String, Object?>.from(decoded)),
              );
            } on FormatException catch (e) {
              setState(() => _contextError = e.message);
            }
          },
        ),

        _buildSectionTitle(
          'Gardes nommées (${m.guards.length})',
          trailing: IconButton(
            tooltip: 'Ajouter une garde',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add),
            onPressed: () => _addGuardDialog(context),
          ),
        ),
        for (final g in m.guards.values)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              title: Text(g.id, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              subtitle: Text(
                g.expression.isNotEmpty ? g.expression : g.kind.label,
                style: const TextStyle(fontSize: 11),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, size: 16),
                onPressed: () {
                  final next = Map<String, StateGuardDefinition>.of(m.guards)
                    ..remove(g.id);
                  widget.onMachineChanged(m.copyWith(guards: next));
                },
              ),
            ),
          ),

        _buildSectionTitle(
          'Acteurs asynchrones (${m.actors.length})',
          trailing: IconButton(
            tooltip: 'Ajouter un acteur invoke',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add),
            onPressed: () => _addActorDialog(context),
          ),
        ),
        for (final a in m.actors.values)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              title: Text(a.id, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              subtitle: Text(
                '${a.kind.label} · ${a.delayMs}ms',
                style: const TextStyle(fontSize: 11),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, size: 16),
                onPressed: () {
                  final next = Map<String, StateActorDefinition>.of(m.actors)
                    ..remove(a.id);
                  widget.onMachineChanged(m.copyWith(actors: next));
                },
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Inspecteur d'un État
  // ---------------------------------------------------------------------------
  Widget _buildStateInspector(BuildContext context, String stateId) {
    final m = widget.machine;
    final node = m.states[stateId]!;
    final scheme = Theme.of(context).colorScheme;

    void updateNode(StateNodeConfig updated) {
      final nextStates = Map<String, StateNodeConfig>.of(m.states);
      nextStates[stateId] = updated;
      widget.onMachineChanged(m.copyWith(states: nextStates));
    }

    return ListView(
      key: ValueKey('inspector-state-${m.id}-$stateId'),
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Retour à la machine',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              icon: const Icon(Icons.arrow_back),
              onPressed: () => widget.onSelectState(null),
            ),
            Expanded(
              child: Text(
                stateId,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (m.states.length > 1)
              IconButton(
                tooltip: 'Supprimer cet état',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                color: scheme.error,
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deleteState(stateId),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<StateNodeType>(
                initialValue: node.type,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Type XState',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final t in StateNodeType.values)
                    DropdownMenuItem(value: t, child: Text(t.label)),
                ],
                onChanged: (v) {
                  if (v != null) updateNode(node.copyWith(type: v));
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<StateSemanticKind>(
                initialValue: node.kind,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Nature front-end',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final k in StateSemanticKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
                ],
                onChanged: (v) {
                  if (v != null) updateNode(node.copyWith(kind: v));
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextFormField(
          key: ValueKey('s-desc-$stateId'),
          initialValue: node.description,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Description',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => updateNode(node.copyWith(description: v)),
        ),
        const SizedBox(height: 10),
        TextFormField(
          key: ValueKey('s-tags-$stateId'),
          initialValue: node.tags.join(', '),
          decoration: const InputDecoration(
            labelText: 'Tags (séparés par virgule : loading, blocking)',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => updateNode(
            node.copyWith(
              tags: <String>[
                for (final part in v.split(','))
                  if (part.trim().isNotEmpty) part.trim(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String?>(
          initialValue: _knownRoutes.contains(node.routePath)
              ? node.routePath
              : null,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Route associée (optionnel)',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Aucune route dédiée'),
            ),
            for (final route in _knownRoutes)
              DropdownMenuItem<String?>(value: route, child: Text(route)),
          ],
          onChanged: (v) => updateNode(node.copyWith(routePath: v)),
        ),

        if (node.kind == StateSemanticKind.transient ||
            node.kind == StateSemanticKind.confirming) ...[
          const SizedBox(height: 10),
          TextFormField(
            key: ValueKey('s-block-msg-$stateId'),
            initialValue: node.blockingMessage ?? '',
            decoration: const InputDecoration(
              labelText: 'Message d’attente / verrouillage UI',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => updateNode(
              node.copyWith(blockingMessage: v.trim().isEmpty ? null : v),
            ),
          ),
          CheckboxListTile(
            value: node.cancellable,
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Annulable par l’utilisateur'),
            onChanged: (v) => updateNode(node.copyWith(cancellable: v ?? false)),
          ),
        ],

        if (m.type != StateNodeType.parallel && m.initial != stateId)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: OutlinedButton.icon(
              onPressed: () =>
                  widget.onMachineChanged(m.copyWith(initial: stateId)),
              icon: const Icon(Icons.play_arrow, size: 16),
              label: const Text('Définir comme état initial'),
            ),
          ),

        // Transitions `on`.
        _buildSectionTitle(
          'Transitions sur événement (on)',
          trailing: IconButton(
            tooltip: 'Ajouter une transition',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add),
            onPressed: () => _addTransitionDialog(context, stateId),
          ),
        ),
        for (final entry in node.on.entries)
          for (var i = 0; i < entry.value.length; i++)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                dense: true,
                title: Text(
                  '${entry.key} → ${entry.value[i].target ?? '(interne)'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: entry.value[i].guard != null
                    ? Text(
                        'Garde : ${entry.value[i].guard}',
                        style: const TextStyle(fontSize: 11),
                      )
                    : null,
                trailing: const Icon(Icons.chevron_right, size: 16),
                onTap: () => widget.onSelectTransition(
                  SelectedTransitionRef(
                    fromStateId: stateId,
                    kind: 'on',
                    eventName: entry.key,
                    index: i,
                  ),
                ),
              ),
            ),

        // Timers `after`.
        _buildSectionTitle(
          'Timeouts / Délais (after)',
          trailing: IconButton(
            tooltip: 'Ajouter un timeout after',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.timer_outlined),
            onPressed: () => _addAfterDialog(context, stateId),
          ),
        ),
        for (final entry in node.after.entries)
          for (var i = 0; i < entry.value.length; i++)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                dense: true,
                title: Text(
                  'after ${entry.key}ms → ${entry.value[i].target ?? ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 16),
                  onPressed: () {
                    final nextAfter =
                        Map<int, List<StateTransitionConfig>>.of(node.after)
                          ..remove(entry.key);
                    updateNode(node.copyWith(after: nextAfter));
                  },
                ),
              ),
            ),

        // Invocations `invoke`.
        _buildSectionTitle(
          'Acteurs asynchrones (invoke)',
          trailing: IconButton(
            tooltip: 'Invoquer un acteur',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.bolt_outlined),
            onPressed: () => _addInvokeDialog(context, stateId),
          ),
        ),
        for (var i = 0; i < node.invoke.length; i++)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 4),
            child: ListTile(
              dense: true,
              title: Text(
                node.invoke[i].src,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'onDone: ${node.invoke[i].onDone.map((t) => t.target).join(', ')} · '
                'onError: ${node.invoke[i].onError.map((t) => t.target).join(', ')}',
                style: const TextStyle(fontSize: 11),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, size: 16),
                onPressed: () {
                  final nextInv = List<StateInvokeConfig>.of(node.invoke)
                    ..removeAt(i);
                  updateNode(node.copyWith(invoke: nextInv));
                },
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Inspecteur d'une Transition
  // ---------------------------------------------------------------------------
  Widget _buildTransitionInspector(
    BuildContext context,
    SelectedTransitionRef ref,
  ) {
    final m = widget.machine;
    final fromNode = m.states[ref.fromStateId];
    if (fromNode == null) return _buildMachineInspector(context);

    StateTransitionConfig? current;
    if (ref.kind == 'on') {
      final list = fromNode.on[ref.eventName];
      if (list != null && ref.index < list.length) current = list[ref.index];
    } else if (ref.kind == 'always' && ref.index < fromNode.always.length) {
      current = fromNode.always[ref.index];
    } else if (ref.kind == 'after') {
      final list = fromNode.after[ref.afterMs];
      if (list != null && ref.index < list.length) current = list[ref.index];
    } else if (ref.kind == 'onDone' &&
        ref.invokeIndex != null &&
        ref.invokeIndex! < fromNode.invoke.length) {
      final list = fromNode.invoke[ref.invokeIndex!].onDone;
      if (ref.index < list.length) current = list[ref.index];
    } else if (ref.kind == 'onError' &&
        ref.invokeIndex != null &&
        ref.invokeIndex! < fromNode.invoke.length) {
      final list = fromNode.invoke[ref.invokeIndex!].onError;
      if (ref.index < list.length) current = list[ref.index];
    }

    if (current == null) return _buildStateInspector(context, ref.fromStateId);

    final stateIds = m.states.keys.toList()..sort();
    final scheme = Theme.of(context).colorScheme;

    void replaceTransition(StateTransitionConfig? updated) {
      final nextStates = Map<String, StateNodeConfig>.of(m.states);
      StateNodeConfig updatedNode = fromNode;

      if (ref.kind == 'on' && ref.eventName != null) {
        final nextOn = Map<String, List<StateTransitionConfig>>.of(fromNode.on);
        final list = List<StateTransitionConfig>.of(
          nextOn[ref.eventName!] ?? const [],
        );
        if (updated == null) {
          list.removeAt(ref.index);
          if (list.isEmpty) {
            nextOn.remove(ref.eventName!);
          } else {
            nextOn[ref.eventName!] = list;
          }
        } else {
          list[ref.index] = updated;
          nextOn[ref.eventName!] = list;
        }
        updatedNode = fromNode.copyWith(on: nextOn);
      } else if (ref.kind == 'always') {
        final list = List<StateTransitionConfig>.of(fromNode.always);
        if (updated == null) {
          list.removeAt(ref.index);
        } else {
          list[ref.index] = updated;
        }
        updatedNode = fromNode.copyWith(always: list);
      } else if (ref.kind == 'after' && ref.afterMs != null) {
        final nextAfter = Map<int, List<StateTransitionConfig>>.of(
          fromNode.after,
        );
        final list = List<StateTransitionConfig>.of(
          nextAfter[ref.afterMs!] ?? const [],
        );
        if (updated == null) {
          list.removeAt(ref.index);
          if (list.isEmpty) {
            nextAfter.remove(ref.afterMs!);
          } else {
            nextAfter[ref.afterMs!] = list;
          }
        } else {
          list[ref.index] = updated;
          nextAfter[ref.afterMs!] = list;
        }
        updatedNode = fromNode.copyWith(after: nextAfter);
      } else if ((ref.kind == 'onDone' || ref.kind == 'onError') &&
          ref.invokeIndex != null) {
        final invList = List<StateInvokeConfig>.of(fromNode.invoke);
        final inv = invList[ref.invokeIndex!];
        final list = List<StateTransitionConfig>.of(
          ref.kind == 'onDone' ? inv.onDone : inv.onError,
        );
        if (updated == null) {
          list.removeAt(ref.index);
        } else {
          list[ref.index] = updated;
        }
        invList[ref.invokeIndex!] = ref.kind == 'onDone'
            ? inv.copyWith(onDone: list)
            : inv.copyWith(onError: list);
        updatedNode = fromNode.copyWith(invoke: invList);
      }

      nextStates[ref.fromStateId] = updatedNode;
      widget.onMachineChanged(m.copyWith(states: nextStates));
      if (updated == null) {
        widget.onSelectTransition(null);
      }
    }

    return ListView(
      key: ValueKey('inspector-tr-${ref.hashCode}'),
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Retour à l’état source',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              icon: const Icon(Icons.arrow_back),
              onPressed: () {
                widget.onSelectTransition(null);
                widget.onSelectState(ref.fromStateId);
              },
            ),
            Expanded(
              child: Text(
                'Transition · ${ref.eventName ?? ref.kind}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Supprimer la transition',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              color: scheme.error,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => replaceTransition(null),
            ),
          ],
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String?>(
          initialValue: stateIds.contains(current.target)
              ? current.target
              : null,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'État cible',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('(Interne — rester dans l’état)'),
            ),
            for (final id in stateIds)
              DropdownMenuItem<String?>(value: id, child: Text(id)),
          ],
          onChanged: (v) => replaceTransition(current!.copyWith(target: v)),
        ),
        const SizedBox(height: 10),
        TextFormField(
          key: ValueKey('tr-guard-${ref.hashCode}'),
          initialValue: current.guard ?? '',
          decoration: const InputDecoration(
            labelText: 'Garde (nom de garde ou expression)',
            hintText: 'ex. canRetry ou context.attempts < 3',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => replaceTransition(
            current!.copyWith(guard: v.trim().isEmpty ? null : v.trim()),
          ),
        ),
        if (m.guards.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final gid in m.guards.keys)
                ChoiceChip(
                  label: Text(gid, style: const TextStyle(fontSize: 11)),
                  selected: current.guard == gid,
                  onSelected: (_) =>
                      replaceTransition(current!.copyWith(guard: gid)),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        TextFormField(
          key: ValueKey('tr-desc-${ref.hashCode}'),
          initialValue: current.description,
          decoration: const InputDecoration(
            labelText: 'Description',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (v) =>
              replaceTransition(current!.copyWith(description: v)),
        ),
        CheckboxListTile(
          value: current.reenter,
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Forcer la ré-entrée (exit + entry)'),
          onChanged: (v) =>
              replaceTransition(current!.copyWith(reenter: v ?? false)),
        ),
        _buildSectionTitle('Actions de transition (${current.actions.length})'),
        for (var i = 0; i < current.actions.length; i++)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 4),
            child: ListTile(
              dense: true,
              title: Text(
                current.actions[i].type.label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                current.actions[i].summary,
                style: const TextStyle(fontSize: 11),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, size: 16),
                onPressed: () {
                  final nextActions = List<StateActionConfig>.of(
                    current!.actions,
                  )..removeAt(i);
                  replaceTransition(current.copyWith(actions: nextActions));
                },
              ),
            ),
          ),
      ],
    );
  }

  void _deleteState(String stateId) {
    final m = widget.machine;
    final nextStates = Map<String, StateNodeConfig>.of(m.states)
      ..remove(stateId);
    final nextLayout = Map<String, StateNodePosition>.of(m.editorLayout)
      ..remove(stateId);
    final nextInitial = m.initial == stateId
        ? nextStates.keys.firstOrNull
        : m.initial;
    widget.onSelectState(null);
    widget.onMachineChanged(
      m.copyWith(
        states: nextStates,
        editorLayout: nextLayout,
        initial: nextInitial,
      ),
    );
  }

  Future<void> _addTransitionDialog(
    BuildContext context,
    String fromStateId,
  ) async {
    final eventCtrl = TextEditingController(text: 'NEXT');
    String targetId = widget.machine.states.keys.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Nouvelle transition depuis "$fromStateId"'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: eventCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom de l’événement (ex. SUBMIT, CANCEL)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: targetId,
                decoration: const InputDecoration(
                  labelText: 'État cible',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final id in widget.machine.states.keys)
                    DropdownMenuItem(value: id, child: Text(id)),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => targetId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
    final ev = eventCtrl.text.trim();
    eventCtrl.dispose();
    if (confirmed != true || ev.isEmpty) return;

    final node = widget.machine.states[fromStateId]!;
    final nextOn = Map<String, List<StateTransitionConfig>>.of(node.on);
    final list = List<StateTransitionConfig>.of(nextOn[ev] ?? const []);
    list.add(StateTransitionConfig(target: targetId));
    nextOn[ev] = list;
    final nextStates = Map<String, StateNodeConfig>.of(widget.machine.states);
    nextStates[fromStateId] = node.copyWith(on: nextOn);
    widget.onMachineChanged(widget.machine.copyWith(states: nextStates));
  }

  Future<void> _addAfterDialog(BuildContext context, String fromStateId) async {
    final delayCtrl = TextEditingController(text: '10000');
    String targetId = widget.machine.states.keys.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Timeout (after) depuis "$fromStateId"'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: delayCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Délai (millisecondes)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: targetId,
                decoration: const InputDecoration(
                  labelText: 'État cible à expiration',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final id in widget.machine.states.keys)
                    DropdownMenuItem(value: id, child: Text(id)),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => targetId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
    final delayMs = int.tryParse(delayCtrl.text.trim());
    delayCtrl.dispose();
    if (confirmed != true || delayMs == null || delayMs < 0) return;

    final node = widget.machine.states[fromStateId]!;
    final nextAfter = Map<int, List<StateTransitionConfig>>.of(node.after);
    nextAfter[delayMs] = <StateTransitionConfig>[
      ...(nextAfter[delayMs] ?? const []),
      StateTransitionConfig(target: targetId),
    ];
    final nextStates = Map<String, StateNodeConfig>.of(widget.machine.states);
    nextStates[fromStateId] = node.copyWith(after: nextAfter);
    widget.onMachineChanged(widget.machine.copyWith(states: nextStates));
  }

  Future<void> _addInvokeDialog(BuildContext context, String stateId) async {
    final srcCtrl = TextEditingController(
      text: widget.machine.actors.keys.firstOrNull ?? 'asyncService',
    );
    String doneTarget = widget.machine.states.keys.first;
    String errorTarget = widget.machine.states.keys.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Invoquer un acteur dans "$stateId"'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: srcCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom de l’acteur (src)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: doneTarget,
                decoration: const InputDecoration(
                  labelText: 'Cible onDone',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final id in widget.machine.states.keys)
                    DropdownMenuItem(value: id, child: Text(id)),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => doneTarget = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: errorTarget,
                decoration: const InputDecoration(
                  labelText: 'Cible onError',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final id in widget.machine.states.keys)
                    DropdownMenuItem(value: id, child: Text(id)),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => errorTarget = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
    final src = srcCtrl.text.trim();
    srcCtrl.dispose();
    if (confirmed != true || src.isEmpty) return;

    final node = widget.machine.states[stateId]!;
    final nextStates = Map<String, StateNodeConfig>.of(widget.machine.states);
    nextStates[stateId] = node.copyWith(
      invoke: <StateInvokeConfig>[
        ...node.invoke,
        StateInvokeConfig(
          src: src,
          onDone: <StateTransitionConfig>[
            StateTransitionConfig(target: doneTarget),
          ],
          onError: <StateTransitionConfig>[
            StateTransitionConfig(target: errorTarget),
          ],
        ),
      ],
    );
    final nextActors = Map<String, StateActorDefinition>.of(
      widget.machine.actors,
    );
    nextActors.putIfAbsent(src, () => StateActorDefinition(id: src));
    widget.onMachineChanged(
      widget.machine.copyWith(states: nextStates, actors: nextActors),
    );
  }

  Future<void> _addGuardDialog(BuildContext context) async {
    final idCtrl = TextEditingController();
    final exprCtrl = TextEditingController(text: 'context.attempts < 3');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelle garde nommée'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: idCtrl,
              decoration: const InputDecoration(
                labelText: 'Identifiant (ex. hasValidToken)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: exprCtrl,
              decoration: const InputDecoration(
                labelText: 'Expression (ex. context.attempts < 3)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    final id = idCtrl.text.trim();
    final expr = exprCtrl.text.trim();
    idCtrl.dispose();
    exprCtrl.dispose();
    if (confirmed != true || id.isEmpty) return;

    final next = Map<String, StateGuardDefinition>.of(widget.machine.guards);
    next[id] = StateGuardDefinition(id: id, expression: expr);
    widget.onMachineChanged(widget.machine.copyWith(guards: next));
  }

  Future<void> _addActorDialog(BuildContext context) async {
    final idCtrl = TextEditingController();
    final delayCtrl = TextEditingController(text: '1200');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvel acteur asynchrone'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: idCtrl,
              decoration: const InputDecoration(
                labelText: 'Identifiant (ex. fetchUserPermissions)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: delayCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Délai simulé (ms)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    final id = idCtrl.text.trim();
    final delay = int.tryParse(delayCtrl.text.trim()) ?? 1200;
    idCtrl.dispose();
    delayCtrl.dispose();
    if (confirmed != true || id.isEmpty) return;

    final next = Map<String, StateActorDefinition>.of(widget.machine.actors);
    next[id] = StateActorDefinition(id: id, delayMs: delay);
    widget.onMachineChanged(widget.machine.copyWith(actors: next));
  }
}
