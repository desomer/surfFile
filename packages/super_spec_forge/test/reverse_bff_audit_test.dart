/// Tests du mode BFF du Reverse Design — API Backend : consignes, scénario MCP
/// et import d'un audit conforme.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

const _orders = Microservice(
  id: 'svc_orders',
  domainId: 'dom_shop',
  serviceCode: 'orders-api',
  name: 'Orders API',
  kind: DomainSystemKind.microservice,
);
const _bff = Microservice(
  id: 'svc_bff',
  domainId: 'dom_shop',
  serviceCode: 'portail-bff',
  name: 'Portail BFF',
  kind: DomainSystemKind.bff,
);

DomainCatalog _catalog({bool withBff = false}) => DomainCatalog(
  domains: [
    FunctionalDomain(id: 'dom_shop', domainCode: 'boutique', name: 'Boutique'),
  ],
  microservices: [_orders, if (withBff) _bff],
);

/// Audit BFF minimal suivant à la lettre [reverseBffAuditGuide].
Map<String, Object?> _bffFiles() => {
  'index.json': {
    'format': 'super_spec_forge.reverse_design_backend.index',
    'schemaVersion': '1.0',
    'audit': {'repository': 'portail', 'status': 'complete'},
    'services': [
      {'serviceCode': 'portail-bff', 'name': 'Portail BFF', 'kind': 'bff'},
    ],
  },
  'value-objects.json': {
    'format': 'super_spec_forge.reverse_design_backend.value_objects',
    'schemaVersion': '1.0',
    'valueObjects': <Object?>[],
  },
  'models-contracts.json': {
    'format': 'super_spec_forge.reverse_design_backend.models_contracts',
    'schemaVersion': '1.0',
    'contracts': [
      {
        'group': 'dto',
        'contractType': 'xresponsedto',
        'technicalName': 'HomeViewModel',
        'title': 'Accueil',
        'version': '1.0.0',
        'attributes': [
          {'name': 'orderCount', 'type': 'int', 'description': 'Commandes'},
        ],
      },
    ],
  },
  'outbound-mapping.json': {
    'format': 'super_spec_forge.reverse_design_backend.outbound_mapping',
    'schemaVersion': '1.0',
    'calls': [
      {
        'group': 'orders',
        'method': 'GET',
        'path': '/orders',
        'title': 'Lister les commandes',
        'targetService': 'orders-api',
        'outboundPortName': 'OrdersPort',
        'outboundPortMethod': 'list',
        'responseDomainModel': 'HomeViewModel',
        'linkedUseCaseCodes': ['UC-001'],
        'requestSource': 'header:\n  Authorization: string!\n',
        'responsesSource': '200:\n  total: int!\n  items[]:\n    id: uuid!\n',
        'requestMappings': [
          {
            'sourceKind': 'context',
            'sourcePath': 'accessToken',
            'targetPath': 'header.Authorization',
            'transformKind': 'direct',
          },
        ],
        'responseMappings': [
          {
            'sourceKind': 'domainField',
            'sourcePath': '200.total',
            'targetPath': 'orderCount',
            'transformKind': 'rename',
          },
        ],
        'resilience': {'authScheme': 'bearerAuth', 'timeoutMs': 0},
        'assessment': 'observed',
      },
    ],
  },
  'usecases-orchestration.json': {
    'format': 'super_spec_forge.reverse_design_backend.usecases_orchestration',
    'schemaVersion': '1.0',
    'cartography': <Object?>[],
    'useCases': [
      {
        'code': 'UC-001',
        'name': 'GetHome',
        'title': 'Préparer l’accueil',
        'version': '1.0.0',
        'cqrsType': 'query',
        'targetAggregate': '',
        'outboundPorts': ['OrdersPort'],
        'detailedProcess': ['1. En parallèle : OrdersPort.list().'],
        'usedObjects': [
          {
            'object': 'HomeViewModel',
            'access': ['output'],
          },
        ],
        'assessment': 'observed',
      },
    ],
    'sagas': <Object?>[],
  },
  'inbound-endpoints.json': {
    'format': 'super_spec_forge.reverse_design_backend.inbound_endpoints',
    'schemaVersion': '1.0',
    'endpoints': [
      {
        'group': 'home',
        'method': 'GET',
        'path': '/bff/home',
        'title': 'Accueil',
        'version': '1.0.0',
        'security': 'bearerAuth',
        'linkedUseCaseCodes': ['UC-001'],
        'requestSource': 'cookie:\n  session: string!\n',
        'responsesSource': '200: HomeViewModel!\n',
        'assessment': 'observed',
      },
    ],
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Consignes', () {
    test('le guide BFF n’apparaît que pour un BFF', () {
      final backend = buildReverseDesignBackendPrompt();
      final bff = buildReverseDesignBackendPrompt(isBff: true);
      expect(backend, isNot(contains(reverseBffAuditGuide)));
      expect(backend, isNot(contains('auditProfile')));
      expect(bff, contains(reverseBffAuditGuide));
      expect(
        bff.indexOf('## Audit d\'un BFF'),
        lessThan(bff.indexOf('## Garde-fous absolus')),
      );
    });

    group('outil MCP', () {
      late Directory workspace;
      late SpecForgeController spec;
      late SpecMcpServerController mcp;

      Future<VibeToolResult> prepare(Map<String, Object?> args) => mcp
          .invokeTool('prepare_reverse_design_backend_audit', arguments: args);

      setUp(() async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        workspace = await Directory.systemTemp.createTemp('ssf_bff_');
        spec = SpecForgeController(store: SpecProjectStore(workspace));
        await spec.initialize(restoreLastProject: false);
        await spec.updateDomainCatalog(_catalog(withBff: true));
        mcp = SpecMcpServerController(
          specController: spec,
          initialConfig: SpecMcpServerConfig(port: 0),
          persist: false,
        );
      });

      tearDown(() async {
        mcp.dispose();
        spec.dispose();
        await workspace.delete(recursive: true);
      });

      test('auditProfile bff et service BFF donnent le même mode', () async {
        for (final args in [
          {'domainIdOrCode': 'boutique', 'auditProfile': 'bff'},
          {'domainIdOrCode': 'boutique', 'serviceIdOrCode': 'portail-bff'},
        ]) {
          final data = (await prepare(args)).data;
          expect(data['auditProfile'], 'bff');
          expect(data['outputDirectory'], 'reverse-design-bff');
        }
        final backend = (await prepare({
          'domainIdOrCode': 'boutique',
          'serviceIdOrCode': 'orders-api',
        })).data;
        expect(backend['auditProfile'], 'backend');
        expect(backend['outputDirectory'], 'reverse-design-backend');
      });

      test('refuse un microservice ou un profil inconnu', () async {
        final wrong = await prepare({
          'domainIdOrCode': 'boutique',
          'serviceIdOrCode': 'orders-api',
          'auditProfile': 'bff',
        });
        expect(wrong.isError, isTrue);
        expect((await prepare({'auditProfile': 'front'})).isError, isTrue);
      });
    });
  });

  group('Scénarios', () {
    Map<String, String> prompts(
      ReverseMcpPromptMode mode, {
      String directory = '',
      bool serviceIsBff = false,
      bool pause = true,
    }) => {
      for (final t in buildReverseMcpPromptTemplates(
        mode: mode,
        outputDirectory: directory,
        domainCode: 'boutique',
        domainName: 'Boutique',
        serviceCode: 'svc-choisi',
        serviceName: 'Service choisi',
        serviceIsBff: serviceIsBff,
        pauseAfterPreviews: pause,
      ))
        t.id: t.promptText,
    };

    test('le scénario BFF demande le mode BFF dans son propre dossier', () {
      final text = prompts(
        ReverseMcpPromptMode.reverseDesignBackend,
      )[reverseBffAuditTemplateId]!;
      expect(text, contains('`auditProfile`: "bff"'));
      expect(text, contains('`outputDirectory`: "reverse-design-bff"'));
      expect(text, contains('targetDomainIdOrCode: "boutique"'));
      expect(text, isNot(contains('svc-choisi')));
      expect(
        prompts(
          ReverseMcpPromptMode.reverseDesignBackend,
          directory: 'docs/audit',
          serviceIsBff: true,
        )[reverseBffAuditTemplateId],
        allOf(contains('"docs/audit"'), contains('"svc-choisi"')),
      );
    });

    test('un homonyme arrête l’import même sans pause', () {
      final text = prompts(
        ReverseMcpPromptMode.reverseDesignBackend,
        pause: false,
      )[reverseBffAuditTemplateId]!;
      expect(
        text.indexOf('attends ma décision'),
        lessThan(text.indexOf('`import_reverse_design_backend_bundle`')),
      );
    });

    test('le chaînage BFF + Front utilise le mode BFF', () {
      final text = prompts(
        ReverseMcpPromptMode.reverseDesignFront,
      )['chained_front_and_bff']!;
      expect(text, contains('`auditProfile: "bff"`'));
      expect(text, contains('"reverse-design-bff"'));
    });

    testWidgets('« Consignes complètes » montre celles du BFF', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReverseMcpWorkspacePanel(
                fullAuditPrompt: 'CONSIGNES BACKEND',
                bffAuditPrompt: 'CONSIGNES BFF',
                mode: ReverseMcpPromptMode.reverseDesignBackend,
                outputDirectory: '',
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Consignes complètes'));
      await tester.pumpAndSettle();
      expect(find.text('CONSIGNES BACKEND'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('reverse-mcp-prompt-item-bff_audit')),
      );
      await tester.pumpAndSettle();
      expect(find.text('CONSIGNES BFF'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('un audit conforme au guide s’importe et relie le microservice', () {
    final bundle = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
      _bffFiles().map((name, json) => MapEntry(name, jsonEncode(json))),
    );
    final result = ReverseDesignBackendImporter.mergeIntoCatalog(
      existing: _catalog(),
      bundle: bundle,
      options: const ReverseDesignBackendImportOptions(
        targetDomainId: 'dom_shop',
        importDetectedServices: true,
        conflictStrategy: ReverseDesignConflictStrategy.smartMerge,
      ),
      strictReferences: true,
    );
    expect(result.warnings, isEmpty);

    // Le BFF est créé, sans doublon du microservice.
    final services = result.catalog.microservices;
    expect(services.map((s) => s.serviceCode), ['orders-api', 'portail-bff']);
    final bff = services.last;
    expect(bff.kind, DomainSystemKind.bff);

    final domain = result.catalog.domains.single;
    final outbound = domain.outboundMappings!;
    final call = outbound.detailsFor(outbound.calls.single.id);
    expect(call.targetServiceId, _orders.id);
    expect(call.serviceId, bff.id);
    final inbound = domain.inboundEndpoints!;
    final endpoint = inbound.detailsFor(inbound.endpoints.single.id);
    expect(endpoint.serviceId, bff.id);
    expect(endpoint.linkedUseCaseIds, hasLength(1));
    expect(call.linkedUseCaseIds, endpoint.linkedUseCaseIds);
  });
}
