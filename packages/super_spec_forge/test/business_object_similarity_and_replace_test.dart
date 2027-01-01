import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/workspace/business_objects/business_object_inspector_panes.dart';

class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore([List<SpecForgeProject> initial = const []])
    : super(Directory('memory_similarity_store')) {
    for (final p in initial) {
      _projects[p.id] = p;
    }
  }

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in _projects.values) summaryForProject(p),
  ];

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemDomainCatalogStore extends DomainCatalogStore {
  _MemDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_similarity_domains'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

({
  SpecForgeProject activeProject,
  SpecForgeProject otherProject,
  DomainCatalog catalog,
  String targetEnhId,
  String deliverySiteSpecId,
  String feat2Id,
})
_buildFixtures() {
  final now = DateTime.utc(2026, 12, 19);

  // Objet Reverse Spec pauvre dans FEAT-01 (comme sur la capture)
  final specDeliverySite = BusinessObjectSpec(
    id: 'obj_spec_delivery_site',
    name: 'Site de livraison',
    technicalName: 'DeliverySiteEntity',
    attributes: [
      BusinessAttribute(
        id: 'ds_1',
        name: 'city',
        type: BusinessAttributeType.string,
      ),
    ],
  );
  final specEnhancement = BusinessObjectSpec(
    id: 'obj_spec_enhancement',
    name: 'Commande enrichie',
    technicalName: 'EnhancementOrderEntity',
    description:
        'Agrégat de personnalisation avant fabrication.\n'
        'Alias code : EnhancementOrderEntity, EnhancementOrderData, UpdatedEnhancedOrderData\n'
        'Invariants :\n'
        '- Une commande dont enhancementDone est déjà à true ne peut plus être modifiée.',
    aggregateRoot: true,
    attributes: [
      BusinessAttribute(
        id: 'a1',
        name: 'identifiers_institutionId_orderId',
        type: BusinessAttributeType.string,
      ),
      BusinessAttribute(
        id: 'a2',
        name: 'assignments',
        type: BusinessAttributeType.string,
      ),
      BusinessAttribute(
        id: 'a3',
        name: 'deliverySites',
        type: BusinessAttributeType.string,
      ),
      BusinessAttribute(
        id: 'a4',
        name: 'status',
        type: BusinessAttributeType.string,
      ),
      BusinessAttribute(
        id: 'a5',
        name: 'bucketFileName',
        type: BusinessAttributeType.string,
      ),
    ],
    relations: [
      const BusinessRelation(
        id: 'r1',
        name: 'deliverySites',
        targetObjectId: 'obj_spec_delivery_site',
        cardinality: BusinessRelationCardinality.oneToMany,
      ),
    ],
  );

  final feat1 = SpecFeatureSpec(
    id: 'feat_1',
    code: 'FEAT-01',
    name: 'Enrichissement commande',
    businessObjects: [specEnhancement, specDeliverySite],
    businessRules: [
      BusinessRuleSpec(
        id: 'rg_spec_1',
        code: 'RG-001',
        title: 'Verrouillage après enrichissement',
        targetObjectIds: const ['obj_spec_enhancement'],
        targetAttributes: const ['status'],
      ),
    ],
  );

  // FEAT-02 partageant le même objet
  final feat2 = SpecFeatureSpec(
    id: 'feat_2',
    code: 'FEAT-02',
    name: 'Ordonnancement fabrication',
    businessObjects: [
      specEnhancement.copyWith(id: 'obj_feat2_enhancement'),
      specDeliverySite.copyWith(id: 'obj_feat2_delivery_site'),
    ],
  );

  final activeProject = SpecForgeProject(
    id: 'proj_oms',
    name: 'App OMS',
    initialIdea: 'Gestion des commandes',
    createdAt: now,
    updatedAt: now,
    activeFeatureId: 'feat_1',
    initiatives: [
      SpecInitiative(
        id: 'init_1',
        code: 'INIT-01',
        name: 'Fabrication',
        features: [feat1, feat2],
      ),
    ],
  );

  // Autre projet du workspace avec un objet similaire
  final otherProject = SpecForgeProject(
    id: 'proj_legacy',
    name: 'Legacy Portails',
    initialIdea: 'Ancien portail',
    createdAt: now,
    updatedAt: now,
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_legacy_enh',
        name: 'Commande d’enrichissement Legacy',
        technicalName: 'EnhancementOrderDto',
        attributes: [
          BusinessAttribute(
            id: 'l1',
            name: 'status',
            type: BusinessAttributeType.string,
          ),
          BusinessAttribute(
            id: 'l2',
            name: 'bucketFileName',
            type: BusinessAttributeType.string,
          ),
        ],
      ),
    ],
  );

  // Domaine Design riche issu du Reverse Backend
  var contracts = DomainContracts.empty.patch(
    'models:\n'
    '  EnhancementOrder: model\n'
    '  DeliverySite: part\n'
    '  EnhancementMeta: part\n',
  );
  final enhNode = contracts.groups.single.children.firstWhere(
    (n) => DomainContracts.technicalNameOf(n) == 'EnhancementOrder',
  );
  final siteNode = contracts.groups.single.children.firstWhere(
    (n) => DomainContracts.technicalNameOf(n) == 'DeliverySite',
  );
  final metaNode = contracts.groups.single.children.firstWhere(
    (n) => DomainContracts.technicalNameOf(n) == 'EnhancementMeta',
  );

  contracts = contracts
      .patch(contracts.source, <String, ContractDetails>{
        ...contracts.details,
        enhNode.id: ContractDetails(title: 'Commande d’enrichissement'),
        siteNode.id: ContractDetails(title: 'Site de livraison'),
        metaNode.id: ContractDetails(title: 'Métadonnées enrichissement'),
      })
      .withModel(
        siteNode.id,
        object: BusinessObjectSpec(
          id: siteNode.id,
          name: 'Site de livraison',
          technicalName: 'DeliverySite',
          description: 'Adresse complète d’un site de livraison.',
          attributes: [
            BusinessAttribute(
              id: 'ds_city',
              name: 'city',
              type: BusinessAttributeType.string,
              required: true,
            ),
            BusinessAttribute(
              id: 'ds_zip',
              name: 'postalCode',
              type: BusinessAttributeType.string,
              required: true,
            ),
            BusinessAttribute(
              id: 'ds_country',
              name: 'countryCode',
              type: BusinessAttributeType.string,
              required: true,
            ),
          ],
        ),
      )
      .withModel(
        metaNode.id,
        object: BusinessObjectSpec(
          id: metaNode.id,
          name: 'Métadonnées enrichissement',
          technicalName: 'EnhancementMeta',
          attributes: [
            BusinessAttribute(
              id: 'em_code',
              name: 'enhancementCode',
              type: BusinessAttributeType.string,
              required: true,
            ),
            BusinessAttribute(
              id: 'em_done',
              name: 'enhancementDone',
              type: BusinessAttributeType.boolean,
              required: true,
            ),
          ],
        ),
      )
      .withModel(
        enhNode.id,
        object: BusinessObjectSpec(
          id: enhNode.id,
          name: 'Commande d’enrichissement',
          technicalName: 'EnhancementOrder',
          description: 'Modèle riche du domaine EnhancementOrder.',
          aggregateRoot: true,
          attributes: [
            BusinessAttribute(
              id: 'e_id',
              name: 'identifiers',
              type: BusinessAttributeType.object,
              required: true,
              children: [
                BusinessAttribute(
                  id: 'e_inst',
                  name: 'institutionId',
                  type: BusinessAttributeType.string,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'e_ord',
                  name: 'orderId',
                  type: BusinessAttributeType.string,
                  required: true,
                ),
              ],
            ),
            BusinessAttribute(
              id: 'e_meta',
              name: 'enhancement',
              type: BusinessAttributeType.reference,
              referenceObjectId: metaNode.id,
              required: true,
            ),
            BusinessAttribute(
              id: 'e_sites',
              name: 'deliverySites',
              type: BusinessAttributeType.reference,
              referenceObjectId: siteNode.id,
              isArray: true,
              required: true,
            ),
            BusinessAttribute(
              id: 'e_assign',
              name: 'assignments',
              type: BusinessAttributeType.string,
              isArray: true,
            ),
            BusinessAttribute(
              id: 'e_status',
              name: 'status',
              type: BusinessAttributeType.enumeration,
              enumValues: const ['DRAFT', 'READY', 'MANUFACTURED'],
              required: true,
            ),
            BusinessAttribute(
              id: 'e_bucket',
              name: 'bucketFileName',
              type: BusinessAttributeType.string,
            ),
          ],
          relations: [
            BusinessRelation(
              id: 'rel_sites',
              name: 'deliverySites',
              targetObjectId: siteNode.id,
              cardinality: BusinessRelationCardinality.oneToMany,
            ),
            BusinessRelation(
              id: 'rel_meta',
              name: 'enhancement',
              targetObjectId: metaNode.id,
              cardinality: BusinessRelationCardinality.oneToOne,
            ),
          ],
        ),
      )
      .withBusinessRules(enhNode.id, [
        BusinessRuleSpec(
          id: 'rg_design_1',
          code: 'RG-099',
          title: 'Unicité du couple institutionId et orderId',
          targetObjectIds: [enhNode.id],
          targetAttributes: const ['identifiers'],
        ),
      ]);

  final catalog = DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_oms',
        domainCode: 'oms',
        name: 'Gestion Commandes OMS',
        contracts: contracts,
      ),
    ],
  );

  return (
    activeProject: activeProject,
    otherProject: otherProject,
    catalog: catalog,
    targetEnhId: specEnhancement.id,
    deliverySiteSpecId: specDeliverySite.id,
    feat2Id: 'feat_2',
  );
}

void main() {
  group('BusinessObjectSimilarityAnalyzer & BusinessObjectReplaceEngine', () {
    test('classe le contrat Design EnhancementOrder en tête pour EnhancementOrderEntity et détecte les sous-objets similaires/manquants', () {
      final fx = _buildFixtures();
      final target = fx.activeProject.activeFeature.businessObjects.firstWhere(
        (o) => o.id == fx.targetEnhId,
      );

      final matches = BusinessObjectSimilarityAnalyzer.findSimilarDeterministic(
        targetObject: target,
        activeProject: fx.activeProject,
        domainCatalog: fx.catalog,
        otherWorkspaceProjects: [fx.otherProject],
      );

      expect(matches, isNotEmpty);
      // On retrouve bien les 3 sources : Design, Feature sœur, Autre projet
      expect(
        matches.map((m) => m.sourceKind).toSet(),
        containsAll(const {
          SimilarObjectSourceKind.designDomain,
          SimilarObjectSourceKind.siblingFeature,
          SimilarObjectSourceKind.otherProject,
        }),
      );

      final designMatch = matches.firstWhere(
        (m) =>
            m.sourceKind == SimilarObjectSourceKind.designDomain &&
            m.candidateObject.technicalName == 'EnhancementOrder',
      );
      expect(designMatch.similarityScore, greaterThanOrEqualTo(75.0));
      expect(designMatch.identityScore, greaterThanOrEqualTo(90.0));
      expect(designMatch.designBusinessRulesCount, 1);
      expect(designMatch.designMissingSpecOrigin, isTrue);

      // Sous-objets référencés : DeliverySite matche DeliverySiteEntity, EnhancementMeta est absent
      expect(designMatch.relatedSubObjects, hasLength(2));
      final siteSub = designMatch.relatedSubObjects.firstWhere(
        (s) => s.sourceObject.technicalName == 'DeliverySite',
      );
      expect(siteSub.hasExistingMatch, isTrue);
      expect(siteSub.existingSimilarTargetObject!.id, fx.deliverySiteSpecId);
      expect(
        siteSub.defaultAction,
        SubObjectResolutionAction.cascadeReplaceExisting,
      );

      final metaSub = designMatch.relatedSubObjects.firstWhere(
        (s) => s.sourceObject.technicalName == 'EnhancementMeta',
      );
      expect(metaSub.hasExistingMatch, isFalse);
      expect(metaSub.defaultAction, SubObjectResolutionAction.importNew);
    });

    test('exécute remplacement ciblé avec conservation d’ID, cascade anti-doublon, import sous-objet, import RG, propagation FEAT-02 et SpecOriginBaseline', () {
      final fx = _buildFixtures();
      final target = fx.activeProject.activeFeature.businessObjects.firstWhere(
        (o) => o.id == fx.targetEnhId,
      );
      final matches = BusinessObjectSimilarityAnalyzer.findSimilarDeterministic(
        targetObject: target,
        activeProject: fx.activeProject,
        domainCatalog: fx.catalog,
      );
      final designMatch = matches.firstWhere(
        (m) =>
            m.sourceKind == SimilarObjectSourceKind.designDomain &&
            m.candidateObject.technicalName == 'EnhancementOrder',
      );

      final req = TargetObjectReplaceRequest(
        targetObjectId: target.id,
        sourceMatch: designMatch,
        resolution: FeatureObjectSyncResolution.overwriteFromSource,
        adoptSourceIdentity: true,
        preserveSpecDescriptionNotes: true,
        subObjectActions: {
          for (final sub in designMatch.relatedSubObjects)
            sub.sourceCandidateKey: sub.defaultAction,
        },
        importMissingDesignBusinessRules: true,
        syncDesignSpecOriginBaseline: true,
        propagateToFeatureIds: {fx.feat2Id},
      );

      final preview = BusinessObjectReplaceEngine.preview(
        project: fx.activeProject,
        domainCatalog: fx.catalog,
        request: req,
      );
      expect(preview.sharedFeatureTargets, hasLength(1));
      expect(preview.sharedFeatureTargets.single.featureId, fx.feat2Id);
      expect(preview.subObjectsToCascadeCount, 1);
      expect(preview.subObjectsToImportCount, 1);
      expect(preview.designRulesToImportCount, 1);

      final res = BusinessObjectReplaceEngine.execute(
        project: fx.activeProject,
        domainCatalog: fx.catalog,
        request: req,
      );

      // 1. ID Spec conservé, technicalName adopté, invariants Spec préservés
      expect(res.updatedObject.id, fx.targetEnhId);
      expect(res.updatedObject.technicalName, 'EnhancementOrder');
      expect(res.updatedObject.name, 'Commande d’enrichissement');
      expect(res.updatedObject.description, contains('Invariants :'));
      expect(res.updatedObject.description, contains('Alias code :'));

      // 2. Sous-objets : DeliverySiteEntity remplacé en cascade (ID conservé) + EnhancementMeta importé
      final feat1After = res.updatedProject.activeFeature;
      expect(feat1After.businessObjects, hasLength(3));
      final siteAfter = feat1After.businessObjects.firstWhere(
        (o) => o.id == fx.deliverySiteSpecId,
      );
      expect(siteAfter.technicalName, 'DeliverySite');
      expect(siteAfter.attributes.map((a) => a.name), contains('postalCode'));

      final metaAfter = feat1After.businessObjects.firstWhere(
        (o) => o.technicalName == 'EnhancementMeta',
      );
      final sitesAttr = res.updatedObject.attributes.firstWhere(
        (a) => a.name == 'deliverySites',
      );
      expect(sitesAttr.type, BusinessAttributeType.reference);
      expect(sitesAttr.referenceObjectId, fx.deliverySiteSpecId);
      final metaAttr = res.updatedObject.attributes.firstWhere(
        (a) => a.name == 'enhancement',
      );
      expect(metaAttr.type, BusinessAttributeType.reference);
      expect(metaAttr.referenceObjectId, metaAfter.id);

      // 3. RG Design importée et rattachée à l'ID Spec conservé
      expect(res.importedRulesCount, 1);
      expect(
        feat1After.businessRules.any(
          (r) =>
              r.title == 'Unicité du couple institutionId et orderId' &&
              r.targetObjectIds.contains(fx.targetEnhId),
        ),
        isTrue,
      );

      // 4. Propagation vers FEAT-02
      expect(res.propagatedFeatureCount, 1);
      final feat2After = res.updatedProject.featureById(fx.feat2Id)!;
      final feat2Obj = feat2After.businessObjects.firstWhere(
        (o) => o.id == 'obj_feat2_enhancement',
      );
      expect(feat2Obj.technicalName, 'EnhancementOrder');

      // 5. SpecOriginBaseline initialisé côté Design (suivi bidirectionnel)
      expect(res.linkedDesignSpecOriginsCount, greaterThanOrEqualTo(1));
      expect(res.updatedCatalog, isNotNull);
      final domAfter = res.updatedCatalog!.domains.single;
      final enhNode = domAfter.contracts!.entryById(designMatch.sourceEntryId)!;
      expect(
        domAfter.contracts!.details[enhNode.id]?.specOrigin?.specObjectId,
        fx.targetEnhId,
      );

      // 6. Après remplacement, isSyncedUpToDateWithSource doit être vrai
      // (même si les notes/invariants Spec ont été conservés et même sans adopter l'identité).
      final keepNameReq = TargetObjectReplaceRequest(
        targetObjectId: target.id,
        sourceMatch: designMatch,
        resolution: FeatureObjectSyncResolution.overwriteFromSource,
        adoptSourceIdentity: false,
        preserveSpecDescriptionNotes: true,
        subObjectActions: {
          for (final sub in designMatch.relatedSubObjects)
            sub.sourceCandidateKey: sub.defaultAction,
        },
        syncDesignSpecOriginBaseline: true,
      );
      final keepNameRes = BusinessObjectReplaceEngine.execute(
        project: fx.activeProject,
        domainCatalog: fx.catalog,
        request: keepNameReq,
      );
      expect(
        FeatureObjectSyncEngine.isSyncedUpToDateWithSource(
          project: keepNameRes.updatedProject,
          objectId: fx.targetEnhId,
          sourceKind: ObjectSyncSourceKind.designDomain,
          sourceDomainId: 'dom_oms',
          catalog: keepNameRes.updatedCatalog ?? fx.catalog,
        ),
        isTrue,
      );

      // 7. Même avec rewireExisting sur DeliverySiteEntity (sans le remplacer),
      // avec ou sans adoptSourceIdentity, le lien SpecOriginBaseline + sameRawId
      // garantit 0 diff sur la référence/relation et isSyncedUpToDate == true.
      for (final adoptIdentity in [true, false]) {
        final rewireReq = TargetObjectReplaceRequest(
          targetObjectId: target.id,
          sourceMatch: designMatch,
          resolution: FeatureObjectSyncResolution.overwriteFromSource,
          adoptSourceIdentity: adoptIdentity,
          preserveSpecDescriptionNotes: false,
          subObjectActions: {
            for (final sub in designMatch.relatedSubObjects)
              sub.sourceCandidateKey: sub.hasExistingMatch
                  ? SubObjectResolutionAction.rewireExisting
                  : SubObjectResolutionAction.importNew,
          },
          syncDesignSpecOriginBaseline: true,
        );
        final rewireRes = BusinessObjectReplaceEngine.execute(
          project: fx.activeProject,
          domainCatalog: fx.catalog,
          request: rewireReq,
        );
        expect(
          FeatureObjectSyncEngine.isSyncedUpToDateWithSource(
            project: rewireRes.updatedProject,
            objectId: fx.targetEnhId,
            sourceKind: ObjectSyncSourceKind.designDomain,
            sourceDomainId: 'dom_oms',
            catalog: rewireRes.updatedCatalog ?? fx.catalog,
          ),
          isTrue,
        );
        final diffBundle = BusinessObjectDiffAnalyzer.analyzeObject(
          project: rewireRes.updatedProject,
          object: rewireRes.updatedObject,
          domainCatalog: rewireRes.updatedCatalog ?? fx.catalog,
        );
        final designReport = diffBundle.reportsByTargetKey.values.firstWhere(
          (r) => r.target.kind == ObjectDiffReferenceKind.designDomain,
        );
        expect(designReport.modifiedCount, 0);
        expect(designReport.addedCount, 0);
        expect(designReport.removedCount, 0);
        expect(
          designReport.relations.where((r) => r.kind.hasDifference),
          isEmpty,
        );
        if (adoptIdentity) {
          expect(designReport.isIdentical, isTrue);
          expect(designReport.metadataDiffs, isEmpty);
        }
      }
    });

    testWidgets(
      'BusinessObjectInspectorPane affiche le bouton Importer / Remplacer et applique le remplacement via la modale',
      (tester) async {
        tester.view.physicalSize = const Size(1500, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fx = _buildFixtures();
        final controller = SpecForgeController(
          store: _MemProjectStore([fx.activeProject, fx.otherProject]),
          domainCatalogStore: _MemDomainCatalogStore(fx.catalog),
          useInMemorySearchIndex: true,
          enableAutoSearchIndex: false,
        );
        addTearDown(controller.dispose);
        await controller.openProject(fx.activeProject.id);
        await controller.updateDomainCatalog(fx.catalog);

        final target = controller.project!.activeFeature.businessObjects
            .firstWhere((o) => o.id == fx.targetEnhId);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BusinessObjectInspectorPane(
                project: controller.project!,
                object: target,
                controller: controller,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final replaceBtn = find.byKey(
          ValueKey('spec-object-import-replace-btn-${target.id}'),
        );
        expect(replaceBtn, findsOneWidget);
        await tester.tap(replaceBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('replace-similar-business-object-dialog')),
          findsOneWidget,
        );

        // Les options avancées se déplient et tiennent sur une fenêtre étroite.
        tester.view.physicalSize = const Size(520, 900);
        await tester.pumpAndSettle();
        final advanced = find.byKey(const ValueKey('replace-similar-advanced'));
        await tester.ensureVisible(advanced);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Options avancées'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('replace-similar-preserve-notes')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        tester.view.physicalSize = const Size(1500, 960);
        await tester.pumpAndSettle();

        // Cocher l'adoption du technicalName Design
        final adoptTile = find.byKey(
          const ValueKey('replace-similar-adopt-identity'),
        );
        await tester.ensureVisible(adoptTile);
        await tester.tap(adoptTile);
        await tester.pumpAndSettle();

        // Appliquer le remplacement
        final applyBtn = find.byKey(
          const ValueKey('replace-similar-apply-btn'),
        );
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();

        final updated = controller.project!.activeFeature.businessObjects
            .firstWhere((o) => o.id == fx.targetEnhId);
        expect(updated.technicalName, 'EnhancementOrder');
        expect(
          updated.attributes.map((a) => a.name),
          containsAll(const ['identifiers', 'enhancement', 'deliverySites']),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
