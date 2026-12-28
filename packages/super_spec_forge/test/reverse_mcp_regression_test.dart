/// Tests de non-régression de l'automatisation MCP Reverse Spec / Backend :
/// fusion idempotente, rejeu, cibles invalides, validation et modération.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _NoopAiService implements SpecAiService {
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

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

Future<Directory> _writeSampleBackendDir(Directory parent) async {
  final dir = Directory('${parent.path}${Platform.pathSeparator}reverse-design-backend')
    ..createSync(recursive: true);

  void writeJson(String name, Object body) {
    File('${dir.path}${Platform.pathSeparator}$name').writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(body)}\n',
    );
  }

  writeJson('index.json', {
    'format': 'super_spec_forge.reverse_design_backend.index',
    'schemaVersion': '1.0',
    'audit': {
      'repository': 'orders-service',
      'revision': 'main@1234',
      'generatedAt': '2026-01-01T00:00:00Z',
      'status': 'complete',
      'suggestedDomainName': 'Commandes',
      'suggestedDomainCode': 'orders',
      'summary': 'Audit backend Commandes',
    },
    'manifest': {
      'valueObjectsFile': 'value-objects.json',
      'modelsContractsFile': 'models-contracts.json',
      'outboundMappingFile': 'outbound-mapping.json',
      'useCasesOrchestrationFile': 'usecases-orchestration.json',
      'inboundEndpointsFile': 'inbound-endpoints.json',
      'counts': {
        'valueObjects': 1,
        'contracts': 1,
        'outboundCalls': 1,
        'useCases': 1,
        'sagas': 0,
        'inboundEndpoints': 1,
      },
    },
    'services': [
      {
        'serviceCode': 'orders-api',
        'name': 'Orders API',
        'kind': 'microservice',
      },
    ],
    'evidence': [
      {
        'id': 'ev_1',
        'path': 'src/orders/order.entity.ts',
        'symbol': 'Order',
        'summary': 'Aggregate root Order',
      },
    ],
    'openQuestions': [
      {
        'id': 'oq_1',
        'question': 'Confirmer la rétention des commandes annulées',
        'impact': 'RGPD',
        'context': 'Order',
      },
    ],
  });

  writeJson('value-objects.json', {
    'format': 'super_spec_forge.reverse_design_backend.value_objects',
    'schemaVersion': '1.0',
    'valueObjects': [
      {
        'id': 'vo_order_ref',
        'scope': 'domain',
        'technicalName': 'OrderRef',
        'name': 'Référence commande',
        'kind': 'scalar',
        'primitiveType': 'string',
        'schemaConstraints': {'minLength': 4, 'maxLength': 32},
        'normalizationRules': ['trim'],
        'constraints': 'Code alphanumérique commande',
        'examples': [
          {'value': 'CMD-001', 'isValid': true},
        ],
        'assessment': 'observed',
        'evidenceRefs': ['ev_1'],
      },
    ],
  });

  writeJson('models-contracts.json', {
    'format': 'super_spec_forge.reverse_design_backend.models_contracts',
    'schemaVersion': '1.0',
    'contracts': [
      {
        'group': 'models',
        'contractType': 'model',
        'technicalName': 'Order',
        'title': 'Commande',
        'version': '1.0.0',
        'isAggregateRoot': true,
        'lifecycleStates': ['draft', 'confirmed'],
        'attributes': [
          {'name': 'id', 'type': 'uuid', 'required': true, 'unique': true},
          {
            'name': 'reference',
            'type': 'vo',
            'valueObject': 'OrderRef',
            'required': true,
          },
          {'name': 'status', 'type': 'string', 'required': true},
        ],
        'businessRules': [
          {
            'code': 'RG-ORD-001',
            'title': 'Référence commande obligatoire lors de la création',
            'category': 'validation',
            'targetAttributes': ['reference'],
          },
        ],
        'domainLayer': {
          'invariants': [
            {
              'code': 'INV-001',
              'title': 'Référence non vide',
              'rules': ['reference.length >= 4'],
              'associatedMethods': ['assertValidRef()'],
              'relatedAttributes': ['reference'],
            },
          ],
        },
        'assessment': 'observed',
      },
    ],
  });

  writeJson('outbound-mapping.json', {
    'format': 'super_spec_forge.reverse_design_backend.outbound_mapping',
    'schemaVersion': '1.0',
    'calls': [
      {
        'group': 'payments',
        'method': 'POST',
        'path': '/v1/charges',
        'title': 'Débiter le paiement',
        'operationId': 'chargePayment',
        'targetService': 'payments-ext',
        'outboundPortName': 'PaymentPort',
        'outboundPortMethod': 'charge',
        'requestDomainModel': 'Order',
        'requestSource': 'path:\nquery:\nheader:\ncookie:\nbody:\n  amount: number!\n',
        'responsesSource': '200:\n  id: string!\n',
        'requestMappings': [
          {
            'sourceKind': 'domainField',
            'sourcePath': 'reference',
            'targetPath': 'body.amount',
            'transformKind': 'direct',
          },
        ],
        'responseMappings': [],
        'errorMappings': [],
        'resilience': {'authScheme': 'none', 'timeoutMs': 3000, 'maxRetries': 1, 'backoffStrategy': 'fixed', 'circuitBreakerEnabled': false, 'failureThreshold': 0},
        'assessment': 'observed',
      },
    ],
  });

  writeJson('usecases-orchestration.json', {
    'format': 'super_spec_forge.reverse_design_backend.usecases_orchestration',
    'schemaVersion': '1.0',
    'cartography': [
      {
        'boundedContext': 'Commandes',
        'description': 'Cycle de vie commande',
        'useCaseCodes': ['UC-001'],
        'sagaCodes': [],
      },
    ],
    'useCases': [
      {
        'code': 'UC-001',
        'name': 'ConfirmOrder',
        'title': 'Confirmer une commande',
        'version': '1.0.0',
        'boundedContext': 'Commandes',
        'cqrsType': 'command',
        'targetAggregate': 'Order',
        'inboundPort': 'ConfirmOrderUseCase',
        'outboundPorts': ['OrderRepository'],
        'triggerInputs': [
          {'name': 'orderId', 'type': 'uuid', 'required': true},
        ],
        'outputs': [
          {'name': 'status', 'type': 'string', 'required': true},
        ],
        'assessment': 'observed',
      },
    ],
    'sagas': [],
  });

  writeJson('inbound-endpoints.json', {
    'format': 'super_spec_forge.reverse_design_backend.inbound_endpoints',
    'schemaVersion': '1.0',
    'endpoints': [
      {
        'group': 'orders',
        'method': 'POST',
        'path': '/api/v1/orders/{orderId:uuid}/confirm',
        'title': 'Confirmer une commande',
        'operationId': 'confirmOrder',
        'version': '1.0.0',
        'security': 'bearerAuth',
        'linkedUseCaseCodes': ['UC-001'],
        'requestSource': 'path:\n  orderId: uuid!\nquery:\nheader:\ncookie:\nbody:\n',
        'responsesSource': '200:\n  status: string!\n',
        'assessment': 'observed',
      },
    ],
  });

  return dir;
}

Future<Directory> _writeSampleReverseSpecDir(Directory parent) async {
  final dir = Directory('${parent.path}${Platform.pathSeparator}reverse-spec')
    ..createSync(recursive: true);
  Directory('${dir.path}${Platform.pathSeparator}bounded-contexts')
      .createSync(recursive: true);
  Directory('${dir.path}${Platform.pathSeparator}bdd')
      .createSync(recursive: true);

  void writeJson(String rel, Object body) {
    File(
      '${dir.path}${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}',
    ).writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(body)}\n',
    );
  }

  writeJson('index.json', {
    'format': 'super_spec_forge.reverse_spec.index',
    'schemaVersion': '2.0',
    'audit': {
      'repository': 'orders-service',
      'revision': 'main@1234',
      'outputDirectory': 'reverse-spec',
      'status': 'complete',
      'executionMode': 'sequential',
      'summary': 'Audit fonctionnel du domaine Commandes',
    },
    'manifest': {
      'boundedContextFiles': [
        {
          'boundedContextId': 'bc-orders',
          'path': 'bounded-contexts/orders.json',
          'bddPath': 'bdd/orders.bdd.json',
          'status': 'complete',
        },
      ],
      'bddFiles': {
        'glossaryPath': 'bdd/glossary.json',
        'stepCatalogPath': 'bdd/step-catalog.json',
      },
    },
    'domains': [
      {'id': 'dom-orders', 'name': 'Commandes', 'description': 'Ventes'},
    ],
    'initiatives': [
      {
        'id': 'init-orders',
        'name': 'Cycle de vie des commandes',
        'description': 'Gestion bout en bout des commandes',
        'domainIds': ['dom-orders'],
      },
    ],
    'capabilities': [
      {
        'id': 'cap-orders',
        'name': 'Gestion des commandes',
        'strategicType': 'core',
        'boundedContextIds': ['bc-orders'],
      },
    ],
    'boundedContexts': [
      {
        'id': 'bc-orders',
        'slug': 'orders',
        'name': 'Commandes',
        'domainIds': ['dom-orders'],
        'capabilityIds': ['cap-orders'],
        'contextFilePath': 'bounded-contexts/orders.json',
        'bddFilePath': 'bdd/orders.bdd.json',
        'status': 'complete',
      },
    ],
    'personas': [
      {
        'id': 'persona-buyer',
        'name': 'Acheteur',
        'description': 'Passe et suit ses commandes',
      },
    ],
    'roles': [],
    'macroBusinessRules': [],
    'openQuestions': [],
    'evidence': [
      {
        'id': 'ev-order-1',
        'path': 'src/orders/order.service.ts',
        'symbol': 'confirm',
        'startLine': 10,
        'endLine': 25,
        'kind': 'implementation',
        'summary': 'Confirme la commande',
      },
    ],
    'coverage': [
      {'path': 'src/orders', 'status': 'inspected'},
    ],
  });

  writeJson('bounded-contexts/orders.json', {
    'boundedContextId': 'bc-orders',
    'slug': 'orders',
    'status': 'complete',
    'features': [
      {
        'id': 'feat-confirm',
        'name': 'Confirmation de commande',
        'initiativeId': 'init-orders',
        'description': 'Valide une commande brouillon.',
        'domainIds': ['dom-orders'],
        'assessment': 'observed',
        'evidenceIds': ['ev-order-1'],
      },
    ],
    'businessObjects': [
      {
        'id': 'obj-order',
        'name': 'Commande',
        'technicalNames': ['Order'],
        'kind': 'aggregateRoot',
        'description': 'Commande client',
        'attributes': ['id', 'reference', 'status'],
        'lifecycleStates': ['draft', 'confirmed'],
        'assessment': 'observed',
        'evidenceIds': ['ev-order-1'],
      },
    ],
    'businessRules': [
      {
        'id': 'rg-ord-001',
        'code': 'RG-ORD-001',
        'title': 'Une commande confirmée doit posséder une référence valide',
        'level': 'micro',
        'category': 'validation',
        'trigger': 'Lors de la confirmation',
        'condition': 'Si reference est vide',
        'effect': 'Refuser la confirmation',
        'targetObjectIds': ['obj-order'],
        'targetAttributes': ['Order.reference'],
        'featureIds': ['feat-confirm'],
        'assessment': 'observed',
        'evidenceIds': ['ev-order-1'],
      },
    ],
    'domainEvents': [],
    'eventStormings': [],
    'openQuestions': [
      {
        'id': 'oq-spec-1',
        'question': 'Délai max de confirmation ?',
        'impact': 'Workflow',
        'context': 'orders',
      },
    ],
    'evidence': [],
  });

  writeJson('bdd/glossary.json', {
    'terms': [
      {
        'id': 'term-order',
        'kind': 'concept',
        'term': 'Commande',
        'codeTerm': 'Order',
        'definition': 'Engagement d’achat client.',
        'discoveryOrder': 1,
      },
    ],
    'openQuestions': [],
    'evidence': [],
  });

  writeJson('bdd/step-catalog.json', {'steps': []});

  writeJson('bdd/orders.bdd.json', {
    'audit': {'boundedContextId': 'bc-orders', 'slug': 'orders'},
    'capabilities': [
      {
        'id': 'bdd-cap-1',
        'name': 'Confirmation',
        'requirements': [
          {
            'id': 'req-1',
            'name': 'Confirmer commande',
            'statement': 'Le système DOIT confirmer une commande valide.',
            'featureIds': ['feat-confirm'],
            'businessRuleIds': ['rg-ord-001'],
            'scenarios': [
              {
                'id': 'scn-1',
                'name': 'Confirmation nominale',
                'category': 'nominal',
                'businessRuleIds': ['rg-ord-001'],
                'steps': [
                  {'keyword': 'GIVEN', 'text': 'une commande "CMD-1"'},
                  {'keyword': 'WHEN', 'text': 'l’acheteur confirme "CMD-1"'},
                  {'keyword': 'THEN', 'text': 'la commande "CMD-1" est confirmée'},
                ],
                'assessment': 'observed',
                'evidenceIds': ['ev-order-1'],
              },
            ],
          },
        ],
      },
    ],
    'evidence': [],
    'openQuestions': [],
  });

  return dir;
}

Future<Map<String, Object?>> _mcpToolCall(
  String url,
  String tool,
  Map<String, Object?> arguments,
) => HttpOverrides.runZoned(() async {
  final client = HttpClient();
  try {
    final request = await client.postUrl(Uri.parse(url));
    request.headers
      ..contentType = ContentType.json
      ..set(HttpHeaders.acceptHeader, 'application/json, text/event-stream');
    request.write(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {'name': tool, 'arguments': arguments},
      }),
    );
    final response = await request.close();
    final body = jsonDecode(await utf8.decoder.bind(response).join()) as Map;
    return (body['result'] as Map).cast<String, Object?>();
  } finally {
    client.close(force: true);
  }
}, createHttpClient: (context) => _RealHttpOverrides().createHttpClient(context));

class _RealHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory workspace;
  late Directory repo;
  late SpecForgeController spec;
  late SpecMcpServerController mcp;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    workspace = await Directory.systemTemp.createTemp('ssf_reg_ws_');
    repo = await Directory.systemTemp.createTemp('ssf_reg_repo_');
    spec = SpecForgeController(
      store: SpecProjectStore(workspace),
      aiService: _NoopAiService(),
    );
    await spec.initialize(restoreLastProject: false);
    mcp = SpecMcpServerController(
      specController: spec,
      initialConfig: SpecMcpServerConfig(port: 0),
      persist: false,
    );
    await mcp.setAllowReverseAutomationTools(true);
  });

  tearDown(() async {
    await mcp.stop();
    mcp.dispose();
    spec.dispose();
    if (workspace.existsSync()) await workspace.delete(recursive: true);
    if (repo.existsSync()) await repo.delete(recursive: true);
  });

  Future<Map<String, Object?>> call(
    String tool,
    Map<String, Object?> arguments, {
    bool fails = false,
  }) async {
    final result = await mcp.invokeTool(tool, arguments: arguments);
    expect(result.isError, fails, reason: '$tool → ${result.data}');
    return (result.data as Map).cast<String, Object?>();
  }

  Future<Map<String, Object?>> importSpec(
    Directory dir, [
    Map<String, Object?> extra = const <String, Object?>{},
  ]) => call('import_reverse_spec_bundle', {
    'directoryOrIndexPath': dir.path,
    ...extra,
  });

  void editContext(
    Directory dir,
    void Function(Map<String, dynamic> json) edit,
  ) {
    final file = File('${dir.path}/bounded-contexts/orders.json');
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    edit(json);
    file.writeAsStringSync(jsonEncode(json));
  }

  List<String> ruleCodes() => [
    for (final f in spec.project!.allFeatures)
      for (final r in f.businessRules) r.code,
  ];

  group('Fusion Reverse Spec', () {
    test('réimport et rejeu ne dupliquent rien', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      final first = await importSpec(dir);
      final before = spec.project!;

      final merged = await importSpec(dir, {
        'targetProjectIdOrName': first['projectId'],
      });
      expect((merged['stats'] as Map)['mergedFeaturesCount'], 1);
      expect(spec.project!.initiatives, before.initiatives);
      expect(spec.project!.lexicon, before.lexicon);

      await call('replay_reverse_import', {'importIdOrPath': dir.path});
      expect(spec.project!.initiatives, before.initiatives);
      expect(spec.recentProjects, hasLength(1));
    });

    test('conserve les éditions et ajoute les nouveautés', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      await importSpec(dir);
      final project = spec.project!;
      final feature = project.activeFeature;
      await spec.updateProject(
        project.copyWith(
          initiatives: [
            for (final init in project.initiatives)
              init.copyWith(
                features: [
                  for (final f in init.features)
                    f.id == feature.id
                        ? f.copyWith(
                            name: 'Feature renommée',
                            businessRules: [
                              f.businessRules.single.copyWith(
                                effect: 'Effet corrigé à la main',
                              ),
                            ],
                          )
                        : f,
                ],
              ),
          ],
        ),
      );
      editContext(dir, (json) {
        final rules = json['businessRules'] as List;
        rules.add({
          ...(rules.first as Map).cast<String, Object?>(),
          'id': 'rg-ord-002',
          'code': 'RG-ORD-002',
          'title': 'Une commande annulée ne peut plus être confirmée',
        });
        ((json['businessObjects'] as List).first as Map)['attributes'] = [
          'id',
          'reference',
          'status',
          'cancelledAt',
        ];
      });

      final result = await call('replay_reverse_import', {
        'importIdOrPath': dir.path,
      });
      expect(result['divergentRuleCodes'], ['RG-ORD-001']);
      expect(spec.project!.allFeatures, hasLength(1));
      final updated = spec.project!.activeFeature;
      expect(updated.name, 'Feature renommée');
      expect(ruleCodes(), ['RG-ORD-001', 'RG-ORD-002']);
      expect(updated.businessRules.first.effect, 'Effet corrigé à la main');
      expect(
        updated.businessObjects.single.attributes.map((a) => a.name),
        contains('cancelledAt'),
      );
    });

    test('un artefact relu ne redevient pas à modérer', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      await importSpec(dir);
      await call('moderate_reverse_spec_artifacts', {
        'target': 'project',
        'action': 'approveAllForKinds',
        'kinds': ['businessRule'],
      });
      await call('replay_reverse_import', {'importIdOrPath': dir.path});
      final entries = spec.project!.activeFeature.reverseSpecModeration
          .entriesForKinds({ReverseSpecArtifactKind.businessRule});
      expect(entries.single.status, ReverseSpecModerationStatus.approved);
    });

    test('une vraie nouvelle feature rejoint son initiative', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      await importSpec(dir);
      editContext(dir, (json) {
        final features = json['features'] as List;
        features.add({
          ...(features.first as Map).cast<String, Object?>(),
          'id': 'feat-cancel',
          'name': 'Annulation de commande',
        });
      });
      await call('replay_reverse_import', {'importIdOrPath': dir.path});
      expect(spec.project!.initiatives, hasLength(1));
      expect(spec.project!.allFeatures.map((f) => f.code), [
        'FEAT-01',
        'FEAT-02',
      ]);
    });

    test('ajoute les nouvelles étapes Event Storming sans collision', () {
      EventStormStep step(int n, String command, String event) =>
          EventStormStep(
            step: n,
            command: EventStormCommand(name: command),
            domainEvent: EventStormDomainEvent(id: 'EVT-0$n', name: event),
            triggeredBy: n > 1 ? EventStormTrigger.single('EVT-01') : null,
          );
      SpecFeatureSpec feature(List<EventStormStep> flow) => SpecFeatureSpec(
        id: 'feat_x',
        name: 'Commandes',
        eventStorming: EventStormingSpec(
          documents: [
            EventStormDocument(
              id: 'es_orders',
              meta: EventStormMeta(
                domain: 'Ventes',
                boundedContext: 'Orders',
                date: '2026-01-01',
              ),
              flow: flow,
            ),
          ],
        ),
      );
      final merged = ReverseSpecFeatureMerger.merge(
        existing: feature([
          step(1, 'Créer', 'Créée'),
          step(2, 'Payer', 'Payée'),
        ]),
        imported: feature([
          step(1, 'Créer', 'Créée'),
          step(2, 'Annuler', 'Annulée'),
        ]),
      ).feature;
      final flow = merged.eventStorming.documents.single.flow;
      expect(flow.map((s) => s.step), [1, 2, 3]);
      expect(flow.map((s) => s.domainEvent!.id).toSet(), hasLength(3));
      expect(flow.last.triggeredBy!.eventIds, ['EVT-01']);
      merged.validate();
    });
  });

  group('Rejeu et synchronisation', () {
    test('la synchronisation disque conserve les options mémorisées', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      await importSpec(dir, {'importQaFixtures': false});
      await call('sync_reverse_spec_directory', {});
      final options = spec.reverseImportHistory.entries.single.lastOptions;
      expect(options['importQaFixtures'], isFalse);
      await call('replay_reverse_import', {'importIdOrPath': dir.path});
      expect(spec.recentProjects, hasLength(1));
    });

    test('la synchronisation backend conserve la stratégie de conflit', () async {
      final dir = await _writeSampleBackendDir(repo);
      await call('import_reverse_design_backend_bundle', {
        'directoryOrFilePath': dir.path,
        'conflictStrategy': 'skipExisting',
      });
      await call('sync_reverse_design_backend_directory', {});
      expect(
        spec.reverseImportHistory.entries.single.lastOptions['conflictStrategy'],
        'skipExisting',
      );
    });

    test('createNewProject: true crée bien un second projet', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      await importSpec(dir);
      await call('replay_reverse_import', {
        'importIdOrPath': dir.path,
        'createNewProject': true,
      });
      expect(spec.recentProjects, hasLength(2));
    });

    test('l’aperçu de rejeu backend détaille les erreurs', () async {
      final dir = await _writeSampleBackendDir(repo);
      final file = File('${dir.path}/models-contracts.json');
      file.writeAsStringSync(
        file.readAsStringSync().replaceAll('"OrderRef"', '"GhostRef"'),
      );
      final preview = await call('replay_reverse_import', {
        'importIdOrPath': dir.path,
        'dryRun': true,
      });
      expect(preview['valid'], isFalse);
      expect(preview['errors'], isNotEmpty);
    });
  });

  group('Cibles invalides', () {
    test('un Bounded Context inconnu est refusé', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      final result = await call('import_reverse_spec_bundle', {
        'directoryOrIndexPath': dir.path,
        'selectedBoundedContextIds': ['bc-typo'],
      }, fails: true);
      expect('$result', contains('bc-orders'));
      expect(spec.recentProjects, isEmpty);
    });

    test('une fusion sans projet cible est refusée', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      await call('import_reverse_spec_bundle', {
        'directoryOrIndexPath': dir.path,
        'createNewProject': false,
      }, fails: true);
      expect(spec.recentProjects, isEmpty);
    });

    test('un domaine inconnu ou homonyme n’est jamais créé', () async {
      final dir = await _writeSampleBackendDir(repo);
      await call('import_reverse_design_backend_bundle', {
        'directoryOrFilePath': dir.path,
      });
      await call('replay_reverse_import', {
        'importIdOrPath': dir.path,
        'targetDomainIdOrCode': 'typo',
      }, fails: true);
      await call('import_reverse_design_backend_bundle', {
        'directoryOrFilePath': dir.path,
      }, fails: true);
      expect(spec.domainCatalog.domains, hasLength(1));
    });

    test('aucun domaine sans rapport n’est proposé pour la phase 2', () async {
      await call('import_reverse_design_backend_bundle', {
        'directoryOrFilePath': (await _writeSampleBackendDir(repo)).path,
        'newDomainName': 'Facturation',
        'newDomainCode': 'billing',
      });
      final result = await importSpec(await _writeSampleReverseSpecDir(repo), {
        'importDesignCatalog': false,
      });
      expect(result['designDomains'], isEmpty);
      expect(result['primaryDesignDomainCode'], isNull);
    });
  });

  group('Validation Reverse Spec', () {
    test('le bundle de référence est valide, y compris en objets JSON', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      final result = await call('validate_and_preview_reverse_spec_bundle', {
        'files': {
          for (final entity in dir.listSync(recursive: true))
            if (entity is File)
              entity.path
                  .substring(dir.path.length + 1)
                  .replaceAll(r'\', '/'): jsonDecode(entity.readAsStringSync()),
        },
      });
      expect(result['errors'], isEmpty);
      expect(result['valid'], isTrue);
    });

    test('l’exemple fourni à l’IA dans le prompt est valide', () async {
      final examples = [
        for (final m in RegExp(
          r'^\{\n.*?^\}',
          multiLine: true,
          dotAll: true,
        ).allMatches(buildReverseEngineeringPrompt()))
          jsonDecode(m[0]!) as Map<String, dynamic>,
      ];
      final index = examples.firstWhere((e) => e.containsKey('manifest'));
      final manifest = index['manifest'] as Map;
      final context = (manifest['boundedContextFiles'] as List).first as Map;
      final bddFiles = manifest['bddFiles'] as Map;
      final result = await call('validate_and_preview_reverse_spec_bundle', {
        'files': {
          'index.json': index,
          context['path']: examples.firstWhere(
            (e) => e.containsKey('eventStormings'),
          ),
          context['bddPath']: examples.last,
          bddFiles['glossaryPath']: examples.firstWhere(
            (e) => e.containsKey('terms'),
          ),
          bddFiles['stepCatalogPath']: examples.firstWhere(
            (e) => e.containsKey('steps'),
          ),
        },
      });
      expect(result['errors'], isEmpty);
    });

    test('références cassées et JSON illisible bloquent l’import', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      editContext(dir, (json) {
        ((json['features'] as List).first as Map)['initiativeId'] = 'init-ghost';
      });
      final broken = await call('validate_and_preview_reverse_spec_bundle', {
        'directoryOrIndexPath': dir.path,
      });
      expect(broken['valid'], isFalse);
      expect('${broken['errors']}', contains('init-ghost'));

      File('${dir.path}/bounded-contexts/orders.json').writeAsStringSync('{ ');
      await call('import_reverse_spec_bundle', {
        'directoryOrIndexPath': dir.path,
      }, fails: true);
      expect(spec.recentProjects, isEmpty);
      await importSpec(dir, {'strictValidation': false});
      expect(spec.recentProjects, hasLength(1));
    });

    test('mergePreview annonce la fusion sans rien écrire', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      final first = await importSpec(dir);
      final before = spec.project;
      final result = await call('validate_and_preview_reverse_spec_bundle', {
        'directoryOrIndexPath': dir.path,
        'targetProjectIdOrName': first['projectId'],
      });
      expect((result['mergePreview'] as Map)['featuresMerged'], 1);
      expect((result['mergePreview'] as Map)['featuresAdded'], 0);
      expect(spec.project, same(before));
    });
  });

  group('Modération', () {
    Future<void> importTwoFeatures() async {
      final dir = await _writeSampleReverseSpecDir(repo);
      editContext(dir, (json) {
        final features = json['features'] as List;
        features.add({
          ...(features.first as Map).cast<String, Object?>(),
          'id': 'feat-cancel',
          'name': 'Annulation de commande',
        });
        final rules = json['businessRules'] as List;
        rules.add({
          ...(rules.first as Map).cast<String, Object?>(),
          'id': 'rg-ord-002',
          'code': 'RG-ORD-002',
          'title': 'Une commande annulée ne peut plus être confirmée',
          'featureIds': ['feat-cancel'],
        });
      });
      await importSpec(dir);
    }

    test('valide un artefact d’une feature non active', () async {
      await importTwoFeatures();
      final active = spec.project!.activeFeatureId;
      final result = await call('moderate_reverse_spec_artifacts', {
        'target': 'project',
        'action': 'approve',
        'items': [
          {'artifactKind': 'businessRule', 'artifactId': 'rg-ord-002'},
          {'kind': 'businessRule', 'artifactId': 'rg-ghost'},
          {'kind': 'businessObject', 'artifactId': 'obj-order'},
        ],
      });
      expect(result['processedCount'], 1);
      expect(result['skipped'], hasLength(2));
      expect(spec.project!.activeFeatureId, active);
      final other = spec.project!.allFeatures.firstWhere((f) => f.id != active);
      expect(
        other.reverseSpecModeration
            .entryFor(ReverseSpecArtifactKind.businessRule, 'rg-ord-002')!
            .status,
        ReverseSpecModerationStatus.approved,
      );
    });

    test('allFeatures valide toutes les features', () async {
      await importTwoFeatures();
      final result = await call('moderate_reverse_spec_artifacts', {
        'target': 'project',
        'action': 'approveAllForKinds',
        'kinds': ['businessRule'],
        'allFeatures': true,
      });
      expect(result['processedCount'], 2);
    });

    test('la file est paginée et résumable', () async {
      await importTwoFeatures();
      final summary = await call('list_moderation_queue', {
        'allFeatures': true,
        'summaryOnly': true,
      });
      expect(summary.containsKey('entries'), isFalse);
      final total = summary['matchedCount']! as int;
      final page = await call('list_moderation_queue', {
        'allFeatures': true,
        'limit': 2,
        'offset': 1,
      });
      expect(page['entries'], hasLength(2));
      expect(page['nextOffset'], 3);
      expect(page['matchedCount'], total);
      expect('${page['entries']}', isNot(contains('evidenceRefs')));
    });
  });

  test('un enrichissement Design sans ajout est signalé et idempotent', () async {
    final dir = await _writeSampleReverseSpecDir(repo);
    await importSpec(dir);
    final index = File('${dir.path}/index.json');
    final json = jsonDecode(index.readAsStringSync()) as Map<String, dynamic>;
    ((json['boundedContexts'] as List).first as Map)['ownerTeam'] = 'Équipe OMS';
    index.writeAsStringSync(jsonEncode(json));
    await call('replay_reverse_import', {'importIdOrPath': dir.path});
    expect(spec.domainCatalog.boundedContexts.single.ownerTeam, 'Équipe OMS');

    final bundle = await ReverseSpecBundleLoader.loadFromPath(dir.path);
    final again = ReverseSpecDesignImporter.mergeIntoCatalog(
      existing: spec.domainCatalog,
      bundle: bundle,
      selectedBoundedContextIds: {'bc-orders'},
    );
    expect(again.hasChanges, isFalse);
  });

  test('l’audit reçoit le contexte du projet cible', () async {
    final dir = await _writeSampleReverseSpecDir(repo);
    final first = await importSpec(dir);
    await importSpec(dir, {'createNewProject': true, 'projectName': 'Autre'});
    final targeted = await call('prepare_reverse_spec_audit', {
      'targetProjectIdOrName': first['projectId'],
    });
    expect((targeted['contextProject'] as Map)['id'], first['projectId']);
    final fresh = await call('prepare_reverse_spec_audit', {
      'createNewProject': true,
    });
    expect(fresh.containsKey('contextProject'), isFalse);
  });

  group('Consignes d’audit complètes', () {
    test('sont découpées sans perte ni partie trop longue', () {
      for (final prompt in [
        buildReverseEngineeringPrompt(
          existingFeatures: [for (var i = 0; i < 900; i++) 'FEAT-$i (Nom $i)'],
        ),
        buildReverseDesignBackendPrompt(),
      ]) {
        final parts = splitReversePrompt(prompt);
        expect(parts.length, greaterThan(1));
        expect(parts.join(), prompt);
        for (final part in parts) {
          expect(part.length, lessThanOrEqualTo(reversePromptPartMaxChars));
        }
      }
    });

    test('sont servies en Markdown, partie par partie', () async {
      expect(await mcp.start(), isTrue);
      for (final tool in SpecForgeToolRegistry.reversePromptToolNames) {
        Future<Map<String, Object?>> request(Map<String, Object?> args) async {
          final result = await _mcpToolCall(mcp.mcpEndpointUrl, tool, args);
          expect(result.containsKey('structuredContent'), isFalse);
          return result;
        }

        List<String> texts(Map<String, Object?> result) => [
          for (final block in result['content']! as List)
            (block as Map)['text'] as String,
        ];

        final first = texts(await request(const {}));
        final meta = jsonDecode(first.last) as Map<String, dynamic>;
        expect(meta['partsCount'], greaterThan(1));
        expect(first.first, contains('\n## Mission et périmètre\n'));
        expect(first.first, contains('INCOMPLÈTES'));

        final last = texts(
          await request({
            'promptId': meta['promptId'],
            'part': meta['partsCount'],
          }),
        );
        expect(last.first, contains('Consignes complètes'));
        await call(tool, {
          'promptId': meta['promptId'],
          'part': 99,
        }, fails: true);
        await call(tool, {'promptId': 'inconnu', 'part': 2}, fails: true);
      }
    });

    testWidgets('sont consultables depuis le dialogue', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showReverseMcpPromptsDialog(
                context,
                fullAuditPrompt: 'CONSIGNES INTÉGRALES',
                mode: ReverseMcpPromptMode.reverseSpec,
                outputDirectory: 'reverse-spec',
              ),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('CONSIGNES INTÉGRALES'), findsNothing);
      await tester.tap(find.text('Consignes complètes'));
      await tester.pumpAndSettle();
      expect(find.text('CONSIGNES INTÉGRALES'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('les prompts choisissent la cible avant l’audit', () {
    final prompts = {
      for (final t in buildReverseMcpPromptTemplates(
        mode: ReverseMcpPromptMode.reverseSpec,
        outputDirectory: 'reverse-spec',
      ))
        t.id: t.promptText,
    };
    for (final id in ['full_e2e', 'chained_spec_and_backend', 'dry_run']) {
      final text = prompts[id]!;
      expect(text, contains('toutes les parties'));
      expect(text, contains('Granularité'));
      expect(
        text.indexOf('list_workspace_projects'),
        lessThan(text.indexOf('prepare_reverse_spec_audit')),
        reason: id,
      );
    }
    expect(
      prompts['chained_spec_and_backend'],
      contains('code source reste la seule source de vérité'),
    );
  });
}
