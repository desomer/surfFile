/// Portée héritée ([AppStateMachineScope]) exposant le moteur runtime des
/// machines à états ([AppStateMachineRuntime]) et le coordinateur de gardes de
/// navigation ([RouteGuardCoordinator]) dans l'arbre de widgets [SuperApp].
library;

import 'package:material_ui/material_ui.dart';

import '../../services/state_machines/app_state_machine_runtime.dart';
import '../../services/state_machines/route_guard_coordinator.dart';

/// Expose [runtime] et [guardCoordinator] à l'ensemble de l'application.
class AppStateMachineScope extends InheritedWidget {
  /// Crée une portée de machines à états.
  const AppStateMachineScope({
    required this.runtime,
    this.guardCoordinator,
    required super.child,
    super.key,
  });

  /// Contrôleur runtime des machines à états applicatives.
  final AppStateMachineRuntime runtime;

  /// Coordinateur optionnel de gardes de route (`canActivate`, `canDeactivate`, `resolve`).
  final RouteGuardCoordinator? guardCoordinator;

  /// Retourne le [AppStateMachineRuntime] le plus proche (enregistre une dépendance).
  static AppStateMachineRuntime? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppStateMachineScope>()
          ?.runtime;

  /// Retourne le [AppStateMachineRuntime] sans enregistrer de dépendance
  /// (sûr dans les callbacks d'actions de comportements).
  static AppStateMachineRuntime? maybeReadOf(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<AppStateMachineScope>()
          ?.runtime;

  /// Retourne le [RouteGuardCoordinator] sans enregistrer de dépendance.
  static RouteGuardCoordinator? coordinatorReadOf(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<AppStateMachineScope>()
          ?.guardCoordinator;

  @override
  bool updateShouldNotify(AppStateMachineScope oldWidget) =>
      !identical(runtime, oldWidget.runtime) ||
      !identical(guardCoordinator, oldWidget.guardCoordinator);
}
