/// Tests du chiffrage des impacts SI validés et des hotspots résolus dans le volet FinOps.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/ai/cost_patch_applier.dart';
import 'package:super_spec_forge/ai/spec_app_tools.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/cost/cost_forge_spec.dart';
import 'package:super_spec_forge/models/cost/cost_risk_item_spec.dart';
import 'package:super_spec_forge/models/cost/cost_wbs_item_spec.dart';
import 'package:super_spec_forge/models/enterprise_rate_card.dart';
import 'package:super_spec_forge/models/event_storming_spec.dart';
import 'package:super_spec_forge/models/impact_analysis_spec.dart';
import 'package:super_spec_forge/models/spec_cahier_des_charges.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_initiative.dart';
import 'package:super_spec_forge/services/cost_auto_seeder.dart';
import 'package:super_spec_forge/services/cost_coherence_analyzer.dart';
import 'package:super_spec_forge/services/cost_impact_links.dart';
import 'package:super_spec_forge/services/cost_project_aggregator.dart';

ImpactFindingSpec _finding({
  String id = 'imp_1',
  String code = 'IMP-001',
  ImpactTargetKind kind = ImpactTargetKind.domain,
  String targetId = 'bc-card',
  String targetName = 'Cartes',
  ImpactLevel level = ImpactLevel.high,
  ImpactActionType action = ImpactActionType.integrate,
  ImpactDecisionStatus status = ImpactDecisionStatus.accepted,
  List<String> reqs = const [],
}) => ImpactFindingSpec(
  id: id,
  code: code,
  targetKind: kind,
  targetId: targetId,
  targetName: targetName,
  impactLevel: level,
  actionType: action,
  status: status,
  linkedRequirementIds: reqs,
);

SpecForgeProject _project(List<ImpactFindingSpec> findings) =>
    SpecForgeProject.fromIdea(idea: 'Commandes', name: 'OMS', id: 'p')
        .copyWith(impactAnalysis: ImpactAnalysisSpec(findings: findings));

SpecForgeProject _twoFeatures() {
  final base = _project(const []);
  final initiative = base.initiatives.first;
  SpecFeatureSpec feature(String id, String code, ImpactLevel level) =>
      initiative.features.first.copyWith(
        id: id,
        code: code,
        name: code,
        cahierDesCharges: SpecCahierDesCharges(
          functionalRequirements: [
            FunctionalRequirement(
              id: 'req_1',
              code: 'EXF-001',
              title: 'Exigence $code',
              priority: id == 'f1'
                  ? RequirementPriority.could
                  : RequirementPriority.should,
            ),
          ],
        ),
        impactAnalysis: ImpactAnalysisSpec(
          findings: [
            _finding(level: level, reqs: const ['EXF-001']),
          ],
        ),
      );
  return base.copyWith(
    activeFeatureId: 'f1',
    initiatives: [
      initiative.copyWith(
        features: [
          feature('f1', 'FEAT-01', ImpactLevel.medium),
          feature('f2', 'FEAT-02', ImpactLevel.high),
        ],
      ),
    ],
  );
}

List<CostWbsItemSpec> _impactLots(CostForgeSpec spec) => [
  for (final w in spec.wbsItems)
    if (w.impactFindingIds.isNotEmpty) w,
];

SpecForgeProject _withHotspot(EventStormHotspotStatus status) =>
    _project(const []).copyWith(
      eventStorming: EventStormingSpec(
        documents: [
          EventStormDocument(
            id: 'ventes',
            meta: const EventStormMeta(
              domain: 'Ventes',
              boundedContext: 'Devis',
              date: '2026-12-29',
            ),
            flow: [
              EventStormStep(
                step: 1,
                command: EventStormCommand(name: 'Valider'),
                hotspots: [
                  EventStormHotspot(
                    id: 'HS-01',
                    question: 'Quelle TVA ?',
                    severity: EventStormHotspotSeverity.blocker,
                    status: status,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );

void main() {
  test('impactFindingIds survit au JSON et au patch IA partiel', () {
    final item = CostWbsItemSpec(
      id: 'w1',
      title: 'Lot',
      impactFindingIds: const ['imp_1'],
      featureIds: const ['f1', 'f2'],
      isSharedCore: true,
    );
    expect(CostWbsItemSpec.fromJson(item.toJson()), item);
    expect(item == item.copyWith(impactFindingIds: const []), isFalse);
    final base = _project(const []).copyWith(
      costSpec: CostForgeSpec(wbsItems: [item]),
    );
    final patched = CostPatchApplier.apply(base, costPatch: const <String, Object?>{
      'wbsItems': [
        {'id': 'w1', 'title': 'Lot renommé'},
      ],
    }).project.costSpec.wbsItems.single;
    expect(patched, item.copyWith(title: 'Lot renommé'));
    expect(
      CostWbsItemSpec(id: 'w', title: 'L').toJson(),
      isNot(contains('impactFindingIds')),
    );
  });

  test('seuls les impacts validés porteurs de travail sont amorcés', () {
    final project = _project([
      _finding(),
      _finding(
        id: 'imp_2',
        code: 'IMP-002',
        targetId: 'bc-x',
        status: ImpactDecisionStatus.proposed,
      ),
      _finding(
        id: 'imp_3',
        code: 'IMP-003',
        targetId: 'bc-y',
        status: ImpactDecisionStatus.rejected,
      ),
      _finding(
        id: 'imp_4',
        code: 'IMP-004',
        targetId: 'bc-z',
        level: ImpactLevel.low,
        action: ImpactActionType.reuse,
      ),
    ]);
    expect(
      CostAutoSeeder.findUncoveredArtifacts(project).impactFindings,
      hasLength(1),
    );
    final seeded = CostAutoSeeder.seedFromProject(project);
    final lot = _impactLots(seeded.spec).single;
    expect(lot.impactFindingIds, ['imp_1']);
    expect(lot.discipline, CostDiscipline.integration);
    expect(lot.tshirtSize, CostTShirtSize.l);

    final done = project.copyWith(costSpec: seeded.spec);
    expect(CostAutoSeeder.findUncoveredArtifacts(done).impactFindings, isEmpty);
    expect(CostAutoSeeder.seedFromProject(done).totalAdded, 0);
  });

  test('un objet métier déjà modélisé par un lot Data n’est pas rechiffré', () {
    final project = _project([
      _finding(
        kind: ImpactTargetKind.businessObject,
        targetId: 'externe',
        targetName: 'Vente',
      ),
    ]).copyWith(
      businessObjects: [
        BusinessObjectSpec(id: 'o1', name: 'Vente', technicalName: 'Sale'),
      ],
    );
    final seeded = CostAutoSeeder.seedFromProject(project);
    expect(_impactLots(seeded.spec), isEmpty);
    expect(
      CostAutoSeeder.findUncoveredArtifacts(
        project.copyWith(costSpec: seeded.spec),
      ).impactFindings,
      isEmpty,
    );
  });

  test('l’audit signale les impacts validés non chiffrés', () {
    final project = _project([_finding()]).copyWith(
      costSpec: CostForgeSpec(
        wbsItems: [CostWbsItemSpec(id: 'w', title: 'Autre lot')],
      ),
    );
    List<String> codes(SpecForgeProject p) => [
      for (final i in CostCoherenceAnalyzer.analyze(p)) i.code,
    ];
    expect(codes(project), contains('COST-IMPACT-UNCOVERED'));
    final linked = project.copyWith(
      costSpec: CostForgeSpec(
        wbsItems: [
          CostWbsItemSpec(
            id: 'w',
            title: 'Lot',
            impactFindingIds: const ['IMP-001'],
          ),
        ],
      ),
    );
    expect(codes(linked), isNot(contains('COST-IMPACT-UNCOVERED')));
  });

  test('tout le projet : un lot par actif SI malgré des codes identiques', () {
    final project = _twoFeatures();
    final seeded = CostAutoSeeder.seedWholeProject(project);
    final lot = _impactLots(seeded.spec).single;
    expect(lot.impactFindingIds, [
      CostImpactLinks.qualifiedId('f1', 'imp_1'),
      CostImpactLinks.qualifiedId('f2', 'imp_1'),
    ]);
    expect(lot.featureIds, ['f1', 'f2']);
    expect(lot.isSharedCore, isTrue);
    expect(lot.tshirtSize, CostTShirtSize.l);
    expect(lot.priority, RequirementPriority.should);

    final again = CostAutoSeeder.seedWholeProject(
      project.copyWith(projectCostSpec: seeded.spec),
    );
    expect(again.totalAdded, 0);
  });

  test('la consolidation fusionne les lots d’impact du même actif SI', () {
    var project = _twoFeatures();
    final initiative = project.initiatives.first;
    project = project.copyWith(
      initiatives: [
        initiative.copyWith(
          features: [
            for (final f in initiative.features)
              f.copyWith(
                costSpec: CostAutoSeeder.seedFromProject(
                  project.copyWith(activeFeatureId: f.id),
                ).spec,
              ),
          ],
        ),
      ],
    );
    final result = CostProjectAggregator.consolidateFromFeatures(project);
    final lot = _impactLots(result.spec).single;
    expect(lot.featureIds.toSet(), {'f1', 'f2'});
    expect(lot.impactFindingIds, hasLength(2));
    expect(lot.tshirtSize, CostTShirtSize.l);

    final consolidated = project.copyWith(projectCostSpec: result.spec);
    expect(
      CostProjectAggregator.consolidateFromFeatures(consolidated).spec,
      result.spec,
    );
    final effective = CostProjectAggregator.resolveEffectiveProject(
      consolidated,
      CostWorkspaceScopeMode.wholeProject,
    );
    expect(
      CostAutoSeeder.findUncoveredArtifacts(effective).impactFindings,
      isEmpty,
    );
  });

  test('un hotspot résolu n’est ni provisionné ni réclamé', () {
    final open = _withHotspot(EventStormHotspotStatus.open);
    expect(CostAutoSeeder.seedFromProject(open).addedRiskCount, 1);

    final resolved = _withHotspot(EventStormHotspotStatus.resolved);
    expect(CostAutoSeeder.seedFromProject(resolved).addedRiskCount, 0);
    expect(
      CostAutoSeeder.findUncoveredArtifacts(resolved).eventStormHotspots,
      isEmpty,
    );

    final stale = resolved.copyWith(
      costSpec: CostForgeSpec(
        wbsItems: [CostWbsItemSpec(id: 'w', title: 'Lot')],
        riskItems: [
          CostRiskItemSpec(
            id: 'r',
            title: 'TVA',
            impactDays: 10,
            linkedHotspotId: 'HS-01',
          ),
        ],
      ),
    );
    final codes = [
      for (final i in CostCoherenceAnalyzer.analyze(stale)) i.code,
    ];
    expect(codes, contains('COST-HOTSPOT-RESOLVED'));
    expect(codes, isNot(contains('COST-HOTSPOT-UNCOVERED')));
  });

  test('l’agent Coûts dispose de get_impact_analysis', () {
    expect(
      SpecForgeToolRegistry.costStageToolNames,
      contains('get_impact_analysis'),
    );
  });
}
