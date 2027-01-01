/// Atelier structuré de l'étape 4 : Règles de gestion filtrables et éditables ([BusinessRulesEditorView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/business_rule_spec.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_forge_page_visibility.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../services/spec_forge_controller.dart';
import '../implementation_state_widgets.dart';
import '../spec_chat_focus.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_focus_highlight.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import 'business_rule_detail_dialog.dart';
import 'spec_forge_notions_help_dialog.dart';

/// Vue structurée pour consulter, filtrer et éditer les règles de gestion (`RG-xxx`).
class BusinessRulesEditorView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const BusinessRulesEditorView({required this.controller, super.key});

  /// Contrôleur principal.
  final SpecForgeController controller;

  @override
  State<BusinessRulesEditorView> createState() =>
      _BusinessRulesEditorViewState();
}

class _BusinessRulesEditorViewState extends State<BusinessRulesEditorView> {
  BusinessRuleCategory? _categoryFilter;
  String? _objectFilter;
  bool _onlyPendingModeration = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final project = widget.controller.project;
      if (project == null) return const SizedBox.shrink();

      final focusedRuleRef = widget.controller.focusedBusinessRuleId?.trim();
    BusinessRuleSpec? focusedRule;
    if (focusedRuleRef != null && focusedRuleRef.isNotEmpty) {
      final needle = focusedRuleRef.toLowerCase();
      for (final rule in project.businessRules) {
        if (rule.id.toLowerCase() == needle ||
            rule.code.trim().toLowerCase() == needle) {
          focusedRule = rule;
          break;
        }
      }
    }

    final highlightTarget = widget.controller.focusHighlightTargetKey;
    final highlightRevision = widget.controller.focusHighlightRevision;
    final moderation = project.activeFeature.reverseSpecModeration;
    final effectiveOnlyPending =
        _onlyPendingModeration &&
        moderation.pendingCountForKinds(const {
              ReverseSpecArtifactKind.businessRule,
            }) >
            0;

    final filtered = project.businessRules.where((rule) {
      if (focusedRule != null && rule.id == focusedRule.id) {
        return true;
      }
      if (effectiveOnlyPending &&
          !moderation.hasPendingFor(
            ReverseSpecArtifactKind.businessRule,
            rule.id,
          )) {
        return false;
      }
      if (_categoryFilter != null && rule.category != _categoryFilter) {
        return false;
      }
      if (_objectFilter != null &&
          !rule.targetObjectIds.contains(_objectFilter)) {
        return false;
      }
      return true;
    }).toList();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Règles de gestion (${filtered.length}/${project.businessRules.length})',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SpecForgeNotionsHelpButton(
                stage: SpecForgeStage.businessRules,
              ),
              if (canEdit) ...[
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => _editRuleDialog(context, project),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Nouvelle règle'),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (focusedRule != null)
                InputChip(
                  key: const ValueKey('business-rules-focused-rule-chip'),
                  avatar: Icon(
                    Icons.gavel_rounded,
                    size: 16,
                    color: colors.onPrimaryContainer,
                  ),
                  label: Text(
                    'Règle ciblée : ${focusedRule.code.isNotEmpty ? focusedRule.code : focusedRule.id}',
                  ),
                  selected: true,
                  onPressed: () => widget.controller.triggerFocusHighlight(
                    'rule:${focusedRule!.id}',
                  ),
                  onDeleted: () {
                    widget.controller.focusBusinessRule(null);
                    widget.controller.clearFocusHighlight();
                  },
                  deleteButtonTooltipMessage: 'Retirer la mise en évidence',
                ),
              FilterChip(
                label: const Text('Toutes'),
                selected: focusedRule == null && _categoryFilter == null,
                onSelected: (_) {
                  widget.controller.focusBusinessRule(null);
                  setState(() => _categoryFilter = null);
                },
              ),
              for (final cat in BusinessRuleCategory.values)
                FilterChip(
                  label: Text(cat.label),
                  selected: focusedRule == null && _categoryFilter == cat,
                  onSelected: (_) {
                    widget.controller.focusBusinessRule(null);
                    setState(
                      () => _categoryFilter = _categoryFilter == cat ? null : cat,
                    );
                  },
                ),
              if (!isLight && project.businessObjects.isNotEmpty)
                DropdownButton<String?>(
                  value: project.businessObjects
                          .any((o) => o.id == _objectFilter)
                      ? _objectFilter
                      : null,
                  hint: const Text('Tous les objets'),
                  underline: const SizedBox.shrink(),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tous les objets'),
                    ),
                    for (final obj in project.businessObjects)
                      DropdownMenuItem<String?>(
                        value: obj.id,
                        child: Text(obj.name),
                      ),
                  ],
                  onChanged: (val) {
                    widget.controller.focusBusinessRule(null);
                    setState(() => _objectFilter = val);
                  },
                ),
            ],
          ),
        ),
        if (moderation
            .entriesForKinds(const {ReverseSpecArtifactKind.businessRule})
            .isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: ReverseSpecModerationBanner(
              registry: moderation,
              kinds: const {ReverseSpecArtifactKind.businessRule},
              onlyPendingFilter: effectiveOnlyPending,
              onToggleOnlyPending: (v) =>
                  setState(() => _onlyPendingModeration = v),
              onApproveAll: () => widget.controller
                  .approveAllReverseSpecArtifacts(const {
                    ReverseSpecArtifactKind.businessRule,
                  }),
              onClearApproved: () => widget.controller
                  .clearApprovedReverseSpecArtifacts(const {
                    ReverseSpecArtifactKind.businessRule,
                  }),
              onOpenAuditReport: project.reverseSpecAuditReport == null
                  ? null
                  : () => showReverseSpecAuditReportDialog(
                      context,
                      project.reverseSpecAuditReport!,
                    ),
              onRestoreDeleted: (entry) =>
                  restoreDeletedArtifact(context, widget.controller, entry),
              onConfirmDeleted: (entry) =>
                  confirmDeletedArtifact(widget.controller, entry),
            ),
          ),
        const Divider(height: 1),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text(
                    'Aucune règle de gestion correspondante.\nUtilisez le Rule Architect à gauche ou créez une règle manuellement.',
                    textAlign: TextAlign.center,
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final rule in filtered)
                        PrismCardExpertScope(
                          toggleKey: ValueKey(
                            'prism-card-expert-rule-${rule.id}',
                          ),
                          builder: (cardCtx, expertToggle, isLocalExpert) {
                            final cardPrism = SpecForgePrismScope.of(cardCtx);
                            final cardIsLight = cardPrism.infoLevel.isLight;
                            final cardIsExpert = cardPrism.infoLevel.isExpert;
                            final cardShowClauses =
                                !cardIsLight &&
                                SpecForgePageVisibilityScope.isNotionVisible(
                                  cardCtx,
                                  descriptor: SpecForgePageVisibilityCatalog
                                      .specWizard,
                                  notionId:
                                      SpecWizardNotions.rulesFormalClauses,
                                );
                            final isFocused = focusedRule?.id == rule.id;
                            final clauses = <(_RuleClauseKind, String)>[
                              if (rule.trigger.isNotEmpty)
                                (_RuleClauseKind.trigger, rule.trigger),
                              if (rule.condition.isNotEmpty)
                                (_RuleClauseKind.condition, rule.condition),
                              if (rule.effect.isNotEmpty)
                                (_RuleClauseKind.effect, rule.effect),
                              if (rule.errorMessage.isNotEmpty)
                                (
                                  _RuleClauseKind.errorMessage,
                                  rule.errorMessage,
                                ),
                            ];
                            final modEntry = moderation.entryFor(
                              ReverseSpecArtifactKind.businessRule,
                              rule.id,
                            );
                            final modStyle = moderationCardDecoration(
                              modEntry,
                              colors,
                            );
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: SpecFocusHighlight(
                                key: ValueKey(
                                  'spec-focus-highlight-rule-${rule.id}',
                                ),
                                active: highlightTarget == 'rule:${rule.id}',
                                revision: highlightRevision,
                                borderRadius: 12,
                                child: Card(
                                  elevation: 0,
                                  margin: EdgeInsets.zero,
                                  color: isFocused
                                      ? colors.primaryContainer.withValues(
                                          alpha: 0.22,
                                        )
                                      : (modStyle.cardBg ??
                                            SpecForgeGlass.fill(colors)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: SpecForgeGlass.borderRadius,
                                    side: BorderSide(
                                      color: isFocused
                                          ? colors.primary
                                          : (modStyle.cardBorder ??
                                                (isLocalExpert
                                                    ? colors.primary.withValues(
                                                        alpha: 0.65,
                                                      )
                                                    : SpecForgeGlass.border(colors))),
                                      width: isFocused
                                          ? 1.6
                                          : (modStyle.cardBorder != null
                                                ? modStyle.borderWidth
                                                : 1.0),
                                    ),
                                  ),
                                  child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Chip(
                                      label: Text(rule.code),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    SpecChatFocusToggle(itemId: rule.id),
                                    const SizedBox(width: 6),
                                    Chip(
                                      label: Text(rule.category.label),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    const SizedBox(width: 6),
                                    Chip(
                                      label: Text(rule.priority.label),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    if (rule.parentRuleCode.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Tooltip(
                                        message:
                                            'Règle micro rattachée à la règle macro ${rule.parentRuleCode}',
                                        child: Chip(
                                          key: ValueKey(
                                            'rule-parent-chip-${rule.id}',
                                          ),
                                          avatar: const Icon(
                                            Icons
                                                .subdirectory_arrow_right_rounded,
                                            size: 14,
                                          ),
                                          label: Text(rule.parentRuleCode),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            rule.title,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          if (project
                                                  .implementationStates[rule.id]
                                              case final state?)
                                            ImplementationStateChip(
                                              key: ValueKey(
                                                'spec-state-${rule.id}',
                                              ),
                                              controller: widget.controller,
                                              artifactIds: [rule.id],
                                              state: state,
                                              enabled: cardPrism.canEdit,
                                            ),
                                          if (modEntry != null)
                                            ReverseSpecModerationBadge(
                                              entry: modEntry,
                                              showQuickApprove:
                                                  cardPrism.canEdit,
                                              onModerate: cardPrism.canEdit
                                                  ? (status, {reviewerNote}) =>
                                                        widget.controller
                                                            .moderateReverseSpecArtifact(
                                                              kind:
                                                                  ReverseSpecArtifactKind
                                                                      .businessRule,
                                                              artifactId:
                                                                  rule.id,
                                                              status: status,
                                                              reviewerNote:
                                                                  reviewerNote,
                                                            )
                                                  : null,
                                              onDismiss: cardPrism.canEdit
                                                  ? () => widget.controller
                                                        .dismissReverseSpecArtifact(
                                                          kind:
                                                              ReverseSpecArtifactKind
                                                                  .businessRule,
                                                          artifactId: rule.id,
                                                        )
                                                  : null,
                                            ),
                                        ],
                                      ),
                                    ),
                                    expertToggle,
                                    const SizedBox(width: 4),
                                    _RuleDetailButton(
                                      ruleId: rule.id,
                                      hasDetail: rule.hasDetail,
                                      onPressed: () =>
                                          showBusinessRuleDetailDialog(
                                            context,
                                            controller: widget.controller,
                                            ruleId: rule.id,
                                            canEdit: cardPrism.canEdit,
                                          ),
                                    ),
                                    if (cardPrism.canEdit) ...[
                                      IconButton(
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                        ),
                                        onPressed: () => _editRuleDialog(
                                          context,
                                          project,
                                          existing: rule,
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          final next = project.businessRules
                                              .where((r) => r.id != rule.id)
                                              .toList();
                                          widget.controller.updateProject(
                                            project.copyWith(
                                              businessRules: next,
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                                if (rule.description.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(rule.description),
                                ],
                                if (rule.targetObjectIds.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    children: [
                                      for (final oid in rule.targetObjectIds)
                                        Chip(
                                          avatar: const Icon(
                                            Icons.hub_outlined,
                                            size: 14,
                                          ),
                                          label: Text(
                                            project
                                                    .findBusinessObject(oid)
                                                    ?.name ??
                                                oid,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                    ],
                                  ),
                                ],
                                if (cardShowClauses && clauses.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  for (var i = 0; i < clauses.length; i++) ...[
                                    if (i > 0) const SizedBox(height: 6),
                                    _RuleClause(
                                      key: ValueKey(
                                        'rule-clause-${rule.id}-${clauses[i].$1.name}',
                                      ),
                                      kind: clauses[i].$1,
                                      value: clauses[i].$2,
                                    ),
                                  ],
                                ],
                                if (cardIsExpert) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'id=${rule.id}'
                                    '${rule.targetObjectIds.isNotEmpty ? ' · targets=[${rule.targetObjectIds.join(', ')}]' : ''}',
                                    key: ValueKey('rule-expert-meta-${rule.id}'),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontSize: 10.5,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                          },
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
    },
  );

  Future<void> _editRuleDialog(
    BuildContext context,
    SpecForgeProject project, {
    BusinessRuleSpec? existing,
  }) async {
    final nextCode =
        'RG-${(project.businessRules.length + 1).toString().padLeft(3, '0')}';
    final codeCtrl = TextEditingController(text: existing?.code ?? nextCode);
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final triggerCtrl = TextEditingController(text: existing?.trigger ?? '');
    final condCtrl = TextEditingController(text: existing?.condition ?? '');
    final effectCtrl = TextEditingController(text: existing?.effect ?? '');
    final errCtrl = TextEditingController(text: existing?.errorMessage ?? '');

    var category = existing?.category ?? BusinessRuleCategory.validation;
    var priority = existing?.priority ?? BusinessRulePriority.high;
    final selectedObjectIds = Set<String>.from(
      existing?.targetObjectIds ?? const <String>[],
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? 'Nouvelle règle de gestion'
                : 'Modifier ${existing.code}',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 120,
                        child: TextField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Code',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<BusinessRuleCategory>(
                          initialValue: category,
                          decoration: const InputDecoration(
                            labelText: 'Catégorie',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final c in BusinessRuleCategory.values)
                              DropdownMenuItem(
                                value: c,
                                child: Text(c.label),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setDialogState(() => category = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<BusinessRulePriority>(
                          initialValue: priority,
                          decoration: const InputDecoration(
                            labelText: 'Criticité',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final p in BusinessRulePriority.values)
                              DropdownMenuItem(
                                value: p,
                                child: Text(p.label),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setDialogState(() => priority = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Intitulé *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (project.businessObjects.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text('Objets métiers concernés :'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final obj in project.businessObjects)
                          FilterChip(
                            label: Text(obj.name),
                            selected: selectedObjectIds.contains(obj.id),
                            onSelected: (sel) => setDialogState(() {
                              if (sel) {
                                selectedObjectIds.add(obj.id);
                              } else {
                                selectedObjectIds.remove(obj.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: triggerCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Quand (déclencheur)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: condCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Si (condition)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: effectCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Alors (effet / action)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: errCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Message d’erreur utilisateur',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && titleCtrl.text.trim().isNotEmpty) {
      final rule = BusinessRuleSpec(
        id: existing?.id ?? 'rule_${shortid.generate()}',
        code: codeCtrl.text.trim().isEmpty ? nextCode : codeCtrl.text.trim(),
        title: titleCtrl.text.trim(),
        category: category,
        priority: priority,
        description: descCtrl.text.trim(),
        targetObjectIds: selectedObjectIds.toList(),
        targetAttributes: existing?.targetAttributes ?? const [],
        trigger: triggerCtrl.text.trim(),
        condition: condCtrl.text.trim(),
        effect: effectCtrl.text.trim(),
        errorMessage: errCtrl.text.trim(),
        examples: existing?.examples ?? const [],
        detailedSpec: existing?.detailedSpec ?? '',
        detailAttachments: existing?.detailAttachments ?? const [],
        detailChatMessages: existing?.detailChatMessages ?? const [],
      );
      final list = List<BusinessRuleSpec>.from(project.businessRules);
      final idx = list.indexWhere((r) => r.id == rule.id);
      if (idx >= 0) {
        list[idx] = rule;
      } else {
        list.add(rule);
      }
      await widget.controller.updateProject(
        project.copyWith(businessRules: list),
      );
    }

    codeCtrl.dispose();
    titleCtrl.dispose();
    descCtrl.dispose();
    triggerCtrl.dispose();
    condCtrl.dispose();
    effectCtrl.dispose();
    errCtrl.dispose();
  }
}

/// Bouton « Règle détaillée » d'une carte, mis en évidence si un détail existe.
class _RuleDetailButton extends StatelessWidget {
  const _RuleDetailButton({
    required this.ruleId,
    required this.hasDetail,
    required this.onPressed,
  });

  final String ruleId;
  final bool hasDetail;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      hasDetail ? Icons.article_rounded : Icons.article_outlined,
      size: 16,
    );
    const label = Text('Règle détaillée');
    final key = ValueKey('rule-detail-open-$ruleId');
    const style = ButtonStyle(visualDensity: VisualDensity.compact);
    return hasDetail
        ? FilledButton.tonalIcon(
            key: key,
            style: style,
            onPressed: onPressed,
            icon: icon,
            label: label,
          )
        : OutlinedButton.icon(
            key: key,
            style: style,
            onPressed: onPressed,
            icon: icon,
            label: label,
          );
  }
}

enum _RuleClauseKind {
  trigger('Quand'),
  condition('Si'),
  effect('Alors'),
  errorMessage('Message');

  const _RuleClauseKind(this.label);

  final String label;

  (Color bg, Color fg) colors(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    return switch (this) {
      _RuleClauseKind.trigger => (
        isDark ? const Color(0xFF4E342E) : const Color(0xFFFFF3E0),
        isDark ? const Color(0xFFFFCC80) : const Color(0xFFE65100),
      ),
      _RuleClauseKind.condition => (
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE3F2FD),
        isDark ? const Color(0xFF90CAF9) : const Color(0xFF0D47A1),
      ),
      _RuleClauseKind.effect => (
        isDark ? const Color(0xFF1B4332) : const Color(0xFFE8F5E9),
        isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1B5E20),
      ),
      _RuleClauseKind.errorMessage => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
  }
}

class _RuleClause extends StatelessWidget {
  const _RuleClause({
    required this.kind,
    required this.value,
    super.key,
  });

  final _RuleClauseKind kind;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (badgeBg, badgeFg) = kind.colors(colors);

    Widget buildBadge({bool alignColumn = false}) => Container(
      constraints: alignColumn ? const BoxConstraints(minWidth: 76) : null,
      alignment: alignColumn ? Alignment.center : null,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        kind.label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: badgeFg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    final valueText = Text(
      value,
      style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 420) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                buildBadge(alignColumn: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: valueText,
                  ),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildBadge(),
              const SizedBox(height: 4),
              valueText,
            ],
          );
        },
      ),
    );
  }
}
