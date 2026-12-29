/// Tests de l'état de réalisation des artefacts et du chiffrage limité à l'écart avec le SI.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/ai/spec_patch_applier.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/cost/cost_forge_spec.dart';
import 'package:super_spec_forge/models/cost/cost_wbs_item_spec.dart';
import 'package:super_spec_forge/models/enterprise_rate_card.dart';
import 'package:super_spec_forge/models/impact_analysis_spec.dart';
import 'package:super_spec_forge/models/implementation_state.dart';
import 'package:super_spec_forge/models/qa/gherkin_feature_spec.dart';
import 'package:super_spec_forge/models/qa/qa_forge_spec.dart';
import 'package:super_spec_forge/models/qa/tdd_suite_spec.dart';
import 'package:super_spec_forge/models/reverse_spec_moderation.dart';
import 'package:super_spec_forge/models/spec_cahier_des_charges.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_initiative.dart';
import 'package:super_spec_forge/services/cost_auto_seeder.dart';
import 'package:super_spec_forge/services/cost_coherence_analyzer.dart';
import 'package:super_spec_forge/services/cost_project_aggregator.dart';
import 'package:super_spec_forge/services/reverse_spec_feature_merger.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';

FunctionalRequirement _req(String id, String code) => FunctionalRequirement(
  id: id,
  code: code,
  title: 'Exigence $code',
  acceptanceCriteria: const ['a', 'b', 'c'],
);

SpecForgeProject _project({
  Map<String, ImplementationState> states = const {},
}) => SpecForgeProject.fromIdea(idea: 'Commandes', name: 'OMS', id: 'p')
    .copyWith(
      cahierDesCharges: SpecCahierDesCharges(
        functionalRequirements: [
          _req('r_new', 'EXF-001'),
          _req('r_mod', 'EXF-002'),
          _req('r_old', 'EXF-003'),
        ],
      ),
      businessObjects: [
        BusinessObjectSpec(id: 'o_old', name: 'Vente', technicalName: 'Sale'),
      ],
      implementationStates: states,
    );

const _states = {
  'r_mod': ImplementationState.toModify,
  'r_old': ImplementationState.existing,
  'o_old': ImplementationState.existing,
};

/// Feature telle qu'un import Reverse antérieur aux états l'a enregistrée.
SpecForgeProject _legacyReverse() => _project().copyWith(
  cahierDesCharges: SpecCahierDesCharges(
    functionalRequirements: [_req('exf_1', 'EXF-001'), _req('req_2', 'EXF-002')],
  ),
  businessObjects: [
    BusinessObjectSpec(id: 'obj-sale', name: 'Vente', technicalName: 'Sale'),
  ],
  impactAnalysis: ImpactAnalysisSpec(
    findings: [
      ImpactFindingSpec(
        id: 'imp_1',
        code: 'IMP-001',
        targetKind: ImpactTargetKind.domain,
        targetId: 'bc-card',
        targetName: 'Cartes',
        sourceScope: 'reverse_spec',
        impactLevel: ImpactLevel.high,
        actionType: ImpactActionType.integrate,
        status: ImpactDecisionStatus.accepted,
      ),
    ],
  ),
);

void main() {
  test('seul l’écart est chiffré : existant ignoré, évolution allégée', () {
    final project = _project(states: _states);
    final lots = CostAutoSeeder.seedFromProject(project).spec.wbsItems;
    expect([for (final l in lots) l.requirementIds.single], [
      'EXF-001',
      'EXF-002',
    ]);
    expect(lots.first.tshirtSize, CostTShirtSize.m);
    expect(lots.last.tshirtSize, CostTShirtSize.s);
    expect(lots.last.description, contains('Évolution d’un existant'));

    final gaps = CostAutoSeeder.findUncoveredArtifacts(project);
    expect(gaps.functionalRequirements, hasLength(2));
    expect(gaps.businessObjects, isEmpty);
  });

  test('les tests suivent l’état des exigences et la présence constatée', () {
    TddTestCaseSpec tc(String id, String req, TddTestPresence? presence) =>
        TddTestCaseSpec(
          id: id,
          title: id,
          requirementIds: [req],
          presence: presence,
        );
    final project = _project(states: _states).copyWith(
      qaSpec: QaForgeSpec(
        features: [
          GherkinFeatureSpec(
            id: 'bdd_old',
            title: 'Ancien',
            scenarios: [
              GherkinScenarioSpec(
                id: 's1',
                title: 's1',
                requirementIds: const ['EXF-003'],
              ),
            ],
          ),
        ],
        tddSuites: [
          TddTestSuiteSpec(
            id: 'tdd_done',
            name: 'Fait',
            cases: [
              tc('a', 'EXF-001', TddTestPresence.existing),
              tc('b', 'EXF-003', null),
            ],
          ),
          TddTestSuiteSpec(
            id: 'tdd_gap',
            name: 'Manque',
            cases: [
              tc('c', 'EXF-003', TddTestPresence.missing),
              tc('d', 'EXF-003', TddTestPresence.existing),
            ],
          ),
        ],
      ),
    );
    final lots = CostAutoSeeder.seedFromProject(project).spec.wbsItems;
    expect(lots.expand((l) => l.qaFeatureIds), isEmpty);
    expect(lots.expand((l) => l.tddSuiteIds), hasLength(1));
    expect(
      lots.last.description,
      contains('1 cas'),
    );
  });

  test('l’audit n’exige plus l’existant et signale les lots devenus inutiles', () {
    final project = _project(states: _states).copyWith(
      costSpec: CostForgeSpec(
        wbsItems: [
          CostWbsItemSpec(id: 'w1', title: 'Neuf', requirementIds: const ['EXF-001']),
          CostWbsItemSpec(id: 'w2', title: 'Ancien', requirementIds: const ['EXF-003']),
          CostWbsItemSpec(
            id: 'w3',
            title: 'Mixte',
            requirementIds: const ['EXF-002'],
            businessObjectIds: const ['o_old'],
          ),
        ],
      ),
    );
    final issues = CostCoherenceAnalyzer.analyze(project);
    expect(issues.where((i) => i.code == 'COST-EF-UNCOVERED'), isEmpty);
    expect(
      issues.where((i) => i.code == 'COST-EXISTING-COSTED').single.id,
      contains('w2'),
    );
  });

  test('un projet reverse antérieur est converti au chargement', () async {
    final dir = await Directory.systemTemp.createTemp('impl_state_');
    addTearDown(() => dir.delete(recursive: true));
    final project = _legacyReverse();
    await SpecProjectStore(dir).saveProject(project);
    final loaded = (await SpecProjectStore(dir).loadProject('p'))!;
    expect(loaded.implementationStates, {
      'exf_1': ImplementationState.existing,
      'obj-sale': ImplementationState.existing,
      'imp_1': ImplementationState.existing,
    });
    final lots = CostAutoSeeder.seedFromProject(loaded).spec.wbsItems;
    expect(lots.single.requirementIds, ['EXF-002']);

    // Un choix enregistré n'est jamais recalculé.
    final chosen = loaded.copyWith(
      implementationStates: {'exf_1': ImplementationState.toModify},
    );
    await SpecProjectStore(dir).saveProject(chosen);
    final again = (await SpecProjectStore(dir).loadProject('p'))!;
    expect(again.implementationStates, chosen.implementationStates);
    expect(
      SpecFeatureSpec.fromJson(chosen.activeFeature.toJson()),
      chosen.activeFeature,
    );
  });

  test('avec plusieurs features, chaque état est relu depuis sa feature', () async {
    final dir = await Directory.systemTemp.createTemp('impl_state_multi_');
    addTearDown(() => dir.delete(recursive: true));
    final base = _legacyReverse();
    final init = base.initiatives.first;
    final project = base.copyWith(
      activeFeatureId: 'f1',
      initiatives: [
        init.copyWith(
          features: [
            init.features.first.copyWith(id: 'f1', code: 'F1', name: 'Un'),
            init.features.first.copyWith(
              id: 'f2',
              code: 'F2',
              name: 'Deux',
              implementationStates: {'exf_1': ImplementationState.toCreate},
            ),
          ],
        ),
      ],
    );
    await SpecProjectStore(dir).saveProject(project);
    final loaded = (await SpecProjectStore(dir).loadProject('p'))!;
    final states = {
      for (final f in loaded.allFeatures) f.id: f.implementationStateOf('exf_1'),
    };
    expect(states, {
      'f1': ImplementationState.existing,
      'f2': ImplementationState.toCreate,
    });
  });

  test('un élément seulement documenté par l’audit reste à créer', () {
    final feature = _legacyReverse().activeFeature.withInferredImplementationStates(
      ReverseSpecModerationRegistry.fromEntries([
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.requirement,
          artifactId: 'exf_1',
          assessment: ReverseSpecAssessment.documentedOnly,
        ),
      ]),
    );
    expect(feature.implementationStateOf('exf_1'), ImplementationState.toCreate);
  });

  test('un réimport constate l’existant sans effacer une évolution prévue', () {
    final base = _legacyReverse().activeFeature;
    final existing = base.copyWith(
      implementationStates: {'exf_1': ImplementationState.toModify},
    );
    final merged = ReverseSpecFeatureMerger.merge(
      existing: existing,
      imported: base.withInferredImplementationStates(),
    ).feature;
    expect(merged.implementationStateOf('exf_1'), ImplementationState.toModify);
    expect(merged.implementationStateOf('obj-sale'), ImplementationState.existing);
  });

  test('tout le projet : un objet existant ailleurs devient une évolution', () {
    final base = _project();
    final init = base.initiatives.first;
    SpecFeatureSpec feat(String id, ImplementationState state) =>
        init.features.first.copyWith(
          id: id,
          code: id,
          implementationStates: {'o_old': state, 'r_old': state},
        );
    final project = base.copyWith(
      activeFeatureId: 'f1',
      initiatives: [
        init.copyWith(
          features: [
            feat('f1', ImplementationState.existing),
            feat('f2', ImplementationState.toCreate),
          ],
        ),
      ],
    );
    final projected = CostProjectAggregator.resolveEffectiveProject(
      project,
      CostWorkspaceScopeMode.wholeProject,
    );
    expect(projected.implementationStateOf('o_old'), ImplementationState.toModify);
    expect(projected.implementationStateOf('r_old'), ImplementationState.existing);
    final lots = CostAutoSeeder.seedWholeProject(project).spec.wbsItems;
    expect(lots.expand((l) => l.requirementIds), hasLength(5));
  });

  test('un patch IA change l’état sans toucher aux autres éléments', () {
    final result = SpecPatchApplier.apply(_project(states: _states), {
      'cahierDesCharges': {
        'functionalRequirements': [
          {
            'id': 'r_old',
            'code': 'EXF-003',
            'title': 'Exigence revue',
            'implementationState': 'toModify',
          },
          {'id': 'r_mod', 'code': 'EXF-002', 'title': 'Autre'},
        ],
      },
    }).project;
    expect(result.implementationStateOf('r_old'), ImplementationState.toModify);
    expect(result.implementationStateOf('r_mod'), ImplementationState.toModify);
    expect(result.implementationStateOf('o_old'), ImplementationState.existing);
  });
}
