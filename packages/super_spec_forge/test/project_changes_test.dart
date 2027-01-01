import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

BusinessAttribute _attribute(
  String id,
  String name, [
  BusinessAttributeType type = BusinessAttributeType.string,
]) => BusinessAttribute(id: id, name: name, type: type);

final _before = SpecForgeProject(
  id: 'proj',
  name: 'Ventes',
  initialIdea: 'Idée',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  vision: SpecVision(
    personas: [
      SpecPersona(id: 'p1', name: 'Vendeur'),
      SpecPersona(id: 'p2', name: 'Client'),
    ],
  ),
  cahierDesCharges: SpecCahierDesCharges(
    functionalRequirements: [
      FunctionalRequirement(
        id: 'e1',
        code: 'EXF-001',
        title: 'Commander',
        actorIds: const ['p1'],
      ),
    ],
  ),
  businessObjects: [
    BusinessObjectSpec(
      id: 'o1',
      name: 'Commande',
      technicalName: 'Commande',
      attributes: [
        _attribute('a1', 'numero'),
        _attribute('a2', 'total'),
        _attribute('a3', 'note'),
      ],
    ),
  ],
  businessRules: [
    BusinessRuleSpec(
      id: 'r1',
      code: 'RG-001',
      title: 'Commande non vide',
      condition: 'aucune ligne',
    ),
  ],
  uxSpec: UxForgeSpec(
    screens: [UxScreenSpec(id: 's1', code: 'SCR-001', name: 'Commandes')],
  ),
).copyWith(
  implementationStates: const {
    'e1': ImplementationState.existing,
    'o1': ImplementationState.existing,
    'r1': ImplementationState.existing,
    's1': ImplementationState.existing,
  },
);

/// Objet et exigence modifiés, objet ajouté, règle et écran intacts.
SpecForgeProject _edit(SpecForgeProject project) => project.copyWith(
  cahierDesCharges: project.cahierDesCharges.copyWith(
    functionalRequirements: [
      project.cahierDesCharges.functionalRequirements.single.copyWith(
        actorIds: const ['p1', 'p2'],
      ),
    ],
  ),
  businessObjects: [
    project.businessObjects.first.copyWith(
      attributes: [
        _attribute('a1', 'reference'),
        _attribute('a2', 'total', BusinessAttributeType.number),
        _attribute('a4', 'motifRetour'),
      ],
    ),
    BusinessObjectSpec(id: 'o2', name: 'Retour', technicalName: 'Retour'),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<ProjectChange> analyze() => ProjectChangeAnalyzer.analyze(
    ExistingChangeTracker.track(_before, _edit(_before)),
  );

  test('décrit chaque modification avec des noms lisibles', () {
    final changes = {for (final c in analyze()) c.id: c};
    expect(changes['r1']!.state, ImplementationState.existing);
    expect(changes['o2']!.state, ImplementationState.toCreate);
    expect(changes['e1']!.fields, [
      (label: 'Acteurs', before: 'Vendeur', after: 'Vendeur\nClient'),
    ]);
    final object = changes['o1']!;
    expect(object.state, ImplementationState.toModify);
    final string = BusinessAttributeType.string.label;
    expect(object.fields, [
      (
        label: 'Attribut « reference » · Nom',
        before: 'numero',
        after: 'reference',
      ),
      (
        label: 'Attribut « total » · Type',
        before: string,
        after: BusinessAttributeType.number.label,
      ),
      (label: 'Attribut « motifRetour »', before: '', after: string),
      (label: 'Attribut « note »', before: string, after: ''),
    ]);
  });

  test('un élément déclaré à modifier à la main n’a pas de détail', () {
    final change = ProjectChangeAnalyzer.analyze(
      _before.copyWith(
        implementationStates: const {'r1': ImplementationState.toModify},
      ),
    ).singleWhere((c) => c.id == 'r1');
    expect(change.state, ImplementationState.toModify);
    expect(change.fields, isEmpty);
  });

  test('le résumé Markdown ne détaille que ce qui change', () {
    final text = ProjectChangeAnalyzer.toMarkdown('Ventes', analyze());
    expect(text, contains('## À modifier (2)'));
    expect(text, contains('## À créer (1)'));
    expect(text, contains('  - Acteurs : Vendeur → Vendeur / Client'));
    expect(text, contains('2 élément(s) existant(s) inchangé(s).'));
    expect(text, isNot(contains('RG-001')));
  });

  testWidgets('la page s’ouvre du menu, se filtre et mène à l’élément', (
    tester,
  ) async {
    Finder key(String value) => find.byKey(ValueKey(value));
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    late SpecForgeController controller;
    await tester.runAsync(() async {
      final root = Directory.systemTemp.createTempSync('project_changes_');
      controller = SpecForgeController(
        store: SpecProjectStore(root),
        domainCatalogStore: DomainCatalogStore(root),
      );
      await controller.store.saveProject(_before);
      await controller.openProject(_before.id);
      await controller.updateProject(_edit(controller.project!));
    });
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      SuperSpecForgeApp(
        controller: controller,
        restoreLastProject: false,
        persistPrism: false,
        persistPageVisibility: false,
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(key('nav-section-evaluate'));
    await tap(key('nav-link-project_changes'));
    expect(
      find.text('1 ajout, 2 modifications, 2 éléments inchangés'),
      findsOneWidget,
    );
    final feature = controller.project!.activeFeatureId;
    expect(key('project-change-$feature-r1'), findsNothing);

    await tap(find.text('Commande'));
    expect(find.text('Attribut « motifRetour »'), findsOneWidget);
    expect(find.text('Avant'), findsNWidgets(4));

    await tap(key('project-changes-existing'));
    expect(key('project-change-$feature-r1'), findsOneWidget);
    expect(key('project-change-$feature-o1'), findsNothing);
    await tap(key('project-changes-all'));

    await tap(key('project-changes-copy'));
    expect(copied, contains('Commande'));

    await tester.tap(find.byTooltip('Ouvrir Commande'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    await tester.pumpAndSettle();
    expect(controller.project!.currentStage, SpecForgeStage.businessObjects);
    expect(controller.focusedObjectId, 'o1');
    expect(key('project-changes-view'), findsNothing);
  });
}
