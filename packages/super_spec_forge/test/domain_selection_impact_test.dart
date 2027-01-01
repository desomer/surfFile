import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

BusinessObjectSpec _object(String id, String name, {String? ref}) =>
    BusinessObjectSpec(
      id: id,
      name: name,
      technicalName: name,
      attributes: [
        BusinessAttribute(id: '$id-id', name: 'id'),
        if (ref != null)
          BusinessAttribute(
            id: '$id-ref',
            name: 'lien',
            type: BusinessAttributeType.reference,
            referenceObjectId: ref,
          ),
      ],
    );

SpecForgeProject _project(
  String id,
  List<BusinessObjectSpec> objects, {
  Map<String, ImplementationState> states = const {},
}) => SpecForgeProject(
  id: id,
  name: 'Projet $id',
  initialIdea: 'Idée',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  businessObjects: objects,
).copyWith(implementationStates: states);

/// Ventes : Commande, Facture (→ Commande) et Client, avec un cas d'usage et
/// deux routes dont une seule concerne Commande.
DomainCatalog _catalog() {
  final source = _project('source', [
    _object('o1', 'Commande'),
    _object('o2', 'Facture', ref: 'o1'),
    _object('o3', 'Client'),
  ]);
  final catalog = SpecDesignPromoter.promote(
    project: source,
    catalog: DomainCatalog(
      domains: [
        FunctionalDomain(id: 'sales', domainCode: 'sales', name: 'Ventes'),
      ],
    ),
    choices: [
      for (final object in source.businessObjects)
        ObjectPromotionChoice(
          objectId: object.id,
          domainId: 'sales',
          contractType: 'model',
        ),
    ],
  ).updatedCatalog;
  var inbound = DomainInboundEndpoints.parse(
    'rest:\n  POST /commandes:\n  GET /meteo:\n',
  );
  final route = inbound.roots.single.children.first;
  inbound = inbound.withDetails(
    route.id,
    (inbound.details[route.id] ?? EndpointDetails()).copyWith(
      linkedUseCaseIds: const ['uc1'],
    ),
  );
  return catalog.copyWith(
    domains: [
      catalog.domains.single.copyWith(
        inboundEndpoints: inbound,
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: [
            ApplicationUseCaseSpec(
              id: 'uc1',
              code: 'UC-001',
              name: 'PasserCommande',
              targetAggregate: 'Commande',
            ),
            ApplicationUseCaseSpec(
              id: 'uc2',
              code: 'UC-002',
              name: 'InscrireClient',
              targetAggregate: 'Client',
            ),
          ],
        ),
      ),
    ],
  );
}

DomainEntryKey _key(DomainCatalog catalog, String name) => (
  domainId: 'sales',
  entryId: SpecDesignPromoter.findExistingEntry(
    catalog.domains.single.contracts,
    name,
  )!.id,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('trouve cas d’usage, routes et objets dépendants', () {
    final catalog = _catalog();
    final impact = DomainSelectionImpact.of(catalog, {
      _key(catalog, 'Commande'),
    });
    expect(impact.useCases.map((u) => u.name), ['PasserCommande']);
    expect(impact.endpoints.map((e) => e.name), ['POST /commandes']);
    expect(impact.objects.map((o) => o.name), ['Facture']);
    // Un objet lui-même repris n'est plus un dépendant oublié.
    final both = DomainSelectionImpact.of(catalog, {
      _key(catalog, 'Commande'),
      _key(catalog, 'Facture'),
    });
    expect(both.objects, isEmpty);
  });

  test('ne retient que les features ouvertes qui changent ces objets', () {
    final catalog = _catalog();
    final selection = {_key(catalog, 'Commande')};
    final order = _object('x', 'Commande');
    final elsewhere = _project('ailleurs', [order]);
    final found = DomainSelectionImpact.concurrentFeatures(catalog, selection, [
      _project('cree', [order]),
      _project(
        'modifie',
        [order],
        states: const {'x': ImplementationState.toModify},
      ),
      _project(
        'cite',
        [order],
        states: const {'x': ImplementationState.existing},
      ),
      _project('autre', [_object('y', 'Stock')]),
      // Homonyme repris d'un autre domaine.
      elsewhere.updateFeature(
        elsewhere.activeFeature.copyWith(
          objectSyncBaselines: {
            'x': FeatureObjectSyncBaseline(
              objectId: 'x',
              sourceKind: ObjectSyncSourceKind.designDomain,
              sourceDomainId: 'support',
              sourceEntryId: 'z',
              syncedAt: DateTime.utc(2026),
              baseObject: order,
            ),
          },
        ),
      ),
      () {
        final closed = _project('clos', [order]);
        return closed.updateFeature(
          closed.activeFeature.copyWith(status: SpecPortfolioStatus.delivered),
        );
      }(),
    ]);
    expect(found.map((f) => f.projectName), ['Projet cree', 'Projet modifie']);
    expect(found.first.objectNames, ['Commande']);
  });

  testWidgets('l’étape Vérifier avertit sans bloquer la création', (
    tester,
  ) async {
    Finder key(String value) => find.byKey(ValueKey(value));
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    late SpecForgeController controller;
    await tester.runAsync(() async {
      final root = Directory.systemTemp.createTempSync('selection_impact_');
      controller = SpecForgeController(
        store: SpecProjectStore(root),
        domainCatalogStore: DomainCatalogStore(root),
      );
      await controller.store.saveProject(
        _project('retours', [_object('x', 'Commande')]),
      );
      await controller.updateDomainCatalog(_catalog());
    });
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: IdeaLauncherView(controller: controller))),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tap(key('idea-launcher-from-domains-btn'));
    await tester.pumpAndSettle();
    await tap(find.text('Commande'));
    await tap(key('project-from-domains-next'));
    await tester.pumpAndSettle();
    await tester.tap(key('project-from-domains-next'));
    for (
      var i = 0;
      i < 200 && key('project-from-domains-concurrent').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Projet retours'), findsOneWidget);
    expect(key('project-from-domains-dependents'), findsOneWidget);
    expect(
      find.text('1 cas d’usage, 1 point d’entrée, 1 objet non repris'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ButtonStyleButton>(key('project-from-domains-create'))
          .enabled,
      isTrue,
    );
  });
}
