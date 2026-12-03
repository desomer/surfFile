/// Contrôleur réactif et persistant des réglages de visibilité par page et par
/// profil métier ([SpecForgePageVisibilityController]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/spec_forge_page_visibility.dart';
import '../models/spec_forge_prism.dart';

/// Gère les surcharges utilisateur de visibilité des notions par page et par
/// profil ([SpecForgeProfileKey]), persistées en JSON via `SharedPreferences`.
class SpecForgePageVisibilityController
    extends ValueNotifier<SpecForgePageVisibilityOverrides> {
  /// Crée le contrôleur avec des surcharges initiales optionnelles.
  SpecForgePageVisibilityController({
    SpecForgePageVisibilityOverrides? initialOverrides,
    this.storageKey = defaultStorageKey,
    this.persist = true,
  }) : _hasExplicitInitial = initialOverrides != null,
       super(initialOverrides ?? SpecForgePageVisibilityOverrides.empty);

  /// Clé `SharedPreferences` par défaut.
  static const String defaultStorageKey =
      'super_spec_forge.prism.page_visibility';

  /// Clé `SharedPreferences` utilisée pour persister les surcharges.
  final String? storageKey;

  /// Active la lecture et l'écriture dans `SharedPreferences`.
  final bool persist;

  final bool _hasExplicitInitial;
  bool _dirty = false;
  bool _disposed = false;
  bool _isSaving = false;
  SpecForgePageVisibilityOverrides? _pendingSave;

  /// Charge les surcharges persistées depuis `SharedPreferences`.
  Future<void> load() async {
    if (!persist || storageKey == null || storageKey!.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed || _dirty || _hasExplicitInitial) return;
      final raw = prefs.getString(storageKey!);
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return;
      final parsed = SpecForgePageVisibilityOverrides.fromJson(decoded);
      if (parsed != value) {
        value = parsed;
      }
    } catch (_) {
      // Environnements de test ou JSON corrompu : on conserve les défauts.
    }
  }

  /// Retourne la visibilité effective de [notionId] sur [descriptor] pour [prism].
  bool isVisible(
    SpecForgePageVisibilityDescriptor descriptor,
    String notionId,
    SpecForgePrism prism,
  ) => value.isVisible(
    descriptor,
    notionId,
    SpecForgeProfileKey.fromPrism(prism),
  );

  /// Retourne la visibilité effective de [notionId] sur [descriptor] pour [profile].
  bool isVisibleForProfile(
    SpecForgePageVisibilityDescriptor descriptor,
    String notionId,
    SpecForgeProfileKey profile,
  ) => value.isVisible(descriptor, notionId, profile);

  /// Modifie la visibilité de [notionId] pour [profile] sur [descriptor] et persiste.
  void setNotionVisible({
    required SpecForgePageVisibilityDescriptor descriptor,
    required SpecForgeProfileKey profile,
    required String notionId,
    required bool visible,
  }) {
    final next = value.withOverride(
      descriptor: descriptor,
      profile: profile,
      notionId: notionId,
      visible: visible,
    );
    _apply(next);
  }

  /// Réinitialise toutes les notions d'un [profile] sur [pageId] à leurs défauts.
  void resetProfile(String pageId, SpecForgeProfileKey profile) {
    _apply(value.resetProfile(pageId, profile));
  }

  /// Réinitialise toutes les notions de tous les profils sur [pageId].
  void resetPage(String pageId) {
    _apply(value.resetPage(pageId));
  }

  void _apply(SpecForgePageVisibilityOverrides next) {
    _dirty = true;
    if (value == next) return;
    value = next;
    _scheduleSave(next);
  }

  void _scheduleSave(SpecForgePageVisibilityOverrides overrides) {
    if (!persist || storageKey == null || storageKey!.isEmpty) return;
    _pendingSave = overrides;
    if (_isSaving) return;
    _isSaving = true;
    unawaited(_drainSaveQueue());
  }

  Future<void> _drainSaveQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      while (_pendingSave != null) {
        final next = _pendingSave!;
        _pendingSave = null;
        if (next.pages.isEmpty) {
          await prefs.remove(storageKey!);
        } else {
          await prefs.setString(storageKey!, jsonEncode(next.toJson()));
        }
      }
    } catch (_) {
      _pendingSave = null;
    } finally {
      _isSaving = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
