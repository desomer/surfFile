import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryProjectStore extends SpecProjectStore {
  _MemoryProjectStore() : super(Directory('memory_quick_actions_store'));

  final Map<String, SpecForgeProject> _projects = {};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryGlossaryStore extends CompanyGlossaryStore {
  _MemoryGlossaryStore() : super(Directory('memory_quick_actions_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryModelDictStore extends ModelDictionaryStore {
  _MemoryModelDictStore() : super(Directory('memory_quick_actions_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore() : super(Directory('memory_quick_actions_store'));

  @override
  Future<DomainCatalog> load() async => DomainCatalog.empty;

  @override
  Future<void> save(DomainCatalog catalog) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_quick_actions_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore([AdrCatalog? initial])
    : _catalog = initial ?? AdrCatalog.empty,
      super(Directory('memory_quick_actions_store'));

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

class _RecordingAiService implements SpecAiService {
  final List<String> prompts = [];
  Map<String, Object?>? nextSpecPatch;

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
    final patchToSend = nextSpecPatch;
    nextSpecPatch = null;
    final payload = jsonEncode(<String, Object?>{
      'message': 'Analyse effectuée.',
      'askUser': null,
      'specPatch': patchToSend,
      'uxPatch': null,
      'qaPatch': null,
      'costPatch': null,
      'stageReadyToAdvance': false,
    });
    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

SpecForgeProject _buildPopulatedProject() {
  final now = DateTime.utc(2026, 11, 28);
  return SpecForgeProject(
    id: 'proj_quick_actions',
    name: 'OrderHub',
    initialIdea: 'Gestion de commandes B2B',
    createdAt: now,
    updatedAt: now,
    vision: SpecVision(
      ideaSummary: 'Plateforme B2B',
      problemStatement: 'Commandes dispersées',
      objectives: const ['Réduire le délai de validation de 50 %'],
      personas: [
        SpecPersona(id: 'persona_adv', name: 'Gestionnaire ADV', role: 'ADV'),
      ],
    ),
    lexicon: SpecLexicon(
      terms: [
        LexiconTerm(
          id: 'term_cmd',
          term: 'Commande',
          definition: 'Engagement client ferme',
        ),
      ],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      functionalRequirements: [
        FunctionalRequirement(
          id: 'req_1',
          code: 'EXF-001',
          title: 'Créer une commande',
          description: 'Saisie multi-lignes',
        ),
      ],
    ),
    eventStorming: EventStormingSpec(
      documents: [
        EventStormDocument(
          id: 'gestion-commandes',
          meta: const EventStormMeta(
            domain: 'Ventes',
            boundedContext: 'Commandes',
            date: '2026-11-28',
          ),
          catalog: EventStormCatalog(
            actors: const [
              EventStormCatalogItem(
                id: 'ACT-ADV',
                name: 'ADV',
                type: EventStormActorType.human,
              ),
            ],
            aggregates: const [
              EventStormCatalogItem(id: 'AGG-CMD', name: 'Commande'),
            ],
          ),
          flow: [
            EventStormStep(
              step: 1,
              actor: 'ACT-ADV',
              command: EventStormCommand(name: 'Valider la commande'),
              aggregate: 'AGG-CMD',
              domainEvent: EventStormDomainEvent(
                id: 'EVT-01',
                name: 'Commande validée',
              ),
            ),
          ],
        ),
      ],
    ),
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_commande',
        name: 'Commande',
        technicalName: 'Commande',
      ),
    ],
    exampleMappings: [
      ExampleMapStory(
        id: 'em_1',
        code: 'EM-001',
        title: 'Validation commande',
        targetObjectId: 'obj_commande',
      ),
    ],
    businessRules: [
      BusinessRuleSpec(
        id: 'rule_1',
        code: 'RG-001',
        title: 'Plafond encours',
        description: 'Bloquer si plafond dépassé',
      ),
    ],
    uxSpec: UxForgeSpec(
      journeys: [
        UxJourneySpec(id: 'jrn_1', code: 'JRN-001', name: 'Valider commande'),
      ],
      navigation: UxNavigationSpec(
        routes: [
          UxRouteNode(id: 'route_cmd', path: '/commandes', title: 'Commandes'),
        ],
      ),
      screens: [
        UxScreenSpec(
          id: 'scr_1',
          code: 'SCR-001',
          name: 'Commandes',
          routeId: 'route_cmd',
        ),
      ],
    ),
    qaSpec: QaForgeSpec(
      fixtures: [
        QaFixtureSpec(
          id: 'fix_1',
          code: 'FIX-001',
          name: 'Commande nominale',
          businessObjectId: 'obj_commande',
        ),
      ],
      features: [
        GherkinFeatureSpec(
          id: 'feat_1',
          code: 'BDD-001',
          title: 'Validation commande',
        ),
      ],
      tddSuites: [
        TddTestSuiteSpec(
          id: 'tdd_1',
          code: 'TDD-001',
          name: 'Validation Commande',
          targetObjectId: 'obj_commande',
        ),
      ],
    ),
    costSpec: CostForgeSpec(
      wbsItems: [
        CostWbsItemSpec(
          id: 'wbs_1',
          code: 'WBS-001',
          title: 'Socle Commandes',
          profileId: CostProfileRate.defaults.first.id,
        ),
      ],
      runItems: [
        CostRunItemSpec(
          id: 'run_1',
          code: 'RUN-001',
          name: 'Cluster prod',
          unitCost: 180,
          quantity: 1,
        ),
      ],
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Catalogue d’actions rapides par étape', () {
    test('couvre toutes les étapes des 4 wizards avec IDs uniques et actions conditionnelles', () {
      final emptyProject = SpecForgeProject.fromIdea(
        idea: 'Application de gestion de commandes',
        name: 'OrderHub',
      );
      final populatedProject = _buildPopulatedProject();

      final allIds = <String>{};

      for (final stage in SpecForgeStage.values) {
        final emptyActions = buildSpecStageQuickActions(
          project: emptyProject,
          stage: stage,
          onComplementLexicon: () {},
          onSendPrompt: (_) {},
        );
        final fullActions = buildSpecStageQuickActions(
          project: populatedProject,
          stage: stage,
          onComplementLexicon: () {},
          onSendPrompt: (_) {},
        );
        expect(
          emptyActions,
          isNotEmpty,
          reason: 'Spec ${stage.name} vide doit proposer au moins 1 action',
        );
        expect(fullActions.length, greaterThanOrEqualTo(emptyActions.length));
        for (final a in fullActions) {
          expect(allIds.add(a.id), isTrue, reason: 'ID dupliqué : ${a.id}');
          expect(a.label.trim(), isNotEmpty);
          expect(a.tooltip.trim(), isNotEmpty);
        }
      }

      // Préservation des clés historiques du lexique.
      final lexActions = buildSpecStageQuickActions(
        project: populatedProject,
        stage: SpecForgeStage.lexicon,
        onComplementLexicon: () {},
        onSendPrompt: (_) {},
      );
      expect(
        lexActions.map((a) => a.actionKey),
        containsAll(<Key>[
          const ValueKey('spec-chat-lexicon-complement-action'),
          const ValueKey('spec-chat-lexicon-audit-action'),
        ]),
      );

      // Action rapide « Validation ADR » sur Cadrage et Cahier d’exigence.
      final sampleAdrCatalog = AdrCatalog(
        records: [
          ArchitectureDecisionRecord(
            id: 'adr_oidc',
            number: 1,
            title: 'Authentification OIDC centralisée',
            status: AdrStatus.accepted,
            scope: AdrScope.workspace,
            category: AdrCategory.security,
            decision: 'Toutes les applications utilisent OIDC via Keycloak.',
            enforcementRules: const ['Aucun stockage local de mot de passe'],
          ),
        ],
      );
      String? visionAdrPrompt;
      final visionActions = buildSpecStageQuickActions(
        project: populatedProject,
        stage: SpecForgeStage.vision,
        adrCatalog: sampleAdrCatalog,
        onComplementLexicon: () {},
        onSendPrompt: (p) => visionAdrPrompt = p,
      );
      final visionAdrAction = visionActions.firstWhere(
        (a) => a.id == 'spec-chat-vision-adr-validation-action',
      );
      expect(visionAdrAction.label, 'Validation ADR');
      expect(visionAdrAction.tooltip, contains('1 ADR accepté(s)'));
      visionAdrAction.onPressed();
      expect(visionAdrPrompt, isNotNull);
      expect(visionAdrPrompt, contains('inspect_adr'));
      expect(visionAdrPrompt, contains('specPatch.vision'));
      expect(visionAdrPrompt, contains('ADR-xxxx'));

      String? specsAdrPrompt;
      final specsActions = buildSpecStageQuickActions(
        project: populatedProject,
        stage: SpecForgeStage.specifications,
        adrCatalog: sampleAdrCatalog,
        onComplementLexicon: () {},
        onSendPrompt: (p) => specsAdrPrompt = p,
      );
      final specsAdrAction = specsActions.firstWhere(
        (a) => a.id == 'spec-chat-specifications-adr-validation-action',
      );
      expect(specsAdrAction.label, 'Validation ADR');
      expect(specsAdrAction.tooltip, contains('1 ADR accepté(s)'));
      specsAdrAction.onPressed();
      expect(specsAdrPrompt, isNotNull);
      expect(specsAdrPrompt, contains('inspect_adr'));
      expect(specsAdrPrompt, contains('specPatch.cahierDesCharges'));
      expect(specsAdrPrompt, contains('ENF-xxx'));

      // Action rapide de vérification anglais & Dictionnaire technique et domaine sur Objets métiers.
      final emptyObjActions = buildSpecStageQuickActions(
        project: emptyProject,
        stage: SpecForgeStage.businessObjects,
        onComplementLexicon: () {},
        onSendPrompt: (_) {},
      );
      expect(
        emptyObjActions.map((a) => a.id),
        isNot(contains('spec-chat-businessObjects-english-dictionary-action')),
      );
      String? triggeredPrompt;
      final populatedObjActions = buildSpecStageQuickActions(
        project: populatedProject,
        stage: SpecForgeStage.businessObjects,
        onComplementLexicon: () {},
        onSendPrompt: (p) => triggeredPrompt = p,
      );
      final englishDictAction = populatedObjActions.firstWhere(
        (a) => a.id == 'spec-chat-businessObjects-english-dictionary-action',
      );
      expect(englishDictAction.label, 'Vérifier anglais & dictionnaire');
      englishDictAction.onPressed();
      expect(triggeredPrompt, isNotNull);
      expect(triggeredPrompt, contains('anglais'));
      expect(triggeredPrompt, contains('Dictionnaire technique et domaine'));
      expect(triggeredPrompt, contains('Gouvernance Glossaire'));
      expect(triggeredPrompt, contains('run_coherence_audit'));

      for (final stage in UxForgeStage.values) {
        final emptyActions = buildUxStageQuickActions(
          project: emptyProject,
          stage: stage,
          onSendPrompt: (_) {},
        );
        final fullActions = buildUxStageQuickActions(
          project: populatedProject,
          stage: stage,
          onSendPrompt: (_) {},
        );
        expect(emptyActions, isNotEmpty);
        expect(fullActions.length, greaterThanOrEqualTo(emptyActions.length));
        for (final a in fullActions) {
          expect(allIds.add(a.id), isTrue, reason: 'ID dupliqué : ${a.id}');
        }
      }

      for (final stage in QaForgeStage.values) {
        final emptyActions = buildQaStageQuickActions(
          project: emptyProject,
          stage: stage,
          onSendPrompt: (_) {},
        );
        final fullActions = buildQaStageQuickActions(
          project: populatedProject,
          stage: stage,
          onSendPrompt: (_) {},
        );
        expect(emptyActions, isNotEmpty);
        expect(fullActions.length, greaterThanOrEqualTo(emptyActions.length));
        for (final a in fullActions) {
          expect(allIds.add(a.id), isTrue, reason: 'ID dupliqué : ${a.id}');
        }
      }

      for (final stage in CostForgeStage.values) {
        final emptyActions = buildCostStageQuickActions(
          project: emptyProject,
          stage: stage,
          onSendPrompt: (_) {},
        );
        final fullActions = buildCostStageQuickActions(
          project: populatedProject,
          stage: stage,
          onSendPrompt: (_) {},
        );
        expect(emptyActions, isNotEmpty);
        expect(fullActions.length, greaterThanOrEqualTo(emptyActions.length));
        for (final a in fullActions) {
          expect(allIds.add(a.id), isTrue, reason: 'ID dupliqué : ${a.id}');
        }
      }
    });
  });

  group('Intégration widget dans les 4 chats de wizard', () {
    Future<({SpecForgeController controller, _RecordingAiService ai})>
    createController({AdrCatalog? adrCatalog}) async {
      final store = _MemoryProjectStore();
      final project = _buildPopulatedProject();
      await store.saveProject(project);
      final ai = _RecordingAiService();
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(adrCatalog),
        aiService: ai,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      await controller.initialize();
      await controller.openProject(project.id);
      return (controller: controller, ai: ai);
    }

    testWidgets(
      'un clic sur une action rapide envoie le prompt dans Spec, UX, QA et Cost',
      (WidgetTester tester) async {
        final setup = await createController();
        final controller = setup.controller;
        final ai = setup.ai;
        addTearDown(controller.dispose);

        // 1. Spec Wizard (Objets métiers)
        await controller.goToStage(SpecForgeStage.businessObjects);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 520,
                height: 760,
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (_, _) => StageAiChatPane(controller: controller),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final specAuditChip = find.byKey(
          const ValueKey('spec-chat-businessObjects-audit-action'),
        );
        expect(specAuditChip, findsOneWidget);
        await tester.tap(specAuditChip);
        await tester.pumpAndSettle();
        expect(ai.prompts, hasLength(1));
        expect(ai.prompts.last, contains('200 attributs'));
        expect(
          controller.project!
              .stageStateFor(SpecForgeStage.businessObjects)
              .messages,
          isNotEmpty,
        );

        final specEnglishDictChip = find.byKey(
          const ValueKey('spec-chat-businessObjects-english-dictionary-action'),
        );
        expect(specEnglishDictChip, findsOneWidget);
        await tester.tap(specEnglishDictChip);
        await tester.pumpAndSettle();
        expect(ai.prompts, hasLength(2));
        expect(ai.prompts.last, contains('Dictionnaire technique et domaine'));
        expect(
          ai.prompts.last,
          contains('PRÉFÉRENCES DU MODÈLE D’OBJETS MÉTIERS'),
        );

        // 2. UX Wizard (Écrans)
        await controller.goToUxStage(UxForgeStage.screenBlueprints);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 520,
                height: 760,
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (_, _) => UxStageAiChatPane(controller: controller),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final uxAuditChip = find.byKey(
          const ValueKey('ux-chat-screenBlueprints-audit-action'),
        );
        expect(uxAuditChip, findsOneWidget);
        await tester.tap(uxAuditChip);
        await tester.pumpAndSettle();
        expect(ai.prompts, hasLength(3));
        expect(ai.prompts.last, contains('action primary'));

        // 3. QA Wizard (Gherkin)
        await controller.goToQaStage(QaForgeStage.gherkinFeatures);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 520,
                height: 760,
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (_, _) => QaStageAiChatPane(controller: controller),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final qaAuditChip = find.byKey(
          const ValueKey('qa-chat-gherkinFeatures-audit-action'),
        );
        expect(qaAuditChip, findsOneWidget);
        await tester.tap(qaAuditChip);
        await tester.pumpAndSettle();
        expect(ai.prompts, hasLength(4));
        expect(ai.prompts.last, contains('Gherkin'));

        // 4. Cost Wizard (Build WBS)
        await controller.goToCostStage(CostForgeStage.buildWbs);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 520,
                height: 760,
                child: CostStageAiChatPane(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final costAuditChip = find.byKey(
          const ValueKey('cost-chat-buildWbs-audit-action'),
        );
        expect(costAuditChip, findsOneWidget);
        await tester.tap(costAuditChip);
        await tester.pumpAndSettle();
        expect(ai.prompts, hasLength(5));
        expect(ai.prompts.last, contains('PERT'));
      },
    );

    testWidgets(
      'Validation ADR dans Cadrage et Cahier d’exigence injecte les ADR et applique les modifications',
      (WidgetTester tester) async {
        final adrCatalog = AdrCatalog(
          records: [
            ArchitectureDecisionRecord(
              id: 'adr_oidc',
              number: 1,
              title: 'SSO OIDC Keycloak obligatoire',
              status: AdrStatus.accepted,
              scope: AdrScope.workspace,
              category: AdrCategory.security,
              decision:
                  'Authentification fédérée OIDC obligatoire pour tous les accès.',
              enforcementRules: const [
                'Interdiction des comptes locaux avec mot de passe',
              ],
            ),
            ArchitectureDecisionRecord(
              id: 'adr_kafka',
              number: 2,
              title: 'Bus événements asynchrone',
              status: AdrStatus.proposed,
              scope: AdrScope.workspace,
              category: AdrCategory.integration,
              decision: 'Émission des événements domaine sur Kafka.',
            ),
          ],
        );
        final setup = await createController(adrCatalog: adrCatalog);
        final controller = setup.controller;
        final ai = setup.ai;
        addTearDown(controller.dispose);

        // 1. Cadrage (SpecForgeStage.vision)
        await controller.goToStage(SpecForgeStage.vision);
        expect(
          controller
              .inspectSpecStageAiContext(SpecForgeStage.vision)
              ?.preview
              .prompt,
          allOf(contains('ADR-0001'), contains('ADR-0002')),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 520,
                height: 760,
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (_, _) => StageAiChatPane(controller: controller),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        ai.nextSpecPatch = <String, Object?>{
          'vision': <String, Object?>{
            'constraints': <String>[
              'Authentification OIDC via Keycloak (ADR-0001)',
            ],
          },
        };
        final visionAdrChip = find.byKey(
          const ValueKey('spec-chat-vision-adr-validation-action'),
        );
        expect(visionAdrChip, findsOneWidget);
        await tester.tap(visionAdrChip);
        await tester.pumpAndSettle();
        expect(ai.prompts, hasLength(1));
        expect(
          ai.prompts.last,
          allOf(
            contains('ADR-0001'),
            contains('SSO OIDC Keycloak obligatoire'),
            contains('ADR-0002'),
            contains('validation ADR'),
          ),
        );
        expect(
          controller.project!.vision.constraints,
          contains('Authentification OIDC via Keycloak (ADR-0001)'),
        );

        // 2. Cahier d'exigence (SpecForgeStage.specifications)
        await controller.goToStage(SpecForgeStage.specifications);
        await tester.pumpAndSettle();
        expect(
          controller
              .inspectSpecStageAiContext(SpecForgeStage.specifications)
              ?.preview
              .prompt,
          allOf(contains('ADR-0001'), contains('ADR-0002')),
        );

        ai.nextSpecPatch = <String, Object?>{
          'cahierDesCharges': <String, Object?>{
            'nonFunctionalRequirements': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'enf_sec_oidc',
                'code': 'ENF-001',
                'category': 'security',
                'title': 'Authentification OIDC (ADR-0001)',
                'description':
                    'Connexion exclusivement via SSO OIDC Keycloak sans mot de passe local.',
                'targetMetric': '100 % des accès authentifiés OIDC',
              },
            ],
          },
        };
        final specsAdrChip = find.byKey(
          const ValueKey('spec-chat-specifications-adr-validation-action'),
        );
        expect(specsAdrChip, findsOneWidget);
        await tester.tap(specsAdrChip);
        await tester.pumpAndSettle();
        expect(ai.prompts, hasLength(2));
        expect(
          ai.prompts.last,
          allOf(
            contains('ADR-0001'),
            contains('SSO OIDC Keycloak obligatoire'),
            contains('validation ADR'),
          ),
        );
        expect(
          controller.project!.cahierDesCharges.nonFunctionalRequirements.map(
            (n) => n.title,
          ),
          contains('Authentification OIDC (ADR-0001)'),
        );
      },
    );

    testWidgets(
      'aucun dépassement RenderFlex à 280px avec toutes les actions rapides affichées',
      (WidgetTester tester) async {
        final setup = await createController();
        final controller = setup.controller;
        addTearDown(controller.dispose);

        await controller.goToStage(SpecForgeStage.businessObjects);
        await controller.goToUxStage(UxForgeStage.screenBlueprints);
        await controller.goToQaStage(QaForgeStage.gherkinFeatures);
        await controller.goToCostStage(CostForgeStage.buildWbs);

        final panes = <Widget>[
          StageAiChatPane(controller: controller),
          UxStageAiChatPane(controller: controller),
          QaStageAiChatPane(controller: controller),
          CostStageAiChatPane(controller: controller),
        ];

        for (final pane in panes) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(width: 280, height: 640, child: pane),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'SpecChatQuickActionsBar désactive les puces pendant sending et ne rend rien si vide',
      (WidgetTester tester) async {
        var tapped = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SpecChatQuickActionsBar(
                barKey: const ValueKey('test-bar'),
                sending: true,
                actions: [
                  SpecChatQuickAction(
                    id: 'test-action',
                    label: 'Vérifier doublons',
                    tooltip: 'Détecter les doublons',
                    icon: Icons.fact_check_outlined,
                    onPressed: () => tapped = true,
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('test-action')));
        await tester.pump();
        expect(tapped, isFalse);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SpecChatQuickActionsBar(
                barKey: ValueKey('empty-bar'),
                sending: false,
                actions: <SpecChatQuickAction>[],
              ),
            ),
          ),
        );
        expect(find.byKey(const ValueKey('empty-bar')), findsNothing);
      },
    );
  });
}
