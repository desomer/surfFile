/// Tests de la spécification (scénarios BDD et cas TDD) liés à un élément du
/// Design ([LinkedTestsResolver]), cités dans les prompts de Construire.
library;

import 'package:flutter/foundation.dart';

import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/usecase_orchestration_spec.dart';

/// Scénarios et cas de tests liés à un modèle ou à un cas d'usage.
@immutable
class LinkedTests {
  /// Crée la sélection.
  LinkedTests({
    List<({SpecFeatureSpec feature, GherkinScenarioSpec scenario})> scenarios =
        const [],
    List<
          ({
            SpecFeatureSpec feature,
            TddTestSuiteSpec suite,
            List<TddTestCaseSpec> cases,
          })
        >
        suites =
        const [],
  }) : scenarios = List.unmodifiable(scenarios),
       suites = List.unmodifiable(suites);

  /// Aucun test lié.
  static final LinkedTests none = LinkedTests();

  /// Scénarios Gherkin, avec la feature du projet qui les porte.
  final List<({SpecFeatureSpec feature, GherkinScenarioSpec scenario})>
  scenarios;

  /// Suites TDD, réduites aux cas liés.
  final List<
    ({
      SpecFeatureSpec feature,
      TddTestSuiteSpec suite,
      List<TddTestCaseSpec> cases,
    })
  >
  suites;

  /// Vrai si rien n'est lié.
  bool get isEmpty => scenarios.isEmpty && suites.isEmpty;
}

/// Retrouve les tests d'un élément du Design par ses règles, ses exigences et
/// son objet métier d'origine.
///
/// Les codes (`RG-001`, `EXF-001`) se répètent d'une feature à l'autre : un code
/// seul ne suffit que s'il est unique dans un projet relié au domaine.
abstract final class LinkedTestsResolver {
  static final RegExp _codeRegex = RegExp('[A-Z]+(?:-[A-Z0-9]+)*-[0-9]+');

  /// Tests du contrat [entryId] de [domain].
  static LinkedTests forModel({
    required SpecForgeProject project,
    required FunctionalDomain domain,
    required String entryId,
  }) {
    final contracts = domain.contracts;
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return LinkedTests.none;
    final origin = contracts.details[entryId]?.specOrigin;
    final name = DomainContracts.technicalNameOf(entry).toLowerCase();
    final rules = contracts.businessRulesFor(entry);
    return _collect(
      project,
      matchesRule: (feature, rule) => rules.any(
        (r) => r.id == rule.id || _sameRule(r, rule),
      ),
      matchesObject: (feature, objectId) => feature.businessObjects.any(
        (o) =>
            (o.id == objectId ||
                o.technicalName.toLowerCase() == objectId.toLowerCase()) &&
            (o.id == origin?.specObjectId ||
                (origin?.projectId == project.id &&
                    o.technicalName.toLowerCase() == name)),
      ),
    );
  }

  /// Tests du cas d'usage [useCase] de [domain].
  static LinkedTests forUseCase({
    required SpecForgeProject project,
    required FunctionalDomain domain,
    required ApplicationUseCaseSpec useCase,
  }) {
    final refs = {for (final r in useCase.linkedSpecRefs) r.trim()};
    final codes = {
      for (final text in [...useCase.linkedSpecRefs, ...useCase.businessRules])
        for (final match in _codeRegex.allMatches(text.toUpperCase()))
          match.group(0)!,
    };
    final isLinked =
        domain.contracts?.details.values.any(
          (d) => d.specOrigin?.projectId == project.id,
        ) ??
        false;
    final ruleTitles = <String, Set<String>>{};
    final requirementTitles = <String, Set<String>>{};
    for (final feature in project.allFeatures) {
      for (final rule in feature.businessRules) {
        ruleTitles
            .putIfAbsent(_code(rule.code), () => {})
            .add(rule.title.trim().toLowerCase());
      }
      for (final r in feature.cahierDesCharges.functionalRequirements) {
        requirementTitles
            .putIfAbsent(_code(r.code), () => {})
            .add(r.title.trim().toLowerCase());
      }
    }
    bool cited(String code, String title, Map<String, Set<String>> titles) =>
        codes.contains(_code(code)) &&
        ((title.trim().isNotEmpty &&
                useCase.businessRules.any(
                  (text) =>
                      text.toUpperCase().contains(_code(code)) &&
                      text.toLowerCase().contains(title.trim().toLowerCase()),
                )) ||
            (isLinked && titles[_code(code)]?.length == 1));

    return _collect(
      project,
      matchesRule: (feature, rule) =>
          refs.contains(rule.id) || cited(rule.code, rule.title, ruleTitles),
      matchesRequirement: (feature, id, code, title) =>
          refs.contains(id) || cited(code, title, requirementTitles),
      matchesUseCase: (feature, id) => refs.contains(id),
    );
  }

  static String _code(String raw) => raw.trim().toUpperCase();

  static bool _sameRule(BusinessRuleSpec a, BusinessRuleSpec b) =>
      a.code.trim().isNotEmpty &&
      _code(a.code) == _code(b.code) &&
      a.title.trim().toLowerCase() == b.title.trim().toLowerCase();

  static LinkedTests _collect(
    SpecForgeProject project, {
    required bool Function(SpecFeatureSpec feature, BusinessRuleSpec rule)
    matchesRule,
    bool Function(SpecFeatureSpec feature, String objectId)? matchesObject,
    bool Function(
      SpecFeatureSpec feature,
      String id,
      String code,
      String title,
    )?
    matchesRequirement,
    bool Function(SpecFeatureSpec feature, String id)? matchesUseCase,
  }) {
    final scenarios =
        <({SpecFeatureSpec feature, GherkinScenarioSpec scenario})>[];
    final suites =
        <
          ({
            SpecFeatureSpec feature,
            TddTestSuiteSpec suite,
            List<TddTestCaseSpec> cases,
          })
        >[];
    for (final feature in project.allFeatures) {
      if (feature.qaSpec.features.isEmpty && feature.qaSpec.tddSuites.isEmpty) {
        continue;
      }
      // Un test cite une règle ou une exigence de sa feature par id ou par code.
      final rules = <String>{
        for (final rule in feature.businessRules)
          if (matchesRule(feature, rule)) ...[rule.id, _code(rule.code)],
      };
      final requirements = <String>{
        if (matchesRequirement != null)
          for (final r in feature.cahierDesCharges.functionalRequirements)
            if (matchesRequirement(feature, r.id, r.code, r.title)) ...[
              r.id,
              _code(r.code),
            ],
      };
      bool cites(List<String> refs, Set<String> wanted) =>
          refs.any((r) => wanted.contains(r) || wanted.contains(_code(r)));

      for (final gherkin in feature.qaSpec.features) {
        for (final scenario in gherkin.scenarios) {
          if (cites(scenario.businessRuleIds, rules) ||
              cites(scenario.requirementIds, requirements) ||
              (matchesUseCase != null &&
                  scenario.useCaseIds.any((id) => matchesUseCase(feature, id)))) {
            scenarios.add((feature: feature, scenario: scenario));
          }
        }
      }
      for (final suite in feature.qaSpec.tddSuites) {
        final wholeSuite =
            suite.targetObjectId.isNotEmpty &&
            (matchesObject?.call(feature, suite.targetObjectId) ?? false);
        final cases = [
          for (final testCase in suite.cases)
            if (wholeSuite ||
                cites(testCase.businessRuleIds, rules) ||
                cites(testCase.requirementIds, requirements))
              testCase,
        ];
        if (cases.isNotEmpty) {
          suites.add((feature: feature, suite: suite, cases: cases));
        }
      }
    }
    return LinkedTests(scenarios: scenarios, suites: suites);
  }
}
