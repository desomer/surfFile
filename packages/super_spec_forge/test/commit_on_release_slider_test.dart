/// Un glissement de curseur ne compte que pour une modification.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/commit_on_release_slider.dart';

class _CountingStore extends SpecProjectStore {
  _CountingStore() : super(Directory('memory_slider_store'));

  SpecForgeProject? _saved;
  int saves = 0;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    saves++;
    _saved = project;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async => _saved;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];
}

void main() {
  Future<({SpecForgeController controller, _CountingStore store})> pumpEditor(
    WidgetTester tester,
    Widget Function(SpecForgeController controller) editor,
  ) async {
    tester.view.physicalSize = const Size(2200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = _CountingStore();
    await store.saveProject(
      SpecForgeProject.fromIdea(id: 'p', name: 'P', idea: 'I').copyWith(
        uxSpec: UxForgeSpec(
          navigation: UxNavigationSpec(
            shells: [
              UxShellSpec.fromPattern(
                id: 'shell',
                name: 'Cadre',
                pattern: UxShellPattern.sidebar,
              ),
            ],
          ),
        ),
      ),
    );
    final controller = SpecForgeController(
      store: store,
      enableAutoSearchIndex: false,
    );
    addTearDown(controller.dispose);
    await tester.runAsync(() => controller.openProject('p'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => editor(controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    store.saves = 0;
    return (controller: controller, store: store);
  }

  /// Glisse le premier curseur de l'éditeur, sans relâcher.
  Future<TestGesture> dragFirstSlider(WidgetTester tester) async {
    final slider = find
        .descendant(
          of: find.byType(CommitOnReleaseSlider),
          matching: find.byType(Slider),
        )
        .first;
    await tester.ensureVisible(slider);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(tester.getCenter(slider));
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(3, 0));
      await tester.pump();
    }
    return gesture;
  }

  testWidgets('grille tarifaire : un glissement, une seule modification', (
    tester,
  ) async {
    final (:controller, store: _) = await pumpEditor(
      tester,
      (c) => EnterpriseRateCardView(controller: c),
    );
    await tester.tap(find.byKey(const ValueKey('enterprise-tab-ratios-ai')));
    await tester.pumpAndSettle();
    final before = controller.enterpriseRateCard;
    var changes = 0;
    var last = before;
    controller.addListener(() {
      if (!identical(last, controller.enterpriseRateCard)) changes++;
      last = controller.enterpriseRateCard;
    });
    String rate() => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(const ValueKey('enterprise-ratio-pm-field')),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;
    final shownBefore = rate();

    final gesture = await dragFirstSlider(tester);
    expect(rate(), isNot(shownBefore));
    expect(changes, 0);
    await gesture.up();
    await tester.pump();
    expect(changes, 1);
    expect(
      controller.enterpriseRateCard.transverseRatios.projectManagementPct,
      double.parse(rate()),
    );
  });

  final editors = <String, Widget Function(SpecForgeController)>{
    'gains et ratios de coûts': (c) => CostAssumptionsEditorView(controller: c),
    'largeur de menu UX': (c) => UxShellEditorView(controller: c),
  };
  for (final MapEntry(key: name, value: editor) in editors.entries) {
    testWidgets('$name : un glissement, une sauvegarde, une annulation', (
      tester,
    ) async {
      final (:controller, :store) = await pumpEditor(tester, editor);
      final before = controller.project!;
      final gesture = await dragFirstSlider(tester);
      expect(store.saves, 0);
      expect(controller.project, before);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(store.saves, 1);
      expect(controller.project, isNot(before));

      await controller.undo();
      await tester.pumpAndSettle();
      expect(controller.canUndo, isFalse);
      expect(controller.project!.uxSpec, before.uxSpec);
      expect(controller.project!.projectCostSpec, before.projectCostSpec);
      expect(controller.project!.costSpec, before.costSpec);
    });
  }

  testWidgets('le clavier enregistre et la valeur suit le glissement', (
    tester,
  ) async {
    final committed = <double>[];
    var value = 50.0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => CommitOnReleaseSlider(
              value: value,
              min: 0,
              max: 100,
              divisions: 100,
              onCommitted: (next) => setState(() {
                committed.add(next);
                value = next;
              }),
              builder: (_, shown, slider) =>
                  Column(children: [Text('${shown.round()} %'), slider]),
            ),
          ),
        ),
      ),
    );
    final gesture = await dragFirstSlider(tester);
    expect(find.text('50 %'), findsNothing);
    expect(committed, isEmpty);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(committed, hasLength(1));
    expect(find.text('${committed.single.round()} %'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(committed, hasLength(2));
  });
}
