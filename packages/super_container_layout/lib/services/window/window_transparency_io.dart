/// Implémentation VM/Desktop de la transparence de fenêtre via `flutter_acrylic`.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart';
import 'package:material_ui/material_ui.dart';

Future<void>? _initialization;

/// Applique l'effet natif et l'opacité sur la fenêtre OS.
Future<void> applyPlatformWindowTransparency(
  MethodChannel channel,
  double opacity, {
  WindowEffect effect = WindowEffect.transparent,
  bool dark = false,
}) async {
  if (!Platform.isWindows) return;
  _initialization ??= Window.initialize();
  await _initialization;
  await Window.setEffect(
    effect: isPlatformWindowEffectSupported(effect)
        ? effect
        : WindowEffect.transparent,
    color: Colors.transparent,
    dark: dark,
  );
  await channel.invokeMethod<void>('setOpacity', {'opacity': opacity});
}

/// Indique si [effect] est pris en charge sur la plateforme Desktop courante.
bool isPlatformWindowEffectSupported(WindowEffect effect) => switch (effect) {
  WindowEffect.disabled ||
  WindowEffect.solid ||
  WindowEffect.transparent => Platform.isWindows || Platform.isLinux,
  WindowEffect.aero ||
  WindowEffect.acrylic ||
  WindowEffect.mica ||
  WindowEffect.tabbed => Platform.isWindows,
  _ => Platform.isMacOS,
};
