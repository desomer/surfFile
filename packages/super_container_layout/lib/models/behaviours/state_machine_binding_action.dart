/// Action de comportement réactive liant l'état visuel d'un composant
/// (`invisible`, `readOnly`, `disabled`) à l'état courant ou à une étiquette
/// (`tag`) d'une machine à états applicative ([StateMachineBindingAction],
/// type JSON `bindMachineState`).
///
/// Permet de dériver déclarativement l'UI depuis la machine à états (ex.
/// verrouiller un formulaire pendant `submitting_credentials` ou afficher un
/// indicateur de chargement lorsque le tag `loading` est actif) sans jamais
/// muter l'[Appearance].
library;

import 'package:material_ui/material_ui.dart';

import '../../services/state_machines/state_machine_interpreter.dart';
import '../component_behavior.dart';

/// Condition évaluée sur la machine à états cible.
enum StateMachineMatchMode {
  /// Vrai si la machine est dans l'état [StateMachineBindingAction.matchValue].
  state('state', 'État actif'),

  /// Vrai si au moins un état actif porte le tag [StateMachineBindingAction.matchValue].
  tag('tag', 'Tag actif'),

  /// Vrai si la machine est actuellement dans un état transitoire.
  transient('transient', 'État transitoire');

  /// Construit un mode de correspondance.
  const StateMachineMatchMode(this.jsonName, this.label);

  /// Nom JSON canonique.
  final String jsonName;

  /// Libellé français.
  final String label;

  /// Décode depuis JSON.
  static StateMachineMatchMode fromJson(Object? raw) {
    if (raw == null) return StateMachineMatchMode.state;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in StateMachineMatchMode.values) {
        if (value.jsonName == norm || value.name.toLowerCase() == norm) {
          return value;
        }
      }
    }
    throw FormatException('Mode de correspondance d’état invalide : $raw.');
  }
}

/// Lie l'état `invisible`, `readOnly` ou `disabled` d'un composant à une machine à états.
@immutable
class StateMachineBindingAction extends BehaviorAction {
  /// Crée une liaison réactive vers une machine à états.
  StateMachineBindingAction({
    required this.state,
    required String machineId,
    this.matchMode = StateMachineMatchMode.state,
    String matchValue = '',
    this.invert = false,
    this.maintainSize = false,
  }) : machineId = machineId.trim(),
       matchValue = matchValue.trim();

  /// État UI appliqué au composant lorsque la condition est vérifiée.
  final BehaviorBoundState state;

  /// Identifiant de la machine observée dans `Appearance.stateMachines`.
  final String machineId;

  /// Critère observé (`state`, `tag` ou `transient`).
  final StateMachineMatchMode matchMode;

  /// Chemin d'état ou nom de tag attendu (ignoré si [matchMode] vaut `transient`).
  final String matchValue;

  /// Inverse le résultat booléen de la condition (ex. visible uniquement quand dans cet état).
  final bool invert;

  /// Conserve l'encombrement lorsque [state] vaut [BehaviorBoundState.invisible].
  final bool maintainSize;

  /// Valide la configuration de l'action.
  void validate() {
    if (machineId.isEmpty) {
      throw const FormatException(
        'machineId est requis pour l’action bindMachineState.',
      );
    }
    if (matchMode != StateMachineMatchMode.transient && matchValue.isEmpty) {
      throw const FormatException(
        'matchValue est requis pour bindMachineState en mode state ou tag.',
      );
    }
  }

  /// Évalue la liaison contre un [StateMachineSnapshot] courant.
  bool matchesSnapshot(StateMachineSnapshot? snapshot) {
    if (snapshot == null) return false;
    final raw = switch (matchMode) {
      StateMachineMatchMode.state => snapshot.matches(matchValue),
      StateMachineMatchMode.tag => snapshot.hasTag(matchValue),
      StateMachineMatchMode.transient => snapshot.isTransient,
    };
    return invert ? !raw : raw;
  }

  @override
  String get type => 'bindMachineState';

  @override
  String get label => 'Lier l’état à une machine (${state.label.toLowerCase()})';

  @override
  String get description {
    final target = switch (matchMode) {
      StateMachineMatchMode.state => '$machineId == $matchValue',
      StateMachineMatchMode.tag => '$machineId has tag "$matchValue"',
      StateMachineMatchMode.transient => '$machineId transitoire',
    };
    final prefix = invert ? 'si NON ' : 'si ';
    return '${state.label} ← $prefix$target';
  }

  @override
  IconData get icon => Icons.account_tree_outlined;

  /// Sans effet impératif : observé réactivement par `ComponentStateBehavior`.
  @override
  Future<void> execute(BuildContext context) async {}

  /// Copie immuable.
  StateMachineBindingAction copyWith({
    BehaviorBoundState? state,
    String? machineId,
    StateMachineMatchMode? matchMode,
    String? matchValue,
    bool? invert,
    bool? maintainSize,
  }) => StateMachineBindingAction(
    state: state ?? this.state,
    machineId: machineId ?? this.machineId,
    matchMode: matchMode ?? this.matchMode,
    matchValue: matchValue ?? this.matchValue,
    invert: invert ?? this.invert,
    maintainSize: maintainSize ?? this.maintainSize,
  );

  @override
  Map<String, Object?> toJson() {
    validate();
    return <String, Object?>{
      'type': type,
      'state': state.name,
      'machineId': machineId,
      if (matchMode != StateMachineMatchMode.state)
        'matchMode': matchMode.jsonName,
      if (matchValue.isNotEmpty) 'matchValue': matchValue,
      if (invert) 'invert': invert,
      if (maintainSize && state == BehaviorBoundState.invisible)
        'maintainSize': maintainSize,
    };
  }

  /// Sérialisation compacte JSON.
  Map<String, Object?> toCompactJson() => toJson();

  /// Décode depuis JSON.
  factory StateMachineBindingAction.fromJson(Map<String, dynamic> json) {
    final stateName = json['state'];
    final state = BehaviorBoundState.values
        .where((c) => c.name == stateName)
        .firstOrNull;
    if (state == null) {
      throw FormatException('État de comportement invalide : $stateName');
    }
    final action = StateMachineBindingAction(
      state: state,
      machineId: (json['machineId'] as String?) ?? '',
      matchMode: StateMachineMatchMode.fromJson(json['matchMode']),
      matchValue: (json['matchValue'] ?? json['statePath'] ?? json['tag'] ?? '')
          as String,
      invert: json['invert'] == true,
      maintainSize: json['maintainSize'] == true,
    );
    action.validate();
    return action;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateMachineBindingAction &&
          other.state == state &&
          other.machineId == machineId &&
          other.matchMode == matchMode &&
          other.matchValue == matchValue &&
          other.invert == invert &&
          other.maintainSize == maintainSize;

  @override
  int get hashCode =>
      Object.hash(state, machineId, matchMode, matchValue, invert, maintainSize);
}
