import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_ux_store'));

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
  _MemoryCompanyGlossaryStore() : super(Directory('memory_ux_store'));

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
  _MemoryDomainCatalogStore() : super(Directory('memory_ux_store'));

  DomainCatalog _catalog = DomainCatalog.empty;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_ux_store'));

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
  Future<List<SpecProjectSummary>> listProjects() async {
    final list = [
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
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _QueuedUxAiTurn {
  _QueuedUxAiTurn({required this.payload, this.pauseAfterFirstChunk});

  final Map<String, Object?> payload;
  final Completer<void>? pauseAfterFirstChunk;
}

class _FakeUxSpecAiService implements SpecAiService {
  final List<String> receivedPrompts = [];
  final List<String?> receivedSystemInstructions = [];
  final List<_QueuedUxAiTurn> _queuedTurns = [];

  int get callCount => receivedPrompts.length;

  void enqueueResponse(
    Map<String, Object?> payload, {
    Completer<void>? pauseAfterFirstChunk,
  }) {
    _queuedTurns.add(
      _QueuedUxAiTurn(
        payload: payload,
        pauseAfterFirstChunk: pauseAfterFirstChunk,
      ),
    );
  }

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
    receivedPrompts.add(prompt);
    receivedSystemInstructions.add(systemInstructionOverride);

    final queued = _queuedTurns.isNotEmpty
        ? _queuedTurns.removeAt(0)
        : _QueuedUxAiTurn(
            payload: <String, Object?>{
              'message': 'Réponse UX par défaut.',
              'askUser': null,
              'uxPatch': null,
              'specPatch': null,
              'stageReadyToAdvance': false,
            },
          );

    final encoded = jsonEncode(queued.payload);
    final gate = queued.pauseAfterFirstChunk;
    if (gate != null && encoded.length > 28) {
      final splitAt = (encoded.length ~/ 2).clamp(20, encoded.length - 4);
      final firstHalf = encoded.substring(0, splitAt);
      final secondHalf = encoded.substring(splitAt);
      yield GeminiStreamEvent(
        deltaText: firstHalf,
        accumulatedText: firstHalf,
        isDone: false,
        usedContextCache: false,
      );
      await gate.future;
      yield GeminiStreamEvent(
        deltaText: secondHalf,
        accumulatedText: encoded,
        isDone: true,
        usedContextCache: false,
      );
      return;
    }

    yield GeminiStreamEvent(
      deltaText: encoded,
      accumulatedText: encoded,
      isDone: true,
      usedContextCache: false,
    );
  }
}

void _configureDesktopViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

SpecForgeController _createController({
  _MemorySpecProjectStore? store,
  SpecAiService? aiService,
}) {
  return SpecForgeController(
    store: store ?? _MemorySpecProjectStore(),
    glossaryStore: _MemoryCompanyGlossaryStore(),
    modelDictionaryStore: _MemoryModelDictionaryStore(),
    domainCatalogStore: _MemoryDomainCatalogStore(),
    aiService: aiService ?? _FakeUxSpecAiService(),
  );
}

SpecForgeProject _buildSampleProject({
  SpecForgeStage currentSpecStage = SpecForgeStage.lexicon,
  UxForgeSpec? uxSpec,
  List<BusinessObjectSpec>? businessObjects,
  List<BusinessRuleSpec>? businessRules,
}) {
  final base = SpecForgeProject.fromIdea(
    id: 'proj_artisan_ux',
    name: 'Artisan Devis Pro',
    idea: 'Application Desktop de chiffrage, devis et suivi de chantiers BTP',
  );
  return base.copyWith(
    currentStage: currentSpecStage,
    vision: SpecVision(
      ideaSummary: 'Gestion intégrée des devis et chantiers artisans',
      personas: [
        SpecPersona(
          id: 'persona_chef',
          name: 'Chef de chantier',
          role: 'Conducteur de travaux',
          goals: const ['Chiffrer un devis en moins de 3 minutes'],
          painPoints: const ['Double saisie sur tableur'],
        ),
        SpecPersona(
          id: 'persona_compta',
          name: 'Comptable',
          role: 'Responsable facturation',
          goals: const ['Valider les acomptes et factures'],
        ),
      ],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      modules: const [
        SpecModule(
          id: 'mod_devis',
          name: 'Gestion des devis',
          description: 'Édition et validation des propositions chiffrées',
        ),
        SpecModule(
          id: 'mod_chantiers',
          name: 'Suivi des chantiers',
          description: 'Planification et avancement terrain',
        ),
      ],
      functionalRequirements: [
        FunctionalRequirement(
          id: 'req_devis_001',
          code: 'EXF-001',
          title: 'Calcul automatique du total HT/TTC',
          moduleId: 'mod_devis',
          actorIds: const ['persona_chef'],
        ),
      ],
      useCases: [
        UseCaseSpec(
          id: 'uc_creer_devis',
          title: 'Créer et envoyer un devis client',
          actorId: 'persona_chef',
        ),
      ],
    ),
    businessObjects:
        businessObjects ??
        [
          BusinessObjectSpec(
            id: 'obj_devis',
            name: 'Devis',
            technicalName: 'Devis',
            description: 'Proposition commerciale chiffrée',
            attributes: [
              BusinessAttribute(
                id: 'attr_devis_id',
                name: 'id',
                type: BusinessAttributeType.uuid,
                required: true,
                unique: true,
              ),
              BusinessAttribute(
                id: 'attr_devis_numero',
                name: 'numero',
                type: BusinessAttributeType.string,
                required: true,
              ),
            ],
          ),
        ],
    businessRules:
        businessRules ??
        [
          BusinessRuleSpec(
            id: 'rule_rg_001',
            code: 'RG-001',
            title: 'Montant de devis strictement positif',
            targetObjectIds: const ['obj_devis'],
            condition: 'montantTotal <= 0',
            effect: 'Refuser la validation du devis',
          ),
        ],
    uxSpec: uxSpec ?? UxForgeSpec.empty,
  );
}

void main() {
  testWidgets('Le focus de revue UX suit la portée du chat', (tester) async {
    tester.view.physicalSize = const Size(1800, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    UxCoherenceIssue diagnostic(String id, String title) => UxCoherenceIssue(
      id: id,
      severity: CoherenceSeverity.warning,
      stage: UxForgeStage.screenBlueprints,
      code: 'UX-AUDIT',
      title: title,
      description: title,
      source: 'ai',
    );

    final seed = _buildSampleProject(
      uxSpec: UxForgeSpec(
        currentStage: UxForgeStage.uxReviewExport,
        coherenceIssues: [
          diagnostic('shared_id', 'Écran actif ambigu'),
          diagnostic('active_only', 'Navigation active incomplète'),
        ],
      ),
    );
    final project = seed.copyWith(
      initiatives: [
        seed.activeInitiative.copyWith(
          features: [
            SpecFeatureSpec(
              id: 'feat_other',
              code: 'FEAT-02',
              name: 'Autre feature',
              uxSpec: UxForgeSpec(
                coherenceIssues: [diagnostic('shared_id', 'Écran externe')],
              ),
            ),
            seed.activeFeature,
          ],
        ),
      ],
    );
    final store = _MemorySpecProjectStore()..seedProject(project);
    final controller = _createController(store: store);
    addTearDown(controller.dispose);
    await controller.openProject(project.id);
    await tester.pumpWidget(
      SuperSpecForgeApp(
        menuModeController: classicMenu(),
        controller: controller,
        restoreLastProject: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('spec-link-ux_wizard')));
    await tester.pumpAndSettle();

    final review = find.byKey(const ValueKey('ux-review-export-view'));
    expect(review, findsOneWidget);
    final auditList = find.descendant(of: review, matching: find.byType(ListView));
    final scrollable = find.descendant(
      of: auditList,
      matching: find.byType(Scrollable),
    );
    Future<void> showIssue(String title) => tester.scrollUntilVisible(
      find.text('UX-AUDIT · $title'),
      240,
      scrollable: scrollable,
    );
    final local = find.byTooltip(
      'Cibler UX-AUDIT · Écran actif ambigu dans le focus IA',
    );
    final external = find.byTooltip(
      'Cibler UX-AUDIT · Écran externe dans le focus IA',
    );
    await showIssue('Écran externe');
    expect(external, findsNothing);
    await showIssue('Écran actif ambigu');
    await tester.tap(local);
    await tester.pumpAndSettle();
    expect(find.text('Focus IA (1)'), findsOneWidget);

    controller.setUxScopeMode(UxWorkspaceScopeMode.wholeProject);
    await tester.pumpAndSettle();
    expect(find.text('Focus IA (1)'), findsNothing);
    await showIssue('Écran externe');
    expect(external, findsOneWidget);
  });

  testWidgets(
    'Clôture des Documents vides et de la revue UX : coche dans le menu sans changer de wizard',
    (tester) async {
      _configureDesktopViewport(tester);
      final store = _MemorySpecProjectStore();
      final controller = _createController(store: store);
      addTearDown(controller.dispose);
      final menu = SpecForgeMenuModeController(
        initialMode: SpecForgeMenuMode.lifecycle,
        persist: false,
      );
      addTearDown(menu.dispose);

      const documents = UxForgeStage.documentBlueprints;
      const review = UxForgeStage.uxReviewExport;
      final seed = _buildSampleProject(
        uxSpec: UxForgeSpec(
          currentStage: documents,
          journeys: [
            UxJourneySpec(id: 'jrn_accueil', code: 'JRN-001', name: 'Accueil'),
          ],
          navigation: UxNavigationSpec(
            routes: [UxRouteNode(id: 'home', path: '/', title: 'Accueil')],
            shells: const [UxShellSpec(id: 'main_shell', name: 'Cadre')],
          ),
          screens: [
            UxScreenSpec(id: 'scr_accueil', code: 'SCR-001', name: 'Accueil'),
          ],
          stageStates: {
            for (final stage in UxForgeStage.values.take(documents.index))
              stage: UxStageState(
                stage: stage,
                status: SpecStageStatus.validated,
              ),
          },
        ),
      );
      final otherFeature = SpecFeatureSpec(
        id: 'feat_report',
        code: 'FEAT-02',
        name: 'Rapports',
        uxSpec: UxForgeSpec(
          documents: [
            UxDocumentSpec(id: 'doc_report', code: 'DOC-001', name: 'Rapport'),
          ],
        ),
      );
      final project = seed.copyWith(
        initiatives: [
          seed.activeInitiative.copyWith(
            features: [seed.activeFeature, otherFeature],
          ),
        ],
      );
      store.seedProject(project);
      await controller.openProject(project.id);
      await tester.pumpWidget(
        SuperSpecForgeApp(
          controller: controller,
          menuModeController: menu,
          restoreLastProject: false,
          persistPrism: false,
          persistPageVisibility: false,
        ),
      );
      await tester.pumpAndSettle();

      Finder key(String value) => find.byKey(ValueKey(value));
      Future<void> tap(String value) async {
        await tester.tap(key(value));
        await tester.pumpAndSettle();
      }

      Finder checkFor(UxForgeStage stage) => find.descendant(
        of: key('ux-step-tile-${stage.name}'),
        matching: find.byIcon(Icons.check_rounded),
      );
      SpecForgeSectionProgress menuProgress() => tester
          .widget<SpecForgeProgressMark>(key('nav-page-progress-ux_wizard'))
          .progress;

      await tap('nav-section-specify');
      await tap('nav-page-ux_wizard');
      await tap('ux-step-tile-uxReviewExport');
      expect(checkFor(documents), findsNothing);

      await tap('ux-step-tile-documentBlueprints');
      expect(find.text('Aucun modèle de document A4 / PDF'), findsOneWidget);
      await tap('ux-documents-close-stage-btn');
      expect(controller.project!.uxSpec.currentStage, documents);
      expect(controller.project!.uxSpec.documents, isEmpty);
      expect(checkFor(documents), findsOneWidget);
      expect(menuProgress(), SpecForgeSectionProgress.inProgress);

      await tap('ux-step-tile-uxReviewExport');
      expect(checkFor(documents), findsOneWidget);
      await tap('ux-scope-mode-whole-project-btn');
      await tap('ux-review-close-stage-btn');
      expect(key('ux-review-export-view'), findsOneWidget);
      expect(key('spec-forge-qa-wizard-view'), findsNothing);
      expect(checkFor(review), findsOneWidget);
      expect(menuProgress(), SpecForgeSectionProgress.done);

      final saved = (await store.loadProject(project.id))!;
      expect(saved.uxSpec.isStageValidated(documents), isTrue);
      expect(saved.uxSpec.isStageValidated(review), isTrue);
      expect(saved.featureById(otherFeature.id)?.uxSpec, otherFeature.uxSpec);

      await tap('ux-review-close-stage-btn');
      expect(checkFor(review), findsNothing);
      expect(menuProgress(), SpecForgeSectionProgress.inProgress);
    },
  );

  testWidgets(
    '1. Navigation UX : SpecLinksView (sans/avec projet), revue métier et UxWizardStepper',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      // 1a. Sans projet actif : la carte Wizard UX est affichée et déclenche un SnackBar.
      expect(
        find.byKey(const ValueKey('spec-forge-spec-menu-view')),
        findsOneWidget,
      );
      final uxLinkCard = find.byKey(const ValueKey('spec-link-ux_wizard'));
      expect(uxLinkCard, findsOneWidget);
      expect(find.text(SpecLinksView.uxWizardLabel), findsOneWidget);

      await tester.tap(uxLinkCard);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Aucun projet / évolution actif — ouvrez ou créez un projet / évolution dans Projets / Évolutions',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('spec-forge-ux-wizard-view')),
        findsNothing,
      );

      // 1b. Activation d'un projet dont la revue métier n'est pas clôturée.
      final seeded = _buildSampleProject(
        currentSpecStage: SpecForgeStage.reviewExport,
      );
      expect(
        seeded.stageStateFor(SpecForgeStage.reviewExport).status,
        isNot(SpecStageStatus.validated),
      );
      memStore.seedProject(seeded);
      await controller.openProject(seeded.id);
      await tester.pumpAndSettle();

      // Ouverture directe depuis la carte SpecLinksView avec projet actif.
      await tester.tap(find.byKey(const ValueKey('spec-link-ux_wizard')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-forge-ux-wizard-view')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('ux-wizard-stepper')), findsOneWidget);

      // 1c. Le bandeau UX permet toujours de revenir à la revue métier.
      expect(find.byKey(const ValueKey('ux-subview-back-btn')), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('ux-switch-to-spec-wizard-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReviewExportView), findsOneWidget);

      // 1d. Retour au wizard UX par le menu, sans clôturer la revue métier.
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-spec-menu-view')),
        findsOneWidget,
      );

      await tester.tap(uxLinkCard);
      await tester.pumpAndSettle();

      expect(
        controller.project!.stageStateFor(SpecForgeStage.reviewExport).status,
        seeded.stageStateFor(SpecForgeStage.reviewExport).status,
      );
      expect(
        find.byKey(const ValueKey('spec-forge-ux-wizard-view')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('ux-wizard-stepper')), findsOneWidget);
    },
  );

  testWidgets(
    '2. Étape 1 (UxJourneysEditorView) & Étape 2 (UxNavigationEditorView) : parcours, filtres personas et routes depuis modules',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      final project = _buildSampleProject(
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.userJourneys,
          journeys: [
            UxJourneySpec(
              id: 'jrn_devis',
              code: 'JRN-001',
              name: 'Création rapide de devis',
              personaId: 'persona_chef',
              useCaseIds: const ['uc_creer_devis'],
              requirementIds: const ['EXF-001'],
              trigger: 'Appel client sur chantier',
              goal: 'Envoyer un devis signé immédiatement',
              steps: const [
                UxJourneyStep(
                  id: 'step_1',
                  order: 1,
                  title: 'Saisie des postes matériaux',
                  actorAction: 'Ajoute les lignes d’ouvrage',
                  systemResponse: 'Recalcule le montant HT/TTC en direct',
                ),
                UxJourneyStep(
                  id: 'step_2',
                  order: 2,
                  title: 'Émission PDF client',
                  actorAction: 'Clique sur Envoyer le devis',
                  systemResponse: 'Génère et archive le document A4',
                ),
              ],
            ),
            UxJourneySpec(
              id: 'jrn_facturation',
              code: 'JRN-002',
              name: 'Validation comptable des acomptes',
              personaId: 'persona_compta',
              steps: const [
                UxJourneyStep(
                  id: 'step_3',
                  order: 1,
                  title: 'Contrôle des règlements reçus',
                ),
              ],
            ),
          ],
        ),
      );
      memStore.seedProject(project);
      await controller.openProject(project.id);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('spec-link-ux_wizard')));
      await tester.pumpAndSettle();

      // 2a. Étape 1 : parcours, étapes de timeline et filtrage par persona.
      expect(
        find.byKey(const ValueKey('ux-journeys-editor-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-journey-tile-jrn_devis')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-journey-tile-jrn_facturation')),
        findsOneWidget,
      );
      expect(find.text('Saisie des postes matériaux'), findsOneWidget);
      expect(find.text('Émission PDF client'), findsOneWidget);

      final comptableChip = find.widgetWithText(FilterChip, 'Comptable');
      expect(comptableChip, findsOneWidget);
      await tester.tap(comptableChip);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-journey-tile-jrn_devis')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ux-journey-tile-jrn_facturation')),
        findsOneWidget,
      );
      expect(find.text('Contrôle des règlements reçus'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Tous'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-journey-tile-jrn_devis')),
        findsOneWidget,
      );

      // Redimensionnement du panneau liste des parcours via la poignée SpecSplitHandle.
      final masterPaneFinder = find.byKey(
        const ValueKey('ux-journeys-master-pane'),
      );
      final splitHandleFinder = find.byKey(
        const ValueKey('ux-journeys-master-split-handle'),
      );
      expect(masterPaneFinder, findsOneWidget);
      expect(splitHandleFinder, findsOneWidget);
      final initialMasterWidth = tester.getSize(masterPaneFinder).width;
      await tester.drag(splitHandleFinder, const Offset(80, 0));
      await tester.pumpAndSettle();
      final resizedMasterWidth = tester.getSize(masterPaneFinder).width;
      expect(resizedMasterWidth, greaterThan(initialMasterWidth + 40));
      expect(
        controller.panelWidth(SpecForgeController.uxJourneysMasterPanelKey),
        isNotNull,
      );

      // Double-clic sur la poignée : réinitialise la largeur par défaut.
      await tester.tap(splitHandleFinder);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(splitHandleFinder);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(masterPaneFinder).width,
        closeTo(initialMasterWidth, 0.5),
      );
      expect(
        controller.panelWidth(SpecForgeController.uxJourneysMasterPanelKey),
        isNull,
      );

      // 2b. Navigation vers l'étape 2 (Architecture & Navigation) via le stepper UX.
      await tester.tap(find.byKey(const ValueKey('ux-step-tile-iaNavigation')));
      await tester.pumpAndSettle();

      expect(
        controller.project!.uxSpec.currentStage,
        UxForgeStage.iaNavigation,
      );
      expect(
        controller.project!.uxSpec
            .stageStateFor(UxForgeStage.userJourneys)
            .status,
        SpecStageStatus.validated,
      );
      expect(
        find.byKey(const ValueKey('ux-navigation-editor-view')),
        findsOneWidget,
      );

      // 2c. Seule la carte d'arborescence des routes est affichée (pas de carte Shell applicatif & Identité visuelle).
      expect(find.text('Shell applicatif & Identité visuelle'), findsNothing);
      expect(
        find.byKey(const ValueKey('ux-live-theme-preview-card')),
        findsNothing,
      );
      expect(find.textContaining('Arborescence des routes'), findsOneWidget);

      // 2d. Génération automatique des routes depuis les modules du cahier des charges.
      expect(controller.project!.uxSpec.navigation.routes, isEmpty);
      final seedRoutesBtn = find.byKey(
        const ValueKey('ux-seed-routes-from-modules-btn'),
      );
      await tester.ensureVisible(seedRoutesBtn);
      await tester.pumpAndSettle();
      await tester.tap(seedRoutesBtn);
      await tester.pumpAndSettle();

      final seededRoutes = controller.project!.uxSpec.navigation.routes;
      expect(seededRoutes, hasLength(3));
      expect(
        seededRoutes.map((r) => r.path),
        containsAll(<String>[
          '/',
          '/gestion-des-devis',
          '/suivi-des-chantiers',
        ]),
      );
      expect(
        controller.project!.uxSpec.navigation.homeRouteId,
        equals('route_accueil'),
      );
      expect(
        find.byKey(const ValueKey('ux-route-tile-route_accueil')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    '3. Étape 3 (UxScreensEditorView) : génération depuis routes, blueprint interactif des zones et saut Wizard Métier',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      final project = _buildSampleProject(
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.iaNavigation,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_accueil',
            routes: [
              UxRouteNode(
                id: 'route_accueil',
                path: '/',
                title: 'Accueil',
                iconName: 'home_outlined',
              ),
              UxRouteNode(
                id: 'route_devis',
                path: '/devis',
                title: 'Gestion des devis',
                moduleId: 'mod_devis',
                allowedPersonaIds: const ['persona_chef'],
              ),
            ],
          ),
        ),
      );
      memStore.seedProject(project);
      await controller.openProject(project.id);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('spec-link-ux_wizard')));
      await tester.pumpAndSettle();

      // Navigation vers l'étape 3 (Écrans, Zones & Interactions).
      await tester.tap(
        find.byKey(const ValueKey('ux-step-tile-screenBlueprints')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-screens-editor-view')),
        findsOneWidget,
      );
      expect(controller.project!.uxSpec.screens, isEmpty);

      // 3a. Génération des écrans depuis les routes de navigation.
      final seedScreensBtn = find.byKey(
        const ValueKey('ux-seed-screens-from-routes-btn'),
      );
      expect(seedScreensBtn, findsOneWidget);
      await tester.tap(seedScreensBtn);
      await tester.pumpAndSettle();

      expect(controller.project!.uxSpec.screens, hasLength(2));
      expect(
        find.byKey(const ValueKey('ux-screen-zone-blueprint')),
        findsOneWidget,
      );

      // Redimensionnement du panneau liste des écrans via la poignée SpecSplitHandle.
      final screensMasterPane = find.byKey(
        const ValueKey('ux-screens-master-pane'),
      );
      final screensSplitHandle = find.byKey(
        const ValueKey('ux-screens-master-split-handle'),
      );
      expect(screensMasterPane, findsOneWidget);
      expect(screensSplitHandle, findsOneWidget);
      final initialScreensMasterWidth = tester.getSize(screensMasterPane).width;
      await tester.drag(screensSplitHandle, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(screensMasterPane).width,
        greaterThan(initialScreensMasterWidth + 40),
      );
      expect(
        controller.panelWidth(SpecForgeController.uxScreensMasterPanelKey),
        isNotNull,
      );

      // Double-clic sur la poignée : réinitialise la largeur par défaut.
      await tester.tap(screensSplitHandle);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(screensSplitHandle);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(screensMasterPane).width,
        closeTo(initialScreensMasterWidth, 0.5),
      );
      expect(
        controller.panelWidth(SpecForgeController.uxScreensMasterPanelKey),
        isNull,
      );

      // 3b. Clic sur les zones Ouest et Centre du blueprint spatial interactif.
      final westZone = find.byKey(const ValueKey('ux-blueprint-zone-west'));
      final centerZone = find.byKey(const ValueKey('ux-blueprint-zone-center'));
      expect(westZone, findsOneWidget);
      expect(centerZone, findsOneWidget);

      await tester.ensureVisible(westZone);
      await tester.pumpAndSettle();
      await tester.tap(westZone);
      await tester.pumpAndSettle();

      expect(controller.focusedScreenZone, UxLayoutZoneName.west);
      expect(find.text('Inspecteur — Zone Ouest (west)'), findsOneWidget);

      await tester.tap(centerZone);
      await tester.pumpAndSettle();

      expect(controller.focusedScreenZone, UxLayoutZoneName.center);
      expect(find.text('Inspecteur — Zone Centre (center)'), findsOneWidget);

      // 3c. Pont Métier : absence des boutons de création rapide et présence des liens de navigation.
      expect(find.text('+ Objet métier'), findsNothing);
      expect(find.text('+ Attribut métier'), findsNothing);
      expect(find.text('+ Règle RG'), findsNothing);
      expect(
        find.byKey(const ValueKey('ux-jump-to-business-rules-btn')),
        findsOneWidget,
      );

      // 3d. Saut contextuel vers l'étape Objets métiers du Wizard Métier.
      await tester.tap(
        find.byKey(const ValueKey('ux-jump-to-business-objects-btn')),
      );
      await tester.pumpAndSettle();

      expect(controller.project!.currentStage, SpecForgeStage.businessObjects);
      expect(find.byType(BusinessObjectsEditorView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('spec-forge-ux-wizard-view')),
        findsNothing,
      );
    },
  );

  testWidgets(
    '4. Étape 4 (UxReviewExportView) & Chat IA UX en streaming avec uxPatch et specPatch additif',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);

      final memStore = _MemorySpecProjectStore();
      final fakeAi = _FakeUxSpecAiService();
      final controller = _createController(store: memStore, aiService: fakeAi);
      addTearDown(controller.dispose);

      final project = _buildSampleProject(
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.userJourneys,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_accueil',
            routes: [
              UxRouteNode(
                id: 'route_accueil',
                path: '/',
                title: 'Pilotage',
                iconName: 'dashboard_outlined',
              ),
              UxRouteNode(
                id: 'route_devis',
                path: '/devis',
                title: 'Devis clients',
                moduleId: 'mod_devis',
              ),
            ],
          ),
          screens: [
            UxScreenSpec(
              id: 'scr_pilotage',
              code: 'SCR-001',
              name: 'Tableau de bord Pilotage',
              routeId: 'route_accueil',
              pattern: UxScreenPattern.dashboard,
              primaryObjectId: 'obj_devis',
              zones: UxScreenSpec.defaultZonesForPattern(
                UxScreenPattern.dashboard,
              ),
            ),
          ],
        ),
      );
      memStore.seedProject(project);
      await controller.openProject(project.id);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('spec-link-ux_wizard')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-stage-ai-chat-pane')),
        findsOneWidget,
      );
      expect(fakeAi.callCount, 0);

      // 4a. Kickoff en streaming SSE sur UxStageAiChatPane.
      final streamGate = Completer<void>();
      fakeAi.enqueueResponse(<String, Object?>{
        'message': 'J’ai structuré le parcours principal du chef de chantier.',
        'askUser': null,
        'uxPatch': <String, Object?>{
          'journeys': <Object?>[
            <String, Object?>{
              'id': 'jrn_ia_chef',
              'code': 'JRN-001',
              'name': 'Chiffrage express terrain',
              'personaId': 'persona_chef',
              'useCaseIds': <String>['uc_creer_devis'],
              'requirementIds': <String>['EXF-001'],
              'steps': <Object?>[
                <String, Object?>{
                  'id': 'step_ia_1',
                  'order': 1,
                  'title': 'Sélection client et lignes de devis',
                  'targetRouteId': 'route_devis',
                },
              ],
            },
          ],
        },
        'specPatch': null,
        'stageSummary': 'Parcours chef de chantier initialisé.',
        'stageReadyToAdvance': true,
      }, pauseAfterFirstChunk: streamGate);

      final kickoffBtn = find.byKey(const ValueKey('ux-stage-kickoff-btn'));
      expect(kickoffBtn, findsOneWidget);
      await tester.tap(kickoffBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      // Pendant le flux SSE : la bulle de streaming UX et le bouton d'arrêt sont visibles.
      expect(controller.isSendingUx, isTrue);
      expect(find.byType(SpecStreamingBubble), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ux-chat-stop-streaming')),
        findsOneWidget,
      );

      streamGate.complete();
      await tester.pumpAndSettle();

      expect(controller.isSendingUx, isFalse);
      expect(fakeAi.callCount, 1);
      expect(controller.project!.uxSpec.journeys, hasLength(1));
      expect(
        controller.project!.uxSpec.journeys.first.name,
        'Chiffrage express terrain',
      );
      expect(
        find.byKey(const ValueKey('ux-stage-ready-advance-btn')),
        findsOneWidget,
      );

      // 4b. Message utilisateur libre retournant conjointement uxPatch + specPatch additif.
      fakeAi.enqueueResponse(<String, Object?>{
        'message': 'Écran Devis, charte Émeraude et attributs métiers complémentaires ajoutés.',
        'askUser': null,
        'uxPatch': <String, Object?>{
          'navigation': <String, Object?>{
            'visualTheme': <String, Object?>{
              'accentHex': '#0D9488',
              'fontFamily': 'Plus Jakarta Sans',
            },
          },
          'screens': <Object?>[
            <String, Object?>{
              'id': 'scr_devis_ia',
              'code': 'SCR-002',
              'name': 'Atelier Devis Clients',
              'routeId': 'route_devis',
              'pattern': 'masterDetail',
              'primaryObjectId': 'obj_devis',
            },
          ],
        },
        'specPatch': <String, Object?>{
          // Clé destructrice ignorée par contrat additif UX : obj_devis ne doit pas disparaître.
          'removeBusinessObjectIds': <String>['obj_devis'],
          'businessObjects': <Object?>[
            <String, Object?>{
              'id': 'obj_devis',
              'name': 'Devis',
              'technicalName': 'Devis',
              'attributes': <Object?>[
                <String, Object?>{
                  'id': 'attr_signature_client',
                  'name': 'signatureClient',
                  'type': 'bool',
                  'required': false,
                  'description': 'Statut de signature électronique client',
                },
              ],
            },
            <String, Object?>{
              'id': 'obj_relance',
              'name': 'Relance client',
              'technicalName': 'RelanceClient',
              'attributes': <Object?>[
                <String, Object?>{
                  'id': 'attr_relance_id',
                  'name': 'id',
                  'type': 'uuid',
                  'required': true,
                },
              ],
            },
          ],
          'businessRules': <Object?>[
            <String, Object?>{
              'id': 'rule_rg_010',
              'code': 'RG-010',
              'title': 'Blocage modification après signature client',
              'category': 'permission',
              'targetObjectIds': <String>['obj_devis'],
            },
          ],
        },
        'stageReadyToAdvance': true,
      });

      await tester.enterText(
        find.byKey(const ValueKey('ux-chat-input')),
        'Ajoute l’écran des devis, le suivi de signature client et le thème Teal.',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('ux-chat-send')));
      await tester.pumpAndSettle();

      expect(fakeAi.callCount, 2);
      expect(controller.project!.uxSpec.screens, hasLength(2));
      expect(
        controller.project!.uxSpec.navigation.visualTheme.accentHex,
        '#0D9488',
      );
      // Vérification de l'enrichissement strictement additif du modèle métier.
      final updatedDevis = controller.project!.findBusinessObject('obj_devis');
      expect(updatedDevis, isNotNull);
      expect(
        updatedDevis!.attributes.map((a) => a.name),
        containsAll(<String>['id', 'numero', 'signatureClient']),
      );
      expect(controller.project!.findBusinessObject('obj_relance'), isNotNull);
      expect(
        controller.project!.businessRules.map((r) => r.code),
        containsAll(<String>['RG-001', 'RG-010']),
      );
      expect(controller.canUndo, isTrue);

      // 4c. Navigation vers l'étape 4 (UxReviewExportView) et vérification des onglets.
      await tester.tap(
        find.byKey(const ValueKey('ux-step-tile-uxReviewExport')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-review-export-view')),
        findsOneWidget,
      );
      // Onglet 1 (Cohérence UX) affiché par défaut : le persona Comptable n'a pas encore de parcours.
      expect(find.textContaining('Cohérence UX'), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey(
            'ux-coherence-issue-ux_jrn_uncovered_persona_persona_compta',
          ),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('COH-UX-JRN-001'), findsOneWidget);

      final review = find.byKey(const ValueKey('ux-review-export-view'));
      expect(
        find.descendant(of: review, matching: find.byType(Tab)),
        findsNWidgets(3),
      );
      expect(find.text('Catalogue exporté'), findsOneWidget);
      expect(find.text('Charte DESIGN.md'), findsNothing);

      await tester.tap(find.text('Livrables'));
      await tester.pumpAndSettle();
      final selector = find.byKey(
        const ValueKey('ux-review-deliverable-selector'),
      );
      Future<void> selectDeliverable(Finder item) async {
        await tester.tap(selector);
        await tester.pumpAndSettle();
        await tester.tap(item.last);
        await tester.pumpAndSettle();
      }

      expect(
        find.byKey(const ValueKey('ux-review-copy-sd-prompt')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Prompt Vibe Chat SuperDesigner'),
        findsWidgets,
      );

      await selectDeliverable(find.textContaining('JSON Schema & Repositories'));
      expect(
        find.byKey(const ValueKey('ux-review-copy-repos-bundle')),
        findsOneWidget,
      );

      await selectDeliverable(find.text('Spécification UX (.md)'));
      expect(
        find.byKey(const ValueKey('ux-review-copy-ux-md')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-review-open-ux-md-browser')),
        findsNothing,
      );

      await selectDeliverable(find.text('Charte DESIGN.md'));
      expect(
        find.byKey(const ValueKey('ux-review-copy-design-md')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-review-open-design-md-viewer')),
        findsOneWidget,
      );
      expect(find.textContaining('#0D9488'), findsWidgets);

      await selectDeliverable(find.text('Spécification UX (.json)'));
      expect(
        find.byKey(const ValueKey('ux-review-copy-ux-json')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-review-copy-design-md')),
        findsNothing,
      );
    },
  );

  testWidgets(
    '5. Responsive : aucun dépassement RenderFlex à 360px sur ReviewExportView et les 4 ateliers UX (+ UxStageAiChatPane à 280px)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      final project = _buildSampleProject(
        currentSpecStage: SpecForgeStage.reviewExport,
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.userJourneys,
          stageStates: <UxForgeStage, UxStageState>{
            UxForgeStage.userJourneys: UxStageState(
              stage: UxForgeStage.userJourneys,
              status: SpecStageStatus.inProgress,
              readyToAdvance: true,
              messages: [
                SpecChatMessage(
                  id: 'msg_narrow_1',
                  isUser: false,
                  text: 'Parcours prêt.',
                ),
              ],
            ),
          },
          journeys: [
            UxJourneySpec(
              id: 'jrn_narrow',
              code: 'JRN-001',
              name: 'Parcours mobile et terrain étroit',
              personaId: 'persona_chef',
              trigger: 'Notification urgente chantier',
              goal: 'Valider le devis sans défilement horizontal',
              steps: const [
                UxJourneyStep(
                  id: 'step_narrow_1',
                  order: 1,
                  title: 'Ouverture rapide fiche client',
                  actorAction: 'Sélectionne le chantier actif',
                  systemResponse: 'Charge les lignes et totaux',
                  targetRouteId: 'route_devis',
                  branchCondition: 'Plafond dépassé',
                  painPointResolved: 'Double saisie sur tableur',
                ),
              ],
            ),
          ],
          navigation: UxNavigationSpec(
            homeRouteId: 'route_devis',
            routes: [
              UxRouteNode(
                id: 'route_devis',
                path: '/gestion-des-devis',
                title: 'Gestion complète des devis artisans',
                moduleId: 'mod_devis',
                allowedPersonaIds: const ['persona_chef'],
                permissionRuleIds: const ['RG-001'],
              ),
            ],
          ),
          screens: [
            UxScreenSpec(
              id: 'scr_narrow',
              code: 'SCR-001',
              name: 'Atelier Devis Compact',
              routeId: 'route_devis',
              pattern: UxScreenPattern.masterDetail,
              primaryObjectId: 'obj_devis',
              zones: UxScreenSpec.defaultZonesForPattern(
                UxScreenPattern.masterDetail,
              ),
              actions: [
                UxScreenAction(
                  id: 'act_narrow_1',
                  label: 'Valider et transmettre le devis client',
                  hierarchy: UxActionHierarchy.primary,
                  targetRouteId: 'route_devis',
                  businessRuleIds: const ['RG-001'],
                ),
              ],
            ),
          ],
        ),
      );
      memStore.seedProject(project);
      await controller.openProject(project.id);

      Future<void> pumpConstrained(Widget child, {double width = 360}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: width, height: 820, child: child),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await pumpConstrained(ReviewExportView(controller: controller));
      await pumpConstrained(
        UxStageAiChatPane(
          controller: controller,
          chatWidthFraction: 0.3,
          onCycleChatSize: () {},
        ),
        width: 280,
      );
      await pumpConstrained(UxJourneysEditorView(controller: controller));
      await pumpConstrained(UxNavigationEditorView(controller: controller));
      await pumpConstrained(
        UxScreensEditorView(
          controller: controller,
          onJumpToSpecStage: (_, {objectId}) {},
        ),
      );
      await pumpConstrained(UxReviewExportView(controller: controller));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 360,
                height: 820,
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => UxStageAiChatPane(
                    controller: controller,
                    chatWidthFraction: 0.3,
                    onCycleChatSize: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final clearUxBtn = find.byKey(const ValueKey('ux-chat-clear-btn'));
      expect(clearUxBtn, findsOneWidget);
      await tester.tap(clearUxBtn);
      await tester.pumpAndSettle();

      final uxStageState = controller.project!.uxSpec.stageStateFor(
        UxForgeStage.userJourneys,
      );
      expect(uxStageState.messages, isEmpty);
      expect(uxStageState.readyToAdvance, isFalse);
      expect(clearUxBtn, findsNothing);
    },
  );

  testWidgets(
    '6. Onglet Repositories de UxScreensEditorView : recense les repositories manipulés, leurs liaisons, zones et cas limites',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      final employeeObj = BusinessObjectSpec(
        id: 'obj_employee',
        name: 'Salarié',
        technicalName: 'Employee',
        description: 'Compte salarié CSE authentifié via ReachFive.',
        attributes: [
          BusinessAttribute(
            id: 'attr_emp_email',
            name: 'email',
            type: BusinessAttributeType.email,
            required: true,
          ),
          BusinessAttribute(
            id: 'attr_emp_code',
            name: 'cseCode',
            type: BusinessAttributeType.string,
          ),
        ],
      );
      final bruteForceObj = BusinessObjectSpec(
        id: 'obj_bruteforce',
        name: 'Politique Force Brute',
        technicalName: 'BruteForcePolicy',
        attributes: [
          BusinessAttribute(
            id: 'attr_bf_action',
            name: 'actionCode',
            type: BusinessAttributeType.string,
            required: true,
          ),
          BusinessAttribute(
            id: 'attr_bf_status',
            name: 'status',
            type: BusinessAttributeType.string,
          ),
        ],
      );
      final unusedObj = BusinessObjectSpec(
        id: 'obj_unused',
        name: 'Audit Interne',
        technicalName: 'InternalAudit',
        attributes: [
          BusinessAttribute(
            id: 'attr_audit_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
          ),
        ],
      );

      final screenWithRepos = UxScreenSpec(
        id: 'scr_login',
        code: 'SCR-002',
        name: 'Connexion standard CSE',
        routeId: 'route_login',
        pattern: UxScreenPattern.form,
        primaryObjectId: 'obj_employee',
        zones: [
          UxScreenZoneSpec(
            zone: UxLayoutZoneName.center,
            enabled: true,
            slots: [
              UxZoneWidgetSlot(
                id: 'slot_banner',
                title: 'Guidage inline',
                kind: UxWidgetKind.statusBanner,
                businessObjectId: 'obj_bruteforce',
                attributeNames: const ['actionCode', 'status'],
              ),
              UxZoneWidgetSlot(
                id: 'slot_form',
                title: 'Identifiants CSE',
                kind: UxWidgetKind.formSection,
                attributeNames: const ['email'],
              ),
            ],
          ),
          UxScreenZoneSpec(
            zone: UxLayoutZoneName.east,
            enabled: false,
            slots: [
              UxZoneWidgetSlot(
                id: 'slot_inactive',
                title: 'Bloc inactif',
                kind: UxWidgetKind.detailCard,
                businessObjectId: 'obj_unused',
              ),
            ],
          ),
        ],
      );
      final screenEmptyAndBroken = UxScreenSpec(
        id: 'scr_broken',
        code: 'SCR-003',
        name: 'Écran avec référence cassée',
        routeId: 'route_login',
        primaryObjectId: 'obj_deleted',
      );
      final screenNoRepos = UxScreenSpec(
        id: 'scr_empty',
        code: 'SCR-004',
        name: 'Écran statique',
        routeId: 'route_login',
      );

      final project = _buildSampleProject(
        businessObjects: [employeeObj, bruteForceObj, unusedObj],
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.screenBlueprints,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_login',
            routes: [
              UxRouteNode(
                id: 'route_login',
                path: '/connexion',
                title: 'Connexion CSE',
              ),
            ],
          ),
          screens: [screenWithRepos, screenEmptyAndBroken, screenNoRepos],
        ),
      );
      memStore.seedProject(project);
      await controller.openProject(project.id);
      controller.focusUxItem(screenId: 'scr_login');

      SpecForgeStage? jumpedStage;
      String? jumpedObjectId;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UxScreensEditorView(
              controller: controller,
              onJumpToSpecStage: (stage, {objectId}) {
                jumpedStage = stage;
                jumpedObjectId = objectId;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Vérifie la présence de l'onglet Repositories (2) — obj_unused (zone inactive) est exclu.
      final repoTab = find.byKey(const ValueKey('ux-screen-repositories-tab'));
      expect(repoTab, findsOneWidget);
      expect(find.text('Repositories (2)'), findsOneWidget);

      await tester.tap(repoTab);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-screen-repo-card-employee')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-screen-repo-card-brute_force_policy')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-screen-repo-card-internal_audit')),
        findsNothing,
      );
      expect(find.text('employee.employees'), findsOneWidget);
      expect(
        find.text('brute_force_policy.brute_force_policies'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-screen-repos-schema-viewer-btn')),
        findsOneWidget,
      );

      // Clic sur « Ouvrir l’objet métier » pour le repository secondaire.
      await tester.tap(
        find.byKey(
          const ValueKey('ux-screen-repo-jump-obj-btn-brute_force_policy'),
        ),
      );
      await tester.pumpAndSettle();
      expect(jumpedStage, SpecForgeStage.businessObjects);
      expect(jumpedObjectId, 'obj_bruteforce');

      // Clic sur le badge de zone d'un bloc consommateur -> retour sur Zones & Blueprint.
      await tester.tap(
        find.byKey(
          const ValueKey(
            'ux-screen-repo-usage-zone-brute_force_policy-slot_banner',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-screen-zone-blueprint')),
        findsOneWidget,
      );

      // Vérifie le cas référence cassée (SCR-003).
      await tester.tap(
        find.byKey(const ValueKey('ux-screen-master-card-scr_broken')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Repositories (1)'), findsOneWidget);
      await tester.tap(repoTab);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-screen-repos-broken-banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-screen-repo-broken-chip-obj_deleted')),
        findsOneWidget,
      );

      // Vérifie l'état vide (SCR-004).
      await tester.tap(
        find.byKey(const ValueKey('ux-screen-master-card-scr_empty')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Repositories (0)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ux-screen-repos-empty-card')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    '7. Onglet États UX de UxScreensEditorView : gestion des règles de lecture seule en liste avec ajout filtrable et suppression',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      final rgValidated = BusinessRuleSpec(
        id: 'rule_rg_001',
        code: 'RG-001',
        title: 'Devis validé en lecture seule',
        category: BusinessRuleCategory.stateTransition,
        condition: 'statut == VALIDATED',
        effect: 'Interdire toute modification des lignes',
      );
      final rgAudit = BusinessRuleSpec(
        id: 'rule_rg_002',
        code: 'RG-002',
        title: 'Accès auditeur lecture seule',
        category: BusinessRuleCategory.permission,
      );

      final screen = UxScreenSpec(
        id: 'scr_devis_states',
        code: 'SCR-010',
        name: 'Fiche devis',
        routeId: 'route_devis',
        states: UxScreenStatesSpec(
          readOnlyRuleIds: const ['RG-999'],
        ),
      );

      final project = _buildSampleProject(
        businessRules: [rgValidated, rgAudit],
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.screenBlueprints,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_devis',
            routes: [
              UxRouteNode(
                id: 'route_devis',
                path: '/devis',
                title: 'Devis',
              ),
            ],
          ),
          screens: [screen],
        ),
      );
      memStore.seedProject(project);
      await controller.openProject(project.id);
      controller.focusUxItem(screenId: 'scr_devis_states');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: UxScreensEditorView(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      // Bascule sur l'onglet États UX.
      await tester.tap(find.text('États UX'));
      await tester.pumpAndSettle();

      // La règle cassée RG-999 est affichée en liste avec badge d'anomalie.
      expect(find.text('Règles de lecture seule (1)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ux-readonly-broken-rule-badge-RG-999')),
        findsOneWidget,
      );

      // Suppression de la référence cassée -> retour à l'état vide.
      final deleteBrokenBtn = find.byKey(
        const ValueKey('ux-readonly-rule-delete-RG-999'),
      );
      await tester.ensureVisible(deleteBrokenBtn);
      await tester.tap(deleteBrokenBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-readonly-rules-empty-box')),
        findsOneWidget,
      );
      expect(
        controller.project!.uxSpec.screens.first.states.readOnlyRuleIds,
        isEmpty,
      );

      // Ajout d'une règle via la modale filtrable.
      final addBtn = find.byKey(const ValueKey('ux-add-readonly-rule-btn'));
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('ux-readonly-rule-search-field')),
        'validé',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-readonly-picker-rule-rule_rg_001')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-readonly-picker-rule-rule_rg_002')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('ux-readonly-picker-rule-rule_rg_001')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('ux-readonly-rule-dialog-add-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-readonly-rule-tile-rule_rg_001')),
        findsOneWidget,
      );
      expect(find.text('Règles de lecture seule (1)'), findsOneWidget);
      expect(
        controller.project!.uxSpec.screens.first.states.readOnlyRuleIds,
        equals(<String>['RG-001']),
      );
    },
  );

  testWidgets(
    '8. Onglet Actions & RG : affiche description, commande/issues Event Storming, saut vers Event Storming et édition dans la modale',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      final es = EventStormingSpec(
        documents: [
          EventStormDocument(
            id: 'auth-cse',
            meta: const EventStormMeta(
              domain: 'OpenCE',
              boundedContext: 'Authentification',
              date: '2026-12-12',
            ),
            flow: [
              EventStormStep(
                step: 2,
                command: EventStormCommand(
                  name: 'Authentifier le salarié',
                  payload: const ['email', 'password'],
                ),
                outcomes: [
                  EventStormOutcome(
                    condition: 'Succès OIDC',
                    isError: false,
                    domainEvent: EventStormDomainEvent(
                      id: 'EVT-02A',
                      name: 'Session ouverte',
                    ),
                  ),
                  EventStormOutcome(
                    condition: 'Force brute détectée',
                    isError: true,
                    domainEvent: EventStormDomainEvent(
                      id: 'EVT-02B',
                      name: 'Compte bloqué',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final screen = UxScreenSpec(
        id: 'scr_login_es',
        code: 'SCR-002',
        name: 'Connexion standard',
        routeId: 'route_login',
        actions: [
          UxScreenAction(
            id: 'act_login',
            label: 'Se connecter',
            hierarchy: UxActionHierarchy.primary,
            description: 'Vérifie les identifiants et ouvre la session 30j.',
            eventStormStepRef: 'auth-cse#2',
          ),
          UxScreenAction(
            id: 'act_broken_es',
            label: 'Action orpheline',
            hierarchy: UxActionHierarchy.secondary,
            eventStormStepRef: 'auth-cse#99',
          ),
        ],
      );

      final project = _buildSampleProject(
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.screenBlueprints,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_login',
            routes: [
              UxRouteNode(
                id: 'route_login',
                path: '/connexion',
                title: 'Connexion',
              ),
            ],
          ),
          screens: [screen],
        ),
      ).copyWith(eventStorming: es);
      memStore.seedProject(project);
      await controller.openProject(project.id);
      controller.focusUxItem(screenId: 'scr_login_es');

      SpecForgeStage? jumpedStage;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UxScreensEditorView(
              controller: controller,
              onJumpToSpecStage: (stage, {objectId}) {
                jumpedStage = stage;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Bouton Pont Métier : Event Storming ↗ présent dans la barre supérieure.
      expect(
        find.byKey(const ValueKey('ux-jump-to-event-storming-btn')),
        findsOneWidget,
      );

      // Ouvre l'onglet Actions & RG.
      await tester.tap(find.text('Actions & RG (2)'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-action-description-act_login')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-action-event-storm-box-act_login')),
        findsOneWidget,
      );
      expect(find.text('CMD · Authentifier le salarié'), findsOneWidget);
      expect(find.text('EVT-02A · Session ouverte'), findsOneWidget);
      expect(find.text('EVT-02B · Compte bloqué'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ux-action-broken-es-badge-act_broken_es')),
        findsOneWidget,
      );

      // Clic sur le saut Event Storming ↗ -> focus exact document + étape.
      await tester.tap(
        find.byKey(const ValueKey('ux-action-jump-es-btn-act_login')),
      );
      await tester.pumpAndSettle();
      expect(jumpedStage, SpecForgeStage.eventStorming);
      expect(controller.focusedEventStormFlowId, 'auth-cse');
      expect(controller.focusedEventStormNodeId, '2');

      // Ajout d'une nouvelle action liée à Event Storming via la modale.
      await tester.tap(find.byKey(const ValueKey('ux-add-screen-action-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('ux-action-description-field')),
        'Déclenche la tentative de connexion depuis la modale.',
      );
      await tester.tap(
        find.byKey(const ValueKey('ux-action-event-storm-dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('#2 · Authentifier le salarié').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ux-action-save-btn')));
      await tester.pumpAndSettle();

      final actions = controller.project!.uxSpec.screens.first.actions;
      expect(actions, hasLength(3));
      expect(actions.last.label, 'Authentifier le salarié');
      expect(
        actions.last.description,
        'Déclenche la tentative de connexion depuis la modale.',
      );
      expect(actions.last.eventStormStepRef, 'auth-cse#2');
    },
  );

  testWidgets(
    '9. Badges cliquables (RG, EVT, Agrégat, Objet métier, Persona, EXF) ouvrent le wizard métier associé et ciblent la règle RG',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      final employeeObj = BusinessObjectSpec(
        id: 'obj_employee',
        name: 'Salarié',
        technicalName: 'Employee',
        attributes: [
          BusinessAttribute(id: 'a_email', name: 'email'),
        ],
      );
      final rg001 = BusinessRuleSpec(
        id: 'rule_rg_001',
        code: 'RG-001',
        title: 'Authentification OIDC obligatoire',
        targetObjectIds: const ['obj_employee'],
      );
      final rg002 = BusinessRuleSpec(
        id: 'rule_rg_002',
        code: 'RG-002',
        title: 'Compte bloqué lecture seule',
        targetObjectIds: const ['obj_employee'],
      );

      final es = EventStormingSpec(
        documents: [
          EventStormDocument(
            id: 'auth-cse',
            meta: const EventStormMeta(
              domain: 'OpenCE',
              boundedContext: 'Authentification',
              date: '2026-12-12',
            ),
            catalog: EventStormCatalog(
              aggregates: const [
                EventStormCatalogItem(id: 'AGG-01', name: 'Salarié'),
              ],
            ),
            flow: [
              EventStormStep(
                step: 3,
                aggregate: 'AGG-01',
                command: EventStormCommand(name: 'Authentifier le salarié'),
                outcomes: [
                  EventStormOutcome(
                    condition: 'Succès',
                    isError: false,
                    domainEvent: EventStormDomainEvent(
                      id: 'EVT-03A',
                      name: 'Jeton délivré',
                    ),
                  ),
                  EventStormOutcome(
                    condition: 'Échec',
                    isError: true,
                    domainEvent: EventStormDomainEvent(
                      id: 'EVT-03B',
                      name: 'Compte bloqué',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final screen = UxScreenSpec(
        id: 'scr_badges',
        code: 'SCR-002',
        name: 'Connexion CSE',
        routeId: 'route_login',
        primaryObjectId: 'obj_employee',
        personaIds: const ['persona_chef'],
        requirementIds: const ['req_1'],
        actions: [
          UxScreenAction(
            id: 'act_login',
            label: 'Se connecter',
            hierarchy: UxActionHierarchy.primary,
            eventStormStepRef: 'auth-cse#3',
            businessRuleIds: const ['RG-001'],
          ),
        ],
        states: UxScreenStatesSpec(readOnlyRuleIds: const ['RG-002']),
      );

      final project = _buildSampleProject(
        businessObjects: [employeeObj],
        businessRules: [rg001, rg002],
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.screenBlueprints,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_login',
            routes: [
              UxRouteNode(
                id: 'route_login',
                path: '/connexion',
                title: 'Connexion',
              ),
            ],
          ),
          screens: [screen],
        ),
      ).copyWith(eventStorming: es);
      memStore.seedProject(project);
      await controller.openProject(project.id);
      controller.focusUxItem(screenId: 'scr_badges');

      final jumps = <(SpecForgeStage, String?)>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UxScreensEditorView(
              controller: controller,
              onJumpToSpecStage: (stage, {objectId}) {
                jumps.add((stage, objectId));
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En-tête : objet principal + persona + EXF.
      await tester.tap(
        find.byKey(const ValueKey('ux-screen-header-object-badge-obj_employee')),
      );
      await tester.tap(
        find.byKey(
          const ValueKey('ux-screen-header-persona-badge-persona_chef'),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('ux-screen-header-req-badge-req_1')),
      );
      await tester.pumpAndSettle();
      expect(
        jumps,
        equals(<(SpecForgeStage, String?)>[
          (SpecForgeStage.businessObjects, 'obj_employee'),
          (SpecForgeStage.vision, null),
          (SpecForgeStage.specifications, null),
        ]),
      );

      // Onglet Actions & RG : EVT, Agrégat (résolu vers Objets métiers) et RG.
      jumps.clear();
      await tester.tap(find.text('Actions & RG (1)'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('ux-action-es-evt-badge-act_login-EVT-03B')),
      );
      await tester.pumpAndSettle();
      expect(jumps.last, (SpecForgeStage.eventStorming, null));
      expect(controller.focusedEventStormFlowId, 'auth-cse');
      expect(controller.focusedEventStormNodeId, '3');

      await tester.tap(
        find.byKey(const ValueKey('ux-action-es-agg-badge-act_login')),
      );
      await tester.pumpAndSettle();
      expect(jumps.last, (SpecForgeStage.businessObjects, 'obj_employee'));

      await tester.tap(
        find.byKey(const ValueKey('ux-action-rule-badge-act_login-rule_rg_001')),
      );
      await tester.pumpAndSettle();
      expect(jumps.last, (SpecForgeStage.businessRules, null));
      expect(controller.focusedBusinessRuleId, 'rule_rg_001');

      // Onglet États UX : badge RG cliquable.
      await tester.tap(find.text('États UX'));
      await tester.pumpAndSettle();
      final roBadge = find.byKey(
        const ValueKey('ux-readonly-rule-badge-rule_rg_002'),
      );
      await tester.ensureVisible(roBadge);
      await tester.tap(roBadge);
      await tester.pumpAndSettle();
      expect(jumps.last, (SpecForgeStage.businessRules, null));
      expect(controller.focusedBusinessRuleId, 'rule_rg_002');

      // Onglet Repositories : badge RG cliquable.
      await tester.tap(find.byKey(const ValueKey('ux-screen-repositories-tab')));
      await tester.pumpAndSettle();
      final repoRuleBadge = find.byKey(
        const ValueKey('ux-screen-repo-rule-employee-rule_rg_001'),
      );
      await tester.ensureVisible(repoRuleBadge);
      await tester.tap(repoRuleBadge);
      await tester.pumpAndSettle();
      expect(jumps.last, (SpecForgeStage.businessRules, null));
      expect(controller.focusedBusinessRuleId, 'rule_rg_001');

      // Vérifie que BusinessRulesEditorView affiche toutes les règles, met en évidence RG-001
      // et la fait clignoter pendant 3 secondes puis s'arrête proprement.
      controller.triggerFocusHighlight('rule:rule_rg_001');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BusinessRulesEditorView(controller: controller)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('business-rules-focused-rule-chip')),
        findsOneWidget,
      );
      expect(find.text('Authentification OIDC obligatoire'), findsOneWidget);
      expect(find.text('Compte bloqué lecture seule'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('spec-focus-highlight-active')),
        findsOneWidget,
      );

      // Après 3 secondes, le clignotement s'arrête proprement.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('spec-focus-highlight-active')),
        findsNothing,
      );
    },
  );

  testWidgets(
    '10. Bouton retour AppBar (←) dans SpecForgeShell revient exactement à la page, écran et onglet UX après un clic sur EVT, RG ou Route',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final memStore = _MemorySpecProjectStore();
      final controller = _createController(store: memStore);
      addTearDown(controller.dispose);

      final employeeObj = BusinessObjectSpec(
        id: 'obj_employee',
        name: 'Salarié',
        technicalName: 'Employee',
        attributes: [BusinessAttribute(id: 'a_email', name: 'email')],
      );
      final rg001 = BusinessRuleSpec(
        id: 'rule_rg_001',
        code: 'RG-001',
        title: 'Authentification OIDC obligatoire',
        targetObjectIds: const ['obj_employee'],
      );
      final es = EventStormingSpec(
        documents: [
          EventStormDocument(
            id: 'auth-cse',
            meta: const EventStormMeta(
              domain: 'OpenCE',
              boundedContext: 'Authentification',
              date: '2026-12-12',
            ),
            flow: [
              EventStormStep(
                step: 3,
                command: EventStormCommand(name: 'Authentifier le salarié'),
                domainEvent: EventStormDomainEvent(
                  id: 'EVT-03A',
                  name: 'Jeton délivré',
                ),
              ),
            ],
          ),
        ],
      );

      final project = _buildSampleProject(
        businessObjects: [employeeObj],
        businessRules: [rg001],
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.screenBlueprints,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_login',
            routes: [
              UxRouteNode(
                id: 'route_login',
                path: '/connexion',
                title: 'Connexion',
              ),
            ],
          ),
          screens: [
            UxScreenSpec(
              id: 'scr_first',
              code: 'SCR-001',
              name: 'Accueil',
              routeId: 'route_login',
            ),
            UxScreenSpec(
              id: 'scr_login',
              code: 'SCR-002',
              name: 'Connexion CSE',
              routeId: 'route_login',
              primaryObjectId: 'obj_employee',
              actions: [
                UxScreenAction(
                  id: 'act_login',
                  label: 'Se connecter',
                  hierarchy: UxActionHierarchy.primary,
                  eventStormStepRef: 'auth-cse#3',
                  businessRuleIds: const ['RG-001'],
                ),
              ],
            ),
          ],
        ),
      ).copyWith(eventStorming: es);
      memStore.seedProject(project);
      await controller.openProject(project.id);
      controller.focusUxItem(screenId: 'scr_login');

      await tester.pumpWidget(
        MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
      );
      await tester.pumpAndSettle();

      // Ouvre le Wizard UX depuis le menu Spec (arrive sur Écrans / SCR-002).
      await tester.tap(find.byKey(const ValueKey('spec-link-ux_wizard')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-screens-editor-view')),
        findsOneWidget,
      );

      // Sélectionne l'onglet Actions & RG.
      await tester.tap(find.text('Actions & RG (1)'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-action-event-storm-box-act_login')),
        findsOneWidget,
      );

      // 1. Clic sur le badge EVT -> arrive dans Event Storming, puis ← revient à SCR-002 (Actions & RG).
      await tester.tap(
        find.byKey(const ValueKey('ux-action-es-evt-badge-act_login-EVT-03A')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('event-storming-editor-view')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-screens-editor-view')),
        findsOneWidget,
      );
      expect(controller.focusedScreenId, 'scr_login');
      expect(
        find.byKey(const ValueKey('ux-action-event-storm-box-act_login')),
        findsOneWidget,
      );

      // 2. Clic sur le badge RG-001 -> arrive dans Règles de gestion ciblée, puis ← revient à SCR-002 (Actions & RG).
      await tester.tap(
        find.byKey(const ValueKey('ux-action-rule-badge-act_login-rule_rg_001')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('business-rules-focused-rule-chip')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-screens-editor-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-action-event-storm-box-act_login')),
        findsOneWidget,
      );

      // 3. Clic sur le badge Route en en-tête -> arrive dans Navigation UX, puis ← revient à SCR-002 (Actions & RG).
      await tester.tap(
        find.byKey(const ValueKey('ux-screen-header-route-badge-scr_login')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UxNavigationEditorView), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-screens-editor-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-action-event-storm-box-act_login')),
        findsOneWidget,
      );

      // 4. Un nouveau clic sur ← (pile vide) revient normalement au menu Spec.
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-spec-menu-view')),
        findsOneWidget,
      );
    },
  );
}
