import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

ClosureItemKey _rule(String id) =>
    (kind: ClosureArtifactKind.businessRule, id: id);
ClosureItemKey _object(String id) =>
    (kind: ClosureArtifactKind.businessObject, id: id);
ClosureItemKey _requirement(String id) =>
    (kind: ClosureArtifactKind.requirement, id: id);
ClosureItemKey _screen(String id) => (kind: ClosureArtifactKind.screen, id: id);

final _promotedAt = DateTime.utc(2026, 6);

BusinessObjectSpec _sale(String id, [String name = 'Sale']) =>
    BusinessObjectSpec(
      id: id,
      name: 'Vente $name',
      technicalName: name,
      attributes: [
        BusinessAttribute(
          id: '$id-label',
          name: 'label',
          type: BusinessAttributeType.string,
        ),
      ],
    );

SpecFeatureSpec _feature(
  String id, {
  SpecPortfolioStatus status = SpecPortfolioStatus.validated,
  QaTestStatus? ruleRun = QaTestStatus.passed,
  Map<String, ImplementationState> states = const {},
}) => SpecFeatureSpec(
  id: id,
  code: 'FEAT-$id',
  name: 'Commander $id',
  status: status,
  implementationStates: states,
  cahierDesCharges: SpecCahierDesCharges(
    functionalRequirements: [
      FunctionalRequirement(id: 'exf-$id', code: 'EXF-001', title: 'Saisir'),
    ],
  ),
  businessObjects: [_sale('o-$id')],
  businessRules: [
    BusinessRuleSpec(
      id: 'rg-$id',
      code: 'RG-001',
      title: 'Stock positif',
      targetObjectIds: ['o-$id'],
      condition: 'stock < 0',
      effect: 'Refuser',
    ),
    BusinessRuleSpec(
      id: 'rg-off-$id',
      code: 'RG-002',
      title: 'Ancienne',
      active: false,
    ),
  ],
  uxSpec: UxForgeSpec(
    screens: [UxScreenSpec(id: 'scr-$id', name: 'Historique')],
  ),
  qaSpec: QaForgeSpec(
    features: [
      GherkinFeatureSpec(
        id: 'bdd-$id',
        title: 'Stock',
        scenarios: [
          GherkinScenarioSpec(
            id: 'scn-$id',
            title: 'Refus',
            businessRuleIds: const ['RG-001'],
          ),
        ],
      ),
    ],
    testRuns: {
      if (ruleRun != null)
        'scn-$id': QaTestRun(status: ruleRun, ranAt: _promotedAt),
    },
  ),
);

SpecForgeProject _project(
  List<SpecFeatureSpec> features, {
  String id = 'proj_a',
  String name = 'Ventes',
}) => SpecForgeProject(
  id: id,
  name: name,
  initialIdea: 'Idée',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  activeFeatureId: features.first.id,
  initiatives: [SpecInitiative(id: 'i1', name: 'Socle', features: features)],
);

DomainCatalog _catalog() => DomainCatalog(
  domains: [
    FunctionalDomain(id: 'dom_sales', domainCode: 'sales', name: 'Ventes'),
  ],
);

DomainCatalog _promote(
  SpecForgeProject project,
  DomainCatalog catalog, {
  String? objectId,
  DateTime? at,
}) => SpecDesignPromoter.promote(
  project: project,
  catalog: catalog,
  now: at ?? _promotedAt,
  choices: [
    ObjectPromotionChoice(
      objectId: objectId ?? project.businessObjects.first.id,
      domainId: 'dom_sales',
      contractType: 'model',
    ),
  ],
).updatedCatalog;

FunctionalDomain _domainOf(DomainCatalog catalog) => catalog.domains.single;

bool _isDelivered(DomainCatalog catalog, String name) {
  final contracts = _domainOf(catalog).contracts!;
  final entry = SpecDesignPromoter.findExistingEntry(contracts, name)!;
  return contracts.details[entry.id]!.states[ContractStage.delivery] ==
      ContractStatus.done;
}

Map<ClosureItemKey, ClosureVerdict> _all(
  FeatureClosurePreparation preparation, [
  ClosureVerdict verdict = ClosureVerdict.delivered,
]) => {for (final item in preparation.items) item.key: verdict};

RunRequest _request(
  String id, {
  String? projectId = 'proj_a',
  String? featureId,
  RunRequestStatus status = RunRequestStatus.inProgress,
}) => RunRequest(
  id: id,
  code: id.toUpperCase(),
  title: 'Demande $id',
  status: status,
  links: RunRequestLinks(projectId: projectId, featureId: featureId),
);

ClosureBacklog _backlog(List<RunRequest> requests) => (
  scope: RequestsBacklogScope.build,
  backlogId: 'default',
  catalog: RunCatalog(requests: requests),
);

class _FlakyDomainStore extends DomainCatalogStore {
  _FlakyDomainStore(super.rootDirectory);

  bool fails = false;

  @override
  Future<void> save(DomainCatalog catalog) => fails
      ? Future.error(const FileSystemException('disque plein'))
      : super.save(catalog);
}

class _FlakyProjectStore extends SpecProjectStore {
  _FlakyProjectStore(super.rootDirectory);

  bool fails = false;

  @override
  Future<void> saveProject(SpecForgeProject project) => fails
      ? Future.error(const FileSystemException('disque plein'))
      : super.saveProject(project);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Verdicts proposés', () {
    FeatureClosurePreparation prepare(
      SpecFeatureSpec feature, [
      DomainCatalog? catalog,
    ]) => FeatureClosureEngine.prepare(
      project: _project([feature]),
      featureId: feature.id,
      catalog: catalog ?? _catalog(),
    );
    ClosureItem itemOf(FeatureClosurePreparation p, ClosureItemKey key) =>
        p.items.singleWhere((item) => item.key == key);

    test('un test réussi prouve la règle, le reste est à confirmer', () {
      final preparation = prepare(_feature('f1'));
      final rule = itemOf(preparation, _rule('rg-f1'));
      expect(rule.evidence, ClosureEvidence.testsPassed);
      expect(preparation.proposedVerdicts, {
        _rule('rg-f1'): ClosureVerdict.delivered,
      });
      // La règle désactivée n'est pas à constater.
      expect(preparation.items, hasLength(4));
      expect(preparation.itemsToConfirm.map((i) => i.key), [
        _requirement('exf-f1'),
        _object('o-f1'),
        _screen('scr-f1'),
      ]);
    });

    test('un échec ou un test jamais lancé ne prouve rien', () {
      final failed = itemOf(
        prepare(_feature('f1', ruleRun: QaTestStatus.failed)),
        _rule('rg-f1'),
      );
      expect(failed.proposedVerdict, isNull);
      expect(failed.failedTestsCount, 1);
      final notRun = itemOf(
        prepare(_feature('f1', ruleRun: null)),
        _rule('rg-f1'),
      );
      expect(notRun.proposedVerdict, isNull);
      expect(notRun.failedTestsCount, 0);
    });

    test('un élément déjà « Existant » est proposé livré', () {
      final item = itemOf(
        prepare(
          _feature('f1', states: {'exf-f1': ImplementationState.existing}),
        ),
        _requirement('exf-f1'),
      );
      expect(item.evidence, ClosureEvidence.alreadyInPlace);
    });

    test('un contrat livré prouve l’objet, sauf livraison antérieure', () {
      final feature = _feature('f1', ruleRun: null);
      final project = _project([feature]);
      final promoted = _promote(project, _catalog());
      final delivered = FeatureClosureEngine.applyToCatalog(
        promoted,
        FeatureClosureEngine.prepare(
          project: project,
          featureId: 'f1',
          catalog: promoted,
        ),
        FeatureClosureDecision(
          outcome: FeatureClosureOutcome.delivered,
          verdicts: {_object('o-f1'): ClosureVerdict.delivered},
        ),
        now: DateTime.utc(2026, 7),
      ).catalog;

      final first = prepare(feature, delivered);
      expect(
        itemOf(first, _object('o-f1')).evidence,
        ClosureEvidence.contractDelivered,
      );
      expect(
        itemOf(first, _rule('rg-f1')).evidence,
        ClosureEvidence.contractDelivered,
      );

      // Repris en août : la livraison de juillet ne dit rien de cette reprise.
      final again = _promote(project, delivered, at: DateTime.utc(2026, 8));
      expect(_isDelivered(again, 'Sale'), isTrue);
      expect(
        itemOf(prepare(feature, again), _object('o-f1')).proposedVerdict,
        isNull,
      );
    });
  });

  group('Alertes et contrôles', () {
    test('signale un objet livré hors domaine et un objet non livré dedans', () {
      final project = _project([_feature('f1')]);
      List<ClosureAlertKind> alerts(DomainCatalog c, ClosureVerdict verdict) => [
        for (final alert
            in FeatureClosureEngine.prepare(
              project: project,
              featureId: 'f1',
              catalog: c,
            ).alertsFor({_object('o-f1'): verdict}))
          alert.kind,
      ];
      final promoted = _promote(project, _catalog());
      expect(alerts(_catalog(), ClosureVerdict.delivered), [
        ClosureAlertKind.notPromoted,
      ]);
      expect(alerts(_catalog(), ClosureVerdict.deferred), isEmpty);
      expect(alerts(promoted, ClosureVerdict.delivered), isEmpty);
      expect(alerts(promoted, ClosureVerdict.deferred), [
        ClosureAlertKind.undeliveredInDomain,
      ]);
    });

    test('signale un écart avec le domaine, même hors de la feature active', () {
      final f2 = _feature('f2');
      final promoted = _promote(_project([f2]), _catalog());
      final changed = f2.copyWith(
        businessObjects: [
          f2.businessObjects.single.copyWith(
            attributes: [
              ...f2.businessObjects.single.attributes,
              BusinessAttribute(
                id: 'new',
                name: 'channel',
                type: BusinessAttributeType.string,
              ),
            ],
          ),
        ],
      );
      final other = _feature('f1').copyWith(businessObjects: const []);
      final preparation = FeatureClosureEngine.prepare(
        project: _project([other, changed]),
        featureId: 'f2',
        catalog: promoted,
      );
      expect(
        preparation
            .alertsFor({_object('o-f2'): ClosureVerdict.delivered})
            .single
            .kind,
        ClosureAlertKind.specDrift,
      );
    });

    test('refuse une décision incomplète ou incohérente', () {
      final preparation = FeatureClosureEngine.prepare(
        project: _project([_feature('f1')]),
        featureId: 'f1',
        catalog: _catalog(),
      );
      Matcher refuses(String text) => throwsA(
        isA<FeatureClosureException>().having(
          (e) => e.message,
          'message',
          contains(text),
        ),
      );
      void check(
        Map<ClosureItemKey, ClosureVerdict> verdicts, {
        FeatureClosureOutcome outcome = FeatureClosureOutcome.delivered,
        String note = '',
        bool accept = true,
        Set<String> resolved = const {},
      }) => FeatureClosureEngine.check(
        preparation,
        FeatureClosureDecision(
          outcome: outcome,
          verdicts: verdicts,
          note: note,
          resolvedRequestIds: resolved,
          acceptedAlerts: accept ? preparation.alertsFor(verdicts) : const [],
        ),
      );

      check(_all(preparation));
      expect(
        () => check(preparation.proposedVerdicts),
        refuses('3 éléments à confirmer'),
      );
      expect(
        () => check({
          ..._all(preparation),
          _rule('disparue'): ClosureVerdict.delivered,
        }),
        refuses('a changé'),
      );
      expect(() => check(_all(preparation), accept: false), refuses('Alerte'));
      expect(
        () => check(_all(preparation, ClosureVerdict.deferred)),
        refuses('Aucun élément'),
      );
      expect(
        () => check(_all(preparation), resolved: {'inconnue'}),
        refuses('plus ouverte'),
      );
      const abandoned = FeatureClosureOutcome.abandoned;
      final none = _all(preparation, ClosureVerdict.abandoned);
      expect(() => check(none, outcome: abandoned), refuses('motivé'));
      expect(
        () => check(_all(preparation), outcome: abandoned, note: 'Budget'),
        refuses('abandonnée'),
      );
      check(none, outcome: abandoned, note: 'Budget');
    });

    test('une feature vide s’abandonne mais ne se livre pas', () {
      final preparation = FeatureClosureEngine.prepare(
        project: _project([SpecFeatureSpec(id: 'f1', name: 'Vide')]),
        featureId: 'f1',
        catalog: _catalog(),
      );
      expect(preparation.items, isEmpty);
      expect(
        () => FeatureClosureEngine.check(
          preparation,
          FeatureClosureDecision(outcome: FeatureClosureOutcome.delivered),
        ),
        throwsA(isA<FeatureClosureException>()),
      );
      FeatureClosureEngine.check(
        preparation,
        FeatureClosureDecision(
          outcome: FeatureClosureOutcome.abandoned,
          note: 'Jamais démarrée',
        ),
      );
    });

    test('propose les demandes de la feature, puis celles du projet', () {
      final backlog = _backlog([
        _request('a', featureId: 'f1'),
        _request('b', featureId: 'f2'),
        _request('c'),
        _request('d', featureId: 'f1', status: RunRequestStatus.resolved),
        _request('e', projectId: 'autre', featureId: 'f1'),
      ]);
      List<String> open(SpecPortfolioStatus otherStatus) => [
        for (final entry
            in FeatureClosureEngine.prepare(
              project: _project([
                _feature('f1'),
                _feature('f2', status: otherStatus),
              ]),
              featureId: 'f1',
              catalog: _catalog(),
              backlogs: [backlog],
            ).openRequests)
          entry.request.id,
      ];
      expect(open(SpecPortfolioStatus.inProgress), ['a']);
      expect(open(SpecPortfolioStatus.delivered), ['a', 'c']);
    });
  });

  group('Domaine partagé', () {
    test('un autre projet non livré est relevé et la référence inchangée', () {
      final a = _project([_feature('f1')]);
      final b = _project(
        [
          _feature('f9').copyWith(businessObjects: [_sale('o-f9', 'Quote')]),
        ],
        id: 'proj_b',
        name: 'Devis',
      );
      final catalog = _promote(b, _promote(a, _catalog()));
      final preparation = FeatureClosureEngine.prepare(
        project: a,
        featureId: 'f1',
        catalog: catalog,
      );
      FeatureClosureDecision decide([Map<String, bool> baseline = const {}]) =>
          FeatureClosureDecision(
            outcome: FeatureClosureOutcome.delivered,
            verdicts: _all(preparation),
            activateBaselineByDomain: baseline,
          );
      final result = FeatureClosureEngine.applyToCatalog(
        catalog,
        preparation,
        decide(),
      );
      expect(_isDelivered(result.catalog, 'Sale'), isTrue);
      expect(_isDelivered(result.catalog, 'Quote'), isFalse);
      final domain = _domainOf(result.catalog);
      expect(
        domain.iterationSnapshots.single.undeliveredArtifacts!.single.name,
        'Quote',
      );
      expect(domain.activeBaselineSnapshotId, isNull);
      // L'utilisateur peut toutefois en décider autrement.
      expect(
        _domainOf(
          FeatureClosureEngine.applyToCatalog(
            catalog,
            preparation,
            decide({'dom_sales': true}),
          ).catalog,
        ).activeBaselineSnapshotId,
        isNotNull,
      );
    });

    test('un contrat repris par un autre projet n’est pas marqué livré', () {
      final a = _project([_feature('f1')]);
      final b = _project([_feature('f9')], id: 'proj_b', name: 'Devis');
      final catalog = _promote(b, _promote(a, _catalog()));
      final preparation = FeatureClosureEngine.prepare(
        project: a,
        featureId: 'f1',
        catalog: catalog,
      );
      final verdicts = _all(preparation);
      final shared = preparation
          .alertsFor(verdicts)
          .singleWhere((a) => a.kind == ClosureAlertKind.sharedContract);
      expect(shared.message, contains('Devis'));
      final result = FeatureClosureEngine.applyToCatalog(
        catalog,
        preparation,
        FeatureClosureDecision(
          outcome: FeatureClosureOutcome.delivered,
          verdicts: verdicts,
        ),
      );
      expect(_isDelivered(result.catalog, 'Sale'), isFalse);
    });
  });

  group('Exécution', () {
    late Directory dir;
    late _FlakyDomainStore domains;
    late _FlakyProjectStore projects;
    late SpecForgeController controller;

    Future<void> open(SpecForgeProject project, DomainCatalog catalog) async {
      await projects.saveProject(project);
      await domains.save(catalog);
      controller = SpecForgeController(
        store: projects,
        domainCatalogStore: domains,
        enableAutoSearchIndex: false,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.openProject(project.id);
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      dir = await Directory.systemTemp.createTemp('ssf_close_');
      domains = _FlakyDomainStore(dir);
      projects = _FlakyProjectStore(dir);
    });
    tearDown(() async {
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        // Sous Windows, un fichier peut rester ouvert à la fin du test.
      }
    });

    List<RunRequest> build() =>
        controller.requestsCatalogFor(RequestsBacklogScope.build).requests;

    FeatureClosureDecision decide(
      Map<ClosureItemKey, ClosureVerdict> changes, {
      Set<String> resolved = const {},
      bool group = false,
    }) {
      final preparation = controller.prepareFeatureClosure('f1');
      final verdicts = {..._all(preparation), ...changes};
      return FeatureClosureDecision(
        outcome: FeatureClosureOutcome.delivered,
        verdicts: verdicts,
        acceptedAlerts: preparation.alertsFor(verdicts),
        resolvedRequestIds: resolved,
        groupDeferred: group,
        note: 'Version 1',
        author: 'Équipe',
      );
    }

    test('livraison complète, relue depuis le disque', () async {
      final project = _project([_feature('f1')]);
      await open(project, _promote(project, _catalog()));
      await controller.upsertRunRequest(
        _request('story', featureId: 'f1'),
        scope: RequestsBacklogScope.build,
      );

      final record = await controller.closeFeature(
        'f1',
        decide({}, resolved: {'story'}),
      );
      expect(controller.project!.isClosed, isTrue);
      expect(controller.canUndo, isFalse);
      expect(build().single.status, RunRequestStatus.resolved);
      expect(build().single.resolvedAt, isNotNull);

      final loaded = await SpecProjectStore(dir).loadProject('proj_a');
      final feature = loaded!.activeFeature;
      expect(feature.status, SpecPortfolioStatus.delivered);
      expect(feature.currentClosure, record);
      expect(record.resolvedRequestIds, ['story']);

      final domain = _domainOf(await DomainCatalogStore(dir).load());
      final snapshot = domain.iterationSnapshots.single;
      expect(record.snapshotIdsByDomain, {'dom_sales': snapshot.id});
      expect(snapshot.origin!.featureId, 'f1');
      final delivered = FeatureClosureEngine.deliveredFeaturesOf(domain).single;
      expect(delivered.origin.featureLabel, 'FEAT-f1 · Commander f1');
      expect(delivered.deliveredContractNames, ['Sale']);
      expect(snapshot.undeliveredArtifacts, isEmpty);
      expect(domain.activeBaselineSnapshotId, snapshot.id);

      expect(
        () => controller.prepareFeatureClosure('f1'),
        throwsA(isA<FeatureClosureException>()),
      );
    });

    test('livraison partielle : le reporté rejoint le backlog', () async {
      final project = _project([_feature('f1'), _feature('f2')]);
      await open(project, _promote(project, _catalog()));
      final record = await controller.closeFeature(
        'f1',
        decide({
          _rule('rg-f1'): ClosureVerdict.deferred,
          _screen('scr-f1'): ClosureVerdict.abandoned,
        }),
      );
      final request = build().single;
      expect(record.createdRequestIds, [request.id]);
      expect(request.links.businessRuleIds, ['rg-f1']);
      expect(request.links.featureId, 'f1');
      expect(request.code, 'REQ-001');
      expect(record.entriesOf(ClosureVerdict.abandoned), hasLength(1));
      // Un verdict « Reporté » ne garde pas la preuve de livraison.
      expect(
        record.entriesOf(ClosureVerdict.deferred).single.evidence,
        ClosureEvidence.none,
      );
      expect(controller.project!.isClosed, isFalse);
    });

    test('abandon : ni jalon, ni contrat livré', () async {
      final project = _project([_feature('f1')]);
      await open(project, _promote(project, _catalog()));
      final preparation = controller.prepareFeatureClosure('f1');
      final verdicts = _all(preparation, ClosureVerdict.abandoned);
      final record = await controller.closeFeature(
        'f1',
        FeatureClosureDecision(
          outcome: FeatureClosureOutcome.abandoned,
          verdicts: verdicts,
          acceptedAlerts: preparation.alertsFor(verdicts),
          note: 'Budget retiré',
        ),
      );
      expect(
        controller.project!.activeFeature.status,
        SpecPortfolioStatus.abandoned,
      );
      expect(
        record.acceptedAlerts.single.kind,
        ClosureAlertKind.undeliveredInDomain,
      );
      expect(_domainOf(controller.domainCatalog).iterationSnapshots, isEmpty);
      expect(_isDelivered(controller.domainCatalog, 'Sale'), isFalse);
      expect(build(), isEmpty);
    });

    test('reprise après erreur, sans doublon', () async {
      final project = _project([_feature('f1')]);
      await open(project, _promote(project, _catalog()));
      final deferred = {
        _rule('rg-f1'): ClosureVerdict.deferred,
        _screen('scr-f1'): ClosureVerdict.deferred,
      };

      // 1. Les domaines ne s'enregistrent pas : les demandes existent déjà.
      domains.fails = true;
      await expectLater(
        controller.closeFeature('f1', decide(deferred)),
        throwsA(isA<FileSystemException>()),
      );
      expect(build(), hasLength(2));
      expect(controller.isClosingFeature, isFalse);

      // 2. Le projet ne s'enregistre pas : le jalon existe déjà.
      domains.fails = false;
      projects.fails = true;
      await expectLater(
        controller.closeFeature('f1', decide(deferred)),
        throwsA(isA<FileSystemException>()),
      );
      expect(
        controller.project!.activeFeature.status,
        SpecPortfolioStatus.validated,
      );
      expect(controller.project!.activeFeature.closures, isEmpty);
      expect(
        _domainOf(controller.domainCatalog).iterationSnapshots,
        hasLength(1),
      );
      // Ses propres demandes ne sont pas proposées à la résolution.
      expect(controller.prepareFeatureClosure('f1').openRequests, isEmpty);

      // 3. La reprise aboutit et ne duplique rien.
      projects.fails = false;
      final record = await controller.closeFeature('f1', decide(deferred));
      expect(build(), hasLength(2));
      expect(record.createdRequestIds, hasLength(2));
      expect(
        _domainOf(controller.domainCatalog).iterationSnapshots,
        hasLength(1),
      );
      expect(
        controller.project!.activeFeature.status,
        SpecPortfolioStatus.delivered,
      );
    });

    test('une reprise avec d’autres choix écarte les demandes périmées', () async {
      final project = _project([_feature('f1')]);
      await open(project, _promote(project, _catalog()));
      final deferred = {
        _rule('rg-f1'): ClosureVerdict.deferred,
        _screen('scr-f1'): ClosureVerdict.deferred,
      };
      domains.fails = true;
      await expectLater(
        controller.closeFeature('f1', decide(deferred)),
        throwsA(isA<FileSystemException>()),
      );
      domains.fails = false;
      final record = await controller.closeFeature(
        'f1',
        decide(deferred, group: true),
      );
      final remaining = build().where((r) => r.status.isOpen);
      expect(remaining.map((r) => r.id), record.createdRequestIds);
      expect(remaining.single.links.screenIds, ['scr-f1']);
    });

    test('résout une demande d’un backlog non affiché', () async {
      final project = _project([_feature('f1')]);
      await open(project, _promote(project, _catalog()));
      await controller.upsertRunRequest(
        _request('incident', featureId: 'f1'),
      );
      final first = controller.activeBacklogFor(RequestsBacklogScope.run);
      await controller.createBacklog(
        name: 'Autre',
        scope: RequestsBacklogScope.run,
      );
      expect(
        controller.activeBacklogFor(RequestsBacklogScope.run).id,
        isNot(first.id),
      );
      await controller.closeFeature('f1', decide({}, resolved: {'incident'}));
      expect(
        controller
            .catalogForBacklog(RequestsBacklogScope.run, first.id)
            .requestById('incident')!
            .status,
        RunRequestStatus.resolved,
      );
    });

    test('une feature close est en lecture seule jusqu’à sa réouverture', () async {
      final project = _project([_feature('f1'), _feature('f2')]);
      await open(project, _promote(project, _catalog()));
      await controller.closeFeature('f1', decide({}));
      final closed = controller.project!.featureById('f1')!;
      SpecFeatureSpec f(String id) => controller.project!.featureById(id)!;
      SpecForgeProject renamed(String id) => controller.project!.copyWith(
        initiatives: [
          for (final i in controller.project!.initiatives)
            i.copyWith(
              features: [
                for (final feature in i.features)
                  feature.id == id ? feature.copyWith(name: 'Autre') : feature,
              ],
            ),
        ],
      );

      // Contenu, métadonnées, suppression : tout est refusé et signalé.
      await controller.updateProject(
        controller.project!.copyWith(businessRules: const []),
      );
      await controller.updateFeatureMetadata(featureId: 'f1', name: 'Autre');
      await controller.deleteFeature('f1');
      await controller.sendUserMessage('Ajoute une règle');
      expect(controller.closedFeatureRefusals.value, 4);
      expect(f('f1'), closed);

      // Un agent reçoit une erreur au lieu d'un faux succès.
      expect(
        () => controller.ensureClosedFeaturesUntouched(renamed('f1')),
        throwsA(isA<ClosedFeatureLockedException>()),
      );
      controller.ensureClosedFeaturesUntouched(renamed('f2'));

      // Naviguer et relever des tests restent possibles, sans avertissement.
      await controller.goToStage(
        SpecForgeStage.businessRules,
        validateCurrent: true,
      );
      expect(f('f1').currentStage, SpecForgeStage.businessRules);
      expect(f('f1').stageStates, closed.stageStates);
      final run = QaTestRun(
        status: QaTestStatus.failed,
        ranAt: DateTime.utc(2027),
      );
      await controller.updateQaSpec(
        controller.project!.qaSpec.copyWith(testRuns: {'scn-f1': run}),
      );
      expect(f('f1').qaSpec.testRuns['scn-f1'], run);
      expect(controller.closedFeatureRefusals.value, 4);

      // Les autres features et le disque suivent la même règle.
      await controller.updateProject(renamed('f2'));
      expect(f('f2').name, 'Autre');
      final loaded = await SpecProjectStore(dir).loadProject('proj_a');
      expect(loaded!.featureById('f1')!.businessRules, closed.businessRules);
      expect(loaded.featureById('f1')!.name, closed.name);

      await controller.reopenFeature('f1');
      await controller.updateFeatureMetadata(featureId: 'f1', name: 'Autre');
      expect(f('f1').name, 'Autre');
    });

    test('réouverture puis nouvelle clôture gardent l’historique', () async {
      final project = _project([_feature('f1')]);
      await open(project, _promote(project, _catalog()));
      await controller.closeFeature('f1', decide({}));
      await controller.reopenFeature('f1');
      final reopened = controller.project!.activeFeature;
      expect(reopened.status, SpecPortfolioStatus.inProgress);
      expect(reopened.currentClosure, isNull);

      await controller.closeFeature('f1', decide({}));
      final closures = controller.project!.activeFeature.closures;
      expect(closures.map((c) => c.isInForce), [false, true]);
      expect(
        _domainOf(controller.domainCatalog).iterationSnapshots,
        hasLength(2),
      );
      // Une seule ligne par feature, avec ses deux clôtures.
      final delivered = FeatureClosureEngine.deliveredFeaturesOf(
        _domainOf(controller.domainCatalog),
      ).single;
      expect(delivered.snapshots, hasLength(2));
      expect(
        delivered.latest.createdAt.isBefore(delivered.snapshots.last.createdAt),
        isFalse,
      );

      // Un jalon figé à la main n'est pas une livraison.
      await controller.createDomainIterationSnapshot(
        'dom_sales',
        label: 'Manuel',
      );
      expect(
        FeatureClosureEngine.deliveredFeaturesOf(
          _domainOf(controller.domainCatalog),
        ),
        hasLength(1),
      );
    });
  });
}
