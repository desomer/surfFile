/// Dernières pages ouvertes, mémorisées localement
/// ([SpecForgeRecentPagesController]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contrôleur réactif des identifiants de pages récentes, la dernière en tête.
class SpecForgeRecentPagesController extends ValueNotifier<List<String>> {
  /// Crée le contrôleur ; [persist] active `SharedPreferences`.
  SpecForgeRecentPagesController({this.persist = true})
    : super(const <String>[]);

  /// Clé `SharedPreferences` des dernières pages ouvertes.
  static const String storageKey = 'super_spec_forge.menu_recent_pages';

  /// Nombre de pages récentes conservées.
  static const int maxPages = 4;

  /// Active la lecture et l'écriture dans `SharedPreferences`.
  final bool persist;

  bool _disposed = false;

  /// Mémorise l'ouverture de la page [id].
  void record(String id) {
    if (value.firstOrNull == id) return;
    value = List<String>.unmodifiable(
      <String>[id, ...value.where((other) => other != id)].take(maxPages),
    );
    if (persist) unawaited(_save());
  }

  /// Charge les pages mémorisées, sauf si une page a déjà été ouverte.
  Future<void> load() async {
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed || value.isNotEmpty) return;
      value = List<String>.unmodifiable(
        prefs.getStringList(storageKey) ?? const <String>[],
      );
    } catch (_) {
      // Stockage indisponible : la liste reste vide.
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(storageKey, value);
    } catch (_) {
      // Stockage indisponible : la liste reste valable pour la session.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
