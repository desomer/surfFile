import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

const _delivered = SpecPortfolioStatus.delivered;
const _abandoned = SpecPortfolioStatus.abandoned;
const _archived = SpecPortfolioStatus.archived;
const _validated = SpecPortfolioStatus.validated;
const _inProgress = SpecPortfolioStatus.inProgress;

SpecFeatureSpec _feature(
  String id,
  SpecPortfolioStatus status, {
  bool withQuestion = true,
}) => SpecFeatureSpec(
  id: id,
  code: id.toUpperCase(),
  name: 'Feature $id',
  status: status,
  vision: SpecVision(ideaSummary: 'Besoin', problemStatement: 'Problème'),
  businessObjects: [
    BusinessObjectSpec(id: 'o-sale', name: 'Vente', technicalName: 'Sale'),
  ],
  exampleMappings: [
    if (withQuestion)
      ExampleMapStory(
        id: 'em-$id',
        code: 'EM-1',
        title: 'Atelier',
        questions: [ExampleMapQuestion(id: 'q-$id', question: 'Qui $id ?')],
      ),
  ],
);

SpecInitiative _initiative(
  List<SpecPortfolioStatus> features, {
  SpecPortfolioStatus status = SpecPortfolioStatus.draft,
}) => SpecInitiative(
  id: 'i1',
  code: 'INIT-01',
  name: 'Ventes',
  status: status,
  features: [
    for (final (index, s) in features.indexed) _feature('f${index + 1}', s),
  ],
);

SpecForgeProject _project(List<SpecPortfolioStatus> features) =>
    SpecForgeProject(
      id: 'p1',
      name: 'Projet',
      initialIdea: 'Idée',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      activeFeatureId: 'f1',
      initiatives: [_initiative(features)],
    );

void main() {
  group('Statuts de clôture', () {
    test('se relisent depuis le JSON et sont respectés tels quels', () {
      for (final status in [_delivered, _abandoned]) {
        final feature = SpecFeatureSpec.fromJson(
          _feature('f1', status).toJson(),
        );
        expect(feature.status, status);
        expect(feature.effectiveStatus, status);
        expect(SpecPortfolioStatus.fromJson(status.label), status);
      }
    });

    test('ne sont pas attribuables à la main ni par l’IA', () {
      expect(
        SpecPortfolioStatus.assignableValues,
        isNot(anyOf(contains(_delivered), contains(_abandoned))),
      );
      expect(
        SpecPortfolioStatus.fromAiProposal('delivered', current: _inProgress),
        _inProgress,
      );
      expect(
        SpecPortfolioStatus.fromAiProposal('draft', current: _delivered),
        _delivered,
      );
      expect(
        SpecPortfolioStatus.fromAiProposal('validated', current: _inProgress),
        _validated,
      );

      final project = _project([_delivered, _inProgress]);
      final patched = PortfolioSlicingAiAgent.applyPatch(project, {
        'initiatives': [
          {
            'id': 'i1',
            'name': 'Ventes',
            'features': [
              {'id': 'f1', 'name': 'Feature f1', 'status': 'draft'},
              {'id': 'f2', 'name': 'Feature f2', 'status': 'delivered'},
            ],
          },
        ],
      }).project;
      expect(patched.featureById('f1')!.status, _delivered);
      expect(patched.featureById('f2')!.status, _inProgress);
    });
  });

  test('l’initiative déduit son issue de ses features', () {
    SpecPortfolioStatus of(
      List<SpecPortfolioStatus> features, [
      SpecPortfolioStatus status = SpecPortfolioStatus.draft,
    ]) => _initiative(features, status: status).effectiveStatus;

    expect(of([_delivered, _delivered]), _delivered);
    expect(of([_delivered, _abandoned, _archived]), _delivered);
    expect(of([_abandoned, _archived]), _abandoned);
    expect(of([_delivered, _validated]), _validated);
    expect(of([_abandoned, _validated]), _validated);
    expect(of([_delivered, _inProgress]), _inProgress);
    // La clôture prime sur « Validée », jamais sur « Archivée ».
    expect(of([_delivered], _validated), _delivered);
    expect(of([_delivered], _archived), _archived);
  });

  test('le projet est clos quand plus aucune feature n’est ouverte', () {
    expect(_project([_delivered, _abandoned]).isClosed, isTrue);
    expect(_project([_abandoned]).isClosed, isTrue);
    expect(_project([_delivered, _validated]).isClosed, isFalse);
    expect(_project([_archived]).isClosed, isFalse);
  });

  test('une feature close sort du reste à faire', () {
    final project = _project([_delivered, _abandoned, _inProgress]);
    expect(SpecPendingDecisions.activeFeaturesOf(project).map((f) => f.id), [
      'f3',
    ]);

    final map = SpecProgressMap.of(project);
    expect(map.rowOf('f2'), isNull);
    int decisions(String id) =>
        map.rowOf(id)!.cells.fold(0, (sum, cell) => sum + cell.decisionsCount);
    expect(decisions('f1'), 0);
    expect(decisions('f3'), 1);
    expect(map.validatedFeaturesCount, 1);
  });

  test('une feature livrée compte comme terminée dans le parcours', () {
    final journey = SpecForgeJourney(_project([_delivered]));
    expect(
      journey.progressOf(SpecForgeNavSection.frame),
      SpecForgeSectionProgress.done,
    );
    expect(
      journey.progressOf(SpecForgeNavSection.specify),
      SpecForgeSectionProgress.done,
    );
  });

  group('Fin du parcours', () {
    RunRequest request(
      String id,
      RunRequestStatus status, {
      String projectId = 'p1',
      String featureId = 'f1',
    }) => RunRequest(
      id: id,
      code: id,
      title: id,
      status: status,
      links: RunRequestLinks(projectId: projectId, featureId: featureId),
    );
    const resolved = RunRequestStatus.resolved;
    const rejected = RunRequestStatus.rejected;

    test('une feature est construite quand ses demandes sont terminées', () {
      Set<String> built(List<RunRequest> requests) =>
          SpecForgeJourney.builtFeaturesOf('p1', requests);
      expect(built([]), isEmpty);
      expect(built([request('a', resolved), request('b', rejected)]), {'f1'});
      expect(
        built([
          request('a', resolved),
          request('b', RunRequestStatus.inProgress),
        ]),
        isEmpty,
      );
      expect(built([request('a', rejected)]), isEmpty);
      expect(built([request('a', resolved, projectId: 'autre')]), isEmpty);
    });

    test('la prochaine action mène à la clôture puis au projet clos', () {
      SpecForgeNextAction next(
        List<SpecPortfolioStatus> features, [
        Set<String> built = const {},
      ]) => SpecForgeJourney(
        _project(features),
        builtFeatureIds: built,
      ).nextAction;

      // En cours : rien ne change tant que la construction n'est pas finie.
      expect(next([_inProgress]).isClosing, isFalse);
      expect(next([_inProgress], {'f2'}).isClosing, isFalse);
      final close = next([_inProgress, _inProgress], {'f1'});
      expect(close.title, 'Clôturer la feature');
      expect(close.pageId, 'feature_closure');

      // Partiellement livré : on passe à la feature encore ouverte.
      final other = next([_delivered, _archived, _inProgress], {'f1'});
      expect(other.featureId, 'f3');
      expect(other.title, 'Passer à F3 · Feature f3');

      expect(next([_delivered, _abandoned]).title, 'Projet clos');
      // Archivée sans clôture : le projet n'est pas clos.
      expect(next([_archived]).isClosing, isFalse);
    });

    test('Concevoir et Construire ne se terminent qu’à la clôture', () {
      for (final section in [
        SpecForgeNavSection.design,
        SpecForgeNavSection.build,
      ]) {
        SpecForgeSectionProgress progress(List<SpecPortfolioStatus> features) =>
            SpecForgeJourney(
              _project(features),
              promotedFeatureIds: const {'f1'},
              hasBuildRequests: true,
            ).progressOf(section);
        expect(
          progress([_delivered, _inProgress]),
          SpecForgeSectionProgress.inProgress,
        );
        expect(
          progress([_delivered, _abandoned]),
          SpecForgeSectionProgress.done,
        );
      }
    });
  });

  test('les objets d’une feature livrée restent partagés et protégés', () {
    final report = CrossFeatureObjectAnalyzer.analyzeFeature(
      _project([_inProgress, _delivered, _abandoned]),
    );
    final links = report.byObjectId['o-sale']!.siblingLinks;
    expect(links.map((l) => l.featureId), ['f2']);
    expect(links.single.isSiblingValidated, isTrue);
  });
}
