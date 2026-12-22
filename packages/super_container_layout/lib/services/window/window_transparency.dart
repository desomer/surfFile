/// Gestionnaire multi-plateforme de la transparence et des effets de fenêtre ([WindowTransparency]).
///
/// Encapsule `flutter_acrylic` sur VM/Desktop pour appliquer les effets natifs
/// (`mica`, `acrylic`, `aero`, `transparent`, etc.) et reste neutre sur Web/WASM.
library;

import 'package:flutter/services.dart';
import 'package:flutter_acrylic/window_effect.dart' show WindowEffect;

import 'window_transparency_io.dart'
    if (dart.library.js_interop) 'window_transparency_web.dart';

/// Utilitaire statique appliquant l'effet de transparence et l'opacité de fenêtre via `flutter_acrylic`.
class WindowTransparency {
  static const channel = MethodChannel('super_container_layout/window_transparency');

  static Future<void> apply(
    double opacity, {
    WindowEffect effect = WindowEffect.transparent,
    bool dark = false,
  }) => applyPlatformWindowTransparency(
    channel,
    opacity,
    effect: effect,
    dark: dark,
  );

  /// Effets de flutter_acrylic disponibles sur la plateforme courante.
  static bool isSupported(WindowEffect effect) =>
      isPlatformWindowEffectSupported(effect);

  static String label(WindowEffect effect) => switch (effect) {
    WindowEffect.disabled => 'Désactivé (fond par défaut)',
    WindowEffect.solid => 'Couleur unie',
    WindowEffect.transparent => 'Transparent',
    WindowEffect.aero => 'Aero (flou Windows 7)',
    WindowEffect.acrylic => 'Acrylique (Windows 10 1803+)',
    WindowEffect.mica => 'Mica (Windows 11)',
    WindowEffect.tabbed => 'Mica à onglets (Windows 11 22523+)',
    WindowEffect.titlebar => 'Barre de titre (macOS)',
    WindowEffect.selection => 'Sélection (macOS)',
    WindowEffect.menu => 'Menu (macOS)',
    WindowEffect.popover => 'Popover (macOS)',
    WindowEffect.sidebar => 'Barre latérale (macOS)',
    WindowEffect.headerView => 'En-tête (macOS)',
    WindowEffect.sheet => 'Feuille (macOS)',
    WindowEffect.windowBackground => 'Fond de fenêtre (macOS)',
    WindowEffect.hudWindow => 'HUD (macOS)',
    WindowEffect.fullScreenUI => 'Plein écran (macOS)',
    WindowEffect.toolTip => 'Info-bulle (macOS)',
    WindowEffect.contentBackground => 'Fond de contenu (macOS)',
    WindowEffect.underWindowBackground => 'Sous la fenêtre (macOS)',
    WindowEffect.underPageBackground => 'Sous la page (macOS)',
  };
}
