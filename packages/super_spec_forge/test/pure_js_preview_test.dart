import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_js_preview_store'));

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
    : super(Directory('memory_js_preview_store'));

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
  _MemoryCompanyGlossaryStore() : super(Directory('memory_js_preview_store'));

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
  _MemoryModelDictionaryStore() : super(Directory('memory_js_preview_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_js_preview_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_js_preview_store'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}
}

class _MemoryRunCatalogStore extends RunCatalogStore {
  _MemoryRunCatalogStore() : super(Directory('memory_js_preview_store'));

  @override
  Future<RunCatalog> loadCatalog() async => RunCatalog.empty;

  @override
  Future<void> saveCatalog(RunCatalog catalog) async {}
}

class _FakeJsPreviewAiService implements SpecAiService {
  int callCount = 0;
  String? lastPrompt;
  String? lastSystemInstruction;
  bool? lastEnforceJson;
  List<String> responses = <String>[
    '```javascript\n'
        'class PercentageDiscountStrategy {\n'
        '  apply(amount) { return amount * 0.9; }\n'
        '}\n'
        'console.log("Discounted:", new PercentageDiscountStrategy().apply(100));\n'
        '```',
  ];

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
    final idx = callCount < responses.length
        ? callCount
        : responses.length - 1;
    callCount++;
    lastPrompt = prompt;
    lastSystemInstruction = systemInstructionOverride;
    lastEnforceJson = enforceJsonResponse;
    final payload = responses[idx];
    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

class _FakeJsSandboxExecutor implements JsSandboxExecutor {
  String? lastExecutedCode;
  JsSandboxExecutionResult nextResult = JsSandboxExecutionResult(
    success: true,
    logs: const <JsConsoleEntry>[
      JsConsoleEntry(level: JsConsoleLevel.log, message: 'Discounted: 90'),
      JsConsoleEntry(level: JsConsoleLevel.warn, message: 'Warning sample'),
    ],
    returnValue: '{"status":"ok"}',
    durationMs: 4,
  );

  @override
  Future<JsSandboxExecutionResult> execute(String code) async {
    lastExecutedCode = code;
    return nextResult;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('UseCaseJsPreviewAi & QuickJsSandboxRunner', () {
    test(
      'construit les prompts Use Case & Saga avec Design Patterns et extrait le JS des fences Markdown',
      () {
        final domain = FunctionalDomain(
          id: 'dom_billing',
          domainCode: 'billing',
          name: 'Facturation',
          contracts: DomainContracts.parse('models:\n  Invoice: model\n'),
        );
        final useCase = ApplicationUseCaseSpec(
          id: 'uc_1',
          code: 'UC-001',
          name: 'ComputeDiscount',
          title: 'Calculer une remise',
          targetAggregate: 'Invoice',
          businessGoal: 'Appliquer une remise selon le segment client.',
          outboundPorts: const <String>['InvoiceRepository'],
          possibleErrors: const <String>['InvoiceNotFound'],
          designPatterns: const <AppliedDesignPattern>[
            AppliedDesignPattern(
              pattern: DesignPatternKind.strategy,
              rationale: 'Encapsuler les règles de remise par segment',
            ),
          ],
        );
        final saga = OrchestrationSagaSpec(
          id: 'saga_1',
          code: 'SAGA-001',
          name: 'InvoiceSettlementSaga',
          title: 'Règlement facture',
          correlationKey: 'invoiceId',
          compensationMatrix: const <SagaCompensationRow>[
            SagaCompensationRow(
              id: 'comp_1',
              step: '1. Réservation crédit',
              nominalAction: 'reserveCredit()',
              compensationAction: 'releaseCredit()',
              rollbackTrigger: 'PaymentFailed',
            ),
          ],
          designPatterns: const <AppliedDesignPattern>[
            AppliedDesignPattern(
              pattern: DesignPatternKind.state,
              rationale: 'Machine à états de compensation',
            ),
          ],
        );

        final ucPrompt = UseCaseJsPreviewAi.buildUseCasePrompt(
          domain: domain,
          useCase: useCase,
        );
        expect(
          ucPrompt,
          allOf(
            contains('ComputeDiscount'),
            contains('InvoiceRepository'),
            contains('Strategy'),
            contains('Encapsuler les règles de remise par segment'),
            contains('https://refactoring.guru/design-patterns/strategy'),
          ),
        );

        final sagaPrompt = UseCaseJsPreviewAi.buildSagaPrompt(
          domain: domain,
          saga: saga,
        );
        expect(
          sagaPrompt,
          allOf(
            contains('InvoiceSettlementSaga'),
            contains('releaseCredit()'),
            contains('State'),
            contains('Machine à états de compensation'),
          ),
        );

        expect(
          UseCaseJsPreviewAi.extractJavaScriptCode(
            'Voici le code :\n```javascript\nconst x = 42;\nconsole.log(x);\n```\nFin.',
          ),
          'const x = 42;\nconsole.log(x);',
        );
        expect(
          UseCaseJsPreviewAi.extractJavaScriptCode('const a = 1;'),
          'const a = 1;',
        );
      },
    );

    test(
      'QuickJsSandboxRunner normalise les exports ES module et exécute ou rapporte proprement',
      () async {
        final normalized = QuickJsSandboxRunner.normalizeScriptForQuickJs(
          'export class OrderHandler {}\n'
          'export default function run() { return 1; }\n'
          'export const VERSION = 2;\n'
          'export { OrderHandler };\n',
        );
        expect(normalized, isNot(contains('export ')));
        expect(normalized, contains('class OrderHandler {}'));
        expect(normalized, contains('function run() { return 1; }'));
        expect(normalized, contains('const VERSION = 2;'));

        final runner = QuickJsSandboxRunner();
        final emptyRes = await runner.execute('   ');
        expect(emptyRes.success, isFalse);
        expect(emptyRes.errorMessage, contains('Aucun code'));

        // Si quickjs_c_bridge.dll est disponible sur la machine, vérifie l'exécution réelle.
        if (preloadSuperSpecForgeQuickJsBridge()) {
          final okRes = await runner.execute(
            'class Strategy { compute(v) { return v * 2; } }\n'
            'const s = new Strategy();\n'
            'console.log("result", s.compute(21));\n'
            'console.warn("attention");\n'
            'return { answer: s.compute(21) };',
          );
          expect(okRes.success, isTrue, reason: okRes.errorMessage);
          expect(okRes.logs, hasLength(2));
          expect(okRes.logs[0].level, JsConsoleLevel.log);
          expect(okRes.logs[0].message, 'result 42');
          expect(okRes.logs[1].level, JsConsoleLevel.warn);
          expect(okRes.returnValue, contains('"answer": 42'));

          final errRes = await runner.execute('throw new Error("boom-test");');
          expect(errRes.success, isFalse);
          expect(errRes.errorMessage, contains('boom-test'));
        }
      },
    );
  });

  group('UseCaseOrchestrationView — Bouton Aperçu JavaScript pur', () {
    testWidgets(
      'génère à la demande via IA sur Use Case, met en cache de session, exécute dans la sandbox QuickJS, régénère et fonctionne aussi sur Saga',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        String? copiedClipboard;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedClipboard = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        final catalog = DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_billing',
              domainCode: 'billing',
              name: 'Facturation',
              useCaseOrchestration: UseCaseOrchestrationSpec(
                useCases: [
                  ApplicationUseCaseSpec(
                    id: 'uc_1',
                    code: 'UC-001',
                    name: 'ComputeDiscount',
                    title: 'Calculer une remise',
                    designPatterns: const <AppliedDesignPattern>[
                      AppliedDesignPattern(
                        pattern: DesignPatternKind.strategy,
                        rationale: 'Stratégie de remise',
                      ),
                    ],
                  ),
                ],
                sagas: [
                  OrchestrationSagaSpec(
                    id: 'saga_1',
                    code: 'SAGA-001',
                    name: 'InvoiceSettlementSaga',
                    title: 'Règlement facture',
                    designPatterns: const <AppliedDesignPattern>[
                      AppliedDesignPattern(pattern: DesignPatternKind.state),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );

        final fakeAi = _FakeJsPreviewAiService()
          ..responses = <String>[
            '```javascript\n'
                'class PercentageDiscountStrategy { apply(v) { return v * 0.9; } }\n'
                'console.log("Discounted:", new PercentageDiscountStrategy().apply(100));\n'
                '```',
            '```javascript\n'
                'console.log("Regenerated V2");\n'
                '```',
            '```javascript\n'
                'console.log("Saga State OK");\n'
                '```',
          ];
        final fakeSandbox = _FakeJsSandboxExecutor();

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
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
              body: UseCaseOrchestrationView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
                jsSandboxExecutor: fakeSandbox,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Onglet Use Cases : ouvre l'aperçu JS pur sur UC-001.
        await tester.tap(find.byKey(const ValueKey('usecase-tab-useCases')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('usecase-js-preview-uc_1')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('pure-js-preview-dialog')),
          findsOneWidget,
        );
        expect(fakeAi.callCount, 1);
        expect(fakeAi.lastEnforceJson, isFalse);
        expect(fakeAi.lastPrompt, contains('ComputeDiscount'));
        expect(fakeAi.lastPrompt, contains('Strategy'));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('pure-js-preview-dialog')),
            matching: find.text('Strategy — Stratégie de remise'),
          ),
          findsOneWidget,
        );

        // Exécute dans la sandbox QuickJS et vérifie la console.
        await tester.tap(find.byKey(const ValueKey('js-preview-run-btn')));
        await tester.pumpAndSettle();

        expect(
          fakeSandbox.lastExecutedCode,
          contains('PercentageDiscountStrategy'),
        );
        expect(find.text('OK · 4 ms'), findsOneWidget);
        expect(find.text('Discounted: 90'), findsOneWidget);
        expect(find.text('Warning sample'), findsOneWidget);
        expect(find.text('{"status":"ok"}'), findsOneWidget);

        // Copie dans le presse-papiers.
        await tester.tap(find.byKey(const ValueKey('js-preview-copy-btn')));
        await tester.pumpAndSettle();
        expect(copiedClipboard, contains('PercentageDiscountStrategy'));

        // Ferme et rouvre -> servi depuis le cache de session (pas de 2e appel IA).
        await tester.tap(find.byKey(const ValueKey('js-preview-close-btn')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('usecase-js-preview-uc_1')),
        );
        await tester.pumpAndSettle();
        expect(fakeAi.callCount, 1);
        expect(
          find.byKey(const ValueKey('js-preview-cache-badge')),
          findsOneWidget,
        );

        // Régénérer avec l'IA déclenche un 2e appel et met à jour le code.
        await tester.tap(
          find.byKey(const ValueKey('js-preview-regenerate-btn')),
        );
        await tester.pumpAndSettle();
        expect(fakeAi.callCount, 2);

        // Simule une erreur sandbox sur le code régénéré.
        fakeSandbox.nextResult = JsSandboxExecutionResult(
          success: false,
          errorMessage: 'ReferenceError: foo is not defined',
          durationMs: 2,
        );
        await tester.tap(find.byKey(const ValueKey('js-preview-run-btn')));
        await tester.pumpAndSettle();
        expect(fakeSandbox.lastExecutedCode, contains('Regenerated V2'));
        expect(find.text('Erreur · 2 ms'), findsOneWidget);
        expect(
          find.text('ReferenceError: foo is not defined'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('js-preview-close-btn')));
        await tester.pumpAndSettle();

        // 2. Onglet Sagas : ouvre l'aperçu JS pur sur SAGA-001.
        await tester.tap(find.byKey(const ValueKey('usecase-tab-sagas')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('usecase-saga-js-preview-saga_1')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('pure-js-preview-dialog')),
          findsOneWidget,
        );
        expect(fakeAi.callCount, 3);
        expect(fakeAi.lastPrompt, contains('InvoiceSettlementSaga'));
        expect(fakeAi.lastPrompt, contains('State'));
      },
    );
  });

  group('DomainLayerJsPreviewAi & ContractDomainLayerView — Boutons JS', () {
    test(
      'construit les prompts Couche Domain complets et unitaires pour les 7 onglets',
      () {
        var contracts = DomainContracts.parse('models:\n  Order: model\n');
        final entry = contracts.groups.first.children.single;
        final layer = HexagonalDomainLayerSpec(
          invariants: [
            DomainInvariantSpec(
              id: 'inv_1',
              code: 'INV-01',
              title: 'Montant HT positif',
              rules: const <String>['montantHt > 0'],
              associatedMethods: const <String>['validatePositiveAmount()'],
              relatedAttributes: const <String>['montantHt'],
              violationError: 'InvalidOrderAmountError',
            ),
          ],
          stateChanges: [
            DomainStateChangeSpec(
              id: 'cmd_1',
              name: 'confirmOrder',
              title: 'Confirmation commande',
              fromStates: const <String>['BROUILLON'],
              toState: 'CONFIRMEE',
              emittedEvents: const <String>['OrderConfirmed'],
              domainErrors: const <String>['OrderAlreadyConfirmedError'],
            ),
          ],
          queries: [
            DomainQuerySpec(
              id: 'qry_1',
              name: 'canBeCancelled',
              title: 'Annulation possible',
              returnType: 'bool',
              formula: 'statut === "BROUILLON"',
            ),
          ],
          policyServices: [
            DomainPolicyServiceSpec(
              id: 'pol_1',
              name: 'DiscountPolicy',
              title: 'Politique de remise',
              collaborators: const <String>['Customer'],
              rules: const <String>['Remise max 15%'],
            ),
          ],
          factories: [
            DomainFactorySpec(
              id: 'fac_1',
              name: 'createDraftOrder',
              title: 'Création brouillon',
              initialState: 'BROUILLON',
              enforcedInvariants: const <String>['INV-01'],
            ),
          ],
          domainEvents: [
            DomainEventSpec(
              id: 'evt_1',
              name: 'publishOrderConfirmed',
              title: 'Émission OrderConfirmed',
              trigger: 'confirmOrder',
              payloadFields: const <String>['id', 'montantHt'],
            ),
          ],
          persistencePolicy: DomainPersistencePolicySpec(
            repositoryPortName: 'OrderRepository',
            aggregateBoundary: 'Order + lines',
            rules: const <String>['Unicité sur id'],
            portMethods: [
              DomainRepositoryMethodSpec(
                id: 'repm_1',
                name: 'findById',
                title: 'Recherche par ID',
                category: PersistenceBehaviorCategory.crud,
                associatedMethods: const <String>['findById(id)'],
              ),
            ],
          ),
        );
        contracts = contracts
            .withModel(
              entry.id,
              object: BusinessObjectSpec(
                id: entry.id,
                name: 'Commande',
                technicalName: 'Order',
                attributes: [
                  BusinessAttribute(
                    id: 'a_id',
                    name: 'id',
                    type: BusinessAttributeType.uuid,
                    required: true,
                    unique: true,
                  ),
                  BusinessAttribute(
                    id: 'a_amt',
                    name: 'montantHt',
                    type: BusinessAttributeType.number,
                    required: true,
                  ),
                ],
              ),
            )
            .withDomainLayer(entry.id, layer: layer);

        final domain = FunctionalDomain(
          id: 'dom_sales',
          domainCode: 'sales',
          name: 'Ventes',
          contracts: contracts,
        );

        final fullPrompt = DomainLayerJsPreviewAi.buildFullDomainLayerPrompt(
          domain: domain,
          document: contracts,
          entry: entry,
        );
        expect(
          fullPrompt,
          allOf(<Matcher>[
            contains('INVARIANTS'),
            contains('STATE CHANGING'),
            contains('QUERY'),
            contains('POLICY SERVICES'),
            contains('FACTORY'),
            contains('DOMAIN EVENTS'),
            contains('PERSISTENCE POLICY'),
            contains('OrderRepository'),
          ]),
        );

        expect(
          DomainLayerJsPreviewAi.buildInvariantPrompt(
            domain: domain,
            document: contracts,
            entry: entry,
            invariant: layer.invariants.single,
          ),
          allOf(
            contains('INV-01'),
            contains('validatePositiveAmount()'),
            contains('InvalidOrderAmountError'),
          ),
        );
        expect(
          DomainLayerJsPreviewAi.buildStateChangePrompt(
            domain: domain,
            document: contracts,
            entry: entry,
            stateChange: layer.stateChanges.single,
          ),
          allOf(
            contains('confirmOrder'),
            contains('BROUILLON → CONFIRMEE'),
            contains('OrderConfirmed'),
          ),
        );
        expect(
          DomainLayerJsPreviewAi.buildQueryPrompt(
            domain: domain,
            document: contracts,
            entry: entry,
            query: layer.queries.single,
          ),
          contains('canBeCancelled'),
        );
        expect(
          DomainLayerJsPreviewAi.buildPolicyServicePrompt(
            domain: domain,
            document: contracts,
            entry: entry,
            policyService: layer.policyServices.single,
          ),
          contains('DiscountPolicy'),
        );
        expect(
          DomainLayerJsPreviewAi.buildFactoryPrompt(
            domain: domain,
            document: contracts,
            entry: entry,
            factorySpec: layer.factories.single,
          ),
          contains('createDraftOrder'),
        );
        expect(
          DomainLayerJsPreviewAi.buildDomainEventPrompt(
            domain: domain,
            document: contracts,
            entry: entry,
            domainEvent: layer.domainEvents.single,
          ),
          contains('publishOrderConfirmed'),
        );
        expect(
          DomainLayerJsPreviewAi.buildPersistencePolicyPrompt(
            domain: domain,
            document: contracts,
            entry: entry,
            policy: layer.persistencePolicy,
          ),
          contains('InMemoryOrderRepository'),
        );
        expect(
          DomainLayerJsPreviewAi.buildPersistenceMethodPrompt(
            domain: domain,
            document: contracts,
            entry: entry,
            policy: layer.persistencePolicy,
            method: layer.persistencePolicy.portMethods.single,
          ),
          contains('findById(id)'),
        );
      },
    );

    testWidgets(
      'ContractDomainLayerView affiche les boutons JS dans le header et sur les fiches des 7 onglets, génère, met en cache et exécute dans QuickJS',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var contracts = DomainContracts.parse('models:\n  Order: model\n');
        final entry = contracts.groups.first.children.single;
        final layer = HexagonalDomainLayerSpec(
          invariants: [
            DomainInvariantSpec(
              id: 'inv_1',
              code: 'INV-01',
              title: 'Montant HT positif',
              associatedMethods: const <String>['validatePositiveAmount()'],
              violationError: 'NegativeAmountError',
            ),
          ],
          stateChanges: [
            DomainStateChangeSpec(
              id: 'cmd_1',
              name: 'confirmOrder',
              title: 'Confirmation commande',
              fromStates: const <String>['BROUILLON'],
              toState: 'CONFIRMEE',
              emittedEvents: const <String>['OrderConfirmed'],
            ),
          ],
          queries: [
            DomainQuerySpec(
              id: 'qry_1',
              name: 'canBeCancelled',
              title: 'Annulation possible',
            ),
          ],
          policyServices: [
            DomainPolicyServiceSpec(
              id: 'pol_1',
              name: 'DiscountPolicy',
              title: 'Politique de remise',
            ),
          ],
          factories: [
            DomainFactorySpec(
              id: 'fac_1',
              name: 'createDraftOrder',
              title: 'Création brouillon',
            ),
          ],
          domainEvents: [
            DomainEventSpec(
              id: 'evt_1',
              name: 'publishOrderConfirmed',
              title: 'Émission OrderConfirmed',
            ),
          ],
          persistencePolicy: DomainPersistencePolicySpec(
            repositoryPortName: 'OrderRepository',
            portMethods: [
              DomainRepositoryMethodSpec(
                id: 'repm_1',
                name: 'saveOrder',
                title: 'Sauvegarder commande',
              ),
            ],
          ),
        );
        contracts = contracts.withDomainLayer(entry.id, layer: layer);

        final domain = FunctionalDomain(
          id: 'dom_sales',
          domainCode: 'sales',
          name: 'Ventes',
          contracts: contracts,
        );

        final fakeAi = _FakeJsPreviewAiService()
          ..responses = <String>[
            '```javascript\nconsole.log("INV-01 OK");\n```',
            '```javascript\nconsole.log("confirmOrder OK");\n```',
            '```javascript\nconsole.log("Full DomainLayer OK");\n```',
          ];
        final fakeSandbox = _FakeJsSandboxExecutor()
          ..nextResult = JsSandboxExecutionResult(
            success: true,
            logs: const <JsConsoleEntry>[
              JsConsoleEntry(level: JsConsoleLevel.log, message: 'INV-01 OK'),
            ],
            durationMs: 3,
          );

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(
            DomainCatalog(domains: <FunctionalDomain>[domain]),
          ),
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
              body: ContractDomainLayerView(
                controller: controller,
                domainId: domain.id,
                document: contracts,
                entry: entry,
                jsSandboxExecutor: fakeSandbox,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Bouton JS global présent dans le header + bouton sur INV-01.
        expect(
          find.byKey(ValueKey('domain-layer-js-preview-all-${entry.id}')),
          findsOneWidget,
        );
        final invJsBtn = find.byKey(
          const ValueKey('domain-layer-js-preview-inv_1'),
        );
        expect(invJsBtn, findsOneWidget);

        // Ouvre l'aperçu JS sur l'invariant INV-01 et exécute dans QuickJS.
        await tester.tap(invJsBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('pure-js-preview-dialog')),
          findsOneWidget,
        );
        expect(fakeAi.callCount, 1);
        expect(fakeAi.lastPrompt, contains('INV-01'));
        expect(fakeAi.lastPrompt, contains('NegativeAmountError'));

        await tester.tap(find.byKey(const ValueKey('js-preview-run-btn')));
        await tester.pumpAndSettle();
        expect(fakeSandbox.lastExecutedCode, contains('INV-01 OK'));
        expect(find.text('OK · 3 ms'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('js-preview-close-btn')));
        await tester.pumpAndSettle();

        // Réouverture sur INV-01 -> cache session sans appel IA supplémentaire.
        await tester.tap(invJsBtn);
        await tester.pumpAndSettle();
        expect(fakeAi.callCount, 1);
        expect(
          find.byKey(const ValueKey('js-preview-cache-badge')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('js-preview-close-btn')));
        await tester.pumpAndSettle();

        // 2. Onglet State changing -> bouton JS ciblé sur cmd_1.
        await tester.tap(
          find.byKey(const ValueKey('domain-layer-tab-stateChanging')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('domain-layer-js-preview-cmd_1')),
        );
        await tester.pumpAndSettle();
        expect(fakeAi.callCount, 2);
        expect(fakeAi.lastPrompt, contains('confirmOrder'));
        await tester.tap(find.byKey(const ValueKey('js-preview-close-btn')));
        await tester.pumpAndSettle();

        // 3. Vérifie la présence du bouton JS sur chacun des autres onglets.
        for (final pair in <(DomainLayerTab, String)>[
          (DomainLayerTab.query, 'domain-layer-js-preview-qry_1'),
          (DomainLayerTab.policyServices, 'domain-layer-js-preview-pol_1'),
          (DomainLayerTab.factory, 'domain-layer-js-preview-fac_1'),
          (DomainLayerTab.domainEvents, 'domain-layer-js-preview-evt_1'),
          (
            DomainLayerTab.persistencePolicy,
            'domain-layer-js-preview-persistence-policy-${entry.id}',
          ),
        ]) {
          await tester.tap(
            find.byKey(ValueKey('domain-layer-tab-${pair.$1.name}')),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(ValueKey(pair.$2)), findsOneWidget);
        }
        expect(
          find.byKey(const ValueKey('domain-layer-js-preview-repm_1')),
          findsOneWidget,
        );

        // 4. Bouton JS global dans le header génère l'agrégat complet.
        await tester.tap(
          find.byKey(ValueKey('domain-layer-js-preview-all-${entry.id}')),
        );
        await tester.pumpAndSettle();
        expect(fakeAi.callCount, 3);
        expect(fakeAi.lastPrompt, contains('INVARIANTS'));
        expect(fakeAi.lastPrompt, contains('STATE CHANGING'));
        expect(fakeAi.lastPrompt, contains('OrderRepository'));
      },
    );
  });
}
