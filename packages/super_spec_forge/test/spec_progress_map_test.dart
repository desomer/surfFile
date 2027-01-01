import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

SpecFeatureSpec _feature(
  String id, {
  Set<SpecForgeStage> validated = const {SpecForgeStage.vision},
  Set<SpecForgeStage> disabled = const {},
  bool withQuestion = false,
  SpecScreensScope screens = SpecScreensScope.undecided,
  SpecPortfolioStatus status = SpecPortfolioStatus.draft,
}) => SpecFeatureSpec(
  id: id,
  code: id.toUpperCase(),
  name: 'Feature $id',
  status: status,
  screensScope: screens,
  disabledSpecStages: disabled,
  vision: SpecVision(ideaSummary: 'Besoin', problemStatement: 'Problème'),
  businessObjects: [
    BusinessObjectSpec(id: 'o-$id', name: 'Vente', technicalName: 'Sale'),
  ],
  exampleMappings: [
    if (withQuestion)
      ExampleMapStory(
        id: 'em-$id',
        code: 'EM-1',
        title: 'Atelier',
        questions: const [ExampleMapQuestion(id: 'q', question: 'Qui ?')],
      ),
  ],
  stageStates: {
    for (final stage in validated)
      stage: SpecStageState(stage: stage, status: SpecStageStatus.validated),
  },
);

SpecForgeProject _project() => SpecForgeProject(
  id: 'carte',
  name: 'Carte',
  initialIdea: 'Idée',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  activeFeatureId: 'f1',
  initiatives: [
    SpecInitiative(
      id: 'i1',
      code: 'INIT-01',
      name: 'Commandes',
      features: [
        _feature(
          'f1',
          withQuestion: true,
          validated: {SpecForgeStage.vision, SpecForgeStage.exampleMapping},
        ),
        _feature(
          'f2',
          withQuestion: true,
          disabled: {SpecForgeStage.exampleMapping},
          screens: SpecScreensScope.outOfScope,
        ),
        _feature('f3', status: SpecPortfolioStatus.archived),
      ],
    ),
    SpecInitiative(
      id: 'i2',
      code: 'INIT-02',
      name: 'Archives',
      status: SpecPortfolioStatus.archived,
      features: [_feature('f4')],
    ),
  ],
);

void main() {
  test('chaque état se déduit du contenu, des validations et du périmètre', () {
    final map = SpecProgressMap.of(_project());
    expect(map.groups.single.rows.map((row) => row.feature.id), ['f1', 'f2']);
    SpecProgressState state(int row, SpecProgressStep step) =>
        map.groups.single.rows[row].cells[step.index].state;

    expect(state(0, SpecProgressStep.vision), SpecProgressState.validated);
    expect(
      state(0, SpecProgressStep.businessObjects),
      SpecProgressState.inProgress,
    );
    // Validée, mais une question reste ouverte.
    expect(
      state(0, SpecProgressStep.exampleMapping),
      SpecProgressState.decision,
    );
    // Le contenu des autres étapes n'entame pas la revue.
    expect(state(0, SpecProgressStep.review), SpecProgressState.todo);
    expect(state(0, SpecProgressStep.screens), SpecProgressState.todo);

    expect(
      state(1, SpecProgressStep.exampleMapping),
      SpecProgressState.notApplicable,
    );
    expect(state(1, SpecProgressStep.screens), SpecProgressState.notApplicable);

    expect(map.stepsCount, 18);
    expect(map.countOf(SpecProgressState.validated), 2);
    expect(map.validatedFeaturesCount, 0);
  });

  group('Dans Spécifier', () {
    late Directory tempDir;
    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tempDir = await Directory.systemTemp.createTemp('ssf_map_test_');
    });
    tearDown(() async {
      try {
        await tempDir.delete(recursive: true);
      } on FileSystemException {
        // Sous Windows, un fichier peut rester ouvert à la fin du test.
      }
    });

    Finder key(String value) => find.byKey(ValueKey(value));

    Future<SpecForgeController> open(
      WidgetTester tester, {
      Size size = const Size(1600, 1200),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = SpecProjectStore(tempDir);
      final controller = SpecForgeController(store: store);
      addTearDown(controller.dispose);
      await tester.runAsync(() async {
        await store.saveProject(_project());
        await controller.openProject('carte');
      });
      final menu = SpecForgeMenuModeController(
        initialMode: SpecForgeMenuMode.lifecycle,
        persist: false,
      );
      addTearDown(menu.dispose);
      await tester.pumpWidget(
        SuperSpecForgeApp(
          controller: controller,
          menuModeController: menu,
          restoreLastProject: false,
          persistPrism: false,
          persistPageVisibility: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(key('nav-section-specify'));
      await tester.pumpAndSettle();
      return controller;
    }

    Future<void> tapAndSettle(WidgetTester tester, String value) async {
      await tester.ensureVisible(key(value));
      await tester.pumpAndSettle();
      await tester.tap(key(value));
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
      }
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('résume, replie et change de feature active', (tester) async {
      final controller = await open(tester);
      expect(
        find.text(
          '0 feature validée sur 2 · 2 étapes validées sur 18 · 1 décision à prendre',
        ),
        findsOneWidget,
      );
      await tapAndSettle(tester, 'spec-progress-feature-f2');
      expect(controller.project!.activeFeatureId, 'f2');
      expect(key('spec-progress-map'), findsOneWidget);

      await tapAndSettle(tester, 'spec-progress-group-i1');
      expect(key('spec-progress-feature-f1'), findsNothing);
    });

    testWidgets('le menu montre décisions et avancement', (tester) async {
      await open(tester);
      String text(String value) => tester.widget<Text>(key(value)).data!;
      SpecForgeSectionProgress mark(String value) =>
          tester.widget<SpecForgeProgressMark>(key(value)).progress;

      expect(text('nav-project-progress'), '2 / 18');
      // Validée mais en attente de décision, l'étape Exemples ne compte pas.
      expect(text('nav-page-progress-wizard'), '1 / 8');
      expect(find.byTooltip('1 étape validée sur 8 pour F1'), findsOneWidget);
      expect(
        mark('nav-page-progress-ux_wizard'),
        SpecForgeSectionProgress.todo,
      );
      expect(mark('nav-progress-frame'), SpecForgeSectionProgress.done);
      expect(mark('nav-progress-specify'), SpecForgeSectionProgress.inProgress);
      expect(mark('nav-progress-build'), SpecForgeSectionProgress.todo);
      expect(key('nav-progress-deliver'), findsNothing);
      expect(key('nav-decisions-count'), findsOneWidget);

      // Sans écran, la page n'a plus d'avancement à montrer.
      await tapAndSettle(tester, 'spec-progress-feature-f2');
      expect(text('nav-page-progress-wizard'), '1 / 7');
      expect(key('nav-page-progress-ux_wizard'), findsNothing);

      // La décision reste visible quand la rubrique est fermée.
      await tapAndSettle(tester, 'nav-section-home');
      expect(key('nav-decisions-count'), findsNothing);
      expect(key('nav-specify-decisions-count'), findsOneWidget);

      await tapAndSettle(tester, 'nav-collapse-btn');
      expect(
        find.byTooltip(
          'Spécifier · Étape actuelle · En cours · 1 décision à prendre sur le projet',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('une case ouvre l’étape de sa feature', (tester) async {
      final controller = await open(tester);
      await tapAndSettle(tester, 'spec-progress-cell-f2-businessObjects');
      expect(controller.project!.activeFeatureId, 'f2');
      expect(controller.project!.currentStage, SpecForgeStage.businessObjects);
      expect(key('spec-progress-map'), findsNothing);
    });

    testWidgets('une décision ouvre « Reste à faire » sur sa feature', (
      tester,
    ) async {
      await open(tester);
      await tapAndSettle(tester, 'spec-progress-cell-f1-exampleMapping');
      expect(key('remaining-work-view'), findsOneWidget);
      expect(key('remaining-work-scope-f1'), findsOneWidget);
    });

    testWidgets('tient sur une fenêtre étroite', (tester) async {
      await open(tester, size: const Size(800, 900));
      expect(tester.takeException(), isNull);
      expect(key('spec-progress-cell-f1-tests'), findsOneWidget);
    });
  });
}
