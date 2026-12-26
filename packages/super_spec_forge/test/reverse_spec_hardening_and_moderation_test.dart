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

  test(
    'ReverseSpecDesignImporter separates Business Capabilities (L1/L2, BC inheritance, bcIdMap) from Application Functions with Realization links',
    () {
      final existingCatalog = DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom_existing',
            domainCode: 'identite',
            name: 'Identité',
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc_existing_iam',
            domainId: 'dom_existing',
            code: 'iam-cse',
            name: 'IAM CSE',
            ownerTeam: 'Squad Plateforme',
            strategicType: CapabilityStrategicType.generic,
          ),
        ],
      );

      final files = <String, String>{
        'index.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.index',
          'schemaVersion': 2,
          'audit': {'repository': 'repo/cse', 'status': 'complete'},
          'domains': [
            {'id': 'dom-iam', 'name': 'Identité'},
          ],
          'boundedContexts': [
            {
              'id': 'bc-iam-raw',
              'slug': 'iam-cse',
              'name': 'IAM CSE',
              'domainIds': ['dom-iam'],
              'ownerTeam': 'Squad Plateforme',
              'strategicType': 'generic',
              'systemIds': ['sys-portal'],
              'capabilityIds': ['cap-iam-auth'],
              'contextFilePath': 'bounded-contexts/iam-cse.json',
            },
          ],
          'systems': [
            {
              'id': 'sys-portal',
              'name': 'Portail CSE',
              'kind': 'monolith',
              'description': 'Monolithe Web CSE',
            },
          ],
          'capabilities': [
            {
              'id': 'cap-iam',
              'code': 'identity-access-management',
              'name': 'Gestion des identités et accès',
              'description': 'Capacité L1 Strategy',
              'parentCapabilityId': null,
              'strategicType': 'generic',
              'domainIds': ['dom-iam'],
              'boundedContextIds': ['bc-iam-raw'],
            },
            {
              'id': 'cap-iam-auth',
              'code': 'beneficiary-authentication',
              'name': 'Authentification des bénéficiaires',
              'description': 'Capacité L2 Strategy',
              'parentCapabilityId': 'cap-iam',
              'strategicType': '',
              'ownerTeam': '',
              'domainIds': ['dom-iam'],
              'boundedContextIds': ['bc-iam-raw'],
            },
          ],
          'evidence': [
            {
              'id': 'ev-auth',
              'path': 'src/Auth/LoginController.php',
              'startLine': 10,
              'endLine': 40,
            },
          ],
        }),
        'bounded-contexts/iam-cse.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.context',
          'schemaVersion': 2,
          'audit': {'boundedContextId': 'bc-iam-raw', 'slug': 'iam-cse'},
          // Même si un contexte contient des `capabilities` parasites, elles ne
          // doivent PAS polluer la Capability Map (source exclusive : index.json).
          'capabilities': [
            {
              'id': 'cap-rogue-usecase',
              'name': 'Authentifier un salarié via MD5',
              'boundedContextIds': ['bc-iam-raw'],
            },
          ],
          'applicationFunctions': [
            {
              'id': 'appfn-cse-login',
              'code': 'cse-portal-login',
              'name': 'Authentifier un salarié sur le portail CSE',
              'description': 'Résolution CSE + vérification bcrypt/legacy MD5',
              'systemId': 'sys-portal',
              'realizedCapabilityIds': ['cap-iam-auth'],
              'subFunctions': [
                {
                  'id': 'appfn-cse-resolve-domain',
                  'code': 'resolve-cse-domain',
                  'name': 'Résoudre le CSE par nom de domaine',
                  'description': 'Associe le domaine HTTP au CSE',
                },
              ],
              'assessment': 'observed',
              'evidenceIds': ['ev-auth'],
            },
          ],
        }),
      };

      final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
      final res = ReverseSpecDesignImporter.mergeIntoCatalog(
        existing: existingCatalog,
        bundle: bundle,
        selectedBoundedContextIds: const {'bc-iam-raw'},
      );

      expect(res.stats.capabilitiesAdded, 2);
      expect(res.stats.applicationFunctionsAdded, 1);
      expect(res.catalog.enterpriseCapabilities, hasLength(2));
      expect(
        res.catalog.enterpriseCapabilities.any(
          (c) => c.id == 'cap-rogue-usecase',
        ),
        isFalse,
      );

      final l2Cap = res.catalog.enterpriseCapabilities.firstWhere(
        (c) => c.id == 'cap-iam-auth',
      );
      expect(l2Cap.parentCapabilityId, 'cap-iam');
      // Hérite du BC pré-existant (`generic` & `Squad Plateforme`), jamais `core` par défaut
      expect(l2Cap.strategicType, CapabilityStrategicType.generic);
      expect(l2Cap.ownerTeam, 'Squad Plateforme');
      expect(l2Cap.maturity, CapabilityMaturity.existing);
      // Remapping `bcIdMap` vers le BC pré-existant `bc_existing_iam`
      expect(l2Cap.linkedBoundedContextIds, ['bc_existing_iam']);
      // Lien ArchiMate Realization vers l'Application Function importée
      expect(l2Cap.linkedSystemCapabilityIds, ['appfn-cse-login']);

      final portalSvc = res.catalog.microservices.firstWhere(
        (m) => m.id == 'sys-portal',
      );
      expect(portalSvc.capabilities, hasLength(1));
      expect(portalSvc.capabilities.single.id, 'appfn-cse-login');
      expect(portalSvc.capabilities.single.subCapabilities, hasLength(1));
      expect(
        portalSvc.capabilities.single.subCapabilities.single.code,
        'resolve-cse-domain',
      );
      expect(
        res.catalog.reverseSpecModeration.entryFor(
          ReverseSpecArtifactKind.applicationFunction,
          'appfn-cse-login',
        ),
        isNotNull,
      );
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

      // Retirer les validés supprime le bandeau et les badges validés
      await tester.tap(
        find.byKey(const ValueKey('reverse-mod-clear-approved')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reverse-mod-banner-businessRule')),
        findsNothing,
      );
      expect(find.byType(ReverseSpecModerationBadge), findsNothing);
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

  test(
    'imports crossContextFlows, merges exposedApis on existing BC, seeds opt-in inboundEndpoints, persists auditReport, orphan roles, evidenceIds and parentRuleCode',
    () async {
      final files = <String, String>{
        'index.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.index',
          'schemaVersion': 2,
          'audit': {
            'repository': 'rcu-v2-sample',
            'revision': 'main@abc123',
            'status': 'complete',
            'executionMode': 'multiAgent',
            'summary': 'Audit complet RCU v2.',
            'nextSteps': ['Valider le découpage BC', 'Vérifier Pub/Sub'],
          },
          'manifest': {
            'indexFile': 'index.json',
            'boundedContextFiles': [
              {
                'boundedContextId': 'bc-profiles',
                'slug': 'profils',
                'name': 'Profils',
                'path': 'bounded-contexts/profils.json',
                'bddPath': 'bdd/profils.bdd.json',
                'status': 'complete',
              },
              {
                'boundedContextId': 'bc-convergence',
                'slug': 'convergence',
                'name': 'Convergence',
                'path': 'bounded-contexts/convergence.json',
                'status': 'complete',
              },
            ],
          },
          'domains': [
            {
              'id': 'dom-rcu',
              'name': 'Référentiel client',
              'description': 'Domaine RCU',
            },
          ],
          'systems': [
            {
              'id': 'sys-api',
              'name': 'RCU API',
              'kind': 'microservice',
              'assessment': 'observed',
              'evidenceIds': ['ev-api-1'],
            },
          ],
          'capabilities': [
            {
              'id': 'cap-prof',
              'name': 'Cycle de vie profil',
              'domainIds': ['dom-rcu'],
              'boundedContextIds': ['bc-profiles'],
              'assessment': 'observed',
              'evidenceIds': ['ev-api-1'],
            },
          ],
          'boundedContexts': [
            {
              'id': 'bc-profiles',
              'slug': 'profils',
              'domainIds': ['dom-rcu'],
              'name': 'Profils',
              'strategicType': 'core',
              'systemIds': ['sys-api'],
              'capabilityIds': ['cap-prof'],
              'exposedApis': [
                {
                  'id': 'api-create',
                  'name': 'Créer un profil',
                  'protocol': 'REST',
                  'endpoint': 'POST /v1/customer-profiles',
                  'systemId': 'sys-api',
                  'assessment': 'observed',
                  'evidenceIds': ['ev-api-1'],
                },
                {
                  'id': 'api-get',
                  'name': 'Consulter un profil',
                  'protocol': 'REST',
                  'endpoint': 'GET /v1/customer-profiles/:referenceNumber',
                  'systemId': 'sys-api',
                  'assessment': 'observed',
                  'evidenceIds': ['ev-api-2'],
                },
                {
                  'id': 'api-pubsub',
                  'name': 'Topic profil',
                  'protocol': 'Pub/Sub',
                  'endpoint': 'topic PUBSUB_PROFILE_UPDATED',
                  'systemId': 'sys-api',
                },
              ],
              'publishedEventIds': ['evt-created'],
              'evidenceIds': ['ev-api-1'],
            },
            {
              'id': 'bc-convergence',
              'slug': 'convergence',
              'domainIds': ['dom-rcu'],
              'name': 'Convergence',
              'strategicType': 'supporting',
              'systemIds': ['sys-api'],
              'exposedApis': [],
              'publishedEventIds': [],
            },
          ],
          'crossContextFlows': [
            {
              'id': 'ccflow-email',
              'name': 'Redirection changement email',
              'sourceContextId': 'bc-profiles',
              'triggerEventId': null,
              'targetContextId': 'bc-convergence',
              'targetCommand': 'Converger email',
              'policy': 'PATCH refuse le changement email',
              'description': 'Couplage par contrat API.',
              'assessment': 'observed',
              'evidenceIds': ['ev-flow-1'],
            },
          ],
          'macroBusinessRules': [
            {
              'id': 'rg-macro-email',
              'code': 'RG-M1',
              'title': 'Unicité email globale',
              'level': 'macro',
              'category': 'validation',
              'boundedContextIds': ['bc-profiles'],
              'evidenceIds': ['ev-api-1'],
            },
          ],
          'coverage': [
            {
              'path': 'src/profiles',
              'status': 'inspected',
              'reason': 'Contrôleurs lus',
              'boundedContextId': 'bc-profiles',
            },
            {
              'path': 'src/legacy-utils',
              'status': 'notInspected',
              'reason': 'Hors périmètre prioritaire',
            },
          ],
          'evidence': [
            {
              'id': 'ev-api-1',
              'path': 'src/profiles.controller.ts',
              'symbol': 'createProfile',
              'startLine': 10,
              'endLine': 30,
              'kind': 'implementation',
            },
            {
              'id': 'ev-api-2',
              'path': 'src/profiles.controller.ts',
              'symbol': 'getProfile',
              'startLine': 35,
              'endLine': 50,
              'kind': 'implementation',
            },
            {
              'id': 'ev-flow-1',
              'path': 'src/patch.usecase.ts',
              'symbol': 'patchProfile',
              'startLine': 12,
              'endLine': 40,
              'kind': 'implementation',
            },
          ],
        }),
        'bounded-contexts/profils.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.context',
          'schemaVersion': 2,
          'audit': {'boundedContextId': 'bc-profiles', 'slug': 'profils'},
          'initiatives': [
            {'id': 'init-rcu', 'name': 'Socle RCU'},
          ],
          'features': [
            {
              'id': 'feat-profiles',
              'initiativeId': 'init-rcu',
              'name': 'Gestion des profils',
              'evidenceIds': ['ev-api-1'],
            },
          ],
          'personas': [
            {
              'id': 'persona-ops',
              'name': 'Opérateur',
              'roleIds': ['role-ops'],
              'assessment': 'observed',
              'evidenceIds': ['ev-api-1'],
            },
          ],
          'roles': [
            {
              'id': 'role-ops',
              'name': 'Agent Ops',
              'permissions': ['Créer profil'],
              'evidenceIds': ['ev-api-1'],
            },
            {
              'id': 'role-batch',
              'name': 'Service Batch Automatisé',
              'description': 'Exécute les purges nocturnes',
              'permissions': ['Purger comptes inactifs', 'Republier events'],
              'assessment': 'observed',
              'evidenceIds': ['ev-api-2'],
            },
          ],
          'businessObjects': [
            {'id': 'obj-profile', 'name': 'ProfilClient', 'attributes': ['email']},
          ],
          'businessRules': [
            {
              'id': 'rg-micro-email',
              'code': 'RG-002',
              'title': 'Format email valide',
              'level': 'micro',
              'parentRuleId': 'rg-macro-email',
              'category': 'validation',
              'targetObjectIds': ['obj-profile'],
              'featureIds': ['feat-profiles'],
              'evidenceIds': ['ev-api-1'],
            },
          ],
          'domainEvents': [
            {
              'id': 'evt-created',
              'boundedContextId': 'bc-profiles',
              'name': 'Profil créé',
              'data': ['referenceNumber'],
            },
          ],
          'eventStormings': [],
        }),
        'bounded-contexts/convergence.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.context',
          'schemaVersion': 2,
          'audit': {'boundedContextId': 'bc-convergence', 'slug': 'convergence'},
          'features': [],
          'businessObjects': [],
          'businessRules': [],
          'domainEvents': [],
          'eventStormings': [],
        }),
        'bdd/profils.bdd.json': jsonEncode({
          'format': 'super_spec_forge.reverse_engineering.bdd',
          'schemaVersion': 1,
          'audit': {'boundedContextId': 'bc-profiles', 'slug': 'profils'},
          'capabilities': [
            {
              'id': 'bdd-cap-prof',
              'name': 'Cycle de vie profil',
              'requirements': [
                {
                  'id': 'req-create',
                  'name': 'Créer un profil client',
                  'statement': 'Le système DOIT créer un profil client valide.',
                  'featureIds': ['feat-profiles'],
                  'businessObjectIds': ['obj-profile'],
                  'businessRuleIds': ['rg-micro-email'],
                  'assessment': 'observed',
                  'evidenceIds': ['ev-api-1'],
                  'scenarios': [
                    {
                      'id': 'scn-create-ok',
                      'name': 'Création nominale',
                      'category': 'nominal',
                      'assessment': 'observed',
                      'evidenceIds': ['ev-api-2'],
                      'steps': [
                        {'keyword': 'WHEN', 'text': 'un profil est créé'},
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

      // Axe 2 : parsing crossContextFlows + détection de voisin manquant
      expect(bundle.crossContextFlows, hasLength(1));
      expect(
        bundle.missingNeighborBcIdsFor(const {'bc-profiles'}),
        contains('bc-convergence'),
      );

      // Option inboundEndpoints décochée par défaut
      const defaultOpts = ReverseSpecImportOptions();
      expect(defaultOpts.importInboundEndpoints, isFalse);

      final plan = ReverseSpecProjectImporter.buildDefaultPlan(
        bundle,
        selectedBoundedContextIds: const {'bc-profiles', 'bc-convergence'},
      );
      final projRes = ReverseSpecProjectImporter.buildProject(
        bundle: bundle,
        plan: plan,
        options: defaultOpts,
      );
      final project = projRes.project;
      final feat = project.allFeatures.firstWhere(
        (f) => f.name == 'Gestion des profils',
      );

      // Axe 2 : crossContextFlows importé en ImpactFindingSpec avec preuve
      expect(
        feat.impactAnalysis.findings.any(
          (f) => f.rationale.contains('Redirection changement email'),
        ),
        isTrue,
      );

      // Axe 3 : ReverseSpecAuditReport persisté + round-trip JSON & Store
      final report = project.reverseSpecAuditReport;
      expect(report, isNotNull);
      expect(report!.repository, 'rcu-v2-sample');
      expect(report.coverage, hasLength(2));
      expect(report.inspectedCount, 1);
      expect(report.notInspectedCount, 1);
      expect(report.nextSteps, hasLength(2));
      expect(report.crossContextFlowsCount, 1);
      expect(report.exposedApisCount, 3);

      final jsonRoundTrip = SpecForgeProject.fromJson(project.toJson());
      expect(jsonRoundTrip.reverseSpecAuditReport, report);

      final tempDir = await Directory.systemTemp.createTemp('ssf_audit_rep_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final store = SpecProjectStore(tempDir);
      await store.saveProject(project);
      final reloaded = await SpecProjectStore(tempDir).loadProject(project.id);
      expect(reloaded?.reverseSpecAuditReport, report);

      // Axe 4 : evidenceRefs propagées sur persona, requirement, gherkinScenario
      final mod = feat.reverseSpecModeration;
      final personaMod = mod.entriesForKinds(const {
        ReverseSpecArtifactKind.persona,
      });
      expect(
        personaMod.every((e) => e.evidenceRefs.isNotEmpty),
        isTrue,
      );
      final reqMod = mod.entriesForKinds(const {
        ReverseSpecArtifactKind.requirement,
      });
      expect(reqMod.single.evidenceRefs, isNotEmpty);
      final scnMod = mod.entriesForKinds(const {
        ReverseSpecArtifactKind.gherkinScenario,
      });
      expect(
        scnMod.single.evidenceRefs.first,
        contains('src/profiles.controller.ts:35-50'),
      );

      // Axe 5 : rôle orphelin dans Vision + parentRuleCode résolu en 2 passes
      expect(
        feat.vision.personas.any((p) => p.name == 'Service Batch Automatisé'),
        isTrue,
      );
      final orphanRolePersona = feat.vision.personas.firstWhere(
        (p) => p.name == 'Service Batch Automatisé',
      );
      expect(orphanRolePersona.goals, contains('Purger comptes inactifs'));

      final microRule = feat.businessRules.firstWhere(
        (r) => r.title == 'Format email valide',
      );
      final macroRule = feat.businessRules.firstWhere(
        (r) => r.title == 'Unicité email globale',
      );
      expect(microRule.parentRuleCode, macroRule.code);
      expect(
        BusinessRuleSpec.fromJson(microRule.toJson()).parentRuleCode,
        macroRule.code,
      );

      // Axe 1 & 2 (Design) : fusion non destructive sur BC existant + crossContextFlows
      final preExistingCatalog = DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom-rcu',
            domainCode: 'referentiel-client',
            name: 'Référentiel client',
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc-profiles',
            domainId: 'dom-rcu',
            code: 'profils',
            name: 'Profils',
            exposedApis: const [
              ExposedApiSpec(
                id: 'api-create',
                name: 'Créer un profil',
                protocol: 'REST',
                endpoint: 'POST /v1/customer-profiles',
              ),
            ],
          ),
        ],
      );

      // Sans opt-in inboundEndpoints : fusionne les 2 APIs manquantes sur BC existant, 0 inboundEndpoints
      final designDefault = ReverseSpecDesignImporter.mergeIntoCatalog(
        existing: preExistingCatalog,
        bundle: bundle,
        selectedBoundedContextIds: const {'bc-profiles', 'bc-convergence'},
      );
      final mergedBc = designDefault.catalog.boundedContexts.firstWhere(
        (b) => b.id == 'bc-profiles',
      );
      expect(mergedBc.exposedApis, hasLength(3));
      expect(designDefault.stats.exposedApisAdded, 2);
      expect(designDefault.stats.inboundEndpointsAdded, 0);
      expect(
        designDefault.catalog.domains.first.inboundEndpoints,
        isNull,
      );
      // crossContextFlow projeté en ContextMapRelation
      expect(
        designDefault.catalog.contextMapRelations.any(
          (r) =>
              r.upstreamContextId == 'bc-profiles' &&
              r.downstreamContextId == 'bc-convergence' &&
              r.description.contains('Redirection changement email'),
        ),
        isTrue,
      );
      // Modération API exposée porte evidenceRefs
      final apiMod = designDefault.catalog.reverseSpecModeration.entryFor(
        ReverseSpecArtifactKind.exposedApi,
        'api-get',
      );
      expect(apiMod, isNotNull);
      expect(
        apiMod!.evidenceRefs.first,
        contains('src/profiles.controller.ts:35-50'),
      );

      // Avec opt-in importInboundEndpoints = true : pré-remplit les 2 routes REST (normalise :referenceNumber -> {referenceNumber}) et ignore Pub/Sub
      final designWithInbound = ReverseSpecDesignImporter.mergeIntoCatalog(
        existing: preExistingCatalog,
        bundle: bundle,
        selectedBoundedContextIds: const {'bc-profiles', 'bc-convergence'},
        importInboundEndpoints: true,
      );
      expect(designWithInbound.stats.inboundEndpointsAdded, 2);
      final inboundDoc =
          designWithInbound.catalog.domains.first.inboundEndpoints;
      expect(inboundDoc, isNotNull);
      final sigs = [
        for (final ep in inboundDoc!.endpoints)
          '${DomainInboundEndpoints.methodOf(ep)} '
              '${DomainInboundEndpoints.openApiPathOf(ep)}',
      ];
      expect(sigs, contains('POST /v1/customer-profiles'));
      expect(
        sigs,
        contains('GET /v1/customer-profiles/{referenceNumber}'),
      );
      expect(sigs, hasLength(2));
    },
  );

  testWidgets(
    'showReverseSpecAuditReportDialog filters coverage and renders nextSteps, and rule card displays parentRuleCode chip',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final report = ReverseSpecAuditReport(
        repository: 'rcu-v2',
        status: 'complete',
        summary: 'Synthèse RCU v2.',
        exposedApisCount: 70,
        crossContextFlowsCount: 6,
        coverage: const [
          ReverseSpecAuditCoverageItem(
            path: 'src/profiles',
            status: 'inspected',
            reason: 'Inspecté',
          ),
          ReverseSpecAuditCoverageItem(
            path: 'src/legacy',
            status: 'notInspected',
            reason: 'À analyser plus tard',
          ),
        ],
        nextSteps: const ['Vérifier les consommateurs Pub/Sub'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () =>
                    showReverseSpecAuditReportDialog(context, report),
                child: const Text('Ouvrir rapport'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir rapport'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('reverse-spec-audit-report-dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('70 API exposée(s)'), findsOneWidget);
      expect(find.textContaining('6 flux inter-contextes'), findsOneWidget);
      expect(
        find.textContaining('Vérifier les consommateurs Pub/Sub'),
        findsOneWidget,
      );
      expect(find.textContaining('src/profiles'), findsOneWidget);
      expect(find.textContaining('src/legacy'), findsOneWidget);

      // Filtrer sur « Non inspectés »
      await tester.tap(find.text('Non inspectés (1)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('src/legacy'), findsOneWidget);
      expect(find.textContaining('src/profiles'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'ReverseSpecBusinessRule.fromJson resolves alias keys and derives readable title instead of technical id/slug',
    () {
      // 1. Titre omis : synthétisé depuis description (<= 20 mots) plutôt que rg-fab-08
      final missingTitle = ReverseSpecBusinessRule.fromJson(<String, Object?>{
        'id': 'rg-fab-08',
        'code': 'RG-008',
        'description':
            'Toute commande taguée #CANCELLED ou #CANCEL_REQUESTED est ignorée sans erreur lors de la mise en fabrication. Une commande sans carte passe directement à #MANUFACTURED.',
      });
      expect(missingTitle.title, isNot('rg-fab-08'));
      expect(missingTitle.title, isNot('RG-008'));
      expect(
        missingTitle.title,
        contains('Toute commande taguée #CANCELLED'),
      );
      expect(
        missingTitle.title.split(RegExp(r'\s+')).length,
        lessThanOrEqualTo(21),
      );

      // 2. Titre égal au slug id (ex. title: "rg-fab-09") : repli sur description
      final slugTitle = ReverseSpecBusinessRule.fromJson(<String, Object?>{
        'id': 'rg-fab-09',
        'code': 'RG-009',
        'title': 'rg-fab-09',
        'description':
            'Le fichier TXT généré est chiffré avec la clé PGP récupérée depuis GCP Secret Manager puis déposé sous l’extension .enc dans les deux buckets GCS.',
      });
      expect(
        slugTitle.title,
        'Le fichier TXT généré est chiffré avec la clé PGP récupérée depuis GCP Secret Manager puis déposé sous l’extension .enc…',
      );

      // 3. Alias 'statement' / 'name' reconnu directement
      final aliasTitle = ReverseSpecBusinessRule.fromJson(<String, Object?>{
        'id': 'rg-fab-10',
        'code': 'RG-010',
        'statement': 'Passage de la vente en statut livré à réception de shipping.completed',
        'description': 'Détail complet.',
      });
      expect(
        aliasTitle.title,
        'Passage de la vente en statut livré à réception de shipping.completed',
      );
    },
  );

  test(
    'ReverseSpecSystem.code is preserved and matched by serviceCode in ReverseSpecDesignImporter, and partiallyInspected normalizes to partial',
    () {
      final files = <String, String>{
        'index.json': jsonEncode(<String, Object?>{
          'format': 'super_spec_forge.reverse_engineering.index',
          'schemaVersion': 2,
          'audit': <String, Object?>{
            'repository': 'rcu-repo',
            'status': 'partial',
            'summary': 'Audit RCU',
          },
          'domains': <Object?>[
            <String, Object?>{'id': 'dom-rcu', 'name': 'RCU'},
          ],
          'boundedContexts': <Object?>[
            <String, Object?>{
              'id': 'bc-rcu',
              'slug': 'rcu',
              'name': 'RCU',
              'domainIds': <String>['dom-rcu'],
              'systemIds': <String>['sys-existing-renamed', 'sys-new-worker'],
            },
          ],
          'systems': <Object?>[
            <String, Object?>{
              'id': 'sys-existing-renamed',
              'code': 'api-rcu-v2',
              'name': 'Service RCU Renommé',
              'kind': 'microservice',
            },
            <String, Object?>{
              'id': 'sys-new-worker',
              'code': 'worker-rcu-sync',
              'name': 'Worker Synchronisation RCU',
              'kind': 'microservice',
            },
          ],
          'coverage': <Object?>[
            <String, Object?>{
              'path': 'src/legacy',
              'status': 'partiallyInspected',
              'reason': 'Inspection partielle',
            },
          ],
        }),
      };

      final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
      expect(bundle.systems.map((s) => s.code), ['api-rcu-v2', 'worker-rcu-sync']);
      expect(bundle.coverage.single.status, 'partial');
      expect(
        ReverseSpecAuditCoverageItem.fromJson(const <String, Object?>{
          'path': 'src/legacy',
          'status': 'partiallyInspected',
        }).status,
        'partial',
      );

      final existingCatalog = DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom_existing',
            domainCode: 'rcu',
            name: 'RCU',
          ),
        ],
        microservices: [
          Microservice(
            id: 'svc_preexisting',
            domainId: 'dom_existing',
            serviceCode: 'api-rcu-v2',
            name: 'API RCU v2',
          ),
        ],
      );

      final merged = ReverseSpecDesignImporter.mergeIntoCatalog(
        existing: existingCatalog,
        bundle: bundle,
        selectedBoundedContextIds: const {'bc-rcu'},
      );

      // api-rcu-v2 est matché par serviceCode (zéro doublon), et worker-rcu-sync conserve son code exact.
      expect(merged.stats.systemsAdded, 1);
      expect(
        merged.catalog.microservices.map((m) => m.serviceCode).toSet(),
        {'api-rcu-v2', 'worker-rcu-sync'},
      );
    },
  );
}
