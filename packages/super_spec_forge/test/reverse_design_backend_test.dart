import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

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
        'relations': <Object?>[
          <String, Object?>{
            'name': 'lines',
            'targetObject': 'OrderLine',
            'cardinality': '1:N',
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

        // Aller dans l'onglet Design.
        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        final reverseCard = find.byKey(
          const ValueKey('design-link-reverse_design_backend_api'),
        );
        await tester.ensureVisible(reverseCard);
        await tester.pumpAndSettle();
        expect(find.text('Reverse Design'), findsOneWidget);
        expect(find.text('Reverse API Backend'), findsOneWidget);

        await tester.tap(reverseCard);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('reverse-design-backend-view')),
          findsOneWidget,
        );
        expect(
          find.text('Reverse Design · Reverse API Backend'),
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
      },
    );
  });
}
