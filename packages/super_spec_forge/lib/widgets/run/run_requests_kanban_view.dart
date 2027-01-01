/// Vue Kanban Drag & Drop des demandes Run avec limites WIP, âge dans le statut,
/// alertes SLA et indicateurs de blocage ([RunRequestsKanbanView]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/run/run_recurring_task.dart';
import '../../models/run/run_request.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_glass.dart';

/// Tableau Kanban interactif par statut de cycle de vie.
class RunRequestsKanbanView extends StatefulWidget {
  /// Crée la vue Kanban des demandes Run.
  const RunRequestsKanbanView({
    required this.requests,
    required this.runCatalog,
    required this.onSelectRequest,
    required this.onChangeStatus,
    required this.onUpdateWipLimits,
    required this.typeColorFor,
    required this.impactColorFor,
    required this.levelColorFor,
    required this.statusColorFor,
    this.hideClosed = false,
    this.onHideClosedChanged,
    super.key,
  });

  /// Demandes filtrées à afficher.
  final List<RunRequest> requests;

  /// Catalogue complet (limites WIP et détection des blocages).
  final RunCatalog runCatalog;

  /// Callback au clic sur une carte pour inspecter sa fiche détaillée.
  final ValueChanged<RunRequest> onSelectRequest;

  /// Callback lors d'un glisser-déposer ou changement de statut manuel.
  final void Function(RunRequest request, RunRequestStatus nextStatus)
  onChangeStatus;

  /// Callback de sauvegarde des limites WIP par colonne.
  final ValueChanged<Map<RunRequestStatus, int>> onUpdateWipLimits;

  /// Résolveurs de couleurs sémantiques partagés avec l'atelier.
  final Color Function(RunRequestType, ColorScheme) typeColorFor;
  final Color Function(RunImpactLevel, ColorScheme) impactColorFor;
  final Color Function(RunRequestLevel, ColorScheme) levelColorFor;
  final Color Function(RunRequestStatus, ColorScheme) statusColorFor;

  /// Masquer les colonnes Résolues / Rejetées (synchronisable par outil IA).
  final bool hideClosed;

  /// Callback déclenchée lors du basculement de [hideClosed].
  final ValueChanged<bool>? onHideClosedChanged;

  @override
  State<RunRequestsKanbanView> createState() => _RunRequestsKanbanViewState();
}

class _RunRequestsKanbanViewState extends State<RunRequestsKanbanView> {
  late bool _hideClosed;

  @override
  void initState() {
    super.initState();
    _hideClosed = widget.hideClosed;
  }

  @override
  void didUpdateWidget(covariant RunRequestsKanbanView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hideClosed != oldWidget.hideClosed) {
      _hideClosed = widget.hideClosed;
    }
  }

  Future<void> _editWipLimits() async {
    final result = await showDialog<Map<RunRequestStatus, int>>(
      context: context,
      builder: (_) => _WipLimitsDialog(runCatalog: widget.runCatalog),
    );
    if (result != null) {
      widget.onUpdateWipLimits(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statuses = _hideClosed
        ? RunRequestStatus.values.where((s) => s.isOpen).toList()
        : RunRequestStatus.values;

    final overWipCount = statuses.where((s) {
      final limit = widget.runCatalog.wipLimitFor(s);
      if (limit == null) return false;
      final count = widget.requests.where((r) => r.status == s).length;
      return count > limit;
    }).length;

    return Column(
      key: const ValueKey('run-requests-kanban-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Text(
                    'Vue Kanban · Glisser-déposer pour changer de statut',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (overWipCount > 0)
                    Container(
                      key: const ValueKey('kanban-wip-alert-banner'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$overWipCount colonne(s) en dépassement WIP',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ),
                ],
              ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('kanban-wip-limits-button'),
                    onPressed: _editWipLimits,
                    icon: const Icon(Icons.speed_outlined, size: 16),
                    label: const Text('Limites WIP'),
                  ),
                  FilterChip(
                    key: const ValueKey('kanban-hide-closed-chip'),
                    label: const Text('Masquer Résolues / Rejetées'),
                    selected: _hideClosed,
                    onSelected: (v) {
                      setState(() => _hideClosed = v);
                      widget.onHideClosedChanged?.call(v);
                    },
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                for (final status in statuses)
                  _buildColumn(
                    context,
                    status: status,
                    items: widget.requests
                        .where((r) => r.status == status)
                        .toList(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildColumn(
    BuildContext context, {
    required RunRequestStatus status,
    required List<RunRequest> items,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = widget.statusColorFor(status, colors);
    final wipLimit = widget.runCatalog.wipLimitFor(status);
    final isOverWip = wipLimit != null && items.length > wipLimit;

    return DragTarget<RunRequest>(
      key: ValueKey('kanban-drop-${status.name}'),
      onWillAcceptWithDetails: (details) => details.data.status != status,
      onAcceptWithDetails: (details) =>
          widget.onChangeStatus(details.data, status),
      builder: (context, candidateData, rejectedData) {
        final isHovering = candidateData.isNotEmpty;
        return AnimatedContainer(
          key: ValueKey('kanban-column-${status.name}'),
          duration: const Duration(milliseconds: 140),
          width: 292,
          decoration: BoxDecoration(
            color: isHovering
                ? accent.withValues(alpha: 0.12)
                : (isOverWip
                      ? colors.errorContainer.withValues(alpha: 0.18)
                      : colors.surfaceContainerLow),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isHovering
                  ? accent
                  : (isOverWip ? colors.error : colors.outlineVariant),
              width: isHovering || isOverWip ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: (isOverWip ? colors.error : accent).withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: isOverWip ? colors.error : accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        status.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isOverWip ? colors.error : accent,
                        ),
                      ),
                    ),
                    if (isOverWip)
                      Tooltip(
                        message:
                            'Limite WIP dépassée (${items.length}/$wipLimit)',
                        child: Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: colors.error,
                        ),
                      ),
                    Container(
                      key: ValueKey('kanban-wip-badge-${status.name}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: (isOverWip ? colors.error : accent).withValues(
                          alpha: 0.18,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        wipLimit == null
                            ? '${items.length}'
                            : '${items.length}/$wipLimit',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: isOverWip ? colors.error : accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(
                          isHovering ? 'Déposer ici' : 'Aucune demande',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isHovering
                                ? accent
                                : colors.onSurfaceVariant,
                            fontWeight: isHovering
                                ? FontWeight.w700
                                : FontWeight.normal,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(10),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) =>
                            _buildDraggableCard(context, items[index]),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDraggableCard(BuildContext context, RunRequest req) {
    final card = _buildCardContent(context, req);
    return Draggable<RunRequest>(
      data: req,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(width: 272, child: card),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: card),
      child: card,
    );
  }

  Widget _buildCardContent(BuildContext context, RunRequest req) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final typeColor = widget.typeColorFor(req.type, colors);
    final age = req.ageInCurrentStatus();
    final isStagnant = req.isStagnant();
    final isSlaBreached = req.isSlaBreached();
    final isBlocked = widget.runCatalog.isRequestBlocked(req);

    return Card(
      key: ValueKey('kanban-card-${req.id}'),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: SpecForgeGlass.borderRadius,
        side: BorderSide(
          color: isSlaBreached
              ? colors.error
              : (isBlocked ? Colors.deepOrange.shade600 : SpecForgeGlass.border(colors)),
          width: isSlaBreached || isBlocked ? 1.3 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => widget.onSelectRequest(req),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Row(
                spacing: 4,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: typeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${req.code} · ${req.type.shortCode}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: typeColor,
                        ),
                      ),
                    ),
                  ),
                  Tooltip(
                    message:
                        'Dans le statut « ${req.status.label} » depuis ${RunRequest.formatShortDuration(age)}',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 12,
                          color: isStagnant
                              ? Colors.deepOrange.shade700
                              : colors.onSurfaceVariant,
                        ),
                        Text(
                          RunRequest.formatShortDuration(age),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: isStagnant
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: isStagnant
                                ? Colors.deepOrange.shade700
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: PopupMenuButton<RunRequestStatus>(
                      tooltip: 'Changer le statut',
                      icon: const Icon(Icons.more_horiz_rounded, size: 16),
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      onSelected: (next) => widget.onChangeStatus(req, next),
                      itemBuilder: (_) => [
                        for (final s in RunRequestStatus.values)
                          PopupMenuItem<RunRequestStatus>(
                            value: s,
                            enabled: s != req.status,
                            child: Text('Déplacer → ${s.label}'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      req.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SpecChatFocusToggle(itemId: req.id),
                ],
              ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  _CardBadge(
                    label: 'B:${req.impact.business.yamlLabel}',
                    color: widget.impactColorFor(req.impact.business, colors),
                  ),
                  _CardBadge(
                    label: 'T:${req.impact.technical.yamlLabel}',
                    color: widget.impactColorFor(req.impact.technical, colors),
                  ),
                  _CardBadge(
                    label: 'C:${req.complexity.label}',
                    color: widget.levelColorFor(req.complexity, colors),
                  ),
                  _CardBadge(
                    label: 'R:${req.risk.label}',
                    color: widget.levelColorFor(req.risk, colors),
                  ),
                  if (isSlaBreached)
                    _CardBadge(label: 'SLA!', color: colors.error),
                  if (isBlocked)
                    _CardBadge(
                      label: 'Bloquée',
                      color: Colors.deepOrange.shade700,
                    ),
                  if (req.subtasks.isNotEmpty)
                    _CardBadge(
                      label:
                          '✓ ${req.completedSubtasksCount}/${req.subtasks.length}',
                      color: req.completedSubtasksCount == req.subtasks.length
                          ? Colors.green.shade700
                          : colors.primary,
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

class _WipLimitsDialog extends StatefulWidget {
  const _WipLimitsDialog({required this.runCatalog});

  final RunCatalog runCatalog;

  @override
  State<_WipLimitsDialog> createState() => _WipLimitsDialogState();
}

class _WipLimitsDialogState extends State<_WipLimitsDialog> {
  late final Map<RunRequestStatus, TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = <RunRequestStatus, TextEditingController>{
      for (final status in RunRequestStatus.values)
        status: TextEditingController(
          text: widget.runCatalog.wipLimitFor(status)?.toString() ?? '',
        ),
    };
  }

  @override
  void dispose() {
    for (final ctrl in _controllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('kanban-wip-limits-dialog'),
      title: const Text('Configurer les limites WIP par colonne'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              const Text(
                'Définissez un nombre maximal de demandes par colonne (laissez vide ou 0 pour illimité). '
                'Une alerte visuelle apparaît dès que la limite WIP est dépassée.',
              ),
              for (final status in RunRequestStatus.values)
                Row(
                  spacing: 12,
                  children: [
                    Expanded(child: Text(status.label)),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        key: ValueKey('wip-limit-field-${status.name}'),
                        controller: _controllers[status],
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: '∞',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('kanban-wip-limits-save'),
          onPressed: () {
            final next = <RunRequestStatus, int>{};
            for (final status in RunRequestStatus.values) {
              final parsed = int.tryParse(_controllers[status]!.text.trim());
              if (parsed != null && parsed > 0) {
                next[status] = parsed;
              }
            }
            Navigator.of(context).pop(next);
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _CardBadge extends StatelessWidget {
  const _CardBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
