/// Diagramme interactif d'Ishikawa adapté aux problèmes informatiques et aux
/// actions possibles ([ItIshikawaDiagramView]).
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/run/run_recurring_task.dart';
import '../spec_forge_prism_scope.dart';

/// Couleur sémantique associée à chaque branche IT d'Ishikawa.
Color ishikawaCategoryColor(ItIshikawaCategory category, ColorScheme colors) =>
    switch (category) {
      ItIshikawaCategory.infrastructure => colors.primary,
      ItIshikawaCategory.software => Colors.indigo.shade600,
      ItIshikawaCategory.data => Colors.teal.shade700,
      ItIshikawaCategory.configuration => Colors.deepOrange.shade700,
      ItIshikawaCategory.dependenciesSecurity => colors.error,
      ItIshikawaCategory.operationsHuman => Colors.purple.shade700,
    };

/// Icône associée à chaque branche IT d'Ishikawa.
IconData ishikawaCategoryIcon(ItIshikawaCategory category) =>
    switch (category) {
      ItIshikawaCategory.infrastructure => Icons.dns_outlined,
      ItIshikawaCategory.software => Icons.code_rounded,
      ItIshikawaCategory.data => Icons.storage_rounded,
      ItIshikawaCategory.configuration => Icons.tune_rounded,
      ItIshikawaCategory.dependenciesSecurity => Icons.security_rounded,
      ItIshikawaCategory.operationsHuman => Icons.engineering_outlined,
    };

/// Couleur sémantique associée à la nature d'une action Ishikawa.
Color ishikawaActionKindColor(
  ItIshikawaActionKind kind,
  ColorScheme colors,
) => switch (kind) {
  ItIshikawaActionKind.diagnostic => colors.primary,
  ItIshikawaActionKind.remediation => Colors.deepOrange.shade700,
  ItIshikawaActionKind.prevention => Colors.green.shade700,
};

/// Ouvre le dialogue de création ou d'édition d'une action Ishikawa IT.
Future<ItIshikawaActionNode?> showItIshikawaActionDialog(
  BuildContext context, {
  ItIshikawaActionNode? existing,
  ItIshikawaCategory initialCategory = ItIshikawaCategory.infrastructure,
}) => showDialog<ItIshikawaActionNode>(
  context: context,
  builder: (_) => _ItIshikawaActionDialog(
    existing: existing,
    initialCategory: initialCategory,
  ),
);

/// Ouvre le dialogue d'édition du problème informatique cible (tête du poisson).
Future<String?> showItIshikawaProblemDialog(
  BuildContext context, {
  required String currentProblem,
}) => showDialog<String>(
  context: context,
  builder: (_) => _IshikawaProblemDialog(currentProblem: currentProblem),
);

enum _IshikawaViewMode { diagram, matrix }

/// Widget interactif affichant et éditant un [ItIshikawaDiagram] IT.
class ItIshikawaDiagramView extends StatefulWidget {
  /// Crée la vue Ishikawa connectée à [diagram] et [onChanged].
  const ItIshikawaDiagramView({
    required this.diagram,
    required this.onChanged,
    this.fallbackProblemTitle = '',
    super.key,
  });

  /// Modèle Ishikawa courant.
  final ItIshikawaDiagram diagram;

  /// Callback appelée à chaque modification du diagramme.
  final ValueChanged<ItIshikawaDiagram> onChanged;

  /// Titre de repli affiché si [ItIshikawaDiagram.problemEffect] est vide.
  final String fallbackProblemTitle;

  @override
  State<ItIshikawaDiagramView> createState() => _ItIshikawaDiagramViewState();
}

class _ItIshikawaDiagramViewState extends State<ItIshikawaDiagramView> {
  _IshikawaViewMode _mode = _IshikawaViewMode.diagram;
  ItIshikawaActionKind? _kindFilter;
  String? _selectedNodeId;
  final ScrollController _horizontalCtrl = ScrollController();
  final ScrollController _verticalCtrl = ScrollController();

  @override
  void dispose() {
    _horizontalCtrl.dispose();
    _verticalCtrl.dispose();
    super.dispose();
  }

  List<ItIshikawaActionNode> get _filteredNodes {
    final filter = _kindFilter;
    if (filter == null) return widget.diagram.nodes;
    return [
      for (final node in widget.diagram.nodes)
        if (node.actionKind == filter) node,
    ];
  }

  Future<void> _addAction({
    ItIshikawaCategory category = ItIshikawaCategory.infrastructure,
  }) async {
    final created = await showItIshikawaActionDialog(
      context,
      initialCategory: category,
    );
    if (created == null || !mounted) return;
    final nextNodes = [...widget.diagram.nodes, created];
    widget.onChanged(widget.diagram.copyWith(nodes: nextNodes));
    setState(() => _selectedNodeId = created.id);
  }

  Future<void> _editAction(ItIshikawaActionNode node) async {
    final updated = await showItIshikawaActionDialog(context, existing: node);
    if (updated == null || !mounted) return;
    final nextNodes = [
      for (final item in widget.diagram.nodes)
        if (item.id == node.id) updated else item,
    ];
    widget.onChanged(widget.diagram.copyWith(nodes: nextNodes));
    setState(() => _selectedNodeId = updated.id);
  }

  void _deleteAction(ItIshikawaActionNode node) {
    final nextNodes = [
      for (final item in widget.diagram.nodes)
        if (item.id != node.id) item,
    ];
    widget.onChanged(widget.diagram.copyWith(nodes: nextNodes));
    if (_selectedNodeId == node.id) {
      setState(() => _selectedNodeId = null);
    }
  }

  Future<void> _editProblemEffect() async {
    final nextProblem = await showItIshikawaProblemDialog(
      context,
      currentProblem: widget.diagram.problemEffect,
    );
    if (nextProblem == null || !mounted) return;
    widget.onChanged(
      widget.diagram.copyWith(problemEffect: nextProblem.trim()),
    );
  }

  Future<void> _copyCommand(String command) async {
    await Clipboard.setData(ClipboardData(text: command));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Commande / procédure copiée dans le presse-papiers'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selectedNode = _selectedNodeId == null
        ? null
        : widget.diagram.nodes
              .where((node) => node.id == _selectedNodeId)
              .firstOrNull;
    final problemText = widget.diagram.problemEffect.trim().isNotEmpty
        ? widget.diagram.problemEffect.trim()
        : (widget.fallbackProblemTitle.trim().isNotEmpty
              ? widget.fallbackProblemTitle.trim()
              : 'Problème informatique à définir');

    return Column(
      key: const ValueKey('it-ishikawa-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<_IshikawaViewMode>(
                  key: const ValueKey('ishikawa-view-mode-toggle'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _IshikawaViewMode.diagram,
                      icon: Icon(Icons.account_tree_outlined, size: 16),
                      label: Text('Diagramme Ishikawa'),
                    ),
                    ButtonSegment(
                      value: _IshikawaViewMode.matrix,
                      icon: Icon(Icons.view_list_rounded, size: 16),
                      label: Text('Matrice d’actions'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (values) =>
                      setState(() => _mode = values.first),
                ),
                ChoiceChip(
                  label: Text('Toutes (${widget.diagram.nodes.length})'),
                  selected: _kindFilter == null,
                  onSelected: (_) => setState(() => _kindFilter = null),
                ),
                for (final kind in ItIshikawaActionKind.values)
                  ChoiceChip(
                    label: Text(
                      '${kind.shortLabel} (${widget.diagram.nodes.where((n) => n.actionKind == kind).length})',
                    ),
                    selected: _kindFilter == kind,
                    onSelected: (_) => setState(
                      () => _kindFilter = _kindFilter == kind ? null : kind,
                    ),
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('ishikawa-edit-problem-btn'),
                  onPressed: SpecForgePrismScope.of(context).canEdit
                      ? _editProblemEffect
                      : null,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Problème cible'),
                ),
                FilledButton.icon(
                  key: const ValueKey('ishikawa-add-action-btn'),
                  onPressed: SpecForgePrismScope.of(context).canEdit
                      ? () => _addAction()
                      : null,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Ajouter une action'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          flex: 2,
          child: _mode == _IshikawaViewMode.diagram
              ? _buildFishboneCanvas(context, theme, colors, problemText)
              : _buildMatrixView(context, theme, colors, problemText),
        ),
        if (selectedNode != null) ...[
          const SizedBox(height: 10),
          Flexible(
            flex: 1,
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              child: _buildSelectedInspector(
                context,
                theme,
                colors,
                selectedNode,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFishboneCanvas(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    String problemText,
  ) {
    const double canvasWidth = 1140;
    const double canvasHeight = 680;
    const topCategories = <ItIshikawaCategory>[
      ItIshikawaCategory.infrastructure,
      ItIshikawaCategory.software,
      ItIshikawaCategory.data,
    ];
    const bottomCategories = <ItIshikawaCategory>[
      ItIshikawaCategory.configuration,
      ItIshikawaCategory.dependenciesSecurity,
      ItIshikawaCategory.operationsHuman,
    ];
    const columnLefts = <double>[18, 306, 594];
    const double cardWidth = 250;
    const double cardHeight = 294;

    return Container(
      key: const ValueKey('ishikawa-fishbone-canvas'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Scrollbar(
        controller: _verticalCtrl,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _verticalCtrl,
          child: Scrollbar(
            controller: _horizontalCtrl,
            thumbVisibility: true,
            notificationPredicate: (n) => n.depth == 1,
            child: SingleChildScrollView(
              controller: _horizontalCtrl,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: canvasWidth,
                height: canvasHeight,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _ItFishbonePainter(
                          spineColor: colors.outline,
                          topColors: [
                            for (final cat in topCategories)
                              ishikawaCategoryColor(cat, colors),
                          ],
                          bottomColors: [
                            for (final cat in bottomCategories)
                              ishikawaCategoryColor(cat, colors),
                          ],
                        ),
                      ),
                    ),
                    for (var i = 0; i < topCategories.length; i++)
                      Positioned(
                        left: columnLefts[i],
                        top: 16,
                        width: cardWidth,
                        height: cardHeight,
                        child: _IshikawaBranchCard(
                          category: topCategories[i],
                          nodes: [
                            for (final node in _filteredNodes)
                              if (node.category == topCategories[i]) node,
                          ],
                          selectedNodeId: _selectedNodeId,
                          onAdd: () => _addAction(category: topCategories[i]),
                          onSelect: (node) =>
                              setState(() => _selectedNodeId = node.id),
                          onEdit: _editAction,
                          onDelete: _deleteAction,
                        ),
                      ),
                    for (var i = 0; i < bottomCategories.length; i++)
                      Positioned(
                        left: columnLefts[i],
                        top: 370,
                        width: cardWidth,
                        height: cardHeight,
                        child: _IshikawaBranchCard(
                          category: bottomCategories[i],
                          nodes: [
                            for (final node in _filteredNodes)
                              if (node.category == bottomCategories[i]) node,
                          ],
                          selectedNodeId: _selectedNodeId,
                          onAdd: () =>
                              _addAction(category: bottomCategories[i]),
                          onSelect: (node) =>
                              setState(() => _selectedNodeId = node.id),
                          onEdit: _editAction,
                          onDelete: _deleteAction,
                        ),
                      ),
                    // Tête du poisson : problème informatique ciblé
                    Positioned(
                      left: 904,
                      top: 256,
                      width: 220,
                      height: 168,
                      child: InkWell(
                        key: const ValueKey('ishikawa-head-card'),
                        onTap: SpecForgePrismScope.of(context).canEdit
                            ? _editProblemEffect
                            : null,
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: colors.errorContainer.withValues(
                              alpha: 0.85,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: colors.error.withValues(alpha: 0.7),
                              width: 1.8,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.bug_report_outlined,
                                    size: 16,
                                    color: colors.onErrorContainer,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'PROBLÈME IT (EFFET)',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: colors.onErrorContainer,
                                            letterSpacing: 0.4,
                                          ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 14,
                                    color: colors.onErrorContainer,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: Text(
                                  problemText,
                                  maxLines: 5,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colors.onErrorContainer,
                                  ),
                                ),
                              ),
                              Text(
                                '${widget.diagram.nodes.length} action(s) sur 6 axes IT',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onErrorContainer.withValues(
                                    alpha: 0.85,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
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

  Widget _buildMatrixView(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    String problemText,
  ) {
    final filtered = _filteredNodes;
    return ListView(
      key: const ValueKey('ishikawa-matrix-list'),
      children: [
        Card(
          color: colors.errorContainer.withValues(alpha: 0.45),
          child: ListTile(
            leading: Icon(Icons.bug_report_outlined, color: colors.error),
            title: const Text('Problème informatique cible (Tête Ishikawa)'),
            subtitle: Text(problemText),
            trailing: IconButton(
              tooltip: 'Modifier le problème cible',
              icon: const Icon(Icons.edit_outlined),
              onPressed: SpecForgePrismScope.of(context).canEdit
                  ? _editProblemEffect
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final category in ItIshikawaCategory.values) ...[
          Builder(
            builder: (context) {
              final nodes = [
                for (final node in filtered)
                  if (node.category == category) node,
              ];
              final catColor = ishikawaCategoryColor(category, colors);
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            ishikawaCategoryIcon(category),
                            size: 18,
                            color: catColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${category.label} — ${category.hint}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: catColor,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: SpecForgePrismScope.of(context).canEdit
                                ? () => _addAction(category: category)
                                : null,
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Action'),
                          ),
                        ],
                      ),
                      if (nodes.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Aucune action sur cet axe.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        for (final node in nodes)
                          _buildActionRowTile(context, theme, colors, node),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildActionRowTile(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    ItIshikawaActionNode node,
  ) {
    final kindColor = ishikawaActionKindColor(node.actionKind, colors);
    return ListTile(
      dense: true,
      selected: _selectedNodeId == node.id,
      onTap: () => setState(() => _selectedNodeId = node.id),
      leading: Chip(
        label: Text(node.actionKind.shortLabel),
        visualDensity: VisualDensity.compact,
        side: BorderSide(color: kindColor.withValues(alpha: 0.5)),
        labelStyle: theme.textTheme.labelSmall?.copyWith(
          color: kindColor,
          fontWeight: FontWeight.w700,
        ),
      ),
      title: Text(
        node.actionTitle,
        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [
          if (node.cause.isNotEmpty) 'Cause : ${node.cause}',
          node.risk.label,
          if (node.automated) 'Automatisée',
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (node.commandOrProcedure.isNotEmpty)
            IconButton(
              tooltip: 'Copier la commande / procédure',
              icon: const Icon(Icons.copy_rounded, size: 16),
              onPressed: () => _copyCommand(node.commandOrProcedure),
            ),
          IconButton(
            tooltip: 'Modifier',
            icon: const Icon(Icons.edit_outlined, size: 16),
            onPressed: SpecForgePrismScope.of(context).canEdit
                ? () => _editAction(node)
                : null,
          ),
          IconButton(
            tooltip: 'Supprimer',
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            onPressed: SpecForgePrismScope.of(context).canEdit
                ? () => _deleteAction(node)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedInspector(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    ItIshikawaActionNode node,
  ) {
    final kindColor = ishikawaActionKindColor(node.actionKind, colors);
    return Container(
      key: ValueKey('ishikawa-inspector-${node.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Chip(
                      label: Text(node.actionKind.label),
                      visualDensity: VisualDensity.compact,
                      side: BorderSide(color: kindColor.withValues(alpha: 0.5)),
                      labelStyle: theme.textTheme.labelSmall?.copyWith(
                        color: kindColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Chip(
                      label: Text(node.category.label),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(node.risk.label),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (node.automated)
                      const Chip(
                        avatar: Icon(Icons.bolt_rounded, size: 14),
                        label: Text('Automatisée'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Modifier l’action',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: SpecForgePrismScope.of(context).canEdit
                    ? () => _editAction(node)
                    : null,
              ),
              IconButton(
                tooltip: 'Supprimer l’action',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                onPressed: SpecForgePrismScope.of(context).canEdit
                    ? () => _deleteAction(node)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            node.actionTitle,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (node.cause.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Cause / symptôme : ${node.cause}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (node.commandOrProcedure.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      node.commandOrProcedure,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copier la commande',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    onPressed: () => _copyCommand(node.commandOrProcedure),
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

class _IshikawaBranchCard extends StatelessWidget {
  const _IshikawaBranchCard({
    required this.category,
    required this.nodes,
    required this.selectedNodeId,
    required this.onAdd,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final ItIshikawaCategory category;
  final List<ItIshikawaActionNode> nodes;
  final String? selectedNodeId;
  final VoidCallback onAdd;
  final ValueChanged<ItIshikawaActionNode> onSelect;
  final ValueChanged<ItIshikawaActionNode> onEdit;
  final ValueChanged<ItIshikawaActionNode> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final catColor = ishikawaCategoryColor(category, colors);

    return Container(
      key: ValueKey('ishikawa-branch-${category.name}'),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: catColor.withValues(alpha: 0.55), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: catColor.withValues(alpha: 0.12),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(10.5),
              ),
            ),
            child: Row(
              children: [
                Icon(ishikawaCategoryIcon(category), size: 15, color: catColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Tooltip(
                    message: category.hint,
                    child: Text(
                      category.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: catColor,
                      ),
                    ),
                  ),
                ),
                Text(
                  '${nodes.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: catColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  key: ValueKey('ishikawa-branch-add-${category.name}'),
                  tooltip: 'Ajouter une action sur ${category.label}',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  iconSize: 16,
                  icon: Icon(Icons.add_circle_outline_rounded, color: catColor),
                  onPressed: SpecForgePrismScope.of(context).canEdit ? onAdd : null,
                ),
              ],
            ),
          ),
          Expanded(
            child: nodes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(
                        category.hint,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(8),
                    itemCount: nodes.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final node = nodes[index];
                      final selected = node.id == selectedNodeId;
                      final kindColor = ishikawaActionKindColor(
                        node.actionKind,
                        colors,
                      );
                      return InkWell(
                        key: ValueKey('ishikawa-node-${node.id}'),
                        onTap: () => onSelect(node),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: selected
                                ? catColor.withValues(alpha: 0.12)
                                : colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: selected
                                  ? catColor
                                  : colors.outlineVariant.withValues(
                                      alpha: 0.7,
                                    ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: kindColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      node.actionKind.shortLabel,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: kindColor,
                                          ),
                                    ),
                                  ),
                                  if (node.automated) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.bolt_rounded,
                                      size: 13,
                                      color: colors.primary,
                                    ),
                                  ],
                                  const Spacer(),
                                  InkWell(
                                    onTap: SpecForgePrismScope.of(context).canEdit
                                        ? () => onEdit(node)
                                        : null,
                                    child: Icon(
                                      Icons.edit_outlined,
                                      size: 13,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: SpecForgePrismScope.of(context).canEdit
                                        ? () => onDelete(node)
                                        : null,
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 13,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                node.actionTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (node.cause.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  node.cause,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ItFishbonePainter extends CustomPainter {
  const _ItFishbonePainter({
    required this.spineColor,
    required this.topColors,
    required this.bottomColors,
  });

  final Color spineColor;
  final List<Color> topColors;
  final List<Color> bottomColors;

  @override
  void paint(Canvas canvas, Size size) {
    const double spineY = 340;
    const double spineStartX = 24;
    const double spineEndX = 898;

    final spinePaint = Paint()
      ..color = spineColor.withValues(alpha: 0.8)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      const Offset(spineStartX, spineY),
      const Offset(spineEndX, spineY),
      spinePaint,
    );

    // Flèche vers la tête du poisson (Problème IT)
    final arrowPath = Path()
      ..moveTo(spineEndX - 10, spineY - 7)
      ..lineTo(spineEndX + 2, spineY)
      ..lineTo(spineEndX - 10, spineY + 7);
    canvas.drawPath(
      arrowPath,
      spinePaint..style = PaintingStyle.stroke,
    );

    const cardRightXs = <double>[268, 556, 844];
    const topSpineXs = <double>[310, 598, 886];

    for (var i = 0; i < 3; i++) {
      final ribPaint = Paint()
        ..color = topColors[i].withValues(alpha: 0.72)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;

      final topStart = Offset(cardRightXs[i] + 6, 36);
      final topJoin = Offset(topSpineXs[i], spineY);
      canvas.drawLine(topStart, topJoin, ribPaint);
      canvas.drawLine(
        Offset(cardRightXs[i], 36),
        topStart,
        ribPaint,
      );
      canvas.drawCircle(topJoin, 3.5, Paint()..color = topColors[i]);

      final botPaint = Paint()
        ..color = bottomColors[i].withValues(alpha: 0.72)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;

      final botStart = Offset(cardRightXs[i] + 6, 644);
      final botJoin = Offset(topSpineXs[i], spineY);
      canvas.drawLine(botStart, botJoin, botPaint);
      canvas.drawLine(
        Offset(cardRightXs[i], 644),
        botStart,
        botPaint,
      );
      canvas.drawCircle(botJoin, 3.5, Paint()..color = bottomColors[i]);
    }
  }

  @override
  bool shouldRepaint(covariant _ItFishbonePainter oldDelegate) =>
      oldDelegate.spineColor != spineColor ||
      oldDelegate.topColors != topColors ||
      oldDelegate.bottomColors != bottomColors;
}

class _ItIshikawaActionDialog extends StatefulWidget {
  const _ItIshikawaActionDialog({
    this.existing,
    this.initialCategory = ItIshikawaCategory.infrastructure,
  });

  final ItIshikawaActionNode? existing;
  final ItIshikawaCategory initialCategory;

  @override
  State<_ItIshikawaActionDialog> createState() =>
      _ItIshikawaActionDialogState();
}

class _ItIshikawaActionDialogState extends State<_ItIshikawaActionDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late ItIshikawaCategory _category;
  late ItIshikawaActionKind _kind;
  late ItIshikawaActionRisk _risk;
  late bool _automated;
  late final TextEditingController _causeCtrl;
  late final TextEditingController _actionCtrl;
  late final TextEditingController _commandCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _category = e?.category ?? widget.initialCategory;
    _kind = e?.actionKind ?? ItIshikawaActionKind.diagnostic;
    _risk = e?.risk ?? ItIshikawaActionRisk.safe;
    _automated = e?.automated ?? false;
    _causeCtrl = TextEditingController(text: e?.cause ?? '');
    _actionCtrl = TextEditingController(text: e?.actionTitle ?? '');
    _commandCtrl = TextEditingController(text: e?.commandOrProcedure ?? '');
  }

  @override
  void dispose() {
    _causeCtrl.dispose();
    _actionCtrl.dispose();
    _commandCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final node = ItIshikawaActionNode(
      id: widget.existing?.id ?? 'ish_${shortid.generate()}',
      category: _category,
      cause: _causeCtrl.text.trim(),
      actionTitle: _actionCtrl.text.trim(),
      actionKind: _kind,
      risk: _risk,
      commandOrProcedure: _commandCtrl.text.trim(),
      automated: _automated,
    );
    Navigator.of(context).pop(node);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle action Ishikawa IT'
            : 'Modifier l’action Ishikawa IT',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<ItIshikawaCategory>(
                  key: const ValueKey('ishikawa-action-category-field'),
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Branche IT (axe Ishikawa)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final cat in ItIshikawaCategory.values)
                      DropdownMenuItem(
                        value: cat,
                        child: Text(
                          '${cat.label} (${cat.hint})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('ishikawa-action-cause-field'),
                  controller: _causeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Cause / symptôme informatique',
                    hintText: 'Ex. Saturation pool de connexions SQL',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('ishikawa-action-title-field'),
                  controller: _actionCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Action possible *',
                    hintText:
                        'Ex. Inspecter pg_stat_activity et recycler PgBouncer',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<ItIshikawaActionKind>(
                        key: const ValueKey('ishikawa-action-kind-field'),
                        initialValue: _kind,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Type d’action',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final k in ItIshikawaActionKind.values)
                            DropdownMenuItem(
                              value: k,
                              child: Text(
                                k.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _kind = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<ItIshikawaActionRisk>(
                        key: const ValueKey('ishikawa-action-risk-field'),
                        initialValue: _risk,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Niveau de risque',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final r in ItIshikawaActionRisk.values)
                            DropdownMenuItem(
                              value: r,
                              child: Text(
                                r.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _risk = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('ishikawa-action-command-field'),
                  controller: _commandCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Commande CLI, requête ou procédure',
                    hintText: 'Ex. kubectl get pods -A | grep CrashLoop',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  key: const ValueKey('ishikawa-action-auto-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Action automatisée / scriptée'),
                  value: _automated,
                  onChanged: (v) => setState(() => _automated = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ishikawa-action-save-btn'),
          onPressed: _save,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _IshikawaProblemDialog extends StatefulWidget {
  const _IshikawaProblemDialog({required this.currentProblem});

  final String currentProblem;

  @override
  State<_IshikawaProblemDialog> createState() => _IshikawaProblemDialogState();
}

class _IshikawaProblemDialogState extends State<_IshikawaProblemDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.currentProblem);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Problème informatique cible (Tête Ishikawa)'),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          key: const ValueKey('ishikawa-problem-text-field'),
          controller: _ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Effet / incident informatique redouté',
            hintText: 'Ex. Indisponibilité API / Latence p99 > 2s',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ishikawa-problem-save-btn'),
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
