import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

const _existing = ImplementationState.existing;
const _toModify = ImplementationState.toModify;
const _toCreate = ImplementationState.toCreate;

final _project = SpecForgeProject(
  id: 'proj',
  name: 'Ventes',
  initialIdea: 'Idée',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  cahierDesCharges: SpecCahierDesCharges(
    functionalRequirements: [
      FunctionalRequirement(id: 'e1', code: 'EXF-001', title: 'Commander'),
    ],
  ),
  businessObjects: [
    BusinessObjectSpec(id: 'o1', name: 'Commande', technicalName: 'Commande'),
    BusinessObjectSpec(id: 'o2', name: 'Neuf', technicalName: 'Neuf'),
  ],
  businessRules: [
    BusinessRuleSpec(id: 'r1', code: 'RG-001', title: 'Commande non vide'),
  ],
  uxSpec: UxForgeSpec(
    screens: [
      UxScreenSpec(
        id: 's1',
        code: 'SCR-001',
        name: 'Commandes',
        requirementIds: const ['e1'],
      ),
    ],
  ),
).copyWith(
  implementationStates: const {
    'e1': _existing,
    'o1': _existing,
    'r1': _existing,
    's1': _existing,
  },
);

SpecForgeProject _describe(SpecForgeProject project, String id, String text) =>
    project.copyWith(
      businessObjects: [
        for (final o in project.businessObjects)
          o.id == id ? o.copyWith(description: text) : o,
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ImplementationState stateOf(SpecForgeProject project, String id) =>
      project.implementationStateOf(id);

  test('chaque nature d’élément suit son contenu, aller et retour', () {
    final edited = _project.copyWith(
      cahierDesCharges: _project.cahierDesCharges.copyWith(
        functionalRequirements: [
          _project.cahierDesCharges.functionalRequirements.single.copyWith(
            description: 'Nouveau',
          ),
        ],
      ),
      businessObjects: _describe(_project, 'o1', 'Nouveau').businessObjects,
      businessRules: [
        _project.businessRules.single.copyWith(condition: 'vide'),
      ],
      uxSpec: _project.uxSpec.copyWith(
        screens: [_project.uxSpec.screens.single.copyWith(purpose: 'Nouveau')],
      ),
    );
    final tracked = ExistingChangeTracker.track(_project, edited);
    for (final id in ['e1', 'o1', 'r1', 's1']) {
      expect(stateOf(tracked, id), _toModify, reason: id);
    }
    final reverted = ExistingChangeTracker.track(
      tracked,
      tracked.copyWith(
        cahierDesCharges: _project.cahierDesCharges,
        businessObjects: _project.businessObjects,
        businessRules: _project.businessRules,
        uxSpec: _project.uxSpec,
      ),
    );
    for (final id in ['e1', 'o1', 'r1', 's1']) {
      expect(stateOf(reverted, id), _existing, reason: id);
    }
  });

  test('ni un code, ni un élément à créer, ni un ajout ne déclenchent rien', () {
    final next = _describe(_project, 'o2', 'Précisé').copyWith(
      businessRules: [
        _project.businessRules.single.copyWith(code: 'RG-042'),
        BusinessRuleSpec(id: 'r2', code: 'RG-002', title: 'Nouvelle'),
      ],
    );
    final tracked = ExistingChangeTracker.track(_project, next);
    expect(tracked, same(next));
    expect(stateOf(tracked, 'o2'), _toCreate);
  });

  test('une version préparée avant le suivi donne le même résultat', () {
    final raw = _describe(_project, 'o1', 'Nouveau');
    final shown = ExistingChangeTracker.track(_project, raw);
    expect(ExistingChangeTracker.track(shown, raw), shown);
    // L'IA enchaîne plusieurs écritures depuis sa propre copie.
    final later = ExistingChangeTracker.track(
      shown,
      raw.copyWith(name: 'Renommé'),
    );
    expect(stateOf(later, 'o1'), _toModify);
  });

  test('l’état choisi à la main l’emporte et devient la référence', () {
    SpecForgeProject choose(SpecForgeProject p, ImplementationState state) =>
        ExistingChangeTracker.track(
          p,
          p.copyWith(
            implementationStates: {...p.implementationStates, 'o1': state},
          ),
        );
    final edited = ExistingChangeTracker.track(
      _project,
      _describe(_project, 'o1', 'Nouveau'),
    );
    // « Existant » : suivi à partir du contenu du moment.
    final kept = choose(edited, _existing);
    expect(stateOf(kept, 'o1'), _existing);
    final again = ExistingChangeTracker.track(
      kept,
      _describe(kept, 'o1', 'Encore'),
    );
    expect(stateOf(again, 'o1'), _toModify);
    expect(
      stateOf(
        ExistingChangeTracker.track(again, _describe(again, 'o1', 'Nouveau')),
        'o1',
      ),
      _existing,
    );
    // « À créer » : plus suivi, même si le contenu d'origine revient.
    final declared = choose(edited, _toCreate);
    final reverted = ExistingChangeTracker.track(
      declared,
      _describe(declared, 'o1', ''),
    );
    expect(stateOf(reverted, 'o1'), _toCreate);
  });

  group('Application', () {
    late Directory root;
    late SpecForgeController controller;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      root = Directory.systemTemp.createTempSync('existing_change_');
      controller = SpecForgeController(
        store: SpecProjectStore(root),
        domainCatalogStore: DomainCatalogStore(root),
      );
      await controller.store.saveProject(_project);
      await controller.openProject(_project.id);
    });
    tearDown(() {
      controller.dispose();
      try {
        root.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows peut encore tenir l'index de recherche ouvert.
      }
    });
    SpecForgeProject project() => controller.project!;
    Future<SpecForgeProject> reload() async =>
        (await SpecProjectStore(root).loadProject(_project.id))!;

    test('sauvegarde, relecture, annulation et rétablissement', () async {
      await controller.updateProject(_describe(project(), 'o1', 'Nouveau'));
      expect(stateOf(project(), 'o1'), _toModify);
      expect(stateOf(project(), 'r1'), _existing);
      expect(stateOf(await reload(), 'o1'), _toModify);

      await controller.undo();
      expect(stateOf(project(), 'o1'), _existing);
      expect(stateOf(await reload(), 'o1'), _existing);
      await controller.redo();
      expect(stateOf(project(), 'o1'), _toModify);

      // Après redémarrage, le contenu d'origine est toujours reconnu.
      final other = SpecForgeController(
        store: SpecProjectStore(root),
        domainCatalogStore: DomainCatalogStore(root),
      );
      addTearDown(other.dispose);
      await other.openProject(_project.id);
      await other.updateProject(_describe(other.project!, 'o1', ''));
      expect(stateOf(other.project!, 'o1'), _existing);
    });

    test('choisir « Existant » sur un élément modifié est respecté', () async {
      await controller.updateProject(_describe(project(), 'o1', 'Nouveau'));
      await controller.setImplementationState(['o1'], _existing);
      expect(stateOf(project(), 'o1'), _existing);
      expect(stateOf(await reload(), 'o1'), _existing);
      await controller.setImplementationState(['o1'], _toCreate);
      expect(stateOf(await reload(), 'o1'), _toCreate);
    });

    test('un nouvel audit du code ne crée pas de travail', () async {
      await controller.importReverseSpecProject(
        _describe(project(), 'o1', 'Constaté dans le code'),
      );
      expect(stateOf(project(), 'o1'), _existing);
      expect(stateOf(await reload(), 'o1'), _existing);
    });

    test('un écran ou une règle modifiés comptent dans le chiffrage', () async {
      await controller.updateProject(
        project().copyWith(
          uxSpec: project().uxSpec.copyWith(
            screens: [
              project().uxSpec.screens.single.copyWith(purpose: 'Nouveau'),
            ],
          ),
          businessRules: [
            project().businessRules.single.copyWith(effect: 'Refuser'),
          ],
        ),
      );
      // Son exigence, elle, n'a pas bougé.
      expect(
        CostImplementationScope.stateOfScreen(
          project(),
          project().uxSpec.screens.single,
        ),
        _toModify,
      );
      expect(
        CostImplementationScope.stateOfQaFeature(
          project(),
          GherkinFeatureSpec(
            id: 'f',
            title: 'F',
            scenarios: [
              GherkinScenarioSpec(
                id: 'sc',
                title: 'S',
                requirementIds: const ['e1'],
                businessRuleIds: const ['RG-001'],
              ),
            ],
          ),
        ),
        _toModify,
      );
    });

    test('reprendre la version du domaine rétablit « Existant »', () async {
      var catalog = SpecDesignPromoter.promote(
        project: _project,
        catalog: DomainCatalog(
          domains: [FunctionalDomain(id: 'd', domainCode: 'sales', name: 'Ventes')],
        ),
        choices: const [
          ObjectPromotionChoice(
            objectId: 'o1',
            domainId: 'd',
            contractType: 'model',
          ),
        ],
      ).updatedCatalog;
      var domain = catalog.domains.single;
      final entry = domain.contracts!.groups
          .expand((g) => g.children)
          .single;
      domain = domain.copyWith(
        contracts: domain.contracts!.edit(
          entry,
          'model',
          domain.contracts!.details[entry.id]!.copyWith(
            states: {ContractStage.delivery: ContractStatus.done},
          ),
        ),
      );
      catalog = catalog.copyWith(domains: [domain]);
      await controller.updateDomainCatalog(catalog);
      await controller.createProjectFromDomains(
        selection: {(domainId: 'd', entryId: entry.id)},
      );
      final id = project().businessObjects.single.id;
      // Une modification sans rapport laisse l'existant tranquille.
      await controller.updateProject(project().copyWith(name: 'Autre'));
      expect(stateOf(project(), id), _existing);
      await controller.updateProject(_describe(project(), id, 'Local'));
      expect(stateOf(project(), id), _toModify);

      await controller.updateDomainCatalog(
        catalog.copyWith(
          domains: [
            domain.copyWith(
              contracts: domain.contracts!.withModel(
                entry.id,
                object: domain.contracts!
                    .objectFor(entry)
                    .copyWith(description: 'Domaine v2'),
              ),
            ),
          ],
        ),
      );
      await controller.syncBusinessObjectsIntoActiveFeature([
        FeatureObjectSyncChoice(
          sourceObjectKey: entry.id,
          sourceKind: ObjectSyncSourceKind.designDomain,
          sourceDomainId: 'd',
          resolution: FeatureObjectSyncResolution.overwriteFromSource,
        ),
      ]);
      expect(project().businessObjects.single.description, 'Domaine v2');
      expect(stateOf(project(), id), _existing);
    });

    testWidgets('l’état d’une règle se voit et se change', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessRulesEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final chip = find.byKey(const ValueKey('spec-state-r1'));
      expect(
        find.descendant(of: chip, matching: find.text('Existant')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
