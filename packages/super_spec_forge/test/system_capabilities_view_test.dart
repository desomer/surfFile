import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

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
      expect(find.byIcon(Icons.center_focus_weak_outlined), findsNothing);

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
      final cartSub = orders.capabilities.single.subCapabilities.single;
      final subRow = find.byKey(
        ValueKey('system-subcapability-card-${cartSub.id}'),
      );
      await tester.tap(
        find.descendant(
          of: subRow,
          matching: find.byIcon(Icons.center_focus_weak_outlined),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Focus IA (1)'),
        findsOneWidget,
      );
      expect(subRow, findsOneWidget);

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
      await tester.tap(find.text('Tout retirer'));
      await tester.pumpAndSettle();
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
        MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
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
        'Retour à Urbanisation & Context Map (Applicatifs)',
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

  testWidgets(
    'Compteurs cliquables RG/UC sur L2 (et L1 sans L2), filtre promues/non promues et saut vers RG / UseCase',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final promotedRule = BusinessRuleSpec(
        id: 'rg_promoted',
        code: 'RG-001',
        title: 'Validation montant commande',
      );
      final unpromotedRule = BusinessRuleSpec(
        id: 'rg_unpromoted',
        code: 'RG-002',
        title: 'Notification retard livraison',
      );
      var contracts = DomainContracts.empty.patch(
        'models:\n  Commande: model\n',
      );
      contracts = contracts.withBusinessRules(
        contracts.groups.first.children.first.id,
        [promotedRule],
      );

      final specProject = SpecForgeProject.fromIdea(
        id: 'proj_orders',
        name: 'Projet Commandes',
        idea: 'Commandes',
      ).copyWith(businessRules: [promotedRule, unpromotedRule]);

      final projectStore = _MemoryProjectStoreWithProjects([specProject]);
      final domainStore = _MemoryDomainStore(
        DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'orders',
              name: 'Commandes',
              contracts: contracts,
              useCaseOrchestration: UseCaseOrchestrationSpec(
                useCases: [
                  ApplicationUseCaseSpec(
                    id: 'uc_1',
                    code: 'UC-001',
                    name: 'CreateOrder',
                    title: 'Créer une commande',
                    serviceId: 'svc_orders',
                  ),
                ],
              ),
            ),
          ],
          microservices: [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_orders',
              serviceCode: 'order-service',
              name: 'Service Commandes',
              capabilities: [
                SystemCapability(
                  id: 'cap_with_l2',
                  code: 'cycle-commande',
                  name: 'Cycle commande',
                  subCapabilities: [
                    SystemSubCapability(
                      id: 'sub_create',
                      code: 'creer-commande',
                      name: 'Créer commande',
                    ),
                  ],
                ),
                SystemCapability(
                  id: 'cap_leaf_l1',
                  code: 'audit-commande',
                  name: 'Audit commande',
                ),
              ],
            ),
          ],
        ),
      );

      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        adrCatalogStore: _MemoryAdrStore(),
        aiService: _FakeCapabilitiesAiService(),
      );
      await controller.initialize();
      await controller.openProject('proj_orders');
      addTearDown(controller.dispose);

      CapabilityBusinessRuleJumpTarget? jumpedRule;
      CapabilityUseCaseJumpTarget? jumpedUseCase;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemCapabilitiesView(
              controller: controller,
              domain: controller.domainCatalog.domains.single,
              service: controller.domainCatalog.microservices.single,
              onJumpToBusinessRule: (t) => jumpedRule = t,
              onJumpToUseCase: (t) => jumpedUseCase = t,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // L1 avec L2 affiche les compteurs agrégés (∑ 0 RG / ∑ 0 UC)
      expect(
        find.byKey(const ValueKey('system-capability-links-cap_with_l2-rg')),
        findsOneWidget,
      );
      expect(find.text('∑ 0 RG'), findsOneWidget);

      // L2 affiche ses compteurs directs cliquables
      final subRgCounter = find.byKey(
        const ValueKey('system-subcapability-links-sub_create-rg'),
      );
      expect(subRgCounter, findsOneWidget);

      // L1 sans L2 affiche aussi ses compteurs directs cliquables
      final leafL1RgCounter = find.byKey(
        const ValueKey('system-capability-links-cap_leaf_l1-rg'),
      );
      expect(leafL1RgCounter, findsOneWidget);

      // 1. Ouvre le dialogue sur la L2 : « Liées » est actif par défaut
      await tester.tap(subRgCounter);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('capability-links-dialog')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(const ValueKey('capability-links-rg-filter-linked-only')),
            )
            .selected,
        isTrue,
      );
      // Désactive « Liées » pour parcourir et associer des RG
      await tester.tap(
        find.byKey(const ValueKey('capability-links-rg-filter-linked-only')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('capability-links-rg-row-rg_promoted')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('capability-links-rg-row-rg_unpromoted')),
        findsOneWidget,
      );

      // Filtre « Promues »
      await tester.tap(
        find.byKey(const ValueKey('capability-links-rg-filter-promoted')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('capability-links-rg-row-rg_promoted')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('capability-links-rg-row-rg_unpromoted')),
        findsNothing,
      );

      // Filtre « Non promues »
      await tester.tap(
        find.byKey(const ValueKey('capability-links-rg-filter-unpromoted')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('capability-links-rg-row-rg_promoted')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('capability-links-rg-row-rg_unpromoted')),
        findsOneWidget,
      );

      // Retour sur « Toutes » et coche RG-001
      await tester.tap(
        find.byKey(const ValueKey('capability-links-rg-filter-all')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('capability-links-rg-check-rg_promoted')),
      );
      await tester.pumpAndSettle();

      // Onglet Use Cases : « Liés » est actif par défaut ; on le décoche puis on coche UC-001
      await tester.tap(
        find.byKey(const ValueKey('capability-links-tab-uc')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(const ValueKey('capability-links-uc-filter-linked-only')),
            )
            .selected,
        isTrue,
      );
      await tester.tap(
        find.byKey(const ValueKey('capability-links-uc-filter-linked-only')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('capability-links-uc-check-uc_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('capability-links-save-btn')),
      );
      await tester.pumpAndSettle();

      // Vérifie la persistance sur la L2 et la mise à jour du compteur agrégé sur la L1
      final updatedSvc = controller.domainCatalog.microservices.single;
      final updatedSub = updatedSvc.capabilities
          .firstWhere((c) => c.id == 'cap_with_l2')
          .subCapabilities
          .single;
      expect(updatedSub.linkedBusinessRuleIds, ['rg_promoted']);
      expect(updatedSub.linkedUseCaseIds, ['uc_1']);
      expect(find.text('∑ 1 RG'), findsOneWidget);
      expect(find.text('∑ 1 UC'), findsOneWidget);

      // 2. Ouvre le dialogue sur la L1 sans L2, affiche toutes les RG et saute vers RG-002
      await tester.tap(leafL1RgCounter);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('capability-links-rg-show-all-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('capability-links-rg-jump-rg_unpromoted')),
      );
      await tester.pumpAndSettle();
      expect(jumpedRule?.ruleId, 'rg_unpromoted');
      expect(jumpedRule?.projectId, 'proj_orders');

      // 3. Ouvre le dialogue sur la L2 directement sur l'onglet UC (UC-001 déjà visible car lié !) et saute vers UC-001
      await tester.tap(
        find.byKey(const ValueKey('system-subcapability-links-sub_create-uc')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('capability-links-uc-jump-uc_1')),
      );
      await tester.pumpAndSettle();
      expect(jumpedUseCase?.domainId, 'dom_orders');
      expect(jumpedUseCase?.useCaseId, 'uc_1');
    },
  );

  testWidgets(
    'Compatibilité Prisme d’affichage : Light/Normal/Expert, bascule Expert locale, mode Lecteur et Chat AI',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final rule = BusinessRuleSpec(
        id: 'rg_1',
        code: 'RG-001',
        title: 'Contrôle solde carte',
      );
      final specProject = SpecForgeProject.fromIdea(
        id: 'proj_cards',
        name: 'Projet Cartes',
        idea: 'Cartes',
      ).copyWith(businessRules: [rule]);

      final domainStore = _MemoryDomainStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_oms',
              domainCode: 'oms',
              name: 'OMS',
            ),
          ],
          microservices: [
            Microservice(
              id: 'svc_cards',
              domainId: 'dom_oms',
              serviceCode: 'gift-card-operations-api',
              name: 'Gift Card Operations API',
              kind: DomainSystemKind.microservice,
              capabilities: [
                SystemCapability(
                  id: 'cap_ecarte',
                  code: 'emission-ecartes',
                  name: 'Émission e-cartes',
                  description: 'Création idempotente des e-cartes.',
                  strategicType: CapabilityStrategicType.supporting,
                  maturity: CapabilityMaturity.existing,
                  owner: 'Squad OMS',
                  linkedSystemIds: const ['svc_app_oms'],
                  subCapabilities: [
                    SystemSubCapability(
                      id: 'sub_create',
                      code: 'creation-ecarte',
                      name: 'Création e-carte',
                      description: 'Crée une e-carte idempotente.',
                      strategicType: CapabilityStrategicType.supporting,
                      maturity: CapabilityMaturity.existing,
                      owner: 'Squad OMS',
                      linkedSystemIds: const ['svc_app_oms'],
                      linkedBusinessRuleIds: const ['rg_1'],
                    ),
                  ],
                ),
              ],
            ),
            const Microservice(
              id: 'svc_app_oms',
              domainId: 'dom_oms',
              serviceCode: 'app-oms',
              name: 'App OMS',
              kind: DomainSystemKind.microservice,
            ),
          ],
        ),
      );

      final controller = SpecForgeController(
        store: _MemoryProjectStoreWithProjects([specProject]),
        domainCatalogStore: domainStore,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictionaryStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        adrCatalogStore: _MemoryAdrStore(),
        aiService: _FakeCapabilitiesAiService(),
      );
      await controller.initialize();
      await controller.openProject('proj_cards');
      addTearDown(controller.dispose);

      final prismController = SpecForgePrismController(persist: false);
      addTearDown(prismController.dispose);

      CapabilityBusinessRuleJumpTarget? jumpedRule;

      await tester.pumpWidget(
        MaterialApp(
          home: SpecForgePrismScope(
            controller: prismController,
            child: Scaffold(
              body: SystemCapabilitiesView(
                controller: controller,
                domain: controller.domainCatalog.domains.single,
                service: controller.domainCatalog.microservices.first,
                onJumpToBusinessRule: (t) => jumpedRule = t,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Par défaut (Normal + Éditeur + Chat AI actif)
      expect(
        find.byKey(const ValueKey('system-capabilities-header-service-code')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-header-service-id')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-filter-chips')),
        findsOneWidget,
      );
      expect(find.text('emission-ecartes'), findsOneWidget);
      expect(find.text('creation-ecarte'), findsOneWidget);
      expect(find.text('Squad OMS'), findsNWidgets(2));
      expect(find.text('App OMS (Service)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('system-subcapability-links-sub_create-rg')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('system-subcapability-links-sub_create-uc')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-chat-context-btn')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-chat-scope-subtitle')),
        findsOneWidget,
      );

      // 2. Passage en niveau Light : masque codes techniques, filtres secondaires,
      // badges DDD/maturité/owner/systèmes liés, compteurs 0 et bouton Context du chat.
      prismController.setInfoLevel(SpecForgeInfoLevel.light);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('system-capabilities-header-service-code')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-filter-chips')),
        findsNothing,
      );
      expect(find.text('emission-ecartes'), findsNothing);
      expect(find.text('creation-ecarte'), findsNothing);
      expect(find.text('Squad OMS'), findsNothing);
      expect(find.text('App OMS (Service)'), findsNothing);
      expect(
        find.byKey(const ValueKey('system-capabilities-chat-context-btn')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-chat-scope-subtitle')),
        findsNothing,
      );
      // Les compteurs non vides (1 RG) restent visibles, mais 0 UC est masqué.
      expect(
        find.byKey(const ValueKey('system-subcapability-links-sub_create-rg')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('system-subcapability-links-sub_create-uc')),
        findsNothing,
      );

      // 3. Bascule locale Expert sur la carte depuis Light : révèle les métadonnées
      // expertes et codes uniquement sur cette carte (L1 + L2).
      await tester.tap(
        find.byKey(const ValueKey('prism-card-expert-syscap-cap_ecarte')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('system-capability-expert-meta-cap_ecarte')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('system-subcapability-expert-meta-sub_create'),
        ),
        findsOneWidget,
      );
      expect(find.text('emission-ecartes'), findsOneWidget);
      expect(find.text('App OMS (app-oms)'), findsNWidgets(2));
      // L'en-tête global reste Light.
      expect(
        find.byKey(const ValueKey('system-capabilities-header-service-code')),
        findsNothing,
      );

      // Désactive la bascule locale puis passe en niveau Expert global.
      await tester.tap(
        find.byKey(const ValueKey('prism-card-expert-syscap-cap_ecarte')),
      );
      await tester.pumpAndSettle();
      prismController.setInfoLevel(SpecForgeInfoLevel.expert);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('system-capabilities-header-service-id')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('system-capability-expert-meta-cap_ecarte')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('system-subcapability-expert-meta-sub_create'),
        ),
        findsOneWidget,
      );

      // 4. Passage en mode Lecteur : masque toutes les actions d'édition / IA
      // dans la page et dans le chat, et ouvre le dialogue des liens en lecture seule.
      prismController.setInfoLevel(SpecForgeInfoLevel.normal);
      prismController.setInteractionMode(SpecForgeInteractionMode.reader);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('system-capabilities-add-btn')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-ai-propose-btn')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capability-active-cap_ecarte')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capability-edit-cap_ecarte')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capability-delete-cap_ecarte')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capability-add-sub-cap_ecarte')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capability-ai-sub-cap_ecarte')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-subcapability-active-sub_create')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-subcapability-edit-sub_create')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-subcapability-delete-sub_create')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-chat-quick-0')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('system-capabilities-chat-readonly-banner')),
        findsOneWidget,
      );

      // Clic sur le compteur 1 RG en mode Lecteur : dialogue consultatif sans édition,
      // mais le saut vers la RG reste actif.
      await tester.tap(
        find.byKey(const ValueKey('system-subcapability-links-sub_create-rg')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('capability-links-dialog')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('capability-links-rg-check-rg_1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('capability-links-save-btn')),
        findsNothing,
      );
      expect(find.text('Fermer'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('capability-links-rg-jump-rg_1')),
      );
      await tester.pumpAndSettle();
      expect(jumpedRule?.ruleId, 'rg_1');

      // 5. Désactivation du Chat AI : masque le volet chat et la poignée sans perdre l'état.
      final chatFinder = find.byType(SystemCapabilitiesChatPane);
      expect(chatFinder, findsOneWidget);
      final chatState = tester.state(chatFinder);

      prismController.setShowAiChat(false);
      await tester.pumpAndSettle();

      expect(chatFinder, findsNothing);
      expect(
        find.byKey(const ValueKey('system-capabilities-split-handle')),
        findsNothing,
      );

      prismController.setShowAiChat(true);
      await tester.pumpAndSettle();

      expect(chatFinder, findsOneWidget);
      expect(tester.state(chatFinder), same(chatState));
    },
  );
}

class _MemoryProjectStoreWithProjects extends SpecProjectStore {
  _MemoryProjectStoreWithProjects(this._projects)
    : super(Directory('memory_cap_store'));

  final List<SpecForgeProject> _projects;

  @override
  Future<void> saveProject(SpecForgeProject project) async {}

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects.where((p) => p.id == projectId).firstOrNull;

  @override
  Future<void> deleteProject(String projectId) async {}

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in _projects)
      SpecProjectSummary(
        id: p.id,
        name: p.name,
        initialIdea: p.initialIdea,
        currentStage: p.currentStage,
        updatedAt: p.updatedAt,
        objectCount: p.businessObjects.length,
        ruleCount: p.businessRules.length,
      ),
  ];

  @override
  Future<String?> getLastActiveProjectId() async =>
      _projects.isEmpty ? null : _projects.first.id;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}
