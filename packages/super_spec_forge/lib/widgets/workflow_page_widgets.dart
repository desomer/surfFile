/// Composants communs aux pages à étapes (« Clôturer », « Reste à faire ») :
/// étapes, groupes repliables, barre de répartition et messages.
library;

import 'package:material_ui/material_ui.dart';

/// Ce qui attend une décision, en ambre comme ailleurs dans l'application.
Color workflowPendingColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.amber.shade300
    : const Color(0xFF9A5B00);

/// Applique à [sliver] les marges de la page, sur toute sa largeur.
Widget workflowPage(Widget sliver, {double top = 0}) =>
    SliverPadding(padding: EdgeInsets.fromLTRB(28, top, 28, 0), sliver: sliver);

/// Groupe repliable, sous forme de sliver. Ses lignes ne sont construites qu'à
/// l'affichage : il peut en compter des centaines.
class WorkflowGroup extends StatelessWidget {
  /// Crée le groupe.
  const WorkflowGroup({
    required this.icon,
    required this.title,
    required this.expanded,
    required this.onToggle,
    required this.itemCount,
    required this.itemBuilder,
    this.headerKey,
    this.summary = '',
    this.summaryColor,
    this.trailing,
    super.key,
  });

  /// Clé de l'en-tête cliquable.
  final Key? headerKey;

  /// Pictogramme de l'en-tête.
  final IconData icon;

  /// Titre du groupe.
  final String title;

  /// État du groupe, lisible sans le déplier.
  final String summary;

  /// Couleur d'un résumé qui appelle une action.
  final Color? summaryColor;

  /// Action portant sur tout le groupe.
  final Widget? trailing;

  /// Vrai si les lignes sont affichées.
  final bool expanded;

  /// Plie ou déplie le groupe.
  final VoidCallback onToggle;

  /// Nombre de lignes.
  final int itemCount;

  /// Construit une ligne.
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SliverPadding(
      padding: const EdgeInsets.only(bottom: 12),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(10),
        ),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: _GroupHeader(
                key: headerKey,
                icon: icon,
                title: title,
                summary: summary,
                summaryColor: summaryColor,
                trailing: trailing,
                expanded: expanded,
                onToggle: onToggle,
              ),
            ),
            if (expanded)
              SliverList.builder(
                itemCount: itemCount,
                itemBuilder: (context, index) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // En retrait d'un pixel pour ne pas couvrir la bordure.
                    Divider(
                      height: 1,
                      indent: 1,
                      endIndent: 1,
                      color: colors.outlineVariant,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: itemBuilder(context, index),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Barre de répartition : une couleur par part, à l'échelle de son effectif.
class WorkflowShareBar extends StatelessWidget {
  /// Crée la barre ; les parts vides sont ignorées.
  const WorkflowShareBar(this.shares, {super.key});

  /// Couleur et effectif de chaque part.
  final List<(Color, int)> shares;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: [
            for (final (color, count) in shares)
              if (count > 0)
                Expanded(
                  flex: count,
                  child: ColoredBox(color: color),
                ),
          ],
        ),
      ),
    ),
  );
}

/// Étape du parcours, avec ce qu'il y reste à faire.
class WorkflowStepTab extends StatelessWidget {
  /// Crée l'étape.
  const WorkflowStepTab({
    required this.number,
    required this.label,
    required this.detail,
    required this.isCurrent,
    required this.isDone,
    required this.needsAttention,
    required this.onTap,
    super.key,
  });

  /// Rang affiché.
  final int number;

  /// Nom de l'étape.
  final String label;

  /// Ce qu'il y reste à faire.
  final String detail;

  /// Vrai pour l'étape affichée.
  final bool isCurrent;

  /// Vrai si l'étape est réglée.
  final bool isDone;

  /// Vrai si [detail] appelle une action.
  final bool needsAttention;

  /// `null` tant que les étapes précédentes ne sont pas réglées.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = onTap == null
        ? colors.onSurface.withValues(alpha: 0.5)
        : isCurrent
        ? colors.primary
        : colors.onSurface;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: isCurrent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 4,
              decoration: BoxDecoration(
                color: isCurrent || isDone
                    ? colors.primary
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: 4,
                    children: [
                      if (isDone)
                        Icon(Icons.check_rounded, size: 16, color: foreground),
                      Expanded(
                        child: Text(
                          '$number. $label',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: foreground,
                            fontWeight: isCurrent ? FontWeight.w700 : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: needsAttention
                          ? workflowPendingColor(context)
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// En-tête d'un groupe repliable ; son état se lit sans le déplier.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.icon,
    required this.title,
    required this.summary,
    required this.summaryColor,
    required this.expanded,
    required this.onToggle,
    this.trailing,
    super.key,
  });

  final IconData icon;
  final String title;
  final String summary;

  /// Couleur d'un résumé qui appelle une action.
  final Color? summaryColor;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const radius = Radius.circular(9);
    return Padding(
      // Laisse voir la bordure du groupe.
      padding: const EdgeInsets.all(1),
      child: Material(
        color: colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.vertical(
          top: radius,
          bottom: expanded ? Radius.zero : radius,
        ),
        child: Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    Icon(icon, size: 20, color: colors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      // Le titre garde l'essentiel de la largeur.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * 0.4,
                        ),
                        child: Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: summaryColor ?? colors.onSurfaceVariant,
                            fontWeight: summaryColor == null
                                ? null
                                : FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    if (trailing case final trailing?) ...[
                      const SizedBox(width: 12),
                      trailing,
                    ],
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Message qui tient lieu de contenu.
class WorkflowNotice extends StatelessWidget {
  /// Crée le message.
  const WorkflowNotice({
    required this.icon,
    required this.text,
    this.action,
    super.key,
  });

  /// Pictogramme du message.
  final IconData icon;

  /// Message affiché.
  final String text;

  /// Suite proposée, le cas échéant.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        spacing: 12,
        children: [
          Icon(icon, size: 20, color: colors.onSurfaceVariant),
          Expanded(child: Text(text)),
          ?action,
        ],
      ),
    );
  }
}
