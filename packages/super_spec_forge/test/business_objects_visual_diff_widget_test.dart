import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/workspace/business_objects/business_object_inspector_panes.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_visual_diff_ui_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  void seed(SpecForgeProject project) {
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
  Future<List<SpecProjectSummary>> listProjects() async => <SpecProjectSummary>[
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

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_visual_diff_ui_store'));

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
  _MemoryCompanyGlossaryStore()
    : super(Directory('memory_visual_diff_ui_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async =>
      const <SpecChatMessage>[];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore()
    : super(Directory('memory_visual_diff_ui_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryRateCardStore extends EnterpriseRateCardStore {
  _MemoryRateCardStore() : super(Directory('memory_visual_diff_ui_store'));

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

BusinessObjectSpec _buildReferenceVehicule({String id = 'obj_vehicule'}) =>
    BusinessObjectSpec(
      id: id,
      name: 'Véhicule',
      technicalName: 'Vehicule',
      description: 'Véhicule du référentiel parc automobile.',
      aggregateRoot: true,
      attributes: <BusinessAttribute>[
        BusinessAttribute(
          id: 'attr_veh_id',
          name: 'id',
          type: BusinessAttributeType.uuid,
          required: true,
          unique: true,
        ),
        BusinessAttribute(
          id: 'attr_veh_immat',
          name: 'immatriculation',
          type: BusinessAttributeType.string,
          required: true,
          unique: true,
        ),
        BusinessAttribute(
          id: 'attr_veh_autonomie',
          name: 'autonomieKm',
          type: BusinessAttributeType.integer,
          required: true,
          description: 'Autonomie homologuée WLTP en kilomètres.',
        ),
        BusinessAttribute(
          id: 'attr_veh_code_interne',
          name: 'codeInterne',
          type: BusinessAttributeType.string,
          required: false,
          description: 'Ancien code comptable interne.',
        ),
      ],
    );

BusinessObjectSpec _buildFeat2Vehicule() => BusinessObjectSpec(
  id: 'obj_vehicule',
  name: 'Véhicule',
  technicalName: 'Vehicule',
  description: 'Véhicule du référentiel parc automobile.',
  aggregateRoot: true,
  attributes: <BusinessAttribute>[
    BusinessAttribute(
      id: 'attr_veh_id',
      name: 'id',
      type: BusinessAttributeType.uuid,
      required: true,
      unique: true,
    ),
    BusinessAttribute(
      id: 'attr_veh_immat',
      name: 'immatriculation',
      type: BusinessAttributeType.string,
      required: true,
      unique: true,
    ),
    BusinessAttribute(
      id: 'attr_veh_autonomie',
      name: 'autonomieKm',
      type: BusinessAttributeType.number,
      required: true,
      description: 'Autonomie homologuée WLTP en kilomètres.',
    ),
    BusinessAttribute(
      id: 'attr_veh_gps',
      name: 'gpsTrackerId',
      type: BusinessAttributeType.string,
      required: false,
      description: 'Identifiant boîtier télématique temps réel.',
    ),
  ],
);

({DomainCatalog catalog, String vehiculeEntryId}) _buildParcAutoCatalog() {
  var contracts = DomainContracts.parse(
    'models:\n  Vehicule: model\n\ncomponents:\n\ndto:\n\nmessage:\n',
  );
  final vehiculeEntry = contracts.groups
      .expand((g) => g.children)
      .firstWhere((e) => e.name == 'Vehicule');
  contracts = contracts.withModel(
    vehiculeEntry.id,
    object: _buildReferenceVehicule(id: vehiculeEntry.id),
  );
  return (
    catalog: DomainCatalog(
      domains: <FunctionalDomain>[
        FunctionalDomain(
          id: 'dom_parc',
          domainCode: 'parc_auto',
          name: 'Parc Auto',
          contracts: contracts,
        ),
      ],
    ),
    vehiculeEntryId: vehiculeEntry.id,
  );
}

SpecForgeProject _buildMultiFeatureProject({
  required BusinessObjectSpec feat1Vehicule,
  required BusinessObjectSpec feat2Vehicule,
  SpecPortfolioStatus feat1Status = SpecPortfolioStatus.validated,
}) {
  final now = DateTime.utc(2026, 11, 28, 9, 0);
  return SpecForgeProject(
    id: 'proj_visual_diff',
    name: 'Parc Auto Connecté',
    initialIdea: 'Gestion et télématique de flotte',
    createdAt: now,
    updatedAt: now,
    initiatives: <SpecInitiative>[
      SpecInitiative(
        id: 'init_fleet',
        code: 'INIT-01',
        name: 'Plateforme Flotte',
        features: <SpecFeatureSpec>[
          SpecFeatureSpec(
            id: 'feat_01',
            code: 'FEAT-01',
            name: 'Référentiel Parc',
            status: feat1Status,
            currentStage: SpecForgeStage.businessObjects,
            businessObjects: <BusinessObjectSpec>[feat1Vehicule],
          ),
          SpecFeatureSpec(
            id: 'feat_02',
            code: 'FEAT-02',
            name: 'Télématique Temps Réel',
            status: SpecPortfolioStatus.inProgress,
            currentStage: SpecForgeStage.businessObjects,
            businessObjects: <BusinessObjectSpec>[feat2Vehicule],
          ),
        ],
      ),
    ],
    activeFeatureId: 'feat_02',
  );
}

Future<SpecForgeController> _initController({
  required SpecForgeProject project,
  required DomainCatalog catalog,
}) async {
  final projectStore = _MemorySpecProjectStore()..seed(project);
  final domainStore = _MemoryDomainCatalogStore(catalog);
  final controller = SpecForgeController(
    store: projectStore,
    domainCatalogStore: domainStore,
    glossaryStore: _MemoryCompanyGlossaryStore(),
    modelDictionaryStore: _MemoryModelDictionaryStore(),
    enterpriseRateCardStore: _MemoryRateCardStore(),
    aiService: _NoopSpecAiService(),
  );
  await controller.initialize(restoreLastProject: true);
  return controller;
}

void main() {
  testWidgets(
    'Indicateurs visuels d’écarts : badges Feature + Design simultanés, pastilles +/~ dans SuperTreeView, bannière & attributs supprimés dans l’inspecteur, carte Avant→Après d’attribut et modale 1-clic multi-sources',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final feat1Vehicule = _buildReferenceVehicule();
      final feat2Vehicule = _buildFeat2Vehicule();
      final (:catalog, :vehiculeEntryId) = _buildParcAutoCatalog();

      final controller = await _initController(
        project: _buildMultiFeatureProject(
          feat1Vehicule: feat1Vehicule,
          feat2Vehicule: feat2Vehicule,
        ),
        catalog: catalog,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessObjectsEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Les deux badges d'en-tête (Feature sœur FEAT-01 ET Domaine Design Parc Auto)
      //    ainsi que le bouton 1-clic de diff sont visibles simultanément.
      final sharedBadge = find.byKey(
        ValueKey('spec-object-shared-badge-${feat2Vehicule.id}'),
      );
      final designBadge = find.byKey(
        ValueKey('spec-object-design-sync-badge-${feat2Vehicule.id}'),
      );
      final headerOpenDiffBtn = find.byKey(
        ValueKey('spec-object-open-diff-${feat2Vehicule.id}'),
      );

      expect(sharedBadge, findsOneWidget);
      expect(designBadge, findsOneWidget);
      expect(headerOpenDiffBtn, findsOneWidget);

      expect(
        find.descendant(
          of: sharedBadge,
          matching: find.text('⚠ Impact FEAT-01'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sharedBadge, matching: find.text('Δ +1 · ~1 · -1')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: designBadge,
          matching: find.text('Design · Parc Auto · Δ +1 · ~1 · -1'),
        ),
        findsOneWidget,
      );

      // 2. Repli puis dépliage explicite de Vehicule : les marqueurs compacts `+` et `~`
      //    apparaissent dans SuperTreeView uniquement sur les attributs modifiés/ajoutés.
      final toggleBtn = find.byKey(
        ValueKey('spec-objects-repo-toggle-${feat2Vehicule.id}'),
      );
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          ValueKey('spec-tree-attr-diff-${feat2Vehicule.id}-attr_veh_gps'),
        ),
        findsNothing,
      );

      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();

      final addedTreePill = find.byKey(
        ValueKey('spec-tree-attr-diff-${feat2Vehicule.id}-attr_veh_gps'),
      );
      final modifiedTreePill = find.byKey(
        ValueKey('spec-tree-attr-diff-${feat2Vehicule.id}-attr_veh_autonomie'),
      );
      expect(addedTreePill, findsOneWidget);
      expect(modifiedTreePill, findsOneWidget);
      expect(
        find.descendant(of: addedTreePill, matching: find.text('+')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: modifiedTreePill, matching: find.text('~')),
        findsOneWidget,
      );
      // Les attributs identiques n'affichent aucune pastille parasite.
      expect(
        find.byKey(
          ValueKey('spec-tree-attr-diff-${feat2Vehicule.id}-attr_veh_id'),
        ),
        findsNothing,
      );

      // 3. BusinessObjectInspectorPane affiche la bannière de provenance/diff et la
      //    section des attributs non repris (`codeInterne`).
      final diffBanner = find.byKey(
        ValueKey('inspector-object-diff-banner-${feat2Vehicule.id}'),
      );
      final removedSection = find.byKey(
        ValueKey('inspector-removed-attrs-${feat2Vehicule.id}'),
      );
      expect(diffBanner, findsOneWidget);
      expect(
        find.descendant(
          of: diffBanner,
          matching: find.textContaining(
            'Comparé à FEAT-01 · Référentiel Parc : +1 ajout(s), ~1 modifié(s), -1 non repris',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: diffBanner,
          matching: find.text('+ 1 autre(s) source(s)'),
        ),
        findsOneWidget,
      );

      expect(removedSection, findsOneWidget);
      expect(
        find.descendant(of: removedSection, matching: find.text('codeInterne')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: removedSection,
          matching: find.text('- Non repris'),
        ),
        findsOneWidget,
      );

      // 4. Sélection de `autonomieKm` dans SuperTreeView : AttributeInspectorPane
      //    affiche AttributePropertyDiffCard avec l'écart `integer` -> `number`.
      final treePane = find.byKey(const ValueKey('spec-objects-tree-pane'));
      await tester.tap(
        find.descendant(of: treePane, matching: find.text('autonomieKm')),
      );
      await tester.pumpAndSettle();

      final attrDiffCard = find.byKey(
        const ValueKey('inspector-attr-diff-card-attr_veh_autonomie'),
      );
      expect(attrDiffCard, findsOneWidget);
      expect(
        tester.widget<AttributePropertyDiffCard>(attrDiffCard).referenceLabel,
        'FEAT-01 · Référentiel Parc',
      );
      expect(
        find.descendant(of: attrDiffCard, matching: find.text('integer')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: attrDiffCard, matching: find.text('number')),
        findsOneWidget,
      );

      // Retour à l'objet parent dans l'inspecteur.
      await tester.tap(find.text('Vehicule').first);
      await tester.pumpAndSettle();

      // 5. Ouverture 1-clic de BusinessObjectDiffDialog depuis `inspector-open-diff-btn-...`
      //    et bascule multi-sources entre FEAT-01 et Design · Parc Auto.
      final inspectorOpenDiffBtn = find.byKey(
        ValueKey('inspector-open-diff-btn-${feat2Vehicule.id}'),
      );
      expect(inspectorOpenDiffBtn, findsOneWidget);
      await tester.tap(inspectorOpenDiffBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('business-object-diff-dialog')),
        findsOneWidget,
      );
      final featTargetChip = find.byKey(
        const ValueKey('bobj-diff-target-feature:feat_01:obj_vehicule'),
      );
      final designTargetChip = find.byKey(
        ValueKey('bobj-diff-target-design:dom_parc:$vehiculeEntryId'),
      );
      expect(featTargetChip, findsOneWidget);
      expect(designTargetChip, findsOneWidget);
      expect(tester.widget<ChoiceChip>(featTargetChip).selected, isTrue);

      // Bascule sur la source Domaine Design « Parc Auto ».
      await tester.tap(designTargetChip);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(designTargetChip).selected, isTrue);
      expect(find.text('Domaine applicatif Design'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bobj-diff-close-btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('business-object-diff-dialog')),
        findsNothing,
      );

      // Vérifie également l'ouverture directe pré-ciblée sur Design au clic sur le badge Design.
      await tester.tap(designBadge);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('business-object-diff-dialog')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(
                ValueKey('bobj-diff-target-design:dom_parc:$vehiculeEntryId'),
              ),
            )
            .selected,
        isTrue,
      );
    },
  );

  testWidgets(
    'Badge Partagé · FEAT-01 · Δ ... (sans rupture validée) et ouverture directe du diff pré-ciblé sur la Feature sœur',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final feat1Vehicule = _buildReferenceVehicule();
      final feat2Vehicule = _buildFeat2Vehicule();
      final (:catalog, vehiculeEntryId: _) = _buildParcAutoCatalog();

      final controller = await _initController(
        project: _buildMultiFeatureProject(
          feat1Vehicule: feat1Vehicule,
          feat2Vehicule: feat2Vehicule,
          feat1Status: SpecPortfolioStatus.inProgress,
        ),
        catalog: catalog,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessObjectsEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sharedBadge = find.byKey(
        ValueKey('spec-object-shared-badge-${feat2Vehicule.id}'),
      );
      final designBadge = find.byKey(
        ValueKey('spec-object-design-sync-badge-${feat2Vehicule.id}'),
      );

      expect(sharedBadge, findsOneWidget);
      expect(designBadge, findsOneWidget);
      expect(
        find.descendant(
          of: sharedBadge,
          matching: find.text('Partagé · FEAT-01'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sharedBadge, matching: find.text('Δ +1 · ~1 · -1')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: designBadge,
          matching: find.text('Design · Parc Auto · Δ +1 · ~1 · -1'),
        ),
        findsOneWidget,
      );

      // Clic sur le badge Feature sœur -> ouvre BusinessObjectDiffDialog ciblé sur FEAT-01.
      await tester.tap(sharedBadge);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('business-object-diff-dialog')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(
                const ValueKey('bobj-diff-target-feature:feat_01:obj_vehicule'),
              ),
            )
            .selected,
        isTrue,
      );

      await tester.tap(find.byKey(const ValueKey('bobj-diff-close-btn')));
      await tester.pumpAndSettle();

      // Vérifie l'absence d'overflow RenderFlex même sur fenêtre étroite (panneau arbre compact).
      await tester.binding.setSurfaceSize(const Size(640, 920));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Rétrocompatibilité des panneaux BusinessObjectInspectorPane et AttributeInspectorPane sans paramètres optionnels de diff',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(960, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final vehicule = _buildFeat2Vehicule();
      final (:catalog, vehiculeEntryId: _) = _buildParcAutoCatalog();
      final project = _buildMultiFeatureProject(
        feat1Vehicule: _buildReferenceVehicule(),
        feat2Vehicule: vehicule,
      );
      final controller = await _initController(
        project: project,
        catalog: catalog,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessObjectInspectorPane(
              project: project,
              object: vehicule,
              controller: controller,
              onEditMeta: () {},
              onAddAttribute: () {},
              onEditAttribute: (_) {},
              onDeleteAttribute: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(ValueKey('inspector-object-diff-banner-${vehicule.id}')),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey('inspector-removed-attrs-${vehicule.id}')),
        findsNothing,
      );

      final attr = vehicule.attributes.firstWhere(
        (a) => a.name == 'autonomieKm',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttributeInspectorPane(
              project: project,
              object: vehicule,
              attribute: attr,
              attributePath: <String>[attr.id],
              onBackToObject: () {},
              onEditAttribute: () {},
              onAddChildAttribute: null,
              onDeleteAttribute: () {},
              onExtractToSeparateObject: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(ValueKey('inspector-attr-diff-card-${attr.id}')),
        findsNothing,
      );
      expect(find.text('autonomieKm'), findsOneWidget);
    },
  );

  testWidgets(
    'Après synchro 3-voies depuis Design avec ajout local conservé et propriété hors-YAML alignée, la Card, SuperTreeView et l’inspecteur se mettent à jour en temps réel puis signalent toute dérive ultérieure',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 12, 1, 10, 0);
      var contracts = DomainContracts.parse(
        'models:\n  Vehicule: model\n\ncomponents:\n\ndto:\n\nmessage:\n',
      );
      final vehiculeEntry = contracts.groups
          .expand((g) => g.children)
          .firstWhere((e) => e.name == 'Vehicule');

      final designVehiculeV1 = BusinessObjectSpec(
        id: vehiculeEntry.id,
        name: 'Véhicule',
        technicalName: 'Vehicule',
        description: 'Véhicule du parc.',
        aggregateRoot: true,
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_veh_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
          ),
          BusinessAttribute(
            id: 'attr_veh_autonomie',
            name: 'autonomieKm',
            type: BusinessAttributeType.integer,
            required: true,
            defaultValue: '400',
          ),
        ],
      );
      contracts = contracts.withModel(
        vehiculeEntry.id,
        object: designVehiculeV1,
      );

      final catalogV1 = DomainCatalog(
        domains: <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_parc',
            domainCode: 'parc-auto',
            name: 'Parc Auto',
            contracts: contracts,
          ),
        ],
      );

      // Objet local Spec : autonomieKm a defaultValue='200' (non représenté dans
      // les nœuds JSON de SuperTreeView) + ajout local optionnel gpsTrackerId.
      final specVehicule = BusinessObjectSpec(
        id: 'obj_vehicule',
        name: 'Véhicule',
        technicalName: 'Vehicule',
        description: 'Véhicule du parc.',
        aggregateRoot: true,
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_veh_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
            unique: true,
          ),
          BusinessAttribute(
            id: 'attr_veh_autonomie',
            name: 'autonomieKm',
            type: BusinessAttributeType.integer,
            required: true,
            defaultValue: '200',
          ),
          BusinessAttribute(
            id: 'attr_veh_gps',
            name: 'gpsTrackerId',
            type: BusinessAttributeType.string,
            required: false,
          ),
        ],
      );

      final project = SpecForgeProject(
        id: 'proj_sync_card',
        name: 'Parc Sync',
        initialIdea: 'Test synchro 3-voies Card',
        createdAt: now,
        updatedAt: now,
        businessObjects: <BusinessObjectSpec>[specVehicule],
      );

      final controller = await _initController(
        project: project,
        catalog: catalogV1,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessObjectsEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Avant synchro : Design · Parc Auto · Δ +1 · ~1 et pastilles `+` / `~` dans SuperTreeView.
      final designBadge = find.byKey(
        ValueKey('spec-object-design-sync-badge-${specVehicule.id}'),
      );
      expect(
        find.descendant(
          of: designBadge,
          matching: find.text('Design · Parc Auto · Δ +1 · ~1'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey('spec-tree-attr-diff-${specVehicule.id}-attr_veh_autonomie'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey('spec-tree-attr-diff-${specVehicule.id}-attr_veh_gps'),
        ),
        findsOneWidget,
      );

      // Exécution de la synchronisation 3-voies depuis le dialogue unifié.
      await tester.tap(designBadge);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bobj-diff-open-sync-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('import-sync-submit-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bobj-diff-close-btn')));
      await tester.pumpAndSettle();

      // Après synchro : le badge passe en « À jour · Δ +1 », la pastille `~` sur
      // `autonomieKm` disparaît immédiatement dans SuperTreeView et l'inspecteur
      // affiche le statut « Synchro 3-voies à jour ».
      expect(
        find.descendant(
          of: designBadge,
          matching: find.text('Sync · Design · Parc Auto'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: designBadge, matching: find.text('À jour · Δ +1')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: designBadge,
          matching: find.byIcon(Icons.check_circle_outline_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey('spec-tree-attr-diff-${specVehicule.id}-attr_veh_autonomie'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(
          ValueKey('spec-tree-attr-diff-${specVehicule.id}-attr_veh_gps'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('inspector-object-synced-pill-${specVehicule.id}')),
        findsOneWidget,
      );

      // Si le modèle Design évolue ensuite (ajout de `poidsKg`), le badge passe
      // immédiatement à « Sync requis · Δ +1 · -1 » et l'inspecteur le signale.
      final designVehiculeV2 = designVehiculeV1.copyWith(
        attributes: <BusinessAttribute>[
          ...designVehiculeV1.attributes,
          BusinessAttribute(
            id: 'attr_veh_poids',
            name: 'poidsKg',
            type: BusinessAttributeType.integer,
          ),
        ],
      );
      await controller.updateDomainCatalog(
        catalogV1.copyWith(
          domains: <FunctionalDomain>[
            catalogV1.domains.single.copyWith(
              contracts: contracts.withModel(
                vehiculeEntry.id,
                object: designVehiculeV2,
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: designBadge,
          matching: find.text('Sync requis · Δ +1 · -1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: designBadge,
          matching: find.byIcon(Icons.sync_problem_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey('inspector-object-sync-needed-pill-${specVehicule.id}'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Liens vers objet référencé dans SuperTreeView et AttributeInspectorPane : ouvrent, sélectionnent et font défiler jusqu’à l’objet cible hors écran',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 12, 28, 16, 0);
      final targetObj = BusinessObjectSpec(
        id: 'obj_identifier',
        name: 'Identifiants de vente',
        technicalName: 'IdentifierData',
        description: 'Identifiants techniques de vente.',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_id_code',
            name: 'code',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      );

      final saleObj = BusinessObjectSpec(
        id: 'obj_sale',
        name: 'Vente',
        technicalName: 'SaleData',
        description: 'Agrégat principal de vente.',
        aggregateRoot: true,
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_identifiers',
            name: 'identifiers',
            type: BusinessAttributeType.reference,
            referenceObjectId: targetObj.id,
            required: true,
            description: 'Référence vers les identifiants.',
          ),
          BusinessAttribute(
            id: 'attr_label',
            name: 'label',
            type: BusinessAttributeType.string,
          ),
        ],
      );

      final fillerObjects = <BusinessObjectSpec>[
        for (var i = 1; i <= 20; i++)
          BusinessObjectSpec(
            id: 'obj_filler_$i',
            name: 'Objet intermédiaire $i',
            technicalName: 'FillerObject$i',
            attributes: <BusinessAttribute>[
              BusinessAttribute(
                id: 'attr_filler_$i',
                name: 'code$i',
                type: BusinessAttributeType.string,
              ),
            ],
          ),
      ];

      final project = SpecForgeProject(
        id: 'proj_ref_links',
        name: 'Ventes OMS',
        initialIdea: 'Navigation entre objets référencés',
        currentStage: SpecForgeStage.businessObjects,
        createdAt: now,
        updatedAt: now,
        businessObjects: <BusinessObjectSpec>[
          saleObj,
          ...fillerObjects,
          targetObj,
        ],
      );

      final controller = await _initController(
        project: project,
        catalog: DomainCatalog.empty,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessObjectsEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Au départ, SaleData est déplié en haut de liste et IdentifierData est
      // hors écran en bas de liste.
      final listViewFinder = find.byKey(
        const ValueKey('spec-objects-repo-listview'),
      );
      final targetTileFinder = find.byKey(
        ValueKey('spec-objects-repo-tile-${targetObj.id}'),
      );
      final targetTreeFinder = find.byKey(
        ValueKey('spec-objects-tree-${targetObj.id}'),
      );
      expect(listViewFinder, findsOneWidget);
      expect(targetTileFinder, findsNothing);

      // 1. Clic sur le lien « IdentifierData! » dans SuperTreeView : ouvre,
      //    déplie, sélectionne et fait défiler jusqu'à IdentifierData.
      final treeRefLink = find.byKey(
        const ValueKey('spec-tree-open-ref-obj_sale-attr_identifiers'),
      );
      expect(treeRefLink, findsOneWidget);
      await tester.tap(treeRefLink);
      await tester.pumpAndSettle();

      expect(controller.focusedObjectId, targetObj.id);
      expect(controller.focusHighlightTargetKey, 'object:${targetObj.id}');
      expect(targetTileFinder, findsOneWidget);
      expect(targetTreeFinder, findsOneWidget);
      expect(
        find.descendant(of: targetTreeFinder, matching: find.text('code')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('spec-objects-inspector-pane')),
          matching: find.text('Identifiants de vente (IdentifierData)'),
        ),
        findsOneWidget,
      );
      final scrollable = tester.widget<CustomScrollView>(listViewFinder);
      expect(scrollable.controller!.offset, greaterThan(200));

      // 2. Remonte en haut, sélectionne `identifiers` dans SaleData et teste le
      //    bouton lien dans l'en-tête d'AttributeInspectorPane.
      scrollable.controller!.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('spec-objects-repo-tile-${saleObj.id}')),
      );
      await tester.pumpAndSettle();

      final treePane = find.byKey(const ValueKey('spec-objects-tree-pane'));
      await tester.tap(
        find.descendant(of: treePane, matching: find.text('identifiers')),
      );
      await tester.pumpAndSettle();

      final headerOpenRefBtn = find.byKey(
        const ValueKey('spec-attr-inspector-open-ref-btn-attr_identifiers'),
      );
      final bodyRefLink = find.byKey(
        const ValueKey('spec-attr-inspector-ref-link-attr_identifiers'),
      );
      expect(headerOpenRefBtn, findsOneWidget);
      expect(bodyRefLink, findsOneWidget);

      await tester.tap(headerOpenRefBtn);
      await tester.pumpAndSettle();

      expect(controller.focusedObjectId, targetObj.id);
      expect(targetTileFinder, findsOneWidget);
      expect(targetTreeFinder, findsOneWidget);
      expect(scrollable.controller!.offset, greaterThan(200));

      // 3. Remonte en haut, re-sélectionne `identifiers` et teste le lien
      //    « Référence vers : » dans le corps d'AttributeInspectorPane.
      scrollable.controller!.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('spec-objects-repo-tile-${saleObj.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: treePane, matching: find.text('identifiers')),
      );
      await tester.pumpAndSettle();

      await tester.tap(bodyRefLink);
      await tester.pumpAndSettle();

      expect(controller.focusedObjectId, targetObj.id);
      expect(targetTileFinder, findsOneWidget);
      expect(targetTreeFinder, findsOneWidget);
      expect(scrollable.controller!.offset, greaterThan(200));
    },
  );
}
