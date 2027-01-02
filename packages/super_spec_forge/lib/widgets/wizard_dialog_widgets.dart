/// Cadre et composants des fenêtres guidées ([WizardDialog]) : bandeau qui pose
/// une question, étapes, pied de page et éléments de bilan.
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_glass.dart';

/// Fenêtre guidée : bandeau en dégradé, contenu, puis [footer].
class WizardDialog extends StatelessWidget {
  /// Crée la fenêtre.
  const WizardDialog({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onClose,
    required this.bodyBuilder,
    required this.footer,
    this.steps = const [],
    this.closeKey,
    this.closeTooltip = 'Fermer',
    this.maxWidth = 1120,
    this.maxHeight = 780,
    this.fillHeight = true,
    super.key,
  });

  /// Pictogramme du bandeau.
  final IconData icon;

  /// Question posée à l'utilisateur.
  final String title;

  /// Objet de la fenêtre.
  final String subtitle;

  /// Ferme la fenêtre ; `null` pendant un traitement.
  final VoidCallback? onClose;

  /// Clé du bouton de fermeture.
  final Key? closeKey;

  /// Ce que fait la fermeture.
  final String closeTooltip;

  /// Étapes du parcours, le plus souvent des [WizardStepTab].
  final List<Widget> steps;

  /// Construit le contenu ; `wide` est vrai si un panneau latéral y tient.
  final Widget Function(BuildContext context, bool wide) bodyBuilder;

  /// Pied de page, le plus souvent un [WizardFooter].
  final Widget footer;

  /// Largeur maximale.
  final double maxWidth;

  /// Hauteur maximale.
  final double maxHeight;

  /// Faux pour s'ajuster à la hauteur du contenu.
  final bool fillHeight;

  @override
  Widget build(BuildContext context) => Dialog(
    clipBehavior: Clip.antiAlias,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: SpecForgeGlass.dialogShape(
      Theme.of(context).colorScheme,
      radius: 24,
    ),
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WizardBanner(
              icon: icon,
              title: title,
              subtitle: subtitle,
              steps: steps,
              trailing: IconButton(
                key: closeKey,
                tooltip: closeTooltip,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ),
            Flexible(
              fit: fillHeight ? FlexFit.tight : FlexFit.loose,
              child: bodyBuilder(context, constraints.maxWidth >= 840),
            ),
            footer,
          ],
        ),
      ),
    ),
  );
}

/// Bandeau en dégradé : pictogramme, question, précision et étapes.
class WizardBanner extends StatelessWidget {
  /// Crée le bandeau.
  const WizardBanner({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.steps = const [],
    this.trailing,
    super.key,
  });

  /// Pictogramme.
  final IconData icon;

  /// Question posée à l'utilisateur.
  final String title;

  /// Objet de la fenêtre ou de la page.
  final String subtitle;

  /// Étapes du parcours.
  final List<Widget> steps;

  /// Élément placé à droite, le plus souvent la fermeture.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.primaryContainer, colors.tertiaryContainer],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                WizardIconBadge(
                  icon: icon,
                  background: colors.primary,
                  foreground: colors.onPrimary,
                  size: 44,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
            if (steps.isNotEmpty) ...[
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Row(
                  spacing: 10,
                  children: [for (final step in steps) Expanded(child: step)],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pied de page : ce qui est choisi ou ce qui bloque, puis les actions.
class WizardFooter extends StatelessWidget {
  /// Crée le pied de page.
  const WizardFooter({
    required this.message,
    required this.actions,
    this.error,
    this.messageKey,
    this.errorKey,
    super.key,
  });

  /// Résumé du choix en cours.
  final String message;

  /// Erreur affichée à la place de [message].
  final String? error;

  /// Clé du résumé.
  final Key? messageKey;

  /// Clé de l'erreur.
  final Key? errorKey;

  /// Boutons, le principal en dernier.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = error != null
        ? Row(
            key: errorKey,
            spacing: 8,
            children: [
              Icon(Icons.error_outline_rounded, size: 18, color: colors.error),
              Expanded(
                child: Text(error!, style: TextStyle(color: colors.error)),
              ),
            ],
          )
        : Text(
            message,
            key: messageKey,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: LayoutBuilder(
          builder: (context, constraints) =>
              constraints.maxWidth < (actions.length > 2 ? 860 : 400)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    if (error != null || message.isNotEmpty) status,
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: actions,
                    ),
                  ],
                )
              : Row(
                  spacing: 8,
                  children: [
                    Expanded(child: status),
                    // Au-delà de deux, les boutons passent à la ligne au besoin.
                    if (actions.length > 2)
                      Expanded(
                        flex: 3,
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 8,
                          children: actions,
                        ),
                      )
                    else
                      ...actions,
                  ],
                ),
        ),
      ),
    );
  }
}

/// Contenu centré, à largeur de lecture.
class WizardReadingColumn extends StatelessWidget {
  /// Crée le composant.
  const WizardReadingColumn({required this.children, super.key});

  /// Éléments empilés.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(28),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// Pictogramme sur un carré arrondi.
class WizardIconBadge extends StatelessWidget {
  /// Crée le composant.
  const WizardIconBadge({
    required this.icon,
    required this.background,
    required this.foreground,
    this.size = 40,
    super.key,
  });

  /// Pictogramme.
  final IconData icon;

  /// Couleur du carré.
  final Color background;

  /// Couleur du pictogramme.
  final Color foreground;

  /// Côté du carré.
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    child: Icon(icon, color: foreground, size: size * 0.52),
  );
}

/// Étape affichée dans le bandeau d'une [WizardDialog].
class WizardStepTab extends StatelessWidget {
  /// Crée le composant.
  const WizardStepTab({
    required this.number,
    required this.label,
    required this.isCurrent,
    required this.isDone,
    required this.onTap,
    super.key,
  });

  /// Rang affiché.
  final int number;

  /// Nom de l'étape.
  final String label;

  /// Vrai pour l'étape affichée.
  final bool isCurrent;

  /// Vrai si l'étape est passée.
  final bool isDone;

  /// Ouvre l'étape ; `null` si elle n'est pas encore accessible.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reached = isCurrent || isDone;
    final foreground = colors.onPrimaryContainer.withValues(
      alpha: reached ? 1 : 0.65,
    );
    return Semantics(
      button: true,
      selected: isCurrent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                height: 4,
                decoration: BoxDecoration(
                  color: reached
                      ? colors.primary
                      : colors.onPrimaryContainer.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (isDone) ...[
                    Icon(Icons.check_rounded, size: 16, color: foreground),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      isDone ? label : '$number. $label',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: foreground,
                        fontWeight: isCurrent
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chiffre clé d'un bilan.
class WizardMetric extends StatelessWidget {
  /// Crée le composant.
  const WizardMetric({
    required this.value,
    required this.label,
    required this.color,
    super.key,
  });

  /// Valeur mise en avant.
  final int value;

  /// Ce qui est compté.
  final String label;

  /// Couleur du chiffre et de son fond.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

/// Phrase qui rassure sur les effets d'une action.
class WizardAssurance extends StatelessWidget {
  /// Crée le composant.
  const WizardAssurance({required this.icon, required this.text, super.key});

  /// Pictogramme.
  final IconData icon;

  /// Phrase affichée.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Message centré lorsqu'il n'y a rien à montrer.
class WizardEmptyState extends StatelessWidget {
  /// Crée le composant.
  const WizardEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
  });

  /// Pictogramme.
  final IconData icon;

  /// Titre du message.
  final String title;

  /// Explication ou suite possible.
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            WizardIconBadge(
              icon: icon,
              background: colors.surfaceContainerHighest,
              foreground: colors.onSurfaceVariant,
              size: 56,
            ),
            const SizedBox(height: 14),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cartes de même hauteur par ligne, sur autant de colonnes que la place permet.
class WizardCardGrid extends StatelessWidget {
  /// Crée la grille.
  const WizardCardGrid({
    required this.minCardWidth,
    required this.children,
    this.maxColumns = 2,
    super.key,
  });

  static const double _gap = 12;

  /// Largeur minimale d'une carte.
  final double minCardWidth;

  /// Nombre maximal de colonnes.
  final int maxColumns;

  /// Cartes, le plus souvent des [WizardCard].
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = ((constraints.maxWidth + _gap) / (minCardWidth + _gap))
          .floor()
          .clamp(1, maxColumns);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _gap,
        children: [
          for (var start = 0; start < children.length; start += columns)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [
                  for (var i = start; i < start + columns; i++)
                    Expanded(
                      child: i < children.length
                          ? children[i]
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

/// Carte cliquable, mise en avant lorsqu'elle est choisie.
class WizardCard extends StatelessWidget {
  /// Crée la carte.
  const WizardCard({
    required this.onTap,
    required this.child,
    this.isSelected = false,
    super.key,
  });

  /// Action du clic ; `null` si la carte est inactive.
  final VoidCallback? onTap;

  /// Vrai pour la carte choisie.
  final bool isSelected;

  /// Contenu.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: isSelected
          ? colors.primaryContainer.withValues(alpha: 0.35)
          : SpecForgeGlass.fill(colors),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: SpecForgeGlass.borderRadius,
        side: BorderSide(
          color: isSelected ? colors.primary : SpecForgeGlass.border(colors),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      ),
    );
  }
}

/// Panneau latéral « Votre sélection » : chiffres clés, puis éléments choisis.
class WizardSelectionPanel extends StatelessWidget {
  /// Crée le panneau ; il est vide tant que [children] l'est.
  const WizardSelectionPanel({
    required this.emptyMessage,
    required this.metrics,
    required this.children,
    super.key,
  });

  /// Comment commencer la sélection.
  final String emptyMessage;

  /// Chiffres clés, côte à côte ; la liste peut être vide.
  final List<Widget> metrics;

  /// Éléments choisis.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      width: 300,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(left: BorderSide(color: colors.outlineVariant)),
      ),
      child: children.isEmpty
          ? WizardEmptyState(
              icon: Icons.touch_app_outlined,
              title: 'Votre sélection',
              message: emptyMessage,
            )
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Text(
                  'Votre sélection',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                if (metrics.isNotEmpty) ...[
                  Row(
                    spacing: 10,
                    children: [
                      for (final metric in metrics) Expanded(child: metric),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                ...children,
              ],
            ),
    );
  }
}
