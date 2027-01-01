/// Page « Ce que ce projet change » ([ProjectChangesView]) : ce qui est ajouté,
/// modifié ou laissé en l'état dans l'existant, avec l'avant et l'après.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/feature_closure.dart';
import '../models/implementation_state.dart';
import '../models/spec_forge_project.dart';
import '../services/project_change_analyzer.dart';
import 'workflow_page_widgets.dart';

String _plural(int count, String one, String many) =>
    count <= 1 ? '$count $one' : '$count $many';

Color _stateColor(BuildContext context, ImplementationState state) =>
    switch (state) {
      ImplementationState.toCreate => Theme.of(context).colorScheme.primary,
      ImplementationState.toModify => workflowPendingColor(context),
      ImplementationState.existing => Theme.of(context).colorScheme.outline,
    };

/// Présente les changements de [project].
class ProjectChangesView extends StatefulWidget {
  /// Crée la page.
  const ProjectChangesView({required this.project, this.onOpen, super.key});

  /// Projet affiché.
  final SpecForgeProject project;

  /// Ouvre un élément là où il se modifie ; `null` pendant une réponse de l'IA.
  final ValueChanged<ProjectChange>? onOpen;

  @override
  State<ProjectChangesView> createState() => _ProjectChangesViewState();
}

class _ProjectChangesViewState extends State<ProjectChangesView> {
  late List<ProjectChange> _changes = ProjectChangeAnalyzer.analyze(
    widget.project,
  );
  final _scrollController = ScrollController();

  /// État affiché, ou `null` pour tout ce qui change.
  ImplementationState? _filter;
  String? _featureId;
  final _collapsed = <ClosureArtifactKind>{};
  final _opened = <(String, String)>{};

  @override
  void didUpdateWidget(ProjectChangesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.project, widget.project)) {
      _changes = ProjectChangeAnalyzer.analyze(widget.project);
      if (!_changes.any((c) => c.featureId == _featureId)) _featureId = null;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _copy(List<ProjectChange> changes) async {
    await Clipboard.setData(
      ClipboardData(
        text: ProjectChangeAnalyzer.toMarkdown(widget.project.name, changes),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Résumé copié au format Markdown'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final features = {for (final c in _changes) c.featureId: c.featureLabel};
    final scoped = [
      for (final c in _changes)
        if (_featureId == null || c.featureId == _featureId) c,
    ];
    final visible = [
      for (final c in scoped)
        if (_filter == null
            ? c.state != ImplementationState.existing
            : c.state == _filter)
          c,
    ];
    return Scrollbar(
      controller: _scrollController,
      child: CustomScrollView(
        key: const ValueKey('project-changes-view'),
        controller: _scrollController,
        slivers: [
          workflowPage(
            SliverToBoxAdapter(child: _header(context, scoped, features)),
            top: 24,
          ),
          if (visible.isEmpty)
            workflowPage(SliverToBoxAdapter(child: _empty(context, scoped)))
          else
            for (final kind in const [
              ClosureArtifactKind.businessObject,
              ClosureArtifactKind.businessRule,
              ClosureArtifactKind.requirement,
              ClosureArtifactKind.screen,
            ])
              if ([
                    for (final c in visible)
                      if (c.kind == kind) c,
                  ]
                  case final items when items.isNotEmpty)
                workflowPage(_group(kind, items, features.length > 1)),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _header(
    BuildContext context,
    List<ProjectChange> changes,
    Map<String, String> features,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    int count(ImplementationState state) =>
        changes.where((c) => c.state == state).length;
    final added = count(ImplementationState.toCreate);
    final modified = count(ImplementationState.toModify);
    final kept = count(ImplementationState.existing);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Ce que ce projet change',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            OutlinedButton.icon(
              key: const ValueKey('project-changes-copy'),
              onPressed: added + modified == 0 ? null : () => _copy(changes),
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copier le résumé'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${_plural(added, 'ajout', 'ajouts')}, '
          '${_plural(modified, 'modification', 'modifications')}, '
          '${_plural(kept, 'élément inchangé', 'éléments inchangés')}',
          key: const ValueKey('project-changes-summary'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        WorkflowShareBar([
          for (final (state, value) in [
            (ImplementationState.toCreate, added),
            (ImplementationState.toModify, modified),
            (ImplementationState.existing, kept),
          ])
            (_stateColor(context, state), value),
        ]),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (state, label) in [
              (null, 'Tout ce qui change (${added + modified})'),
              (ImplementationState.toCreate, 'Ajouté ($added)'),
              (ImplementationState.toModify, 'Modifié ($modified)'),
              (ImplementationState.existing, 'Inchangé ($kept)'),
            ])
              ChoiceChip(
                key: ValueKey('project-changes-${state?.name ?? 'all'}'),
                label: Text(label),
                selected: _filter == state,
                onSelected: (_) => setState(() => _filter = state),
              ),
            if (features.length > 1)
              DropdownButton<String?>(
                key: const ValueKey('project-changes-feature'),
                value: _featureId,
                underline: const SizedBox.shrink(),
                items: [
                  const DropdownMenuItem(child: Text('Toutes les features')),
                  for (final MapEntry(:key, :value) in features.entries)
                    DropdownMenuItem(value: key, child: Text(value)),
                ],
                onChanged: (id) => setState(() => _featureId = id),
              ),
          ],
        ),
        const SizedBox(height: 18),
      ],
    );
  }

  Widget _empty(BuildContext context, List<ProjectChange> changes) {
    final theme = Theme.of(context);
    final (title, message) = changes.isEmpty
        ? (
            'Rien à comparer pour l’instant',
            'Objets, règles, exigences et écrans apparaîtront ici dès leur '
                'création.',
          )
        : _filter == null
        ? (
            'Ce projet ne change encore rien',
            'Tout ce qu’il contient existe déjà. Modifiez un élément ou '
                'ajoutez-en un : il apparaîtra ici.',
          )
        : ('Aucun élément dans cette catégorie', 'Choisissez un autre filtre.');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(
            Icons.difference_outlined,
            size: 44,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(
    ClosureArtifactKind kind,
    List<ProjectChange> items,
    bool showFeature,
  ) {
    final (icon, title) = switch (kind) {
      ClosureArtifactKind.businessObject => (
        Icons.data_object_rounded,
        'Objets métier',
      ),
      ClosureArtifactKind.businessRule => (
        Icons.gavel_rounded,
        'Règles de gestion',
      ),
      ClosureArtifactKind.requirement => (
        Icons.checklist_rounded,
        'Exigences',
      ),
      ClosureArtifactKind.screen => (Icons.web_rounded, 'Écrans'),
    };
    return WorkflowGroup(
      headerKey: ValueKey('project-changes-group-${kind.name}'),
      icon: icon,
      title: title,
      summary: '${items.length}',
      expanded: !_collapsed.contains(kind),
      onToggle: () => setState(
        () => _collapsed.contains(kind)
            ? _collapsed.remove(kind)
            : _collapsed.add(kind),
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final change = items[index];
        final key = (change.featureId, change.id);
        final onOpen = widget.onOpen;
        return _ChangeRow(
          key: ValueKey('project-change-${change.featureId}-${change.id}'),
          change: change,
          showFeature: showFeature,
          isOpen: _opened.contains(key),
          onToggle: () => setState(
            () => _opened.contains(key)
                ? _opened.remove(key)
                : _opened.add(key),
          ),
          onOpen: onOpen == null ? null : () => onOpen(change),
        );
      },
    );
  }
}

class _ChangeRow extends StatelessWidget {
  const _ChangeRow({
    required this.change,
    required this.showFeature,
    required this.isOpen,
    required this.onToggle,
    required this.onOpen,
    super.key,
  });

  final ProjectChange change;
  final bool showFeature;
  final bool isOpen;
  final VoidCallback onToggle;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final color = _stateColor(context, change.state);
    final isModified = change.state == ImplementationState.toModify;
    final detail = [
      if (showFeature) change.featureLabel,
      if (isModified)
        change.fields.isEmpty
            ? 'déclaré à modifier, sans détail'
            : _plural(
                change.fields.length,
                'propriété modifiée',
                'propriétés modifiées',
              ),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: change.fields.isEmpty ? null : onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  switch (change.state) {
                    ImplementationState.toCreate => Icons.add_circle_rounded,
                    ImplementationState.toModify => Icons.edit_rounded,
                    ImplementationState.existing =>
                      Icons.check_circle_outline_rounded,
                  },
                  size: 18,
                  color: color,
                  semanticLabel: change.state.label,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        change.code.isEmpty
                            ? change.label
                            : '${change.code} · ${change.label}',
                        style: theme.textTheme.bodyLarge,
                      ),
                      if (detail.isNotEmpty)
                        Text(
                          detail,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (change.fields.isNotEmpty)
                  Icon(
                    isOpen
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                IconButton(
                  tooltip: 'Ouvrir ${change.label}',
                  visualDensity: VisualDensity.compact,
                  onPressed: onOpen,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                ),
              ],
            ),
          ),
        ),
        if (isOpen && change.fields.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(30, 4, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                for (final field in change.fields) _FieldDiff(field: field),
              ],
            ),
          ),
      ],
    );
  }
}

/// Avant et après d'une propriété, côte à côte.
class _FieldDiff extends StatelessWidget {
  const _FieldDiff({required this.field});

  final ProjectFieldChange field;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget side(String caption, String text, Color tint, {bool struck = false}) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  caption,
                  style: theme.textTheme.labelSmall?.copyWith(color: tint),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  text.isEmpty ? '—' : text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: text.isEmpty ? colors.onSurfaceVariant : null,
                    decoration: struck && text.isNotEmpty
                        ? TextDecoration.lineThrough
                        : null,
                    decorationColor: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          field.label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              side('Avant', field.before, colors.error, struck: true),
              const SizedBox(width: 10),
              side('Après', field.after, colors.primary),
            ],
          ),
        ),
      ],
    );
  }
}
