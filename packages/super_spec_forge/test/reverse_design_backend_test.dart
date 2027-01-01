import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show JsonSchemaValidator;
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/services/exporters/prompt_generator/model_prompt_context.dart';
import 'package:super_spec_forge/services/exporters/prompt_generator/prompt_json_schema_builder.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'menu_navigation.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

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
  Future<List<SpecProjectSummary>> listProjects() async =>
      <SpecProjectSummary>[];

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
      super(Directory('memory_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

Map<String, String> _sampleMultiFiles() => <String, String>{
  'index.json': jsonEncode(<String, Object?>{
    'format': 'super_spec_forge.reverse_design_backend.index',
    'schemaVersion': '1.0',
    'audit': <String, Object?>{
      'repository': 'orders-backend',
      'revision': 'main@abc1234',
      'status': 'complete',
      'detectedTechStack': 'TypeScript / NestJS / PostgreSQL / Kafka',
      'detectedArchitecture': 'Architecture Hexagonale',
      'suggestedDomainName': 'Gestion des commandes',
      'suggestedDomainCode': 'order-management',
      'summary': 'Audit complet du service commandes.',
    },
    'manifest': <String, Object?>{
      'valueObjectsFile': 'value-objects.json',
      'modelsContractsFile': 'models-contracts.json',
      'outboundMappingFile': 'outbound-mapping.json',
      'useCasesOrchestrationFile': 'usecases-orchestration.json',
      'inboundEndpointsFile': 'inbound-endpoints.json',
    },
    'services': <Object?>[
      <String, Object?>{
        'serviceCode': 'orders-api',
        'name': 'Orders API',
        'kind': 'microservice',
        'baseUrl': '/api/v1',
      },
    ],
    'openQuestions': <Object?>[
      <String, Object?>{
        'id': 'oq_1',
        'question': 'Le délai d’expiration d’un brouillon est-il configurable ?',
        'impact': 'Règle de purge',
        'context': 'src/orders/order.entity.ts',
      },
    ],
  }),
  'value-objects.json': jsonEncode(<String, Object?>{
    'format': 'super_spec_forge.reverse_design_backend.value_objects',
    'schemaVersion': '1.0',
    'valueObjects': <Object?>[
      <String, Object?>{
        'id': 'vo_email',
        'scope': 'shared',
        'technicalName': 'EmailAddress',
        'name': 'Adresse email',
        'category': 'Contact',
        'version': '1.0.0',
        'kind': 'scalar',
        'primitiveType': 'email',
        'normalizationRules': <String>['trim', 'lowercase'],
        'examples': <Object?>[
          <String, Object?>{'value': 'alice@example.com', 'isValid': true},
          <String, Object?>{
            'value': 'bad-email',
            'isValid': false,
            'reason': 'Format invalide',
          },
        ],
      },
      <String, Object?>{
        'id': 'vo_money',
        'scope': 'domain',
        'technicalName': 'OrderAmount',
        'name': 'Montant de commande',
        'category': 'Finance',
        'version': '1.0.0',
        'kind': 'composite',
        'fields': <Object?>[
          <String, Object?>{
            'name': 'value',
            'type': 'number',
            'required': true,
          },
          <String, Object?>{
            'name': 'currency',
            'type': 'string',
            'required': true,
          },
        ],
        'crossFieldRules': <String>['value >= 0'],
      },
    ],
  }),
  'models-contracts.json': jsonEncode(<String, Object?>{
    'format': 'super_spec_forge.reverse_design_backend.models_contracts',
    'schemaVersion': '1.0',
    'contracts': <Object?>[
      <String, Object?>{
        'group': 'models',
        'contractType': 'part',
        'technicalName': 'OrderLine',
        'title': 'Ligne de commande',
        'version': '1.0.0',
        'attributes': <Object?>[
          <String, Object?>{'name': 'sku', 'type': 'string', 'required': true},
          <String, Object?>{
            'name': 'quantity',
            'type': 'int',
            'required': true,
          },
        ],
      },
      <String, Object?>{
        'group': 'models',
        'contractType': 'model',
        'technicalName': 'Order',
        'title': 'Commande client',
        'version': '1.0.0',
        'isAggregateRoot': true,
        'lifecycleStates': <String>['draft', 'confirmed', 'canceled'],
        'attributes': <Object?>[
          <String, Object?>{
            'name': 'id',
            'type': 'uuid',
            'required': true,
            'unique': true,
          },
          <String, Object?>{
            'name': 'customerEmail',
            'type': 'vo',
            'valueObject': 'EmailAddress',
            'required': true,
          },
          <String, Object?>{
            'name': 'total',
            'type': 'vo',
            'valueObject': 'OrderAmount',
            'required': true,
          },
          <String, Object?>{
            'name': 'lines',
            'type': 'ref',
            'referenceObject': 'OrderLine',
            'isArray': true,
            'required': true,
          },
        ],
        'businessRules': <Object?>[
          <String, Object?>{
            'code': 'RG-001',
            'title': 'Commande confirmée non vide',
            'category': 'validation',
            'trigger': 'Confirmation',
            'condition': 'lines est vide',
            'effect': 'Refuser',
          },
        ],
        'domainLayer': <String, Object?>{
          'invariants': <Object?>[
            <String, Object?>{
              'code': 'INV-001',
              'title': 'Au moins une ligne à la confirmation',
              'rules': <String>['lines.length > 0'],
              'associatedMethods': <String>['assertNonEmpty()'],
            },
          ],
          'stateChanges': <Object?>[
            <String, Object?>{
              'name': 'confirm',
              'title': 'Confirmer la commande',
              'fromStates': <String>['draft'],
              'toState': 'confirmed',
              'emittedEvents': <String>['OrderConfirmedEvent'],
            },
          ],
          'persistencePolicy': <String, Object?>{
            'repositoryPortName': 'OrderRepository',
            'concurrencyStrategy': 'optimisticVersion',
            'deletionStrategy': 'softDelete',
          },
        },
      },
      <String, Object?>{
        'group': 'dto',
        'contractType': 'createxdto',
        'technicalName': 'CreateOrderDto',
        'title': 'DTO création commande',
        'version': '1.0.0',
        'attributes': <Object?>[
          <String, Object?>{
            'name': 'customerEmail',
            'type': 'email',
            'required': true,
          },
        ],
      },
    ],
  }),
  'outbound-mapping.json': jsonEncode(<String, Object?>{
    'format': 'super_spec_forge.reverse_design_backend.outbound_mapping',
    'schemaVersion': '1.0',
    'calls': <Object?>[
      <String, Object?>{
        'group': 'stripe',
        'method': 'POST',
        'path': '/v1/payment_intents',
        'title': 'Créer une intention de paiement',
        'operationId': 'createPaymentIntent',
        'targetService': 'stripe-ext',
        'outboundPortName': 'PaymentGatewayPort',
        'outboundPortMethod': 'createIntent',
        'requestDomainModel': 'Order',
        'requestSource':
            'path:\nquery:\nheader:\n  Idempotency-Key: string!\ncookie:\nbody:\n  amount_cents: int!\n  currency: string!\n',
        'responsesSource': '200:\n  id: string!\n  status: string!\n',
        'requestMappings': <Object?>[
          <String, Object?>{
            'sourceKind': 'domainField',
            'sourcePath': 'total.value',
            'targetPath': 'body.amount_cents',
            'transformKind': 'formula',
            'transformExpression': '(value * 100).round()',
          },
        ],
        'errorMappings': <Object?>[
          <String, Object?>{
            'externalStatusOrCode': '402',
            'domainErrorName': 'PaymentDeclinedError',
            'retryable': false,
          },
        ],
        'resilience': <String, Object?>{
          'authScheme': 'bearerAuth',
          'secretConfigKey': 'STRIPE_SECRET_KEY',
          'timeoutMs': 4000,
          'maxRetries': 2,
        },
      },
      <String, Object?>{
        'group': 'events',
        'method': 'PUBLISH',
        'path': 'orders.{orderId:uuid}.confirmed',
        'title': 'Publier OrderConfirmedEvent',
        'outboundPortName': 'DomainEventBus',
        'outboundPortMethod': 'publish',
        'asyncProtocol': 'kafka',
        'messageName': 'OrderConfirmedEvent',
        'contentType': 'application/json',
        'requestSource':
            'parameters:\n  orderId: uuid!\nheaders:\npayload:\n  orderId: uuid!\n  customerEmail: EmailAddress!\n',
        'responsesSource': 'ack:\n  accepted: bool!\n',
      },
    ],
  }),
  'usecases-orchestration.json': jsonEncode(<String, Object?>{
    'format': 'super_spec_forge.reverse_design_backend.usecases_orchestration',
    'schemaVersion': '1.0',
    'cartography': <Object?>[
      <String, Object?>{
        'boundedContext': 'Commandes',
        'description': 'Cycle de vie des commandes',
        'useCaseCodes': <String>['UC-001'],
        'sagaCodes': <String>['SAGA-001'],
      },
    ],
    'useCases': <Object?>[
      <String, Object?>{
        'code': 'UC-001',
        'name': 'ConfirmOrder',
        'title': 'Confirmer une commande',
        'version': '1.0.0',
        'boundedContext': 'Commandes',
        'cqrsType': 'command',
        'targetAggregate': 'Order',
        'businessGoal': 'Valider la commande et déclencher le paiement.',
        'inboundPort': 'ConfirmOrderUseCase',
        'outboundPorts': <String>['OrderRepository', 'PaymentGatewayPort'],
        'emittedEvents': <String>['OrderConfirmedEvent'],
        'triggerInputs': <Object?>[
          <String, Object?>{'name': 'orderId', 'type': 'uuid', 'required': true},
        ],
        'outputs': <Object?>[
          <String, Object?>{'name': 'status', 'type': 'string', 'required': true},
        ],
        'possibleErrors': <String>['OrderNotFoundError', 'EmptyOrderError'],
        'scenarios': <Object?>[
          <String, Object?>{
            'name': 'Nominal : confirmation réussie',
            'isNominal': true,
            'given': <String>['Une commande brouillon valide'],
            'when': <String>['ConfirmOrder est appelé'],
            'then': <String>['Le statut devient confirmed'],
          },
        ],
      },
    ],
    'sagas': <Object?>[
      <String, Object?>{
        'code': 'SAGA-001',
        'name': 'OrderFulfillmentSaga',
        'title': 'Orchestration paiement & stock',
        'version': '1.0.0',
        'boundedContexts': <String>['Commandes', 'Paiement'],
        'coordinationMode': 'orchestration',
        'triggerEventOrCommand': 'OrderConfirmedEvent',
        'correlationKey': 'orderId',
        'mermaidDiagram': 'sequenceDiagram\n  Orders->>Payment: Charge\n',
        'compensationMatrix': <Object?>[
          <String, Object?>{
            'step': '1. Paiement',
            'nominalAction': 'ChargePayment',
            'compensationAction': 'RefundPayment',
            'rollbackTrigger': 'StockUnavailableEvent',
            'criticality': 'critical',
          },
        ],
      },
    ],
  }),
  'inbound-endpoints.json': jsonEncode(<String, Object?>{
    'format': 'super_spec_forge.reverse_design_backend.inbound_endpoints',
    'schemaVersion': '1.0',
    'endpoints': <Object?>[
      <String, Object?>{
        'group': 'orders',
        'method': 'POST',
        'path': '/api/v1/orders',
        'title': 'Créer une commande',
        'operationId': 'createOrder',
        'security': 'bearerAuth',
        'requestSource':
            'path:\nquery:\nheader:\ncookie:\nbody:\n  payload: CreateOrderDto!\n',
        'responsesSource': '201:\n  id: uuid!\n  email: EmailAddress!\n',
        'requestPropertyMeta': <String, Object?>{
          'body.payload': <String, Object?>{
            'description': 'Données de création de la commande',
          },
        },
      },
      <String, Object?>{
        'group': 'events',
        'method': 'SUBSCRIBE',
        'path': 'payments.{orderId:uuid}.authorized',
        'title': 'Consommer PaymentAuthorizedEvent',
        'asyncProtocol': 'kafka',
        'messageName': 'PaymentAuthorizedEvent',
        'contentType': 'application/json',
        'requestSource':
            'parameters:\n  orderId: uuid!\nheaders:\npayload:\n  orderId: uuid!\n  paymentId: string!\n',
        'responsesSource': 'reply:\n  status: string!\n',
      },
    ],
  }),
};

void main() {
  group('ReverseDesignBackendPrompt', () {
    test('normalise le dossier de sortie et inclut les 6 contrats + contexte', () {
      expect(
        normalizeReverseDesignBackendOutputDirectory('  ./audit\\backend/  '),
        'audit/backend',
      );
      expect(
        normalizeReverseDesignBackendOutputDirectory('   '),
        defaultReverseDesignBackendOutputDirectory,
      );

      final prompt = buildReverseDesignBackendPrompt(
        outputDirectory: 'rev-api',
        targetDomainName: 'Commandes',
        targetDomainCode: 'orders',
        existingValueObjects: const <String>['EmailAddress'],
        existingSystems: const <String>['stripe-ext (Stripe)'],
      );

      expect(prompt, contains('rev-api/index.json'));
      expect(prompt, contains('rev-api/value-objects.json'));
      expect(prompt, contains('rev-api/models-contracts.json'));
      expect(prompt, contains('reverse-spec/'));
      expect(prompt, contains('rev-api/outbound-mapping.json'));
      expect(prompt, contains('rev-api/usecases-orchestration.json'));
      expect(prompt, contains('rev-api/inbound-endpoints.json'));
      expect(prompt, contains('"targetDomainName": "Commandes"'));
      expect(prompt, contains('"EmailAddress"'));
      expect(prompt, contains('"stripe-ext (Stripe)"'));
      expect(prompt, contains('Lecture seule sur le code source'));
    });
  });

  group('ReverseDesignBackendBundleLoader & Importer', () {
    test('charge les 6 fichiers depuis le disque et pré-remplit les 5 assistants backend', () async {
      final tempDir = await Directory.systemTemp.createTemp('rev_design_be_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final files = _sampleMultiFiles();
      for (final entry in files.entries) {
        final file = File(
          '${tempDir.path}${Platform.pathSeparator}${entry.key}',
        );
        await file.writeAsString(entry.value);
      }

      final bundle = await ReverseDesignBackendBundleLoader.loadFromPath(
        tempDir.path,
      );
      expect(bundle.audit.suggestedDomainName, 'Gestion des commandes');
      expect(bundle.valueObjects.length, 2);
      expect(bundle.sharedValueObjectsCount, 1);
      expect(bundle.domainValueObjectsCount, 1);
      expect(bundle.contracts.length, 3);
      expect(bundle.domainLayersCount, 1);
      expect(bundle.businessRulesCount, 1);
      expect(bundle.outboundCalls.length, 2);
      expect(bundle.orchestration.useCases.length, 1);
      expect(bundle.orchestration.sagas.length, 1);
      expect(bundle.inboundEndpoints.length, 2);
      expect(bundle.inboundRestCount, 1);
      expect(bundle.inboundAsyncCount, 1);

      final existingCatalog = DomainCatalog(
        domains: const <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_orders',
            domainCode: 'orders',
            name: 'Commandes',
          ),
        ],
        microservices: const <Microservice>[
          Microservice(
            id: 'svc_stripe',
            domainId: 'dom_orders',
            serviceCode: 'stripe-ext',
            name: 'Stripe',
            kind: DomainSystemKind.externalApp,
          ),
        ],
      );

      final result = ReverseDesignBackendImporter.mergeIntoCatalog(
        existing: existingCatalog,
        bundle: bundle,
        options: const ReverseDesignBackendImportOptions(
          targetDomainId: 'dom_orders',
        ),
      );

      expect(result.warnings, isEmpty);
      expect(result.stats.domainCreated, isFalse);
      expect(result.stats.sharedValueObjectsImported, 1);
      expect(result.stats.domainValueObjectsImported, 1);
      expect(result.stats.contractsImported, 3);
      expect(result.stats.domainLayersImported, 1);
      expect(result.stats.businessRulesImported, 1);
      expect(result.stats.outboundCallsImported, 2);
      expect(result.stats.useCasesImported, 1);
      expect(result.stats.sagasImported, 1);
      expect(result.stats.inboundEndpointsImported, 2);

      // 1. Catalogue des Value Objects
      expect(result.catalog.sharedValueObjects.length, 1);
      expect(
        result.catalog.sharedValueObjects.single.technicalName,
        'EmailAddress',
      );
      final domain = result.catalog.domains.single;
      expect(domain.valueObjects.length, 1);
      expect(domain.valueObjects.single.technicalName, 'OrderAmount');

      // 2. Modèles & Contrats (références VO & Ref résolues + Couche Domain + RG)
      final contracts = domain.contracts!;
      final orderNode = contracts.groups
          .expand((g) => g.children)
          .firstWhere((n) => DomainContracts.technicalNameOf(n) == 'Order');
      final orderLineNode = contracts.groups
          .expand((g) => g.children)
          .firstWhere((n) => DomainContracts.technicalNameOf(n) == 'OrderLine');
      final orderObj = contracts.objectFor(orderNode);
      expect(
        orderObj.attributes
            .firstWhere((a) => a.name == 'customerEmail')
            .valueObjectId,
        result.catalog.sharedValueObjects.single.id,
      );
      expect(
        orderObj.attributes
            .firstWhere((a) => a.name == 'lines')
            .referenceObjectId,
        orderLineNode.id,
      );
      expect(
        contracts.domainLayerFor(orderNode).persistencePolicy.repositoryPortName,
        'OrderRepository',
      );
      expect(contracts.businessRulesFor(orderNode).length, 1);

      // 3. Mapping sortant (Stripe résolu + modèle Order résolu + AsyncAPI PUBLISH)
      final outbound = domain.outboundMappings!;
      expect(outbound.calls.length, 2);
      final stripeCall = outbound.calls.firstWhere(
        (c) => DomainOutboundMappings.methodOf(c) == 'POST',
      );
      final stripeDetails = outbound.detailsFor(stripeCall.id);
      expect(stripeDetails.targetServiceId, 'svc_stripe');
      expect(stripeDetails.requestDomainEntryId, orderNode.id);
      expect(stripeDetails.requestMappings.length, 1);
      expect(stripeDetails.errorMappings.length, 1);

      // 4. Cas d'usage & orchestration
      final orch = domain.useCaseOrchestration!;
      expect(orch.cartography.length, 1);
      expect(orch.useCases.single.name, 'ConfirmOrder');
      expect(orch.sagas.single.name, 'OrderFulfillmentSaga');

      // 5. Points d'entrée entrants (REST utilisant CreateOrderDto & EmailAddress + AsyncAPI SUBSCRIBE)
      final inbound = domain.inboundEndpoints!;
      expect(inbound.endpoints.length, 2);
      final postOrders = inbound.endpoints.firstWhere(
        (e) => DomainInboundEndpoints.methodOf(e) == 'POST',
      );
      expect(inbound.detailsFor(postOrders.id).operationId, 'createOrder');

      // Ré-import sans overwrite : ne duplique rien.
      final secondRun = ReverseDesignBackendImporter.mergeIntoCatalog(
        existing: result.catalog,
        bundle: bundle,
        options: const ReverseDesignBackendImportOptions(
          targetDomainId: 'dom_orders',
          overwriteExisting: false,
        ),
      );
      expect(secondRun.stats.totalImported, 0);
    });

    test('supporte la création automatique d’un nouveau domaine applicatif', () {
      final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
        _sampleMultiFiles(),
      );
      final result = ReverseDesignBackendImporter.mergeIntoCatalog(
        existing: DomainCatalog.empty,
        bundle: bundle,
        options: const ReverseDesignBackendImportOptions(),
      );
      expect(result.stats.domainCreated, isTrue);
      expect(result.domainName, 'Gestion des commandes');
      expect(result.catalog.domains.single.domainCode, 'order-management');
      expect(result.stats.totalImported, greaterThan(0));
    });

    test(
      'importe les appels sortants sans timeout/circuit-breaker, avec statuts 4xx, repli sans domainErrorName et avertit en cas de route dupliquée',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'outbound-mapping.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.outbound_mapping',
              'schemaVersion': '1.0',
              'calls': <Object?>[
                <String, Object?>{
                  'group': 'powercard',
                  'method': 'POST',
                  'path': '/CreateMerchant/V3',
                  'title': 'Créer un marchand',
                  'outboundPortName': 'PowercardPort',
                  'outboundPortMethod': 'createMerchant',
                  'requestSource': 'path:\nquery:\nheader:\ncookie:\nbody:\n  name: string!\n',
                  'responsesSource': '200:\n  merchantNumber: string!\n4xx:\n  errorCode: int\n',
                  'requestMappings': <Object?>[
                    <String, Object?>{
                      'sourceKind': 'domainField',
                      'sourcePath': 'name',
                      'targetPath': 'body.name',
                      'transformKind': 'direct',
                    },
                  ],
                  'errorMappings': <Object?>[
                    <String, Object?>{
                      'externalStatusOrCode': '400 already_exists',
                      'domainErrorName': '',
                      'retryable': false,
                      'fallbackStrategy': 'Considéré comme succès idempotent.',
                    },
                  ],
                  'resilience': <String, Object?>{
                    'authScheme': 'none',
                    'timeoutMs': 0,
                    'maxRetries': 0,
                    'backoffStrategy': 'none',
                    'circuitBreakerEnabled': false,
                    'failureThreshold': 0,
                  },
                },
                <String, Object?>{
                  'group': 'powercard',
                  'method': 'POST',
                  'path': '/CreateMerchant/V3',
                  'title': 'Variante sur la même route',
                  'outboundPortName': 'PowercardPort',
                  'outboundPortMethod': 'createMerchantVariant',
                  'resilience': <String, Object?>{
                    'authScheme': 'none',
                    'timeoutMs': 0,
                    'maxRetries': 0,
                    'backoffStrategy': 'none',
                    'circuitBreakerEnabled': false,
                    'failureThreshold': 0,
                  },
                },
              ],
            }),
          },
        );

        final result = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
        );

        expect(result.stats.outboundCallsImported, 1);
        final outbound = result.catalog.domains.single.outboundMappings!;
        expect(outbound.calls, hasLength(1));
        final call = outbound.calls.single;
        final details = outbound.detailsFor(call.id);
        expect(details.resilience.timeoutMs, 0);
        expect(details.resilience.circuitBreakerEnabled, isFalse);
        expect(details.resilience.failureThreshold, 0);
        expect(details.errorMappings.single.domainErrorName, isEmpty);
        expect(
          details.errorMappings.single.fallbackStrategy,
          contains('idempotent'),
        );
        expect(
          result.warnings,
          contains(contains('POST /CreateMerchant/V3')),
        );

        // Vérifie la normalisation OpenAPI 3.0.3 (4xx -> 4XX) et le round-trip JSON.
        final openApi = OutboundAclExporter.buildExternalContractDocument(
          call: call,
          details: details,
          requestSections: Yaml2JsonSchemasParser().parse(details.requestSource),
          responseSections: Yaml2JsonSchemasParser().parse(
            details.responsesSource,
          ),
        );
        final paths = openApi['paths']! as Map<String, Object?>;
        final postOp =
            (paths['/CreateMerchant/V3']! as Map<String, Object?>)['post']!
                as Map<String, Object?>;
        final responses = postOp['responses']! as Map<String, Object?>;
        expect(responses.containsKey('4XX'), isTrue);

        final roundtripped = DomainCatalog.fromJson(
          jsonDecode(jsonEncode(result.catalog.toJson())),
        );
        roundtripped.validate();
        expect(roundtripped.domains.single.outboundMappings!.calls, hasLength(1));
      },
    );

    test(
      'charge et importe des opérations GraphQL entrantes et sortantes dans ReverseDesignBackend',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
              'audit': <String, Object?>{
                'repository': 'company-gql-api',
                'suggestedDomainName': 'Entreprises GraphQL',
                'suggestedDomainCode': 'companies-gql',
              },
            }),
            'outbound-mapping.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.outbound_mapping',
              'schemaVersion': '1.0',
              'calls': <Object?>[
                <String, Object?>{
                  'group': 'sirene',
                  'method': 'QUERY',
                  'path': 'lookupCompanyBySiren',
                  'graphqlEndpoint': '/v3/graphql',
                  'title': 'Interroger SIRENE en GraphQL',
                  'outboundPortName': 'SireneDirectoryPort',
                  'outboundPortMethod': 'findBySiren',
                  'requestSource':
                      'headers:\narguments:\n  siren: string!\n',
                  'responsesSource': 'data:\n  legalName: string!\nerrors:\n',
                },
              ],
            }),
            'inbound-endpoints.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.inbound_endpoints',
              'schemaVersion': '1.0',
              'endpoints': <Object?>[
                <String, Object?>{
                  'group': 'graphql',
                  'method': 'QUERY',
                  'path': 'companyById',
                  'graphqlEndpoint': '/graphql',
                  'title': 'Consulter une entreprise',
                  'requestSource': 'headers:\narguments:\n  id: uuid!\n',
                  'responsesSource': 'data:\n  id: uuid!\n  name: string!\nerrors:\n',
                },
              ],
            }),
          },
        );

        expect(bundle.inboundGraphQlCount, 1);
        expect(bundle.inboundRestCount, 0);
        expect(bundle.outboundGraphQlCount, 1);

        final result = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
        );
        expect(result.warnings, isEmpty);
        final domain = result.catalog.domains.single;
        final inEp = domain.inboundEndpoints!.endpoints.single;
        expect(DomainInboundEndpoints.isGraphQlEndpoint(inEp), isTrue);
        expect(
          domain.inboundEndpoints!.detailsFor(inEp.id).effectiveGraphQlEndpoint,
          '/graphql',
        );
        final outCall = domain.outboundMappings!.calls.single;
        expect(DomainOutboundMappings.isGraphQlCall(outCall), isTrue);
        expect(
          domain.outboundMappings!.detailsFor(outCall.id).graphqlEndpoint,
          '/v3/graphql',
        );
      },
    );

    test(
      'importe les endpoints entrants avec requestPropertyMeta.example numérique/booléen/JSON et enum path param (ex. companies_v2)',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
              'audit': <String, Object?>{
                'repository': 'company-referential-api',
                'suggestedDomainName': 'Référentiel d’entreprises',
                'suggestedDomainCode': 'company-referential',
              },
            }),
            'value-objects.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.value_objects',
              'schemaVersion': '1.0',
              'valueObjects': <Object?>[
                <String, Object?>{
                  'scope': 'domain',
                  'name': 'NormalizedCompanyName',
                  'technicalName': 'NormalizedCompanyName',
                  'kind': 'scalar',
                  'primitiveType': 'string',
                },
                <String, Object?>{
                  'scope': 'domain',
                  'name': 'Siren',
                  'technicalName': 'Siren',
                  'kind': 'scalar',
                  'primitiveType': 'string',
                },
                <String, Object?>{
                  'scope': 'domain',
                  'name': 'Siret',
                  'technicalName': 'Siret',
                  'kind': 'scalar',
                  'primitiveType': 'string',
                },
              ],
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'entities',
                  'technicalName': 'CompanyEntity',
                  'contractType': 'model',
                  'title': 'Entreprise',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'siren',
                      'type': 'string',
                      'required': true,
                    },
                  ],
                },
              ],
            }),
            'inbound-endpoints.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.inbound_endpoints',
              'schemaVersion': '1.0',
              'endpoints': <Object?>[
                <String, Object?>{
                  'group': 'health',
                  'method': 'GET',
                  'path': '/health',
                  'title': 'Vérification de santé du service',
                  'operationId': 'HealthController_check',
                  'security': 'public',
                  'tags': <String>['Health'],
                  'version': '1.0.0',
                  'deprecated': false,
                  'requestSource': 'path:\nquery:\nheader:\ncookie:\nbody:\n',
                  'responsesSource': '200:\n  status: string!\n',
                },
                <String, Object?>{
                  'group': 'companies_v2',
                  'method': 'POST',
                  'path': '/v2/companies/{country}/search',
                  'title': 'Rechercher des entreprises par pays et critères (v2)',
                  'operationId': 'CompanyControllerV2_getCompanies',
                  'security': 'public',
                  'tags': <String>['Companies v2'],
                  'version': '2.0.0',
                  'deprecated': false,
                  'requestSource':
                      'path:\n  country: enum(fr)!\nquery:\n  offset: int?\n  limit: int?\nheader:\ncookie:\nbody:\n  zipCode: string?\n  name: NormalizedCompanyName?\n  siren: Siren?\n  siret: Siret?\n',
                  'responsesSource':
                      '200:\n  companies[]: CompanyEntity!\n  offset: int!\n  limit: int!\n  count: int!\n400:\n  statusCode: int!\n  message: json!\n  error: string?\n501:\n  statusCode: int!\n  message: string!\n  error: string?\n',
                  'requestPropertyMeta': <String, Object?>{
                    'path.country': <String, Object?>{
                      'description': 'Code pays cible',
                      'example': 'fr',
                    },
                    'query.limit': <String, Object?>{
                      'description': 'Nombre maximal',
                      'example': 20,
                    },
                    'query.offset': <String, Object?>{
                      'description': 'Décalage',
                      'example': 0,
                    },
                    'body.flags': <String, Object?>{
                      'description': 'Exemple booléen/objet',
                      'example': true,
                    },
                  },
                },
                <String, Object?>{
                  'group': 'companies_fr_v1',
                  'method': 'GET',
                  'path': '/companies/fr/by-siren/{siren}',
                  'title': 'Rechercher par SIREN (déprécié)',
                  'operationId': 'CompanyFrController_getCompanyBySiren',
                  'security': 'public',
                  'tags': <String>['Companies'],
                  'version': '1.0.0',
                  'deprecated': true,
                  'requestSource': 'path:\n  siren: Siren!\nquery:\nheader:\ncookie:\nbody:\n',
                  'responsesSource': '200:\n  companies[]: CompanyEntity!\n',
                },
              ],
            }),
          },
        );

        final result = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
        );

        expect(result.warnings, isEmpty);
        expect(result.stats.inboundEndpointsImported, 3);
        final inbound = result.catalog.domains.single.inboundEndpoints!;
        expect(inbound.endpoints, hasLength(3));
        expect(inbound.source, contains('companies_v2:'));
        expect(inbound.source, contains('POST /v2/companies/{country}/search:'));

        final v2Ep = inbound.endpoints.firstWhere(
          (e) =>
              DomainInboundEndpoints.openApiPathOf(e) ==
              '/v2/companies/{country}/search',
        );
        final v2Details = inbound.detailsFor(v2Ep.id);
        expect(v2Details.version, '2.0.0');
        expect(v2Details.requestPropertyMeta['query.limit']?.example, '20');
        expect(v2Details.requestPropertyMeta['query.offset']?.example, '0');
        expect(v2Details.requestPropertyMeta['body.flags']?.example, 'true');
      },
    );
  });

  group('ReverseDesignBackendView — intégration UI Design', () {
    testWidgets(
      'ouvre Reverse API Backend depuis Design > Reverse Design et pré-remplit les 5 assistants',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          SuperSpecForgeApp(controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        openMenuSection(tester, SpecForgeNavSection.tools);
        await tester.pumpAndSettle();

        final reverseCard = find.byKey(
          const ValueKey('nav-link-reverse_design_backend_api'),
        );
        await tester.ensureVisible(reverseCard);
        await tester.pumpAndSettle();

        await tester.tap(reverseCard);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('reverse-design-backend-view')),
          findsOneWidget,
        );
        expect(
          find.text('Reverse API Backend · Pilotage MCP'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-design-backend-mcp-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-mcp-status-banner')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'importe un bundle pré-chargé via le stepper et persiste les 5 assistants dans le contrôleur',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);

        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          _sampleMultiFiles(),
        );
        ReverseDesignBackendImportResult? callbackResult;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ReverseDesignBackendView(
                controller: controller,
                initialBundle: bundle,
                onImported: (res, {required openWizardId}) {
                  callbackResult = res;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Étape 1 -> Étape 2
        final nextToImport = find.byKey(
          const ValueKey('reverse-design-backend-next-to-import'),
        );
        await tester.ensureVisible(nextToImport);
        await tester.pumpAndSettle();
        await tester.tap(nextToImport);
        await tester.pumpAndSettle();
        expect(find.text('1. Modèles & Contrats'), findsOneWidget);
        expect(find.text('2. Catalogue des Value Objects'), findsOneWidget);
        expect(find.text('3. Mapping sortant'), findsOneWidget);
        expect(find.text('4. Cas d’usage & orchestration'), findsOneWidget);
        expect(find.text('5. Points d’entrée entrants'), findsOneWidget);

        // Étape 2 -> Étape 3
        final nextToTarget = find.byKey(
          const ValueKey('reverse-design-backend-next-to-target'),
        );
        await tester.ensureVisible(nextToTarget);
        await tester.pumpAndSettle();
        await tester.tap(nextToTarget);
        await tester.pumpAndSettle();

        // Lancer l'import
        final executeImport = find.byKey(
          const ValueKey('reverse-design-backend-execute-import'),
        );
        await tester.ensureVisible(executeImport);
        await tester.pumpAndSettle();
        await tester.tap(executeImport);
        await tester.pumpAndSettle();

        expect(callbackResult, isNotNull);
        expect(controller.domainCatalog.domains.length, 1);
        final importedDomain = controller.domainCatalog.domains.single;
        expect(importedDomain.contracts!.groups.expand((g) => g.children).length, 3);
        expect(importedDomain.valueObjects.length, 1);
        expect(controller.domainCatalog.sharedValueObjects.length, 1);
        expect(importedDomain.outboundMappings!.calls.length, 2);
        expect(importedDomain.useCaseOrchestration!.useCases.length, 1);
        expect(importedDomain.inboundEndpoints!.endpoints.length, 2);
        expect(find.byKey(const ValueKey('reverse-design-backend-merge-preview')), findsOneWidget);
        expect(find.byKey(const ValueKey('reverse-design-backend-conflict-strategy')), findsOneWidget);
      },
    );

    test(
      'prompt Reverse Design injecte service cible, BC, contrats, contexte Spec, dossier reverse-spec et assessment',
      () {
        final prompt = buildReverseDesignBackendPrompt(
          targetDomainName: 'Gestion Commandes',
          targetDomainCode: 'order-management',
          targetServiceName: 'Orders API',
          targetServiceCode: 'orders-api',
          reverseSpecDirectory: './reverse-spec/',
          existingBoundedContexts: const <String>['ordering (Commandes)'],
          existingContracts: const <String>['Order (model)'],
          specBusinessObjects: const <String>['Order (Commande) : id, status'],
          specBusinessRules: const <String>['RG-001 : Commande non vide'],
          specLexiconTerms: const <String>['Commande — Engagement client'],
        );
        expect(prompt, contains('"targetServiceCode": "orders-api"'));
        expect(prompt, contains('"reverseSpecDirectory": "reverse-spec"'));
        expect(prompt, contains('existingBoundedContexts'));
        expect(prompt, contains('existingContracts'));
        expect(prompt, contains('specBusinessObjects'));
        expect(prompt, contains('specBusinessRules'));
        expect(prompt, contains('specLexiconTerms'));
        expect(prompt, contains('"assessment": "observed|inferred|documentedOnly"'));
        expect(prompt, contains('grille de vocabulaire métier'));
        // 5 règles de complétude & fidélité Domaine
        expect(prompt, contains('Polymorphisme, héritage & unions discriminées'));
        expect(prompt, contains('"discriminator"'));
        expect(prompt, contains('Interdiction du type fourre-tout `json`'));
        expect(prompt, contains('Source de vérité Domaine > Persistence > DTO'));
        expect(prompt, contains('Triggers CRON / Batchs / CLI'));
        expect(prompt, contains('Bus d\'événements interne in-process'));
        expect(prompt, contains('Exclusions explicites'));
        expect(prompt, contains('Complétude 1:1 des DTOs, Messages et `enum`'));
      },
    );

    test(
      'previewMerge, smartMerge, services[], Context Map sortante, SpecOriginBaseline et modération complète sur les 5 assistants',
      () {
        final files = _sampleMultiFiles();
        // Injecter assessment + evidenceIds résolus sur les 5 fichiers
        final indexObj =
            jsonDecode(files['index.json']!) as Map<String, Object?>;
        indexObj['evidence'] = <Object?>[
          <String, Object?>{
            'id': 'ev_order',
            'path': 'src/orders/order.entity.ts',
            'symbol': 'Order',
          },
        ];
        files['index.json'] = jsonEncode(indexObj);

        final voObj =
            jsonDecode(files['value-objects.json']!) as Map<String, Object?>;
        final voList = voObj['valueObjects']! as List<Object?>;
        (voList.first! as Map<String, Object?>)['assessment'] = 'inferred';
        (voList.first! as Map<String, Object?>)['evidenceIds'] = <String>[
          'ev_order',
        ];
        files['value-objects.json'] = jsonEncode(voObj);

        final contractsObj =
            jsonDecode(files['models-contracts.json']!) as Map<String, Object?>;
        final contractList = contractsObj['contracts']! as List<Object?>;
        final orderContractJson = contractList
            .cast<Map<String, Object?>>()
            .firstWhere((c) => c['technicalName'] == 'Order');
        orderContractJson['assessment'] = 'documentedOnly';
        orderContractJson['evidenceIds'] = <String>['ev_order'];
        orderContractJson['extends'] = 'BaseOrder';
        orderContractJson['discriminatorValue'] = 'STANDARD';
        orderContractJson['discriminator'] = <String, Object?>{
          'propertyName': 'kind',
          'mapping': <String, String>{'STANDARD': 'Order'},
        };
        files['models-contracts.json'] = jsonEncode(contractsObj);

        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          files,
        );
        expect(bundle.valueObjects.first.assessment, ReverseSpecAssessment.inferred);
        expect(
          bundle.valueObjects.first.evidenceRefs,
          contains('src/orders/order.entity.ts (Order)'),
        );
        final loadedOrderContract = bundle.contracts.firstWhere(
          (c) => c.technicalName == 'Order',
        );
        expect(loadedOrderContract.assessment, ReverseSpecAssessment.documentedOnly);
        expect(
          loadedOrderContract.object.description,
          allOf(
            contains('Hérite de : BaseOrder'),
            contains('Valeur discriminateur : STANDARD'),
            contains('Discriminateur (kind) : STANDARD -> Order'),
          ),
        );

        final now = DateTime.utc(2026, 1, 1);
        final specProject = SpecForgeProject(
          id: 'proj_orders',
          name: 'Projet Commandes',
          initialIdea: 'Gestion des commandes clients',
          createdAt: now,
          updatedAt: now,
          businessObjects: <BusinessObjectSpec>[
            BusinessObjectSpec(
              id: 'spec_obj_order',
              name: 'Commande',
              technicalName: 'Order',
              attributes: <BusinessAttribute>[
                BusinessAttribute(
                  id: 'sa_1',
                  name: 'id',
                  type: BusinessAttributeType.uuid,
                  required: true,
                ),
              ],
            ),
          ],
        );

        final existingCatalog = DomainCatalog(
          domains: <FunctionalDomain>[
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'order-management',
              name: 'Gestion des commandes',
            ),
          ],
          boundedContexts: <BoundedContext>[
            BoundedContext(
              id: 'bc_orders',
              domainId: 'dom_orders',
              code: 'ordering',
              name: 'Commandes',
            ),
          ],
        );

        final preview = ReverseDesignBackendImporter.previewMerge(
          existing: existingCatalog,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(
            targetDomainId: 'dom_orders',
            importDetectedServices: true,
            linkSpecOriginBaselines: true,
          ),
          referenceSpecProject: specProject,
        );
        expect(preview.totalToAdd, greaterThan(0));
        expect(preview.totalConflicts, 0);
        expect(preview.servicesToAdd, 1);
        expect(preview.specBaselinesMatchable, 1);

        final firstImport = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: existingCatalog,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(
            targetDomainId: 'dom_orders',
            conflictStrategy: ReverseDesignConflictStrategy.smartMerge,
            importDetectedServices: true,
            syncOutboundDependencies: true,
            linkSpecOriginBaselines: true,
          ),
          referenceSpecProject: specProject,
        );

        // Services[] importé + auto-rattachement
        expect(firstImport.resolvedServiceId, isNotNull);
        expect(
          firstImport.catalog.microservices.any(
            (m) => m.serviceCode == 'orders-api',
          ),
          isTrue,
        );
        // Dépendances Context Map sortantes créées
        expect(firstImport.stats.outboundDependenciesAdded, greaterThan(0));
        expect(firstImport.catalog.contextDependencies, isNotEmpty);

        // SpecOriginBaseline rattaché sur Order
        final importedDomain = firstImport.catalog.domains.single;
        final orderNode = importedDomain.contracts!.groups
            .expand((g) => g.children)
            .firstWhere((n) => DomainContracts.technicalNameOf(n) == 'Order');
        expect(
          importedDomain.contracts!.details[orderNode.id]?.specOrigin?.specObjectId,
          'spec_obj_order',
        );
        expect(firstImport.stats.specBaselinesLinked, 1);

        // Modération complète sur les 5 assistants + services + dépendances
        final mod = firstImport.catalog.reverseSpecModeration;
        expect(
          mod.entriesForKinds(const {ReverseSpecArtifactKind.valueObject}),
          isNotEmpty,
        );
        expect(
          mod
              .entriesForKinds(const {ReverseSpecArtifactKind.domainContract})
              .firstWhere((e) => e.artifactId == orderNode.id)
              .assessment,
          ReverseSpecAssessment.documentedOnly,
        );
        expect(
          mod.entriesForKinds(const {ReverseSpecArtifactKind.outboundCall}),
          isNotEmpty,
        );
        expect(
          mod.entriesForKinds(
            const {ReverseSpecArtifactKind.useCaseOrchestration},
          ),
          isNotEmpty,
        );
        expect(
          mod.entriesForKinds(
            const {ReverseSpecArtifactKind.orchestrationSaga},
          ),
          isNotEmpty,
        );
        expect(
          mod.entriesForKinds(const {ReverseSpecArtifactKind.inboundEndpoint}),
          isNotEmpty,
        );
        expect(
          mod.entriesForKinds(
            const {ReverseSpecArtifactKind.contextDependency},
          ),
          isNotEmpty,
        );

        // Vérifier previewMerge détecte les conflits sur ré-import et smartMerge enrichit sans écraser
        final customOrderObj = importedDomain.contracts!
            .objectFor(orderNode)
            .copyWith(
              attributes: <BusinessAttribute>[
                ...importedDomain.contracts!.objectFor(orderNode).attributes,
                BusinessAttribute(
                  id: 'custom_attr',
                  name: 'customDesignTag',
                  type: BusinessAttributeType.string,
                ),
              ],
            );
        final customizedCatalog = firstImport.catalog.copyWith(
          domains: <FunctionalDomain>[
            importedDomain.copyWith(
              contracts: importedDomain.contracts!.withModel(
                orderNode.id,
                object: customOrderObj,
              ),
            ),
          ],
        );

        final secondPreview = ReverseDesignBackendImporter.previewMerge(
          existing: customizedCatalog,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(
            targetDomainId: 'dom_orders',
          ),
        );
        expect(secondPreview.totalConflicts, greaterThan(0));

        // Enrichir le bundle avec un nouvel attribut sur Order
        final updatedContractsJson =
            jsonDecode(files['models-contracts.json']!) as Map<String, Object?>;
        final orderContractToUpdate =
            (updatedContractsJson['contracts']! as List<Object?>)
                .cast<Map<String, Object?>>()
                .firstWhere((c) => c['technicalName'] == 'Order');
        (orderContractToUpdate['attributes']! as List<Object?>).add(<String, Object?>{
          'name': 'currency',
          'type': 'string',
          'required': true,
        });
        files['models-contracts.json'] = jsonEncode(updatedContractsJson);
        final updatedBundle =
            ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(files);

        final smartMerged = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: customizedCatalog,
          bundle: updatedBundle,
          options: const ReverseDesignBackendImportOptions(
            targetDomainId: 'dom_orders',
            conflictStrategy: ReverseDesignConflictStrategy.smartMerge,
          ),
        );
        final mergedOrder = smartMerged.catalog.domains.single.contracts!
            .objectFor(orderNode);
        final mergedAttrNames = mergedOrder.attributes.map((a) => a.name).toSet();
        expect(mergedAttrNames, contains('customDesignTag'));
        expect(mergedAttrNames, contains('currency'));
      },
    );

    testWidgets(
      'ValueObjectsCatalogView affiche le bandeau et badge de modération Reverse Design et permet de valider en lot',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          _sampleMultiFiles(),
        );
        final imported = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
        );
        await controller.updateDomainCatalog(imported.catalog);
        controller.setActiveDesignDomainId(imported.domainId);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueObjectsCatalogView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byType(ReverseSpecModerationBanner),
          findsOneWidget,
        );
        expect(
          find.byType(ReverseSpecModerationBadge),
          findsWidgets,
        );
        final approveAllBtn = find.text('Tout valider');
        expect(approveAllBtn, findsOneWidget);
        await tester.tap(approveAllBtn);
        await tester.pumpAndSettle();

        final remainingPending = controller
            .domainCatalog
            .reverseSpecModeration
            .entriesForKinds(const {ReverseSpecArtifactKind.valueObject})
            .where((e) => e.status == ReverseSpecModerationStatus.pendingReview);
        expect(remainingPending, isEmpty);

        // Purger les validés retire le bandeau vert et les pastilles
        final clearBtn = find.byKey(
          const ValueKey('reverse-mod-clear-approved'),
        );
        expect(clearBtn, findsOneWidget);
        await tester.tap(clearBtn);
        await tester.pumpAndSettle();
        expect(find.byType(ReverseSpecModerationBanner), findsNothing);
        expect(find.byType(ReverseSpecModerationBadge), findsNothing);
      },
    );

    testWidgets(
      'ModelsContractsView rafraîchit immédiatement les lignes du SuperTreeView lors de la validation rapide, du retrait individuel et du nettoyage des validés',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          _sampleMultiFiles(),
        );
        final imported = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
        );
        await controller.updateDomainCatalog(imported.catalog);
        controller.setActiveDesignDomainId(imported.domainId);

        final domain = controller.domainCatalog.domains.single;
        final orderNode = domain.contracts!.groups
            .expand((g) => g.children)
            .firstWhere((n) => DomainContracts.technicalNameOf(n) == 'Order');

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ModelsContractsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Validation rapide en 1 clic sur Order dans le SuperTreeView
        final quickApproveKey = ValueKey(
          'reverse-mod-quick-approve-domainContract:${orderNode.id}',
        );
        expect(find.byKey(quickApproveKey), findsOneWidget);
        await tester.tap(find.byKey(quickApproveKey));
        await tester.pumpAndSettle();

        // La ligne du TreeView doit immédiatement refléter le statut Validé
        // (plus de bouton quick-approve, apparition du bouton quick-dismiss)
        expect(find.byKey(quickApproveKey), findsNothing);
        final quickDismissKey = ValueKey(
          'reverse-mod-quick-dismiss-domainContract:${orderNode.id}',
        );
        expect(find.byKey(quickDismissKey), findsOneWidget);
        expect(
          controller.domainCatalog.reverseSpecModeration
              .entryFor(ReverseSpecArtifactKind.domainContract, orderNode.id)
              ?.status,
          ReverseSpecModerationStatus.approved,
        );

        // Retrait individuel du badge validé sur Order
        await tester.tap(find.byKey(quickDismissKey));
        await tester.pumpAndSettle();
        expect(
          find.byKey(
            ValueKey('contract-moderation-badge-${orderNode.id}'),
          ),
          findsNothing,
        );

        // Tout valider puis nettoyer les validés retire le bandeau et tous les badges
        await tester.tap(
          find.byKey(const ValueKey('reverse-mod-approve-all')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('reverse-mod-clear-approved')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ReverseSpecModerationBanner), findsNothing);
        expect(find.byType(ReverseSpecModerationBadge), findsNothing);
      },
    );

    test(
      'HexagonalDomainLayerSpec.fromJson expose une trace détaillée (section, index, type reçu et aperçu)',
      () {
        expect(
          () => HexagonalDomainLayerSpec.fromJson(<String, Object?>{
            'invariants': <Object?>['Montant strictement positif'],
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('domainLayer.invariants[0]'),
                contains('DomainInvariantSpec invalide'),
                contains('objet JSON attendu'),
                contains('reçu String'),
                contains('Montant strictement positif'),
              ),
            ),
          ),
        );
      },
    );

    test(
      'normalise les variantes IA (domainLayer/businessRules en chaînes, alias outbound/VO/UC/endpoints) et trace précisément les entrées invalides',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
              'audit': <String, Object?>{
                'repository': 'app-oms',
                'suggestedDomainName': 'OMS Ventes',
                'suggestedDomainCode': 'oms-sales',
              },
            }),
            'value-objects.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.value_objects',
              'schemaVersion': '1.0',
              'valueObjects': <Object?>[
                <String, Object?>{
                  'technicalName': 'EmailAddress',
                  'displayName': 'Adresse email',
                  'kind': 'scalar',
                  'primitiveType': 'email',
                  'validationRules': <String>[
                    'Format email valide',
                    'Mise en minuscules',
                  ],
                },
              ],
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'Sale',
                  'displayName': 'Vente / Commande',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'email',
                      'type': 'vo',
                      'voRef': 'EmailAddress',
                      'required': true,
                    },
                    <String, Object?>{
                      'name': 'items',
                      'type': 'ref',
                      'refTarget': 'SaleItem',
                      'required': true,
                    },
                  ],
                  'businessRules': <Object?>[
                    'RG-001',
                    'RG-002 : Montant total positif',
                  ],
                  'domainLayer': <String, Object?>{
                    'invariants': <Object?>[
                      'Clé unique composite (orderId, institutionId)',
                      42,
                    ],
                    'stateChanges': <Object?>['updateSaleStatus()'],
                    'queries': <Object?>['isChargeRequest()'],
                    'policyServices': <Object?>[
                      'CreateSaleData.verifyCompatibility()',
                    ],
                    'factories': <Object?>['CreateSaleData.cleanData()'],
                    'domainEvents': <Object?>['SaleCreatedEvent'],
                    'persistencePolicy': <String, Object?>{
                      'repositoryPortName': 'SaleDalInterface',
                      'portMethods': <Object?>['create', 'findById'],
                    },
                  },
                },
              ],
            }),
            'outbound-mapping.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.outbound_mapping',
              'schemaVersion': '1.0',
              'calls': <Object?>[
                <String, Object?>{
                  'group': 'sage',
                  'method': 'POST',
                  'path': '/v1/invoices',
                  'title': 'Créer facture Sage',
                  'requestMappings': <Object?>[
                    <String, Object?>{
                      'sourceField': 'sale.id',
                      'targetField': 'body.reference',
                      'transformation': 'formatId(sale.id)',
                    },
                    <String, Object?>{'badKeyOnly': 'x'},
                  ],
                  'responseMappings': <Object?>[
                    <String, Object?>{
                      'sourceField': '200.invoiceId',
                      'targetField': 'sale.invoiceId',
                      'transformation': 'direct',
                    },
                  ],
                  'errorMappings': <Object?>[
                    <String, Object?>{
                      'externalError': 'HTTP 409',
                      'domainErrorName': 'InvoiceAlreadyExists',
                      'fallbackStrategy': 'Fail fast',
                    },
                    <String, Object?>{'unexpected': 'y'},
                  ],
                },
              ],
            }),
            'usecases-orchestration.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.usecases_orchestration',
              'schemaVersion': '1.0',
              'cartography': <Object?>[
                <String, Object?>{
                  'boundedContext': 'commandes',
                  'useCaseIds': <String>['UC-001'],
                },
              ],
              'useCases': <Object?>[
                <String, Object?>{
                  'id': 'UC-001',
                  'name': 'CreateSale',
                  'boundedContext': 'commandes',
                  'cqrsType': 'command',
                  'triggerInputs': <String, Object?>{
                    'orderId': 'string',
                    'institutionId': 'InstitutionIdEnum',
                  },
                  'outputs': <String, Object?>{'saleId': 'uuid'},
                },
              ],
              'sagas': <Object?>[
                <String, Object?>{
                  'id': 'SAGA-001',
                  'name': 'OrderLifecycleSaga',
                  'boundedContext': 'commandes',
                },
              ],
            }),
            'inbound-endpoints.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.inbound_endpoints',
              'schemaVersion': '1.0',
              'endpoints': <Object?>[
                <String, Object?>{
                  'name': 'Create Sale',
                  'summary': 'Crée une vente',
                  'method': 'POST',
                  'path': '/v1/sales',
                  'security': <String, Object?>{
                    'type': 'none_in_app',
                    'note': 'Gateway perimeter',
                  },
                  'requestSource': 'body:\n  orderId: string!\n',
                  'responsesSource': '201:\n  id: string!\n',
                },
              ],
            }),
          },
        );

        // Les 3 entrées réellement invalides génèrent des traces détaillées (index + type/clés reçues)
        expect(bundle.warnings, hasLength(3));
        expect(
          bundle.warnings[0],
          allOf(
            contains('Couche Domain de « Sale » — invariants[2] ignoré'),
            contains('reçu int (42)'),
          ),
        );
        expect(
          bundle.warnings[1],
          allOf(
            contains('requestMappings[2] ignorée'),
            contains('clés reçues : badKeyOnly'),
          ),
        );
        expect(
          bundle.warnings[2],
          allOf(
            contains('errorMappings[2] ignorée'),
            contains('clés reçues : unexpected'),
          ),
        );

        // Toutes les données valides sont préservées et normalisées
        expect(bundle.valueObjects.single.spec.name, 'Adresse email');
        expect(
          bundle.valueObjects.single.spec.constraints,
          contains('Format email valide'),
        );
        final sale = bundle.contracts.single;
        expect(sale.title, 'Vente / Commande');
        expect(sale.object.attributes[0].valueObjectId, 'EmailAddress');
        expect(sale.object.attributes[1].referenceObjectId, 'SaleItem');
        expect(sale.businessRules, hasLength(2));
        expect(sale.businessRules[0].code, 'RG-001');
        expect(sale.businessRules[1].code, 'RG-002');
        expect(sale.businessRules[1].title, 'Montant total positif');
        expect(sale.domainLayer, isNotNull);
        expect(sale.domainLayer!.invariants, hasLength(1));
        expect(sale.domainLayer!.stateChanges, hasLength(1));
        expect(sale.domainLayer!.queries, hasLength(1));
        expect(sale.domainLayer!.policyServices, hasLength(1));
        expect(sale.domainLayer!.factories, hasLength(1));
        expect(sale.domainLayer!.domainEvents, hasLength(1));
        expect(sale.domainLayer!.persistencePolicy.portMethods, hasLength(2));

        expect(bundle.outboundCalls.single.mappingsCount, 3);
        expect(bundle.orchestration.cartography.single.useCaseCodes, [
          'UC-001',
        ]);
        expect(bundle.orchestration.useCases.single.code, 'UC-001');
        expect(bundle.orchestration.useCases.single.triggerInputs, hasLength(2));
        expect(bundle.orchestration.useCases.single.outputs, hasLength(1));
        expect(bundle.orchestration.sagas.single.code, 'SAGA-001');
        expect(bundle.orchestration.sagas.single.boundedContexts, ['commandes']);
        expect(bundle.inboundEndpoints.single.title, 'Create Sale');
        expect(bundle.inboundEndpoints.single.security, 'public');

        // Import complet sans erreur dans le catalogue Design
        final merged = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
        );
        final domain = merged.catalog.domains.single;
        expect(domain.outboundMappings!.calls, hasLength(1));
        final outDetails = domain.outboundMappings!.detailsFor(
          domain.outboundMappings!.calls.single.id,
        );
        expect(outDetails.requestMappings.single.sourcePath, 'sale.id');
        expect(outDetails.requestMappings.single.targetPath, 'body.reference');
        expect(
          outDetails.requestMappings.single.transformExpression,
          'formatId(sale.id)',
        );
        expect(outDetails.responseMappings.single.sourcePath, '200.invoiceId');
        expect(
          outDetails.errorMappings.single.externalStatusOrCode,
          'HTTP 409',
        );
        expect(domain.inboundEndpoints!.endpoints, hasLength(1));
      },
    );

    test(
      'prompt Reverse Design inclut les règles strictes de conformité JSON et impose les technicalName anglais du code',
      () {
        final prompt = buildReverseDesignBackendPrompt(
          specBusinessObjects: const <String>[
            'VenteCommandeSale (Vente / Commande (Sale))',
          ],
        );
        expect(prompt, contains('JAMAIS'));
        expect(prompt, contains('"sourcePath"'));
        expect(prompt, contains('"externalStatusOrCode"'));
        expect(prompt, contains('domainLayer'));
        expect(prompt, contains('businessRules'));
        expect(prompt, contains('`"security"` DOIT être une **CHAÎNE simple**'));
        expect(prompt, contains('en anglais uniquement'));
        expect(prompt, contains('NE recopie JAMAIS un `technicalName` français'));
      },
    );

    test(
      'réconcilie SpecOriginBaseline sur un contrat anglais (Sale) face à un objet Spec bilingue (Vente / Commande (Sale))',
      () {
        final now = DateTime.utc(2026, 1, 1);
        final specProject = SpecForgeProject(
          id: 'proj_oms',
          name: 'OMS',
          initialIdea: 'Gestion des ventes',
          createdAt: now,
          updatedAt: now,
          businessObjects: <BusinessObjectSpec>[
            BusinessObjectSpec(
              id: 'obj_so_sale',
              name: 'Vente / Commande (Sale)',
              technicalName: 'VenteCommandeSale',
            ),
          ],
        );
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
              'audit': <String, Object?>{
                'repository': 'app-oms',
                'suggestedDomainName': 'OMS',
                'suggestedDomainCode': 'oms',
              },
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'Sale',
                  'title': 'Vente / Commande',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'orderId',
                      'type': 'string',
                      'required': true,
                    },
                  ],
                },
              ],
            }),
          },
        );
        final merged = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(
            linkSpecOriginBaselines: true,
          ),
          referenceSpecProject: specProject,
        );
        expect(merged.stats.specBaselinesLinked, 1);
        final saleNode = merged.catalog.domains.single.contracts!.groups
            .expand((g) => g.children)
            .single;
        expect(
          merged
              .catalog
              .domains
              .single
              .contracts!
              .details[saleNode.id]
              ?.specOrigin
              ?.specObjectId,
          'obj_so_sale',
        );
      },
    );

    testWidgets(
      'ReverseDesignBackendView permet de déplier tous les avertissements au-delà des 8 premiers et propose la copie',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);

        final warnings = List<String>.generate(
          12,
          (i) => 'Avertissement détaillé numéro ${i + 1}',
        );
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          _sampleMultiFiles(),
          extraWarnings: warnings,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ReverseDesignBackendView(
                controller: controller,
                initialBundle: bundle,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Étape 1 -> Étape 2
        final nextToImport = find.byKey(
          const ValueKey('reverse-design-backend-next-to-import'),
        );
        await tester.ensureVisible(nextToImport);
        await tester.pumpAndSettle();
        await tester.tap(nextToImport);
        await tester.pumpAndSettle();

        expect(find.text('Avertissements de chargement (12)'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('rev-be-copy-warnings')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rev-be-toggle-warnings')),
          findsOneWidget,
        );
        expect(find.textContaining('Avertissement détaillé numéro 12'), findsNothing);

        final toggleWarnings = find.byKey(
          const ValueKey('rev-be-toggle-warnings'),
        );
        await tester.ensureVisible(toggleWarnings);
        await tester.pumpAndSettle();
        await tester.tap(toggleWarnings);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Avertissement détaillé numéro 12'),
          findsOneWidget,
        );
      },
    );

    test(
      'normalise constraints Map, array->isArray et exemples composites sur VO et Contrats',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'value-objects.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.value_objects',
              'schemaVersion': '1.0',
              'valueObjects': <Object?>[
                <String, Object?>{
                  'scope': 'shared',
                  'technicalName': 'MonetaryAmount',
                  'name': 'Montant monétaire',
                  'kind': 'composite',
                  'fields': <Object?>[
                    <String, Object?>{
                      'name': 'amount',
                      'type': 'number',
                      'required': true,
                      'constraints': <String, Object?>{'min': 0},
                    },
                    <String, Object?>{
                      'name': 'currency',
                      'type': 'string',
                      'required': true,
                      'constraints': <String, Object?>{
                        'maxLength': 3,
                        'default': 'EUR',
                      },
                    },
                  ],
                  'examples': <Object?>[
                    <String, Object?>{'amount': 150.5, 'currency': 'EUR'},
                  ],
                },
              ],
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'Sale',
                  'title': 'Vente',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'items',
                      'type': 'string',
                      'array': true,
                      'required': true,
                      'constraints': <String, Object?>{'minLength': 2},
                    },
                  ],
                },
              ],
            }),
          },
        );

        expect(bundle.warnings, isEmpty);
        final vo = bundle.valueObjects.single.spec;
        expect(vo.fields[0].schemaConstraints.minimum, 0);
        expect(vo.fields[1].schemaConstraints.maxLength, 3);
        expect(vo.fields[1].defaultValue, 'EUR');
        expect(vo.examples.single.value, contains('150.5'));

        final saleAttr = bundle.contracts.single.object.attributes.single;
        expect(saleAttr.isArray, isTrue);
        expect(saleAttr.schemaConstraints.minLength, 2);
      },
    );

    final omsBundlePath = Platform.environment['SPECFORGE_OMS_BUNDLE'];
    test(
      'validation sur un bundle OMS historique fourni explicitement',
      () async {
        final bundle = await ReverseDesignBackendBundleLoader.loadFromPath(
          omsBundlePath!,
        );
        expect(
          bundle.warnings.where((w) => w.contains('is not a subtype of type')),
          isEmpty,
        );
        expect(
          bundle.valueObjects.any((v) => v.spec.technicalName == 'AddressLocation'),
          isTrue,
        );
        expect(
          bundle.valueObjects.any((v) => v.spec.technicalName == 'MonetaryAmount'),
          isTrue,
        );
        expect(
          bundle.contracts.any((c) => c.technicalName == 'Sale'),
          isTrue,
        );
        expect(
          bundle.contracts.any((c) => c.technicalName == 'CreateSaleDto'),
          isTrue,
        );
      },
      skip: omsBundlePath == null
          ? 'Définir SPECFORGE_OMS_BUNDLE avec le chemin du bundle OMS de référence.'
          : false,
    );

    test(
      'déduplique les systèmes externes via alias normalisés (ex. GcpPubSub -> Google Pub/Sub) et inclut le guidage dans le prompt',
      () {
        final prompt = buildReverseDesignBackendPrompt(
          existingSystems: const <String>[
            'google-pubsub | Google Pub/Sub | externalApp | vendor:Google Cloud',
          ],
        );
        expect(
          prompt,
          contains('Réutilisation stricte des `serviceCode` & nommage canonique'),
        );
        expect(prompt, contains('GcpPubSub'));

        final existing = DomainCatalog(
          domains: const <FunctionalDomain>[
            FunctionalDomain(
              id: 'dom_oms',
              domainCode: 'oms',
              name: 'OMS',
            ),
            FunctionalDomain(
              id: 'dom_infra',
              domainCode: 'infra',
              name: 'Infra Transverse',
            ),
          ],
          microservices: const <Microservice>[
            Microservice(
              id: 'sys-pubsub',
              domainId: 'dom_infra',
              serviceCode: 'google-pubsub',
              name: 'Google Pub/Sub',
              kind: DomainSystemKind.externalApp,
              vendor: 'Google Cloud',
            ),
          ],
          boundedContexts: <BoundedContext>[
            BoundedContext(
              id: 'bc_oms',
              domainId: 'dom_oms',
              code: 'oms',
              name: 'OMS',
            ),
          ],
        );

        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'outbound-mapping.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.outbound_mapping',
              'schemaVersion': '1.0',
              'calls': <Object?>[
                <String, Object?>{
                  'group': 'pubsub',
                  'method': 'PUBLISH',
                  'path': 'sales.events',
                  'title': 'Publier un événement vente',
                  'targetService': 'GcpPubSub',
                  'outboundPortName': 'GcpPubSubPublisher',
                  'outboundPortMethod': 'publishSaleEvent',
                },
              ],
            }),
          },
        );

        final imported = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: existing,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(
            targetDomainId: 'dom_oms',
            importValueObjects: false,
            importModelsContracts: false,
            importUseCaseOrchestration: false,
            importInboundEndpoints: false,
            importOutboundMappings: true,
            syncOutboundDependencies: true,
          ),
        );

        expect(imported.stats.servicesCreated, 0);
        expect(imported.catalog.microservices, hasLength(1));
        expect(imported.catalog.microservices.single.id, 'sys-pubsub');

        final omsDomain = imported.catalog.domains.firstWhere(
          (d) => d.id == 'dom_oms',
        );
        final call = omsDomain.outboundMappings!.calls.single;
        expect(
          omsDomain.outboundMappings!.detailsFor(call.id).targetServiceId,
          'sys-pubsub',
        );
        expect(
          imported.catalog.contextDependencies.single.targetSystemId,
          'sys-pubsub',
        );
      },
    );

    test(
      'prompt corrige l’exemple relations (customer) et inclut les règles d’unicité et de fidélité',
      () {
        final prompt = buildReverseDesignBackendPrompt();
        expect(prompt, contains('"name": "customer"'));
        expect(prompt, contains('"cardinality": "0:1"'));
        expect(prompt, contains('"required": false'));
        expect(prompt, contains('### Règles d\'unicité et de fidélité (bloquantes)'));
        expect(prompt, contains('Un nom = une seule propriété'));
        expect(prompt, contains('VÉRIFICATION AVANT DE CONCLURE'));
        expect(
          prompt,
          isNot(contains('"description": "Composition des lignes de la commande"')),
        );
      },
    );

    test(
      'normalise attribut et relation identiques à l’import (avertissement + schéma JSON valide sans doublon required)',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
              'audit': <String, Object?>{
                'repository': 'convergence-api',
                'suggestedDomainName': 'Convergence',
                'suggestedDomainCode': 'convergence',
              },
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'part',
                  'technicalName': 'ConvergenceSessionMetadataData',
                  'title': 'Métadonnées session',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'source',
                      'type': 'string',
                      'required': true,
                    },
                  ],
                },
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'ConvergenceSessionData',
                  'title': 'Données de session',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'id',
                      'type': 'uuid',
                      'required': true,
                    },
                    <String, Object?>{
                      'name': 'metadata',
                      'type': 'ref',
                      'referenceObject': 'ConvergenceSessionMetadataData',
                      'required': true,
                    },
                  ],
                  'relations': <Object?>[
                    <String, Object?>{
                      'name': 'metadata',
                      'targetObject': 'ConvergenceSessionMetadataData',
                      'cardinality': '1:1',
                      'required': true,
                    },
                  ],
                },
              ],
            }),
          },
        );

        expect(bundle.validationReport.hasErrors, isFalse);
        expect(
          bundle.warnings,
          contains(
            contains('Relation redondante fusionnée avec l\'attribut'),
          ),
        );
        final sessionContract = bundle.contracts.firstWhere(
          (c) => c.technicalName == 'ConvergenceSessionData',
        );
        expect(sessionContract.object.relations, isEmpty);

        final merged = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
        );
        final domain = merged.catalog.domains.single;
        final contracts = domain.contracts!;
        final entry = contracts.groups
            .expand((g) => g.children)
            .firstWhere(
              (n) =>
                  DomainContracts.technicalNameOf(n) ==
                  'ConvergenceSessionData',
            );
        final otherEntries = [
          for (final MapEntry(:key, value: tech)
              in contracts.referenceTargetsOf(entry).entries)
            if (contracts.entryById(key) case final other?)
              contracts.objectFor(other).copyWith(technicalName: tech),
        ];
        final project = SpecForgeProject(
          id: 'p_conv',
          name: 'Convergence',
          initialIdea: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
          businessObjects: [contracts.objectFor(entry), ...otherEntries],
        );
        final preview = SpecSuperDesignerExporter.buildRepositoryPreview(
          project,
          contracts.objectFor(entry),
        );
        JsonSchemaValidator.validateSchemaDefinition(preview.schema);
        expect(
          JsonSchemaValidator.validate(preview.seed, preview.schema).isValid,
          isTrue,
        );
      },
    );

    test(
      'rejette attribut et relation de même nom mais de cibles différentes avec chemin explicite',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'part',
                  'technicalName': 'TargetA',
                  'title': 'Target A',
                },
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'part',
                  'technicalName': 'TargetB',
                  'title': 'Target B',
                },
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'ConflictModel',
                  'title': 'Modèle en conflit',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'metadata',
                      'type': 'ref',
                      'referenceObject': 'TargetA',
                      'required': true,
                    },
                  ],
                  'relations': <Object?>[
                    <String, Object?>{
                      'name': 'metadata',
                      'targetObject': 'TargetB',
                      'cardinality': '1:1',
                      'required': false,
                    },
                  ],
                },
              ],
            }),
          },
        );

        expect(bundle.validationReport.hasErrors, isTrue);
        expect(
          bundle.validationReport.errors.any(
            (e) =>
                e.path == 'models-contracts.json#/contracts[2]/relations' &&
                e.message.contains('cibles différentes'),
          ),
          isTrue,
        );
        expect(
          () => ReverseDesignBackendImporter.mergeIntoCatalog(
            existing: DomainCatalog.empty,
            bundle: bundle,
            options: const ReverseDesignBackendImportOptions(),
          ),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'reconstitue les champs hérités (extends) avec priorité enfant dans l’exportateur',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
              'audit': <String, Object?>{
                'repository': 'inheritance-api',
                'suggestedDomainName': 'Héritage',
                'suggestedDomainCode': 'inheritance',
              },
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'part',
                  'technicalName': 'BaseEntity',
                  'title': 'Entité de base',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'id',
                      'type': 'uuid',
                      'required': true,
                    },
                    <String, Object?>{
                      'name': 'label',
                      'type': 'string',
                      'required': false,
                    },
                  ],
                },
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'ChildEntity',
                  'title': 'Entité enfant',
                  'extends': 'BaseEntity',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'label',
                      'type': 'string',
                      'required': true,
                    },
                    <String, Object?>{
                      'name': 'code',
                      'type': 'string',
                      'required': true,
                    },
                  ],
                },
              ],
            }),
          },
        );

        final merged = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
          strictReferences: true,
        );
        final contracts = merged.catalog.domains.single.contracts!;
        final childNode = contracts.groups
            .expand((g) => g.children)
            .firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'ChildEntity',
            );
        final baseNode = contracts.groups
            .expand((g) => g.children)
            .firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'BaseEntity',
            );

        final childObj = contracts.objectFor(childNode);
        final baseObj = contracts.objectFor(baseNode);
        final project = SpecForgeProject(
          id: 'p_inh',
          name: 'Héritage',
          initialIdea: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
          businessObjects: [childObj, baseObj],
        );

        final preview = SpecSuperDesignerExporter.buildRepositoryPreview(
          project,
          childObj,
        );
        final itemSchema =
            ((preview.schema['properties']! as Map)['child_entities']!
                    as Map)['items']!
                as Map<String, Object?>;
        final props = itemSchema['properties']! as Map<String, Object?>;
        final req = (itemSchema['required']! as List).cast<String>();

        expect(props.keys, containsAll(<String>['id', 'label', 'code']));
        // 'label' hérité en optionnel est surchargé en requis par l'enfant sans doublon.
        expect(req, equals(<String>['id', 'label', 'code']));
        JsonSchemaValidator.validateSchemaDefinition(preview.schema);
        expect(
          JsonSchemaValidator.validate(preview.seed, preview.schema).isValid,
          isTrue,
        );
      },
    );

    test(
      'supporte un tableau racine DSL (200: Type[]! et body: Type[]!) en import et export OpenAPI',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
              'audit': <String, Object?>{
                'repository': 'batch-api',
                'suggestedDomainName': 'Batch',
                'suggestedDomainCode': 'batch',
              },
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'dto',
                  'contractType': 'xlistitemdto',
                  'technicalName': 'BatchOrderItemDto',
                  'title': 'Ligne de lot',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'id',
                      'type': 'uuid',
                      'required': true,
                    },
                  ],
                },
              ],
            }),
            'inbound-endpoints.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.inbound_endpoints',
              'schemaVersion': '1.0',
              'endpoints': <Object?>[
                <String, Object?>{
                  'group': 'orders',
                  'method': 'POST',
                  'path': '/api/v1/orders/batch',
                  'title': 'Créer un lot de commandes',
                  'operationId': 'createOrdersBatch',
                  'security': 'bearerAuth',
                  'requestSource':
                      'path:\nquery:\nheader:\ncookie:\nbody: BatchOrderItemDto[]!\n',
                  'responsesSource': '200: BatchOrderItemDto[]!\n',
                },
              ],
            }),
          },
        );

        expect(bundle.validationReport.hasErrors, isFalse);
        final merged = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
          strictReferences: true,
        );
        final domain = merged.catalog.domains.single;
        final inbound = domain.inboundEndpoints!;
        final ep = inbound.endpoints.single;
        final details = inbound.detailsFor(ep.id);
        final externalTypes = <String>{'BatchOrderItemDto'};
        final openApi = EndpointOpenApiExporter.buildDocument(
          endpoint: ep,
          details: details,
          requestSections: Yaml2JsonSchemasParser(
            externalTypes: externalTypes,
          ).parse(details.requestSource),
          responseSections: Yaml2JsonSchemasParser(
            externalTypes: externalTypes,
          ).parse(details.responsesSource),
          domain: domain,
        );

        final paths = openApi['paths']! as Map<String, Object?>;
        final postOp =
            (paths['/api/v1/orders/batch']! as Map<String, Object?>)['post']!
                as Map<String, Object?>;
        final reqSchema =
            ((((postOp['requestBody']! as Map)['content']!
                        as Map)['application/json']!
                    as Map)['schema']!
                as Map);
        expect(reqSchema['type'], 'array');
        expect(
          (reqSchema['items']! as Map)[r'$ref'],
          '#/components/schemas/BatchOrderItemDto',
        );
        final res200Schema =
            (((((postOp['responses']! as Map)['200']! as Map)['content']!
                        as Map)['application/json']!
                    as Map)['schema']!
                as Map);
        expect(res200Schema['type'], 'array');
        expect(
          (res200Schema['items']! as Map)[r'$ref'],
          '#/components/schemas/BatchOrderItemDto',
        );
      },
    );

    test(
      'remplace au réimport par technicalName et supprime les anciennes relations absentes du nouveau fichier',
      () {
        final firstFiles = <String, String>{
          'index.json': jsonEncode(<String, Object?>{
            'format': 'super_spec_forge.reverse_design_backend.index',
            'schemaVersion': '1.0',
            'audit': <String, Object?>{
              'repository': 'reimport-api',
              'suggestedDomainName': 'Réimport',
              'suggestedDomainCode': 'reimport',
            },
          }),
          'models-contracts.json': jsonEncode(<String, Object?>{
            'format': 'super_spec_forge.reverse_design_backend.models_contracts',
            'schemaVersion': '1.0',
            'contracts': <Object?>[
              <String, Object?>{
                'group': 'models',
                'contractType': 'part',
                'technicalName': 'Customer',
                'title': 'Client',
              },
              <String, Object?>{
                'group': 'models',
                'contractType': 'part',
                'technicalName': 'LegacyMeta',
                'title': 'Ancienne méta',
              },
              <String, Object?>{
                'group': 'models',
                'contractType': 'model',
                'technicalName': 'SessionOrder',
                'title': 'Commande session',
                'attributes': <Object?>[
                  <String, Object?>{
                    'name': 'id',
                    'type': 'uuid',
                    'required': true,
                  },
                ],
                'relations': <Object?>[
                  <String, Object?>{
                    'name': 'customer',
                    'targetObject': 'Customer',
                    'cardinality': '0:1',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'legacyMeta',
                    'targetObject': 'LegacyMeta',
                    'cardinality': '1:1',
                    'required': false,
                  },
                ],
              },
            ],
          }),
        };

        final firstBundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          firstFiles,
        );
        final firstImport = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: firstBundle,
          options: const ReverseDesignBackendImportOptions(),
        );
        final domainId = firstImport.domainId;
        var contracts = firstImport.catalog.domains.single.contracts!;
        var sessionNode = contracts.groups
            .expand((g) => g.children)
            .firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'SessionOrder',
            );
        expect(contracts.objectFor(sessionNode).relations, hasLength(2));

        // Deuxième import : `legacyMeta` a été retirée, seule `customer` subsiste.
        final secondFiles = <String, String>{
          ...firstFiles,
          'models-contracts.json': jsonEncode(<String, Object?>{
            'format': 'super_spec_forge.reverse_design_backend.models_contracts',
            'schemaVersion': '1.0',
            'contracts': <Object?>[
              <String, Object?>{
                'group': 'models',
                'contractType': 'part',
                'technicalName': 'Customer',
                'title': 'Client',
              },
              <String, Object?>{
                'group': 'models',
                'contractType': 'model',
                'technicalName': 'SessionOrder',
                'title': 'Commande session',
                'attributes': <Object?>[
                  <String, Object?>{
                    'name': 'id',
                    'type': 'uuid',
                    'required': true,
                  },
                ],
                'relations': <Object?>[
                  <String, Object?>{
                    'name': 'customer',
                    'targetObject': 'Customer',
                    'cardinality': '0:1',
                    'required': false,
                  },
                ],
              },
            ],
          }),
        };
        final secondBundle =
            ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(secondFiles);
        final secondImport = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: firstImport.catalog,
          bundle: secondBundle,
          options: ReverseDesignBackendImportOptions(
            targetDomainId: domainId,
            conflictStrategy: ReverseDesignConflictStrategy.smartMerge,
          ),
        );

        contracts = secondImport.catalog.domains.single.contracts!;
        sessionNode = contracts.groups
            .expand((g) => g.children)
            .firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'SessionOrder',
            );
        final relNames = contracts
            .objectFor(sessionNode)
            .relations
            .map((r) => r.name)
            .toList();
        expect(relNames, equals(<String>['customer']));
      },
    );

    test(
      'valide avant d’enregistrer et collecte toutes les erreurs d’un coup avec leur chemin (schemaVersion, doublons, références, héritage circulaire, clés inconnues, manifest.counts)',
      () {
        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '2.0',
              'unexpectedRootKey': true,
              'manifest': <String, Object?>{
                'modelsContractsFile': 'models-contracts.json',
                'counts': <String, Object?>{
                  'contracts': 99,
                },
              },
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'CycleA',
                  'title': 'Cycle A',
                  'extends': 'CycleB',
                  'unknownContractKey': 'x',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'dupAttr',
                      'type': 'string',
                    },
                    <String, Object?>{
                      'name': 'dupAttr',
                      'type': 'int',
                    },
                    <String, Object?>{
                      'name': 'missingRef',
                      'type': 'ref',
                      'referenceObject': 'GhostModel',
                    },
                  ],
                },
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'CycleB',
                  'title': 'Cycle B',
                  'extends': 'CycleA',
                },
              ],
            }),
          },
        );

        final report = ReverseDesignBackendImporter.validateForImport(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
          strictReferences: true,
        );

        expect(report.hasErrors, isTrue);
        final formatted = report.formatAllErrors();
        expect(formatted, contains('index.json#/schemaVersion'));
        expect(formatted, contains('index.json#/unexpectedRootKey'));
        expect(formatted, contains('index.json#/manifest/counts/contracts'));
        expect(
          formatted,
          contains('models-contracts.json#/contracts[0]/unknownContractKey'),
        );
        expect(
          formatted,
          contains('models-contracts.json#/contracts[0]/attributes[1]/name'),
        );
        expect(
          formatted,
          contains(
            'models-contracts.json#/contracts[0]/attributes[2]/referenceObject',
          ),
        );
        expect(
          formatted,
          contains('models-contracts.json#/contracts[0]/extends'),
        );
      },
    );

    testWidgets(
      'ReverseDesignBackendView affiche toutes les erreurs de validation d’un coup et bloque l’import',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);

        final invalidBundle =
            ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
              <String, String>{
                'index.json': jsonEncode(<String, Object?>{
                  'format': 'super_spec_forge.reverse_design_backend.index',
                  'schemaVersion': '9.9',
                  'audit': <String, Object?>{
                    'repository': 'bad-api',
                    'suggestedDomainName': 'Bad',
                    'suggestedDomainCode': 'bad',
                  },
                }),
                'models-contracts.json': jsonEncode(<String, Object?>{
                  'format':
                      'super_spec_forge.reverse_design_backend.models_contracts',
                  'schemaVersion': '1.0',
                  'contracts': <Object?>[
                    <String, Object?>{
                      'group': 'models',
                      'contractType': 'model',
                      'technicalName': 'BadModel',
                      'title': 'Bad',
                      'attributes': <Object?>[
                        <String, Object?>{
                          'name': 'refField',
                          'type': 'ref',
                          'referenceObject': 'MissingTarget',
                        },
                      ],
                    },
                  ],
                }),
              },
            );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ReverseDesignBackendView(
                controller: controller,
                initialBundle: invalidBundle,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final nextToImport = find.byKey(
          const ValueKey('reverse-design-backend-next-to-import'),
        );
        await tester.ensureVisible(nextToImport);
        await tester.tap(nextToImport);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('reverse-design-backend-validation-errors')),
          findsOneWidget,
        );
        expect(find.textContaining('index.json#/schemaVersion'), findsOneWidget);

        final nextToTarget = find.byKey(
          const ValueKey('reverse-design-backend-next-to-target'),
        );
        await tester.ensureVisible(nextToTarget);
        await tester.tap(nextToTarget);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('reverse-design-backend-validation-errors')),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'models-contracts.json#/contracts[0]/attributes[0]/referenceObject',
          ),
          findsOneWidget,
        );

        final executeImport = find.byKey(
          const ValueKey('reverse-design-backend-execute-import'),
        );
        await tester.ensureVisible(executeImport);
        await tester.tap(executeImport);
        await tester.pumpAndSettle();

        expect(controller.domainCatalog.domains, isEmpty);
        expect(find.textContaining('Validation échouée'), findsOneWidget);
      },
    );

    testWidgets(
      'nettoie un contrat existant (ConvergenceSessionData) au chargement et ContractEntryView ne plante jamais dans build() si le schéma est invalide',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // 1. Contrat legacy déjà enregistré contenant attribut `metadata` + relation redondante `metadata`.
        final rawContractsJson = DomainContracts.empty
            .patch('models:\n  ConvergenceSessionMetadataData: part\n  ConvergenceSessionData: model\n')
            .toJson();
        final nodes = rawContractsJson['nodes']! as List<Object?>;
        final modelsGroup = nodes.first! as Map<String, Object?>;
        final children = modelsGroup['children']! as List<Object?>;
        final convEntryMap = children
            .cast<Map<String, Object?>>()
            .firstWhere((n) => n['name'] == 'ConvergenceSessionData');
        final convId = convEntryMap['id']! as String;

        rawContractsJson['objects'] = <String, Object?>{
          convId: <String, Object?>{
            'id': convId,
            'name': 'ConvergenceSessionData',
            'technicalName': 'ConvergenceSessionData',
            'aggregateRoot': true,
            'attributes': <Object?>[
              <String, Object?>{
                'id': 'attr_988667341',
                'name': 'metadata',
                'type': 'reference',
                'required': true,
                'referenceObjectId': 'obj_convergencesessionmetadatadata',
              },
            ],
            'relations': <Object?>[
              <String, Object?>{
                'id': 'rel_convergencesessiondata_0',
                'name': 'metadata',
                'targetObjectId': 'ConvergenceSessionMetadataData',
                'cardinality': 'oneToOne',
                'required': true,
              },
            ],
          },
        };

        final cleanedContracts = DomainContracts.fromJson(rawContractsJson);
        final convNode = cleanedContracts.entryById(convId)!;
        expect(cleanedContracts.objectFor(convNode).relations, isEmpty);

        // 2. ContractEntryView rend l'onglet Repository proprement sur le contrat nettoyé.
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(
          DomainCatalog(
            domains: <FunctionalDomain>[
              FunctionalDomain(
                id: 'dom_conv',
                domainCode: 'convergence',
                name: 'Convergence',
                contracts: cleanedContracts,
              ),
            ],
          ),
        );
        controller.setActiveDesignDomainId('dom_conv');

        final liveContracts = controller.domainCatalog.domains.single.contracts!;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ContractEntryView(
                controller: controller,
                domainId: 'dom_conv',
                document: liveContracts,
                entry: liveContracts.entryById(convId)!,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Repository'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('contract-model-schema-viewer')),
          findsOneWidget,
        );

        // 3. Même si la génération de schéma échoue, ContractEntryView ne plante pas dans build()
        // et affiche un message d'erreur explicite dans l'onglet Repository.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ContractEntryView(
                key: const ValueKey('broken-schema-contract-view'),
                controller: controller,
                domainId: 'dom_conv',
                document: liveContracts,
                entry: liveContracts.entryById(convId)!,
                repositoryPreviewBuilder: (_, _) => throw const FormatException(
                  'Clé requise dupliquée « metadata » à « #/properties/convergence_session_datas/items/required ».',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Repository'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('contract-model-schema-error')),
          findsOneWidget,
        );
        expect(
          find.text('Impossible de générer le schéma Repository'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Clé requise dupliquée « metadata »'),
          findsOneWidget,
        );
      },
    );

    test(
      'tous les blocs JSON d’exemple du prompt sont syntaxiquement valides et intègrent les règles d’héritage et de scripts temporaires',
      () {
        final prompt = buildReverseDesignBackendPrompt(
          existingContracts: const <String>['BusinessActorData (part)'],
          specBusinessRules: const <String>['RG-001 : Statut actif obligatoire'],
        );

        // Vérifier que chaque bloc ```json ... ``` dans le prompt est du JSON strictement valide.
        final jsonBlockRegex = RegExp(r'```json\r?\n([\s\S]*?)\r?\n```');
        final matches = jsonBlockRegex.allMatches(prompt).toList();
        expect(matches.length, greaterThanOrEqualTo(6));
        for (var i = 0; i < matches.length; i++) {
          final rawJson = matches[i].group(1)!;
          expect(
            () => jsonDecode(rawJson),
            returnsNormally,
            reason: 'Bloc JSON #${i + 1} invalide dans le prompt :\n$rawJson',
          );
        }

        // Vérifier les nouvelles règles d'héritage, Complétude 1:1 et scripts temporaires.
        expect(
          prompt,
          contains('Jamais de relation d\'héritage : `extends` suffit.'),
        );
        expect(prompt, contains('`attributes: []` est valide'));
        expect(
          prompt,
          contains(
            '`targetAttributes`,\n  `relatedAttributes`, `payloadFields` et `discriminator.propertyName` peuvent citer un champ hérité.',
          ),
        );
        expect(
          prompt,
          isNot(
            contains(
              'ainsi que les `relations` d\'héritage correspondantes vers la base ou les sous-types',
            ),
          ),
        );
        expect(
          prompt,
          contains('avec tous ses champs typés, propres ou hérités via `extends`'),
        );
        expect(
          prompt,
          contains(
            'les scripts de contrôle sont autorisés dans un dossier temporaire hors du dépôt',
          ),
        );
      },
    );

    test(
      'collectReverseDesignBackendPromptContext envoie les listes complètes sans troncature et ne perd aucune RG multi-features',
      () {
        final contractsYaml = StringBuffer('models:\n');
        for (var i = 1; i <= 75; i++) {
          contractsYaml.writeln('  Contract$i: model');
        }
        final domain = FunctionalDomain(
          id: 'dom_big',
          domainCode: 'big-domain',
          name: 'Big Domain',
          contracts: DomainContracts.parse(contractsYaml.toString()),
        );
        final bcs = <BoundedContext>[
          for (var i = 1; i <= 35; i++)
            BoundedContext(
              id: 'bc_$i',
              domainId: 'dom_big',
              code: 'bc-$i',
              name: 'BC $i',
            ),
        ];
        final catalog = DomainCatalog(
          domains: <FunctionalDomain>[domain],
          boundedContexts: bcs,
        );

        final feat1 = SpecFeatureSpec.create(
          code: 'FEAT-01',
          name: 'Commandes',
        ).copyWith(
          businessRules: <BusinessRuleSpec>[
            BusinessRuleSpec(
              id: 'r1_1',
              code: 'RG-001',
              title: 'Commande non vide',
            ),
            BusinessRuleSpec(
              id: 'r1_shared',
              code: 'RG-002',
              title: 'Devise ISO obligatoire',
            ),
            for (var i = 3; i <= 35; i++)
              BusinessRuleSpec(
                id: 'r1_$i',
                code: 'RG-${i.toString().padLeft(3, '0')}',
                title: 'Règle feature 1 #$i',
              ),
          ],
        );
        final feat2 = SpecFeatureSpec.create(
          code: 'FEAT-02',
          name: 'Facturation',
        ).copyWith(
          businessRules: <BusinessRuleSpec>[
            // Même code RG-001 que FEAT-01 mais libellé distinct -> ne doit PAS être écrasé.
            BusinessRuleSpec(
              id: 'r2_1',
              code: 'RG-001',
              title: 'Facture verrouillée après émission',
            ),
            // Même code + même libellé que FEAT-01 -> dédupliqué une seule fois.
            BusinessRuleSpec(
              id: 'r2_shared',
              code: 'RG-002',
              title: 'Devise ISO obligatoire',
            ),
            for (var i = 36; i <= 65; i++)
              BusinessRuleSpec(
                id: 'r2_$i',
                code: 'RG-${i.toString().padLeft(3, '0')}',
                title: 'Règle feature 2 #$i',
              ),
          ],
        );
        final project = SpecForgeProject(
          id: 'proj_multi_rg',
          name: 'Multi RG',
          initialIdea: 'Test',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
          initiatives: <SpecInitiative>[
            SpecInitiative.create(
              code: 'INIT-01',
              name: 'Init',
              features: <SpecFeatureSpec>[feat1, feat2],
            ),
          ],
          lexicon: SpecLexicon(
            terms: <LexiconTerm>[
              for (var i = 1; i <= 55; i++)
                LexiconTerm(id: 'term_$i', term: 'Terme $i'),
            ],
          ),
        );

        final ctx = collectReverseDesignBackendPromptContext(
          catalog: catalog,
          contextDomain: domain,
          specProject: project,
        );

        // Aucune troncature à 60 / 50 / 40 / 30.
        expect(ctx.existingContracts, hasLength(75));
        expect(ctx.existingBoundedContexts, hasLength(35));
        expect(ctx.specLexiconTerms, hasLength(55));
        // 35 règles dans FEAT-01 + 31 nouvelles dans FEAT-02 (RG-001 distincte + 36..65, RG-002 dédupliquée) = 66.
        expect(ctx.specBusinessRules, hasLength(66));
        expect(
          ctx.specBusinessRules,
          contains('[FEAT-01] RG-001 : Commande non vide'),
        );
        expect(
          ctx.specBusinessRules,
          contains('[FEAT-02] RG-001 : Facture verrouillée après émission'),
        );
        expect(
          ctx.specBusinessRules.where((r) => r.contains('RG-002')).length,
          1,
        );
      },
    );

    testWidgets(
      'reconstitue intégralement une sous-classe sans champ propre (PartnerProfileData extends BusinessActorData, attributes: []) dans ContractEntryView, cohérence, DSL et exporteurs',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          <String, String>{
            'index.json': jsonEncode(<String, Object?>{
              'format': 'super_spec_forge.reverse_design_backend.index',
              'schemaVersion': '1.0',
              'audit': <String, Object?>{
                'repository': 'partners-api',
                'suggestedDomainName': 'Partenaires',
                'suggestedDomainCode': 'partners',
              },
            }),
            'models-contracts.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.models_contracts',
              'schemaVersion': '1.0',
              'contracts': <Object?>[
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'part',
                  'technicalName': 'BusinessActorData',
                  'title': 'Acteur métier',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'id',
                      'type': 'uuid',
                      'required': true,
                    },
                    <String, Object?>{
                      'name': 'status',
                      'type': 'enum',
                      'enumValues': <String>['active', 'suspended'],
                      'required': true,
                    },
                  ],
                },
                <String, Object?>{
                  'group': 'models',
                  'contractType': 'model',
                  'technicalName': 'PartnerProfileData',
                  'title': 'Profil partenaire',
                  'extends': 'BusinessActorData',
                  'attributes': <Object?>[],
                  'businessRules': <Object?>[
                    <String, Object?>{
                      'code': 'RG-PART-001',
                      'title': 'Statut partenaire actif requis',
                      'targetAttributes': <String>['status'],
                    },
                  ],
                },
                <String, Object?>{
                  'group': 'dto',
                  'contractType': 'xresponsedto',
                  'technicalName': 'PartnerWrapperDto',
                  'title': 'Enveloppe partenaire',
                  'attributes': <Object?>[
                    <String, Object?>{
                      'name': 'partner',
                      'type': 'ref',
                      'referenceObject': 'PartnerProfileData',
                      'required': true,
                    },
                  ],
                },
              ],
            }),
            'inbound-endpoints.json': jsonEncode(<String, Object?>{
              'format':
                  'super_spec_forge.reverse_design_backend.inbound_endpoints',
              'schemaVersion': '1.0',
              'endpoints': <Object?>[
                <String, Object?>{
                  'group': 'partners',
                  'method': 'GET',
                  'path': '/api/v1/partners/{partnerId:uuid}',
                  'title': 'Lire un profil partenaire',
                  'requestSource': 'path:\n  partnerId: uuid!\n',
                  'responsesSource': '200: PartnerProfileData!\n',
                },
                <String, Object?>{
                  'group': 'graphql',
                  'method': 'QUERY',
                  'path': 'getPartnerProfile',
                  'title': 'Lire profil partenaire GraphQL',
                  'requestSource': 'arguments:\n  partnerId: uuid!\n',
                  'responsesSource': 'data: PartnerProfileData!\n',
                },
                <String, Object?>{
                  'group': 'events',
                  'method': 'SUBSCRIBE',
                  'path': 'partners.updated',
                  'title': 'Événement partenaire mis à jour',
                  'asyncProtocol': 'kafka',
                  'requestSource': 'payload: PartnerProfileData!\n',
                },
              ],
            }),
          },
        );

        expect(bundle.validationReport.hasErrors, isFalse);
        expect(bundle.warnings, isEmpty);

        final merged = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
          strictReferences: true,
        );
        final domain = merged.catalog.domains.single;
        final contracts = domain.contracts!;
        final partnerNode = contracts.groups
            .expand((g) => g.children)
            .firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'PartnerProfileData',
            );
        final wrapperNode = contracts.groups
            .expand((g) => g.children)
            .firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'PartnerWrapperDto',
            );

        // 1. DomainContracts API d'héritage.
        expect(contracts.objectFor(partnerNode).attributes, isEmpty);
        expect(
          DomainContracts.technicalNameOf(contracts.parentEntryOf(partnerNode)!),
          'BusinessActorData',
        );
        expect(
          contracts
              .effectiveAttributesOf(partnerNode)
              .map((a) => a.name)
              .toList(),
          <String>['id', 'status'],
        );

        // 2. DomainModelAiAgent.modelProject + SpecCoherenceAnalyzer : aucun faux positif COH-OBJ-002.
        final modelProject = DomainModelAiAgent.modelProject(
          contracts,
          partnerNode,
          domainId: domain.id,
          modelPreferences: BusinessObjectModelPreferences.defaults,
        );
        final cohIssues = SpecCoherenceAnalyzer.analyze(modelProject);
        expect(
          cohIssues.where(
            (i) => i.code == 'COH-OBJ-002' && i.targetRef == partnerNode.id,
          ),
          isEmpty,
        );

        // 3. PromptJsonSchemaBuilder déplie la référence vers PartnerProfileData (jamais réduit à string).
        final wrapperCtx = ModelPromptContext.resolve(
          domain: domain,
          item: BuildDesignItem(
            domainId: domain.id,
            id: wrapperNode.id,
            kind: BuildDesignItemKind.model,
            name: 'PartnerWrapperDto',
            subtitle: '',
            version: '1.0.0',
            primaryBadge: 'xresponsedto',
            secondaryBadge: 'v1.0.0',
            groupName: 'dto',
          ),
          catalog: merged.catalog,
        );
        final wrapperSchema = PromptJsonSchemaBuilder.buildModelSchema(
          wrapperCtx,
        );
        final partnerProp =
            (wrapperSchema['properties']! as Map)['partner']!
                as Map<String, Object?>;
        expect(partnerProp['type'], 'object');
        expect(
          (partnerProp['properties']! as Map).keys,
          containsAll(<String>['id', 'status']),
        );

        // 4. Exporteurs AsyncAPI & GraphQL exposent les champs hérités.
        final inbound = domain.inboundEndpoints!;
        final dslParser = Yaml2JsonSchemasParser(
          externalTypes: const <String>{
            'BusinessActorData',
            'PartnerProfileData',
            'PartnerWrapperDto',
          },
        );
        final asyncEp = inbound.endpoints.firstWhere(
          (e) => DomainInboundEndpoints.isAsyncEndpoint(e),
        );
        final asyncDetails = inbound.detailsFor(asyncEp.id);
        final asyncDoc = EndpointAsyncApiExporter.buildDocument(
          endpoint: asyncEp,
          details: asyncDetails,
          messageSections: dslParser.parse(asyncDetails.requestSource),
          replySections: asyncDetails.responsesSource.trim().isEmpty
              ? const <JsonNode>[]
              : dslParser.parse(asyncDetails.responsesSource),
          domain: domain,
        );
        final asyncSchemas =
            (asyncDoc['components']! as Map)['schemas']! as Map<String, Object?>;
        expect(
          ((asyncSchemas['PartnerProfileData']! as Map)['properties']! as Map)
              .keys,
          containsAll(<String>['id', 'status']),
        );

        final gqlEp = inbound.endpoints.firstWhere(
          (e) => DomainInboundEndpoints.isGraphQlEndpoint(e),
        );
        final gqlDetails = inbound.detailsFor(gqlEp.id);
        final gqlSdl = EndpointGraphQlExporter.buildOperationSdl(
          endpoint: gqlEp,
          details: gqlDetails,
          requestSections: dslParser.parse(gqlDetails.requestSource),
          responseSections: dslParser.parse(gqlDetails.responsesSource),
          domain: domain,
        );
        expect(gqlSdl, contains('type PartnerProfileData'));
        expect(gqlSdl, contains('status:'));
        expect(gqlSdl, isNot(contains('_empty: Boolean')));

        // 5. Édition YAML DSL préserve `extendsObjectId` et ne duplique pas les champs hérités inchangés.
        final dslText = SpecSchemaDslBridge.toSingleObjectYamlLight(
          modelProject,
          contracts.objectFor(partnerNode),
        );
        final afterDslSave = SpecSchemaDslBridge.applySingleObjectYamlSource(
          dslText,
          current: contracts.objectFor(partnerNode),
          referenceTargets: contracts.referenceTargetsOf(partnerNode),
          inheritedAttributes: contracts.effectiveAttributesOf(partnerNode),
        );
        expect(afterDslSave.extendsObjectId, isNotNull);
        expect(afterDslSave.attributes, isEmpty);

        // 6. Rendu widget ContractEntryView : l'arbre + le badge Hérite de + la section Attributs hérités s'affichent.
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(merged.catalog),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(merged.catalog);
        controller.setActiveDesignDomainId(domain.id);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ContractEntryView(
                controller: controller,
                domainId: domain.id,
                document: contracts,
                entry: partnerNode,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Aucun attribut : décrivez le modèle'),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('contract-model-extends-badge')),
          findsOneWidget,
        );
        expect(find.text('Hérite de BusinessActorData'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('contract-model-inherited-attrs-header')),
          findsOneWidget,
        );
        expect(find.text('Attributs hérités (2)'), findsOneWidget);
      },
    );

    test(
      'ré-import smartMerge nettoie en 2 passes les anciens champs hérités répétés (même enfant avant parent) et enrichit RG, outbound et inbound',
      () {
        // 1. Premier import à l'ancien format (PartnerProfileData répète `id` & `status` + relation `inheritsBusinessActor`).
        final legacyBundle =
            ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
              <String, String>{
                'index.json': jsonEncode(<String, Object?>{
                  'format': 'super_spec_forge.reverse_design_backend.index',
                  'schemaVersion': '1.0',
                  'audit': <String, Object?>{
                    'repository': 'partners-api',
                    'suggestedDomainName': 'Partenaires',
                    'suggestedDomainCode': 'partners',
                  },
                }),
                'models-contracts.json': jsonEncode(<String, Object?>{
                  'format':
                      'super_spec_forge.reverse_design_backend.models_contracts',
                  'schemaVersion': '1.0',
                  'contracts': <Object?>[
                    <String, Object?>{
                      'group': 'models',
                      'contractType': 'part',
                      'technicalName': 'BusinessActorData',
                      'title': 'Acteur métier',
                      'attributes': <Object?>[
                        <String, Object?>{
                          'name': 'id',
                          'type': 'uuid',
                          'required': true,
                        },
                        <String, Object?>{
                          'name': 'status',
                          'type': 'string',
                          'required': true,
                        },
                      ],
                    },
                    <String, Object?>{
                      'group': 'models',
                      'contractType': 'model',
                      'technicalName': 'PartnerProfileData',
                      'title': 'Profil partenaire',
                      'extends': 'BusinessActorData',
                      'attributes': <Object?>[
                        <String, Object?>{
                          'name': 'id',
                          'type': 'uuid',
                          'required': true,
                        },
                        <String, Object?>{
                          'name': 'status',
                          'type': 'string',
                          'required': true,
                        },
                      ],
                      'relations': <Object?>[
                        <String, Object?>{
                          'name': 'inheritsBusinessActor',
                          'targetObject': 'BusinessActorData',
                          'cardinality': '1:1',
                          'required': false,
                        },
                      ],
                      'businessRules': <Object?>[
                        <String, Object?>{
                          'code': 'RG-PART-001',
                          'title': 'Statut actif requis',
                        },
                      ],
                    },
                  ],
                }),
                'outbound-mapping.json': jsonEncode(<String, Object?>{
                  'format':
                      'super_spec_forge.reverse_design_backend.outbound_mapping',
                  'schemaVersion': '1.0',
                  'calls': <Object?>[
                    <String, Object?>{
                      'group': 'crm',
                      'method': 'GET',
                      'path': '/v1/partners/{id:uuid}',
                      'title': 'Lire partenaire CRM',
                      'requestSource': 'path:\n  id: uuid!\n',
                      'responsesSource': '200:\n  id: uuid!\n',
                    },
                  ],
                }),
                'inbound-endpoints.json': jsonEncode(<String, Object?>{
                  'format':
                      'super_spec_forge.reverse_design_backend.inbound_endpoints',
                  'schemaVersion': '1.0',
                  'endpoints': <Object?>[
                    <String, Object?>{
                      'group': 'partners',
                      'method': 'GET',
                      'path': '/api/v1/partners/{id:uuid}',
                      'title': 'Lire partenaire',
                      'requestSource': 'path:\n  id: uuid!\n',
                      'responsesSource': '200:\n  id: uuid!\n',
                    },
                  ],
                }),
              },
            );

        final first = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: legacyBundle,
          options: const ReverseDesignBackendImportOptions(),
        );
        var dom = first.catalog.domains.single;
        final partnerNode = dom.contracts!.groups
            .expand((g) => g.children)
            .firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'PartnerProfileData',
            );
        // Ajouter un attribut manuel côté Design qui doit être préservé par smartMerge.
        final withCustomAttr = dom.contracts!.objectFor(partnerNode).copyWith(
          attributes: <BusinessAttribute>[
            ...dom.contracts!.objectFor(partnerNode).attributes,
            BusinessAttribute(
              id: 'custom_tag',
              name: 'customDesignNote',
              type: BusinessAttributeType.string,
            ),
          ],
        );
        final catalogBeforeReimport = first.catalog.copyWith(
          domains: <FunctionalDomain>[
            dom.copyWith(
              contracts: dom.contracts!.withModel(
                partnerNode.id,
                object: withCustomAttr,
              ),
            ),
          ],
        );

        // 2. Ré-import aligné : PartnerProfileData déclaré AVANT BusinessActorData,
        // `attributes: []`, `relations: []`, RG enrichie, outbound & inbound mis à jour.
        final alignedBundle =
            ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
              <String, String>{
                'index.json': jsonEncode(<String, Object?>{
                  'format': 'super_spec_forge.reverse_design_backend.index',
                  'schemaVersion': '1.0',
                }),
                'models-contracts.json': jsonEncode(<String, Object?>{
                  'format':
                      'super_spec_forge.reverse_design_backend.models_contracts',
                  'schemaVersion': '1.0',
                  'contracts': <Object?>[
                    <String, Object?>{
                      'group': 'models',
                      'contractType': 'model',
                      'technicalName': 'PartnerProfileData',
                      'title': 'Profil partenaire',
                      'extends': 'BusinessActorData',
                      'attributes': <Object?>[],
                      'relations': <Object?>[],
                      'businessRules': <Object?>[
                        <String, Object?>{
                          'code': 'RG-PART-001',
                          'title': 'Statut actif requis',
                          'condition': 'status != active',
                          'effect': 'Refuser la publication',
                          'targetAttributes': <String>['status'],
                        },
                      ],
                    },
                    <String, Object?>{
                      'group': 'models',
                      'contractType': 'part',
                      'technicalName': 'BusinessActorData',
                      'title': 'Acteur métier',
                      'attributes': <Object?>[
                        <String, Object?>{
                          'name': 'id',
                          'type': 'uuid',
                          'required': true,
                        },
                        <String, Object?>{
                          'name': 'status',
                          'type': 'string',
                          'required': true,
                        },
                      ],
                    },
                  ],
                }),
                'outbound-mapping.json': jsonEncode(<String, Object?>{
                  'format':
                      'super_spec_forge.reverse_design_backend.outbound_mapping',
                  'schemaVersion': '1.0',
                  'calls': <Object?>[
                    <String, Object?>{
                      'group': 'crm',
                      'method': 'GET',
                      'path': '/v1/partners/{id:uuid}',
                      'title': 'Lire partenaire CRM complet',
                      'requestSource': 'path:\n  id: uuid!\n',
                      'responsesSource': '200: PartnerProfileData!\n',
                    },
                  ],
                }),
                'inbound-endpoints.json': jsonEncode(<String, Object?>{
                  'format':
                      'super_spec_forge.reverse_design_backend.inbound_endpoints',
                  'schemaVersion': '1.0',
                  'endpoints': <Object?>[
                    <String, Object?>{
                      'group': 'partners',
                      'method': 'GET',
                      'path': '/api/v1/partners/{id:uuid}',
                      'title': 'Lire profil partenaire complet',
                      'requestSource': 'path:\n  id: uuid!\n',
                      'responsesSource': '200: PartnerProfileData!\n',
                    },
                  ],
                }),
              },
            );

        final second = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: catalogBeforeReimport,
          bundle: alignedBundle,
          options: ReverseDesignBackendImportOptions(
            targetDomainId: dom.id,
            conflictStrategy: ReverseDesignConflictStrategy.smartMerge,
          ),
          strictReferences: true,
        );

        final updatedDom = second.catalog.domains.single;
        final updatedContracts = updatedDom.contracts!;
        final updatedPartner = updatedContracts.objectFor(partnerNode);

        // Les anciens champs hérités répétés ont été nettoyés, mais customDesignNote reste.
        expect(
          updatedPartner.attributes.map((a) => a.name).toList(),
          <String>['customDesignNote'],
        );
        expect(updatedPartner.relations, isEmpty);
        expect(
          updatedContracts
              .effectiveAttributesOf(partnerNode)
              .map((a) => a.name)
              .toList(),
          <String>['id', 'status', 'customDesignNote'],
        );

        // La RG existante a été enrichie sans doublon.
        final rules = updatedContracts.businessRulesFor(partnerNode);
        expect(rules, hasLength(1));
        expect(rules.single.condition, 'status != active');
        expect(rules.single.effect, 'Refuser la publication');
        expect(rules.single.targetAttributes, <String>['status']);

        // Outbound & Inbound existants ont été mis à jour en smartMerge.
        final outCall = updatedDom.outboundMappings!.calls.single;
        expect(
          updatedDom.outboundMappings!.detailsFor(outCall.id).responsesSource,
          contains('PartnerProfileData!'),
        );
        final inEp = updatedDom.inboundEndpoints!.endpoints.single;
        expect(
          updatedDom.inboundEndpoints!.detailsFor(inEp.id).responsesSource,
          contains('PartnerProfileData!'),
        );
      },
    );

    test(
      'résout et persiste linkedUseCaseCodes & linkedBusinessRuleCodes sur Outbound/Inbound et les préserve en smartMerge',
      () {
        final prompt = buildReverseDesignBackendPrompt();
        expect(prompt, contains('"linkedUseCaseCodes"'));
        expect(prompt, contains('"linkedBusinessRuleCodes"'));
        expect(prompt, contains('"linkedSagaCodes"'));

        final files = <String, String>{
          'index.json': jsonEncode(<String, Object?>{
            'format': 'super_spec_forge.reverse_design_backend.index',
            'schemaVersion': '1.0',
            'audit': <String, Object?>{
              'repository': 'links-api',
              'suggestedDomainName': 'Commandes',
              'suggestedDomainCode': 'orders',
            },
          }),
          'models-contracts.json': jsonEncode(<String, Object?>{
            'format':
                'super_spec_forge.reverse_design_backend.models_contracts',
            'schemaVersion': '1.0',
            'contracts': <Object?>[
              <String, Object?>{
                'group': 'models',
                'contractType': 'model',
                'technicalName': 'Order',
                'title': 'Commande',
                'attributes': <Object?>[
                  <String, Object?>{
                    'name': 'id',
                    'type': 'uuid',
                    'required': true,
                  },
                ],
                'businessRules': <Object?>[
                  <String, Object?>{
                    'code': 'RG-001',
                    'title': 'Commande non vide',
                  },
                ],
              },
            ],
          }),
          'usecases-orchestration.json': jsonEncode(<String, Object?>{
            'format':
                'super_spec_forge.reverse_design_backend.usecases_orchestration',
            'schemaVersion': '1.0',
            'useCases': <Object?>[
              <String, Object?>{
                'code': 'UC-001',
                'name': 'ConfirmOrder',
                'title': 'Confirmer la commande',
                'cqrsType': 'command',
                'targetAggregate': 'Order',
                'inboundPort': 'ConfirmOrderUseCase',
                'outboundPorts': <String>['PaymentGatewayPort'],
              },
            ],
            'sagas': <Object?>[
              <String, Object?>{
                'code': 'SAGA-001',
                'name': 'OrderPaymentSaga',
                'title': 'Paiement de commande',
              },
            ],
          }),
          'outbound-mapping.json': jsonEncode(<String, Object?>{
            'format': 'super_spec_forge.reverse_design_backend.outbound_mapping',
            'schemaVersion': '1.0',
            'calls': <Object?>[
              <String, Object?>{
                'group': 'stripe',
                'method': 'POST',
                'path': '/v1/payment_intents',
                'title': 'Créer PaymentIntent',
                'outboundPortName': 'PaymentGatewayPort',
                'linkedUseCaseCodes': <String>['UC-001'],
                'linkedBusinessRuleCodes': <String>['RG-001'],
                'linkedSagaCodes': <String>['SAGA-001'],
              },
            ],
          }),
          'inbound-endpoints.json': jsonEncode(<String, Object?>{
            'format':
                'super_spec_forge.reverse_design_backend.inbound_endpoints',
            'schemaVersion': '1.0',
            'endpoints': <Object?>[
              <String, Object?>{
                'group': 'orders',
                'method': 'POST',
                'path': '/api/v1/orders/{orderId}/confirm',
                'title': 'Confirmer commande',
                'operationId': 'confirmOrder',
                'security': 'bearerAuth',
                'linkedUseCaseCodes': <String>['UC-001'],
                'linkedBusinessRuleCodes': <String>['RG-001'],
                'linkedSagaCodes': <String>['SAGA-001'],
              },
            ],
          }),
        };

        final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
          files,
        );
        expect(bundle.validationReport.hasErrors, isFalse);

        final first = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: bundle,
          options: const ReverseDesignBackendImportOptions(),
          strictReferences: true,
        );
        final dom = first.catalog.domains.single;
        final ucId = dom.useCaseOrchestration!.useCases.single.id;
        final orderNode = dom.contracts!.groups
            .expand((g) => g.children)
            .firstWhere((n) => DomainContracts.technicalNameOf(n) == 'Order');
        final rgId = dom.contracts!.businessRulesFor(orderNode).single.id;
        final sagaId = dom.useCaseOrchestration!.sagas.single.id;

        final outCall = dom.outboundMappings!.calls.single;
        final outDetail = dom.outboundMappings!.detailsFor(outCall.id);
        expect(outDetail.linkedUseCaseIds, equals(<String>[ucId]));
        expect(outDetail.linkedBusinessRuleIds, equals(<String>[rgId]));
        expect(outDetail.linkedSagaIds, equals(<String>[sagaId]));

        final inEp = dom.inboundEndpoints!.endpoints.single;
        final inDetail = dom.inboundEndpoints!.detailsFor(inEp.id);
        expect(inDetail.linkedUseCaseIds, equals(<String>[ucId]));
        expect(inDetail.linkedBusinessRuleIds, equals(<String>[rgId]));
        expect(inDetail.linkedSagaIds, equals(<String>[sagaId]));

        final exported = ReverseDesignBackendExporter.buildFiles(
          catalog: first.catalog,
          domain: dom,
        );
        final exportedJson = jsonEncode(exported);
        expect(
          RegExp('"linkedSagaCodes":\\["SAGA-001"\\]')
              .allMatches(exportedJson),
          hasLength(2),
        );

        // Ajout d'un lien manuel supplémentaire puis réimport en smartMerge -> préservé !
        final customizedCatalog = first.catalog.copyWith(
          domains: <FunctionalDomain>[
            dom.copyWith(
              outboundMappings: dom.outboundMappings!.withDetails(
                outCall.id,
                outDetail.copyWith(
                  linkedUseCaseIds: <String>[...outDetail.linkedUseCaseIds, 'uc_manual'],
                ),
              ),
              inboundEndpoints: dom.inboundEndpoints!.withDetails(
                inEp.id,
                inDetail.copyWith(
                  linkedBusinessRuleIds: <String>[
                    ...inDetail.linkedBusinessRuleIds,
                    'rg_manual',
                  ],
                  linkedSagaIds: <String>[
                    ...inDetail.linkedSagaIds,
                    'saga_manual',
                  ],
                ),
              ),
            ),
          ],
        );

        final merged = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: customizedCatalog,
          bundle: bundle,
          options: ReverseDesignBackendImportOptions(
            targetDomainId: dom.id,
            conflictStrategy: ReverseDesignConflictStrategy.smartMerge,
          ),
        );
        final mergedDom = merged.catalog.domains.single;
        expect(
          mergedDom.outboundMappings!.detailsFor(outCall.id).linkedUseCaseIds,
          containsAll(<String>[ucId, 'uc_manual']),
        );
        expect(
          mergedDom.inboundEndpoints!.detailsFor(inEp.id).linkedBusinessRuleIds,
          containsAll(<String>[rgId, 'rg_manual']),
        );
        expect(
          mergedDom.inboundEndpoints!.detailsFor(inEp.id).linkedSagaIds,
          containsAll(<String>[sagaId, 'saga_manual']),
        );
      },
    );

    group('réimport smartMerge d’un audit corrigé', () {
      ReverseDesignBackendBundle bundleOf({
        required Map<String, Object?> offset,
        required List<Object?> rules,
        required String recovery,
      }) => ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
        <String, String>{
          'index.json': jsonEncode(<String, Object?>{
            'format': 'super_spec_forge.reverse_design_backend.index',
            'schemaVersion': '1.0',
            'audit': <String, Object?>{
              'suggestedDomainName': 'Commandes',
              'suggestedDomainCode': 'orders',
            },
          }),
          'models-contracts.json': jsonEncode(<String, Object?>{
            'format': 'super_spec_forge.reverse_design_backend.models_contracts',
            'schemaVersion': '1.0',
            'contracts': <Object?>[
              <String, Object?>{
                'group': 'models',
                'contractType': 'model',
                'technicalName': 'SaleData',
                'title': 'Vente',
                'attributes': <Object?>[
                  <String, Object?>{'name': 'offset', 'type': 'int', ...offset},
                ],
                'businessRules': rules,
              },
            ],
          }),
          'usecases-orchestration.json': jsonEncode(<String, Object?>{
            'format':
                'super_spec_forge.reverse_design_backend.usecases_orchestration',
            'schemaVersion': '1.0',
            'sagas': <Object?>[
              <String, Object?>{
                'code': 'SAGA-001',
                'name': 'PaidOrderSaga',
                'failureRecoveryStrategy': recovery,
              },
            ],
          }),
        },
      );

      Map<String, Object?> rule(int n) => <String, Object?>{
        'code': 'RG-VTE-00$n',
        'title': 'Règle $n',
      };

      ReverseDesignBackendImportResult reimport(
        ReverseDesignBackendBundle before,
        ReverseDesignBackendBundle after,
      ) {
        final first = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: before,
          options: const ReverseDesignBackendImportOptions(),
        );
        return ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: first.catalog,
          bundle: after,
          options: ReverseDesignBackendImportOptions(
            targetDomainId: first.domainId,
            conflictStrategy: ReverseDesignConflictStrategy.smartMerge,
          ),
        );
      }

      BusinessAttribute offsetOf(ReverseDesignBackendImportResult result) {
        final contracts = result.catalog.domains.single.contracts!;
        return contracts
            .objectFor(contracts.groups.expand((g) => g.children).firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'SaleData',
            ))
            .attributes
            .single;
      }

      test('complète les champs vides d’un attribut et d’une Saga existants', () {
        final result = reimport(
          bundleOf(offset: const {}, rules: const [], recovery: ''),
          bundleOf(
            offset: const {
              'constraints': 'Incompatible avec page.',
              'schemaConstraints': {'minimum': 0},
            },
            rules: const [],
            recovery: 'Échec journalisé.',
          ),
        );
        expect(offsetOf(result).constraints, contains('Incompatible avec page.'));
        expect(offsetOf(result).schemaConstraints.isNotEmpty, isTrue);
        expect(result.stats.contractsImported, 1);
        expect(result.stats.sagasImported, 1);
        expect(result.keptDifferences, isEmpty);
      });

      test('conserve et signale les valeurs différentes du Design', () {
        final result = reimport(
          bundleOf(
            offset: const {'constraints': 'Texte du Design.'},
            rules: const [],
            recovery: 'Ancienne stratégie.',
          ),
          bundleOf(
            offset: const {'constraints': 'Texte de l’audit.'},
            rules: const [],
            recovery: 'Nouvelle stratégie.',
          ),
        );
        expect(offsetOf(result).constraints, 'Texte du Design.');
        expect(
          [for (final d in result.keptDifferences) '${d.artifactName}|${d.field}'],
          <String>[
            'SaleData|attributes.offset.constraints',
            'PaidOrderSaga|failureRecoveryStrategy',
          ],
        );
        expect(result.keptDifferences.last.keptValue, 'Ancienne stratégie.');
        expect(result.keptDifferences.last.auditValue, 'Nouvelle stratégie.');
        expect(result.warnings.last, contains('2 valeur(s)'));
      });

      test('donne un id unique à une règle insérée avant les existantes', () {
        final result = reimport(
          bundleOf(offset: const {}, rules: [rule(1), rule(2)], recovery: ''),
          bundleOf(
            offset: const {},
            rules: [rule(3), rule(1), rule(2)],
            recovery: '',
          ),
        );
        final contracts = result.catalog.domains.single.contracts!;
        final rules = contracts.businessRulesFor(
          contracts.groups.expand((g) => g.children).firstWhere(
              (n) => DomainContracts.technicalNameOf(n) == 'SaleData',
            ),
        );
        expect(rules.map((r) => r.code), [
          'RG-VTE-001',
          'RG-VTE-002',
          'RG-VTE-003',
        ]);
        expect(rules.map((r) => r.id).toSet(), hasLength(3));
      });

      test('un en-tête d’authentification vide survit à la sauvegarde', () {
        final policy = OutboundResiliencePolicy(
          authScheme: 'none',
          authHeaderOrParam: '',
        );
        expect(OutboundResiliencePolicy.fromJson(policy.toJson()), policy);
      });
    });
  });
}
