import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryProjectStore extends SpecProjectStore {
  _MemoryProjectStore() : super(Directory('memory_help_dialog_store'));

  final Map<String, SpecForgeProject> _projects = {};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _NoopAiService implements SpecAiService {
  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}

  @override
  Stream<GeminiStreamEvent> streamTurn({
    required SpecForgeStage stage,
    required String prompt,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<Map<String, Object?>>? conversationContents,
    bool enforceJsonResponse = true,
    String? systemInstructionOverride,
    String? staticGuideOverride,
  }) => const Stream<GeminiStreamEvent>.empty();
}

Future<SpecForgeController> _createController() async {
  final project = SpecForgeProject.fromIdea(
    idea: 'Gestion budgétaire CAPEX/OPEX',
    name: 'BudgetPro',
  ).moveToStage(SpecForgeStage.specifications);
  final store = _MemoryProjectStore();
  await store.saveProject(project);
  final controller = SpecForgeController(
    store: store,
    aiService: _NoopAiService(),
  );
  await controller.openProject(project.id);
  return controller;
}

void main() {
  testWidgets(
    'SpecificationsEditorView affiche le bouton Aide avant Ajouter module et ouvre le guide sur Cahier d’exigence',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = await _createController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpecificationsEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final helpBtn = find.byKey(const ValueKey('spec-cdc-help-btn'));
      final addModuleBtn = find.byKey(
        const ValueKey('spec-cdc-add-module-btn'),
      );
      expect(helpBtn, findsOneWidget);
      expect(addModuleBtn, findsOneWidget);
      expect(
        tester.getTopLeft(helpBtn).dx,
        lessThan(tester.getTopLeft(addModuleBtn).dx),
      );

      await tester.tap(helpBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-forge-notions-help-dialog')),
        findsOneWidget,
      );
      expect(
        find.text('Aide — Notions & impacts dans SpecForge'),
        findsOneWidget,
      );
      expect(find.text('Étape 3/9 · Cahier d’exigence'), findsOneWidget);
      expect(find.text('Modules'), findsOneWidget);
      expect(
        find.text('Exigences fonctionnelles (EXF-xxx) & MoSCoW'),
        findsOneWidget,
      );
      expect(
        find.text('Capacités fonctionnelles (Use Cases)'),
        findsOneWidget,
      );
      expect(
        find.text('Exigences non fonctionnelles (ENF-xxx)'),
        findsOneWidget,
      );

      // Navigation vers une autre étape puis vers la vue d'ensemble.
      await tester.tap(find.byKey(const ValueKey('spec-help-nav-businessObjects')));
      await tester.pumpAndSettle();
      expect(find.text('Étape 6/9 · Objets métiers'), findsOneWidget);
      expect(find.text('Objet métier & Aggregate Root'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('spec-help-overview-link-btn')));
      await tester.pumpAndSettle();
      expect(
        find.text('Comment fonctionne le processus SpecForge ?'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('spec-help-close-btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-notions-help-dialog')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'SpecificationsEditorView garde le bouton Aide accessible en mode lecture seule',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = await _createController();
      addTearDown(controller.dispose);

      final prismController = SpecForgePrismController(
        initialPrism: const SpecForgePrism(
          role: SpecForgeRole.product,
          infoLevel: SpecForgeInfoLevel.light,
          interactionMode: SpecForgeInteractionMode.reader,
        ),
        persist: false,
      );
      addTearDown(prismController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: SpecForgePrismScope(
            controller: prismController,
            child: Scaffold(
              body: SpecificationsEditorView(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('spec-cdc-help-btn')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('spec-cdc-add-module-btn')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Toutes les étapes du wizard exposent le bouton Aide ouvrant la fiche correspondante',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = await _createController();
      addTearDown(controller.dispose);

      Future<void> checkStageButton({
        required Widget view,
        required Key buttonKey,
        required String expectedStageHeader,
      }) async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
        await tester.pumpAndSettle();

        final btn = find.byKey(buttonKey);
        expect(btn, findsOneWidget);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        expect(find.text(expectedStageHeader), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('spec-help-close-btn')));
        await tester.pumpAndSettle();
      }

      await checkStageButton(
        view: VisionEditorView(controller: controller),
        buttonKey: const ValueKey('spec-notions-help-btn-vision'),
        expectedStageHeader: 'Étape 1/9 · Cadrage & Acteurs',
      );
      await checkStageButton(
        view: LexiconEditorView(controller: controller),
        buttonKey: const ValueKey('spec-notions-help-btn-lexicon'),
        expectedStageHeader: 'Étape 2/9 · Lexique métier',
      );
      await checkStageButton(
        view: SpecificationsEditorView(controller: controller),
        buttonKey: const ValueKey('spec-cdc-help-btn'),
        expectedStageHeader: 'Étape 3/9 · Cahier d’exigence',
      );
      await checkStageButton(
        view: EventStormingEditorView(controller: controller),
        buttonKey: const ValueKey('spec-notions-help-btn-eventStorming'),
        expectedStageHeader: 'Étape 4/9 · Event Storming',
      );
      await checkStageButton(
        view: ImpactAnalysisEditorView(controller: controller),
        buttonKey: const ValueKey('spec-notions-help-btn-impactAnalysis'),
        expectedStageHeader: 'Étape 5/9 · Recherche d’impact',
      );
      await checkStageButton(
        view: BusinessObjectsEditorView(controller: controller),
        buttonKey: const ValueKey('spec-notions-help-btn-businessObjects'),
        expectedStageHeader: 'Étape 6/9 · Objets métiers',
      );
      await checkStageButton(
        view: ExampleMappingEditorView(controller: controller),
        buttonKey: const ValueKey('spec-notions-help-btn-exampleMapping'),
        expectedStageHeader: 'Étape 7/9 · Example Mapping',
      );
      await checkStageButton(
        view: BusinessRulesEditorView(controller: controller),
        buttonKey: const ValueKey('spec-notions-help-btn-businessRules'),
        expectedStageHeader: 'Étape 8/9 · Règles de gestion',
      );
      await checkStageButton(
        view: ReviewExportView(controller: controller),
        buttonKey: const ValueKey('spec-notions-help-btn-reviewExport'),
        expectedStageHeader: 'Étape 9/9 · Revue, Cohérence & Export',
      );
    },
  );

  testWidgets(
    'SpecForgeNotionsHelpDialog s’adapte en largeur étroite sans débordement',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(720, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SpecForgeNotionsHelpDialog(
              initialStage: SpecForgeStage.specifications,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Étape 3/9 · Cahier d’exigence'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
