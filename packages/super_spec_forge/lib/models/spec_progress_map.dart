/// Carte d'avancement de la spécification d'un projet : l'état de chaque étape
/// de chaque feature ([SpecProgressMap]), déduit de ce qui est déjà enregistré.
library;

import 'package:flutter/foundation.dart';

import 'qa/qa_forge_stage.dart';
import 'spec_forge_project.dart';
import 'spec_forge_stage.dart';
import 'spec_initiative.dart';
import 'spec_screens_scope.dart';
import 'ux/ux_forge_stage.dart';

/// État d'une étape sur une feature.
enum SpecProgressState {
  /// Étape validée, sans décision en attente.
  validated('Validé'),

  /// Du contenu ou des échanges existent.
  inProgress('En cours'),

  /// Une question ou un impact attend une décision.
  decision('Décision attendue'),

  /// Rien n'a été commencé.
  todo('À faire'),

  /// Étape désactivée, ou feature sans écran : elle ne compte pas.
  notApplicable('Sans objet');

  const SpecProgressState(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Colonne de la carte : une étape du besoin métier, les écrans ou les tests.
enum SpecProgressStep {
  /// Cadrage.
  vision('Cadrage', 'wizard', SpecForgeStage.vision),

  /// Exigences.
  specifications('Exigences', 'wizard', SpecForgeStage.specifications),

  /// Event Storming.
  eventStorming('Event Storming', 'wizard', SpecForgeStage.eventStorming),

  /// Recherche d'impact.
  impactAnalysis('Impacts', 'wizard', SpecForgeStage.impactAnalysis),

  /// Objets métier.
  businessObjects('Objets métier', 'wizard', SpecForgeStage.businessObjects),

  /// Example Mapping.
  exampleMapping('Exemples', 'wizard', SpecForgeStage.exampleMapping),

  /// Règles de gestion.
  businessRules('Règles', 'wizard', SpecForgeStage.businessRules),

  /// Revue.
  review('Revue', 'wizard', SpecForgeStage.reviewExport),

  /// Parcours et écrans.
  screens('Écrans', 'ux_wizard'),

  /// Scénarios de test.
  tests('Tests', 'qa_wizard');

  const SpecProgressStep(this.label, this.pageId, [this.stage]);

  /// Libellé de la colonne.
  final String label;

  /// Page du menu où l'étape se travaille.
  final String pageId;

  /// Étape du wizard de spécification, ou `null` pour les écrans et les tests.
  final SpecForgeStage? stage;
}

/// Case de la carte.
@immutable
class SpecProgressCell {
  /// Crée la case de [step].
  const SpecProgressCell({
    required this.step,
    required this.state,
    this.decisionsCount = 0,
  });

  /// Étape concernée.
  final SpecProgressStep step;

  /// État de l'étape.
  final SpecProgressState state;

  /// Décisions attendues sur cette étape.
  final int decisionsCount;
}

/// Ligne de la carte : une feature et l'état de ses étapes.
@immutable
class SpecProgressRow {
  /// Crée la ligne de [feature].
  SpecProgressRow({
    required this.feature,
    required List<SpecProgressCell> cells,
  }) : cells = List<SpecProgressCell>.unmodifiable(cells);

  /// Feature lue.
  final SpecFeatureSpec feature;

  /// Une case par [SpecProgressStep], dans l'ordre.
  final List<SpecProgressCell> cells;

  /// Étapes à mener sur la page [pageId], sans celles qui sont sans objet.
  List<SpecProgressCell> cellsOfPage(String pageId) => <SpecProgressCell>[
    for (final cell in cells)
      if (cell.step.pageId == pageId &&
          cell.state != SpecProgressState.notApplicable)
        cell,
  ];
}

/// Features d'une même initiative.
@immutable
class SpecProgressGroup {
  /// Crée le groupe de [initiative].
  SpecProgressGroup({
    required this.initiative,
    required List<SpecProgressRow> rows,
  }) : rows = List<SpecProgressRow>.unmodifiable(rows);

  /// Initiative lue.
  final SpecInitiative initiative;

  /// Features non archivées, dans l'ordre du portefeuille.
  final List<SpecProgressRow> rows;

  /// Nombre d'étapes dans [state].
  int countOf(SpecProgressState state) => rows
      .expand((row) => row.cells)
      .where((cell) => cell.state == state)
      .length;

  /// Nombre d'étapes à mener, sans celles qui sont sans objet.
  int get stepsCount =>
      rows.length * SpecProgressStep.values.length -
      countOf(SpecProgressState.notApplicable);
}

/// Avancement des features d'un projet, sans les archivées ni les abandonnées.
@immutable
class SpecProgressMap {
  SpecProgressMap._(List<SpecProgressGroup> groups)
    : groups = List<SpecProgressGroup>.unmodifiable(groups);

  /// Lit l'avancement de [project].
  factory SpecProgressMap.of(SpecForgeProject project) =>
      SpecProgressMap._(<SpecProgressGroup>[
        for (final initiative in project.initiatives)
          if (!initiative.status.isExcluded)
            if (<SpecProgressRow>[
                  for (final feature in initiative.features)
                    if (!feature.status.isExcluded)
                      SpecProgressRow(
                        feature: feature,
                        cells: <SpecProgressCell>[
                          for (final step in SpecProgressStep.values)
                            _cellOf(project, feature, step),
                        ],
                      ),
                ]
                case final rows when rows.isNotEmpty)
              SpecProgressGroup(initiative: initiative, rows: rows),
      ]);

  /// Initiatives ayant au moins une feature non archivée.
  final List<SpecProgressGroup> groups;

  /// Ligne de la feature [featureId], ou `null` si elle n'est pas affichée.
  SpecProgressRow? rowOf(String featureId) => groups
      .expand((group) => group.rows)
      .where((row) => row.feature.id == featureId)
      .firstOrNull;

  /// Nombre de features affichées.
  int get featuresCount =>
      groups.fold(0, (total, group) => total + group.rows.length);

  /// Nombre de features validées ou livrées.
  int get validatedFeaturesCount => groups
      .expand((group) => group.rows)
      .where(
        (row) => row.feature.effectiveStatus.isSettled,
      )
      .length;

  /// Nombre d'étapes dans [state].
  int countOf(SpecProgressState state) =>
      groups.fold(0, (total, group) => total + group.countOf(state));

  /// Nombre d'étapes à mener, sans celles qui sont sans objet.
  int get stepsCount =>
      groups.fold(0, (total, group) => total + group.stepsCount);

  static SpecProgressCell _cellOf(
    SpecForgeProject project,
    SpecFeatureSpec feature,
    SpecProgressStep step,
  ) {
    final stage = step.stage;
    // Les compteurs de la feature ignorent déjà les étapes désactivées.
    // Une feature livrée n'attend plus de décision.
    final decisions = switch (step) {
      _ when feature.status.isClosed => 0,
      SpecProgressStep.exampleMapping => feature.openQuestionsCount,
      SpecProgressStep.impactAnalysis => feature.pendingImpactsCount,
      _ => 0,
    };
    final SpecProgressState state;
    if (stage != null) {
      state = !feature.isStageEnabled(stage)
          ? SpecProgressState.notApplicable
          // Une décision en attente prime sur une étape validée.
          : decisions > 0
          ? SpecProgressState.decision
          : _stageState(feature, stage, project.initialIdea);
    } else if (step == SpecProgressStep.screens) {
      state = project.screensScopeOf(feature) == SpecScreensScope.outOfScope
          ? SpecProgressState.notApplicable
          : _from(
              validated: UxForgeStage.values.every(
                feature.uxSpec.isStageValidated,
              ),
              started: feature.uxSpec.hasContent,
            );
    } else {
      state = _from(
        validated: QaForgeStage.values.every(feature.qaSpec.isStageValidated),
        started: feature.qaSpec.hasContent,
      );
    }
    return SpecProgressCell(
      step: step,
      state: state,
      decisionsCount: decisions,
    );
  }

  static SpecProgressState _stageState(
    SpecFeatureSpec feature,
    SpecForgeStage stage,
    String idea,
  ) {
    final current = feature.stageStateFor(stage);
    return _from(
      validated: feature.isStageValidated(stage, projectInitialIdea: idea),
      started:
          current.messages.isNotEmpty ||
          current.status == SpecStageStatus.validated ||
          // La revue se nourrit des autres étapes : leur contenu ne prouve rien.
          (stage != SpecForgeStage.reviewExport &&
              feature.hasStageContent(stage, projectInitialIdea: idea)),
    );
  }

  static SpecProgressState _from({
    required bool validated,
    required bool started,
  }) => validated
      ? SpecProgressState.validated
      : started
      ? SpecProgressState.inProgress
      : SpecProgressState.todo;
}
