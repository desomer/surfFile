/// Passerelle entre l'historique d'affichage du Plan interactif, tenu par
/// `ArchitecturePlanView`, et les boutons Annuler / Rétablir de la barre
/// supérieure de SpecForge ([PlanHistoryController]).
library;

import 'package:flutter/foundation.dart';

/// Expose l'état et les commandes de l'historique du Plan actuellement affiché.
class PlanHistoryController extends ChangeNotifier {
  Object? _owner;
  VoidCallback? _onUndo;
  VoidCallback? _onRedo;
  bool _canUndo = false;
  bool _canRedo = false;

  /// Vrai si une étape peut être annulée.
  bool get canUndo => _canUndo;

  /// Vrai si une étape annulée peut être rétablie.
  bool get canRedo => _canRedo;

  /// Revient à l'étape précédente du Plan.
  void undo() => _onUndo?.call();

  /// Rétablit l'étape annulée du Plan.
  void redo() => _onRedo?.call();

  /// Branche la vue [owner], dont l'historique est vide. Ne notifie pas : la
  /// vue s'attache pendant la construction de la page.
  void attach(
    Object owner, {
    required VoidCallback onUndo,
    required VoidCallback onRedo,
  }) {
    _owner = owner;
    _onUndo = onUndo;
    _onRedo = onRedo;
    _canUndo = false;
    _canRedo = false;
  }

  /// Débranche [owner], sauf si une autre vue a déjà pris sa place.
  void detach(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _onUndo = null;
    _onRedo = null;
    _canUndo = false;
    _canRedo = false;
  }

  /// Met à jour la disponibilité des commandes depuis la vue [owner].
  void update(Object owner, {required bool canUndo, required bool canRedo}) {
    if (!identical(_owner, owner)) return;
    if (canUndo == _canUndo && canRedo == _canRedo) return;
    _canUndo = canUndo;
    _canRedo = canRedo;
    notifyListeners();
  }
}
