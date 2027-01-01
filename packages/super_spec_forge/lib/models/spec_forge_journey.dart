/// Avancement d'un projet dans le nouveau menu et prochaine action proposée
/// ([SpecForgeJourney], [SpecForgeNextAction]), déduits des étapes déjà suivies.
library;

import 'package:flutter/foundation.dart';

import 'business_rule_spec.dart';
import 'project_audit_spec.dart';
import 'spec_feature_handoff.dart';
import 'run/run_request.dart';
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
    this.featureId,
    this.actionLabel,
    this.isClosing = false,
  });

  /// Ce qu'il reste à faire.
  final String title;

  /// Emplacement ou justification.
  final String detail;

  /// Page à ouvrir.
  final String pageId;

  /// Étape du wizard de spécification à afficher.
  final SpecForgeStage? stage;

  /// Feature à activer au lieu d'ouvrir [pageId] : sa propre prochaine action
  /// est alors proposée.
  final String? featureId;

  /// Libellé du bouton, ou `null` pour le libellé habituel.
  final String? actionLabel;

  /// Vrai si l'action termine le parcours : elle passe avant le relais entre
  /// métiers, qui n'a plus d'objet.
  final bool isClosing;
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
    this.builtFeatureIds = const <String>{},
  });

  /// Projet lu.
  final SpecForgeProject project;

  /// Décisions en attente sur les spécifications.
  final SpecPendingDecisions pendingDecisions;

  /// Features dont des objets sont déjà repris dans Design.
  final Set<String> promotedFeatureIds;

  /// Vrai si des demandes de build existent pour le projet.
  final bool hasBuildRequests;

  /// Features dont toutes les demandes de build sont terminées.
  final Set<String> builtFeatureIds;

  /// Features de [requests] dont toutes les demandes sont terminées et dont une
  /// au moins est résolue : des demandes toutes rejetées ne livrent rien.
  static Set<String> builtFeaturesOf(
    String projectId,
    Iterable<RunRequest> requests,
  ) {
    final resolved = <String>{};
    final open = <String>{};
    for (final request in requests) {
      final featureId = request.links.featureId?.trim() ?? '';
      if (featureId.isEmpty || request.links.projectId != projectId) continue;
      if (request.status.isOpen) open.add(featureId);
      if (request.status == RunRequestStatus.resolved) resolved.add(featureId);
    }
    return resolved.difference(open);
  }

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
  /// peut l'établir : la conception et la construction ne le sont qu'une fois le
  /// projet clos.
  SpecForgeSectionProgress progressOf(SpecForgeNavSection section) {
    if (project.isClosed && trackedSections.contains(section)) {
      return SpecForgeSectionProgress.done;
    }
    SpecForgeSectionProgress from({required bool started, bool done = false}) =>
        done
        ? SpecForgeSectionProgress.done
        : started
        ? SpecForgeSectionProgress.inProgress
        : SpecForgeSectionProgress.todo;

    // Une feature livrée reste au dossier : son travail compte comme terminé.
    final features = <SpecFeatureSpec>[
      for (final initiative in project.initiatives)
        if (!initiative.status.isExcluded)
          for (final feature in initiative.features)
            if (!feature.status.isExcluded) feature,
    ];
    final idea = project.initialIdea;
    bool hasContent(SpecFeatureSpec feature, SpecForgeStage stage) =>
        feature.hasStageContent(stage, projectInitialIdea: idea);
    bool isValidated(SpecFeatureSpec feature, SpecForgeStage stage) =>
        feature.status == SpecPortfolioStatus.delivered ||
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

  /// Fin du parcours : projet clos, feature close alors qu'une autre reste
  /// ouverte, ou feature construite qui n'attend plus que sa clôture.
  SpecForgeNextAction? get _closingAction {
    const closurePage = 'feature_closure';
    if (project.isClosed) {
      return const SpecForgeNextAction(
        title: 'Projet clos',
        detail: 'Toutes ses features sont closes',
        pageId: closurePage,
        actionLabel: 'Voir le constat',
        isClosing: true,
      );
    }
    if (!_feature.status.isOpen) {
      final next = SpecPendingDecisions.activeFeaturesOf(project).firstOrNull;
      if (next == null) return null;
      return SpecForgeNextAction(
        title: 'Passer à ${next.displayLabel}',
        detail: _feature.status.label,
        pageId: 'initiatives',
        featureId: next.id,
        isClosing: true,
      );
    }
    if (builtFeatureIds.contains(_feature.id)) {
      return const SpecForgeNextAction(
        title: 'Clôturer la feature',
        detail: 'Ses demandes de build sont terminées',
        pageId: closurePage,
        isClosing: true,
      );
    }
    return null;
  }

  /// Étape du projet où se trouve la feature active, ou `null` si le parcours
  /// est terminé ou sort des [trackedSections].
  ///
  /// Suit la même règle que l'accueil : le métier qui a la main dès que le
  /// relais a servi, sinon la rubrique de [nextAction].
  SpecForgeNavSection? get currentSection {
    final next = nextAction;
    if (next.isClosing) return null;
    switch (_feature.handoff.step) {
      case SpecFeatureHandoffStep.architect:
        return SpecForgeNavSection.design;
      case SpecFeatureHandoffStep.dev || SpecFeatureHandoffStep.taken:
        return SpecForgeNavSection.build;
      case SpecFeatureHandoffStep.product:
        break;
    }
    // Le cadrage se fait dans le wizard, rangé sous « Spécifier ».
    if (next.stage == SpecForgeStage.vision) return SpecForgeNavSection.frame;
    final section = SpecForgeNavSection.locate(next.pageId)?.section;
    return trackedSections.contains(section) ? section : null;
  }

  /// Première chose utile à faire sur la feature active.
  SpecForgeNextAction get nextAction {
    if (_closingAction case final closing?) return closing;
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
