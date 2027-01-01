import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryStore extends SpecProjectStore {
  _MemoryStore(this.summaries) : super(Directory('memory_launcher_store'));

  final List<SpecProjectSummary> summaries;

  @override
  Future<List<SpecProjectSummary>> listProjects() async => summaries;

  @override
  Future<String?> getLastActiveProjectId() async => null;
}

SpecProjectSummary _summary(int index, {bool isClosed = false}) =>
    SpecProjectSummary(
      id: 'p$index',
      name: 'Projet $index',
      initialIdea: 'Service qui traite les commandes de cartes cadeaux.',
      currentStage: SpecForgeStage.values[index % SpecForgeStage.values.length],
      updatedAt: DateTime.utc(2026, 12, 1 + index),
      objectCount: 12 * index,
      ruleCount: 20 * index,
      specFeatureCount: index,
      isClosed: isClosed,
    );

void main() {
  Finder key(String value) => find.byKey(ValueKey('idea-launcher-$value'));

  Future<void> open(
    WidgetTester tester,
    List<SpecProjectSummary> summaries, {
    Size size = const Size(1400, 1000),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = SpecForgeController(store: _MemoryStore(summaries));
    addTearDown(controller.dispose);
    await controller.refreshRecentProjects();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdeaLauncherView(
            controller: controller,
            onSelectWorkspace: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('la saisie n’est dépliée d’office que sans projet', (
    tester,
  ) async {
    await open(tester, const []);
    expect(key('open-initiatives-btn'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await open(tester, [_summary(1)]);
    expect(key('open-initiatives-btn'), findsNothing);
    expect(key('search'), findsNothing);
    await tester.tap(key('idea-card'));
    await tester.pumpAndSettle();
    expect(key('open-initiatives-btn'), findsOneWidget);
  });

  testWidgets('une longue liste se filtre, projets clos compris', (
    tester,
  ) async {
    await open(tester, [
      for (var i = 1; i <= 7; i++) _summary(i, isClosed: i == 7),
    ]);
    expect(find.text('Vos projets (6)'), findsOneWidget);
    await tester.enterText(key('search'), 'projet 7');
    await tester.pumpAndSettle();
    expect(key('project-p1'), findsNothing);
    expect(find.text('Projets clos (1)'), findsOneWidget);
    await tester.enterText(key('search'), 'introuvable');
    await tester.pumpAndSettle();
    expect(find.text('Aucun projet trouvé'), findsOneWidget);
  });

  testWidgets('tient sur une fenêtre étroite', (tester) async {
    await open(tester, [_summary(1)], size: const Size(480, 900));
    await tester.tap(key('idea-card'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
