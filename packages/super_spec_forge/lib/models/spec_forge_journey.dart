/// Avancement d'un projet dans le nouveau menu et prochaine action proposée
/// ([SpecForgeJourney], [SpecForgeNextAction]), déduits des étapes déjà suivies.
library;

import 'package:flutter/foundation.dart';

import 'business_rule_spec.dart';
import 'project_audit_spec.dart';
import 'spec_forge_navigation_catalog.dart';
import 'spec_forge_project.dart';
import 'spec_forge_stage.dart';
import 'spec_initiative.dart';
import 'spec_remaining_work.dart';

/// Avancement d'une rubrique du projet.
enum SpecForgeSectionProgress {
  /// Rien n'a été commencé.
  todo('À faire'),

  /// Du contenu existe, ou la fin ne peut pas être établie avec certitude.
  inProgress('En cours'),

  /// Toutes les étapes suivies sont validées.
  done('Terminé');

  const SpecForgeSectionProgress(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Prochaine action utile pour la feature active.
@immutable
class SpecForgeNextAction {
  /// Crée une action ouvrant [pageId], à l'étape [stage] pour le wizard.
  const SpecForgeNextAction({
    required this.title,
    required this.detail,
    required this.pageId,
    this.stage,
  });

  /// Ce qu'il reste à faire.
  final String title;

  /// Emplacement ou justification.
  final String detail;

  /// Page à ouvrir.
  final String pageId;

  /// Étape du wizard de spécification à afficher.
  final SpecForgeStage? stage;
}

/// Lecture de l'avancement d'un projet pour sa feature active.
@immutable
class SpecForgeJourney {
  /// Lit l'avancement de [project], complété par ce que le projet ne contient
  /// pas lui-même : catalogue Design et backlog de build.
  const SpecForgeJourney(
    this.project, {
    this.pendingDecisions = SpecPendingDecisions.none,
    this.promotedFeatureIds = const <String>{},
    this.hasBuildRequests = false,
  });

  /// Projet lu.
  final SpecForgeProject project;

  /// Décisions en attente sur les spécifications.
  final SpecPendingDecisions pendingDecisions;

  /// Features dont des objets sont déjà repris dans Design.
  final Set<String> promotedFeatureIds;

  /// Vrai si des demandes de build existent pour le projet.
  final bool hasBuildRequests;

  /// Rubriques dont l'avancement est affiché, dans l'ordre.
  static const List<SpecForgeNavSection> trackedSections =
      <SpecForgeNavSection>[
        SpecForgeNavSection.frame,
        SpecForgeNavSection.specify,
        SpecForgeNavSection.evaluate,
        SpecForgeNavSection.design,
        SpecForgeNavSection.build,
      ];

  SpecFeatureSpec get _feature => project.activeFeature;

  static List<SpecForgeStage> _specifyStagesOf(SpecFeatureSpec feature) =>
      <SpecForgeStage>[
        for (final stage in feature.enabledFeatureScopedStages)
          if (stage != SpecForgeStage.vision) stage,
      ];

  bool get _isAuditGo =>
      project.projectAudit.decision == ProjectAuditDecision.go ||
      project.projectAudit.decision == ProjectAuditDecision.goWithReserves;

  /// Vrai si une règle active n'a pas de condition ou pas d'effet.
  static bool isIncompleteRule(BusinessRuleSpec rule) =>
      rule.active &&
      (rule.condition.trim().isEmpty || rule.effect.trim().isEmpty);

  /// Nombre de règles actives incomplètes dans [feature].
  static int incompleteRulesCount(SpecFeatureSpec feature) =>
      feature.businessRules.where(isIncompleteRule).length;

  /// Avancement de [section]. « Terminé » n'est affirmé que si l'application
  /// peut l'établir : la conception et la construction restent « En cours ».
  SpecForgeSectionProgress progressOf(SpecForgeNavSection section) {
    SpecForgeSectionProgress from({required bool started, bool done = false}) =>
        done
        ? SpecForgeSectionProgress.done
        : started
        ? SpecForgeSectionProgress.inProgress
        : SpecForgeSectionProgress.todo;

    final features = SpecPendingDecisions.activeFeaturesOf(project);
    final idea = project.initialIdea;
    bool hasContent(SpecFeatureSpec feature, SpecForgeStage stage) =>
        feature.hasStageContent(stage, projectInitialIdea: idea);
    bool isValidated(SpecFeatureSpec feature, SpecForgeStage stage) =>
        feature.isStageValidated(stage, projectInitialIdea: idea);

    switch (section) {
      case SpecForgeNavSection.frame:
        return from(
          started: features.any(
            (feature) =>
                hasContent(feature, SpecForgeStage.vision) ||
                feature
                    .stageStateFor(SpecForgeStage.vision)
                    .messages
                    .isNotEmpty,
          ),
          done:
              features.isNotEmpty &&
              features.every(
                (feature) => isValidated(feature, SpecForgeStage.vision),
              ),
        );
      case SpecForgeNavSection.specify:
        return from(
          // La revue se nourrit du cadrage : seule, elle ne prouve rien.
          started: features.any(
            (feature) =>
                _specifyStagesOf(feature).any(
                  (stage) =>
                      stage != SpecForgeStage.reviewExport &&
                      hasContent(feature, stage),
                ) ||
                feature.uxSpec.hasContent ||
                feature.qaSpec.hasContent,
          ),
          // Des étapes validées ne suffisent pas tant qu'une décision manque.
          done:
              features.isNotEmpty &&
              pendingDecisions.all.isEmpty &&
              features.every(
                (feature) =>
                    _specifyStagesOf(feature)
                        .every((stage) => isValidated(feature, stage)),
              ),
        );
      case SpecForgeNavSection.evaluate:
        final hasCost =
            project.hasProjectCostContent ||
            features.any((feature) => feature.costSpec.hasContent);
        return from(
          started:
              hasCost ||
              project.projectAudit.decision != ProjectAuditDecision.pending,
          done: hasCost && _isAuditGo,
        );
      case SpecForgeNavSection.design:
        return from(started: promotedFeatureIds.isNotEmpty);
      case SpecForgeNavSection.build:
        return from(started: hasBuildRequests);
      case _:
        return SpecForgeSectionProgress.todo;
    }
  }

  static SpecForgeNextAction _decisionsAction(int count, String where) =>
      SpecForgeNextAction(
        title: count == 1
            ? '1 décision à prendre $where'
            : '$count décisions à prendre $where',
        detail: 'Spécifier › Reste à faire',
        pageId: 'remaining_work',
      );

  /// Première chose utile à faire sur la feature active.
  SpecForgeNextAction get nextAction {
    if (!project.isStageValidated(SpecForgeStage.vision)) {
      final started = project.hasStageContent(SpecForgeStage.vision);
      return SpecForgeNextAction(
        title: started ? 'Terminer le cadrage' : 'Décrire le besoin',
        detail: 'Spécifier › Besoin métier › ${SpecForgeStage.vision.title}',
        pageId: 'wizard',
        stage: SpecForgeStage.vision,
      );
    }
    // Décider d'abord : une réponse peut changer une règle, donc ses tests.
    final featureDecisions = pendingDecisions.forFeature(_feature.id).length;
    if (featureDecisions > 0) {
      return _decisionsAction(featureDecisions, 'sur cette feature');
    }
    final incomplete = incompleteRulesCount(_feature);
    for (final stage in _specifyStagesOf(_feature)) {
      final needsRules =
          stage == SpecForgeStage.businessRules && incomplete > 0;
      if (project.isStageValidated(stage) && !needsRules) continue;
      return SpecForgeNextAction(
        title: needsRules
            ? incomplete == 1
                  ? '1 règle de gestion à compléter'
                  : '$incomplete règles de gestion à compléter'
            : '${project.hasStageContent(stage) && stage != SpecForgeStage.reviewExport ? 'Terminer' : 'Commencer'} : ${stage.title}',
        detail: 'Spécifier › Besoin métier › ${stage.title}',
        pageId: 'wizard',
        stage: stage,
      );
    }
    if (pendingDecisions.all.isNotEmpty) {
      return _decisionsAction(
        pendingDecisions.all.length,
        'sur les autres features',
      );
    }
    if (project.projectAudit.decision == ProjectAuditDecision.noGo) {
      return const SpecForgeNextAction(
        title: 'Lever les corrections demandées',
        detail: 'Évaluer › Cohérence et décision',
        pageId: 'project_audit',
      );
    }
    if (!_feature.costSpec.hasContent && !project.hasProjectCostContent) {
      return const SpecForgeNextAction(
        title: 'Estimer les coûts',
        detail: 'Évaluer › Estimation des coûts',
        pageId: 'cost_wizard',
      );
    }
    if (!_isAuditGo) {
      return const SpecForgeNextAction(
        title: 'Vérifier la cohérence et décider',
        detail: 'Évaluer › Cohérence et décision',
        pageId: 'project_audit',
      );
    }
    if (!promotedFeatureIds.contains(_feature.id) &&
        _feature.businessObjects.isNotEmpty) {
      return const SpecForgeNextAction(
        title: SpecForgeNavSection.promoteToDesignLabel,
        detail: 'Concevoir › ${SpecForgeNavSection.promoteToDesignLabel}',
        pageId: 'promote_to_design',
      );
    }
    if (!hasBuildRequests) {
      return const SpecForgeNextAction(
        title: 'Préparer les user stories',
        detail: 'Construire › User stories',
        pageId: 'user_story_wizard',
      );
    }
    return const SpecForgeNextAction(
      title: 'Suivre le backlog',
      detail: 'Construire › Backlog',
      pageId: 'build_backlog',
    );
  }
}
