/// Widgets et boîte de dialogue de sélection des 22 Design Patterns de
/// Refactoring Guru (`https://refactoring.guru/design-patterns`) pour les
/// Use Cases et Sagas ([showDesignPatternPickerDialog], [DesignPatternChipsBar]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/design_pattern_spec.dart';
import '../wizard_dialog_widgets.dart';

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
  // Un clic à côté ne doit pas perdre les usages saisis.
  barrierDismissible: false,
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
          _DesignPatternBadge(applied: item, colors: colors),
        ActionChip(
          key: editButtonKey,
          avatar: Icon(
            patterns.isEmpty ? Icons.extension_outlined : Icons.edit_outlined,
            size: 15,
            color: colors.primary,
          ),
          label: Text(
            patterns.isEmpty
                ? (showEmptyHint ? '+ $compactEmptyLabel' : compactEmptyLabel)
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
  const _DesignPatternBadge({required this.applied, required this.colors});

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
    final visibleCategories = <DesignPatternCategory>[
      for (final cat in DesignPatternCategory.values)
        if (_categoryFilter == null || _categoryFilter == cat)
          if (DesignPatternKind.byCategory(cat).any(_matchesFilter)) cat,
    ];

    return WizardDialog(
      key: const ValueKey('design-pattern-picker-dialog'),
      icon: Icons.extension_rounded,
      title: 'Quels patterns appliquez-vous ?',
      subtitle: widget.targetTitle,
      closeKey: const ValueKey('design-pattern-cancel-btn'),
      closeTooltip: 'Fermer sans appliquer',
      onClose: () => Navigator.of(context).pop(),
      bodyBuilder: (context, wide) {
        final browser = _buildBrowser(
          context,
          visibleCategories,
          // Sans panneau latéral, l'usage se précise sous chaque carte.
          showRationale: !wide,
        );
        if (!wide) return browser;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: browser),
            WizardSelectionPanel(
              emptyMessage:
                  'Touchez les patterns à appliquer, puis précisez leur usage.',
              metrics: const [],
              children: [
                for (final pattern in DesignPatternKind.values)
                  if (_selected.contains(pattern)) _buildSelected(pattern),
              ],
            ),
          ],
        );
      },
      footer: WizardFooter(
        message: switch (_selected.length) {
          0 => 'Aucun pattern choisi.',
          1 => '1 pattern choisi',
          final count => '$count patterns choisis',
        },
        actions: [
          if (_selected.isNotEmpty)
            TextButton(
              key: const ValueKey('design-pattern-clear-btn'),
              onPressed: () => setState(_selected.clear),
              child: const Text('Tout retirer'),
            ),
          FilledButton.icon(
            key: const ValueKey('design-pattern-apply-btn'),
            onPressed: () => Navigator.of(context).pop(_buildResult()),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Appliquer'),
          ),
        ],
      ),
    );
  }

  Widget _buildBrowser(
    BuildContext context,
    List<DesignPatternCategory> categories, {
    required bool showRationale,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            TextField(
              key: const ValueKey('design-pattern-search-field'),
              controller: _searchCtrl,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                hintText: 'Rechercher : Strategy, Adapter, State…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer la recherche',
                        onPressed: _searchCtrl.clear,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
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
                for (final category in DesignPatternCategory.values)
                  ChoiceChip(
                    key: ValueKey('design-pattern-cat-${category.name}'),
                    label: Text(
                      '${category.label} '
                      '(${DesignPatternKind.byCategory(category).length})',
                    ),
                    selected: _categoryFilter == category,
                    visualDensity: VisualDensity.compact,
                    onSelected: (selected) => setState(
                      () => _categoryFilter = selected ? category : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      Expanded(
        child: categories.isEmpty
            ? const WizardEmptyState(
                icon: Icons.search_off_rounded,
                title: 'Aucun pattern trouvé',
                message: 'Essayez un autre mot ou une autre famille.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
                children: [
                  for (final category in categories) ...[
                    _buildCategoryHeader(context, category),
                    WizardCardGrid(
                      minCardWidth: 300,
                      children: [
                        for (final pattern in DesignPatternKind.byCategory(
                          category,
                        ).where(_matchesFilter))
                          _buildPatternCard(
                            context,
                            pattern,
                            showRationale: showRationale,
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                  ],
                ],
              ),
      ),
    ],
  );

  Widget _buildCategoryHeader(
    BuildContext context,
    DesignPatternCategory category,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            category.label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            category.subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPatternCard(
    BuildContext context,
    DesignPatternKind pattern, {
    required bool showRationale,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSelected = _selected.contains(pattern);
    final (background, foreground) = designPatternCategoryColors(
      pattern.category,
      colors,
    );
    return Semantics(
      button: true,
      selected: isSelected,
      child: WizardCard(
        key: ValueKey('design-pattern-check-${pattern.name}'),
        isSelected: isSelected,
        onTap: () => _togglePattern(pattern),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 12,
              children: [
                WizardIconBadge(
                  icon: isSelected
                      ? Icons.check_rounded
                      : designPatternCategoryIcon(pattern.category),
                  background: isSelected ? colors.primary : background,
                  foreground: isSelected ? colors.onPrimary : foreground,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pattern.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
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
            if (isSelected && showRationale) _buildRationale(pattern),
          ],
        ),
      ),
    );
  }

  Widget _buildSelected(DesignPatternKind pattern) => Padding(
    key: ValueKey('design-pattern-selected-${pattern.name}'),
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                pattern.label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: 'Retirer de la sélection',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: () => _togglePattern(pattern),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        _buildRationale(pattern),
      ],
    ),
  );

  Widget _buildRationale(DesignPatternKind pattern) => TextField(
    key: ValueKey('design-pattern-rationale-${pattern.name}'),
    controller: _controllerFor(pattern),
    minLines: 1,
    maxLines: 3,
    decoration: InputDecoration(
      isDense: true,
      labelText: 'Pour quel usage ? (facultatif)',
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
