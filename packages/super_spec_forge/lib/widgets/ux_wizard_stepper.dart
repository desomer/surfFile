/// Barre de navigation horizontale des 4 étapes du wizard UX ([UxWizardStepper]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/reverse_spec_moderation.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_forge_stage.dart';
import '../services/project_wizard_moderation_tracker.dart';
import '../services/ux_project_aggregator.dart';
import 'spec_anomaly_dialog.dart';
import 'spec_forge_glass.dart';
import 'spec_wizard_stepper.dart';
import 'ux_workspace/ux_feature_scope_widgets.dart';

/// Affiche la progression dans les 5 étapes UX spécialisées et permet de naviguer entre elles.
class UxWizardStepper extends StatelessWidget {
  /// Crée la barre de progression UX pour [project].
  const UxWizardStepper({
    required this.project,
    required this.onSelectStage,
    this.rawProject,
    this.scopeMode = UxWorkspaceScopeMode.activeFeature,
    this.onScopeModeChanged,
    this.onSwitchToSpecWizard,
    this.onSwitchToQaWizard,
    this.disabled = false,
    super.key,
  });

  /// Projet exposé au Wizard UX (feature active ou projection consolidée).
  final SpecForgeProject project;

  /// Projet brut optionnel permettant de connaître la feature active et le nombre total de features.
  final SpecForgeProject? rawProject;

  /// Portée actuellement sélectionnée (`FEAT en cours` ou `Tout le projet`).
  final UxWorkspaceScopeMode scopeMode;

  /// Callback de changement de portée d'affichage UX.
  final ValueChanged<UxWorkspaceScopeMode>? onScopeModeChanged;

  /// Callback appelé lors du clic sur une étape UX.
  final ValueChanged<UxForgeStage> onSelectStage;

  /// Callback optionnel permettant de basculer vers le Wizard de spécification métier.
  final VoidCallback? onSwitchToSpecWizard;

  /// Callback optionnel permettant de basculer vers le Wizard BDD / Gherkin & TDD.
  final VoidCallback? onSwitchToQaWizard;

  /// Désactive le changement d'étape pendant une génération IA si souhaité.
  final bool disabled;

  /// Retourne le nombre d'éléments produits pour l'étape UX [stage] de [project].
  static int itemCountForStage(SpecForgeProject project, UxForgeStage stage) {
    final ux = project.uxSpec;
    return switch (stage) {
      UxForgeStage.userJourneys => ux.journeys.length,
      UxForgeStage.iaNavigation => ux.navigation.routes.length,
      UxForgeStage.appShell => ux.navigation.shells.length,
      UxForgeStage.screenBlueprints => ux.screens.length,
      UxForgeStage.documentBlueprints => ux.documents.length,
      UxForgeStage.uxReviewExport => ux.coherenceIssues.length,
    };
  }

  /// Compte les éléments en attente de modération pour [stage] dans [project].
  static int pendingModerationCountForStage(
    SpecForgeProject project,
    UxForgeStage stage, {
    ReverseSpecModerationRegistry? prunedCombinedRegistry,
  }) => ProjectWizardModerationTracker.pendingCountForUxStage(
    project,
    stage,
    prunedCombinedRegistry: prunedCombinedRegistry,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sourceProject = rawProject ?? project;
    final prunedModeration = ProjectWizardModerationTracker.prunedCombined(
      sourceProject,
    );
    final showScopeSelector = onScopeModeChanged != null;

    Widget buildStepsRow({required bool inlineScopeSelector}) {
      return Row(
        children: [
          if (onSwitchToSpecWizard != null) ...[
            Tooltip(
              message: 'Basculer vers le Wizard de spécification métier',
              child: TextButton.icon(
                key: const ValueKey('ux-switch-to-spec-wizard-btn'),
                onPressed: onSwitchToSpecWizard,
                icon: const Icon(Icons.description_outlined, size: 16),
                label: const Text('Wizard Métier'),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (showScopeSelector && inlineScopeSelector) ...[
            UxScopeModeSelector(
              rawProject: sourceProject,
              scopeMode: scopeMode,
              onChanged: disabled ? null : onScopeModeChanged,
              compact: true,
            ),
            const SizedBox(width: 10),
          ],
          for (var i = 0; i < UxForgeStage.values.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
              ),
            Expanded(
              child: _UxStageStepTile(
                stage: UxForgeStage.values[i],
                itemCount: itemCountForStage(project, UxForgeStage.values[i]),
                pendingModerationCount: pendingModerationCountForStage(
                  sourceProject,
                  UxForgeStage.values[i],
                  prunedCombinedRegistry: prunedModeration,
                ),
                isAlertCount:
                    UxForgeStage.values[i] == UxForgeStage.uxReviewExport,
                isValidated: project.uxSpec.isStageValidated(
                  UxForgeStage.values[i],
                ),
                isActive:
                    project.uxSpec.currentStage == UxForgeStage.values[i],
                onTap: disabled
                    ? null
                    : () => onSelectStage(UxForgeStage.values[i]),
                onAlertBadgeTap:
                    UxForgeStage.values[i] == UxForgeStage.uxReviewExport &&
                        project.uxSpec.coherenceIssues.isNotEmpty
                    ? () => showSpecAnomalyDialog(
                        context,
                        title:
                            'Anomalies de cohérence UX (${project.uxSpec.coherenceIssues.length})',
                        subtitle: project.name,
                        items: [
                          for (final issue in project.uxSpec.coherenceIssues)
                            SpecAnomalyCauseItem(
                              code: issue.code,
                              title: issue.title,
                              description: issue.description,
                              suggestion: issue.suggestion,
                              severity: issue.severity,
                            ),
                        ],
                        primaryActionLabel:
                            project.uxSpec.currentStage ==
                                    UxForgeStage.uxReviewExport ||
                                disabled
                            ? null
                            : 'Ouvrir Audit UX',
                        onPrimaryAction:
                            project.uxSpec.currentStage ==
                                    UxForgeStage.uxReviewExport ||
                                disabled
                            ? null
                            : () => onSelectStage(UxForgeStage.uxReviewExport),
                      )
                    : null,
              ),
            ),
          ],
          if (onSwitchToQaWizard != null) ...[
            const SizedBox(width: 8),
            TextButton.icon(
              key: const ValueKey('ux-switch-to-qa-wizard-btn'),
              onPressed: disabled ? null : onSwitchToQaWizard,
              icon: const Icon(Icons.science_outlined, size: 16),
              label: const Text('BDD / TDD'),
            ),
          ],
        ],
      );
    }

    return Container(
      key: const ValueKey('ux-wizard-stepper'),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: !showScopeSelector
          ? buildStepsRow(inlineScopeSelector: false)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    UxScopeModeSelector(
                      rawProject: sourceProject,
                      scopeMode: scopeMode,
                      onChanged: disabled ? null : onScopeModeChanged,
                    ),
                    Text(
                      scopeMode == UxWorkspaceScopeMode.wholeProject
                          ? 'Filtre liste : Tout le projet (${sourceProject.totalFeatureCount} FEAT) · Nouveaux ajouts dans ${sourceProject.activeFeature.displayLabel} · SuperDesigner partagé'
                          : 'Filtre liste : ${sourceProject.activeFeature.displayLabel} · SuperDesigner partagé (${sourceProject.totalFeatureCount} FEAT)',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                buildStepsRow(inlineScopeSelector: false),
              ],
            ),
    );
  }
}

class _UxStageStepTile extends StatelessWidget {
  const _UxStageStepTile({
    required this.stage,
    required this.itemCount,
    required this.pendingModerationCount,
    required this.isAlertCount,
    required this.isValidated,
    required this.isActive,
    required this.onTap,
    this.onAlertBadgeTap,
  });

  final UxForgeStage stage;
  final int itemCount;
  final int pendingModerationCount;
  final bool isAlertCount;
  final bool isValidated;
  final bool isActive;
  final VoidCallback? onTap;
  final VoidCallback? onAlertBadgeTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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

    return WizardStepBadge(
      badgeKey: ValueKey('ux-step-badge-${stage.name}'),
      badgeTapKey: ValueKey('ux-step-badge-tap-${stage.name}'),
      moderationBadgeKey: ValueKey('ux-step-pending-${stage.name}'),
      count: itemCount,
      pendingModerationCount: pendingModerationCount,
      isActive: isActive,
      isAlert: isAlertCount,
      onBadgeTap: onAlertBadgeTap,
      child: InkWell(
        key: ValueKey('ux-step-tile-${stage.name}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: LayoutBuilder(
          builder: (context, tileConstraints) {
            final ultraCompact = tileConstraints.maxWidth < 96;
            return Container(
              key: ValueKey('ux-step-card-${stage.name}'),
              padding: EdgeInsets.symmetric(
                horizontal: ultraCompact ? 6 : 10,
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
                    radius: ultraCompact ? 11 : 13,
                    backgroundColor: isActive
                        ? colors.primary
                        : (isValidated
                              ? colors.secondary
                              : colors.surfaceContainerHighest),
                    child: isValidated
                        ? Icon(
                            Icons.check_rounded,
                            size: ultraCompact ? 13 : 15,
                            color: isActive
                                ? colors.onPrimary
                                : colors.onSecondary,
                          )
                        : Text(
                            '${stage.stepNumber}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isActive
                                  ? colors.onPrimary
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                  ),
                  SizedBox(width: ultraCompact ? 5 : 8),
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
                        if (!ultraCompact)
                          Text(
                            stage.agentTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: fgColor.withValues(alpha: 0.8),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
