/// Barre de navigation horizontale des 4 étapes du wizard QA BDD/Gherkin & TDD ([QaWizardStepper]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/qa/qa_forge_stage.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_forge_page_visibility.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../services/project_wizard_moderation_tracker.dart';
import 'spec_anomaly_dialog.dart';
import 'spec_forge_glass.dart';
import 'spec_forge_prism_scope.dart';
import 'spec_wizard_stepper.dart';

/// Affiche la progression dans les 4 étapes QA spécialisées et permet de naviguer entre elles.
class QaWizardStepper extends StatelessWidget {
  /// Crée la barre de progression QA pour [project].
  const QaWizardStepper({
    required this.project,
    required this.onSelectStage,
    this.onSwitchToSpecWizard,
    this.onSwitchToUxWizard,
    this.disabled = false,
    super.key,
  });

  /// Projet courant.
  final SpecForgeProject project;

  /// Callback appelé lors du clic sur une étape QA.
  final ValueChanged<QaForgeStage> onSelectStage;

  /// Callback optionnel permettant de basculer vers le Wizard de spécification métier.
  final VoidCallback? onSwitchToSpecWizard;

  /// Callback optionnel permettant de basculer vers le Wizard UX & Parcours.
  final VoidCallback? onSwitchToUxWizard;

  /// Désactive le changement d'étape pendant une génération IA si souhaité.
  final bool disabled;

  /// Retourne le nombre d'éléments produits pour l'étape QA [stage] de [project].
  static int itemCountForStage(SpecForgeProject project, QaForgeStage stage) {
    final qa = project.qaSpec;
    return switch (stage) {
      QaForgeStage.testFixtures => qa.fixtures.length,
      QaForgeStage.gherkinFeatures => qa.features.length,
      QaForgeStage.tddSuites => qa.tddSuites.length,
      QaForgeStage.qaReviewExport => qa.coherenceIssues.length,
    };
  }

  /// Compte les éléments en attente de modération pour [stage] dans [project].
  static int pendingModerationCountForStage(
    SpecForgeProject project,
    QaForgeStage stage, {
    ReverseSpecModerationRegistry? prunedCombinedRegistry,
  }) => ProjectWizardModerationTracker.pendingCountForQaStage(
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
    final hasNavButtons =
        onSwitchToSpecWizard != null || onSwitchToUxWizard != null;
    final visibleStages = QaForgeStage.values
        .where(
          (stage) => SpecForgePageVisibilityScope.isNotionVisible(
            context,
            descriptor: SpecForgePageVisibilityCatalog.qaWizard,
            notionId: QaWizardNotions.forStage(stage),
          ),
        )
        .toList();
    if (visibleStages.isEmpty && !hasNavButtons) {
      return const SizedBox.shrink();
    }

    return Container(
      key: const ValueKey('qa-wizard-stepper'),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final stackNavButtons = hasNavButtons && maxWidth < 680;
          final showChevrons = maxWidth >= 440;
          final horizontalPadding = maxWidth < 440 ? 8.0 : 16.0;

          final navButtons = <Widget>[
            if (onSwitchToSpecWizard != null)
              Tooltip(
                message: 'Basculer vers le Wizard de spécification métier',
                child: TextButton.icon(
                  key: const ValueKey('qa-switch-to-spec-wizard-btn'),
                  onPressed: disabled ? null : onSwitchToSpecWizard,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.description_outlined, size: 16),
                  label: const Text('Métier'),
                ),
              ),
            if (onSwitchToUxWizard != null)
              Tooltip(
                message: 'Basculer vers le Wizard UX & Parcours',
                child: TextButton.icon(
                  key: const ValueKey('qa-switch-to-ux-wizard-btn'),
                  onPressed: disabled ? null : onSwitchToUxWizard,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.design_services_outlined, size: 16),
                  label: const Text('UX'),
                ),
              ),
          ];

          final stepTilesRow = Row(
            children: [
              if (!stackNavButtons && navButtons.isNotEmpty) ...[
                for (var b = 0; b < navButtons.length; b++) ...[
                  if (b > 0) const SizedBox(width: 6),
                  navButtons[b],
                ],
                const SizedBox(width: 10),
              ],
              for (var i = 0; i < visibleStages.length; i++) ...[
                if (i > 0)
                  showChevrons
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                        )
                      : const SizedBox(width: 4),
                Expanded(
                  child: _QaStageStepTile(
                    stage: visibleStages[i],
                    stepNumber: i + 1,
                    itemCount: itemCountForStage(
                      project,
                      visibleStages[i],
                    ),
                    pendingModerationCount: pendingModerationCountForStage(
                      project,
                      visibleStages[i],
                      prunedCombinedRegistry: prunedModeration,
                    ),
                    isAlertCount:
                        visibleStages[i] == QaForgeStage.qaReviewExport,
                    status: project.qaSpec.stageStateFor(visibleStages[i]).status,
                    isValidated: project.qaSpec.isStageValidated(
                      visibleStages[i],
                    ),
                    isActive:
                        project.qaSpec.currentStage == visibleStages[i],
                    onTap: disabled
                        ? null
                        : () => onSelectStage(visibleStages[i]),
                    onAlertBadgeTap:
                        visibleStages[i] == QaForgeStage.qaReviewExport &&
                            project.qaSpec.coherenceIssues.isNotEmpty
                        ? () => showSpecAnomalyDialog(
                            context,
                            title:
                                'Anomalies de cohérence BDD / TDD (${project.qaSpec.coherenceIssues.length})',
                            subtitle: project.name,
                            items: [
                              for (final issue
                                  in project.qaSpec.coherenceIssues)
                                SpecAnomalyCauseItem(
                                  code: issue.code,
                                  title: issue.title,
                                  description: issue.description,
                                  suggestion: issue.suggestion,
                                  severity: issue.severity,
                                ),
                            ],
                            primaryActionLabel:
                                project.qaSpec.currentStage ==
                                        QaForgeStage.qaReviewExport ||
                                    disabled
                                ? null
                                : 'Ouvrir Revue QA',
                            onPrimaryAction:
                                project.qaSpec.currentStage ==
                                        QaForgeStage.qaReviewExport ||
                                    disabled
                                ? null
                                : () =>
                                      onSelectStage(QaForgeStage.qaReviewExport),
                          )
                        : null,
                  ),
                ),
              ],
            ],
          );

          return Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 10,
            ),
            child: stackNavButtons
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: navButtons,
                      ),
                      const SizedBox(height: 8),
                      stepTilesRow,
                    ],
                  )
                : stepTilesRow,
          );
        },
      ),
    );
  }
}

class _QaStageStepTile extends StatelessWidget {
  const _QaStageStepTile({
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

  final QaForgeStage stage;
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
          descriptor: SpecForgePageVisibilityCatalog.qaWizard,
          notionId: QaWizardNotions.stepperAgentSubtitle,
        );
    final showCounts =
        !isLight &&
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.qaWizard,
          notionId: QaWizardNotions.stepperCounts,
        );
    final effectiveStatus = isValidated
        ? SpecStageStatus.validated
        : (status == SpecStageStatus.validated
              ? SpecStageStatus.inProgress
              : status);
    final validatedBorderColor = theme.brightness == Brightness.dark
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTight = constraints.maxWidth < 76;
        final horizontalPad = isTight ? 4.0 : 10.0;
        final avatarRadius = isTight ? 10.0 : 13.0;
        final gap = isTight ? 4.0 : 8.0;

        return WizardStepBadge(
          badgeKey: ValueKey('qa-step-badge-${stage.name}'),
          badgeTapKey: ValueKey('qa-step-badge-tap-${stage.name}'),
          moderationBadgeKey: ValueKey('qa-step-pending-${stage.name}'),
          count: (!showCounts && !isAlertCount) ? 0 : itemCount,
          pendingModerationCount: pendingModerationCount,
          isActive: isActive,
          isAlert: isAlertCount,
          onBadgeTap: onAlertBadgeTap,
          child: InkWell(
            key: ValueKey('qa-step-tile-${stage.name}'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              key: ValueKey('qa-step-card-${stage.name}'),
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPad,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor, width: borderWidth),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: avatarRadius,
                    backgroundColor: isActive
                        ? colors.primary
                        : (isValidated
                              ? colors.secondary
                              : colors.surfaceContainerHighest),
                    child: isValidated
                        ? Icon(
                            Icons.check_rounded,
                            size: isTight ? 12 : 15,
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
                  SizedBox(width: gap),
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
      },
    );
  }
}
