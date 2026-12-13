/// Panneaux de configuration des actions de comportements connectées aux
/// machines à états applicatives ([SendStateEventSettings],
/// [StateMachineBindingSettings]) utilisés par [ComponentBehaviorWizard].
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/component_behavior.dart';
import '../../../models/state_machines/state_machine_models.dart';

/// Paramétrage de [SendStateEventAction] (choix de la machine et de l'événement).
class SendStateEventSettings extends StatelessWidget {
  /// Crée le panneau de configuration d'envoi d'événement.
  const SendStateEventSettings({
    required this.catalog,
    required this.machineId,
    required this.eventType,
    required this.onMachineChanged,
    required this.onEventChanged,
    super.key,
  });

  /// Catalogue courant des machines à états de l'application.
  final AppStateMachineCatalog catalog;

  /// Identifiant de la machine sélectionnée.
  final String machineId;

  /// Nom de l'événement à envoyer.
  final String eventType;

  /// Callback de changement de machine.
  final ValueChanged<String> onMachineChanged;

  /// Callback de changement d'événement.
  final ValueChanged<String> onEventChanged;

  @override
  Widget build(BuildContext context) {
    final machineIds = catalog.machines.keys.toList()..sort();
    final selectedMachine = catalog.machines[machineId];
    final knownEvents = selectedMachine?.collectEventNames().toList() ?? [];
    knownEvents.sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (machineIds.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Aucune machine à états définie dans l’application. '
              'Ouvrez l’éditeur d’états (F4) pour en créer une.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        DropdownButtonFormField<String>(
          initialValue: machineIds.contains(machineId) ? machineId : null,
          decoration: const InputDecoration(
            labelText: 'Machine à états cible',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            for (final id in machineIds)
              DropdownMenuItem(
                value: id,
                child: Text('${catalog.machines[id]!.name} ($id)'),
              ),
          ],
          onChanged: (value) {
            if (value != null) onMachineChanged(value);
          },
        ),
        const SizedBox(height: 10),
        TextFormField(
          key: ValueKey('send-state-event-$machineId-$eventType'),
          initialValue: eventType,
          decoration: const InputDecoration(
            labelText: 'Nom de l’événement (ex. SUBMIT_LOGIN, CANCEL)',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: onEventChanged,
        ),
        if (knownEvents.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final ev in knownEvents)
                ChoiceChip(
                  label: Text(ev, style: const TextStyle(fontSize: 11)),
                  selected: ev == eventType,
                  onSelected: (_) => onEventChanged(ev),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Paramétrage de [StateMachineBindingAction] (dérivation réactive de l'UI).
class StateMachineBindingSettings extends StatelessWidget {
  /// Crée le panneau de liaison réactive vers une machine à états.
  const StateMachineBindingSettings({
    required this.catalog,
    required this.boundState,
    required this.machineId,
    required this.matchMode,
    required this.matchValue,
    required this.invert,
    required this.maintainSize,
    required this.onBoundStateChanged,
    required this.onMachineChanged,
    required this.onMatchModeChanged,
    required this.onMatchValueChanged,
    required this.onInvertChanged,
    required this.onMaintainSizeChanged,
    super.key,
  });

  /// Catalogue courant des machines à états.
  final AppStateMachineCatalog catalog;

  /// État UI cible (`invisible`, `readOnly`, `disabled`).
  final BehaviorBoundState boundState;

  /// Machine observée.
  final String machineId;

  /// Critère observé (`state`, `tag`, `transient`).
  final StateMachineMatchMode matchMode;

  /// Valeur attendue (état ou tag).
  final String matchValue;

  /// Inversion booléenne de la condition.
  final bool invert;

  /// Maintien de l'espace en mode invisible.
  final bool maintainSize;

  final ValueChanged<BehaviorBoundState> onBoundStateChanged;
  final ValueChanged<String> onMachineChanged;
  final ValueChanged<StateMachineMatchMode> onMatchModeChanged;
  final ValueChanged<String> onMatchValueChanged;
  final ValueChanged<bool> onInvertChanged;
  final ValueChanged<bool> onMaintainSizeChanged;

  @override
  Widget build(BuildContext context) {
    final machineIds = catalog.machines.keys.toList()..sort();
    final machine = catalog.machines[machineId];
    final states = machine?.collectStatePaths().toList() ?? [];
    states.sort();
    final tags = <String>{
      if (machine != null)
        for (final node in machine.states.values) ...node.tags,
    }.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<BehaviorBoundState>(
          initialValue: boundState,
          decoration: const InputDecoration(
            labelText: 'État UI appliqué au composant',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            for (final s in BehaviorBoundState.values)
              DropdownMenuItem(value: s, child: Text(s.label)),
          ],
          onChanged: (v) {
            if (v != null) onBoundStateChanged(v);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: machineIds.contains(machineId) ? machineId : null,
          decoration: const InputDecoration(
            labelText: 'Machine à états observée',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            for (final id in machineIds)
              DropdownMenuItem(
                value: id,
                child: Text('${catalog.machines[id]!.name} ($id)'),
              ),
          ],
          onChanged: (v) {
            if (v != null) onMachineChanged(v);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<StateMachineMatchMode>(
          initialValue: matchMode,
          decoration: const InputDecoration(
            labelText: 'Condition évaluée',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: [
            for (final mode in StateMachineMatchMode.values)
              DropdownMenuItem(value: mode, child: Text(mode.label)),
          ],
          onChanged: (v) {
            if (v != null) onMatchModeChanged(v);
          },
        ),
        if (matchMode != StateMachineMatchMode.transient) ...[
          const SizedBox(height: 10),
          TextFormField(
            key: ValueKey('bind-machine-$machineId-${matchMode.name}-$matchValue'),
            initialValue: matchValue,
            decoration: InputDecoration(
              labelText: matchMode == StateMachineMatchMode.state
                  ? 'Nom de l’état (ex. submitting_credentials)'
                  : 'Nom du tag (ex. loading, blocking)',
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: onMatchValueChanged,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final suggestion in (matchMode == StateMachineMatchMode.state
                  ? states
                  : tags))
                ChoiceChip(
                  label: Text(suggestion, style: const TextStyle(fontSize: 11)),
                  selected: suggestion == matchValue,
                  onSelected: (_) => onMatchValueChanged(suggestion),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        CheckboxListTile(
          value: invert,
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Inverser la condition (NON)'),
          onChanged: (v) => onInvertChanged(v ?? false),
        ),
        if (boundState == BehaviorBoundState.invisible)
          CheckboxListTile(
            value: maintainSize,
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Conserver l’espace réservé quand invisible'),
            onChanged: (v) => onMaintainSizeChanged(v ?? false),
          ),
      ],
    );
  }
}
