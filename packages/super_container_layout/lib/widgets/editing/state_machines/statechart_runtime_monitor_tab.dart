/// Onglet d'inspection en temps réel du moteur d'états applicatifs
/// ([StatechartRuntimeMonitorTab]).
///
/// Connecté directement au [AppStateMachineRuntime] et au
/// [RouteGuardCoordinator] vivants de [SuperApp] afin d'afficher :
/// - l'état courant de chaque machine (et la surbrillance directe sur le graphe) ;
/// - le statut global du mode édition/exécution et toute garde de route en attente ;
/// - les tags actifs, le `context` live, les timers `after` et acteurs `invoke` en vol ;
/// - l'envoi d'événements en direct et le journal chronologique des transitions.
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../models/state_machines/state_machine_models.dart';
import '../../../services/state_machines/app_state_machine_runtime.dart';
import '../../../services/state_machines/route_guard_coordinator.dart';
import '../../../services/state_machines/state_machine_interpreter.dart';
import 'statechart_canvas.dart';

/// Vue d'observation et de débogage temps réel du moteur d'états applicatifs.
class StatechartRuntimeMonitorTab extends StatefulWidget {
  /// Crée l'onglet d'inspection temps réel du moteur.
  const StatechartRuntimeMonitorTab({
    required this.runtime,
    this.guardCoordinator,
    this.editModeListenable,
    this.initialMachineId,
    this.onOpenEditor,
    super.key,
  });

  /// Moteur runtime vivant de l'application (`AppStateMachineScope.maybeOf`).
  final AppStateMachineRuntime? runtime;

  /// Coordinateur de gardes de navigation vivant (`AppStateMachineScope.coordinatorReadOf`).
  final RouteGuardCoordinator? guardCoordinator;

  /// État réactif du mode édition (`F12`), si disponible.
  final ValueNotifier<bool>? editModeListenable;

  /// Identifiant de machine à présélectionner.
  final String? initialMachineId;

  /// Callback basculant vers l'onglet Édition (utile si aucune machine n'existe).
  final VoidCallback? onOpenEditor;

  @override
  State<StatechartRuntimeMonitorTab> createState() =>
      _StatechartRuntimeMonitorTabState();
}

class _StatechartRuntimeMonitorTabState
    extends State<StatechartRuntimeMonitorTab> {
  final TextEditingController _customEventCtrl = TextEditingController();
  String? _selectedMachineId;

  @override
  void initState() {
    super.initState();
    _selectedMachineId = widget.initialMachineId;
  }

  @override
  void dispose() {
    _customEventCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final runtime = widget.runtime;
    final scheme = Theme.of(context).colorScheme;
    if (runtime == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.sensors_off_outlined,
                size: 46,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 10),
              const Text(
                'Aucun moteur runtime d’états détecté dans cet arbre.',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'Montez l’application dans SuperApp pour observer l’état en direct, '
                'ou utilisez l’onglet Édition et son Simulateur intégré.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
              ),
              if (widget.onOpenEditor != null) ...[
                const SizedBox(height: 14),
                FilledButton.tonalIcon(
                  onPressed: widget.onOpenEditor,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Aller à l’onglet Édition'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final listenables = <Listenable>[
      runtime,
      if (widget.guardCoordinator != null) widget.guardCoordinator!,
      if (widget.editModeListenable != null) widget.editModeListenable!,
    ];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final machines = runtime.catalog.machines;
        final isEditing = widget.editModeListenable?.value ?? false;
        final coordinator = widget.guardCoordinator;

        if (machines.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.monitor_heart_outlined,
                    size: 48,
                    color: scheme.primary,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Aucune machine à états active dans le moteur',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Créez une machine dans l’onglet Édition et cliquez sur Enregistrer '
                    'pour la voir s’exécuter ici en temps réel.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (widget.onOpenEditor != null) ...[
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      key: const ValueKey('runtime-monitor-goto-editor'),
                      onPressed: widget.onOpenEditor,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Ouvrir l’onglet Édition'),
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        final selectedId =
            (_selectedMachineId != null &&
                machines.containsKey(_selectedMachineId))
            ? _selectedMachineId!
            : machines.keys.first;
        final selectedConfig = machines[selectedId]!;
        final interpreter = runtime.interpreterFor(selectedId);
        final snapshot = interpreter?.snapshot;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Bandeau d'état global du moteur & des gardes de route.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isEditing
                    ? Colors.amber.withValues(alpha: 0.14)
                    : Colors.green.withValues(alpha: 0.10),
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isEditing
                            ? Icons.pause_circle_outline
                            : Icons.sensors_rounded,
                        size: 18,
                        color: isEditing
                            ? Colors.amber.shade900
                            : Colors.green.shade700,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isEditing
                            ? 'Mode édition (F12) actif — gardes et effets de bord UI en pause'
                            : 'Moteur en exécution (live) — ${machines.length} machine(s) active(s)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isEditing
                              ? Colors.amber.shade900
                              : Colors.green.shade800,
                        ),
                      ),
                    ],
                  ),
                  if (coordinator != null && coordinator.isPendingNavigation)
                    Chip(
                      avatar: const Icon(Icons.shield_outlined, size: 14),
                      label: Text(
                        'Garde en attente → ${coordinator.pendingTargetPath ?? ''}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      deleteIcon: const Icon(Icons.cancel_outlined, size: 15),
                      onDeleted: coordinator.cancelPendingNavigation,
                      visualDensity: VisualDensity.compact,
                      backgroundColor: Colors.purple.withValues(alpha: 0.14),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('runtime-monitor-reset-all'),
                    onPressed: runtime.resetAll,
                    icon: const Icon(Icons.restart_alt, size: 15),
                    label: const Text(
                      'Tout réinitialiser',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ),

            // Corps principal : Liste des machines | Graphe live | Inspecteur live.
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Colonne gauche : liste de toutes les machines actives.
                  Container(
                    width: 240,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      border: Border(
                        right: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                    child: ListView(
                      padding: const EdgeInsets.all(10),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, left: 4),
                          child: Text(
                            'Machines actives (${machines.length})',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        for (final entry in machines.entries)
                          _buildMachineSummaryTile(
                            context,
                            machine: entry.value,
                            snapshot: runtime.snapshotFor(entry.key),
                            selected: entry.key == selectedId,
                            onTap: () =>
                                setState(() => _selectedMachineId = entry.key),
                            onReset: () => runtime.reset(entry.key),
                          ),
                      ],
                    ),
                  ),

                  // Zone centrale : graphe en lecture seule avec état réel surligné.
                  Expanded(
                    child: StatechartCanvas(
                      machine: selectedConfig,
                      selectedStateId: null,
                      selectedTransition: null,
                      activeSimulatorStates:
                          snapshot?.activeStates ?? const <String>{},
                      diagnostics: const [],
                      readOnly: true,
                      onSelectMachine: () {},
                      onSelectState: (_) {},
                      onSelectTransition: (_) {},
                      onMoveState: (_, _) {},
                      onConnectStates: (_, _) {},
                      onAddState: (_) {},
                      onAutoLayout: () {},
                    ),
                  ),

                  // Panneau droit : inspecteur temps réel + commandes live.
                  if (interpreter != null && snapshot != null)
                    _buildLiveDetailsPane(
                      context,
                      machine: selectedConfig,
                      interpreter: interpreter,
                      snapshot: snapshot,
                      runtime: runtime,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMachineSummaryTile(
    BuildContext context, {
    required StateMachineConfig machine,
    required StateMachineSnapshot? snapshot,
    required bool selected,
    required VoidCallback onTap,
    required VoidCallback onReset,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final leafLabel = snapshot == null || snapshot.leafStates.isEmpty
        ? '—'
        : snapshot.leafStates.join(', ');
    final statusColor = snapshot == null
        ? scheme.outline
        : snapshot.isTransient
        ? Colors.amber.shade800
        : snapshot.isFinal
        ? Colors.teal
        : Colors.green.shade700;

    return Card(
      key: ValueKey('runtime-machine-card-${machine.id}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      machine.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Réinitialiser ${machine.id}',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 24,
                      minHeight: 24,
                    ),
                    iconSize: 15,
                    icon: const Icon(Icons.restart_alt),
                    onPressed: onReset,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  leafLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
              if (snapshot != null && snapshot.tags.isNotEmpty) ...[
                const SizedBox(height: 5),
                Wrap(
                  spacing: 4,
                  runSpacing: 3,
                  children: [
                    for (final tag in snapshot.tags.take(3))
                      Text(
                        '#$tag',
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveDetailsPane(
    BuildContext context, {
    required StateMachineConfig machine,
    required StateMachineInterpreter interpreter,
    required StateMachineSnapshot snapshot,
    required AppStateMachineRuntime runtime,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final availableEvents = interpreter.availableEvents;
    final contextJson = const JsonEncoder.withIndent('  ').convert(
      snapshot.context,
    );

    return Container(
      width: 360,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(left: BorderSide(color: scheme.outlineVariant)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            children: [
              const Icon(Icons.monitor_heart_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${machine.name} (${machine.id})',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // État(s) actif(s) et tags.
          Text(
            'État courant',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final state in snapshot.leafStates)
                Chip(
                  key: ValueKey('runtime-active-state-$state'),
                  label: Text(
                    state,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: Colors.green.withValues(alpha: 0.16),
                  side: BorderSide(color: Colors.green.shade600),
                ),
              if (snapshot.isTransient)
                Chip(
                  avatar: const Icon(Icons.hourglass_top, size: 13),
                  label: Text(
                    snapshot.blockingMessage ?? 'Transitoire',
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: Colors.amber.withValues(alpha: 0.18),
                ),
            ],
          ),
          if (snapshot.tags.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final tag in snapshot.tags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '#$tag',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
          ],

          const Divider(height: 22),

          // Envoi d'événements en direct dans le vrai runtime.
          Text(
            'Envoyer un événement (runtime live)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          if (availableEvents.isEmpty)
            Text(
              'Aucun événement manuel disponible dans cet état.',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ev in availableEvents)
                  FilledButton.tonal(
                    key: ValueKey('runtime-send-event-$ev'),
                    onPressed: () => runtime.send(
                      machine.id,
                      ev,
                      origin: 'Panneau F4 · État du moteur (manuel)',
                    ),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                    ),
                    child: Text(ev, style: const TextStyle(fontSize: 11.5)),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customEventCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Autre événement…',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  style: const TextStyle(fontSize: 11.5),
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) {
                      runtime.send(
                        machine.id,
                        v.trim(),
                        origin: 'Panneau F4 · État du moteur (manuel)',
                      );
                      _customEventCtrl.clear();
                    }
                  },
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton(
                onPressed: () {
                  final ev = _customEventCtrl.text.trim();
                  if (ev.isNotEmpty) {
                    runtime.send(
                      machine.id,
                      ev,
                      origin: 'Panneau F4 · État du moteur (manuel)',
                    );
                    _customEventCtrl.clear();
                  }
                },
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Envoyer', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),

          if (snapshot.activeInvocations.isNotEmpty) ...[
            const Divider(height: 22),
            Text(
              'Acteurs asynchrones en vol (${snapshot.activeInvocations.length})',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            for (final inv in snapshot.activeInvocations)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    const Icon(Icons.bolt, size: 14),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${inv.src} (#${inv.token})',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          interpreter.resolveInvocation(token: inv.token),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: Colors.green.shade700,
                      ),
                      child: const Text('onDone', style: TextStyle(fontSize: 10.5)),
                    ),
                    const SizedBox(width: 4),
                    OutlinedButton(
                      onPressed: () =>
                          interpreter.rejectInvocation(token: inv.token),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: scheme.error,
                      ),
                      child: const Text('onError', style: TextStyle(fontSize: 10.5)),
                    ),
                  ],
                ),
              ),
          ],

          if (snapshot.activeTimers.isNotEmpty) ...[
            const Divider(height: 22),
            Text(
              'Timers actifs (${snapshot.activeTimers.length})',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final timer in snapshot.activeTimers)
                  OutlinedButton.icon(
                    onPressed: () => interpreter.triggerTimerNow(
                      statePath: timer.statePath,
                      delayMs: timer.delayMs,
                    ),
                    icon: const Icon(Icons.timer_outlined, size: 14),
                    label: Text(
                      'Expirer ${timer.delayMs}ms',
                      style: const TextStyle(fontSize: 11),
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ],

          const Divider(height: 22),

          // Contexte live JSON.
          Text(
            'Contexte live',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              snapshot.context.isEmpty ? '{}' : contextJson,
              style: const TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 11,
              ),
            ),
          ),

          const Divider(height: 22),

          // Historique des transitions réelles.
          Text(
            'Historique réel (${snapshot.history.length})',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          if (snapshot.history.isEmpty)
            Text(
              'Aucune transition déclenchée depuis le démarrage.',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            )
          else
            for (final rec in snapshot.history.reversed.take(25))
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      rec.accepted
                          ? Icons.check_circle_outline
                          : Icons.block_outlined,
                      size: 13,
                      color: rec.accepted
                          ? Colors.green.shade700
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        rec.accepted
                            ? '${rec.fromStates.join(',')} --${rec.eventType}--> ${rec.toStates.join(',')}'
                            : '${rec.eventType} : ${rec.note ?? 'ignoré'}',
                        style: TextStyle(
                          fontSize: 11,
                          color: rec.accepted
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
