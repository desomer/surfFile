/// Périmètre réellement à chiffrer selon l'état de réalisation des artefacts ([CostImplementationScope]).
library;

import '../models/enterprise_rate_card.dart';
import '../models/implementation_state.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_screen_spec.dart';

/// Déduit, pour chaque artefact d'un projet, s'il reste une charge à budgéter.
abstract final class CostImplementationScope {
  /// État résumé des exigences désignées par [refs] (identifiant ou code), ou
  /// `null` si aucune référence n'est connue du projet.
  static ImplementationState? stateOfRequirements(
    SpecForgeProject project,
    Iterable<String> refs,
  ) {
    final needles = {for (final ref in refs) _norm(ref)}..remove('');
    if (needles.isEmpty) return null;
    final cdc = project.cahierDesCharges;
    final states = <ImplementationState>[
      for (final req in cdc.functionalRequirements)
        if (needles.contains(_norm(req.id)) || needles.contains(_norm(req.code)))
          project.implementationStateOf(req.id),
      for (final nfr in cdc.nonFunctionalRequirements)
        if (needles.contains(_norm(nfr.id)) || needles.contains(_norm(nfr.code)))
          project.implementationStateOf(nfr.id),
    ];
    return states.isEmpty ? null : ImplementationState.combine(states);
  }

  /// État d'un écran, déduit des exigences qu'il réalise, sinon le sien.
  static ImplementationState stateOfScreen(
    SpecForgeProject project,
    UxScreenSpec screen,
  ) =>
      stateOfRequirements(project, screen.requirementIds) ??
      project.implementationStateOf(screen.id);

  /// État commun des règles de gestion désignées par [refs], ou `null`.
  static ImplementationState? stateOfRules(
    SpecForgeProject project,
    Iterable<String> refs,
  ) {
    final needles = {for (final ref in refs) _norm(ref)}..remove('');
    final states = [
      for (final rule in project.businessRules)
        if (needles.contains(_norm(rule.id)) ||
            needles.contains(_norm(rule.code)))
          project.implementationStateOf(rule.id),
    ];
    return states.isEmpty ? null : ImplementationState.combine(states);
  }

  /// État d'une feature Gherkin, déduit des exigences de ses scénarios, sinon de
  /// leurs règles de gestion.
  static ImplementationState stateOfQaFeature(
    SpecForgeProject project,
    GherkinFeatureSpec feature,
  ) =>
      stateOfRequirements(project, [
        for (final scenario in feature.scenarios) ...scenario.requirementIds,
      ]) ??
      stateOfRules(project, [
        for (final scenario in feature.scenarios) ...scenario.businessRuleIds,
      ]) ??
      ImplementationState.toCreate;

  /// Cas de tests restant à écrire dans [suite] : ceux constatés manquants, et
  /// ceux de présence inconnue qui ne portent pas uniquement sur de l'existant.
  static List<TddTestCaseSpec> remainingTestCases(
    SpecForgeProject project,
    TddTestSuiteSpec suite,
  ) => [
    for (final testCase in suite.cases)
      if (testCase.presence == TddTestPresence.missing ||
          (testCase.presence == null &&
              (stateOfRequirements(project, testCase.requirementIds) ??
                      stateOfRules(project, testCase.businessRuleIds)) !=
                  ImplementationState.existing))
        testCase,
  ];

  /// Vrai si [suite] ne demande plus aucun travail.
  static bool isTddSuiteDone(SpecForgeProject project, TddTestSuiteSpec suite) =>
      suite.cases.isNotEmpty && remainingTestCases(project, suite).isEmpty;

  /// Calibre retenu pour [state] : une taille de moins pour une évolution.
  static CostTShirtSize sizeFor(
    CostTShirtSize size,
    ImplementationState state,
  ) {
    if (state != ImplementationState.toModify) return size;
    final sizes = CostTShirtSize.standardSizes;
    final index = sizes.indexOf(size);
    return index <= 0 ? size : sizes[index - 1];
  }

  static String _norm(String value) => value.trim().toLowerCase();
}
