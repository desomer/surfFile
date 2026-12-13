/// Panneau simulateur interactif pas-à-pas ([StatechartSimulatorPanel]) intégré
/// au Studio d'édition des machines à états.
///
/// Pilote un [StateMachineInterpreter] isolé : envoi d'événements valides ou
/// arbitraires (vérifiant l'ignorance sûre), résolution/rejet manuel des
/// acteurs `invoke`, déclenchement forcé des timers `after`, inspection du
/// `context` et journal chronologique des transitions.
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../services/state_machines/state_machine_interpreter.dart';

/// Panneau inférieur de simulation interactive d'un [StateMachineInterpreter].
class StatechartSimulatorPanel extends StatefulWidget {
  /// Crée le panneau simulateur.
  const StatechartSimulatorPanel({
    required this.interpreter,
    required this.onClose,
    super.key,
  });

  /// Interpréteur simulé (en mode `manualAsyncMode: true`).
  final StateMachineInterpreter interpreter;

  /// Callback de fermeture du tiroir simulateur.
  final VoidCallback onClose;

  @override
  State<StatechartSimulatorPanel> createState() =>
      _StatechartSimulatorPanelState();
}

class _StatechartSimulatorPanelState extends State<StatechartSimulatorPanel> {
  final TextEditingController _customEventCtrl = TextEditingController();

  @override
  void dispose() {
    _customEventCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.interpreter,
      builder: (context, _) {
        final snap = widget.interpreter.snapshot;
        final available = widget.interpreter.availableEvents;
        final encoder = const JsonEncoder.withIndent('  ');

        return Container(
          height: 235,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Barre d'en-tête du simulateur.
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  border: Border(
                    bottom: BorderSide(color: scheme.outlineVariant),
                  ),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          Icons.play_circle_outline,
                          size: 18,
                          color: Colors.green.shade700,
                        ),
                        const Text(
                          'Simulateur Statechart',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        for (final state in snap.leafStates)
                          Chip(
                            label: Text(
                              state,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Colors.green.withValues(
                              alpha: 0.16,
                            ),
                            side: BorderSide(color: Colors.green.shade600),
                          ),
                        if (snap.isTransient)
                          Chip(
                            avatar: const Icon(Icons.hourglass_top, size: 13),
                            label: Text(
                              snap.blockingMessage ?? 'État transitoire',
                              style: const TextStyle(fontSize: 11),
                            ),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Colors.amber.withValues(
                              alpha: 0.18,
                            ),
                          ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          key: const ValueKey('statechart-sim-reset'),
                          onPressed: widget.interpreter.reset,
                          icon: const Icon(Icons.restart_alt, size: 16),
                          label: const Text('Réinitialiser'),
                        ),
                        IconButton(
                          tooltip: 'Fermer le simulateur',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          icon: const Icon(Icons.close),
                          onPressed: widget.onClose,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Corps en 3 colonnes : Commandes (événements/invoke/after) | Contexte | Trace.
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Colonne 1 : Événements, Acteurs invoke et Timers after.
                    Expanded(
                      flex: 5,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Événements autorisés dans l’état actif',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (available.isEmpty)
                              Text(
                                'Aucun événement manuel sur cet état.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              )
                            else
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final ev in available)
                                    FilledButton.tonal(
                                      key: ValueKey('statechart-sim-event-$ev'),
                                      onPressed: () =>
                                          widget.interpreter.send(ev),
                                      style: FilledButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                      ),
                                      child: Text(
                                        ev,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                ],
                              ),
                            if (snap.activeInvocations.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                'Acteurs asynchrones en vol (invoke)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 4),
                              for (final inv in snap.activeInvocations)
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
                                        key: ValueKey(
                                          'statechart-sim-done-${inv.invokeId}',
                                        ),
                                        onPressed: () => widget.interpreter
                                            .resolveInvocation(
                                              token: inv.token,
                                            ),
                                        style: OutlinedButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          foregroundColor: Colors.green.shade700,
                                        ),
                                        child: const Text(
                                          'onDone',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      OutlinedButton(
                                        key: ValueKey(
                                          'statechart-sim-error-${inv.invokeId}',
                                        ),
                                        onPressed: () => widget.interpreter
                                            .rejectInvocation(
                                              token: inv.token,
                                            ),
                                        style: OutlinedButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          foregroundColor: scheme.error,
                                        ),
                                        child: const Text(
                                          'onError',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                            if (snap.activeTimers.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Timers actifs (after)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final t in snap.activeTimers)
                                    OutlinedButton.icon(
                                      key: ValueKey(
                                        'statechart-sim-after-${t.delayMs}',
                                      ),
                                      onPressed: () => widget.interpreter
                                          .triggerTimerNow(
                                            statePath: t.statePath,
                                            delayMs: t.delayMs,
                                          ),
                                      icon: const Icon(
                                        Icons.timer_outlined,
                                        size: 14,
                                      ),
                                      label: Text(
                                        'Expirer ${t.delayMs}ms',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _customEventCtrl,
                                    decoration: const InputDecoration(
                                      hintText:
                                          'Tester un événement quelconque…',
                                      isDense: true,
                                      border: OutlineInputBorder(),
                                    ),
                                    style: const TextStyle(fontSize: 11.5),
                                    onSubmitted: (v) {
                                      if (v.trim().isNotEmpty) {
                                        widget.interpreter.send(v.trim());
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
                                      widget.interpreter.send(ev);
                                      _customEventCtrl.clear();
                                    }
                                  },
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text(
                                    'Envoyer',
                                    style: TextStyle(fontSize: 11.5),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    VerticalDivider(width: 1, color: scheme.outlineVariant),

                    // Colonne 2 : Contexte live & Tags.
                    Expanded(
                      flex: 3,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Contexte & Tags',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            if (snap.tags.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  for (final tag in snap.tags)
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
                            const SizedBox(height: 6),
                            SelectableText(
                              snap.context.isEmpty
                                  ? '{}'
                                  : encoder.convert(snap.context),
                              style: const TextStyle(
                                fontFamily: 'JetBrains Mono',
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    VerticalDivider(width: 1, color: scheme.outlineVariant),

                    // Colonne 3 : Journal des transitions.
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                            child: Text(
                              'Historique des transitions (${snap.history.length})',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Expanded(
                            child: snap.history.isEmpty
                                ? Center(
                                    child: Text(
                                      'Aucune transition exécutée.',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    reverse: true,
                                    itemCount: snap.history.length,
                                    itemBuilder: (context, idx) {
                                      final rec =
                                          snap.history[snap.history.length -
                                              1 -
                                              idx];
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 4,
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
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
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
