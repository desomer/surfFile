import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryProjectStore extends SpecProjectStore {
  _MemoryProjectStore() : super(Directory('memory_cap_store'));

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

class _MemoryDomainStore extends DomainCatalogStore {
  _MemoryDomainStore(this._catalog) : super(Directory('memory_cap_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryGlossaryStore extends CompanyGlossaryStore {
  _MemoryGlossaryStore() : super(Directory('memory_cap_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryDictionaryStore extends ModelDictionaryStore {
  _MemoryDictionaryStore() : super(Directory('memory_cap_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryRateCardStore extends EnterpriseRateCardStore {
  _MemoryRateCardStore() : super(Directory('memory_cap_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrStore extends AdrCatalogStore {
  _MemoryAdrStore() : super(Directory('memory_cap_store'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _FakeCapabilitiesAiService implements SpecAiService {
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
    final isDiscovery =
        systemInstructionOverride ==
        SystemCapabilitiesAiAgent.discoverySystemInstruction;

    final payload = isDiscovery
        ? jsonEncode(<String, Object?>{
            'message': 'Propositions IA générées pour Service Commandes.',
            'proposals': [
              <String, Object?>{
                'code': 'orchestration-paiement',
                'name': 'Orchestration du paiement',
                'description': 'Autorisation et capture bancaire.',
                'strategicType': 'core',
                'maturity': 'target',
                'owner': 'Squad Paiement',
                'linkedSystemIds': ['stripe-psp'],
                'rationale': 'Point critique du tunnel de commande.',
                'subCapabilities': [
                  <String, Object?>{
                    'code': 'capture-paiement',
                    'name': 'Capture du paiement',
                    'strategicType': 'core',
                    'maturity': 'target',
                    'linkedSystemIds': ['stripe-psp'],
                    'rationale': 'Déclenchée à l’expédition.',
                  },
                  <String, Object?>{
                    'code': 'remboursement-auto',
                    'name': 'Remboursement automatique',
                    'strategicType': 'supporting',
                    'maturity': 'target',
                    'rationale': 'Optionnel en phase 1.',
                  },
                ],
              },
            ],
          })
        : jsonEncode(<String, Object?>{
            'message': 'Capability Suivi Client ajoutée via le chat.',
            'askUser': null,
            'specPatch': <String, Object?>{
              'capabilities': [
                <String, Object?>{
                  'code': 'suivi-client',
                  'name': 'Suivi client',
                  'description': 'Historique et statut en temps réel.',
                  'strategicType': 'supporting',
                  'maturity': 'existing',
                  'owner': 'Équipe Relation Client',
                  'subCapabilities': [
                    <String, Object?>{
                      'code': 'historique-achats',
                      'name': 'Historique des achats',
                      'strategicType': 'supporting',
                      'maturity': 'existing',
                    },
                  ],
                },
              ],
            },
          });

    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

void main() {
  testWidgets(
    'Design › Systèmes & Services › Capabilities : lien carte → breadcrumb, CRUD, propositions IA sélectives et chat IA',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final domainStore = _MemoryDomainStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'orders',
              name: 'Commandes',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_orders',
              serviceCode: 'order-service',
              name: 'Service Commandes',
              kind: DomainSystemKind.microservice,
            ),
            Microservice(
              id: 'svc_stripe',
              domainId: 'dom_orders',
              serviceCode: 'stripe-psp',
              name: 'Stripe Paiement',
              kind: DomainSystemKind.externalApp,
              vendor: 'Stripe',
            ),
          ],
        ),
      );

      final controller = SpecForgeController(
        store: _MemoryProjectStore(),
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        adrCatalogStore: _MemoryAdrStore(),
        aiService: _FakeCapabilitiesAiService(),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      final navController = SystemsServicesNavigationController();
      addTearDown(navController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemsServicesView(
              controller: controller,
              initialDomainId: 'dom_orders',
              onBack: () {},
              onManageDomains: () {},
              navigationController: navController,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Lien direct Capabilities sur la carte Service Commandes
      expect(navController.level, 0);
      final capBtn = find.byKey(
        const ValueKey('systems-services-capabilities-btn-svc_orders'),
      );
      expect(capBtn, findsOneWidget);
      await tester.tap(capBtn);
      await tester.pumpAndSettle();

      // Vérifie la page Capabilities et le fil d'Ariane
      expect(navController.level, 1);
      expect(
        find.byKey(const ValueKey('systems-services-service-crumb')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('systems-services-capabilities-crumb')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-view-svc_orders')),
        findsOneWidget,
      );

      // 2. Ajout manuel d'une Capability + Sous-capability
      await tester.tap(
        find.byKey(const ValueKey('system-capabilities-add-btn')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('capability-dialog-name')),
        'Gestion Panier',
      );
      await tester.enterText(
        find.byKey(const ValueKey('capability-dialog-owner')),
        'Squad Checkout',
      );
      await tester.tap(
        find.byKey(const ValueKey('capability-dialog-link-svc_stripe')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('capability-dialog-save-btn')),
      );
      await tester.pumpAndSettle();

      var orders = controller.domainCatalog.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(orders.capabilities.length, 1);
      final cartCap = orders.capabilities.single;
      expect(cartCap.code, 'gestion-panier');
      expect(cartCap.owner, 'Squad Checkout');
      expect(cartCap.linkedSystemIds, ['svc_stripe']);

      // Ajout d'une sous-capability
      await tester.tap(
        find.byKey(ValueKey('system-capability-add-sub-${cartCap.id}')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('subcapability-dialog-name')),
        'Calcul Remises',
      );
      await tester.tap(
        find.byKey(const ValueKey('subcapability-dialog-save-btn')),
      );
      await tester.pumpAndSettle();

      orders = controller.domainCatalog.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(orders.capabilities.single.subCapabilities.length, 1);
      expect(
        orders.capabilities.single.subCapabilities.single.code,
        'calcul-remises',
      );

      // 3. Découverte & proposition IA sélectionnable (décochage d'une sous-capability)
      await tester.tap(
        find.byKey(const ValueKey('system-capabilities-ai-propose-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('capability-ai-proposal-dialog')),
        findsOneWidget,
      );
      expect(find.text('Orchestration du paiement'), findsOneWidget);
      expect(find.text('Capture du paiement'), findsOneWidget);
      expect(find.text('Remboursement automatique'), findsOneWidget);

      // Décoche "Remboursement automatique"
      await tester.tap(
        find.byKey(
          const ValueKey(
            'capability-ai-proposal-subcheck-orchestration-paiement-remboursement-auto',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('capability-ai-proposal-apply-btn')),
      );
      await tester.pumpAndSettle();

      orders = controller.domainCatalog.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(orders.capabilities.length, 2);
      final payCap = orders.capabilities.firstWhere(
        (c) => c.code == 'orchestration-paiement',
      );
      expect(payCap.linkedSystemIds, ['svc_stripe']);
      expect(payCap.subCapabilities.map((s) => s.code), ['capture-paiement']);

      // 4. Édition via le chat IA dédié
      await tester.tap(
        find.byKey(const ValueKey('system-capabilities-chat-quick-0')),
      );
      await tester.pumpAndSettle();

      orders = controller.domainCatalog.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(orders.capabilities.length, 3);
      expect(
        orders.capabilities.any((c) => c.code == 'suivi-client'),
        isTrue,
      );

      // 5. Retour niveau 0 via le fil d'Ariane + vérification compteur sur la carte
      await tester.tap(find.byKey(const ValueKey('systems-services-crumb')));
      await tester.pumpAndSettle();

      expect(navController.level, 0);
      expect(find.text('3 fn. · 3 sous-fn.'), findsOneWidget);
    },
  );

  testWidgets(
    'SystemsServicesView avec initialServiceId ouvre directement Fonctions applicatives',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final domainStore = _MemoryDomainStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'orders',
              name: 'Commandes',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_orders',
              serviceCode: 'order-service',
              name: 'Service Commandes',
              kind: DomainSystemKind.microservice,
            ),
          ],
        ),
      );

      final controller = SpecForgeController(
        store: _MemoryProjectStore(),
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        adrCatalogStore: _MemoryAdrStore(),
        aiService: _FakeCapabilitiesAiService(),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      final navController = SystemsServicesNavigationController();
      addTearDown(navController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemsServicesView(
              controller: controller,
              initialDomainId: 'dom_orders',
              initialServiceId: 'svc_orders',
              onBack: () {},
              onManageDomains: () {},
              navigationController: navController,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(navController.level, 1);
      expect(
        find.byKey(const ValueKey('systems-services-capabilities-crumb')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-view-svc_orders')),
        findsOneWidget,
      );

      navController.goBack();
      await tester.pumpAndSettle();
      expect(navController.level, 0);
      expect(
        find.byKey(const ValueKey('systems-services-capabilities-btn-svc_orders')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'SpecForgeShell : bouton retour de Fonctions applicatives revient vers son parent réel (Context Map vs Applicatifs vs Gestion des domaines)',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final domainStore = _MemoryDomainStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'orders',
              name: 'Commandes',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_orders',
              serviceCode: 'order-service',
              name: 'Service Commandes',
              kind: DomainSystemKind.microservice,
            ),
            Microservice(
              id: 'svc_billing',
              domainId: 'dom_orders',
              serviceCode: 'billing-service',
              name: 'Service Facturation',
              kind: DomainSystemKind.microservice,
            ),
          ],
        ),
      );

      final controller = SpecForgeController(
        store: _MemoryProjectStore(),
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        adrCatalogStore: _MemoryAdrStore(),
        aiService: _FakeCapabilitiesAiService(),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(home: SpecForgeShell(controller: controller)),
      );
      await tester.pumpAndSettle();

      // Ouvre l'onglet Design.
      await tester.tap(find.text('Design'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-design-view')),
        findsOneWidget,
      );

      // --- Parcours 1 : Context Map (étape Applicatifs) -> Fonctions applicatives -> Retour -> Context Map (étape Applicatifs) ---
      await tester.tap(find.byKey(const ValueKey('design-link-context_map')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('architecture-context-map-view')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-applications')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('app-mapping-capabilities-btn-svc_orders')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('app-mapping-capabilities-btn-svc_orders')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('system-capabilities-view-svc_orders')),
        findsOneWidget,
      );

      final backBtnFromContextMap = tester.widget<IconButton>(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      expect(
        backBtnFromContextMap.tooltip,
        'Retour à Urbanisme & Cartographie SI (Applicatifs)',
      );

      // Changer d'applicatif via le fil d'Ariane conserve le parent Context Map.
      await tester.tap(
        find.byKey(const ValueKey('systems-services-service-crumb')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('systems-services-crumb-option-svc_billing')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('system-capabilities-view-svc_billing')),
        findsOneWidget,
      );

      // Clic retour -> revient directement sur Context Map (étape Applicatifs), pas sur la liste Applicatifs.
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('architecture-context-map-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('app-mapping-capabilities-btn-svc_orders')),
        findsOneWidget,
      );

      // --- Parcours 2 : Context Map -> Fonctions applicatives -> clic fil d'Ariane "Applicatifs" -> réouverture -> Retour -> Applicatifs -> Retour -> Context Map ---
      await tester.tap(
        find.byKey(const ValueKey('app-mapping-capabilities-btn-svc_orders')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('systems-services-crumb')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('systems-services-capabilities-btn-svc_orders'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(
          const ValueKey('systems-services-capabilities-btn-svc_orders'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
            )
            .tooltip,
        'Retour à la liste Applicatifs',
      );

      // Premier retour -> liste Applicatifs (niveau 0).
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('systems-services-capabilities-btn-svc_orders'),
        ),
        findsOneWidget,
      );

      // Second retour -> Context Map (étape Applicatifs).
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('architecture-context-map-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('app-mapping-capabilities-btn-svc_orders')),
        findsOneWidget,
      );

      // Troisième retour -> Menu Design.
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-design-view')),
        findsOneWidget,
      );

      // --- Parcours 3 : Menu Design -> Applicatifs -> Fonctions applicatives -> Retour -> Applicatifs -> Retour -> Menu Design ---
      await tester.tap(
        find.byKey(const ValueKey('design-link-systems_services')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const ValueKey('systems-services-capabilities-btn-svc_orders'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('system-capabilities-view-svc_orders')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
            )
            .tooltip,
        'Retour à la liste Applicatifs',
      );

      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('systems-services-capabilities-btn-svc_orders'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-design-view')),
        findsOneWidget,
      );

      // --- Parcours 4 : Gestion des domaines -> Atelier Applicatifs -> Fonctions applicatives -> Retour -> Applicatifs -> Retour -> Gestion des domaines ---
      await tester.tap(
        find.byKey(const ValueKey('design-link-domain_management')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('domain-item-dom_orders')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('domain-tab-services')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('domain-open-systems-services-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('systems-services-view')), findsOneWidget);

      await tester.tap(
        find.byKey(
          const ValueKey('systems-services-capabilities-btn-svc_orders'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('system-capabilities-view-svc_orders')),
        findsOneWidget,
      );

      // Retour 1 -> liste Applicatifs.
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('systems-services-capabilities-btn-svc_orders'),
        ),
        findsOneWidget,
      );

      // Retour 2 -> Gestion des domaines (toujours sur le domaine Commandes).
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('domain-management-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('domain-open-context-map-btn')),
        findsOneWidget,
      );

      // --- Parcours 5 : Gestion des domaines -> bouton « Fonctions applicatives » sur la carte mutualisée -> Retour direct -> Gestion des domaines ---
      await tester.tap(find.byKey(const ValueKey('domain-tab-services')));
      await tester.pumpAndSettle();
      final domainCapBtn = find.byKey(
        const ValueKey('domain-applicatif-capabilities-btn-svc_orders'),
      );
      expect(domainCapBtn, findsOneWidget);
      await tester.tap(domainCapBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('system-capabilities-view-svc_orders')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
            )
            .tooltip,
        'Retour à Gestion des domaines applicatifs',
      );
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('domain-management-view')),
        findsOneWidget,
      );
    },
  );
}
