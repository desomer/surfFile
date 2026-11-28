/// Boîte de dialogue d'aperçu différentiel avant application d'un ré-import
/// incrémental non destructif ([ReimportDiffPreviewDialog],
/// [showReimportDiffPreviewDialog]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/domain_design_diff.dart';
import '../../services/importer/domain_design_diff_engine.dart';

({Color bg, Color fg, Color border, IconData icon}) _paletteForChangeKind(
  DesignDiffChangeKind kind,
  ColorScheme colors,
) {
  final isDark = colors.brightness == Brightness.dark;
  return switch (kind) {
    DesignDiffChangeKind.added => (
      bg: Colors.teal.withValues(alpha: isDark ? 0.22 : 0.12),
      fg: isDark ? Colors.teal.shade200 : Colors.teal.shade800,
      border: Colors.teal.withValues(alpha: isDark ? 0.50 : 0.35),
      icon: Icons.add_circle_outline_rounded,
    ),
    DesignDiffChangeKind.modified => (
      bg: Colors.orange.withValues(alpha: isDark ? 0.22 : 0.13),
      fg: isDark ? Colors.amber.shade200 : Colors.orange.shade900,
      border: Colors.orange.withValues(alpha: isDark ? 0.50 : 0.38),
      icon: Icons.sync_alt_rounded,
    ),
    DesignDiffChangeKind.removed => (
      bg: Colors.red.withValues(alpha: isDark ? 0.22 : 0.11),
      fg: isDark ? Colors.red.shade200 : Colors.red.shade800,
      border: Colors.red.withValues(alpha: isDark ? 0.52 : 0.36),
      icon: Icons.remove_circle_outline_rounded,
    ),
    DesignDiffChangeKind.unchanged => (
      bg: colors.surfaceContainerHighest,
      fg: colors.onSurfaceVariant,
      border: colors.outlineVariant,
      icon: Icons.check_circle_outline_rounded,
    ),
  };
}

/// Ouvre la boîte de dialogue d'aperçu différentiel d'un ré-import Design et
/// retourne `true` lorsque l'utilisateur confirme l'application, `false` sinon.
Future<bool> showReimportDiffPreviewDialog(
  BuildContext context, {
  required DomainReimportPreview preview,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ReimportDiffPreviewDialog(preview: preview),
  );
  return confirmed == true;
}

/// Dialogue présentant le rapport différentiel ([DomainReimportPreview]) entre
/// la spécification Design actuelle et la nouvelle spécification candidate.
class ReimportDiffPreviewDialog extends StatefulWidget {
  /// Crée le dialogue d'aperçu différentiel pour [preview].
  const ReimportDiffPreviewDialog({
    required this.preview,
    super.key,
  });

  /// Aperçu complet du ré-import candidat et de sa réconciliation non destructive.
  final DomainReimportPreview preview;

  @override
  State<ReimportDiffPreviewDialog> createState() =>
      _ReimportDiffPreviewDialogState();
}

class _ReimportDiffPreviewDialogState extends State<ReimportDiffPreviewDialog> {
  DesignDiffItemCategory? _selectedCategory;

  List<DesignDiffEntry> get _allChangedEntries => widget.preview.diff.entries
      .where((e) => e.changeKind != DesignDiffChangeKind.unchanged)
      .toList(growable: false);

  List<DesignDiffEntry> get _filteredEntries {
    final cat = _selectedCategory;
    if (cat == null) return _allChangedEntries;
    return _allChangedEntries
        .where((e) => e.category == cat)
        .toList(growable: false);
  }

  int _countForCategory(DesignDiffItemCategory category) => _allChangedEntries
      .where((e) => e.category == category)
      .length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screenSize = MediaQuery.sizeOf(context);
    final maxDialogWidth = math.max(320.0, math.min(820.0, screenSize.width - 32));
    final maxDialogHeight = math.max(
      360.0,
      math.min(700.0, screenSize.height - 32),
    );

    final diff = widget.preview.diff;
    final entries = _filteredEntries;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxDialogWidth,
          maxHeight: maxDialogHeight,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(theme, colors, diff),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildNonDestructiveGuaranteeBanner(theme, colors),
                  const SizedBox(height: 12),
                  _buildCategoryFilterChips(theme, colors),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: entries.isEmpty
                  ? _buildEmptyState(theme, colors)
                  : ListView.separated(
                      padding: const EdgeInsets.all(20),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) => _buildDiffEntryCard(
                        theme: theme,
                        colors: colors,
                        entry: entries[index],
                      ),
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  TextButton(
                    key: const ValueKey('cancel-reimport-diff-btn'),
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Annuler'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('confirm-reimport-diff-btn'),
                    onPressed: () => Navigator.of(context).pop(true),
                    icon: const Icon(Icons.published_with_changes_rounded, size: 18),
                    label: const Text('Appliquer le ré-import'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    ThemeData theme,
    ColorScheme colors,
    DomainDesignDiff diff,
  ) {
    final addedPalette = _paletteForChangeKind(
      DesignDiffChangeKind.added,
      colors,
    );
    final modifiedPalette = _paletteForChangeKind(
      DesignDiffChangeKind.modified,
      colors,
    );
    final removedPalette = _paletteForChangeKind(
      DesignDiffChangeKind.removed,
      colors,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      color: colors.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.compare_arrows_rounded, color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aperçu différentiel du ré-import — ${widget.preview.nextSpec.domain.name}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Source : ${widget.preview.historyRecord.sourceLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _SummaryCounterChip(
                key: const ValueKey('reimport-chip-added'),
                label: '+${diff.addedCount} ajoutés',
                backgroundColor: addedPalette.bg,
                foregroundColor: addedPalette.fg,
                borderColor: addedPalette.border,
              ),
              _SummaryCounterChip(
                key: const ValueKey('reimport-chip-modified'),
                label: '~${diff.modifiedCount} modifiés',
                backgroundColor: modifiedPalette.bg,
                foregroundColor: modifiedPalette.fg,
                borderColor: modifiedPalette.border,
              ),
              _SummaryCounterChip(
                key: const ValueKey('reimport-chip-removed'),
                label: '-${diff.removedCount} supprimés',
                backgroundColor: removedPalette.bg,
                foregroundColor: removedPalette.fg,
                borderColor: removedPalette.border,
              ),
              _SummaryCounterChip(
                key: const ValueKey('reimport-chip-unchanged'),
                label: '${diff.unchangedCount} inchangés',
                backgroundColor: colors.surfaceContainerHighest,
                foregroundColor: colors.onSurfaceVariant,
                borderColor: colors.outlineVariant,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNonDestructiveGuaranteeBanner(
    ThemeData theme,
    ColorScheme colors,
  ) {
    final isDark = colors.brightness == Brightness.dark;
    final fg = isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900;
    final bg = Colors.blue.withValues(alpha: isDark ? 0.20 : 0.09);
    final border = Colors.blue.withValues(alpha: isDark ? 0.48 : 0.30);

    return Container(
      key: const ValueKey('reimport-preservation-banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, size: 20, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Réconciliation non destructive garantie : vos données SQLite locales, '
              'endpoints personnalisés, surcharges d’environnement, secrets .local/ et '
              'scripts QuickJS (.js) sont intégralement préservés. Les artefacts Design '
              'retirés sont simplement marqués comme orphelins (isOrphaned) sans aucune suppression.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryFilterChips(ThemeData theme, ColorScheme colors) {
    final totalCount = _allChangedEntries.length;
    const orderedCategories = <DesignDiffItemCategory>[
      DesignDiffItemCategory.contract,
      DesignDiffItemCategory.useCase,
      DesignDiffItemCategory.valueObject,
      DesignDiffItemCategory.saga,
      DesignDiffItemCategory.system,
      DesignDiffItemCategory.environment,
      DesignDiffItemCategory.configuration,
      DesignDiffItemCategory.domainMeta,
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        ChoiceChip(
          key: const ValueKey('reimport-category-all'),
          label: Text('Tous ($totalCount)'),
          selected: _selectedCategory == null,
          onSelected: (_) => setState(() => _selectedCategory = null),
        ),
        for (final category in orderedCategories)
          Builder(
            builder: (context) {
              final count = _countForCategory(category);
              return ChoiceChip(
                key: ValueKey('reimport-category-${category.name}'),
                label: Text('${category.label} ($count)'),
                selected: _selectedCategory == category,
                onSelected: (_) => setState(() {
                  _selectedCategory = _selectedCategory == category
                      ? null
                      : category;
                }),
              );
            },
          ),
      ],
    );
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme colors) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            size: 40,
            color: colors.primary,
          ),
          const SizedBox(height: 10),
          Text(
            _selectedCategory == null
                ? 'Aucune différence détectée avec la spécification Design actuelle.'
                : 'Aucun changement dans la catégorie « ${_selectedCategory!.label} ».',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _buildDiffEntryCard({
    required ThemeData theme,
    required ColorScheme colors,
    required DesignDiffEntry entry,
  }) {
    final palette = _paletteForChangeKind(entry.changeKind, colors);
    final hasVersionTransition =
        entry.previousVersion != null || entry.nextVersion != null;

    return Container(
      key: ValueKey('reimport-diff-entry-${entry.category.name}-${entry.itemId}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(palette.icon, size: 14, color: palette.fg),
                    const SizedBox(width: 4),
                    Text(
                      entry.changeKind.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  entry.category.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                entry.itemName,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '(${entry.itemId})',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFamily: 'monospace',
                ),
              ),
              if (hasVersionTransition)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${entry.previousVersion ?? '—'} -> ${entry.nextVersion ?? '—'}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurface,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (entry.details.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final detail in entry.details)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• ',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        detail,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SummaryCounterChip extends StatelessWidget {
  const _SummaryCounterChip({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    super.key,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: borderColor),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: foregroundColor,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
