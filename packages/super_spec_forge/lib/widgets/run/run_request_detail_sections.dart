/// Sections détaillées enrichies pour une fiche demande Run : SLA & détails
/// contextuels par type, sous-tâches / checklist, liens typés entre demandes
/// et fil d'activité / commentaires de triage.
library;

import 'package:material_ui/material_ui.dart';

import '../../models/run/run_recurring_task.dart';
import '../../models/run/run_request.dart';
import 'run_requests_view.dart';

/// Carte de suivi SLA, Cycle Time / MTTR et champs contextuels propres au type.
class RunRequestSlaAndContextCard extends StatelessWidget {
  /// Crée la carte SLA & détails contextuels.
  const RunRequestSlaAndContextCard({
    required this.request,
    super.key,
  });

  /// Demande à afficher.
  final RunRequest request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final age = request.ageInCurrentStatus();
    final cycle = request.cycleTime();
    final slaTarget = request.effectiveSlaTargetHours;
    final remaining = request.slaRemaining();
    final breached = request.isSlaBreached();
    final stagnant = request.isStagnant();
    final contextEntries = request.typeDetails.entriesFor(request.type);

    return Card(
      key: const ValueKey('run-request-sla-context-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: breached ? colors.error : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(
                  Icons.timer_outlined,
                  size: 18,
                  color: breached ? colors.error : colors.primary,
                ),
                Expanded(
                  child: Text(
                    'SLA, Cycle Time & Détails ${request.type.label}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _TimingPill(
                  icon: Icons.schedule_rounded,
                  label:
                      'Dans « ${request.status.shortLabel} » : ${RunRequest.formatShortDuration(age)}',
                  accent: stagnant ? Colors.deepOrange.shade700 : colors.primary,
                  highlight: stagnant,
                ),
                _TimingPill(
                  icon: Icons.timelapse_rounded,
                  label: request.resolvedAt != null
                      ? 'MTTR / Cycle : ${RunRequest.formatShortDuration(cycle)}'
                      : 'Ouverte depuis : ${RunRequest.formatShortDuration(cycle)}',
                  accent: colors.secondary,
                ),
                if (slaTarget != null)
                  _TimingPill(
                    icon: breached
                        ? Icons.error_outline_rounded
                        : Icons.verified_outlined,
                    label: breached
                        ? 'SLA ${slaTarget}h DÉPASSÉ (+${RunRequest.formatShortDuration(-(remaining ?? Duration.zero))})'
                        : (request.status.isOpen && remaining != null
                              ? 'SLA ${slaTarget}h · reste ${RunRequest.formatShortDuration(remaining)}'
                              : 'SLA ${slaTarget}h · Clôturée'),
                    accent: breached ? colors.error : Colors.green.shade700,
                    highlight: breached,
                  ),
              ],
            ),
            if (contextEntries.isNotEmpty) ...[
              const Divider(height: 1),
              Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  for (final entry in contextEntries)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 200),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            entry.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          SelectableText(
                            entry.value,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Section checklist de sous-tâches avec ajout inline et barre de progression.
class RunRequestSubtasksCard extends StatefulWidget {
  /// Crée la section sous-tâches.
  const RunRequestSubtasksCard({
    required this.request,
    required this.onAddSubtask,
    required this.onToggleSubtask,
    required this.onDeleteSubtask,
    this.onOpenWizardTarget,
    this.onUpdateSubtaskWizardTarget,
    super.key,
  });

  /// Demande concernée.
  final RunRequest request;

  /// Callback d'ajout d'une sous-tâche `(title, owner)`.
  final void Function(String title, String owner) onAddSubtask;

  /// Callback de bascule `done` par `subtaskId`.
  final ValueChanged<String> onToggleSubtask;

  /// Callback de suppression par `subtaskId`.
  final ValueChanged<String> onDeleteSubtask;

  /// Callback optionnel pour ouvrir directement l'atelier `super_spec_forge`
  /// associé à une sous-tâche.
  final ValueChanged<SpecForgeTaskTarget>? onOpenWizardTarget;

  /// Callback optionnel pour épingler/modifier l'atelier associé à une
  /// sous-tâche (`null` réinitialise la suggestion automatique).
  final void Function(String subtaskId, SpecForgeTaskTarget? target)?
  onUpdateSubtaskWizardTarget;

  @override
  State<RunRequestSubtasksCard> createState() => _RunRequestSubtasksCardState();
}

class _RunRequestSubtasksCardState extends State<RunRequestSubtasksCard> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _ownerCtrl = TextEditingController();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _ownerCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    widget.onAddSubtask(title, _ownerCtrl.text.trim());
    _titleCtrl.clear();
    _ownerCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subtasks = widget.request.subtasks;
    final done = widget.request.completedSubtasksCount;

    return Card(
      key: const ValueKey('run-request-subtasks-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(Icons.checklist_rounded, size: 18, color: colors.primary),
                Expanded(
                  child: Text(
                    'Sous-tâches & checklist de résolution',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (subtasks.isNotEmpty)
                  Text(
                    '$done / ${subtasks.length}',
                    key: const ValueKey('run-request-subtasks-counter'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
              ],
            ),
            if (subtasks.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: widget.request.subtasksProgress,
                  minHeight: 6,
                ),
              ),
            for (final sub in subtasks)
              Builder(
                builder: (context) {
                  final targets = sub.effectiveWizardTargets(widget.request);
                  final isPinned = sub.wizardTarget != null;
                  return Row(
                    key: ValueKey('run-request-subtask-${sub.id}'),
                    spacing: 6,
                    children: [
                      Checkbox(
                        value: sub.done,
                        visualDensity: VisualDensity.compact,
                        onChanged: (_) => widget.onToggleSubtask(sub.id),
                      ),
                      Expanded(
                        child: Text(
                          sub.title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            decoration: sub.done
                                ? TextDecoration.lineThrough
                                : null,
                            color: sub.done ? colors.onSurfaceVariant : null,
                          ),
                        ),
                      ),
                      if (targets.isNotEmpty)
                        Flexible(
                          flex: 0,
                          child: Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            alignment: WrapAlignment.end,
                            children: [
                              for (final target in targets)
                                _SubtaskWorkshopLinkChip(
                                  key: ValueKey(
                                    'subtask-${sub.id}-wizard-${target.name}',
                                  ),
                                  target: target,
                                  isPinned: isPinned,
                                  onTap: widget.onOpenWizardTarget == null
                                      ? null
                                      : () => widget.onOpenWizardTarget!(target),
                                ),
                            ],
                          ),
                        ),
                      if (widget.onUpdateSubtaskWizardTarget != null)
                        _SubtaskWorkshopPickerButton(
                          key: ValueKey('subtask-${sub.id}-wizard-picker'),
                          subtask: sub,
                          parentRequest: widget.request,
                          onSelected: (target) =>
                              widget.onUpdateSubtaskWizardTarget!(
                                sub.id,
                                target,
                              ),
                        ),
                      if (sub.owner.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            sub.owner,
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      IconButton(
                        tooltip: 'Supprimer la sous-tâche',
                        icon: const Icon(Icons.close_rounded, size: 16),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => widget.onDeleteSubtask(sub.id),
                      ),
                    ],
                  );
                },
              ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const ValueKey('run-request-subtask-input'),
                    controller: _titleCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Nouvelle sous-tâche / action…',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: TextField(
                    controller: _ownerCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Rôle (opt.)',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('run-request-subtask-add-button'),
                  onPressed: _submit,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Ajouter'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Section des liens typés entre demandes Run (`blocks`, `causes`, `duplicates`…).
class RunRequestRelationsCard extends StatefulWidget {
  /// Crée la section des liens typés entre demandes.
  const RunRequestRelationsCard({
    required this.request,
    required this.runCatalog,
    required this.onSelectTargetRequest,
    required this.onAddRelation,
    required this.onRemoveRelation,
    super.key,
  });

  /// Demande courante.
  final RunRequest request;

  /// Catalogue complet permettant de résoudre les liens sortants et inverses.
  final RunCatalog runCatalog;

  /// Callback pour naviguer vers une demande liée.
  final ValueChanged<RunRequest> onSelectTargetRequest;

  /// Callback d'ajout d'une relation `(targetId, kind)`.
  final void Function(String targetRequestId, RunRequestLinkKind kind)
  onAddRelation;

  /// Callback de suppression d'une relation `(targetId, kind)`.
  final void Function(String targetRequestId, RunRequestLinkKind kind)
  onRemoveRelation;

  @override
  State<RunRequestRelationsCard> createState() =>
      _RunRequestRelationsCardState();
}

class _RunRequestRelationsCardState extends State<RunRequestRelationsCard> {
  RunRequestLinkKind _selectedKind = RunRequestLinkKind.relatesTo;
  String? _selectedTargetId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final relations = widget.runCatalog.resolvedRelationsFor(widget.request.id);
    final isBlocked = widget.runCatalog.isRequestBlocked(widget.request);
    final candidates = widget.runCatalog.requests
        .where((r) => r.id != widget.request.id)
        .toList();
    final effectiveTarget = candidates.any((c) => c.id == _selectedTargetId)
        ? _selectedTargetId
        : candidates.firstOrNull?.id;

    return Card(
      key: const ValueKey('run-request-relations-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isBlocked ? Colors.deepOrange.shade600 : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(
                  Icons.device_hub_rounded,
                  size: 18,
                  color: isBlocked
                      ? Colors.deepOrange.shade700
                      : colors.primary,
                ),
                Expanded(
                  child: Text(
                    'Liens typés entre demandes (${relations.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (isBlocked)
                  Container(
                    key: const ValueKey('run-request-blocked-badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Bloquée',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.deepOrange.shade700,
                      ),
                    ),
                  ),
              ],
            ),
            if (relations.isEmpty)
              Text(
                'Aucun lien typé (Bloque, Provoque, Duplique, Liée à).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final rel in relations)
                    InputChip(
                      key: ValueKey(
                        'run-request-rel-${rel.kind.name}-${rel.other.id}',
                      ),
                      avatar: Icon(
                        rel.kind == RunRequestLinkKind.isBlockedBy ||
                                rel.kind == RunRequestLinkKind.blocks
                            ? Icons.block_rounded
                            : Icons.link_rounded,
                        size: 15,
                      ),
                      label: Text(
                        '${rel.kind.label} : ${rel.other.code} · ${rel.other.title} (${rel.other.status.shortLabel})',
                      ),
                      onPressed: () => widget.onSelectTargetRequest(rel.other),
                      onDeleted: () => widget.onRemoveRelation(
                        rel.other.id,
                        rel.kind,
                      ),
                    ),
                ],
              ),
            if (candidates.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 195,
                    child: DropdownButtonFormField<RunRequestLinkKind>(
                      key: const ValueKey('run-request-relation-kind-select'),
                      initialValue: _selectedKind,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Relation',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        for (final kind in RunRequestLinkKind.values)
                          DropdownMenuItem(
                            value: kind,
                            child: Text(
                              kind.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedKind = v);
                      },
                    ),
                  ),
                  SizedBox(
                    width: 280,
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('run-request-relation-target-select'),
                      initialValue: effectiveTarget,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Demande cible',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        for (final c in candidates)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.displayLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _selectedTargetId = v),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('run-request-relation-add-button'),
                    onPressed: effectiveTarget == null
                        ? null
                        : () => widget.onAddRelation(
                            effectiveTarget,
                            _selectedKind,
                          ),
                    icon: const Icon(Icons.add_link_rounded, size: 16),
                    label: const Text('Lier'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Section journal d'activité horodaté et ajout de commentaires de triage.
class RunRequestActivityCard extends StatefulWidget {
  /// Crée la section d'activité et commentaires.
  const RunRequestActivityCard({
    required this.request,
    required this.onAddComment,
    super.key,
  });

  /// Demande courante.
  final RunRequest request;

  /// Callback d'ajout d'un commentaire `(comment, author)`.
  final void Function(String comment, String author) onAddComment;

  @override
  State<RunRequestActivityCard> createState() => _RunRequestActivityCardState();
}

class _RunRequestActivityCardState extends State<RunRequestActivityCard> {
  final TextEditingController _commentCtrl = TextEditingController();
  final TextEditingController _authorCtrl = TextEditingController();

  @override
  void dispose() {
    _commentCtrl.dispose();
    _authorCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    widget.onAddComment(text, _authorCtrl.text.trim());
    _commentCtrl.clear();
  }

  IconData _iconFor(RunRequestActivityKind kind) => switch (kind) {
    RunRequestActivityKind.created => Icons.add_circle_outline_rounded,
    RunRequestActivityKind.comment => Icons.chat_bubble_outline_rounded,
    RunRequestActivityKind.statusChange => Icons.swap_horiz_rounded,
    RunRequestActivityKind.qualificationChange => Icons.tune_rounded,
    RunRequestActivityKind.subtaskChange => Icons.checklist_rounded,
    RunRequestActivityKind.linkChange => Icons.link_rounded,
    RunRequestActivityKind.threeAmigos => Icons.groups_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries = widget.request.activities.reversed.toList();

    return Card(
      key: const ValueKey('run-request-activity-card'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(Icons.history_rounded, size: 18, color: colors.primary),
                Expanded(
                  child: Text(
                    'Activité & commentaires de triage (${entries.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const ValueKey('run-request-comment-input'),
                    controller: _commentCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Ajouter un commentaire de triage ou suivi…',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: TextField(
                    controller: _authorCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Auteur (opt.)',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('run-request-comment-send-button'),
                  onPressed: _submit,
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: const Text('Commenter'),
                ),
              ],
            ),
            if (entries.isEmpty)
              Text(
                'Aucune activité enregistrée pour le moment.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  for (final entry in entries)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: entry.kind == RunRequestActivityKind.comment
                            ? colors.primaryContainer.withValues(alpha: 0.22)
                            : colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: [
                          Icon(
                            _iconFor(entry.kind),
                            size: 16,
                            color: entry.kind == RunRequestActivityKind.comment
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 2,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    Text(
                                      entry.author,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      entry.kind.label,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(color: colors.primary),
                                    ),
                                    Text(
                                      entry.timestamp
                                          .toLocal()
                                          .toString()
                                          .substring(0, 16),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                                SelectableText(
                                  entry.message,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _TimingPill extends StatelessWidget {
  const _TimingPill({
    required this.icon,
    required this.label,
    required this.accent,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: highlight ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent.withValues(alpha: highlight ? 0.55 : 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Icon(icon, size: 14, color: accent),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _SubtaskWorkshopLinkChip extends StatelessWidget {
  const _SubtaskWorkshopLinkChip({
    required this.target,
    required this.isPinned,
    this.onTap,
    super.key,
  });

  final SpecForgeTaskTarget target;
  final bool isPinned;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = specForgeTaskSpaceColor(target.space, colors);
    final hint = isPinned
        ? 'Atelier lié : ${target.space.label} › ${target.label}\n${target.description}'
        : 'Atelier suggéré : ${target.space.label} › ${target.label}\n${target.description}';

    return Tooltip(
      message: hint,
      child: Material(
        color: accent.withValues(alpha: isPinned ? 0.14 : 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(
            color: accent.withValues(alpha: isPinned ? 0.55 : 0.28),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Icon(
                  specForgeTaskTargetIcon(target),
                  size: 12,
                  color: accent,
                ),
                Text(
                  target.shortLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.open_in_new_rounded,
                    size: 11,
                    color: accent.withValues(alpha: 0.85),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubtaskWorkshopPickerButton extends StatelessWidget {
  const _SubtaskWorkshopPickerButton({
    required this.subtask,
    required this.parentRequest,
    required this.onSelected,
    super.key,
  });

  final RunRequestSubtask subtask;
  final RunRequest parentRequest;
  final ValueChanged<SpecForgeTaskTarget?> onSelected;

  static const String _autoSentinel = '__auto__';
  static const String _browseSentinel = '__browse__';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final suggestions = SpecForgeTaskTarget.suggestForSubtask(
      title: subtask.title,
      owner: subtask.owner,
      parentRequest: parentRequest,
    );
    final pinned = subtask.wizardTarget;

    return Tooltip(
      message: 'Choisir / épingler l’atelier SpecForge de cette sous-tâche',
      child: PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        iconSize: 15,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        icon: Icon(
          pinned != null ? Icons.push_pin_rounded : Icons.tune_rounded,
          size: 14,
          color: pinned != null ? colors.primary : colors.onSurfaceVariant,
        ),
        onSelected: (value) async {
          if (value == _autoSentinel) {
            onSelected(null);
            return;
          }
          if (value == _browseSentinel) {
            final chosen = await showDialog<SpecForgeTaskTarget>(
              context: context,
              builder: (_) => _SubtaskSingleWizardPickerDialog(
                initialTarget: pinned,
                recommendedTargets: suggestions,
              ),
            );
            if (chosen != null) {
              onSelected(chosen);
            }
            return;
          }
          final target = SpecForgeTaskTarget.fromJson(value);
          if (target != null) {
            onSelected(target);
          }
        },
        itemBuilder: (context) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: _autoSentinel,
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 16,
                  color: pinned == null
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
                const Expanded(child: Text('Suggestion automatique')),
                if (pinned == null)
                  Icon(Icons.check_rounded, size: 16, color: colors.primary),
              ],
            ),
          ),
          const PopupMenuDivider(),
          if (pinned != null && !suggestions.contains(pinned))
            _buildMenuItem(context, pinned, recommended: false),
          for (final target in suggestions)
            _buildMenuItem(context, target, recommended: true),
          const PopupMenuDivider(),
          const PopupMenuItem<String>(
            value: _browseSentinel,
            child: Row(
              spacing: 8,
              children: [
                Icon(Icons.search_rounded, size: 16),
                Expanded(child: Text('Choisir un autre atelier…')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _buildMenuItem(
    BuildContext context,
    SpecForgeTaskTarget target, {
    required bool recommended,
  }) {
    final colors = Theme.of(context).colorScheme;
    final accent = specForgeTaskSpaceColor(target.space, colors);
    final selected = subtask.wizardTarget == target;
    return PopupMenuItem<String>(
      value: target.name,
      child: Row(
        spacing: 8,
        children: [
          Icon(specForgeTaskTargetIcon(target), size: 16, color: accent),
          Expanded(
            child: Text(
              recommended
                  ? '${target.space.label} › ${target.label} (suggéré)'
                  : '${target.space.label} › ${target.label}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (selected)
            Icon(Icons.check_rounded, size: 16, color: colors.primary),
        ],
      ),
    );
  }
}

class _SubtaskSingleWizardPickerDialog extends StatefulWidget {
  const _SubtaskSingleWizardPickerDialog({
    required this.initialTarget,
    required this.recommendedTargets,
  });

  final SpecForgeTaskTarget? initialTarget;
  final List<SpecForgeTaskTarget> recommendedTargets;

  @override
  State<_SubtaskSingleWizardPickerDialog> createState() =>
      _SubtaskSingleWizardPickerDialogState();
}

class _SubtaskSingleWizardPickerDialogState
    extends State<_SubtaskSingleWizardPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  SpecForgeTaskSpace? _spaceFilter;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = _searchCtrl.text.trim().toLowerCase();
    final recommendedSet = widget.recommendedTargets.toSet();

    final filtered = [
      for (final t in SpecForgeTaskTarget.values)
        if ((_spaceFilter == null || t.space == _spaceFilter) &&
            (query.isEmpty ||
                t.label.toLowerCase().contains(query) ||
                t.description.toLowerCase().contains(query) ||
                t.space.label.toLowerCase().contains(query)))
          t,
    ];

    return AlertDialog(
      key: const ValueKey('subtask-wizard-picker-dialog'),
      title: const Text('Associer un atelier SpecForge à la sous-tâche'),
      content: SizedBox(
        width: 580,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            TextField(
              key: const ValueKey('subtask-wizard-picker-search'),
              controller: _searchCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                hintText: 'Filtrer un atelier (ex. Prompts, ADR, BDD, API…)',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('Tous'),
                  selected: _spaceFilter == null,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _spaceFilter = null),
                ),
                for (final space in SpecForgeTaskSpace.values)
                  ChoiceChip(
                    label: Text(space.label),
                    selected: _spaceFilter == space,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(
                      () => _spaceFilter = _spaceFilter == space ? null : space,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final target = filtered[index];
                  final selected = widget.initialTarget == target;
                  final isRecommended = recommendedSet.contains(target);
                  final spaceColor = specForgeTaskSpaceColor(
                    target.space,
                    colors,
                  );

                  return Material(
                    color: selected
                        ? spaceColor.withValues(alpha: 0.10)
                        : colors.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: selected
                            ? spaceColor.withValues(alpha: 0.5)
                            : colors.outlineVariant,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.of(context).pop(target),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Row(
                          spacing: 10,
                          children: [
                            Icon(
                              specForgeTaskTargetIcon(target),
                              size: 18,
                              color: spaceColor,
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Row(
                                    spacing: 6,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: spaceColor.withValues(
                                            alpha: 0.14,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          target.space.label,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: spaceColor,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          '${target.space.label} › ${target.label}',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      if (isRecommended)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.primaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            'Suggéré',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onPrimaryContainer,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  Text(
                                    target.description,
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
                  );
                },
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
      ],
    );
  }
}
