/// Minimap interactive flottante (coin bas-droite) du Plan interactif du SI :
/// affiche l'ensemble des boîtes en miniature ainsi que le cadre temps réel du
/// viewport et permet de cliquer/glisser pour naviguer rapidement
/// ([PlanMinimapOverlay]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Élément simplifié peint dans la minimap.
@immutable
class PlanMinimapBox {
  /// Crée une boîte miniature.
  const PlanMinimapBox({
    required this.rect,
    required this.color,
    required this.isPivot,
    required this.isSelected,
    required this.isDimmed,
  });

  /// Rectangle dans les coordonnées scène.
  final Rect rect;

  /// Couleur d'accent de la boîte.
  final Color color;

  /// Vrai si le nœud est un pivot Ego-Graph.
  final bool isPivot;

  /// Vrai si le nœud est actuellement sélectionné.
  final bool isSelected;

  /// Vrai si le nœud est atténué (mode Surligner / hors parcours).
  final bool isDimmed;
}

/// Overlay minimap repliable et cliquable/glissable.
class PlanMinimapOverlay extends StatelessWidget {
  /// Crée la minimap interactive.
  const PlanMinimapOverlay({
    required this.canvasSize,
    required this.boxes,
    required this.viewportSize,
    required this.transformationController,
    required this.isExpanded,
    required this.onToggleExpanded,
    super.key,
  });

  /// Taille totale de la scène.
  final Size canvasSize;

  /// Boîtes visibles du layout.
  final List<PlanMinimapBox> boxes;

  /// Taille courante du viewport du canevas.
  final Size? viewportSize;

  /// Contrôleur de caméra partagé avec `InteractiveViewer`.
  final TransformationController transformationController;

  /// Indique si la minimap est dépliée.
  final bool isExpanded;

  /// Bascule l'affichage déplié / compact de la minimap.
  final VoidCallback onToggleExpanded;

  static const double _mapWidth = 204.0;
  static const double _mapHeight = 128.0;
  static const double _pad = 8.0;

  void _panToLocalPosition(Offset localPos) {
    final vp = viewportSize;
    if (vp == null || vp.isEmpty) return;
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;

    final innerW = _mapWidth - _pad * 2;
    final innerH = _mapHeight - _pad * 2;
    final fitScale = math.min(
      innerW / canvasSize.width,
      innerH / canvasSize.height,
    );
    final drawnW = canvasSize.width * fitScale;
    final drawnH = canvasSize.height * fitScale;
    final offsetX = _pad + (innerW - drawnW) / 2.0;
    final offsetY = _pad + (innerH - drawnH) / 2.0;

    final sceneX = ((localPos.dx - offsetX) / fitScale).clamp(
      0.0,
      canvasSize.width,
    );
    final sceneY = ((localPos.dy - offsetY) / fitScale).clamp(
      0.0,
      canvasSize.height,
    );

    final currentScale = transformationController.value
        .getMaxScaleOnAxis()
        .clamp(0.25, 2.80);
    final newTx = vp.width / 2.0 - sceneX * currentScale;
    final newTy = vp.height / 2.0 - sceneY * currentScale;
    transformationController.value =
        Matrix4.diagonal3Values(currentScale, currentScale, currentScale)
          ..setTranslationRaw(newTx, newTy, 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (!isExpanded) {
      return Tooltip(
        message: 'Afficher la minimap de navigation',
        child: Material(
          color: colors.surfaceContainerHigh.withValues(alpha: 0.92),
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: InkWell(
            key: const ValueKey('plan-minimap-toggle-btn'),
            borderRadius: BorderRadius.circular(10),
            onTap: onToggleExpanded,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.map_outlined, size: 15, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Minimap',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      key: const ValueKey('plan-minimap-overlay'),
      color: colors.surfaceContainerHigh.withValues(alpha: 0.94),
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: _mapWidth,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 4, 2),
              child: Row(
                children: [
                  Icon(Icons.map_outlined, size: 13, color: colors.primary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Minimap',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  InkWell(
                    key: const ValueKey('plan-minimap-toggle-btn'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: onToggleExpanded,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          GestureDetector(
            onTapDown: (d) => _panToLocalPosition(d.localPosition),
            onPanUpdate: (d) => _panToLocalPosition(d.localPosition),
            child: SizedBox(
              width: _mapWidth,
              height: _mapHeight,
              child: ValueListenableBuilder<Matrix4>(
                valueListenable: transformationController,
                builder: (context, matrix, _) {
                  Rect? vpScene;
                  final vp = viewportSize;
                  if (vp != null && !vp.isEmpty) {
                    final tl = transformationController.toScene(Offset.zero);
                    final br = transformationController.toScene(
                      Offset(vp.width, vp.height),
                    );
                    vpScene = Rect.fromPoints(tl, br);
                  }
                  return CustomPaint(
                    painter: _PlanMinimapPainter(
                      canvasSize: canvasSize,
                      boxes: boxes,
                      viewportSceneRect: vpScene,
                      colors: colors,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanMinimapPainter extends CustomPainter {
  const _PlanMinimapPainter({
    required this.canvasSize,
    required this.boxes,
    required this.viewportSceneRect,
    required this.colors,
  });

  final Size canvasSize;
  final List<PlanMinimapBox> boxes;
  final Rect? viewportSceneRect;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;
    const pad = 8.0;
    final innerW = size.width - pad * 2;
    final innerH = size.height - pad * 2;
    final fitScale = math.min(
      innerW / canvasSize.width,
      innerH / canvasSize.height,
    );
    final drawnW = canvasSize.width * fitScale;
    final drawnH = canvasSize.height * fitScale;
    final offsetX = pad + (innerW - drawnW) / 2.0;
    final offsetY = pad + (innerH - drawnH) / 2.0;

    Rect mapRect(Rect r) => Rect.fromLTWH(
      offsetX + r.left * fitScale,
      offsetY + r.top * fitScale,
      math.max(2.0, r.width * fitScale),
      math.max(2.0, r.height * fitScale),
    );

    // Boîtes
    for (final box in boxes) {
      final mr = mapRect(box.rect);
      final paint = Paint()
        ..color = box.isPivot
            ? colors.primary
            : box.color.withValues(alpha: box.isDimmed ? 0.18 : 0.45)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(mr, const Radius.circular(1.5)),
        paint,
      );
      if (box.isSelected || box.isPivot) {
        final border = Paint()
          ..color = colors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        canvas.drawRRect(
          RRect.fromRectAndRadius(mr, const Radius.circular(1.5)),
          border,
        );
      }
    }

    // Cadre viewport temps réel
    if (viewportSceneRect != null) {
      final vr = mapRect(viewportSceneRect!).intersect(Offset.zero & size);
      if (!vr.isEmpty) {
        canvas.drawRect(
          vr,
          Paint()
            ..color = colors.primary.withValues(alpha: 0.12)
            ..style = PaintingStyle.fill,
        );
        canvas.drawRect(
          vr,
          Paint()
            ..color = colors.primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PlanMinimapPainter oldDelegate) =>
      oldDelegate.canvasSize != canvasSize ||
      oldDelegate.boxes != boxes ||
      oldDelegate.viewportSceneRect != viewportSceneRect ||
      oldDelegate.colors != colors;
}
