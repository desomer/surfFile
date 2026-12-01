import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_anomaly_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
    if (_lastActiveId == projectId) _lastActiveId = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async =>
      <SpecProjectSummary>[];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore({CompanyGlossary? initial})
    : _glossary = initial ?? CompanyGlossary.empty,
      super(Directory('memory_anomaly_store'));

  CompanyGlossary _glossary;
  List<SpecChatMessage> _chat = const <SpecChatMessage>[];

  @override
  Future<CompanyGlossary> loadGlossary() async => _glossary;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {
    glossary.validate();
    _glossary = glossary;
  }

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => _chat;

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {
    _chat = List<SpecChatMessage>.unmodifiable(messages);
  }
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore({DomainCatalog? initial})
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_anomaly_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_anomaly_store'));

  BusinessObjectModelPreferences _prefs =
      BusinessObjectModelPreferences.defaults;

  @override
  Future<BusinessObjectModelPreferences> load() async => _prefs;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {
    preferences.validate();
    _prefs = preferences;
  }
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_anomaly_store'));

  EnterpriseRateCard _card = EnterpriseRateCard.defaults;

  @override
  Future<EnterpriseRateCard> load() async => _card;

  @override
  Future<void> save(EnterpriseRateCard card) async {
    card.validate();
    _card = card;
  }
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_anomaly_store'));

  AdrCatalog _catalog = AdrCatalog.empty;

  @override
  Future<AdrCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryRunCatalogStore extends RunCatalogStore {
  _MemoryRunCatalogStore() : super(Directory('memory_anomaly_store'));

  RunCatalog _catalog = RunCatalog.empty;

  @override
  Future<RunCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(RunCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

SpecForgeController _createHermeticController({
  CompanyGlossary? glossary,
  DomainCatalog? domainCatalog,
}) => SpecForgeController(
  store: _MemorySpecProjectStore(),
  glossaryStore: _MemoryCompanyGlossaryStore(initial: glossary),
  modelDictionaryStore: _MemoryModelDictionaryStore(),
  domainCatalogStore: _MemoryDomainCatalogStore(initial: domainCatalog),
  enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
  adrCatalogStore: _MemoryAdrCatalogStore(),
  runCatalogStore: _MemoryRunCatalogStore(),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Badges d’erreur -> SpecAnomalyDialog au clic', () {
    testWidgets(
      'Steppers Spec, UX et QA : le clic sur le badge rouge ouvre SpecAnomalyDialog sans casser le clic tuile',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        SpecForgeStage? selectedSpecStage;
        final project =
            SpecForgeProject.fromIdea(
              id: 'proj_steppers',
              name: 'Projet Steppers',
              idea: 'Suivi anomalies',
            ).copyWith(
              coherenceIssues: const <SpecCoherenceIssue>[
                SpecCoherenceIssue(
                  id: 'iss_spec_1',
                  code: 'COH-001',
                  stage: SpecForgeStage.businessObjects,
                  severity: CoherenceSeverity.error,
                  title: 'Objet sans attribut identifiant',
                  description:
                      'L’objet Commande ne possède aucun attribut clé primaire.',
                  suggestion: 'Ajoutez un attribut id obligatoire.',
                ),
              ],
              uxSpec: UxForgeSpec(
                coherenceIssues: const <UxCoherenceIssue>[
                  UxCoherenceIssue(
                    id: 'iss_ux_1',
                    code: 'UX-004',
                    stage: UxForgeStage.iaNavigation,
                    severity: CoherenceSeverity.error,
                    title: 'Route orpheline non rattachée',
                    description: 'La route /checkout n’a aucun écran associé.',
                    suggestion: 'Créez un écran rattaché à /checkout.',
                  ),
                ],
              ),
              qaSpec: QaForgeSpec(
                coherenceIssues: const <QaCoherenceIssue>[
                  QaCoherenceIssue(
                    id: 'iss_qa_1',
                    code: 'QA-007',
                    stage: QaForgeStage.gherkinFeatures,
                    severity: CoherenceSeverity.error,
                    title: 'Règle RG-001 non couverte en Gherkin',
                    description:
                        'Aucun scénario BDD ne vérifie le rejet de RG-001.',
                    suggestion: 'Ajoutez un scénario d’erreur pour RG-001.',
                  ),
                ],
              ),
            );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SpecWizardStepper(
                    project: project,
                    onSelectStage: (stage) => selectedSpecStage = stage,
                  ),
                  UxWizardStepper(project: project, onSelectStage: (_) {}),
                  QaWizardStepper(project: project, onSelectStage: (_) {}),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Clic sur le centre de la tuile reviewExport -> change d'étape normalement.
        await tester.tap(
          find.byKey(const ValueKey('spec-step-tile-reviewExport')),
        );
        await tester.pumpAndSettle();
        expect(selectedSpecStage, SpecForgeStage.reviewExport);
        expect(find.byKey(const ValueKey('spec-anomaly-dialog')), findsNothing);

        // 2. Clic sur le badge d'erreur Spec -> ouvre SpecAnomalyDialog avec la cause.
        await tester.tap(
          find.byKey(const ValueKey('spec-step-badge-tap-reviewExport')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-anomaly-dialog')),
          findsOneWidget,
        );
        expect(find.text('COH-001'), findsOneWidget);
        expect(
          find.textContaining(
            'L’objet Commande ne possède aucun attribut clé primaire.',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();

        // 3. Clic sur le badge d'erreur UX -> ouvre SpecAnomalyDialog UX.
        await tester.tap(
          find.byKey(const ValueKey('ux-step-badge-tap-uxReviewExport')),
        );
        await tester.pumpAndSettle();
        expect(find.text('UX-004'), findsOneWidget);
        expect(
          find.textContaining('La route /checkout n’a aucun écran associé.'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();

        // 4. Clic sur le badge d'erreur QA -> ouvre SpecAnomalyDialog QA.
        await tester.tap(
          find.byKey(const ValueKey('qa-step-badge-tap-qaReviewExport')),
        );
        await tester.pumpAndSettle();
        expect(find.text('QA-007'), findsOneWidget);
        expect(
          find.textContaining(
            'Aucun scénario BDD ne vérifie le rejet de RG-001.',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Lexique projet & Event Storming : clic sur terme proscrit et sur badge Hotspot ouvre SpecAnomalyDialog',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final glossary = CompanyGlossary(
          terms: <CompanyGlossaryTerm>[
            CompanyGlossaryTerm(
              id: 'cg_customer',
              term: 'Client',
              definition: 'Acheteur titulaire d’un compte vérifié.',
              domain: 'Ventes',
              forbiddenTerms: const <String>['Usager'],
              status: CompanyGlossaryStatus.approved,
            ),
          ],
        );
        final controller = _createHermeticController(glossary: glossary);
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await controller.createProjectFromIdea(
          idea: 'Boutique en ligne',
          name: 'Shop',
          autoKickoff: false,
        );
        await controller.updateProject(
          controller.project!.copyWith(
            lexicon: SpecLexicon(
              terms: <LexiconTerm>[
                LexiconTerm(
                  id: 'term_forbidden',
                  term: 'Usager',
                  definition: 'Personne passant commande.',
                ),
              ],
            ),
            eventStorming: EventStormingSpec(
              documents: <EventStormDocument>[
                EventStormDocument(
                  id: 'es_doc_1',
                  meta: const EventStormMeta(
                    domain: 'Ventes',
                    boundedContext: 'Commandes',
                    date: '2026-12-01',
                  ),
                  flow: <EventStormStep>[
                    EventStormStep(
                      step: 1,
                      command: EventStormCommand(name: 'ValiderPanier'),
                      domainEvent: EventStormDomainEvent(
                        id: 'EVT-01',
                        name: 'Panier validé',
                      ),
                      hotspots: const <EventStormHotspot>[
                        EventStormHotspot(
                          id: 'HS-01',
                          question: 'Quel plafond sans validation manager ?',
                          severity: EventStormHotspotSeverity.blocker,
                          owner: 'PO Ventes',
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: LexiconEditorView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('spec-lexicon-company-status-term_forbidden')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-anomaly-dialog')),
          findsOneWidget,
        );
        expect(find.text('LEX-FORBIDDEN'), findsOneWidget);
        expect(
          find.textContaining('« Usager » est interdit au profit de « Client »'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();

        // Event Storming Hotspot badge
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: EventStormingEditorView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('spec-es-hotspot-badge-es_doc_1')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-anomaly-dialog')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('spec-anomaly-dialog')),
            matching: find.textContaining(
              'Quel plafond sans validation manager ?',
            ),
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Écrans UX, Fixtures QA et Gherkin : clic sur les badges de références cassées / variables non couvertes ouvre SpecAnomalyDialog',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = _createHermeticController();
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await controller.createProjectFromIdea(
          idea: 'Gestion des retours',
          name: 'ReturnsApp',
          autoKickoff: false,
        );
        await controller.updateProject(
          controller.project!.copyWith(
            uxSpec: UxForgeSpec(
              screens: <UxScreenSpec>[
                UxScreenSpec(
                  id: 'scr_broken',
                  code: 'SCR-001',
                  name: 'Demande de retour',
                  routeId: 'route_ghost',
                  primaryObjectId: 'obj_ghost',
                  actions: <UxScreenAction>[
                    UxScreenAction(
                      id: 'act_submit',
                      label: 'Soumettre',
                      targetRouteId: 'route_missing_after',
                      businessRuleIds: const <String>['RG-999'],
                    ),
                  ],
                ),
              ],
            ),
            qaSpec: QaForgeSpec(
              fixtures: <QaFixtureSpec>[
                QaFixtureSpec(
                  id: 'fix_1',
                  code: 'FIX-001',
                  name: 'Retour hors délai',
                  businessRuleIds: const <String>['RG-404'],
                ),
              ],
              features: <GherkinFeatureSpec>[
                GherkinFeatureSpec(
                  id: 'feat_bdd_1',
                  code: 'BDD-001',
                  title: 'Contrôle du délai de retour',
                  scenarios: <GherkinScenarioSpec>[
                    GherkinScenarioSpec(
                      id: 'scn_outline_1',
                      code: 'SCN-001',
                      title: 'Vérification par pays',
                      isOutline: true,
                      steps: <GherkinStep>[
                        GherkinStep(
                          id: 'stp_1',
                          keyword: GherkinStepKeyword.given,
                          text: 'un achat effectué dans le pays <pays>',
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

        // 1. UxScreensEditorView : route cassée sur l'en-tête d'écran
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: UxScreensEditorView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('ux-screen-broken-route-badge-scr_broken')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-anomaly-dialog')),
          findsOneWidget,
        );
        expect(
          find.textContaining('La route « route_ghost » n’existe plus'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();

        // 2. QaFixturesEditorView : règle RG cassée
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: QaFixturesEditorView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        final brokenFixtureRule = find.byKey(
          const ValueKey('qa-fixture-broken-rule-badge-fix_1-RG-404'),
        );
        await tester.ensureVisible(brokenFixtureRule);
        await tester.pumpAndSettle();
        await tester.tap(brokenFixtureRule);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-anomaly-dialog')),
          findsOneWidget,
        );
        expect(
          find.textContaining('La règle « RG-404 » est absente'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();

        // 3. QaGherkinEditorView : variable <pays> non couverte dans Exemples
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: QaGherkinEditorView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        final uncoveredVar = find.byKey(
          const ValueKey('qa-outline-uncovered-var-badge-pays'),
        );
        await tester.ensureVisible(uncoveredVar);
        await tester.pumpAndSettle();
        await tester.tap(uncoveredVar);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-anomaly-dialog')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Aucune colonne « pays » dans la table Exemples'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Design > Gestion des domaines : clic sur le badge de secret non initialisé ouvre SpecAnomalyDialog',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final catalog = DomainCatalog(
          domains: const <FunctionalDomain>[
            FunctionalDomain(
              id: 'dom_pay',
              domainCode: 'payments',
              name: 'Paiements',
            ),
          ],
          environments: const <LogicalEnvironment>[
            LogicalEnvironment(
              id: 'env_prod',
              domainId: 'dom_pay',
              environmentCode: 'prod',
              name: 'Production',
            ),
          ],
          microservices: const <Microservice>[
            Microservice(
              id: 'svc_pay',
              domainId: 'dom_pay',
              serviceCode: 'pay-api',
              name: 'Payments API',
            ),
          ],
          configurationEntries: const <ConfigurationEntry>[
            ConfigurationEntry(
              id: 'cfg_stripe_key',
              domainId: 'dom_pay',
              environmentId: 'env_prod',
              microserviceId: 'svc_pay',
              configKey: 'STRIPE_SECRET_KEY',
              entryType: ConfigurationEntryType.secret,
              isInitialized: false,
              description: 'Clé privée API Stripe',
            ),
          ],
        );
        final controller = _createHermeticController(domainCatalog: catalog);
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DomainManagementView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('domain-item-dom_pay')));
        await tester.pumpAndSettle();

        final envBadge = find.byKey(
          const ValueKey('domain-env-uninit-secrets-badge-env_prod'),
        );
        if (envBadge.evaluate().isEmpty) {
          await tester.tap(find.textContaining('Environnements'));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(envBadge);
        await tester.pumpAndSettle();
        await tester.tap(envBadge);
        await tester.pumpAndSettle();

        final anomalyDialog = find.byKey(const ValueKey('spec-anomaly-dialog'));
        expect(anomalyDialog, findsOneWidget);
        expect(
          find.descendant(
            of: anomalyDialog,
            matching: find.text('STRIPE_SECRET_KEY'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: anomalyDialog,
            matching: find.textContaining('Clé privée API Stripe'),
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Audit projet : clic sur le badge d’erreurs d’une feature ouvre SpecAnomalyDialog',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = _createHermeticController();
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await controller.createProjectFromIdea(
          idea: 'Facturation électronique',
          name: 'InvoiceApp',
          autoKickoff: false,
        );
        // Écran UX pointant vers une route fantôme -> génère une erreur bloquante sur la feature active.
        await controller.updateProject(
          controller.project!.copyWith(
            uxSpec: UxForgeSpec(
              screens: <UxScreenSpec>[
                UxScreenSpec(
                  id: 'scr_err',
                  code: 'SCR-001',
                  name: 'Factures',
                  routeId: 'route_inexistante',
                ),
              ],
            ),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ProjectAuditView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        final featureId = controller.project!.activeFeature.id;
        final errChip = find.byKey(
          ValueKey('project-audit-feature-errors-badge-$featureId'),
        );
        await tester.ensureVisible(errChip);
        await tester.pumpAndSettle();
        await tester.tap(errChip);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-anomaly-dialog')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-anomaly-dialog-close-btn')),
        );
        await tester.pumpAndSettle();
      },
    );
  });
}
