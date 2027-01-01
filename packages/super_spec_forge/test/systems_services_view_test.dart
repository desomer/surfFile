import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_sys_store'));

  SpecForgeProject? activeProject;
  final Map<String, SpecForgeProject> projects = <String, SpecForgeProject>{};

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    activeProject = project;
    projects[project.id] = project;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      projects[projectId] ??
      (activeProject?.id == projectId ? activeProject : null);

  @override
  Future<void> deleteProject(String projectId) async {
    projects.remove(projectId);
    if (activeProject?.id == projectId) activeProject = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async {
    final all = <String, SpecForgeProject>{...projects};
    final active = activeProject;
    if (active != null) {
      all[active.id] = active;
    }
    return [
      for (final p in all.values)
        SpecProjectSummary(
          id: p.id,
          name: p.name,
          initialIdea: p.initialIdea,
          currentStage: p.currentStage,
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
          objectCount: p.businessObjects.length,
          ruleCount: p.businessRules.length,
          journeyCount: p.uxSpec.journeys.length,
          screenCount: p.uxSpec.screens.length,
          featureCount: p.qaSpec.features.length,
          tddCaseCount: p.qaSpec.totalTddCaseCount,
          wbsItemCount: p.costSpec.wbsItems.length,
          runItemCount: p.costSpec.runItems.length,
          initiativeCount: p.initiatives.length,
          specFeatureCount: p.totalFeatureCount,
          activeFeatureName: p.activeFeature.name,
          impactedDomainIds: [
            for (final f in p.allFeatures)
              for (final b in f.objectSyncBaselines.values)
                if (b.sourceKind == ObjectSyncSourceKind.designDomain &&
                    b.sourceDomainId.isNotEmpty)
                  b.sourceDomainId,
          ],
        ),
    ];
  }

  @override
  Future<String?> getLastActiveProjectId() async => activeProject?.id;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_sys_store'));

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
  _MemoryCompanyGlossaryStore() : super(Directory('memory_sys_store'));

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
  _MemoryModelDictionaryStore() : super(Directory('memory_sys_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_sys_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore([AdrCatalog? initial])
    : _catalog = initial ?? AdrCatalog.empty,
      super(Directory('memory_sys_store'));

  AdrCatalog _catalog;
  List<SpecChatMessage> _chat = const [];

  @override
  Future<AdrCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {
    _catalog = catalog;
  }

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => _chat;

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {
    _chat = List<SpecChatMessage>.unmodifiable(messages);
  }
}

class _FakeSystemsServicesAiService implements SpecAiService {
  String? lastPrompt;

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
    lastPrompt = prompt;
    final payload = jsonEncode(<String, Object?>{
      'message':
          'Cartographie Systèmes & Services complétée pour le domaine Commandes.',
      'askUser': null,
      'specPatch': <String, Object?>{
        'systems': <Object?>[
          <String, Object?>{
            'serviceCode': 'adyen-psp',
            'name': 'Adyen Paiement',
            'kind': 'externalApp',
            'vendor': 'Adyen',
            'description': 'Encaissement international',
          },
          <String, Object?>{
            'serviceCode': 'meilisearch-engine',
            'name': 'Meilisearch',
            'kind': 'openSourceTool',
            'vendor': 'MIT',
            'description': 'Moteur de recherche produits open-source',
          },
          <String, Object?>{
            'serviceCode': 'mobile-checkout-bff',
            'name': 'BFF Checkout Mobile',
            'kind': 'bff',
            'techStackId': 'ts-nestjs',
            'description': 'Agrégation API pour l’app mobile',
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
    'Design › Systèmes & Services : CRUD par domaine, découverte IA et import 1-clic vers Event Storming EXT-*',
    (tester) async {
      tester.view.physicalSize = const Size(1560, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final initialProject = SpecForgeProject.fromIdea(
        id: 'proj_shop',
        name: 'Boutique Omnicanale',
        idea: 'Vente en ligne et encaissement multi-moyens de paiement',
      ).copyWith(
        currentStage: SpecForgeStage.eventStorming,
        eventStorming: EventStormingSpec(
          documents: [
            EventStormDocument(
              id: 'orders',
              meta: const EventStormMeta(
                domain: 'Commerce',
                boundedContext: 'Commandes',
                date: '2026-11-27',
              ),
            ),
          ],
        ),
      );

      final projectStore = _MemorySpecProjectStore()
        ..activeProject = initialProject;
      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'orders',
              name: 'Commandes',
            ),
            FunctionalDomain(
              id: 'dom_shipping',
              domainCode: 'shipping',
              name: 'Logistique',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_carrier',
              domainId: 'dom_shipping',
              serviceCode: 'carrier-service',
              name: 'Service Transporteurs',
              kind: DomainSystemKind.microservice,
              description: 'Calcul des tarifs et étiquettes colis',
            ),
          ],
        ),
      );
      final fakeAi = _FakeSystemsServicesAiService();

      final controller = SpecForgeController(
        store: projectStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        domainCatalogStore: domainStore,
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        aiService: fakeAi,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
      );
      await tester.pumpAndSettle();

      // 1. Ouvre l'onglet Design puis clique sur le bouton existant « Systèmes & Services »
      await tester.tap(find.text('Design'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('design-link-systems_services')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('systems-services-view')),
        findsOneWidget,
      );
      expect(find.text('Applicatifs › Commandes'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('systems-services-reverse-engineering-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reverse-engineering-dialog')),
        findsOneWidget,
      );
      expect(fakeAi.lastPrompt, isNull);
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();

      // 2. Ajoute manuellement une Application externe (Stripe) sur le domaine Commandes
      await tester.tap(
        find.byKey(const ValueKey('systems-services-empty-add-externalApp')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('systems-services-dialog-name')),
        'Stripe Connect',
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('systems-services-dialog-vendor')),
        'Stripe',
      );
      await tester.enterText(
        find.byKey(const ValueKey('systems-services-dialog-description')),
        'Paiement partagé marketplace',
      );
      await tester.tap(
        find.byKey(const ValueKey('systems-services-dialog-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Stripe Connect'), findsOneWidget);
      expect(find.text('EXT-STRIPE_CONNECT'), findsOneWidget);

      // 3. Lance la découverte IA qui ajoute Adyen (externalApp) et un BFF Mobile
      await tester.tap(
        find.byKey(const ValueKey('systems-services-ai-generate-btn')),
      );
      await tester.pumpAndSettle();

      expect(fakeAi.lastPrompt, contains('Boutique Omnicanale'));
      expect(find.text('Adyen Paiement'), findsOneWidget);
      expect(find.text('BFF Checkout Mobile'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Meilisearch'),
        200,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('systems-services-list')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Meilisearch'), findsOneWidget);

      // 4. Multi-filtre : combine Tools openSource + BFF, désélectionne Tools openSource, puis réaffiche Tous
      await tester.tap(
        find.byKey(const ValueKey('systems-services-filter-openSourceTool')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Meilisearch'), findsOneWidget);
      expect(find.text('Stripe Connect'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('systems-services-filter-bff')),
      );
      await tester.pumpAndSettle();
      expect(find.text('BFF Checkout Mobile'), findsOneWidget);
      expect(find.text('Meilisearch'), findsOneWidget);
      expect(find.text('Stripe Connect'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('systems-services-filter-openSourceTool')),
      );
      await tester.pumpAndSettle();
      expect(find.text('BFF Checkout Mobile'), findsOneWidget);
      expect(find.text('Meilisearch'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('systems-services-filter-all')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Stripe Connect'), findsOneWidget);

      // 4b. Change de domaine via le fil d'Ariane vers Logistique puis revient sur Commandes
      await tester.tap(find.byKey(const ValueKey('design-domain-crumb')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('design-domain-option-dom_shipping')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Applicatifs › Logistique'), findsOneWidget);
      expect(find.text('Service Transporteurs'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('design-domain-crumb')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('design-domain-option-dom_orders')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Applicatifs › Commandes'), findsOneWidget);

      // 5. Bascule directement vers l'Event Storming et importe les systèmes externes en 1 clic
      await tester.tap(
        find.byKey(const ValueKey('systems-services-open-event-storming-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('event-storming-editor-view')),
        findsOneWidget,
      );

      final catalogTab = find.textContaining('Catalogue (');
      await tester.ensureVisible(catalogTab);
      await tester.pumpAndSettle();
      await tester.tap(catalogTab);
      await tester.pumpAndSettle();

      final importBtn = find.byKey(
        const ValueKey('spec-es-import-ext-systems-btn'),
      );
      await tester.ensureVisible(importBtn);
      await tester.pumpAndSettle();
      await tester.tap(importBtn);
      await tester.pumpAndSettle();

      // Les 2 applications externes sont pré-cochées ; on vérifie aussi Tools openSource et on coche le service de l'autre domaine
      expect(
        find.text('Applications externes déclarées (2)'),
        findsOneWidget,
      );
      expect(find.text('Tools openSource déclarés (1)'), findsOneWidget);
      expect(
        find.text('Applicatifs des autres domaines applicatifs (1)'),
        findsOneWidget,
      );

      final meiliCand = controller.domainCatalog.microservices.firstWhere(
        (s) => s.serviceCode == 'meilisearch-engine',
      );
      await tester.tap(
        find.byKey(ValueKey('spec-es-import-cand-${meiliCand.id}')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('spec-es-import-cand-svc_carrier')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('spec-es-import-confirm-btn')),
      );
      await tester.pumpAndSettle();

      final extSystems = controller
          .project!
          .eventStorming
          .documents
          .single
          .catalog
          .externalSystems;
      expect(
        extSystems.map((e) => e.name).toSet(),
        {
          'Adyen Paiement',
          'Stripe Connect',
          'Meilisearch',
          'Service Transporteurs',
        },
      );
    },
  );

  testWidgets(
    'Design › Gestion des domaines : onglet Applicatifs, cartes détaillées, filtre par type et création complète',
    (tester) async {
      tester.view.physicalSize = const Size(1560, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final defaultStack = BuildTechStackProfile.defaults.first;
      final secondStack = BuildTechStackProfile.defaults.length > 1
          ? BuildTechStackProfile.defaults[1]
          : defaultStack;

      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_billing',
              domainCode: 'billing',
              name: 'Facturation',
              techStackId: defaultStack.id,
            ),
          ],
          environments: const [
            LogicalEnvironment(
              id: 'env_prod',
              domainId: 'dom_billing',
              environmentCode: 'prod',
              name: 'Production',
            ),
          ],
          microservices: [
            Microservice(
              id: 'svc_invoice',
              domainId: 'dom_billing',
              serviceCode: 'invoice-api',
              name: 'API Factures',
              kind: DomainSystemKind.microservice,
              techStackId: secondStack.id,
              vendor: 'Squad Facturation',
              description: 'Émission et archivage des factures clients',
            ),
            const Microservice(
              id: 'svc_portal',
              domainId: 'dom_billing',
              serviceCode: 'billing-portal',
              name: 'Portail Facturation',
              kind: DomainSystemKind.webFront,
              description: 'Espace client factures et paiements',
            ),
            const Microservice(
              id: 'svc_stripe',
              domainId: 'dom_billing',
              serviceCode: 'stripe-psp',
              name: 'Stripe Paiement',
              kind: DomainSystemKind.externalApp,
              vendor: 'Stripe',
              description: 'Passerelle d’encaissement carte',
            ),
          ],
          configurationEntries: const [
            ConfigurationEntry(
              id: 'cfg_1',
              domainId: 'dom_billing',
              environmentId: 'env_prod',
              microserviceId: 'svc_invoice',
              configKey: 'INVOICE_BUCKET',
              entryType: ConfigurationEntryType.plainVariable,
              plainValue: 's3://invoices-prod',
            ),
            ConfigurationEntry(
              id: 'cfg_2',
              domainId: 'dom_billing',
              environmentId: 'env_prod',
              microserviceId: 'svc_invoice',
              configKey: 'SIGNING_KEY',
              entryType: ConfigurationEntryType.secret,
              isInitialized: false,
            ),
          ],
        ),
      );

      final adrStore = _MemoryAdrCatalogStore(
        AdrCatalog(
          records: [
            ArchitectureDecisionRecord(
              id: 'adr_1',
              number: 1,
              title: 'Migration vers facturation électronique Factur-X',
              scope: AdrScope.domain,
              domainId: 'dom_billing',
              status: AdrStatus.accepted,
              category: AdrCategory.integration,
              decision: 'Générer les PDF/A-3 embarquant le XML Factur-X.',
              systemImpacts: [
                AdrSystemImpact(
                  systemId: 'svc_invoice',
                  impactType: AdrSystemImpactType.modification,
                  severity: AdrImpactSeverity.high,
                  summary: 'Nouveau contrat v2 obligatoire pour les factures.',
                  breakingChange: true,
                ),
              ],
            ),
          ],
        ),
      );

      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        domainCatalogStore: domainStore,
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: adrStore,
        aiService: _FakeSystemsServicesAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
      );
      await tester.pumpAndSettle();

      // 1. Ouvre Design et vérifie la 2e ligne d'info sur les boutons de lien
      await tester.tap(find.text('Design'));
      await tester.pumpAndSettle();

      // Tous les liens par défaut exposent bien une 2e ligne d'info
      for (final section in DesignLinksView.defaultSections) {
        for (final item in section.items) {
          expect(item.subtitle, isNotNull);
          expect(item.subtitle!.trim(), isNotEmpty);
        }
      }
      // Compteurs dynamiques et libellés par défaut affichés sur l'accueil Design
      expect(
        find.text('1 domaine(s) applicatif(s) · 1 env. · 3 app.'),
        findsOneWidget,
      );
      expect(find.text('3 applicatif(s) · 1 ext./OSS'), findsOneWidget);
      expect(find.text('1 ADR · 1 accepté(s)'), findsOneWidget);
      expect(find.text('0 modèle(s) & contrat(s)'), findsOneWidget);
      expect(find.text('0 Value Object(s)'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('design-link-domain_management')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('domain-item-dom_billing')));
      await tester.pumpAndSettle();

      // 2. Vérifie que l'onglet est renommé en « Applicatifs » (et plus « Microservices »)
      expect(find.text('Applicatifs'), findsOneWidget);
      expect(find.text('Microservices'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('domain-tab-services')));
      await tester.pumpAndSettle();

      // 3. Vérifie le contenu détaillé des cartes Applicatif
      expect(
        find.byKey(const ValueKey('domain-applicatif-svc_invoice')),
        findsOneWidget,
      );
      expect(find.text('(Micro)Service'), findsOneWidget);
      expect(find.text('invoice-api'), findsOneWidget);
      expect(find.text('Famille : Backend'), findsOneWidget);
      expect(find.text('Stack : ${secondStack.name}'), findsOneWidget);
      expect(find.text('Équipe / Éditeur : Squad Facturation'), findsOneWidget);
      expect(find.text('1 var. · 1 secret(s) (1 env.)'), findsOneWidget);
      expect(find.text('1 secret(s) à initialiser'), findsOneWidget);
      expect(find.text('1 ADR · Breaking'), findsOneWidget);

      // Stack héritée du domaine pour le front Web sans stack explicite
      expect(
        find.text('Stack : ${defaultStack.name} (domaine applicatif)'),
        findsOneWidget,
      );
      expect(find.text('Famille : Frontend'), findsOneWidget);

      // Application externe : affichée à la fin (fournisseur + badge EXT-* Event Storming)
      await tester.scrollUntilVisible(
        find.text('Fournisseur : Stripe'),
        200,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('domain-applicatifs-list')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fournisseur : Stripe'), findsOneWidget);
      expect(find.text('EXT-STRIPE_PAIEMENT'), findsOneWidget);

      // Remonte en haut de la liste pour interagir avec les cartes précédentes
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('domain-applicatifs-filter-all')),
        -200,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('domain-applicatifs-list')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();

      // 4. Vérifie le dialogue d'impacts ADR depuis la carte
      await tester.tap(
        find.byKey(const ValueKey('domain-applicatif-adr-badge-svc_invoice')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('domain-applicatif-adr-dialog-svc_invoice')),
        findsOneWidget,
      );
      expect(
        find.text('ADR-0001 · Migration vers facturation électronique Factur-X'),
        findsOneWidget,
      );
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();

      // 5. Désactive rapidement un applicatif via le switch sur la carte
      await tester.tap(
        find.byKey(const ValueKey('domain-applicatif-active-svc_portal')),
      );
      await tester.pumpAndSettle();
      final toggled = controller.domainCatalog.microservices.firstWhere(
        (m) => m.id == 'svc_portal',
      );
      expect(toggled.isActive, isFalse);
      expect(find.text('Inactif'), findsOneWidget);

      // 6. Filtre par type (Application externe) puis revient à Tous
      await tester.tap(
        find.byKey(const ValueKey('domain-applicatifs-filter-externalApp')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Stripe Paiement'), findsOneWidget);
      expect(find.text('API Factures'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('domain-applicatifs-filter-all')),
      );
      await tester.pumpAndSettle();
      expect(find.text('API Factures'), findsOneWidget);

      // 7. Ajoute un nouvel applicatif (BFF) avec fournisseur et description
      await tester.tap(
        find.byKey(const ValueKey('domain-add-applicatif-btn')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('applicatif-kind-field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('BFF (Backend For Frontend)').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('applicatif-name-field')),
        'BFF Portail Client',
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('applicatif-vendor-field')),
        'Squad Expérience',
      );
      await tester.enterText(
        find.byKey(const ValueKey('applicatif-description-field')),
        'Agrégation API dédiée au portail client',
      );
      await tester.tap(find.byKey(const ValueKey('applicatif-save-btn')));
      await tester.pumpAndSettle();

      final created = controller.domainCatalog.microservices.firstWhere(
        (m) => m.serviceCode == 'bff-portail-client',
      );
      expect(created.kind, DomainSystemKind.bff);
      expect(created.vendor, 'Squad Expérience');
      expect(find.text('BFF Portail Client'), findsOneWidget);
      expect(find.text('BFF (Backend For Frontend)'), findsOneWidget);
    },
  );

  testWidgets(
    'Pages d’accueil Spec/Design/Build : bouton Nouveau projet, hauteur uniforme et page Recherche de projet (date, domaine impacté, étape, livrables)',
    (tester) async {
      tester.view.physicalSize = const Size(1560, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final now = DateTime.now().toUtc();
      final atlasProject = SpecForgeProject.fromIdea(
        id: 'proj_atlas',
        name: 'Atlas Facturation',
        idea: 'Gestion des factures et relances',
      ).copyWith(
        createdAt: now.subtract(const Duration(days: 2)),
        currentStage: SpecForgeStage.businessObjects,
        updatedAt: now.subtract(const Duration(days: 1)),
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_inv',
            name: 'Facture',
            technicalName: 'Invoice',
          ),
        ],
      );
      final crmProject = SpecForgeProject.fromIdea(
        id: 'proj_crm',
        name: 'Orion CRM',
        idea: 'Pipeline commercial B2B',
      ).copyWith(
        createdAt: now.subtract(const Duration(days: 60)),
        currentStage: SpecForgeStage.vision,
        updatedAt: now.subtract(const Duration(days: 45)),
        objectSyncBaselines: {
          'obj_lead': FeatureObjectSyncBaseline(
            objectId: 'obj_lead',
            sourceKind: ObjectSyncSourceKind.designDomain,
            sourceDomainId: 'dom_sales',
            sourceDomainName: 'Ventes',
            syncedAt: now.subtract(const Duration(days: 45)),
            baseObject: BusinessObjectSpec(
              id: 'obj_lead',
              name: 'Lead',
              technicalName: 'Lead',
            ),
          ),
        },
      );
      final orphanProject = SpecForgeProject.fromIdea(
        id: 'proj_hr',
        name: 'Sirius RH',
        idea: 'Gestion des congés',
      ).copyWith(
        createdAt: now.subtract(const Duration(days: 5)),
        currentStage: SpecForgeStage.specifications,
        updatedAt: now.subtract(const Duration(days: 3)),
      );

      // 1. SpecLinksView : bouton renommé « Nouveau projet », « Recherche de projet » à côté, « Spécifications » en dessous
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SpecLinksView())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Projets / Évolutions'), findsOneWidget);
      expect(find.text('Nouveau projet / évolution'), findsOneWidget);
      expect(find.text('Recherche de projet / évolution'), findsOneWidget);
      expect(find.text('Spécifications'), findsOneWidget);

      final projectsPos = tester.getTopLeft(
        find.byKey(const ValueKey('spec-link-projects')),
      );
      final searchPos = tester.getTopLeft(
        find.byKey(const ValueKey('spec-link-project_search')),
      );
      expect(searchPos.dy, projectsPos.dy);
      expect(searchPos.dx, greaterThan(projectsPos.dx));

      final specHeaderDy = tester
          .getTopLeft(
            find.byKey(const ValueKey('spec-section-header-spec_specification')),
          )
          .dy;
      final initiativesDy = tester
          .getTopLeft(find.byKey(const ValueKey('spec-link-initiatives')))
          .dy;
      expect(specHeaderDy, greaterThan(projectsPos.dy));
      expect(initiativesDy, greaterThan(specHeaderDy));

      final specCardHeights = <double>[
        tester
            .getSize(find.byKey(const ValueKey('spec-link-company_glossary')))
            .height,
        tester
            .getSize(
              find.byKey(const ValueKey('spec-link-enterprise_rates')),
            )
            .height,
        tester
            .getSize(find.byKey(const ValueKey('spec-link-projects')))
            .height,
        tester
            .getSize(find.byKey(const ValueKey('spec-link-project_search')))
            .height,
        tester
            .getSize(find.byKey(const ValueKey('spec-link-qa_wizard')))
            .height,
      ];
      expect(specCardHeights.toSet(), hasLength(1));

      // 2. DesignLinksView & BuildLinksView : même hauteur uniforme
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: DesignLinksView())),
      );
      await tester.pumpAndSettle();
      final designHeights = <double>[
        for (final section in DesignLinksView.defaultSections)
          for (final item in section.items)
            tester
                .getSize(find.byKey(ValueKey('design-link-${item.id}')))
                .height,
      ];
      expect(designHeights.toSet(), {specCardHeights.first});

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: BuildLinksView())),
      );
      await tester.pumpAndSettle();
      final buildHeights = <double>[
        tester
            .getSize(find.byKey(const ValueKey('build-link-tech_stacks')))
            .height,
        tester
            .getSize(find.byKey(const ValueKey('build-link-agentic_prompts')))
            .height,
        tester
            .getSize(find.byKey(const ValueKey('build-link-front_nocode')))
            .height,
        tester
            .getSize(find.byKey(const ValueKey('build-link-back_nocode')))
            .height,
      ];
      expect(buildHeights.toSet(), {specCardHeights.first});

      // 3. Page complète « Recherche de projet » dans SpecForgeShell
      final billingContracts = DomainContracts.parse(
        'models:\n  Facture: model\n',
      );
      final factureNode = billingContracts.groups.first.children.single;
      final promotedContracts = billingContracts.edit(
        factureNode,
        'model',
        ContractDetails(
          title: 'Facture',
          specOrigin: SpecOriginBaseline(
            projectId: atlasProject.id,
            projectName: atlasProject.name,
            specObjectId: 'obj_inv',
            promotedAt: now,
            baseSpecObject: BusinessObjectSpec(
              id: 'obj_inv',
              name: 'Facture',
              technicalName: 'Invoice',
            ),
          ),
        ),
      );

      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_billing',
              domainCode: 'billing',
              name: 'Facturation',
              contracts: promotedContracts,
            ),
            const FunctionalDomain(
              id: 'dom_sales',
              domainCode: 'sales',
              name: 'Ventes',
            ),
          ],
        ),
      );

      final projectStore = _MemorySpecProjectStore()
        ..projects[atlasProject.id] = atlasProject
        ..projects[crmProject.id] = crmProject
        ..projects[orphanProject.id] = orphanProject
        ..activeProject = atlasProject;
      final controller = SpecForgeController(
        store: projectStore,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        domainCatalogStore: domainStore,
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        aiService: _FakeSystemsServicesAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Spécifications — Atlas Facturation'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey('spec-section-feature-selector-spec_specification'),
          ),
          matching: find.text('FEAT-01 · Feature initiale'),
        ),
        findsOneWidget,
      );

      // Ouvre la vraie page Recherche de projet
      await tester.tap(find.byKey(const ValueKey('spec-link-project_search')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('project-search-view')), findsOneWidget);
      expect(
        find.text('Spec › Recherche de projet / évolution'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_atlas')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_crm')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_hr')),
        findsOneWidget,
      );

      // Filtre par date (7 derniers jours) : exclut Orion CRM (modifié il y a 45 jours)
      await tester.tap(
        find.byKey(const ValueKey('project-search-date-last7Days')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('project-search-card-proj_atlas')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_hr')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_crm')),
        findsNothing,
      );

      // Réinitialise les filtres
      await tester.tap(
        find.byKey(const ValueKey('project-search-reset-filters-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('project-search-card-proj_crm')),
        findsOneWidget,
      );

      // Filtre par domaine impacté « Facturation » (détecté via specOrigin.projectId)
      await tester.tap(
        find.byKey(const ValueKey('project-search-domain-dom_billing')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('project-search-card-proj_atlas')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_crm')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_hr')),
        findsNothing,
      );

      // Bascule vers domaine impacté « Ventes » (détecté via objectSyncBaselines)
      await tester.tap(
        find.byKey(const ValueKey('project-search-domain-dom_billing')),
      );
      await tester.tap(
        find.byKey(const ValueKey('project-search-domain-dom_sales')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('project-search-card-proj_crm')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_atlas')),
        findsNothing,
      );

      // Clique sur la carte Orion CRM -> l'active et revient à l'accueil Spec mis à jour
      await tester.tap(
        find.byKey(const ValueKey('project-search-card-proj_crm')),
      );
      await tester.pumpAndSettle();

      expect(controller.project?.id, 'proj_crm');
      expect(
        find.text('Spécifications — Orion CRM'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey('spec-section-feature-selector-spec_specification'),
          ),
          matching: find.text('FEAT-01 · Feature initiale'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'SystemsServicesView : place App externe et Tools openSource à la fin des filtres et de l’ordre d’affichage',
    (tester) async {
      tester.view.physicalSize = const Size(1680, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_rcu',
              domainCode: 'rcu',
              name: 'Référentiel Clients',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_crm',
              domainId: 'dom_rcu',
              serviceCode: 'crm-b2b',
              name: 'CRM B2B',
              kind: DomainSystemKind.externalApp,
              vendor: 'Salesforce',
            ),
            Microservice(
              id: 'svc_mongo',
              domainId: 'dom_rcu',
              serviceCode: 'mongodb',
              name: 'MongoDB',
              kind: DomainSystemKind.openSourceTool,
              vendor: 'MongoDB',
            ),
            Microservice(
              id: 'svc_web',
              domainId: 'dom_rcu',
              serviceCode: 'portal-web',
              name: 'Portail Web',
              kind: DomainSystemKind.webFront,
            ),
            Microservice(
              id: 'svc_api',
              domainId: 'dom_rcu',
              serviceCode: 'api-rest-rcu',
              name: 'API REST RCU',
              kind: DomainSystemKind.microservice,
            ),
          ],
        ),
      );

      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        domainCatalogStore: domainStore,
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        aiService: _FakeSystemsServicesAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemsServicesView(
              controller: controller,
              initialDomainId: 'dom_rcu',
              onBack: () {},
              onManageDomains: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        DomainSystemKind.values,
        const [
          DomainSystemKind.webFront,
          DomainSystemKind.mobileApp,
          DomainSystemKind.bff,
          DomainSystemKind.microservice,
          DomainSystemKind.monolith,
          DomainSystemKind.worker,
          DomainSystemKind.dataStore,
          DomainSystemKind.messaging,
          DomainSystemKind.externalApp,
          DomainSystemKind.openSourceTool,
        ],
      );

      // 1. Vérifie l'ordre des puces de filtrage de gauche à droite
      final expectedChipKeys = <ValueKey<String>>[
        const ValueKey('systems-services-filter-all'),
        for (final family in DomainSystemFamily.values)
          ValueKey('systems-services-family-${family.name}'),
        for (final kind in const [
          DomainSystemKind.webFront,
          DomainSystemKind.mobileApp,
          DomainSystemKind.bff,
          DomainSystemKind.microservice,
          DomainSystemKind.monolith,
          DomainSystemKind.worker,
          DomainSystemKind.dataStore,
          DomainSystemKind.messaging,
          DomainSystemKind.externalApp,
          DomainSystemKind.openSourceTool,
        ])
          ValueKey('systems-services-filter-${kind.name}'),
      ];
      for (var i = 0; i < expectedChipKeys.length - 1; i++) {
        final curr = tester.getTopLeft(find.byKey(expectedChipKeys[i]));
        final next = tester.getTopLeft(find.byKey(expectedChipKeys[i + 1]));
        expect(
          next.dy > curr.dy || (next.dy == curr.dy && next.dx > curr.dx),
          isTrue,
          reason:
              '${expectedChipKeys[i].value} doit précéder ${expectedChipKeys[i + 1].value}',
        );
      }

      // 2. Vérifie l'ordre vertical d'affichage des sections
      final systemsList = find.byKey(const ValueKey('systems-services-list'));
      final webSectionY = tester
          .getTopLeft(
            find.descendant(
              of: systemsList,
              matching: find.text('Fronts Web (1)'),
            ),
          )
          .dy;
      final svcSectionY = tester
          .getTopLeft(
            find.descendant(
              of: systemsList,
              matching: find.text('(Micro)Services (1)'),
            ),
          )
          .dy;
      final extSectionY = tester
          .getTopLeft(
            find.descendant(
              of: systemsList,
              matching: find.text('Applications externes (1)'),
            ),
          )
          .dy;
      final ossSectionY = tester
          .getTopLeft(
            find.descendant(
              of: systemsList,
              matching: find.text('Tools openSource (1)'),
            ),
          )
          .dy;
      expect(webSectionY, lessThan(svcSectionY));
      expect(svcSectionY, lessThan(extSectionY));
      expect(extSectionY, lessThan(ossSectionY));

      // 3. Vérifie le sous-titre récapitulatif cohérent avec le nouvel ordre
      expect(
        find.text(
          '1 front(s) Web/Mobile · 1 backend(s) / worker(s) · '
          '1 donnée(s) / infra · 1 app(s) externe(s) (EXT-*)',
        ),
        findsOneWidget,
      );

      // 4. Vérifie le filtre rapide par famille (Données & Infra)
      await tester.tap(
        find.byKey(const ValueKey('systems-services-family-dataAndInfra')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('systems-services-card-svc_mongo')),
        findsOneWidget,
      );
      expect(find.text('API REST RCU'), findsNothing);
      expect(find.text('CRM B2B'), findsNothing);

      // Réinitialise via le bouton Effacer
      await tester.tap(
        find.byKey(const ValueKey('systems-services-filter-clear')),
      );
      await tester.pumpAndSettle();
      expect(find.text('API REST RCU'), findsOneWidget);
      expect(find.text('CRM B2B'), findsOneWidget);
    },
  );
}
