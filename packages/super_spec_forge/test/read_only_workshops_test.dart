import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

EventStormDocument _document() => EventStormDocument(
  id: 'es1',
  meta: const EventStormMeta(
    domain: 'Ventes',
    boundedContext: 'Commandes',
    date: '2026-12-31',
  ),
  catalog: EventStormCatalog(
    actors: const [
      EventStormCatalogItem(
        id: 'ACT-CLIENT',
        name: 'Client',
        type: EventStormActorType.human,
      ),
    ],
  ),
  flow: [
    EventStormStep(
      step: 1,
      actor: 'ACT-CLIENT',
      command: EventStormCommand(name: 'Passer commande'),
      domainEvent: EventStormDomainEvent(id: 'EVT-1', name: 'Passée'),
      policy: const EventStormPolicy(
        name: 'Vérifier le stock',
        rule: 'Quand la commande est passée',
      ),
      hotspots: [EventStormHotspot(id: 'HS-1', question: 'Qui valide ?')],
    ),
    EventStormStep(
      step: 2,
      actor: 'ACT-CLIENT',
      command: EventStormCommand(name: 'Payer'),
      domainEvent: EventStormDomainEvent(id: 'EVT-2', name: 'Payée'),
    ),
  ],
);

void main() {
  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    dir = await Directory.systemTemp.createTemp('ssf_read_only_');
  });
  tearDown(() async {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // Sous Windows, un fichier peut rester ouvert à la fin du test.
    }
  });

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> show(
    WidgetTester tester,
    Widget Function(SpecForgeController controller) view, {
    required bool readOnly,
  }) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late final SpecForgeController controller;
    await tester.runAsync(() async {
      controller = SpecForgeController(
        store: SpecProjectStore(dir),
        enableAutoSearchIndex: false,
      );
      final project = SpecForgeProject(
        id: 'p',
        name: 'Ventes',
        initialIdea: 'Idée',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        businessObjects: [
          BusinessObjectSpec(id: 'o1', name: 'Vente', technicalName: 'Sale'),
        ],
        eventStorming: EventStormingSpec(documents: [_document()]),
        exampleMappings: [
          ExampleMapStory(
            id: 's1',
            code: 'EM-001',
            title: 'Vendre',
            targetObjectId: 'o1',
            questions: const [ExampleMapQuestion(id: 'q1', question: 'Qui ?')],
            rules: [
              ExampleMapRule(
                id: 'r1',
                title: 'Stock positif',
                examples: [
                  ExampleMapExample(id: 'e1', title: 'Stock suffisant'),
                ],
              ),
            ],
          ),
        ],
      );
      await controller.store.saveProject(project);
      await controller.openProject('p');
    });
    addTearDown(controller.dispose);
    final content = view(controller);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: readOnly ? ReadOnlyPrismScope(child: content) : content,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectNoEditing() {
    for (final icon in [
      Icons.edit_outlined,
      Icons.edit_note_rounded,
      Icons.delete_outline,
      Icons.delete_outline_rounded,
      Icons.add_rounded,
      Icons.gavel_rounded,
      Icons.done_rounded,
      Icons.replay_rounded,
      Icons.chevron_right_rounded,
      Icons.auto_awesome_outlined,
      Icons.upload_file_outlined,
      Icons.playlist_add_check_rounded,
      Icons.auto_fix_high_outlined,
    ]) {
      expect(find.byIcon(icon), findsNothing, reason: '$icon');
    }
  }

  for (final readOnly in [false, true]) {
    final mode = readOnly ? 'lecture seule' : 'édition';

    testWidgets('Example Mapping en $mode', (tester) async {
      await show(
        tester,
        (c) => ExampleMappingEditorView(controller: c),
        readOnly: readOnly,
      );
      // Le contenu reste lisible dans les deux cas.
      expect(find.text('Stock suffisant'), findsOneWidget);
      expect(find.text('Qui ?'), findsOneWidget);
      if (readOnly) {
        expectNoEditing();
      } else {
        for (final id in [
          'spec-em-add-story-btn',
          'spec-em-enrich-object-btn',
          'spec-em-add-rule-btn',
          'spec-em-add-example-r1',
          'spec-em-promote-rule-r1',
          'spec-em-toggle-question-q1',
        ]) {
          expect(key(id), findsOneWidget, reason: id);
        }
      }
    });

    testWidgets('Event Storming en $mode, tous onglets', (tester) async {
      await show(
        tester,
        (c) => EventStormingEditorView(controller: c),
        readOnly: readOnly,
      );
      final matcher = readOnly ? findsNothing : findsOneWidget;
      expect(find.text('Passer commande'), findsWidgets);
      expect(key('spec-es-add-step-btn'), matcher);
      expect(key('spec-es-hotspot-resolve-HS-1'), matcher);
      if (readOnly) expectNoEditing();

      await tester.tap(find.textContaining('Catalogue ('));
      await tester.pumpAndSettle();
      expect(key('spec-es-cat-add-actor'), matcher);
      if (readOnly) expectNoEditing();

      await tester.tap(find.textContaining('YAML (.es.yaml)'));
      await tester.pumpAndSettle();
      expect(find.text('Copier YAML'), findsOneWidget);
      expect(key('spec-es-edit-yaml-btn'), matcher);
      if (readOnly) expectNoEditing();

      // La frise maximisée s'ouvre dans une autre route : même règle.
      await tester.tap(key('spec-es-maximize-timeline-btn'));
      await tester.pumpAndSettle();
      expect(key('spec-es-max-help-btn'), findsOneWidget);
      expect(key('spec-es-max-add-step-btn'), matcher);
      if (readOnly) expectNoEditing();
    });
  }
}
