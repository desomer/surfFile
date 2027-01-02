/// Barre de navigation horizontale des 8 étapes du wizard IA ([SpecWizardStepper]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/reverse_spec_moderation.dart';
import '../models/spec_forge_page_visibility.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../services/project_wizard_moderation_tracker.dart';
import 'spec_anomaly_dialog.dart';
import 'spec_forge_glass.dart';
import 'spec_forge_prism_scope.dart';

/// Affiche la progression dans les 8 étapes spécialisées et permet de naviguer entre elles.
class SpecWizardStepper extends StatelessWidget {
  /// Crée la barre de progression pour [project].
  const SpecWizardStepper({
    required this.project,
    required this.onSelectStage,
    this.onSwitchToUxWizard,
    this.onSwitchToQaWizard,
    this.disabled = false,
    super.key,
  });

  /// Projet courant.
  final SpecForgeProject project;

  /// Callback appelé lors du clic sur une étape.
  final ValueChanged<SpecForgeStage> onSelectStage;

  /// Callback optionnel de bascule rapide vers le Wizard UX & Parcours.
  final VoidCallback? onSwitchToUxWizard;

  /// Callback optionnel de bascule rapide vers le Wizard BDD / Gherkin & TDD.
  final VoidCallback? onSwitchToQaWizard;

  /// Désactive le changement d'étape pendant une génération IA si souhaité.
  final bool disabled;

  /// Retourne le nombre d'éléments produits pour l'étape [stage] de [project].
  static int itemCountForStage(SpecForgeProject project, SpecForgeStage stage) {
    return switch (stage) {
      SpecForgeStage.vision =>
        project.vision.personas.length +
            project.vision.objectives.length +
            project.vision.constraints.length +
            project.vision.outOfScope.length,
      SpecForgeStage.lexicon => project.lexicon.terms.length,
      SpecForgeStage.specifications =>
        project.cahierDesCharges.functionalRequirements.length +
            project.cahierDesCharges.useCases.length +
            project.cahierDesCharges.nonFunctionalRequirements.length,
      SpecForgeStage.eventStorming =>
        project.eventStorming.totalStepCount > 0
            ? project.eventStorming.totalStepCount
            : project.eventStorming.documents.length,
      SpecForgeStage.impactAnalysis => project.impactAnalysis.totalItemCount,
      SpecForgeStage.businessObjects => project.businessObjects.length,
      SpecForgeStage.exampleMapping => project.exampleMappings.length,
      SpecForgeStage.businessRules => project.businessRules.length,
      SpecForgeStage.reviewExport => project.coherenceIssues.length,
    };
  }

  /// Compte les éléments en attente de modération pour [stage] dans [project].
  static int pendingModerationCountForStage(
    SpecForgeProject project,
    SpecForgeStage stage, {
    ReverseSpecModerationRegistry? prunedCombinedRegistry,
  }) => ProjectWizardModerationTracker.pendingCountForSpecStage(
    project,
    stage,
    prunedCombinedRegistry: prunedCombinedRegistry,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prunedModeration = ProjectWizardModerationTracker.prunedCombined(
      project,
    );
    final stages = project.enabledSpecStages.where((stage) {
      final notionId = SpecWizardNotions.forStage(stage);
      if (notionId == null) return true;
      return SpecForgePageVisibilityScope.isNotionVisible(
        context,
        descriptor: SpecForgePageVisibilityCatalog.specWizard,
        notionId: notionId,
      );
    }).toList();
    if (stages.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < stages.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ),
            Expanded(
              child: _StageStepTile(
                stage: stages[i],
                stepNumber: i + 1,
                itemCount: itemCountForStage(project, stages[i]),
                pendingModerationCount: pendingModerationCountForStage(
                  project,
                  stages[i],
                  prunedCombinedRegistry: prunedModeration,
                ),
                isAlertCount: stages[i] == SpecForgeStage.reviewExport,
                status: project.stageStateFor(stages[i]).status,
                isValidated: project.isStageValidated(stages[i]),
                isActive: project.currentStage == stages[i],
                onTap: disabled ? null : () => onSelectStage(stages[i]),
                onAlertBadgeTap:
                    stages[i] == SpecForgeStage.reviewExport &&
                        project.coherenceIssues.isNotEmpty
                    ? () => showSpecAnomalyDialog(
                        context,
                        title:
                            'Anomalies de cohérence Métier (${project.coherenceIssues.length})',
                        subtitle: project.name,
                        items: [
                          for (final issue in project.coherenceIssues)
                            SpecAnomalyCauseItem(
                              code: issue.code,
                              title: issue.title,
                              description: issue.description,
                              suggestion: issue.suggestion,
                              severity: issue.severity,
                            ),
                        ],
                        primaryActionLabel:
                            project.currentStage ==
                                    SpecForgeStage.reviewExport ||
                                disabled
                            ? null
                            : 'Ouvrir Revue & Export',
                        onPrimaryAction:
                            project.currentStage ==
                                    SpecForgeStage.reviewExport ||
                                disabled
                            ? null
                            : () => onSelectStage(SpecForgeStage.reviewExport),
                      )
                    : null,
              ),
            ),
          ],
          // if (onSwitchToUxWizard != null) ...[
          //   const SizedBox(width: 8),
          //   TextButton.icon(
          //     key: const ValueKey('spec-switch-to-ux-wizard-btn'),
          //     onPressed: disabled ? null : onSwitchToUxWizard,
          //     icon: const Icon(Icons.design_services_outlined, size: 16),
          //     label: const Text('Wizard UX'),
          //   ),
          // ],
          // if (onSwitchToQaWizard != null) ...[
          //   const SizedBox(width: 4),
          //   TextButton.icon(
          //     key: const ValueKey('spec-switch-to-qa-wizard-btn'),
          //     onPressed: disabled ? null : onSwitchToQaWizard,
          //     icon: const Icon(Icons.science_outlined, size: 16),
          //     label: const Text('BDD / TDD'),
          //   ),
          // ],
        ],
      ),
    );
  }
}

/// Enveloppe une tuile d'étape de wizard avec un [Badge] Material 3 affiché en
/// haut à droite indiquant le nombre d'éléments ([count]) lorsqu'il est non nul.
class WizardStepBadge extends StatelessWidget {
  /// Crée le badge numérique d'étape autour de [child].
  const WizardStepBadge({
    required this.count,
    required this.isActive,
    required this.child,
    this.isAlert = false,
    this.pendingModerationCount = 0,
    this.badgeKey,
    this.badgeTapKey,
    this.moderationBadgeKey,
    this.badgeTooltip,
    this.onBadgeTap,
    super.key,
  });

  /// Nombre d'éléments de l'étape (le badge est masqué lorsque `count <= 0`).
  final int count;

  /// Indique si l'étape correspondante est active.
  final bool isActive;

  /// Met en évidence le badge en couleur d'alerte (ex. diagnostics de cohérence).
  final bool isAlert;

  /// Nombre d'éléments en attente de modération (`pendingReview`) sur cette étape.
  final int pendingModerationCount;

  /// Clé optionnelle appliquée au [Badge].
  final Key? badgeKey;

  /// Clé optionnelle appliquée à la zone cliquable du badge lorsque [onBadgeTap] est fourni.
  final Key? badgeTapKey;

  /// Clé optionnelle appliquée à la pastille de modération en attente.
  final Key? moderationBadgeKey;

  /// Info-bulle affichée au survol du badge cliquable.
  final String? badgeTooltip;

  /// Callback déclenché au clic direct sur le badge (ex. affichage de la cause des anomalies).
  final VoidCallback? onBadgeTap;

  /// Tuile d'étape enveloppée par le badge.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final Color backgroundColor;
    final Color textColor;
    if (isAlert) {
      backgroundColor = colors.error;
      textColor = colors.onError;
    } else if (isActive) {
      backgroundColor = colors.primary;
      textColor = colors.onPrimary;
    } else {
      backgroundColor = colors.secondary;
      textColor = colors.onSecondary;
    }

    final badgeWidget = Badge(
      key: badgeKey,
      isLabelVisible: count > 0,
      label: Text('$count'),
      alignment: AlignmentDirectional.topEnd,
      offset: const Offset(-4, -6),
      backgroundColor: backgroundColor,
      textColor: textColor,
      child: child,
    );

    final showTapOverlay = onBadgeTap != null && count > 0;
    final showModerationPill = pendingModerationCount > 0;
    if (!showTapOverlay && !showModerationPill) {
      return badgeWidget;
    }

    final modFg = isDark ? const Color(0xFFFFD54F) : const Color(0xFF8A5300);
    final modBg = isDark ? const Color(0xFF4A3208) : const Color(0xFFFFF3CD);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        badgeWidget,
        if (showTapOverlay)
          PositionedDirectional(
            top: -8,
            end: 0,
            child: Tooltip(
              message:
                  badgeTooltip ??
                  'Cliquer pour voir le détail des anomalies ($count)',
              child: GestureDetector(
                key: badgeTapKey,
                behavior: HitTestBehavior.opaque,
                onTap: onBadgeTap,
                child: const MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: SizedBox(width: 28, height: 22),
                ),
              ),
            ),
          ),
        if (showModerationPill)
          PositionedDirectional(
            bottom: -7,
            end: 4,
            child: IgnorePointer(
              ignoring: false,
              child: Tooltip(
                message:
                    '$pendingModerationCount élément(s) ajouté(s) ou modifié(s) à modérer sur cette étape',
                child: Container(
                  key: moderationBadgeKey,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: modBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: modFg.withValues(alpha: 0.65)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.rate_review_outlined,
                        size: 10,
                        color: modFg,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '$pendingModerationCount',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: modFg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StageStepTile extends StatelessWidget {
  const _StageStepTile({
    required this.stage,
    required this.stepNumber,
    required this.itemCount,
    required this.pendingModerationCount,
    required this.isAlertCount,
    required this.status,
    required this.isValidated,
    required this.isActive,
    required this.onTap,
    this.onAlertBadgeTap,
  });

  final SpecForgeStage stage;
  final int stepNumber;
  final int itemCount;
  final int pendingModerationCount;
  final bool isAlertCount;
  final SpecStageStatus status;
  final bool isValidated;
  final bool isActive;
  final VoidCallback? onTap;
  final VoidCallback? onAlertBadgeTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final showAgentSubtitle =
        !isLight &&
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.specWizard,
          notionId: SpecWizardNotions.stepperAgentSubtitle,
        );
    final showCounts =
        !isLight &&
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.specWizard,
          notionId: SpecWizardNotions.stepperCounts,
        );
    final effectiveStatus = isValidated
        ? SpecStageStatus.validated
        : (status == SpecStageStatus.validated
              ? SpecStageStatus.inProgress
              : status);
    final isDark = theme.brightness == Brightness.dark;
    final validatedBorderColor = isDark
        ? Colors.green.shade400
        : Colors.green.shade600;

    final Color bgColor;
    final Color borderColor;
    final Color fgColor;
    if (isActive) {
      bgColor = colors.primaryContainer;
      borderColor = isValidated ? validatedBorderColor : colors.primary;
      fgColor = colors.onPrimaryContainer;
    } else if (isValidated) {
      bgColor = colors.secondaryContainer.withValues(alpha: 0.6);
      borderColor = validatedBorderColor;
      fgColor = colors.onSecondaryContainer;
    } else {
      bgColor = colors.surface;
      borderColor = colors.outlineVariant;
      fgColor = colors.onSurfaceVariant;
    }
    final borderWidth = isValidated
        ? (isActive ? 2.0 : 1.5)
        : (isActive ? 1.5 : 1.0);

    return WizardStepBadge(
      badgeKey: ValueKey('spec-step-badge-${stage.name}'),
      badgeTapKey: ValueKey('spec-step-badge-tap-${stage.name}'),
      moderationBadgeKey: ValueKey('spec-step-pending-${stage.name}'),
      count: (!showCounts && !isAlertCount) ? 0 : itemCount,
      pendingModerationCount: pendingModerationCount,
      isActive: isActive,
      isAlert: isAlertCount,
      onBadgeTap: onAlertBadgeTap,
      child: InkWell(
        key: ValueKey('spec-step-tile-${stage.name}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          key: ValueKey('spec-step-card-${stage.name}'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: isActive
                    ? colors.primary
                    : (isValidated
                          ? colors.secondary
                          : colors.surfaceContainerHighest),
                child: isValidated
                    ? Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: isActive
                            ? colors.onPrimary
                            : colors.onSecondary,
                      )
                    : Text(
                        '$stepNumber',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isActive
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                        ),
                      ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      stage.shortLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: fgColor,
                      ),
                    ),
                    if (showAgentSubtitle)
                      Text(
                        stage.agentTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: fgColor.withValues(alpha: 0.8),
                        ),
                      ),
                    if (isExpert)
                      Text(
                        '${stage.name} · ${effectiveStatus.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: fgColor.withValues(alpha: 0.65),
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
  }
}
