/// Tests unitaires et d'intégration réels de [BackendQuickJsEngine],
/// [BackendQuickJsTemplates], [BackendDomainHttpRouter] et
/// [BackendLocalHttpServer] (`quickjs-http-playground`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_backend_editor/models/backend_domain_project.dart';
import 'package:super_backend_editor/models/backend_overlay_config.dart';
import 'package:super_backend_editor/models/domain_design_spec.dart';
import 'package:super_backend_editor/services/backend_workspace_store.dart';
import 'package:super_backend_editor/services/http/backend_domain_http_router.dart';
import 'package:super_backend_editor/services/http/backend_local_http_server.dart';
import 'package:super_backend_editor/services/runtime/backend_quickjs_engine.dart';
import 'package:super_backend_editor/services/runtime/provisioned_backend_service.dart';

Map<String, Object?> _invoiceSchema() => const <String, Object?>{
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'additionalProperties': false,
  'required': <String>['invoiceNumber', 'customerEmail', 'status', 'total'],
  'properties': <String, Object?>{
    'invoiceNumber': <String, Object?>{
      'type': 'string',
      'pattern': r'^INV-[0-9]{4}$',
    },
    'customerEmail': <String, Object?>{'type': 'string', 'format': 'email'},
    'status': <String, Object?>{
      'type': 'string',
      'enum': <String>['draft', 'issued', 'paid', 'cancelled'],
    },
    'taxRate': <String, Object?>{'type': 'number', 'minimum': 0, 'maximum': 1},
    'grossTotal': <String, Object?>{'type': 'number', 'minimum': 0},
    'total': <String, Object?>{r'$ref': r'#/$defs/Money'},
  },
  r'$defs': <String, Object?>{
    'Money': <String, Object?>{
      'type': 'object',
      'additionalProperties': false,
      'required': <String>['amount', 'currency'],
      'properties': <String, Object?>{
        'amount': <String, Object?>{'type': 'number', 'minimum': 0},
        'currency': <String, Object?>{
          'type': 'string',
          'enum': <String>['EUR', 'USD'],
        },
      },
    },
  },
};

DomainDesignSpec _buildBillingDesignSpec() => DomainDesignSpec(
  exportedAt: DateTime.utc(2026, 11, 27, 22, 0),
  domain: const ImportedDomainIdentity(
    id: 'dom_billing',
    domainCode: 'billing-core',
    name: 'Facturation & Paiements',
    description: 'Domaine de facturation B2B.',
  ),
  environments: const <ImportedEnvironmentSpec>[
    ImportedEnvironmentSpec(
      id: 'env_local',
      domainId: 'dom_billing',
      environmentCode: 'local-dev',
      name: 'Développement local',
      status: 'active',
    ),
  ],
  configurations: const <ImportedConfigurationSpec>[
    ImportedConfigurationSpec(
      id: 'cfg_tax',
      domainId: 'dom_billing',
      environmentId: 'env_local',
      configKey: 'TAX_RATE',
      entryType: 'plainVariable',
      plainValue: '0.20',
    ),
    ImportedConfigurationSpec(
      id: 'cfg_currency',
      domainId: 'dom_billing',
      environmentId: 'env_local',
      configKey: 'DEFAULT_CURRENCY',
      entryType: 'plainVariable',
      plainValue: 'EUR',
    ),
    ImportedConfigurationSpec(
      id: 'cfg_webhook_secret',
      domainId: 'dom_billing',
      environmentId: 'env_local',
      configKey: 'STRIPE_WEBHOOK_SECRET',
      entryType: 'secret',
    ),
  ],
  valueObjects: <ImportedValueObjectSpec>[
    ImportedValueObjectSpec(
      id: 'vo_money',
      scope: 'shared',
      name: 'Montant',
      technicalName: 'Money',
      kind: 'composite',
      jsonSchema: const <String, Object?>{
        'type': 'object',
        'additionalProperties': false,
        'required': <String>['amount', 'currency'],
        'properties': <String, Object?>{
          'amount': <String, Object?>{'type': 'number', 'minimum': 0},
          'currency': <String, Object?>{
            'type': 'string',
            'enum': <String>['EUR', 'USD'],
          },
        },
      },
    ),
  ],
  contractEntries: <ImportedContractEntry>[
    ImportedContractEntry(
      entryId: 'model_invoice',
      name: 'Invoice',
      technicalName: 'Invoice',
      groupName: 'models',
      dslType: 'model',
      title: 'Facture',
      jsonSchema: _invoiceSchema(),
      domainLayerJson: const <String, Object?>{
        'invariants': <Map<String, Object?>>[
          <String, Object?>{
            'name': 'PositiveIssuedTotal',
            'description': 'Toute facture émise doit avoir un montant strictement positif.',
          },
        ],
        'stateChangingMethods': <Map<String, Object?>>[
          <String, Object?>{
            'name': 'markAsPaid',
            'description': 'Enregistre le paiement intégral de la facture.',
            'emittedEvents': <String>['InvoicePaid'],
          },
        ],
        'persistencePolicy': <String, Object?>{
          'repositoryPortName': 'InvoiceRepository',
          'concurrencyStrategy': 'optimisticVersion',
          'deletionStrategy': 'softDelete',
        },
      },
    ),
    ImportedContractEntry(
      entryId: 'model_audit',
      name: 'AuditEntry',
      technicalName: 'AuditEntry',
      groupName: 'models',
      dslType: 'model',
      title: 'Entrée d’audit',
      jsonSchema: const <String, Object?>{
        'type': 'object',
        'additionalProperties': false,
        'required': <String>['event', 'actor'],
        'properties': <String, Object?>{
          'event': <String, Object?>{'type': 'string', 'minLength': 2},
          'actor': <String, Object?>{'type': 'string', 'minLength': 2},
        },
      },
      domainLayerJson: const <String, Object?>{
        'persistencePolicy': <String, Object?>{
          'repositoryPortName': 'AuditRepository',
          'concurrencyStrategy': 'none',
          'deletionStrategy': 'immutableArchive',
        },
      },
    ),
  ],
  useCases: <ImportedUseCaseSpec>[
    ImportedUseCaseSpec(
      id: 'uc_issue_invoice',
      code: 'UC-001',
      name: 'IssueInvoice',
      title: 'Émettre une facture client',
      cqrsType: 'command',
      targetAggregate: 'Invoice',
      businessGoal: 'Créer et émettre immédiatement une facture validée.',
      businessRules: const <String>[
        'Le montant HT doit être strictement supérieur à 0.',
      ],
      emittedEvents: const <String>['InvoiceIssued'],
      inputJsonSchema: const <String, Object?>{
        'type': 'object',
        'additionalProperties': false,
        'required': <String>['invoiceNumber', 'customerEmail', 'netAmount'],
        'properties': <String, Object?>{
          'invoiceNumber': <String, Object?>{
            'type': 'string',
            'pattern': r'^INV-[0-9]{4}$',
          },
          'customerEmail': <String, Object?>{
            'type': 'string',
            'format': 'email',
          },
          'netAmount': <String, Object?>{'type': 'number'},
        },
      },
      outputJsonSchema: const <String, Object?>{
        'type': 'object',
        'required': <String>['id', 'invoiceNumber', 'grossTotal'],
        'properties': <String, Object?>{
          'id': <String, Object?>{'type': 'string'},
          'invoiceNumber': <String, Object?>{'type': 'string'},
          'grossTotal': <String, Object?>{'type': 'number'},
        },
      },
    ),
    ImportedUseCaseSpec(
      id: 'uc_archive_batch',
      code: 'UC-002',
      name: 'ArchiveFiscalYear',
      title: 'Clôturer l’exercice fiscal',
      cqrsType: 'command',
      businessGoal: 'Déclenche la clôture annuelle sans script dédié.',
      emittedEvents: const <String>['FiscalYearClosed'],
      inputJsonSchema: const <String, Object?>{
        'type': 'object',
        'required': <String>['fiscalYear'],
        'properties': <String, Object?>{
          'fiscalYear': <String, Object?>{
            'type': 'integer',
            'minimum': 2020,
            'maximum': 2100,
          },
        },
      },
    ),
    ImportedUseCaseSpec(
      id: 'uc_list_high_invoices',
      code: 'UC-003',
      name: 'ListHighValueInvoices',
      title: 'Lister les factures au-dessus d’un seuil',
      cqrsType: 'query',
      targetAggregate: 'Invoice',
      inputJsonSchema: const <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'minAmount': <String, Object?>{'type': 'number', 'minimum': 0},
          'status': <String, Object?>{'type': 'string'},
          'limit': <String, Object?>{
            'type': 'integer',
            'minimum': 1,
            'maximum': 100,
          },
        },
      },
    ),
    ImportedUseCaseSpec(
      id: 'uc_search_audit_entries',
      code: 'UC-004',
      name: 'SearchAuditEntries',
      title: 'Rechercher les journaux d’audit',
      cqrsType: 'query',
      targetAggregate: 'AuditEntry',
    ),
  ],
  sagas: <ImportedSagaSpec>[
    ImportedSagaSpec(
      id: 'saga_invoice_settlement',
      code: 'SAGA-001',
      name: 'InvoiceSettlementSaga',
      title: 'Règlement et comptabilisation facture',
      coordinationMode: 'orchestration',
      triggerEvent: 'InvoiceIssued',
      steps: const <Map<String, Object?>>[
        <String, Object?>{'name': 'ReserveCustomerCredit'},
        <String, Object?>{'name': 'CapturePayment'},
      ],
      compensations: const <Map<String, Object?>>[
        <String, Object?>{'name': 'ReleaseCustomerCredit'},
      ],
    ),
  ],
);

Map<String, Object?> _validInvoice({
  String number = 'INV-0001',
  double amount = 100.0,
  String status = 'draft',
}) => <String, Object?>{
  'invoiceNumber': number,
  'customerEmail': 'client@entreprise.fr',
  'status': status,
  'total': <String, Object?>{'amount': amount, 'currency': 'EUR'},
};

Future<
  ({int statusCode, Map<String, String> headers, String body, Object? json})
>
_sendHttp(
  HttpClient client, {
  required String method,
  required Uri uri,
  Map<String, String> headers = const <String, String>{},
  Object? jsonBody,
}) async {
  final request = await client.openUrl(method, uri);
  headers.forEach(request.headers.set);
  if (jsonBody != null) {
    request.headers.contentType = ContentType.json;
    final encoded = utf8.encode(jsonEncode(jsonBody));
    request.contentLength = encoded.length;
    request.add(encoded);
  }
  final response = await request.close();
  final responseHeaders = <String, String>{};
  response.headers.forEach((name, values) {
    responseHeaders[name.toLowerCase()] = values.join(', ');
  });
  final rawBody = await utf8.decoder.bind(response).join();
  Object? decoded;
  if (rawBody.trim().isNotEmpty) {
    try {
      decoded = jsonDecode(rawBody);
    } on FormatException {
      decoded = null;
    }
  }
  return (
    statusCode: response.statusCode,
    headers: responseHeaders,
    body: rawBody,
    json: decoded,
  );
}

void main() {
  group('BackendQuickJsEngine — exécution QuickJS réelle et step-log replay', () {
    late Directory tempDir;
    late BackendWorkspaceStore workspaceStore;
    late BackendDomainProject project;
    late ProvisionedBackendService backendService;
    late BackendQuickJsEngine engine;

    setUp(() async {
      final baseTmp = Directory(
        '${Directory.current.path}${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}test_tmp',
      )..createSync(recursive: true);
      tempDir = await baseTmp.createTemp('sbe_qjs_test_');
      workspaceStore = BackendWorkspaceStore(tempDir);

      final spec = _buildBillingDesignSpec();
      final baseOverlay = BackendOverlayConfig.bootstrapFromDesign(spec);
      final overlay = baseOverlay.copyWith(
        environmentVariableOverrides: const <String, Map<String, String>>{
          'env_local': <String, String>{'DEFAULT_CURRENCY': 'USD'},
        },
      );
      project = BackendDomainProject(
        designSpec: spec,
        overlay: overlay,
        localSecretValues: const <String, Map<String, String>>{
          'env_local': <String, String>{
            'STRIPE_WEBHOOK_SECRET': 'whsec_test_local_999',
          },
        },
      );
      await workspaceStore.saveProject(project);

      backendService = ProvisionedBackendService.inMemory(
        designSpec: spec,
        overlay: overlay,
      );
      await backendService.init();

      engine = BackendQuickJsEngine(
        backendService: backendService,
        workspaceStore: workspaceStore,
        project: project,
      );
    });

    tearDown(() async {
      engine.dispose();
      await backendService.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('exécute create/read/update/search/delete synchrones via rejeu déterministe, ctx.env et ctx.emit', () async {
      expect(preloadWindowsQuickJsBridge(), isTrue);

      final streamedEvents = <EmittedDomainEvent>[];
      final sub = engine.eventStream.listen(streamedEvents.add);

      const script = '''
          const taxRate = Number(ctx.env('TAX_RATE') ?? '0');
          const currency = ctx.env('DEFAULT_CURRENCY');
          const secretPresent = Boolean(ctx.env('STRIPE_WEBHOOK_SECRET'));
          const missingEnv = ctx.env('NON_EXISTENT_KEY');

          ctx.log('Démarrage scénario QuickJS', { taxRate, currency });
          ctx.assert(ctx.input.netAmount > 0, 'Montant HT invalide');

          const created = ctx.collection('invoices').create({
            invoiceNumber: ctx.input.invoiceNumber,
            customerEmail: ctx.input.customerEmail,
            status: 'draft',
            taxRate: taxRate,
            grossTotal: ctx.input.netAmount * (1 + taxRate),
            total: {
              amount: ctx.input.netAmount,
              currency: currency,
            },
          });

          const readBack = ctx.collection('invoices').read(created.id);
          const missingEntity = ctx.collection('invoices').read('id_inexistant');

          const updated = ctx.collection('invoices').update(created.id, {
            status: 'issued',
          });

          const second = ctx.collection('invoices').create({
            invoiceNumber: 'INV-0002',
            customerEmail: 'temp@entreprise.fr',
            status: 'draft',
            total: { amount: 50, currency: 'EUR' },
          });

          const beforeDelete = ctx.collection('invoices').search({ pageSize: 10 });
          const deletedSecond = ctx.collection('invoices').delete(second.id);
          const deletedUnknown = ctx.collection('invoices').delete('id_inexistant');
          const afterDelete = ctx.collection('invoices').search({ pageSize: 10 });

          console.log('Factures restantes:', afterDelete.total);
          ctx.emit('InvoiceIssued', {
            invoiceId: updated.id,
            invoiceNumber: updated.invoiceNumber,
            grossTotal: updated.grossTotal,
          });

          return {
            createdId: created.id,
            readStatus: readBack.status,
            missingEntity: missingEntity,
            updatedStatus: updated.status,
            updatedVersion: updated.version,
            currencyUsed: updated.total.currency,
            grossTotal: updated.grossTotal,
            secretPresent: secretPresent,
            missingEnv: missingEnv,
            totalBeforeDelete: beforeDelete.total,
            deletedSecond: deletedSecond,
            deletedUnknown: deletedUnknown,
            totalAfterDelete: afterDelete.total,
          };
        ''';

      final result = await engine.executeScript(
        script,
        context: BackendScriptExecutionContext(
          input: const <String, Object?>{
            'invoiceNumber': 'INV-0001',
            'customerEmail': 'comptabilite@client.fr',
            'netAmount': 200.0,
          },
          operation: 'command',
          scriptPath: 'usecases/uc_issue_invoice.js',
          sourceKind: 'useCase',
        ),
      );

      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      final out = result.output! as Map<String, Object?>;
      expect(out['readStatus'], 'draft');
      expect(out['missingEntity'], isNull);
      expect(out['updatedStatus'], 'issued');
      expect(out['updatedVersion'], 2);
      expect(out['currencyUsed'], 'USD'); // Surcharge d'overlay appliquée.
      expect(out['grossTotal'], closeTo(240.0, 1e-6));
      expect(out['secretPresent'], isTrue); // Secret local résolu.
      expect(out['missingEnv'], isNull);
      expect(out['totalBeforeDelete'], 2);
      expect(out['deletedSecond'], isTrue);
      expect(out['deletedUnknown'], isFalse);
      expect(out['totalAfterDelete'], 1);

      // Les logs et événements ne sont enregistrés qu'une seule fois malgré les 8 étapes rejouées !
      expect(result.consoleLogs, hasLength(2));
      expect(result.emittedEvents, hasLength(1));
      expect(engine.eventLog, hasLength(1));
      expect(streamedEvents, hasLength(1));
      expect(engine.eventLog.single.name, 'InvoiceIssued');
      expect(engine.eventLog.single.payload['invoiceNumber'], 'INV-0001');
      expect(
        engine.eventLog.single.sourceScriptPath,
        'usecases/uc_issue_invoice.js',
      );
    });

    test('ctx.assert lève BackendScriptAssertionException (422) sans polluer eventLog', () async {
      const script = '''
          export default function handle(ctx) {
            ctx.emit('ShouldNotCommit', { step: 1 });
            ctx.assert(ctx.input.total > 0, 'Montant invalide');
            return { ok: true };
          }
        ''';

      await expectLater(
        () => engine.executeScript(
          script,
          context: BackendScriptExecutionContext(
            input: const <String, Object?>{'total': -25},
            scriptPath: 'invariants/invoice.js',
          ),
        ),
        throwsA(
          isA<BackendScriptAssertionException>()
              .having((e) => e.statusCode, 'statusCode', 422)
              .having((e) => e.code, 'code', 'domain_invariant_violated')
              .having((e) => e.message, 'message', 'Montant invalide')
              .having(
                (e) => e.scriptPath,
                'scriptPath',
                'invariants/invoice.js',
              ),
        ),
      );

      expect(engine.eventLog, isEmpty);
    });

    test('createInvariantHook bloque les écritures invalides sur ProvisionedBackendService', () async {
      await workspaceStore.writeScript(
        project.domainCode,
        'invariants/invoice_invariant.js',
        '''
          export default function handle(ctx) {
            const inv = ctx.input;
            if (inv.status === 'issued') {
              ctx.assert(
                inv.total && inv.total.amount >= 10,
                'Une facture émise doit atteindre au moins 10 EUR/USD.'
              );
            }
          }
          ''',
      );

      final overlayWithInvariant = backendService.overlay.copyWith(
        collections: <BackendCollectionConfig>[
          for (final c in backendService.overlay.collections)
            c.collectionName == 'invoices'
                ? c.copyWith(
                    invariantScriptPath: 'invariants/invoice_invariant.js',
                  )
                : c,
        ],
      );
      backendService.updateConfiguration(
        overlay: overlayWithInvariant,
        invariantHook: engine.createInvariantHook(),
      );

      // Rejet sur create (status = issued mais amount = 5 < 10).
      await expectLater(
        () => backendService.create(
          'invoices',
          _validInvoice(number: 'INV-0090', amount: 5.0, status: 'issued'),
        ),
        throwsA(
          isA<BackendScriptAssertionException>().having(
            (e) => e.statusCode,
            'statusCode',
            422,
          ),
        ),
      );
      expect((await backendService.search('invoices')).total, 0);

      // Succès en brouillon (amount = 5 autorisé tant que status = draft).
      final draft = await backendService.create(
        'invoices',
        _validInvoice(number: 'INV-0091', amount: 5.0, status: 'draft'),
        id: 'inv_draft_5',
      );
      expect(draft['id'], 'inv_draft_5');

      // Rejet sur update lorsqu'on tente de passer status à 'issued' sans corriger le montant.
      await expectLater(
        () => backendService.update(
          'invoices',
          'inv_draft_5',
          const <String, Object?>{'status': 'issued'},
        ),
        throwsA(isA<BackendScriptAssertionException>()),
      );

      // Succès lorsqu'on relève le montant à 50 et qu'on émet la facture.
      final issued = await backendService.update(
        'invoices',
        'inv_draft_5',
        const <String, Object?>{
          'status': 'issued',
          'total': <String, Object?>{'amount': 50.0, 'currency': 'EUR'},
        },
      );
      expect(issued['status'], 'issued');
      expect(issued['version'], 2);
    });

    test('BackendQuickJsTemplates génère des scripts valides compilables et exécutables dans QuickJS', () async {
      final spec = project.designSpec;
      final invoiceModel = spec.findContractById('model_invoice')!;
      final cmdUseCase = spec.findUseCaseById('uc_issue_invoice')!;
      final queryUseCase = spec.findUseCaseById('uc_list_high_invoices')!;
      final saga = spec.findSagaById('saga_invoice_settlement')!;

      // 1. Modèle : invariant.
      final invariantJs = BackendQuickJsTemplates.starterForModelInvariant(
        invoiceModel,
      );
      final invRes = await engine.executeScript(
        invariantJs,
        context: BackendScriptExecutionContext(
          input: _validInvoice(number: 'INV-0100', amount: 120.0),
          operation: 'create',
        ),
      );
      expect((invRes.output as Map)['valid'], isTrue);

      // 2. Agrégat : commande stateChanging.
      final created = await backendService.create(
        'invoices',
        _validInvoice(number: 'INV-0101', amount: 80.0),
        id: 'inv_agg_1',
      );
      final aggCmdJs = BackendQuickJsTemplates.starterForAggregateCommand(
        invoiceModel,
        invoiceModel.stateChangingMethods.first,
        collectionName: 'invoices',
      );
      final aggRes = await engine.executeScript(
        aggCmdJs,
        context: BackendScriptExecutionContext(
          input: const <String, Object?>{'paidBy': 'SEPA'},
          params: <String, String>{'id': '${created['id']}'},
        ),
      );
      final aggOut = aggRes.output! as Map<String, Object?>;
      expect(aggOut['executed'], isTrue);
      expect(aggOut['command'], 'markAsPaid');
      expect((aggOut['entity'] as Map)['invoiceNumber'], 'INV-0101');
      expect(aggRes.emittedEvents.single.name, 'InvoicePaid');

      // 3. Use Case Command.
      final ucCmdJs = BackendQuickJsTemplates.starterForUseCase(
        cmdUseCase,
        targetCollectionName: 'invoices',
      );
      final ucCmdRes = await engine.executeScript(
        ucCmdJs,
        context: BackendScriptExecutionContext(
          input: _validInvoice(number: 'INV-0102', amount: 300.0),
        ),
      );
      final ucCmdOut = ucCmdRes.output! as Map<String, Object?>;
      expect(ucCmdOut['executed'], isTrue);
      expect((ucCmdOut['entity'] as Map)['invoiceNumber'], 'INV-0102');
      expect(ucCmdRes.emittedEvents.single.name, 'InvoiceIssued');

      // 4. Use Case Query.
      final ucQueryJs = BackendQuickJsTemplates.starterForUseCase(
        queryUseCase,
        targetCollectionName: 'invoices',
      );
      final ucQueryRes = await engine.executeScript(
        ucQueryJs,
        context: BackendScriptExecutionContext(
          query: const <String, String>{'pageSize': '10'},
        ),
      );
      final ucQueryOut = ucQueryRes.output! as Map<String, Object?>;
      expect(ucQueryOut['useCase'], 'UC-003');
      expect(ucQueryOut['total'], 2);

      // 5. Saga.
      final sagaJs = BackendQuickJsTemplates.starterForSaga(saga);
      final sagaRes = await engine.executeScript(
        sagaJs,
        context: BackendScriptExecutionContext(
          input: const <String, Object?>{'invoiceId': 'inv_agg_1'},
        ),
      );
      final sagaOut = sagaRes.output! as Map<String, Object?>;
      expect(sagaOut['saga'], 'SAGA-001');
      expect(sagaOut['status'], 'completed');
      expect(sagaOut['completedSteps'], <String>[
        'ReserveCustomerCredit',
        'CapturePayment',
      ]);
      expect(
        sagaRes.emittedEvents.single.name,
        'InvoiceSettlementSagaCompleted',
      );
    });
  });

  group('BackendDomainHttpRouter & BackendLocalHttpServer sur 127.0.0.1:0', () {
    late Directory tempDir;
    late BackendWorkspaceStore workspaceStore;
    late ProvisionedBackendService backendService;
    late BackendQuickJsEngine engine;
    late BackendDomainHttpRouter router;
    late BackendLocalHttpServer server;
    late HttpClient httpClient;
    late Uri baseUri;

    setUp(() async {
      final baseTmp = Directory(
        '${Directory.current.path}${Platform.pathSeparator}.dart_tool${Platform.pathSeparator}test_tmp',
      )..createSync(recursive: true);
      tempDir = await baseTmp.createTemp('sbe_http_test_');
      workspaceStore = BackendWorkspaceStore(tempDir);

      final spec = _buildBillingDesignSpec();
      final baseOverlay = BackendOverlayConfig.bootstrapFromDesign(
        spec,
        server: const BackendServerConfig(
          host: '127.0.0.1',
          port: 0,
          apiPrefix: '/api',
          enableCors: true,
        ),
      );

      // Attache l'invariant sur invoices, les scripts des Use Cases et une route custom paramétrée.
      final updatedCollections = <BackendCollectionConfig>[
        for (final col in baseOverlay.collections)
          col.collectionName == 'invoices'
              ? col.copyWith(
                  invariantScriptPath: 'invariants/invoice_invariant.js',
                )
              : col,
      ];

      final updatedEndpoints = <BackendEndpointConfig>[
        for (final ep in baseOverlay.endpoints)
          if (ep.useCaseId == 'uc_issue_invoice')
            ep.copyWith(handlerScriptPath: 'usecases/uc_issue_invoice.js')
          else if (ep.useCaseId == 'uc_list_high_invoices')
            ep.copyWith(handlerScriptPath: 'usecases/uc_list_high_invoices.js')
          else
            ep,
        BackendEndpointConfig(
          id: 'ep_custom_invoice_summary',
          kind: BackendEndpointKind.custom,
          method: 'GET',
          path: '/api/invoices/:id/summary',
          summary: 'Résumé enrichi d’une facture',
          handlerScriptPath: 'custom/invoice_summary.js',
        ),
      ];

      final overlay = baseOverlay.copyWith(
        collections: updatedCollections,
        endpoints: updatedEndpoints,
      );
      final project = BackendDomainProject(designSpec: spec, overlay: overlay);
      await workspaceStore.saveProject(project);

      // Écriture des scripts QuickJS dans le workspace disque.
      await workspaceStore.writeScript(
        project.domainCode,
        'invariants/invoice_invariant.js',
        '''
        export default function handle(ctx) {
          const total = ctx.input.total;
          ctx.assert(
            total && total.amount > 0,
            'Le montant de la facture doit être strictement supérieur à 0.'
          );
        }
        ''',
      );

      await workspaceStore.writeScript(
        project.domainCode,
        'usecases/uc_issue_invoice.js',
        '''
        export default function handle(ctx) {
          const net = ctx.input.netAmount;
          ctx.assert(net > 0, 'Le montant HT doit être strictement positif.');
          const taxRate = Number(ctx.env('TAX_RATE') ?? '0.2');
          const gross = Math.round(net * (1 + taxRate) * 100) / 100;
          const created = ctx.collection('invoices').create({
            invoiceNumber: ctx.input.invoiceNumber,
            customerEmail: ctx.input.customerEmail,
            status: 'issued',
            taxRate: taxRate,
            grossTotal: gross,
            total: { amount: gross, currency: 'EUR' },
          });
          ctx.emit('InvoiceIssued', {
            id: created.id,
            invoiceNumber: created.invoiceNumber,
            grossTotal: gross,
          });
          return {
            id: created.id,
            invoiceNumber: created.invoiceNumber,
            grossTotal: gross,
          };
        }
        ''',
      );

      await workspaceStore.writeScript(
        project.domainCode,
        'usecases/uc_list_high_invoices.js',
        '''
        export default function handle(ctx) {
          const minAmount = ctx.query.minAmount ? Number(ctx.query.minAmount) : 0;
          const limit = ctx.query.limit ? Number(ctx.query.limit) : 50;
          const page = ctx.collection('invoices').search({
            'total.amount__gte': minAmount,
            pageSize: limit,
          });
          return {
            useCase: 'UC-003',
            minAmount: minAmount,
            items: page.items,
            total: page.total,
          };
        }
        ''',
      );

      await workspaceStore.writeScript(
        project.domainCode,
        'custom/invoice_summary.js',
        '''
        export default function handle(ctx) {
          const inv = ctx.collection('invoices').read(ctx.params.id);
          ctx.assert(inv !== null, 'Facture introuvable pour le résumé.');
          return {
            id: inv.id,
            label: inv.invoiceNumber + ' (' + inv.status + ')',
            amount: inv.total.amount,
          };
        }
        ''',
      );

      final sqlitePath = workspaceStore.sqliteFileFor(project.domainCode).path;
      backendService = ProvisionedBackendService.sqliteFile(
        databasePath: sqlitePath,
        designSpec: spec,
        overlay: overlay,
      );
      await backendService.init();

      engine = BackendQuickJsEngine(
        backendService: backendService,
        workspaceStore: workspaceStore,
        project: project,
      );
      backendService.updateConfiguration(
        invariantHook: engine.createInvariantHook(),
      );

      router = BackendDomainHttpRouter(
        provisionedBackend: backendService,
        quickJsEngine: engine,
        maxTrafficEntries: 50,
      );
      server = BackendLocalHttpServer(router: router);
      baseUri = await server.start(host: '127.0.0.1', port: 0);
      httpClient = HttpClient();
    });

    tearDown(() async {
      httpClient.close(force: true);
      await server.stop();
      server.dispose();
      router.dispose();
      engine.dispose();
      await backendService.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('expose /api/health, /api/openapi.json (OpenAPI 3.1.0) et CORS OPTIONS sur 127.0.0.1', () async {
      expect(server.isRunning, isTrue);
      expect(server.boundHost, '127.0.0.1');
      expect(server.boundPort, greaterThan(0));

      // 1. Pré-vol CORS OPTIONS.
      final preflight = await _sendHttp(
        httpClient,
        method: 'OPTIONS',
        uri: baseUri.replace(path: '/api/invoices'),
      );
      expect(preflight.statusCode, 204);
      expect(preflight.headers['access-control-allow-origin'], '*');
      expect(
        preflight.headers['access-control-allow-methods'],
        contains('PATCH'),
      );
      expect(
        preflight.headers['access-control-allow-headers'],
        contains('X-Expected-Version'),
      );

      // 2. GET /api/health.
      final health = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(path: '/api/health'),
      );
      expect(health.statusCode, 200);
      expect(health.headers['access-control-allow-origin'], '*');
      final healthMap = health.json! as Map<String, dynamic>;
      expect(healthMap['status'], 'ok');
      expect(healthMap['domain'], 'billing-core');
      expect(healthMap['collections'], 2);

      // 3. GET /api/openapi.json.
      final openApiRes = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(path: '/api/openapi.json'),
      );
      expect(openApiRes.statusCode, 200);
      final openApi = openApiRes.json! as Map<String, dynamic>;
      expect(openApi['openapi'], '3.1.0');
      expect(
        openApi['jsonSchemaDialect'],
        'https://json-schema.org/draft/2020-12/schema',
      );
      final paths = openApi['paths'] as Map<String, dynamic>;
      expect(paths.containsKey('/api/health'), isTrue);
      expect(paths.containsKey('/api/invoices'), isTrue);
      expect(paths.containsKey('/api/invoices/{id}'), isTrue);
      expect(paths.containsKey('/api/invoices/{id}/summary'), isTrue);
      expect(paths.keys.any((p) => p.startsWith('/api/commands/')), isTrue);
      expect(paths.keys.any((p) => p.startsWith('/api/queries/')), isTrue);
      final schemas =
          (openApi['components'] as Map<String, dynamic>)['schemas']
              as Map<String, dynamic>;
      expect(schemas.containsKey('Invoice'), isTrue);
      expect(schemas.containsKey('Money'), isTrue);
    });

    test('exécute le cycle complet SCRUD sur HTTP avec validation 400, invariant 422, concurrence optimiste 409 et softDelete', () async {
      // 1. Payload invalide vis-à-vis du JSON Schema -> 400 Bad Request.
      final badSchemaRes = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: '/api/invoices'),
        jsonBody: const <String, Object?>{'invoiceNumber': 'BAD'},
      );
      expect(badSchemaRes.statusCode, 400);
      expect(
        (badSchemaRes.json! as Map<String, dynamic>)['code'],
        'validation_failed',
      );

      // 2. Payload valide JSON Schema (amount: 0) mais violant l'invariant QuickJS (amount > 0) -> 422.
      final badInvariantRes = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: '/api/invoices'),
        jsonBody: _validInvoice(number: 'INV-0001', amount: 0),
      );
      expect(badInvariantRes.statusCode, 422);
      expect(
        (badInvariantRes.json! as Map<String, dynamic>)['code'],
        'domain_invariant_violated',
      );

      // 3. Création valide -> 201 Created.
      final createRes = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: '/api/invoices'),
        jsonBody: _validInvoice(number: 'INV-0010', amount: 150.0),
      );
      expect(createRes.statusCode, 201);
      final created = createRes.json! as Map<String, dynamic>;
      final invoiceId = created['id'] as String;
      expect(created['version'], 1);

      // 4. Lecture unitaire GET /api/invoices/<id> -> 200 OK.
      final getRes = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(path: '/api/invoices/$invoiceId'),
      );
      expect(getRes.statusCode, 200);
      expect(
        (getRes.json! as Map<String, dynamic>)['invoiceNumber'],
        'INV-0010',
      );

      // 5. PATCH avec X-Expected-Version: 1 -> 200 OK (version passe à 2).
      final patchOk = await _sendHttp(
        httpClient,
        method: 'PATCH',
        uri: baseUri.replace(path: '/api/invoices/$invoiceId'),
        headers: const <String, String>{'X-Expected-Version': '1'},
        jsonBody: const <String, Object?>{'status': 'issued'},
      );
      expect(patchOk.statusCode, 200);
      expect((patchOk.json! as Map<String, dynamic>)['version'], 2);
      expect((patchOk.json! as Map<String, dynamic>)['status'], 'issued');

      // 6. PATCH obsolète avec X-Expected-Version: 1 -> 409 Conflict.
      final patchConflict = await _sendHttp(
        httpClient,
        method: 'PATCH',
        uri: baseUri.replace(path: '/api/invoices/$invoiceId'),
        headers: const <String, String>{'X-Expected-Version': '1'},
        jsonBody: const <String, Object?>{'status': 'paid'},
      );
      expect(patchConflict.statusCode, 409);
      expect(
        (patchConflict.json! as Map<String, dynamic>)['code'],
        'optimistic_concurrency_conflict',
      );

      // 7. Route custom paramétrée /api/invoices/:id/summary -> 200 OK.
      final summaryRes = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(path: '/api/invoices/$invoiceId/summary'),
      );
      expect(summaryRes.statusCode, 200);
      expect(
        (summaryRes.json! as Map<String, dynamic>)['label'],
        'INV-0010 (issued)',
      );

      // 8. DELETE logique (softDelete) -> 204 No Content puis 404 en lecture standard.
      final delRes = await _sendHttp(
        httpClient,
        method: 'DELETE',
        uri: baseUri.replace(path: '/api/invoices/$invoiceId'),
      );
      expect(delRes.statusCode, 204);
      expect(delRes.body, isEmpty);

      final getAfterDel = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(path: '/api/invoices/$invoiceId'),
      );
      expect(getAfterDel.statusCode, 404);

      final listAfterDel = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(path: '/api/invoices'),
      );
      expect((listAfterDel.json! as Map<String, dynamic>)['total'], 0);

      // 9. Collection immutableArchive (audit-entries) -> 409 sur DELETE.
      final auditCreate = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: '/api/audit-entries'),
        jsonBody: const <String, Object?>{
          'event': 'INVOICE_DELETED',
          'actor': 'admin',
        },
      );
      expect(auditCreate.statusCode, 201);
      final auditId =
          (auditCreate.json! as Map<String, dynamic>)['id'] as String;

      final auditDelete = await _sendHttp(
        httpClient,
        method: 'DELETE',
        uri: baseUri.replace(path: '/api/audit-entries/$auditId'),
      );
      expect(auditDelete.statusCode, 409);
      expect(
        (auditDelete.json! as Map<String, dynamic>)['code'],
        'immutable_collection_archive',
      );
    });

    test('exécute les endpoints CQRS Command & Query (QuickJS + repli déclaratif), publie les Domain Events et journalise le trafic HTTP', () async {
      final overlay = backendService.overlay;
      final issueEp = overlay.endpoints.firstWhere(
        (e) => e.useCaseId == 'uc_issue_invoice',
      );
      final archiveEp = overlay.endpoints.firstWhere(
        (e) => e.useCaseId == 'uc_archive_batch',
      );
      final listHighEp = overlay.endpoints.firstWhere(
        (e) => e.useCaseId == 'uc_list_high_invoices',
      );
      final searchAuditEp = overlay.endpoints.firstWhere(
        (e) => e.useCaseId == 'uc_search_audit_entries',
      );

      router.clearTrafficLog();
      engine.clearEventLog();

      // 1. Validation inputJsonSchema sur CQRS Command -> 400.
      final invalidCmd = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: issueEp.path),
        jsonBody: const <String, Object?>{
          'invoiceNumber': 'WRONG',
          'customerEmail': 'bad-email',
        },
      );
      expect(invalidCmd.statusCode, 400);
      expect(
        (invalidCmd.json! as Map<String, dynamic>)['code'],
        'validation_failed',
      );

      // 2. Assertion métier dans le handler QuickJS CQRS Command (netAmount = -10) -> 422.
      final negativeCmd = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: issueEp.path),
        jsonBody: const <String, Object?>{
          'invoiceNumber': 'INV-0500',
          'customerEmail': 'cfo@entreprise.fr',
          'netAmount': -10,
        },
      );
      expect(negativeCmd.statusCode, 422);

      // 3. Deux exécutions réussies de la commande CQRS (persistance SQLite + Domain Event).
      final cmd1 = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: issueEp.path),
        jsonBody: const <String, Object?>{
          'invoiceNumber': 'INV-0501',
          'customerEmail': 'cfo@entreprise.fr',
          'netAmount': 100,
        },
      );
      expect(cmd1.statusCode, 200);
      final cmd1Out = cmd1.json! as Map<String, dynamic>;
      expect(cmd1Out['invoiceNumber'], 'INV-0501');
      expect(cmd1Out['grossTotal'], 120.0); // 100 * (1 + 0.20)

      final cmd2 = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: issueEp.path),
        jsonBody: const <String, Object?>{
          'invoiceNumber': 'INV-0502',
          'customerEmail': 'vip@entreprise.fr',
          'netAmount': 500,
        },
      );
      expect(cmd2.statusCode, 200);
      expect((cmd2.json! as Map<String, dynamic>)['grossTotal'], 600.0);

      expect(engine.eventLog, hasLength(2));
      expect(engine.eventLog.map((e) => e.name).toList(), <String>[
        'InvoiceIssued',
        'InvoiceIssued',
      ]);

      // 4. Validation de coercition de query string sur CQRS Query (limit='abc' -> 400).
      final badQuery = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(
          path: listHighEp.path,
          queryParameters: const <String, String>{'limit': 'not_an_int'},
        ),
      );
      expect(badQuery.statusCode, 400);

      // 5. CQRS Query QuickJS filtrant les factures >= 300 EUR -> ne retourne que INV-0502.
      final highQuery = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(
          path: listHighEp.path,
          queryParameters: const <String, String>{
            'minAmount': '300',
            'limit': '10',
          },
        ),
      );
      expect(highQuery.statusCode, 200);
      final highOut = highQuery.json! as Map<String, dynamic>;
      expect(highOut['total'], 1);
      expect(
        ((highOut['items'] as List).single as Map)['invoiceNumber'],
        'INV-0502',
      );

      // 6. Repli déclaratif intelligent (sans fichier .js) sur CQRS Command & CQRS Query.
      final stubCmd = await _sendHttp(
        httpClient,
        method: 'POST',
        uri: baseUri.replace(path: archiveEp.path),
        jsonBody: const <String, Object?>{'fiscalYear': 2026},
      );
      expect(stubCmd.statusCode, 200);
      final stubCmdOut = stubCmd.json! as Map<String, dynamic>;
      expect(stubCmdOut['executed'], isTrue);
      expect(stubCmdOut['mode'], 'declarative_stub');
      expect(stubCmdOut['useCase'], 'UC-002');
      expect(engine.eventLog.last.name, 'FiscalYearClosed');

      await backendService.create('audit-entries', const <String, Object?>{
        'event': 'YEAR_CLOSED',
        'actor': 'system',
      });
      final stubQuery = await _sendHttp(
        httpClient,
        method: 'GET',
        uri: baseUri.replace(path: searchAuditEp.path),
      );
      expect(stubQuery.statusCode, 200);
      final stubQueryOut = stubQuery.json! as Map<String, dynamic>;
      expect(stubQueryOut['useCase'], 'UC-004');
      expect(stubQueryOut['total'], 1);

      // 7. Vérification du journal de trafic HTTP en direct.
      expect(server.trafficLog, hasLength(8));
      expect(server.trafficLog.first.matchedEndpointId, issueEp.id);
      expect(server.trafficLog.first.statusCode, 400);
      expect(server.trafficLog.last.matchedEndpointId, searchAuditEp.id);
      expect(server.trafficLog.last.statusCode, 200);
    });
  });
}
