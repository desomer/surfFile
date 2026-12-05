/// Système d'info-bulles stylées pour `super_spec_forge` ([SpecForgeTooltipTheme],
/// [SpecForgeTooltipDecoration], [SpecForgeTooltip], [SpecForgeTooltipCard]).
///
/// Remplace le rendu standard Flutter (gris plat en mode clair, blanc vif en
/// mode sombre, sans ombre ni largeur maximale) par une surface Desktop
/// raffinée : dégradé teinté selon la couleur seed active, ombre portée double,
/// reflet supérieur discret, barre d'accent latérale et variantes enrichies
/// (icône, titre, description et badge raccourci clavier).
library;

import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// Tonalité sémantique d'une info-bulle [SpecForgeTooltip].
enum SpecForgeTooltipTone {
  /// Accent principal dérivé de `colorScheme.primary`.
  accent,

  /// Tonalité neutre discrète.
  neutral,

  /// Confirmation / état valide (émeraude).
  success,

  /// Avertissement / attention (ambre).
  warning,

  /// Action destructive ou erreur (rouge).
  danger,
}

/// Décoration peinte sur mesure pour les info-bulles de `super_spec_forge`.
///
/// Combine une double ombre portée, un dégradé vertical teinté par la couleur
/// seed active, une bordure lumineuse fine, un reflet spéculaire supérieur et
/// une barre d'accent latérale arrondie.
@immutable
class SpecForgeTooltipDecoration extends Decoration {
  /// Crée une décoration d'info-bulle avec des couleurs explicites.
  const SpecForgeTooltipDecoration({
    required this.topColor,
    required this.bottomColor,
    required this.borderColor,
    required this.topHighlightColor,
    required this.accentTopColor,
    required this.accentBottomColor,
    required this.shadowColor,
    this.borderRadius = SpecForgeTooltipTheme.defaultBorderRadius,
    this.showAccentBar = true,
  });

  /// Construit la décoration harmonisée avec [colorScheme] (clair ou sombre).
  factory SpecForgeTooltipDecoration.fromColorScheme(
    ColorScheme colorScheme, {
    SpecForgeTooltipTone tone = SpecForgeTooltipTone.accent,
    Color? accentColor,
    double borderRadius = SpecForgeTooltipTheme.defaultBorderRadius,
    bool showAccentBar = true,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final resolvedAccent =
        accentColor ?? SpecForgeTooltipTheme.accentColorFor(colorScheme, tone);

    if (isDark) {
      final topColor = Color.alphaBlend(
        resolvedAccent.withValues(alpha: 0.14),
        colorScheme.surfaceContainerHighest,
      );
      final bottomColor = Color.alphaBlend(
        resolvedAccent.withValues(alpha: 0.06),
        colorScheme.surfaceContainerHigh,
      );
      final borderColor = Color.lerp(
        colorScheme.outlineVariant,
        resolvedAccent,
        tone == SpecForgeTooltipTone.neutral ? 0.20 : 0.45,
      )!;
      final accentBottom = Color.lerp(
        resolvedAccent,
        colorScheme.tertiary,
        tone == SpecForgeTooltipTone.accent ? 0.35 : 0.0,
      )!;
      return SpecForgeTooltipDecoration(
        topColor: topColor,
        bottomColor: bottomColor,
        borderColor: borderColor,
        topHighlightColor: Colors.white.withValues(alpha: 0.12),
        accentTopColor: resolvedAccent,
        accentBottomColor: accentBottom,
        shadowColor: Colors.black.withValues(alpha: 0.52),
        borderRadius: borderRadius,
        showAccentBar: showAccentBar,
      );
    }

    // Mode clair : carte ardoise profonde teintée par la couleur seed active
    // pour un contraste net sur les surfaces blanches et barres d'outils.
    final topColor = Color.alphaBlend(
      resolvedAccent.withValues(alpha: 0.14),
      const Color(0xFF1F2333),
    );
    final bottomColor = Color.alphaBlend(
      resolvedAccent.withValues(alpha: 0.07),
      const Color(0xFF141724),
    );
    final borderColor = Color.alphaBlend(
      resolvedAccent.withValues(
        alpha: tone == SpecForgeTooltipTone.neutral ? 0.22 : 0.38,
      ),
      const Color(0xFF343A50),
    );
    final accentTop = Color.lerp(resolvedAccent, Colors.white, 0.32)!;
    return SpecForgeTooltipDecoration(
      topColor: topColor,
      bottomColor: bottomColor,
      borderColor: borderColor,
      topHighlightColor: Colors.white.withValues(alpha: 0.15),
      accentTopColor: accentTop,
      accentBottomColor: resolvedAccent,
      shadowColor: Colors.black.withValues(alpha: 0.28),
      borderRadius: borderRadius,
      showAccentBar: showAccentBar,
    );
  }

  /// Couleur haute du dégradé de fond.
  final Color topColor;

  /// Couleur basse du dégradé de fond.
  final Color bottomColor;

  /// Couleur de la bordure externe (1 px).
  final Color borderColor;

  /// Couleur du reflet spéculaire sur le bord supérieur interne.
  final Color topHighlightColor;

  /// Couleur haute de la barre d'accent verticale gauche.
  final Color accentTopColor;

  /// Couleur basse de la barre d'accent verticale gauche.
  final Color accentBottomColor;

  /// Couleur de base des ombres portées.
  final Color shadowColor;

  /// Rayon d'arrondi des coins.
  final double borderRadius;

  /// Affiche la barre d'accent verticale sur le bord gauche.
  final bool showAccentBar;

  @override
  bool get isComplex => true;

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) {
    return Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(borderRadius)));
  }

  @override
  Decoration? lerpFrom(Decoration? a, double t) {
    if (a is SpecForgeTooltipDecoration) {
      return _lerp(a, this, t);
    }
    return super.lerpFrom(a, t);
  }

  @override
  Decoration? lerpTo(Decoration? b, double t) {
    if (b is SpecForgeTooltipDecoration) {
      return _lerp(this, b, t);
    }
    return super.lerpTo(b, t);
  }

  static SpecForgeTooltipDecoration _lerp(
    SpecForgeTooltipDecoration a,
    SpecForgeTooltipDecoration b,
    double t,
  ) {
    return SpecForgeTooltipDecoration(
      topColor: Color.lerp(a.topColor, b.topColor, t)!,
      bottomColor: Color.lerp(a.bottomColor, b.bottomColor, t)!,
      borderColor: Color.lerp(a.borderColor, b.borderColor, t)!,
      topHighlightColor: Color.lerp(
        a.topHighlightColor,
        b.topHighlightColor,
        t,
      )!,
      accentTopColor: Color.lerp(a.accentTopColor, b.accentTopColor, t)!,
      accentBottomColor: Color.lerp(
        a.accentBottomColor,
        b.accentBottomColor,
        t,
      )!,
      shadowColor: Color.lerp(a.shadowColor, b.shadowColor, t)!,
      borderRadius: lerpDouble(a.borderRadius, b.borderRadius, t)!,
      showAccentBar: t < 0.5 ? a.showAccentBar : b.showAccentBar,
    );
  }

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _SpecForgeTooltipBoxPainter(this);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SpecForgeTooltipDecoration &&
            other.topColor == topColor &&
            other.bottomColor == bottomColor &&
            other.borderColor == borderColor &&
            other.topHighlightColor == topHighlightColor &&
            other.accentTopColor == accentTopColor &&
            other.accentBottomColor == accentBottomColor &&
            other.shadowColor == shadowColor &&
            other.borderRadius == borderRadius &&
            other.showAccentBar == showAccentBar);
  }

  @override
  int get hashCode => Object.hash(
    topColor,
    bottomColor,
    borderColor,
    topHighlightColor,
    accentTopColor,
    accentBottomColor,
    shadowColor,
    borderRadius,
    showAccentBar,
  );
}

class _SpecForgeTooltipBoxPainter extends BoxPainter {
  _SpecForgeTooltipBoxPainter(this.decoration);

  final SpecForgeTooltipDecoration decoration;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;

    final rect = offset & size;
    final radius = Radius.circular(decoration.borderRadius);
    final rrect = RRect.fromRectAndRadius(rect, radius);

    // 1. Double ombre portée (ambiante + contact) pour détacher l'info-bulle.
    final ambientShadowPaint = Paint()
      ..color = decoration.shadowColor
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawRRect(rrect.shift(const Offset(0, 6)).deflate(1), ambientShadowPaint);

    final contactShadowPaint = Paint()
      ..color = decoration.shadowColor.withValues(
        alpha: (decoration.shadowColor.a * 0.72).clamp(0.0, 1.0),
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);
    canvas.drawRRect(rrect.shift(const Offset(0, 1.5)), contactShadowPaint);

    // 2. Fond en dégradé vertical subtil.
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [decoration.topColor, decoration.bottomColor],
      ).createShader(rect);
    canvas.drawRRect(rrect, fillPaint);

    // 3. Reflet supérieur spéculaire et barre d'accent latérale clippés au cadre.
    canvas.save();
    canvas.clipRRect(rrect);

    final highlightRect = Rect.fromLTWH(rect.left, rect.top + 0.5, rect.width, 1.2);
    final highlightPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          decoration.topHighlightColor.withValues(alpha: 0),
          decoration.topHighlightColor,
          decoration.topHighlightColor.withValues(alpha: 0),
        ],
        stops: const [0.05, 0.5, 0.95],
      ).createShader(highlightRect);
    canvas.drawRect(highlightRect, highlightPaint);

    if (decoration.showAccentBar && rect.height >= 16) {
      final insetV = (rect.height * 0.20).clamp(5.0, 8.0);
      final barRect = Rect.fromLTRB(
        rect.left + 5.5,
        rect.top + insetV,
        rect.left + 8.5,
        rect.bottom - insetV,
      );
      if (barRect.height >= 6.0) {
        final barPaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [decoration.accentTopColor, decoration.accentBottomColor],
          ).createShader(barRect);
        canvas.drawRRect(
          RRect.fromRectAndRadius(barRect, const Radius.circular(2)),
          barPaint,
        );
      }
    }

    canvas.restore();

    // 4. Bordure externe fine 1 px.
    final borderPaint = Paint()
      ..color = decoration.borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRRect(rrect.deflate(0.5), borderPaint);
  }
}

/// Fabrique centralisée du [TooltipThemeData] stylé de `super_spec_forge`.
abstract final class SpecForgeTooltipTheme {
  /// Rayon d'arrondi par défaut des info-bulles.
  static const double defaultBorderRadius = 10.0;

  /// Largeur maximale par défaut d'une info-bulle textuelle standard.
  static const double defaultMaxWidth = 360.0;

  /// Décalage vertical entre le centre de la cible et la marge de l'info-bulle.
  static const double defaultVerticalOffset = 18.0;

  /// Délai de survol avant apparition (évite le clignotement dans les barres).
  static const Duration defaultWaitDuration = Duration(milliseconds: 350);

  /// Délai de disparition à la sortie du pointeur.
  static const Duration defaultExitDuration = Duration(milliseconds: 100);

  /// Durée d'affichage après appui long / déclenchement manuel.
  static const Duration defaultShowDuration = Duration(seconds: 6);

  /// Couleur du texte principal d'une info-bulle pour [colorScheme].
  static Color foregroundColorFor(ColorScheme colorScheme) {
    return colorScheme.brightness == Brightness.dark
        ? colorScheme.onSurface
        : const Color(0xFFF6F8FC);
  }

  /// Couleur du texte secondaire (description) dans une carte d'info-bulle riche.
  static Color mutedForegroundColorFor(ColorScheme colorScheme) {
    return colorScheme.brightness == Brightness.dark
        ? colorScheme.onSurfaceVariant
        : const Color(0xFFC8D0E2);
  }

  /// Couleur d'accent associée à [tone] pour [colorScheme].
  static Color accentColorFor(
    ColorScheme colorScheme,
    SpecForgeTooltipTone tone,
  ) {
    final isDark = colorScheme.brightness == Brightness.dark;
    return switch (tone) {
      SpecForgeTooltipTone.accent => colorScheme.primary,
      SpecForgeTooltipTone.neutral =>
        isDark ? colorScheme.outline : const Color(0xFF94A3B8),
      SpecForgeTooltipTone.success =>
        isDark ? const Color(0xFF34D399) : const Color(0xFF10B981),
      SpecForgeTooltipTone.warning =>
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B),
      SpecForgeTooltipTone.danger => colorScheme.error,
    };
  }

  /// Construit le [TooltipThemeData] complet appliqué à toute l'application.
  static TooltipThemeData build(ColorScheme colorScheme) {
    final foreground = foregroundColorFor(colorScheme);
    return TooltipThemeData(
      decoration: SpecForgeTooltipDecoration.fromColorScheme(colorScheme),
      textStyle: TextStyle(
        color: foreground,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.38,
        letterSpacing: 0.1,
        decoration: TextDecoration.none,
      ),
      textAlign: TextAlign.start,
      padding: const EdgeInsets.fromLTRB(15, 8, 12, 8),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      constraints: const BoxConstraints(
        minHeight: 30,
        maxWidth: defaultMaxWidth,
      ),
      verticalOffset: defaultVerticalOffset,
      preferBelow: true,
      waitDuration: defaultWaitDuration,
      exitDuration: defaultExitDuration,
      showDuration: defaultShowDuration,
    );
  }

  /// Applique [build] au [ThemeData] si aucune décoration personnalisée n'est
  /// déjà définie (ou systématiquement lorsque [force] vaut `true`).
  static ThemeData applyToTheme(ThemeData theme, {bool force = false}) {
    if (!force && theme.tooltipTheme.decoration != null) {
      return theme;
    }
    return theme.copyWith(tooltipTheme: build(theme.colorScheme));
  }
}

/// Info-bulle stylée de `super_spec_forge`, compatible avec le thème global et
/// capable d'afficher une carte enrichie (icône, titre, description, raccourci).
///
/// Lorsqu'aucun élément enrichi ([title], [icon], [shortcut], [accentColor] ou
/// [tone] non par défaut) n'est fourni, le widget délègue directement à
/// [Tooltip.message] afin de préserver la compatibilité avec `find.byTooltip`.
class SpecForgeTooltip extends StatelessWidget {
  /// Crée une info-bulle stylée autour de [child].
  const SpecForgeTooltip({
    required this.child,
    this.message,
    this.title,
    this.icon,
    this.shortcut,
    this.tone = SpecForgeTooltipTone.accent,
    this.accentColor,
    this.waitDuration,
    this.showDuration,
    this.exitDuration,
    this.preferBelow,
    this.verticalOffset,
    this.maxWidth = SpecForgeTooltipTheme.defaultMaxWidth,
    this.excludeFromSemantics,
    super.key,
  });

  /// Widget déclencheur de l'info-bulle.
  final Widget child;

  /// Texte principal ou description détaillée.
  final String? message;

  /// Titre optionnel mis en gras en en-tête de la carte d'info-bulle.
  final String? title;

  /// Icône optionnelle affichée dans une pastille teintée à côté du titre.
  final IconData? icon;

  /// Raccourci clavier optionnel (ex. `Ctrl 0`, `Ctrl+Z`) affiché en touche.
  final String? shortcut;

  /// Tonalité visuelle (accent, neutre, succès, alerte, danger).
  final SpecForgeTooltipTone tone;

  /// Couleur d'accent personnalisée remplaçant celle déduite de [tone].
  final Color? accentColor;

  /// Délai de survol personnalisé.
  final Duration? waitDuration;

  /// Durée d'affichage personnalisée.
  final Duration? showDuration;

  /// Délai de masquage personnalisé.
  final Duration? exitDuration;

  /// Préférence d'affichage sous le widget.
  final bool? preferBelow;

  /// Décalage vertical personnalisé.
  final double? verticalOffset;

  /// Largeur maximale de la carte d'info-bulle.
  final double maxWidth;

  /// Exclut ou non le message de l'arbre sémantique.
  final bool? excludeFromSemantics;

  @override
  Widget build(BuildContext context) {
    final trimmedTitle = title?.trim() ?? '';
    final trimmedMessage = message?.trim() ?? '';
    final trimmedShortcut = shortcut?.trim() ?? '';

    if (trimmedTitle.isEmpty && trimmedMessage.isEmpty) {
      return child;
    }

    final isRich =
        trimmedTitle.isNotEmpty ||
        icon != null ||
        trimmedShortcut.isNotEmpty ||
        accentColor != null ||
        tone != SpecForgeTooltipTone.accent;

    if (!isRich) {
      return Tooltip(
        message: trimmedMessage,
        waitDuration: waitDuration,
        showDuration: showDuration,
        exitDuration: exitDuration,
        preferBelow: preferBelow,
        verticalOffset: verticalOffset,
        excludeFromSemantics: excludeFromSemantics,
        child: child,
      );
    }

    return Tooltip(
      waitDuration: waitDuration,
      showDuration: showDuration,
      exitDuration: exitDuration,
      preferBelow: preferBelow,
      verticalOffset: verticalOffset,
      excludeFromSemantics: excludeFromSemantics,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      constraints: const BoxConstraints(),
      decoration: const BoxDecoration(color: Colors.transparent),
      richMessage: WidgetSpan(
        child: SpecForgeTooltipCard(
          title: trimmedTitle.isEmpty ? null : trimmedTitle,
          message: trimmedMessage.isEmpty ? null : trimmedMessage,
          icon: icon,
          shortcut: trimmedShortcut.isEmpty ? null : trimmedShortcut,
          tone: tone,
          accentColor: accentColor,
          maxWidth: maxWidth,
        ),
      ),
      child: child,
    );
  }
}

/// Contenu visuel d'une info-bulle enrichie [SpecForgeTooltip].
class SpecForgeTooltipCard extends StatelessWidget {
  /// Crée une carte d'info-bulle stylée partageant la grammaire visuelle de
  /// [SpecForgeTooltipDecoration].
  const SpecForgeTooltipCard({
    this.title,
    this.message,
    this.icon,
    this.shortcut,
    this.tone = SpecForgeTooltipTone.accent,
    this.accentColor,
    this.maxWidth = SpecForgeTooltipTheme.defaultMaxWidth,
    super.key,
  });

  /// Titre optionnel affiché en tête de carte.
  final String? title;

  /// Description optionnelle affichée sous le titre (ou seule).
  final String? message;

  /// Icône optionnelle affichée dans un badge teinté.
  final IconData? icon;

  /// Libellé de raccourci clavier affiché dans une capsule de touche.
  final String? shortcut;

  /// Tonalité sémantique de la carte.
  final SpecForgeTooltipTone tone;

  /// Couleur d'accent personnalisée optionnelle.
  final Color? accentColor;

  /// Largeur maximale de la carte.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final resolvedAccent =
        accentColor ?? SpecForgeTooltipTheme.accentColorFor(colors, tone);
    final badgeForeground = isDark
        ? resolvedAccent
        : Color.lerp(resolvedAccent, Colors.white, 0.35)!;
    final foreground = SpecForgeTooltipTheme.foregroundColorFor(colors);
    final mutedForeground = SpecForgeTooltipTheme.mutedForegroundColorFor(
      colors,
    );
    final hasTitle = title != null && title!.trim().isNotEmpty;
    final hasMessage = message != null && message!.trim().isNotEmpty;
    final hasShortcut = shortcut != null && shortcut!.trim().isNotEmpty;
    final hasHeader = hasTitle || icon != null || hasShortcut;

    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: DecoratedBox(
          key: const ValueKey('spec-forge-tooltip-card'),
          decoration: SpecForgeTooltipDecoration.fromColorScheme(
            colors,
            tone: tone,
            accentColor: resolvedAccent,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 9, 13, 9),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasHeader)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (icon != null) ...[
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: resolvedAccent.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: resolvedAccent.withValues(alpha: 0.36),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(icon, size: 13.5, color: badgeForeground),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (hasTitle)
                        Flexible(
                          child: Text(
                            title!,
                            style: TextStyle(
                              color: foreground,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              letterSpacing: 0.1,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      if (hasShortcut) ...[
                        if (hasTitle || icon != null) const SizedBox(width: 10),
                        _SpecForgeShortcutKeycap(
                          label: shortcut!,
                          isDark: isDark,
                          foreground: foreground,
                        ),
                      ],
                    ],
                  ),
                if (hasMessage) ...[
                  if (hasHeader) const SizedBox(height: 5),
                  Text(
                    message!,
                    style: TextStyle(
                      color: hasTitle ? mutedForeground : foreground,
                      fontSize: 12,
                      fontWeight: hasTitle ? FontWeight.w400 : FontWeight.w500,
                      height: 1.4,
                      letterSpacing: 0.1,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SpecForgeShortcutKeycap extends StatelessWidget {
  const _SpecForgeShortcutKeycap({
    required this.label,
    required this.isDark,
    required this.foreground,
  });

  final String label;
  final bool isDark;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final bg = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.11);
    final border = isDark
        ? Colors.white.withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.22);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.25,
          height: 1.2,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}
