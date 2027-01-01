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

  /// États connus des règles de gestion désignées par [refs]. Une règle sans
  /// état ne dit rien : la plupart n'en ont pas.
  static List<ImplementationState> _knownRuleStates(
    SpecForgeProject project,
    Iterable<String> refs,
  ) {
    final needles = {for (final ref in refs) _norm(ref)}..remove('');
    return [
      for (final rule in project.businessRules)
        if (needles.contains(_norm(rule.id)) ||
            needles.contains(_norm(rule.code)))
          ?project.implementationStates[rule.id],
    ];
  }

  static ImplementationState? _combineKnown(
    Iterable<ImplementationState?> states,
  ) {
    final known = states.nonNulls;
    return known.isEmpty ? null : ImplementationState.combine(known);
  }

  /// État d'un écran, déduit des exigences qu'il réalise et du sien s'il est
  /// connu.
  static ImplementationState stateOfScreen(
    SpecForgeProject project,
    UxScreenSpec screen,
  ) =>
      _combineKnown([
        stateOfRequirements(project, screen.requirementIds),
        project.implementationStates[screen.id],
      ]) ??
      ImplementationState.toCreate;

  /// État d'une feature Gherkin, déduit des exigences et des règles de gestion
  /// de ses scénarios.
  static ImplementationState stateOfQaFeature(
    SpecForgeProject project,
    GherkinFeatureSpec feature,
  ) =>
      _combineKnown([
        stateOfRequirements(project, [
          for (final scenario in feature.scenarios) ...scenario.requirementIds,
        ]),
        ..._knownRuleStates(project, [
          for (final scenario in feature.scenarios) ...scenario.businessRuleIds,
        ]),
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
              _combineKnown([
                    stateOfRequirements(project, testCase.requirementIds),
                    ..._knownRuleStates(project, testCase.businessRuleIds),
                  ]) !=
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
