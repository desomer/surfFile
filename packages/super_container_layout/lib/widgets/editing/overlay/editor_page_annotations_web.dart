/// Substitut Web/WASM neutre des annotations de page (mode lecture seule).
library;

import 'package:material_ui/material_ui.dart';

/// Contrôleur inactif des annotations de page sur Web/WASM.
class EditorPageAnnotationsController extends ChangeNotifier {
  /// Toujours `false` sur Web/WASM.
  bool get isCapturing => false;

  /// Toujours `false` sur Web/WASM.
  bool get hasAnnotations => false;

  /// Sans effet sur Web/WASM.
  void reset() {}
}

/// Portée d'annotations de page inactive sur Web/WASM.
class EditorPageAnnotationsScope
    extends InheritedNotifier<EditorPageAnnotationsController> {
  /// Crée une portée neutre.
  const EditorPageAnnotationsScope({
    required EditorPageAnnotationsController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// Retourne le contrôleur le plus proche ou `null`.
  static EditorPageAnnotationsController? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EditorPageAnnotationsScope>()
          ?.notifier;
}

/// Surface d'annotations transparente sur Web/WASM (rend directement [child]).
class EditorPageAnnotationSurface extends StatelessWidget {
  /// Crée la surface neutre.
  const EditorPageAnnotationSurface({
    required this.controller,
    required this.child,
    super.key,
  });

  /// Contrôleur inactif.
  final EditorPageAnnotationsController controller;

  /// Enfant affiché tel quel.
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Exclusion de capture d'annotations transparente sur Web/WASM (rend [child]).
class EditorAnnotationCaptureExclusion extends StatelessWidget {
  /// Crée le wrapper transparent.
  const EditorAnnotationCaptureExclusion({
    required this.child,
    super.key,
  });

  /// Enfant affiché tel quel.
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
