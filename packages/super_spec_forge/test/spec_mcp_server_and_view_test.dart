import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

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

Future<({int statusCode, HttpHeaders headers, String body})> _httpPostJson(
  String url,
  Object payload, {
  Map<String, String> headers = const <String, String>{},
}) async {
  final client = HttpClient();
  try {
    final request = await client.postUrl(Uri.parse(url));
    request.headers.contentType = ContentType.json;
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/json, text/event-stream',
    );
    for (final entry in headers.entries) {
      request.headers.set(entry.key, entry.value);
    }
    request.write(jsonEncode(payload));
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    return (
      statusCode: response.statusCode,
      headers: response.headers,
      body: body,
    );
  } finally {
    client.close(force: true);
  }
}

Future<({int statusCode, String body})> _httpGet(
  String url, {
  Map<String, String> headers = const <String, String>{},
}) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    for (final entry in headers.entries) {
      request.headers.set(entry.key, entry.value);
    }
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    return (statusCode: response.statusCode, body: body);
  } finally {
    client.close(force: true);
  }
}

Future<({Directory tempDir, SpecForgeController controller})>
_createSeededController() async {
  final tempDir = await Directory.systemTemp.createTemp('spec_forge_mcp_test_');
  final store = SpecProjectStore(tempDir);
  final controller = SpecForgeController(
    store: store,
    aiService: _NoopAiService(),
  );
  await controller.initialize(restoreLastProject: false);
  await controller.createProjectFromIdea(
    name: 'Référentiel Client',
    idea: 'Gestion centralisée des profils clients et partenaires.',
  );
  final project = controller.project!;
  final updated = project.copyWith(
    cahierDesCharges: project.cahierDesCharges.copyWith(
      functionalRequirements: <FunctionalRequirement>[
        FunctionalRequirement(
          id: 'exf_1',
          code: 'EXF-001',
          title: 'Création profil client',
          description: 'Permet de créer un profil client particulier.',
          priority: RequirementPriority.must,
        ),
      ],
    ),
  );
  await controller.updateProject(updated, recordUndo: false);
  await controller.updateDomainCatalog(
    DomainCatalog(
      domains: <FunctionalDomain>[
        const FunctionalDomain(
          id: 'dom_rcu',
          domainCode: 'rcu',
          name: 'Référentiel client',
        ),
      ],
      microservices: <Microservice>[
        const Microservice(
          id: 'svc_rcu',
          domainId: 'dom_rcu',
          serviceCode: 'api-rest-rcu-v2',
          name: 'API REST RCU v2',
          kind: DomainSystemKind.microservice,
        ),
      ],
    ),
  );
  return (tempDir: tempDir, controller: controller);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SpecMcpServerController — Protocole MCP & sécurité', () {
    late Directory tempDir;
    late SpecForgeController specController;
    late SpecMcpServerController mcpController;
    HttpOverrides? previousHttpOverrides;

    setUp(() async {
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final seeded = await _createSeededController();
      tempDir = seeded.tempDir;
      specController = seeded.controller;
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
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
      HttpOverrides.global = previousHttpOverrides;
    });

    test(
      'expose /health, initialize, tools/list et tools/call en Streamable HTTP',
      () async {
        expect(await mcpController.start(), isTrue);
        expect(mcpController.isRunning, isTrue);
        expect(mcpController.activePort, greaterThan(0));

        // 1. Health check
        final health = await _httpGet(mcpController.healthEndpointUrl);
        expect(health.statusCode, HttpStatus.ok);
        final healthJson = jsonDecode(health.body) as Map<String, Object?>;
        expect(healthJson['ok'], isTrue);
        expect(healthJson['server'], SpecMcpServerController.serverName);

        // 2. initialize
        final initResp = await _httpPostJson(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': {
            'protocolVersion': '2025-03-26',
            'clientInfo': {'name': 'copilot-test', 'version': '1.2.3'},
            'capabilities': <String, Object?>{},
          },
        });
        expect(initResp.statusCode, HttpStatus.ok);
        final sessionId = initResp.headers.value('mcp-session-id');
        expect(sessionId, isNotNull);
        expect(sessionId, isNotEmpty);

        final initJson = jsonDecode(initResp.body) as Map<String, Object?>;
        final initResult = initJson['result'] as Map<String, Object?>;
        expect(initResult['protocolVersion'], '2025-03-26');
        expect(
          (initResult['serverInfo'] as Map<String, Object?>)['name'],
          'super-spec-forge',
        );
        expect(mcpController.activeSessions.length, 1);
        expect(
          mcpController.activeSessions.first.displayLabel,
          'copilot-test 1.2.3',
        );

        // 3. notifications/initialized -> 202 Accepted
        final notifResp = await _httpPostJson(
          mcpController.mcpEndpointUrl,
          {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
          headers: {'Mcp-Session-Id': sessionId!},
        );
        expect(notifResp.statusCode, HttpStatus.accepted);

        // 4. tools/list (mode lecture seule par défaut)
        final listResp = await _httpPostJson(
          mcpController.mcpEndpointUrl,
          {'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'},
          headers: {'Mcp-Session-Id': sessionId},
        );
        expect(listResp.statusCode, HttpStatus.ok);
        final listJson = jsonDecode(listResp.body) as Map<String, Object?>;
        final tools =
            ((listJson['result'] as Map<String, Object?>)['tools'] as List)
                .cast<Map<String, Object?>>();
        final toolNames = tools.map((t) => t['name'] as String).toSet();
        expect(toolNames, contains('list_workspace_projects'));
        expect(toolNames, contains('get_requirements_summary'));
        expect(toolNames, contains('list_domain_systems_and_capabilities'));
        // En mode lecture seule, les outils d'écriture/UI sont masqués.
        expect(toolNames, isNot(contains('rename_workspace_project')));
        expect(toolNames, isNot(contains('focus_stage_or_object')));

        // 5. tools/call sur get_requirements_summary
        final reqCall = await _httpPostJson(
          mcpController.mcpEndpointUrl,
          {
            'jsonrpc': '2.0',
            'id': 3,
            'method': 'tools/call',
            'params': {
              'name': 'get_requirements_summary',
              'arguments': <String, Object?>{},
            },
          },
          headers: {'Mcp-Session-Id': sessionId},
        );
        expect(reqCall.statusCode, HttpStatus.ok);
        final reqJson = jsonDecode(reqCall.body) as Map<String, Object?>;
        final reqResult = reqJson['result'] as Map<String, Object?>;
        expect(reqResult['isError'], isFalse);
        final structured =
            reqResult['structuredContent'] as Map<String, Object?>;
        expect(structured['functionalRequirementCount'], 1);

        // 6. tools/call sur list_domain_systems_and_capabilities
        final sysCall = await _httpPostJson(
          mcpController.mcpEndpointUrl,
          {
            'jsonrpc': '2.0',
            'id': 4,
            'method': 'tools/call',
            'params': {
              'name': 'list_domain_systems_and_capabilities',
              'arguments': <String, Object?>{},
            },
          },
          headers: {'Mcp-Session-Id': sessionId},
        );
        expect(sysCall.statusCode, HttpStatus.ok);
        final sysJson = jsonDecode(sysCall.body) as Map<String, Object?>;
        final sysStructured =
            (sysJson['result'] as Map<String, Object?>)['structuredContent']
                as Map<String, Object?>;
        expect(sysStructured['systemCount'], 1);

        // Journal alimenté
        expect(mcpController.totalToolCallsCount, 2);
        expect(
          mcpController.callLog.any(
            (e) => e.toolName == 'get_requirements_summary' && !e.isError,
          ),
          isTrue,
        );
      },
    );

    test(
      'applique le mode lecture seule, la désactivation par outil, le Bearer token et la protection Origin',
      () async {
        expect(await mcpController.start(), isTrue);

        // Appel d'un outil mutateur bloqué en lecture seule
        final blockedCall = await _httpPostJson(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 10,
          'method': 'tools/call',
          'params': {
            'name': 'rename_workspace_project',
            'arguments': {'newName': 'Nouveau Nom'},
          },
        });
        expect(blockedCall.statusCode, HttpStatus.ok);
        final blockedResult =
            (jsonDecode(blockedCall.body) as Map<String, Object?>)['result']
                as Map<String, Object?>;
        expect(blockedResult['isError'], isTrue);
        expect(specController.project!.name, 'Référentiel Client');

        // Autorisation des outils d'écriture -> la mutation fonctionne
        await mcpController.setAllowMutatingTools(true);
        final allowedCall = await _httpPostJson(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 11,
          'method': 'tools/call',
          'params': {
            'name': 'rename_workspace_project',
            'arguments': {'newName': 'Référentiel Client V2'},
          },
        });
        final allowedResult =
            (jsonDecode(allowedCall.body) as Map<String, Object?>)['result']
                as Map<String, Object?>;
        expect(allowedResult['isError'], isFalse);
        expect(specController.project!.name, 'Référentiel Client V2');

        // Désactivation individuelle d'un outil
        await mcpController.setToolEnabled('get_requirements_summary', false);
        final disabledCall = await _httpPostJson(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 12,
          'method': 'tools/call',
          'params': {
            'name': 'get_requirements_summary',
            'arguments': <String, Object?>{},
          },
        });
        final disabledResult =
            (jsonDecode(disabledCall.body) as Map<String, Object?>)['result']
                as Map<String, Object?>;
        expect(disabledResult['isError'], isTrue);

        // Protection DNS rebinding via Origin externe -> 403
        final evilOriginResp = await _httpPostJson(
          mcpController.mcpEndpointUrl,
          {'jsonrpc': '2.0', 'id': 13, 'method': 'ping'},
          headers: {'Origin': 'https://evil.example.com'},
        );
        expect(evilOriginResp.statusCode, HttpStatus.forbidden);

        // Authentification Bearer requise -> 401 sans token, 200 avec token
        await mcpController.setRequireAuth(true);
        final token = mcpController.config.authToken;
        expect(token, isNotEmpty);

        final unauth = await _httpPostJson(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 14,
          'method': 'ping',
        });
        expect(unauth.statusCode, HttpStatus.unauthorized);

        final authOk = await _httpPostJson(
          mcpController.mcpEndpointUrl,
          {'jsonrpc': '2.0', 'id': 15, 'method': 'ping'},
          headers: {'Authorization': 'Bearer $token'},
        );
        expect(authOk.statusCode, HttpStatus.ok);

        // Les extraits clients incluent le header Authorization quand actif
        expect(
          mcpController.buildClientConfigSnippet(
            SpecMcpClientSnippetKind.vsCode,
          ),
          contains('Bearer $token'),
        );
        expect(
          mcpController.buildClientConfigSnippet(
            SpecMcpClientSnippetKind.claudeCode,
          ),
          contains('claude mcp add --transport http specforge'),
        );
        final openCodeSnippet = jsonDecode(
          mcpController.buildClientConfigSnippet(
            SpecMcpClientSnippetKind.openCode,
          ),
        ) as Map<String, Object?>;
        final openCodeServer =
            ((openCodeSnippet['mcp'] as Map<String, Object?>)['servers']
                    as Map<String, Object?>)['specforge']
                as Map<String, Object?>;
        expect(openCodeServer['type'], 'remote');
        expect(openCodeServer['url'], mcpController.mcpEndpointUrl);
        expect(openCodeServer['oauth'], isFalse);
        expect(
          (openCodeServer['headers'] as Map<String, Object?>)['Authorization'],
          'Bearer $token',
        );
      },
    );

    test('supporte le transport SSE hérité (/sse + /message)', () async {
      expect(await mcpController.start(), isTrue);

      final sseClient = HttpClient();
      try {
        final sseReq = await sseClient.getUrl(
          Uri.parse(mcpController.sseEndpointUrl),
        );
        final sseResp = await sseReq.close();
        expect(sseResp.statusCode, HttpStatus.ok);

        final lines = utf8.decoder
            .bind(sseResp)
            .transform(const LineSplitter())
            .asBroadcastStream();

        final endpointCompleter = Completer<String>();
        final messageCompleter = Completer<Map<String, Object?>>();

        final sub = lines.listen((line) {
          if (line.startsWith('data: /message?') &&
              !endpointCompleter.isCompleted) {
            endpointCompleter.complete(line.substring('data: '.length).trim());
          } else if (line.startsWith('data: {') &&
              !messageCompleter.isCompleted) {
            messageCompleter.complete(
              jsonDecode(line.substring('data: '.length))
                  as Map<String, Object?>,
            );
          }
        });

        final endpointPath = await endpointCompleter.future.timeout(
          const Duration(seconds: 5),
        );
        expect(endpointPath, startsWith('/message?sessionId='));

        final postResp = await _httpPostJson(
          'http://127.0.0.1:${mcpController.activePort}$endpointPath',
          {'jsonrpc': '2.0', 'id': 99, 'method': 'ping'},
        );
        expect(postResp.statusCode, HttpStatus.accepted);

        final sseMessage = await messageCompleter.future.timeout(
          const Duration(seconds: 5),
        );
        expect(sseMessage['id'], 99);
        expect(sseMessage['result'], isA<Map<String, Object?>>());

        await sub.cancel();
      } finally {
        sseClient.close(force: true);
      }
    });

    test(
      'expose get_interactive_plan_graph en MCP (lecture seule) et retourne l’état live, les filtres résolus, le graphe et les profils',
      () async {
        // Enrichit le catalogue avec 2 domaines, capabilities, BC, relation DDD et un profil par défaut
        final defaultProfile = PlanViewProfile(
          id: 'plan_prof_default',
          name: 'Vue Core RCU',
          description: 'Profil par défaut du Plan',
          groupingMode: PlanGroupingMode.byCapability,
          zoomDepth: PlanZoomDepth.l2BoundedContexts,
          filters: const ArchitecturePlanFilter(
            domainIds: <String>{'dom_rcu'},
            strategicTypes: <CapabilityStrategicType>{
              CapabilityStrategicType.core,
            },
          ),
          isDefault: true,
        );
        await specController.updateDomainCatalog(
          DomainCatalog(
            domains: const <FunctionalDomain>[
              FunctionalDomain(
                id: 'dom_rcu',
                domainCode: 'rcu',
                name: 'Référentiel client',
              ),
              FunctionalDomain(
                id: 'dom_fin',
                domainCode: 'finance',
                name: 'Finance',
              ),
            ],
            enterpriseCapabilities: <EnterpriseCapability>[
              EnterpriseCapability(
                id: 'cap_rcu',
                code: 'client-profile',
                name: 'Gestion profils clients',
                strategicType: CapabilityStrategicType.core,
                ownerTeam: 'Squad RCU',
                linkedDomainIds: <String>['dom_rcu'],
                linkedBoundedContextIds: <String>['bc_rcu'],
              ),
              EnterpriseCapability(
                id: 'cap_fin',
                code: 'invoicing',
                name: 'Facturation',
                strategicType: CapabilityStrategicType.supporting,
                ownerTeam: 'Squad Finance',
                linkedDomainIds: <String>['dom_fin'],
                linkedBoundedContextIds: <String>['bc_fin'],
              ),
            ],
            boundedContexts: <BoundedContext>[
              BoundedContext(
                id: 'bc_rcu',
                domainId: 'dom_rcu',
                code: 'rcu-profiles',
                name: 'Profils Clients',
                strategicType: CapabilityStrategicType.core,
                ownerTeam: 'Squad RCU',
                systemIds: const <String>['svc_rcu'],
                capabilityIds: const <String>['cap_rcu'],
              ),
              BoundedContext(
                id: 'bc_fin',
                domainId: 'dom_fin',
                code: 'billing',
                name: 'Facturation',
                strategicType: CapabilityStrategicType.supporting,
                ownerTeam: 'Squad Finance',
                systemIds: const <String>['svc_fin'],
                capabilityIds: const <String>['cap_fin'],
              ),
            ],
            microservices: const <Microservice>[
              Microservice(
                id: 'svc_rcu',
                domainId: 'dom_rcu',
                serviceCode: 'rcu-api',
                name: 'RCU API',
                kind: DomainSystemKind.microservice,
              ),
              Microservice(
                id: 'svc_fin',
                domainId: 'dom_fin',
                serviceCode: 'fin-api',
                name: 'Billing API',
                kind: DomainSystemKind.microservice,
              ),
            ],
            contextMapRelations: <ContextMapRelation>[
              ContextMapRelation(
                id: 'rel_rcu_fin',
                upstreamContextId: 'bc_rcu',
                downstreamContextId: 'bc_fin',
                relationType: DddRelationType.ohsPublishedLanguage,
                dependencyMode: ContextDependencyMode.asyncEvent,
                criticality: ContextDependencyCriticality.high,
              ),
            ],
            planViewProfiles: <PlanViewProfile>[defaultProfile],
          ),
        );

        expect(await mcpController.start(), isTrue);

        // 1. Vérifie que get_interactive_plan_graph est exposé en mode lecture seule dans tools/list
        final listResp = await _httpPostJson(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 10,
          'method': 'tools/list',
        });
        expect(listResp.statusCode, HttpStatus.ok);
        final tools =
            ((jsonDecode(listResp.body) as Map<String, Object?>)['result']
                    as Map<String, Object?>)['tools']
                as List<Object?>;
        final planTool = tools
            .cast<Map<String, Object?>>()
            .where((t) => t['name'] == 'get_interactive_plan_graph')
            .firstOrNull;
        expect(planTool, isNotNull);
        expect(
          (planTool!['annotations'] as Map<String, Object?>)['readOnlyHint'],
          isTrue,
        );

        // 2. Avant ouverture du Plan : repli automatique sur le profil par défaut
        final defaultCallResp = await _httpPostJson(
          mcpController.mcpEndpointUrl,
          {
            'jsonrpc': '2.0',
            'id': 11,
            'method': 'tools/call',
            'params': <String, Object?>{
              'name': 'get_interactive_plan_graph',
              'arguments': const <String, Object?>{},
            },
          },
        );
        expect(defaultCallResp.statusCode, HttpStatus.ok);
        final defaultResult =
            ((jsonDecode(defaultCallResp.body)
                        as Map<String, Object?>)['result']
                    as Map<String, Object?>)['structuredContent']
                as Map<String, Object?>;
        expect(defaultResult['source'], 'default_profile');
        final defaultView =
            defaultResult['viewState'] as Map<String, Object?>;
        expect(defaultView['zoomDepth'], 'L2');
        expect(
          (defaultView['activeProfile'] as Map<String, Object?>)['name'],
          'Vue Core RCU',
        );
        final defaultFilters =
            (defaultResult['filters'] as Map<String, Object?>)['resolved']
                as Map<String, Object?>;
        expect(
          (defaultFilters['domains'] as List<Object?>).single,
          containsPair('name', 'Référentiel client'),
        );
        expect(defaultFilters['strategicTypes'], ['core']);

        // 3. Simule une vue Plan interactif ouverte en direct avec filtres multi-sélection & L3
        specController.updateArchitecturePlanSnapshot(
          const ArchitecturePlanViewSnapshot(
            isLive: true,
            groupingMode: PlanGroupingMode.byDomain,
            zoomDepth: PlanZoomDepth.l3Applications,
            filters: ArchitecturePlanFilter(
              domainIds: <String>{'dom_rcu', 'dom_fin'},
              systemKinds: <DomainSystemKind>{DomainSystemKind.microservice},
            ),
            showEdges: true,
            activeProfileId: 'plan_prof_default',
            activeProfileName: 'Vue Core RCU',
            isProfileDirty: true,
          ),
        );

        final liveCallResp = await _httpPostJson(mcpController.mcpEndpointUrl, {
          'jsonrpc': '2.0',
          'id': 12,
          'method': 'tools/call',
          'params': <String, Object?>{
            'name': 'get_interactive_plan_graph',
            'arguments': const <String, Object?>{},
          },
        });
        expect(liveCallResp.statusCode, HttpStatus.ok);
        final liveResult =
            ((jsonDecode(liveCallResp.body) as Map<String, Object?>)['result']
                    as Map<String, Object?>)['structuredContent']
                as Map<String, Object?>;
        expect(liveResult['source'], 'live_view');
        final liveView = liveResult['viewState'] as Map<String, Object?>;
        expect(liveView['groupingMode'], 'byDomain');
        expect(liveView['zoomDepth'], 'L3');
        expect(
          (liveView['activeProfile'] as Map<String, Object?>)['isDirty'],
          isTrue,
        );
        final liveEdges = liveResult['edges'] as List<Object?>;
        expect(liveEdges, isNotEmpty);
        expect(
          liveEdges.cast<Map<String, Object?>>().any(
            (e) => e['kind'] == 'dddRelation',
          ),
          isTrue,
        );
        expect(
          (liveResult['savedProfiles'] as List<Object?>),
          hasLength(1),
        );

        // 4. Surcharge par nom de profil inexistant -> erreur explicite avec profils disponibles
        final badProfileResp = await _httpPostJson(
          mcpController.mcpEndpointUrl,
          {
            'jsonrpc': '2.0',
            'id': 13,
            'method': 'tools/call',
            'params': <String, Object?>{
              'name': 'get_interactive_plan_graph',
              'arguments': const <String, Object?>{
                'profileIdOrName': 'Inconnu',
              },
            },
          },
        );
        final badRpcResult =
            (jsonDecode(badProfileResp.body) as Map<String, Object?>)['result']
                as Map<String, Object?>;
        expect(badRpcResult['isError'], isTrue);

        // 5. Tous les regroupements du Plan sont proposés aux clients MCP
        final planProps =
            (planTool['inputSchema'] as Map<String, Object?>)['properties']
                as Map<String, Object?>;
        expect(
          (planProps['groupingMode'] as Map<String, Object?>)['enum'],
          [for (final mode in PlanGroupingMode.values) mode.name],
        );

        // 6. Les regroupements par applications s'ouvrent en L3 et signalent
        // une application partagée entre deux capabilities
        final catalog = specController.domainCatalog;
        await specController.updateDomainCatalog(
          catalog.copyWith(
            boundedContexts: <BoundedContext>[
              for (final bc in catalog.boundedContexts)
                bc.id == 'bc_fin'
                    ? bc.copyWith(systemIds: <String>['svc_fin', 'svc_rcu'])
                    : bc,
            ],
          ),
        );
        specController.updateArchitecturePlanSnapshot(
          const ArchitecturePlanViewSnapshot(isLive: true),
        );
        Future<Map<String, Object?>> readPlan(
          Map<String, Object?> arguments,
        ) async {
          final resp = await _httpPostJson(mcpController.mcpEndpointUrl, {
            'jsonrpc': '2.0',
            'id': 14,
            'method': 'tools/call',
            'params': <String, Object?>{
              'name': 'get_interactive_plan_graph',
              'arguments': arguments,
            },
          });
          return ((jsonDecode(resp.body) as Map<String, Object?>)['result']
                  as Map<String, Object?>)['structuredContent']
              as Map<String, Object?>;
        }

        List<Map<String, Object?>> rcuApps(Map<String, Object?> result) {
          final found = <Map<String, Object?>>[];
          void visit(Map<String, Object?> node) {
            if (node['kind'] == 'application' && node['title'] == 'RCU API') {
              found.add(node);
            }
            for (final child in node['children'] as List<Object?>? ?? const []) {
              visit(child as Map<String, Object?>);
            }
          }

          visit(result['hierarchy'] as Map<String, Object?>);
          return found;
        }

        final byCaps = await readPlan({'groupingMode': 'byCapabilityApps'});
        expect((byCaps['viewState'] as Map)['zoomDepth'], 'L3');
        final copies = rcuApps(byCaps);
        expect(copies, hasLength(2));
        expect(copies.map((n) => n['canonicalKey']).toSet(), hasLength(1));
        expect(copies.first['canonicalKey'], isNotNull);
        expect(copies.map((n) => n['occurrencesCount']), everyElement(2));

        final byApps = await readPlan({'groupingMode': 'byApplication'});
        expect((byApps['viewState'] as Map)['zoomDepth'], 'L3');
        final unique = rcuApps(byApps);
        expect(unique, hasLength(1));
        expect(unique.single.containsKey('occurrencesCount'), isFalse);

        // Un palier demandé explicitement reste prioritaire
        final forced = await readPlan({
          'groupingMode': 'byCapabilityApps',
          'zoomDepth': 'L1',
        });
        expect((forced['viewState'] as Map)['zoomDepth'], 'L1');
      },
    );
  });

  group('SpecForgeShell & McpServerView — Intégration UI', () {
    late Directory tempDir;
    late SpecForgeController seededController;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final seeded = await _createSeededController();
      tempDir = seeded.tempDir;
      seededController = seeded.controller;
    });

    tearDown(() async {
      seededController.dispose();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets(
      'affiche le lien MCP au-dessus de Git, ouvre la page MCP et permet de démarrer/tester un outil',
      (tester) async {
        final mcpController = SpecMcpServerController(
          specController: seededController,
          initialConfig: SpecMcpServerConfig(port: 0),
          persist: false,
        );
        addTearDown(() async {
          await mcpController.stop();
          mcpController.dispose();
        });

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          SuperSpecForgeApp(
            menuModeController: classicMenu(),
            controller: seededController,
            mcpServerController: mcpController,
            restoreLastProject: false,
            persistThemeSettings: false,
            persistUiScale: false,
            persistPrism: false,
            persistPageVisibility: false,
            persistGeminiApiKey: false,
            persistAiProviderSettings: false,
            persistClaudeApiKey: false,
            persistOpenAiApiKey: false,
            persistMcpSettings: false,
          ),
        );
        await tester.pumpAndSettle();

        // Vérifie que le bouton MCP existe et est placé au-dessus de Git.
        final mcpRailBtn = find.byKey(const ValueKey('spec-forge-rail-mcp-btn'));
        final gitRailBtn = find.byKey(const ValueKey('spec-forge-rail-git-btn'));
        expect(mcpRailBtn, findsOneWidget);
        expect(gitRailBtn, findsOneWidget);
        expect(
          tester.getTopLeft(mcpRailBtn).dy,
          lessThan(tester.getTopLeft(gitRailBtn).dy),
        );

        // Clique sur le lien MCP du rail
        await tester.tap(mcpRailBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-mcp-view')),
          findsOneWidget,
        );
        expect(find.text('Serveur MCP · Accès Outils IA'), findsOneWidget);

        // Sélection du snippet OpenCode
        final openCodeChip = find.byKey(const ValueKey('mcp-snippet-openCode'));
        expect(openCodeChip, findsOneWidget);
        await tester.ensureVisible(openCodeChip);
        await tester.tap(openCodeChip);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('"type": "remote"'),
          findsOneWidget,
        );

        // Démarrage du serveur via le bouton principal
        await tester.tap(
          find.byKey(const ValueKey('mcp-toggle-server-btn')),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
        expect(mcpController.isRunning, isTrue);
        expect(find.text('Arrêter le serveur'), findsOneWidget);

        // Test d'un outil IA directement depuis le catalogue MCP
        await tester.enterText(
          find.byKey(const ValueKey('mcp-tools-search-field')),
          'get_requirements_summary',
        );
        await tester.pumpAndSettle();

        final testToolBtn = find.byKey(
          const ValueKey('mcp-test-tool-get_requirements_summary'),
        );
        expect(testToolBtn, findsOneWidget);
        await tester.tap(testToolBtn);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('mcp-playground-run-btn')),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('mcp-playground-result')),
          findsOneWidget,
        );
        expect(find.textContaining('EXF-001'), findsOneWidget);

        // Arrêt propre avant démontage
        await tester.tap(find.text('Fermer'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('mcp-toggle-server-btn')),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
        expect(mcpController.isRunning, isFalse);
      },
    );
  });
}
