/// Portée d'échelle globale de l'IHM (`Ctrl +`, `Ctrl -`, `Ctrl 0`) et
/// indicateur compact pour la barre d'application ([SpecForgeUiScaleViewport],
/// [SpecForgeUiScaleBadge]).
library;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/ui_scale_controller.dart';
import 'spec_forge_tooltip.dart';

/// Enveloppe le `Navigator` racine dans `MaterialApp.builder` afin de capter
/// les raccourcis clavier `Ctrl +`, `Ctrl -` et `Ctrl 0` partout dans
/// l'application (y compris les dialogues et champs texte) et de mettre à
/// l'échelle toute l'IHM comme dans VS Code.
class SpecForgeUiScaleViewport extends StatelessWidget {
  /// Crée le viewport de mise à l'échelle piloté par [controller].
  const SpecForgeUiScaleViewport({
    required this.controller,
    required this.child,
    super.key,
  });

  /// Contrôleur du facteur d'échelle IHM.
  final SpecForgeUiScaleController controller;

  /// Sous-arbre applicatif (typiquement le `Navigator` fourni par `MaterialApp`).
  final Widget child;

  /// Traite un [KeyEvent] et applique le zoom si `Ctrl`/`Cmd` + `+`/`-`/`0`
  /// est détecté (compatible claviers AZERTY, QWERTY et pavé numérique).
  static KeyEventResult handleKeyEvent(
    KeyEvent event, {
    required SpecForgeUiScaleController controller,
    HardwareKeyboard? keyboard,
  }) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final state = keyboard ?? HardwareKeyboard.instance;
    final hasPrimaryModifier =
        (state.isControlPressed || state.isMetaPressed) && !state.isAltPressed;
    if (!hasPrimaryModifier) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    final char = event.character;

    if (key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.numpadEqual ||
        char == '+') {
      controller.zoomIn();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract ||
        key == LogicalKeyboardKey.underscore ||
        char == '-' ||
        (!state.isShiftPressed &&
            (key == LogicalKeyboardKey.digit6 ||
                event.physicalKey == PhysicalKeyboardKey.digit6))) {
      controller.zoomOut();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.digit0 ||
        key == LogicalKeyboardKey.numpad0 ||
        char == '0' ||
        event.physicalKey == PhysicalKeyboardKey.digit0 ||
        event.physicalKey == PhysicalKeyboardKey.numpad0) {
      controller.reset();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (_, event) => handleKeyEvent(event, controller: controller),
      child: ValueListenableBuilder<double>(
        valueListenable: controller,
        child: child,
        builder: (context, scale, innerChild) {
          final mediaQuery = MediaQuery.of(context);
          return LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.maxWidth;
              final maxHeight = constraints.maxHeight;
              final hasFiniteSize =
                  maxWidth.isFinite &&
                  maxHeight.isFinite &&
                  maxWidth > 0 &&
                  maxHeight > 0;
              final effectiveScale = hasFiniteSize ? scale : 1.0;
              final isIdentity = (effectiveScale - 1.0).abs() < 0.0001;
              final scaledSize = hasFiniteSize && !isIdentity
                  ? Size(maxWidth / effectiveScale, maxHeight / effectiveScale)
                  : Size(maxWidth, maxHeight);
              final scaledMediaQuery = isIdentity
                  ? mediaQuery
                  : mediaQuery.copyWith(
                      size: scaledSize,
                      devicePixelRatio:
                          mediaQuery.devicePixelRatio * effectiveScale,
                      padding: mediaQuery.padding / effectiveScale,
                      viewPadding: mediaQuery.viewPadding / effectiveScale,
                      viewInsets: mediaQuery.viewInsets / effectiveScale,
                      systemGestureInsets:
                          mediaQuery.systemGestureInsets / effectiveScale,
                    );

              return ClipRect(
                child: _ScaledViewportBox(
                  scale: effectiveScale,
                  child: MediaQuery(
                    data: scaledMediaQuery,
                    child: innerChild!,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ScaledViewportBox extends SingleChildRenderObjectWidget {
  const _ScaledViewportBox({required this.scale, required super.child});

  final double scale;

  @override
  _RenderScaledViewportBox createRenderObject(BuildContext context) =>
      _RenderScaledViewportBox(scale);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderScaledViewportBox renderObject,
  ) {
    renderObject.scale = scale;
  }
}

class _RenderScaledViewportBox extends RenderShiftedBox {
  _RenderScaledViewportBox(this._scale) : super(null);

  double _scale;

  double get scale => _scale;
  set scale(double value) {
    if (_scale == value) return;
    _scale = value;
    markNeedsLayout();
    markNeedsPaint();
  }

  bool get _isIdentity => (_scale - 1.0).abs() < 0.0001;

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1.0);

  @override
  void performLayout() {
    final child = this.child;
    if (constraints.hasBoundedWidth && constraints.hasBoundedHeight) {
      size = constraints.biggest;
    } else if (child != null) {
      child.layout(constraints, parentUsesSize: true);
      size = constraints.constrain(
        Size(child.size.width * _scale, child.size.height * _scale),
      );
      (child.parentData! as BoxParentData).offset = Offset.zero;
      return;
    } else {
      size = constraints.smallest;
      return;
    }

    if (child != null) {
      final childConstraints = _isIdentity
          ? BoxConstraints.tight(size)
          : BoxConstraints.tight(
              Size(size.width / _scale, size.height / _scale),
            );
      child.layout(childConstraints, parentUsesSize: false);
      (child.parentData! as BoxParentData).offset = Offset.zero;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_isIdentity) {
      context.paintChild(child, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, childOffset) => context.paintChild(child, childOffset),
      oldLayer: layer is TransformLayer ? layer as TransformLayer? : null,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (!_isIdentity) {
      transform.multiply(_transform);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    if (_isIdentity) {
      return child.hitTest(result, position: position);
    }
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, transformed) =>
          child.hitTest(result, position: transformed),
    );
  }
}

/// Pilule compacte affichée dans l'AppBar lorsque le zoom IHM diffère de `100 %`.
class SpecForgeUiScaleBadge extends StatelessWidget {
  /// Crée l'indicateur connecté à [controller].
  const SpecForgeUiScaleBadge({required this.controller, super.key});

  /// Contrôleur du zoom IHM.
  final SpecForgeUiScaleController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: controller,
      builder: (context, _, _) {
        if (controller.isDefault) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        return Container(
          key: const ValueKey('spec-forge-ui-zoom-badge'),
          margin: const EdgeInsets.only(left: 4),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const ValueKey('spec-forge-ui-zoom-out-btn'),
                tooltip: 'Réduire l’interface (Ctrl -)',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 24,
                  height: 24,
                ),
                iconSize: 15,
                onPressed: controller.canZoomOut ? controller.zoomOut : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              SpecForgeTooltip(
                title: 'Réinitialiser le zoom',
                message: 'Rétablir l’échelle de l’interface à 100 %',
                icon: Icons.zoom_in_map_rounded,
                shortcut: 'Ctrl 0',
                child: InkWell(
                  key: const ValueKey('spec-forge-ui-zoom-reset-btn'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: controller.reset,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      '${controller.percentage}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('spec-forge-ui-zoom-in-btn'),
                tooltip: 'Agrandir l’interface (Ctrl +)',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 24,
                  height: 24,
                ),
                iconSize: 15,
                onPressed: controller.canZoomIn ? controller.zoomIn : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        );
      },
    );
  }
}
