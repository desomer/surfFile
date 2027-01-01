import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

Finder key(String value) => find.byKey(ValueKey(value));

SpecFeatureSpec _feature(
  String id,
  String name, {
  List<ExampleMapQuestion> questions = const [],
  List<ImpactFindingSpec> impacts = const [],
}) => SpecFeatureSpec(
  id: id,
  code: id.toUpperCase(),
  name: name,
  exampleMappings: [
    if (questions.isNotEmpty)
      ExampleMapStory(
        id: 'em-$id',
        code: 'EM',
        title: name,
        questions: questions,
      ),
  ],
  impactAnalysis: ImpactAnalysisSpec(findings: impacts),
);

SpecForgeProject _project({bool withDecisions = true}) => SpecForgeProject(
  id: 'p',
  name: 'Ventes',
  initialIdea: 'Idée',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  activeFeatureId: 'f1',
  initiatives: [
    SpecInitiative(
      id: 'i1',
      name: 'Commandes',
      features: [
        _feature(
          'f1',
          'Passer commande',
          questions: [
            if (withDecisions)
              const ExampleMapQuestion(
                id: 'q1',
                question: 'Qui valide une remise de plus de 20 % ?',
                impact: 'Détermine le circuit de validation.',
              ),
          ],
          impacts: [
            if (withDecisions)
              ImpactFindingSpec(
                id: 'imp',
                code: 'IMP',
                targetKind: ImpactTargetKind.service,
                targetId: 'billing',
                targetName: 'Facturation',
                impactLevel: ImpactLevel.high,
                rationale: 'Doit recevoir les annulations',
              ),
          ],
        ),
        _feature('f2', 'Annuler une commande'),
        _feature('f3', 'Suivre la livraison'),
      ],
    ),
  ],
);

ProjectAuditFinding _finding(
  String id,
  String title, {
  CoherenceSeverity severity = CoherenceSeverity.warning,
  String featureId = 'f2',
}) => ProjectAuditFinding(
  id: id,
  severity: severity,
  category: ProjectAuditCategory.spec,
  code: 'X',
  title: title,
  description: 'Aucun scénario ne couvre cet élément.',
  suggestion: 'Ajoutez un scénario nominal.',
  featureId: featureId,
  featureCode: featureId.toUpperCase(),
  featureName: 'Annuler une commande',
  targetWizard: 'spec',
);

final _findings = [
  _finding('a', 'Règle non testée : RG-1', severity: CoherenceSeverity.error),
  _finding('b', 'Règle non testée : RG-2'),
  _finding('c', 'Objet sans attribut : Panier', featureId: 'f1'),
  _finding('r', 'Libellé trop court : RG-3', severity: CoherenceSeverity.info),
];

void main() {
  Future<void> pump(
    WidgetTester tester, {
    SpecForgeProject? project,
    List<ProjectAuditFinding>? findings,
    SpecRemainingWorkDraft? draft,
    ValueChanged<ProjectAuditFinding>? onOpen,
    ValueChanged<List<ProjectAuditFinding>>? onIgnore,
    Size size = const Size(1200, 1000),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final shown = project ?? _project();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpecRemainingWorkView(
            project: shown,
            work: SpecRemainingWork.from(shown, findings ?? _findings),
            draft: draft,
            onOpenFinding: onOpen ?? (_) {},
            onIgnore: onIgnore ?? (_) {},
            onAnswer: (_, _) {},
            onDecideImpact: (_, {required accepted}) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  testWidgets('s’ouvre sur la première étape où il reste à faire', (
    tester,
  ) async {
    await pump(tester);
    expect(key('remaining-work-group-questions'), findsOneWidget);
    expect(key('remaining-work-group-impacts'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pump(tester, project: _project(withDecisions: false));
    expect(key('work-group-Règle non testée'), findsOneWidget);

    await tap(tester, 'remaining-work-tab-decide');
    await tap(tester, 'remaining-work-next');
    expect(key('work-group-Règle non testée'), findsOneWidget);
  });

  testWidgets('filtre les erreurs et déplie tous les groupes', (tester) async {
    final opened = <String>[];
    await pump(tester, onOpen: (finding) => opened.add(finding.id));
    await tap(tester, 'remaining-work-tab-complete');
    expect(key('finding-a'), findsNothing);
    await tap(tester, 'remaining-work-toggle-all');
    expect(key('finding-a'), findsOneWidget);
    expect(key('finding-c'), findsOneWidget);
    await tap(tester, 'remaining-work-only-errors');
    expect(key('finding-a'), findsOneWidget);
    expect(key('finding-b'), findsNothing);
    expect(key('finding-c'), findsNothing);
    await tap(tester, 'open-finding-a');
    expect(opened, ['a']);
  });

  testWidgets('ignorer un groupe de remarques ne le déplie pas', (
    tester,
  ) async {
    final ignored = <String>[];
    await pump(
      tester,
      onIgnore: (findings) => ignored.addAll(findings.map((f) => f.id)),
    );
    await tap(tester, 'remaining-work-tab-clean');
    await tap(tester, 'ignore-Libellé trop court');
    expect(ignored, ['r']);
    expect(key('finding-r'), findsNothing);
  });

  testWidgets(
    'une feature filtre la page, et l’état survit à un aller-retour',
    (tester) async {
      final draft = SpecRemainingWorkDraft();
      await pump(tester, draft: draft);
      await tap(tester, 'remaining-work-tab-complete');
      await tap(tester, 'remaining-feature-f2');
      expect(key('remaining-work-scope-f2'), findsOneWidget);
      expect(key('work-group-Objet sans attribut'), findsNothing);
      await tap(tester, 'work-group-Règle non testée');

      await tester.pumpWidget(const SizedBox());
      await pump(tester, draft: draft);
      expect(key('remaining-work-scope-f2'), findsOneWidget);
      expect(key('finding-a'), findsOneWidget);

      await tap(tester, 'remaining-feature-f2');
      expect(key('remaining-work-scope-all'), findsOneWidget);
    },
  );

  testWidgets('tient sur une fenêtre étroite', (tester) async {
    await pump(tester, size: const Size(480, 900));
    for (final tab in ['decide', 'complete', 'clean']) {
      await tap(tester, 'remaining-work-tab-$tab');
      expect(tester.takeException(), isNull);
    }
  });
}
