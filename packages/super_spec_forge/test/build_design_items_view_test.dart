 import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:yaml/yaml.dart';

import 'classic_menu.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_build_items_store'));

  SpecForgeProject? activeProject;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    activeProject = project;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      activeProject?.id == projectId ? activeProject : null;

  @override
  Future<void> deleteProject(String projectId) async {
    if (activeProject?.id == projectId) activeProject = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => activeProject?.id;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_build_items_store'));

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
  _MemoryCompanyGlossaryStore() : super(Directory('memory_build_items_store'));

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
  _MemoryModelDictionaryStore() : super(Directory('memory_build_items_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_build_items_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard rateCard) async {}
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

Future<void> _waitForPromptsExportIdle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
    final stillExporting = find
        .descendant(
          of: find.byKey(const ValueKey('build-export-selected-prompts-btn')),
          matching: find.byType(CircularProgressIndicator),
        )
        .evaluate()
        .isNotEmpty;
    if (!stillExporting) break;
  }
  await tester.pumpAndSettle();
}

Future<List<File>> _exportPromptsInDialog(
  WidgetTester tester, {
  required Directory targetDir,
  bool enterPath = true,
  bool useBrowseButton = false,
}) async {
  await tester.tap(
    find.byKey(const ValueKey('build-export-selected-prompts-btn')),
  );
  await tester.pumpAndSettle();
  expect(
    find.byKey(const ValueKey('build-export-prompts-dialog')),
    findsOneWidget,
  );
  if (useBrowseButton) {
    await tester.tap(
      find.byKey(const ValueKey('build-export-prompts-browse-btn')),
    );
    await tester.pumpAndSettle();
  } else if (enterPath) {
    await tester.enterText(
      find.byKey(const ValueKey('build-export-prompts-dir-field')),
      targetDir.path,
    );
    await tester.pumpAndSettle();
  }
  await tester.tap(
    find.byKey(const ValueKey('build-export-prompts-confirm-btn')),
  );
  await _waitForPromptsExportIdle(tester);
  if (!targetDir.existsSync()) return const <File>[];
  final files =
      targetDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.md'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return files;
}

String _combineExportedContents(List<File> files) =>
    files.map((f) => f.readAsStringSync()).join('\n');

Future<void> _clearDefaultCodeReadyFilter(WidgetTester tester) async {
  final codeReadyChip = find.byKey(const ValueKey('build-filter-code-ready'));
  expect(codeReadyChip, findsOneWidget);
  await tester.tap(codeReadyChip);
  await tester.pumpAndSettle();
}

FunctionalDomain _buildBillingDomain() {
  var contracts = DomainContracts.parse(
    'models:\n'
    '  Invoice: model\n'
    'components:\n'
    '  MoneyAmount: component\n'
    'dto:\n'
    '  CreateInvoiceRequest: createxdto\n'
    'message:\n'
    '  InvoiceIssuedEvent: eventxpayloaddto\n',
  );
  final invoiceNode = contracts.groups[0].children.single;
  final moneyNode = contracts.groups[1].children.single;
  contracts = contracts.edit(
    invoiceNode,
    invoiceNode.type,
    ContractDetails(
      title: 'Facture client',
      version: '1.2.0',
      states: const <ContractStage, ContractStatus>{
        ContractStage.design: ContractStatus.done,
        ContractStage.validation: ContractStatus.inProgress,
      },
    ),
  );
  contracts = contracts.withModel(
    moneyNode.id,
    object: BusinessObjectSpec(
      id: moneyNode.id,
      name: 'Montant monétaire',
      technicalName: 'MoneyAmount',
      attributes: <BusinessAttribute>[
        BusinessAttribute(
          id: 'attr_currency',
          name: 'currency',
          type: BusinessAttributeType.enumeration,
          enumValues: const <String>['EUR', 'USD'],
          required: true,
        ),
        BusinessAttribute(
          id: 'attr_val',
          name: 'value',
          type: BusinessAttributeType.number,
          required: true,
        ),
      ],
    ),
  );
  contracts = contracts.withModel(
    invoiceNode.id,
    object: BusinessObjectSpec(
      id: invoiceNode.id,
      name: 'Facture client',
      technicalName: 'Invoice',
      aggregateRoot: true,
      attributes: <BusinessAttribute>[
        BusinessAttribute(
          id: 'attr_amount',
          name: 'totalAmount',
          type: BusinessAttributeType.number,
          required: true,
          constraints: '> 0',
          schemaConstraints: JsonSchemaConstraints(exclusiveMinimum: 0),
        ),
        BusinessAttribute(
          id: 'attr_money_ref',
          name: 'amountDetail',
          type: BusinessAttributeType.reference,
          referenceObjectId: moneyNode.id,
          required: true,
        ),
      ],
    ),
  );
  contracts = contracts.withDomainLayer(
    invoiceNode.id,
    layer: HexagonalDomainLayerSpec(
      invariants: <DomainInvariantSpec>[
        DomainInvariantSpec(
          id: 'inv_1',
          code: 'INV-001',
          title: 'Montant strictement positif',
          expression: 'totalAmount > 0',
          violationError: 'InvalidInvoiceAmountError',
        ),
      ],
      persistencePolicy: DomainPersistencePolicySpec(
        repositoryPortName: 'InvoiceRepository',
        concurrencyStrategy: DomainConcurrencyStrategy.optimisticVersion,
        deletionStrategy: DomainDeletionStrategy.softDelete,
      ),
    ),
  );

  final orchestration = UseCaseOrchestrationSpec(
    useCases: <ApplicationUseCaseSpec>[
      ApplicationUseCaseSpec(
        id: 'uc_issue_invoice',
        code: 'UC-001',
        name: 'IssueInvoice',
        title: 'Émettre une facture',
        version: '2.1.0',
        boundedContext: 'Facturation',
        cqrsType: UseCaseCqrsType.command,
        inboundPort: 'IssueInvoiceUseCase',
        outboundPorts: const <String>['InvoiceRepository'],
        triggerInputs: const <UseCaseFieldSpec>[
          UseCaseFieldSpec(name: 'invoiceId', type: 'uuid', required: true),
          UseCaseFieldSpec(
            name: 'amount',
            type: 'number',
            constraints: '> 0',
            required: true,
          ),
          UseCaseFieldSpec(
            name: 'lines',
            type: 'object',
            isArray: true,
            required: true,
            children: <UseCaseFieldSpec>[
              UseCaseFieldSpec(name: 'sku', type: 'string', required: true),
              UseCaseFieldSpec(name: 'qty', type: 'integer', required: true),
            ],
          ),
          UseCaseFieldSpec(
            name: 'note',
            type: 'string',
            nullable: true,
            required: false,
          ),
        ],
        outputs: const <UseCaseFieldSpec>[
          UseCaseFieldSpec(
            name: 'invoiceNumber',
            type: 'string',
            required: true,
          ),
          UseCaseFieldSpec(
            name: 'status',
            type: 'enumeration',
            enumValues: <String>['ISSUED', 'PENDING'],
            required: true,
          ),
        ],
        scenarios: <UseCaseScenarioSpec>[
          UseCaseScenarioSpec(
            id: 'scn_1',
            name: 'Émission nominale',
            given: const <String>['Un client actif'],
            when: const <String>['IssueInvoice est exécuté'],
            then: const <String>['La facture est créée et publiée'],
          ),
        ],
        states: const <ContractStage, ContractStatus>{
          ContractStage.design: ContractStatus.done,
          ContractStage.code: ContractStatus.inProgress,
        },
      ),
    ],
    sagas: <OrchestrationSagaSpec>[
      OrchestrationSagaSpec(
        id: 'saga_invoice_settlement',
        code: 'SAGA-001',
        name: 'InvoiceSettlementSaga',
        title: 'Règlement facture',
        version: '0.4.2',
        boundedContexts: const <String>['Facturation', 'Paiement'],
        coordinationMode: SagaCoordinationMode.orchestration,
        correlationKey: 'invoiceId',
        mermaidDiagram: 'sequenceDiagram\n  Facturation->>Paiement: charge()',
        compensationMatrix: const <SagaCompensationRow>[
          SagaCompensationRow(
            id: 'comp_1',
            step: '1. Réservation crédit',
            nominalAction: 'reserveCredit()',
            compensationAction: 'releaseCredit()',
            rollbackTrigger: 'PaymentRejected',
          ),
        ],
        states: const <ContractStage, ContractStatus>{
          ContractStage.design: ContractStatus.inProgress,
        },
      ),
    ],
  );

  return FunctionalDomain(
    id: 'dom_billing',
    domainCode: 'billing',
    name: 'Facturation',
    contracts: contracts,
    useCaseOrchestration: orchestration,
  );
}

FunctionalDomain _buildLogisticsDomain() {
  final contracts = DomainContracts.parse(
    'models:\n'
    '  Shipment: model\n'
    'components:\n'
    'dto:\n'
    'message:\n',
  );
  return FunctionalDomain(
    id: 'dom_logistics',
    domainCode: 'logistics',
    name: 'Logistique',
    contracts: contracts,
  );
}

SpecForgeController _createController([DomainCatalog? catalog]) =>
    SpecForgeController(
      store: _MemorySpecProjectStore(),
      domainCatalogStore: _MemoryDomainCatalogStore(catalog),
      glossaryStore: _MemoryCompanyGlossaryStore(),
      modelDictionaryStore: _MemoryModelDictionaryStore(),
      enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
      aiService: _NoopSpecAiService(),
    );

void main() {
  group('BuildDomainDesignItems — projection et filtres', () {
    test('extrait toutes les entrées de DomainContracts, les Use Cases et les Sagas avec leurs états', () {
      final domain = _buildBillingDomain();
      final projection = BuildDomainDesignItems.fromDomain(domain);

      expect(projection.domainId, 'dom_billing');
      expect(projection.models, hasLength(4));
      expect(
        projection.models.map((m) => '${m.name}:${m.primaryBadge}'),
        containsAll(<String>[
          'Invoice:model',
          'MoneyAmount:component',
          'CreateInvoiceRequest:createxdto',
          'InvoiceIssuedEvent:eventxpayloaddto',
        ]),
      );

      final invoice = projection.models.firstWhere((m) => m.name == 'Invoice');
      expect(invoice.subtitle, 'Facture client');
      expect(invoice.secondaryBadge, 'v1.2.0');
      expect(invoice.statusOf(ContractStage.design), ContractStatus.done);
      expect(
        invoice.statusOf(ContractStage.validation),
        ContractStatus.inProgress,
      );
      expect(invoice.statusOf(ContractStage.code), ContractStatus.pending);

      expect(projection.useCases, hasLength(1));
      expect(projection.useCases.single.name, 'IssueInvoice');
      expect(projection.useCases.single.version, '2.1.0');
      expect(projection.useCases.single.primaryBadge, 'UC-001');
      expect(projection.useCases.single.secondaryBadge, 'Command · v2.1.0');
      expect(
        projection.useCases.single.statusOf(ContractStage.code),
        ContractStatus.inProgress,
      );

      expect(projection.sagas, hasLength(1));
      expect(projection.sagas.single.name, 'InvoiceSettlementSaga');
      expect(projection.sagas.single.version, '0.4.2');
      expect(projection.sagas.single.primaryBadge, 'SAGA-001');
      expect(projection.sagas.single.secondaryBadge, 'Orchestration · v0.4.2');
      expect(
        projection.sagas.single.statusOf(ContractStage.design),
        ContractStatus.inProgress,
      );
    });

    test('filtre par texte, catégorie, étape et statut d’avancement', () {
      final projection = BuildDomainDesignItems.fromDomain(
        _buildBillingDomain(),
      );

      expect(
        projection.filterItems(
          BuildDesignItemKind.model,
          query: 'facture client',
        ),
        hasLength(1),
      );
      expect(
        projection.filterItems(
          BuildDesignItemKind.model,
          kindFilter: BuildDesignItemKind.saga,
        ),
        isEmpty,
      );
      expect(
        projection.filterItems(
          BuildDesignItemKind.useCase,
          stageFilter: ContractStage.code,
          statusFilter: ContractStatus.inProgress,
        ),
        hasLength(1),
      );
      expect(
        projection.filterItems(
          BuildDesignItemKind.model,
          stageFilter: ContractStage.code,
        ),
        isEmpty,
      );
      expect(
        projection.filterItems(
          BuildDesignItemKind.model,
          statusFilter: ContractStatus.done,
        ),
        hasLength(1),
      );
    });

    test('filtre par flags individuels sur les 4 étapes et preset Code ready', () {
      var contracts = DomainContracts.parse(
        'models:\n'
        '  ReadyPendingCode: model\n'
        '  ReadyInProgressCode: model\n'
        '  AlreadyCoded: model\n'
        '  NotValidated: model\n',
      );
      final readyPending = contracts.groups[0].children[0];
      final readyInProgress = contracts.groups[0].children[1];
      final alreadyCoded = contracts.groups[0].children[2];
      final notValidated = contracts.groups[0].children[3];
      contracts = contracts
          .edit(
            readyPending,
            readyPending.type,
            ContractDetails(
              states: const <ContractStage, ContractStatus>{
                ContractStage.design: ContractStatus.done,
                ContractStage.validation: ContractStatus.done,
              },
            ),
          )
          .edit(
            readyInProgress,
            readyInProgress.type,
            ContractDetails(
              states: const <ContractStage, ContractStatus>{
                ContractStage.design: ContractStatus.done,
                ContractStage.validation: ContractStatus.done,
                ContractStage.code: ContractStatus.inProgress,
              },
            ),
          )
          .edit(
            alreadyCoded,
            alreadyCoded.type,
            ContractDetails(
              states: const <ContractStage, ContractStatus>{
                ContractStage.design: ContractStatus.done,
                ContractStage.validation: ContractStatus.done,
                ContractStage.code: ContractStatus.done,
                ContractStage.delivery: ContractStatus.inProgress,
              },
            ),
          )
          .edit(
            notValidated,
            notValidated.type,
            ContractDetails(
              states: const <ContractStage, ContractStatus>{
                ContractStage.design: ContractStatus.done,
                ContractStage.validation: ContractStatus.inProgress,
              },
            ),
          );

      final domain = FunctionalDomain(
        id: 'dom_flags',
        domainCode: 'flags',
        name: 'Flags',
        contracts: contracts,
      );
      final projection = BuildDomainDesignItems.fromDomain(domain);

      expect(projection.codeReadyCount, 2);
      expect(
        projection
            .filterItems(
              BuildDesignItemKind.model,
              stageFlags: BuildDomainDesignItems.codeReadyStageFlags,
            )
            .map((i) => i.name),
        equals(<String>['ReadyPendingCode', 'ReadyInProgressCode']),
      );
      expect(
        projection
            .filterItems(
              BuildDesignItemKind.model,
              stageFlags: const <ContractStage, BuildStageFlagFilter>{
                ContractStage.design: BuildStageFlagFilter.done,
                ContractStage.validation: BuildStageFlagFilter.done,
                ContractStage.code: BuildStageFlagFilter.pending,
              },
            )
            .map((i) => i.name),
        equals(<String>['ReadyPendingCode']),
      );
      expect(
        projection
            .filterItems(
              BuildDesignItemKind.model,
              stageFlags: const <ContractStage, BuildStageFlagFilter>{
                ContractStage.delivery: BuildStageFlagFilter.inProgress,
              },
            )
            .map((i) => i.name),
        equals(<String>['AlreadyCoded']),
      );
    });

    test('BuildHexaPromptGenerator génère 4 prompts pour un Modèle, 2 pour Use Case / Saga et 2x6 autonomes Outbound / Inbound / Boilerplate / Dev Tools / Check Integration / Playground', () {
      final domain = _buildBillingDomain();
      final projection = BuildDomainDesignItems.fromDomain(domain);
      final invoiceItem = projection.models.firstWhere(
        (m) => m.name == 'Invoice',
      );
      final useCaseItem = projection.useCases.single;
      final sagaItem = projection.sagas.single;

      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[domain],
        auditLog: <AuditLogEntry>[
          AuditLogEntry(
            id: 'aud_1',
            recordedAt: DateTime.utc(2026, 3, 10),
            actorUsername: 'architect',
            domainId: domain.id,
            actionType: DomainAuditAction.create,
            details: 'Création Facturation',
          ),
        ],
        updatedAt: DateTime.utc(2026, 11, 24),
      );

      final groups = BuildHexaPromptGenerator.generateGroups(
        domain: domain,
        selectedItems: <BuildDesignItem>[invoiceItem, useCaseItem, sagaItem],
        catalog: catalog,
      );

      expect(groups, hasLength(9));
      expect(groups[3].standaloneSection, BuildTechStackSection.outbound);
      expect(groups[3].item, isNull);
      expect(groups[4].standaloneSection, BuildTechStackSection.inbound);
      expect(groups[4].item, isNull);
      expect(groups[5].standaloneSection, BuildTechStackSection.boilerplate);
      expect(groups[5].item, isNull);
      expect(groups[6].standaloneSection, BuildTechStackSection.devTools);
      expect(groups[6].item, isNull);
      expect(
        groups[7].standaloneSection,
        BuildTechStackSection.checkIntegration,
      );
      expect(groups[7].item, isNull);
      expect(groups[8].standaloneSection, BuildTechStackSection.playground);
      expect(groups[8].item, isNull);

      // Vérifie la validité YAML et le schéma d'en-tête sur les 20 variantes de prompts.
      final allGenerated = groups.expand((g) => g.prompts).toList();
      expect(allGenerated, hasLength(20));
      expect(
        allGenerated.map((p) {
          final rawYaml = BuildHexaPromptGenerator.extractYamlHeader(
            p.promptMarkdown,
          );
          expect(rawYaml, isNotNull);
          expect(p.promptMarkdown.startsWith('```yaml\nkind: '), isTrue);
          final parsed = loadYaml(rawYaml!) as YamlMap;
          expect(parsed['domain'], 'billing');
          expect(parsed['owner'], 'billing-team');
          expect(parsed['status'], 'approved');
          expect((parsed['description'] as String).trim(), isNotEmpty);
          expect((parsed['tags'] as YamlList), isNotEmpty);
          expect(parsed['security']['classification'], 'internal');
          expect(parsed['ai']['searchable'], isTrue);
          expect(parsed['ai']['embeddable'], isTrue);
          expect(parsed['generation']['architecture'], 'hexagonal');
          expect(parsed['generation']['targetAgent'], isNull);
          expect(parsed['metadata']['created'], '2026-03-10');
          expect(parsed['metadata']['updated'], '2026-11-24');
          return '${parsed['kind']}@${parsed['version']}';
        }),
        equals(const <String>[
          'model-implementation@1.2.0',
          'model-unit-test@1.2.0',
          'model-persistence-implementation@1.2.0',
          'model-persistence-unit-test@1.2.0',
          'usecase-implementation@2.1.0',
          'usecase-unit-test@2.1.0',
          'saga-implementation@0.4.2',
          'saga-unit-test@0.4.2',
          'outbound-implementation@1.0.0',
          'outbound-unit-test@1.0.0',
          'inbound-implementation@1.0.0',
          'inbound-unit-test@1.0.0',
          'boilerplate-implementation@1.0.0',
          'boilerplate-unit-test@1.0.0',
          'dev-tools-implementation@1.0.0',
          'dev-tools-unit-test@1.0.0',
          'check-integration-implementation@1.0.0',
          'check-integration-unit-test@1.0.0',
          'playground-implementation@1.0.0',
          'playground-unit-test@1.0.0',
        ]),
      );

      final persistenceYaml = loadYaml(
        BuildHexaPromptGenerator.extractYamlHeader(
          groups[0].prompts[2].promptMarkdown,
        )!,
      ) as YamlMap;
      expect(persistenceYaml['name'], 'invoice-persistence-implementation');
      expect(persistenceYaml['generation']['layer'], 'infrastructure');
      expect(
        persistenceYaml['generation']['repositoryPort'],
        'InvoiceRepository',
      );

      List<Map<String, Object?>> extractJsonBlocks(String markdown) {
        final matches = RegExp(r'```json\n([\s\S]*?)\n```')
            .allMatches(markdown);
        return [
          for (final m in matches)
            (jsonDecode(m.group(1)!) as Map<String, Object?>),
        ];
      }

      // Modèle : Domain (Impl + TU) + Persistance (Impl + TU) intègrent tous le JSON Schema
      // Draft 2020-12 avec résolution des références (MoneyAmount), sans puces texte.
      expect(
        groups[0].prompts.map((p) => (p.section, p.role)),
        equals(const <(BuildTechStackSection, BuildHexaPromptRole)>[
          (BuildTechStackSection.domain, BuildHexaPromptRole.implementation),
          (BuildTechStackSection.domain, BuildHexaPromptRole.unitTest),
          (
            BuildTechStackSection.persistence,
            BuildHexaPromptRole.implementation,
          ),
          (BuildTechStackSection.persistence, BuildHexaPromptRole.unitTest),
        ]),
      );
      for (final modelPrompt in groups[0].prompts) {
        expect(
          modelPrompt.promptMarkdown,
          isNot(contains('- `totalAmount` :')),
        );
        final blocks = extractJsonBlocks(modelPrompt.promptMarkdown);
        expect(blocks, hasLength(1));
        final schema = blocks.single;
        expect(
          schema[r'$schema'],
          'https://json-schema.org/draft/2020-12/schema',
        );
        expect(schema['title'], 'Invoice');
        expect(schema['type'], 'object');
        expect(
          schema['required'],
          containsAll(<String>['totalAmount', 'amountDetail']),
        );
        final props = schema['properties'] as Map<String, Object?>;
        final totalAmount = props['totalAmount'] as Map<String, Object?>;
        expect(totalAmount['type'], 'number');
        expect(totalAmount['exclusiveMinimum'], 0);
        final amountDetail = props['amountDetail'] as Map<String, Object?>;
        expect(amountDetail['x-reference'], 'MoneyAmount');
        final resolvedProps =
            amountDetail['properties'] as Map<String, Object?>;
        expect(
          (resolvedProps['currency'] as Map<String, Object?>)['enum'],
          equals(const <String>['EUR', 'USD']),
        );
      }
      expect(
        groups[0].prompts[0].promptMarkdown,
        allOf(contains('Architecture Hexagonale'), contains('INV-001')),
      );
      expect(
        groups[0].prompts[1].promptMarkdown,
        contains('InvalidInvoiceAmountError'),
      );
      expect(
        groups[0].prompts[2].promptMarkdown,
        allOf(
          contains('InvoiceRepository'),
          contains('Verrouillage optimiste'),
          contains('Suppression logique'),
        ),
      );
      expect(
        groups[0].prompts[3].promptMarkdown,
        allOf(
          contains('Tests Unitaires Persistance'),
          contains('InvoiceRepository'),
        ),
      );

      // Use Case : Implémentation contient les JSON Schemas stricts Input & Output + Tests unitaires.
      expect(
        groups[1].prompts.map((p) => p.role),
        equals(const <BuildHexaPromptRole>[
          BuildHexaPromptRole.implementation,
          BuildHexaPromptRole.unitTest,
        ]),
      );
      final ucImplMd = groups[1].prompts[0].promptMarkdown;
      expect(
        ucImplMd,
        allOf(
          contains('IssueInvoiceUseCase'),
          contains('InvoiceRepository'),
          isNot(contains('- `invoiceId` :')),
          isNot(contains('- `invoiceNumber` :')),
        ),
      );
      final ucSchemas = extractJsonBlocks(ucImplMd);
      expect(ucSchemas, hasLength(2));

      final inputSchema = ucSchemas[0];
      expect(
        inputSchema[r'$schema'],
        'https://json-schema.org/draft/2020-12/schema',
      );
      expect(inputSchema['title'], 'IssueInvoiceInput');
      expect(inputSchema['additionalProperties'], isFalse);
      expect(
        inputSchema['required'],
        equals(const <String>['invoiceId', 'amount', 'lines']),
      );
      final inProps = inputSchema['properties'] as Map<String, Object?>;
      expect((inProps['invoiceId'] as Map<String, Object?>)['format'], 'uuid');
      expect(
        (inProps['amount'] as Map<String, Object?>)['exclusiveMinimum'],
        0,
      );
      expect(
        (inProps['note'] as Map<String, Object?>)['type'],
        equals(const <String>['string', 'null']),
      );
      final linesSchema = inProps['lines'] as Map<String, Object?>;
      expect(linesSchema['type'], 'array');
      final lineItems = linesSchema['items'] as Map<String, Object?>;
      expect(lineItems['additionalProperties'], isFalse);
      expect(lineItems['required'], equals(const <String>['sku', 'qty']));

      final outputSchema = ucSchemas[1];
      expect(outputSchema['title'], 'IssueInvoiceOutput');
      expect(outputSchema['additionalProperties'], isFalse);
      expect(
        outputSchema['required'],
        equals(const <String>['invoiceNumber', 'status']),
      );
      final outProps = outputSchema['properties'] as Map<String, Object?>;
      expect(
        (outProps['status'] as Map<String, Object?>)['enum'],
        equals(const <String>['ISSUED', 'PENDING']),
      );

      expect(
        groups[1].prompts[1].promptMarkdown,
        contains('Émission nominale'),
      );

      // Saga : Implémentation + Tests unitaires (sans persistance).
      expect(
        groups[2].prompts.map((p) => p.role),
        equals(const <BuildHexaPromptRole>[
          BuildHexaPromptRole.implementation,
          BuildHexaPromptRole.unitTest,
        ]),
      );
      expect(
        groups[2].prompts[0].promptMarkdown,
        allOf(contains('sequenceDiagram'), contains('releaseCredit()')),
      );
      expect(groups[2].prompts[1].promptMarkdown, contains('PaymentRejected'));

      // Outbound & Inbound (autonomes en fin de liste).
      expect(
        groups[3].prompts.map((p) => (p.section, p.role)),
        equals(const <(BuildTechStackSection, BuildHexaPromptRole)>[
          (BuildTechStackSection.outbound, BuildHexaPromptRole.implementation),
          (BuildTechStackSection.outbound, BuildHexaPromptRole.unitTest),
        ]),
      );
      expect(
        groups[3].prompts[0].promptMarkdown,
        contains('InvoiceIssuedEvent'),
      );
      expect(
        groups[4].prompts.map((p) => (p.section, p.role)),
        equals(const <(BuildTechStackSection, BuildHexaPromptRole)>[
          (BuildTechStackSection.inbound, BuildHexaPromptRole.implementation),
          (BuildTechStackSection.inbound, BuildHexaPromptRole.unitTest),
        ]),
      );
      expect(
        groups[4].prompts[0].promptMarkdown,
        allOf(
          contains('IssueInvoiceUseCase'),
          contains('CreateInvoiceRequest'),
        ),
      );
      expect(
        groups[5].prompts.map((p) => (p.section, p.role)),
        equals(const <(BuildTechStackSection, BuildHexaPromptRole)>[
          (
            BuildTechStackSection.boilerplate,
            BuildHexaPromptRole.implementation,
          ),
          (BuildTechStackSection.boilerplate, BuildHexaPromptRole.unitTest),
        ]),
      );
      expect(
        groups[6].prompts.map((p) => (p.section, p.role)),
        equals(const <(BuildTechStackSection, BuildHexaPromptRole)>[
          (BuildTechStackSection.devTools, BuildHexaPromptRole.implementation),
          (BuildTechStackSection.devTools, BuildHexaPromptRole.unitTest),
        ]),
      );
      expect(
        groups[7].prompts.map((p) => (p.section, p.role)),
        equals(const <(BuildTechStackSection, BuildHexaPromptRole)>[
          (
            BuildTechStackSection.checkIntegration,
            BuildHexaPromptRole.implementation,
          ),
          (
            BuildTechStackSection.checkIntegration,
            BuildHexaPromptRole.unitTest,
          ),
        ]),
      );
      expect(
        groups[7].prompts[0].promptMarkdown,
        contains('4 modèle(s)/contrat(s), 1 cas d’usage et 1 saga(s)'),
      );
      expect(
        groups[8].prompts.map((p) => (p.section, p.role)),
        equals(const <(BuildTechStackSection, BuildHexaPromptRole)>[
          (
            BuildTechStackSection.playground,
            BuildHexaPromptRole.implementation,
          ),
          (BuildTechStackSection.playground, BuildHexaPromptRole.unitTest),
        ]),
      );
      expect(groups[8].prompts[0].promptMarkdown, contains('Playground'));

      final combined = BuildHexaPromptGenerator.combinePromptsMarkdown(
        domain: domain,
        prompts: groups.expand((g) => g.prompts),
      );
      expect(combined, contains('20 prompts'));
      expect(combined, contains('Étape 1/20'));
      expect(combined, contains('Étape 20/20'));
    });
  });

  testWidgets(
    'Build : état vide sans domaine et redirection vers Gestion des domaines',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = _createController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Build'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-build-menu-view')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('build-link-agentic_prompts')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Ajoutez un domaine applicatif pour commencer.'),
        findsOneWidget,
      );
      final manageBtn = find.byKey(const ValueKey('build-manage-domains-btn'));
      expect(manageBtn, findsOneWidget);

      await tester.tap(manageBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Design › Gestion des domaines applicatifs'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('domain-manage-tech-stacks-btn')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Build : sélection par domaine, sections repliables, filtres et cycle persisté des 4 indicateurs',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final billing = _buildBillingDomain();
      final logistics = _buildLogisticsDomain();
      final controller = _createController(
        DomainCatalog(domains: <FunctionalDomain>[billing, logistics]),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Build'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('build-link-agentic_prompts')),
      );
      await tester.pumpAndSettle();
      await _clearDefaultCodeReadyFilter(tester);

      // Les puces de filtrage par catégorie ne doivent plus apparaître dans la barre d'outils.
      expect(find.byKey(const ValueKey('build-search-field')), findsOneWidget);
      expect(find.byKey(const ValueKey('build-filter-stage')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('build-filter-kind-all')),
        findsNothing,
      );
      for (final kind in BuildDesignItemKind.values) {
        expect(
          find.byKey(ValueKey('build-filter-kind-${kind.name}')),
          findsNothing,
        );
      }

      // Vérifie l'affichage des 3 sections du premier domaine (Facturation).
      expect(find.text('Modèles & Contrats (4)'), findsOneWidget);
      expect(find.text('Cas d’usage (1)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('build-section-header-saga')),
          matching: find.text('Sagas (1)'),
        ),
        findsOneWidget,
      );
      expect(find.text('Invoice'), findsOneWidget);
      expect(find.text('CreateInvoiceRequest'), findsOneWidget);
      expect(find.text('IssueInvoice'), findsOneWidget);
      expect(find.text('InvoiceSettlementSaga'), findsOneWidget);

      // Repli puis dépli de la section Modèles & Contrats.
      await tester.tap(
        find.byKey(const ValueKey('build-section-header-model')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Invoice'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('build-section-header-model')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Invoice'), findsOneWidget);

      // Le bouton « Sélection des Prompts IA » reste actif même sans item coché
      // (pour accéder aux prompts autonomes Boilerplate, Dev Tools, etc.).
      final nextPromptsBtn = find.byKey(
        const ValueKey('build-next-prompts-btn'),
      );
      expect(nextPromptsBtn, findsOneWidget);
      expect(tester.widget<FilledButton>(nextPromptsBtn).onPressed, isNotNull);
      expect(find.text('Sélection des Prompts IA'), findsOneWidget);

      // Cycle direct d'un indicateur sur un Modèle (Code : pending -> inProgress -> done)
      // sans basculer la sélection multiple de la carte parente.
      final invoiceNodeId = billing.contracts!.groups[0].children.single.id;
      final invoiceCodePhase = find.byKey(
        ValueKey('build-item-phase-model-$invoiceNodeId-code'),
      );
      await tester.tap(invoiceCodePhase);
      await tester.pumpAndSettle();
      expect(find.text('Sélection des Prompts IA'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('build-clear-selection-btn')),
        findsNothing,
      );

      var savedBilling = controller.domainCatalog.domains.firstWhere(
        (d) => d.id == 'dom_billing',
      );
      expect(
        savedBilling.contracts!.details[invoiceNodeId]!.states[ContractStage
            .code],
        ContractStatus.inProgress,
      );
      expect(savedBilling.contracts!.source, billing.contracts!.source);

      await tester.tap(invoiceCodePhase);
      await tester.pumpAndSettle();
      savedBilling = controller.domainCatalog.domains.firstWhere(
        (d) => d.id == 'dom_billing',
      );
      expect(
        savedBilling.contracts!.details[invoiceNodeId]!.states[ContractStage
            .code],
        ContractStatus.done,
      );

      // Cycle direct d'un indicateur sur un Use Case et sur une Saga.
      final ucDeliveryPhase = find.byKey(
        const ValueKey('build-item-phase-useCase-uc_issue_invoice-delivery'),
      );
      await tester.ensureVisible(ucDeliveryPhase);
      await tester.pumpAndSettle();
      await tester.tap(ucDeliveryPhase);
      await tester.pumpAndSettle();
      final sagaValidationPhase = find.byKey(
        const ValueKey(
          'build-item-phase-saga-saga_invoice_settlement-validation',
        ),
      );
      await tester.ensureVisible(sagaValidationPhase);
      await tester.pumpAndSettle();
      await tester.tap(sagaValidationPhase);
      await tester.pumpAndSettle();

      savedBilling = controller.domainCatalog.domains.firstWhere(
        (d) => d.id == 'dom_billing',
      );
      expect(
        savedBilling.useCaseOrchestration!.useCases.single.states[ContractStage
            .delivery],
        ContractStatus.inProgress,
      );
      expect(
        savedBilling.useCaseOrchestration!.sagas.single.states[ContractStage
            .validation],
        ContractStatus.inProgress,
      );

      // Recherche texte et réinitialisation des filtres.
      await tester.enterText(
        find.byKey(const ValueKey('build-search-field')),
        'Settlement',
      );
      await tester.pumpAndSettle();
      expect(find.text('InvoiceSettlementSaga'), findsOneWidget);
      expect(find.text('Invoice'), findsNothing);
      expect(find.text('IssueInvoice'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('build-filter-reset-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Invoice'), findsOneWidget);

      // Sélection multiple : 1 Modèle + 1 Use Case + 1 Saga -> active « Sélection des Prompts IA (3) ».
      final invoiceCard = find.byKey(
        ValueKey('build-item-model-$invoiceNodeId'),
      );
      await tester.ensureVisible(invoiceCard);
      await tester.pumpAndSettle();
      await tester.tap(invoiceCard);
      await tester.pumpAndSettle();
      final useCaseCard = find.byKey(
        const ValueKey('build-item-useCase-uc_issue_invoice'),
      );
      await tester.ensureVisible(useCaseCard);
      await tester.pumpAndSettle();
      await tester.tap(useCaseCard);
      await tester.pumpAndSettle();
      final sagaCard = find.byKey(
        const ValueKey('build-item-saga-saga_invoice_settlement'),
      );
      await tester.ensureVisible(sagaCard);
      await tester.pumpAndSettle();
      await tester.tap(sagaCard);
      await tester.pumpAndSettle();

      expect(find.text('Sélection des Prompts IA (3)'), findsOneWidget);

      // Ouvre la nouvelle page « Sélection des Prompts IA » avec fil d'Ariane et bouton retour AppBar.
      await tester.tap(nextPromptsBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('build-prompts-selection-page')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('build-prompts-crumb')), findsOneWidget);
      expect(
        find.text(
          'Build › ${BuildLinksView.agenticPromptsLabel} › Sélection des Prompts IA',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        findsOneWidget,
      );

      // Regroupement par élément sélectionné : 4 prompts pour Invoice, 2 pour IssueInvoice,
      // 2 pour Saga (cochés par défaut = 8) + 2x6 groupes autonomes décochés par défaut = 20 prompts.
      expect(find.text('8 / 20 prompt(s) · 9 groupe(s)'), findsOneWidget);
      expect(
        find.byKey(
          ValueKey(
            'build-prompt-card-model:$invoiceNodeId:domain:implementation',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey('build-prompt-card-model:$invoiceNodeId:domain:unitTest'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey(
            'build-prompt-card-model:$invoiceNodeId:persistence:implementation',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey(
            'build-prompt-card-model:$invoiceNodeId:persistence:unitTest',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey(
            'build-prompt-card-useCase:uc_issue_invoice:persistence:implementation',
          ),
        ),
        findsNothing,
      );
      expect(
        find.byKey(
          const ValueKey(
            'build-prompt-card-saga:saga_invoice_settlement:persistence:implementation',
          ),
        ),
        findsNothing,
      );

      // Décoche 1 prompt puis exporte les 7 prompts sélectionnés dans un dossier.
      await tester.tap(
        find.byKey(
          ValueKey('build-prompt-check-model:$invoiceNodeId:domain:unitTest'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('7 / 20 prompt(s) · 9 groupe(s)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('build-copy-selected-prompts-btn')),
        findsNothing,
      );
      expect(find.text('Exporter vers dossier (7)'), findsOneWidget);

      final exportDir = Directory.systemTemp.createTempSync(
        'ssf_build_export_7_',
      );
      addTearDown(() {
        if (exportDir.existsSync()) exportDir.deleteSync(recursive: true);
      });
      final exportedFiles = await _exportPromptsInDialog(
        tester,
        targetDir: exportDir,
      );
      expect(
        find.text('7 prompt(s) exporté(s) dans ${exportDir.path}'),
        findsOneWidget,
      );
      expect(exportedFiles, hasLength(7));
      expect(
        controller.domainCatalog.domains
            .firstWhere((d) => d.id == billing.id)
            .promptsExportDirectory,
        exportDir.path,
      );
      final combinedExported = _combineExportedContents(exportedFiles);
      expect(combinedExported, contains('InvoiceRepository'));
      for (var i = 0; i < exportedFiles.length; i++) {
        final name = SpecStorageIo.fileNameOf(exportedFiles[i].path);
        final expectedNum = (i + 1).toString().padLeft(2, '0');
        expect(
          name,
          matches(RegExp('^\\d{8}-\\d{6}-$expectedNum-[a-z0-9-]+-[a-z0-9-]+\\.md\$')),
        );
      }

      // Vérifie que les groupes autonomes Outbound, Inbound, Boilerplate, Dev Tools,
      // Check Integration et Playground sont présents en bas de la liste et désactivés par défaut.
      final promptsScrollable = find.descendant(
        of: find.byKey(const ValueKey('build-prompts-selection-page')),
        matching: find.byType(Scrollable),
      );
      for (final sectionName in const <String>[
        'outbound',
        'inbound',
        'boilerplate',
        'devTools',
        'checkIntegration',
        'playground',
      ]) {
        final groupKey = ValueKey('build-prompt-group-standalone-$sectionName');
        await tester.scrollUntilVisible(
          find.byKey(groupKey),
          400,
          scrollable: promptsScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(groupKey), findsOneWidget);

        for (final roleName in const <String>['implementation', 'unitTest']) {
          final checkFinder = find.byKey(
            ValueKey('build-prompt-check-standalone:$sectionName:$roleName'),
          );
          await tester.scrollUntilVisible(
            checkFinder,
            200,
            scrollable: promptsScrollable,
          );
          await tester.pumpAndSettle();
          expect(tester.widget<Checkbox>(checkFinder).value, isFalse);
        }
      }

      // Retour au niveau 0 via le segment parent du fil d'Ariane -> conserve la sélection (3).
      await tester.tap(find.byKey(const ValueKey('build-items-crumb')));
      await tester.pumpAndSettle();
      expect(find.text('Sélection des Prompts IA (3)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        findsOneWidget,
      );

      // Changement de domaine via le fil d'Ariane -> synchronise activeDesignDomainId.
      await tester.tap(find.byKey(const ValueKey('build-domain-crumb')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('design-domain-option-dom_logistics')),
      );
      await tester.pumpAndSettle();

      expect(controller.activeDesignDomainId, 'dom_logistics');
      expect(find.text('Shipment'), findsOneWidget);
      expect(find.text('Invoice'), findsNothing);
    },
  );

  test('BuildHexaPromptGenerator injecte la stack technique du domaine dans le YAML et en fin de chaque prompt', () {
    final billing = _buildBillingDomain().copyWith(
      techStackId: BuildTechStackProfile.defaultTsNestJsId,
    );
    final catalog = DomainCatalog(domains: <FunctionalDomain>[billing]);
    final projection = BuildDomainDesignItems.fromDomain(billing);
    final invoiceItem = projection.models.firstWhere(
      (m) => m.name == 'Invoice',
    );
    final useCaseItem = projection.useCases.single;
    final sagaItem = projection.sagas.single;

    final groups = BuildHexaPromptGenerator.generateGroups(
      domain: billing,
      selectedItems: <BuildDesignItem>[invoiceItem, useCaseItem, sagaItem],
      catalog: catalog,
    );

    final allPrompts = groups.expand((g) => g.prompts).toList();
    expect(allPrompts, hasLength(20));

    for (final prompt in allPrompts) {
      final rawYaml = BuildHexaPromptGenerator.extractYamlHeader(
        prompt.promptMarkdown,
      );
      final parsed = loadYaml(rawYaml!) as YamlMap;
      expect(parsed['generation']['stack'], 'ts-nestjs');
      expect(parsed['tags'], contains('ts-nestjs'));

      expect(
        prompt.promptMarkdown,
        contains(
          '## Extension Stack Technique & Structure des Dossiers (TypeScript / NestJS)',
        ),
      );
      expect(prompt.promptMarkdown, contains('### Stack technique'));
      expect(
        prompt.promptMarkdown,
        contains('### Structure des dossiers cible'),
      );
      expect(prompt.promptMarkdown, contains('billing'));
      expect(prompt.promptMarkdown, isNot(contains('{{domain}}')));
      expect(prompt.promptMarkdown, isNot(contains('{{module}}')));
      final hasPresetExtension = BuildTechStackProfile.tsNestJsPreset
          .extensionFor(
            prompt.section,
            prompt.role == BuildHexaPromptRole.implementation
                ? BuildTechStackSubRole.implementation
                : BuildTechStackSubRole.unitTest,
          )
          .isNotEmpty;
      if (hasPresetExtension) {
        expect(
          prompt.promptMarkdown,
          contains(
            '### Consignes spécifiques — ${prompt.section.label} (${prompt.role.label})',
          ),
        );
      } else {
        expect(
          prompt.promptMarkdown,
          isNot(
            contains(
              '### Consignes spécifiques — ${prompt.section.label} (${prompt.role.label})',
            ),
          ),
        );
      }

      // La section Documentation IA doit être présente tout à la fin de chaque prompt.
      final extIdx = prompt.promptMarkdown.indexOf(
        '## Extension Stack Technique & Structure des Dossiers',
      );
      final docIdx = prompt.promptMarkdown.indexOf('## Documentation IA');
      expect(docIdx, greaterThan(extIdx));
      expect(
        prompt.promptMarkdown,
        allOf(
          contains(
            '## Documentation IA du projet (mise à jour incrémentale & consolidation)',
          ),
          contains('du module `billing`'),
        ),
      );

      switch ((prompt.section, prompt.role)) {
        case (BuildTechStackSection.domain, BuildHexaPromptRole.implementation):
          expect(
            prompt.promptMarkdown,
            contains(
              'src/\n└── core/                # Domaine pur (DDD)\n    └── billing/',
            ),
          );
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('# Contraintes techniques :'),
              contains('# MODE STRICT - CONTRAINTES BLOQUANTES'),
              contains('src/core/billing/'),
              contains('Neverthrow'),
            ),
          );
        case (BuildTechStackSection.domain, BuildHexaPromptRole.unitTest):
          expect(
            prompt.promptMarkdown,
            contains('identique au domaine principal'),
          );
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('CONTRAINTES TESTS OBLIGATOIRES'),
              contains('npm: test:domain'),
              contains('domain/models/**/*.spec.ts'),
              contains('@ai-modification-guide'),
            ),
          );
        case (
          BuildTechStackSection.useCaseSaga,
          BuildHexaPromptRole.implementation,
        ):
          expect(
            prompt.promptMarkdown,
            contains('src/\n└── core/\n    └── billing/\n        ├── ports/\n'),
          );
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('src/core/billing/application/'),
              contains('UnitOfWorkPort.runInTransaction()'),
              contains('ApplicationEventPublisherPort.publish()'),
              contains('CommandDispatcherPort.dispatch()'),
              contains('application/commands/'),
              contains('@collaborators'),
            ),
          );
        case (BuildTechStackSection.useCaseSaga, BuildHexaPromptRole.unitTest):
          expect(
            prompt.promptMarkdown,
            contains(
              'src/\n└── core/\n    └── billing/\n        └── application/',
            ),
          );
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('CONTRAINTES TESTS OBLIGATOIRES'),
              contains('src/core/billing/application/**/*.spec.ts'),
              contains('npm: test:usecase'),
              contains('@coverage'),
              contains('compensationMatrix'),
            ),
          );
        case (
          BuildTechStackSection.outbound,
          BuildHexaPromptRole.implementation,
        ):
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('└── outbound/'),
              contains('external-api/'),
              contains('avro/'),
              contains('storage/'),
              contains('Anti-Corruption Layer'),
              contains('core/billing/ports/'),
              contains('AdapterImpl'),
            ),
          );
        case (BuildTechStackSection.outbound, BuildHexaPromptRole.unitTest):
          expect(
            prompt.promptMarkdown,
            contains('identique au domaine principal'),
          );
        case (
          BuildTechStackSection.inbound,
          BuildHexaPromptRole.implementation,
        ):
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('└── inbound/'),
              contains('dto-in/'),
              contains('dto-out/'),
              contains('route_style: restful'),
              contains('RESTful API Design Guidelines'),
              contains('DTO → Command → Handler → Domain → Response'),
            ),
          );
        case (BuildTechStackSection.inbound, BuildHexaPromptRole.unitTest):
          expect(prompt.promptMarkdown, contains('└── inbound/'));
        case (
          BuildTechStackSection.persistence,
          BuildHexaPromptRole.implementation,
        ):
          expect(
            prompt.promptMarkdown,
            contains('src/\n└── infrastructure/\n    └── billing/'),
          );
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('billing.module.ts'),
              contains('SCHÉMA MONGOOSE & INDEXATION'),
              contains('core/billing/ports/repositories'),
              contains(
                'src/infrastructure/billing/outbound/persistence/repositories/',
              ),
              contains('error.code === 11000'),
              contains('@collaborators'),
            ),
          );
        case (BuildTechStackSection.persistence, BuildHexaPromptRole.unitTest):
          expect(
            prompt.promptMarkdown,
            contains('identique au domaine principal'),
          );
        case (
          BuildTechStackSection.boilerplate,
          BuildHexaPromptRole.implementation,
        ):
          expect(prompt.promptMarkdown, contains('├── main.ts'));
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('Fastify comme adapter HTTP'),
              contains('nestjs-pino'),
              contains('x-correlation-id'),
              contains('emitDecoratorMetadata'),
              contains(r'MONGODB_DB_NAME=$currentApp'),
            ),
          );
        case (BuildTechStackSection.boilerplate, BuildHexaPromptRole.unitTest):
          expect(prompt.promptMarkdown, contains('└── shared/'));
        case (
          BuildTechStackSection.devTools,
          BuildHexaPromptRole.implementation,
        ):
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('eslint.config.mjs'),
              contains('`typecheck`, `lint`'),
              contains('docker/mongo'),
              contains('docker/pubsub'),
              contains('pubsub-emulator-ui'),
            ),
          );
        case (BuildTechStackSection.devTools, BuildHexaPromptRole.unitTest):
          expect(prompt.promptMarkdown, contains('└── architecture/'));
        case (
          BuildTechStackSection.checkIntegration,
          BuildHexaPromptRole.implementation,
        ):
          expect(
            prompt.promptMarkdown,
            allOf(
              contains('└── integration/'),
              contains('billing.module.ts'),
              contains('MongooseModule.forRoot'),
              contains('SchemaFactory.createForClass'),
              contains('LoggerModule'),
              contains('emitDecoratorMetadata'),
              contains('*.probe.ts'),
            ),
          );
        case (
          BuildTechStackSection.checkIntegration,
          BuildHexaPromptRole.unitTest,
        ):
          expect(prompt.promptMarkdown, contains('└── e2e/'));
          expect(
            prompt.promptMarkdown,
            contains('batterie de vérification complète'),
          );
        case (
          BuildTechStackSection.playground,
          BuildHexaPromptRole.implementation,
        ):
          expect(
            prompt.promptMarkdown,
            contains(
              'src/\n'
              '└── infrastructure/\n'
              '    └── billing/\n'
              '        └── playground/',
            ),
          );
        case (BuildTechStackSection.playground, BuildHexaPromptRole.unitTest):
          expect(prompt.promptMarkdown, contains('test/billing/playground/'));
        default:
          fail('Section inattendue pour la stack Backend : ${prompt.section}');
      }
    }

    // Lorsque des consignes Playground personnalisées sont configurées, elles sont injectées.
    final customPlaygroundStack = BuildTechStackProfile.tsNestJsPreset.copyWith(
      playgroundImplementationExtension: '- Générer un script `playground/billing/demo.ts` exécutable via `tsx`.',
    );
    final customPlaygroundGroups = BuildHexaPromptGenerator.generateGroups(
      domain: billing,
      selectedItems: const <BuildDesignItem>[],
      techStack: customPlaygroundStack,
    );
    final playgroundImplPrompt = customPlaygroundGroups
        .firstWhere(
          (g) => g.standaloneSection == BuildTechStackSection.playground,
        )
        .prompts
        .first;
    expect(
      playgroundImplPrompt.promptMarkdown,
      allOf(
        contains('### Consignes spécifiques — Playground (Implémentation)'),
        contains('playground/billing/demo.ts'),
      ),
    );

    // Sans stack affectée au domaine, aucune section d'extension, aucune Documentation IA ni generation.stack.
    final withoutStack = _buildBillingDomain();
    final noStackGroups = BuildHexaPromptGenerator.generateGroups(
      domain: withoutStack,
      selectedItems: <BuildDesignItem>[invoiceItem],
      catalog: DomainCatalog(domains: <FunctionalDomain>[withoutStack]),
    );
    expect(noStackGroups, hasLength(7));
    final noStackPrompt = noStackGroups.first.prompts.first;
    final noStackYaml = loadYaml(
      BuildHexaPromptGenerator.extractYamlHeader(noStackPrompt.promptMarkdown)!,
    ) as YamlMap;
    expect(noStackYaml['generation']['stack'], isNull);
    expect(
      noStackPrompt.promptMarkdown,
      isNot(contains('## Extension Stack Technique & Structure des Dossiers')),
    );
    expect(
      noStackPrompt.promptMarkdown,
      isNot(contains('## Documentation IA')),
    );
  });

  testWidgets(
    'Build : création d’une stack personnalisée, affectation au domaine et injection dans les prompts',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final billing = _buildBillingDomain();
      final controller = _createController(
        DomainCatalog(domains: <FunctionalDomain>[billing]),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Build'));
      await tester.pumpAndSettle();

      // Ouvre la page dédiée « Gestion des Stack technique » depuis le menu Build.
      expect(
        find.byKey(const ValueKey('spec-forge-build-menu-view')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('build-link-tech_stacks')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('build-tech-stacks-view')),
        findsOneWidget,
      );
      expect(
        find.text('Build › ${BuildLinksView.techStacksLabel}'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('tech-stack-add-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('tech-stack-code-field')),
        'java-spring',
      );
      await tester.enterText(
        find.byKey(const ValueKey('tech-stack-name-field')),
        'Java 21 / Spring Boot',
      );
      await tester.enterText(
        find.byKey(const ValueKey('tech-stack-technical-field')),
        '- Java 21 · Spring Boot 3 · JPA · JUnit 5',
      );
      await tester.enterText(
        find.byKey(const ValueKey('tech-stack-ai-documentation-field')),
        '- Mettre à jour `docs/architecture.md` pour `{{domain}}`.',
      );

      // Onglet Domain (renommé depuis Implémentation) -> sous-onglet Implémentation.
      expect(
        find.byKey(const ValueKey('tech-stack-tab-domain')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-tab-useCaseSaga')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-tab-outbound')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-tab-inbound')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-tab-persistence')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-tab-boilerplate')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-tab-devTools')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-tab-checkIntegration')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-tab-playground')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('tech-stack-tab-useCaseSaga')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(
          const ValueKey('tech-stack-folders-useCaseSaga-implementation-field'),
        ),
        'src/main/java/com/acme/{{domain}}/application/',
      );
      await tester.enterText(
        find.byKey(
          const ValueKey('tech-stack-ext-useCaseSaga-implementation-field'),
        ),
        '- Utilise des records Java pour les Commands/Queries.',
      );

      // Sous-onglet Test unitaire sous UseCase / Saga.
      await tester.tap(
        find.byKey(const ValueKey('tech-stack-subtab-useCaseSaga-unitTest')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(
          const ValueKey('tech-stack-folders-useCaseSaga-unitTest-field'),
        ),
        'src/test/java/com/acme/{{domain}}/application/',
      );
      await tester.enterText(
        find.byKey(const ValueKey('tech-stack-ext-useCaseSaga-unitTest-field')),
        '- Utilise JUnit 5 avec fakes en mémoire.',
      );

      await tester.tap(find.byKey(const ValueKey('tech-stack-save-btn')));
      await tester.pumpAndSettle();
      expect(
        controller.domainCatalog.techStacks.any((s) => s.code == 'java-spring'),
        isTrue,
      );

      // Revient au menu Build via l'AppBar puis ouvre « Génération des prompts agentiques ».
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-build-menu-view')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('build-link-agentic_prompts')),
      );
      await tester.pumpAndSettle();
      await _clearDefaultCodeReadyFilter(tester);

      // Sélectionne la nouvelle stack pour le domaine Facturation.
      await tester.tap(
        find.byKey(const ValueKey('build-domain-stack-selector')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Java 21 / Spring Boot').last);
      await tester.pumpAndSettle();

      final savedDomain = controller.domainCatalog.domains.single;
      expect(
        controller.domainCatalog.techStackForDomain(savedDomain)?.code,
        'java-spring',
      );

      // Sélectionne le Use Case et passe à « Sélection des Prompts IA ».
      await tester.tap(
        find.byKey(const ValueKey('build-item-useCase-uc_issue_invoice')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('build-next-prompts-btn')));
      await tester.pumpAndSettle();

      final exportDir = Directory.systemTemp.createTempSync(
        'ssf_build_export_stack_',
      );
      addTearDown(() {
        if (exportDir.existsSync()) exportDir.deleteSync(recursive: true);
      });
      final exportedFiles = await _exportPromptsInDialog(
        tester,
        targetDir: exportDir,
      );
      expect(exportedFiles, hasLength(2));
      final exportedText = _combineExportedContents(exportedFiles);
      expect(exportedText, contains('stack: java-spring'));
      expect(
        exportedText,
        contains(
          '## Extension Stack Technique & Structure des Dossiers (Java 21 / Spring Boot)',
        ),
      );
      expect(
        exportedText,
        contains('src/main/java/com/acme/billing/application/'),
      );
      expect(
        exportedText,
        contains('src/test/java/com/acme/billing/application/'),
      );
      expect(
        exportedText,
        contains('Utilise des records Java pour les Commands/Queries.'),
      );
      expect(
        exportedText,
        contains('Utilise JUnit 5 avec fakes en mémoire.'),
      );
      expect(exportedText, contains('## Documentation IA'));
      expect(
        exportedText,
        contains('Mettre à jour `docs/architecture.md` pour `billing`.'),
      );
    },
  );

  testWidgets(
    'Build : bannière 1-clic sur domaine sans stack et affectation par défaut à la création',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final billing = _buildBillingDomain();
      final controller = _createController(
        DomainCatalog(domains: <FunctionalDomain>[billing]),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      // Un nouveau domaine créé via le contrôleur reçoit automatiquement la stack par défaut.
      final created = await controller.createFunctionalDomain(
        domainCode: 'orders',
        name: 'Commandes',
      );
      expect(created.techStackId, BuildTechStackProfile.defaultTsNestJsId);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Build'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('build-link-agentic_prompts')),
      );
      await tester.pumpAndSettle();
      await _clearDefaultCodeReadyFilter(tester);

      // Sélectionne un item de Facturation (encore sans stack) puis ouvre Prompts IA.
      await tester.tap(
        find.byKey(const ValueKey('build-item-useCase-uc_issue_invoice')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('build-next-prompts-btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('build-prompts-no-stack-banner')),
        findsOneWidget,
      );

      // Un clic applique la stack par défaut et injecte immédiatement la section en fin de prompt.
      await tester.tap(
        find.byKey(const ValueKey('build-prompts-apply-default-stack-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('build-prompts-no-stack-banner')),
        findsNothing,
      );
      final updatedBilling = controller.domainCatalog.domains.firstWhere(
        (d) => d.id == 'dom_billing',
      );
      expect(
        updatedBilling.techStackId,
        BuildTechStackProfile.defaultTsNestJsId,
      );

      // Ouvre le prompt d'implémentation pour vérifier la section injectée en fin de prompt.
      await tester.tap(
        find.byKey(
          const ValueKey(
            'build-prompt-expand-useCase:uc_issue_invoice:useCaseSaga:implementation',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          '## Extension Stack Technique & Structure des Dossiers',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('## Documentation IA'), findsOneWidget);
    },
  );

  testWidgets(
    'Build : éditeur de stack technique bascule entre aperçu Markdown des règles et édition',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final billing = _buildBillingDomain().copyWith(
        techStackId: BuildTechStackProfile.defaultTsNestJsId,
      );
      final controller = _createController(
        DomainCatalog(domains: <FunctionalDomain>[billing]),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Build'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('build-link-tech_stacks')));
      await tester.pumpAndSettle();

      // À l'ouverture d'une stack existante, l'aperçu Markdown est actif par défaut.
      expect(
        find.byKey(const ValueKey('tech-stack-mode-toggle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-technical-preview')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-ai-documentation-preview')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tech-stack-technical-field')),
        findsNothing,
      );

      // Passe sur l'onglet Domain pour vérifier l'aperçu Markdown des consignes.
      await tester.tap(find.byKey(const ValueKey('tech-stack-tab-domain')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('tech-stack-ext-domain-implementation-preview'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('tech-stack-ext-domain-implementation-field'),
        ),
        findsNothing,
      );

      // Bascule en mode Édition et modifie les consignes Markdown.
      await tester.tap(find.text('Édition'));
      await tester.pumpAndSettle();
      final domainExtField = find.byKey(
        const ValueKey('tech-stack-ext-domain-implementation-field'),
      );
      expect(domainExtField, findsOneWidget);
      expect(
        find.byKey(
          const ValueKey('tech-stack-ext-domain-implementation-preview'),
        ),
        findsNothing,
      );

      await tester.enterText(
        domainExtField,
        '## Règle customisée\n- Toujours valider via `create()`.',
      );
      await tester.pumpAndSettle();

      // Rebascule en mode Aperçu : le Markdown rendu reflète la modification en direct.
      await tester.tap(find.text('Aperçu'));
      await tester.pumpAndSettle();
      final previewFinder = find.byKey(
        const ValueKey('tech-stack-ext-domain-implementation-preview'),
      );
      expect(previewFinder, findsOneWidget);
      expect(
        find.descendant(
          of: previewFinder,
          matching: find.textContaining('Règle customisée', findRichText: true),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Build : bouton apps de l’AppBar depuis Sélection des Prompts IA ramène directement au menu Build',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final billing = _buildBillingDomain();
      final controller = _createController(
        DomainCatalog(domains: <FunctionalDomain>[billing]),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Build'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-appbar-menu-btn')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('build-link-agentic_prompts')),
      );
      await tester.pumpAndSettle();
      await _clearDefaultCodeReadyFilter(tester);
      await tester.tap(
        find.byKey(const ValueKey('build-item-useCase-uc_issue_invoice')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('build-next-prompts-btn')));
      await tester.pumpAndSettle();

      final backFinder = find.byKey(
        const ValueKey('spec-forge-appbar-back-btn'),
      );
      final menuFinder = find.byKey(
        const ValueKey('spec-forge-appbar-menu-btn'),
      );
      expect(backFinder, findsOneWidget);
      expect(menuFinder, findsOneWidget);
      expect(
        tester.getTopRight(backFinder).dx,
        lessThanOrEqualTo(tester.getTopLeft(menuFinder).dx),
      );

      await tester.tap(menuFinder);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-build-menu-view')),
        findsOneWidget,
      );
      expect(backFinder, findsNothing);
      expect(menuFinder, findsNothing);
    },
  );

  testWidgets(
    'Build : éditeur de stack technique affiche des boutons de navigation sur écran étroit pour atteindre les onglets masqués',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1350, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final billing = _buildBillingDomain();
      final controller = _createController(
        DomainCatalog(domains: <FunctionalDomain>[billing]),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BuildTechStacksView(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      final leftBtn = find.byKey(
        const ValueKey('tech-stack-tabs-scroll-left-btn'),
      );
      final rightBtn = find.byKey(
        const ValueKey('tech-stack-tabs-scroll-right-btn'),
      );
      final menuBtn = find.byKey(const ValueKey('tech-stack-tabs-menu-btn'));

      expect(leftBtn, findsOneWidget);
      expect(rightBtn, findsOneWidget);
      expect(menuBtn, findsOneWidget);
      expect(tester.widget<IconButton>(leftBtn).onPressed, isNull);
      expect(tester.widget<IconButton>(rightBtn).onPressed, isNotNull);

      // Le bouton droit fait défiler les onglets vers la droite et active le bouton gauche.
      await tester.tap(rightBtn);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(leftBtn).onPressed, isNotNull);

      // Le menu complet permet de sauter directement sur l'onglet Playground.
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      final playgroundIndex =
          BuildTechStackProfile.tsNestJsPreset.sections.length;
      await tester.tap(
        find.byKey(ValueKey('tech-stack-tabs-menu-item-$playgroundIndex')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('tech-stack-folders-playground-implementation-field'),
        ),
        findsOneWidget,
      );

      // Sur écran large où tous les onglets tiennent, les boutons d'overflow sont masqués.
      await tester.binding.setSurfaceSize(const Size(3000, 900));
      await tester.pumpAndSettle();
      expect(leftBtn, findsNothing);
      expect(rightBtn, findsNothing);
      expect(menuBtn, findsNothing);
    },
  );

  testWidgets(
    'Build : affiche les Value Objects (Domaine & Shared Kernel), cycle leurs 4 indicateurs et ouvre leurs prompts Implémentation / Test unitaire',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final skuVo = ValueObjectSpec(
        id: 'vo_dom_sku',
        technicalName: 'SkuCode',
        name: 'Code SKU article',
        category: 'Identité',
        version: '1.0.0',
        kind: ValueObjectKind.scalar,
        primitiveType: BusinessAttributeType.string,
        normalizationRules: const <String>['trim', 'uppercase'],
        schemaConstraints: JsonSchemaConstraints(minLength: 4, maxLength: 24),
        examples: const <ValueObjectExample>[
          ValueObjectExample(
            id: 'ex_sku_ok',
            value: 'SKU-2026',
            isValid: true,
            reason: 'SKU canonique',
          ),
          ValueObjectExample(
            id: 'ex_sku_ko',
            value: 'ab',
            isValid: false,
            reason: 'Trop court',
          ),
        ],
      );

      final moneyVo = ValueObjectSpec(
        id: 'vo_shared_money',
        technicalName: 'Money',
        name: 'Montant monétaire',
        category: 'Finance',
        version: '1.3.0',
        kind: ValueObjectKind.composite,
        fields: <BusinessAttribute>[
          BusinessAttribute(
            id: 'f_amount',
            name: 'amountMinorUnits',
            type: BusinessAttributeType.integer,
            required: true,
          ),
          BusinessAttribute(
            id: 'f_currency',
            name: 'currency',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      );

      final domain = FunctionalDomain(
        id: 'dom_catalog',
        domainCode: 'catalog',
        name: 'Catalogue Produits',
        techStackId: BuildTechStackProfile.defaultTsNestJsId,
        valueObjects: <ValueObjectSpec>[skuVo],
      );

      final controller = _createController(
        DomainCatalog(
          domains: <FunctionalDomain>[domain],
          sharedValueObjects: <ValueObjectSpec>[moneyVo],
        ),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BuildDesignItemsView(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      await _clearDefaultCodeReadyFilter(tester);

      // Vérifie la présence de la section Value Objects avec les VO Domaine et Shared Kernel.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('build-section-header-valueObject')),
          matching: find.text('Value Objects (2)'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('build-item-valueObject-vo_dom_sku')),
        findsOneWidget,
      );
      final moneyCard = find.byKey(
        const ValueKey('build-item-valueObject-vo_shared_money'),
      );
      expect(moneyCard, findsOneWidget);
      expect(
        find.byKey(const ValueKey('build-item-shared-vo-vo_shared_money')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: moneyCard, matching: find.text('Shared Kernel')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: moneyCard, matching: find.text('composite')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: moneyCard, matching: find.text('v1.3.0')),
        findsOneWidget,
      );

      // Cycle les 4 indicateurs ContractStage sur le VO de Domaine (SkuCode) et le VO Shared Kernel (Money).
      for (final stage in ContractStage.values) {
        await tester.tap(
          find.byKey(
            ValueKey('build-item-phase-valueObject-vo_dom_sku-${stage.name}'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            ValueKey(
              'build-item-phase-valueObject-vo_shared_money-${stage.name}',
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      final savedDomainVo = controller.domainCatalog.domains.single.valueObjects
          .firstWhere((v) => v.id == 'vo_dom_sku');
      final savedSharedVo = controller.domainCatalog.sharedValueObjects
          .firstWhere((v) => v.id == 'vo_shared_money');
      for (final stage in ContractStage.values) {
        expect(savedDomainVo.statusOf(stage), ContractStatus.inProgress);
        expect(savedSharedVo.statusOf(stage), ContractStatus.inProgress);
      }

      // Sélectionne les 2 Value Objects et ouvre BuildPromptsSelectionView.
      await tester.tap(
        find.byKey(const ValueKey('build-item-valueObject-vo_dom_sku')),
      );
      await tester.pumpAndSettle();
      await tester.tap(moneyCard);
      await tester.pumpAndSettle();
      expect(find.text('Sélection des Prompts IA (2)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('build-next-prompts-btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('build-prompts-selection-page')),
        findsOneWidget,
      );
      expect(
        find.text('Aucun jalon actif — génération complète'),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey(
            'build-prompt-card-valueObject:vo_dom_sku:domain:implementation',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey(
            'build-prompt-card-valueObject:vo_dom_sku:domain:unitTest',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey(
            'build-prompt-card-valueObject:vo_shared_money:domain:implementation',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey(
            'build-prompt-card-valueObject:vo_shared_money:domain:unitTest',
          ),
        ),
        findsOneWidget,
      );

      final exportDir = Directory.systemTemp.createTempSync(
        'ssf_build_export_vo_',
      );
      addTearDown(() {
        if (exportDir.existsSync()) exportDir.deleteSync(recursive: true);
      });
      final exportedFiles = await _exportPromptsInDialog(
        tester,
        targetDir: exportDir,
      );
      expect(exportedFiles, hasLength(4));
      final exportedText = _combineExportedContents(exportedFiles);
      expect(
        exportedText,
        allOf(
          contains('kind: value-object-implementation'),
          contains('kind: value-object-unit-test'),
          contains('SkuCode'),
          contains('Money'),
          contains('shared-kernel'),
        ),
      );
    },
  );

  testWidgets(
    'Build : capture jalon Itération 1, dérive badge_only en Itération 2 sans reset de Code=Terminé, filtres/sélection évolués et bascule Delta / Complet',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final skuVo = ValueObjectSpec(
        id: 'vo_dom_sku',
        technicalName: 'SkuCode',
        name: 'Référence SKU',
        category: 'Identité',
        version: '1.0.0',
        kind: ValueObjectKind.scalar,
        primitiveType: BusinessAttributeType.string,
      );

      final moneyVoV1 = ValueObjectSpec(
        id: 'vo_shared_money',
        technicalName: 'Money',
        name: 'Montant monétaire',
        category: 'Finance',
        version: '1.0.0',
        kind: ValueObjectKind.composite,
        fields: <BusinessAttribute>[
          BusinessAttribute(
            id: 'f_amount',
            name: 'amountMinorUnits',
            type: BusinessAttributeType.integer,
            required: true,
          ),
          BusinessAttribute(
            id: 'f_currency',
            name: 'currency',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      );

      var contractsV1 = DomainContracts.parse(
        'models:\n'
        '  Product: model\n'
        '  LegacyPromo: model\n',
      );
      final productNode = contractsV1.groups[0].children[0];
      final legacyPromoNode = contractsV1.groups[0].children[1];
      contractsV1 = contractsV1.edit(
        productNode,
        productNode.type,
        ContractDetails(title: 'Produit catalogue', version: '1.0.0'),
      );
      contractsV1 = contractsV1.edit(
        legacyPromoNode,
        legacyPromoNode.type,
        ContractDetails(title: 'Ancienne promotion', version: '1.0.0'),
      );
      contractsV1 = contractsV1.withModel(
        productNode.id,
        object: BusinessObjectSpec(
          id: productNode.id,
          name: 'Produit catalogue',
          technicalName: 'Product',
          aggregateRoot: true,
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_sku',
              name: 'sku',
              type: BusinessAttributeType.valueObject,
              valueObjectId: skuVo.id,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_price',
              name: 'unitPrice',
              type: BusinessAttributeType.valueObject,
              valueObjectId: moneyVoV1.id,
              required: true,
            ),
          ],
        ),
      );
      contractsV1 = contractsV1.withDomainLayer(
        productNode.id,
        layer: HexagonalDomainLayerSpec(
          persistencePolicy: DomainPersistencePolicySpec(
            repositoryPortName: 'ProductRepository',
          ),
        ),
      );
      contractsV1 = contractsV1.withModel(
        legacyPromoNode.id,
        object: BusinessObjectSpec(
          id: legacyPromoNode.id,
          name: 'Ancienne promotion',
          technicalName: 'LegacyPromo',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_code',
              name: 'promoCode',
              type: BusinessAttributeType.string,
              required: true,
            ),
          ],
        ),
      );

      final publishUc = ApplicationUseCaseSpec(
        id: 'uc_publish_product',
        code: 'UC-010',
        name: 'PublishProduct',
        title: 'Publier un produit',
        version: '1.0.0',
        boundedContext: 'Catalogue',
        cqrsType: UseCaseCqrsType.command,
        inboundPort: 'PublishProductUseCase',
        targetAggregate: 'Product',
        outboundPorts: const <String>['ProductRepository'],
        triggerInputs: const <UseCaseFieldSpec>[
          UseCaseFieldSpec(name: 'productId', type: 'uuid', required: true),
        ],
      );

      final domainV1 = FunctionalDomain(
        id: 'dom_catalog',
        domainCode: 'catalog',
        name: 'Catalogue Produits',
        techStackId: BuildTechStackProfile.defaultTsNestJsId,
        valueObjects: <ValueObjectSpec>[skuVo],
        contracts: contractsV1,
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: <ApplicationUseCaseSpec>[publishUc],
        ),
      );

      final controller = _createController(
        DomainCatalog(
          domains: <FunctionalDomain>[domainV1],
          sharedValueObjects: <ValueObjectSpec>[moneyVoV1],
        ),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BuildDesignItemsView(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      await _clearDefaultCodeReadyFilter(tester);

      // 1. Capture du jalon d'Itération 1 depuis DomainIterationSnapshotBar.
      await tester.tap(
        find.byKey(const ValueKey('snapshot-bar-capture-dom_catalog')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('create-snapshot-label-field')),
        'Itération 1 — MVP',
      );
      await tester.tap(
        find.byKey(const ValueKey('create-snapshot-submit-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('snapshot-bar-compliant-dom_catalog')),
        findsOneWidget,
      );

      // 2. Marque Code = Terminé sur le Modèle Product (pending -> inProgress -> done).
      final productCodePhase = find.byKey(
        ValueKey('build-item-phase-model-${productNode.id}-code'),
      );
      await tester.ensureVisible(productCodePhase);
      await tester.pumpAndSettle();
      await tester.tap(productCodePhase);
      await tester.pumpAndSettle();
      await tester.tap(productCodePhase);
      await tester.pumpAndSettle();

      expect(
        controller
            .domainCatalog
            .domains
            .single
            .contracts!
            .details[productNode.id]!
            .states[ContractStage.code],
        ContractStatus.done,
      );

      // 3. Modifications en Itération 2 : Shared Kernel VO Money + Modèle Product (+ suppression de LegacyPromo).
      final moneyVoV2 = moneyVoV1.copyWith(
        fields: <BusinessAttribute>[
          ...moneyVoV1.fields,
          BusinessAttribute(
            id: 'f_rounding',
            name: 'roundingMode',
            type: BusinessAttributeType.enumeration,
            enumValues: const <String>['HALF_UP', 'HALF_EVEN'],
            required: true,
          ),
        ],
      );
      await controller.upsertValueObject(
        moneyVoV2,
        scope: ValueObjectScope.shared,
      );

      final currentContracts =
          controller.domainCatalog.domains.single.contracts!;
      var contractsV2 = currentContracts.patch(
        'models:\n'
        '  Product: model\n',
      );
      final currentProductObj = currentContracts.objectFor(productNode);
      contractsV2 = contractsV2.withModel(
        productNode.id,
        object: currentProductObj.copyWith(
          attributes: <BusinessAttribute>[
            ...currentProductObj.attributes,
            BusinessAttribute(
              id: 'attr_discount_tag',
              name: 'discountTag',
              type: BusinessAttributeType.string,
              required: false,
              nullable: true,
            ),
          ],
        ),
      );
      await controller.updateDomainContracts('dom_catalog', contractsV2);
      await tester.pumpAndSettle();

      // POLITIQUE BADGE_ONLY : Code reste strictement Terminé malgré la dérive majeure !
      expect(
        controller
            .domainCatalog
            .domains
            .single
            .contracts!
            .details[productNode.id]!
            .states[ContractStage.code],
        ContractStatus.done,
      );
      final codeTooltip = tester.widget<Tooltip>(
        find
            .ancestor(of: productCodePhase, matching: find.byType(Tooltip))
            .first,
      );
      expect(codeTooltip.message, contains('Terminé'));

      // Vérifie l'apparition des badges Δ et ⇄ Impacté ainsi que des puces SemVer.
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey('build-item-drift-valueObject-vo_shared_money'),
          ),
          matching: find.textContaining('Δ'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(ValueKey('build-item-drift-model-${productNode.id}')),
          matching: find.textContaining('Δ'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey('build-item-drift-useCase-uc_publish_product'),
          ),
          matching: find.textContaining('⇄ Impacté'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('build-item-drift-valueObject-vo_dom_sku')),
        findsNothing,
      );

      // Applique le bump SemVer 1-clic sur Money (v1.0.0 -> v2.0.0) et via le dialogue Diff sur Product.
      final moneyBumpChip = find.byKey(
        const ValueKey('build-item-bump-valueObject-vo_shared_money'),
      );
      await tester.ensureVisible(moneyBumpChip);
      await tester.pumpAndSettle();
      await tester.tap(moneyBumpChip);
      await tester.pumpAndSettle();
      expect(
        controller.domainCatalog.sharedValueObjects
            .firstWhere((v) => v.id == 'vo_shared_money')
            .version,
        '2.0.0',
      );

      final productDriftBadge = find.byKey(
        ValueKey('build-item-drift-model-${productNode.id}'),
      );
      await tester.ensureVisible(productDriftBadge);
      await tester.pumpAndSettle();
      await tester.tap(productDriftBadge);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('artifact-diff-apply-version-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        controller
            .domainCatalog
            .domains
            .single
            .contracts!
            .details[productNode.id]!
            .version,
        '2.0.0',
      );

      // Vérifie la bannière repliable des artefacts supprimés (LegacyPromo).
      expect(
        find.byKey(const ValueKey('build-removed-artifacts-banner')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Éléments supprimés depuis « Itération 1 — MVP » (1) — à décommissionner',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(
          ValueKey('build-removed-artifact-model-${legacyPromoNode.id}'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Supprimé'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('artifact-diff-close-btn')));
      await tester.pumpAndSettle();

      // 4. Filtre rapide Évolués (build-filter-evolved-actionable) et sélection 1-clic (build-select-all-evolved).
      expect(find.text('SkuCode'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('build-filter-evolved-actionable')),
      );
      await tester.pumpAndSettle();
      expect(find.text('SkuCode'), findsNothing);
      expect(find.text('Money'), findsOneWidget);
      expect(find.text('Product'), findsOneWidget);
      expect(find.text('PublishProduct'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('build-filter-evolved-actionable')),
      );
      await tester.pumpAndSettle();
      expect(find.text('SkuCode'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('build-select-all-evolved')));
      await tester.pumpAndSettle();
      expect(find.text('Sélection des Prompts IA (3)'), findsOneWidget);

      // 5. Ouvre BuildPromptsSelectionView, vérifie les badges Delta et le contenu Markdown,
      // puis bascule sur build-prompt-mode-fullFromScratch.
      await tester.tap(find.byKey(const ValueKey('build-next-prompts-btn')));
      await tester.pumpAndSettle();

      expect(find.text('Jalon actif : Itération 1 — MVP'), findsOneWidget);
      final moneyDeltaBadge = find.byKey(
        const ValueKey(
          'prompt-delta-badge-valueObject:vo_shared_money:domain:implementation',
        ),
      );
      expect(moneyDeltaBadge, findsOneWidget);
      expect(
        find.descendant(
          of: moneyDeltaBadge,
          matching: find.text('Delta v1.0.0 → v2.0.0'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey(
            'prompt-delta-badge-model:${productNode.id}:domain:implementation',
          ),
        ),
        findsOneWidget,
      );

      final promptsScrollable = find.descendant(
        of: find.byKey(const ValueKey('build-prompts-selection-page')),
        matching: find.byType(Scrollable),
      );
      final ucDeltaBadge = find.byKey(
        const ValueKey(
          'prompt-delta-badge-useCase:uc_publish_product:useCaseSaga:implementation',
        ),
      );
      await tester.scrollUntilVisible(
        ucDeltaBadge,
        300,
        scrollable: promptsScrollable,
      );
      await tester.pumpAndSettle();
      expect(ucDeltaBadge, findsOneWidget);

      final exportDirDelta = Directory.systemTemp.createTempSync(
        'ssf_build_export_delta_',
      );
      final exportDirFull = Directory.systemTemp.createTempSync(
        'ssf_build_export_full_',
      );
      addTearDown(() {
        if (exportDirDelta.existsSync()) {
          exportDirDelta.deleteSync(recursive: true);
        }
        if (exportDirFull.existsSync()) {
          exportDirFull.deleteSync(recursive: true);
        }
      });

      final deltaFiles = await _exportPromptsInDialog(
        tester,
        targetDir: exportDirDelta,
      );
      expect(deltaFiles, isNotEmpty);
      final deltaMarkdown = _combineExportedContents(deltaFiles);
      expect(
        deltaMarkdown,
        allOf(
          contains('## Évolution Inter-Itérations'),
          contains('Itération 1 — MVP'),
          contains('roundingMode'),
          contains('discountTag'),
        ),
      );

      // Bascule en mode Complet (from scratch) -> disparition des badges et sections Delta.
      await tester.tap(
        find.byKey(const ValueKey('build-prompt-mode-fullFromScratch')),
      );
      await tester.pumpAndSettle();

      expect(ucDeltaBadge, findsNothing);
      expect(
        find.byKey(
          const ValueKey(
            'prompt-full-badge-useCase:uc_publish_product:useCaseSaga:implementation',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('Création complète'), findsWidgets);

      final fullFiles = await _exportPromptsInDialog(
        tester,
        targetDir: exportDirFull,
      );
      expect(fullFiles, isNotEmpty);
      final fullMarkdown = _combineExportedContents(fullFiles);
      expect(
        fullMarkdown,
        allOf(
          isNot(contains('## Évolution Inter-Itérations')),
          contains('Money'),
          contains('Product'),
          contains('PublishProductUseCase'),
        ),
      );
    },
  );

  group('BuildPromptsFolderExporter & persistance dossier domaine', () {
    test(
      'FunctionalDomain sérialise et restaure promptsExportDirectory (et clearPromptsExportDirectory)',
      () {
        const domain = FunctionalDomain(
          id: 'dom_export',
          domainCode: 'billing',
          name: 'Facturation',
          promptsExportDirectory: r'C:\dev\prompts\billing',
        );
        final json = domain.toJson();
        expect(json['promptsExportDirectory'], r'C:\dev\prompts\billing');

        final restored = FunctionalDomain.fromJson(json);
        expect(restored.promptsExportDirectory, r'C:\dev\prompts\billing');

        final cleared = restored.copyWith(clearPromptsExportDirectory: true);
        expect(cleared.promptsExportDirectory, isNull);
        expect(cleared.toJson().containsKey('promptsExportDirectory'), isFalse);
      },
    );

    test(
      'génère les fichiers horodatés et numérotés <date>-<heure>-<num>-<type>-<nom>.md en LF',
      () async {
        final domain = _buildBillingDomain();
        final projection = BuildDomainDesignItems.fromDomain(domain);
        final invoiceItem = projection.models.firstWhere(
          (m) => m.name == 'Invoice',
        );
        final useCaseItem = projection.useCases.single;
        final sagaItem = projection.sagas.single;

        final groups = BuildHexaPromptGenerator.generateGroups(
          domain: domain,
          selectedItems: <BuildDesignItem>[invoiceItem, useCaseItem, sagaItem],
        );
        final allPrompts = groups.expand((g) => g.prompts).toList();
        final ts = DateTime(2026, 11, 28, 9, 5, 7);

        final tempDir = await Directory.systemTemp.createTemp(
          'ssf_prompts_exporter_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final result = await BuildPromptsFolderExporter.exportToDirectory(
          domain: domain,
          prompts: allPrompts,
          outputDirectory: tempDir,
          timestamp: ts,
        );

        expect(result.exportedFiles, hasLength(allPrompts.length));
        final fileNames = result.exportedFiles.map((e) => e.fileName).toList();
        expect(
          fileNames,
          containsAllInOrder(<String>[
            '20261128-090507-01-model-implementation-invoice.md',
            '20261128-090507-02-model-unit-test-invoice.md',
            '20261128-090507-03-model-persistence-implementation-invoice.md',
            '20261128-090507-04-model-persistence-unit-test-invoice.md',
            '20261128-090507-05-usecase-implementation-issue-invoice.md',
            '20261128-090507-06-usecase-unit-test-issue-invoice.md',
            '20261128-090507-07-saga-implementation-invoice-settlement-saga.md',
            '20261128-090507-08-saga-unit-test-invoice-settlement-saga.md',
            '20261128-090507-09-outbound-implementation-billing.md',
            '20261128-090507-12-inbound-unit-test-billing.md',
          ]),
        );

        for (final entry in result.exportedFiles) {
          expect(entry.file.existsSync(), isTrue);
          final content = entry.file.readAsStringSync();
          expect(content, isNot(contains('\r\n')));
          expect(content.endsWith('\n'), isTrue);
        }

        // Vérifie la numérotation séquentielle sur prompts identiques et l'adaptation à 3 chiffres (>= 100).
        final duplicatePrompt = allPrompts.first;
        final planned = BuildPromptsFolderExporter.planFileNames(
          domain: domain,
          prompts: <BuildHexaPromptSpec>[duplicatePrompt, duplicatePrompt],
          timestamp: ts,
        );
        expect(
          planned[0].fileName,
          '20261128-090507-01-model-implementation-invoice.md',
        );
        expect(
          planned[1].fileName,
          '20261128-090507-02-model-implementation-invoice.md',
        );

        final largePlanned = BuildPromptsFolderExporter.planFileNames(
          domain: domain,
          prompts: List<BuildHexaPromptSpec>.filled(100, duplicatePrompt),
          timestamp: ts,
        );
        expect(
          largePlanned.first.fileName,
          '20261128-090507-001-model-implementation-invoice.md',
        );
        expect(
          largePlanned.last.fileName,
          '20261128-090507-100-model-implementation-invoice.md',
        );
      },
    );

    testWidgets(
      'parcourir un dossier le persiste sur le domaine, pré-remplit le dialogue et permet de réordonner les prompts avant export',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final billing = _buildBillingDomain();
        final controller = _createController(
          DomainCatalog(domains: <FunctionalDomain>[billing]),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        final firstDir = Directory.systemTemp.createTempSync(
          'ssf_prompts_dir_1_',
        );
        final secondDir = Directory.systemTemp.createTempSync(
          'ssf_prompts_dir_2_',
        );
        addTearDown(() {
          if (firstDir.existsSync()) firstDir.deleteSync(recursive: true);
          if (secondDir.existsSync()) secondDir.deleteSync(recursive: true);
        });

        final seenInitialDirs = <String?>[];
        var pickCall = 0;
        BuildPromptsFolderExportResult? lastResult;
        final fixedNow = DateTime(2026, 11, 28, 18, 52, 3);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BuildDesignItemsView(
                controller: controller,
                nowProvider: () => fixedNow,
                onExportedPrompts: (res) => lastResult = res,
                pickDirectory: (initialDir) async {
                  seenInitialDirs.add(initialDir);
                  pickCall++;
                  return pickCall == 1 ? firstDir.path : secondDir.path;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _clearDefaultCodeReadyFilter(tester);

        // Sélectionne le Use Case et ouvre la page Sélection des Prompts IA.
        await tester.tap(
          find.byKey(const ValueKey('build-item-useCase-uc_issue_invoice')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('build-next-prompts-btn')));
        await tester.pumpAndSettle();

        // Premier export via « Parcourir… » : choisit firstDir et le persiste sur le domaine.
        final firstFiles = await _exportPromptsInDialog(
          tester,
          targetDir: firstDir,
          enterPath: false,
          useBrowseButton: true,
        );
        expect(seenInitialDirs, equals(<String?>[null]));
        expect(
          controller.domainCatalog.domains.single.promptsExportDirectory,
          firstDir.path,
        );
        expect(lastResult, isNotNull);
        expect(
          firstFiles.map((f) => SpecStorageIo.fileNameOf(f.path)),
          equals(<String>[
            '20261128-185203-01-usecase-implementation-issue-invoice.md',
            '20261128-185203-02-usecase-unit-test-issue-invoice.md',
          ]),
        );

        // Deuxième ouverture : le dossier persisté du domaine est pré-rempli et passé à pickDirectory.
        await tester.tap(
          find.byKey(const ValueKey('build-export-selected-prompts-btn')),
        );
        await tester.pumpAndSettle();
        final dirField = tester.widget<TextField>(
          find.byKey(const ValueKey('build-export-prompts-dir-field')),
        );
        expect(dirField.controller?.text, firstDir.path);
        expect(
          find.text(
            '20261128-185203-01-usecase-implementation-issue-invoice.md',
          ),
          findsOneWidget,
        );
        expect(
          find.text('20261128-185203-02-usecase-unit-test-issue-invoice.md'),
          findsOneWidget,
        );

        // Réordonne : remonte le Test unitaire en position 01 -> vérifie l'aperçu temps réel.
        await tester.tap(
          find.byKey(
            const ValueKey(
              'build-export-prompt-up-useCase:uc_issue_invoice:useCaseSaga:unitTest',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('20261128-185203-01-usecase-unit-test-issue-invoice.md'),
          findsOneWidget,
        );
        expect(
          find.text(
            '20261128-185203-02-usecase-implementation-issue-invoice.md',
          ),
          findsOneWidget,
        );

        // Teste la réinitialisation de l'ordre puis inverse à nouveau avant d'exporter.
        await tester.tap(
          find.byKey(const ValueKey('build-export-prompts-reset-order-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            '20261128-185203-01-usecase-implementation-issue-invoice.md',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(
            const ValueKey(
              'build-export-prompt-down-useCase:uc_issue_invoice:useCaseSaga:implementation',
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('build-export-prompts-browse-btn')),
        );
        await tester.pumpAndSettle();
        expect(seenInitialDirs, equals(<String?>[null, firstDir.path]));
        expect(dirField.controller?.text, secondDir.path);

        await tester.tap(
          find.byKey(const ValueKey('build-export-prompts-confirm-btn')),
        );
        await _waitForPromptsExportIdle(tester);

        expect(
          controller.domainCatalog.domains.single.promptsExportDirectory,
          secondDir.path,
        );
        final secondFiles =
            secondDir
                .listSync()
                .whereType<File>()
                .map((f) => SpecStorageIo.fileNameOf(f.path))
                .toList()
              ..sort();
        expect(
          secondFiles,
          equals(<String>[
            '20261128-185203-01-usecase-unit-test-issue-invoice.md',
            '20261128-185203-02-usecase-implementation-issue-invoice.md',
          ]),
        );
        expect(
          lastResult!.exportedFiles.map((e) => e.prompt.role).toList(),
          equals(<BuildHexaPromptRole>[
            BuildHexaPromptRole.unitTest,
            BuildHexaPromptRole.implementation,
          ]),
        );
      },
    );

    testWidgets(
      'Build : domaine sans élément de design permet d’accéder aux Prompts IA (Boilerplate, Dev Tools, etc.)',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final emptyDomain = FunctionalDomain(
          id: 'dom_bootstrap',
          name: 'Bootstrap',
          description: 'Domaine initial sans élément de design.',
          domainCode: 'bootstrap',
        );
        final controller = _createController(
          DomainCatalog(domains: <FunctionalDomain>[emptyDomain]),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await tester.pumpWidget(
          SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Build'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-link-agentic_prompts')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('build-domain-empty-state')),
          findsOneWidget,
        );
        // La barre supérieure expose le sélecteur de stack et le bouton Prompts IA actif.
        expect(
          find.byKey(const ValueKey('build-domain-stack-selector')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('build-search-field')), findsNothing);
        final topNextBtn = find.byKey(const ValueKey('build-next-prompts-btn'));
        expect(topNextBtn, findsOneWidget);
        expect(tester.widget<FilledButton>(topNextBtn).onPressed, isNotNull);

        // Ouvre les Prompts IA via le bouton de l'état vide.
        await tester.tap(
          find.byKey(const ValueKey('build-empty-next-prompts-btn')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('build-prompts-selection-page')),
          findsOneWidget,
        );
        expect(
          find.text(
            'Build › ${BuildLinksView.agenticPromptsLabel} › Sélection des Prompts IA',
          ),
          findsOneWidget,
        );

        final promptsScrollable = find.descendant(
          of: find.byKey(const ValueKey('build-prompts-selection-page')),
          matching: find.byType(Scrollable),
        );
        for (final sectionName in const <String>[
          'outbound',
          'inbound',
          'boilerplate',
          'devTools',
          'checkIntegration',
          'playground',
        ]) {
          final groupKey = ValueKey('build-prompt-group-standalone-$sectionName');
          await tester.scrollUntilVisible(
            find.byKey(groupKey),
            400,
            scrollable: promptsScrollable,
          );
          await tester.pumpAndSettle();
          expect(find.byKey(groupKey), findsOneWidget);
        }

        // Retour au niveau 0 puis nouvel accès via le bouton de la barre d'outils.
        await tester.tap(find.byKey(const ValueKey('build-items-crumb')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('build-domain-empty-state')),
          findsOneWidget,
        );

        await tester.tap(topNextBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('build-prompts-selection-page')),
          findsOneWidget,
        );
      },
    );
  });

  group('Presets BFF (NestJS), Front Flutter (Clean + Riverpod) & onglets par type', () {
    test(
      'BuildHexaPromptGenerator adapte les groupes et prompts aux stacks BFF et Front Flutter',
      () {
        final billing = _buildBillingDomain();
        final projection = BuildDomainDesignItems.fromDomain(billing);
        final invoiceItem = projection.models.firstWhere(
          (m) => m.name == 'Invoice',
        );

        // 1. Stack BFF (TypeScript / NestJS)
        final bffGroups = BuildHexaPromptGenerator.generateGroups(
          domain: billing,
          selectedItems: <BuildDesignItem>[invoiceItem],
          techStack: BuildTechStackProfile.bffTsNestJsPreset,
          referenceDate: DateTime.utc(2026, 11, 29),
        );
        // Modèle sans persistance DB métier (2 prompts) + 8 sections autonomes BFF.
        expect(bffGroups.first.prompts, hasLength(2));
        expect(
          bffGroups.first.prompts.any(
            (p) => p.section == BuildTechStackSection.persistence,
          ),
          isFalse,
        );
        final bffStandaloneSections = bffGroups
            .skip(1)
            .map((g) => g.standaloneSection)
            .toList();
        expect(
          bffStandaloneSections,
          equals(const <BuildTechStackSection>[
            BuildTechStackSection.bffContracts,
            BuildTechStackSection.bffOrchestration,
            BuildTechStackSection.bffDownstream,
            BuildTechStackSection.bffAuthSession,
            BuildTechStackSection.boilerplate,
            BuildTechStackSection.devTools,
            BuildTechStackSection.checkIntegration,
            BuildTechStackSection.playground,
          ]),
        );
        final bffDownstreamImpl = bffGroups
            .firstWhere(
              (g) => g.standaloneSection == BuildTechStackSection.bffDownstream,
            )
            .prompts
            .first;
        expect(
          bffDownstreamImpl.promptMarkdown,
          allOf(
            contains('stack: bff-ts-nestjs'),
            contains('stackType: bff'),
            contains('Anti-Corruption Layer'),
            contains('src/\n└── modules/\n    └── billing/\n        └── downstream/'),
          ),
        );

        // 2. Stack Front Flutter (Clean Architecture + Riverpod)
        final flutterGroups = BuildHexaPromptGenerator.generateGroups(
          domain: billing,
          selectedItems: <BuildDesignItem>[invoiceItem],
          techStack: BuildTechStackProfile.frontFlutterRiverpodPreset,
          referenceDate: DateTime.utc(2026, 11, 29),
        );
        // Modèle sans persistance MongoDB (2 prompts Domain) + 9 sections autonomes Front Mobile.
        expect(flutterGroups.first.prompts, hasLength(2));
        expect(
          flutterGroups.first.prompts.first.promptMarkdown,
          allOf(
            contains('lib/\n└── features/\n    └── billing/\n        └── domain/'),
            contains('CLEAN ARCHITECTURE'),
          ),
        );
        final flutterStandaloneSections = flutterGroups
            .skip(1)
            .map((g) => g.standaloneSection)
            .toList();
        expect(
          flutterStandaloneSections,
          equals(const <BuildTechStackSection>[
            BuildTechStackSection.frontData,
            BuildTechStackSection.frontState,
            BuildTechStackSection.frontPresentation,
            BuildTechStackSection.frontNavigation,
            BuildTechStackSection.frontPlatform,
            BuildTechStackSection.boilerplate,
            BuildTechStackSection.devTools,
            BuildTechStackSection.checkIntegration,
            BuildTechStackSection.playground,
          ]),
        );
        final flutterStateImpl = flutterGroups
            .firstWhere(
              (g) => g.standaloneSection == BuildTechStackSection.frontState,
            )
            .prompts
            .first;
        expect(
          flutterStateImpl.promptMarkdown,
          allOf(
            contains('stack: flutter-clean-riverpod'),
            contains('stackType: front-mobile'),
            contains('RIVERPOD'),
            contains('presentation/\n            ├── state/'),
          ),
        );

        // 3. Stack Front Web (TypeScript / Nuxt)
        final nuxtGroups = BuildHexaPromptGenerator.generateGroups(
          domain: billing,
          selectedItems: <BuildDesignItem>[invoiceItem],
          techStack: BuildTechStackProfile.frontTsNuxtPreset,
          referenceDate: DateTime.utc(2026, 11, 29),
        );
        expect(nuxtGroups.first.prompts, hasLength(2));
        final nuxtStandaloneSections = nuxtGroups
            .skip(1)
            .map((g) => g.standaloneSection)
            .toList();
        expect(
          nuxtStandaloneSections,
          equals(const <BuildTechStackSection>[
            BuildTechStackSection.frontData,
            BuildTechStackSection.frontState,
            BuildTechStackSection.frontPresentation,
            BuildTechStackSection.frontNavigation,
            BuildTechStackSection.boilerplate,
            BuildTechStackSection.devTools,
            BuildTechStackSection.checkIntegration,
            BuildTechStackSection.playground,
          ]),
        );
        final nuxtStateImpl = nuxtGroups
            .firstWhere(
              (g) => g.standaloneSection == BuildTechStackSection.frontState,
            )
            .prompts
            .first;
        expect(
          nuxtStateImpl.promptMarkdown,
          allOf(
            contains('stack: front-ts-nuxt'),
            contains('stackType: front-web'),
            contains('Pinia'),
            contains('app/\n└── features/\n    └── billing/\n        └── state/'),
          ),
        );
      },
    );

    testWidgets(
      'BuildTechStacksView adapte dynamiquement les onglets selon le type de stack et permet d’importer les presets manquants',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1500, 920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // Simule un ancien workspace n'ayant que la stack Backend historique.
        final controller = _createController(
          DomainCatalog(
            domains: <FunctionalDomain>[_buildBillingDomain()],
            techStacks: const <BuildTechStackProfile>[
              BuildTechStackProfile.tsNestJsPreset,
            ],
          ),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await tester.pumpWidget(
          SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Build'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('build-link-tech_stacks')));
        await tester.pumpAndSettle();

        // Onglets Backend visibles (Domain, Persistance), onglets BFF/Front masqués.
        expect(find.byKey(const ValueKey('tech-stack-tab-domain')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tech-stack-tab-persistence')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-bffContracts')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-frontState')),
          findsNothing,
        );

        // Bouton d'import 1-clic des 2 presets manquants (BFF + Front Flutter).
        final importBtn = find.byKey(
          const ValueKey('tech-stack-import-missing-presets-btn'),
        );
        expect(importBtn, findsOneWidget);
        await tester.tap(importBtn);
        await tester.pumpAndSettle();

        expect(
          controller.domainCatalog.techStacks.map((s) => s.id),
          containsAll(<String>[
            BuildTechStackProfile.defaultTsNestJsId,
            BuildTechStackProfile.defaultBffTsNestJsId,
            BuildTechStackProfile.defaultFrontTsNuxtId,
            BuildTechStackProfile.defaultFrontFlutterRiverpodId,
          ]),
        );
        expect(importBtn, findsNothing);

        // Sélectionne le preset BFF -> onglets dédiés BFF affichés.
        await tester.tap(
          find.byKey(
            const ValueKey(
              'tech-stack-item-${BuildTechStackProfile.defaultBffTsNestJsId}',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('tech-stack-tab-bffContracts')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-bffOrchestration')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-bffDownstream')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-bffAuthSession')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-persistence')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-reset-preset-btn')),
          findsOneWidget,
        );

        // Sélectionne le preset Front Flutter -> onglets Clean + Riverpod + Natifs & Offline.
        await tester.tap(
          find.byKey(
            const ValueKey(
              'tech-stack-item-${BuildTechStackProfile.defaultFrontFlutterRiverpodId}',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('tech-stack-tab-domain')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tech-stack-tab-frontData')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-frontState')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-frontPresentation')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-frontNavigation')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-frontPlatform')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-bffContracts')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('tech-stack-tab-useCaseSaga')),
          findsNothing,
        );

        // Crée une nouvelle stack de type Front Web -> libellés Web et sans Natifs & Offline.
        await tester.tap(find.byKey(const ValueKey('tech-stack-add-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tech-stack-type-field')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Front Web').last);
        await tester.pumpAndSettle();

        expect(find.text('State & Store'), findsOneWidget);
        expect(find.text('UI & Composants'), findsOneWidget);
        expect(find.text('Routing & Guards'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tech-stack-tab-frontPlatform')),
          findsNothing,
        );
      },
    );

    test(
      'BuildHexaPromptGenerator injecte targetService (YAML + Applicatif Cible) et résout la stack de l’applicatif',
      () {
        final billing = _buildBillingDomain().copyWith(
          techStackId: BuildTechStackProfile.defaultTsNestJsId,
        );
        const bffService = Microservice(
          id: 'svc_billing_bff',
          domainId: 'dom_billing',
          serviceCode: 'billing-bff',
          name: 'BFF Facturation',
          kind: DomainSystemKind.bff,
          description: 'Agrège factures et moyens de paiement pour le portail.',
          techStackId: BuildTechStackProfile.defaultBffTsNestJsId,
        );
        final catalog = DomainCatalog(
          domains: <FunctionalDomain>[billing],
          microservices: const <Microservice>[bffService],
        );
        final projection = BuildDomainDesignItems.fromDomain(billing);
        final invoiceItem = projection.models.firstWhere(
          (m) => m.name == 'Invoice',
        );

        final groups = BuildHexaPromptGenerator.generateGroups(
          domain: billing,
          selectedItems: <BuildDesignItem>[invoiceItem],
          catalog: catalog,
          targetService: bffService,
          referenceDate: DateTime.utc(2026, 11, 29),
        );

        // Utilise la stack BFF de l'applicatif (et non la stack Backend du domaine).
        expect(
          groups.any(
            (g) => g.standaloneSection == BuildTechStackSection.bffContracts,
          ),
          isTrue,
        );
        expect(
          groups.any(
            (g) => g.standaloneSection == BuildTechStackSection.outbound,
          ),
          isFalse,
        );

        final firstPrompt = groups.first.prompts.first;
        final yaml =
            loadYaml(
                  BuildHexaPromptGenerator.extractYamlHeader(
                    firstPrompt.promptMarkdown,
                  )!,
                )
                as YamlMap;
        expect(yaml['generation']['application'], 'billing-bff');
        expect(yaml['generation']['applicationKind'], 'bff');
        expect(yaml['generation']['stack'], 'bff-ts-nestjs');
        expect(yaml['tags'], contains('billing-bff'));
        expect(
          firstPrompt.promptMarkdown,
          allOf(
            contains('## Applicatif Cible'),
            contains('BFF Facturation'),
            contains('`billing-bff`'),
            contains('Agrège factures et moyens de paiement pour le portail.'),
          ),
        );
      },
    );

    testWidgets(
      'Build › Prompts agentiques : sélecteur d’applicatif (1er par défaut, bascule BFF/Mobile/Domaine global, stack & dossier dédiés)',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1500, 920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final bffExportDir = Directory.systemTemp.createTempSync(
          'ssf_bff_export_',
        );
        addTearDown(() {
          if (bffExportDir.existsSync()) {
            bffExportDir.deleteSync(recursive: true);
          }
        });

        final billing = _buildBillingDomain().copyWith(
          techStackId: BuildTechStackProfile.defaultTsNestJsId,
          promptsExportDirectory: r'C:\dev\prompts\billing-domain',
        );
        const bffService = Microservice(
          id: 'svc_billing_bff',
          domainId: 'dom_billing',
          serviceCode: 'billing-bff',
          name: 'BFF Facturation',
          kind: DomainSystemKind.bff,
          techStackId: BuildTechStackProfile.defaultBffTsNestJsId,
        );
        const mobileService = Microservice(
          id: 'svc_billing_mobile',
          domainId: 'dom_billing',
          serviceCode: 'billing-mobile',
          name: 'App Facturation Mobile',
          kind: DomainSystemKind.mobileApp,
        );
        const externalStripe = Microservice(
          id: 'svc_stripe',
          domainId: 'dom_billing',
          serviceCode: 'stripe-api',
          name: 'Stripe Paiement',
          kind: DomainSystemKind.externalApp,
        );

        final controller = _createController(
          DomainCatalog(
            domains: <FunctionalDomain>[billing],
            microservices: const <Microservice>[
              bffService,
              mobileService,
              externalStripe,
            ],
          ),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BuildDesignItemsView(
                controller: controller,
                pickDirectory: (String? initialDirectory) async =>
                    bffExportDir.path,
                nowProvider: () => DateTime(2026, 11, 29, 18, 0, 0),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Fil d'Ariane : sélecteur d'applicatif présent juste après le domaine,
        // avec le 1er applicatif interne (BFF) sélectionné par défaut.
        final appCrumb = find.byKey(const ValueKey('build-application-crumb'));
        expect(appCrumb, findsOneWidget);
        expect(
          find.descendant(
            of: appCrumb,
            matching: find.text('BFF Facturation'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appCrumb, matching: find.text('BFF')),
          findsOneWidget,
        );
        // La stack affichée dans la barre d'outils correspond à celle du BFF.
        expect(
          tester
              .widget<DropdownButton<String?>>(
                find.byKey(const ValueKey('build-domain-stack-selector')),
              )
              .value,
          BuildTechStackProfile.defaultBffTsNestJsId,
        );

        // Vérifie que le menu du fil d'Ariane liste Domaine global + applicatifs internes,
        // et exclut Stripe (externalApp).
        await tester.tap(appCrumb);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('build-application-option-domain')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('build-application-option-${bffService.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('build-application-option-${mobileService.id}')),
          findsOneWidget,
        );
        expect(find.textContaining('Stripe Paiement'), findsNothing);
        // Ferme le menu en re-sélectionnant BFF Facturation.
        await tester.tap(
          find.byKey(ValueKey('build-application-option-${bffService.id}')),
        );
        await tester.pumpAndSettle();

        // Passe au niveau 1 (Sélection des Prompts IA) : le même chevron d'applicatif reste visible.
        await tester.tap(find.byKey(const ValueKey('build-next-prompts-btn')));
        await tester.pumpAndSettle();

        expect(appCrumb, findsOneWidget);
        expect(
          find.descendant(
            of: appCrumb,
            matching: find.text('BFF Facturation'),
          ),
          findsOneWidget,
        );
        // Groupes BFF affichés.
        expect(
          find.byKey(const ValueKey('build-prompt-group-standalone-bffContracts')),
          findsOneWidget,
        );

        // Exporte un prompt du BFF : le dialogue s'initialise avec le dossier de repli du domaine,
        // puis persiste le nouveau dossier sur le Microservice BFF sans altérer le domaine.
        await tester.tap(
          find.byKey(const ValueKey('build-export-selected-prompts-btn')),
        );
        await tester.pumpAndSettle();
        final dirField = tester.widget<TextField>(
          find.byKey(const ValueKey('build-export-prompts-dir-field')),
        );
        expect(dirField.controller?.text, r'C:\dev\prompts\billing-domain');
        await tester.tap(
          find.byKey(const ValueKey('build-export-prompts-browse-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-export-prompts-confirm-btn')),
        );
        await _waitForPromptsExportIdle(tester);

        final savedBff = controller.domainCatalog.microservices.firstWhere(
          (s) => s.id == bffService.id,
        );
        expect(savedBff.promptsExportDirectory, bffExportDir.path);
        expect(
          controller.domainCatalog.domains.single.promptsExportDirectory,
          r'C:\dev\prompts\billing-domain',
        );

        // Bascule depuis le fil d'Ariane vers l'applicatif Mobile (sans stack) ->
        // la bannière 1-clic suggère Front Flutter.
        await tester.tap(appCrumb);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey('build-application-option-${mobileService.id}')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: appCrumb,
            matching: find.text('App Facturation Mobile'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('build-prompts-no-stack-banner')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Appliquer Front Flutter — Clean + Riverpod'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('build-prompts-apply-default-stack-btn')),
        );
        await tester.pumpAndSettle();

        final updatedMobile = controller.domainCatalog.microservices.firstWhere(
          (s) => s.id == mobileService.id,
        );
        expect(
          updatedMobile.techStackId,
          BuildTechStackProfile.defaultFrontFlutterRiverpodId,
        );
        // La stack du domaine reste intacte (Backend NestJS).
        expect(
          controller.domainCatalog.domains.single.techStackId,
          BuildTechStackProfile.defaultTsNestJsId,
        );
        expect(
          find.byKey(const ValueKey('build-prompt-group-standalone-frontData')),
          findsOneWidget,
        );

        // Bascule depuis le fil d'Ariane vers « Domaine global » -> retrouve la stack Backend du domaine.
        await tester.tap(appCrumb);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-application-option-domain')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: appCrumb,
            matching: find.text('Domaine applicatif global'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('build-prompt-group-standalone-outbound')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('build-prompt-group-standalone-frontData')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Build › Prompts agentiques › Aperçu global génère un HTML avec JSON valide malgré les commentaires <!-- Étape ... -->',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final billing = _buildBillingDomain();
        final invoiceNodeId = billing.contracts!.groups.first.children.single.id;
        final controller = _createController(
          DomainCatalog(domains: <FunctionalDomain>[billing]),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        File? capturedHtmlFile;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BuildDesignItemsView(
                controller: controller,
                markdownViewerSurfaceBuilder: (context, htmlFile, registerJs) {
                  capturedHtmlFile = htmlFile;
                  return Text('Aperçu prêt : ${htmlFile.path}');
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _clearDefaultCodeReadyFilter(tester);

        // Sélectionne le 1er modèle (4 prompts) puis ouvre Sélection des Prompts IA.
        await tester.tap(
          find.byKey(ValueKey('build-item-model-$invoiceNodeId')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('build-next-prompts-btn')));
        await tester.pumpAndSettle();

        // Clique sur le bouton « Aperçu » de la barre d'outils.
        await tester.tap(
          find.byKey(const ValueKey('build-prompts-preview-all-btn')),
        );
        await tester.pump();
        for (var i = 0; i < 200 && capturedHtmlFile == null; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-md-viewer-dialog')),
          findsOneWidget,
        );
        expect(capturedHtmlFile, isNotNull);

        final html = await tester.runAsync(
          () => capturedHtmlFile!.readAsString(),
        );
        expect(html, isNotNull);
        expect(html!, isNot(contains(r'<\!--')));
        expect(html, contains(r'\u003c!-- Étape 1/'));
        final match = RegExp(
          r'<script id="ssf-markdown-source" type="application/json">(.*?)</script>',
          dotAll: true,
        ).firstMatch(html);
        expect(match, isNotNull);
        final decoded = jsonDecode(match!.group(1)!) as String;
        expect(decoded, contains('<!-- Étape 1/'));
        expect(
          decoded,
          contains('# Plan d’implémentation — Architecture Hexagonale'),
        );
      },
    );

    test(
      'Rattachement serviceId (Backend & Frontend) : sérialisation JSON, patch DSL par défaut et filtrage BuildDomainDesignItems par service',
      () {
        const svcBillingApi = Microservice(
          id: 'svc_billing_api',
          domainId: 'dom_budget',
          serviceCode: 'billing-api',
          name: 'Billing API',
          kind: DomainSystemKind.microservice,
        );
        const svcReportingApi = Microservice(
          id: 'svc_reporting_api',
          domainId: 'dom_budget',
          serviceCode: 'reporting-api',
          name: 'Reporting API',
          kind: DomainSystemKind.microservice,
        );
        const svcWebPortal = Microservice(
          id: 'svc_budget_web',
          domainId: 'dom_budget',
          serviceCode: 'budget-web',
          name: 'Portail Budget Web',
          kind: DomainSystemKind.webFront,
        );

        // 1. Auto-affectation serviceId via patch DSL (Contrats, Inbound, Outbound) + roundtrip JSON.
        final contractsA = DomainContracts.empty.patch(
          'models:\n  Invoice: model\n',
          null,
          svcBillingApi.id,
        );
        final invoiceNode = contractsA.groups.first.children.single;
        expect(contractsA.details[invoiceNode.id]?.serviceId, svcBillingApi.id);

        final contractsAB = contractsA.patch(
          'models:\n  Invoice: model\n  BudgetReport: model\n  SharedLedger: model\n',
          null,
          svcReportingApi.id,
        );
        final reportNode = contractsAB.groups.first.children.firstWhere(
          (n) => n.name == 'BudgetReport',
        );
        final sharedNode = contractsAB.groups.first.children.firstWhere(
          (n) => n.name == 'SharedLedger',
        );
        final contractsFinal = contractsAB.edit(
          sharedNode,
          sharedNode.type,
          ContractDetails(title: 'Grand livre partagé'),
        );
        expect(
          contractsFinal.details[invoiceNode.id]?.serviceId,
          svcBillingApi.id,
        );
        expect(
          contractsFinal.details[reportNode.id]?.serviceId,
          svcReportingApi.id,
        );
        expect(contractsFinal.details[sharedNode.id]?.serviceId, isNull);

        // Roundtrip JSON des détails Backend.
        final rehydratedDetail = ContractDetails.fromJson(
          contractsFinal.details[invoiceNode.id]!.toJson(),
        );
        expect(rehydratedDetail.serviceId, svcBillingApi.id);

        final inboundPatched = DomainInboundEndpoints.empty.patch(
          'invoices:\n  GET /invoices:\n',
          defaultServiceId: svcBillingApi.id,
        );
        final epId = inboundPatched.endpoints.single.id;
        expect(inboundPatched.detailsFor(epId).serviceId, svcBillingApi.id);
        expect(
          EndpointDetails.fromJson(
            inboundPatched.detailsFor(epId).toJson(),
          ).serviceId,
          svcBillingApi.id,
        );

        final outboundPatched = DomainOutboundMappings.empty.patch(
          'stripe:\n  POST /v1/charges:\n',
          defaultServiceId: svcBillingApi.id,
        );
        final callId = outboundPatched.calls.single.id;
        expect(outboundPatched.detailsFor(callId).serviceId, svcBillingApi.id);
        expect(
          OutboundCallDetails.fromJson(
            outboundPatched.detailsFor(callId).toJson(),
          ).serviceId,
          svcBillingApi.id,
        );

        // 2. Projection BuildDomainDesignItems filtrée par service Backend vs Frontend vs Domaine global.
        final voBilling = ValueObjectSpec(
          id: 'vo_inv_num',
          technicalName: 'InvoiceNumber',
          name: 'Numéro facture',
          serviceId: svcBillingApi.id,
        );
        final voReporting = ValueObjectSpec(
          id: 'vo_fiscal_yr',
          technicalName: 'FiscalYear',
          name: 'Année fiscale',
          serviceId: svcReportingApi.id,
        );
        final ucBilling = ApplicationUseCaseSpec(
          id: 'uc_issue_inv',
          code: 'UC-001',
          name: 'IssueInvoice',
          serviceId: svcBillingApi.id,
        );
        final ucReporting = ApplicationUseCaseSpec(
          id: 'uc_export_rep',
          code: 'UC-002',
          name: 'ExportReport',
          serviceId: svcReportingApi.id,
        );
        final sagaBilling = OrchestrationSagaSpec(
          id: 'saga_billing',
          code: 'SAGA-001',
          name: 'InvoiceSettlementSaga',
          serviceId: svcBillingApi.id,
        );
        final webScreen = FrontendScreenDesignSpec(
          id: 'scr_budget_dash',
          code: 'SCR-001',
          technicalName: 'BudgetDashboardScreen',
          name: 'Tableau de bord Budget',
          routePath: '/budget',
          applicationId: svcWebPortal.id,
        );

        // Vérifie le roundtrip JSON sur VO, UseCase et Saga.
        expect(ValueObjectSpec.fromJson(voBilling.toJson()).serviceId, svcBillingApi.id);
        expect(ApplicationUseCaseSpec.fromJson(ucBilling.toJson()).serviceId, svcBillingApi.id);
        expect(OrchestrationSagaSpec.fromJson(sagaBilling.toJson()).serviceId, svcBillingApi.id);

        final domain = FunctionalDomain(
          id: 'dom_budget',
          domainCode: 'budget',
          name: 'Budget IT',
          contracts: contractsFinal,
          valueObjects: <ValueObjectSpec>[voBilling, voReporting],
          useCaseOrchestration: UseCaseOrchestrationSpec(
            useCases: <ApplicationUseCaseSpec>[ucBilling, ucReporting],
            sagas: <OrchestrationSagaSpec>[sagaBilling],
          ),
          inboundEndpoints: inboundPatched,
          outboundMappings: outboundPatched,
          frontendDesign: FrontendDesignSpec(
            screens: <FrontendScreenDesignSpec>[webScreen],
          ),
        );
        final catalog = DomainCatalog(
          domains: <FunctionalDomain>[domain],
          microservices: const <Microservice>[
            svcBillingApi,
            svcReportingApi,
            svcWebPortal,
          ],
        );

        // Filtre Billing API (backend) -> inclut Billing API + partagés, exclut Reporting API & Front Web.
        final billingProjection = BuildDomainDesignItems.fromDomain(
          domain,
          catalog: catalog,
          targetApplicationId: svcBillingApi.id,
        );
        expect(
          billingProjection.models.map((i) => i.name),
          unorderedEquals(<String>['Invoice', 'SharedLedger']),
        );
        expect(
          billingProjection.models
              .firstWhere((i) => i.name == 'Invoice')
              .serviceName,
          'Billing API',
        );
        expect(
          billingProjection.valueObjects.map((i) => i.name),
          equals(<String>['InvoiceNumber']),
        );
        expect(
          billingProjection.useCases.map((i) => i.name),
          equals(<String>['IssueInvoice']),
        );
        expect(
          billingProjection.sagas.map((i) => i.name),
          equals(<String>['InvoiceSettlementSaga']),
        );
        expect(billingProjection.frontScreens, isEmpty);

        // Filtre Reporting API (backend) -> exclut Billing API & Front Web.
        final reportingProjection = BuildDomainDesignItems.fromDomain(
          domain,
          catalog: catalog,
          targetApplicationId: svcReportingApi.id,
        );
        expect(
          reportingProjection.models.map((i) => i.name),
          unorderedEquals(<String>['BudgetReport', 'SharedLedger']),
        );
        expect(
          reportingProjection.useCases.map((i) => i.name),
          equals(<String>['ExportReport']),
        );
        expect(reportingProjection.sagas, isEmpty);
        expect(reportingProjection.frontScreens, isEmpty);

        // Filtre Portail Budget Web (frontend) -> affiche les écrans Front et masque les artefacts Backend.
        final webProjection = BuildDomainDesignItems.fromDomain(
          domain,
          catalog: catalog,
          targetApplicationId: svcWebPortal.id,
        );
        expect(
          webProjection.frontScreens.map((i) => i.name),
          equals(<String>['BudgetDashboardScreen']),
        );
        expect(webProjection.models, isEmpty);
        expect(webProjection.useCases, isEmpty);

        // Domaine global (null) -> affiche tous les items Backend + Frontend.
        final globalProjection = BuildDomainDesignItems.fromDomain(
          domain,
          catalog: catalog,
        );
        expect(globalProjection.models, hasLength(3));
        expect(globalProjection.useCases, hasLength(2));
        expect(globalProjection.frontScreens, hasLength(1));
      },
    );

    testWidgets(
      'Design › Concepteur Backend (breadcrumb service) affecte le serviceId puis Build › Prompts filtre les cartes via le breadcrumb existant',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1500, 920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const svcBillingApi = Microservice(
          id: 'svc_billing_api',
          domainId: 'dom_budget',
          serviceCode: 'billing-api',
          name: 'Billing API',
          kind: DomainSystemKind.microservice,
        );
        const svcReportingApi = Microservice(
          id: 'svc_reporting_api',
          domainId: 'dom_budget',
          serviceCode: 'reporting-api',
          name: 'Reporting API',
          kind: DomainSystemKind.microservice,
        );
        const svcWebPortal = Microservice(
          id: 'svc_budget_web',
          domainId: 'dom_budget',
          serviceCode: 'budget-web',
          name: 'Portail Budget Web',
          kind: DomainSystemKind.webFront,
        );

        final domain = FunctionalDomain(
          id: 'dom_budget',
          domainCode: 'budget',
          name: 'Budget IT',
          useCaseOrchestration: UseCaseOrchestrationSpec(
            useCases: <ApplicationUseCaseSpec>[
              ApplicationUseCaseSpec(
                id: 'uc_reporting',
                code: 'UC-001',
                name: 'GenerateBudgetReport',
                serviceId: svcReportingApi.id,
              ),
            ],
          ),
          frontendDesign: FrontendDesignSpec(
            screens: <FrontendScreenDesignSpec>[
              FrontendScreenDesignSpec(
                id: 'scr_web_budget',
                code: 'SCR-001',
                technicalName: 'BudgetPortalScreen',
                name: 'Portail Budget',
                routePath: '/budget',
                applicationId: svcWebPortal.id,
              ),
            ],
          ),
        );

        final controller = _createController(
          DomainCatalog(
            domains: <FunctionalDomain>[domain],
            microservices: const <Microservice>[
              svcBillingApi,
              svcReportingApi,
              svcWebPortal,
            ],
          ),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        // 1. Ouvre Design › Cas d'usage & orchestration, sélectionne Billing API via le breadcrumb
        // et crée un Use Case : il hérite automatiquement de serviceId = svc_billing_api.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UseCaseOrchestrationView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final designServiceCrumb = find.byKey(
          const ValueKey('design-service-crumb'),
        );
        expect(designServiceCrumb, findsOneWidget);
        await tester.tap(designServiceCrumb);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey('design-service-option-svc_billing_api'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          controller.activeDesignBackendServiceIdFor('dom_budget'),
          svcBillingApi.id,
        );

        // Bascule sur l'onglet Use Cases : uc_reporting (Reporting API) est masqué.
        await tester.tap(find.byKey(const ValueKey('usecase-tab-useCases')));
        await tester.pumpAndSettle();
        expect(find.text('GenerateBudgetReport'), findsNothing);

        // Ajoute un Use Case : le formulaire est pré-rempli avec Billing API.
        await tester.tap(find.byKey(const ValueKey('usecase-add-usecase-btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('usecase-form-name')),
          'ApproveBudgetLine',
        );
        await tester.tap(find.byKey(const ValueKey('usecase-form-save-btn')));
        await tester.pumpAndSettle();

        final createdUc = controller
            .useCaseOrchestrationOf('dom_budget')
            .useCases
            .firstWhere((u) => u.name == 'ApproveBudgetLine');
        expect(createdUc.serviceId, svcBillingApi.id);

        // 2. Passe sur Build › Prompts agentiques et filtre les cartes avec le breadcrumb existant.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BuildDesignItemsView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _clearDefaultCodeReadyFilter(tester);

        // Par défaut, le 1er service interne (Billing API) est sélectionné :
        // seule la carte ApproveBudgetLine est visible (GenerateBudgetReport & BudgetPortalScreen masqués).
        expect(find.text('ApproveBudgetLine'), findsOneWidget);
        expect(find.text('GenerateBudgetReport'), findsNothing);
        expect(find.text('BudgetPortalScreen'), findsNothing);
        expect(
          find.byKey(ValueKey('build-item-service-useCase-${createdUc.id}')),
          findsOneWidget,
        );

        // Bascule sur Reporting API dans le breadcrumb Build.
        final buildAppCrumb = find.byKey(
          const ValueKey('build-application-crumb'),
        );
        await tester.tap(buildAppCrumb);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey('build-application-option-svc_reporting_api'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('GenerateBudgetReport'), findsOneWidget);
        expect(find.text('ApproveBudgetLine'), findsNothing);

        // Bascule sur Portail Budget Web dans le breadcrumb Build.
        await tester.tap(buildAppCrumb);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey('build-application-option-svc_budget_web'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('BudgetPortalScreen'), findsOneWidget);
        expect(find.text('ApproveBudgetLine'), findsNothing);
        expect(find.text('GenerateBudgetReport'), findsNothing);

        // Bascule sur Domaine global : les 3 cartes sont visibles.
        await tester.tap(buildAppCrumb);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-application-option-domain')),
        );
        await tester.pumpAndSettle();
        expect(find.text('ApproveBudgetLine'), findsOneWidget);
        expect(find.text('GenerateBudgetReport'), findsOneWidget);
        expect(find.text('BudgetPortalScreen'), findsOneWidget);
      },
    );

    testWidgets(
      'Build : filtre Code ready actif par défaut et flags indépendants sur design, validation, code, delivery',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1500, 920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var contracts = DomainContracts.parse(
          'models:\n'
          '  OrderDraft: model\n'
          '  OrderReady: model\n'
          '  OrderCoded: model\n',
        );
        final draftNode = contracts.groups[0].children[0];
        final readyNode = contracts.groups[0].children[1];
        final codedNode = contracts.groups[0].children[2];
        contracts = contracts
            .edit(
              draftNode,
              draftNode.type,
              ContractDetails(
                states: const <ContractStage, ContractStatus>{
                  ContractStage.design: ContractStatus.done,
                  ContractStage.validation: ContractStatus.inProgress,
                },
              ),
            )
            .edit(
              readyNode,
              readyNode.type,
              ContractDetails(
                states: const <ContractStage, ContractStatus>{
                  ContractStage.design: ContractStatus.done,
                  ContractStage.validation: ContractStatus.done,
                  ContractStage.code: ContractStatus.inProgress,
                },
              ),
            )
            .edit(
              codedNode,
              codedNode.type,
              ContractDetails(
                states: const <ContractStage, ContractStatus>{
                  ContractStage.design: ContractStatus.done,
                  ContractStage.validation: ContractStatus.done,
                  ContractStage.code: ContractStatus.done,
                  ContractStage.delivery: ContractStatus.done,
                },
              ),
            );

        final domain = FunctionalDomain(
          id: 'dom_orders_flags',
          domainCode: 'orders',
          name: 'Commandes',
          contracts: contracts,
        );
        final controller = _createController(
          DomainCatalog(domains: <FunctionalDomain>[domain]),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: BuildDesignItemsView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        // Par défaut : « Code ready » actif -> seul OrderReady (validation=done & code!=done) est visible.
        final codeReadyChip = tester.widget<FilterChip>(
          find.byKey(const ValueKey('build-filter-code-ready')),
        );
        expect(codeReadyChip.selected, isTrue);
        expect(find.text('Code ready (1)'), findsOneWidget);
        expect(find.text('Validation : Terminé'), findsOneWidget);
        expect(find.text('Code : ≠ Terminé'), findsOneWidget);
        expect(find.text('OrderReady'), findsOneWidget);
        expect(find.text('OrderDraft'), findsNothing);
        expect(find.text('OrderCoded'), findsNothing);

        // Désactive le preset « Code ready » -> les 3 items réapparaissent.
        await tester.tap(find.byKey(const ValueKey('build-filter-code-ready')));
        await tester.pumpAndSettle();
        expect(find.text('OrderDraft'), findsOneWidget);
        expect(find.text('OrderReady'), findsOneWidget);
        expect(find.text('OrderCoded'), findsOneWidget);

        // Filtre via le flag Livraison = Terminé -> seul OrderCoded reste visible.
        await tester.tap(
          find.byKey(const ValueKey('build-filter-flag-delivery')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-filter-flag-delivery-done')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Livraison : Terminé'), findsOneWidget);
        expect(find.text('OrderCoded'), findsOneWidget);
        expect(find.text('OrderReady'), findsNothing);
        expect(find.text('OrderDraft'), findsNothing);

        // Filtre combiné Conception = Terminé + Validation = En cours -> OrderDraft uniquement.
        await tester.tap(
          find.byKey(const ValueKey('build-filter-flag-delivery')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-filter-flag-delivery-all')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-filter-flag-design')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-filter-flag-design-done')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-filter-flag-validation')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('build-filter-flag-validation-inProgress')),
        );
        await tester.pumpAndSettle();
        expect(find.text('OrderDraft'), findsOneWidget);
        expect(find.text('OrderReady'), findsNothing);
        expect(find.text('OrderCoded'), findsNothing);

        // Réinitialiser efface tous les flags et réaffiche les 3 cartes.
        await tester.tap(find.byKey(const ValueKey('build-filter-reset-btn')));
        await tester.pumpAndSettle();
        expect(find.text('OrderDraft'), findsOneWidget);
        expect(find.text('OrderReady'), findsOneWidget);
        expect(find.text('OrderCoded'), findsOneWidget);
      },
    );
  });
}
