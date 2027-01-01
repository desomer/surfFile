import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_audit_store'));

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

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_audit_store'));

  CompanyGlossary _glossary = CompanyGlossary.empty;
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
      super(Directory('memory_audit_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_audit_store'));

  EnterpriseRateCard _card = EnterpriseRateCard.defaults;

  @override
  Future<EnterpriseRateCard> load() async => _card;

  @override
  Future<void> save(EnterpriseRateCard card) async {
    card.validate();
    _card = card;
  }
}

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_audit_store'));

  final Map<String, SpecForgeProject> _projects = {};
  String? _lastActiveId;

  void seedProject(SpecForgeProject project) {
    project.validate();
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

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
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _FakeAuditAiService implements SpecAiService {
  final List<Map<String, Object?>> _queued = [];
  int callCount = 0;

  void enqueue(Map<String, Object?> payload) => _queued.add(payload);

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
    callCount++;
    final payload = _queued.isNotEmpty
        ? _queued.removeAt(0)
        : <String, Object?>{
            'message': 'Audit IA terminé.',
            'askUser': null,
            'specPatch': null,
          };
    final encoded = jsonEncode(payload);
    yield GeminiStreamEvent(
      deltaText: encoded,
      accumulatedText: encoded,
      isDone: true,
      usedContextCache: false,
    );
  }
}

SpecForgeProject _buildSampleMultiFeatureProject() {
  final now = DateTime.utc(2026, 6, 1, 10, 0);

  final orderV1 = BusinessObjectSpec(
    id: 'obj_order_f1',
    name: 'Commande',
    technicalName: 'Order',
    attributes: [
      BusinessAttribute(
        id: 'attr_id_f1',
        name: 'id',
        type: BusinessAttributeType.uuid,
        required: true,
      ),
      BusinessAttribute(
        id: 'attr_amt_f1',
        name: 'amount',
        type: BusinessAttributeType.number,
        required: true,
      ),
    ],
  );

  // Breaking divergence: amount changed from number to string on feat_2
  final orderV2 = BusinessObjectSpec(
    id: 'obj_order_f2',
    name: 'Commande',
    technicalName: 'Order',
    attributes: [
      BusinessAttribute(
        id: 'attr_id_f2',
        name: 'id',
        type: BusinessAttributeType.uuid,
        required: true,
      ),
      BusinessAttribute(
        id: 'attr_amt_f2',
        name: 'amount',
        type: BusinessAttributeType.string,
        required: true,
      ),
    ],
  );

  final feat1 = SpecFeatureSpec(
    id: 'feat_orders',
    code: 'FEAT-01',
    name: 'Gestion des commandes',
    priority: RequirementPriority.must,
    status: SpecPortfolioStatus.validated,
    vision: SpecVision(
      ideaSummary: 'Gestion des commandes clients',
      personas: [SpecPersona(id: 'p_client', name: 'Client')],
      objectives: const ['Réduire le délai de commande'],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      functionalRequirements: [
        FunctionalRequirement(
          id: 'exf_1',
          code: 'EXF-001',
          title: 'Créer une commande',
          priority: RequirementPriority.must,
        ),
      ],
    ),
    businessObjects: [orderV1],
    businessRules: [
      BusinessRuleSpec(
        id: 'rg_1',
        code: 'RG-001',
        title: 'Montant positif',
        targetObjectIds: const ['obj_order_f1'],
        targetAttributes: const ['amount'],
      ),
    ],
    uxSpec: UxForgeSpec(
      journeys: [
        UxJourneySpec(
          id: 'jrn_1',
          code: 'JRN-001',
          name: 'Passer commande',
          personaId: 'p_client',
        ),
      ],
      screens: [
        UxScreenSpec(
          id: 'scr_1',
          code: 'SCR-001',
          name: 'Création commande',
          primaryObjectId: 'obj_order_f1',
          personaIds: const ['p_client'],
        ),
      ],
    ),
    qaSpec: QaForgeSpec(
      currentStage: QaForgeStage.qaReviewExport,
      fixtures: [
        QaFixtureSpec(
          id: 'fix_1',
          code: 'FIX-001',
          name: 'Commande nominale',
          businessObjectId: 'obj_order_f1',
          personaId: 'p_client',
          payload: const {'id': '001', 'amount': 120.5},
        ),
      ],
      features: [
        GherkinFeatureSpec(
          id: 'gf_1',
          code: 'BDD-001',
          title: 'Création de commande',
          scenarios: [
            GherkinScenarioSpec(
              id: 'scn_1',
              code: 'SCN-001',
              title: 'Création nominale',
              steps: [
                GherkinStep(
                  id: 'st_1',
                  keyword: GherkinStepKeyword.given,
                  text: 'un client authentifié',
                ),
                GherkinStep(
                  id: 'st_2',
                  keyword: GherkinStepKeyword.when,
                  text: 'il crée une commande',
                ),
                GherkinStep(
                  id: 'st_3',
                  keyword: GherkinStepKeyword.then,
                  text: 'la commande est enregistrée',
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  final feat2 = SpecFeatureSpec(
    id: 'feat_billing',
    code: 'FEAT-02',
    name: 'Facturation',
    priority: RequirementPriority.should,
    status: SpecPortfolioStatus.inProgress,
    vision: SpecVision(
      ideaSummary: 'Émission des factures',
      personas: [SpecPersona(id: 'p_compta', name: 'Comptable')],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      functionalRequirements: [
        FunctionalRequirement(
          id: 'exf_2',
          code: 'EXF-002',
          title: 'Émettre une facture',
          priority: RequirementPriority.must,
        ),
      ],
    ),
    businessObjects: [orderV2],
  );

  return SpecForgeProject(
    id: 'proj_audit_demo',
    name: 'Plateforme E-Commerce',
    initialIdea: 'Plateforme de gestion des commandes et facturation',
    createdAt: now,
    updatedAt: now,
    lexicon: SpecLexicon(
      terms: [
        LexiconTerm(
          id: 'lex_1',
          term: 'Commande',
          definition: 'Engagement d’achat d’un client.',
        ),
      ],
    ),
    initiatives: [
      SpecInitiative(
        id: 'init_core',
        code: 'INIT-01',
        name: 'Socle Commercial',
        features: [feat1, feat2],
      ),
    ],
    activeFeatureId: 'feat_orders',
  );
}

void main() {
  group('ProjectAuditSpec & ProjectAuditAnalyzer', () {
    test('sérialisation JSON round-trip de ProjectAuditSpec dans SpecForgeProject', () {
      final base = _buildSampleMultiFeatureProject();
      final audit = ProjectAuditSpec(
        decision: ProjectAuditDecision.goWithReserves,
        decisionSummary: 'Lever la divergence sur Order.amount avant chiffrage.',
        reviewerName: 'Comité Architecture',
        reviewedAt: DateTime.utc(2026, 6, 2, 14, 30),
        aiFindings: const [
          ProjectAuditFinding(
            id: 'aud_ia_1',
            severity: CoherenceSeverity.warning,
            category: ProjectAuditCategory.aiReview,
            code: 'AUD-IA-001',
            title: 'RGPD non spécifié sur les factures',
            description: 'Durée de conservation légale non précisée.',
            suggestion: 'Ajouter une ENF de conservation 10 ans.',
            source: 'ai',
            featureId: 'feat_billing',
            featureCode: 'FEAT-02',
            featureName: 'Facturation',
            targetWizard: 'spec',
            targetStageName: 'specifications',
          ),
        ],
        acknowledgedFindingIds: const {'aud_ux_missing_feat_billing'},
      );
      final updated = base.copyWith(projectAudit: audit);
      final restored = SpecForgeProject.fromJson(updated.toJson());

      expect(restored.projectAudit, audit);
      expect(
        restored.projectAudit.decision,
        ProjectAuditDecision.goWithReserves,
      );
      expect(restored.projectAudit.aiFindings.length, 1);
      expect(
        restored.projectAudit.acknowledgedFindingIds,
        contains('aud_ux_missing_feat_billing'),
      );
    });

    test('analyse multi-features, inter-features, dérive Design et export Markdown', () {
      final project = _buildSampleMultiFeatureProject();
      final report = ProjectAuditAnalyzer.analyze(project);

      expect(report.featureSummaries.length, 2);
      expect(report.activeFeatureSummaries.length, 2);
      // FEAT-02 n'a ni UX ni QA => constats AUD-UX-001 et AUD-QA-001 présents
      expect(
        report.findings.any(
          (f) => f.code == 'AUD-UX-001' && f.featureId == 'feat_billing',
        ),
        isTrue,
      );
      expect(
        report.findings.any(
          (f) => f.code == 'AUD-QA-001' && f.featureId == 'feat_billing',
        ),
        isTrue,
      );
      // L'objet Order est partagé entre FEAT-01 et FEAT-02 avec divergence cassante
      expect(
        report.portfolioCrossObjectSummary.sharedCanonicalObjectCount,
        greaterThanOrEqualTo(1),
      );
      expect(
        report.findings.any(
          (f) => f.category == ProjectAuditCategory.crossFeature,
        ),
        isTrue,
      );

      // Acquitter un constat réduit le nombre de constats actifs
      final targetId = report.activeFindings.first.id;
      final ackedProject = project.copyWith(
        projectAudit: project.projectAudit.copyWith(
          acknowledgedFindingIds: {targetId},
        ),
      );
      final ackedReport = ProjectAuditAnalyzer.analyze(ackedProject);
      expect(
        ackedReport.activeFindings.length,
        report.activeFindings.length - 1,
      );
      expect(ackedReport.acknowledgedFindings.length, 1);

      // Export Markdown consolidé
      final md = ProjectAuditMarkdownExporter.export(project, report);
      expect(md, contains('# Rapport de Revue & Audit Projet'));
      expect(md, contains('Matrice de maturité par Initiative & Feature'));
      expect(md, contains('FEAT-01 · Gestion des commandes'));
      expect(md, contains('FEAT-02 · Facturation'));
      expect(md, contains('Gouvernance inter-features des objets métiers'));
    });

    test('ProjectAuditAiAgent.applyPatch fusionne constats IA et décision', () {
      final project = _buildSampleMultiFeatureProject();
      final applied = ProjectAuditAiAgent.applyPatch(project, <String, Object?>{
        'aiFindings': <Map<String, Object?>>[
          {
            'id': 'aud_ia_sec',
            'severity': 'error',
            'category': 'aiReview',
            'code': 'AUD-IA-001',
            'title': 'Contrôle d’accès manquant sur Facturation',
            'description': 'Aucune règle d’habilitation comptable définie.',
            'suggestion': 'Ajouter une RG d’habilitation.',
            'featureId': 'feat_billing',
            'targetWizard': 'spec',
            'targetStageName': 'businessRules',
          },
        ],
        'decision': 'noGo',
        'decisionSummary': 'Corriger l’habilitation avant chiffrage.',
      });

      expect(applied.project.projectAudit.aiFindings.length, 1);
      final finding = applied.project.projectAudit.aiFindings.single;
      expect(finding.featureCode, 'FEAT-02');
      expect(finding.featureName, 'Facturation');
      expect(finding.isAi, isTrue);
      expect(applied.project.projectAudit.decision, ProjectAuditDecision.noGo);
      expect(
        applied.project.projectAudit.decisionSummary,
        'Corriger l’habilitation avant chiffrage.',
      );
    });
  });

  group('SpecLinksView & ProjectAuditView (parcours UI complet)', () {
    testWidgets(
      'affiche la carte Revue & Audit projet entre le Wizard BDD et Estimation de coût IT, enchaîne les handoffs, enregistre Go/No-Go et lance un audit IA',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = _MemorySpecProjectStore()
          ..seedProject(_buildSampleMultiFeatureProject());
        final ai = _FakeAuditAiService()
          ..enqueue(<String, Object?>{
            'message':
                'J’ai détecté un risque de cohérence sur la TVA entre Commande et Facturation.',
            'askUser': null,
            'specPatch': <String, Object?>{
              'aiFindings': <Map<String, Object?>>[
                {
                  'id': 'aud_ia_tva',
                  'severity': 'warning',
                  'category': 'aiReview',
                  'code': 'AUD-IA-010',
                  'title': 'Règle de TVA absente entre Commande et Facturation',
                  'description':
                      'Le taux de TVA applicable n’est pas précisé.',
                  'suggestion': 'Ajouter une règle RG dédiée à la TVA.',
                  'featureId': 'feat_billing',
                  'targetWizard': 'spec',
                  'targetStageName': 'businessRules',
                },
              ],
            },
          });

        final controller = SpecForgeController(
          store: store,
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          aiService: ai,
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize();

        await tester.pumpWidget(SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller));
        await tester.pumpAndSettle();

        // 1. Présence et ordre exact dans SpecLinksView : qa_wizard < project_audit < cost_wizard
        final qaCard = find.byKey(const ValueKey('spec-link-qa_wizard'));
        final auditCard = find.byKey(const ValueKey('spec-link-project_audit'));
        final costCard = find.byKey(const ValueKey('spec-link-cost_wizard'));
        expect(qaCard, findsOneWidget);
        expect(auditCard, findsOneWidget);
        expect(costCard, findsOneWidget);
        expect(find.text(SpecLinksView.projectAuditLabel), findsOneWidget);

        final qaPos = tester.getTopLeft(qaCard);
        final auditPos = tester.getTopLeft(auditCard);
        final costPos = tester.getTopLeft(costCard);
        expect(
          auditPos.dy > qaPos.dy ||
              (auditPos.dy == qaPos.dy && auditPos.dx > qaPos.dx),
          isTrue,
        );
        expect(
          costPos.dy > auditPos.dy ||
              (costPos.dy == auditPos.dy && costPos.dx > auditPos.dx),
          isTrue,
        );

        // 2. Handoff depuis Wizard BDD (étape 4) -> Revue & Audit projet
        await tester.tap(qaCard);
        await tester.pumpAndSettle();
        final qaToAuditBtn = find.byKey(
          const ValueKey('qa-continue-to-project-audit-btn'),
        );
        expect(qaToAuditBtn, findsOneWidget);
        await tester.tap(qaToAuditBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-project-audit-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('project-audit-gate-card')),
          findsOneWidget,
        );

        // 3. Enregistrement d'une décision Go sous réserve + persistance
        await tester.tap(
          find.byKey(const ValueKey('project-audit-decision-goWithReserves')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('project-audit-reviewer-field')),
          'Lead Architecte',
        );
        await tester.enterText(
          find.byKey(const ValueKey('project-audit-summary-field')),
          'Aligner Order.amount avant lotissement.',
        );
        await tester.tap(
          find.byKey(const ValueKey('project-audit-save-decision-btn')),
        );
        await tester.pumpAndSettle();

        expect(
          controller.project!.projectAudit.decision,
          ProjectAuditDecision.goWithReserves,
        );
        expect(
          controller.project!.projectAudit.reviewerName,
          'Lead Architecte',
        );

        // 4. Lancement d'un audit IA via le bouton de démarrage rapide du chat
        await tester.tap(
          find.byKey(const ValueKey('project-audit-chat-kickoff-btn')),
        );
        await tester.pumpAndSettle();
        expect(ai.callCount, 1);
        expect(controller.project!.projectAudit.aiFindings.length, 1);

        // 5. Navigation dans les onglets : Anomalies (filtre Audit IA + acquittement) -> Inter-features -> Dérive Design -> Rapport
        await tester.tap(
          find.byKey(const ValueKey('project-audit-tab-findings')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('project-audit-cat-aiReview')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('project-audit-finding-aud_ia_tva')),
          findsOneWidget,
        );
        // Acquittement du constat IA
        await tester.tap(
          find.byKey(const ValueKey('project-audit-ack-aud_ia_tva')),
        );
        await tester.pumpAndSettle();
        expect(
          controller.project!.projectAudit.acknowledgedFindingIds,
          contains('aud_ia_tva'),
        );
        expect(
          find.byKey(const ValueKey('project-audit-finding-aud_ia_tva')),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey('project-audit-tab-cross-feature')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('project-audit-cross-feature-list')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('project-audit-tab-design-drift')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('project-audit-tab-report')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('project-audit-markdown-preview')),
          findsOneWidget,
        );

        // 6. Enchaînement vers Estimation de coût IT depuis le bandeau de Revue & Audit projet
        await tester.tap(
          find.byKey(const ValueKey('project-audit-continue-to-cost-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-cost-wizard-view')),
          findsOneWidget,
        );

        // 7. Accès depuis Initiatives & Features puis retour vers Initiatives
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-menu-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('spec-link-initiatives')));
        await tester.pumpAndSettle();
        final initAuditChip = find.byKey(
          const ValueKey('portfolio-project-audit-chip'),
        );
        expect(initAuditChip, findsOneWidget);
        await tester.tap(initAuditChip);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-project-audit-view')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        expect(initAuditChip, findsOneWidget);
      },
    );
  });
}
