/// Style « verre » commun à toutes les pages ([SpecForgeGlass]) : cartes et
/// panneaux translucides posés sur un fond teinté ([SpecForgeGlassBackdrop]).
///
/// Aucun flou n'est calculé (`BackdropFilter`) : le fond est déjà un dégradé
/// doux, le flouter ne changerait rien à l'écran et ralentirait les longues
/// listes de cartes.
library;

import 'package:material_ui/material_ui.dart';

/// Couleurs, arrondis et décorations du style « verre ».
abstract final class SpecForgeGlass {
  /// Arrondi des cartes et des panneaux.
  static const double radius = 14;

  /// Arrondi des encarts placés dans une carte.
  static const double innerRadius = 10;

  /// [radius], appliqué aux quatre coins.
  static const BorderRadius borderRadius = BorderRadius.all(
    Radius.circular(radius),
  );

  static bool _isDark(ColorScheme colors) =>
      colors.brightness == Brightness.dark;

  /// Fond translucide d'une carte ; [hovered] l'éclaircit.
  static Color fill(ColorScheme colors, {bool hovered = false}) =>
      _isDark(colors)
      ? Colors.white.withValues(alpha: hovered ? 0.09 : 0.05)
      : Colors.white.withValues(alpha: hovered ? 0.95 : 0.7);

  /// Filet clair qui dessine le bord du verre.
  static Color border(ColorScheme colors) => _isDark(colors)
      ? Colors.white.withValues(alpha: 0.13)
      : colors.outlineVariant.withValues(alpha: 0.85);

  /// [color] lisible sur le verre : en thème sombre, une teinte foncée est
  /// éclaircie ; en thème clair, elle est rendue telle quelle.
  static Color tone(Color color, ColorScheme colors) {
    if (!_isDark(colors)) return color;
    final hsl = HSLColor.fromColor(color);
    return hsl.lightness >= 0.7 ? color : hsl.withLightness(0.7).toColor();
  }

  /// Décoration d'un panneau ou d'un encart ([innerRadius]).
  static BoxDecoration panel(ColorScheme colors, {double radius = SpecForgeGlass.radius}) =>
      BoxDecoration(
        color: fill(colors),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border(colors)),
      );

  /// Thème des [Card] de l'application.
  static CardThemeData cardTheme(ColorScheme colors) => CardThemeData(
    elevation: 0,
    color: fill(colors),
    shadowColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: borderRadius,
      side: BorderSide(color: border(colors)),
    ),
  );

  /// Forme d'une fenêtre : le filet la détache de la page assombrie.
  static ShapeBorder dialogShape(ColorScheme colors, {double radius = 20}) =>
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: border(colors)),
      );

  /// Thème des fenêtres, dont le fond reste opaque pour masquer la page.
  static DialogThemeData dialogTheme(ColorScheme colors) => DialogThemeData(
    backgroundColor: colors.surface,
    shape: dialogShape(colors),
    insetPadding: const EdgeInsets.all(20),
    constraints: const BoxConstraints(maxWidth: 1440),
  );
}

/// Fond de l'application : deux halos discrets, à la teinte de l'étape
/// affichée ([accent]), que les cartes translucides laissent deviner.
class SpecForgeGlassBackdrop extends StatelessWidget {
  /// Crée le fond derrière [child], qui doit être transparent.
  const SpecForgeGlassBackdrop({required this.child, this.accent, super.key});

  /// Teinte de l'étape ; celle du thème si elle est absente.
  final Color? accent;

  /// Contenu affiché par-dessus.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final strength = colors.brightness == Brightness.dark ? 0.16 : 0.13;
    BoxDecoration halo(Color tint, Alignment center, double alpha) =>
        BoxDecoration(
          gradient: RadialGradient(
            center: center,
            radius: 1.1,
            colors: [
              tint.withValues(alpha: alpha),
              tint.withValues(alpha: 0),
            ],
          ),
        );
    return ColoredBox(
      color: colors.surface,
      child: DecoratedBox(
        decoration: halo(
          accent ?? colors.primary,
          const Alignment(-0.5, -1.1),
          strength,
        ),
        child: DecoratedBox(
          decoration: halo(
            colors.tertiary,
            const Alignment(1, 1.1),
            strength * 0.7,
          ),
          child: child,
        ),
      ),
    );
  }
}
