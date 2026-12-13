/// Orchestrateur runtime applicatif des machines à états ([AppStateMachineRuntime]).
///
/// Maintient un [StateMachineInterpreter] vivant par machine déclarée dans
/// `Appearance.stateMachines`, notifie de manière granulaire par `machineId`
/// (`listenableFor`), évalue les gardes connectées aux repositories/composants/JS
/// et exécute les actions runtime (`navigate`, `setComponentState`,
/// `setComponentVisibility`, `emitEvent`, `showMessage`, `sendTo`).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/state_machines/state_machine_models.dart';
import '../behaviors/behavior_runtime_state_controller.dart';
import '../behaviors/component_runtime_value_registry.dart';
import '../diagnostics/debug_entry.dart';
import '../events/super_event_bus.dart';
import '../pages/editor_page_router.dart';
import '../repositories/json_repository_store.dart';
import 'state_machine_interpreter.dart';

/// Contrôleur centralisé des machines à états exécutées dans `SuperApp`.
class AppStateMachineRuntime extends ChangeNotifier {
  /// Crée le runtime applicatif des machines à états.
  AppStateMachineRuntime({
    this.repositoryStore,
    this.behaviorRuntimeState,
    this.eventBus,
    this.pageRouting,
    this.scaffoldMessengerKey,
    this.isEditMode,
  });

  /// Magasin de repositories JSON optionnel pour les gardes et actions `writeRepository`.
  final JsonRepositoryStore? repositoryStore;

  /// Contrôleur de surcharges runtime de composants (`setComponentState` / `setComponentVisibility`).
  final BehaviorRuntimeStateController? behaviorRuntimeState;

  /// Bus d'événements applicatif pour `emitEvent`.
  final SuperEventBus? eventBus;

  /// Routeur d'application pour l'action `navigate`.
  final EditorPageRouter? pageRouting;

  /// Clé de [ScaffoldMessengerState] pour l'action `showMessage`.
  final GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey;

  /// Prédicat optionnel indiquant si l'éditeur visuel est actif (neutralise les effets de bord bloquants).
  final bool Function()? isEditMode;

  final Map<String, StateMachineInterpreter> _interpreters =
      <String, StateMachineInterpreter>{};
  final Map<String, ValueNotifier<int>> _machineSignals =
      <String, ValueNotifier<int>>{};
  AppStateMachineCatalog _catalog = const AppStateMachineCatalog.empty();
  bool _disposed = false;

  /// Catalogue actuellement synchronisé.
  AppStateMachineCatalog get catalog => _catalog;

  /// Retourne un [ValueNotifier] dédié à [machineId] pour reconstruire
  /// uniquement les widgets dépendants de cette machine.
  Listenable listenableFor(String machineId) =>
      _machineSignals.putIfAbsent(machineId, () => ValueNotifier<int>(0));

  /// Retourne l'interpréteur actif de [machineId], ou `null`.
  StateMachineInterpreter? interpreterFor(String machineId) =>
      _interpreters[machineId];

  /// Retourne l'instantané courant de [machineId], ou `null`.
  StateMachineSnapshot? snapshotFor(String machineId) =>
      _interpreters[machineId]?.snapshot;

  /// Vérifie si la machine [machineId] est dans l'état [statePath].
  bool matches(String machineId, String statePath) =>
      _interpreters[machineId]?.snapshot.matches(statePath) ?? false;

  /// Vérifie si la machine [machineId] porte l'étiquette [tag].
  bool hasTag(String machineId, String tag) =>
      _interpreters[machineId]?.snapshot.hasTag(tag) ?? false;

  /// Synchronise les interpréteurs vivants avec [nextCatalog].
  void synchronizeCatalog(AppStateMachineCatalog nextCatalog) {
    if (_disposed || _catalog == nextCatalog) return;
    final previousMachines = _catalog.machines;
    _catalog = nextCatalog;

    // Supprime les machines retirées.
    for (final oldId in previousMachines.keys.toList(growable: false)) {
      if (!nextCatalog.machines.containsKey(oldId)) {
        final existing = _interpreters.remove(oldId);
        existing?.dispose();
        _bumpSignal(oldId);
      }
    }

    // Crée ou recrée uniquement les machines ajoutées ou modifiées.
    for (final entry in nextCatalog.machines.entries) {
      final id = entry.key;
      final config = entry.value;
      if (_interpreters.containsKey(id) && previousMachines[id] == config) {
        continue;
      }
      _interpreters.remove(id)?.dispose();
      final interpreter = StateMachineInterpreter(
        config,
        guardEvaluator: _evaluateGuard,
        actionExecutor: (action, ctx, ev) => _executeAction(id, action, ctx, ev),
      );
      interpreter.addListener(() => _onInterpreterChanged(id));
      _interpreters[id] = interpreter;
      _bumpSignal(id);
    }

    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Envoie un événement [eventType] à la machine [machineId] avec [origin] optionnelle.
  bool send(
    String machineId,
    String eventType, {
    Map<String, Object?> payload = const <String, Object?>{},
    String? origin,
  }) {
    final interpreter = _interpreters[machineId];
    if (interpreter == null) return false;
    return interpreter.send(eventType, payload: payload, origin: origin);
  }

  /// Efface l'historique des transitions de toutes les machines actives.
  void clearHistory() {
    for (final interpreter in _interpreters.values) {
      interpreter.clearHistory();
    }
  }

  /// Réinitialise la machine [machineId] à son état initial.
  void reset(String machineId) {
    _interpreters[machineId]?.reset();
  }

  /// Réinitialise toutes les machines actives.
  void resetAll() {
    for (final interpreter in _interpreters.values) {
      interpreter.reset();
    }
  }

  void _onInterpreterChanged(String machineId) {
    if (_disposed) return;
    _bumpSignal(machineId);
    notifyListeners();
  }

  void _bumpSignal(String machineId) {
    final signal = _machineSignals[machineId];
    if (signal != null) {
      signal.value++;
    }
  }

  bool _evaluateGuard(
    String guardRef,
    StateGuardDefinition? definition,
    Map<String, Object?> context,
    StateMachineEvent event,
  ) {
    if (definition == null) {
      return StateMachineInterpreter.evaluateGuardExpression(
        guardRef,
        context,
        event,
      );
    }
    switch (definition.kind) {
      case StateGuardKind.contextExpression:
        return StateMachineInterpreter.evaluateGuardExpression(
          definition.expression.isEmpty ? guardRef : definition.expression,
          context,
          event,
        );
      case StateGuardKind.repositoryBinding:
        final store = repositoryStore;
        if (store == null ||
            definition.repositoryId.isEmpty ||
            definition.repositoryPath.isEmpty) {
          return false;
        }
        final cached = store.peekDocument(definition.repositoryId);
        if (cached == null) return false;
        Object? resolved = cached.document;
        for (final segment in definition.repositoryPath.split('.')) {
          if (resolved is Map && resolved.containsKey(segment)) {
            resolved = resolved[segment];
          } else {
            resolved = null;
            break;
          }
        }
        if (definition.expectedValue != null) {
          return resolved == definition.expectedValue ||
              '$resolved' == '${definition.expectedValue}';
        }
        if (resolved is bool) return resolved;
        return resolved != null && resolved.toString().isNotEmpty;
      case StateGuardKind.componentValue:
        if (definition.componentId.isEmpty) return false;
        final value = ComponentRuntimeValueRegistry.instance
            .resolve(definition.componentId)
            ?.readValue();
        if (definition.expectedValue != null) {
          return value == definition.expectedValue ||
              '$value' == '${definition.expectedValue}';
        }
        return value != null && value.toString().isNotEmpty;
      case StateGuardKind.jsExpression:
        // Repli sûr sur l'évaluateur d'expression de contexte si aucun runtime JS synchrone n'est attaché.
        return StateMachineInterpreter.evaluateGuardExpression(
          definition.expression,
          context,
          event,
        );
    }
  }

  void _executeAction(
    String sourceMachineId,
    StateActionConfig action,
    Map<String, Object?> context,
    StateMachineEvent event,
  ) {
    // En mode édition, ne pas déclencher de navigation ni de verrouillage UI intempestif.
    if (isEditMode?.call() == true) return;

    switch (action.type) {
      case StateActionKind.assign:
        break;
      case StateActionKind.navigate:
        var path = (action.params['pagePath'] as String?)?.trim() ?? '';
        if (path.isEmpty) {
          path = (context['returnUrl'] as String?)?.trim() ?? '';
        }
        if (path.isNotEmpty) {
          pageRouting?.openLocation(path);
        }
      case StateActionKind.setComponentState:
        final componentId =
            (action.params['componentId'] as String?)?.trim() ?? '';
        if (componentId.isEmpty || behaviorRuntimeState == null) return;
        final disabled = action.params['disabled'];
        final readOnly = action.params['readOnly'];
        if (disabled is bool) {
          behaviorRuntimeState!.setDisabled(componentId, disabled: disabled);
        }
        if (readOnly is bool) {
          behaviorRuntimeState!.setReadOnly(componentId, readOnly: readOnly);
        }
      case StateActionKind.setComponentVisibility:
        final componentId =
            (action.params['componentId'] as String?)?.trim() ?? '';
        final visible = action.params['visible'];
        if (componentId.isEmpty ||
            visible is! bool ||
            behaviorRuntimeState == null) {
          return;
        }
        behaviorRuntimeState!.setVisibility(
          componentId,
          visible: visible,
          maintainSize: action.params['maintainSize'] == true,
        );
      case StateActionKind.emitEvent:
        final eventName = (action.params['eventName'] as String?)?.trim() ?? '';
        if (eventName.isNotEmpty && eventBus != null) {
          eventBus!.emit(
            SuperComponentEvent(
              eventId: eventName,
              componentId: sourceMachineId,
              componentType: 'stateMachine',
              trigger: event.type,
              data: <String, Object?>{
                'machineId': sourceMachineId,
                'event': event.type,
                'context': context,
              },
            ),
          );
        }
      case StateActionKind.showMessage:
        final message = (action.params['message'] as String?)?.trim() ?? '';
        if (message.isNotEmpty) {
          scaffoldMessengerKey?.currentState?.showSnackBar(
            SnackBar(content: Text(message)),
          );
        }
      case StateActionKind.writeRepository:
        final store = repositoryStore;
        final repoId = (action.params['repositoryId'] as String?)?.trim() ?? '';
        final path = (action.params['path'] as String?)?.trim() ?? '';
        if (store != null && repoId.isNotEmpty && path.isNotEmpty) {
          unawaited(
            store
                .updateValue(repoId, path, (_) => action.params['value'])
                .catchError((Object err) {
                  saveLog('[StateMachine] writeRepository error: $err', null);
                  return null;
                }),
          );
        }
      case StateActionKind.sendTo:
        final targetId = (action.params['machineId'] as String?)?.trim() ?? '';
        final targetEvent = (action.params['event'] as String?)?.trim() ?? '';
        if (targetId.isNotEmpty && targetEvent.isNotEmpty) {
          final rawPayload = action.params['payload'];
          send(
            targetId,
            targetEvent,
            payload: rawPayload is Map
                ? Map<String, Object?>.from(rawPayload)
                : const <String, Object?>{},
            origin: 'Machine "$sourceMachineId" (sendTo)',
          );
        }
      case StateActionKind.runJavaScript:
        saveLog(
          '[StateMachine:$sourceMachineId] Action JS planifiée : ${action.summary}',
          null,
        );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final interpreter in _interpreters.values) {
      interpreter.dispose();
    }
    _interpreters.clear();
    for (final signal in _machineSignals.values) {
      signal.dispose();
    }
    _machineSignals.clear();
    super.dispose();
  }
}
