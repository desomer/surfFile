import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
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

Future<({int statusCode, HttpHeaders headers, Map<String, Object?> json})>
_mcpPost(
  String url,
  Object payload, {
  Map<String, String> headers = const <String, String>{},
}) async {
  final client = HttpClient();
  try {
    final req = await client.postUrl(Uri.parse(url));
    req.headers.contentType = ContentType.json;
    req.headers.set(
      HttpHeaders.acceptHeader,
      'application/json, text/event-stream',
    );
    for (final entry in headers.entries) {
      req.headers.set(entry.key, entry.value);
    }
    req.write(jsonEncode(payload));
    final resp = await req.close();
    final raw = await utf8.decoder.bind(resp).join();
    return (
      statusCode: resp.statusCode,
      headers: resp.headers,
      json: raw.trim().isEmpty
          ? const <String, Object?>{}
          : (jsonDecode(raw) as Map<String, Object?>),
    );
  } finally {
    client.close(force: true);
  }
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MCP Automatisation Reverse Spec, Backend, Rejeu, Sync & CRUD', () {
    late Directory workspaceDir;
    late Directory repoDir;
    late SpecForgeController specController;
    late SpecMcpServerController mcpController;
    HttpOverrides? previousHttpOverrides;

    setUp(() async {
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues(<String, Object>{});
      workspaceDir = await Directory.systemTemp.createTemp('ssf_mcp_ws_');
      repoDir = await Directory.systemTemp.createTemp('ssf_mcp_repo_');
      specController = SpecForgeController(
        store: SpecProjectStore(workspaceDir),
        aiService: _NoopAiService(),
      );
      await specController.initialize(restoreLastProject: false);
      mcpController = SpecMcpServerController(
        specController: specController,
        initialConfig: SpecMcpServerConfig(port: 0),
        persist: false,
      );
    });

    tearDown(() async {
      await mcpController.stop();
      mcpController.dispose();
      specController.dispose();
      if (workspaceDir.existsSync()) await workspaceDir.delete(recursive: true);
      if (repoDir.existsSync()) await repoDir.delete(recursive: true);
      HttpOverrides.global = previousHttpOverrides;
    });

    test('les écritures MCP simultanées sont toutes conservées', () async {
      final backendDir = await _writeSampleBackendDir(repoDir);
      await mcpController.setAllowReverseAutomationTools(true);
      await mcpController.setConfirmReverseImports(false);
      expect(await mcpController.start(), isTrue);
      Future<Map<String, Object?>> call(
        String name,
        Map<String, Object?> arguments,
      ) async =>
          (await _mcpPost(mcpController.mcpEndpointUrl, {
                'jsonrpc': '2.0',
                'id': 1,
                'method': 'tools/call',
                'params': {'name': name, 'arguments': arguments},
              })).json['result']
              as Map<String, Object?>;
      await call('import_reverse_design_backend_bundle', {
        'directoryOrFilePath': backendDir.path,
        'newDomainName': 'Commandes',
        'newDomainCode': 'orders',
      });
      final results = await Future.wait([
        for (var i = 0; i < 8; i++)
          call('upsert_design_use_case_or_saga', {
            'domainIdOrCode': 'orders',
            'kind': 'useCase',
            'syncSavedDirectory': false,
            'payload': {'code': 'UC-10$i', 'name': 'Parallel$i', 'title': 'P$i'},
          }),
      ]);
      expect(results.every((r) => r['isError'] == false), isTrue);
      expect(
        specController
            .domainCatalog
            .domains
            .single
            .useCaseOrchestration!
            .useCases
            .map((u) => u.name),
        containsAll([for (var i = 0; i < 8; i++) 'Parallel$i']),
      );
    });

    test(
      'interrupteur dédié allowReverseAutomationTools, prompts MCP et préparation',
      () async {
        expect(await mcpController.start(), isTrue);

        // initialize -> capability prompts
        final initResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': {
            'protocolVersion': '2025-03-26',
            'clientInfo': {'name': 'claude-code', 'version': '1.0'},
          },
        });
        expect(initResp.statusCode, HttpStatus.ok);
        final sessionId = initResp.headers.value('mcp-session-id')!;
        final caps =
            (initResp.json['result'] as Map<String, Object?>)['capabilities']
                as Map<String, Object?>;
        expect(caps.containsKey('prompts'), isTrue);

        // prompts/list & prompts/get
        final plist = await _mcpPost(
          mcpController.mcpEndpointUrl,
          {'jsonrpc': '2.0', 'id': 2, 'method': 'prompts/list'},
          headers: {'Mcp-Session-Id': sessionId},
        );
        final prompts =
            ((plist.json['result'] as Map<String, Object?>)['prompts'] as List)
                .cast<Map<String, Object?>>();
        expect(
          prompts.map((p) => p['name']),
          containsAll(['reverse-spec-audit', 'reverse-design-backend-audit']),
        );

        final pget = await _mcpPost(
          mcpController.mcpEndpointUrl,
          {
            'jsonrpc': '2.0',
            'id': 3,
            'method': 'prompts/get',
            'params': {
              'name': 'reverse-spec-audit',
              'arguments': {'repository': 'orders-repo'},
            },
          },
          headers: {'Mcp-Session-Id': sessionId},
        );
        final messages =
            (pget.json['result'] as Map<String, Object?>)['messages'] as List;
        expect(messages, isNotEmpty);

        // En mode par défaut : prepare_* exposés, import_* et upsert_* masqués/bloqués
        final listBefore = await _mcpPost(
          mcpController.mcpEndpointUrl,
          {'jsonrpc': '2.0', 'id': 4, 'method': 'tools/list'},
          headers: {'Mcp-Session-Id': sessionId},
        );
        final namesBefore =
            (((listBefore.json['result'] as Map)['tools']) as List)
                .cast<Map<String, Object?>>()
                .map((t) => t['name'] as String)
                .toSet();
        expect(namesBefore, contains('prepare_reverse_spec_audit'));
        expect(namesBefore, contains('prepare_reverse_design_backend_audit'));
        expect(namesBefore, contains('list_saved_reverse_imports'));
        expect(namesBefore, isNot(contains('import_reverse_design_backend_bundle')));
        expect(namesBefore, isNot(contains('upsert_design_inbound_endpoint')));

        final blocked = await _mcpPost(
          mcpController.mcpEndpointUrl,
          {
            'jsonrpc': '2.0',
            'id': 5,
            'method': 'tools/call',
            'params': {
              'name': 'import_reverse_design_backend_bundle',
              'arguments': {'directoryOrFilePath': repoDir.path},
            },
          },
          headers: {'Mcp-Session-Id': sessionId},
        );
        expect((blocked.json['result'] as Map)['isError'], isTrue);

        // Activer l'interrupteur dédié SANS activer allowMutatingTools
        await mcpController.setAllowReverseAutomationTools(true);
        await mcpController.setConfirmReverseImports(false);
        expect(mcpController.config.allowMutatingTools, isFalse);

        final listAfter = await _mcpPost(
          mcpController.mcpEndpointUrl,
          {'jsonrpc': '2.0', 'id': 6, 'method': 'tools/list'},
          headers: {'Mcp-Session-Id': sessionId},
        );
        final namesAfter =
            (((listAfter.json['result'] as Map)['tools']) as List)
                .cast<Map<String, Object?>>()
                .map((t) => t['name'] as String)
                .toSet();
        expect(namesAfter, contains('import_reverse_design_backend_bundle'));
        expect(namesAfter, contains('import_reverse_spec_bundle'));
        expect(namesAfter, contains('upsert_design_inbound_endpoint'));
        expect(namesAfter, contains('upsert_spec_business_rule'));
        // Les outils UI généraux restent bloqués tant que allowMutatingTools == false
        expect(namesAfter, isNot(contains('rename_workspace_project')));
      },
    );

    test(
      'Reverse Design Backend : validate/preview -> import -> mémorisation chemin -> CRUD auto-sync -> rejeu sans IA',
      () async {
        final backendDir = await _writeSampleBackendDir(repoDir);
        await mcpController.setAllowReverseAutomationTools(true);
        await mcpController.setConfirmReverseImports(false);
        expect(await mcpController.start(), isTrue);

        // 1. Validation & dry-run en lecture seule
        final previewResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 10,
          'method': 'tools/call',
          'params': {
            'name': 'validate_and_preview_reverse_design_backend_bundle',
            'arguments': {'directoryOrFilePath': backendDir.path},
          },
        });
        final previewData =
            (previewResp.json['result'] as Map)['structuredContent']
                as Map<String, Object?>;
        expect(previewData['valid'], isTrue);
        expect((previewData['preview'] as Map)['totalToAdd'], 5);

        // 2. Import effectif -> crée le domaine et mémorise le chemin disque
        final importResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 11,
          'method': 'tools/call',
          'params': {
            'name': 'import_reverse_design_backend_bundle',
            'arguments': {
              'directoryOrFilePath': backendDir.path,
              'newDomainName': 'Commandes',
              'newDomainCode': 'orders',
            },
          },
        });
        final importResult = importResp.json['result'] as Map<String, Object?>;
        expect(importResult['isError'], isFalse);
        final importData =
            importResult['structuredContent'] as Map<String, Object?>;
        final domainId = importData['domainId'] as String;
        expect(specController.domainCatalog.domains, hasLength(1));

        // Vérifier que seul le chemin est stocké dans .local/reverse_import_paths.json (aucune copie JSON)
        final historyFile = File(
          '${workspaceDir.path}${Platform.pathSeparator}.local${Platform.pathSeparator}reverse_import_paths.json',
        );
        expect(historyFile.existsSync(), isTrue);
        expect(
          specController.reverseImportHistory.entriesForDomain(domainId),
          hasLength(1),
        );

        // 3. list_saved_reverse_imports
        final savedResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 12,
          'method': 'tools/call',
          'params': {
            'name': 'list_saved_reverse_imports',
            'arguments': {'kind': 'reverseDesignBackend'},
          },
        });
        final savedData =
            (savedResp.json['result'] as Map)['structuredContent']
                as Map<String, Object?>;
        expect(savedData['count'], 1);

        // 4. CRUD direct : ajout d'un endpoint entrant + VO + contrat + UseCase + Outbound
        //    et vérification de l'auto-sync sur disque !
        final epResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 13,
          'method': 'tools/call',
          'params': {
            'name': 'upsert_design_inbound_endpoint',
            'arguments': {
              'domainIdOrCode': 'orders',
              'endpoint': {
                'group': 'orders',
                'method': 'GET',
                'path': '/api/v1/orders/{orderId:uuid}',
                'title': 'Consulter une commande',
                'operationId': 'getOrder',
                'security': 'bearerAuth',
                'requestSource': 'path:\n  orderId: uuid!\nquery:\nheader:\ncookie:\nbody:\n',
                'responsesSource': '200:\n  id: uuid!\n  reference: OrderRef!\n',
              },
            },
          },
        });
        final epResult = epResp.json['result'] as Map<String, Object?>;
        expect(epResult['isError'], isFalse);
        final epData = epResult['structuredContent'] as Map<String, Object?>;
        expect(epData['syncedDirectories'], [backendDir.path]);

        // Vérifier que le fichier inbound-endpoints.json sur disque contient bien la nouvelle route
        final diskInboundText = File(
          '${backendDir.path}${Platform.pathSeparator}inbound-endpoints.json',
        ).readAsStringSync();
        expect(diskInboundText, contains('/api/v1/orders/{orderId:uuid}'));
        // Et que index.json a préservé openQuestions / evidence d'origine !
        final diskIndexText = File(
          '${backendDir.path}${Platform.pathSeparator}index.json',
        ).readAsStringSync();
        expect(diskIndexText, contains('oq_1'));
        expect(diskIndexText, contains('ev_1'));

        // CRUD Value Object + Contrat + UseCase + Outbound
        final voResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 14,
          'method': 'tools/call',
          'params': {
            'name': 'upsert_design_value_object',
            'arguments': {
              'scope': 'domain',
              'domainIdOrCode': 'orders',
              'valueObject': {
                'technicalName': 'TrackingCode',
                'name': 'Code suivi',
                'kind': 'scalar',
                'primitiveType': 'string',
              },
            },
          },
        });
        expect((voResp.json['result'] as Map)['isError'], isFalse);

        final contractResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 15,
          'method': 'tools/call',
          'params': {
            'name': 'upsert_design_contract_model',
            'arguments': {
              'domainIdOrCode': 'orders',
              'name': 'Order',
              'group': 'models',
              'type': 'model',
              'attributes': [
                {'name': 'trackingCode', 'type': 'valueObject', 'valueObjectId': 'TrackingCode'},
              ],
              'businessRules': [
                {'code': 'RG-ORD-002', 'title': 'Code de suivi alphanumérique'},
              ],
            },
          },
        });
        expect((contractResp.json['result'] as Map)['isError'], isFalse);

        final ucResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 16,
          'method': 'tools/call',
          'params': {
            'name': 'upsert_design_use_case_or_saga',
            'arguments': {
              'domainIdOrCode': 'orders',
              'kind': 'useCase',
              'payload': {
                'code': 'UC-002',
                'name': 'GetOrder',
                'title': 'Consulter une commande',
                'cqrsType': 'query',
              },
            },
          },
        });
        expect((ucResp.json['result'] as Map)['isError'], isFalse);

        final outResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 17,
          'method': 'tools/call',
          'params': {
            'name': 'upsert_design_outbound_mapping',
            'arguments': {
              'domainIdOrCode': 'orders',
              'call': {
                'group': 'shipping',
                'method': 'GET',
                'path': '/v1/shipments/{trackingCode:string}',
                'title': 'Suivre colis',
              },
            },
          },
        });
        expect((outResp.json['result'] as Map)['isError'], isFalse);

        // 5. Rejeu sans IA depuis le dossier disque modifié manuellement
        // Supprimer l'endpoint GET en mémoire puis rejouer depuis disque
        final delResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 18,
          'method': 'tools/call',
          'params': {
            'name': 'upsert_design_inbound_endpoint',
            'arguments': {
              'domainIdOrCode': 'orders',
              'operation': 'delete',
              'signatureOrId': 'GET /api/v1/orders/{orderId}',
              'syncSavedDirectory': false,
            },
          },
        });
        expect((delResp.json['result'] as Map)['isError'], isFalse);
        expect(
          specController.domainCatalog.domains.first.inboundEndpoints!.endpoints,
          hasLength(1),
        );

        final replayResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 19,
          'method': 'tools/call',
          'params': {
            'name': 'replay_reverse_import',
            'arguments': {
              'importIdOrPath': backendDir.path,
              'conflictStrategy': 'smartMerge',
            },
          },
        });
        expect(
          (replayResp.json['result'] as Map)['isError'],
          isFalse,
          reason: jsonEncode(replayResp.json),
        );
        expect(
          specController.domainCatalog.domains.first.inboundEndpoints!.endpoints,
          hasLength(2),
        );
      },
    );

    test(
      'Reverse Spec : import -> modération -> CRUD RG + auto-sync reverse-spec/',
      () async {
        final specDir = await _writeSampleReverseSpecDir(repoDir);
        await mcpController.setAllowReverseAutomationTools(true);
        await mcpController.setConfirmReverseImports(false);
        expect(await mcpController.start(), isTrue);

        // 1. Validation dry-run
        final prevResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 20,
          'method': 'tools/call',
          'params': {
            'name': 'validate_and_preview_reverse_spec_bundle',
            'arguments': {'directoryOrIndexPath': specDir.path},
          },
        });
        final prevData =
            (prevResp.json['result'] as Map)['structuredContent']
                as Map<String, Object?>;
        expect(prevData['valid'], isTrue);
        expect((prevData['boundedContexts'] as List), hasLength(1));

        // 2. Import Reverse Spec
        final impResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 21,
          'method': 'tools/call',
          'params': {
            'name': 'import_reverse_spec_bundle',
            'arguments': {'directoryOrIndexPath': specDir.path},
          },
        });
        final impResult = impResp.json['result'] as Map<String, Object?>;
        expect(impResult['isError'], isFalse);
        expect(specController.project, isNotNull);
        final impStructured =
            impResult['structuredContent'] as Map<String, Object?>;
        expect(impStructured['designDomains'], isNotEmpty);
        expect(impStructured['primaryDesignDomainCode'], isNotNull);
        final firstProjectId = impStructured['projectId'] as String;

        // 2b. Ré-import en fusionnant sur le projet existant sans doublon
        final mergeResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 210,
          'method': 'tools/call',
          'params': {
            'name': 'import_reverse_spec_bundle',
            'arguments': {
              'directoryOrIndexPath': specDir.path,
              'createNewProject': false,
              'targetProjectIdOrName': firstProjectId,
            },
          },
        });
        expect((mergeResp.json['result'] as Map)['isError'], isFalse);
        expect(specController.recentProjects, hasLength(1));

        // 3. Modération : lister puis valider en lot
        final modListResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 22,
          'method': 'tools/call',
          'params': {
            'name': 'list_moderation_queue',
            'arguments': {'target': 'project', 'status': 'pendingReview'},
          },
        });
        final modData =
            (modListResp.json['result'] as Map)['structuredContent']
                as Map<String, Object?>;
        expect(modData['totalPending'] as int, greaterThan(0));

        final approveResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 23,
          'method': 'tools/call',
          'params': {
            'name': 'moderate_reverse_spec_artifacts',
            'arguments': {
              'target': 'project',
              'action': 'approveAllForKinds',
              'kinds': ['businessRule', 'businessObject'],
            },
          },
        });
        expect((approveResp.json['result'] as Map)['isError'], isFalse);

        // 4. CRUD Règle de gestion + auto-sync sur reverse-spec/bounded-contexts/orders.json
        final ruleResp = await _mcpPost(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 24,
          'method': 'tools/call',
          'params': {
            'name': 'upsert_spec_business_rule',
            'arguments': {
              'rule': {
                'code': 'RG-ORD-099',
                'title': 'Une commande confirmée ne peut plus repasser en brouillon',
                'category': 'stateTransition',
              },
            },
          },
        });
        final ruleResult = ruleResp.json['result'] as Map<String, Object?>;
        expect(ruleResult['isError'], isFalse);
        final ruleData =
            ruleResult['structuredContent'] as Map<String, Object?>;
        expect(ruleData['syncedDirectories'], [specDir.path]);

        final diskBcText = File(
          '${specDir.path}${Platform.pathSeparator}bounded-contexts${Platform.pathSeparator}orders.json',
        ).readAsStringSync();
        expect(diskBcText, contains('RG-ORD-099'));
        // Préservation des questions ouvertes d'origine
        expect(diskBcText, contains('oq-spec-1'));
      },
    );

    testWidgets(
      'McpServerView expose l’interrupteur dédié Reverse Spec & Backend et le bouton de consignes multi-IA',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: McpServerView(
                controller: specController,
                mcpController: mcpController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final reverseSwitch = find.byKey(
          const ValueKey('mcp-reverse-automation-switch'),
        );
        expect(reverseSwitch, findsOneWidget);
        expect(mcpController.config.allowReverseAutomationTools, isFalse);

        await tester.ensureVisible(reverseSwitch);
        await tester.tap(reverseSwitch);
        await tester.pumpAndSettle();
        expect(mcpController.config.allowReverseAutomationTools, isTrue);

        final instructionsBtn = find.byKey(
          const ValueKey('mcp-copy-agent-instructions-btn'),
        );
        expect(instructionsBtn, findsOneWidget);
      },
    );

    testWidgets(
      'ReverseEngineeringView et ReverseDesignBackendView exposent le bouton "Prompt IA MCP" ouvrant la boîte de choix prête à coller',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        String? copiedClipboardText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedClipboardText =
                  (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final mcpController = SpecMcpServerController(
          specController: specController,
          persist: false,
          initialConfig: SpecMcpServerConfig(
            port: 0,
            allowReverseAutomationTools: false,
          ),
        );
        addTearDown(() async {
          await mcpController.stop();
          mcpController.dispose();
        });
        var openedMcpSettingsCount = 0;

        // 1. ReverseEngineeringView (Spec > Reverse spec) : MCP par défaut
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ReverseEngineeringView(
                controller: specController,
                mcpController: mcpController,
                onOpenMcpSettings: () => openedMcpSettingsCount++,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('reverse-engineering-mcp-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-mcp-status-banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-mcp-start-server-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-mcp-enable-automation-btn')),
          findsOneWidget,
        );

        // Activation en 1 clic de l'automatisation Reverse + lien Configurer MCP
        await tester.tap(
          find.byKey(const ValueKey('reverse-mcp-enable-automation-btn')),
        );
        await tester.pumpAndSettle();
        expect(mcpController.config.allowReverseAutomationTools, isTrue);

        await tester.tap(
          find.byKey(const ValueKey('reverse-mcp-open-settings-btn')),
        );
        await tester.pumpAndSettle();
        expect(openedMcpSettingsCount, 1);

        // Déplier le périmètre pliable et vérifier la synchronisation dans le prompt MCP
        await tester.tap(
          find.byKey(const ValueKey('reverse-engineering-mcp-scope-tile')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('reverse-engineering-output-directory')),
          'docs/custom-reverse-spec',
        );
        await tester.enterText(
          find.byKey(const ValueKey('reverse-engineering-included-paths')),
          'services/orders',
        );
        await tester.pumpAndSettle();

        // Scénarios directement intégrés dans la page (sans popup)
        expect(
          find.byKey(const ValueKey('reverse-mcp-prompt-item-full_e2e')),
          findsOneWidget,
        );
        final chainedItem = find.byKey(
          const ValueKey('reverse-mcp-prompt-item-chained_spec_and_backend'),
        );
        await tester.ensureVisible(chainedItem);
        await tester.tap(chainedItem);
        await tester.pumpAndSettle();
        final copyMcpBtn = find.byKey(
          const ValueKey('reverse-mcp-prompt-copy-btn'),
        );
        await tester.ensureVisible(copyMcpBtn);
        await tester.tap(copyMcpBtn);
        await tester.pumpAndSettle();
        expect(copiedClipboardText, contains('prepare_reverse_spec_audit'));
        expect(
          copiedClipboardText,
          contains('prepare_reverse_design_backend_audit'),
        );
        expect(copiedClipboardText, contains('docs/custom-reverse-spec'));
        expect(copiedClipboardText, contains('services/orders'));
        expect(copiedClipboardText, contains('targetDomainIdOrCode'));
        expect(copiedClipboardText, contains('allFeatures: true'));
        expect(copiedClipboardText, contains('createNewProject: false'));
        expect(copiedClipboardText, contains(r'build\ndist'));
        expect(copiedClipboardText, contains('Pause de validation'));

        // Basculer le switch de pause humaine
        final pauseSwitch = find.byKey(
          const ValueKey('reverse-mcp-pause-switch'),
        );
        await tester.ensureVisible(pauseSwitch);
        await tester.tap(pauseSwitch);
        await tester.pumpAndSettle();
        await tester.ensureVisible(copyMcpBtn);
        await tester.tap(copyMcpBtn);
        await tester.pumpAndSettle();
        expect(copiedClipboardText, isNot(contains('Pause de validation')));

        final dryRunItem = find.byKey(
          const ValueKey('reverse-mcp-prompt-item-dry_run'),
        );
        await tester.ensureVisible(dryRunItem);
        await tester.tap(dryRunItem);
        await tester.pumpAndSettle();
        await tester.ensureVisible(copyMcpBtn);
        await tester.tap(copyMcpBtn);
        await tester.pumpAndSettle();
        expect(
          copiedClipboardText,
          contains('validate_and_preview_reverse_spec_bundle'),
        );

        // Bascule vers le mode manuel (conserve le stepper et le bouton dialogue MCP)
        await tester.tap(
          find.byKey(const ValueKey('reverse-engineering-mode-manual')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reverse-engineering-wizard-stepper')),
          findsOneWidget,
        );
        final specMcpDialogBtn = find.byKey(
          const ValueKey('reverse-engineering-mcp-prompts'),
        );
        await tester.ensureVisible(specMcpDialogBtn);
        await tester.tap(specMcpDialogBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reverse-mcp-prompts-dialog')),
          findsOneWidget,
        );
        await tester.tap(find.text('Fermer'));
        await tester.pumpAndSettle();

        // 2. ReverseDesignBackendView (Design > Reverse API Backend) : MCP par défaut
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ReverseDesignBackendView(
                controller: specController,
                mcpController: mcpController,
                onOpenMcpSettings: () => openedMcpSettingsCount++,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('reverse-design-backend-mcp-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-mcp-status-banner')),
          findsOneWidget,
        );

        // Déplier le périmètre et vérifier la propagation de reverseSpecDirectory
        await tester.tap(
          find.byKey(const ValueKey('reverse-design-backend-mcp-scope-tile')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('reverse-design-backend-reverse-spec-dir')),
          'docs/my-reverse-spec',
        );
        await tester.pumpAndSettle();

        final backendCopyBtn = find.byKey(
          const ValueKey('reverse-mcp-prompt-copy-btn'),
        );
        await tester.ensureVisible(backendCopyBtn);
        await tester.tap(backendCopyBtn);
        await tester.pumpAndSettle();
        expect(
          copiedClipboardText,
          contains('prepare_reverse_design_backend_audit'),
        );
        expect(copiedClipboardText, contains('docs/my-reverse-spec'));

        // Bascule vers le mode manuel puis retour au mode MCP
        await tester.tap(
          find.byKey(const ValueKey('reverse-design-backend-mode-manual')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reverse-design-backend-stepper')),
          findsOneWidget,
        );
        final returnToMcpBtn = find.byKey(
          const ValueKey('reverse-design-backend-return-to-mcp'),
        );
        await tester.ensureVisible(returnToMcpBtn);
        await tester.tap(returnToMcpBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reverse-design-backend-mcp-view')),
          findsOneWidget,
        );
      },
    );
  });
}
