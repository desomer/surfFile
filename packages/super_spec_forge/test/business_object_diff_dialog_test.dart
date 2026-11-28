import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_bobj_diff_dialog_store'));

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
      super(Directory('memory_bobj_diff_dialog_store'));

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
    : super(Directory('memory_bobj_diff_dialog_store'));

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
    : super(Directory('memory_bobj_diff_dialog_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryRateCardStore extends EnterpriseRateCardStore {
  _MemoryRateCardStore() : super(Directory('memory_bobj_diff_dialog_store'));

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

Future<SpecForgeController> _initController({
  required SpecForgeProject project,
  DomainCatalog? catalog,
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
  group('AttributeDiffStatusPill, ObjectDeltaSummaryBadge & AttributePropertyDiffCard', () {
    testWidgets(
      'AttributeDiffStatusPill gère les modes compact et complet (+, ~, -, ~• et masquage si inchangé)',
      (WidgetTester tester) async {
        final addedEntry = AttributeDiffEntry(
          kind: AttributeDiffKind.added,
          currentAttributePath: const <String>['attr_km'],
          namePath: const <String>['kilometrage'],
          currentAttribute: BusinessAttribute(
            id: 'attr_km',
            name: 'kilometrage',
            type: BusinessAttributeType.number,
          ),
        );
        final modifiedEntry = AttributeDiffEntry(
          kind: AttributeDiffKind.modified,
          currentAttributePath: const <String>['attr_code'],
          namePath: const <String>['codeFlotte'],
          propertyDiffs: const <FieldPropertyDiff>[
            FieldPropertyDiff(
              propertyLabel: 'Type',
              beforeValue: 'string',
              afterValue: 'integer',
            ),
          ],
        );
        final removedEntry = AttributeDiffEntry(
          kind: AttributeDiffKind.removed,
          namePath: const <String>['codeLegacy'],
          referenceAttribute: BusinessAttribute(
            id: 'attr_legacy',
            name: 'codeLegacy',
          ),
        );
        final unchangedWithSubtreeChanges = AttributeDiffEntry(
          kind: AttributeDiffKind.unchanged,
          currentAttributePath: const <String>['attr_adresse'],
          namePath: const <String>['adresse'],
          children: <AttributeDiffEntry>[addedEntry],
        );
        final pureUnchanged = AttributeDiffEntry(
          kind: AttributeDiffKind.unchanged,
          currentAttributePath: const <String>['attr_id'],
          namePath: const <String>['id'],
        );

        var tapped = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-added-compact'),
                    entry: addedEntry,
                    compact: true,
                    onTap: () => tapped++,
                  ),
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-added-full'),
                    entry: addedEntry,
                  ),
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-mod-compact'),
                    entry: modifiedEntry,
                    compact: true,
                  ),
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-mod-full'),
                    entry: modifiedEntry,
                  ),
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-rem-compact'),
                    entry: removedEntry,
                    compact: true,
                  ),
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-rem-full'),
                    entry: removedEntry,
                  ),
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-sub-compact'),
                    entry: unchangedWithSubtreeChanges,
                    compact: true,
                  ),
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-sub-full'),
                    entry: unchangedWithSubtreeChanges,
                  ),
                  AttributeDiffStatusPill(
                    key: const ValueKey('pill-unchanged'),
                    entry: pureUnchanged,
                  ),
                  const AttributeDiffStatusPill(
                    key: ValueKey('pill-null'),
                    entry: null,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('+'), findsOneWidget);
        expect(find.text('+ Nouveau'), findsOneWidget);
        expect(find.text('~'), findsOneWidget);
        expect(find.text('~ Modifié'), findsOneWidget);
        expect(find.text('-'), findsOneWidget);
        expect(find.text('- Non repris'), findsOneWidget);
        expect(find.text('~•'), findsOneWidget);
        expect(find.text('~ Sous-champs modifiés'), findsOneWidget);

        expect(
          tester.getSize(find.byKey(const ValueKey('pill-unchanged'))),
          Size.zero,
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('pill-null'))),
          Size.zero,
        );

        await tester.tap(find.byKey(const ValueKey('pill-added-compact')));
        expect(tapped, 1);
      },
    );

    testWidgets(
      'ObjectDeltaSummaryBadge et AttributePropertyDiffCard affichent = vs Δ +2 · ~1, les alertes ⚠ et le tableau Avant → Après',
      (WidgetTester tester) async {
        final baseObj = BusinessObjectSpec(
          id: 'obj_vehicule',
          name: 'Véhicule',
          technicalName: 'Vehicule',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_code',
              name: 'codeFlotte',
              type: BusinessAttributeType.string,
            ),
          ],
        );
        final evolvedObj = BusinessObjectSpec(
          id: 'obj_vehicule',
          name: 'Véhicule',
          technicalName: 'Vehicule',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_code',
              name: 'codeFlotte',
              type: BusinessAttributeType.integer,
            ),
            BusinessAttribute(
              id: 'attr_km',
              name: 'kilometrage',
              type: BusinessAttributeType.number,
            ),
            BusinessAttribute(
              id: 'attr_gps',
              name: 'boitierGps',
              type: BusinessAttributeType.string,
            ),
          ],
        );

        final targetFeat01 = ObjectDiffReferenceTarget(
          key: 'feature:feat_01:obj_vehicule',
          kind: ObjectDiffReferenceKind.siblingFeature,
          label: 'FEAT-01 · Référentiel Parc',
          shortBadgePrefix: 'FEAT-01',
          featureId: 'feat_01',
          featureCode: 'FEAT-01',
          featureStatus: SpecPortfolioStatus.validated,
          referenceObject: baseObj,
        );

        final identicalReport = BusinessObjectDiffAnalyzer.compareObjects(
          current: baseObj,
          target: targetFeat01,
        );
        final deltaReport = BusinessObjectDiffAnalyzer.compareObjects(
          current: evolvedObj,
          target: targetFeat01,
        );
        final modifiedAttrEntry = deltaReport.entryForAttributePath(
          const <String>['attr_code'],
        )!;

        var badgeTapped = 0;
        var fullDiffOpened = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    ObjectDeltaSummaryBadge(
                      key: const ValueKey('badge-identical'),
                      report: identicalReport,
                      onTap: () => badgeTapped++,
                    ),
                    ObjectDeltaSummaryBadge(
                      key: const ValueKey('badge-delta'),
                      report: deltaReport,
                    ),
                    ObjectDeltaSummaryBadge(
                      key: const ValueKey('badge-warning'),
                      report: deltaReport,
                      hasValidatedWarning: true,
                    ),
                    AttributePropertyDiffCard(
                      entry: modifiedAttrEntry,
                      referenceLabel: 'FEAT-01 · Référentiel Parc',
                      onOpenFullDiff: () => fullDiffOpened++,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('FEAT-01 · ='), findsOneWidget);
        expect(find.text('FEAT-01 · Δ +2 · ~1'), findsOneWidget);
        expect(find.text('⚠ FEAT-01 · Δ +2 · ~1'), findsOneWidget);
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

        final tooltipWidget = tester.widget<Tooltip>(
          find.descendant(
            of: find.byKey(const ValueKey('badge-delta')),
            matching: find.byType(Tooltip),
          ),
        );
        expect(
          tooltipWidget.message,
          'FEAT-01 · Référentiel Parc — +2 ajout(s), ~1 modifié(s) (cliquer pour voir le diff)',
        );

        expect(
          find.text(
            '~ Attribut modifié par rapport à FEAT-01 · Référentiel Parc',
          ),
          findsOneWidget,
        );
        expect(find.text('Type :'), findsOneWidget);
        expect(find.text('string'), findsOneWidget);
        expect(find.text('→'), findsOneWidget);
        expect(find.text('integer'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('badge-identical')));
        expect(badgeTapped, 1);

        await tester.tap(find.text('Voir tout le diff'));
        expect(fullDiffOpened, 1);
      },
    );
  });

  group('BusinessObjectDiffDialog', () {
    testWidgets(
      'affiche le diff multi-sources (FEAT-01 Validée + Design · Parc Auto), filtre =/Δ, bascule de cible et ouvre la synchro 3-voies pré-ciblée',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime.utc(2026, 11, 28, 10, 0);

        // 1. Objet dans FEAT-01 (Validée) :
        // - id (uuid, inchangé)
        // - codeFlotte (string -> deviendra integer dans FEAT-02 : ~1)
        // - codeInterneLegacy (string -> absent de FEAT-02 : -1)
        final feat1Vehicule = BusinessObjectSpec(
          id: 'obj_vehicule',
          name: 'Véhicule',
          technicalName: 'Vehicule',
          description: 'Véhicule du parc automobile.',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
              unique: true,
            ),
            BusinessAttribute(
              id: 'attr_code',
              name: 'codeFlotte',
              type: BusinessAttributeType.string,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_legacy',
              name: 'codeInterneLegacy',
              type: BusinessAttributeType.string,
            ),
          ],
        );

        // 2. Objet courant dans FEAT-02 (active) :
        // - id (uuid, inchangé =)
        // - codeFlotte (integer, modifié ~1 : string -> integer)
        // - kilometrageCompteur (number, ajouté +1)
        // (-1 : codeInterneLegacy non repris)
        final feat2Vehicule = BusinessObjectSpec(
          id: 'obj_vehicule',
          name: 'Véhicule',
          technicalName: 'Vehicule',
          description: 'Véhicule du parc automobile.',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
              unique: true,
            ),
            BusinessAttribute(
              id: 'attr_code',
              name: 'codeFlotte',
              type: BusinessAttributeType.integer,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_km',
              name: 'kilometrageCompteur',
              type: BusinessAttributeType.number,
            ),
          ],
        );

        // 3. Domaine Design `Parc Auto` contenant également `Vehicule`
        // avec un attribut supplémentaire `numeroVin` (-1 par rapport au Design).
        var contracts = DomainContracts.parse('models:\n  Vehicule: model\n');
        final vehiculeEntry = SpecDesignPromoter.findExistingEntry(
          contracts,
          'Vehicule',
        )!;
        contracts = contracts.edit(
          vehiculeEntry,
          'model',
          ContractDetails(
            title: 'Véhicule',
            version: '1.0.0',
            specOrigin: SpecOriginBaseline(
              projectId: 'proj_parc',
              projectName: 'Parc Auto Pro',
              featureId: 'feat_01',
              featureCode: 'FEAT-01',
              specObjectId: 'obj_vehicule',
              promotedAt: now,
              baseSpecObject: feat1Vehicule,
            ),
          ),
        );
        final designVehiculeModel = BusinessObjectSpec(
          id: vehiculeEntry.id,
          name: 'Véhicule',
          technicalName: 'Vehicule',
          description: 'Véhicule du parc automobile.',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
              unique: true,
            ),
            BusinessAttribute(
              id: 'attr_code',
              name: 'codeFlotte',
              type: BusinessAttributeType.integer,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_km',
              name: 'kilometrageCompteur',
              type: BusinessAttributeType.number,
            ),
            BusinessAttribute(
              id: 'attr_vin',
              name: 'numeroVin',
              type: BusinessAttributeType.string,
              required: true,
            ),
          ],
        );
        contracts = contracts.withModel(
          vehiculeEntry.id,
          object: designVehiculeModel,
        );

        final catalog = DomainCatalog(
          domains: <FunctionalDomain>[
            FunctionalDomain(
              id: 'dom_parc_auto',
              domainCode: 'parc-auto',
              name: 'Parc Auto',
              isActive: true,
              contracts: contracts,
            ),
          ],
        );

        final project = SpecForgeProject(
          id: 'proj_parc',
          name: 'Parc Auto Pro',
          initialIdea: 'Gestion de flotte',
          createdAt: now,
          updatedAt: now,
          initiatives: <SpecInitiative>[
            SpecInitiative(
              id: 'init_01',
              code: 'INIT-01',
              name: 'Socle Flotte',
              features: <SpecFeatureSpec>[
                SpecFeatureSpec(
                  id: 'feat_01',
                  code: 'FEAT-01',
                  name: 'Référentiel Parc',
                  status: SpecPortfolioStatus.validated,
                  currentStage: SpecForgeStage.businessObjects,
                  businessObjects: <BusinessObjectSpec>[feat1Vehicule],
                ),
                SpecFeatureSpec(
                  id: 'feat_02',
                  code: 'FEAT-02',
                  name: 'Télématique Lot 2',
                  status: SpecPortfolioStatus.inProgress,
                  currentStage: SpecForgeStage.businessObjects,
                  businessObjects: <BusinessObjectSpec>[feat2Vehicule],
                ),
              ],
            ),
          ],
          activeFeatureId: 'feat_02',
        );

        final controller = await _initController(
          project: project,
          catalog: catalog,
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    key: const ValueKey('open-diff-dialog-btn'),
                    onPressed: () => BusinessObjectDiffDialog.show(
                      ctx,
                      controller: controller,
                      project: controller.project!,
                      object: feat2Vehicule,
                    ),
                    child: const Text('Ouvrir le diff'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('open-diff-dialog-btn')));
        await tester.pumpAndSettle();

        // 1. En-tête et cible primaire FEAT-01 (Validée) sélectionnée par défaut.
        expect(
          find.text('Comparatif & Diff · Véhicule (Vehicule)'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('bobj-diff-validated-feature-badge')),
          findsOneWidget,
        );
        expect(find.text('Feature Validée'), findsOneWidget);
        expect(find.text('+1 nouveau(x)'), findsOneWidget);
        expect(find.text('~1 modifié(s)'), findsOneWidget);
        expect(find.text('-1 non repris / supprimé(s)'), findsOneWidget);

        // 2. Vérification des lignes d'attributs (+1, ~1 string -> integer, -1 Non repris).
        expect(find.text('kilometrageCompteur'), findsOneWidget);
        expect(find.text('+ Nouveau'), findsOneWidget);

        expect(find.text('codeFlotte'), findsOneWidget);
        expect(find.text('~ Modifié'), findsOneWidget);
        final codeFlotteRow = find.byKey(
          const ValueKey('bobj-diff-attr-row-codeFlotte'),
        );
        expect(
          find.descendant(of: codeFlotteRow, matching: find.text('Type :')),
          findsOneWidget,
        );
        final beforeTextWidget = tester.widget<Text>(
          find.descendant(of: codeFlotteRow, matching: find.text('string')),
        );
        expect(beforeTextWidget.style?.decoration, TextDecoration.lineThrough);
        expect(
          find.descendant(of: codeFlotteRow, matching: find.text('→')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: codeFlotteRow, matching: find.text('integer')),
          findsOneWidget,
        );

        expect(find.text('codeInterneLegacy'), findsOneWidget);
        expect(find.text('- Non repris'), findsOneWidget);

        // 3. L'attribut identique `id` est masqué par défaut, puis révélé via le filtre.
        expect(
          find.byKey(const ValueKey('bobj-diff-attr-unchanged-id')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(const ValueKey('bobj-diff-filter-only-changes')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tous les attributs'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('bobj-diff-attr-unchanged-id')),
          findsOneWidget,
        );
        expect(find.text('='), findsOneWidget);

        // Réactive « Différences uniquement ».
        await tester.tap(
          find.byKey(const ValueKey('bobj-diff-filter-only-changes')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('bobj-diff-attr-unchanged-id')),
          findsNothing,
        );

        // 4. Vérifie l'ouverture pré-ciblée sur FEAT-01 de ImportSyncBusinessObjectsDialog, puis annule.
        await tester.tap(find.byKey(const ValueKey('bobj-diff-open-sync-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('import-sync-business-objects-dialog')),
          findsOneWidget,
        );
        final featModeChip = tester.widget<ChoiceChip>(
          find.byKey(const ValueKey('import-sync-mode-feature')),
        );
        expect(featModeChip.selected, isTrue);
        final precheckedFeatBox = tester.widget<Checkbox>(
          find.byKey(const ValueKey('import-sync-check-obj_vehicule')),
        );
        expect(precheckedFeatBox.value, isTrue);
        await tester.tap(find.byKey(const ValueKey('import-sync-cancel-btn')));
        await tester.pumpAndSettle();

        // 5. Bascule 1-clic vers la cible « Design · Parc Auto » (Δ -1 : numeroVin).
        final designTargetKey = 'design:dom_parc_auto:${vehiculeEntry.id}';
        final designChip = find.byKey(
          ValueKey('bobj-diff-target-$designTargetKey'),
        );
        expect(designChip, findsOneWidget);
        await tester.tap(designChip);
        await tester.pumpAndSettle();

        expect(find.text('numeroVin'), findsOneWidget);
        expect(find.text('codeInterneLegacy'), findsNothing);
        expect(
          find.byKey(const ValueKey('bobj-diff-validated-feature-badge')),
          findsNothing,
        );

        // 6. Clic sur « Synchroniser / Fusionner 3-voies… » -> ouvre ImportSyncBusinessObjectsDialog
        // pré-ciblé sur le domaine Design `Parc Auto` et `Vehicule` déjà pré-coché !
        await tester.tap(find.byKey(const ValueKey('bobj-diff-open-sync-btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('import-sync-business-objects-dialog')),
          findsOneWidget,
        );
        final designModeChip = tester.widget<ChoiceChip>(
          find.byKey(const ValueKey('import-sync-mode-design')),
        );
        expect(designModeChip.selected, isTrue);
        expect(find.text('Synchroniser (1)'), findsOneWidget);

        // Exécute la synchronisation 3-voies depuis la modale et vérifie la mise à jour en direct !
        await tester.tap(find.byKey(const ValueKey('import-sync-submit-btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('import-sync-business-objects-dialog')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('business-object-diff-dialog')),
          findsOneWidget,
        );
        // Désormais aligné sur `Design · Parc Auto` (= Identique) !
        expect(find.text('= Identique'), findsOneWidget);

        // 7. Fermeture sans débordement même sur largeur étroite.
        await tester.binding.setSurfaceSize(const Size(420, 620));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('bobj-diff-close-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('business-object-diff-dialog')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'rend sans débordement sur écran étroit les métadonnées, sous-objets imbriqués, relations et cycle de vie',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 580));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime.utc(2026, 11, 28, 11, 0);
        final refCommande = BusinessObjectSpec(
          id: 'obj_cmd',
          name: 'Commande',
          technicalName: 'Commande',
          description: 'Commande initiale',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_adresse',
              name: 'adresseLivraison',
              type: BusinessAttributeType.object,
              children: <BusinessAttribute>[
                BusinessAttribute(
                  id: 'attr_ville',
                  name: 'ville',
                  type: BusinessAttributeType.string,
                  required: true,
                ),
              ],
            ),
          ],
          relations: const <BusinessRelation>[
            BusinessRelation(
              id: 'rel_client',
              name: 'client',
              targetObjectId: 'obj_client',
              cardinality: BusinessRelationCardinality.oneToOne,
            ),
          ],
          lifecycleStates: const <LifecycleState>[
            LifecycleState(name: 'brouillon', label: 'Brouillon', isInitial: true),
          ],
        );

        final curCommande = BusinessObjectSpec(
          id: 'obj_cmd',
          name: 'Commande Client',
          technicalName: 'Commande',
          description: 'Commande enrichie',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_adresse',
              name: 'adresseLivraison',
              type: BusinessAttributeType.object,
              children: <BusinessAttribute>[
                BusinessAttribute(
                  id: 'attr_ville',
                  name: 'ville',
                  type: BusinessAttributeType.string,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'attr_digicode',
                  name: 'digicode',
                  type: BusinessAttributeType.string,
                ),
              ],
            ),
          ],
          relations: const <BusinessRelation>[
            BusinessRelation(
              id: 'rel_client',
              name: 'client',
              targetObjectId: 'obj_client',
              cardinality: BusinessRelationCardinality.oneToMany,
            ),
          ],
          lifecycleStates: const <LifecycleState>[
            LifecycleState(name: 'brouillon', label: 'Brouillon', isInitial: true),
            LifecycleState(name: 'validee', label: 'Validée', isTerminal: true),
          ],
        );

        final project = SpecForgeProject(
          id: 'proj_cmd',
          name: 'Ventes',
          initialIdea: 'Prise de commande',
          createdAt: now,
          updatedAt: now,
          initiatives: <SpecInitiative>[
            SpecInitiative(
              id: 'init_01',
              code: 'INIT-01',
              name: 'Ventes',
              features: <SpecFeatureSpec>[
                SpecFeatureSpec(
                  id: 'feat_01',
                  code: 'FEAT-01',
                  name: 'Socle Commandes',
                  status: SpecPortfolioStatus.validated,
                  businessObjects: <BusinessObjectSpec>[
                    BusinessObjectSpec(
                      id: 'obj_client',
                      name: 'Client',
                      technicalName: 'Client',
                    ),
                    refCommande,
                  ],
                ),
                SpecFeatureSpec(
                  id: 'feat_02',
                  code: 'FEAT-02',
                  name: 'Livraison Express',
                  status: SpecPortfolioStatus.inProgress,
                  businessObjects: <BusinessObjectSpec>[
                    BusinessObjectSpec(
                      id: 'obj_client',
                      name: 'Client',
                      technicalName: 'Client',
                    ),
                    curCommande,
                  ],
                ),
              ],
            ),
          ],
          activeFeatureId: 'feat_02',
        );

        final controller = await _initController(project: project);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BusinessObjectDiffDialog(
                controller: controller,
                project: controller.project!,
                object: curCommande,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Métadonnées de l’objet (2)'), findsOneWidget);
        expect(find.text('~ Sous-champs modifiés'), findsOneWidget);
        expect(find.text('adresseLivraison.digicode'), findsOneWidget);
        expect(find.text('Relations (1)'), findsOneWidget);
        expect(find.text('Cycle de vie (1)'), findsOneWidget);
      },
    );
  });
}
