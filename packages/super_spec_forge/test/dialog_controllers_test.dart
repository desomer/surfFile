import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/dialog_controllers.dart';

/// Contrôleur qui retient s'il a été libéré.
class _TrackedController extends TextEditingController {
  bool disposed = false;

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

/// Dépôt de projets en mémoire.
class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore() : super(Directory('memory_dialog_controllers'));

  SpecForgeProject? project;

  @override
  Future<void> saveProject(SpecForgeProject project) async =>
      this.project = project;

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async => project;

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];
}

void main() {
  testWidgets('les champs sont libérés après l\'animation de fermeture', (
    tester,
  ) async {
    final input = _TrackedController();
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialogWithControllers<String>(
                context: context,
                controllers: [input],
                builder: (context) => AlertDialog(
                  content: TextField(controller: input, autofocus: true),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, input.text),
                      child: const Text('Valider'),
                    ),
                  ],
                ),
              );
            },
            child: const Text('Ouvrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bonjour');
    await tester.tap(find.text('Valider'));
    await tester.pump();

    expect(result, 'bonjour');
    expect(find.byType(TextField), findsOneWidget);
    expect(input.disposed, isFalse);

    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(input.disposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('« Nouvel objectif » se ferme aussitôt ouvert, puis enregistre', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final now = DateTime(2027);
    final store = _MemProjectStore()
      ..project = SpecForgeProject(
        id: 'p1',
        name: 'Projet',
        initialIdea: 'Idée',
        createdAt: now,
        updatedAt: now,
      );
    final controller = SpecForgeController(store: store);
    addTearDown(controller.dispose);
    await tester.runAsync(() => controller.openProject('p1'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: VisionEditorView(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ajouter un objectif'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    Navigator.of(tester.element(find.text('Nouvel objectif'))).pop(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Nouvel objectif'), findsNothing);

    await tester.tap(find.byTooltip('Ajouter un objectif'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Réduire les délais');
    await tester.tap(find.text('Ajouter').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      controller.project!.vision.objectives,
      contains('Réduire les délais'),
    );
  });
}
