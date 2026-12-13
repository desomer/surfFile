/// Algorithme d'auto-disposition en couches ([computeStatechartAutoLayout])
/// calculant automatiquement les coordonnées `(x, y)` lisibles des états
/// d'une [StateMachineConfig] sur le canvas visuel.
library;

import '../../../models/state_machines/state_machine_models.dart';

/// Calcule des positions non chevauchantes par niveaux BFS depuis l'état initial.
///
/// Les états d'erreur ([StateSemanticKind.error]) sont décalés sur la rangée
/// inférieure afin de garder le chemin nominal horizontalement lisible.
Map<String, StateNodePosition> computeStatechartAutoLayout(
  StateMachineConfig machine, {
  double startX = 60,
  double startY = 80,
  double columnSpacing = 290,
  double rowSpacing = 175,
}) {
  final stateIds = machine.states.keys.toList(growable: false);
  if (stateIds.isEmpty) return const <String, StateNodePosition>{};

  final adjacency = <String, List<String>>{
    for (final id in stateIds) id: <String>[],
  };

  for (final entry in machine.states.entries) {
    final from = entry.key;
    final node = entry.value;
    void addTargets(Iterable<StateTransitionConfig> transitions) {
      for (final t in transitions) {
        final raw = t.target;
        if (raw == null) continue;
        final rootTarget = raw.startsWith('#')
            ? raw.substring(1).split('.').first
            : raw.split('.').first;
        if (adjacency.containsKey(rootTarget) &&
            rootTarget != from &&
            !adjacency[from]!.contains(rootTarget)) {
          adjacency[from]!.add(rootTarget);
        }
      }
    }

    for (final list in node.on.values) {
      addTargets(list);
    }
    addTargets(node.always);
    for (final list in node.after.values) {
      addTargets(list);
    }
    for (final inv in node.invoke) {
      addTargets(inv.onDone);
      addTargets(inv.onError);
    }
  }

  // BFS par couches depuis l'état initial.
  final depth = <String, int>{};
  final queue = <String>[];
  if (machine.type == StateNodeType.parallel) {
    for (final id in stateIds) {
      depth[id] = 0;
      queue.add(id);
    }
  } else {
    final start = machine.initial ?? stateIds.first;
    if (machine.states.containsKey(start)) {
      depth[start] = 0;
      queue.add(start);
    }
  }

  while (queue.isNotEmpty) {
    final current = queue.removeAt(0);
    final nextDepth = depth[current]! + 1;
    for (final target in adjacency[current]!) {
      if (!depth.containsKey(target)) {
        depth[target] = nextDepth;
        queue.add(target);
      }
    }
  }

  // Les états inatteignables sont placés dans une colonne finale dédiée.
  final maxDepth = depth.values.isEmpty
      ? 0
      : depth.values.reduce((a, b) => a > b ? a : b);
  for (final id in stateIds) {
    depth.putIfAbsent(id, () => maxDepth + 1);
  }

  final columns = <int, List<String>>{};
  for (final id in stateIds) {
    columns.putIfAbsent(depth[id]!, () => <String>[]).add(id);
  }

  // Place les états nominaux en haut de chaque colonne et les erreurs en bas.
  final positions = <String, StateNodePosition>{};
  final sortedCols = columns.keys.toList()..sort();
  for (final col in sortedCols) {
    final items = columns[col]!
      ..sort((a, b) {
        final ka = machine.states[a]!.kind;
        final kb = machine.states[b]!.kind;
        final scoreA = ka == StateSemanticKind.error ? 1 : 0;
        final scoreB = kb == StateSemanticKind.error ? 1 : 0;
        if (scoreA != scoreB) return scoreA.compareTo(scoreB);
        return a.compareTo(b);
      });
    for (var row = 0; row < items.length; row++) {
      positions[items[row]] = StateNodePosition(
        startX + col * columnSpacing,
        startY + row * rowSpacing,
      );
    }
  }

  return positions;
}
