import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

final _closedAt = DateTime.utc(2026, 12, 31, 18);

FeatureClosureRecord _record({
  String id = 'clo_1',
  FeatureClosureOutcome outcome = FeatureClosureOutcome.delivered,
  String note = 'Mise en production',
  DateTime? reopenedAt,
}) => FeatureClosureRecord(
  id: id,
  outcome: outcome,
  closedAt: _closedAt,
  author: 'local-user',
  note: note,
  entries: [
    if (outcome == FeatureClosureOutcome.delivered)
      const ClosureVerdictEntry(
        kind: ClosureArtifactKind.businessRule,
        artifactId: 'rg-1',
        code: 'RG-001',
        label: 'Stock positif',
        verdict: ClosureVerdict.delivered,
        evidence: ClosureEvidence.testsPassed,
        evidenceDetail: '3 tests réussis',
      ),
    const ClosureVerdictEntry(
      kind: ClosureArtifactKind.screen,
      artifactId: 'scr-1',
      label: 'Historique',
      verdict: ClosureVerdict.deferred,
    ),
  ],
  acceptedAlerts: const [
    ClosureAcceptedAlert(
      kind: ClosureAlertKind.specDrift,
      message: 'Attribut absent du domaine',
      artifactId: 'o-1',
      domainId: 'dom_sales',
    ),
  ],
  snapshotIdsByDomain: const {'dom_sales': 'snap_1'},
  createdRequestIds: const ['req_1'],
  resolvedRequestIds: const ['req_2'],
  reopenedAt: reopenedAt,
);

SpecForgeProject _project(
  List<FeatureClosureRecord> closures, {
  String featureId = 'f1',
  SpecPortfolioStatus status = SpecPortfolioStatus.delivered,
}) => SpecForgeProject(
  id: 'proj_closure',
  name: 'Ventes',
  initialIdea: 'Idée',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  activeFeatureId: featureId,
  initiatives: [
    SpecInitiative(
      id: 'i1',
      name: 'Socle',
      features: [
        SpecFeatureSpec(
          id: featureId,
          code: 'FEAT-01',
          name: 'Commander',
          status: status,
          closures: closures,
        ),
      ],
    ),
  ],
);

BusinessRuleSpec _rule(String id, String code, {String effect = 'Refuser'}) =>
    BusinessRuleSpec(
      id: id,
      code: code,
      title: 'Règle $code',
      condition: 'stock < 0',
      effect: effect,
      detailChatMessages: [
        SpecChatMessage(
          id: 'm-$id',
          isUser: true,
          text: 'Pourquoi ?',
          timestamp: DateTime.utc(2026),
        ),
      ],
    );

/// Partagé : l'identifiant du contrat doit être le même avant et après.
final _contracts = DomainContracts.empty.patch('models:\n  Sale: model\n');

FunctionalDomain _domain({
  required List<BusinessRuleSpec> rules,
  bool delivered = false,
}) {
  var contracts = _contracts;
  final node = contracts.groups.single.children.single;
  contracts = contracts
      .edit(
        node,
        'model',
        ContractDetails(
          title: 'Vente',
          states: {
            if (delivered) ContractStage.delivery: ContractStatus.done,
          },
        ),
      )
      .withBusinessRules(node.id, rules);
  return FunctionalDomain(
    id: 'dom_sales',
    domainCode: 'SALES',
    name: 'Ventes',
    contracts: contracts,
  );
}

DomainIterationSnapshot _capture(
  FunctionalDomain domain, {
  SnapshotOrigin? origin,
}) => DomainIterationSnapshot.capture(
  id: 'snap_1',
  iterationNumber: 1,
  label: 'Commander',
  createdAt: _closedAt,
  domain: domain,
  origin: origin,
);

void main() {
  group('Constat de clôture', () {
    test('aller-retour JSON sans perte', () {
      final record = _record(reopenedAt: DateTime.utc(2027));
      final read = FeatureClosureRecord.fromJson(
        jsonDecode(jsonEncode(record.toJson())),
      );
      expect(read, record);
      expect(read.hashCode, record.hashCode);
      expect(read.entriesOf(ClosureVerdict.deferred).single.label, 'Historique');
    });

    test('refuse un constat incohérent', () {
      expect(
        _record(outcome: FeatureClosureOutcome.abandoned, note: ' ').validate,
        throwsFormatException,
      );
      final record = _record();
      expect(
        record
            .copyWith(entries: [...record.entries, record.entries.first])
            .validate,
        throwsFormatException,
      );
      expect(
        record.copyWith(outcome: FeatureClosureOutcome.abandoned).validate,
        throwsFormatException,
      );
      expect(
        _record(reopenedAt: DateTime.utc(2020)).validate,
        throwsFormatException,
      );
      expect(
        () => FeatureClosureRecord.fromJson({
          ...record.toJson(),
          'outcome': 'inconnu',
        }),
        throwsFormatException,
      );
    });

    test('une réouverture conserve le constat précédent', () {
      final reopened = _record(reopenedAt: DateTime.utc(2027));
      final feature = _project([reopened]).activeFeature;
      expect(feature.currentClosure, isNull);
      expect(feature.closures.single.entries, hasLength(2));

      final again = _project([reopened, _record(id: 'clo_2')]).activeFeature;
      again.validate();
      expect(again.currentClosure!.id, 'clo_2');

      // Deux clôtures ne peuvent pas être en vigueur en même temps.
      expect(
        _project([_record(), _record(id: 'clo_2')]).activeFeature.validate,
        throwsFormatException,
      );
    });

    for (final featureId in ['f1', SpecFeatureSpec.defaultFeatureId]) {
      test('survit à la fermeture ($featureId)', () async {
        final dir = await Directory.systemTemp.createTemp('ssf_closure_');
        addTearDown(() => dir.delete(recursive: true));

        final open = _project(
          const [],
          featureId: featureId,
          status: SpecPortfolioStatus.validated,
        );
        final store = SpecProjectStore(dir);
        await store.saveProject(open);
        // Seul le constat change : il doit suffire à déclencher l'écriture.
        await store.saveProject(
          open.copyWith(
            initiatives: _project(
              [_record()],
              featureId: featureId,
              status: SpecPortfolioStatus.validated,
            ).initiatives,
          ),
        );

        final loaded = await SpecProjectStore(dir).loadProject(open.id);
        expect(loaded!.activeFeature.closures, [_record()]);
      });
    }

    test('la feature initiale rouverte garde son constat', () async {
      final dir = await Directory.systemTemp.createTemp('ssf_closure_');
      addTearDown(() => dir.delete(recursive: true));
      final reopened = _record(reopenedAt: DateTime.utc(2027));
      final base = SpecForgeProject.fromIdea(
        id: 'proj_default',
        name: 'Projet',
        idea: 'Idée',
      );
      final init = base.initiatives.single;
      final project = base.copyWith(
        initiatives: [
          init.copyWith(
            features: [
              init.features.single.copyWith(closures: [reopened]),
            ],
          ),
        ],
      );
      expect(project.hasSingleDefaultFeature, isFalse);
      await SpecProjectStore(dir).saveProject(project);
      final loaded = await SpecProjectStore(dir).loadProject('proj_default');
      expect(loaded!.activeFeature.closures, [reopened]);
    });
  });

  group('Jalon enrichi', () {
    const origin = SnapshotOrigin(
      projectId: 'proj_closure',
      projectName: 'Ventes',
      featureId: 'f1',
      featureCode: 'FEAT-01',
    );

    test('capture règles, éléments non livrés et origine', () {
      final snapshot = _capture(
        _domain(rules: [_rule('r1', 'RG-001')]),
        origin: origin,
      );
      final model = snapshot.models.values.single;
      expect(model.businessRules!.single.code, 'RG-001');
      expect(model.businessRules!.single.detailChatMessages, isEmpty);
      expect(snapshot.undeliveredArtifacts!.single.name, 'Sale');
      expect(
        _capture(_domain(rules: [], delivered: true)).undeliveredArtifacts,
        isEmpty,
      );

      final read = DomainIterationSnapshot.fromJson(
        jsonDecode(jsonEncode(snapshot.toJson())),
      );
      expect(read, snapshot);
      expect(read.origin, origin);
    });

    test('un ancien jalon ne signale aucune fausse évolution', () {
      final domain = _domain(rules: [_rule('r1', 'RG-001')]);
      final json =
          jsonDecode(jsonEncode(_capture(domain).toJson()))
              as Map<String, Object?>;
      json.remove('undeliveredArtifacts');
      for (final model in (json['models']! as Map).values) {
        (model as Map).remove('businessRules');
      }
      final legacy = DomainIterationSnapshot.fromJson(json);
      expect(legacy.models.values.single.businessRules, isNull);
      expect(legacy.undeliveredArtifacts, isNull);
      expect(legacy.toJson().containsKey('undeliveredArtifacts'), isFalse);

      final report = DesignEvolutionAnalyzer.analyzeDomain(
        domain: domain,
        baselineOverride: legacy,
      );
      expect(
        report.models.values.single.state,
        ArtifactEvolutionState.unchanged,
      );
    });

    test('« aucune règle » se distingue de « règles inconnues »', () {
      final empty = DomainIterationSnapshot.fromJson(
        jsonDecode(jsonEncode(_capture(_domain(rules: [])).toJson())),
      );
      expect(empty.models.values.single.businessRules, isEmpty);
    });

    test('les règles ajoutées, modifiées et supprimées sont comparées', () {
      List<String> changes(
        List<BusinessRuleSpec> before,
        List<BusinessRuleSpec> after,
      ) => [
        for (final change
            in DesignEvolutionAnalyzer.analyzeDomain(
              domain: _domain(rules: after),
              baselineOverride: _capture(_domain(rules: before)),
            ).models.values.single.directChanges)
          change.summary,
      ];
      final r1 = _rule('r1', 'RG-001');

      expect(changes([r1], [r1]), isEmpty);
      // Un simple échange dans le chat de la règle n'est pas une évolution.
      expect(changes([r1], [r1.copyWith(detailChatMessages: [])]), isEmpty);
      // Ni une règle réimportée à l'identique sous un autre identifiant.
      expect(changes([r1], [_rule('r9', 'RG-001')]), isEmpty);
      expect(changes([], [r1]), ["+ Règle RG-001 'Règle RG-001' ajoutée"]);
      expect(changes([r1], []), ["- Règle RG-001 'Règle RG-001' supprimée"]);
      expect(changes([r1], [_rule('r1', 'RG-001', effect: 'Alerter')]), [
        "~ Règle RG-001 'Règle RG-001' modifiée",
      ]);
      expect(changes([r1], [r1.copyWith(active: false)]), [
        "~ Règle RG-001 'Règle RG-001' désactivée",
      ]);
    });
  });
}
