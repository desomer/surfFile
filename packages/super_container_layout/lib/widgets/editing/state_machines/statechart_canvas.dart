/// Canvas interactif pan/zoom de l'éditeur visuel de statecharts
/// ([StatechartCanvas]) avec nœuds d'états draggables, arcs Bézier cliquables,
/// création de transition par glisser-déposer et surbrillance temps réel du simulateur.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../models/state_machines/state_machine_analyzer.dart';
import '../../../models/state_machines/state_machine_models.dart';
import 'statechart_auto_layout.dart';

/// Référence identifiant une transition sélectionnée sur le canvas.
@immutable
class SelectedTransitionRef {
  /// Crée une référence vers une transition d'état.
  const SelectedTransitionRef({
    required this.fromStateId,
    required this.kind,
    required this.index,
    this.eventName,
    this.afterMs,
    this.invokeIndex,
  });

  /// État source.
  final String fromStateId;

  /// Nature de la transition (`'on'`, `'always'`, `'after'`, `'onDone'`, `'onError'`).
  final String kind;

  /// Indice dans la liste de transitions concernée.
  final int index;

  /// Nom d'événement si `kind == 'on'`.
  final String? eventName;

  /// Délai en ms si `kind == 'after'`.
  final int? afterMs;

  /// Indice d'invocation si `kind == 'onDone'` ou `'onError'`.
  final int? invokeIndex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SelectedTransitionRef &&
          other.fromStateId == fromStateId &&
          other.kind == kind &&
          other.index == index &&
          other.eventName == eventName &&
          other.afterMs == afterMs &&
          other.invokeIndex == invokeIndex;

  @override
  int get hashCode =>
      Object.hash(fromStateId, kind, index, eventName, afterMs, invokeIndex);
}

class _VisualEdge {
  const _VisualEdge({
    required this.ref,
    required this.fromId,
    required this.toId,
    required this.label,
    required this.kind,
    this.guard,
  });

  final SelectedTransitionRef ref;
  final String fromId;
  final String toId;
  final String label;
  final String kind;
  final String? guard;
}

/// Canvas interactif de visualisation et d'édition directe d'une [StateMachineConfig].
class StatechartCanvas extends StatefulWidget {
  /// Crée le canvas de statechart.
  const StatechartCanvas({
    required this.machine,
    required this.selectedStateId,
    required this.selectedTransition,
    required this.activeSimulatorStates,
    required this.diagnostics,
    required this.onSelectMachine,
    required this.onSelectState,
    required this.onSelectTransition,
    required this.onMoveState,
    required this.onConnectStates,
    required this.onAddState,
    required this.onAutoLayout,
    this.readOnly = false,
    super.key,
  });

  /// Désactive le déplacement des nœuds, la création d'états et de transitions
  /// (utilisé dans l'onglet d'inspection « État du moteur »).
  final bool readOnly;

  /// Machine affichée.
  final StateMachineConfig machine;

  /// État actuellement sélectionné (ou `null`).
  final String? selectedStateId;

  /// Transition actuellement sélectionnée (ou `null`).
  final SelectedTransitionRef? selectedTransition;

  /// États actuellement actifs dans le simulateur (surbrillance verte).
  final Set<String> activeSimulatorStates;

  /// Diagnostics d'analyse statique de la machine.
  final List<StateMachineDiagnostic> diagnostics;

  /// Sélectionne la racine de la machine (clic sur le fond du canvas).
  final VoidCallback onSelectMachine;

  /// Sélectionne un nœud d'état.
  final ValueChanged<String> onSelectState;

  /// Sélectionne une transition.
  final ValueChanged<SelectedTransitionRef> onSelectTransition;

  /// Déplace un nœud d'état vers de nouvelles coordonnées canvas.
  final void Function(String stateId, StateNodePosition position) onMoveState;

  /// Crée une nouvelle transition par glisser-déposer de [fromId] vers [toId].
  final void Function(String fromId, String toId) onConnectStates;

  /// Ouvre la création d'un nouvel état à la position donnée.
  final void Function(StateNodePosition position) onAddState;

  /// Réorganise automatiquement tous les nœuds.
  final VoidCallback onAutoLayout;

  /// Dimensions constantes d'une carte de nœud d'état sur le canvas.
  static const double nodeWidth = 216;
  static const double nodeHeight = 114;
  static const double canvasWidth = 2200;
  static const double canvasHeight = 1400;

  @override
  State<StatechartCanvas> createState() => _StatechartCanvasState();
}

class _StatechartCanvasState extends State<StatechartCanvas> {
  final TransformationController _transform = TransformationController();
  String? _connectingFromId;
  Offset? _connectingCursor;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _zoomBy(double factor) {
    final current = _transform.value.clone();
    final scale = current.getMaxScaleOnAxis();
    final nextScale = (scale * factor).clamp(0.45, 2.0);
    final appliedFactor = nextScale / scale;
    current.scaleByDouble(appliedFactor, appliedFactor, 1, 1);
    setState(() => _transform.value = current);
  }

  void _resetView() {
    setState(() => _transform.value = Matrix4.identity());
  }

  Map<String, StateNodePosition> _effectivePositions() {
    final fallback = computeStatechartAutoLayout(widget.machine);
    return <String, StateNodePosition>{
      for (final id in widget.machine.states.keys)
        id: widget.machine.editorLayout[id] ??
            fallback[id] ??
            const StateNodePosition(80, 80),
    };
  }

  List<_VisualEdge> _collectEdges() {
    final edges = <_VisualEdge>[];
    for (final entry in widget.machine.states.entries) {
      final fromId = entry.key;
      final node = entry.value;

      String? resolveRootTarget(String? raw) {
        if (raw == null || raw.trim().isEmpty) return null;
        final cleaned = raw.startsWith('#') ? raw.substring(1) : raw;
        final root = cleaned.split('.').first;
        return widget.machine.states.containsKey(root) ? root : null;
      }

      for (final onEntry in node.on.entries) {
        for (var i = 0; i < onEntry.value.length; i++) {
          final t = onEntry.value[i];
          final target = resolveRootTarget(t.target) ?? fromId;
          edges.add(
            _VisualEdge(
              ref: SelectedTransitionRef(
                fromStateId: fromId,
                kind: 'on',
                eventName: onEntry.key,
                index: i,
              ),
              fromId: fromId,
              toId: target,
              label: onEntry.key,
              kind: 'on',
              guard: t.guard,
            ),
          );
        }
      }

      for (var i = 0; i < node.always.length; i++) {
        final t = node.always[i];
        final target = resolveRootTarget(t.target);
        if (target == null) continue;
        edges.add(
          _VisualEdge(
            ref: SelectedTransitionRef(
              fromStateId: fromId,
              kind: 'always',
              index: i,
            ),
            fromId: fromId,
            toId: target,
            label: 'always',
            kind: 'always',
            guard: t.guard,
          ),
        );
      }

      for (final afterEntry in node.after.entries) {
        for (var i = 0; i < afterEntry.value.length; i++) {
          final t = afterEntry.value[i];
          final target = resolveRootTarget(t.target);
          if (target == null) continue;
          final label = afterEntry.key >= 1000 && afterEntry.key % 1000 == 0
              ? 'after ${afterEntry.key ~/ 1000}s'
              : 'after ${afterEntry.key}ms';
          edges.add(
            _VisualEdge(
              ref: SelectedTransitionRef(
                fromStateId: fromId,
                kind: 'after',
                afterMs: afterEntry.key,
                index: i,
              ),
              fromId: fromId,
              toId: target,
              label: label,
              kind: 'after',
              guard: t.guard,
            ),
          );
        }
      }

      for (var invIdx = 0; invIdx < node.invoke.length; invIdx++) {
        final inv = node.invoke[invIdx];
        for (var i = 0; i < inv.onDone.length; i++) {
          final t = inv.onDone[i];
          final target = resolveRootTarget(t.target);
          if (target == null) continue;
          edges.add(
            _VisualEdge(
              ref: SelectedTransitionRef(
                fromStateId: fromId,
                kind: 'onDone',
                invokeIndex: invIdx,
                index: i,
              ),
              fromId: fromId,
              toId: target,
              label: 'onDone (${inv.src})',
              kind: 'onDone',
              guard: t.guard,
            ),
          );
        }
        for (var i = 0; i < inv.onError.length; i++) {
          final t = inv.onError[i];
          final target = resolveRootTarget(t.target);
          if (target == null) continue;
          edges.add(
            _VisualEdge(
              ref: SelectedTransitionRef(
                fromStateId: fromId,
                kind: 'onError',
                invokeIndex: invIdx,
                index: i,
              ),
              fromId: fromId,
              toId: target,
              label: 'onError (${inv.src})',
              kind: 'onError',
              guard: t.guard,
            ),
          );
        }
      }
    }
    return edges;
  }

  String? _hitTestState(
    Offset canvasPoint,
    Map<String, StateNodePosition> positions,
  ) {
    for (final entry in positions.entries) {
      final rect = Rect.fromLTWH(
        entry.value.x,
        entry.value.y,
        StatechartCanvas.nodeWidth,
        StatechartCanvas.nodeHeight,
      );
      if (rect.contains(canvasPoint)) return entry.key;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final positions = _effectivePositions();
    final edges = _collectEdges();

    // Compte les arêtes parallèles entre la même paire (a, b) pour éviter le chevauchement des étiquettes.
    final pairCounts = <String, int>{};
    final pairIndex = <int, int>{};
    for (var i = 0; i < edges.length; i++) {
      final e = edges[i];
      final key = '${e.fromId}->${e.toId}';
      final idx = pairCounts[key] ?? 0;
      pairIndex[i] = idx;
      pairCounts[key] = idx + 1;
    }

    final diagnosticsByState = <String, List<StateMachineDiagnostic>>{};
    for (final diag in widget.diagnostics) {
      if (diag.stateId != null) {
        final root = diag.stateId!.split('.').first;
        diagnosticsByState
            .putIfAbsent(root, () => <StateMachineDiagnostic>[])
            .add(diag);
      }
    }

    return Stack(
      children: [
        Container(
          color: scheme.surfaceContainerLowest,
          child: InteractiveViewer(
            transformationController: _transform,
            constrained: false,
            boundaryMargin: const EdgeInsets.all(240),
            minScale: 0.45,
            maxScale: 2.0,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: widget.onSelectMachine,
              child: SizedBox(
                width: StatechartCanvas.canvasWidth,
                height: StatechartCanvas.canvasHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Grille de points + arêtes Bézier.
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _StatechartGridAndEdgesPainter(
                          positions: positions,
                          edges: edges,
                          pairCounts: pairCounts,
                          pairIndex: pairIndex,
                          selectedTransition: widget.selectedTransition,
                          initialStateId: widget.machine.initial,
                          connectingFrom: _connectingFromId == null
                              ? null
                              : positions[_connectingFromId!],
                          connectingCursor: _connectingCursor,
                          scheme: scheme,
                        ),
                      ),
                    ),

                    // Étiquettes interactives des transitions.
                    for (var i = 0; i < edges.length; i++)
                      _buildEdgeLabel(
                        context,
                        edge: edges[i],
                        positions: positions,
                        indexInPair: pairIndex[i] ?? 0,
                        totalInPair:
                            pairCounts['${edges[i].fromId}->${edges[i].toId}'] ??
                            1,
                        hasReverse: pairCounts.containsKey(
                          '${edges[i].toId}->${edges[i].fromId}',
                        ),
                      ),

                    // Cartes draggables des états.
                    for (final entry in widget.machine.states.entries)
                      _buildStateNode(
                        context,
                        stateId: entry.key,
                        node: entry.value,
                        position: positions[entry.key]!,
                        isInitial:
                            widget.machine.type != StateNodeType.parallel &&
                            widget.machine.initial == entry.key,
                        isSelected: widget.selectedStateId == entry.key,
                        isActiveInSimulator: widget.activeSimulatorStates.any(
                          (s) => s == entry.key || s.startsWith('${entry.key}.'),
                        ),
                        stateDiagnostics:
                            diagnosticsByState[entry.key] ?? const [],
                        allPositions: positions,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Barre d'outils flottante du canvas (ajout état, auto-layout, zoom).
        Positioned(
          left: 12,
          top: 12,
          child: Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!widget.readOnly) ...[
                    FilledButton.tonalIcon(
                      key: const ValueKey('statechart-canvas-add-state'),
                      onPressed: () {
                        final nextX =
                            80.0 + (widget.machine.states.length % 4) * 260.0;
                        final nextY =
                            80.0 + (widget.machine.states.length ~/ 4) * 165.0;
                        widget.onAddState(StateNodePosition(nextX, nextY));
                      },
                      icon: const Icon(Icons.add_box_outlined, size: 16),
                      label: const Text('Ajouter un état'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Réorganiser automatiquement (Auto-layout)',
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: const Icon(Icons.auto_fix_high_outlined),
                      onPressed: widget.onAutoLayout,
                    ),
                    const VerticalDivider(width: 12),
                  ],
                  IconButton(
                    tooltip: 'Zoom arrière',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    icon: const Icon(Icons.zoom_out),
                    onPressed: () => _zoomBy(0.85),
                  ),
                  IconButton(
                    tooltip: 'Réinitialiser la vue',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    icon: const Icon(Icons.center_focus_strong_outlined),
                    onPressed: _resetView,
                  ),
                  IconButton(
                    tooltip: 'Zoom avant',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    icon: const Icon(Icons.zoom_in),
                    onPressed: () => _zoomBy(1.18),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Légende compacte des natures d'états.
        Positioned(
          left: 12,
          bottom: 12,
          child: Card(
            elevation: 1,
            color: scheme.surface.withValues(alpha: 0.92),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _LegendDot(color: scheme.primary, label: 'Stable'),
                  const _LegendDot(color: Colors.amber, label: 'Transitoire'),
                  const _LegendDot(color: Colors.purple, label: 'Confirmation'),
                  _LegendDot(color: scheme.error, label: 'Erreur / Timeout'),
                  const _LegendDot(color: Colors.green, label: 'Actif (Simulateur)'),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEdgeLabel(
    BuildContext context, {
    required _VisualEdge edge,
    required Map<String, StateNodePosition> positions,
    required int indexInPair,
    required int totalInPair,
    required bool hasReverse,
  }) {
    final fromPos = positions[edge.fromId];
    final toPos = positions[edge.toId];
    if (fromPos == null || toPos == null) return const SizedBox.shrink();

    final geom = _computeEdgeGeometry(
      fromPos,
      toPos,
      isSelf: edge.fromId == edge.toId,
      indexInPair: indexInPair,
      totalInPair: totalInPair,
      hasReverse: hasReverse,
    );
    final selected = widget.selectedTransition == edge.ref;
    final scheme = Theme.of(context).colorScheme;
    final accent = _edgeColor(edge.kind, scheme);
    final text = edge.guard != null
        ? '${edge.label} [${edge.guard}]'
        : edge.label;

    return Positioned(
      left: geom.labelPoint.dx - 78,
      top: geom.labelPoint.dy - 13,
      child: SizedBox(
        width: 156,
        child: Center(
          child: Material(
            color: selected
                ? accent
                : scheme.surface.withValues(alpha: 0.96),
            elevation: selected ? 3 : 1,
            shape: StadiumBorder(
              side: BorderSide(
                color: selected ? accent : accent.withValues(alpha: 0.55),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => widget.onSelectTransition(edge.ref),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : scheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStateNode(
    BuildContext context, {
    required String stateId,
    required StateNodeConfig node,
    required StateNodePosition position,
    required bool isInitial,
    required bool isSelected,
    required bool isActiveInSimulator,
    required List<StateMachineDiagnostic> stateDiagnostics,
    required Map<String, StateNodePosition> allPositions,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final accent = _stateAccentColor(node, scheme);
    final hasError = stateDiagnostics.any(
      (d) => d.severity == StateMachineDiagnosticSeverity.error,
    );
    final hasWarning = stateDiagnostics.any(
      (d) => d.severity == StateMachineDiagnosticSeverity.warning,
    );

    return Positioned(
      left: position.x,
      top: position.y,
      width: StatechartCanvas.nodeWidth,
      height: StatechartCanvas.nodeHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GestureDetector(
            onTap: () => widget.onSelectState(stateId),
            onPanUpdate: widget.readOnly
                ? null
                : (details) {
                    final nextX = (position.x + details.delta.dx).clamp(
                      20.0,
                      StatechartCanvas.canvasWidth -
                          StatechartCanvas.nodeWidth -
                          20,
                    );
                    final nextY = (position.y + details.delta.dy).clamp(
                      20.0,
                      StatechartCanvas.canvasHeight -
                          StatechartCanvas.nodeHeight -
                          20,
                    );
                    widget.onMoveState(stateId, StateNodePosition(nextX, nextY));
                  },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              decoration: BoxDecoration(
                color: isActiveInSimulator
                    ? Colors.green.withValues(alpha: 0.12)
                    : scheme.surface,
                borderRadius: BorderRadius.circular(
                  node.type == StateNodeType.finalNode ? 22 : 12,
                ),
                border: Border.all(
                  color: isActiveInSimulator
                      ? Colors.green.shade600
                      : isSelected
                      ? scheme.primary
                      : accent.withValues(alpha: 0.7),
                  width: isActiveInSimulator || isSelected ? 2.4 : 1.3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isActiveInSimulator ? Colors.green : accent)
                        .withValues(alpha: isSelected ? 0.22 : 0.08),
                    blurRadius: isSelected || isActiveInSimulator ? 10 : 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Bandeau d'en-tête du nœud.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(
                          node.type == StateNodeType.finalNode ? 20 : 10,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(_stateIcon(node), size: 14, color: accent),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            stateId,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (isInitial)
                          Tooltip(
                            message: 'État initial',
                            child: Icon(
                              Icons.play_circle_filled,
                              size: 14,
                              color: scheme.primary,
                            ),
                          ),
                        if (hasError || hasWarning) ...[
                          const SizedBox(width: 4),
                          Tooltip(
                            message: stateDiagnostics
                                .map((d) => d.message)
                                .join('\n'),
                            child: Icon(
                              hasError
                                  ? Icons.error_outline
                                  : Icons.warning_amber_rounded,
                              size: 15,
                              color: hasError ? scheme.error : Colors.amber.shade800,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Corps du nœud : description + badges (after, invoke, route, tags).
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (node.description.isNotEmpty)
                            Text(
                              node.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            )
                          else
                            Text(
                              node.kind.label,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          const Spacer(),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isActiveInSimulator)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: _NodeChip(
                                      label: 'ACTIF',
                                      color: Colors.green.shade700,
                                      filled: true,
                                    ),
                                  ),
                                if (node.routePath != null)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: _NodeChip(
                                      label: node.routePath!,
                                      color: scheme.primary,
                                    ),
                                  ),
                                if (node.after.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: _NodeChip(
                                      label: '⏱ ${node.after.keys.first}ms',
                                      color: Colors.orange.shade800,
                                    ),
                                  ),
                                if (node.invoke.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: _NodeChip(
                                      label: '⚡ ${node.invoke.first.src}',
                                      color: Colors.indigo,
                                    ),
                                  ),
                                if (node.states.isNotEmpty)
                                  _NodeChip(
                                    label: '${node.states.length} sous-états',
                                    color: Colors.teal,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Poignée de connexion par glisser-déposer pour créer une transition.
          if (!widget.readOnly)
            Positioned(
              right: -10,
              top: StatechartCanvas.nodeHeight / 2 - 10,
            child: GestureDetector(
              onPanStart: (_) {
                setState(() {
                  _connectingFromId = stateId;
                  _connectingCursor = Offset(
                    position.x + StatechartCanvas.nodeWidth,
                    position.y + StatechartCanvas.nodeHeight / 2,
                  );
                });
              },
              onPanUpdate: (details) {
                setState(() {
                  _connectingCursor =
                      (_connectingCursor ?? Offset.zero) + details.delta;
                });
              },
              onPanEnd: (_) {
                final cursor = _connectingCursor;
                final from = _connectingFromId;
                setState(() {
                  _connectingFromId = null;
                  _connectingCursor = null;
                });
                if (from != null && cursor != null) {
                  final target = _hitTestState(cursor, allPositions);
                  if (target != null) {
                    widget.onConnectStates(from, target);
                  }
                }
              },
              child: Tooltip(
                message: 'Glisser vers un état pour créer une transition',
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                  child: Icon(Icons.add, size: 12, color: scheme.onPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Color _stateAccentColor(StateNodeConfig node, ColorScheme scheme) {
    if (node.type == StateNodeType.finalNode) return Colors.teal;
    return switch (node.kind) {
      StateSemanticKind.stable => scheme.primary,
      StateSemanticKind.transient => Colors.amber.shade800,
      StateSemanticKind.error => scheme.error,
      StateSemanticKind.confirming => Colors.purple,
    };
  }

  static IconData _stateIcon(StateNodeConfig node) {
    if (node.type == StateNodeType.finalNode) return Icons.stop_circle_outlined;
    if (node.type == StateNodeType.parallel) return Icons.view_column_outlined;
    if (node.type == StateNodeType.compound) return Icons.account_tree_outlined;
    return switch (node.kind) {
      StateSemanticKind.stable => Icons.radio_button_checked,
      StateSemanticKind.transient => Icons.hourglass_top_rounded,
      StateSemanticKind.error => Icons.error_outline,
      StateSemanticKind.confirming => Icons.shield_outlined,
    };
  }

  static Color _edgeColor(String kind, ColorScheme scheme) => switch (kind) {
    'after' => Colors.orange.shade700,
    'always' => Colors.purple,
    'onDone' => Colors.green.shade700,
    'onError' => scheme.error,
    _ => scheme.primary,
  };
}

class _EdgeGeometry {
  const _EdgeGeometry({
    required this.start,
    required this.control1,
    required this.control2,
    required this.end,
    required this.labelPoint,
  });

  final Offset start;
  final Offset control1;
  final Offset control2;
  final Offset end;
  final Offset labelPoint;
}

_EdgeGeometry _computeEdgeGeometry(
  StateNodePosition fromPos,
  StateNodePosition toPos, {
  required bool isSelf,
  required int indexInPair,
  required int totalInPair,
  required bool hasReverse,
}) {
  const w = StatechartCanvas.nodeWidth;
  const h = StatechartCanvas.nodeHeight;

  if (isSelf) {
    final start = Offset(fromPos.x + w * 0.72, fromPos.y);
    final end = Offset(fromPos.x + w * 0.28, fromPos.y);
    final lift = 58.0 + indexInPair * 28.0;
    final c1 = Offset(fromPos.x + w * 0.92, fromPos.y - lift);
    final c2 = Offset(fromPos.x + w * 0.08, fromPos.y - lift);
    return _EdgeGeometry(
      start: start,
      control1: c1,
      control2: c2,
      end: end,
      labelPoint: Offset(fromPos.x + w * 0.5, fromPos.y - lift * 0.72),
    );
  }

  final fromCenter = Offset(fromPos.x + w / 2, fromPos.y + h / 2);
  final toCenter = Offset(toPos.x + w / 2, toPos.y + h / 2);
  final delta = toCenter - fromCenter;

  Offset start;
  Offset end;
  if (delta.dx.abs() >= delta.dy.abs()) {
    if (delta.dx >= 0) {
      start = Offset(fromPos.x + w, fromCenter.dy);
      end = Offset(toPos.x, toCenter.dy);
    } else {
      start = Offset(fromPos.x, fromCenter.dy);
      end = Offset(toPos.x + w, toCenter.dy);
    }
  } else {
    if (delta.dy >= 0) {
      start = Offset(fromCenter.dx, fromPos.y + h);
      end = Offset(toCenter.dx, toPos.y);
    } else {
      start = Offset(fromCenter.dx, fromPos.y);
      end = Offset(toCenter.dx, toPos.y + h);
    }
  }

  final dist = (end - start).distance.clamp(40.0, 600.0);
  final dir = (end - start) / math.max(1.0, (end - start).distance);
  final normal = Offset(-dir.dy, dir.dx);
  final spread = (indexInPair - (totalInPair - 1) / 2.0) * 44.0 +
      (hasReverse ? 28.0 : 0.0);

  final mid = Offset.lerp(start, end, 0.5)! + normal * spread;
  final c1 = Offset.lerp(start, mid, 0.7)! + normal * (spread * 0.35);
  final c2 = Offset.lerp(end, mid, 0.7)! + normal * (spread * 0.35);
  final labelPt =
      Offset(
        0.125 * start.dx + 0.375 * c1.dx + 0.375 * c2.dx + 0.125 * end.dx,
        0.125 * start.dy + 0.375 * c1.dy + 0.375 * c2.dy + 0.125 * end.dy,
      ) +
      normal * (dist > 80 ? 0 : 12);

  return _EdgeGeometry(
    start: start,
    control1: c1,
    control2: c2,
    end: end,
    labelPoint: labelPt,
  );
}

class _StatechartGridAndEdgesPainter extends CustomPainter {
  const _StatechartGridAndEdgesPainter({
    required this.positions,
    required this.edges,
    required this.pairCounts,
    required this.pairIndex,
    required this.selectedTransition,
    required this.initialStateId,
    required this.connectingFrom,
    required this.connectingCursor,
    required this.scheme,
  });

  final Map<String, StateNodePosition> positions;
  final List<_VisualEdge> edges;
  final Map<String, int> pairCounts;
  final Map<int, int> pairIndex;
  final SelectedTransitionRef? selectedTransition;
  final String? initialStateId;
  final StateNodePosition? connectingFrom;
  final Offset? connectingCursor;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    // Grille de points discrète.
    final dotPaint = Paint()
      ..color = scheme.outlineVariant.withValues(alpha: 0.35);
    const step = 28.0;
    for (var x = step; x < size.width; x += step) {
      for (var y = step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    // Flèche d'entrée sur l'état initial.
    if (initialStateId != null && positions.containsKey(initialStateId)) {
      final pos = positions[initialStateId]!;
      final start = Offset(math.max(8, pos.x - 40), pos.y + 24);
      final end = Offset(pos.x, pos.y + 24);
      final paint = Paint()
        ..color = scheme.primary
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(start, 5, Paint()..color = scheme.primary);
      canvas.drawLine(start, end, paint);
      _drawArrowHead(canvas, start, end, scheme.primary);
    }

    // Arêtes de transitions.
    for (var i = 0; i < edges.length; i++) {
      final edge = edges[i];
      final fromPos = positions[edge.fromId];
      final toPos = positions[edge.toId];
      if (fromPos == null || toPos == null) continue;

      final geom = _computeEdgeGeometry(
        fromPos,
        toPos,
        isSelf: edge.fromId == edge.toId,
        indexInPair: pairIndex[i] ?? 0,
        totalInPair: pairCounts['${edge.fromId}->${edge.toId}'] ?? 1,
        hasReverse: pairCounts.containsKey('${edge.toId}->${edge.fromId}'),
      );
      final selected = selectedTransition == edge.ref;
      final color = _StatechartCanvasState._edgeColor(edge.kind, scheme);
      final paint = Paint()
        ..color = selected ? color : color.withValues(alpha: 0.72)
        ..strokeWidth = selected ? 2.6 : 1.7
        ..style = PaintingStyle.stroke;

      final path = Path()
        ..moveTo(geom.start.dx, geom.start.dy)
        ..cubicTo(
          geom.control1.dx,
          geom.control1.dy,
          geom.control2.dx,
          geom.control2.dy,
          geom.end.dx,
          geom.end.dy,
        );
      canvas.drawPath(path, paint);
      _drawArrowHead(canvas, geom.control2, geom.end, paint.color);
    }

    // Ligne en cours de création par glisser-déposer.
    if (connectingFrom != null && connectingCursor != null) {
      final start = Offset(
        connectingFrom!.x + StatechartCanvas.nodeWidth,
        connectingFrom!.y + StatechartCanvas.nodeHeight / 2,
      );
      final paint = Paint()
        ..color = scheme.primary
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke;
      canvas.drawLine(start, connectingCursor!, paint);
      _drawArrowHead(canvas, start, connectingCursor!, scheme.primary);
    }
  }

  void _drawArrowHead(Canvas canvas, Offset from, Offset tip, Color color) {
    final angle = math.atan2(tip.dy - from.dy, tip.dx - from.dx);
    const arrowLen = 9.0;
    const spread = 0.45;
    final p1 = Offset(
      tip.dx - arrowLen * math.cos(angle - spread),
      tip.dy - arrowLen * math.sin(angle - spread),
    );
    final p2 = Offset(
      tip.dx - arrowLen * math.cos(angle + spread),
      tip.dy - arrowLen * math.sin(angle + spread),
    );
    final head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _StatechartGridAndEdgesPainter oldDelegate) =>
      true;
}

class _NodeChip extends StatelessWidget {
  const _NodeChip({
    required this.label,
    required this.color,
    this.filled = false,
  });

  final String label;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
    decoration: BoxDecoration(
      color: filled ? color : color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w600,
        color: filled ? Colors.white : color,
      ),
    ),
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 11)),
    ],
  );
}
