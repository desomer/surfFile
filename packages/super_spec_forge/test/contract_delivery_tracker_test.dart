import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

final _entry = _base.groups.single.children.single;
final _base = DomainContracts.empty.patch('models:\n  Sale: model\n');

BusinessObjectSpec _sale({String extra = '', String description = ''}) =>
    BusinessObjectSpec(
      id: _entry.id,
      name: 'Vente',
      technicalName: 'Sale',
      description: description,
      attributes: [
        for (final name in ['label', if (extra.isNotEmpty) extra])
          BusinessAttribute(
            id: 'a-$name',
            name: name,
            type: BusinessAttributeType.string,
          ),
      ],
    );

BusinessRuleSpec _rule({String effect = 'Refuser', String title = 'Stock'}) =>
    BusinessRuleSpec(
      id: 'r1',
      code: 'RG-001',
      title: title,
      condition: 'stock < 0',
      effect: effect,
    );

DomainContracts _contracts({
  BusinessObjectSpec? object,
  BusinessRuleSpec? rule,
  ContractStatus? delivery,
}) => _base
    .edit(
      _entry,
      'model',
      ContractDetails(
        title: 'Vente',
        states: {ContractStage.delivery: ?delivery},
      ),
    )
    .withModel(_entry.id, object: object ?? _sale())
    .withBusinessRules(_entry.id, [rule ?? _rule()]);

DomainCatalog _catalog(DomainContracts contracts) => DomainCatalog(
  domains: [
    FunctionalDomain(
      id: 'dom',
      domainCode: 'sales',
      name: 'Ventes',
      contracts: contracts,
    ),
  ],
);

DomainContracts _of(DomainCatalog catalog) => catalog.domains.single.contracts!;

/// Enregistre [next] après [previous], comme le fait le contrôleur.
DomainContracts _save(DomainContracts previous, DomainContracts next) =>
    _of(ContractDeliveryTracker.track(_catalog(previous), _catalog(next)));

/// Remplace le contenu en gardant les métadonnées, empreinte comprise.
DomainContracts _change(
  DomainContracts from, {
  BusinessObjectSpec? object,
  BusinessRuleSpec? rule,
}) => from
    .withModel(_entry.id, object: object ?? _sale())
    .withBusinessRules(_entry.id, [rule ?? _rule()]);

void main() {
  const done = ContractStatus.done;
  late DomainContracts delivered;

  setUp(() {
    delivered = _save(
      _contracts(delivery: ContractStatus.inProgress),
      _contracts(delivery: done),
    );
  });

  test('un contrat livré est livré tant qu’il ne change pas', () {
    expect(delivered.isDelivered(_entry.id), isTrue);
    expect(delivered.details[_entry.id]!.deliveredFingerprint, isNotEmpty);
    expect(
      DomainContracts.fromJson(delivered.toJson()).isDelivered(_entry.id),
      isTrue,
    );
    expect(
      _contracts(delivery: ContractStatus.inProgress).isDelivered(_entry.id),
      isFalse,
    );
  });

  test('un attribut ou une règle modifiés remettent la livraison en cause', () {
    for (final changed in [
      _change(delivered, object: _sale(extra: 'channel')),
      _change(delivered, rule: _rule(effect: 'Alerter')),
    ]) {
      final saved = _save(delivered, changed);
      expect(saved.isModifiedSinceDelivery(_entry.id), isTrue);
      expect(saved.isDelivered(_entry.id), isFalse);
      // Le statut enregistré ne recule pas.
      expect(saved.isMarkedDelivered(_entry.id), isTrue);
      // Revenir à l'état livré lève le marquage.
      expect(
        _save(saved, _change(saved)).isDelivered(_entry.id),
        isTrue,
      );
    }
  });

  test('la documentation ne remet pas la livraison en cause', () {
    final changed = _change(
      delivered,
      object: _sale(description: 'Une vente conclue'),
      rule: _rule(title: 'Stock toujours positif'),
    );
    expect(_save(delivered, changed).isDelivered(_entry.id), isTrue);
  });

  test('un contrat livré avant les empreintes est suivi dès sa modification', () {
    final legacy = _contracts(delivery: done);
    expect(legacy.isDelivered(_entry.id), isTrue);
    final saved = _save(
      legacy,
      _change(legacy, object: _sale(extra: 'channel')),
    );
    expect(saved.isModifiedSinceDelivery(_entry.id), isTrue);
  });

  test('des métadonnées recréées ne perdent pas l’empreinte', () {
    // Une promotion reconstruit les métadonnées sans connaître l'empreinte.
    final promoted = _contracts(
      delivery: done,
      object: _sale(extra: 'channel'),
    );
    expect(promoted.details[_entry.id]!.deliveredFingerprint, isEmpty);
    expect(
      _save(delivered, promoted).isModifiedSinceDelivery(_entry.id),
      isTrue,
    );
  });

  test('un clic confirme la livraison de la modification', () {
    final modified = _save(
      delivered,
      _change(delivered, object: _sale(extra: 'channel')),
    );
    DomainContracts tap(DomainContracts contracts, ContractStage stage) =>
        _save(
          contracts,
          contracts.edit(
            _entry,
            'model',
            contracts.detailsAfterStageTap(_entry.id, stage),
          ),
        );
    final confirmed = tap(modified, ContractStage.delivery);
    expect(confirmed.isDelivered(_entry.id), isTrue);
    // Sur un contrat à jour, le clic suit le cycle habituel.
    expect(
      tap(confirmed, ContractStage.delivery).isMarkedDelivered(_entry.id),
      isFalse,
    );
  });

  test('jalon, build et projet d’évolution ne le comptent plus livré', () {
    final modified = _save(
      delivered,
      _change(delivered, object: _sale(extra: 'channel')),
    );
    int undelivered(DomainContracts contracts) =>
        DomainIterationSnapshot.capture(
          id: 's',
          iterationNumber: 1,
          label: 'Jalon',
          domain: _catalog(contracts).domains.single,
        ).undeliveredArtifacts!.length;
    expect(undelivered(delivered), 0);
    expect(undelivered(modified), 1);

    final item = BuildDomainDesignItems.fromDomain(
      _catalog(modified).domains.single,
      catalog: _catalog(modified),
    ).models.single;
    expect(item.isModifiedSinceDelivery, isTrue);
    expect(item.statusOf(ContractStage.delivery), ContractStatus.inProgress);
    expect(item.states[ContractStage.delivery], done);
  });

  test('un projet d’évolution le reprend « À modifier »', () {
    ImplementationState stateIn(DomainContracts contracts) {
      final project = DomainProjectBuilder.build(
        catalog: _catalog(contracts),
        selection: {(domainId: 'dom', entryId: _entry.id)},
      );
      final states = project.activeFeature.implementationStates;
      final object = project.businessObjects.single;
      expect(states[project.businessRules.single.id], states[object.id]);
      return states[object.id]!;
    }

    expect(stateIn(delivered), ImplementationState.existing);
    expect(
      stateIn(
        _save(delivered, _change(delivered, object: _sale(extra: 'channel'))),
      ),
      ImplementationState.toModify,
    );
  });

  testWidgets('l’indicateur de livraison le dit', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContractPhaseStatusStrip(
            keyPrefix: 'strip',
            states: const {ContractStage.delivery: done},
            isModifiedSinceDelivery: true,
            onStageTap: (_) {},
          ),
        ),
      ),
    );
    expect(
      find.byTooltip(
        'Livré, modifié depuis (cliquer quand la modification est livrée)',
      ),
      findsOneWidget,
    );
  });
}
