import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/design/domain_contracts_editor.dart';

DomainContracts _catalog() {
  var doc = DomainContracts.parse(
    'models:\n  SaleData: model\n  CardItemData: part\n'
    'dto:\n  CreateSaleDto: createxdto\n',
  );
  JsonNode entry(String name) =>
      doc.groups.expand((g) => g.children).firstWhere((n) => n.name == name);
  doc = doc.edit(
    entry('SaleData'),
    'model',
    ContractDetails(
      title: 'Vente à créer',
      states: const {
        ContractStage.design: ContractStatus.done,
        ContractStage.code: ContractStatus.inProgress,
      },
    ),
  );
  doc = doc.edit(
    entry('CardItemData'),
    'part',
    ContractDetails(title: 'Ligne de carte'),
  );
  return doc.withDomainLayer(
    entry('SaleData').id,
    layer: HexagonalDomainLayerSpec(
      invariants: [
        DomainInvariantSpec(
          id: 'inv_1',
          title: 'Montant positif',
          associatedMethods: const ['validateAmount()'],
        ),
      ],
    ),
  );
}

void main() {
  test('les critères se cumulent et ignorent casse et accents', () {
    final doc = _catalog();
    List<String> names(DomainContractsFilter filter) => [
      for (final group in doc.groups)
        for (final node in group.children)
          if (filter.matches(doc, node)) node.name,
    ];

    expect(names(DomainContractsFilter.empty), hasLength(3));
    expect(names(DomainContractsFilter(query: 'CREER vente')), ['SaleData']);
    expect(names(DomainContractsFilter(query: 'sale')), [
      'SaleData',
      'CreateSaleDto',
    ]);
    expect(names(DomainContractsFilter(query: 'sale', types: {'model'})), [
      'SaleData',
    ]);
    // Les DTO n'ont pas de couche Domain : ils ne sont pas « manquants ».
    expect(
      names(
        DomainContractsFilter(
          domainLayers: {ContractDomainLayerFilter.missing},
        ),
      ),
      ['CardItemData'],
    );
    const designDone = (
      stage: ContractStage.design,
      status: ContractStatus.done,
    );
    const designPending = (
      stage: ContractStage.design,
      status: ContractStatus.pending,
    );
    const codePending = (
      stage: ContractStage.code,
      status: ContractStatus.pending,
    );
    expect(names(DomainContractsFilter(progress: {designDone})), ['SaleData']);
    expect(
      names(DomainContractsFilter(progress: {designDone, designPending})),
      hasLength(3),
    );
    expect(
      names(DomainContractsFilter(progress: {designDone, codePending})),
      isEmpty,
    );
  });

  testWidgets('la barre filtre l’arbre sans modifier le DSL', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final doc = _catalog();
    String? opened;
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DomainContractsEditor(
            document: doc,
            codeFraction: DomainContractsEditor.defaultCodeFraction,
            onCodeFractionChanged: (_) {},
            onSave: (_) async => saves++,
            onOpen: (id) => opened = id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Finder row(String path) => find.byKey(ValueKey('open-$path'));
    final search = find.byKey(const ValueKey('domain-contracts-search'));

    // La rubrique « dto » remonte en tête : la ligne doit viser la bonne entrée.
    await tester.enterText(search, 'CreateSale');
    await tester.pumpAndSettle();
    expect(row('models.SaleData'), findsNothing);
    expect(row('dto.CreateSaleDto'), findsOneWidget);
    expect(find.text('1 / 1 entrée(s)'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.tap(row('dto.CreateSaleDto'));
    expect(opened, doc.groups[1].children.single.id);

    await tester.enterText(search, 'introuvable');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('domain-contracts-filter-empty')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('domain-contracts-filter-reset')),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(row('models.SaleData'), findsOneWidget);
    expect(row('dto.CreateSaleDto'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('domain-contracts-filter-type')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckboxMenuButton, 'part'),
    );
    await tester.pumpAndSettle();
    expect(row('models.CardItemData'), findsOneWidget);
    expect(row('models.SaleData'), findsNothing);
    expect(find.text('1 / 2 entrée(s)'), findsOneWidget);
    expect(saves, 0);
  });
}
