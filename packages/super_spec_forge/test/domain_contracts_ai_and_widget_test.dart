import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_extensions/super_container_extensions.dart'
    show SuperCode;
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/spec_chat_focus.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory.systemTemp);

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
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory.systemTemp);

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
  _MemoryCompanyGlossaryStore() : super(Directory.systemTemp);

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
  _MemoryModelDictionaryStore() : super(Directory.systemTemp);

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory.systemTemp);

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory.systemTemp);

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
  _MemoryRunCatalogStore() : super(Directory.systemTemp);

  @override
  Future<RunCatalog> loadCatalog() async => RunCatalog.empty;

  @override
  Future<void> saveCatalog(RunCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _FakeDomainContractsAiService implements SpecAiService {
  _FakeDomainContractsAiService(this.responses);

  final List<Map<String, Object?>> responses;
  final List<String> prompts = <String>[];
  final List<List<String>> offeredToolNames = <List<String>>[];
  int _index = 0;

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
  }) async* {
    prompts.add(prompt);
    offeredToolNames.add([for (final t in tools) t.name]);
    final response = responses[_index < responses.length ? _index++ : 0];
    final payload = jsonEncode(response);
    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

DomainCatalog _sampleCatalog() {
  var contracts = DomainContracts.parse(
    'models:\n'
    '  CustomerProfile: model\n'
    '  CustomerAddress: part\n'
    'components:\n'
    '  ErrorResponse: component\n'
    'dto:\n'
    '  CreateCustomerProfileDto: createxdto\n'
    '  CustomerProfileResponseDto: xresponsedto\n',
  );
  final customer = contracts.groups[0].children[0];
  final address = contracts.groups[0].children[1];
  final createDto = contracts.groups[2].children[0];

  contracts = contracts
      .patch(contracts.source, {
        customer.id: ContractDetails(
          title: 'Profil Client',
          version: '1.0.0',
          serviceId: 'svc_rcu',
          states: const {
            ContractStage.design: ContractStatus.done,
            ContractStage.validation: ContractStatus.inProgress,
          },
        ),
        address.id: ContractDetails(
          title: 'Adresse Client',
          version: '0.1.0',
          serviceId: 'svc_rcu',
        ),
        createDto.id: ContractDetails(
          title: 'Création CustomerProfile',
          version: '0.1.0',
          serviceId: 'svc_rcu',
        ),
      })
      .withModel(
        customer.id,
        object: BusinessObjectSpec(
          id: customer.id,
          name: 'Profil Client',
          technicalName: 'CustomerProfile',
          attributes: [
            BusinessAttribute(
              id: 'attr_id',
              name: 'customerId',
              type: BusinessAttributeType.uuid,
              required: true,
            ),
          ],
        ),
      );

  return DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_rcu',
        domainCode: 'rcu-clients',
        name: 'Référentiel Clients',
        contracts: contracts,
      ),
    ],
    microservices: [
      Microservice(
        id: 'svc_rcu',
        domainId: 'dom_rcu',
        serviceCode: 'api-rest-rcu-v2',
        name: 'API REST RCU v2',
        kind: DomainSystemKind.microservice,
      ),
    ],
  );
}

void main() {
  group('DomainContracts.catalogChatMessages persistence', () {
    test('sérialise, recharge et préserve catalogChatMessages après patch/edit', () {
      var doc = DomainContracts.parse('models:\n  Customer: model\n');
      doc = doc.withCatalogChatMessages([
        SpecChatMessage(id: 'u1', isUser: true, text: 'Audite le catalogue'),
        SpecChatMessage(
          id: 'a1',
          isUser: false,
          text: 'Catalogue audité.',
          appliedPatchSummary: '1 état(s) modifié(s)',
        ),
      ]);

      final reloaded = DomainContracts.fromJson(doc.toJson());
      expect(reloaded.catalogChatMessages, hasLength(2));
      expect(reloaded.catalogChatMessages.last.appliedPatchSummary, '1 état(s) modifié(s)');

      // Préservé après patch DSL et edit de détail
      final patched = reloaded.patch('models:\n  Customer: model\n  Order: model\n');
      expect(patched.catalogChatMessages, hasLength(2));
      final customer = patched.groups.first.children.first;
      final edited = patched.edit(
        customer,
        'part',
        ContractDetails(
          title: 'Client',
          states: const {ContractStage.design: ContractStatus.done},
        ),
      );
      expect(edited.catalogChatMessages, hasLength(2));
    });
  });

  group('DomainContractsAiAgent.applyPatch & applyStateUpdates', () {
    test('ajoute, retype, renomme (en préservant les attributs), supprime et met à jour les états en masse', () {
      final catalog = _sampleCatalog();
      final domain = catalog.domains.first;
      final services = catalog.backendServicesForDomain(domain.id);
      final initialDoc = domain.contracts!;
      final customerBefore = initialDoc.groups[0].children[0];

      final result = DomainContractsAiAgent.applyPatch(
        initialDoc,
        backendServices: services,
        defaultServiceId: 'svc_rcu',
        patch: <String, Object?>{
          'contracts': [
            {
              'group': 'dto',
              'name': 'PatchCustomerProfileDto',
              'type': 'updatexdto',
              'title': 'Mise à jour partielle CustomerProfile',
              'version': '1.0.0',
              'service': 'api-rest-rcu-v2',
              'states': {'design': 'done', 'validation': 'inProgress'},
            },
            {
              'id': customerBefore.id,
              'group': 'models',
              'name': 'CustomerAccount',
              'type': 'model',
              'title': 'Compte Client',
            },
          ],
          'updateStates': [
            {
              'matchGroup': 'dto',
              'states': {'design': 'done', 'code': 'inProgress'},
              'version': '1.1.0',
            },
          ],
          'removeContracts': ['components.ErrorResponse'],
        },
      );

      expect(result.hasChanges, isTrue);
      expect(result.addedContracts, 1);
      expect(result.updatedContracts, 1);
      expect(result.removedContracts, 1);
      expect(result.stateUpdatedContracts, 3);

      final next = result.document;
      // ErrorResponse supprimé
      expect(
        next.groups.expand((g) => g.children).any((n) => n.name == 'ErrorResponse'),
        isFalse,
      );
      // CustomerProfile renommé en CustomerAccount avec ses attributs préservés
      final renamed = next.groups
          .expand((g) => g.children)
          .firstWhere((n) => n.name == 'CustomerAccount');
      expect(next.objectFor(renamed).attributes, hasLength(1));
      expect(next.details[renamed.id]?.title, 'Compte Client');
      expect(
        next.details[renamed.id]?.states[ContractStage.design],
        ContractStatus.done,
      );

      // Tous les DTOs mis à jour en masse (version 1.1.0, design=done, code=inProgress)
      final dtoGroup = next.groups.firstWhere((g) => g.name == 'dto');
      expect(dtoGroup.children.map((c) => c.name), contains('PatchCustomerProfileDto'));
      for (final dto in dtoGroup.children) {
        final detail = next.details[dto.id]!;
        expect(detail.version, '1.1.0');
        expect(detail.states[ContractStage.design], ContractStatus.done);
        expect(detail.states[ContractStage.code], ContractStatus.inProgress);
      }
      // PatchCustomerProfileDto a conservé validation=inProgress (fusion partielle)
      final patchDto = dtoGroup.children.firstWhere(
        (c) => c.name == 'PatchCustomerProfileDto',
      );
      expect(
        next.details[patchDto.id]!.states[ContractStage.validation],
        ContractStatus.inProgress,
      );
    });
  });

  group('Outils IA catalogue Modèles & Contrats', () {
    test('inspect_domain_contracts_catalog, audit_domain_contracts_catalog et update_domain_contract_states', () async {
      var catalog = _sampleCatalog();
      final registry = SpecForgeToolRegistry.build(
        readProject: () => null,
        readDomainCatalog: () => catalog,
        readActiveDesignDomainId: () => 'dom_rcu',
        onUpdateDomainContracts: (domainId, updated) async {
          catalog = catalog.copyWith(
            domains: [
              for (final d in catalog.domains)
                if (d.id == domainId) d.copyWith(contracts: updated) else d,
            ],
          );
        },
        toolNames: DomainContractsAiAgent.workspaceToolNames,
      );

      // 1. inspect_domain_contracts_catalog filtré par étape/statut
      final inspectRes = await registry.execute(
        VibeToolCall(
          id: 'c1',
          name: 'inspect_domain_contracts_catalog',
          arguments: const <String, Object?>{
            'group': 'models',
            'stage': 'design',
            'status': 'done',
          },
        ),
      );
      expect(inspectRes.isError, isFalse);
      expect(inspectRes.data['matchedCount'], 1);
      final matchedList = inspectRes.data['contracts'] as List;
      expect((matchedList.first as Map)['name'], 'CustomerProfile');

      // 2. audit_domain_contracts_catalog détecte titres / attributs / Couche Domain manquants
      final auditRes = await registry.execute(
        VibeToolCall(
          id: 'c2',
          name: 'audit_domain_contracts_catalog',
          arguments: const <String, Object?>{},
        ),
      );
      expect(auditRes.isError, isFalse);
      expect(auditRes.data['totalContracts'], 5);
      expect((auditRes.data['missingTitles'] as List), contains('components.ErrorResponse'));
      expect((auditRes.data['missingDomainLayer'] as List), contains('models.CustomerProfile'));

      // 3. update_domain_contract_states modifie en masse et persiste
      final updateRes = await registry.execute(
        VibeToolCall(
          id: 'c3',
          name: 'update_domain_contract_states',
          arguments: const <String, Object?>{
            'contracts': ['CustomerProfile', 'CustomerAddress'],
            'states': {'validation': 'done', 'code': 'inProgress'},
            'version': '2.0.0',
          },
        ),
      );
      expect(updateRes.isError, isFalse);
      expect(updateRes.data['updatedCount'], 2);

      final persisted = catalog.domains.first.contracts!;
      for (final node in persisted.groups.first.children) {
        final d = persisted.details[node.id]!;
        expect(d.version, '2.0.0');
        expect(d.states[ContractStage.validation], ContractStatus.done);
        expect(d.states[ContractStage.code], ContractStatus.inProgress);
      }
      // CustomerProfile a gardé design = done (fusion partielle)
      final cust = persisted.groups.first.children.firstWhere(
        (n) => n.name == 'CustomerProfile',
      );
      expect(
        persisted.details[cust.id]!.states[ContractStage.design],
        ContractStatus.done,
      );
    });
  });

  group('ModelsContractsView + DomainContractsChatPane widget tests', () {
    testWidgets(
      'affiche le chat IA, les actions rapides, la modale états en masse, le toggle 1-clic et applique un tour IA (outil + patch)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1480, 940));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fakeAi = _FakeDomainContractsAiService([
          {
            'message': 'J’ai ajouté le DTO de liste et passé tous les DTOs en Conception terminée.',
            'askUser': null,
            'specPatch': {
              'contracts': [
                {
                  'group': 'dto',
                  'name': 'CustomerProfileListItemDto',
                  'type': 'xlistitemdto',
                  'title': 'Ligne liste CustomerProfile',
                  'version': '1.0.0',
                },
              ],
              'updateStates': [
                {
                  'matchGroup': 'dto',
                  'states': {'design': 'done'},
                },
              ],
            },
          },
        ]);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleCatalog()),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          runCatalogStore: _MemoryRunCatalogStore(),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ModelsContractsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Chat IA + barre d'actions rapides visibles
        expect(
          find.byKey(const ValueKey('domain-contracts-chat-pane')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('domain-contracts-chat-quick-actions')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('domain-contracts-qa-audit')), findsOneWidget);
        expect(find.byKey(const ValueKey('domain-contracts-qa-states')), findsOneWidget);

        // 2. Clic direct 1-clic sur l'icône d'état `code` de CustomerProfile (pending -> inProgress)
        final codeIcon = find.byKey(
          const ValueKey('state-models.CustomerProfile-code'),
        );
        expect(codeIcon, findsOneWidget);
        await tester.tap(codeIcon);
        await tester.pumpAndSettle();

        var doc = controller.domainCatalog.domains.first.contracts!;
        var customer = doc.groups.first.children.firstWhere(
          (n) => n.name == 'CustomerProfile',
        );
        expect(
          doc.details[customer.id]!.states[ContractStage.code],
          ContractStatus.inProgress,
        );

        // 3. Action rapide « États des objets… » -> changement d'état en masse direct sur la rubrique `models`
        await tester.tap(find.byKey(const ValueKey('domain-contracts-qa-states')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-contracts-bulk-states-dialog')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('bulk-scope-group')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('bulk-stage-validation-done')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('bulk-states-apply-btn')));
        await tester.pumpAndSettle();

        doc = controller.domainCatalog.domains.first.contracts!;
        for (final node in doc.groups.first.children) {
          expect(
            doc.details[node.id]!.states[ContractStage.validation],
            ContractStatus.done,
          );
        }

        // 4. Envoi d'un tour IA via l'action rapide « Compléter DTOs »
        final address = doc.groups.first.children.firstWhere(
          (n) => n.name == 'CustomerAddress',
        );
        for (final id in [customer.id, address.id]) {
          final focusButton = find.descendant(
            of: find.byWidgetPredicate(
              (widget) => widget is SpecChatFocusToggle && widget.itemId == id,
            ),
            matching: find.byType(SpecChatFocusButton),
          );
          await tester.tap(focusButton);
          await tester.pumpAndSettle();
        }
        expect(find.textContaining('Focus IA (2)'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('domain-contracts-qa-dtos')));
        await tester.pumpAndSettle();

        expect(fakeAi.prompts, hasLength(1));
        expect(
          fakeAi.prompts.single,
          contains(
            '- models.CustomerProfile (id: ${customer.id})\n'
            '- models.CustomerAddress (id: ${address.id})',
          ),
        );
        expect(
          fakeAi.offeredToolNames.first,
          containsAll(<String>[
            'inspect_domain_contracts_catalog',
            'update_domain_contract_states',
            'audit_domain_contracts_catalog',
          ]),
        );

        doc = controller.domainCatalog.domains.first.contracts!;
        final dtoGroup = doc.groups.firstWhere((g) => g.name == 'dto');
        expect(
          dtoGroup.children.map((c) => c.name),
          contains('CustomerProfileListItemDto'),
        );
        for (final dto in dtoGroup.children) {
          expect(
            doc.details[dto.id]!.states[ContractStage.design],
            ContractStatus.done,
          );
        }
        expect(doc.catalogChatMessages, hasLength(2));

        // 5. Repli & déploiement du chat IA
        await tester.tap(find.byKey(const ValueKey('domain-contracts-chat-collapse')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-contracts-chat-collapsed')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('domain-contracts-chat-expand')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-contracts-chat-pane')),
          findsOneWidget,
        );
      },
    );

    testWidgets('affiche la page avant de monter le catalogue et le DSL', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1480, 940));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(_sampleCatalog()),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        runCatalogStore: _MemoryRunCatalogStore(),
        aiService: _FakeDomainContractsAiService(const []),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModelsContractsView(
              controller: controller,
              onBack: () {},
              onManageDomains: () {},
            ),
          ),
        ),
      );
      final loading = find.byKey(
        const ValueKey('domain-contracts-tree-loading'),
      );
      expect(
        find.byKey(const ValueKey('domain-contracts-chat-pane')),
        findsOneWidget,
      );
      expect(loading, findsOneWidget);
      expect(find.byType(SuperTreeView), findsNothing);
      expect(find.byType(SuperCode), findsNothing);

      await tester.pump();
      expect(loading, findsNothing);
      expect(find.byType(SuperTreeView), findsOneWidget);
      expect(find.byType(SuperCode), findsNothing);

      await tester.pump();
      expect(find.byType(SuperCode), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets(
      'masque le chat IA lorsque SpecForgePrism.showAiChat vaut false',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1480, 940));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleCatalog()),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          runCatalogStore: _MemoryRunCatalogStore(),
          aiService: _FakeDomainContractsAiService(const []),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        final prismController = SpecForgePrismController()
          ..setShowAiChat(false);
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: ModelsContractsView(
                  controller: controller,
                  onBack: () {},
                  onManageDomains: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('domain-contracts-chat-pane')),
          findsNothing,
        );
      },
    );
  });
}
