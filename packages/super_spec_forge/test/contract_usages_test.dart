import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

typedef _Json = Map<String, Object?>;

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_contract_tabs_store'));

  @override
  Future<void> saveProject(SpecForgeProject project) async {}

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async => null;

  @override
  Future<void> deleteProject(String projectId) async {}

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => null;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore(this._catalog)
    : super(Directory('memory_contract_tabs_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore()
    : super(Directory('memory_contract_tabs_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore()
    : super(Directory('memory_contract_tabs_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_contract_tabs_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_contract_tabs_store'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryRunCatalogStore extends RunCatalogStore {
  _MemoryRunCatalogStore() : super(Directory('memory_contract_tabs_store'));

  @override
  Future<RunCatalog> loadCatalog() async => RunCatalog.empty;

  @override
  Future<void> saveCatalog(RunCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _NoopSpecAiService implements SpecAiService {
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

_Json _contract(
  String name, {
  String type = 'model',
  List<_Json> attributes = const [],
  List<_Json> relations = const [],
  List<_Json> rules = const [],
}) => {
  'group': type == 'component' ? 'components' : 'models',
  'contractType': type,
  'technicalName': name,
  'title': 'Titre $name',
  'attributes': attributes,
  'relations': relations,
  'businessRules': rules,
};

_Json _ref(String name, String target, {bool isArray = false}) => {
  'name': name,
  'type': 'ref',
  'referenceObject': target,
  'isArray': isArray,
  'description': name,
};

_Json _useCase(String code, String name, [_Json extra = const {}]) => {
  'code': code,
  'name': name,
  'title': 'Titre $name',
  'cqrsType': 'command',
  ...extra,
};

ReverseDesignBackendBundle _bundle(
  List<_Json> useCases, {
  List<_Json> moreContracts = const [],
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
    'models-contracts.json': file('models_contracts', {
      'contracts': [
        _contract(
          'OrderData',
          attributes: [_ref('sites', 'SiteData', isArray: true)],
          relations: [
            {
              'name': 'invoice',
              'targetObject': 'InvoiceData',
              'cardinality': '1:1',
            },
          ],
          rules: [
            {
              'code': 'RG-CMD-003',
              'title': 'Adresse exigée',
              'category': 'validation',
            },
          ],
        ),
        _contract('InvoiceData'),
        _contract(
          'SiteData',
          type: 'component',
          attributes: [_ref('address', 'AddressData')],
        ),
        _contract('AddressData', type: 'component'),
        _contract('OrderDto', type: 'component'),
        ...moreContracts,
      ],
    }),
    'usecases-orchestration.json': file('usecases_orchestration', {
      'useCases': useCases,
    }),
    'inbound-endpoints.json': file('inbound_endpoints', {
      'endpoints': [
        {
          'group': 'orders',
          'method': 'POST',
          'path': '/orders',
          'title': 'Créer',
          'operationId': 'createOrder',
          'linkedUseCaseCodes': ['UC-001'],
          'requestSource': 'body: OrderDto!\n',
          'responsesSource': '201:\n  id: string!\n',
        },
      ],
    }),
  });
}

final List<_Json> _useCases = [
  _useCase('UC-001', 'CreateOrder', {
    'targetAggregate': 'OrderData',
    'usedObjects': [
      {
        'object': 'OrderData',
        'access': ['write', 'read'],
      },
      {'object': 'InvoiceData', 'access': 'read'},
    ],
  }),
  _useCase('UC-002', 'ListInvoices', {
    'outboundPorts': ['InvoiceDalInterface'],
    'usedObjects': ['OrderDto'],
  }),
  _useCase('UC-003', 'CheckOrder', {
    'businessRules': ['RG-CMD-003 : Adresse exigée'],
    'usedObjects': ['OrderDto'],
  }),
];

DomainCatalog _import(DomainCatalog existing, ReverseDesignBackendBundle b) =>
    ReverseDesignBackendImporter.mergeIntoCatalog(
      existing: existing,
      bundle: b,
      options: ReverseDesignBackendImportOptions(
        targetDomainId: existing.domains.firstOrNull?.id,
        conflictStrategy: ReverseDesignConflictStrategy.smartMerge,
      ),
    ).catalog;

JsonNode _node(FunctionalDomain domain, String name) => domain.contracts!.groups
    .expand((g) => g.children)
    .firstWhere((e) => e.name == name);

ContractUsageSummary _usages(FunctionalDomain domain, String name) =>
    ContractUsageResolver.resolve(
      document: domain.contracts!,
      entry: _node(domain, name),
      orchestration: domain.useCaseOrchestration,
      inboundEndpoints: domain.inboundEndpoints,
    );

Map<String, List<String>> _byCode(ContractUsageSummary usages) => {
  for (final u in usages.useCases)
    u.useCase.code: u.isDirect ? u.reasons : ['via ${u.viaObjects.join(',')}'],
};

List<String> _links(List<ContractObjectUsage> usages) => [
  for (final u in usages)
    '${u.kind.name} ${u.entry.name} ${u.paths.join(',')}'.trim(),
];

Future<SpecForgeController> _controller(DomainCatalog catalog) async {
  final controller = SpecForgeController(
    store: _MemorySpecProjectStore(),
    domainCatalogStore: _MemoryDomainCatalogStore(catalog),
    glossaryStore: _MemoryCompanyGlossaryStore(),
    modelDictionaryStore: _MemoryModelDictionaryStore(),
    enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
    adrCatalogStore: _MemoryAdrCatalogStore(),
    runCatalogStore: _MemoryRunCatalogStore(),
    aiService: _NoopSpecAiService(),
  );
  addTearDown(controller.dispose);
  await controller.initialize(restoreLastProject: false);
  return controller;
}

void main() {
  group('ContractUsageResolver', () {
    final domain = _import(DomainCatalog(), _bundle(_useCases)).domains.single;

    test('relie un objet à ses cas d’usage avec la raison du lien', () {
      expect(_byCode(_usages(domain, 'OrderData')), {
        'UC-001': ['Lecture', 'Écriture', 'Agrégat cible'],
        'UC-003': ['Applique RG-CMD-003'],
      });
      expect(_byCode(_usages(domain, 'InvoiceData')), {
        'UC-001': ['Lecture'],
        'UC-002': ['Port InvoiceDalInterface'],
      });
      expect(_byCode(_usages(domain, 'OrderDto'))['UC-001'], ['POST /orders']);
    });

    test('remonte les parents d’un composant et leurs cas d’usage', () {
      final site = _usages(domain, 'SiteData');
      expect(_links(site.parents), ['parent OrderData sites[]']);
      expect(_links(site.linkedObjects), ['child AddressData address']);
      expect(_byCode(site), {
        'UC-001': ['via OrderData'],
        'UC-003': ['via OrderData'],
      });
      expect(_byCode(_usages(domain, 'AddressData'))['UC-001'], [
        'via OrderData',
      ]);
    });

    test('donne les relations dans les deux sens', () {
      final order = _usages(domain, 'OrderData');
      expect(order.parents, isEmpty);
      expect(_links(order.linkedObjects), [
        'child SiteData sites[]',
        'relation InvoiceData invoice',
      ]);
      expect(_links(_usages(domain, 'InvoiceData').linkedObjects), [
        'incomingRelation OrderData invoice',
      ]);
    });
  });

  group('Reverse : usedObjects', () {
    test('les consignes demandent les objets utilisés et les parents', () {
      final prompt = buildReverseDesignBackendPrompt();
      expect(prompt, contains('"usedObjects": ['));
      expect(prompt, contains('Objet parent de chaque composant'));
    });

    test('signale objet inconnu, accès inconnu, oubli et composant isolé', () {
      final report = _bundle(
        [
          _useCase('UC-001', 'A', {
            'usedObjects': [
              {
                'object': 'Ghost',
                'access': ['read'],
              },
              {
                'object': 'OrderData',
                'access': ['touch'],
              },
            ],
          }),
          _useCase('UC-002', 'B'),
        ],
        moreContracts: [_contract('LostData', type: 'component')],
      ).validationReport;
      final messages = [for (final i in report.issues) i.message];
      expect(
        messages,
        containsAll([
          contains('introuvable « Ghost »'),
          contains('Accès « touch » inconnu'),
          contains('Aucun objet utilisé déclaré pour « UC-002 »'),
          contains(
            '1 composant(s) sans objet parent ni utilisation : LostData',
          ),
        ]),
      );
    });

    test('reste muet sur un audit antérieur', () {
      final report = _bundle(
        [_useCase('UC-001', 'A')],
        moreContracts: [_contract('LostData', type: 'component')],
      ).validationReport;
      expect(report.issues, isEmpty);
    });

    test('un réimport complète les objets sans perdre ceux du projet', () {
      final first = _import(DomainCatalog(), _bundle(_useCases));
      final second = _import(
        first,
        _bundle([
          _useCase('UC-001', 'CreateOrder', {
            'usedObjects': [
              {
                'object': 'InvoiceData',
                'access': ['write'],
              },
              'SiteData',
            ],
          }),
        ]),
      );
      final uc = second.domains.single.useCaseOrchestration!.useCases.first;
      expect(
        [for (final u in uc.usedObjects) u.toLine()],
        [
          'OrderData : lecture, écriture',
          'InvoiceData : lecture, écriture',
          'SiteData',
        ],
      );
      expect(ApplicationUseCaseSpec.fromJson(uc.toJson()), uc);
      expect([
        for (final u in uc.usedObjects)
          UseCaseObjectUsage.parseLine(u.toLine()),
      ], uc.usedObjects);
    });
  });

  testWidgets('l’onglet « Utilisé par » liste et ouvre les usages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1700, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = _import(DomainCatalog(), _bundle(_useCases));
    final domain = catalog.domains.single;
    final controller = await _controller(catalog);
    final navigation = ModelsContractsNavigationController();
    addTearDown(navigation.dispose);
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModelsContractsView(
            controller: controller,
            initialDomainId: domain.id,
            initialEntryId: _node(domain, 'SiteData').id,
            initiallyShowUsages: true,
            navigationController: navigation,
            onOpenUseCase: (_, id) => opened.add(id),
            onBack: () {},
            onManageDomains: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Utilisé par'), findsOneWidget);
    expect(find.text('Objets parents (1)'), findsNWidgets(2));
    expect(find.text('Via OrderData'), findsNWidgets(2));

    final parent = find.byKey(
      ValueKey('contract-usage-parent-${_node(domain, 'OrderData').id}'),
    );
    await tester.ensureVisible(parent);
    await tester.tap(parent);
    await tester.pumpAndSettle();
    expect(find.text('Règles de gestion (1/1)'), findsOneWidget);
    expect(find.text('Objets liés (2)'), findsNWidgets(2));

    final useCase = domain.useCaseOrchestration!.useCases.first;
    final row = find.byKey(ValueKey('contract-usage-usecase-${useCase.id}'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    expect(opened, [useCase.id]);

    navigation.goBack();
    await tester.pumpAndSettle();
    expect(find.text('Via OrderData'), findsNWidgets(2));
    navigation.goBack();
    await tester.pumpAndSettle();
    expect(navigation.level, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le type d’un sous-objet ouvre sa fiche depuis l’onglet Objet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = _import(DomainCatalog(), _bundle(_useCases));
    final domain = catalog.domains.single;
    final controller = await _controller(catalog);
    final navigation = ModelsContractsNavigationController();
    addTearDown(navigation.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModelsContractsView(
            controller: controller,
            initialDomainId: domain.id,
            initialEntryId: _node(domain, 'OrderData').id,
            navigationController: navigation,
            onBack: () {},
            onManageDomains: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Finder link(String owner, String attribute) => find.byKey(
      ValueKey(
        'contract-tree-open-ref-${domain.contracts!.objectFor(_node(domain, owner)).attributes.firstWhere((a) => a.name == attribute).id}',
      ),
    );
    await tester.tap(link('OrderData', 'sites'));
    await tester.pumpAndSettle();
    expect(find.text('Titre SiteData'), findsOneWidget);
    await tester.tap(link('SiteData', 'address'));
    await tester.pumpAndSettle();
    expect(find.text('Titre AddressData'), findsOneWidget);

    navigation.goBack();
    await tester.pumpAndSettle();
    expect(find.text('Titre SiteData'), findsOneWidget);
    navigation.goBack();
    await tester.pumpAndSettle();
    expect(link('OrderData', 'sites'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un lien amène au cas d’usage même loin dans la liste', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = _import(
      DomainCatalog(),
      _bundle([
        for (var i = 1; i <= 60; i++)
          _useCase('UC-${'$i'.padLeft(3, '0')}', 'Action$i', {
            'businessGoal': 'But $i',
            'detailedProcess': ['1. Lire', '2. Écrire'],
          }),
      ]),
    );
    final domain = catalog.domains.single;
    final controller = await _controller(catalog);
    final target = domain.useCaseOrchestration!.useCases[47];
    controller
      ..setUseCaseOrchestrationActiveTab(
        domain.id,
        UseCaseOrchestrationTab.useCases,
      )
      ..triggerFocusHighlight('usecase:${target.id}');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UseCaseOrchestrationView(
            controller: controller,
            initialDomainId: domain.id,
            onBack: () {},
            onManageDomains: () {},
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final card = find.byKey(ValueKey('usecase-card-${target.id}'));
    expect(card, findsOneWidget);
    expect(tester.getTopLeft(card).dy, inInclusiveRange(0, 850));
    expect(find.text('But 48'), findsOneWidget);
    expect(find.text('But 47'), findsNothing);

    // Rouverte par le menu, la page n'y revient pas.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UseCaseOrchestrationView(
            controller: controller,
            initialDomainId: domain.id,
            onBack: () {},
            onManageDomains: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(find.text('But 1'), findsOneWidget);
  });

  testWidgets('le retour depuis un cas d’usage rouvre l’objet et son onglet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = _import(DomainCatalog(), _bundle(_useCases));
    final domain = catalog.domains.single;
    final controller = await _controller(catalog);
    await tester.pumpWidget(
      MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Design'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('design-link-models_contracts')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-models.OrderData')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('contract-model-rg-tab')));
    await tester.pumpAndSettle();
    final useCase = domain.useCaseOrchestration!.useCases.first;
    final row = find.byKey(ValueKey('contract-usage-usecase-${useCase.id}'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('usecase-card-${useCase.id}')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('spec-forge-appbar-back-btn')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('contract-model-usages-pane')),
      findsOneWidget,
    );
    expect(find.text('Règles de gestion (1/1)'), findsOneWidget);
  });

  testWidgets('le type d’un Value Object l’ouvre dans son catalogue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var catalog = _import(DomainCatalog(), _bundle(_useCases));
    final imported = catalog.domains.single;
    final order = _node(imported, 'OrderData');
    final object = imported.contracts!.objectFor(order);
    catalog = catalog.copyWith(
      domains: [
        imported.copyWith(
          valueObjects: [
            for (var i = 1; i <= 40; i++)
              ValueObjectPresets.standardPresets.first.copyWith(
                id: 'vo_$i',
                technicalName: 'Code$i',
                name: 'Code numéro $i',
              ),
          ],
          contracts: imported.contracts!.withModel(
            order.id,
            object: object.copyWith(
              attributes: [
                ...object.attributes,
                BusinessAttribute(
                  id: 'attr_code',
                  name: 'code',
                  type: BusinessAttributeType.valueObject,
                  valueObjectId: 'vo_35',
                ),
              ],
            ),
          ),
        ),
      ],
    );
    final controller = await _controller(catalog);
    await tester.pumpWidget(
      MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Design'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('design-link-models_contracts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-models.OrderData')));
    await tester.pumpAndSettle();

    final link = find.byKey(const ValueKey('contract-tree-open-ref-attr_code'));
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vo-detail-vo_35')), findsOneWidget);
    final item = find.byKey(const ValueKey('vo-list-item-Code35'));
    expect(item, findsOneWidget);
    expect(tester.getCenter(item).dy, inInclusiveRange(0, 900));

    await tester.tap(find.byKey(const ValueKey('spec-forge-appbar-back-btn')));
    await tester.pumpAndSettle();
    expect(link, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('l’option affiche les attributs des sous-objets dans l’arbre', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = _import(
      DomainCatalog(),
      _bundle(
        _useCases,
        moreContracts: [
          _contract(
            'TreeData',
            attributes: [
              _ref('site', 'SiteData'),
              _ref('loop', 'LoopData'),
            ],
          ),
          _contract(
            'LoopData',
            type: 'component',
            attributes: [
              {'name': 'label', 'type': 'string', 'description': 'Libellé'},
              _ref('back', 'TreeData'),
            ],
          ),
        ],
      ),
    );
    final domain = catalog.domains.single;
    final controller = await _controller(catalog);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModelsContractsView(
            controller: controller,
            initialDomainId: domain.id,
            initialEntryId: _node(domain, 'TreeData').id,
            onBack: () {},
            onManageDomains: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tree = find.byKey(const ValueKey('contract-model-tree-pane'));
    Finder row(String name) =>
        find.descendant(of: tree, matching: find.text(name));
    expect(row('site'), findsOneWidget);
    expect(row('address'), findsNothing);

    final toggle = find.byKey(
      const ValueKey('contract-model-sub-objects-toggle'),
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(row('address'), findsOneWidget);
    expect(row('label'), findsOneWidget);
    // La référence circulaire vers TreeData n'est pas redépliée.
    expect(row('back'), findsOneWidget);
    expect(row('site'), findsOneWidget);

    await tester.tap(row('label'));
    await tester.pumpAndSettle();
    expect(find.text('Libellé'), findsOneWidget);
    expect(
      controller.domainModelAttributePath(
        domain.id,
        _node(domain, 'TreeData').id,
      ),
      isEmpty,
    );

    await tester.tap(find.byKey(const ValueKey('contract-model-collapse-all')));
    await tester.pumpAndSettle();
    expect(row('label'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('contract-model-expand-all')));
    await tester.pumpAndSettle();
    expect(row('label'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(row('label'), findsNothing);
    expect(find.text('Libellé'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
