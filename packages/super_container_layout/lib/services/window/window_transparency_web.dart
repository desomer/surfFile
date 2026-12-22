/// Implémentation Web/WASM neutre de la transparence de fenêtre (aucun effet OS).
library;

import 'package:flutter/services.dart';
import 'package:flutter_acrylic/window_effect.dart' show WindowEffect;

/// Sans effet sur Web/WASM.
Future<void> applyPlatformWindowTransparency(
  MethodChannel channel,
  double opacity, {
  WindowEffect effect = WindowEffect.transparent,
  bool dark = false,
}) async {}

/// Aucun effet natif de fenêtre sur Web/WASM.
bool isPlatformWindowEffectSupported(WindowEffect effect) => false;
