/// Préférence locale choisissant le menu affiché par `super_spec_forge`
/// ([SpecForgeMenuMode], [SpecForgeMenuModeController]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Menu principal affiché à gauche de l'application.
enum SpecForgeMenuMode {
  /// Menu historique : onglets Spec, Design, Build, Test et Run.
  classic('classic'),

  /// Nouveau menu : rubriques suivant la vie du projet.
  lifecycle('lifecycle');

  const SpecForgeMenuMode(this.id);

  /// Identifiant stable persisté en préférences locales.
  final String id;

  /// Indique si le nouveau menu est actif.
  bool get isLifecycle => this == SpecForgeMenuMode.lifecycle;

  /// Résout un mode depuis son [id], avec repli sur [lifecycle].
  static SpecForgeMenuMode fromId(String? id) =>
      id == classic.id ? classic : lifecycle;
}

/// Contrôleur réactif et persistant du menu affiché
/// ([SpecForgeMenuMode.lifecycle] par défaut).
class SpecForgeMenuModeController extends ValueNotifier<SpecForgeMenuMode> {
  /// Crée le contrôleur ; [persist] active `SharedPreferences`.
  SpecForgeMenuModeController({
    SpecForgeMenuMode initialMode = SpecForgeMenuMode.lifecycle,
    this.persist = true,
  }) : super(initialMode);

  /// Clé `SharedPreferences` de la préférence.
  static const String storageKey = 'super_spec_forge.menu_mode';

  /// Active la lecture et l'écriture dans `SharedPreferences`.
  final bool persist;

  /// Clé `SharedPreferences` des dernières pages ouvertes.
  static const String recentPagesKey = 'super_spec_forge.menu_recent_pages';

  /// Nombre de pages récentes conservées.
  static const int maxRecentPages = 4;

  List<String> _recentPageIds = const <String>[];

  /// Identifiants des dernières pages ouvertes, la plus récente en tête.
  List<String> get recentPageIds => _recentPageIds;

  /// Mémorise l'ouverture de la page [id].
  void recordPage(String id) {
    if (_recentPageIds.firstOrNull == id) return;
    _recentPageIds = List<String>.unmodifiable(
      <String>[
        id,
        ..._recentPageIds.where((other) => other != id),
      ].take(maxRecentPages),
    );
    notifyListeners();
    if (persist) unawaited(_save());
  }

  bool _dirty = false;
  bool _disposed = false;

  /// Charge la préférence, sauf si l'utilisateur a déjà changé de menu.
  Future<void> load() async {
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      if (_recentPageIds.isEmpty) {
        _recentPageIds = List<String>.unmodifiable(
          prefs.getStringList(recentPagesKey) ?? const <String>[],
        );
        notifyListeners();
      }
      if (_dirty) return;
      final stored = prefs.getString(storageKey);
      if (stored != null) value = SpecForgeMenuMode.fromId(stored);
    } catch (_) {
      // Stockage indisponible : on conserve le menu courant.
    }
  }

  /// Affiche le menu [mode] et mémorise ce choix.
  void setMode(SpecForgeMenuMode mode) {
    _dirty = true;
    if (value == mode) return;
    value = mode;
    if (persist) unawaited(_save());
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Relit la valeur courante : la dernière bascule l'emporte toujours.
      await prefs.setString(storageKey, value.id);
      await prefs.setStringList(recentPagesKey, _recentPageIds);
    } catch (_) {
      // Stockage indisponible : le choix reste valable pour la session.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
