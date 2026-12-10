import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore() : super(Directory('memory_impact_store'));

  final Map<String, SpecForgeProject> _projects = {};
  String? _lastId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in _projects.values)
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
  Future<String?> getLastActiveProjectId() async => _lastId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastId = projectId;
  }
}

class _MemGlossaryStore extends CompanyGlossaryStore {
  _MemGlossaryStore() : super(Directory('memory_impact_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemDictStore extends ModelDictionaryStore {
  _MemDictStore() : super(Directory('memory_impact_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemDomainStore extends DomainCatalogStore {
  _MemDomainStore(this._catalog) : super(Directory('memory_impact_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemRateCardStore extends EnterpriseRateCardStore {
  _MemRateCardStore() : super(Directory('memory_impact_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _FakeImpactAiService implements SpecAiService {
  final List<SpecForgeStage> calledStages = [];
  final List<String> receivedPrompts = [];
  final List<List<String>> receivedToolNames = [];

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
    calledStages.add(stage);
    receivedPrompts.add(prompt);
    receivedToolNames.add([for (final t in tools) t.name]);
    const json =
        '{"message":"Analyse d’impact IA terminée sur Facturation et Stripe.","askUser":null,"specPatch":{"impactAnalysis":{"summary":"Réutiliser Facturation et Stripe ACL.","findings":[{"id":"imp_ai_billing","code":"IMP-AI-1","targetKind":"domain","targetId":"dom_billing","targetCode":"facturation","targetName":"Facturation","targetDomainId":"dom_billing","targetDomainName":"Facturation","sourceScope":"design","impactLevel":"high","actionType":"extend","similarityScore":91,"matchedTerms":["facture","paiement"],"rationale":"Domaine existant de facturation.","proposedChanges":"Étendre le domaine Facturation.","status":"proposed"}],"similarities":[{"id":"sim_ai_acl","code":"SIM-AI-1","title":"Réutiliser l’ACL Stripe existante","category":"integrationPattern","sourceLabel":"Domaine Facturation","sourceDomainId":"dom_billing","similarityScore":88,"similarityDescription":"Stripe est déjà intégré dans Facturation.","designRecommendation":"Brancher les nouveaux paiements sur le connecteur Stripe existant.","reusableElements":["stripe-gateway","Facture"],"tradeoffs":"Surveiller les quotas API Stripe.","status":"proposed"}],"risks":["Attention aux impacts sur Client validé"]}},"stageSummary":"Impacts Facturation & Stripe identifiés","stageReadyToAdvance":true}';
    yield const GeminiStreamEvent(
      deltaText: json,
      accumulatedText: json,
      isDone: true,
      usedContextCache: false,
    );
  }
}

DomainCatalog _buildSampleDomainCatalog() {
  final contracts = DomainContracts.parse('''
models:
  Facture: model
  Client: model
components:
dto:
message:
''');
  final factureEntry = contracts.groups.first.children.firstWhere(
    (n) => n.name == 'Facture',
  );
  final enrichedContracts = contracts.withModel(
    factureEntry.id,
    object: BusinessObjectSpec(
      id: factureEntry.id,
      name: 'Facture',
      technicalName: 'Facture',
      description: 'Facture client émise suite à une commande validée',
      attributes: [
        BusinessAttribute(
          id: 'attr_fac_num',
          name: 'numeroFacture',
          type: BusinessAttributeType.string,
          required: true,
        ),
        BusinessAttribute(
          id: 'attr_fac_ttc',
          name: 'montantTtc',
          type: BusinessAttributeType.number,
          required: true,
        ),
      ],
    ),
  );

  final billingDomain = FunctionalDomain(
    id: 'dom_billing',
    domainCode: 'facturation',
    name: 'Facturation',
    description: 'Gestion des factures, encaissements et paiements clients',
    contracts: enrichedContracts,
    inboundEndpoints: DomainInboundEndpoints.parse('''
factures:
  POST /api/v1/factures:
'''),
    useCaseOrchestration: UseCaseOrchestrationSpec(
      useCases: [
        ApplicationUseCaseSpec(
          id: 'uc_emit_invoice',
          code: 'UC-001',
          name: 'Émettre une facture',
          boundedContext: 'Facturation',
          designPatterns: const [
            AppliedDesignPattern(pattern: DesignPatternKind.strategy),
          ],
        ),
      ],
    ),
    valueObjects: [
      ValueObjectSpec(
        id: 'vo_money',
        name: 'Montant Monétaire',
        technicalName: 'MontantFacture',
        description: 'Montant facturé en euros',
        kind: ValueObjectKind.scalar,
        primitiveType: BusinessAttributeType.number,
      ),
    ],
  );

  final billingSvc = Microservice(
    id: 'svc_billing',
    domainId: 'dom_billing',
    serviceCode: 'billing-service',
    name: 'Service Facturation',
    kind: DomainSystemKind.microservice,
    description: 'Microservice d’émission de factures et suivi des paiements',
    capabilities: [
      SystemCapability(
        id: 'cap_invoicing',
        code: 'emission-factures',
        name: 'Émission de factures',
        description: 'Génération PDF et numérotation légale des factures',
        strategicType: CapabilityStrategicType.core,
        maturity: CapabilityMaturity.existing,
        subCapabilities: [
          SystemSubCapability(
            id: 'sub_pdf',
            code: 'generation-pdf',
            name: 'Génération PDF facture',
          ),
        ],
      ),
      SystemCapability(
        id: 'cap_legacy_pay',
        code: 'legacy-paiement',
        name: 'Ancien module paiement',
        description: 'Paiement carte bancaire historique',
        strategicType: CapabilityStrategicType.generic,
        maturity: CapabilityMaturity.decommissioning,
      ),
    ],
  );

  final stripeSvc = Microservice(
    id: 'svc_stripe',
    domainId: 'dom_billing',
    serviceCode: 'stripe-gateway',
    name: 'Stripe',
    kind: DomainSystemKind.externalApp,
    vendor: 'Stripe',
    description: 'Passerelle d’encaissement et paiement carte bancaire',
  );

  return DomainCatalog(
    domains: [billingDomain],
    microservices: [billingSvc, stripeSvc],
    sharedValueObjects: [
      ValueObjectSpec(
        id: 'vo_iban',
        name: 'IBAN Facturation',
        technicalName: 'IbanPaiement',
        description: 'Coordonnées bancaires pour paiement et facture',
        kind: ValueObjectKind.scalar,
        primitiveType: BusinessAttributeType.string,
      ),
    ],
  );
}

SpecForgeProject _buildSampleProject({
  SpecForgeStage currentStage = SpecForgeStage.impactAnalysis,
  ImpactAnalysisSpec? impactAnalysis,
}) {
  final now = DateTime.utc(2026, 12, 1);
  final siblingValidatedFeature = SpecFeatureSpec(
    id: 'feat_crm',
    code: 'FEAT-01',
    name: 'Gestion Clients',
    status: SpecPortfolioStatus.validated,
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_client_shared',
        name: 'Client',
        technicalName: 'ClientFacture',
        description: 'Client tiers destinataire des factures et paiements',
        attributes: [
          BusinessAttribute(
            id: 'attr_cli_nom',
            name: 'raisonSociale',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      ),
    ],
  );

  final activeFeature = SpecFeatureSpec(
    id: 'feat_billing_v2',
    code: 'FEAT-02',
    name: 'Facturation automatique & Paiement Stripe',
    description:
        'Automatiser l’émission des factures clients et le paiement via Stripe',
    currentStage: currentStage,
    vision: SpecVision(
      ideaSummary:
          'Automatiser l’émission des factures et les paiements carte bancaire via Stripe',
      objectives: const ['Réduire les délais d’encaissement des factures'],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      modules: [
        SpecModule(
          id: 'mod_facturation',
          name: 'Facturation & Paiement',
          description: 'Création de facture et encaissement Stripe',
        ),
      ],
      functionalRequirements: [
        FunctionalRequirement(
          id: 'req_1',
          code: 'EXF-001',
          title: 'Émettre une facture client et encaisser via Stripe',
          description:
              'Générer la facture PDF du client et déclencher le paiement Stripe.',
          moduleId: 'mod_facturation',
        ),
      ],
    ),
    eventStorming: EventStormingSpec(
      documents: [
        EventStormDocument(
          id: 'facturation',
          meta: const EventStormMeta(
            domain: 'Facturation',
            boundedContext: 'Facturation',
            date: '2026-12-02',
          ),
          catalog: EventStormCatalog(
            actors: const [
              EventStormCatalogItem(
                id: 'ACT-CLIENT',
                name: 'Client',
                type: EventStormActorType.human,
              ),
            ],
            aggregates: const [
              EventStormCatalogItem(id: 'AGG-FACTURE', name: 'Facture'),
            ],
            externalSystems: const [
              EventStormCatalogItem(id: 'EXT-STRIPE', name: 'Stripe'),
            ],
          ),
          flow: [
            EventStormStep(
              step: 1,
              actor: 'ACT-CLIENT',
              command: EventStormCommand(name: 'Payer la facture'),
              aggregate: 'AGG-FACTURE',
              externalSystem: 'EXT-STRIPE',
              domainEvent: EventStormDomainEvent(
                id: 'EVT-01',
                name: 'Facture payée',
              ),
            ),
          ],
        ),
      ],
    ),
    impactAnalysis: impactAnalysis ?? ImpactAnalysisSpec.empty,
  );

  return SpecForgeProject(
    id: 'proj_impact_test',
    name: 'Facturation Cloud',
    initialIdea: 'Automatiser la facturation et le paiement Stripe des clients',
    createdAt: now,
    updatedAt: now,
    initiatives: [
      SpecInitiative(
        id: 'init_1',
        code: 'INIT-01',
        name: 'Monétisation',
        features: [siblingValidatedFeature, activeFeature],
      ),
    ],
    activeFeatureId: activeFeature.id,
  );
}

void main() {
  group('Étape 5 Recherche d’impact : Modèle, Moteur & Persistance', () {
    test('SpecForgeStage place impactAnalysis en étape 5 entre eventStorming (4) et businessObjects (6)', () {
      expect(SpecForgeStage.values.length, 9);
      expect(SpecForgeStage.eventStorming.stepNumber, 4);
      expect(SpecForgeStage.impactAnalysis.stepNumber, 5);
      expect(SpecForgeStage.businessObjects.stepNumber, 6);
      expect(SpecForgeStage.eventStorming.next, SpecForgeStage.impactAnalysis);
      expect(
        SpecForgeStage.impactAnalysis.previous,
        SpecForgeStage.eventStorming,
      );
      expect(
        SpecForgeStage.impactAnalysis.next,
        SpecForgeStage.businessObjects,
      );
      expect(SpecForgeStage.impactAnalysis.isOptional, isTrue);
      expect(
        SpecForgeStage.optionalStages,
        contains(SpecForgeStage.impactAnalysis),
      );
      expect(
        SpecForgeStage.fromJson('impact_analysis'),
        SpecForgeStage.impactAnalysis,
      );
      expect(
        SpecForgeStage.fromJson('recherche_impact'),
        SpecForgeStage.impactAnalysis,
      );
    });

    test(
      'ImpactAnalysisEngine détecte domaines, services, capacités, objets Design/features sœurs et propose des similitudes d’architecture',
      () {
        final catalog = _buildSampleDomainCatalog();
        final project = _buildSampleProject();

        final result = ImpactAnalysisEngine.analyze(
          project: project,
          domainCatalog: catalog,
          now: DateTime.utc(2026, 12, 2, 10),
        );

        expect(result.inventory.activeDomainsCount, 1);
        expect(result.inventory.activeServicesCount, 2);
        expect(result.inventory.activeCapabilitiesCount, 2);
        expect(result.inventory.designObjectsCount, greaterThanOrEqualTo(1));
        expect(result.inventory.siblingFeatureObjectsCount, 1);
        expect(result.inventory.valueObjectsCount, 2);

        final findings = result.spec.findings;
        expect(
          findings.any(
            (f) =>
                f.targetKind == ImpactTargetKind.domain &&
                f.targetCode == 'facturation',
          ),
          isTrue,
        );
        expect(
          findings.any(
            (f) =>
                f.targetKind == ImpactTargetKind.service &&
                f.targetName == 'Stripe',
          ),
          isTrue,
        );
        expect(
          findings.any(
            (f) =>
                f.targetKind == ImpactTargetKind.capability &&
                f.targetCode == 'emission-factures',
          ),
          isTrue,
        );
        expect(
          findings.any(
            (f) =>
                f.targetKind == ImpactTargetKind.businessObject &&
                f.targetCode == 'Facture' &&
                f.sourceScope == 'design',
          ),
          isTrue,
        );
        expect(
          findings.any(
            (f) =>
                f.targetKind == ImpactTargetKind.businessObject &&
                f.targetCode == 'ClientFacture' &&
                f.sourceScope == 'feature',
          ),
          isTrue,
        );

        // Similitudes d'architecture proposées : topologie, intégration, mutualisation capacité, modèle de données, frontière domaine.
        final simCategories = result.spec.similarities
            .map((s) => s.category)
            .toSet();
        expect(
          simCategories,
          containsAll(<ArchitectureSimilarityCategory>[
            ArchitectureSimilarityCategory.serviceTopology,
            ArchitectureSimilarityCategory.integrationPattern,
            ArchitectureSimilarityCategory.capabilityReuse,
            ArchitectureSimilarityCategory.dataModel,
            ArchitectureSimilarityCategory.domainBoundary,
          ]),
        );

        // Risques automatiques : capacité à décommissionner + objet issu d'une feature validée.
        expect(
          result.spec.risks.any((r) => r.contains('décommissionner')),
          isTrue,
        );
        expect(
          result.spec.risks.any(
            (r) => r.contains('additive_warn_on_validated'),
          ),
          isTrue,
        );

        // Un second scan préserve les décisions utilisateur (accepted/rejected) et ajouts manuels.
        final acceptedFirst = result.spec.findings.first.copyWith(
          status: ImpactDecisionStatus.accepted,
        );
        final manualFinding = ImpactFindingSpec(
          id: 'imp_manual_1',
          code: 'IMP-900',
          targetKind: ImpactTargetKind.service,
          targetName: 'ERP Comptable',
          rationale: 'Export écritures mensuelles',
          autoDetected: false,
        );
        final withDecisions = project.copyWith(
          impactAnalysis: result.spec.copyWith(
            findings: [
              manualFinding,
              acceptedFirst,
              ...result.spec.findings.skip(1),
            ],
          ),
        );
        final rescan = ImpactAnalysisEngine.analyze(
          project: withDecisions,
          domainCatalog: catalog,
        );
        expect(
          rescan.spec.findings
              .firstWhere((f) => f.id == acceptedFirst.id)
              .status,
          ImpactDecisionStatus.accepted,
        );
        expect(
          rescan.spec.findings.any((f) => f.id == 'imp_manual_1'),
          isTrue,
        );
      },
    );

    test(
      'Round-trip JSON, SpecPatchApplier (complet & partiel), SpecProjectStore, Cohérence et Export Markdown',
      () async {
        final catalog = _buildSampleDomainCatalog();
        final base = _buildSampleProject();

        final applied = SpecPatchApplier.apply(base, {
          'impactAnalysis': {
            'summary': 'Stratégie de réutilisation Facturation.',
            'findings': [
              {
                'id': 'imp_dom_1',
                'code': 'IMP-001',
                'targetKind': 'domain',
                'targetId': 'dom_billing',
                'targetCode': 'facturation',
                'targetName': 'Facturation',
                'targetDomainId': 'dom_billing',
                'targetDomainName': 'Facturation',
                'impactLevel': 'high',
                'actionType': 'extend',
                'similarityScore': 88,
                'status': 'proposed',
              },
            ],
            'similarities': [
              {
                'id': 'sim_1',
                'code': 'SIM-001',
                'title': 'Réutiliser l’ACL Stripe',
                'category': 'integrationPattern',
                'sourceLabel': 'Domaine Facturation',
                'similarityScore': 85,
                'designRecommendation': 'Consommer stripe-gateway',
                'reusableElements': ['stripe-gateway'],
              },
            ],
            'risks': ['Risque de couplage synchrone'],
          },
        });

        expect(applied.project.impactAnalysis.findings, hasLength(1));
        expect(applied.project.impactAnalysis.similarities, hasLength(1));
        expect(applied.summary, contains('recherche d’impact'));

        // Patch partiel : conserve l'item valide et rejette l'item invalide.
        final partial = SpecPatchApplier.applyPartial(applied.project, {
          'impactAnalysis': {
            'findings': [
              {'id': '', 'targetName': ''},
              {
                'id': 'imp_svc_ok',
                'targetKind': 'service',
                'targetName': 'Stripe',
              },
            ],
          },
        });
        expect(partial.rejectedEntries, hasLength(1));
        expect(
          partial.project.impactAnalysis.findings.any(
            (f) => f.id == 'imp_svc_ok',
          ),
          isTrue,
        );

        // Cohérence : signale l'impact fort encore au statut Proposé.
        final issues = SpecCoherenceAnalyzer.analyze(applied.project);
        expect(issues.any((i) => i.code == 'COH-IMP-001'), isTrue);

        // Export Markdown : contient la section 5.
        final md = SpecMarkdownExporter.export(applied.project);
        expect(
          md,
          contains('## 5. Recherche d’impact & Similitudes d’architecture'),
        );
        expect(md, contains('IMP-001'));
        expect(md, contains('SIM-001'));

        // Prompt builder : injecte le paysage architectural pour l'étape impactAnalysis.
        final prompt = SpecPromptBuilder.buildTurnPrompt(
          project: applied.project,
          stage: SpecForgeStage.impactAnalysis,
          userInput: 'Analyse les impacts',
          questioningLevel: VibeQuestioningLevel.none,
          afterAskUserReply: false,
          domainCatalog: catalog,
        );
        expect(
          prompt,
          contains('PATRIMOINE ARCHITECTURAL EXISTANT DU WORKSPACE'),
        );
        expect(prompt, contains('Émission de factures'));
        expect(prompt, contains('Service Facturation'));

        // Persistance disque SpecProjectStore (round-trip impact_analysis.json + impactedDomainIds).
        final tempDir = await Directory.systemTemp.createTemp(
          'ssf_impact_store_',
        );
        try {
          final store = SpecProjectStore(tempDir);
          await store.saveProject(applied.project);
          final reloaded = await store.loadProject(applied.project.id);
          expect(reloaded, isNotNull);
          expect(reloaded!.impactAnalysis, applied.project.impactAnalysis);
          final summaries = await store.listProjects();
          expect(summaries.single.impactedDomainIds, contains('dom_billing'));
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );
  });

  group('Atelier UI & Stepper Recherche d’impact', () {
    testWidgets(
      'SpecWizardStepper affiche Impact en étape 5 et ImpactAnalysisEditorView permet scan 1-clic, filtres, arbitrage et tour IA',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        SharedPreferences.setMockInitialValues(<String, Object>{});

        final catalog = _buildSampleDomainCatalog();
        final project = _buildSampleProject();
        final projectStore = _MemProjectStore();
        await projectStore.saveProject(project);
        final fakeAi = _FakeImpactAiService();

        final controller = SpecForgeController(
          store: projectStore,
          glossaryStore: _MemGlossaryStore(),
          modelDictionaryStore: _MemDictStore(),
          domainCatalogStore: _MemDomainStore(catalog),
          enterpriseRateCardStore: _MemRateCardStore(),
          workspaceStore: SpecWorkspaceStore(),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SpecWizardStepper(
                    project: controller.project!,
                    onSelectStage: (stage) => controller.goToStage(stage),
                  ),
                  Expanded(
                    child: AnimatedBuilder(
                      animation: controller,
                      builder: (context, _) =>
                          ImpactAnalysisEditorView(controller: controller),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Vérifie que le bandeau d'en-tête occupe toute la largeur même si la Wrap passe sur 2 lignes.
        expect(
          tester.getSize(find.byKey(const ValueKey('impact-header-bar'))).width,
          tester.getSize(find.byType(ImpactAnalysisEditorView)).width,
        );
        await tester.binding.setSurfaceSize(const Size(960, 900));
        await tester.pumpAndSettle();
        expect(
          tester.getSize(find.byKey(const ValueKey('impact-header-bar'))).width,
          tester.getSize(find.byType(ImpactAnalysisEditorView)).width,
        );
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        await tester.pumpAndSettle();

        // Vérifie la présence de l'étape Impact dans le stepper avec le numéro 5.
        final impactTile = find.byKey(
          const ValueKey('spec-step-tile-impactAnalysis'),
        );
        expect(impactTile, findsOneWidget);
        expect(
          find.descendant(of: impactTile, matching: find.text('5')),
          findsOneWidget,
        );

        // Le bouton d'analyse manuelle « Analyser les impacts » est retiré au profit du Chat IA.
        expect(
          find.byKey(const ValueKey('impact-run-scan-btn')),
          findsNothing,
        );
        expect(find.text('Analyser les impacts'), findsNothing);
        expect(find.text('Lancer la recherche d’impact'), findsNothing);

        // Alimente les résultats via le contrôleur pour vérifier filtres, arbitrage et tour IA.
        await controller.runImpactAnalysisScan();
        await tester.pumpAndSettle();

        expect(controller.project!.impactAnalysis.findings, isNotEmpty);
        expect(controller.project!.impactAnalysis.similarities, isNotEmpty);

        // Filtrage par catégorie Services.
        await tester.tap(find.byKey(const ValueKey('impact-filter-service')));
        await tester.pumpAndSettle();
        expect(find.text('Stripe'), findsOneWidget);

        // Validation d'un constat d'impact.
        final stripeFinding = controller.project!.impactAnalysis.findings
            .firstWhere((f) => f.targetName == 'Stripe');
        await tester.tap(
          find.byKey(ValueKey('impact-accept-finding-${stripeFinding.id}')),
        );
        await tester.pumpAndSettle();
        expect(
          controller.project!.impactAnalysis.findings
              .firstWhere((f) => f.id == stripeFinding.id)
              .status,
          ImpactDecisionStatus.accepted,
        );

        // Bascule sur l'onglet Similitudes d'architecture et validation d'une similitude.
        await tester.tap(find.byKey(const ValueKey('impact-tab-similarities')));
        await tester.pumpAndSettle();
        final firstSim = controller.project!.impactAnalysis.similarities.first;
        await tester.tap(
          find.byKey(ValueKey('impact-accept-sim-${firstSim.id}')),
        );
        await tester.pumpAndSettle();
        expect(
          controller.project!.impactAnalysis.similarities
              .firstWhere((s) => s.id == firstSim.id)
              .status,
          ImpactDecisionStatus.accepted,
        );

        // Tour IA sur l'étape impactAnalysis.
        await controller.kickoffStageIfEmpty(SpecForgeStage.impactAnalysis);
        await tester.pumpAndSettle();
        expect(fakeAi.calledStages, contains(SpecForgeStage.impactAnalysis));
        // Vérifie que tous les outils IA clés (dont capacités & impact) sont exposés.
        expect(
          fakeAi.receivedToolNames.last,
          containsAll(<String>[
            'list_domain_systems_and_capabilities',
            'inspect_system_capabilities',
            'list_design_domain_models',
            'list_sibling_features_business_objects',
            'get_impact_analysis',
          ]),
        );
        expect(
          controller.project!.impactAnalysis.findings.any(
            (f) => f.id == 'imp_ai_billing',
          ),
          isTrue,
        );
        expect(
          controller.project!.impactAnalysis.similarities.any(
            (s) => s.id == 'sim_ai_acl',
          ),
          isTrue,
        );

        // Retour sur l'onglet Impacts -> filtre Objets métiers -> valide Facture -> clic sur « Alimenter Objets métiers ».
        await tester.tap(find.byKey(const ValueKey('impact-tab-findings')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('impact-filter-businessObject')),
        );
        await tester.pumpAndSettle();
        final factureFinding = controller.project!.impactAnalysis.findings
            .firstWhere(
              (f) =>
                  f.targetKind == ImpactTargetKind.businessObject &&
                  f.targetCode == 'Facture',
            );
        final acceptFactureBtn = find.byKey(
          ValueKey('impact-accept-finding-${factureFinding.id}'),
        );
        await tester.ensureVisible(acceptFactureBtn);
        await tester.pumpAndSettle();
        await tester.tap(acceptFactureBtn);
        await tester.pumpAndSettle();

        expect(controller.project!.businessObjects, isEmpty);
        final applyBtn = find.byKey(const ValueKey('impact-apply-objects-btn'));
        await tester.ensureVisible(applyBtn);
        await tester.pumpAndSettle();
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();

        expect(
          controller.project!.businessObjects.any(
            (o) => o.technicalName == 'Facture',
          ),
          isTrue,
        );
        final importedFacture = controller.project!.businessObjects.firstWhere(
          (o) => o.technicalName == 'Facture',
        );
        expect(
          controller.project!.activeFeature
              .syncBaselineFor(importedFacture.id)
              ?.sourceKind,
          ObjectSyncSourceKind.designDomain,
        );
      },
    );

    test(
      'Passerelle Étape 5 -> Étape 6 : applyAcceptedBusinessObjectsToSpec, directive décisions validées/écartées et outils IA capacités',
      () async {
        final catalog = _buildSampleDomainCatalog();
        final base = _buildSampleProject();
        final scan = ImpactAnalysisEngine.analyze(
          project: base,
          domainCatalog: catalog,
        );

        // Valide Facture (Design), ClientFacture (feature sœur), une similitude, et un objet manuel ; écarte Stripe.
        final updatedFindings = <ImpactFindingSpec>[
          for (final f in scan.spec.findings)
            if (f.targetKind == ImpactTargetKind.businessObject &&
                (f.targetCode == 'Facture' || f.targetCode == 'ClientFacture'))
              f.copyWith(status: ImpactDecisionStatus.accepted)
            else if (f.targetName == 'Stripe')
              f.copyWith(status: ImpactDecisionStatus.rejected)
            else
              f,
          ImpactFindingSpec(
            id: 'imp_manual_echeancier',
            code: 'IMP-901',
            targetKind: ImpactTargetKind.businessObject,
            targetName: 'Échéancier Paiement',
            targetCode: 'EcheancierPaiement',
            rationale: 'Nouvel objet structurant pour le fractionnement',
            actionType: ImpactActionType.createNew,
            status: ImpactDecisionStatus.accepted,
          ),
        ];
        final updatedSims = <ArchitectureSimilaritySpec>[
          scan.spec.similarities.first.copyWith(
            status: ImpactDecisionStatus.accepted,
          ),
          ...scan.spec.similarities.skip(1).map(
            (s) => s.copyWith(status: ImpactDecisionStatus.rejected),
          ),
        ];

        final decidedProject = base.copyWith(
          impactAnalysis: scan.spec.copyWith(
            findings: updatedFindings,
            similarities: updatedSims,
          ),
        );

        // 1. Alimentation directe de l'étape 6 (Objets métiers) :
        final applied = ImpactAnalysisEngine.applyAcceptedBusinessObjectsToSpec(
          project: decidedProject,
          domainCatalog: catalog,
          now: DateTime.utc(2026, 12, 2, 12),
        );
        expect(applied.importedObjectIds, hasLength(2));
        expect(applied.createdStubObjectIds, hasLength(1));
        expect(applied.totalAppliedCount, 3);

        final objs = applied.updatedProject.businessObjects;
        expect(objs.map((o) => o.technicalName), containsAll(<String>[
          'Facture',
          'ClientFacture',
          'EcheancierPaiement',
        ]));
        final factureObj = objs.firstWhere((o) => o.technicalName == 'Facture');
        final clientObj = objs.firstWhere(
          (o) => o.technicalName == 'ClientFacture',
        );
        expect(
          applied.updatedProject.activeFeature
              .syncBaselineFor(factureObj.id)
              ?.sourceKind,
          ObjectSyncSourceKind.designDomain,
        );
        expect(
          applied.updatedProject.activeFeature
              .syncBaselineFor(clientObj.id)
              ?.sourceKind,
          ObjectSyncSourceKind.feature,
        );

        // 2. Prompt de l'étape 6 (Objets métiers) : directive explicite validés vs écartés.
        final stage6Prompt = SpecPromptBuilder.buildTurnPrompt(
          project: decidedProject,
          stage: SpecForgeStage.businessObjects,
          userInput: 'Modélise les objets métiers',
          questioningLevel: VibeQuestioningLevel.none,
          afterAskUserReply: false,
          domainCatalog: catalog,
        );
        expect(
          stage6Prompt,
          contains('DÉCISIONS DE LA RECHERCHE D’IMPACT'),
        );
        expect(stage6Prompt, contains('Facture'));
        expect(stage6Prompt, contains('ClientFacture'));
        expect(
          stage6Prompt,
          contains('Propositions EXPLICITEMENT ÉCARTÉES'),
        );
        expect(stage6Prompt, contains('« Stripe » (`stripe-gateway`) — écarté'));

        // 3. Exécution réelle des outils IA (capacités + impact) via SpecForgeToolRegistry.
        final registry = SpecForgeToolRegistry.create(
          readProject: () => decidedProject,
          readDomainCatalog: () => catalog,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: SpecForgeToolRegistry.specToolNames,
        );
        final capListRes = await registry.execute(
          VibeToolCall(
            id: 'tc_cap_1',
            name: 'list_domain_systems_and_capabilities',
            arguments: const {'query': 'facture'},
          ),
        );
        expect(capListRes.isError, isFalse);
        expect(capListRes.data['capabilityCount'], greaterThanOrEqualTo(1));

        final capInspectRes = await registry.execute(
          VibeToolCall(
            id: 'tc_cap_2',
            name: 'inspect_system_capabilities',
            arguments: const {'serviceIdOrCode': 'billing-service'},
          ),
        );
        expect(capInspectRes.isError, isFalse);
        expect(capInspectRes.data['capabilityCount'], 2);

        final impactToolRes = await registry.execute(
          VibeToolCall(
            id: 'tc_imp_1',
            name: 'get_impact_analysis',
            arguments: const {'status': 'accepted'},
          ),
        );
        expect(impactToolRes.isError, isFalse);
        expect(impactToolRes.data['findingCount'], 3);
        expect(impactToolRes.data['similarityCount'], 1);

        // 4. Après import dans l'étape 6 : le prompt met en avant les objets DÉJÀ IMPORTÉS
        // et SpecPatchApplier réconcilie un patch IA qui réinvente un id pour un technicalName existant.
        final importedProject = applied.updatedProject;
        final stage6AfterImportPrompt = SpecPromptBuilder.buildTurnPrompt(
          project: importedProject,
          stage: SpecForgeStage.businessObjects,
          userInput: 'Complète le modèle métier',
          questioningLevel: VibeQuestioningLevel.none,
          afterAskUserReply: false,
          domainCatalog: catalog,
        );
        expect(
          stage6AfterImportPrompt,
          contains(
            'OBJETS MÉTIERS DÉJÀ PRÉSENTS / IMPORTÉS DANS LA FEATURE ACTIVE',
          ),
        );
        expect(stage6AfterImportPrompt, contains('**DÉJÀ IMPORTÉ**'));
        expect(stage6AfterImportPrompt, contains(factureObj.id));

        final kickoffAfterImport = SpecPromptBuilder.buildStageKickoffPrompt(
          importedProject,
          SpecForgeStage.businessObjects,
          domainCatalog: catalog,
        );
        expect(kickoffAfterImport, contains('DÉJÀ présents/importés'));
        expect(kickoffAfterImport, contains(factureObj.id));

        // L'IA réinvente un nouvel id `obj_facture_ai` pour `Facture` (déjà importée sous `factureObj.id`)
        // et crée un nouvel objet `Paiement` qui référence `obj_facture_ai`.
        final aiPatchApplied = SpecPatchApplier.apply(
          importedProject,
          {
            'businessObjects': [
              {
                'id': 'obj_facture_ai',
                'name': 'Facture',
                'technicalName': 'Facture',
                'attributes': [
                  {
                    'id': 'attr_fac_statut_ai',
                    'name': 'statutPaiement',
                    'type': 'string',
                    'required': true,
                  },
                ],
              },
              {
                'id': 'obj_paiement_new',
                'name': 'Paiement',
                'technicalName': 'Paiement',
                'attributes': [
                  {
                    'id': 'attr_pay_fac',
                    'name': 'factureId',
                    'type': 'reference',
                    'referenceObjectId': 'obj_facture_ai',
                    'required': true,
                  },
                ],
                'relations': [
                  {
                    'id': 'rel_pay_fac',
                    'name': 'facture',
                    'targetObjectId': 'obj_facture_ai',
                    'cardinality': 'oneToOne',
                    'required': true,
                  },
                ],
              },
            ],
          },
          domainCatalog: catalog,
        );

        // Aucun doublon Facture : l'id importé et ses attributs existants + baseline sont préservés,
        // le nouvel attribut `statutPaiement` est ajouté, et `Paiement` pointe vers `factureObj.id` !
        final facturesAfter = aiPatchApplied.project.businessObjects
            .where((o) => o.technicalName == 'Facture')
            .toList();
        expect(facturesAfter, hasLength(1));
        expect(facturesAfter.single.id, factureObj.id);
        expect(
          facturesAfter.single.attributes.map((a) => a.name),
          containsAll(<String>['numeroFacture', 'montantTtc', 'statutPaiement']),
        );
        expect(
          aiPatchApplied.project.activeFeature
              .syncBaselineFor(factureObj.id)
              ?.sourceKind,
          ObjectSyncSourceKind.designDomain,
        );
        final paiementObj = aiPatchApplied.project.businessObjects.firstWhere(
          (o) => o.technicalName == 'Paiement',
        );
        expect(
          paiementObj.attributes
              .firstWhere((a) => a.name == 'factureId')
              .referenceObjectId,
          factureObj.id,
        );
        expect(paiementObj.relations.single.targetObjectId, factureObj.id);
      },
    );
  });
}
