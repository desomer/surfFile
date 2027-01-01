import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;
import 'package:super_spec_forge/super_spec_forge.dart';

final _at = DateTime.utc(2026, 6);

BusinessObjectSpec _object(String id, String name, {String? ref}) =>
    BusinessObjectSpec(
      id: id,
      name: 'Objet $name',
      technicalName: name,
      attributes: [
        BusinessAttribute(
          id: '$id-id',
          name: 'id',
          type: BusinessAttributeType.uuid,
          required: true,
          unique: true,
        ),
        if (ref != null)
          BusinessAttribute(
            id: '$id-ref',
            name: 'lien',
            type: BusinessAttributeType.reference,
            referenceObjectId: ref,
          ),
      ],
    );

BusinessRuleSpec _rule(
  String id,
  String code,
  String title,
  List<String> targets, {
  String parent = '',
}) => BusinessRuleSpec(
  id: id,
  code: code,
  title: title,
  parentRuleCode: parent,
  targetObjectIds: targets,
);

SpecForgeProject _project(
  String id,
  List<BusinessObjectSpec> objects,
  List<BusinessRuleSpec> rules,
) => SpecForgeProject(
  id: id,
  name: 'Projet $id',
  initialIdea: 'Idée',
  createdAt: _at,
  updatedAt: _at,
  businessObjects: objects,
  businessRules: rules,
);

FunctionalDomain _domain(DomainCatalog catalog, String id) =>
    catalog.domains.singleWhere((d) => d.id == id);

JsonNode _entry(DomainCatalog catalog, String domainId, String name) =>
    SpecDesignPromoter.findExistingEntry(
      _domain(catalog, domainId).contracts,
      name,
    )!;

DomainEntryKey _key(DomainCatalog catalog, String domainId, String name) =>
    (domainId: domainId, entryId: _entry(catalog, domainId, name).id);

DomainCatalog _promote(
  DomainCatalog catalog,
  SpecForgeProject project,
  String domainId,
) => SpecDesignPromoter.promote(
  project: project,
  catalog: catalog,
  now: _at,
  choices: [
    for (final object in project.businessObjects)
      ObjectPromotionChoice(
        objectId: object.id,
        domainId: domainId,
        contractType: 'model',
      ),
  ],
).updatedCatalog;

DomainCatalog _mark(
  DomainCatalog catalog,
  String domainId,
  String name,
  ContractStage stage,
) {
  final entry = _entry(catalog, domainId, name);
  return catalog.copyWith(
    domains: [
      for (final d in catalog.domains)
        d.id != domainId
            ? d
            : d.copyWith(
                contracts: d.contracts!.edit(
                  entry,
                  entry.type,
                  d.contracts!.details[entry.id]!.copyWith(
                    states: {stage: ContractStatus.done},
                  ),
                ),
              ),
    ],
  );
}

/// Ventes : Commande (livrée) → Client (codé), et Brouillon (ni l'un ni l'autre).
/// Support : Ticket (livré) et un Client homonyme (livré).
DomainCatalog _catalog() {
  var catalog = DomainCatalog(
    domains: [
      FunctionalDomain(id: 'sales', domainCode: 'sales', name: 'Ventes'),
      FunctionalDomain(id: 'support', domainCode: 'support', name: 'Support'),
    ],
  );
  catalog = _promote(
    catalog,
    _project(
      'a',
      [
        _object('o1', 'Commande', ref: 'o2'),
        _object('o2', 'Client'),
        _object('o3', 'Brouillon'),
      ],
      [
        _rule('r1', 'RG-001', 'Stock positif', ['o1', 'o2']),
        _rule('r3', 'RG-003', 'Nom du brouillon', ['o3']),
      ],
    ),
    'sales',
  );
  catalog = _promote(
    catalog,
    _project(
      'b',
      [_object('o1', 'Ticket'), _object('o2', 'Client')],
      [
        _rule('r1', 'RG-001', 'Ticket daté', ['o1']),
        _rule('r2', 'RG-002', 'Date passée', ['o1'], parent: 'RG-001'),
      ],
    ),
    'support',
  );
  catalog = _mark(catalog, 'sales', 'Commande', ContractStage.delivery);
  catalog = _mark(catalog, 'sales', 'Client', ContractStage.code);
  catalog = _mark(catalog, 'support', 'Ticket', ContractStage.delivery);
  return _mark(catalog, 'support', 'Client', ContractStage.delivery);
}

BusinessObjectSpec _named(SpecForgeProject project, String name) =>
    project.businessObjects.singleWhere((o) => o.technicalName == name);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DomainProjectBuilder', () {
    test('propose les objets avec l’état constaté dans le domaine', () {
      final states = {
        for (final s in DomainProjectBuilder.sourcesOf(_catalog()))
          '${s.domainName}.${s.technicalName}': s.stateReason,
      };
      expect(states, {
        'Ventes.Commande': 'Livré',
        'Ventes.Client': 'Présent dans le code',
        'Ventes.Brouillon': 'Ni codé ni livré',
        'Support.Ticket': 'Livré',
        'Support.Client': 'Livré',
      });
    });

    test('reprend les objets référencés et marque seul l’existant', () {
      final catalog = _catalog();
      final project = DomainProjectBuilder.build(
        catalog: catalog,
        selection: {
          _key(catalog, 'sales', 'Commande'),
          _key(catalog, 'sales', 'Brouillon'),
        },
        idea: 'Ajouter les retours',
      );
      final order = _named(project, 'Commande');
      final client = _named(project, 'Client');
      final draft = _named(project, 'Brouillon');
      expect(project.businessObjects, hasLength(3));
      expect(project.initialIdea, 'Ajouter les retours');

      final link = order.attributes.singleWhere((a) => a.name == 'lien');
      expect(link.type, BusinessAttributeType.reference);
      expect(link.referenceObjectId, client.id);

      final feature = project.activeFeature;
      ImplementationState of(String id) => feature.implementationStateOf(id);
      expect(of(order.id), ImplementationState.existing);
      expect(of(client.id), ImplementationState.existing);
      expect(of(draft.id), ImplementationState.toCreate);

      // La règle partagée par deux contrats n'est reprise qu'une fois.
      expect(project.businessRules.map((r) => r.code), ['RG-001', 'RG-003']);
      final shared = project.businessRules.first;
      expect(shared.targetObjectIds.toSet(), {order.id, client.id});
      expect(of(shared.id), ImplementationState.existing);
      expect(of(project.businessRules.last.id), ImplementationState.toCreate);
    });

    test('garde deux règles distinctes de même code et leur hiérarchie', () {
      final catalog = _catalog();
      final project = DomainProjectBuilder.build(
        catalog: catalog,
        selection: {
          _key(catalog, 'sales', 'Commande'),
          _key(catalog, 'support', 'Ticket'),
        },
      );
      final byTitle = {for (final r in project.businessRules) r.title: r};
      expect(byTitle, hasLength(3));
      expect({for (final r in byTitle.values) r.id}, hasLength(3));
      expect({for (final r in byTitle.values) r.code}, hasLength(3));
      final renamed = byTitle['Ticket daté']!;
      expect(renamed.code, isNot('RG-001'));
      expect(byTitle['Date passée']!.parentRuleCode, renamed.code);
      expect(renamed.targetObjectIds, [_named(project, 'Ticket').id]);
      expect(project.name, 'Évolution de Ventes, Support');
    });

    test('refuse une sélection vide ou des homonymes', () {
      final catalog = _catalog();
      expect(
        () => DomainProjectBuilder.build(catalog: catalog, selection: {}),
        throwsFormatException,
      );
      expect(
        () => DomainProjectBuilder.build(
          catalog: catalog,
          selection: {
            _key(catalog, 'sales', 'Commande'),
            _key(catalog, 'support', 'Client'),
          },
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Client'),
          ),
        ),
      );
    });

    test('boucle le cycle : seul l’objet modifié retourne au domaine', () {
      final catalog = _catalog();
      var project = DomainProjectBuilder.build(
        catalog: catalog,
        selection: {_key(catalog, 'sales', 'Commande')},
      );
      List<String> toPromote() => [
        for (final group in SpecDesignPromoter.unpromotedObjectsByFeature(
          project: project,
          catalog: catalog,
        ))
          for (final object in group.objects) object.technicalName,
      ];
      expect(toPromote(), isEmpty);

      final order = _named(project, 'Commande');
      project = project.copyWith(
        businessObjects: [
          for (final o in project.businessObjects)
            o.id != order.id
                ? o
                : o.copyWith(
                    attributes: [
                      ...o.attributes,
                      BusinessAttribute(id: 'new', name: 'motifRetour'),
                    ],
                  ),
        ],
      );
      expect(toPromote(), ['Commande']);

      final after = _promote(catalog, project, 'sales');
      final contracts = _domain(after, 'sales').contracts!;
      final entry = _entry(after, 'sales', 'Commande');
      expect(entry.id, _entry(catalog, 'sales', 'Commande').id);
      final attributes = contracts.objectFor(entry).attributes;
      expect(attributes.map((a) => a.name), ['id', 'lien', 'motifRetour']);
      final link = attributes.singleWhere((a) => a.name == 'lien');
      expect(link.type, BusinessAttributeType.reference);
      expect(link.referenceObjectId, _entry(after, 'sales', 'Client').id);
      expect(contracts.businessRulesFor(entry).map((r) => r.code), ['RG-001']);
    });
  });

  group('Héritage', () {
    /// Ventes : Vip → Client → Personne, chacun avec ses attributs propres.
    DomainCatalog inherited() {
      var catalog = _promote(
        DomainCatalog(
          domains: [
            FunctionalDomain(id: 'sales', domainCode: 'sales', name: 'Ventes'),
          ],
        ),
        _project('a', [
          for (final name in ['Vip', 'Client', 'Personne'])
            _object('o-$name', name),
        ], const []),
        'sales',
      );
      for (final (child, parent) in [
        ('Vip', 'Client'),
        ('Client', 'Personne'),
      ]) {
        final entry = _entry(catalog, 'sales', child);
        final contracts = _domain(catalog, 'sales').contracts!;
        catalog = catalog.copyWith(
          domains: [
            _domain(catalog, 'sales').copyWith(
              contracts: contracts.withModel(
                entry.id,
                object: contracts.objectFor(entry).copyWith(
                  extendsObjectId: _entry(catalog, 'sales', parent).id,
                ),
              ),
            ),
          ],
        );
      }
      return catalog;
    }

    String? parentOf(DomainCatalog catalog, String name) {
      final contracts = _domain(catalog, 'sales').contracts!;
      return contracts.parentEntryOf(_entry(catalog, 'sales', name))?.name;
    }

    SpecForgeProject edited(SpecForgeProject project, {bool forget = false}) =>
        project.copyWith(
          businessObjects: [
            for (final o in project.businessObjects)
              o.technicalName != 'Vip'
                  ? o
                  : o.copyWith(
                      clearExtendsObjectId: forget,
                      attributes: [
                        ...o.attributes,
                        BusinessAttribute(id: 'new', name: 'remise'),
                      ],
                    ),
          ],
        );

    test('reprend toute la lignée et la conserve à la promotion', () {
      final catalog = inherited();
      final project = DomainProjectBuilder.build(
        catalog: catalog,
        selection: {_key(catalog, 'sales', 'Vip')},
      );
      expect(project.businessObjects, hasLength(3));
      final client = _named(project, 'Client');
      expect(_named(project, 'Vip').extendsObjectId, client.id);
      expect(client.extendsObjectId, _named(project, 'Personne').id);

      // Y compris pour un objet qui a perdu son parent (ancien projet).
      for (final forget in [false, true]) {
        final after = _promote(
          catalog,
          edited(project, forget: forget),
          'sales',
        );
        expect(parentOf(after, 'Vip'), 'Client', reason: 'oubli : $forget');
        expect(parentOf(after, 'Client'), 'Personne');
        final again = SpecDesignDriftAnalyzer.analyzeDomain(
          project: edited(project, forget: forget),
          domain: _domain(after, 'sales'),
          catalog: after,
        );
        expect(again.contractDrifts.where((d) => d.hasDrift), isEmpty);
      }
    });

    test('un changement de parent dans le projet atteint le domaine', () {
      final catalog = inherited();
      final project = DomainProjectBuilder.build(
        catalog: catalog,
        selection: {_key(catalog, 'sales', 'Vip')},
      );
      final person = _named(project, 'Personne').id;
      final moved = project.copyWith(
        businessObjects: [
          for (final o in project.businessObjects)
            o.technicalName == 'Vip' ? o.copyWith(extendsObjectId: person) : o,
        ],
      );
      expect(parentOf(_promote(catalog, moved, 'sales'), 'Vip'), 'Personne');
    });

    test('importer un seul objet reprend ses parents, sans doublon', () {
      final catalog = inherited();
      FeatureObjectSyncResult import(
        SpecForgeProject project,
        List<String> names,
      ) => FeatureObjectSyncEngine.executeSync(
        project: project,
        catalog: catalog,
        choices: [
          for (final name in names)
            FeatureObjectSyncChoice(
              sourceObjectKey: _entry(catalog, 'sales', name).id,
              sourceKind: ObjectSyncSourceKind.designDomain,
              sourceDomainId: 'sales',
            ),
        ],
      );
      for (final names in [
        ['Vip'],
        ['Vip', 'Client'],
        ['Personne', 'Vip'],
      ]) {
        final result = import(_project('b', const [], const []), names);
        final project = result.updatedProject;
        expect(
          project.businessObjects.map((o) => o.technicalName).toSet(),
          {'Vip', 'Client', 'Personne'},
        );
        expect(project.businessObjects, hasLength(3));
        expect(
          _named(project, 'Vip').extendsObjectId,
          _named(project, 'Client').id,
        );
        // Un parent déjà présent n'est pas touché.
        expect(import(project, ['Vip']).hasChanges, isFalse);
      }
    });

    test('une réécriture par l’IA conserve le parent', () {
      final catalog = inherited();
      final project = DomainProjectBuilder.build(
        catalog: catalog,
        selection: {_key(catalog, 'sales', 'Vip')},
      );
      final vip = _named(project, 'Vip');
      final result = SpecPatchApplier.apply(
        project,
        {
          'businessObjects': [
            {...vip.toJson(), 'name': 'Client VIP'}..remove('extendsObjectId'),
          ],
        },
      );
      final after = _named(result.project, 'Vip');
      expect(after.name, 'Client VIP');
      expect(after.extendsObjectId, vip.extendsObjectId);
    });
  });

  group('Création', () {
    late Directory root;
    late SpecForgeController controller;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      root = Directory.systemTemp.createTempSync('domain_project_');
      controller = SpecForgeController(
        store: SpecProjectStore(root),
        domainCatalogStore: DomainCatalogStore(root),
      );
    });
    tearDown(() {
      controller.dispose();
      try {
        root.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows peut encore tenir l'index de recherche ouvert.
      }
    });

    test('le projet relu du disque garde l’existant, domaine intact', () async {
      final catalog = _catalog();
      await controller.updateDomainCatalog(catalog);
      final before = controller.domainCatalog;
      await controller.createProjectFromDomains(
        selection: {_key(catalog, 'sales', 'Commande')},
        name: 'Retours',
      );
      final created = controller.project!;
      expect(controller.domainCatalog, same(before));
      final loaded = (await SpecProjectStore(root).loadProject(created.id))!;
      expect(loaded.name, 'Retours');
      expect(loaded.implementationStates, created.implementationStates);
      expect(loaded.implementationStates, hasLength(3));
      expect(loaded.businessObjects, created.businessObjects);
      expect(loaded.objectSyncBaselines, created.objectSyncBaselines);
    });

    testWidgets('depuis la page des projets', (tester) async {
      Finder key(String value) => find.byKey(ValueKey(value));
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdeaLauncherView(
              controller: controller,
              onProjectActivated: () => opened = true,
            ),
          ),
        ),
      );
      bool enabled(String value) =>
          tester.widget<ButtonStyleButton>(key(value)).enabled;
      expect(enabled('idea-launcher-from-domains-btn'), isFalse);

      final catalog = _catalog();
      await tester.runAsync(() => controller.updateDomainCatalog(catalog));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('idea-launcher-from-domains-btn'));
      await tester.tap(key('idea-launcher-from-domains-btn'));
      await tester.pumpAndSettle();
      Future<void> tap(String value) async {
        await tester.ensureVisible(key(value));
        await tester.pumpAndSettle();
        await tester.tap(key(value));
        await tester.pumpAndSettle();
      }

      expect(enabled('project-from-domains-next'), isFalse);

      // Tout l'existant de Ventes, sans le brouillon.
      await tap('project-from-domains-check-sales');
      expect(find.text('2 objets, dont 2 existants'), findsOneWidget);

      // L'homonyme de Support bloque la suite.
      await tap('project-from-domains-check-support');
      expect(key('project-from-domains-error'), findsOneWidget);
      expect(enabled('project-from-domains-next'), isFalse);
      await tap('project-from-domains-check-support');

      // Client, retiré seul, reste entraîné par Commande.
      final client =
          'project-from-domains-entry-sales-'
          '${_entry(catalog, 'sales', 'Client').id}';
      await tap(client);
      expect(find.text('2 objets, dont 2 existants'), findsOneWidget);
      expect(
        find.descendant(
          of: key(client),
          matching: find.text('Requis par Objet Commande'),
        ),
        findsOneWidget,
      );
      await tap(client);
      expect(find.text('2 objets, dont 2 existants'), findsOneWidget);

      // La recherche et le filtre réduisent la liste, pas la sélection.
      await tester.enterText(key('project-from-domains-search'), 'ticket');
      await tester.pumpAndSettle();
      expect(key(client), findsNothing);
      await tester.enterText(key('project-from-domains-search'), '');
      await tap('project-from-domains-only-existing');
      expect(
        key(
          'project-from-domains-entry-sales-'
          '${_entry(catalog, 'sales', 'Brouillon').id}',
        ),
        findsNothing,
      );
      expect(find.text('2 objets, dont 2 existants'), findsOneWidget);

      await tap('project-from-domains-next');
      await tester.tap(find.text('Simplifier un parcours'));
      await tester.pumpAndSettle();
      expect(find.text('Simplifier le parcours de '), findsOneWidget);
      await tester.enterText(
        key('project-from-domains-idea'),
        'Gérer les retours',
      );
      await tester.enterText(key('project-from-domains-name'), 'Retours');
      await tap('project-from-domains-next');
      expect(
        tester.widget<Text>(key('project-from-domains-review-name')).data,
        'Retours',
      );
      expect(find.text('Gérer les retours'), findsOneWidget);
      expect(find.text('règles de gestion'), findsOneWidget);

      // Revenir en arrière conserve la saisie.
      await tap('project-from-domains-step-heritage');
      expect(find.text('2 objets, dont 2 existants'), findsOneWidget);
      await tap('project-from-domains-step-review');

      await tester.tap(key('project-from-domains-create'));
      for (var i = 0; i < 400 && !opened; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      expect(opened, isTrue);
      await tester.pumpAndSettle();
      expect(key('project-from-domains-dialog'), findsNothing);
      expect(controller.project!.businessObjects, hasLength(2));
      expect(controller.project!.name, 'Retours');
    });
  });
}
