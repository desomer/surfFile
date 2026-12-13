/// Action de comportement envoyant un événement à une machine à états
/// applicative ([SendStateEventAction], type JSON `sendStateEvent`).
///
/// Permet à tout composant interactif (`SuperAction`, `SuperValue`, etc.) de
/// déclencher une transition sur une machine gérée par [AppStateMachineRuntime]
/// avec un payload optionnel.
library;

import 'package:material_ui/material_ui.dart';

import '../../widgets/appearance/state_machine_scope.dart';
import '../component_behavior.dart';

/// Envoie un événement [eventType] à la machine à états [machineId].
@immutable
class SendStateEventAction extends BehaviorAction {
  /// Crée une action d'envoi d'événement vers une machine à états.
  SendStateEventAction({
    required String machineId,
    required String eventType,
    Map<String, Object?> payload = const <String, Object?>{},
  }) : machineId = machineId.trim(),
       eventType = eventType.trim(),
       payload = Map<String, Object?>.unmodifiable(payload);

  /// Identifiant de la machine cible dans `Appearance.stateMachines`.
  final String machineId;

  /// Nom de l'événement à expédier (ex. `SUBMIT_LOGIN`, `CANCEL_TRANSITION`).
  final String eventType;

  /// Données optionnelles jointes à l'événement.
  final Map<String, Object?> payload;

  /// Valide la configuration de l'action.
  void validate() {
    if (machineId.isEmpty) {
      throw const FormatException(
        'machineId est requis pour l’action sendStateEvent.',
      );
    }
    if (eventType.isEmpty) {
      throw const FormatException(
        'eventType est requis pour l’action sendStateEvent.',
      );
    }
  }

  @override
  String get type => 'sendStateEvent';

  @override
  String get label => 'Envoyer un événement d’état';

  @override
  String get description => '$machineId ← $eventType';

  @override
  IconData get icon => Icons.account_tree_outlined;

  @override
  Future<void> execute(BuildContext context) async {
    final runtime = AppStateMachineScope.maybeReadOf(context);
    if (runtime == null) return;
    runtime.send(
      machineId,
      eventType,
      payload: payload,
      origin: 'Action sendStateEvent ($eventType)',
    );
  }

  @override
  Future<void> executeWithData(
    BuildContext context,
    BehaviorExecutionData data,
  ) async {
    final runtime = AppStateMachineScope.maybeReadOf(context);
    if (runtime == null) return;
    final mergedPayload = <String, Object?>{
      if (data.data.isNotEmpty) ...data.data,
      ...payload,
    };
    runtime.send(
      machineId,
      eventType,
      payload: mergedPayload,
      origin:
          'Composant "${data.componentId}" (${data.event.name} → sendStateEvent)',
    );
  }

  /// Copie immuable.
  SendStateEventAction copyWith({
    String? machineId,
    String? eventType,
    Map<String, Object?>? payload,
  }) => SendStateEventAction(
    machineId: machineId ?? this.machineId,
    eventType: eventType ?? this.eventType,
    payload: payload ?? this.payload,
  );

  @override
  Map<String, Object?> toJson() {
    validate();
    return <String, Object?>{
      'type': type,
      'machineId': machineId,
      'eventType': eventType,
      if (payload.isNotEmpty) 'payload': payload,
    };
  }

  /// Sérialisation compacte JSON.
  Map<String, Object?> toCompactJson() => toJson();

  /// Décode depuis JSON.
  factory SendStateEventAction.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    final action = SendStateEventAction(
      machineId: (json['machineId'] as String?) ?? '',
      eventType: (json['eventType'] ?? json['event'] ?? '') as String,
      payload: rawPayload is Map
          ? Map<String, Object?>.from(rawPayload)
          : const <String, Object?>{},
    );
    action.validate();
    return action;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SendStateEventAction &&
          other.machineId == machineId &&
          other.eventType == eventType &&
          other.payload.length == payload.length &&
          payload.entries.every((e) => other.payload[e.key] == e.value);

  @override
  int get hashCode => Object.hash(
    machineId,
    eventType,
    Object.hashAllUnordered(<int>[
      for (final e in payload.entries) Object.hash(e.key, e.value),
    ]),
  );
}
