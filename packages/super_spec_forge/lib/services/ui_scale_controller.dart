/// Contrôleur réactif et persistant du facteur d'échelle global de l'IHM
/// de `super_spec_forge` ([SpecForgeUiScaleController]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Gère le niveau de zoom global de l'interface utilisateur (`0.5` à `2.0`).
class SpecForgeUiScaleController extends ValueNotifier<double> {
  /// Facteur d'échelle par défaut (`100 %`).
  static const double defaultScale = 1.0;

  /// Facteur d'échelle minimal autorisé (`50 %`).
  static const double minScale = 0.5;

  /// Facteur d'échelle maximal autorisé (`200 %`).
  static const double maxScale = 2.0;

  /// Pas incrémental par appui sur `Ctrl +` / `Ctrl -` (`2 %`).
  static const double scaleStep = 0.02;

  /// Clé `SharedPreferences` par défaut pour la persistance locale du zoom.
  static const String defaultStorageKey = 'super_spec_forge.ui.scale';

  /// Crée un contrôleur de zoom IHM initialisé à [initialScale] (ou [defaultScale]).
  SpecForgeUiScaleController({
    double? initialScale,
    this.storageKey = defaultStorageKey,
    this.persist = true,
  }) : _hasExplicitInitialScale = initialScale != null,
       super(normalize(initialScale ?? defaultScale));

  /// Clé `SharedPreferences` utilisée pour sauvegarder le zoom courant.
  final String? storageKey;

  /// Active la lecture et l'écriture dans `SharedPreferences`.
  final bool persist;

  final bool _hasExplicitInitialScale;
  bool _dirty = false;
  bool _disposed = false;
  bool _isSaving = false;
  double? _pendingSave;

  /// Normalise et borne [raw] dans `[minScale, maxScale]` à deux décimales près.
  static double normalize(double raw) {
    if (!raw.isFinite) return defaultScale;
    final clamped = raw.clamp(minScale, maxScale);
    return (clamped * 100).round() / 100;
  }

  /// Indique si le zoom est à sa valeur par défaut (`100 %`).
  bool get isDefault => (value - defaultScale).abs() < 0.001;

  /// Indique s'il est encore possible d'agrandir l'IHM.
  bool get canZoomIn => value < maxScale - 0.001;

  /// Indique s'il est encore possible de réduire l'IHM.
  bool get canZoomOut => value > minScale + 0.001;

  /// Pourcentage entier courant (ex. `100`, `110`, `90`).
  int get percentage => (value * 100).round();

  /// Charge la valeur persistée depuis `SharedPreferences` si aucune modification
  /// explicite n'a déjà eu lieu.
  Future<void> load() async {
    if (!persist || storageKey == null || storageKey!.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed || _dirty || _hasExplicitInitialScale) return;
      final stored = prefs.getDouble(storageKey!);
      if (stored == null) return;
      final normalized = normalize(stored);
      if ((normalized - value).abs() >= 0.001) {
        value = normalized;
      }
    } catch (_) {
      // Environnements de test ou stockage indisponible : on conserve le défaut.
    }
  }

  /// Agrandit l'IHM d'un palier (`+2 %`).
  void zoomIn() => setScale(value + scaleStep);

  /// Réduit l'IHM d'un palier (`-2 %`).
  void zoomOut() => setScale(value - scaleStep);

  /// Réinitialise la taille de l'IHM à `100 %`.
  void reset() => setScale(defaultScale);

  /// Définit explicitement le facteur d'échelle, borné et sauvegardé localement.
  void setScale(double next) {
    final normalized = normalize(next);
    _dirty = true;
    if ((value - normalized).abs() < 0.0001) return;
    value = normalized;
    _scheduleSave(normalized);
  }

  void _scheduleSave(double scale) {
    if (!persist || storageKey == null || storageKey!.isEmpty) {
      return;
    }
    _pendingSave = scale;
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
        await prefs.setDouble(storageKey!, next);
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
