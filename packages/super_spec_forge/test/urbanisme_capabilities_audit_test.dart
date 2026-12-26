import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore(super.rootDirectory);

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

class _MemDomainStore extends DomainCatalogStore {
  _MemDomainStore(this._catalog, super.rootDirectory);

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemAdrStore extends AdrCatalogStore {
  _MemAdrStore(this._catalog, super.rootDirectory);

  AdrCatalog _catalog;

  @override
  Future<AdrCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {
    _catalog = catalog;
  }

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemGlossaryStore extends CompanyGlossaryStore {
  _MemGlossaryStore(super.rootDirectory);

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemModelDictStore extends ModelDictionaryStore {
  _MemModelDictStore(super.rootDirectory);

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemRateCardStore extends EnterpriseRateCardStore {
  _MemRateCardStore(super.rootDirectory);

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _CapturingAiService implements SpecAiService {
  final List<String> prompts = <String>[];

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
    const payload =
        '{"message":"Correction analysée.","askUser":null,"specPatch":null}';
    yield const GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

void main() {
  group('ADR ↔ Bounded Contexts & Business Capabilities', () {
    test(
      'sérialise linkedBoundedContextIds / linkedCapabilityIds, résout forBoundedContext / forCapability, exporte Markdown et applique les patches IA',
      () {
        final domainCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_sales', domainCode: 'sales', name: 'Ventes'),
          ],
          microservices: const [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_sales',
              serviceCode: 'orders-api',
              name: 'Orders API',
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_ordering',
              domainId: 'dom_sales',
              code: 'ordering',
              name: 'Prise de commande',
              systemIds: const ['svc_orders'],
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_orders',
              code: 'order-management',
              name: 'Gestion des commandes',
              linkedDomainIds: const ['dom_sales'],
              linkedBoundedContextIds: const ['bc_ordering'],
            ),
          ],
        );

        final adr = ArchitectureDecisionRecord(
          id: 'adr_1',
          number: 1,
          title: 'Isolation ACL du paiement',
          status: AdrStatus.accepted,
          scope: AdrScope.domain,
          domainId: 'dom_sales',
          linkedBoundedContextIds: const ['bc_ordering'],
          linkedCapabilityIds: const ['ecap_orders'],
        );

        final roundTrip = ArchitectureDecisionRecord.fromJson(adr.toJson());
        expect(roundTrip, adr);
        expect(roundTrip.impactsBoundedContext('bc_ordering'), isTrue);
        expect(roundTrip.impactsCapability('ecap_orders'), isTrue);

        final catalog = AdrCatalog(records: [adr]);
        expect(catalog.forBoundedContext('bc_ordering'), hasLength(1));
        expect(
          catalog.forCapability(
            'ecap_orders',
            boundedContextIds: const ['bc_ordering'],
          ),
          hasLength(1),
        );

        final md = AdrMarkdownExporter.formatAdrMarkdown(
          adr,
          domainCatalog: domainCatalog,
        );
        expect(md, contains('- **Bounded Contexts** : Prise de commande (`ordering`)'));
        expect(
          md,
          contains('- **Business Capabilities** : Gestion des commandes (`order-management`)'),
        );

        // Patch IA résolvant par code
        final patched = AdrArchitectAiAgent.applyPatch(
          AdrCatalog.empty,
          domainCatalog: domainCatalog,
          patch: const <String, Object?>{
            'records': [
              {
                'title': 'Décision ACL Ordering',
                'scope': 'domain',
                'domainId': 'sales',
                'linkedBoundedContextIds': ['ordering'],
                'linkedCapabilityIds': ['order-management'],
              },
            ],
          },
        );
        expect(patched.catalog.records.single.linkedBoundedContextIds, [
          'bc_ordering',
        ]);
        expect(patched.catalog.records.single.linkedCapabilityIds, [
          'ecap_orders',
        ]);
      },
    );
  });

  group('Realization EnterpriseCapability ↔ SystemCapability & Audit enrichi', () {
    test(
      'ContextMapAiAgent résout linkedSystemCapabilityIds, DomainCatalog.withoutService nettoie en cascade et Plan émet des arêtes Realization',
      () {
        final base = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_sales', domainCode: 'sales', name: 'Ventes'),
          ],
          microservices: [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_sales',
              serviceCode: 'orders-api',
              name: 'Orders API',
              capabilities: [
                SystemCapability(
                  id: 'syscap_create_order',
                  code: 'create-order',
                  name: 'Création commande',
                ),
              ],
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_ordering',
              domainId: 'dom_sales',
              code: 'ordering',
              name: 'Prise de commande',
              systemIds: const ['svc_orders'],
            ),
          ],
        );

        final patched = ContextMapAiAgent.applyPatch(
          base,
          patch: const <String, Object?>{
            'upsertCapabilities': [
              {
                'id': 'ecap_orders',
                'code': 'order-management',
                'name': 'Gestion des commandes',
                'linkedDomainIds': ['dom_sales'],
                'linkedBoundedContextIds': ['bc_ordering'],
                'linkedSystemCapabilityIds': ['orders-api:create-order'],
              },
            ],
          },
        );
        final cap = patched.catalog.enterpriseCapabilities.single;
        expect(cap.linkedSystemCapabilityIds, ['syscap_create_order']);
        expect(
          patched.catalog
              .enterpriseCapabilitiesForSystemCapability('syscap_create_order')
              .map((c) => c.id),
          ['ecap_orders'],
        );
        expect(
          patched.catalog
              .enterpriseCapabilitiesForService('svc_orders')
              .map((c) => c.id),
          ['ecap_orders'],
        );

        // Plan génère l'arête ArchiMate Realization
        final planGraph = ArchitecturePlanBuilder.build(
          patched.catalog,
          groupingMode: PlanGroupingMode.byCapability,
        );
        expect(
          planGraph.edges.where((e) => e.kind == PlanEdgeKind.realization),
          hasLength(1),
        );

        // Suppression du service nettoie linkedSystemCapabilityIds en cascade
        final afterDelete = patched.catalog.withoutService('svc_orders');
        expect(
          afterDelete.enterpriseCapabilities.single.linkedSystemCapabilityIds,
          isEmpty,
        );
      },
    );

    test(
      'ContextMapCoherenceAnalyzer détecte les 5 nouvelles règles Capability ↔ Applicatif',
      () {
        final catalog = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_1', domainCode: 'core', name: 'Cœur'),
          ],
          microservices: [
            Microservice(
              id: 'svc_ext',
              domainId: 'dom_1',
              serviceCode: 'ext-crm',
              name: 'CRM Externe',
              kind: DomainSystemKind.externalApp,
            ),
            Microservice(
              id: 'svc_ms_a',
              domainId: 'dom_1',
              serviceCode: 'billing-a',
              name: 'Billing A',
              kind: DomainSystemKind.microservice,
              capabilities: [
                SystemCapability(
                  id: 'sc_orphan',
                  code: 'orphan-fn',
                  name: 'Traitement orphelin',
                ),
              ],
            ),
            Microservice(
              id: 'svc_ms_b',
              domainId: 'dom_1',
              serviceCode: 'billing-b',
              name: 'Billing B',
              kind: DomainSystemKind.microservice,
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_core_ext',
              domainId: 'dom_1',
              code: 'core-ext',
              name: 'Contexte CRM',
              ownerTeam: 'Squad CRM',
              systemIds: const ['svc_ext'],
            ),
            BoundedContext(
              id: 'bc_gen',
              domainId: 'dom_1',
              code: 'billing',
              name: 'Facturation',
              ownerTeam: 'Squad Finance',
              systemIds: const ['svc_ms_a', 'svc_ms_b'],
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_core_ext',
              code: 'customer-mastery',
              name: 'Connaissance client',
              strategicType: CapabilityStrategicType.core,
              ownerTeam: 'Squad CRM',
              linkedBoundedContextIds: const ['bc_core_ext'],
              linkedSystemCapabilityIds: const ['sc_deleted_ref'],
            ),
            EnterpriseCapability(
              id: 'ecap_generic_dup',
              code: 'invoicing',
              name: 'Facturation standard',
              strategicType: CapabilityStrategicType.generic,
              ownerTeam: 'Squad Finance',
              linkedBoundedContextIds: const ['bc_gen'],
            ),
          ],
        );

        final issues = ContextMapCoherenceAnalyzer.analyze(catalog);
        final codes = issues.map((i) => i.code).toSet();
        expect(codes, contains('capability_missing_system_capability'));
        expect(codes, contains('core_capability_only_external'));
        expect(codes, contains('generic_capability_custom_build'));
        expect(codes, contains('capability_application_overlap'));
        expect(codes, contains('system_capability_unlinked_to_business'));
      },
    );
  });

  group('Section Urbanisme DesignLinksView — ordre & badges de santé', () {
    test('ordonne les 5 cartes selon le flux d’urbanisme et remonte alertes, orphelins et ADR à réviser', () {
      final catalog = DomainCatalog(
        domains: const [
          FunctionalDomain(id: 'dom_1', domainCode: 'sales', name: 'Ventes'),
        ],
        microservices: const [
          Microservice(
            id: 'svc_1',
            domainId: 'dom_1',
            serviceCode: 'orders-api',
            name: 'Orders API',
          ),
          Microservice(
            id: 'svc_orphan',
            domainId: 'dom_1',
            serviceCode: 'legacy-app',
            name: 'Legacy App',
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc_1',
            domainId: 'dom_1',
            code: 'orders',
            name: 'Commandes',
            systemIds: const ['svc_1'],
          ),
        ],
        enterpriseCapabilities: [
          EnterpriseCapability(
            id: 'ecap_orphan',
            code: 'pricing',
            name: 'Tarification',
          ),
        ],
      );

      final adrCatalog = AdrCatalog(
        records: [
          ArchitectureDecisionRecord(
            id: 'adr_due',
            number: 1,
            title: 'Choix broker',
            status: AdrStatus.accepted,
            reviewDate: DateTime.utc(2020, 1, 1),
          ),
        ],
      );

      final sections = DesignLinksView.buildDefaultSections(
        domainCatalog: catalog,
        adrCatalog: adrCatalog,
      );
      final urbanSection = sections.firstWhere(
        (s) => s.id == 'urban_planner_architect',
      );
      expect(urbanSection.items.map((i) => i.id).toList(), <String>[
        'domain_management',
        'context_map',
        'systems_services',
        'architecture_plan',
        'architecture_decisions',
      ]);

      final byId = <String, DesignLinkItem>{
        for (final item in urbanSection.items) item.id: item,
      };
      expect(byId['context_map']!.subtitle, contains('alerte(s)'));
      expect(byId['context_map']!.highlightSubtitle, isTrue);
      expect(byId['systems_services']!.subtitle, contains('1 non rattaché(s)'));
      expect(byId['systems_services']!.highlightSubtitle, isTrue);
      expect(byId['architecture_decisions']!.subtitle, contains('1 à réviser'));
      expect(byId['architecture_decisions']!.highlightSubtitle, isTrue);
    });
  });

  group('Widgets Urbanisme — Audit, ADR, Matrice Cap × Apps & Actions rapides', () {
    testWidgets(
      'ArchitectureContextMapView expose le panneau Audit (avec Résoudre avec l’IA), les ADR sur BC/Capabilities, la matrice Cap × Apps et les actions rapides orphelins',
      (tester) async {
        tester.view.physicalSize = const Size(1500, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final initialCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_sales', domainCode: 'sales', name: 'Ventes'),
          ],
          microservices: [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_sales',
              serviceCode: 'orders-api',
              name: 'Orders API',
              capabilities: [
                SystemCapability(
                  id: 'syscap_orders',
                  code: 'take-order',
                  name: 'Prise de commande',
                ),
              ],
            ),
            const Microservice(
              id: 'svc_orphan',
              domainId: 'dom_sales',
              serviceCode: 'promo-svc',
              name: 'Promo Service',
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_ordering',
              domainId: 'dom_sales',
              code: 'ordering',
              name: 'Commandes',
              ownerTeam: 'Squad Checkout',
              systemIds: const ['svc_orders'],
              capabilityIds: const ['ecap_orders'],
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_orders',
              code: 'order-management',
              name: 'Gestion des commandes',
              ownerTeam: 'Squad Checkout',
              linkedDomainIds: const ['dom_sales'],
              linkedBoundedContextIds: const ['bc_ordering'],
              linkedSystemCapabilityIds: const ['syscap_orders'],
            ),
            EnterpriseCapability(
              id: 'ecap_uncovered',
              code: 'loyalty',
              name: 'Fidélité client',
            ),
          ],
        );

        final initialAdrs = AdrCatalog(
          records: [
            ArchitectureDecisionRecord(
              id: 'adr_acl',
              number: 4,
              title: 'Isolation ACL commandes',
              status: AdrStatus.accepted,
              scope: AdrScope.domain,
              domainId: 'dom_sales',
              linkedBoundedContextIds: const ['bc_ordering'],
              linkedCapabilityIds: const ['ecap_orders'],
            ),
          ],
        );

        final tempDir = Directory.systemTemp.createTempSync('urbanisme_full_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final fakeAi = _CapturingAiService();
        final controller = SpecForgeController(
          store: _MemProjectStore(tempDir),
          domainCatalogStore: _MemDomainStore(initialCatalog, tempDir),
          adrCatalogStore: _MemAdrStore(initialAdrs, tempDir),
          glossaryStore: _MemGlossaryStore(tempDir),
          modelDictionaryStore: _MemModelDictStore(tempDir),
          enterpriseRateCardStore: _MemRateCardStore(tempDir),
          aiService: fakeAi,
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        String? openedAdrId;
        String? planBcId;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitectureContextMapView(
                controller: controller,
                initialStage: ContextMapWizardStage.capabilityMap,
                onOpenAdr: (id) => openedAdrId = id,
                onOpenInPlan: ({domainId, boundedContextId, searchQuery}) {
                  planBcId = boundedContextId;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. CapabilityMapTab : Realization chip + ADR chip
        expect(
          find.byKey(
            const ValueKey('cap-realization-chip-ecap_orders-syscap_orders'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cap-adr-chip-ecap_orders-adr_acl')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('cap-adr-chip-ecap_orders-adr_acl')),
        );
        await tester.pumpAndSettle();
        expect(openedAdrId, 'adr_acl');

        // 2. Ouvrir le panneau Audit d'urbanisme et lancer « Résoudre avec l'IA »
        await tester.tap(
          find.byKey(const ValueKey('context-map-audit-toggle-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('context-map-audit-panel')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('audit-resolve-all-ai-btn')),
        );
        await tester.pumpAndSettle();
        expect(fakeAi.prompts, isNotEmpty);
        expect(fakeAi.prompts.last, contains('alertes d’audit d’urbanisme'));

        // Fermer le panneau Audit
        await tester.tap(find.byKey(const ValueKey('audit-panel-close-btn')));
        await tester.pumpAndSettle();

        // 3. Étape Bounded Contexts : ADR applicable + bouton « Voir dans Plan »
        await tester.tap(
          find.byKey(const ValueKey('context-map-step-tile-boundedContexts')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('bc-adr-chip-bc_ordering-adr_acl')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('bc-open-plan-btn-bc_ordering')),
        );
        await tester.pumpAndSettle();
        expect(planBcId, 'bc_ordering');

        // 4. Étape Applicatifs : Business Capability affichée + Matrice Cap × Apps + action rapide orphelin
        await tester.tap(
          find.byKey(const ValueKey('context-map-step-tile-applications')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('app-map-cap-svc_orders-ecap_orders')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('app-quick-create-bc-svc_orphan')),
          findsOneWidget,
        );

        // Basculer en mode Matrice Capabilities × Applicatifs
        await tester.tap(find.text('Matrice Cap. × Apps'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('apps-capabilities-matrix')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('matrix-cell-ecap_orders-svc_orders')),
          findsOneWidget,
        );
        expect(find.text('BC+R'), findsWidgets);
        expect(find.text('0 app.'), findsOneWidget);
        final ordersCoverageTooltip = tester.widget<Tooltip>(
          find.byKey(const ValueKey('matrix-coverage-tooltip-ecap_orders')),
        );
        expect(ordersCoverageTooltip.message, contains('1 applicatif'));
        expect(ordersCoverageTooltip.message, contains('BC+R'));
        expect(ordersCoverageTooltip.message, isNot(contains('Doublons')));
        final uncoveredTooltip = tester.widget<Tooltip>(
          find.byKey(const ValueKey('matrix-coverage-tooltip-ecap_uncovered')),
        );
        expect(uncoveredTooltip.message, contains('0 applicatif'));
        expect(uncoveredTooltip.message, contains('trou de couverture'));

        // Revenir en Liste et tester l'action rapide « Créer un BC » sur l'applicatif orphelin
        await tester.tap(find.text('Liste'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('app-quick-create-bc-svc_orphan')),
        );
        await tester.pumpAndSettle();
        expect(
          controller.domainCatalog.boundedContextsForService('svc_orphan'),
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Matrice Cap × Apps fige la première ligne et la première colonne avec scrollbars toujours visibles',
      (tester) async {
        tester.view.physicalSize = const Size(900, 520);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final services = [
          for (var i = 0; i < 12; i++)
            Microservice(
              id: 'svc_$i',
              domainId: 'dom_core',
              serviceCode: 'svc-$i',
              name: 'Service Applicatif $i',
            ),
        ];
        final capabilities = [
          for (var i = 0; i < 16; i++)
            EnterpriseCapability(
              id: 'ecap_$i',
              code: 'CAP-$i',
              name: 'Business Capability Métier $i',
              linkedDomainIds: const ['dom_core'],
              linkedBoundedContextIds: const ['bc_core'],
            ),
        ];
        final catalog = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_core', domainCode: 'core', name: 'Core'),
          ],
          microservices: services,
          enterpriseCapabilities: capabilities,
          boundedContexts: [
            BoundedContext(
              id: 'bc_core',
              domainId: 'dom_core',
              code: 'BC-CORE',
              name: 'Core Context',
              systemIds: [for (final s in services) s.id],
              capabilityIds: [for (final c in capabilities) c.id],
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: Scaffold(
              body: ApplicationsMappingTab(
                catalog: catalog,
                onCatalogChanged: (_) async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Matrice Cap. × Apps'));
        await tester.pumpAndSettle();

        final hScrollbar = tester.widget<Scrollbar>(
          find.byKey(const ValueKey('matrix-horizontal-scrollbar')),
        );
        final vScrollbar = tester.widget<Scrollbar>(
          find.byKey(const ValueKey('matrix-vertical-scrollbar')),
        );
        expect(hScrollbar.thumbVisibility, isTrue);
        expect(hScrollbar.trackVisibility, isTrue);
        expect(hScrollbar.interactive, isTrue);
        expect(vScrollbar.thumbVisibility, isTrue);
        expect(vScrollbar.trackVisibility, isTrue);
        expect(vScrollbar.interactive, isTrue);

        final cornerRectBefore = tester.getRect(
          find.byKey(const ValueKey('matrix-frozen-corner')),
        );
        final headerRowRectBefore = tester.getRect(
          find.byKey(const ValueKey('matrix-frozen-header-row')),
        );
        final frozenColRectBefore = tester.getRect(
          find.byKey(const ValueKey('matrix-frozen-first-column')),
        );

        final bodyVScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('matrix-body-v-scroll')),
        );
        final frozenColVScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('matrix-frozen-col-v-scroll')),
        );
        final bodyHScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('matrix-body-h-scroll')),
        );
        final headerHScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('matrix-header-h-scroll')),
        );

        expect(bodyVScroll.controller!.position.maxScrollExtent, greaterThan(0));
        expect(bodyHScroll.controller!.position.maxScrollExtent, greaterThan(0));

        // 1. Défilement vertical du corps -> l'en-tête reste figé, la colonne 0 suit
        bodyVScroll.controller!.jumpTo(150);
        await tester.pumpAndSettle();
        expect(frozenColVScroll.controller!.offset, closeTo(150, 0.01));
        expect(
          tester.getRect(find.byKey(const ValueKey('matrix-frozen-corner'))).top,
          closeTo(cornerRectBefore.top, 0.01),
        );
        expect(
          tester
              .getRect(find.byKey(const ValueKey('matrix-frozen-header-row')))
              .top,
          closeTo(headerRowRectBefore.top, 0.01),
        );

        // Défilement vertical depuis la colonne figée -> le corps suit
        frozenColVScroll.controller!.jumpTo(80);
        await tester.pumpAndSettle();
        expect(bodyVScroll.controller!.offset, closeTo(80, 0.01));

        // 2. Défilement horizontal du corps -> la colonne 0 reste figée, l'en-tête suit
        bodyHScroll.controller!.jumpTo(220);
        await tester.pumpAndSettle();
        expect(headerHScroll.controller!.offset, closeTo(220, 0.01));
        expect(
          tester
              .getRect(find.byKey(const ValueKey('matrix-frozen-corner')))
              .left,
          closeTo(cornerRectBefore.left, 0.01),
        );
        expect(
          tester
              .getRect(find.byKey(const ValueKey('matrix-frozen-first-column')))
              .left,
          closeTo(frozenColRectBefore.left, 0.01),
        );

        // Défilement horizontal depuis l'en-tête figé -> le corps suit
        headerHScroll.controller!.jumpTo(110);
        await tester.pumpAndSettle();
        expect(bodyHScroll.controller!.offset, closeTo(110, 0.01));

        // 3. Tooltip explicatif sur la colonne Couverture (applications + doublons)
        final coverageTooltip = tester.widget<Tooltip>(
          find.byKey(const ValueKey('matrix-coverage-tooltip-ecap_0')),
        );
        expect(coverageTooltip.message, contains('12 applicatifs'));
        expect(
          coverageTooltip.message,
          contains('Doublons détectés (2+ applicatifs internes de même type)'),
        );
        expect(coverageTooltip.message, contains('Service (×12)'));
        expect(
          coverageTooltip.message,
          contains('Service Applicatif 0 (Service) — BC'),
        );
        expect(
          coverageTooltip.message,
          contains('Service Applicatif 11 (Service) — BC'),
        );

        expect(tester.takeException(), isNull);
      },
    );

    test(
      'Worker + API + DataStore/Messaging ne génèrent pas de faux doublon et se synchronisent vers les bons types C4',
      () {
        final catalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_rcu',
              domainCode: 'rcu',
              name: 'Référentiel Clients',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_api',
              domainId: 'dom_rcu',
              serviceCode: 'api-rest-rcu',
              name: 'API REST RCU v2',
              kind: DomainSystemKind.microservice,
            ),
            Microservice(
              id: 'svc_cli',
              domainId: 'dom_rcu',
              serviceCode: 'cli-batch-rcu',
              name: 'CLI Batch RCU v2',
              kind: DomainSystemKind.worker,
            ),
            Microservice(
              id: 'svc_mongo',
              domainId: 'dom_rcu',
              serviceCode: 'mongodb-rcu',
              name: 'MongoDB',
              kind: DomainSystemKind.dataStore,
            ),
            Microservice(
              id: 'svc_redis',
              domainId: 'dom_rcu',
              serviceCode: 'redis-cache',
              name: 'Redis Cache',
              kind: DomainSystemKind.dataStore,
            ),
            Microservice(
              id: 'svc_kafka',
              domainId: 'dom_rcu',
              serviceCode: 'kafka-bus',
              name: 'Apache Kafka',
              kind: DomainSystemKind.messaging,
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_rcu',
              domainId: 'dom_rcu',
              code: 'rcu-core',
              name: 'RCU Core',
              ownerTeam: 'Squad RCU',
              systemIds: const [
                'svc_api',
                'svc_cli',
                'svc_mongo',
                'svc_redis',
                'svc_kafka',
              ],
              capabilityIds: const ['ecap_rcu'],
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_rcu',
              code: 'partner-profiles',
              name: 'Gestion des profils partenaires',
              ownerTeam: 'Squad RCU',
              linkedDomainIds: const ['dom_rcu'],
              linkedBoundedContextIds: const ['bc_rcu'],
            ),
          ],
        );

        // Pas de faux doublon entre API REST (microservice), CLI Batch (worker) et 2 dataStores
        final issues = ContextMapCoherenceAnalyzer.analyze(catalog);
        expect(
          issues.where((i) => i.code == 'capability_application_overlap'),
          isEmpty,
        );

        // Mapping C4 déterministe
        final synced = ContextMapSyncService.syncFromCatalog(catalog);
        final bySvcId = {
          for (final c in synced.catalog.c4Architecture.containers)
            c.linkedMicroserviceId: c.kind,
        };
        expect(bySvcId['svc_api'], C4ContainerKind.apiService);
        expect(bySvcId['svc_cli'], C4ContainerKind.worker);
        expect(bySvcId['svc_mongo'], C4ContainerKind.database);
        expect(bySvcId['svc_redis'], C4ContainerKind.cache);
        expect(bySvcId['svc_kafka'], C4ContainerKind.messageBroker);
      },
    );

    testWidgets(
      'Matrice Cap. × Apps : toggles rapides Masquer Données & Infra / Externes et multi-filtre Types d’applicatifs',
      (tester) async {
        tester.view.physicalSize = const Size(1560, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final initialCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_rcu',
              domainCode: 'rcu',
              name: 'Référentiel Clients',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_api',
              domainId: 'dom_rcu',
              serviceCode: 'api-rest-rcu',
              name: 'API REST RCU',
              kind: DomainSystemKind.microservice,
            ),
            Microservice(
              id: 'svc_cli',
              domainId: 'dom_rcu',
              serviceCode: 'cli-batch-rcu',
              name: 'CLI Batch RCU',
              kind: DomainSystemKind.worker,
            ),
            Microservice(
              id: 'svc_mongo',
              domainId: 'dom_rcu',
              serviceCode: 'mongodb-rcu',
              name: 'MongoDB',
              kind: DomainSystemKind.dataStore,
            ),
            Microservice(
              id: 'svc_kafka',
              domainId: 'dom_rcu',
              serviceCode: 'kafka-rcu',
              name: 'Kafka Bus',
              kind: DomainSystemKind.messaging,
            ),
            Microservice(
              id: 'svc_reachfive',
              domainId: 'dom_rcu',
              serviceCode: 'reachfive-ciam',
              name: 'Reachfive CIAM',
              kind: DomainSystemKind.externalApp,
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_rcu',
              domainId: 'dom_rcu',
              code: 'rcu-core',
              name: 'RCU Core',
              ownerTeam: 'Squad RCU',
              systemIds: const [
                'svc_api',
                'svc_cli',
                'svc_mongo',
                'svc_kafka',
              ],
              capabilityIds: const ['ecap_rcu'],
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_rcu',
              code: 'partner-profiles',
              name: 'Profils partenaires',
              ownerTeam: 'Squad RCU',
              linkedDomainIds: const ['dom_rcu'],
              linkedBoundedContextIds: const ['bc_rcu'],
            ),
          ],
        );

        final tempDir = Directory.systemTemp.createTempSync('matrix_toggles_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final controller = SpecForgeController(
          store: _MemProjectStore(tempDir),
          domainCatalogStore: _MemDomainStore(initialCatalog, tempDir),
          adrCatalogStore: _MemAdrStore(AdrCatalog.empty, tempDir),
          glossaryStore: _MemGlossaryStore(tempDir),
          modelDictionaryStore: _MemModelDictStore(tempDir),
          enterpriseRateCardStore: _MemRateCardStore(tempDir),
          aiService: _CapturingAiService(),
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitectureContextMapView(
                controller: controller,
                initialStage: ContextMapWizardStage.applications,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Bascule en vue Matrice Cap. × Apps
        await tester.tap(find.text('Matrice Cap. × Apps'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_api')), findsOneWidget);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_cli')), findsOneWidget);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_mongo')), findsOneWidget);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_kafka')), findsOneWidget);
        expect(find.text('Reachfive CIAM'), findsOneWidget);

        // Pas de faux doublon entre API REST (Service) et CLI Batch (Worker / CLI)
        final tooltip = tester.widget<Tooltip>(
          find.byKey(const ValueKey('matrix-coverage-tooltip-ecap_rcu')),
        );
        expect(tooltip.message, isNot(contains('Doublons détectés')));

        // 1. Toggle « Masquer Données & Infra (2) » masque MongoDB et Kafka
        await tester.tap(find.byKey(const ValueKey('matrix-toggle-hide-infra')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_mongo')), findsNothing);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_kafka')), findsNothing);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_api')), findsOneWidget);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_cli')), findsOneWidget);
        expect(find.text('Reachfive CIAM'), findsOneWidget);

        // 2. Toggle « Masquer Externes (1) » masque Reachfive
        await tester.tap(find.byKey(const ValueKey('matrix-toggle-hide-external')));
        await tester.pumpAndSettle();
        expect(find.text('Reachfive CIAM'), findsNothing);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_api')), findsOneWidget);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_cli')), findsOneWidget);

        // Réaffiche tout
        await tester.tap(find.byKey(const ValueKey('matrix-toggle-hide-infra')));
        await tester.tap(find.byKey(const ValueKey('matrix-toggle-hide-external')));
        await tester.pumpAndSettle();

        // 3. Multi-filtre transverse dans ContextMapFilterBar (famille Backend)
        await tester.tap(find.byKey(const ValueKey('context-map-more-filters-btn')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('context-map-filter-system-kinds-trigger')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('context-map-system-family-backend')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_api')), findsOneWidget);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_cli')), findsOneWidget);
        expect(find.byKey(const ValueKey('matrix-cell-ecap_rcu-svc_mongo')), findsNothing);
        expect(find.text('Reachfive CIAM'), findsNothing);

        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Reverse Spec & Reverse Design Backend — Alignement Capabilities ↔ Applications', () {
    test(
      'ReverseSpecDesignImporter fusionne systemIds/ownerTeam sur BC existant et résout realizedCapabilityIds par code',
      () {
        final existing = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_sales', domainCode: 'sales', name: 'Ventes'),
          ],
          microservices: const [
            Microservice(
              id: 'svc_orders_v1',
              domainId: 'dom_sales',
              serviceCode: 'orders-api',
              name: 'Orders API',
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_existing_orders',
              domainId: 'dom_sales',
              code: 'ordering',
              name: 'Prise de commande',
              systemIds: const ['svc_orders_v1'],
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_existing_orders',
              code: 'order-management',
              name: 'Gestion des commandes',
            ),
          ],
        );

        final bundle = ReverseSpecBundle(
          sourceLocation: 'reverse-spec',
          audit: ReverseSpecAuditMeta(summary: 'Audit incrémental'),
          domains: const [
            ReverseSpecDomain(id: 'dom-sales', name: 'Ventes'),
          ],
          systems: [
            ReverseSpecSystem(
              id: 'sys-checkout-web',
              code: 'checkout-web',
              name: 'Checkout Web',
              kind: 'webFront',
            ),
          ],
          boundedContexts: [
            ReverseSpecBoundedContext(
              id: 'bc-ordering',
              slug: 'ordering',
              name: 'Prise de commande',
              ownerTeam: 'Squad Checkout',
              domainIds: const ['dom-sales'],
              systemIds: const ['sys-checkout-web'],
            ),
          ],
          capabilities: [
            ReverseSpecCapability(
              id: 'cap-order-mgmt',
              code: 'order-management',
              name: 'Gestion des commandes',
              boundedContextIds: const ['bc-ordering'],
            ),
          ],
          contextFilesByBcId: {
            'bc-ordering': ReverseSpecContextFile(
              boundedContextId: 'bc-ordering',
              slug: 'ordering',
              sourcePath: 'bounded-contexts/ordering.json',
              applicationFunctions: [
                ReverseSpecApplicationFunction(
                  id: 'appfn-cart',
                  code: 'manage-cart',
                  name: 'Gestion du panier',
                  systemId: 'sys-checkout-web',
                  // Référence par code existant (tel que fourni par existingCapabilities)
                  realizedCapabilityIds: const ['order-management'],
                ),
              ],
            ),
          },
        );

        final merged = ReverseSpecDesignImporter.mergeIntoCatalog(
          existing: existing,
          bundle: bundle,
          selectedBoundedContextIds: const {'bc-ordering'},
        );

        // BC existant enrichi avec le nouvel applicatif + ownerTeam sans doublon
        final updatedBc = merged.catalog.boundedContextById('bc_existing_orders')!;
        expect(updatedBc.systemIds, containsAll(['svc_orders_v1', 'sys-checkout-web']));
        expect(updatedBc.ownerTeam, 'Squad Checkout');
        expect(updatedBc.capabilityIds, contains('ecap_existing_orders'));

        // Capability existante matchée par code + lien Realization créé + domaines/BC propagés
        expect(merged.catalog.enterpriseCapabilities, hasLength(1));
        final updatedCap = merged.catalog.enterpriseCapabilities.single;
        expect(updatedCap.id, 'ecap_existing_orders');
        expect(updatedCap.linkedSystemCapabilityIds, contains('appfn-cart'));
        expect(updatedCap.linkedBoundedContextIds, contains('bc_existing_orders'));
        expect(updatedCap.linkedDomainIds, contains('dom_sales'));
      },
    );

    test(
      'Reverse Design Backend injecte existingApplicationFunctions, auto-lie UseCase ↔ SystemCapability, rattache les nouveaux services au BC et choisit le bon BC source pour syncOutboundDependencies',
      () {
        final domain = const FunctionalDomain(
          id: 'dom_sales',
          domainCode: 'sales',
          name: 'Ventes',
        );
        final ordersSvc = Microservice(
          id: 'svc_orders',
          domainId: 'dom_sales',
          serviceCode: 'orders-api',
          name: 'Orders API',
          capabilities: [
            SystemCapability(
              id: 'syscap_orders',
              code: 'manage-orders',
              name: 'Gestion des commandes',
              subCapabilities: [
                SystemSubCapability(
                  id: 'subcap_confirm',
                  code: 'confirm-order',
                  name: 'Confirmation de commande',
                ),
              ],
            ),
          ],
        );
        final existing = DomainCatalog(
          domains: [domain],
          microservices: [ordersSvc],
          boundedContexts: [
            BoundedContext(
              id: 'bc_catalog',
              domainId: 'dom_sales',
              code: 'catalog',
              name: 'Catalogue',
            ),
            BoundedContext(
              id: 'bc_ordering',
              domainId: 'dom_sales',
              code: 'ordering',
              name: 'Commandes',
              systemIds: const ['svc_orders'],
            ),
          ],
        );

        // 1. Prompt context collecte L1 + L2
        final promptCtx = collectReverseDesignBackendPromptContext(
          catalog: existing,
          contextDomain: domain,
          contextService: ordersSvc,
        );
        expect(
          promptCtx.existingApplicationFunctions,
          contains('orders-api:manage-orders/confirm-order (Confirmation de commande) [L2]'),
        );
        final prompt = buildReverseDesignBackendPrompt(
          existingApplicationFunctions: promptCtx.existingApplicationFunctions,
        );
        expect(prompt, contains('existingApplicationFunctions'));
        expect(prompt, contains('applicationFunctionCodes'));

        // 2. Loader parse applicationFunctionCodes sans avertissement de clé inconnue
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          {
            'index.json': '''
{
  "format": "super_spec_forge.reverse_design_backend.index",
  "schemaVersion": "1.0",
  "audit": { "repository": "orders-repo", "status": "complete" },
  "services": [
    { "serviceCode": "orders-api", "name": "Orders API", "kind": "microservice" },
    { "serviceCode": "orders-worker", "name": "Orders Worker", "kind": "microservice" }
  ],
  "manifest": { "counts": { "useCases": 1, "outboundCalls": 1 } }
}''',
            'usecases-orchestration.json': '''
{
  "format": "super_spec_forge.reverse_design_backend.usecases_orchestration",
  "schemaVersion": "1.0",
  "cartography": [
    { "boundedContext": "Commandes", "useCaseCodes": ["UC-001"] }
  ],
  "useCases": [
    {
      "code": "UC-001",
      "name": "ConfirmOrder",
      "title": "Confirmer une commande",
      "boundedContext": "Commandes",
      "cqrsType": "command",
      "targetAggregate": "Order",
      "applicationFunctionCodes": ["orders-api:manage-orders/confirm-order"]
    }
  ]
}''',
            'outbound-mapping.json': '''
{
  "format": "super_spec_forge.reverse_design_backend.outbound_mapping",
  "schemaVersion": "1.0",
  "calls": [
    {
      "group": "stripe",
      "targetService": "stripe",
      "method": "POST",
      "path": "/v1/payment_intents",
      "title": "Créer un paiement"
    }
  ]
}''',
          },
          sourceLocation: 'memory',
        );
        expect(
          bundle.validationReport.warnings
              .where((w) => w.message.contains('applicationFunctionCodes')),
          isEmpty,
        );
        final ucId = bundle.orchestration.useCases.single.id;
        expect(
          bundle.useCaseApplicationFunctionCodesById[ucId],
          ['orders-api:manage-orders/confirm-order'],
        );

        // 3. Importer auto-lie Use Case → L2 SubCapability, rattache orders-worker au BC Commandes,
        // et utilise bc_ordering (et non bc_catalog) comme sourceContextId de la dépendance sortante.
        final imported = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: existing,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(
            targetDomainId: 'dom_sales',
            targetServiceId: 'svc_orders',
            importDetectedServices: true,
            importUseCaseOrchestration: true,
            importOutboundMappings: true,
            syncOutboundDependencies: true,
          ),
        );

        final updatedOrdersSvc = imported.catalog.serviceById('svc_orders')!;
        final updatedSubCap =
            updatedOrdersSvc.capabilities.single.subCapabilities.single;
        expect(updatedSubCap.linkedUseCaseIds, contains(ucId));

        final createdWorker = imported.catalog.microservices
            .firstWhere((m) => m.serviceCode == 'orders-worker');
        final orderingBc = imported.catalog.boundedContextById('bc_ordering')!;
        expect(orderingBc.systemIds, contains(createdWorker.id));

        expect(imported.catalog.contextDependencies, hasLength(1));
        expect(
          imported.catalog.contextDependencies.single.sourceContextId,
          'bc_ordering',
        );
      },
    );
  });
}
