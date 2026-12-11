import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore() : super(Directory('mem_rev_mod_store'));

  final Map<String, SpecForgeProject> projects = <String, SpecForgeProject>{};
  String? _lastActive;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    projects[project.id] = project;
    _lastActive = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActive;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActive = projectId;
  }
}

class _MemDomainStore extends DomainCatalogStore {
  _MemDomainStore() : super(Directory('mem_rev_mod_store'));

  DomainCatalog catalog = DomainCatalog.empty;

  @override
  Future<DomainCatalog> load() async => catalog;

  @override
  Future<void> save(DomainCatalog next) async {
    next.validate();
    catalog = next;
  }
}

void main() {
  test(
    'absorbs 3 Event Storming dialects, rich BO fields, evidence, UseCases, Impact, Example Mapping, Fixtures and Design Catalog',
    () {
      final files = <String, String>{
        'index.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.index',
          'schemaVersion': 2,
          'audit': {
            'repository': 'shop-monolith',
            'status': 'partial',
            'summary': 'Plateforme e-commerce multi-domaines.',
            'nextSteps': ['Inspecter legacy/'],
          },
          'manifest': {
            'indexFile': 'index.json',
            'boundedContextFiles': [
              {
                'boundedContextId': 'bc-orders',
                'slug': 'orders',
                'name': 'Commandes',
                'path': 'bounded-contexts/orders.json',
                'bddPath': 'bdd/orders.bdd.json',
                'status': 'complete',
              },
              {
                'boundedContextId': 'bc-payments',
                'slug': 'payments',
                'name': 'Paiements',
                'path': 'bounded-contexts/payments.json',
                'bddPath': 'bdd/payments.bdd.json',
                'status': 'complete',
              },
            ],
            'bddFiles': {
              'glossaryPath': 'bdd/glossary.json',
              'stepCatalogPath': 'bdd/step-catalog.json',
            },
          },
          'domains': [
            {
              'id': 'dom-commerce',
              'name': 'Commerce',
              'description': 'Domaine commercial',
            },
          ],
          'boundedContexts': [
            {
              'id': 'bc-orders',
              'slug': 'orders',
              'domainIds': ['dom-commerce'],
              'name': 'Commandes',
              'strategicType': 'core',
              'systemIds': ['sys-web'],
              'capabilityIds': ['cap-checkout'],
              'exposedApis': [
                {
                  'id': 'api-orders-create',
                  'name': 'Création commande',
                  'protocol': 'REST',
                  'endpoint': 'POST /api/orders',
                  'systemId': 'sys-web',
                },
              ],
              'publishedEventIds': ['evt-order-created'],
              'assessment': 'observed',
              'evidenceIds': ['ev-1'],
            },
            {
              'id': 'bc-payments',
              'slug': 'payments',
              'domainIds': ['dom-commerce'],
              'name': 'Paiements',
              'strategicType': 'supporting',
              'systemIds': ['sys-web', 'sys-stripe'],
              'capabilityIds': ['cap-checkout'],
              'assessment': 'inferred',
              'evidenceIds': ['ev-2'],
            },
          ],
          'contextMapRelations': [
            {
              'id': 'rel-orders-payments',
              'upstreamContextId': 'bc-orders',
              'downstreamContextId': 'bc-payments',
              'relationType': 'customerSupplier',
              'dependencyMode': 'syncApi',
              'description': 'Encaissement des commandes',
              'evidenceIds': ['ev-2'],
            },
          ],
          'dependencies': [
            {
              'id': 'dep-stripe',
              'sourceContextId': 'bc-payments',
              'sourceSystemId': 'sys-web',
              'targetContextId': null,
              'targetSystemId': 'sys-stripe',
              'mode': 'syncApi',
              'protocol': 'HTTPS / Stripe SDK',
              'criticality': 'critical',
              'description': 'Passerelle carte bancaire',
              'evidenceIds': ['ev-2'],
            },
          ],
          'c4Model': {
            'actors': [
              {
                'id': 'actor-buyer',
                'name': 'Acheteur',
                'isExternal': true,
              },
            ],
            'containers': [
              {
                'id': 'c4-web',
                'name': 'Portail Web',
                'technology': 'PHP',
                'kind': 'webApp',
                'boundedContextId': 'bc-orders',
                'systemId': 'sys-web',
              },
              {
                'id': 'c4-stripe',
                'name': 'Stripe API',
                'technology': 'SaaS',
                'kind': 'externalSystem',
                'systemId': 'sys-stripe',
              },
            ],
            'relations': [
              {
                'id': 'c4rel-1',
                'sourceId': 'actor-buyer',
                'targetId': 'c4-web',
                'label': 'Passe une commande',
              },
            ],
          },
          'systems': [
            {'id': 'sys-web', 'name': 'OpenShop Web', 'kind': 'monolith'},
            {'id': 'sys-stripe', 'name': 'Stripe', 'kind': 'externalApp'},
          ],
          'capabilities': [
            {
              'id': 'cap-checkout',
              'name': 'Prise de commande & Encaissement',
              'domainIds': ['dom-commerce'],
              'boundedContextIds': ['bc-orders', 'bc-payments'],
            },
          ],
          'macroBusinessRules': [
            {
              'id': 'rg-macro-tenant',
              'code': 'RG-MACRO-1',
              'title': 'Isolation multi-tenant stricte',
              'level': 'macro',
              'category': 'permission',
              'description': 'Chaque requête filtre par tenantId.',
              'boundedContextIds': ['bc-orders'],
              'assessment': 'inferred',
              'evidenceIds': ['ev-1'],
            },
          ],
          'evidence': [
            {
              'id': 'ev-1',
              'path': 'src/Orders/OrderService.php',
              'symbol': 'OrderService::submit',
              'startLine': 42,
              'endLine': 88,
              'kind': 'implementation',
              'summary': 'Validation et création de commande',
            },
            {
              'id': 'ev-2',
              'path': 'src/Payments/StripeDriver.php',
              'symbol': 'StripeDriver::charge',
              'startLine': 12,
              'endLine': 40,
              'kind': 'implementation',
              'summary': 'Appel Stripe PaymentIntent',
            },
          ],
          'coverage': [
            {
              'path': 'src/Orders',
              'status': 'inspected',
              'reason': 'Parcours complets',
            },
            {
              'path': 'legacy/',
              'status': 'notInspected',
              'reason': 'Hors budget',
            },
          ],
        }),
        'bounded-contexts/orders.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.context',
          'schemaVersion': 2,
          'audit': {'boundedContextId': 'bc-orders', 'slug': 'orders'},
          'features': [
            {
              'id': 'feat-order',
              'name': 'Commander',
              'description': 'Passage de commande',
            },
          ],
          'businessObjects': [
            {
              'id': 'obj-order',
              'name': 'Commande',
              'technicalNames': ['Order'],
              'kind': 'aggregate_root',
              'description': 'Agrégat commande.',
              'attributes': ['orderId', 'totalAmount', 'status'],
              'lifecycleStates': ['Brouillon', 'Soumise', 'Payée'],
              'relationships': [
                {
                  'targetObjectId': 'obj-line',
                  'type': 'hasMany',
                  'description': 'Lignes de commande',
                },
                'référencée par Facture',
              ],
              'invariants': ['Le montant total doit être positif.'],
              'assessment': 'observed',
              'evidenceIds': ['ev-1'],
            },
            {
              'id': 'obj-line',
              'name': 'Ligne de commande',
              'technicalNames': ['OrderLine'],
              'dddType': 'entity',
              'keyAttributes': ['lineId', 'quantity'],
              'assessment': 'inferred',
              'evidenceIds': ['ev-1'],
            },
          ],
          'businessRules': [
            {
              'id': 'rg-positive',
              'code': 'RG-001',
              'title': 'Montant positif obligatoire',
              'category': 'validation',
              'description': 'Refuse un total nul ou négatif.',
              'targetObjectIds': ['obj-order'],
              'enforcement': 'OrderService::submit()',
              'examples': [
                {
                  'given': 'total = 0',
                  'when': 'soumission',
                  'then': 'refusé',
                },
              ],
              'assessment': 'observed',
              'evidenceIds': ['ev-1'],
            },
          ],
          'domainEvents': [
            {
              'id': 'evt-order-created',
              'boundedContextId': 'bc-orders',
              'name': 'Commande créée',
              // Dialecte String pour data !
              'data': 'Émis après persistance de la commande.',
              'payloadFields': ['orderId', 'totalAmount'],
              'businessObjectId': 'obj-order',
            },
          ],
          'eventStormings': [
            {
              'id': 'es-orders',
              'boundedContextId': 'bc-orders',
              'flows': [
                {
                  'id': 'flow-postit',
                  'name': 'Passage de commande',
                  'actorPersonaIds': ['persona-buyer'],
                  // Dialecte 3 : 1 post-it par étape (kind: command/policy/event)
                  'steps': [
                    {
                      'order': 1,
                      'kind': 'command',
                      'label': 'Soumettre le panier',
                      'refId': 'obj-order',
                    },
                    {
                      'order': 2,
                      'kind': 'event',
                      'label': 'Commande créée',
                      'domainEventId': 'evt-order-created',
                    },
                    {
                      'order': 3,
                      'kind': 'policy',
                      'label': 'Déclencher le paiement en ligne',
                      'notes': 'Redirige vers Stripe si reste à charge > 0',
                    },
                    {
                      'order': 4,
                      'kind': 'event',
                      'label': 'Paiement demandé',
                    },
                  ],
                },
              ],
            },
          ],
          'crossContextReferences': [
            {
              'targetBoundedContextId': 'bc-payments',
              'relationshipType': 'customerSupplier',
              'description': 'Délègue l’encaissement',
              'evidenceIds': ['ev-2'],
            },
          ],
          'openQuestions': [
            {
              'id': 'q-ord-1',
              'question': 'Peut-on annuler après paiement ?',
              'impact': 'Remboursement Stripe',
              'context': 'Aucune route d’annulation détectée',
              'relatedIds': ['obj-order'],
            },
          ],
        }),
        'bounded-contexts/payments.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.context',
          'schemaVersion': 2,
          'audit': {'boundedContextId': 'bc-payments', 'slug': 'payments'},
          'businessObjects': [],
          'businessRules': [],
          'domainEvents': [
            {
              'id': 'evt-paid',
              'boundedContextId': 'bc-payments',
              'name': 'Paiement confirmé',
              'data': ['paymentId'],
            },
          ],
          'eventStormings': [
            {
              'id': 'es-payments',
              'boundedContextId': 'bc-payments',
              'flows': [
                {
                  'id': 'flow-short-keys',
                  'name': 'Encaissement TPE',
                  // Dialecte 2 : clés courtes roleId / aggregateId / eventIds
                  'steps': [
                    {
                      'order': 1,
                      'roleId': 'role-buyer',
                      'command': 'Payer par carte',
                      'aggregateId': 'obj-order',
                      'eventIds': ['evt-paid'],
                    },
                  ],
                },
              ],
            },
          ],
        }),
        'bdd/orders.bdd.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.bdd',
          'schemaVersion': 1,
          'audit': {'boundedContextId': 'bc-orders', 'slug': 'orders'},
          'capabilities': [
            {
              'id': 'bdd-cap-1',
              'name': 'Passage de commande',
              'requirements': [
                {
                  'id': 'req-1',
                  'name': 'Refuser une commande vide',
                  'statement': 'Le système DOIT refuser une commande de montant 0.',
                  'businessObjectIds': ['obj-order'],
                  'businessRuleIds': ['rg-positive'],
                  'scenarios': [
                    {
                      'id': 'scn-1',
                      'name': 'Commande nominale',
                      'category': 'nominal',
                      'businessRuleIds': ['rg-positive'],
                      'steps': [
                        {
                          'keyword': 'GIVEN',
                          'text': 'un panier "P-1" de 45 euros',
                          'arguments': {'panierId': 'P-1', 'montant': 45},
                        },
                        {
                          'keyword': 'WHEN',
                          'text': 'l’acheteur soumet "P-1"',
                          'arguments': {'panierId': 'P-1'},
                        },
                        {
                          'keyword': 'THEN',
                          'text': 'la commande passe au statut "soumise"',
                          'arguments': {'statut': 'soumise'},
                        },
                      ],
                    },
                    {
                      'id': 'scn-2',
                      'name': 'Refus montant nul',
                      'category': 'refusal',
                      'businessRuleIds': ['rg-positive'],
                      'steps': [
                        {
                          'keyword': 'GIVEN',
                          'text': 'un panier "P-2" de 0 euros',
                          'arguments': {'panierId': 'P-2', 'montant': 0},
                        },
                        {
                          'keyword': 'WHEN',
                          'text': 'l’acheteur soumet "P-2"',
                          'arguments': {'panierId': 'P-2'},
                        },
                        {
                          'keyword': 'THEN',
                          'text': 'la soumission est refusée',
                          'arguments': {'refus': true},
                        },
                      ],
                    },
                  ],
                },
              ],
            },
          ],
        }),
      };

      final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
      expect(bundle.evidenceById, hasLength(2));
      expect(bundle.coverage, hasLength(2));
      expect(bundle.missingNeighborBcIdsFor({'bc-orders'}), {'bc-payments'});

      // Vérifier le dialecte 3 (post-it regroupés) + dialecte 2 (clés courtes)
      final orderFlow = bundle.contextFilesByBcId['bc-orders']!.eventStormFlows.single;
      expect(orderFlow.steps, hasLength(2));
      expect(orderFlow.steps[0].commandName, 'Soumettre le panier');
      expect(orderFlow.steps[0].emittedEventIds, ['evt-order-created']);
      expect(orderFlow.steps[1].emittedEventLabels, ['Paiement demandé']);

      final payFlow = bundle.contextFilesByBcId['bc-payments']!.eventStormFlows.single;
      expect(payFlow.steps.single.commandName, 'Payer par carte');
      expect(payFlow.steps.single.emittedEventIds, ['evt-paid']);

      // Build projet sur bc-orders
      final plan = ReverseSpecProjectImporter.buildDefaultPlan(
        bundle,
        selectedBoundedContextIds: const {'bc-orders'},
      );
      final importRes = ReverseSpecProjectImporter.buildProject(
        bundle: bundle,
        plan: plan,
        options: const ReverseSpecImportOptions(),
      );
      final project = importRes.project;
      project.validate();

      // Objets métier enrichis (attributes, lifecycleStates, relations, aggregateRoot, invariants)
      final orderBo = project.businessObjects.firstWhere((o) => o.name == 'Commande');
      expect(orderBo.aggregateRoot, isTrue);
      expect(orderBo.attributes.map((a) => a.name), containsAll(['orderId', 'totalAmount', 'status']));
      expect(orderBo.lifecycleStates.map((s) => s.label), ['Brouillon', 'Soumise', 'Payée']);
      expect(orderBo.relations, hasLength(1));
      expect(orderBo.description, contains('Le montant total doit être positif.'));

      final lineBo = project.businessObjects.firstWhere((o) => o.name == 'Ligne de commande');
      expect(lineBo.aggregateRoot, isFalse);
      expect(lineBo.attributes.map((a) => a.name), containsAll(['lineId', 'quantity']));

      // RG locale + macroBusinessRule transverse + preuves source Markdown dans detailedSpec
      expect(project.businessRules, hasLength(2));
      expect(
        project.businessRules.first.detailedSpec,
        contains('src/Orders/OrderService.php:42-88'),
      );
      final macroRule = project.businessRules.firstWhere(
        (r) => r.title.contains('multi-tenant'),
      );
      expect(macroRule.description, startsWith('[Inféré]'));

      // UseCases + Impact Analysis + Example Mapping 3 couleurs + Fixtures QA
      expect(project.cahierDesCharges.useCases, isNotEmpty);
      expect(project.impactAnalysis.findings, isNotEmpty);
      expect(project.exampleMappings.single.rules, hasLength(2));
      expect(project.exampleMappings.single.totalExampleCount, greaterThanOrEqualTo(3));
      expect(project.exampleMappings.single.questions.single.impact, contains('Remboursement Stripe'));
      expect(project.qaSpec.fixtures, hasLength(2));
      expect(project.qaSpec.fixtures.first.payload['montant'], 45);

      // Registre de modération Reverse Spec peuplé
      expect(project.activeFeature.reverseSpecModeration.pendingCount, greaterThan(5));
      expect(importRes.stats.moderationPendingCount, greaterThan(5));

      // Import Urbanisme Design (fusion non destructive + idempotente)
      final design1 = ReverseSpecDesignImporter.mergeIntoCatalog(
        existing: DomainCatalog.empty,
        bundle: bundle,
        selectedBoundedContextIds: const {'bc-orders', 'bc-payments'},
      );
      expect(design1.stats.domainsAdded, 1);
      expect(design1.stats.boundedContextsAdded, 2);
      expect(design1.stats.contextMapRelationsAdded, 1);
      expect(design1.stats.dependenciesAdded, 1);
      expect(design1.stats.systemsAdded, 2);
      expect(design1.stats.c4ContainersAdded, 2);
      expect(design1.catalog.reverseSpecModeration.pendingCount, greaterThan(0));

      // Idempotence sur 2e fusion : 0 doublon ajouté
      final design2 = ReverseSpecDesignImporter.mergeIntoCatalog(
        existing: design1.catalog,
        bundle: bundle,
        selectedBoundedContextIds: const {'bc-orders', 'bc-payments'},
      );
      expect(design2.stats.totalAdded, 0);
    },
  );

  testWidgets(
    'ReverseSpecModerationBadge and Banner allow individual and bulk moderation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = SpecForgeController(
        store: _MemProjectStore(),
        domainCatalogStore: _MemDomainStore(),
      );
      addTearDown(controller.dispose);

      await controller.createProjectFromIdea(
        idea: 'Test modération',
        name: 'ModTest',
        autoKickoff: false,
      );
      final reg = ReverseSpecModerationRegistry.fromEntries([
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.businessRule,
          artifactId: 'rg_1',
          assessment: ReverseSpecAssessment.inferred,
          sourceContext: 'Commandes',
          evidenceRefs: const ['src/Order.php:10-20 (submit)'],
        ),
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.businessRule,
          artifactId: 'rg_2',
          assessment: ReverseSpecAssessment.observed,
          sourceContext: 'Commandes',
        ),
      ]);
      await controller.updateProject(
        controller.project!.copyWith(
          businessRules: [
            BusinessRuleSpec(id: 'rg_1', code: 'RG-001', title: 'Règle 1'),
            BusinessRuleSpec(id: 'rg_2', code: 'RG-002', title: 'Règle 2'),
          ],
          activeFeatureReverseSpecModeration: reg,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessRulesEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Bandeau + 2 badges présents
      expect(
        find.byKey(const ValueKey('reverse-mod-banner-businessRule')),
        findsOneWidget,
      );
      final badge1 = find.byKey(
        const ValueKey('reverse-mod-badge-businessRule:rg_1'),
      );
      expect(badge1, findsOneWidget);

      // Ouvrir le dialogue de modération sur rg_1 et valider avec une note
      await tester.tap(badge1);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reverse-mod-dialog')), findsOneWidget);
      expect(find.textContaining('src/Order.php:10-20'), findsOneWidget);
      await tester.tap(find.text('Validé'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('reverse-mod-note-field')),
        'Confirmé avec le PO',
      );
      await tester.tap(find.byKey(const ValueKey('reverse-mod-save-btn')));
      await tester.pumpAndSettle();

      final updatedEntry = controller
          .project!
          .activeFeature
          .reverseSpecModeration
          .entryFor(ReverseSpecArtifactKind.businessRule, 'rg_1');
      expect(updatedEntry?.status, ReverseSpecModerationStatus.approved);
      expect(updatedEntry?.reviewerNote, 'Confirmé avec le PO');

      // Valider en lot les éléments restants (rg_2)
      await tester.tap(find.byKey(const ValueKey('reverse-mod-approve-all')));
      await tester.pumpAndSettle();
      expect(
        controller.project!.activeFeature.reverseSpecModeration.pendingCount,
        0,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'real-world validation on opence-master/reverse-spec when present on disk',
    () async {
      const realPath = r'C:\Users\gauth\Downloads\opence-master\reverse-spec';
      if (!await Directory(realPath).exists()) return;

      final bundle = await ReverseSpecBundleLoader.loadFromPath(realPath);
      expect(bundle.boundedContexts, hasLength(8));
      expect(bundle.evidenceById.length, greaterThanOrEqualTo(200));
      expect(bundle.coverage, hasLength(13));
      expect(bundle.contextMapRelations, hasLength(15));
      expect(bundle.dependencies, hasLength(17));
      expect(bundle.glossaryTerms.length, greaterThanOrEqualTo(80));
      expect(bundle.stepCatalogEntries.length, greaterThanOrEqualTo(50));

      final allBcIds = {for (final bc in bundle.boundedContexts) bc.id};
      final plan = ReverseSpecProjectImporter.buildDefaultPlan(
        bundle,
        selectedBoundedContextIds: allBcIds,
      );
      final projRes = ReverseSpecProjectImporter.buildProject(
        bundle: bundle,
        plan: plan,
        options: const ReverseSpecImportOptions(),
      );
      projRes.project.validate();
      expect(projRes.stats.businessObjectsCount, greaterThanOrEqualTo(80));
      expect(projRes.stats.businessRulesCount, greaterThanOrEqualTo(150));
      expect(projRes.stats.eventStormStepsCount, greaterThanOrEqualTo(40));
      expect(projRes.stats.gherkinScenariosCount, greaterThanOrEqualTo(90));
      expect(projRes.stats.qaFixturesCount, greaterThan(0));
      expect(projRes.stats.impactFindingsCount, greaterThan(0));
      expect(projRes.stats.openQuestionsCount, greaterThan(30));
      expect(projRes.stats.moderationPendingCount, greaterThan(100));

      // Vérifier que les attributs des objets métier sont réellement importés
      final totalAttrs = projRes.project.allFeatures
          .expand((f) => f.businessObjects)
          .fold<int>(0, (sum, bo) => sum + bo.attributes.length);
      expect(totalAttrs, greaterThan(200));

      // Vérifier l'import Urbanisme / Design complet sur les 8 BC
      final designRes = ReverseSpecDesignImporter.mergeIntoCatalog(
        existing: DomainCatalog.empty,
        bundle: bundle,
        selectedBoundedContextIds: allBcIds,
      );
      designRes.catalog.validate();
      expect(designRes.stats.boundedContextsAdded, 8);
      expect(designRes.stats.domainsAdded, 5);
      expect(designRes.stats.contextMapRelationsAdded, greaterThan(0));
      expect(designRes.stats.systemsAdded, greaterThan(0));
      expect(designRes.stats.c4ContainersAdded, greaterThan(0));
    },
  );
}
