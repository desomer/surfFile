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
    await mcp.setConfirmReverseImports(false);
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

    test('evidenceCheck compare les preuves au code des deux audits', () async {
      final specDir = await _writeSampleReverseSpecDir(repo);
      final backendDir = await _writeSampleBackendDir(repo);
      final code = await repo.createTemp('code_');
      final specCheck =
          (await call('validate_and_preview_reverse_spec_bundle', {
                'directoryOrIndexPath': specDir.path,
                'repositoryDirectory': code.path,
              }))['evidenceCheck']
              as Map;
      expect(specCheck['checked'], isTrue);
      expect(specCheck['verified'], 0);
      expect(specCheck['issuesCount'], specCheck['total']);
      expect(((specCheck['issues'] as List).first as Map)['problem'], 'fileMissing');
      final backendCheck =
          (await call('validate_and_preview_reverse_design_backend_bundle', {
                'directoryOrFilePath': backendDir.path,
                'repositoryDirectory': code.path,
              }))['evidenceCheck']
              as Map;
      expect(backendCheck.containsKey('total'), isTrue);
      for (final mode in ReverseMcpPromptMode.values) {
        expect(
          buildReverseMcpPromptTemplates(
            mode: mode,
            outputDirectory: '',
            pauseAfterPreviews: false,
          ).first.promptText,
          contains('evidenceCheck.issues'),
        );
      }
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

  group('Sous-objets métier', () {
    Map<String, Object?> object(
      String id,
      String name,
      String technicalName, {
      List<String> attributes = const ['label', 'value'],
      List<Map<String, Object?>> relations = const [],
      String kind = 'entity',
    }) => {
      'id': id,
      'name': name,
      'technicalNames': [technicalName],
      'kind': kind,
      'attributes': attributes,
      'relations': relations,
      'assessment': 'observed',
      'evidenceIds': ['ev-order-1'],
    };

    /// Ajoute sous-objets imbriqués, objet isolé et second contexte.
    void enrich(Directory dir) {
      editContext(dir, (json) {
        final objects = json['businessObjects'] as List;
        final order = objects.first as Map;
        order['attributes'] = [
          'id',
          'reference',
          'status',
          'billing',
          'contact',
        ];
        order['relations'] = [
          {'targetObjectId': 'obj-billing', 'type': 'oneToOne'},
          {
            'targetObjectId': 'obj-person',
            'type': 'oneToOne',
            'attribute': 'contact',
          },
          {
            'targetObjectId': 'obj-invoice',
            'type': 'hasMany',
            'description': 'Factures émises.',
          },
        ];
        objects.addAll([
          object(
            'obj-billing',
            'Facturation de ligne',
            'OrderBillingData',
            relations: [
              {'targetObjectId': 'obj-discount', 'type': 'hasMany'},
            ],
          ),
          object('obj-discount', 'Remise', 'Discount'),
          object('obj-person', 'Interlocuteur', 'Person'),
          object('obj-note', 'Note interne', 'InternalNote'),
        ]);
      });
      final index = File('${dir.path}/index.json');
      final json = jsonDecode(index.readAsStringSync()) as Map<String, dynamic>;
      (json['boundedContexts'] as List).add({
        'id': 'bc-invoicing',
        'slug': 'invoicing',
        'name': 'Facturation',
        'domainIds': ['dom-orders'],
        'contextFilePath': 'bounded-contexts/invoicing.json',
        'status': 'complete',
      });
      index.writeAsStringSync(jsonEncode(json));
      File('${dir.path}/bounded-contexts/invoicing.json').writeAsStringSync(
        jsonEncode({
          'audit': {'boundedContextId': 'bc-invoicing', 'slug': 'invoicing'},
          'features': [
            {
              'id': 'feat-invoice',
              'name': 'Émission des factures',
              'initiativeId': 'init-orders',
            },
          ],
          'businessObjects': [
            object('obj-invoice', 'Facture', 'Invoice', kind: 'aggregateRoot'),
          ],
        }),
      );
    }

    BusinessObjectSpec find(String technicalName) => [
      for (final f in spec.project!.allFeatures) ...f.businessObjects,
    ].singleWhere((o) => o.technicalName == technicalName);

    void expectFullGraph() {
      final order = find('Order');
      BusinessAttribute attribute(String name) =>
          order.attributes.singleWhere((a) => a.name == name);
      expect(attribute('billing').type, BusinessAttributeType.reference);
      expect(attribute('billing').referenceObjectId, find('OrderBillingData').id);
      expect(attribute('contact').referenceObjectId, find('Person').id);
      expect(attribute('invoiceIds').isArray, isTrue);
      expect(attribute('invoiceIds').description, contains('Facturation'));
      expect(order.relations, isEmpty);
      expect(
        find('OrderBillingData').relations.single.targetObjectId,
        find('Discount').id,
      );
      expect(find('InternalNote'), isNotNull);
    }

    test('un premier import ne perd ni objet ni lien', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      enrich(dir);
      final result = await importSpec(dir);
      expectFullGraph();
      expect(result['externalObjectLinksCount'], 1);
      expect(result['attachedObjectNames'], ['Note interne']);
      expect(
        spec.project!.coherenceIssues.where(
          (i) => jsonEncode(i.toJson()).contains('n’existe pas'),
        ),
        isEmpty,
      );
    });

    test('enrichit un projet existant, avec aperçu, sans doublon', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      final first = await importSpec(dir);
      enrich(dir);
      final target = {'targetProjectIdOrName': first['projectId']};
      final preview = await call('validate_and_preview_reverse_spec_bundle', {
        'directoryOrIndexPath': dir.path,
        ...target,
      });
      expect(preview['errors'], isEmpty);
      final changes =
          ((preview['mergePreview'] as Map)['objectChanges'] as List)
              .cast<Map<String, Object?>>();
      final order = changes.singleWhere((c) => c['object'] == 'Commande');
      expect(order['change'], 'enriched');
      expect(
        order['attributesLinked'],
        containsAll(['billing → Facturation de ligne']),
      );
      expect(changes.where((c) => c['change'] == 'added'), hasLength(5));

      await importSpec(dir, target);
      expectFullGraph();
      final before = spec.project!.initiatives;
      await importSpec(dir, target);
      expect(spec.project!.initiatives, before);
    });

    test('un attribut déjà importé devient une référence', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      editContext(dir, (json) {
        ((json['businessObjects'] as List).first as Map)['attributes'] = [
          'id',
          'billing',
          'contact',
        ];
      });
      await importSpec(dir);
      expect(
        find('Order').attributes.singleWhere((a) => a.name == 'billing').type,
        BusinessAttributeType.string,
      );
      enrich(dir);
      await call('replay_reverse_import', {
        'importIdOrPath': dir.path,
        'selectedBoundedContextIds': ['bc-orders', 'bc-invoicing'],
      });
      expectFullGraph();
    });

    test('le contrôle d’écart ignore les DTO et respecte les exclusions', () async {
      final specDir = await _writeSampleReverseSpecDir(repo);
      final backendDir = await _writeSampleBackendDir(repo);
      final file = File('${backendDir.path}/models-contracts.json');
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      Map<String, Object?> contract(String type, String name) => {
        'group': type == 'part' ? 'models' : 'dto',
        'contractType': type,
        'technicalName': name,
        'title': name,
        'version': '1.0.0',
        'attributes': [
          {'name': 'street', 'type': 'string'},
          {'name': 'city', 'type': 'string'},
        ],
      };
      final contracts = json['contracts'] as List
        ..addAll([
          contract('part', 'Address'),
          contract('part', 'Reference'),
          contract('part', 'OutboxRecord'),
          {
            ...contract('part', 'Customer'),
            'attributes': [
              {'name': 'address', 'type': 'ref', 'referenceObject': 'Address'},
              {'name': 'id', 'type': 'uuid'},
            ],
          },
          contract('createxdto', 'CreateOrderDto'),
        ]);
      ((contracts.first as Map)['attributes'] as List).addAll([
        {'name': 'address', 'type': 'ref', 'referenceObject': 'Address'},
        {'name': 'reference2', 'type': 'ref', 'referenceObject': 'Reference'},
      ]);
      file.writeAsStringSync(jsonEncode(json));
      final index = File('${specDir.path}/index.json');
      index.writeAsStringSync(
        jsonEncode({
          ...(jsonDecode(index.readAsStringSync()) as Map),
          'businessObjectExclusions': [
            {'technicalName': 'OutboxRecord', 'reason': 'Table technique'},
          ],
        }),
      );
      final report = await call('compare_reverse_spec_backend_objects', {
        'specDirectory': specDir.path,
        'backendDirectory': backendDir.path,
      });
      expect(report['matchedCount'], 1);
      expect(report['ignoredContractsCount'], 1);
      final gaps = {
        for (final gap in (report['gaps'] as List).cast<Map>())
          gap['technicalName']: gap,
      };
      expect(gaps.keys, unorderedEquals(['Address', 'Customer']));
      expect(gaps['Address']!['usedBy'], ['Customer', 'Order']);
      expect(gaps['Address']!['criteria'], ['shared']);
      expect(report['embedded'], ['Reference']);
      expect((report['excluded'] as List).single['reason'], 'Table technique');
    });

    test('le prompt d’enrichissement attend une confirmation', () {
      // Un front ne porte pas d'objets métier à enrichir.
      for (final mode in const [
        ReverseMcpPromptMode.reverseSpec,
        ReverseMcpPromptMode.reverseDesignBackend,
      ]) {
        final text = buildReverseMcpPromptTemplates(
          mode: mode,
          outputDirectory: '',
          pauseAfterPreviews: false,
        ).singleWhere((t) => t.id == 'enrich_objects').promptText;
        expect(text, contains('`reverse-spec/`'));
        expect(text, contains('`reverse-design-backend/`'));
        expect(
          text.indexOf('attends ma confirmation'),
          lessThan(text.indexOf('import_reverse_spec_bundle')),
        );
      }
    });
  });

  group('Relations et objets nommés', () {
    /// `Order` porte un objet valeur sans justification (`Reference`), un autre
    /// justifié par l'audit et deux liens vers `Customer`.
    void shape(Directory dir, {bool standalone = false}) =>
        editContext(dir, (json) {
          final objects = json['businessObjects'] as List;
          final order = objects.first as Map;
          order['attributes'] = [
            'id',
            {
              'name': 'customerReference',
              'type': 'ref',
              'referenceObject': 'CustomerReferenceData',
              'description': 'Références du client.',
            },
            {'name': 'owner', 'type': 'ref', 'referenceObject': 'Customer'},
          ];
          order['relations'] = [
            {
              'targetObjectId': 'obj-reference',
              'cardinality': '0:1',
              'attribute': 'customerReference',
            },
            {
              'targetObjectId': 'obj-customer',
              'cardinality': '1:1',
              'attribute': 'owner',
              'required': true,
            },
            {
              'targetObjectId': 'obj-customer',
              'name': 'payeur',
              'cardinality': '0:1',
              'required': true,
              'description': 'Client qui paie.',
            },
          ];
          objects.addAll([
            {
              'id': 'obj-reference',
              'name': 'Référence client',
              'technicalNames': ['CustomerReferenceData'],
              'kind': 'valueObject',
              if (standalone) 'standaloneReason': 'Géré par le back-office.',
              'attributes': [
                {
                  'name': 'externalOrderId',
                  'type': 'string',
                  'description': 'Commande du client.',
                  'schemaConstraints': {'maxLength': 20},
                },
                {'name': 'externalInvoiceId', 'type': 'string'},
              ],
            },
            {
              'id': 'obj-customer',
              'name': 'Client',
              'technicalNames': ['Customer'],
              'kind': 'entity',
              'attributes': ['id'],
            },
          ]);
        });

    BusinessObjectSpec? find(String technicalName) => [
      for (final f in spec.project!.allFeatures) ...f.businessObjects,
    ].where((o) => o.technicalName == technicalName).firstOrNull;
    BusinessAttribute attribute(String name) =>
        find('Order')!.attributes.singleWhere((a) => a.name == name);

    void expectFolded() {
      expect(find('CustomerReferenceData'), isNull);
      final folded = attribute('customerReference');
      expect(folded.type, BusinessAttributeType.object);
      expect(folded.isArray, isFalse);
      expect(folded.description, 'Références du client.');
      expect(folded.children.map((c) => c.name), [
        'externalOrderId',
        'externalInvoiceId',
      ]);
      expect(folded.children.first.description, 'Commande du client.');
      expect(folded.children.first.schemaConstraints.maxLength, 20);
    }

    test('nom, cardinalité et obligation des relations sont lus', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      shape(dir);
      await importSpec(dir);
      expect(attribute('owner').required, isTrue);
      expect(attribute('owner').isArray, isFalse);
      final payer = find('Order')!.relations.single;
      expect(payer.name, 'payeur');
      expect(payer.cardinality, BusinessRelationCardinality.oneToOne);
      expect(payer.required, isTrue);
    });

    test('toutes les notations de cardinalité sont comprises', () {
      const expected = {
        '0:1': BusinessRelationCardinality.oneToOne,
        '0..1': BusinessRelationCardinality.oneToOne,
        'N:1': BusinessRelationCardinality.oneToOne,
        'belongsTo': BusinessRelationCardinality.oneToOne,
        'many-to-one': BusinessRelationCardinality.oneToOne,
        '0..*': BusinessRelationCardinality.oneToMany,
        '1:N': BusinessRelationCardinality.oneToMany,
        'hasMany': BusinessRelationCardinality.oneToMany,
        'N:M': BusinessRelationCardinality.manyToMany,
        'manyToMany': BusinessRelationCardinality.manyToMany,
      };
      for (final entry in expected.entries) {
        expect(
          ReverseSpecObjectRelation(
            targetObjectId: 'o',
            type: entry.key,
          ).resolvedCardinality,
          entry.value,
          reason: entry.key,
        );
      }
    });

    test('un objet valeur injustifié rejoint son parent sans perte', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      shape(dir);
      final preview = await call('validate_and_preview_reverse_spec_bundle', {
        'directoryOrIndexPath': dir.path,
      });
      expect(jsonEncode(preview['warnings']), contains('standaloneReason'));
      final result = await importSpec(dir);
      expectFolded();
      expect(result['foldedObjects'], {
        'Référence client': 'Commande.customerReference',
      });
      expect(result['attachedObjectNames'], isNull);
    });

    test('identité, règle, partage ou justification gardent le nom', () async {
      Future<void> expectNamed(void Function(List<dynamic>, Map) change) async {
        final root = await repo.createTemp('named_');
        final dir = await _writeSampleReverseSpecDir(root);
        shape(dir);
        editContext(dir, (json) {
          final objects = json['businessObjects'] as List;
          change(
            objects,
            objects.singleWhere((o) => o['id'] == 'obj-reference') as Map,
          );
        });
        final bundle = await ReverseSpecBundleLoader.loadFromPath(dir.path);
        expect(ReverseSpecObjectFolding.analyze(bundle), isEmpty);
      }

      await expectNamed((_, o) => o['standaloneReason'] = 'Géré seul.');
      await expectNamed((_, o) => o['kind'] = 'entity');
      await expectNamed((_, o) => o['lifecycleStates'] = ['ouvert']);
      await expectNamed((_, o) => o['invariants'] = ['Jamais vide.']);
      await expectNamed(
        (objects, _) =>
            (objects.singleWhere((o) => o['id'] == 'obj-customer')
                as Map)['attributes'] = [
              {
                'name': 'reference',
                'type': 'ref',
                'referenceObject': 'CustomerReferenceData',
              },
            ],
      );
    });

    test('un ancien import est replié, sauf objet modifié', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      shape(dir, standalone: true);
      final first = await importSpec(dir);
      expect(find('CustomerReferenceData')!.valueObject, isTrue);
      expect(find('CustomerReferenceData')!.kindLabel, 'Objet valeur');
      final named = spec.project!;
      final target = {'targetProjectIdOrName': first['projectId']};
      editContext(dir, (json) {
        for (final o in (json['businessObjects'] as List).cast<Map>()) {
          o.remove('standaloneReason');
        }
      });

      await importSpec(dir, target);
      expectFolded();
      final before = spec.project!.initiatives;
      await importSpec(dir, target);
      expect(spec.project!.initiatives, before);

      SpecFeatureSpec edit(SpecFeatureSpec f) => f.copyWith(
        businessObjects: [
          for (final o in f.businessObjects)
            o.technicalName == 'CustomerReferenceData'
                ? o.copyWith(
                    attributes: [
                      ...o.attributes,
                      BusinessAttribute(id: 'mine', name: 'saisie'),
                    ],
                  )
                : o,
        ],
      );
      final merged = ReverseSpecProjectImporter.buildProject(
        bundle: await ReverseSpecBundleLoader.loadFromPath(dir.path),
        plan: ReverseSpecProjectImporter.buildDefaultPlan(
          await ReverseSpecBundleLoader.loadFromPath(dir.path),
          selectedBoundedContextIds: const {'bc-orders'},
        ),
        options: const ReverseSpecImportOptions(createNewProject: false),
        existingProject: named.copyWith(
          initiatives: [
            for (final i in named.initiatives)
              i.copyWith(features: [for (final f in i.features) edit(f)]),
          ],
        ),
      );
      expect(merged.stats.foldedObjects, isEmpty);
      expect(merged.stats.keptFoldableObjects.keys, ['Référence client']);
      final objects = [
        for (final f in merged.project.allFeatures) ...f.businessObjects,
      ];
      expect(
        objects
            .singleWhere((o) => o.technicalName == 'CustomerReferenceData')
            .attributes
            .last
            .name,
        'saisie',
      );
      expect(
        objects
            .singleWhere((o) => o.technicalName == 'Order')
            .attributes
            .singleWhere((a) => a.name == 'customerReference')
            .type,
        BusinessAttributeType.reference,
      );
    });

    test('la synchronisation écrit relations et sous-objets repliés', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      shape(dir);
      await importSpec(dir);
      final project = spec.project!;
      SpecFeatureSpec edit(SpecFeatureSpec f) => f.copyWith(
        businessObjects: [
          for (final o in f.businessObjects)
            o.technicalName != 'Order'
                ? o
                : o.copyWith(
                    attributes: [
                      for (final a in o.attributes)
                        a.name != 'customerReference'
                            ? a
                            : a.copyWith(
                                children: [
                                  a.children.first.copyWith(
                                    description: 'Texte corrigé.',
                                  ),
                                  a.children.last,
                                ],
                              ),
                    ],
                    relations: [
                      o.relations.single.copyWith(
                        cardinality: BusinessRelationCardinality.oneToMany,
                      ),
                      BusinessRelation(
                        id: 'mine',
                        name: 'garant',
                        targetObjectId: o.relations.single.targetObjectId,
                        cardinality: BusinessRelationCardinality.oneToOne,
                      ),
                    ],
                  ),
        ],
      );
      Future<List<Map>> sync(SpecForgeProject p) async {
        await ReverseSpecDiskSyncService.syncDirectory(
          project: p,
          directoryPath: dir.path,
        );
        final file = Directory('${dir.path}/bounded-contexts')
            .listSync()
            .whereType<File>()
            .single;
        return ((jsonDecode(file.readAsStringSync()) as Map)['businessObjects']
                as List)
            .cast<Map>();
      }

      final objects = await sync(
        project.copyWith(
          initiatives: [
            for (final i in project.initiatives)
              i.copyWith(features: [for (final f in i.features) edit(f)]),
          ],
        ),
      );
      final relations = (objects.first['relations'] as List).cast<Map>();
      expect(relations, hasLength(4));
      expect(relations[0]['cardinality'], '0:1');
      expect(relations[2]['name'], 'payeur');
      expect(relations[2]['cardinality'], 'oneToMany');
      expect(relations[3]['name'], 'garant');
      expect(relations[3]['targetObjectId'], 'obj-customer');
      final reference = objects.singleWhere((o) => o['id'] == 'obj-reference');
      expect(
        ((reference['attributes'] as List).first as Map)['description'],
        'Texte corrigé.',
      );
      final carrier = (objects.first['attributes'] as List)
          .whereType<Map>()
          .singleWhere((a) => a['name'] == 'customerReference');
      expect(carrier['referenceObject'], 'CustomerReferenceData');
      expect(carrier.containsKey('children'), isFalse);
      final bundle = await ReverseSpecBundleLoader.loadFromPath(dir.path);
      expect(ReverseSpecObjectFolding.analyze(bundle).keys, ['obj-reference']);
    });

    test('les prompts exigent les critères et la cardinalité', () {
      final launcher = buildReverseMcpPromptTemplates(
        mode: ReverseMcpPromptMode.reverseSpec,
        outputDirectory: '',
        pauseAfterPreviews: false,
      ).firstWhere((t) => t.id == 'full_e2e').promptText;
      for (final text in [launcher, buildReverseEngineeringPrompt()]) {
        expect(text, contains('cardinality'));
        expect(text, contains('ne suffit'));
      }
    });
  });

  group('Cycle de vie et tailles de tableaux', () {
    const states = [
      {
        'name': 'DRAFT',
        'label': 'Brouillon',
        'description': 'En cours de saisie.',
        'isInitial': true,
      },
      {'name': 'SHIPPED', 'label': 'Expédiée', 'isTerminal': true},
      {'name': 'CANCELED', 'label': 'Annulée', 'isTerminal': true},
    ];
    const transitions = [
      {
        'fromState': 'DRAFT',
        'toState': 'SHIPPED',
        'trigger': 'Expédier',
        'guardSummary': 'Stock disponible',
        'evidenceIds': ['ev-order-1'],
      },
      {'fromState': 'Brouillon', 'toState': 'canceled', 'trigger': 'Annuler'},
    ];
    void lifecycle(Directory dir, Object states, [Object? transitions]) =>
        editContext(dir, (json) {
          final order = (json['businessObjects'] as List).first as Map;
          order['lifecycleStates'] = states;
          if (transitions != null) {
            order['lifecycleTransitions'] = transitions;
          }
        });
    BusinessObjectSpec order() => spec.project!.allFeatures.first.businessObjects
        .singleWhere((o) => o.technicalName == 'Order');
    Future<List<String>> warnings(Directory dir) async => [
      for (final w
          in ReverseSpecBundleValidator.validate(
            await ReverseSpecBundleLoader.loadFromPath(dir.path),
            selectedBoundedContextIds: {'bc-orders'},
          ).warnings)
        w.message,
    ];

    void expectLifecycle() {
      final o = order();
      expect(o.lifecycleStates.map((s) => (s.name, s.label, s.isInitial, s.isTerminal)), [
        ('draft', 'Brouillon', true, false),
        ('shipped', 'Expédiée', false, true),
        ('canceled', 'Annulée', false, true),
      ]);
      expect(o.lifecycleStates.first.description, 'En cours de saisie.');
      expect(
        o.lifecycleTransitions.map((t) => (t.fromState, t.toState, t.trigger, t.guardSummary)),
        [
          ('draft', 'shipped', 'Expédier', 'Stock disponible'),
          ('draft', 'canceled', 'Annuler', ''),
        ],
      );
    }

    test('états détaillés et transitions arrivent dans le projet', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      lifecycle(dir, states, transitions);
      expect(
        (await warnings(dir)).where((w) => w.contains('tat')),
        isEmpty,
      );
      await importSpec(dir);
      expectLifecycle();
    });

    test('sans preuve, aucun état n’est déclaré final', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      lifecycle(dir, ['Brouillon', 'Soumise']);
      expect(jsonEncode(await warnings(dir)), contains('lifecycleTransitions'));
      await importSpec(dir);
      expect(order().lifecycleStates.map((s) => s.isInitial), [true, false]);
      expect(order().lifecycleStates.any((s) => s.isTerminal), isFalse);
    });

    test('les incohérences sont signalées', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      lifecycle(dir, states, [
        {'fromState': 'SHIPPED', 'toState': 'DRAFT'},
        {'fromState': 'DRAFT', 'toState': 'LOST'},
      ]);
      final text = (await warnings(dir)).join('\n');
      expect(text, contains('« LOST »'));
      expect(text, contains('n’atteint : SHIPPED, CANCELED'));
      expect(text, contains('quittés par une transition : SHIPPED'));
      await importSpec(dir);
      expect(order().lifecycleTransitions.single.toState, 'draft');
    });

    test('la fusion complète un ancien import sans écraser les saisies', () {
      SpecFeatureSpec feature(BusinessObjectSpec object) =>
          SpecFeatureSpec(
            id: 'f',
            code: 'FEAT-01',
            name: 'F',
            businessObjects: [object],
          );
      BusinessObjectSpec object(
        List<LifecycleState> states, [
        List<LifecycleTransition> transitions = const [],
      ]) => BusinessObjectSpec(
        id: 'obj_o',
        name: 'Commande',
        lifecycleStates: states,
        lifecycleTransitions: transitions,
      );
      BusinessObjectSpec merge(BusinessObjectSpec a, BusinessObjectSpec b) =>
          ReverseSpecFeatureMerger.merge(
            existing: feature(a),
            imported: feature(b),
          ).feature.businessObjects.single;
      final audited = object(
        const [
          LifecycleState(name: 'draft', label: 'Brouillon', isInitial: true),
          LifecycleState(name: 'shipped', label: 'Expédiée', isTerminal: true),
          LifecycleState(name: 'canceled', label: 'Annulée', isTerminal: true),
          LifecycleState(name: 'lost', label: 'Perdue'),
        ],
        const [
          LifecycleTransition(
            id: 'tr_draft_shipped',
            fromState: 'draft',
            toState: 'shipped',
            trigger: 'Expédier',
          ),
        ],
      );
      final old = merge(
        object(const [
          LifecycleState(name: 'brouillon', label: 'Brouillon', isInitial: true),
          LifecycleState(name: 'shipped', label: 'shipped'),
          LifecycleState(name: 'canceled', label: 'canceled', isTerminal: true),
        ]),
        audited,
      );
      expect(old.lifecycleStates.map((s) => (s.name, s.label, s.isTerminal)), [
        ('brouillon', 'Brouillon', false),
        ('shipped', 'Expédiée', true),
        ('canceled', 'Annulée', true),
        ('lost', 'Perdue', false),
      ]);
      expect(old.lifecycleTransitions.single.fromState, 'brouillon');
      expect(merge(old, audited), old);

      final edited = object(
        const [
          LifecycleState(name: 'draft', label: 'À saisir', isInitial: true),
          LifecycleState(name: 'shipped', label: 'Partie', description: 'Moi.'),
          LifecycleState(name: 'canceled', label: 'Annulée'),
          LifecycleState(name: 'lost', label: 'Perdue', isTerminal: true),
        ],
        const [
          LifecycleTransition(
            id: 'tr_draft_shipped',
            fromState: 'draft',
            toState: 'shipped',
            trigger: 'Mon déclencheur',
          ),
        ],
      );
      expect(merge(edited, audited), edited);
    });

    test('la synchronisation garde les noms du code et les preuves', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      lifecycle(dir, states, transitions);
      await importSpec(dir);
      final project = spec.project!;
      SpecForgeProject edit(BusinessObjectSpec Function(BusinessObjectSpec) f) =>
          project.copyWith(
            initiatives: [
              for (final i in project.initiatives)
                i.copyWith(
                  features: [
                    for (final feat in i.features)
                      feat.copyWith(
                        businessObjects: [
                          for (final o in feat.businessObjects)
                            o.technicalName == 'Order' ? f(o) : o,
                        ],
                      ),
                  ],
                ),
            ],
          );
      await ReverseSpecDiskSyncService.syncDirectory(
        directoryPath: dir.path,
        project: edit(
          (o) => o.copyWith(
            lifecycleTransitions: [
              o.lifecycleTransitions.first.copyWith(guardSummary: 'Payée'),
              ...o.lifecycleTransitions.skip(1),
              const LifecycleTransition(
                id: 'mine',
                fromState: 'canceled',
                toState: 'draft',
                trigger: 'Rouvrir',
              ),
            ],
          ),
        ),
      );
      late Map disk;
      editContext(dir, (json) {
        disk = (json['businessObjects'] as List).first as Map;
      });
      expect((disk['lifecycleStates'] as List).map((s) => (s as Map)['name']), [
        'DRAFT',
        'SHIPPED',
        'CANCELED',
      ]);
      final written = (disk['lifecycleTransitions'] as List).cast<Map>();
      expect(written.first['guardSummary'], 'Payée');
      expect(written.first['evidenceIds'], ['ev-order-1']);
      expect(written.last['fromState'], 'CANCELED');
      expect(written, hasLength(3));
    });

    test('estimatedMaxRows est repris, et noté au-delà de 200', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      Map<String, Object?> list(String name, Map<String, Object?> extra) => {
        'name': name,
        'type': 'object',
        'isArray': true,
        'children': [
          {'name': 'code', 'type': 'string'},
        ],
        ...extra,
      };
      editContext(dir, (json) {
        ((json['businessObjects'] as List).first as Map)['attributes'] = [
          list('lines', {'estimatedMaxRows': 100}),
          list('events', {'estimatedMaxRows': 5000}),
          list('logs', {
            'schemaConstraints': {'minItems': 1, 'maxItems': 900},
          }),
        ];
      });
      expect(
        (await warnings(dir)).where((w) => w.contains('tableau imbriqué')),
        hasLength(2),
      );
      await importSpec(dir);
      BusinessAttribute attribute(String name) =>
          order().attributes.singleWhere((a) => a.name == name);
      expect(attribute('lines').estimatedMaxRows, 100);
      expect(attribute('events').estimatedMaxRows, isNull);
      expect(attribute('events').constraints, 'Jusqu’à 5000 éléments');
      expect(attribute('logs').schemaConstraints.maxItems, isNull);
      expect(attribute('logs').schemaConstraints.minItems, 1);
      expect(attribute('logs').constraints, 'Jusqu’à 900 éléments');
    });

    test('les prompts demandent cycle de vie et tailles prouvés', () {
      final launchers = buildReverseMcpPromptTemplates(
        mode: ReverseMcpPromptMode.reverseSpec,
        outputDirectory: '',
        pauseAfterPreviews: false,
      );
      for (final text in [
        buildReverseEngineeringPrompt(),
        launchers.firstWhere((t) => t.id == 'full_e2e').promptText,
        launchers.firstWhere((t) => t.id == 'enrich_objects').promptText,
      ]) {
        expect(text, contains('lifecycleTransitions'));
        expect(text, contains('isTerminal'));
        expect(text, contains('estimatedMaxRows'));
      }
    });
  });

  group('Attributs détaillés', () {
    BusinessObjectSpec order() =>
        spec.project!.allFeatures.first.businessObjects.first;
    BusinessAttribute attribute(String name) =>
        order().attributes.singleWhere((a) => a.name == name);

    test('le détail écrit par l’audit arrive dans le projet', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      editContext(dir, (json) {
        ((json['businessObjects'] as List).first as Map)['attributes'] = [
          {
            'name': 'reference',
            'type': 'string',
            'required': true,
            'description': 'Référence communiquée au client.',
            'examples': ['CMD-001'],
            'schemaConstraints': {'maxLength': 32, 'x-mask': 'UUU-###'},
          },
          {
            'name': 'status',
            'enumValues': ['draft', 'confirmed'],
          },
          {
            'name': 'address',
            'type': 'object',
            'children': [
              {'name': 'city', 'type': 'string', 'description': 'Ville.'},
            ],
          },
          'directMail',
        ];
      });
      final result = await importSpec(dir);
      final reference = attribute('reference');
      expect(reference.required, isTrue);
      expect(reference.description, 'Référence communiquée au client.');
      expect(reference.schemaConstraints.maxLength, 32);
      expect(reference.schemaConstraints.xMask, 'UUU-###');
      expect(reference.schemaConstraints.examples, ['CMD-001']);
      expect(attribute('status').type, BusinessAttributeType.enumeration);
      expect(attribute('address').children.single.description, 'Ville.');
      expect(attribute('directMail').type, BusinessAttributeType.string);
      expect((result['attributeCoverage'] as Map)['attributes'], 4);

      // La synchronisation disque ne doit pas réduire ce détail à des noms.
      await call('sync_reverse_spec_directory', {});
      final before = order();
      await call('replay_reverse_import', {'importIdOrPath': dir.path});
      expect(order(), before);
      final bundle = await ReverseSpecBundleLoader.loadFromPath(dir.path);
      final synced = bundle.contextFilesByBcId['bc-orders']!.businessObjects
          .single
          .attributeDetails['reference']!;
      expect(synced.schemaConstraints.maxLength, 32);
      expect(synced.description, 'Référence communiquée au client.');
    });

    test('le Backend voisin complète types et contraintes sans IA', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      final without = await importSpec(dir);
      expect(attribute('reference').schemaConstraints.isEmpty, isTrue);
      await _writeSampleBackendDir(repo);
      final result = await call('replay_reverse_import', {
        'importIdOrPath': dir.path,
      });
      expect(result['projectId'], without['projectId']);
      expect(attribute('id').type, BusinessAttributeType.uuid);
      expect(attribute('id').required, isTrue);
      expect(attribute('reference').schemaConstraints.maxLength, 32);
      expect(attribute('reference').schemaConstraints.examples, ['CMD-001']);
      expect(
        (result['attributeCoverage'] as Map)['backendSource'],
        contains('reverse-design-backend'),
      );
    });

    test('un chemin pointé rejoint le sous-objet, jamais le parent', () async {
      final dir = await _writeSampleReverseSpecDir(repo);
      editContext(dir, (json) {
        final objects = json['businessObjects'] as List;
        final first = objects.first as Map;
        first['attributes'] = [
          'enhancement',
          'enhancement.enhancementDone',
          'address.city',
        ];
        first['relations'] = [
          {
            'targetObjectId': 'obj-enhancement',
            'type': 'oneToOne',
            'attribute': 'enhancement',
          },
        ];
        objects.add({
          'id': 'obj-enhancement',
          'name': 'Enrichissement',
          'technicalNames': ['EnhancementData'],
          'kind': 'entity',
          'attributes': ['code'],
        });
      });
      await importSpec(dir);
      expect(order().attributes.map((a) => a.name), [
        'enhancement',
        'address',
        'reference',
      ]);
      expect(attribute('address').children.single.name, 'city');
      final enhancement = spec.project!.allFeatures.first.businessObjects.last;
      expect(enhancement.attributes.map((a) => a.name), [
        'code',
        'enhancementDone',
      ]);
    });

    test('la fusion répare les attributs devinés par un ancien import', () {
      BusinessAttribute old(
        String name,
        String path, {
        BusinessAttributeType type = BusinessAttributeType.string,
      }) => BusinessAttribute(
        id: 'a_$name',
        name: name,
        type: type,
        description: 'Attribut extrait de l’audit ($path).',
      );
      SpecFeatureSpec feature(BusinessObjectSpec object) => SpecFeatureSpec(
        id: 'feat_x',
        name: 'F',
        businessObjects: [
          object,
          BusinessObjectSpec(id: 'obj_item', name: 'Attribution'),
        ],
      );
      final merged = ReverseSpecFeatureMerger.merge(
        existing: feature(
          BusinessObjectSpec(
            id: 'obj_o',
            name: 'Commande',
            attributes: [
              old('enhancement', 'enhancement'),
              old('enhancement_done', 'enhancement.done'),
              old('assignments', 'assignments'),
              old(
                'directMail',
                'directMail',
                type: BusinessAttributeType.email,
              ),
              BusinessAttribute(
                id: 'a_note',
                name: 'note',
                description: 'Saisie par un utilisateur.',
              ),
            ],
            relations: [
              BusinessRelation(
                id: 'obj_o_rel_1',
                name: 'Attribution',
                targetObjectId: 'obj_item',
              ),
            ],
          ),
        ),
        imported: feature(
          BusinessObjectSpec(
            id: 'obj_o',
            name: 'Commande',
            attributes: [
              BusinessAttribute(
                id: 'n1',
                name: 'enhancement',
                type: BusinessAttributeType.object,
                children: [BusinessAttribute(id: 'c', name: 'done')],
              ),
              BusinessAttribute(
                id: 'n2',
                name: 'assignments',
                type: BusinessAttributeType.reference,
                referenceObjectId: 'obj_item',
                isArray: true,
              ),
              BusinessAttribute(id: 'n3', name: 'directMail'),
              BusinessAttribute(
                id: 'n4',
                name: 'note',
                type: BusinessAttributeType.integer,
                description: 'Autre texte.',
              ),
            ],
          ),
        ),
      ).feature.businessObjects.first;
      final byName = {for (final a in merged.attributes) a.name: a};
      expect(byName.keys, ['enhancement', 'assignments', 'directMail', 'note']);
      expect(byName['enhancement']!.type, BusinessAttributeType.object);
      expect(byName['assignments']!.referenceObjectId, 'obj_item');
      expect(byName['assignments']!.isArray, isTrue);
      expect(byName['directMail']!.type, BusinessAttributeType.string);
      expect(byName['directMail']!.description, isEmpty);
      expect(byName['note']!.description, 'Saisie par un utilisateur.');
      expect(byName['note']!.type, BusinessAttributeType.string);
      expect(merged.relations, isEmpty);
    });

    test('chaque contrainte du guide survit jusqu’aux objets Spec', () async {
      const values = <String, Object?>{
        'minimum': 1,
        'maximum': 9,
        'exclusiveMinimum': 0,
        'exclusiveMaximum': 10,
        'multipleOf': 2,
        'minLength': 1,
        'maxLength': 9,
        'pattern': '^a',
        'format': 'email',
        'contentMediaType': 'text/plain',
        'contentEncoding': 'base64',
        'minItems': 1,
        'maxItems': 3,
        'uniqueItems': true,
        'contains': {'type': 'string'},
        'minContains': 1,
        'maxContains': 2,
        'prefixItems': [
          {'type': 'string'},
        ],
        'minProperties': 1,
        'maxProperties': 3,
        'additionalProperties': false,
        'patternProperties': {
          '^x': {'type': 'string'},
        },
        'propertyNames': {'pattern': '^a'},
        'dependentRequired': {
          'a': ['b'],
        },
        'dependentSchemas': {
          'a': {'type': 'object'},
        },
        'const': 'a',
        'examples': ['a'],
        'readOnly': true,
        'writeOnly': true,
        'deprecated': true,
        'oneOf': [
          {'type': 'string'},
        ],
        'anyOf': [
          {'type': 'string'},
        ],
        'allOf': [
          {'type': 'string'},
        ],
        'not': {'type': 'null'},
        'if': {'type': 'string'},
        'then': {'minLength': 1},
        'else': {'type': 'null'},
        'x-mask': '##',
        'x-dateFormat': 'DD/MM/YYYY',
        'x-searchable': true,
        'x-database-index': true,
        'x-enumNames': ['a'],
        'x-enumDescriptions': ['b'],
      };
      final dir = await _writeSampleReverseSpecDir(repo);
      final backendDir = await _writeSampleBackendDir(repo);
      final file = File('${backendDir.path}/models-contracts.json');
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final attributes =
          ((json['contracts'] as List).first as Map)['attributes'] as List;
      final names = <String, String>{};
      for (final entry in values.entries) {
        expect(
          reverseSchemaConstraintsGuide,
          contains('`${entry.key}`'),
          reason: entry.key,
        );
        final name = 'field${names.length}';
        names[entry.key] = name;
        attributes.add({
          'name': name,
          'type': 'string',
          'schemaConstraints': {entry.key: entry.value},
        });
      }
      file.writeAsStringSync(jsonEncode(json));

      final preview = await call(
        'validate_and_preview_reverse_design_backend_bundle',
        {'directoryOrFilePath': backendDir.path},
      );
      final documentation = preview['documentation'] as Map;
      expect(documentation['masked'], 1);
      // Le Value Object `OrderRef` apporte ses propres exemples au champ lié.
      expect(documentation['withExamples'], 2);

      final result = await importSpec(dir);
      for (final entry in values.entries) {
        expect(
          attribute(names[entry.key]!).schemaConstraints.toJson()[entry.key],
          entry.value,
          reason: entry.key,
        );
      }
      final coverage = result['attributeCoverage'] as Map;
      expect(coverage['masked'], 1);
      expect(coverage['constrained'], documentation['constrained']);
    });

    test('les prompts partagent le guide de contraintes', () {
      for (final prompt in [
        buildReverseEngineeringPrompt(),
        buildReverseDesignBackendPrompt(),
      ]) {
        expect(prompt, contains(reverseSchemaConstraintsGuide));
      }
    });

    test('les prompts exigent des attributs décrits', () {
      expect(buildReverseEngineeringPrompt(), contains('Attributs détaillés'));
      expect(
        buildReverseDesignBackendPrompt(),
        contains('Description obligatoire de chaque champ'),
      );
    });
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

        // Les consignes Front, plus courtes, tiennent en une partie.
        final isFront = tool == 'prepare_reverse_design_front_audit';
        final first = texts(
          await request({if (isFront) 'framework': 'nuxt'}),
        );
        final meta = jsonDecode(first.last) as Map<String, dynamic>;
        expect(meta['partsCount'], isFront ? 1 : greaterThan(1));
        expect(first.first, contains('\n## Mission et périmètre\n'));
        expect(
          first.first,
          contains(isFront ? 'Consignes complètes' : 'INCOMPLÈTES'),
        );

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
