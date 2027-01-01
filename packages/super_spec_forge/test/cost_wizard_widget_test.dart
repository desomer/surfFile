import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_cost_store'));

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
  _MemoryCompanyGlossaryStore() : super(Directory('memory_cost_store'));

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
  _MemoryDomainCatalogStore() : super(Directory('memory_cost_store'));

  DomainCatalog _catalog = DomainCatalog.empty;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_cost_store'));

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
  _MemorySpecProjectStore() : super(Directory('memory_cost_store'));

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
        wbsItemCount: p.costSpec.wbsItems.length,
        runItemCount: p.costSpec.runItems.length,
        currentCostStage: p.costSpec.currentStage,
      ),
  ];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _FakeCostAiService implements SpecAiService {
  final List<Map<String, Object?>> _queued = [];
  final List<String> _queuedRawText = [];
  int callCount = 0;
  String? lastPrompt;
  VibeAiSpeedMode? lastSpeedMode;
  String? lastSystemInstruction;
  bool? lastEnforceJson;

  void enqueue(Map<String, Object?> payload) => _queued.add(payload);

  void enqueueRawText(String text) => _queuedRawText.add(text);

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
    lastPrompt = prompt;
    lastSpeedMode = speedMode;
    lastSystemInstruction = systemInstructionOverride;
    lastEnforceJson = enforceJsonResponse;
    if (_queuedRawText.isNotEmpty) {
      final text = _queuedRawText.removeAt(0);
      yield GeminiStreamEvent(
        deltaText: text,
        accumulatedText: text,
        isDone: true,
        usedContextCache: false,
      );
      return;
    }
    final payload = _queued.isNotEmpty
        ? _queued.removeAt(0)
        : const <String, Object?>{
            'message': 'Chiffrage FinOps mis à jour.',
            'askUser': null,
            'costPatch': null,
            'specPatch': null,
            'stageReadyToAdvance': false,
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

SpecForgeProject _sampleProject() {
  return SpecForgeProject.fromIdea(
    idea: 'Plateforme B2B de gestion des flottes automobiles',
    name: 'FleetPulse',
    id: 'proj_fleetpulse',
  ).copyWith(
    cahierDesCharges: SpecCahierDesCharges(
      modules: const [SpecModule(id: 'mod_fleet', name: 'Gestion de flotte')],
      functionalRequirements: [
        FunctionalRequirement(
          id: 'ef_1',
          code: 'EF-001',
          title: 'Suivre le kilométrage des véhicules',
          moduleId: 'mod_fleet',
          priority: RequirementPriority.must,
        ),
        FunctionalRequirement(
          id: 'ef_2',
          code: 'EF-002',
          title: 'Alertes d’entretien préventif',
          moduleId: 'mod_fleet',
          priority: RequirementPriority.should,
        ),
      ],
    ),
    qaSpec: QaForgeSpec(currentStage: QaForgeStage.qaReviewExport),
  );
}

void main() {
  group('SpecLinksView & Wizard Estimation de coût IT', () {
    testWidgets(
      'affiche la carte Estimation de coût IT après le Wizard BDD, ouvre la Grille TJM d’entreprise et déroule les 4 étapes du Wizard Coûts',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final store = _MemorySpecProjectStore()..seedProject(_sampleProject());
        final ai = _FakeCostAiService()
          ..enqueue(<String, Object?>{
            'message': 'J’ai ajouté un lot sécurité SSO.',
            'askUser': null,
            'costPatch': <String, Object?>{
              'wbsItems': <Map<String, Object?>>[
                {
                  'id': 'wbs_ai_sso',
                  'code': 'WBS-050',
                  'title': 'Authentification SSO OIDC',
                  'discipline': 'devSecOps',
                  'priority': 'must',
                  'days': 5.0,
                },
              ],
            },
            'specPatch': null,
            'stageSummary': 'WBS enrichi.',
            'stageReadyToAdvance': true,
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

        // Vérifie la présence dans le menu Spec et l'ordre après le Wizard BDD
        final qaCard = find.byKey(const ValueKey('spec-link-qa_wizard'));
        final costCard = find.byKey(
          const ValueKey('spec-link-cost_wizard'),
        );
        final rateCard = find.byKey(
          const ValueKey('spec-link-enterprise_rates'),
        );
        expect(qaCard, findsOneWidget);
        expect(costCard, findsOneWidget);
        expect(rateCard, findsOneWidget);

        final qaPos = tester.getTopLeft(qaCard);
        final costPos = tester.getTopLeft(costCard);
        expect(
          costPos.dy > qaPos.dy ||
              (costPos.dy == qaPos.dy && costPos.dx > qaPos.dx),
          isTrue,
        );

        // Ouvre la Grille TJM d'entreprise et applique au projet
        await tester.tap(rateCard);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('enterprise-rate-card-view')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('enterprise-tab-ratios-ai')));
        await tester.pumpAndSettle();
        final enterpriseSlider = find.byKey(
          const ValueKey('enterprise-ai-backend-slider'),
        );
        expect(tester.widget<Slider>(enterpriseSlider).max, 90);
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();

        // Le Wizard BDD (étape 4) se clôture et se rouvre sur place.
        await tester.tap(qaCard);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-continue-to-cost-wizard-btn')),
          findsNothing,
        );
        final closeStage = find.byKey(
          const ValueKey('qa-review-close-stage-btn'),
        );
        SpecStageStatus status() => controller.project!.qaSpec
            .stageStateFor(QaForgeStage.qaReviewExport)
            .status;
        if (status() == SpecStageStatus.validated) {
          await tester.tap(closeStage);
          await tester.pumpAndSettle();
        }
        expect(find.text('Clôturer l’étape'), findsOneWidget);
        await tester.tap(closeStage);
        await tester.pumpAndSettle();
        expect(status(), SpecStageStatus.validated);
        expect(find.text('Étape clôturée'), findsOneWidget);
        await tester.tap(closeStage);
        await tester.pumpAndSettle();
        expect(status(), SpecStageStatus.inProgress);

        // L'estimation des coûts s'ouvre depuis sa propre carte.
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(costCard);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-cost-wizard-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cost-wizard-stepper')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cost-assumptions-editor-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            ValueKey('cost-help-btn-${CostForgeStage.rateCardAssumptions.name}'),
          ),
          findsOneWidget,
        );

        // Ouvre l'aide sur l'étape 1 puis bascule sur la vue d'ensemble
        await tester.tap(
          find.byKey(
            ValueKey('cost-help-btn-${CostForgeStage.rateCardAssumptions.name}'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-calculation-help-dialog')),
          findsOneWidget,
        );
        expect(find.textContaining('Cible utilisateurs'), findsWidgets);
        await tester.tap(
          find.byKey(const ValueKey('cost-help-overview-link-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Pré-chiffrer depuis la Spec'),
          findsWidgets,
        );
        await tester.tap(find.byKey(const ValueKey('cost-help-close-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-calculation-help-dialog')),
          findsNothing,
        );

        final backendGainSlider = find
            .descendant(
              of: find.byKey(const ValueKey('cost-assumptions-editor-view')),
              matching: find.byType(Slider),
            )
            .first;
        await tester.ensureVisible(backendGainSlider);
        await tester.pumpAndSettle();
        await tester.tapAt(
          tester.getRect(backendGainSlider).centerRight - const Offset(2, 0),
        );
        await tester.pumpAndSettle();
        expect(controller.project!.costSpec.aiProductivity.backendGainPct, 90);

        // Modifie l'abaque T-shirt M directement depuis l'étape 1
        final tshirtMChip = find.byKey(
          const ValueKey('cost-tshirt-preset-chip-m'),
        );
        await tester.ensureVisible(tshirtMChip);
        await tester.pumpAndSettle();
        await tester.tap(tshirtMChip);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-tshirt-preset-dialog-m')),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('cost-tshirt-dialog-o')),
          '2',
        );
        await tester.enterText(
          find.byKey(const ValueKey('cost-tshirt-dialog-m')),
          '4',
        );
        await tester.enterText(
          find.byKey(const ValueKey('cost-tshirt-dialog-p')),
          '6',
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('cost-tshirt-dialog-save-btn')),
        );
        await tester.pumpAndSettle();
        final updatedM = controller.project!.costSpec.presetFor(
          CostTShirtSize.m,
        );
        expect(updatedM.optimisticDays, 2.0);
        expect(updatedM.mostLikelyDays, 4.0);
        expect(updatedM.pessimisticDays, 6.0);
        expect(find.textContaining('M : 2.0/4.0/6.0 j/h'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('cost-tshirt-preset-chip-xxl')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cost-tshirt-preset-chip-xxxl')),
          findsOneWidget,
        );

        // Étape 2 : Build WBS + pré-chiffrage automatique depuis la Spec
        await tester.tap(
          find.byKey(ValueKey('cost-step-${CostForgeStage.buildWbs.name}')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-wbs-editor-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('cost-help-btn-${CostForgeStage.buildWbs.name}')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(ValueKey('cost-help-btn-${CostForgeStage.buildWbs.name}')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-calculation-help-dialog')),
          findsOneWidget,
        );
        expect(find.textContaining('E = (O + 4M + P) / 6'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('cost-help-close-btn')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('cost-seed-wbs-btn')));
        await tester.pumpAndSettle();
        expect(controller.project!.costSpec.wbsItems.length, greaterThanOrEqualTo(2));

        // Envoi d'un prompt FinOps via le contrôleur et vérification du patch IA
        await controller.sendCostUserMessage('Ajoute le lot SSO');
        await tester.pumpAndSettle();
        expect(ai.callCount, 1);
        final wbsSso = controller.project!.costSpec.findWbsItem('WBS-050');
        expect(wbsSso, isNotNull);

        // Vérifie la sélection rapide 2XL et 3XL directement sur la carte WBS
        final chip2xl = find.byKey(
          ValueKey('cost-wbs-tshirt-${wbsSso!.id}-xxl'),
        );
        final chip3xl = find.byKey(
          ValueKey('cost-wbs-tshirt-${wbsSso.id}-xxxl'),
        );
        final wbsScrollable = find.descendant(
          of: find.byKey(const ValueKey('cost-wbs-editor-view')),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          chip2xl,
          200,
          scrollable: wbsScrollable.first,
        );
        await tester.pumpAndSettle();
        expect(chip2xl, findsOneWidget);
        expect(chip3xl, findsOneWidget);
        await tester.tap(chip2xl);
        await tester.pumpAndSettle();
        expect(
          controller.project!.costSpec.findWbsItem('WBS-050')!.tshirtSize,
          CostTShirtSize.xxl,
        );
        await tester.tap(chip3xl);
        await tester.pumpAndSettle();
        expect(
          controller.project!.costSpec.findWbsItem('WBS-050')!.tshirtSize,
          CostTShirtSize.xxxl,
        );
        // Remonte en haut de la vue pour les vérifications suivantes de la barre de filtres
        tester.state<ScrollableState>(wbsScrollable.first).position.jumpTo(0);
        await tester.pumpAndSettle();

        // Vérifie que le filtre de discipline recalcule les métriques KPI Build
        final specBeforeFilter = controller.project!.costSpec;
        final fullSummary = CostCalculator.computeLot(
          specBeforeFilter,
          scope: CostScopeFilter.fullTarget,
        );
        final backendSummary = CostCalculator.computeLot(
          specBeforeFilter,
          scope: CostScopeFilter.fullTarget,
          discipline: CostDiscipline.backend,
        );
        expect(backendSummary.itemCount, lessThan(fullSummary.itemCount));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('cost-wbs-kpi-direct')),
            matching: find.textContaining('${fullSummary.itemCount} lots'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('cost-discipline-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Backend'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('cost-discipline-dropdown')));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('cost-wbs-kpi-direct')),
            matching: find.textContaining(
              '${backendSummary.itemCount} ${backendSummary.itemCount <= 1 ? 'lot' : 'lots'}',
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('cost-wbs-kpi-total')),
            matching: find.textContaining(CostDiscipline.backend.shortLabel),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('cost-wbs-kpi-budget')),
            matching: find.textContaining(
              CostCalculator.formatAmount(
                backendSummary.effectiveTotalCost,
                specBeforeFilter.currency,
              ),
            ),
          ),
          findsOneWidget,
        );

        // Étape 3 : Run OPEX
        await tester.tap(
          find.byKey(ValueKey('cost-step-${CostForgeStage.runOpex.name}')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-run-editor-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('cost-help-btn-${CostForgeStage.runOpex.name}')),
          findsOneWidget,
        );

        // Étape 4 : Synthèse TCO, Risques & Export
        await tester.tap(
          find.byKey(
            ValueKey('cost-step-${CostForgeStage.tcoReviewExport.name}'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-tco-review-export-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            ValueKey('cost-help-btn-${CostForgeStage.tcoReviewExport.name}'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('TCO 3 ans'), findsOneWidget);
      },
    );

    testWidgets(
      'bascule Tout le projet ↔ FEAT en multi-features et consolide les chiffrages FEAT en dédupliquant les objets mutualisés',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final now = DateTime.utc(2026, 6, 15);
        final multiProject = SpecForgeProject(
          id: 'proj_multi_ui',
          name: 'Plateforme TPE/PME',
          initialIdea: 'Plateforme RH multi-features',
          createdAt: now,
          updatedAt: now,
          initiatives: [
            SpecInitiative(
              id: 'init_01',
              code: 'INIT-01',
              name: 'Socle TPE',
              features: [
                SpecFeatureSpec(
                  id: 'feat_01',
                  code: 'FEAT-01',
                  name: 'Simulation RH',
                  businessObjects: [
                    BusinessObjectSpec(
                      id: 'obj_ent_1',
                      name: 'Entreprise',
                      technicalName: 'Entreprise',
                    ),
                  ],
                  costSpec: CostForgeSpec(
                    currentStage: CostForgeStage.buildWbs,
                    wbsItems: [
                      CostWbsItemSpec(
                        id: 'wbs_f1_ent',
                        code: 'WBS-001',
                        title: 'Modèle Entreprise (F1)',
                        discipline: CostDiscipline.dataModel,
                        priority: RequirementPriority.must,
                        optimisticDays: 2.0,
                        mostLikelyDays: 3.0,
                        pessimisticDays: 5.0,
                        businessObjectIds: const ['obj_ent_1'],
                      ),
                    ],
                  ),
                ),
                SpecFeatureSpec(
                  id: 'feat_02',
                  code: 'FEAT-02',
                  name: 'Compte Entreprise',
                  businessObjects: [
                    BusinessObjectSpec(
                      id: 'obj_ent_2',
                      name: 'Entreprise',
                      technicalName: 'Entreprise',
                    ),
                    BusinessObjectSpec(
                      id: 'obj_sal',
                      name: 'Salarié',
                      technicalName: 'Salarie',
                    ),
                  ],
                  costSpec: CostForgeSpec(
                    currentStage: CostForgeStage.buildWbs,
                    wbsItems: [
                      CostWbsItemSpec(
                        id: 'wbs_f2_ent',
                        code: 'WBS-001',
                        title: 'Modèle Entreprise (F2)',
                        discipline: CostDiscipline.dataModel,
                        priority: RequirementPriority.must,
                        optimisticDays: 3.0,
                        mostLikelyDays: 4.0,
                        pessimisticDays: 6.0,
                        businessObjectIds: const ['obj_ent_2'],
                      ),
                      CostWbsItemSpec(
                        id: 'wbs_f2_sal',
                        code: 'WBS-002',
                        title: 'Modèle Salarié',
                        discipline: CostDiscipline.dataModel,
                        priority: RequirementPriority.must,
                        optimisticDays: 1.0,
                        mostLikelyDays: 2.0,
                        pessimisticDays: 4.0,
                        businessObjectIds: const ['obj_sal'],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          activeFeatureId: 'feat_02',
        );

        final store = _MemorySpecProjectStore()..seedProject(multiProject);
        final controller = SpecForgeController(
          store: store,
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          aiService: _FakeCostAiService(),
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize();

        await tester.pumpWidget(SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller));
        await tester.pumpAndSettle();

        // Ouvre le Wizard Coûts IT : portée par défaut = Tout le projet en multi-FEAT
        await tester.tap(find.byKey(const ValueKey('spec-link-cost_wizard')));
        await tester.pumpAndSettle();
        expect(
          controller.effectiveCostScopeMode,
          CostWorkspaceScopeMode.wholeProject,
        );
        expect(
          find.byKey(const ValueKey('cost-scope-mode-selector')),
          findsOneWidget,
        );

        // Aller sur l'étape Build (WBS) et vérifier la bannière de mutualisation
        await tester.tap(
          find.byKey(ValueKey('cost-step-${CostForgeStage.buildWbs.name}')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-mutualization-banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cost-consolidate-from-features-btn')),
          findsOneWidget,
        );

        // Consolide depuis les FEAT : 3 lots bruts -> 2 lots dédupliqués (Entreprise mutualisé 1 fois + Salarié)
        await tester.tap(
          find.byKey(const ValueKey('cost-consolidate-from-features-btn')),
        );
        await tester.pumpAndSettle();
        expect(controller.project!.projectCostSpec.wbsItems, hasLength(2));
        expect(
          controller.project!.projectCostSpec.wbsItems.any(
            (w) => w.isSharedCore && w.featureIds.length == 2,
          ),
          isTrue,
        );
        await tester.scrollUntilVisible(
          find.text('Socle mutualisé'),
          250,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('cost-wbs-editor-view')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Socle mutualisé'), findsOneWidget);

        // Ouvre le dialogue de détail & traçabilité sur le lot mutualisé
        final sharedLotId = controller.project!.projectCostSpec.wbsItems
            .firstWhere((w) => w.isSharedCore)
            .id;
        final detailBtn = find.byKey(
          ValueKey('cost-wbs-detail-btn-$sharedLotId'),
        );
        await tester.ensureVisible(detailBtn);
        await tester.pumpAndSettle();
        expect(detailBtn, findsOneWidget);
        await tester.tap(detailBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('cost-wbs-detail-dialog-$sharedLotId')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Décomposition du calcul (PERT, Gain IA & TJM)'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cost-wbs-detail-complexity-axes')),
          findsOneWidget,
        );
        expect(find.text('Event Storming'), findsOneWidget);
        expect(find.text('Règles de gestion (RG)'), findsOneWidget);
        expect(find.text('Difficulté Example Mapping'), findsOneWidget);
        expect(find.text('Tests BDD (Gherkin)'), findsOneWidget);
        expect(find.text('Tests TDD (Unitaires)'), findsOneWidget);
        expect(find.textContaining('Entreprise'), findsWidgets);
        await tester.tap(
          find.byKey(const ValueKey('cost-wbs-detail-close-btn')),
        );
        await tester.pumpAndSettle();

        // Vérifier l'onglet TCO & Ventilation par Socle/Features
        await tester.tap(
          find.byKey(
            ValueKey('cost-step-${CostForgeStage.tcoReviewExport.name}'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cost-tco-feature-allocation-card')),
          findsOneWidget,
        );

        // Basculer sur la FEAT en cours via le sélecteur : retrouve les 2 lots propres à FEAT-02
        await tester.tap(
          find.byKey(const ValueKey('cost-scope-mode-active-feature-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          controller.effectiveCostScopeMode,
          CostWorkspaceScopeMode.activeFeature,
        );
        await tester.scrollUntilVisible(
          find.textContaining('Modèle Salarié'),
          250,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('cost-wbs-editor-view')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.textContaining('Modèle Salarié'), findsOneWidget);
      },
    );
  });

  group('WbsComplexityAxes — calcul basé sur les dépendances du WBS', () {
    SpecForgeProject buildRichMultiFeatureProject({
      bool withRequirementCrossLinks = true,
    }) {
      final now = DateTime.utc(2026, 6, 15);
      return SpecForgeProject(
        id: 'proj_deps_axes',
        name: 'Plateforme Paiement',
        initialIdea: 'Plateforme B2B paiement et facturation',
        createdAt: now,
        updatedAt: now,
        initiatives: [
          SpecInitiative(
            id: 'init_01',
            code: 'INIT-01',
            name: 'Socle Commercial',
            features: [
              // FEAT-01 : bruit hors périmètre pour vérifier qu'on ne somme pas tout le projet
              SpecFeatureSpec(
                id: 'feat_01',
                code: 'FEAT-01',
                name: 'Catalogue & Offres',
                cahierDesCharges: SpecCahierDesCharges(
                  functionalRequirements: [
                    FunctionalRequirement(
                      id: 'exf_001',
                      code: 'EXF-001',
                      title: 'Publier un catalogue d’offres',
                    ),
                  ],
                  nonFunctionalRequirements: const [
                    NonFunctionalRequirement(
                      id: 'enf_cat_01',
                      code: 'ENF-001',
                      category: NonFunctionalCategory.performance,
                      title: 'Latence catalogue < 200ms',
                    ),
                  ],
                ),
                businessObjects: [
                  BusinessObjectSpec(
                    id: 'obj_offre',
                    name: 'Offre',
                    technicalName: 'Offre',
                  ),
                ],
                businessRules: [
                  BusinessRuleSpec(
                    id: 'rg_cat_1',
                    code: 'RG-001',
                    title: 'Offre publiée obligatoire',
                    targetObjectIds: const ['obj_offre'],
                  ),
                ],
                eventStorming: EventStormingSpec(
                  documents: [
                    EventStormDocument(
                      id: 'es_cat',
                      meta: const EventStormMeta(
                        domain: 'Catalogue',
                        boundedContext: 'Catalogue',
                        date: '2026-06-15',
                      ),
                      catalog: EventStormCatalog(
                        aggregates: const [
                          EventStormCatalogItem(
                            id: 'AGG-OFFRE',
                            name: 'Offre',
                          ),
                        ],
                        externalSystems: const [
                          EventStormCatalogItem(id: 'EXT-PIM', name: 'PIM'),
                        ],
                      ),
                      flow: [
                        EventStormStep(
                          step: 1,
                          command: EventStormCommand(name: 'Publier offre'),
                          aggregate: 'AGG-OFFRE',
                          externalSystem: 'EXT-PIM',
                          domainEvent: EventStormDomainEvent(
                            id: 'EVT-01',
                            name: 'Offre publiée',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // FEAT-09 : Paiement (ciblé par WBS-013) + Facturation (hors dépendances WBS-013)
              SpecFeatureSpec(
                id: 'feat_09',
                code: 'FEAT-09',
                name: 'Paiement & Facturation',
                cahierDesCharges: SpecCahierDesCharges(
                  modules: const [
                    SpecModule(
                      id: 'mod_pay',
                      name: 'Offres, Commandes, Paiement & Facturation',
                    ),
                  ],
                  functionalRequirements: [
                    FunctionalRequirement(
                      id: 'exf_001',
                      code: 'EXF-001',
                      title: 'Refuser paiement entreprise non vérifiée',
                      moduleId: 'mod_pay',
                    ),
                    FunctionalRequirement(
                      id: 'exf_002',
                      code: 'EXF-002',
                      title: 'Suspendre versements après rejet SEPA',
                      moduleId: 'mod_pay',
                    ),
                    FunctionalRequirement(
                      id: 'exf_003',
                      code: 'EXF-003',
                      title: 'Générer une facture PDF mensuelle',
                      moduleId: 'mod_pay',
                    ),
                  ],
                  nonFunctionalRequirements: const [
                    NonFunctionalRequirement(
                      id: 'enf_pay_01',
                      code: 'ENF-001',
                      category: NonFunctionalCategory.security,
                      title: 'Conformité PCI-DSS paiement',
                    ),
                  ],
                ),
                businessObjects: [
                  BusinessObjectSpec(
                    id: 'obj_paiement',
                    name: 'Paiement',
                    technicalName: 'Paiement',
                  ),
                  BusinessObjectSpec(
                    id: 'obj_facture',
                    name: 'Facture',
                    technicalName: 'Facture',
                  ),
                ],
                businessRules: [
                  BusinessRuleSpec(
                    id: 'rg_pay_01',
                    code: 'RG-001',
                    title: 'Interdire paiement sans vérification KYB',
                    category: BusinessRuleCategory.validation,
                    priority: BusinessRulePriority.critical,
                    targetObjectIds: const ['obj_paiement'],
                  ),
                  BusinessRuleSpec(
                    id: 'rg_fac_01',
                    code: 'RG-002',
                    title: 'Numérotation séquentielle des factures',
                    category: BusinessRuleCategory.calculation,
                    targetObjectIds: const ['obj_facture'],
                  ),
                ],
                exampleMappings: [
                  ExampleMapStory(
                    id: 'em_pay',
                    code: 'EM-001',
                    title: 'Encaissement et rejet SEPA',
                    targetObjectId: 'obj_paiement',
                    requirementIds: withRequirementCrossLinks
                        ? const ['EXF-001', 'EXF-002']
                        : const <String>[],
                    rules: [
                      ExampleMapRule(
                        id: 'emr_pay_1',
                        title: 'Rejet si KYB incomplet',
                        linkedRuleId: 'rg_pay_01',
                        targetObjectIds: const ['obj_paiement'],
                        examples: [
                          ExampleMapExample(
                            id: 'ex_1',
                            title: 'Entreprise vérifiée acceptée',
                            kind: ExampleMapExampleKind.nominal,
                          ),
                          ExampleMapExample(
                            id: 'ex_2',
                            title: 'Entreprise non vérifiée refusée',
                            kind: ExampleMapExampleKind.error,
                          ),
                        ],
                      ),
                    ],
                  ),
                  ExampleMapStory(
                    id: 'em_fac',
                    code: 'EM-002',
                    title: 'Édition de facture',
                    targetObjectId: 'obj_facture',
                    requirementIds: withRequirementCrossLinks
                        ? const ['EXF-003']
                        : const <String>[],
                    rules: [
                      ExampleMapRule(
                        id: 'emr_fac_1',
                        title: 'Numérotation continue',
                        linkedRuleId: 'rg_fac_01',
                        targetObjectIds: const ['obj_facture'],
                        examples: [
                          ExampleMapExample(
                            id: 'ex_3',
                            title: 'Facture suivante incrémentée',
                            kind: ExampleMapExampleKind.nominal,
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
                eventStorming: EventStormingSpec(
                  documents: [
                    EventStormDocument(
                      id: 'es_pay',
                      meta: const EventStormMeta(
                        domain: 'Paiement',
                        boundedContext: 'Paiement & Facturation',
                        date: '2026-06-15',
                      ),
                      catalog: EventStormCatalog(
                        aggregates: const [
                          EventStormCatalogItem(
                            id: 'AGG-PAIEMENT',
                            name: 'Paiement',
                          ),
                          EventStormCatalogItem(
                            id: 'AGG-FACTURE',
                            name: 'Facture',
                          ),
                        ],
                        externalSystems: const [
                          EventStormCatalogItem(id: 'EXT-PSP', name: 'Stripe'),
                          EventStormCatalogItem(id: 'EXT-ERP', name: 'ERP'),
                        ],
                      ),
                      flow: [
                        EventStormStep(
                          step: 1,
                          command: EventStormCommand(name: 'Initier paiement'),
                          aggregate: 'AGG-PAIEMENT',
                          externalSystem: 'EXT-PSP',
                          domainEvent: EventStormDomainEvent(
                            id: 'EVT-01',
                            name: 'Paiement initié',
                          ),
                        ),
                        EventStormStep(
                          step: 2,
                          command: EventStormCommand(name: 'Émettre facture'),
                          aggregate: 'AGG-FACTURE',
                          externalSystem: 'EXT-ERP',
                          domainEvent: EventStormDomainEvent(
                            id: 'EVT-02',
                            name: 'Facture émise',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                uxSpec: UxForgeSpec(
                  screens: [
                    UxScreenSpec(
                      id: 'scr_pay',
                      code: 'SCR-001',
                      name: 'Paiement commande',
                      requirementIds: withRequirementCrossLinks
                          ? const ['EXF-001']
                          : const <String>[],
                      primaryObjectId: 'obj_paiement',
                    ),
                    UxScreenSpec(
                      id: 'scr_fac',
                      code: 'SCR-002',
                      name: 'Liste des factures',
                      requirementIds: withRequirementCrossLinks
                          ? const ['EXF-003']
                          : const <String>[],
                      primaryObjectId: 'obj_facture',
                    ),
                  ],
                ),
                qaSpec: QaForgeSpec(
                  fixtures: [
                    QaFixtureSpec(
                      id: 'fix_pay',
                      code: 'FIX-001',
                      name: 'Paiement SEPA rejeté',
                      businessObjectId: 'obj_paiement',
                    ),
                    QaFixtureSpec(
                      id: 'fix_fac',
                      code: 'FIX-002',
                      name: 'Facture mensuelle',
                      businessObjectId: 'obj_facture',
                    ),
                  ],
                  features: [
                    GherkinFeatureSpec(
                      id: 'bdd_pay',
                      code: 'BDD-001',
                      title: 'Contrôle paiement',
                      scenarios: [
                        GherkinScenarioSpec(
                          id: 'scn_pay',
                          code: 'SCN-001',
                          title: 'Refus paiement sans KYB',
                          requirementIds: withRequirementCrossLinks
                              ? const ['EXF-001']
                              : const <String>[],
                          businessRuleIds: const ['rg_pay_01'],
                          fixtureIds: const ['fix_pay'],
                        ),
                        GherkinScenarioSpec(
                          id: 'scn_fac',
                          code: 'SCN-002',
                          title: 'Génération facture PDF',
                          requirementIds: withRequirementCrossLinks
                              ? const ['EXF-003']
                              : const <String>[],
                          businessRuleIds: const ['rg_fac_01'],
                          fixtureIds: const ['fix_fac'],
                        ),
                      ],
                    ),
                  ],
                  tddSuites: [
                    TddTestSuiteSpec(
                      id: 'tdd_pay',
                      code: 'TDD-001',
                      name: 'Validation Paiement',
                      targetObjectId: 'obj_paiement',
                      cases: [
                        TddTestCaseSpec(
                          id: 'tc_pay_1',
                          code: 'TC-001',
                          title: 'Rejette si KYB absent',
                          requirementIds: withRequirementCrossLinks
                              ? const ['EXF-001']
                              : const <String>[],
                          businessRuleIds: const ['rg_pay_01'],
                        ),
                      ],
                    ),
                    TddTestSuiteSpec(
                      id: 'tdd_fac',
                      code: 'TDD-002',
                      name: 'Calcul Facture',
                      layer: TddTargetLayer.calculationFormula,
                      targetObjectId: 'obj_facture',
                      cases: [
                        TddTestCaseSpec(
                          id: 'tc_fac_1',
                          code: 'TC-002',
                          title: 'Incrémente numéro facture',
                          requirementIds: withRequirementCrossLinks
                              ? const ['EXF-003']
                              : const <String>[],
                          businessRuleIds: const ['rg_fac_01'],
                        ),
                      ],
                    ),
                  ],
                ),
                impactAnalysis: ImpactAnalysisSpec(
                  findings: [
                    ImpactFindingSpec(
                      id: 'imp_pay',
                      targetKind: ImpactTargetKind.service,
                      targetName: 'PSP Stripe',
                      linkedRequirementIds: withRequirementCrossLinks
                          ? const ['EXF-002']
                          : const <String>[],
                    ),
                    ImpactFindingSpec(
                      id: 'imp_fac',
                      targetKind: ImpactTargetKind.service,
                      targetName: 'ERP Comptable',
                      linkedRequirementIds: withRequirementCrossLinks
                          ? const ['EXF-003']
                          : const <String>[],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        activeFeatureId: 'feat_09',
      );
    }

    test(
      'filtre les 8 axes sur le graphe de dépendances du WBS même lorsque featureIds est vide',
      () {
        final rawProject = buildRichMultiFeatureProject();
        final projection = CostProjectAggregator
            .buildWholeProjectProjectionWithReport(rawProject);

        // Lot IA similaire au cas réel WBS-013 : featureIds vide, mais 2 EXF liées sur FEAT-09
        final wbsItem = CostWbsItemSpec(
          id: 'wbs_013',
          code: 'WBS-013',
          title: 'Backend FEAT-09 — Paiement & rejets',
          moduleId: 'mod_pay',
          requirementIds: const ['FEAT-09:EXF-001', 'FEAT-09:EXF-002'],
          origin: 'ai',
        );

        final axes = WbsComplexityAxes.computeForItem(
          item: wbsItem,
          effectiveProject: projection.projectedProject,
          rawProject: rawProject,
          isWholeProject: true,
          mutualizationReport: projection.report,
        );

        expect(axes.isDependencyScoped, isTrue);
        expect(axes.scopeLabel, '2 dépendances WBS · FEAT-09');
        expect(axes.esDocs, 1);
        expect(axes.esSteps, 1); // Uniquement étape Paiement, pas Facture ni Offre
        expect(axes.externalSystemCount, 1); // Uniquement Stripe, pas ERP ni PIM
        expect(axes.rgCount, 1); // Uniquement RG-001 Paiement
        expect(axes.emStories, 1);
        expect(axes.emExamples, 2);
        expect(axes.objectCount, 1); // Uniquement Paiement
        expect(axes.uxScreenCount, 1); // Uniquement SCR-001
        expect(axes.bddFeatures, 1);
        expect(axes.bddScenarios, 1); // Uniquement SCN-001
        expect(axes.tddSuites, 1);
        expect(axes.tddCases, 1); // Uniquement TC-001
        expect(axes.impactFindings, 1); // Uniquement PSP Stripe
        expect(axes.enfCount, 0); // Aucune ENF rattachée directement à ce lot
      },
    );

    test(
      'isole uniquement les dépendances d’un lot Data lié à un objet métier précis',
      () {
        final rawProject = buildRichMultiFeatureProject();
        final projection = CostProjectAggregator
            .buildWholeProjectProjectionWithReport(rawProject);

        final dataLot = CostWbsItemSpec(
          id: 'wbs_fac_data',
          code: 'WBS-020',
          title: 'Modèle Facture',
          discipline: CostDiscipline.dataModel,
          businessObjectIds: const ['obj_facture'],
        );

        final axes = WbsComplexityAxes.computeForItem(
          item: dataLot,
          effectiveProject: projection.projectedProject,
          rawProject: rawProject,
          isWholeProject: true,
          mutualizationReport: projection.report,
        );

        expect(axes.isDependencyScoped, isTrue);
        expect(axes.scopeLabel, '1 dépendance WBS · FEAT-09');
        expect(axes.objectCount, 1);
        expect(axes.rgCount, 1);
        expect(axes.esSteps, 1);
        expect(axes.externalSystemCount, 1); // ERP uniquement
        expect(axes.emStories, 1);
        expect(axes.emExamples, 1);
        expect(axes.uxScreenCount, 1);
        expect(axes.bddScenarios, 1);
        expect(axes.tddSuites, 1);
        expect(axes.tddCases, 1);
      },
    );

    test(
      'replie sur la feature inférée (et non tout le projet) quand les ateliers ne portent aucun lien requirementIds',
      () {
        final rawProject = buildRichMultiFeatureProject(
          withRequirementCrossLinks: false,
        );
        final projection = CostProjectAggregator
            .buildWholeProjectProjectionWithReport(rawProject);

        final wbsItem = CostWbsItemSpec(
          id: 'wbs_legacy',
          code: 'WBS-030',
          title: 'Backend FEAT-09 sans liens croisés',
          requirementIds: const ['FEAT-09:EXF-001'],
        );

        final axes = WbsComplexityAxes.computeForItem(
          item: wbsItem,
          effectiveProject: projection.projectedProject,
          rawProject: rawProject,
          isWholeProject: true,
          mutualizationReport: projection.report,
        );

        // Pas de repli sur « Tout le projet (2 FEAT) » : périmètre restreint à FEAT-09
        expect(axes.isDependencyScoped, isFalse);
        expect(axes.scopeLabel, 'FEAT-09');
        expect(axes.objectCount, 2); // Paiement + Facture de FEAT-09 (sans Offre de FEAT-01)
        expect(axes.esSteps, 2); // 2 étapes de FEAT-09 (sans l'étape de FEAT-01)
        expect(axes.rgCount, 2);
      },
    );

    test(
      'conserve le périmètre global pour un lot transverse sans dépendance ni feature',
      () {
        final rawProject = buildRichMultiFeatureProject();
        final projection = CostProjectAggregator
            .buildWholeProjectProjectionWithReport(rawProject);

        final transverseLot = CostWbsItemSpec(
          id: 'wbs_ci',
          code: 'WBS-099',
          title: 'Socle CI/CD & Observabilité',
          discipline: CostDiscipline.devSecOps,
        );

        final axes = WbsComplexityAxes.computeForItem(
          item: transverseLot,
          effectiveProject: projection.projectedProject,
          rawProject: rawProject,
          isWholeProject: true,
          mutualizationReport: projection.report,
        );

        expect(axes.isDependencyScoped, isFalse);
        expect(axes.scopeLabel, 'Tout le projet (2 FEAT)');
        expect(axes.objectCount, 3); // Offre + Paiement + Facture
        expect(axes.esSteps, 3);
      },
    );

    testWidgets(
      'CostWbsDetailDialog affiche le périmètre et les compteurs calculés depuis les dépendances du WBS',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final rawProject = buildRichMultiFeatureProject();
        final projection = CostProjectAggregator
            .buildWholeProjectProjectionWithReport(rawProject);
        final wbsItem = CostWbsItemSpec(
          id: 'wbs_013',
          code: 'WBS-013',
          title: 'Backend FEAT-09 — Paiement & rejets',
          moduleId: 'mod_pay',
          requirementIds: const ['FEAT-09:EXF-001', 'FEAT-09:EXF-002'],
          origin: 'ai',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CostWbsDetailDialog(
                item: wbsItem,
                costSpec: projection.projectedProject.costSpec,
                effectiveProject: projection.projectedProject,
                rawProject: rawProject,
                isWholeProject: true,
                mutualizationReport: projection.report,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('cost-wbs-detail-si-impact')),
          findsOneWidget,
        );
        expect(
          find.text('Impact sur le SI (2 dépendances WBS · FEAT-09)'),
          findsOneWidget,
        );
        expect(find.text('PSP Stripe'), findsOneWidget);
        expect(find.text('ERP Comptable'), findsNothing);
        expect(
          find.byKey(const ValueKey('cost-wbs-detail-si-external-systems')),
          findsOneWidget,
        );
        expect(find.textContaining('Stripe'), findsWidgets);

        // Vérifie que la section Impact sur le SI est bien insérée entre
        // la décomposition du calcul et les axes de complexité.
        final calcTop = tester
            .getTopLeft(
              find.text('Décomposition du calcul (PERT, Gain IA & TJM)'),
            )
            .dy;
        final siImpactTop = tester
            .getTopLeft(find.byKey(const ValueKey('cost-wbs-detail-si-impact')))
            .dy;
        final axesTop = tester
            .getTopLeft(
              find.byKey(const ValueKey('cost-wbs-detail-complexity-axes')),
            )
            .dy;
        expect(siImpactTop, greaterThan(calcTop));
        expect(siImpactTop, lessThan(axesTop));

        expect(
          find.text('Axes de complexité du périmètre (2 dépendances WBS · FEAT-09)'),
          findsOneWidget,
        );
        expect(find.textContaining('Tout le projet'), findsNothing);
        expect(find.text('1 étape(s) · 1 contexte(s)'), findsOneWidget);
        expect(find.text('1 règle(s) RG'), findsOneWidget);
        expect(find.text('2 exemple(s) · 1 story(ies)'), findsOneWidget);
        expect(find.text('1 objet(s) · 0 attribut(s)'), findsOneWidget);
      },
    );

    test(
      'WbsSiImpactSummary consolide actifs SI, impacts hérités sans lien EXF, similitudes, risques et exclut les écartés',
      () {
        final baseProject = buildRichMultiFeatureProject();
        final feat09 = baseProject.featureById('feat_09')!;
        final enrichedFeat09 = feat09.copyWith(
          impactAnalysis: ImpactAnalysisSpec(
            findings: [
              ImpactFindingSpec(
                id: 'imp_pay',
                code: 'IMP-001',
                targetKind: ImpactTargetKind.service,
                targetName: 'PSP Stripe',
                targetDomainId: 'dom_pay',
                targetDomainName: 'Encaissement',
                impactLevel: ImpactLevel.high,
                actionType: ImpactActionType.integrate,
                proposedChanges: 'Webhook paiement + gestion des rejets SEPA',
                linkedRequirementIds: const ['EXF-002'],
                status: ImpactDecisionStatus.accepted,
              ),
              ImpactFindingSpec(
                id: 'imp_dom_transverse',
                code: 'IMP-002',
                targetKind: ImpactTargetKind.domain,
                targetId: 'dom_pay',
                targetName: 'Domaine Encaissement',
                impactLevel: ImpactLevel.medium,
                actionType: ImpactActionType.extend,
                rationale: 'Impact domaine déclaré sans lien EXF granulaire.',
                status: ImpactDecisionStatus.proposed,
              ),
              ImpactFindingSpec(
                id: 'imp_rejected',
                targetKind: ImpactTargetKind.service,
                targetName: 'Legacy Bus',
                linkedRequirementIds: const ['EXF-002'],
                status: ImpactDecisionStatus.rejected,
              ),
              ImpactFindingSpec(
                id: 'imp_other_obj',
                targetKind: ImpactTargetKind.businessObject,
                targetId: 'obj_facture',
                targetName: 'Facture',
                status: ImpactDecisionStatus.accepted,
              ),
              ImpactFindingSpec(
                id: 'imp_fac',
                targetKind: ImpactTargetKind.service,
                targetName: 'ERP Comptable',
                linkedRequirementIds: const ['EXF-003'],
              ),
            ],
            similarities: [
              ArchitectureSimilaritySpec(
                id: 'sim_pay',
                title: 'ACL Stripe standard',
                category: ArchitectureSimilarityCategory.integrationPattern,
                sourceDomainId: 'dom_pay',
                sourceLabel: 'Encaissement',
                designRecommendation: 'Réutiliser le connecteur webhook existant.',
                status: ImpactDecisionStatus.accepted,
              ),
              ArchitectureSimilaritySpec(
                id: 'sim_unrelated',
                title: 'Batch comptable mensuel',
                sourceDomainId: 'dom_erp',
                sourceLabel: 'ERP',
              ),
            ],
            risks: const ['Couplage fort aux délais de réponse PSP Stripe'],
          ),
        );
        final rawProject = baseProject.updateFeature(enrichedFeat09);
        final projection = CostProjectAggregator
            .buildWholeProjectProjectionWithReport(rawProject);

        final wbsItem = CostWbsItemSpec(
          id: 'wbs_013',
          code: 'WBS-013',
          title: 'Backend FEAT-09 — Paiement & rejets',
          moduleId: 'mod_pay',
          requirementIds: const ['FEAT-09:EXF-001', 'FEAT-09:EXF-002'],
          origin: 'ai',
        );

        final axes = WbsComplexityAxes.computeForItem(
          item: wbsItem,
          effectiveProject: projection.projectedProject,
          rawProject: rawProject,
          isWholeProject: true,
          mutualizationReport: projection.report,
        );

        final si = axes.siImpact;
        expect(si.isEmpty, isFalse);
        expect(si.maxImpactLevel, ImpactLevel.high);
        expect(si.highImpactAssetCount, 1);
        expect(si.acceptedFindingsCount, 1);
        expect(si.proposedFindingsCount, 1);
        expect(
          si.assets.map((a) => a.targetName),
          orderedEquals(['PSP Stripe', 'Domaine Encaissement']),
        );
        expect(si.assets.first.isDirectlyLinked, isTrue);
        expect(si.assets.last.isDirectlyLinked, isFalse);
        expect(
          si.externalSystems.map((e) => e.name),
          orderedEquals(['Stripe']),
        );
        expect(
          si.similarities.map((s) => s.similarity.title),
          orderedEquals(['ACL Stripe standard']),
        );
        expect(
          si.risks.map((r) => r.risk),
          orderedEquals(['Couplage fort aux délais de réponse PSP Stripe']),
        );
      },
    );

    test(
      'WbsWorkDossierExporter.buildMarkdown génère un dossier structuré par sections H2 isolé aux dépendances du lot WBS',
      () {
        final rawProject = buildRichMultiFeatureProject();
        final projection = CostProjectAggregator
            .buildWholeProjectProjectionWithReport(rawProject);
        final wbsItem = CostWbsItemSpec(
          id: 'wbs_013',
          code: 'WBS-013',
          title: 'Backend FEAT-09 — Paiement & rejets',
          description: 'Implémenter le paiement carte et le traitement des rejets.',
          moduleId: 'mod_pay',
          requirementIds: const ['FEAT-09:EXF-001', 'FEAT-09:EXF-002'],
          origin: 'ai',
        );

        final md = WbsWorkDossierExporter.buildMarkdown(
          item: wbsItem,
          costSpec: projection.projectedProject.costSpec,
          effectiveProject: projection.projectedProject,
          rawProject: rawProject,
          isWholeProject: true,
          mutualizationReport: projection.report,
        );

        final sections = MarkdownSummaryAi.extractSections(md);
        expect(sections.length, greaterThanOrEqualTo(6));
        expect(md, contains('# WBS-013 — Backend FEAT-09 — Paiement & rejets'));
        expect(md, contains('PSP Stripe'));
        expect(md, contains('Stripe'));
        expect(md, contains('EXF-001'));
        expect(md, contains('EXF-002'));
        expect(md, contains('RG-001'));
        expect(md, contains('Paiement'));
        expect(md, contains('SCR-001'));
        expect(md, isNot(contains('ERP Comptable')));
        expect(md, isNot(contains('EXF-003')));
      },
    );

    testWidgets('Les filtres WBS pilotent les camemberts et la charge totale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(600, 1240);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final base = buildRichMultiFeatureProject();
      final cost = base.projectCostSpec;
      final project = base.copyWith(
        projectCostSpec: cost.copyWith(
          aiProductivity: cost.aiProductivity.copyWith(enabled: false),
          transverseRatios: const TransverseRatioSettings(
            projectManagementPct: 25,
            architectureDevOpsPct: 0,
            transverseQaPct: 0,
            contingencyPct: 20,
          ),
          wbsItems: [
            CostWbsItemSpec(
              id: 'wbs_backend',
              code: 'WBS-001',
              title: 'Lot métier',
              optimisticDays: 2,
              mostLikelyDays: 2,
              pessimisticDays: 2,
            ),
            CostWbsItemSpec(
              id: 'wbs_front',
              code: 'WBS-002',
              title: 'Lot interface',
              discipline: CostDiscipline.frontendUx,
              priority: RequirementPriority.should,
              optimisticDays: 6,
              mostLikelyDays: 6,
              pessimisticDays: 6,
            ),
            CostWbsItemSpec(
              id: 'wbs_qa',
              code: 'WBS-003',
              title: 'Lot de recette',
              discipline: CostDiscipline.qaTesting,
              priority: RequirementPriority.could,
              optimisticDays: 8,
              mostLikelyDays: 8,
              pessimisticDays: 8,
            ),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore()..seedProject(project),
        aiService: _FakeCostAiService(),
        domainCatalogStore: _MemoryDomainCatalogStore(),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
      );
      addTearDown(controller.dispose);
      await controller.openProject(project.id);
      controller.setCostScopeMode(CostWorkspaceScopeMode.wholeProject);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => CostWbsEditorView(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final spec = controller.effectiveCostProject!.costSpec;
      final backendCost = CostCalculator.formatAmount(
        CostCalculator.itemClassicCost(spec.wbsItems.first, spec),
        spec.currency,
      );
      expect(find.text('QA/BDD · 8 j/h (50,0 %)'), findsOneWidget);

      final menu = find.byKey(const ValueKey('cost-discipline-dropdown'));
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Backend'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxMenuButton, 'Frontend/UX'));
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();

      expect(find.text('2 disciplines'), findsOneWidget);
      expect(find.text('Backend · 2 j/h (25,0 %)'), findsOneWidget);
      expect(find.text('Frontend/UX · 6 j/h (75,0 %)'), findsOneWidget);
      expect(find.text('Backend · $backendCost (25,0 %)'), findsOneWidget);
      expect(find.textContaining('QA/BDD ·'), findsNothing);

      expect(
        find.text('Composition de la charge totale · 12 j/h'),
        findsOneWidget,
      );
      expect(find.text('WBS direct · 8 j/h (66,7 %)'), findsOneWidget);
      expect(find.text('Charges transverses · 2 j/h (16,7 %)'), findsOneWidget);
      expect(find.text('Provision pour aléas · 2 j/h (16,7 %)'), findsOneWidget);
      final bar = find.byKey(const ValueKey('cost-wbs-total-days-bar'));
      final segments = find.descendant(
        of: bar,
        matching: find.byType(ColoredBox),
      );
      expect(segments, findsNWidgets(3));
      expect(
        tester.getSize(segments.first).width / tester.getSize(bar).width,
        closeTo(8 / 12, 0.001),
      );

      final wbsScrollable = find.descendant(
        of: find.byKey(const ValueKey('cost-wbs-editor-view')),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(
        find.text('Lot interface'),
        200,
        scrollable: wbsScrollable,
      );
      expect(find.text('Lot métier'), findsOneWidget);
      expect(find.text('Lot de recette'), findsNothing);
      tester.state<ScrollableState>(wbsScrollable).position.jumpTo(0);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('cost-scope-chip-mvpMust')));
      await tester.pumpAndSettle();

      expect(find.text('Backend · 2 j/h (100,0 %)'), findsOneWidget);
      expect(find.text('Backend · $backendCost (100,0 %)'), findsOneWidget);
      expect(find.textContaining('Frontend/UX ·'), findsNothing);
      expect(
        find.text('Composition de la charge totale · 3 j/h'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('cost-scope-chip-fullTarget')));
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cost-disciplines-all')));
      await tester.pumpAndSettle();

      expect(find.text('Toutes disciplines'), findsOneWidget);
      expect(find.text('QA/BDD · 8 j/h (50,0 %)'), findsOneWidget);

      await controller.updateCostSpec(
        project.projectCostSpec.copyWith(
          aiProductivity: const AiProductivitySettings(
            backendGainPct: 50,
            frontendUxGainPct: 50,
            qaTestingGainPct: 50,
            pmSpecsGainPct: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Composition de la charge totale · 14,4 j/h'),
        findsOneWidget,
      );
      expect(find.text('WBS direct · 8 j/h (55,6 %)'), findsOneWidget);
      expect(find.text('Charges transverses · 4 j/h (27,8 %)'), findsOneWidget);
      expect(find.text('Provision pour aléas · 2,4 j/h (16,7 %)'), findsOneWidget);
    });

    testWidgets(
      'CostWbsEditorView affiche le bouton Travail à accomplir (IA) à côté de Détails et lance la réflexion IA sur le WBS',
      (tester) async {
        tester.view.physicalSize = const Size(1920, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final base = buildRichMultiFeatureProject();
        final wbsItem = CostWbsItemSpec(
          id: 'wbs_013',
          code: 'WBS-013',
          title: 'Backend FEAT-09 — Paiement & rejets',
          description: 'Paiement par carte et reprise des rejets PSP.',
          moduleId: 'mod_pay',
          requirementIds: const ['FEAT-09:EXF-001', 'FEAT-09:EXF-002'],
          origin: 'ai',
        );
        final projectWithWbs = base.copyWith(
          projectCostSpec: base.projectCostSpec.copyWith(wbsItems: [wbsItem]),
        );

        final ai = _FakeCostAiService()
          ..enqueueRawText(
            '# Plan de travail — WBS-013\n\n- [ ] Implémenter le webhook PSP Stripe\n- [ ] Couvrir RG-001 par tests TDD',
          );
        final store = _MemorySpecProjectStore()..seedProject(projectWithWbs);
        final controller = SpecForgeController(
          store: store,
          aiService: ai,
          domainCatalogStore: _MemoryDomainCatalogStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        );
        await controller.openProject(projectWithWbs.id);
        controller.setCostScopeMode(CostWorkspaceScopeMode.wholeProject);

        String? lastRenderedJs;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CostWbsEditorView(
                controller: controller,
                markdownViewerSurfaceBuilder: (context, file, registerRunner) {
                  registerRunner((js) async {
                    lastRenderedJs = js;
                  });
                  return Container(
                    key: const ValueKey('fake-wbs-md-surface'),
                    alignment: Alignment.center,
                    child: const Text('Surface Markdown WBS'),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final detailBtn = find.byKey(const ValueKey('cost-wbs-detail-btn-wbs_013'));
        final summaryBtn = find.byKey(
          const ValueKey('cost-wbs-work-summary-btn-wbs_013'),
        );
        expect(detailBtn, findsOneWidget);
        expect(summaryBtn, findsOneWidget);

        // Vérifie que le bouton Travail à accomplir (IA) est bien à droite de Détails.
        expect(
          tester.getTopLeft(summaryBtn).dx,
          greaterThan(tester.getTopLeft(detailBtn).dx),
        );

        // Ouvre le dialogue de configuration du résumé WBS
        await tester.tap(summaryBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-md-summary-config-dialog')),
          findsOneWidget,
        );
        expect(
          find.text(WbsWorkDossierExporter.summaryDialogTitle),
          findsOneWidget,
        );
        expect(
          find.text(WbsWorkDossierExporter.summaryGenerateButtonLabel),
          findsOneWidget,
        );

        // Lance la réflexion IA
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-generate')),
        );
        await tester.pump();
        for (var i = 0; i < 30; i++) {
          if (find
              .byKey(const ValueKey('fake-wbs-md-surface'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }

        expect(
          find.byKey(const ValueKey('spec-md-viewer-dialog')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('fake-wbs-md-surface')),
          findsOneWidget,
        );
        expect(ai.callCount, 1);
        expect(ai.lastSpeedMode, VibeAiSpeedMode.reasoning);
        expect(ai.lastEnforceJson, isFalse);
        expect(
          ai.lastSystemInstruction,
          WbsWorkDossierExporter.systemInstruction,
        );
        expect(ai.lastPrompt, contains('WBS-013'));
        expect(ai.lastPrompt, contains('PSP Stripe'));
        expect(ai.lastPrompt, isNot(contains('ERP Comptable')));
        expect(
          find.byKey(const ValueKey('spec-md-viewer-view-summary')),
          findsOneWidget,
        );
        if (lastRenderedJs != null) {
          expect(lastRenderedJs, contains('Plan de travail'));
        }
      },
    );
  });
}
