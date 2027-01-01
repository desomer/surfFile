/// Atelier de gestion des tâches récurrentes Run, de leur usage, de leur scope
/// et de leurs actions possibles en diagramme d'Ishikawa IT
/// ([RunRecurringTasksView]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../models/domain_catalog.dart';
import '../../models/run/run_recurring_task.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import 'it_ishikawa_diagram_view.dart';
import 'run_chat_pane.dart';

/// Couleur sémantique associée à une [RunTaskPriority].
Color runTaskPriorityColor(RunTaskPriority priority, ColorScheme colors) =>
    switch (priority) {
      RunTaskPriority.critical => colors.error,
      RunTaskPriority.high => Colors.deepOrange.shade700,
      RunTaskPriority.medium => colors.primary,
      RunTaskPriority.low => colors.outline,
    };

/// Ouvre le formulaire complet de création ou d'édition d'une [RunRecurringTask].
Future<RunRecurringTask?> showRunRecurringTaskDialog(
  BuildContext context, {
  required RunCatalog runCatalog,
  required DomainCatalog domainCatalog,
  RunRecurringTask? existing,
}) => showDialog<RunRecurringTask>(
  context: context,
  builder: (_) => _RunTaskEditDialog(
    runCatalog: runCatalog,
    domainCatalog: domainCatalog,
    existing: existing,
  ),
);

/// Vue complète de gestion des tâches récurrentes Run.
class RunRecurringTasksView extends StatefulWidget {
  /// Crée l'atelier connecté au [controller].
  const RunRecurringTasksView({
    required this.controller,
    this.initialTaskId,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Identifiant optionnel de la tâche à sélectionner à l'ouverture.
  final String? initialTaskId;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<RunRecurringTasksView> createState() => _RunRecurringTasksViewState();
}

enum _RunActiveFilter { all, active, paused }

class _RunRecurringTasksViewState extends State<RunRecurringTasksView> {
  static const String _masterWidthPanelKey = 'run.tasks_master_width';
  static const double _defaultChatFraction = 0.27;
  static const double _defaultMasterWidth = 300.0;
  static const double _minMasterWidth = 230.0;
  static const double _minDetailWidth = 360.0;

  final GlobalKey _outerSplitRowKey = GlobalKey();
  final GlobalKey _splitRowKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();
  double _chatFraction = _defaultChatFraction;
  double _chatDragOffset = SpecSplitHandle.width / 2;
  double _masterDragOffset = SpecSplitHandle.width / 2;

  String? _selectedTaskId;
  String? _lastKnownAiAffectedTaskId;
  String _searchQuery = '';
  _RunActiveFilter _activeFilter = _RunActiveFilter.all;
  RunTaskUsageKind? _usageFilter;
  RunTaskScopeLevel? _scopeFilter;

  @override
  void initState() {
    super.initState();
    _selectedTaskId = widget.initialTaskId;
    _lastKnownAiAffectedTaskId = widget.controller.lastRunAiAffectedTaskId;
  }

  @override
  void didUpdateWidget(covariant RunRecurringTasksView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTaskId != null &&
        widget.initialTaskId != oldWidget.initialTaskId) {
      _selectedTaskId = widget.initialTaskId;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<RunRecurringTask> _filterTasks(List<RunRecurringTask> tasks) {
    final query = _searchQuery.trim().toLowerCase();
    return [
      for (final task in tasks)
        if (_matchesFilters(task, query)) task,
    ];
  }

  bool _matchesFilters(RunRecurringTask task, String query) {
    if (_activeFilter == _RunActiveFilter.active && !task.enabled) return false;
    if (_activeFilter == _RunActiveFilter.paused && task.enabled) return false;
    if (_usageFilter != null && task.usage.kind != _usageFilter) return false;
    if (_scopeFilter != null && task.scope.level != _scopeFilter) return false;
    if (query.isEmpty) return true;
    final haystack = [
      task.code,
      task.title,
      task.description,
      task.usage.purposeSummary,
      task.usage.ownerRole,
      task.scope.scopeNotes,
      task.ishikawa.problemEffect,
      for (final node in task.ishikawa.nodes) '${node.cause} ${node.actionTitle}',
    ].join(' ').toLowerCase();
    return haystack.contains(query);
  }

  Future<void> _createTask() async {
    final created = await showRunRecurringTaskDialog(
      context,
      runCatalog: widget.controller.runCatalog,
      domainCatalog: widget.controller.domainCatalog,
    );
    if (created == null || !mounted) return;
    final saved = await widget.controller.upsertRunTask(created);
    if (!mounted) return;
    setState(() => _selectedTaskId = saved.id);
  }

  Future<void> _editTask(RunRecurringTask task) async {
    final updated = await showRunRecurringTaskDialog(
      context,
      runCatalog: widget.controller.runCatalog,
      domainCatalog: widget.controller.domainCatalog,
      existing: task,
    );
    if (updated == null || !mounted) return;
    await widget.controller.upsertRunTask(updated);
  }

  Future<void> _deleteTask(RunRecurringTask task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer la tâche récurrente ?'),
        content: Text(
          'Voulez-vous supprimer « ${task.displayLabel} » et son diagramme d’Ishikawa associé ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('run-confirm-delete-task-btn'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteRunTask(task.id);
    if (!mounted) return;
    if (_selectedTaskId == task.id) {
      setState(() => _selectedTaskId = null);
    }
  }

  Future<void> _recordExecution(RunRecurringTask task) async {
    final notes = await showDialog<String>(
      context: context,
      builder: (_) => _RecordExecutionDialog(task: task),
    );
    if (notes == null || !mounted) return;
    await widget.controller.recordRunTaskExecution(task.id, notes: notes);
  }

  Future<void> _seedDefaults() async {
    final added = await widget.controller.seedDefaultRunTasks();
    if (!mounted) return;
    final tasks = widget.controller.runCatalog.tasks;
    if (_selectedTaskId == null && tasks.isNotEmpty) {
      setState(() => _selectedTaskId = tasks.first.id);
    }
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added > 0
                ? '$added tâche(s) récurrente(s) SRE ajoutée(s).'
                : 'Les modèles SRE de référence sont déjà présents.',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final runCatalog = widget.controller.runCatalog;
        final domainCatalog = widget.controller.domainCatalog;
        final aiAffectedId = widget.controller.lastRunAiAffectedTaskId;
        if (aiAffectedId != null &&
            aiAffectedId != _lastKnownAiAffectedTaskId) {
          _lastKnownAiAffectedTaskId = aiAffectedId;
          if (runCatalog.taskById(aiAffectedId) != null) {
            _selectedTaskId = aiAffectedId;
          }
        }
        final filtered = _filterTasks(runCatalog.tasks);
        final selectedTask =
            runCatalog.taskById(_selectedTaskId) ??
            (filtered.isNotEmpty
                ? filtered.first
                : (runCatalog.tasks.isNotEmpty
                      ? runCatalog.tasks.first
                      : null));

        final workspace = LayoutBuilder(
          builder: (context, outerConstraints) {
            final totalWidth = outerConstraints.maxWidth;
            final chatCollapsed = _chatFraction <= 0;
            final chatWidth = chatCollapsed
                ? 44.0
                : (totalWidth * _chatFraction).clamp(250.0, 460.0);

            return SpecChatSplitRow(
              key: _outerSplitRowKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: chatWidth,
                  child: chatCollapsed
                      ? _buildCollapsedChatRail(context)
                      : RunChatPane(
                          controller: widget.controller,
                          selectedTask: selectedTask,
                          onCollapse: () => setState(() => _chatFraction = 0),
                          pickAttachments: widget.pickAttachments,
                          pasteAttachments: widget.pasteAttachments,
                          hasClipboardMedia: widget.hasClipboardMedia,
                          pasteClipboardMedia: widget.pasteClipboardMedia,
                        ),
                ),
                if (!chatCollapsed)
                  SpecSplitHandle(
                    key: const ValueKey('run-chat-split-handle'),
                    onDoubleTap: () =>
                        setState(() => _chatFraction = _defaultChatFraction),
                    onHorizontalDragDown: (details) {
                      final box =
                          _outerSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box == null) return;
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      _chatDragOffset = (localX - chatWidth).clamp(
                        0.0,
                        SpecSplitHandle.width,
                      );
                    },
                    onHorizontalDragUpdate: (details) {
                      final box =
                          _outerSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box == null || totalWidth <= 0) return;
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      final nextFraction = (localX - _chatDragOffset) / totalWidth;
                      setState(() {
                        _chatFraction = nextFraction.clamp(0.18, 0.45);
                      });
                    },
                  )
                else
                  const VerticalDivider(width: 1),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const dividerWidth = SpecSplitHandle.width;
                      final availableWidth =
                          (constraints.maxWidth - dividerWidth).clamp(
                            0.0,
                            double.infinity,
                          );
                      final storedWidth =
                          widget.controller.panelWidth(_masterWidthPanelKey) ??
                          _defaultMasterWidth;
                      final masterWidth =
                          availableWidth <= _minMasterWidth + _minDetailWidth
                          ? availableWidth * 0.34
                          : storedWidth.clamp(
                              _minMasterWidth,
                              availableWidth - _minDetailWidth,
                            );

                      return Row(
                        key: _splitRowKey,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            key: const ValueKey('run-tasks-master-pane'),
                            width: masterWidth,
                            child: _buildMasterPane(
                              context,
                              runCatalog: runCatalog,
                              filtered: filtered,
                              selectedId: selectedTask?.id,
                            ),
                          ),
                          SpecSplitHandle(
                            key: const ValueKey('run-tasks-split-handle'),
                            onDoubleTap: () => widget.controller.setPanelWidth(
                              _masterWidthPanelKey,
                              _defaultMasterWidth,
                            ),
                            onHorizontalDragDown: (details) {
                              final box =
                                  _splitRowKey.currentContext?.findRenderObject()
                                      as RenderBox?;
                              if (box != null) {
                                final localX = box
                                    .globalToLocal(details.globalPosition)
                                    .dx;
                                _masterDragOffset = (localX - masterWidth)
                                    .clamp(0.0, SpecSplitHandle.width);
                              } else {
                                _masterDragOffset = SpecSplitHandle.width / 2;
                              }
                            },
                            onHorizontalDragUpdate: (details) {
                              final box =
                                  _splitRowKey.currentContext?.findRenderObject()
                                      as RenderBox?;
                              if (box == null || availableWidth <= 0) return;
                              final localX = box
                                  .globalToLocal(details.globalPosition)
                                  .dx;
                              final maxWidth =
                                  availableWidth >
                                      _minMasterWidth + _minDetailWidth
                                  ? availableWidth - _minDetailWidth
                                  : availableWidth * 0.65;
                              final nextWidth = (localX - _masterDragOffset)
                                  .clamp(_minMasterWidth, maxWidth);
                              widget.controller.setPanelWidth(
                                _masterWidthPanelKey,
                                nextWidth,
                              );
                            },
                          ),
                          Expanded(
                            child: selectedTask == null
                                ? _buildEmptyDetail(context, runCatalog)
                                : _RunTaskDetailPane(
                                    key: ValueKey('run-detail-${selectedTask.id}'),
                                    task: selectedTask,
                                    domainCatalog: domainCatalog,
                                    onToggleEnabled: () => unawaited(
                                      widget.controller.toggleRunTaskEnabled(
                                        selectedTask.id,
                                      ),
                                    ),
                                    onRecordExecution: () =>
                                        _recordExecution(selectedTask),
                                    onEdit: () => _editTask(selectedTask),
                                    onDelete: () => _deleteTask(selectedTask),
                                    onIshikawaChanged: (nextDiagram) =>
                                        unawaited(
                                          widget.controller.upsertRunTask(
                                            selectedTask.copyWith(
                                              ishikawa: nextDiagram,
                                            ),
                                          ),
                                        ),
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
        return SpecChatFocusScope(
          scopeId: (
            widget.controller.workspaceDirectory.path,
            widget.controller.project?.id,
          ),
          items: {
            for (final task in runCatalog.tasks)
              task.id: '${task.code} · ${task.title}',
          },
          child: workspace,
        );
      },
    );
  }

  Widget _buildCollapsedChatRail(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      color: colors.surfaceContainerLow,
      child: Column(
        children: [
          const SizedBox(height: 8),
          IconButton(
            key: const ValueKey('run-chat-expand'),
            tooltip: 'Afficher l’Assistant SRE & Run',
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () =>
                setState(() => _chatFraction = _defaultChatFraction),
          ),
          const SizedBox(height: 8),
          Icon(Icons.autorenew_rounded, size: 18, color: colors.primary),
        ],
      ),
    );
  }

  Widget _buildMasterPane(
    BuildContext context, {
    required RunCatalog runCatalog,
    required List<RunRecurringTask> filtered,
    required String? selectedId,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.autorenew_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tâches récurrentes (${runCatalog.tasks.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('run-seed-defaults-btn'),
                tooltip: 'Charger des modèles SRE/IT types',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                onPressed: SpecForgePrismScope.of(context).canEdit ? _seedDefaults : null,
              ),
              const SizedBox(width: 2),
              FilledButton.icon(
                key: const ValueKey('run-add-task-btn'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: SpecForgePrismScope.of(context).canEdit ? _createTask : null,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Nouvelle'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('run-tasks-search-field'),
            controller: _searchCtrl,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Filtrer tâche, usage, cause Ishikawa…',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _searchQuery = value),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: Text('Toutes (${runCatalog.tasks.length})'),
                selected: _activeFilter == _RunActiveFilter.all,
                onSelected: (_) =>
                    setState(() => _activeFilter = _RunActiveFilter.all),
              ),
              ChoiceChip(
                label: Text('Actives (${runCatalog.activeTasksCount})'),
                selected: _activeFilter == _RunActiveFilter.active,
                onSelected: (_) =>
                    setState(() => _activeFilter = _RunActiveFilter.active),
              ),
              ChoiceChip(
                label: const Text('En pause'),
                selected: _activeFilter == _RunActiveFilter.paused,
                onSelected: (_) =>
                    setState(() => _activeFilter = _RunActiveFilter.paused),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<RunTaskUsageKind?>(
                  key: const ValueKey('run-usage-filter-dropdown'),
                  initialValue: _usageFilter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Usage',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<RunTaskUsageKind?>(
                      value: null,
                      child: Text('Tous usages'),
                    ),
                    for (final kind in RunTaskUsageKind.values)
                      DropdownMenuItem<RunTaskUsageKind?>(
                        value: kind,
                        child: Text(kind.shortLabel),
                      ),
                  ],
                  onChanged: (value) => setState(() => _usageFilter = value),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<RunTaskScopeLevel?>(
                  key: const ValueKey('run-scope-filter-dropdown'),
                  initialValue: _scopeFilter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Scope',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<RunTaskScopeLevel?>(
                      value: null,
                      child: Text('Tous scopes'),
                    ),
                    for (final level in RunTaskScopeLevel.values)
                      DropdownMenuItem<RunTaskScopeLevel?>(
                        value: level,
                        child: Text(level.shortLabel),
                      ),
                  ],
                  onChanged: (value) => setState(() => _scopeFilter = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        runCatalog.isEmpty
                            ? 'Aucune tâche récurrente.\nCréez-en une ou chargez les modèles SRE.'
                            : 'Aucune tâche ne correspond aux filtres actifs.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final task = filtered[index];
                      final isSelected = task.id == selectedId;
                      final priorityColor = runTaskPriorityColor(
                        task.priority,
                        colors,
                      );
                      return InkWell(
                        key: ValueKey('run-task-card-${task.id}'),
                        onTap: () => setState(() => _selectedTaskId = task.id),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colors.primaryContainer.withValues(alpha: 0.45)
                                : colors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? colors.primary
                                  : colors.outlineVariant,
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: priorityColor.withValues(
                                        alpha: 0.14,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${task.code} · ${task.priority.shortLabel}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: priorityColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  const Spacer(),
                                  SpecChatFocusToggle(itemId: task.id),
                                  Icon(
                                    task.enabled
                                        ? Icons.play_circle_filled_rounded
                                        : Icons.pause_circle_outline_rounded,
                                    size: 16,
                                    color: task.enabled
                                        ? Colors.green.shade700
                                        : colors.outline,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                task.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  _MiniTag(label: task.cadence.label),
                                  _MiniTag(label: task.usage.kind.shortLabel),
                                  _MiniTag(label: task.scope.level.shortLabel),
                                  _MiniTag(
                                    label:
                                        '${task.ishikawa.nodes.length} Ishikawa',
                                  ),
                                ],
                              ),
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

  Widget _buildEmptyDetail(BuildContext context, RunCatalog catalog) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      key: const ValueKey('run-tasks-empty-state'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  Icons.autorenew_rounded,
                  size: 30,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                catalog.isEmpty
                    ? 'Aucune tâche récurrente Run configurée'
                    : 'Sélectionnez une tâche récurrente',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Formalisez la cadence, l’usage opérationnel, le scope technique (domaines applicatifs, environnements, applicatifs, couches IT) et les actions possibles sous forme de diagramme d’Ishikawa IT.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('run-empty-create-btn'),
                    onPressed: SpecForgePrismScope.of(context).canEdit ? _createTask : null,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Créer une tâche récurrente'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('run-empty-seed-btn'),
                    onPressed: SpecForgePrismScope.of(context).canEdit ? _seedDefaults : null,
                    icon: const Icon(Icons.auto_fix_high_outlined),
                    label: const Text('Charger 3 modèles SRE'),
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

class _RunTaskDetailPane extends StatelessWidget {
  const _RunTaskDetailPane({
    required this.task,
    required this.domainCatalog,
    required this.onToggleEnabled,
    required this.onRecordExecution,
    required this.onEdit,
    required this.onDelete,
    required this.onIshikawaChanged,
    super.key,
  });

  final RunRecurringTask task;
  final DomainCatalog domainCatalog;
  final VoidCallback onToggleEnabled;
  final VoidCallback onRecordExecution;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<ItIshikawaDiagram> onIshikawaChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final priorityColor = runTaskPriorityColor(task.priority, colors);
    final canEdit = SpecForgePrismScope.of(context).canEdit;

    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Chip(
                                label: Text(task.code),
                                visualDensity: VisualDensity.compact,
                                side: BorderSide(color: priorityColor),
                                labelStyle: theme.textTheme.labelMedium
                                    ?.copyWith(
                                      color: priorityColor,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Chip(
                                avatar: const Icon(
                                  Icons.schedule_rounded,
                                  size: 14,
                                ),
                                label: Text(
                                  task.scheduleExpression.isNotEmpty
                                      ? '${task.cadence.label} · ${task.scheduleExpression}'
                                      : task.cadence.label,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              Chip(
                                label: Text(task.usage.kind.shortLabel),
                                visualDensity: VisualDensity.compact,
                              ),
                              Chip(
                                label: Text(task.scope.level.shortLabel),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            task.title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (task.description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              task.description,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              task.enabled ? 'Active' : 'En pause',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: task.enabled
                                    ? Colors.green.shade700
                                    : colors.outline,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Switch(
                              key: const ValueKey('run-task-enabled-switch'),
                              value: task.enabled,
                              onChanged: canEdit ? (_) => onToggleEnabled() : null,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              key: const ValueKey('run-record-execution-btn'),
                              onPressed: canEdit ? onRecordExecution : null,
                              icon: const Icon(Icons.check_rounded, size: 16),
                              label: Text(
                                'Exécutée (${task.usage.executionCount})',
                              ),
                            ),
                            OutlinedButton.icon(
                              key: const ValueKey('run-edit-task-btn'),
                              onPressed: canEdit ? onEdit : null,
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Modifier'),
                            ),
                            IconButton(
                              key: const ValueKey('run-delete-task-btn'),
                              tooltip: 'Supprimer la tâche',
                              onPressed: canEdit ? onDelete : null,
                              icon: const Icon(Icons.delete_outline_rounded),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TabBar(
                  key: const ValueKey('run-task-detail-tabs'),
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(
                      icon: const Icon(Icons.account_tree_outlined, size: 18),
                      text:
                          'Ishikawa IT & Actions (${task.ishikawa.nodes.length})',
                    ),
                    const Tab(
                      icon: Icon(Icons.analytics_outlined, size: 18),
                      text: 'Usage & Suivi',
                    ),
                    const Tab(
                      icon: Icon(Icons.layers_outlined, size: 18),
                      text: 'Scope & Périmètre',
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ItIshikawaDiagramView(
                    diagram: task.ishikawa,
                    fallbackProblemTitle: task.title,
                    onChanged: onIshikawaChanged,
                  ),
                ),
                _buildUsageTab(context, theme, colors),
                _buildScopeTab(context, theme, colors),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUsageTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final usage = task.usage;
    final lastDate = usage.lastExecutedAt == null
        ? 'Aucune exécution enregistrée'
        : '${usage.lastExecutedAt!.toLocal().toString().substring(0, 16)} (UTC ${usage.lastExecutedAt!.toUtc().hour.toString().padLeft(2, '0')}:${usage.lastExecutedAt!.toUtc().minute.toString().padLeft(2, '0')})';

    return SingleChildScrollView(
      key: const ValueKey('run-usage-tab-view'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetricCard(
                icon: Icons.category_outlined,
                label: 'Catégorie d’usage',
                value: usage.kind.label,
              ),
              _MetricCard(
                icon: Icons.bolt_outlined,
                label: 'Mode d’exécution',
                value: usage.executionMode.label,
              ),
              _MetricCard(
                icon: Icons.timer_outlined,
                label: 'Durée estimée',
                value: '${usage.estimatedDurationMinutes} min',
              ),
              _MetricCard(
                icon: Icons.badge_outlined,
                label: 'Équipe / Rôle responsable',
                value: usage.ownerRole.isEmpty ? 'Non défini' : usage.ownerRole,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Finalité & incidents évités',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    usage.purposeSummary.isNotEmpty
                        ? usage.purposeSummary
                        : 'Aucune finalité renseignée. Cliquez sur Modifier pour documenter à quoi sert cette tâche.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: usage.purposeSummary.isNotEmpty
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Résultat attendu / Critère de succès',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    usage.expectedOutcome.isNotEmpty
                        ? usage.expectedOutcome
                        : 'Aucun critère de succès renseigné.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: usage.expectedOutcome.isNotEmpty
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Historique d’usage (${usage.executionCount} exécution(s))',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text('Dernière exécution : $lastDate'),
                        if (usage.lastExecutionNotes.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Dernier constat : ${usage.lastExecutionNotes}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: SpecForgePrismScope.of(context).canEdit
                        ? onRecordExecution
                        : null,
                    icon: const Icon(Icons.add_task_rounded, size: 18),
                    label: const Text('Consigner une exécution'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final scope = task.scope;
    final domains = [
      for (final id in scope.domainIds)
        domainCatalog.domains.where((d) => d.id == id).firstOrNull?.name ?? id,
    ];
    final environments = [
      for (final id in scope.environmentIds)
        domainCatalog.environments
                .where((e) => e.id == id)
                .firstOrNull
                ?.name ??
            id,
    ];
    final services = [
      for (final id in scope.serviceIds)
        domainCatalog.microservices
                .where((s) => s.id == id)
                .firstOrNull
                ?.name ??
            id,
    ];

    return SingleChildScrollView(
      key: const ValueKey('run-scope-tab-view'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.radar_rounded, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Niveau de portée : ${scope.level.label}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: SpecForgePrismScope.of(context).canEdit
                            ? onEdit
                            : null,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Ajuster le scope'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _ScopeChipSection(
                    title: 'Couches techniques IT',
                    emptyText: 'Aucune couche technique sélectionnée.',
                    labels: [for (final layer in scope.itLayers) layer.label],
                  ),
                  const SizedBox(height: 12),
                  _ScopeChipSection(
                    title: 'Domaines applicatifs ciblés',
                    emptyText: scope.level == RunTaskScopeLevel.global
                        ? 'Tous les domaines applicatifs (scope transverse).'
                        : 'Aucun domaine applicatif spécifique sélectionné.',
                    labels: domains,
                  ),
                  const SizedBox(height: 12),
                  _ScopeChipSection(
                    title: 'Environnements ciblés',
                    emptyText: 'Tous environnements ou non restreint.',
                    labels: environments,
                  ),
                  const SizedBox(height: 12),
                  _ScopeChipSection(
                    title: 'Applicatifs / Services ciblés',
                    emptyText: 'Aucun applicatif spécifique sélectionné.',
                    labels: services,
                  ),
                  if (scope.scopeNotes.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Précisions de périmètre',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(scope.scopeNotes),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScopeChipSection extends StatelessWidget {
  const _ScopeChipSection({
    required this.title,
    required this.emptyText,
    required this.labels,
  });

  final String title;
  final String emptyText;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        if (labels.isEmpty)
          Text(
            emptyText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final label in labels)
                Chip(label: Text(label), visualDensity: VisualDensity.compact),
            ],
          ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 200),
      padding: const EdgeInsets.all(14),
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
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: colors.primary),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
      ),
    );
  }
}

class _RunTaskEditDialog extends StatefulWidget {
  const _RunTaskEditDialog({
    required this.runCatalog,
    required this.domainCatalog,
    this.existing,
  });

  final RunCatalog runCatalog;
  final DomainCatalog domainCatalog;
  final RunRecurringTask? existing;

  @override
  State<_RunTaskEditDialog> createState() => _RunTaskEditDialogState();
}

class _RunTaskEditDialogState extends State<_RunTaskEditDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _codeCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _scheduleCtrl;
  late final TextEditingController _purposeCtrl;
  late final TextEditingController _outcomeCtrl;
  late final TextEditingController _durationCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _scopeNotesCtrl;
  late final TextEditingController _problemEffectCtrl;

  late RunTaskCadence _cadence;
  late RunTaskPriority _priority;
  late bool _enabled;
  late RunTaskUsageKind _usageKind;
  late RunTaskExecutionMode _executionMode;
  late RunTaskScopeLevel _scopeLevel;
  late Set<String> _domainIds;
  late Set<String> _environmentIds;
  late Set<String> _serviceIds;
  late Set<ItScopeLayer> _itLayers;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _codeCtrl = TextEditingController(
      text: e?.code ?? widget.runCatalog.nextCode(),
    );
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _scheduleCtrl = TextEditingController(text: e?.scheduleExpression ?? '');
    _purposeCtrl = TextEditingController(text: e?.usage.purposeSummary ?? '');
    _outcomeCtrl = TextEditingController(text: e?.usage.expectedOutcome ?? '');
    _durationCtrl = TextEditingController(
      text: '${e?.usage.estimatedDurationMinutes ?? 15}',
    );
    _ownerCtrl = TextEditingController(
      text: e?.usage.ownerRole ?? 'SRE / Ops',
    );
    _scopeNotesCtrl = TextEditingController(text: e?.scope.scopeNotes ?? '');
    _problemEffectCtrl = TextEditingController(
      text: e?.ishikawa.problemEffect ?? '',
    );

    _cadence = e?.cadence ?? RunTaskCadence.weekly;
    _priority = e?.priority ?? RunTaskPriority.medium;
    _enabled = e?.enabled ?? true;
    _usageKind = e?.usage.kind ?? RunTaskUsageKind.incidentPrevention;
    _executionMode =
        e?.usage.executionMode ?? RunTaskExecutionMode.semiAutomated;
    _scopeLevel = e?.scope.level ?? RunTaskScopeLevel.global;
    _domainIds = {...?e?.scope.domainIds};
    _environmentIds = {...?e?.scope.environmentIds};
    _serviceIds = {...?e?.scope.serviceIds};
    _itLayers = {...?e?.scope.itLayers};
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _scheduleCtrl.dispose();
    _purposeCtrl.dispose();
    _outcomeCtrl.dispose();
    _durationCtrl.dispose();
    _ownerCtrl.dispose();
    _scopeNotesCtrl.dispose();
    _problemEffectCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final e = widget.existing;
    final duration = int.tryParse(_durationCtrl.text.trim()) ?? 15;
    final now = DateTime.now().toUtc();
    final task = RunRecurringTask(
      id: e?.id ?? 'runtask_${shortid.generate()}',
      code: _codeCtrl.text.trim(),
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      cadence: _cadence,
      scheduleExpression: _scheduleCtrl.text.trim(),
      priority: _priority,
      enabled: _enabled,
      usage: (e?.usage ?? RunTaskUsage.empty).copyWith(
        kind: _usageKind,
        purposeSummary: _purposeCtrl.text.trim(),
        expectedOutcome: _outcomeCtrl.text.trim(),
        executionMode: _executionMode,
        estimatedDurationMinutes: duration.clamp(0, 100000),
        ownerRole: _ownerCtrl.text.trim(),
      ),
      scope: RunTaskScope(
        level: _scopeLevel,
        domainIds: _domainIds.toList(),
        environmentIds: _environmentIds.toList(),
        serviceIds: _serviceIds.toList(),
        itLayers: _itLayers.toList(),
        scopeNotes: _scopeNotesCtrl.text.trim(),
      ),
      ishikawa: (e?.ishikawa ?? ItIshikawaDiagram.empty).copyWith(
        problemEffect: _problemEffectCtrl.text.trim(),
      ),
      createdAt: e?.createdAt ?? now,
      updatedAt: now,
    );
    Navigator.of(context).pop(task);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final domains = widget.domainCatalog.domains;
    final environments = widget.domainCatalog.environments;
    final services = widget.domainCatalog.microservices;

    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle tâche récurrente Run'
            : 'Modifier ${widget.existing!.code}',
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
                Row(
                  children: [
                    SizedBox(
                      width: 130,
                      child: TextFormField(
                        key: const ValueKey('run-dialog-code-field'),
                        controller: _codeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Code',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('run-dialog-title-field'),
                        controller: _titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Titre de la tâche *',
                          hintText:
                              'Ex. Audit certificats TLS & rotation secrets',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Requis' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('run-dialog-desc-field'),
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description opérationnelle',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<RunTaskCadence>(
                        key: const ValueKey('run-dialog-cadence-field'),
                        initialValue: _cadence,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Cadence',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final c in RunTaskCadence.values)
                            DropdownMenuItem(
                              value: c,
                              child: Text(
                                c.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _cadence = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('run-dialog-schedule-field'),
                        controller: _scheduleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Planification / Cron',
                          hintText: 'Ex. Lundi 08:00 UTC',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<RunTaskPriority>(
                        key: const ValueKey('run-dialog-priority-field'),
                        initialValue: _priority,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Priorité',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final p in RunTaskPriority.values)
                            DropdownMenuItem(
                              value: p,
                              child: Text(
                                p.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _priority = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Usage & exploitation',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<RunTaskUsageKind>(
                        key: const ValueKey('run-dialog-usage-kind-field'),
                        initialValue: _usageKind,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Type d’usage',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final u in RunTaskUsageKind.values)
                            DropdownMenuItem(
                              value: u,
                              child: Text(
                                u.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _usageKind = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<RunTaskExecutionMode>(
                        key: const ValueKey('run-dialog-exec-mode-field'),
                        initialValue: _executionMode,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Mode d’exécution',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final m in RunTaskExecutionMode.values)
                            DropdownMenuItem(
                              value: m,
                              child: Text(
                                m.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _executionMode = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        key: const ValueKey('run-dialog-owner-field'),
                        controller: _ownerCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Équipe / Rôle responsable',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('run-dialog-duration-field'),
                        controller: _durationCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Durée (min)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('run-dialog-purpose-field'),
                  controller: _purposeCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Usage détaillé (finalité & pannes évitées)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('run-dialog-outcome-field'),
                  controller: _outcomeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Résultat attendu',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Scope & périmètre IT',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<RunTaskScopeLevel>(
                  key: const ValueKey('run-dialog-scope-level-field'),
                  initialValue: _scopeLevel,
                  decoration: const InputDecoration(
                    labelText: 'Niveau de scope',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final level in RunTaskScopeLevel.values)
                      DropdownMenuItem(value: level, child: Text(level.label)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _scopeLevel = v);
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  'Couches techniques IT',
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final layer in ItScopeLayer.values)
                      FilterChip(
                        label: Text(layer.label),
                        selected: _itLayers.contains(layer),
                        onSelected: (selected) => setState(() {
                          if (selected) {
                            _itLayers.add(layer);
                          } else {
                            _itLayers.remove(layer);
                          }
                        }),
                      ),
                  ],
                ),
                if (domains.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Domaines applicatifs',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final domain in domains)
                        FilterChip(
                          label: Text(domain.name),
                          selected: _domainIds.contains(domain.id),
                          onSelected: (selected) => setState(() {
                            if (selected) {
                              _domainIds.add(domain.id);
                            } else {
                              _domainIds.remove(domain.id);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
                if (environments.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('Environnements', style: theme.textTheme.labelMedium),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final env in environments)
                        FilterChip(
                          label: Text(env.name),
                          selected: _environmentIds.contains(env.id),
                          onSelected: (selected) => setState(() {
                            if (selected) {
                              _environmentIds.add(env.id);
                            } else {
                              _environmentIds.remove(env.id);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
                if (services.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Applicatifs / Services',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final svc in services)
                        FilterChip(
                          label: Text(svc.name),
                          selected: _serviceIds.contains(svc.id),
                          onSelected: (selected) => setState(() {
                            if (selected) {
                              _serviceIds.add(svc.id);
                            } else {
                              _serviceIds.remove(svc.id);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('run-dialog-scope-notes-field'),
                  controller: _scopeNotesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Précisions de scope (cluster, région, tenant…)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Diagramme d’Ishikawa IT',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const ValueKey('run-dialog-problem-field'),
                  controller: _problemEffectCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Problème informatique cible (Tête Ishikawa)',
                    hintText: 'Ex. Panne TLS / Saturation pool SQL',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tâche active'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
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
          key: const ValueKey('run-dialog-save-btn'),
          onPressed: _save,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _RecordExecutionDialog extends StatefulWidget {
  const _RecordExecutionDialog({required this.task});

  final RunRecurringTask task;

  @override
  State<_RecordExecutionDialog> createState() => _RecordExecutionDialogState();
}

class _RecordExecutionDialogState extends State<_RecordExecutionDialog> {
  late final TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _notesCtrl = TextEditingController(
      text: widget.task.usage.lastExecutionNotes,
    );
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Consigner une exécution · ${widget.task.code}'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.task.title,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('run-execution-notes-field'),
              controller: _notesCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Observation / résultat constaté (optionnel)',
                hintText: 'Ex. RAS — 100 % des certificats valides > 45j',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('run-execution-confirm-btn'),
          onPressed: () => Navigator.of(context).pop(_notesCtrl.text),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
