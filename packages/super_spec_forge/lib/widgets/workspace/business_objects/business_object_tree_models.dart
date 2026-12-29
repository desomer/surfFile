/// Modèles d'affichage d'arbre, thème visuel des nœuds et en-tête sticky des repositories
/// d'objets métiers ([BusinessObjectTreeSelectionTarget], [RepoTreeEntry], [RepoStickyHeaderDelegate]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/business_object_spec.dart';
import '../../spec_anomaly_dialog.dart';

/// Métadonnées de sélection d'un nœud de `SuperTreeView` dans l'atelier objets métiers.
class BusinessObjectTreeSelectionTarget {
  /// Construit une cible de sélection de nœud.
  const BusinessObjectTreeSelectionTarget({
    required this.nodePath,
    required this.objectId,
    required this.relationId,
    required this.attributePath,
    required this.isRootObject,
    required this.isRelation,
    required this.isArray,
    required this.isRequired,
    required this.attrType,
    required this.totalAttributes,
    required this.estimatedMaxRows,
    required this.typeIcon,
    required this.displayType,
    this.displayName = '',
    this.businessName = '',
    this.businessType = '',
  });

  /// Chemin `nodes[...]` dans `SuperTreeView`.
  final String nodePath;

  /// Identifiant de l'objet métier propriétaire.
  final String objectId;

  /// Identifiant de la relation si le nœud représente une relation.
  final String relationId;

  /// Chemin d'IDs d'attribut depuis la racine de l'objet.
  final List<String> attributePath;

  /// Vrai s'il s'agit du nœud racine d'un objet.
  final bool isRootObject;

  /// Vrai s'il s'agit d'une relation.
  final bool isRelation;

  /// Vrai si l'attribut est un tableau.
  final bool isArray;

  /// Vrai si l'attribut/relation est requis.
  final bool isRequired;

  /// Nom du type (`BusinessAttributeType.name`).
  final String attrType;

  /// Nombre total d'attributs (pour les objets racines).
  final int totalAttributes;

  /// Nombre estimé de lignes (pour les tableaux imbriqués).
  final int? estimatedMaxRows;

  /// Type d'icône (`container`, `value`, etc.).
  final String typeIcon;

  /// Libellé de type technique affiché en mode technique.
  final String displayType;

  /// Nom technique du nœud affiché en mode technique.
  final String displayName;

  /// Libellé métier du nœud affiché hors mode technique.
  final String businessName;

  /// Libellé métier simple du type affiché hors mode technique.
  final String businessType;
}

/// Entrée de repository associée à un [BusinessObjectSpec] dans la vue arbre.
class RepoTreeEntry {
  /// Construit une entrée d'arbre pour un objet métier.
  const RepoTreeEntry({
    required this.object,
    required this.repoId,
    required this.repoAlias,
    required this.isSchemaValid,
    required this.schemaIssueCount,
    this.schemaAnomalies = const <SpecAnomalyCauseItem>[],
    required this.childNodes,
    required this.targetsByNodePath,
  });

  /// Objet métier modélisé.
  final BusinessObjectSpec object;

  /// Identifiant technique du repository dans le store local d'arbre.
  final String repoId;

  /// Alias snake_case du repository.
  final String repoAlias;

  /// Vrai si le document de seed est valide face au JSON Schema généré.
  final bool isSchemaValid;

  /// Nombre d'anomalies JSON Schema relevées.
  final int schemaIssueCount;

  /// Causes détaillées des anomalies JSON Schema lorsque [isSchemaValid] vaut `false`.
  final List<SpecAnomalyCauseItem> schemaAnomalies;

  /// Nœuds enfants affichés dans `SuperTreeView`.
  final List<Map<String, Object?>> childNodes;

  /// Index des métadonnées par `nodePath`.
  final Map<String, BusinessObjectTreeSelectionTarget> targetsByNodePath;

  /// Retourne une copie de cette entrée avec un statut de validation JSON Schema mis à jour.
  RepoTreeEntry withSchemaValidation({
    required bool isSchemaValid,
    required int schemaIssueCount,
    required List<SpecAnomalyCauseItem> schemaAnomalies,
  }) => RepoTreeEntry(
    object: object,
    repoId: repoId,
    repoAlias: repoAlias,
    isSchemaValid: isSchemaValid,
    schemaIssueCount: schemaIssueCount,
    schemaAnomalies: schemaAnomalies,
    childNodes: childNodes,
    targetsByNodePath: targetsByNodePath,
  );
}

/// Retourne l'icône et la palette associées à un nœud d'arbre [meta].
({IconData icon, Color fgColor, Color bgColor, Color borderColor})
visualForBusinessObjectNode(
  BusinessObjectTreeSelectionTarget? meta,
  ColorScheme colors,
  Brightness brightness, {
  bool showTechnicalInfo = true,
}) {
  final isDark = brightness == Brightness.dark;
  if (meta == null) {
    return (
      icon: Icons.label_outline_rounded,
      fgColor: colors.onSurfaceVariant,
      bgColor: colors.surfaceContainerHighest,
      borderColor: colors.outlineVariant,
    );
  }
  final overLimit =
      showTechnicalInfo &&
      ((meta.isRootObject &&
              meta.totalAttributes >
                  BusinessObjectSpec.maxAttributesPerObject) ||
          (meta.isArray &&
              meta.estimatedMaxRows != null &&
              meta.estimatedMaxRows! >
                  BusinessObjectSpec.maxEmbeddedArrayRows));
  if (overLimit) {
    return (
      icon: meta.isRootObject ? Icons.hub_rounded : Icons.view_list_rounded,
      fgColor: colors.onErrorContainer,
      bgColor: colors.errorContainer,
      borderColor: colors.error,
    );
  }
  if (meta.isRootObject) {
    return (
      icon: Icons.hub_rounded,
      fgColor: colors.onPrimaryContainer,
      bgColor: colors.primaryContainer,
      borderColor: colors.primary.withValues(alpha: 0.55),
    );
  }
  if (meta.isRelation) {
    return (
      icon: Icons.link_rounded,
      fgColor: colors.onTertiaryContainer,
      bgColor: colors.tertiaryContainer,
      borderColor: colors.tertiary.withValues(alpha: 0.55),
    );
  }
  if (meta.isArray) {
    final fg = isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);
    final bg = isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
    final border = isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
    return (
      icon: Icons.view_list_rounded,
      fgColor: fg,
      bgColor: bg,
      borderColor: border.withValues(alpha: 0.65),
    );
  }
  if (meta.attrType == 'object' || meta.typeIcon == 'container') {
    return (
      icon: Icons.data_object_rounded,
      fgColor: colors.onSecondaryContainer,
      bgColor: colors.secondaryContainer,
      borderColor: colors.secondary.withValues(alpha: 0.55),
    );
  }
  if (meta.attrType == 'enumeration') {
    final fg = isDark ? const Color(0xFF5EEAD4) : const Color(0xFF115E59);
    final bg = isDark ? const Color(0xFF134E4A) : const Color(0xFFCCFBF1);
    final border = isDark ? const Color(0xFF14B8A6) : const Color(0xFF0D9488);
    return (
      icon: Icons.list_alt_rounded,
      fgColor: fg,
      bgColor: bg,
      borderColor: border.withValues(alpha: 0.65),
    );
  }
  if (meta.attrType == 'reference') {
    final fg = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1E40AF);
    final bg = isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE);
    final border = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    return (
      icon: Icons.north_east_rounded,
      fgColor: fg,
      bgColor: bg,
      borderColor: border.withValues(alpha: 0.65),
    );
  }

  final scalarIcon = switch (meta.attrType) {
    'integer' || 'number' => Icons.tag_rounded,
    'boolean' => Icons.toggle_on_outlined,
    'date' || 'datetime' => Icons.calendar_today_outlined,
    'uuid' => Icons.fingerprint_rounded,
    'email' => Icons.alternate_email_rounded,
    'url' => Icons.language_rounded,
    _ => Icons.short_text_rounded,
  };
  return (
    icon: scalarIcon,
    fgColor: colors.onSurface,
    bgColor: colors.surfaceContainerHighest,
    borderColor: colors.outline.withValues(alpha: 0.55),
  );
}

/// Délégué d'en-tête sticky pour chaque carte d'objet métier / repository.
class RepoStickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  /// Construit le délégué sticky.
  const RepoStickyHeaderDelegate({
    required this.entry,
    required this.isExpanded,
    required this.isObjectSelected,
    required this.isHeaderHighlighted,
    required this.overAttrLimit,
    required this.borderColor,
    required this.borderWidth,
    required this.theme,
    required this.colors,
    required this.onSelectObject,
    required this.onToggleExpanded,
    this.showTechnicalInfo = true,
  });

  /// Hauteur fixe de l'en-tête sticky.
  static const double headerHeight = 62.0;

  /// Entrée de repository affichée.
  final RepoTreeEntry entry;

  /// Vrai si le corps de la carte est déplié.
  final bool isExpanded;

  /// Vrai si cet objet est sélectionné.
  final bool isObjectSelected;

  /// Vrai si l'en-tête est surligné comme sélection active.
  final bool isHeaderHighlighted;

  /// Vrai si le seuil de 200 attributs est dépassé.
  final bool overAttrLimit;

  /// Couleur de bordure.
  final Color borderColor;

  /// Épaisseur de bordure.
  final double borderWidth;

  /// Thème courant.
  final ThemeData theme;

  /// Palette courante.
  final ColorScheme colors;

  /// Callback de sélection de l'objet.
  final VoidCallback onSelectObject;

  /// Callback de dépliage/repliage.
  final VoidCallback onToggleExpanded;

  /// Affiche les détails techniques (`repoAlias`, `technicalName`, badge JSON Schema, jauge `/200`).
  final bool showTechnicalInfo;

  @override
  double get minExtent => headerHeight;

  @override
  double get maxExtent => headerHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final obj = entry.object;
    final totalAttrs = obj.totalAttributeCount;
    final bgColor = isHeaderHighlighted
        ? Color.alphaBlend(
            colors.primaryContainer.withValues(alpha: 0.42),
            colors.surface,
          )
        : colors.surfaceContainerLow;
    final borderSide = BorderSide(color: borderColor, width: borderWidth);

    return Container(
      key: ValueKey('spec-objects-repo-tile-${obj.id}'),
      height: headerHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: isExpanded
            ? const BorderRadius.vertical(top: Radius.circular(10))
            : BorderRadius.circular(10),
        border: Border.fromBorderSide(borderSide),
        boxShadow: overlapsContent
            ? [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.08),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onSelectObject,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 7, 10, 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IconButton(
                  key: ValueKey('spec-objects-repo-toggle-${obj.id}'),
                  tooltip: isExpanded ? 'Replier' : 'Déplier',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  onPressed: onToggleExpanded,
                  icon: Icon(
                    isExpanded
                        ? Icons.expand_more_rounded
                        : Icons.chevron_right_rounded,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            obj.aggregateRoot
                                ? Icons.hub_rounded
                                : Icons.account_tree_outlined,
                            size: 15,
                            color: obj.aggregateRoot
                                ? colors.primary
                                : colors.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              obj.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (showTechnicalInfo) ...[
                            const SizedBox(width: 6),
                            buildRepoSchemaStatusBadge(
                              context,
                              entry: entry,
                              theme: theme,
                              colors: colors,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      LayoutBuilder(
                        builder: (context, rowConstraints) {
                          final maxChipsWidth =
                              (rowConstraints.maxWidth * 0.58).clamp(
                                0.0,
                                180.0,
                              );
                          final subtitleText = showTechnicalInfo
                              ? '${entry.repoAlias} · ${obj.technicalName}'
                              : (obj.description.trim().isNotEmpty
                                    ? obj.description.trim()
                                    : (obj.aggregateRoot
                                          ? 'Objet principal'
                                          : 'Objet lié'));
                          final showAlert = showTechnicalInfo && overAttrLimit;
                          return Row(
                            children: [
                              Expanded(
                                child: Text(
                                  subtitleText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontFamily: showTechnicalInfo
                                        ? 'monospace'
                                        : null,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxChipsWidth,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (showTechnicalInfo ||
                                          obj.description.trim().isNotEmpty) ...[
                                        RepoCardChip(
                                          label: showTechnicalInfo
                                              ? obj.kindLabel
                                              : (obj.aggregateRoot
                                                    ? 'Principal'
                                                    : 'Lié'),
                                          bg: obj.aggregateRoot
                                              ? colors.primaryContainer
                                                    .withValues(alpha: 0.7)
                                              : colors.surfaceContainerHighest,
                                          fg: obj.aggregateRoot
                                              ? colors.onPrimaryContainer
                                              : colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      RepoCardChip(
                                        key: showAlert
                                            ? ValueKey(
                                                'spec-object-attr-limit-badge-${obj.id}',
                                              )
                                            : null,
                                        label: showTechnicalInfo
                                            ? '$totalAttrs/${BusinessObjectSpec.maxAttributesPerObject} attr.'
                                            : '$totalAttrs champ${totalAttrs > 1 ? 's' : ''}',
                                        bg: showAlert
                                            ? colors.errorContainer
                                            : colors.surfaceContainerHighest,
                                        fg: showAlert
                                            ? colors.onErrorContainer
                                            : colors.onSurfaceVariant,
                                        onTap: showAlert
                                            ? () => showObjectAttrLimitAnomalyDialog(
                                                context,
                                                object: obj,
                                                totalAttrs: totalAttrs,
                                              )
                                            : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant RepoStickyHeaderDelegate oldDelegate) {
    return oldDelegate.entry.object != entry.object ||
        oldDelegate.entry.repoAlias != entry.repoAlias ||
        oldDelegate.entry.isSchemaValid != entry.isSchemaValid ||
        oldDelegate.entry.schemaIssueCount != entry.schemaIssueCount ||
        oldDelegate.isExpanded != isExpanded ||
        oldDelegate.isObjectSelected != isObjectSelected ||
        oldDelegate.isHeaderHighlighted != isHeaderHighlighted ||
        oldDelegate.overAttrLimit != overAttrLimit ||
        oldDelegate.showTechnicalInfo != showTechnicalInfo ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.borderWidth != borderWidth ||
        oldDelegate.theme.brightness != theme.brightness;
  }
}

/// Construit le badge de conformité JSON Schema (`Valide` ou `X err.` cliquable).
Widget buildRepoSchemaStatusBadge(
  BuildContext context, {
  required RepoTreeEntry entry,
  required ThemeData theme,
  required ColorScheme colors,
}) {
  final pill = Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: entry.isSchemaValid
          ? colors.secondaryContainer
          : colors.errorContainer,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      entry.isSchemaValid ? 'Valide' : '${entry.schemaIssueCount} err.',
      style: theme.textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: entry.isSchemaValid
            ? colors.onSecondaryContainer
            : colors.onErrorContainer,
      ),
    ),
  );
  if (entry.isSchemaValid) return pill;

  final causes = entry.schemaAnomalies.isNotEmpty
      ? entry.schemaAnomalies
      : <SpecAnomalyCauseItem>[
          SpecAnomalyCauseItem(
            code: entry.repoAlias,
            title: 'Non-conformité JSON Schema détectée',
            description:
                'Le document de seed généré pour « ${entry.object.name} » (${entry.object.technicalName}) '
                'présente ${entry.schemaIssueCount} erreur(s) vis-à-vis de son JSON Schema.',
            suggestion:
                'Ouvrez l’onglet « Repositories » pour inspecter et corriger le schéma ou les contraintes d’attributs.',
          ),
        ];

  return Tooltip(
    message: 'Cliquer pour voir le détail des anomalies JSON Schema',
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('spec-object-schema-error-badge-${entry.object.id}'),
        borderRadius: BorderRadius.circular(999),
        onTap: () => showSpecAnomalyDialog(
          context,
          title:
              'Erreurs JSON Schema — ${entry.object.name} (${entry.schemaIssueCount})',
          subtitle: '${entry.repoAlias} · ${entry.object.technicalName}',
          items: causes,
        ),
        child: pill,
      ),
    ),
  );
}

/// Affiche le dialogue expliquant le dépassement du plafond d'attributs d'un objet métier.
Future<void> showObjectAttrLimitAnomalyDialog(
  BuildContext context, {
  required BusinessObjectSpec object,
  required int totalAttrs,
}) => showSpecAnomalyDialog(
  context,
  title: 'Plafond d’attributs dépassé — ${object.name}',
  subtitle: object.technicalName,
  items: <SpecAnomalyCauseItem>[
    SpecAnomalyCauseItem(
      code: 'MAX_ATTRS',
      title:
          '$totalAttrs attributs définis (maximum autorisé : ${BusinessObjectSpec.maxAttributesPerObject})',
      description:
          'L’objet métier « ${object.name} » (${object.technicalName}) cumule $totalAttrs attributs '
          '(sous-attributs inclus), ce qui dépasse la limite de ${BusinessObjectSpec.maxAttributesPerObject} attributs par objet.',
      suggestion:
          'Découpez cet objet en extrayant des sous-objets cohérents ou des tableaux imbriqués vers des entités métier dédiées reliées par relation.',
    ),
  ],
);

/// Badge compact utilisé dans les en-têtes de repository d'objets métiers.
class RepoCardChip extends StatelessWidget {
  /// Construit un badge compact.
  const RepoCardChip({
    required this.label,
    required this.bg,
    required this.fg,
    this.onTap,
    super.key,
  });

  /// Libellé du badge.
  final String label;

  /// Couleur de fond.
  final Color bg;

  /// Couleur du texte.
  final Color fg;

  /// Callback optionnel déclenché au clic sur le badge.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
          fontSize: 10.5,
        ),
      ),
    );
    if (onTap == null) return chip;
    return Tooltip(
      message: 'Cliquer pour voir la cause de l’anomalie',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: chip,
        ),
      ),
    );
  }
}
