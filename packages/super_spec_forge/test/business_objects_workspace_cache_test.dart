import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

BusinessObjectSpec _buildLargeSaleObject({
  String id = 'obj_sale',
  String extraAttrName = 'legacyCode',
}) {
  // 18 sous-objets racine + ~182 feuilles = 200 attributs cumulés.
  final rootAttrs = <BusinessAttribute>[];
  var remaining = 200;
  for (var g = 0; g < 18; g++) {
    final childCount = g == 17 ? (remaining - 1) : 10;
    remaining -= (1 + childCount);
    rootAttrs.add(
      BusinessAttribute(
        id: 'attr_group_$g',
        name: 'group$g',
        type: BusinessAttributeType.object,
        children: <BusinessAttribute>[
          for (var c = 0; c < childCount; c++)
            BusinessAttribute(
              id: 'attr_g${g}_c$c',
              name: (g == 0 && c == 0) ? extraAttrName : 'field${g}_$c',
              type: BusinessAttributeType.string,
              required: c == 0,
            ),
        ],
      ),
    );
  }
  return BusinessObjectSpec(
    id: id,
    name: 'Vente',
    technicalName: 'SaleData',
    description: 'Commande client B2B.',
    aggregateRoot: true,
    attributes: rootAttrs,
  );
}

BusinessObjectSpec _buildSmallObject({
  String id = 'obj_order',
  BusinessAttributeType amountType = BusinessAttributeType.number,
  bool includeExtra = false,
}) => BusinessObjectSpec(
  id: id,
  name: 'Commande',
  technicalName: 'Order',
  aggregateRoot: true,
  attributes: <BusinessAttribute>[
    BusinessAttribute(
      id: 'attr_id',
      name: 'id',
      type: BusinessAttributeType.uuid,
      required: true,
    ),
    BusinessAttribute(
      id: 'attr_amount',
      name: 'amount',
      type: amountType,
      required: true,
    ),
    if (includeExtra)
      BusinessAttribute(
        id: 'attr_note',
        name: 'note',
        type: BusinessAttributeType.string,
      ),
  ],
);

SpecForgeProject _buildProject({
  required BusinessObjectSpec feat1Obj,
  required BusinessObjectSpec feat2Obj,
  SpecPortfolioStatus feat1Status = SpecPortfolioStatus.validated,
  SpecForgeStage activeStage = SpecForgeStage.businessObjects,
  String activeFeatureId = 'feat_02',
}) {
  final now = DateTime.utc(2026, 12, 29, 10, 0);
  return SpecForgeProject(
    id: 'proj_cache_test',
    name: 'OMS Cache Test',
    initialIdea: 'Tests cache objets métiers',
    createdAt: now,
    updatedAt: now,
    initiatives: <SpecInitiative>[
      SpecInitiative(
        id: 'init_1',
        code: 'INIT-01',
        name: 'OMS',
        features: <SpecFeatureSpec>[
          SpecFeatureSpec(
            id: 'feat_01',
            code: 'FEAT-01',
            name: 'Création',
            status: feat1Status,
            currentStage: SpecForgeStage.businessObjects,
            businessObjects: <BusinessObjectSpec>[feat1Obj],
          ),
          SpecFeatureSpec(
            id: 'feat_02',
            code: 'FEAT-02',
            name: 'Approbation',
            status: SpecPortfolioStatus.inProgress,
            currentStage: activeStage,
            businessObjects: <BusinessObjectSpec>[feat2Obj],
          ),
        ],
      ),
    ],
    activeFeatureId: activeFeatureId,
  );
}

DomainCatalog _buildCatalogWithOrder({
  required BusinessAttributeType amountType,
}) {
  var contracts = DomainContracts.parse(
    'models:\n  Order: model\n\ncomponents:\n\ndto:\n  UnusedDto: xresponsedto\n\nmessage:\n',
  );
  final orderEntry = contracts.groups
      .expand((g) => g.children)
      .firstWhere((e) => e.name == 'Order');
  contracts = contracts.withModel(
    orderEntry.id,
    object: _buildSmallObject(id: orderEntry.id, amountType: amountType),
  );
  return DomainCatalog(
    domains: <FunctionalDomain>[
      FunctionalDomain(
        id: 'dom_oms',
        domainCode: 'oms',
        name: 'Gestion commandes',
        contracts: contracts,
      ),
    ],
  );
}

void main() {
  group('BusinessObjectsWorkspaceCache', () {
    test(
      'conserve le cache lors d’un changement d’étape et invalide immédiatement sur toute mutation (attribut, feature sœur, Design, préférences, feature active)',
      () {
        final cache = BusinessObjectsWorkspaceCache();
        addTearDown(cache.dispose);

        final baseProject = _buildProject(
          feat1Obj: _buildSmallObject(amountType: BusinessAttributeType.integer),
          feat2Obj: _buildSmallObject(amountType: BusinessAttributeType.number),
        );
        final catalogV1 = _buildCatalogWithOrder(
          amountType: BusinessAttributeType.integer,
        );
        const prefsV1 = BusinessObjectModelPreferences.defaults;

        final cross1 = cache.resolveCrossReport(baseProject);
        final diff1 = cache.resolveDiffSnapshot(
          project: baseProject,
          domainCatalog: catalogV1,
          modelPreferences: prefsV1,
        );
        final schema1 = cache.resolveSchemaValidations(
          project: baseProject,
          domainCatalog: catalogV1,
          modelPreferences: prefsV1,
        );
        expect(schema1, isNotNull);
        expect(schema1!['obj_order']?.isValid, isTrue);
        expect(cross1.warningObjectCount, 1);
        expect(diff1.bundles['obj_order']?.primaryReport?.modifiedCount, 1);

        // 1. Changement d'étape uniquement -> HIT strict (mêmes instances).
        final stageSwitched = baseProject.copyWith(
          currentStage: SpecForgeStage.businessRules,
        );
        expect(
          identical(cache.resolveCrossReport(stageSwitched), cross1),
          isTrue,
        );
        expect(
          identical(
            cache.resolveDiffSnapshot(
              project: stageSwitched,
              domainCatalog: catalogV1,
              modelPreferences: prefsV1,
            ),
            diff1,
          ),
          isTrue,
        );
        expect(
          identical(
            cache.resolveSchemaValidations(
              project: stageSwitched,
              domainCatalog: catalogV1,
              modelPreferences: prefsV1,
            ),
            schema1,
          ),
          isTrue,
        );

        // 2. Mutation d'un attribut dans la feature active -> invalidation immédiate.
        final editedAttrProject = baseProject.copyWith(
          businessObjects: <BusinessObjectSpec>[
            _buildSmallObject(
              amountType: BusinessAttributeType.integer,
              includeExtra: true,
            ),
          ],
        );
        final cross2 = cache.resolveCrossReport(editedAttrProject);
        final diff2 = cache.resolveDiffSnapshot(
          project: editedAttrProject,
          domainCatalog: catalogV1,
          modelPreferences: prefsV1,
        );
        expect(identical(cross2, cross1), isFalse);
        expect(cross2.warningObjectCount, 0);
        expect(identical(diff2, diff1), isFalse);
        expect(diff2.bundles['obj_order']?.primaryReport?.modifiedCount, 0);
        expect(diff2.bundles['obj_order']?.primaryReport?.addedCount, 1);

        // 3. Mutation dans une feature sœur (statut ou objet) -> invalidation immédiate.
        final siblingChanged = _buildProject(
          feat1Obj: _buildSmallObject(amountType: BusinessAttributeType.number),
          feat2Obj: _buildSmallObject(amountType: BusinessAttributeType.number),
          feat1Status: SpecPortfolioStatus.inProgress,
        );
        final cross3 = cache.resolveCrossReport(siblingChanged);
        final diff3 = cache.resolveDiffSnapshot(
          project: siblingChanged,
          domainCatalog: catalogV1,
          modelPreferences: prefsV1,
        );
        expect(cross3.warningObjectCount, 0);
        expect(
          diff3.bundles['obj_order']?.siblingFeatureReports.single.isIdentical,
          isTrue,
        );

        // 4. Mutation du DomainCatalog (contrat Design) -> invalidation immédiate.
        expect(
          diff3.bundles['obj_order']?.designDomainReports.single.modifiedCount,
          1,
        );
        final catalogV2 = _buildCatalogWithOrder(
          amountType: BusinessAttributeType.number,
        );
        final diff4 = cache.resolveDiffSnapshot(
          project: siblingChanged,
          domainCatalog: catalogV2,
          modelPreferences: prefsV1,
        );
        expect(identical(diff4, diff3), isFalse);
        expect(
          diff4.bundles['obj_order']?.designDomainReports.single.modifiedCount,
          0,
        );

        // 5. Changement de préférences modèle -> invalidation du cache schéma & diff.
        final prefsV2 = prefsV1.copyWith(
          schemaStrictness: JsonSchemaStrictness.minimal,
        );
        final schemaAfterPrefs = cache.resolveSchemaValidations(
          project: siblingChanged,
          domainCatalog: catalogV2,
          modelPreferences: prefsV2,
        );
        expect(identical(schemaAfterPrefs, schema1), isFalse);

        // 6. Changement de feature active -> invalidation immédiate.
        final switchedFeature = baseProject.selectFeature('feat_01');
        final crossSwitched = cache.resolveCrossReport(switchedFeature);
        expect(crossSwitched.featureId, 'feat_01');
      },
    );

    test(
      'déporte les analyses d’un objet de 200 attributs via Isolate.run sans bloquer puis notifie et met en cache',
      () async {
        final cache = BusinessObjectsWorkspaceCache();
        addTearDown(cache.dispose);

        final largeFeat1 = _buildLargeSaleObject(extraAttrName: 'oldCode');
        final largeFeat2 = _buildLargeSaleObject(extraAttrName: 'newCode');
        expect(largeFeat2.totalAttributeCount, 200);

        final project = _buildProject(
          feat1Obj: largeFeat1,
          feat2Obj: largeFeat2,
        );
        const prefs = BusinessObjectModelPreferences.defaults;

        final done = Completer<void>();
        void listener() {
          if (!cache.hasPendingWork && !done.isCompleted) {
            done.complete();
          }
        }

        cache.addListener(listener);
        addTearDown(() => cache.removeListener(listener));

        // 1er appel sur 200 attributs : retour immédiat non bloquant + tâches lancées.
        final initialCross = cache.resolveCrossReport(project);
        final initialDiff = cache.resolveDiffSnapshot(
          project: project,
          domainCatalog: DomainCatalog.empty,
          modelPreferences: prefs,
        );
        final initialSchema = cache.resolveSchemaValidations(
          project: project,
          domainCatalog: DomainCatalog.empty,
          modelPreferences: prefs,
        );
        expect(initialCross.byObjectId, isEmpty);
        expect(initialDiff.bundles, isEmpty);
        expect(initialSchema, isNull);
        expect(cache.hasPendingWork, isTrue);

        await done.future.timeout(const Duration(seconds: 15));

        // Après achèvement des Isolates : cache chaud et exact.
        final warmCross = cache.resolveCrossReport(project);
        final warmDiff = cache.resolveDiffSnapshot(
          project: project,
          domainCatalog: DomainCatalog.empty,
          modelPreferences: prefs,
        );
        final warmSchema = cache.resolveSchemaValidations(
          project: project,
          domainCatalog: DomainCatalog.empty,
          modelPreferences: prefs,
        );
        expect(warmCross.byObjectId.containsKey('obj_sale'), isTrue);
        expect(warmDiff.bundles['obj_sale']?.primaryReport, isNotNull);
        expect(warmSchema, isNotNull);
        expect(warmSchema!['obj_sale']?.isValid, isTrue);

        // Changement d'étape -> 100% cache hit instantané sans relancer d'Isolate.
        final nextStageProject = project.copyWith(
          currentStage: SpecForgeStage.reviewExport,
        );
        expect(
          identical(cache.resolveCrossReport(nextStageProject), warmCross),
          isTrue,
        );
        expect(cache.hasPendingWork, isFalse);
      },
    );

    test(
      'SpecSchemaDslBridge.buildTreeNodes construit directement 200 attributs sans passer par YAML tout en préservant les erreurs de type inconnu',
      () {
        final largeObj = _buildLargeSaleObject();
        final project = _buildProject(feat1Obj: largeObj, feat2Obj: largeObj);
        final nodes = SpecSchemaDslBridge.buildTreeNodes(project);
        expect(nodes, hasLength(1));
        expect(nodes.single['objectId'], 'obj_sale');
        expect(nodes.single['totalAttributes'], 200);
        expect((nodes.single['children'] as List).length, 18);

        final brokenObj = BusinessObjectSpec(
          id: 'obj_ticket',
          name: 'Ticket',
          technicalName: 'SupportTicket',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'a_ref',
              name: 'contactId',
              type: BusinessAttributeType.reference,
              referenceObjectId: 'obj_contact',
            ),
          ],
        );
        final brokenProject = _buildProject(
          feat1Obj: brokenObj,
          feat2Obj: brokenObj,
        );
        expect(
          () => SpecSchemaDslBridge.buildTreeNodes(brokenProject),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'SupportTicket.contactId : type inconnu « ObjContact ».',
            ),
          ),
        );
      },
    );

    testWidgets(
      'AttributeSchemaPreviewCard n’invoque schemaBuilder qu’à l’ouverture de « Voir JSON Schema »',
      (tester) async {
        var buildCalls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AttributeSchemaPreviewCard(
                title: 'Aperçu JSON Schema (SaleData)',
                schemaBuilder: () {
                  buildCalls++;
                  return const <String, Object?>{'type': 'object'};
                },
                badges: const <String>['200/200 attributs'],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(buildCalls, 0);
        expect(
          find.byKey(const ValueKey('spec-attr-json-schema-preview')),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey('spec-attr-toggle-json-schema')),
        );
        await tester.pumpAndSettle();

        expect(buildCalls, 1);
        expect(
          find.byKey(const ValueKey('spec-attr-json-schema-preview')),
          findsOneWidget,
        );
      },
    );
  });
}
