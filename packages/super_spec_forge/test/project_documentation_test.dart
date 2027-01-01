import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _FakeSummaryAiService implements SpecAiService {
  _FakeSummaryAiService({required this.responseMarkdown});

  final String responseMarkdown;
  String? lastPrompt;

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
    yield GeminiStreamEvent(
      deltaText: responseMarkdown,
      accumulatedText: responseMarkdown,
      isDone: true,
      usedContextCache: false,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_doc_store'));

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
  Future<List<SpecProjectSummary>> listProjects() async => <SpecProjectSummary>[
    for (final p in _projects.values)
      SpecProjectSummary(
        id: p.id,
        name: p.name,
        initialIdea: p.initialIdea,
        currentStage: p.currentStage,
        createdAt: p.createdAt,
        updatedAt: p.updatedAt,
        objectCount: p.allFeatures.fold<int>(
          0,
          (sum, f) => sum + f.businessObjects.length,
        ),
        ruleCount: p.allFeatures.fold<int>(
          0,
          (sum, f) => sum + f.businessRules.length,
        ),
        featureCount: p.totalFeatureCount,
      ),
  ];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_doc_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore([AdrCatalog? initial])
    : _catalog = initial ?? AdrCatalog.empty,
      super(Directory('memory_doc_store'));

  AdrCatalog _catalog;

  @override
  Future<AdrCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

({SpecForgeProject project, DomainCatalog catalog}) _buildFixture() {
  final now = DateTime.utc(2026, 6, 15, 10, 0);

  final envelopeObj = BusinessObjectSpec(
    id: 'obj_enveloppe',
    name: 'Enveloppe budgétaire',
    technicalName: 'BudgetEnvelope',
    description: 'Enveloppe allouée par direction et exercice.',
    attributes: <BusinessAttribute>[
      BusinessAttribute(
        id: 'attr_code',
        name: 'code',
        type: BusinessAttributeType.string,
        required: true,
        description: 'Code unique de l’enveloppe.',
      ),
      BusinessAttribute(
        id: 'attr_amount',
        name: 'amount',
        type: BusinessAttributeType.number,
        required: true,
        description: 'Montant autorisé.',
      ),
    ],
  );

  final campaignObj = BusinessObjectSpec(
    id: 'obj_campagne',
    name: 'Campagne budgétaire',
    technicalName: 'BudgetCampaign',
    description: 'Campagne annuelle d’ouverture et clôture.',
    attributes: <BusinessAttribute>[
      BusinessAttribute(
        id: 'attr_year',
        name: 'year',
        type: BusinessAttributeType.integer,
        required: true,
      ),
    ],
  );

  final feat1 = SpecFeatureSpec(
    id: 'feat_01',
    code: 'FEAT-01',
    name: 'Référentiel directions & enveloppes',
    description: 'Gestion des enveloppes budgétaires annuelles.',
    targetRelease: 'MVP',
    status: SpecPortfolioStatus.validated,
    vision: SpecVision(
      ideaSummary: 'Piloter les enveloppes budgétaires IT par direction.',
    ),
    businessObjects: <BusinessObjectSpec>[envelopeObj],
    businessRules: <BusinessRuleSpec>[
      BusinessRuleSpec(
        id: 'rg_01',
        code: 'RG-001',
        title: 'Plafond d’enveloppe positif',
        trigger: 'À la création d’une enveloppe',
        condition: 'amount <= 0',
        effect: 'Refuser la création.',
      ),
    ],
    uxSpec: UxForgeSpec(
      journeys: <UxJourneySpec>[
        UxJourneySpec(
          id: 'j_01',
          code: 'PAR-01',
          name: 'Créer une enveloppe budgétaire',
          goal: 'Allouer un budget annuel à une direction',
        ),
      ],
    ),
  );

  final feat2 = SpecFeatureSpec(
    id: 'feat_02',
    code: 'FEAT-02',
    name: 'Campagnes budgétaires',
    description: 'Ouverture, arbitrage et gel des campagnes.',
    targetRelease: 'Lot 1',
    status: SpecPortfolioStatus.inProgress,
    vision: SpecVision(
      ideaSummary: 'Orchestrer le calendrier de campagne budgétaire.',
    ),
    businessObjects: <BusinessObjectSpec>[campaignObj],
    impactAnalysis: ImpactAnalysisSpec(
      findings: <ImpactFindingSpec>[
        ImpactFindingSpec(
          id: 'imp_1',
          code: 'IMP-01',
          targetKind: ImpactTargetKind.domain,
          targetId: 'dom_budget',
          targetName: 'Budget IT',
          targetDomainId: 'dom_budget',
          targetDomainName: 'Budget IT',
          rationale: 'Ajout des états de campagne sur le domaine Budget IT.',
        ),
      ],
    ),
  );

  final project = SpecForgeProject(
    id: 'proj_budget',
    name: 'Gestion de budget IT',
    initialIdea: 'Application de gestion budgétaire IT multi-directions.',
    createdAt: now,
    updatedAt: now,
    activeFeatureId: feat1.id,
    initiatives: <SpecInitiative>[
      SpecInitiative(
        id: 'init_01',
        code: 'INIT-01',
        name: 'Socle référentiel budgétaire',
        features: <SpecFeatureSpec>[feat1, feat2],
      ),
    ],
  );

  // Construction du domaine impacté avec 2 modèles courants et 1 jalon figé (MVP)
  // ne contenant que le premier modèle (BudgetEnvelope).
  var mvpContracts = DomainContracts.parse('models:\n  BudgetEnvelope: model\n');
  final envEntry = mvpContracts.groups.single.children.single;
  mvpContracts = mvpContracts
      .edit(
        envEntry,
        'model',
        ContractDetails(
          title: 'Enveloppe budgétaire',
          version: '1.0.0',
          specOrigin: SpecOriginBaseline(
            projectId: project.id,
            projectName: project.name,
            featureId: feat1.id,
            featureCode: feat1.code,
            specObjectId: envelopeObj.id,
            promotedAt: now,
            baseSpecObject: envelopeObj,
          ),
        ),
      )
      .withModel(envEntry.id, object: envelopeObj.copyWith(id: envEntry.id));

  final mvpVo = ValueObjectSpec(
    id: 'vo_money',
    name: 'Montant',
    technicalName: 'MoneyAmount',
    version: '1.0.0',
  );

  final mvpUseCase = ApplicationUseCaseSpec(
    id: 'uc_create_env',
    code: 'UC-01',
    name: 'CreateBudgetEnvelope',
    title: 'Créer une enveloppe budgétaire',
    cqrsType: UseCaseCqrsType.command,
  );

  final domainAtMvp = FunctionalDomain(
    id: 'dom_budget',
    domainCode: 'budget-it',
    name: 'Budget IT',
    description: 'Domaine de gestion des enveloppes et campagnes.',
    contracts: mvpContracts,
    valueObjects: <ValueObjectSpec>[mvpVo],
    useCaseOrchestration: UseCaseOrchestrationSpec(
      useCases: <ApplicationUseCaseSpec>[mvpUseCase],
    ),
  );

  final snapshotMvp = DomainIterationSnapshot.capture(
    id: 'snap_mvp',
    iterationNumber: 1,
    label: 'MVP Enveloppes',
    notes: 'Première livraison uniquement centrée sur BudgetEnvelope.',
    createdAt: DateTime.utc(2026, 6, 1, 9, 0),
    domain: domainAtMvp,
  );

  // Évolution post-jalon : ajout du modèle BudgetCampaign dans l'état courant.
  var currentContracts = mvpContracts.patch(
    'models:\n  BudgetEnvelope: model\n  BudgetCampaign: model\n',
  );
  final campEntry = currentContracts.groups.single.children.firstWhere(
    (n) => n.name == 'BudgetCampaign',
  );
  currentContracts = currentContracts
      .edit(
        campEntry,
        'model',
        ContractDetails(
          title: 'Campagne budgétaire',
          version: '0.1.0',
        ),
      )
      .withModel(campEntry.id, object: campaignObj.copyWith(id: campEntry.id));

  final currentDomain = domainAtMvp.copyWith(
    contracts: currentContracts,
    iterationSnapshots: <DomainIterationSnapshot>[snapshotMvp],
    activeBaselineSnapshotId: snapshotMvp.id,
  );

  const unrelatedDomain = FunctionalDomain(
    id: 'dom_hr',
    domainCode: 'rh-core',
    name: 'Ressources Humaines',
    description: 'Domaine hors périmètre projet.',
  );

  final catalog = DomainCatalog(
    domains: <FunctionalDomain>[currentDomain, unrelatedDomain],
  );

  return (project: project, catalog: catalog);
}

void main() {
  group('TechnicalDossierExporter (par jalon) & ProjectDocumentationBuilder', () {
    test('génère un dossier technique distinct pour un jalon figé vs état courant', () {
      final fixture = _buildFixture();
      final budgetDomain = fixture.catalog.domains.first;
      final snapMvp = budgetDomain.iterationSnapshots.single;

      final currentDossier = TechnicalDossierExporter.buildDossier(
        domain: budgetDomain,
        catalog: fixture.catalog,
        activeProject: fixture.project,
      );
      final jalonDossier = TechnicalDossierExporter.buildDossier(
        domain: budgetDomain,
        catalog: fixture.catalog,
        activeProject: fixture.project,
        snapshot: snapMvp,
      );

      expect(currentDossier.snapshot, isNull);
      expect(currentDossier.fullMarkdown, contains('BudgetEnvelope'));
      expect(currentDossier.fullMarkdown, contains('BudgetCampaign'));

      expect(jalonDossier.snapshot, snapMvp);
      expect(jalonDossier.scopeLabel, contains('Jalon #1 — MVP Enveloppes'));
      expect(jalonDossier.fullMarkdown, contains('Itération #1 — MVP Enveloppes'));
      expect(
        jalonDossier.fullMarkdown,
        contains('Première livraison uniquement centrée sur BudgetEnvelope.'),
      );
      expect(jalonDossier.fullMarkdown, contains('BudgetEnvelope'));
      expect(jalonDossier.fullMarkdown, contains('MoneyAmount'));
      expect(jalonDossier.fullMarkdown, contains('CreateBudgetEnvelope'));
      expect(jalonDossier.fullMarkdown, isNot(contains('BudgetCampaign')));

      expect(
        TechnicalDossierExporter.defaultMarkdownFileName(
          budgetDomain,
          snapshot: snapMvp,
        ),
        'dossier-technique-budget-it-iter-1.md',
      );
    });

    test('consolide les FEAT, les domaines impactés et leurs jalons', () {
      final fixture = _buildFixture();

      final docCatalog = ProjectDocumentationBuilder.buildCatalog(
        project: fixture.project,
        domainCatalog: fixture.catalog,
      );

      expect(docCatalog.featureGroups.length, 2);
      expect(docCatalog.targetReleases, <String>['MVP', 'Lot 1']);
      expect(docCatalog.impactedDomains.length, 1);
      expect(docCatalog.otherWorkspaceDomains.length, 1);

      final impacted = docCatalog.impactedDomains.single;
      expect(impacted.domain.id, 'dom_budget');
      expect(
        impacted.impactingFeatures.map((f) => f.code).toList(),
        containsAll(<String>['FEAT-01', 'FEAT-02']),
      );
      expect(
        impacted.impactReasons,
        containsAll(<String>['Promotion Design', 'Analyse d’impact']),
      );
      expect(impacted.jalons.length, 2);
      expect(impacted.jalons[0].isCurrent, isTrue);
      expect(impacted.jalons[0].modelsCount, 2);
      expect(impacted.jalons[1].isCurrent, isFalse);
      expect(impacted.jalons[1].isActiveBaseline, isTrue);
      expect(impacted.jalons[1].modelsCount, 1);

      final feat1Md = ProjectDocumentationBuilder.buildFeatureMarkdown(
        project: fixture.project,
        group: docCatalog.featureGroups[0],
        kind: FeatureDocKind.specification,
      );
      expect(feat1Md, contains('FEAT-01 · Référentiel directions & enveloppes'));
      expect(feat1Md, contains('Lot / Jalon cible'));
      expect(feat1Md, contains('MVP'));
      expect(feat1Md, contains('RG-001'));

      final feat1UxMd = ProjectDocumentationBuilder.buildFeatureMarkdown(
        project: fixture.project,
        group: docCatalog.featureGroups[0],
        kind: FeatureDocKind.ux,
      );
      expect(feat1UxMd, contains('Créer une enveloppe budgétaire'));
    });
  });

  group('SpecLinksView, SpecForgeShell & ProjectDocumentationView (UI)', () {
    testWidgets('affiche la carte Documentation dans Projets / Évolutions et navigue vers les specs FEAT et dossiers par jalon', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixture = _buildFixture();
      final projectStore = _MemorySpecProjectStore();
      await projectStore.saveProject(fixture.project);

      final fakeAi = _FakeSummaryAiService(
        responseMarkdown:
            '# Synthèse Produit\n\nRésumé orienté métier du domaine Budget IT.',
      );
      final controller = SpecForgeController(
        store: projectStore,
        domainCatalogStore: _MemoryDomainCatalogStore(fixture.catalog),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        aiService: fakeAi,
      );
      addTearDown(controller.dispose);
      await controller.updateDomainCatalog(fixture.catalog);
      await controller.openProject(fixture.project.id);

      final executedJs = <String>[];
      File? lastHtmlFile;
      String lastHtmlContent = '';

      Future<String> waitForHtmlMatching(bool Function(String html) predicate) async {
        await tester.pump();
        for (var i = 0; i < 200; i++) {
          if (lastHtmlFile != null && lastHtmlFile!.existsSync()) {
            final content = await tester.runAsync(
              () => lastHtmlFile!.readAsString(),
            );
            if (content != null && predicate(content)) {
              lastHtmlContent = content;
              await tester.pumpAndSettle();
              return content;
            }
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        return lastHtmlContent;
      }

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          markdownViewerSurfaceBuilder: (context, htmlFile, registerJs) {
            lastHtmlFile = htmlFile;
            registerJs((js) async {
              executedJs.add(js);
            });
            return Text(
              'WebViewSurface:${htmlFile.path}',
              key: const ValueKey('test-doc-webview-surface'),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // 1. La carte « Documentation » est bien présente dans la section Projets / Évolutions
      final searchCard = find.byKey(const ValueKey('spec-link-project_search'));
      final docCard = find.byKey(
        const ValueKey('spec-link-project_documentation'),
      );
      expect(searchCard, findsOneWidget);
      expect(docCard, findsOneWidget);
      expect(
        find.descendant(
          of: docCard,
          matching: find.text(SpecLinksView.documentationLabel),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: docCard,
          matching: find.text('2 FEAT · 1 domaine(s) impacté(s)'),
        ),
        findsOneWidget,
      );
      // Positionnée à droite de « Recherche de projet / évolution » sur la même rangée.
      expect(
        tester.getTopLeft(docCard).dx,
        greaterThan(tester.getTopLeft(searchCard).dx),
      );

      // 2. Ouverture de la vue Documentation -> affiche directement la WebView
      await tester.tap(docCard);
      final initialHtml = await waitForHtmlMatching(
        (html) => html.contains('FEAT-01') && html.contains('RG-001'),
      );

      expect(
        find.byKey(const ValueKey('project-documentation-view')),
        findsOneWidget,
      );
      expect(
        find.text('Spec › Gestion de budget IT › Documentation du projet'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('doc-webview-pane')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('test-doc-webview-surface')),
        findsOneWidget,
      );
      expect(initialHtml, contains('FEAT-01'));
      expect(initialHtml, contains('RG-001'));

      // 3. Les FEAT et le domaine impacté sont listés (le domaine non impacté reste masqué)
      expect(
        find.byKey(const ValueKey('doc-feat-tile-feat_01')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('doc-feat-tile-feat_02')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('doc-domain-card-dom_budget')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('doc-domain-card-dom_hr')),
        findsNothing,
      );

      // Toggle du sommaire TOC directement transmis à la WebView
      await tester.tap(find.byKey(const ValueKey('doc-toggle-toc-btn')));
      await tester.pumpAndSettle();
      expect(
        executedJs.any((js) => js.contains('setTocVisible(false)')),
        isTrue,
      );

      // 4. Sélection de FEAT-02 -> met à jour la WebView directement via setMarkdown
      await tester.tap(find.byKey(const ValueKey('doc-feat-tile-feat_02')));
      final feat2Html = await waitForHtmlMatching(
        (html) => html.contains('FEAT-02'),
      );
      expect(feat2Html, contains('FEAT-02'));
      expect(
        executedJs.any(
          (js) => js.contains('setMarkdown(') && js.contains('FEAT-02'),
        ),
        isTrue,
      );

      // 5. Sélection du dossier technique impacté au jalon figé « Itération #1 — MVP Enveloppes »
      final jalonTile = find.byKey(
        const ValueKey('doc-domain-jalon-dom_budget-snapshot:snap_mvp'),
      );
      await tester.ensureVisible(jalonTile);
      await tester.tap(jalonTile);
      final jalonHtml = await waitForHtmlMatching(
        (html) => html.contains('MVP Enveloppes'),
      );

      expect(jalonHtml, contains('Itération #1 — MVP Enveloppes'));
      expect(jalonHtml, contains('BudgetEnvelope'));
      expect(jalonHtml, isNot(contains('BudgetCampaign')));

      // 6. Bascule vers « État courant » depuis la barre de jalons du visualiseur
      await tester.tap(find.byKey(const ValueKey('doc-viewer-jalon-current')));
      final currentHtml = await waitForHtmlMatching(
        (html) => html.contains('BudgetCampaign'),
      );

      expect(currentHtml, contains('BudgetEnvelope'));
      expect(currentHtml, contains('BudgetCampaign'));

      // 7. Aucun sélecteur WebView/Markdown (toujours WebView), remplacé par Résumer (choix de prisme)
      expect(find.byKey(const ValueKey('doc-view-mode-toggle')), findsNothing);
      expect(find.byKey(const ValueKey('doc-summarize-btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('doc-summarize-btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-md-summary-config-dialog')),
        findsOneWidget,
      );
      // Sélection du prisme Produit & Métier puis génération du résumé dans la WebView
      await tester.tap(
        find.byKey(
          ValueKey('spec-md-summary-prism-${MarkdownSummaryPrism.product.id}'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('spec-md-summary-generate')));

      final summaryHtml = await waitForHtmlMatching(
        (html) => html.contains('Synthèse Produit'),
      );
      expect(summaryHtml, contains('Résumé orienté métier du domaine Budget IT.'));
      expect(fakeAi.lastPrompt, contains(MarkdownSummaryPrism.product.label));

      // Bascule Document / Résumé dans la barre d'outils
      expect(find.byKey(const ValueKey('doc-view-original')), findsOneWidget);
      expect(find.byKey(const ValueKey('doc-view-summary')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('doc-view-original')));
      final backToDocHtml = await waitForHtmlMatching(
        (html) => html.contains('BudgetCampaign'),
      );
      expect(backToDocHtml, contains('BudgetCampaign'));
    });

    testWidgets('grise et désactive la carte Documentation du projet lorsqu’aucun projet n’est sélectionné', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
        ),
      );
      await tester.pumpAndSettle();

      final docCard = find.byKey(
        const ValueKey('spec-link-project_documentation'),
      );
      expect(docCard, findsOneWidget);
      expect(
        find.descendant(
          of: docCard,
          matching: find.text('Documentation du projet'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: docCard,
          matching: find.text('Aucun projet / évolution actif'),
        ),
        findsOneWidget,
      );

      final inkWell = tester.widget<InkWell>(docCard);
      expect(inkWell.onTap, isNull);

      await tester.tap(docCard);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('project-documentation-view')),
        findsNothing,
      );
    });
  });
}
