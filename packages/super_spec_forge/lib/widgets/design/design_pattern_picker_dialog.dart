/// Widgets et boîte de dialogue de sélection des 22 Design Patterns de
/// Refactoring Guru (`https://refactoring.guru/design-patterns`) pour les
/// Use Cases et Sagas ([showDesignPatternPickerDialog], [DesignPatternChipsBar]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/design_pattern_spec.dart';

/// Retourne le couple `(background, foreground)` adapté au thème pour une
/// catégorie de design pattern Refactoring Guru.
(Color, Color) designPatternCategoryColors(
  DesignPatternCategory category,
  ColorScheme colors,
) {
  final isDark = colors.brightness == Brightness.dark;
  return switch (category) {
    DesignPatternCategory.creational => (
      Colors.amber.withValues(alpha: isDark ? 0.22 : 0.16),
      isDark ? Colors.amber.shade200 : Colors.orange.shade900,
    ),
    DesignPatternCategory.structural => (
      Colors.teal.withValues(alpha: isDark ? 0.22 : 0.14),
      isDark ? Colors.teal.shade200 : Colors.teal.shade800,
    ),
    DesignPatternCategory.behavioral => (
      Colors.deepPurple.withValues(alpha: isDark ? 0.24 : 0.12),
      isDark ? Colors.deepPurple.shade200 : Colors.deepPurple.shade800,
    ),
  };
}

/// Retourne une icône représentative pour une catégorie de design pattern.
IconData designPatternCategoryIcon(DesignPatternCategory category) =>
    switch (category) {
      DesignPatternCategory.creational => Icons.construction_outlined,
      DesignPatternCategory.structural => Icons.account_tree_outlined,
      DesignPatternCategory.behavioral => Icons.psychology_outlined,
    };

/// Ouvre la modale de sélection multi-patterns Refactoring Guru et retourne
/// la liste mise à jour, ou `null` en cas d'annulation.
Future<List<AppliedDesignPattern>?> showDesignPatternPickerDialog(
  BuildContext context, {
  required String targetTitle,
  required List<AppliedDesignPattern> initialSelection,
}) => showDialog<List<AppliedDesignPattern>>(
  context: context,
  builder: (_) => _DesignPatternPickerDialog(
    targetTitle: targetTitle,
    initialSelection: initialSelection,
  ),
);

/// Barre compacte affichant les design patterns sélectionnés sous forme de badges
/// colorés par catégorie et un bouton d'action pour les modifier.
class DesignPatternChipsBar extends StatelessWidget {
  /// Crée une barre de badges Design Patterns avec action d'édition.
  const DesignPatternChipsBar({
    required this.patterns,
    required this.onEdit,
    this.editButtonKey,
    this.compactEmptyLabel = 'Design patterns',
    this.showEmptyHint = true,
    super.key,
  });

  /// Liste des patterns actuellement associés.
  final List<AppliedDesignPattern> patterns;

  /// Callback déclenché au clic sur le bouton d'ajout / modification.
  final VoidCallback onEdit;

  /// Clé optionnelle appliquée au bouton d'ouverture du sélecteur.
  final Key? editButtonKey;

  /// Libellé du bouton lorsqu'aucun pattern n'est sélectionné.
  final String compactEmptyLabel;

  /// Affiche un texte discret lorsque la liste est vide.
  final bool showEmptyHint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final item in patterns)
          _DesignPatternBadge(
            applied: item,
            colors: colors,
          ),
        ActionChip(
          key: editButtonKey,
          avatar: Icon(
            patterns.isEmpty
                ? Icons.extension_outlined
                : Icons.edit_outlined,
            size: 15,
            color: colors.primary,
          ),
          label: Text(
            patterns.isEmpty
                ? (showEmptyHint
                      ? '+ $compactEmptyLabel'
                      : compactEmptyLabel)
                : 'Patterns (${patterns.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          visualDensity: VisualDensity.compact,
          side: BorderSide(color: colors.outlineVariant),
          onPressed: onEdit,
        ),
      ],
    );
  }
}

class _DesignPatternBadge extends StatelessWidget {
  const _DesignPatternBadge({
    required this.applied,
    required this.colors,
  });

  final AppliedDesignPattern applied;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final pattern = applied.pattern;
    final (bg, fg) = designPatternCategoryColors(pattern.category, colors);
    final hasRationale = applied.rationale.trim().isNotEmpty;
    final tooltipText =
        '${pattern.label} (${pattern.category.label})\n'
        '${pattern.summary}'
        '${hasRationale ? '\nUsage : ${applied.rationale.trim()}' : ''}'
        '\n${pattern.refactoringGuruUrl}';

    return Tooltip(
      message: tooltipText,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(
              designPatternCategoryIcon(pattern.category),
              size: 13,
              color: fg,
            ),
            Text(
              hasRationale
                  ? '${pattern.label} — ${applied.rationale.trim()}'
                  : pattern.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesignPatternPickerDialog extends StatefulWidget {
  const _DesignPatternPickerDialog({
    required this.targetTitle,
    required this.initialSelection,
  });

  final String targetTitle;
  final List<AppliedDesignPattern> initialSelection;

  @override
  State<_DesignPatternPickerDialog> createState() =>
      _DesignPatternPickerDialogState();
}

class _DesignPatternPickerDialogState
    extends State<_DesignPatternPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Map<DesignPatternKind, TextEditingController> _rationaleControllers =
      <DesignPatternKind, TextEditingController>{};
  final Set<DesignPatternKind> _selected = <DesignPatternKind>{};
  DesignPatternCategory? _categoryFilter;

  @override
  void initState() {
    super.initState();
    for (final item in widget.initialSelection) {
      _selected.add(item.pattern);
      _rationaleControllers[item.pattern] = TextEditingController(
        text: item.rationale,
      );
    }
    _searchCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    for (final ctrl in _rationaleControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(DesignPatternKind kind) =>
      _rationaleControllers.putIfAbsent(kind, TextEditingController.new);

  void _togglePattern(DesignPatternKind kind) {
    setState(() {
      if (_selected.contains(kind)) {
        _selected.remove(kind);
      } else {
        _selected.add(kind);
        _controllerFor(kind);
      }
    });
  }

  bool _matchesFilter(DesignPatternKind pattern) {
    if (_categoryFilter != null && pattern.category != _categoryFilter) {
      return false;
    }
    final query = _searchCtrl.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    return pattern.label.toLowerCase().contains(query) ||
        pattern.slug.toLowerCase().contains(query) ||
        pattern.category.label.toLowerCase().contains(query) ||
        pattern.summary.toLowerCase().contains(query);
  }

  List<AppliedDesignPattern> _buildResult() => <AppliedDesignPattern>[
    for (final kind in DesignPatternKind.values)
      if (_selected.contains(kind))
        AppliedDesignPattern(
          pattern: kind,
          rationale: _rationaleControllers[kind]?.text.trim() ?? '',
        ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final visibleCategories = <DesignPatternCategory>[
      for (final cat in DesignPatternCategory.values)
        if (_categoryFilter == null || _categoryFilter == cat)
          if (DesignPatternKind.byCategory(cat).any(_matchesFilter)) cat,
    ];

    return AlertDialog(
      key: const ValueKey('design-pattern-picker-dialog'),
      title: Row(
        children: [
          Icon(Icons.extension_outlined, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Design Patterns (Refactoring Guru)'),
                Text(
                  widget.targetTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            TextField(
              key: const ValueKey('design-pattern-search-field'),
              controller: _searchCtrl,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                hintText:
                    'Rechercher un pattern (ex. Strategy, Adapter, Command, State…)',
                border: const OutlineInputBorder(),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer',
                        onPressed: _searchCtrl.clear,
                        icon: const Icon(Icons.close_rounded, size: 17),
                      ),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  key: const ValueKey('design-pattern-cat-all'),
                  label: Text('Tous (${DesignPatternKind.values.length})'),
                  selected: _categoryFilter == null,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _categoryFilter = null),
                ),
                for (final cat in DesignPatternCategory.values)
                  ChoiceChip(
                    key: ValueKey('design-pattern-cat-${cat.name}'),
                    avatar: Icon(designPatternCategoryIcon(cat), size: 15),
                    label: Text(
                      '${cat.label} (${DesignPatternKind.byCategory(cat).length})',
                    ),
                    selected: _categoryFilter == cat,
                    visualDensity: VisualDensity.compact,
                    onSelected: (selected) => setState(
                      () => _categoryFilter = selected ? cat : null,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: visibleCategories.isEmpty
                  ? Center(
                      child: Text(
                        'Aucun design pattern ne correspond à la recherche.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView(
                      children: [
                        for (final cat in visibleCategories) ...[
                          _buildCategoryHeader(theme, colors, cat),
                          const SizedBox(height: 6),
                          for (final pattern in DesignPatternKind.byCategory(
                            cat,
                          ).where(_matchesFilter))
                            _buildPatternTile(theme, colors, pattern),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (_selected.isNotEmpty)
          TextButton(
            key: const ValueKey('design-pattern-clear-btn'),
            onPressed: () => setState(_selected.clear),
            child: const Text('Tout décocher'),
          ),
        TextButton(
          key: const ValueKey('design-pattern-cancel-btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          key: const ValueKey('design-pattern-apply-btn'),
          onPressed: () => Navigator.of(context).pop(_buildResult()),
          icon: const Icon(Icons.check_rounded, size: 17),
          label: Text('Appliquer (${_selected.length})'),
        ),
      ],
    );
  }

  Widget _buildCategoryHeader(
    ThemeData theme,
    ColorScheme colors,
    DesignPatternCategory cat,
  ) {
    final (bg, fg) = designPatternCategoryColors(cat, colors);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        spacing: 8,
        children: [
          Icon(designPatternCategoryIcon(cat), size: 16, color: fg),
          Text(
            cat.label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
          ),
          Expanded(
            child: Text(
              '— ${cat.subtitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPatternTile(
    ThemeData theme,
    ColorScheme colors,
    DesignPatternKind pattern,
  ) {
    final isSelected = _selected.contains(pattern);
    final (bg, fg) = designPatternCategoryColors(pattern.category, colors);

    return Container(
      key: ValueKey('design-pattern-tile-${pattern.name}'),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: isSelected
            ? colors.primaryContainer.withValues(alpha: 0.22)
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isSelected
              ? colors.primary.withValues(alpha: 0.55)
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _togglePattern(pattern),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    key: ValueKey('design-pattern-check-${pattern.name}'),
                    value: isSelected,
                    visualDensity: VisualDensity.compact,
                    onChanged: (_) => _togglePattern(pattern),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              pattern.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                pattern.category.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: fg,
                                ),
                              ),
                            ),
                            Text(
                              pattern.slug,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontFamily: 'monospace',
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          pattern.summary,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isSelected)
            Padding(
              padding: const EdgeInsets.fromLTRB(44, 0, 12, 10),
              child: TextField(
                key: ValueKey('design-pattern-rationale-${pattern.name}'),
                controller: _controllerFor(pattern),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'Précision d’usage (optionnel)',
                  hintText:
                      'Ex. Encapsuler les stratégies de calcul / reprise…',
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
