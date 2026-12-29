import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

typedef _Json = Map<String, Object?>;

ReverseDesignBackendBundle _bundle({
  List<_Json> contracts = const [],
  List<_Json> useCases = const [],
  List<_Json> cartography = const [],
  List<_Json> calls = const [],
  List<_Json> endpoints = const [],
}) {
  String file(String kind, _Json body) => jsonEncode(<String, Object?>{
    'format': 'super_spec_forge.reverse_design_backend.$kind',
    'schemaVersion': '1.0',
    ...body,
  });
  return ReverseDesignBackendBundleLoader.loadFromInMemoryFiles({
    'index.json': file('index', {
      'audit': {
        'suggestedDomainName': 'Commandes',
        'suggestedDomainCode': 'orders',
      },
    }),
    'models-contracts.json': file('models_contracts', {'contracts': contracts}),
    'usecases-orchestration.json': file('usecases_orchestration', {
      'cartography': cartography,
      'useCases': useCases,
    }),
    'outbound-mapping.json': file('outbound_mapping', {'calls': calls}),
    'inbound-endpoints.json': file('inbound_endpoints', {
      'endpoints': endpoints,
    }),
  });
}

_Json _model(String name, {List<_Json> rules = const []}) => {
  'group': 'models',
  'contractType': 'model',
  'technicalName': name,
  'title': name,
  'attributes': <Object?>[],
  'businessRules': rules,
};

_Json _useCase(String code, String name, [_Json extra = const {}]) => {
  'code': code,
  'name': name,
  'cqrsType': 'command',
  ...extra,
};

ReverseDesignBackendImportResult _import(
  DomainCatalog existing,
  ReverseDesignBackendBundle bundle, [
  ReverseDesignConflictStrategy strategy =
      ReverseDesignConflictStrategy.smartMerge,
]) => ReverseDesignBackendImporter.mergeIntoCatalog(
  existing: existing,
  bundle: bundle,
  options: ReverseDesignBackendImportOptions(
    targetDomainId: existing.domains.firstOrNull?.id,
    conflictStrategy: strategy,
  ),
);

DomainCatalog _withDomain(
  DomainCatalog catalog,
  FunctionalDomain Function(FunctionalDomain domain) update,
) => catalog.copyWith(domains: [update(catalog.domains.single)]);

JsonNode _node(DomainContracts contracts, String name) => contracts.groups
    .expand((g) => g.children)
    .firstWhere((n) => DomainContracts.technicalNameOf(n) == name);

void main() {
  group('audit renuméroté', () {
    final before = _bundle(
      contracts: [
        _model('Sale', rules: [
          {'code': 'RG-1', 'title': 'Montant requis'},
          {'code': 'RG-2', 'title': 'Client requis'},
        ]),
      ],
      useCases: [_useCase('UC-001', 'CreateSale'), _useCase('UC-002', 'GetSale')],
    );
    final after = _bundle(
      contracts: [
        _model('Sale', rules: [
          {'code': 'RG-1', 'title': 'Vente ouverte', 'condition': 'open'},
          {'code': 'RG-2', 'title': 'Montant requis'},
          {'code': 'RG-3', 'title': 'Client requis'},
        ]),
      ],
      useCases: [
        _useCase('UC-001', 'CancelSale', {
          'businessGoal': 'Annuler',
          'businessRules': ['RG-1', 'RG-2 : contrôle'],
        }),
        _useCase('UC-002', 'CreateSale'),
        _useCase('UC-003', 'GetSale'),
      ],
      cartography: [
        {
          'boundedContext': 'Ventes',
          'useCaseCodes': ['UC-001', 'UC-002', 'UC-003'],
        },
      ],
      calls: [
        {
          'group': 'crm',
          'method': 'GET',
          'path': '/v1/x',
          'title': 'X',
          'responsesSource': '200:\n  id: uuid!\n',
          'linkedUseCaseCodes': ['UC-001', 'UC-002'],
          'linkedBusinessRuleCodes': ['RG-1', 'RG-2'],
        },
      ],
    );

    test('smartMerge ne mélange ni cas d’usage, ni règles, ni liens', () {
      final first = _import(DomainCatalog.empty, before);
      final result = _import(first.catalog, after);
      final domain = result.catalog.domains.single;
      final useCases = {
        for (final u in domain.useCaseOrchestration!.useCases) u.name: u,
      };
      expect(useCases['CreateSale']!.code, 'UC-001');
      expect(useCases['CreateSale']!.businessGoal, isEmpty);
      expect(useCases['GetSale']!.code, 'UC-002');
      expect(useCases['CancelSale']!.code, 'UC-004');
      expect(useCases['CancelSale']!.businessGoal, 'Annuler');
      expect(
        domain.useCaseOrchestration!.cartography.single.useCaseCodes,
        ['UC-004', 'UC-001', 'UC-002'],
      );

      final contracts = domain.contracts!;
      final rules = {
        for (final r in contracts.businessRulesFor(_node(contracts, 'Sale')))
          r.title: r,
      };
      expect(rules['Montant requis']!.code, 'RG-1');
      expect(rules['Montant requis']!.condition, isEmpty);
      expect(rules['Vente ouverte']!.code, 'RG-4');
      expect(rules['Vente ouverte']!.condition, 'open');
      expect(useCases['CancelSale']!.businessRules, ['RG-4', 'RG-1 : contrôle']);

      final outbound = domain.outboundMappings!;
      final call = outbound.detailsFor(outbound.calls.single.id);
      expect(call.linkedUseCaseIds, [
        useCases['CancelSale']!.id,
        useCases['CreateSale']!.id,
      ]);
      expect(call.linkedBusinessRuleIds, [
        rules['Vente ouverte']!.id,
        rules['Montant requis']!.id,
      ]);
      expect(result.warnings.join('\n'), contains('UC-004'));

      final again = _import(result.catalog, after);
      expect(again.stats.totalImported, 0);
      expect(again.catalog.domains.single, domain);
    });

    test('overwriteExisting suit les codes de l’audit sans perdre d’élément', () {
      final first = _import(DomainCatalog.empty, before);
      final result = _import(
        first.catalog,
        after,
        ReverseDesignConflictStrategy.overwriteExisting,
      );
      expect(
        {
          for (final u
              in result.catalog.domains.single.useCaseOrchestration!.useCases)
            u.name: u.code,
        },
        {'CreateSale': 'UC-002', 'GetSale': 'UC-003', 'CancelSale': 'UC-001'},
      );
    });

    test('un simple renommage garde le rapprochement par code, signalé', () {
      final first = _import(DomainCatalog.empty, before);
      final result = _import(
        first.catalog,
        _bundle(
          useCases: [
            _useCase('UC-001', 'RegisterSale', {'businessGoal': 'Vendre'}),
            _useCase('UC-002', 'GetSale'),
          ],
        ),
      );
      final useCases =
          result.catalog.domains.single.useCaseOrchestration!.useCases;
      expect(useCases, hasLength(2));
      expect(useCases.first.businessGoal, 'Vendre');
      expect(result.warnings.join('\n'), contains('par son seul code UC-001'));
    });
  });

  test('smartMerge préserve et signale les réglages d’appels et d’endpoints', () {
    _Json route(String path) => {
      'group': 'crm',
      'method': 'GET',
      'path': path,
      'title': 'Audit',
      'description': 'Texte audit',
      'responsesSource': '200:\n  id: uuid!\n',
    };
    final bundle = _bundle(
      calls: [
        {
          ...route('/v1/x'),
          'resilience': {'authScheme': 'none', 'timeoutMs': 100},
          'responseMappings': [
            {'sourcePath': '200.id', 'targetPath': 'id'},
          ],
        },
      ],
      endpoints: [route('/api/x')],
    );
    final first = _import(DomainCatalog.empty, bundle);
    final edited = _withDomain(first.catalog, (d) {
      final call = d.outboundMappings!.calls.single.id;
      final endpoint = d.inboundEndpoints!.endpoints.single.id;
      final details = d.outboundMappings!.detailsFor(call);
      return d.copyWith(
        outboundMappings: d.outboundMappings!.withDetails(
          call,
          details.copyWith(
            title: 'Design',
            resilience: details.resilience.copyWith(timeoutMs: 3000),
          ),
        ),
        inboundEndpoints: d.inboundEndpoints!.withDetails(
          endpoint,
          d.inboundEndpoints!
              .detailsFor(endpoint)
              .copyWith(description: 'Texte Design'),
        ),
      );
    });
    final approved = edited.copyWith(
      reverseSpecModeration: edited.reverseSpecModeration.approveAllForKinds(
        ReverseSpecArtifactKind.values.toSet(),
      ),
    );
    final result = _import(approved, bundle);
    expect(result.catalog.domains.single, approved.domains.single);
    expect(result.stats.totalImported, 0);
    expect(
      result.catalog.reverseSpecModeration,
      approved.reverseSpecModeration,
      reason: 'un réimport sans effet ne rouvre aucune validation',
    );
    expect(result.keptDifferences.map((d) => '${d.artifactName} ${d.field}'), [
      'GET /v1/x title',
      'GET /v1/x resilience.timeoutMs',
      'GET /api/x description',
    ]);
  });

  test('smartMerge garde les relations manuelles et retire les anciennes', () {
    final target = _model('Card');
    _Json sale(List<_Json> relations) => {
      ..._model('Sale'),
      'relations': relations,
    };
    final first = _import(
      DomainCatalog.empty,
      _bundle(
        contracts: [
          sale([
            {'name': 'oldLink', 'targetObject': 'Card'},
          ]),
          target,
        ],
      ),
    );
    final edited = _withDomain(first.catalog, (d) {
      final contracts = d.contracts!;
      final node = _node(contracts, 'Sale');
      final object = contracts.objectFor(node);
      return d.copyWith(
        contracts: contracts.withModel(
          node.id,
          object: object.copyWith(
            relations: [
              ...object.relations,
              BusinessRelation(
                id: 'rel_manual',
                name: 'manualLink',
                targetObjectId: _node(contracts, 'Card').id,
              ),
            ],
          ),
        ),
      );
    });
    final contracts = _import(
      edited,
      _bundle(contracts: [sale(const []), target]),
    ).catalog.domains.single.contracts!;
    expect(
      contracts.objectFor(_node(contracts, 'Sale')).relations.map((r) => r.name),
      ['manualLink'],
    );
  });

  test('overwriteExisting conserve avancement, version et détail rédigé', () {
    final bundle = _bundle(
      contracts: [
        _model('Sale', rules: [
          {'code': 'RG-1', 'title': 'Montant requis', 'effect': 'Audit'},
        ]),
      ],
      useCases: [
        _useCase('UC-001', 'CreateSale', {'businessGoal': 'Audit'}),
      ],
    );
    final first = _import(DomainCatalog.empty, bundle);
    final edited = _withDomain(first.catalog, (d) {
      final contracts = d.contracts!;
      final node = _node(contracts, 'Sale');
      return d.copyWith(
        contracts: contracts.withBusinessRules(node.id, [
          contracts
              .businessRulesFor(node)
              .single
              .copyWith(effect: 'Design', detailedSpec: 'Détail rédigé'),
        ]),
        useCaseOrchestration: d.useCaseOrchestration!.copyWith(
          useCases: [
            d.useCaseOrchestration!.useCases.single.copyWith(
              version: '3.0.0',
              businessGoal: 'Design',
              states: {ContractStage.design: ContractStatus.done},
            ),
          ],
        ),
      );
    });
    final domain = _import(
      edited,
      bundle,
      ReverseDesignConflictStrategy.overwriteExisting,
    ).catalog.domains.single;
    final useCase = domain.useCaseOrchestration!.useCases.single;
    expect(useCase.businessGoal, 'Audit');
    expect(useCase.version, '3.0.0');
    expect(useCase.states, {ContractStage.design: ContractStatus.done});
    final contracts = domain.contracts!;
    final rule = contracts.businessRulesFor(_node(contracts, 'Sale')).single;
    expect(rule.effect, 'Audit');
    expect(rule.detailedSpec, 'Détail rédigé');
  });

  test('un élément rejeté puis supprimé n’est pas réintroduit', () {
    final bundle = _bundle(
      contracts: [_model('Sale'), _model('Card')],
      useCases: [_useCase('UC-001', 'CreateSale'), _useCase('UC-002', 'GetSale')],
    );
    final first = _import(DomainCatalog.empty, bundle);
    final domain = first.catalog.domains.single;
    final contracts = domain.contracts!;
    final createSale = domain.useCaseOrchestration!.useCases.first;
    final edited =
        _withDomain(
          first.catalog,
          (d) => d.copyWith(
            contracts: contracts.patch(
              contracts.source.replaceFirst(RegExp(r'  Card:.*\n'), ''),
              null,
            ),
            useCaseOrchestration: d.useCaseOrchestration!.copyWith(
              useCases: [d.useCaseOrchestration!.useCases.last],
            ),
          ),
        ).copyWith(
          reverseSpecModeration: first.catalog.reverseSpecModeration
              .withStatus(
                kind: ReverseSpecArtifactKind.useCaseOrchestration,
                artifactId: createSale.id,
                status: ReverseSpecModerationStatus.rejected,
              )
              .withStatus(
                kind: ReverseSpecArtifactKind.domainContract,
                artifactId: _node(contracts, 'Card').id,
                status: ReverseSpecModerationStatus.rejected,
              ),
        );
    final result = _import(edited, bundle);
    final after = result.catalog.domains.single;
    expect(after.useCaseOrchestration!.useCases.map((u) => u.name), ['GetSale']);
    expect(
      after.contracts!.groups
          .expand((g) => g.children)
          .map(DomainContracts.technicalNameOf),
      ['Sale'],
    );
    expect(result.warnings.join('\n'), contains('2 élément(s) rejeté(s)'));
  });

  test('la Spec complète les exigences et signale les écarts', () {
    SpecFeatureSpec feature(String description, List<String> criteria) {
      final base = SpecFeatureSpec.create(id: 'f1', code: 'FEAT-01', name: 'F');
      return base.copyWith(
        cahierDesCharges: base.cahierDesCharges.copyWith(
          functionalRequirements: [
            FunctionalRequirement(
              id: 'r1',
              code: 'EXF-001',
              title: 'Vendre',
              description: description,
              acceptanceCriteria: criteria,
            ),
          ],
        ),
      );
    }

    final audit = feature('Audit', ['Critère audit']);
    final filled = ReverseSpecFeatureMerger.merge(
      existing: feature('', const []),
      imported: audit,
    );
    final requirement =
        filled.feature.cahierDesCharges.functionalRequirements.single;
    expect(requirement.description, 'Audit');
    expect(requirement.acceptanceCriteria, ['Critère audit']);
    expect(filled.keptDifferences, isEmpty);

    final kept = ReverseSpecFeatureMerger.merge(
      existing: feature('Projet', ['Critère projet']),
      imported: audit,
    );
    expect(
      kept.feature.cahierDesCharges.functionalRequirements.single.description,
      'Projet',
    );
    expect(kept.keptDifferences.map((d) => '${d.artifactName} ${d.field}'), [
      'F / EXF-001 description',
      'F / EXF-001 acceptanceCriteria',
    ]);
  });

  group('Avancement après import', () {
    const coded = {
      ContractStage.design: ContractStatus.done,
      ContractStage.code: ContractStatus.done,
    };
    ReverseDesignBackendBundle bundle([String assessment = 'observed']) {
      final extra = <String, Object?>{'assessment': assessment};
      return _bundle(
        contracts: [
          {..._model('Order'), ...extra},
        ],
        useCases: [_useCase('UC-001', 'CreateOrder', extra)],
        calls: [
          {
            'group': 'stripe',
            'method': 'POST',
            'path': '/charges',
            'title': 'Payer',
            ...extra,
          },
        ],
        endpoints: [
          {
            'group': 'orders',
            'method': 'POST',
            'path': '/orders',
            'title': 'Créer',
            ...extra,
          },
        ],
      );
    }

    Map<String, Map<ContractStage, ContractStatus>> states(
      DomainCatalog catalog,
    ) {
      final domain = catalog.domains.single;
      return {
        'contrat': domain
            .contracts!
            .details[_node(domain.contracts!, 'Order').id]!
            .states,
        'cas': domain.useCaseOrchestration!.useCases.single.states,
        'sortie': domain.outboundMappings!
            .detailsFor(domain.outboundMappings!.calls.single.id)
            .states,
        'entrée': domain.inboundEndpoints!
            .detailsFor(domain.inboundEndpoints!.endpoints.single.id)
            .states,
      };
    }

    test('ce qui est observé dans le code est conçu et codé', () {
      final result = _import(DomainCatalog.empty, bundle());
      expect(states(result.catalog).values, everyElement(coded));
    });

    test('ce qui est seulement déduit reste à faire', () {
      final result = _import(DomainCatalog.empty, bundle('inferred'));
      expect(states(result.catalog).values, everyElement(isEmpty));
    });

    test('un réimport complète un avancement vide sans rouvrir la revue, '
        'et garde celui du projet', () {
      final empty = _import(DomainCatalog.empty, bundle('inferred')).catalog;
      final filled = _import(empty, bundle());
      expect(states(filled.catalog).values, everyElement(coded));

      const mine = {ContractStage.code: ContractStatus.inProgress};
      final edited = _withDomain(filled.catalog, (domain) {
        final uc = domain.useCaseOrchestration!;
        final outbound = domain.outboundMappings!;
        final call = outbound.calls.single.id;
        return domain.copyWith(
          useCaseOrchestration: uc.copyWith(
            useCases: [uc.useCases.single.copyWith(states: mine)],
          ),
          outboundMappings: outbound.withDetails(
            call,
            outbound.detailsFor(call).copyWith(states: mine),
          ),
        );
      });
      for (final strategy in ReverseDesignConflictStrategy.values) {
        final again = states(_import(edited, bundle(), strategy).catalog);
        expect(again['cas'], mine, reason: strategy.name);
        expect(again['sortie'], mine, reason: strategy.name);
        expect(again['contrat'], coded, reason: strategy.name);
      }
    });

    test('l’avancement seul ne rouvre pas la modération', () {
      final empty = _import(DomainCatalog.empty, bundle('inferred')).catalog;
      final approved = empty.copyWith(
        reverseSpecModeration: empty.reverseSpecModeration.approveAllForKinds(
          ReverseSpecArtifactKind.values.toSet(),
        ),
      );
      final again = _import(approved, bundle()).catalog;
      expect(states(again).values, everyElement(coded));
      expect(again.reverseSpecModeration.pendingCount, 0);
    });
  });
}
