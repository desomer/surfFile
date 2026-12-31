import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/project_wizard_moderation_widgets.dart';

class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore() : super(Directory('memory_mod_store'));

  final Map<String, SpecForgeProject> _projects = {};
  String? _lastActive;

  void seed(SpecForgeProject p) {
    _projects[p.id] = p;
    _lastActive = p.id;
  }

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastActive = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
    if (_lastActive == projectId) _lastActive = null;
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
        exampleMapCount: p.exampleMappings.length,
      ),
  ];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActive;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActive = projectId;
  }
}

class _MemGlossaryStore extends CompanyGlossaryStore {
  _MemGlossaryStore() : super(Directory('memory_mod_store'));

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
  _MemDictStore() : super(Directory('memory_mod_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemDomainStore extends DomainCatalogStore {
  _MemDomainStore() : super(Directory('memory_mod_store'));

  @override
  Future<DomainCatalog> load() async => DomainCatalog.empty;

  @override
  Future<void> save(DomainCatalog catalog) async {}
}

class _MemRateCardStore extends EnterpriseRateCardStore {
  _MemRateCardStore() : super(Directory('memory_mod_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _NoopSpecAiService implements SpecAiService {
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
  }) => const Stream<GeminiStreamEvent>.empty();
}

SpecForgeProject _baseProject() {
  final now = DateTime.utc(2026, 2, 1);
  return SpecForgeProject(
    id: 'proj_mod',
    name: 'Projet Modération',
    initialIdea: 'Application de commandes',
    createdAt: now,
    updatedAt: now,
    vision: SpecVision(
      ideaSummary: 'Gestion des commandes clients',
      personas: [
        SpecPersona(id: 'p_exist', name: 'Acheteur', role: 'Client final'),
      ],
    ),
    lexicon: SpecLexicon(
      terms: [
        LexiconTerm(
          id: 'term_exist',
          term: 'Commande',
          definition: 'Acte d’achat',
        ),
      ],
    ),
  );
}

void main() {
  group('ProjectWizardModerationTracker — Diffs & purge sur les 4 wizards', () {
    test(
      'enregistre added/modified sur Spec, UX, QA et FinOps (feature & projectWide) puis purge les supprimés',
      () {
        final before = _baseProject();

        // 1. Spec : ajoute 1 persona + modifie 1 terme + ajoute 1 EXF + 1 ENF + 1 RG + 1 EM story/rule/question
        final afterSpec = before.copyWith(
          lexicon: before.lexicon.copyWith(
            terms: [
              before.lexicon.terms.first.copyWith(
                definition: 'Acte d’achat validé',
              ),
              LexiconTerm(
                id: 'term_new',
                term: 'Panier',
                definition: 'Sélection temporaire',
              ),
            ],
          ),
          vision: before.vision.copyWith(
            personas: [
              ...before.vision.personas,
              SpecPersona(
                id: 'p_new',
                name: 'Opérateur',
                role: 'Back-office',
              ),
            ],
          ),
          cahierDesCharges: SpecCahierDesCharges(
            functionalRequirements: [
              FunctionalRequirement(
                id: 'exf_1',
                code: 'EXF-001',
                title: 'Créer commande',
              ),
            ],
            nonFunctionalRequirements: const [
              NonFunctionalRequirement(
                id: 'enf_1',
                code: 'ENF-001',
                title: 'Latence < 200ms',
                category: NonFunctionalCategory.performance,
              ),
            ],
          ),
          exampleMappings: [
            ExampleMapStory(
              id: 'em_1',
              code: 'EM-001',
              title: 'Validation commande',
              rules: [
                ExampleMapRule(id: 'emr_1', title: 'Montant positif'),
              ],
              questions: const [
                ExampleMapQuestion(id: 'emq_1', question: 'Devise ?'),
              ],
            ),
          ],
          businessRules: [
            BusinessRuleSpec(
              id: 'rg_1',
              code: 'RG-001',
              title: 'Montant > 0',
            ),
          ],
        );

        final trackedSpec = ProjectWizardModerationTracker.recordSpecChanges(
          before: before,
          after: afterSpec,
          origin: ReverseSpecModerationOrigin.ai,
          sourceContext: 'Business Analyst',
        );

        expect(
          trackedSpec.reverseSpecModeration
              .entryFor(ReverseSpecArtifactKind.lexiconTerm, 'term_exist')
              ?.changeKind,
          ReverseSpecChangeKind.modified,
        );
        expect(
          trackedSpec.reverseSpecModeration
              .entryFor(ReverseSpecArtifactKind.lexiconTerm, 'term_new')
              ?.changeKind,
          ReverseSpecChangeKind.added,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForSpecStage(
            trackedSpec,
            SpecForgeStage.vision,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForSpecStage(
            trackedSpec,
            SpecForgeStage.lexicon,
          ),
          2,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForSpecStage(
            trackedSpec,
            SpecForgeStage.specifications,
          ),
          2,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForSpecStage(
            trackedSpec,
            SpecForgeStage.exampleMapping,
          ),
          3,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForSpecStage(
            trackedSpec,
            SpecForgeStage.businessRules,
          ),
          1,
        );

        // 2. UX : ajoute 1 parcours, 1 route, 1 shell, 1 écran, 1 document
        final afterUx = trackedSpec.copyWith(
          uxSpec: trackedSpec.uxSpec.copyWith(
            journeys: [
              UxJourneySpec(id: 'jrn_1', code: 'JRN-001', name: 'Checkout'),
            ],
            navigation: UxNavigationSpec(
              routes: [
                UxRouteNode(id: 'rt_1', path: '/orders', title: 'Commandes'),
              ],
              shells: [UxShellSpec(id: 'sh_1', name: 'Shell principal')],
            ),
            screens: [
              UxScreenSpec(id: 'scr_1', code: 'SCR-001', name: 'Liste'),
            ],
            documents: [
              UxDocumentSpec(id: 'doc_1', code: 'DOC-001', name: 'Facture'),
            ],
          ),
        );
        final trackedUx = ProjectWizardModerationTracker.recordUxChanges(
          before: trackedSpec,
          after: afterUx,
          origin: ReverseSpecModerationOrigin.ai,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForUxStage(
            trackedUx,
            UxForgeStage.userJourneys,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForUxStage(
            trackedUx,
            UxForgeStage.iaNavigation,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForUxStage(
            trackedUx,
            UxForgeStage.appShell,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForUxStage(
            trackedUx,
            UxForgeStage.screenBlueprints,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForUxStage(
            trackedUx,
            UxForgeStage.documentBlueprints,
          ),
          1,
        );

        // 3. QA : ajoute 1 fixture, 1 feature + 1 scénario, 1 suite TDD
        final afterQa = trackedUx.copyWith(
          qaSpec: trackedUx.qaSpec.copyWith(
            fixtures: [
              QaFixtureSpec(
                id: 'fix_1',
                code: 'FIX-001',
                name: 'Commande nominale',
              ),
            ],
            features: [
              GherkinFeatureSpec(
                id: 'bdd_1',
                code: 'BDD-001',
                title: 'Création commande',
                scenarios: [
                  GherkinScenarioSpec(
                    id: 'scn_1',
                    code: 'SCN-001',
                    title: 'Création valide',
                  ),
                ],
              ),
            ],
            tddSuites: [
              TddTestSuiteSpec(
                id: 'tdd_1',
                code: 'TDD-001',
                name: 'OrderServiceTest',
              ),
            ],
          ),
        );
        final trackedQa = ProjectWizardModerationTracker.recordQaChanges(
          before: trackedUx,
          after: afterQa,
          origin: ReverseSpecModerationOrigin.ai,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForQaStage(
            trackedQa,
            QaForgeStage.testFixtures,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForQaStage(
            trackedQa,
            QaForgeStage.gherkinFeatures,
          ),
          2,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForQaStage(
            trackedQa,
            QaForgeStage.tddSuites,
          ),
          1,
        );

        // 4. FinOps / Coût (feature & projectWide)
        final afterCost = trackedQa.copyWith(
          costSpec: trackedQa.costSpec.copyWith(
            profiles: [
              const CostProfileRate(
                id: 'prf_1',
                code: 'PRF-001',
                name: 'Dev Senior',
                discipline: CostDiscipline.backend,
                internalDailyRate: 650,
                externalDailyRate: 850,
              ),
            ],
            wbsItems: [
              CostWbsItemSpec(
                id: 'wbs_1',
                code: 'WBS-001',
                title: 'API Commandes',
                discipline: CostDiscipline.backend,
              ),
            ],
            runItems: [
              const CostRunItemSpec(
                id: 'run_1',
                code: 'RUN-001',
                name: 'Base Postgres',
              ),
            ],
            riskItems: [
              CostRiskItemSpec(
                id: 'rsk_1',
                code: 'RSK-001',
                title: 'Dérive API tierce',
              ),
            ],
          ),
        );
        final trackedCost = ProjectWizardModerationTracker.recordCostChanges(
          before: trackedQa,
          after: afterCost,
          origin: ReverseSpecModerationOrigin.ai,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForCostStage(
            trackedCost,
            CostForgeStage.rateCardAssumptions,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForCostStage(
            trackedCost,
            CostForgeStage.buildWbs,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForCostStage(
            trackedCost,
            CostForgeStage.runOpex,
          ),
          1,
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForCostStage(
            trackedCost,
            CostForgeStage.tcoReviewExport,
          ),
          1,
        );

        // 5. Suppression d'un élément → purgé dans prunedCombined
        final withoutWbs = trackedCost.copyWith(
          costSpec: trackedCost.costSpec.copyWith(wbsItems: const []),
        );
        expect(
          ProjectWizardModerationTracker.pendingCountForCostStage(
            withoutWbs,
            CostForgeStage.buildWbs,
          ),
          0,
        );
      },
    );
  });

  group('UI Steppers & Vues — Pastilles, filtres & validation rapide', () {
    testWidgets(
      'les 4 steppers affichent les pastilles À modérer et VisionEditorView / QaFixturesEditorView filtrent & valident en 1 clic',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        SharedPreferences.setMockInitialValues(<String, Object>{});

        final base = _baseProject();
        var enriched = base.copyWith(
          vision: base.vision.copyWith(
            personas: [
              ...base.vision.personas,
              SpecPersona(
                id: 'p_ai',
                name: 'Gestionnaire IA',
                role: 'Validation commandes',
              ),
            ],
          ),
          uxSpec: base.uxSpec.copyWith(
            journeys: [
              UxJourneySpec(id: 'jrn_ai', code: 'JRN-001', name: 'Parcours IA'),
            ],
          ),
          qaSpec: base.qaSpec.copyWith(
            fixtures: [
              QaFixtureSpec(
                id: 'fix_manual',
                code: 'FIX-001',
                name: 'Fixture manuelle',
              ),
              QaFixtureSpec(
                id: 'fix_ai',
                code: 'FIX-002',
                name: 'Fixture IA',
              ),
            ],
          ),
          costSpec: base.costSpec.copyWith(
            wbsItems: [
              CostWbsItemSpec(
                id: 'wbs_ai',
                code: 'WBS-001',
                title: 'Lot IA',
                discipline: CostDiscipline.backend,
              ),
            ],
          ),
        );
        enriched = ProjectWizardModerationTracker.recordSpecChanges(
          before: base,
          after: enriched,
          origin: ReverseSpecModerationOrigin.ai,
        );
        enriched = ProjectWizardModerationTracker.recordUxChanges(
          before: base,
          after: enriched,
          origin: ReverseSpecModerationOrigin.ai,
        );
        enriched = ProjectWizardModerationTracker.recordQaChanges(
          before: base.copyWith(
            qaSpec: base.qaSpec.copyWith(
              fixtures: [
                QaFixtureSpec(
                  id: 'fix_manual',
                  code: 'FIX-001',
                  name: 'Fixture manuelle',
                ),
              ],
            ),
          ),
          after: enriched,
          origin: ReverseSpecModerationOrigin.ai,
        );
        enriched = ProjectWizardModerationTracker.recordCostChanges(
          before: base,
          after: enriched,
          origin: ReverseSpecModerationOrigin.ai,
        );

        final store = _MemProjectStore()..seed(enriched);
        final controller = SpecForgeController(
          store: store,
          glossaryStore: _MemGlossaryStore(),
          modelDictionaryStore: _MemDictStore(),
          domainCatalogStore: _MemDomainStore(),
          enterpriseRateCardStore: _MemRateCardStore(),
          workspaceStore: SpecWorkspaceStore(),
          aiService: _NoopSpecAiService(),
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        // 1. Vérifie les pastilles de modération sur les 4 steppers.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SpecWizardStepper(
                    project: controller.project!,
                    onSelectStage: (_) {},
                  ),
                  UxWizardStepper(
                    project: controller.project!,
                    onSelectStage: (_) {},
                  ),
                  QaWizardStepper(
                    project: controller.project!,
                    onSelectStage: (_) {},
                  ),
                  CostWizardStepper(
                    project: controller.project!,
                    onSelectStage: (_) {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-step-pending-vision')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('ux-step-pending-userJourneys')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-step-pending-testFixtures')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cost-step-pending-buildWbs')),
          findsOneWidget,
        );

        // 2. Vérifie QaFixturesEditorView : bannière + filtre "À modérer uniquement" + validation rapide ✓.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: QaFixturesEditorView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('qa-fixtures-moderation-banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-fixture-tile-fix_manual')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-fixture-tile-fix_ai')),
          findsOneWidget,
        );

        // Active le filtre "À modérer uniquement"
        await tester.tap(find.textContaining('À modérer uniquement'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-fixture-tile-fix_manual')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-fixture-tile-fix_ai')),
          findsOneWidget,
        );

        // Validation rapide en 1 clic sur fix_ai
        final quickApproveKey = ValueKey(
          'reverse-mod-quick-approve-${ReverseSpecModerationRegistry.keyFor(ReverseSpecArtifactKind.qaFixture, 'fix_ai')}',
        );
        await tester.tap(find.byKey(quickApproveKey));
        await tester.pumpAndSettle();

        expect(
          ProjectWizardModerationTracker.pendingCountForQaStage(
            controller.project!,
            QaForgeStage.testFixtures,
          ),
          0,
        );
      },
    );
  });

  group('Suppressions IA — instantané, ligne rouge & restauration', () {
    SpecForgeProject withMappings(SpecForgeProject p) => p.copyWith(
      exampleMappings: [
        ExampleMapStory(
          id: 'em_1',
          code: 'EM-001',
          title: 'Story supprimée',
          rules: [ExampleMapRule(id: 'emr_child', title: 'Règle enfant')],
        ),
        ExampleMapStory(
          id: 'em_2',
          code: 'EM-002',
          title: 'Story conservée',
          rules: [
            ExampleMapRule(id: 'emr_a', title: 'Règle A'),
            ExampleMapRule(id: 'emr_b', title: 'Règle B'),
          ],
        ),
      ],
    );

    SpecForgeProject aiDeletes(SpecForgeProject before) {
      final after = before.copyWith(
        lexicon: before.lexicon.copyWith(terms: const []),
        exampleMappings: [
          before.exampleMappings[1].copyWith(
            rules: [before.exampleMappings[1].rules[1]],
          ),
        ],
      );
      return ProjectWizardModerationTracker.recordSpecChanges(
        before: before,
        after: after,
        origin: ReverseSpecModerationOrigin.ai,
      );
    }

    test('enregistre les suppressions avec instantané, ignore les enfants '
        'd’un parent supprimé et les restaure à leur position', () {
      final before = withMappings(_baseProject());
      final tracked = aiDeletes(before);

      final term = tracked.reverseSpecModeration.entryFor(
        ReverseSpecArtifactKind.lexiconTerm,
        'term_exist',
      )!;
      expect(term.changeKind, ReverseSpecChangeKind.deleted);
      expect(term.isDeletion, isTrue);
      expect(term.deletedSnapshot?['term'], 'Commande');
      expect(term.deletedLabel, contains('Commande'));

      final featureReg = tracked.activeFeature.reverseSpecModeration;
      expect(
        featureReg
            .entryFor(ReverseSpecArtifactKind.exampleMapping, 'em_1')
            ?.isDeletion,
        isTrue,
      );
      expect(
        featureReg.entryFor(
          ReverseSpecArtifactKind.exampleMapRule,
          'emr_child',
        ),
        isNull,
      );
      final rule = featureReg.entryFor(
        ReverseSpecArtifactKind.exampleMapRule,
        'emr_a',
      )!;
      expect(rule.isDeletion, isTrue);
      expect(rule.deletedParentId, 'em_2');
      expect(rule.deletedIndex, 0);

      // Les suppressions survivent à la purge et au round-trip JSON.
      final combined = ProjectWizardModerationTracker.prunedCombined(tracked);
      expect(
        combined.pendingDeletionsForKinds(const {
          ReverseSpecArtifactKind.lexiconTerm,
          ReverseSpecArtifactKind.exampleMapping,
          ReverseSpecArtifactKind.exampleMapRule,
        }).length,
        3,
      );
      expect(ReverseSpecModerationEntry.fromJson(rule.toJson()), rule);

      // Restauration de la règle imbriquée à son index d'origine.
      final restored = ProjectWizardModerationTracker.restoreDeleted(
        tracked,
        rule,
      );
      expect(
        restored.exampleMappings
            .firstWhere((s) => s.id == 'em_2')
            .rules
            .map((r) => r.id),
        ['emr_a', 'emr_b'],
      );
      // L'élément réapparu n'est plus une suppression en attente.
      expect(
        ProjectWizardModerationTracker.prunedCombined(restored)
            .entryFor(ReverseSpecArtifactKind.exampleMapRule, 'emr_a'),
        isNull,
      );
    });

    testWidgets('la bannière affiche la suppression en rouge barré, '
        'Restaurer la réinsère et Confirmer la retire', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final tracked = aiDeletes(withMappings(_baseProject()));
      final store = _MemProjectStore()..seed(tracked);
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemGlossaryStore(),
        modelDictionaryStore: _MemDictStore(),
        domainCatalogStore: _MemDomainStore(),
        enterpriseRateCardStore: _MemRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _NoopSpecAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      const kinds = {
        ReverseSpecArtifactKind.exampleMapping,
        ReverseSpecArtifactKind.exampleMapRule,
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (context, _) =>
                  ProjectModerationBanner(controller: controller, kinds: kinds),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      String key(String id) => ReverseSpecModerationRegistry.keyFor(
        ReverseSpecArtifactKind.exampleMapRule,
        id,
      );
      final storyKey = ReverseSpecModerationRegistry.keyFor(
        ReverseSpecArtifactKind.exampleMapping,
        'em_1',
      );
      expect(
        find.byKey(ValueKey('reverse-mod-deleted-${key('emr_a')}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('reverse-mod-deleted-$storyKey')),
        findsOneWidget,
      );
      final label = tester.widget<Text>(
        find.descendant(
          of: find.byKey(ValueKey('reverse-mod-deleted-${key('emr_a')}')),
          matching: find.textContaining('Règle A'),
        ),
      );
      expect(label.style?.decoration, TextDecoration.lineThrough);

      await tester.tap(
        find.byKey(ValueKey('reverse-mod-restore-${key('emr_a')}')),
      );
      await tester.pumpAndSettle();
      expect(
        controller.project!.exampleMappings
            .firstWhere((s) => s.id == 'em_2')
            .rules
            .first
            .id,
        'emr_a',
      );
      expect(
        find.byKey(ValueKey('reverse-mod-deleted-${key('emr_a')}')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(ValueKey('reverse-mod-confirm-delete-$storyKey')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('reverse-mod-deleted-$storyKey')),
        findsNothing,
      );
      expect(
        controller.project!.exampleMappings.any((s) => s.id == 'em_1'),
        isFalse,
      );
    });
  });
}
