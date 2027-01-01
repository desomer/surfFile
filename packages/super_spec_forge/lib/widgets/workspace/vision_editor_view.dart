/// Atelier structuré de l'étape 1 : Cadrage, objectifs, personas et contraintes ([VisionEditorView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_forge_page_visibility.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../models/spec_vision.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../../services/spec_forge_controller.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import 'spec_forge_notions_help_dialog.dart';

/// Vue structurée et éditable du cadrage ([SpecVision]).
class VisionEditorView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const VisionEditorView({required this.controller, super.key});

  /// Contrôleur principal.
  final SpecForgeController controller;

  @override
  State<VisionEditorView> createState() => _VisionEditorViewState();
}

class _VisionEditorViewState extends State<VisionEditorView> {
  bool _onlyPendingModeration = false;

  SpecForgeController get controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    final project = controller.project;
    if (project == null) return const SizedBox.shrink();
    final vision = project.vision;
    final moderation = projectPrunedModeration(project);
    final hasPendingVisionModeration =
        moderation.pendingCountForKinds(
          ProjectWizardModerationTracker.visionKinds,
        ) >
        0;
    final effectiveOnlyPending =
        _onlyPendingModeration && hasPendingVisionModeration;
    final visiblePersonas = effectiveOnlyPending
        ? vision.personas
              .where(
                (p) => moderation.hasPendingFor(
                  ReverseSpecArtifactKind.persona,
                  p.id,
                ),
              )
              .toList()
        : vision.personas;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final canEdit = prism.canEdit;
    final showConstraintsAndOutOfScope =
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.specWizard,
          notionId: SpecWizardNotions.visionConstraintsOutOfScope,
        );

    final constraintsAndOutOfScope = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _SectionCard(
            title: 'Contraintes (${vision.constraints.length})',
            trailing: canEdit
                ? IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    onPressed: () => _addStringItem(
                      context,
                      title: 'Nouvelle contrainte',
                      onSave: (val) => controller.updateProject(
                        project.copyWith(
                          vision: vision.copyWith(
                            constraints: [...vision.constraints, val],
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
            child: _StringBulletList(
              items: vision.constraints,
              emptyText: 'Aucune contrainte.',
              onRemove: canEdit
                  ? (idx) {
                      final next = List<String>.from(vision.constraints)
                        ..removeAt(idx);
                      controller.updateProject(
                        project.copyWith(
                          vision: vision.copyWith(constraints: next),
                        ),
                      );
                    }
                  : null,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: _SectionCard(
            title: 'Hors périmètre (${vision.outOfScope.length})',
            trailing: canEdit
                ? IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    onPressed: () => _addStringItem(
                      context,
                      title: 'Élément hors périmètre',
                      onSave: (val) => controller.updateProject(
                        project.copyWith(
                          vision: vision.copyWith(
                            outOfScope: [...vision.outOfScope, val],
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
            child: _StringBulletList(
              items: vision.outOfScope,
              emptyText: 'Rien d’exclu explicitement.',
              onRemove: canEdit
                  ? (idx) {
                      final next = List<String>.from(vision.outOfScope)
                        ..removeAt(idx);
                      controller.updateProject(
                        project.copyWith(
                          vision: vision.copyWith(outOfScope: next),
                        ),
                      );
                    }
                  : null,
            ),
          ),
        ),
      ],
    );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Cadrage & Acteurs',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SpecForgeNotionsHelpButton(
              stage: SpecForgeStage.vision,
            ),
            if (canEdit) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _editVisionSummaryDialog(context, project),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Éditer la synthèse'),
              ),
            ],
          ],
        ),
        if (isExpert) ...[
          const SizedBox(height: 8),
          Wrap(
            key: const ValueKey('vision-expert-meta-bar'),
            spacing: 8,
            runSpacing: 6,
            children: [
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text('Projet / Évolution: ${project.id}'),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text('Feature: ${project.activeFeatureId}'),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  '${vision.objectives.length} obj. · ${vision.personas.length} personas · ${vision.constraints.length} contraintes · ${vision.outOfScope.length} hors périmètre',
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        ProjectModerationBanner(
          bannerKey: const ValueKey('vision-moderation-banner'),
          controller: controller,
          kinds: ProjectWizardModerationTracker.visionKinds,
          onlyPendingFilter: effectiveOnlyPending,
          onToggleOnlyPending: (v) =>
              setState(() => _onlyPendingModeration = v),
          padding: const EdgeInsets.only(bottom: 12),
        ),
        _SectionCard(
          title: 'Vision produit',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _LabeledTextBlock(
                label: 'Résumé de l’idée',
                value: vision.ideaSummary,
                emptyText: 'Non renseigné.',
              ),
              const SizedBox(height: 10),
              _LabeledTextBlock(
                label: 'Problème adressé',
                value: vision.problemStatement,
                emptyText: 'À préciser avec le Product Strategist.',
              ),
              const SizedBox(height: 10),
              _LabeledTextBlock(
                label: 'Proposition de valeur',
                value: vision.valueProposition,
                emptyText: 'À préciser avec le Product Strategist.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          title: 'Objectifs (${vision.objectives.length})',
          trailing: canEdit
              ? IconButton(
                  tooltip: 'Ajouter un objectif',
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  onPressed: () => _addStringItem(
                    context,
                    title: 'Nouvel objectif',
                    onSave: (val) => controller.updateProject(
                      project.copyWith(
                        vision: vision.copyWith(
                          objectives: [...vision.objectives, val],
                        ),
                      ),
                    ),
                  ),
                )
              : null,
          child: vision.objectives.isEmpty
              ? Text(
                  'Aucun objectif défini pour le moment.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < vision.objectives.length; i++)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.flag_outlined, size: 18),
                        title: Text(vision.objectives[i]),
                        trailing: canEdit
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () {
                                  final next = List<String>.from(
                                    vision.objectives,
                                  )..removeAt(i);
                                  controller.updateProject(
                                    project.copyWith(
                                      vision: vision.copyWith(objectives: next),
                                    ),
                                  );
                                },
                              )
                            : null,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          title: 'Acteurs & Personas (${vision.personas.length})',
          trailing: canEdit
              ? FilledButton.tonalIcon(
                  onPressed: () => _editPersonaDialog(context, project),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                  label: const Text('Ajouter'),
                )
              : null,
          child: visiblePersonas.isEmpty
              ? Text(
                  vision.personas.isEmpty
                      ? 'Aucun persona identifié pour le moment.'
                      : 'Aucun persona en attente de modération.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (final persona in visiblePersonas)
                      PrismCardExpertScope(
                        toggleKey: ValueKey(
                          'prism-card-expert-persona-${persona.id}',
                        ),
                        builder: (cardCtx, expertToggle, isLocalExpert) {
                          final cardPrism = SpecForgePrismScope.of(cardCtx);
                          final cardIsLight = cardPrism.infoLevel.isLight;
                          final cardIsExpert = cardPrism.infoLevel.isExpert;
                          final modEntry = moderation.entryFor(
                            ReverseSpecArtifactKind.persona,
                            persona.id,
                          );
                          final modStyle = moderationCardDecoration(
                            modEntry,
                            colors,
                          );
                          return Card(
                            elevation: 0,
                            margin: const EdgeInsets.only(bottom: 8),
                            color:
                                modStyle.cardBg ?? colors.surfaceContainerLow,
                            shape: (modStyle.cardBorder != null || isLocalExpert)
                                ? RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(
                                      color:
                                          modStyle.cardBorder ??
                                          colors.primary.withValues(
                                            alpha: 0.65,
                                          ),
                                      width: modStyle.cardBorder != null
                                          ? modStyle.borderWidth
                                          : 1.0,
                                    ),
                                  )
                                : null,
                            child: ListTile(
                              title: Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    persona.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  ProjectModerationBadge(
                                    controller: controller,
                                    kind: ReverseSpecArtifactKind.persona,
                                    artifactId: persona.id,
                                    registry: moderation,
                                  ),
                                ],
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (persona.role.isNotEmpty)
                                    Text(persona.role),
                                  if (!cardIsLight && persona.goals.isNotEmpty)
                                    Text(
                                      'Objectifs : ${persona.goals.join(' · ')}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  if (!cardIsLight &&
                                      persona.painPoints.isNotEmpty)
                                    Text(
                                      'Irritants : ${persona.painPoints.join(' · ')}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  if (cardIsExpert)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'id=${persona.id} · ${persona.goals.length} obj. · ${persona.painPoints.length} irritant(s)',
                                        key: ValueKey(
                                          'vision-persona-expert-meta-${persona.id}',
                                        ),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontFamily: 'monospace',
                                              fontSize: 10.5,
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SpecChatFocusToggle(itemId: persona.id),
                                  expertToggle,
                                  if (cardPrism.canEdit) ...[
                                    IconButton(
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                      ),
                                      onPressed: () => _editPersonaDialog(
                                        context,
                                        project,
                                        existing: persona,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        final next = vision.personas
                                            .where((p) => p.id != persona.id)
                                            .toList();
                                        controller.updateProject(
                                          project.copyWith(
                                            vision: vision.copyWith(
                                              personas: next,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
        ),
        if (showConstraintsAndOutOfScope) ...[
          const SizedBox(height: 14),
          if (isLight)
            Card(
              key: const ValueKey('vision-light-details-collapsible'),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: ExpansionTile(
                title: Text(
                  'Contraintes & Hors périmètre (${vision.constraints.length + vision.outOfScope.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [constraintsAndOutOfScope],
              ),
            )
          else
            constraintsAndOutOfScope,
        ],
      ],
    );
  }

  Future<void> _editVisionSummaryDialog(
    BuildContext context,
    SpecForgeProject project,
  ) async {
    final summaryCtrl = TextEditingController(text: project.vision.ideaSummary);
    final problemCtrl = TextEditingController(
      text: project.vision.problemStatement,
    );
    final valueCtrl = TextEditingController(
      text: project.vision.valueProposition,
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Éditer la synthèse de cadrage'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: summaryCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Résumé de l’idée',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: problemCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Problème adressé',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: valueCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Proposition de valeur',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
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
    );
    if (saved == true) {
      await controller.updateProject(
        project.copyWith(
          vision: project.vision.copyWith(
            ideaSummary: summaryCtrl.text.trim(),
            problemStatement: problemCtrl.text.trim(),
            valueProposition: valueCtrl.text.trim(),
          ),
        ),
      );
    }
    summaryCtrl.dispose();
    problemCtrl.dispose();
    valueCtrl.dispose();
  }

  Future<void> _addStringItem(
    BuildContext context, {
    required String title,
    required ValueChanged<String> onSave,
  }) async {
    final textCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    if (ok == true && textCtrl.text.trim().isNotEmpty) {
      onSave(textCtrl.text.trim());
    }
    textCtrl.dispose();
  }

  Future<void> _editPersonaDialog(
    BuildContext context,
    SpecForgeProject project, {
    SpecPersona? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final roleCtrl = TextEditingController(text: existing?.role ?? '');
    final goalsCtrl = TextEditingController(
      text: existing?.goals.join('\n') ?? '',
    );
    final painsCtrl = TextEditingController(
      text: existing?.painPoints.join('\n') ?? '',
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Nouvel acteur' : 'Modifier l’acteur'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nom du rôle / persona *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: roleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Responsabilités',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: goalsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Objectifs (un par ligne)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: painsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Points de friction (un par ligne)',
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
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final persona = SpecPersona(
        id: existing?.id ?? 'persona_${shortid.generate()}',
        name: nameCtrl.text.trim(),
        role: roleCtrl.text.trim(),
        goals: _lines(goalsCtrl.text),
        painPoints: _lines(painsCtrl.text),
      );
      final currentList = List<SpecPersona>.from(project.vision.personas);
      final idx = currentList.indexWhere((p) => p.id == persona.id);
      if (idx >= 0) {
        currentList[idx] = persona;
      } else {
        currentList.add(persona);
      }
      await controller.updateProject(
        project.copyWith(vision: project.vision.copyWith(personas: currentList)),
      );
    }

    nameCtrl.dispose();
    roleCtrl.dispose();
    goalsCtrl.dispose();
    painsCtrl.dispose();
  }

  List<String> _lines(String text) => text
      .split(RegExp(r'[\r\n]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _LabeledTextBlock extends StatelessWidget {
  const _LabeledTextBlock({
    required this.label,
    required this.value,
    required this.emptyText,
  });

  final String label;
  final String value;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasValue = value.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          hasValue ? value : emptyText,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: hasValue ? colors.onSurface : colors.onSurfaceVariant,
            fontStyle: hasValue ? FontStyle.normal : FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

class _StringBulletList extends StatelessWidget {
  const _StringBulletList({
    required this.items,
    required this.emptyText,
    required this.onRemove,
  });

  final List<String> items;
  final String emptyText;
  final ValueChanged<int>? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (items.isEmpty) {
      return Text(
        emptyText,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < items.length; i++)
          Row(
            children: [
              const Text('• '),
              Expanded(child: Text(items[i])),
              if (onRemove != null)
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: () => onRemove!(i),
                ),
            ],
          ),
      ],
    );
  }
}
