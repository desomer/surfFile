import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryProjectStore extends SpecProjectStore {
  _MemoryProjectStore() : super(Directory('memory_uc_tab_store'));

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
  _MemoryGlossaryStore() : super(Directory('memory_uc_tab_store'));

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
  _MemoryModelDictStore() : super(Directory('memory_uc_tab_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore() : super(Directory('memory_uc_tab_store'));

  @override
  Future<DomainCatalog> load() async => DomainCatalog.empty;

  @override
  Future<void> save(DomainCatalog catalog) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_uc_tab_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_uc_tab_store'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _NoopAiService implements SpecAiService {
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

Future<SpecForgeController> _createController(SpecForgeProject project) async {
  final store = _MemoryProjectStore();
  await store.saveProject(project);
  final controller = SpecForgeController(
    store: store,
    aiService: _NoopAiService(),
    glossaryStore: _MemoryGlossaryStore(),
    modelDictionaryStore: _MemoryModelDictStore(),
    domainCatalogStore: _MemoryDomainCatalogStore(),
    enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
    adrCatalogStore: _MemoryAdrCatalogStore(),
  );
  await controller.initialize();
  await controller.openProject(project.id);
  return controller;
}

SpecForgeProject _sampleProject({List<UseCaseSpec>? useCases}) {
  final now = DateTime.utc(2026, 11, 28);
  return SpecForgeProject(
    id: 'proj_uc_cards',
    name: 'OrderHub',
    initialIdea: 'Gestion de commandes B2B',
    createdAt: now,
    updatedAt: now,
    vision: SpecVision(
      personas: [
        SpecPersona(
          id: 'persona_adv',
          name: 'Claire Martin',
          role: 'Gestionnaire ADV',
        ),
        SpecPersona(id: 'persona_client', name: 'Client B2B', role: 'Acheteur'),
      ],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      useCases:
          useCases ??
          [
            UseCaseSpec(
              id: 'uc_validate_order',
              title: 'Valider une commande client',
              actorId: 'persona_adv',
              preconditions: const [
                'La commande est au statut Brouillon',
                'Au moins une ligne produit est renseignée',
              ],
              mainFlow: const [
                '1. L’acteur sélectionne la commande dans la file ADV',
                '2. Le système vérifie la disponibilité du stock et le plafond',
                '3. La commande est confirmée et horodatée',
              ],
              alternativeFlows: const [
                '2a. Stock insuffisant : blocage et proposition de reliquat',
                'Plafond dépassé : escalade vers le responsable financier',
              ],
              postconditions: const [
                'La commande passe au statut Validée',
                'Le stock est réservé',
              ],
            ),
            UseCaseSpec(
              id: 'uc_cancel_order',
              title: 'Annuler une commande',
              actorId: 'persona_client',
              mainFlow: const ['Demander l’annulation depuis l’espace client'],
              postconditions: const ['La commande est annulée'],
            ),
          ],
    ),
    uxSpec: UxForgeSpec(
      journeys: [
        UxJourneySpec(
          id: 'jrn_1',
          code: 'JRN-001',
          name: 'Validation commande',
          useCaseIds: const ['uc_validate_order'],
        ),
      ],
    ),
    qaSpec: QaForgeSpec(
      features: [
        GherkinFeatureSpec(
          id: 'feat_1',
          code: 'BDD-001',
          title: 'Validation',
          scenarios: [
            GherkinScenarioSpec(
              id: 'scn_1',
              code: 'SCN-001',
              title: 'Validation nominale',
              useCaseIds: const ['uc_validate_order'],
            ),
          ],
        ),
      ],
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'affiche des cartes riches (acteur, étapes, alternatives, postconditions, traçabilité) et le dialogue d’aide philosophie',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = await _createController(_sampleProject());
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) =>
                  SpecificationsEditorView(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Bascule sur l'onglet Capacités fonctionnelles
        await tester.tap(find.text('Capacités fonctionnelles (2)'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('spec-use-cases-tab')), findsOneWidget);
      expect(find.byKey(const ValueKey('spec-uc-master-pane')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('spec-uc-master-split-handle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('spec-uc-tile-uc_validate_order')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('spec-uc-tile-uc_cancel_order')),
        findsOneWidget,
      );
      // Premier cas d'usage sélectionné et affiché déplié dans le panneau détail
      expect(
        find.byKey(const ValueKey('spec-uc-detail-pane-uc_validate_order')),
        findsOneWidget,
      );
      expect(find.text('Claire Martin · Gestionnaire ADV'), findsOneWidget);
      expect(find.text('Préconditions'), findsOneWidget);
      expect(
        find.text('L’acteur sélectionne la commande dans la file ADV'),
        findsOneWidget,
      );
      expect(find.text('Scénarios alternatifs & cas d’erreur'), findsOneWidget);
      expect(find.text('2a'), findsOneWidget);
      expect(
        find.text('Stock insuffisant : blocage et proposition de reliquat'),
        findsOneWidget,
      );
      expect(find.text('Alt 2'), findsOneWidget);
      expect(find.text('Postconditions · Résultat garanti'), findsOneWidget);
      expect(find.text('1 parcours UX'), findsOneWidget);
      expect(find.text('1 scénario Gherkin'), findsOneWidget);

      // Repliage / dépliage de la carte sélectionnée
      await tester.tap(
        find.byKey(const ValueKey('spec-uc-header-uc_validate_order')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Préconditions'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('spec-uc-header-uc_validate_order')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Préconditions'), findsOneWidget);

      // Sélection du 2e cas d'usage dans le panneau central
      await tester.tap(
        find.byKey(const ValueKey('spec-uc-tile-uc_cancel_order')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-uc-detail-pane-uc_cancel_order')),
        findsOneWidget,
      );
      expect(
        find.text('Demander l’annulation depuis l’espace client'),
        findsOneWidget,
      );

      // Redimensionnement du panneau central via la poignée SpecSplitHandle
      final initialMasterWidth = tester
          .getSize(find.byKey(const ValueKey('spec-uc-master-pane')))
          .width;
      await tester.drag(
        find.byKey(const ValueKey('spec-uc-master-split-handle')),
        const Offset(80, 0),
      );
      await tester.pumpAndSettle();
      final resizedMasterWidth = tester
          .getSize(find.byKey(const ValueKey('spec-uc-master-pane')))
          .width;
      expect(resizedMasterWidth, greaterThan(initialMasterWidth + 40));
      expect(
        controller.panelWidth(SpecForgeController.useCasesMasterPanelKey),
        isNotNull,
      );

      // Filtre par acteur
      await tester.tap(find.widgetWithText(FilterChip, 'Client B2B'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-uc-tile-uc_cancel_order')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('spec-uc-tile-uc_validate_order')),
        findsNothing,
      );

      // Ouverture du dialogue d'aide philosophie
      await tester.tap(
        find.byKey(const ValueKey('spec-uc-philosophy-help-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-uc-philosophy-help-dialog')),
        findsOneWidget,
      );
      expect(
        find.text('Capacités fonctionnelles vs Event Storming : deux philosophies'),
        findsOneWidget,
      );
      expect(
        find.text('Deux lunettes complémentaires sur le même métier'),
        findsOneWidget,
      );
      expect(
        find.text('Centré Utilisateur & Contrat fonctionnel'),
        findsOneWidget,
      );
      expect(
        find.text('Centré Temps, Causalité & Bounded Contexts'),
        findsOneWidget,
      );

      await tester.tap(find.text('Compris'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-uc-philosophy-help-dialog')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'permet de créer et modifier une capacité fonctionnelle depuis l’onglet Capacités fonctionnelles',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = await _createController(
        _sampleProject(useCases: const []),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) =>
                  SpecificationsEditorView(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Capacités fonctionnelles (0)'));
      await tester.pumpAndSettle();

      // État vide enrichi avec accès au guide philosophie
      expect(
        find.text('Aucune capacité fonctionnelle formalisée'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('spec-uc-philosophy-help-btn')),
        findsOneWidget,
      );

      // Création d'un cas d'usage
      await tester.tap(find.byKey(const ValueKey('spec-uc-add-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('spec-uc-title-field')),
        'Émettre un avoir client',
      );
      await tester.enterText(
        find.byKey(const ValueKey('spec-uc-preconditions-field')),
        'La facture est émise',
      );
      await tester.enterText(
        find.byKey(const ValueKey('spec-uc-mainflow-field')),
        'Sélectionner la facture\nGénérer l’avoir',
      );
      await tester.enterText(
        find.byKey(const ValueKey('spec-uc-altflows-field')),
        '1a. Facture déjà soldée : demande de validation manager',
      );
      await tester.enterText(
        find.byKey(const ValueKey('spec-uc-postconditions-field')),
        'L’avoir PDF est envoyé au client',
      );

      await tester.tap(find.byKey(const ValueKey('spec-uc-save-btn')));
      await tester.pumpAndSettle();

      expect(controller.project!.cahierDesCharges.useCases, hasLength(1));
      expect(find.text('Émettre un avoir client'), findsAtLeastNWidgets(1));
      expect(find.text('1a'), findsOneWidget);
      expect(find.text('L’avoir PDF est envoyé au client'), findsOneWidget);

      // Édition du cas d'usage nouvellement créé
      final createdId = controller.project!.cahierDesCharges.useCases.first.id;
      await tester.tap(find.byKey(ValueKey('spec-uc-edit-$createdId')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('spec-uc-title-field')),
        'Émettre un avoir client vérifié',
      );
      await tester.tap(find.byKey(const ValueKey('spec-uc-save-btn')));
      await tester.pumpAndSettle();

      expect(
        find.text('Émettre un avoir client vérifié'),
        findsAtLeastNWidgets(1),
      );
    },
  );

  testWidgets('s’affiche sans débordement en thème sombre et largeur étroite', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(540, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final controller = await _createController(_sampleProject());
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => SpecificationsEditorView(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final useCasesTab = find.byKey(const ValueKey('spec-cdc-uc-tab'));
    await tester.ensureVisible(useCasesTab);
    await tester.pumpAndSettle();
    await tester.tap(useCasesTab);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('spec-uc-master-pane')), findsOneWidget);
    expect(find.text('Préconditions'), findsOneWidget);

    // Repliage puis dépliage en largeur étroite
    await tester.tap(
      find.byKey(const ValueKey('spec-uc-header-uc_validate_order')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Préconditions'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('spec-uc-philosophy-help-btn')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('spec-uc-philosophy-help-dialog')),
      findsOneWidget,
    );
  });

  testWidgets(
    'ajoute et édite un module et une ENF depuis les boutons du Cahier d’exigence',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = await _createController(
        _sampleProject(useCases: const <UseCaseSpec>[]),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) =>
                  SpecificationsEditorView(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ajout d'un module
      await tester.tap(find.byKey(const ValueKey('spec-cdc-add-module-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('spec-module-name-field')),
        'Arborescence analytique',
      );
      await tester.enterText(
        find.byKey(const ValueKey('spec-module-desc-field')),
        'Structure budgétaire à 4 niveaux',
      );
      await tester.tap(find.byKey(const ValueKey('spec-module-save-btn')));
      await tester.pumpAndSettle();

      expect(controller.project!.cahierDesCharges.modules, hasLength(1));
      expect(
        controller.project!.cahierDesCharges.modules.first.name,
        'Arborescence analytique',
      );
      expect(find.text('Modules (1)'), findsOneWidget);

      // Navigation vers Modules et édition
      await tester.tap(find.text('Modules (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Arborescence analytique'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('spec-module-name-field')),
        'Arborescence analytique V2',
      );
      await tester.tap(find.byKey(const ValueKey('spec-module-save-btn')));
      await tester.pumpAndSettle();

      expect(
        controller.project!.cahierDesCharges.modules.first.name,
        'Arborescence analytique V2',
      );
      expect(find.text('Arborescence analytique V2'), findsOneWidget);

      // Ajout d'une ENF
      await tester.tap(find.byKey(const ValueKey('spec-cdc-add-nfr-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('spec-nfr-title-field')),
        'Temps de réponse API',
      );
      await tester.enterText(
        find.byKey(const ValueKey('spec-nfr-desc-field')),
        'Latence p95 sous charge nominale',
      );
      await tester.enterText(
        find.byKey(const ValueKey('spec-nfr-metric-field')),
        '< 200 ms p95',
      );
      await tester.tap(find.byKey(const ValueKey('spec-nfr-save-btn')));
      await tester.pumpAndSettle();

      expect(
        controller.project!.cahierDesCharges.nonFunctionalRequirements,
        hasLength(1),
      );
      final enf =
          controller.project!.cahierDesCharges.nonFunctionalRequirements.first;
      expect(enf.code, 'ENF-001');
      expect(enf.title, 'Temps de réponse API');
      expect(enf.targetMetric, '< 200 ms p95');
      expect(find.text('Non fonctionnel (1)'), findsOneWidget);

      // Navigation vers Non fonctionnel et édition
      await tester.tap(find.text('Non fonctionnel (1)'));
      await tester.pumpAndSettle();
      expect(
        find.text('ENF-001 · Temps de réponse API (Performance)'),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('spec-nfr-title-field')),
        'Temps de réponse API critique',
      );
      await tester.tap(find.byKey(const ValueKey('spec-nfr-save-btn')));
      await tester.pumpAndSettle();

      expect(
        controller
            .project!
            .cahierDesCharges
            .nonFunctionalRequirements
            .first
            .title,
        'Temps de réponse API critique',
      );
      expect(
        find.text('ENF-001 · Temps de réponse API critique (Performance)'),
        findsOneWidget,
      );
    },
  );

  testWidgets('l’état dans le SI se modifie par exigence ou en lot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final project = _sampleProject().copyWith(
      cahierDesCharges: SpecCahierDesCharges(
        functionalRequirements: [
          FunctionalRequirement(id: 'r1', code: 'EXF-001', title: 'Un'),
          FunctionalRequirement(id: 'r2', code: 'EXF-002', title: 'Deux'),
        ],
      ),
    );
    final controller = await _createController(project);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => SpecificationsEditorView(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('spec-req-bulk-state')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Existant').last);
    await tester.pumpAndSettle();
    expect(controller.project!.implementationStates, {
      'r1': ImplementationState.existing,
      'r2': ImplementationState.existing,
    });

    await tester.tap(find.byKey(const ValueKey('spec-state-r2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('À modifier').last);
    await tester.pumpAndSettle();
    expect(
      controller.project!.implementationStateOf('r2'),
      ImplementationState.toModify,
    );
    expect(
      controller.project!.implementationStateOf('r1'),
      ImplementationState.existing,
    );
  });
}
