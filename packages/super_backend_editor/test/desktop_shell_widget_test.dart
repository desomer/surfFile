/// Tests d'intégration et de widgets du contrôleur et du shell Desktop
/// `SuperBackendEditorApp` / `BackendEditorShell`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_backend_editor/super_backend_editor.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show
        EditorColorTile,
        GeminiStreamEvent,
        VibeAiSpeedMode,
        VibeChatAttachment,
        VibeToolDeclaration;

class _FakeBackendAiService implements BackendEditorAiService {
  const _FakeBackendAiService(this.responseJson);

  final Map<String, Object?> responseJson;

  @override
  Stream<GeminiStreamEvent> streamAssistantTurn({
    required BackendDomainProject project,
    required String userMessage,
    BackendAiTaskKind taskKind = BackendAiTaskKind.generalAssistant,
    String? focusedTargetId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<Map<String, Object?>>? conversationContents,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    bool enforceJsonResponse = true,
  }) async* {
    final encoded = jsonEncode(responseJson);
    yield GeminiStreamEvent(
      deltaText: encoded,
      accumulatedText: encoded,
      isDone: true,
      usedContextCache: true,
    );
  }

  @override
  Future<void> warmUp({VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast}) async {}
}

DomainDesignSpec _buildSampleBillingDesignSpec({
  String invoiceVersion = '1.0.0',
  bool includeCurrencyField = false,
}) {
  return DomainDesignSpec.fromJson(<String, Object?>{
    'format': 'super_spec_forge.domain_design_spec',
    'version': 1,
    'exportedAt': '2026-06-01T10:00:00Z',
    'sourceKind': 'current',
    'domain': <String, Object?>{
      'id': 'dom_billing',
      'domainCode': 'billing',
      'name': 'Facturation',
      'description': 'Domaine de facturation client',
      'isActive': true,
      'techStackId': 'stack_ts_nestjs',
    },
    'environments': <Map<String, Object?>>[
      <String, Object?>{
        'id': 'env_dev',
        'domainId': 'dom_billing',
        'environmentCode': 'dev',
        'name': 'Développement',
        'status': 'active',
      },
    ],
    'systems': <Map<String, Object?>>[
      <String, Object?>{
        'id': 'svc_billing',
        'domainId': 'dom_billing',
        'serviceCode': 'billing-api',
        'name': 'Billing API',
        'kind': 'microservice',
        'isActive': true,
      },
    ],
    'configurations': <Map<String, Object?>>[
      <String, Object?>{
        'id': 'cfg_vat',
        'domainId': 'dom_billing',
        'environmentId': 'env_dev',
        'configKey': 'DEFAULT_VAT_RATE',
        'entryType': 'plainVariable',
        'plainValue': '20',
      },
      <String, Object?>{
        'id': 'cfg_stripe_secret',
        'domainId': 'dom_billing',
        'environmentId': 'env_dev',
        'configKey': 'STRIPE_SECRET_KEY',
        'entryType': 'secret',
        'encryptedValue': 'MUST_NEVER_BE_STORED',
      },
    ],
    'valueObjects': <Map<String, Object?>>[
      <String, Object?>{
        'id': 'vo_amount',
        'scope': 'domain',
        'spec': <String, Object?>{
          'id': 'vo_amount',
          'name': 'Montant positif',
          'technicalName': 'PositiveAmount',
          'kind': 'scalar',
          'primitiveType': 'number',
        },
        'jsonSchema': <String, Object?>{
          'type': 'number',
          'minimum': 0,
        },
      },
    ],
    'contracts': <String, Object?>{
      'dslSource': 'models:\n  invoice: model\n',
      'entries': <Map<String, Object?>>[
        <String, Object?>{
          'entryId': 'node_invoice',
          'name': 'invoice',
          'technicalName': 'Invoice',
          'groupName': 'models',
          'dslType': 'model',
          'title': 'Facture',
          'version': invoiceVersion,
          'objectSpec': <String, Object?>{
            'id': 'node_invoice',
            'name': 'Facture',
            'technicalName': 'Invoice',
            'attributes': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'attr_code',
                'name': 'code',
                'type': 'string',
                'required': true,
              },
              <String, Object?>{
                'id': 'attr_total',
                'name': 'total',
                'type': 'number',
                'required': true,
              },
              if (includeCurrencyField)
                <String, Object?>{
                  'id': 'attr_currency',
                  'name': 'currency',
                  'type': 'string',
                  'required': false,
                },
            ],
          },
          'jsonSchema': <String, Object?>{
            r'$schema': 'https://json-schema.org/draft/2020-12/schema',
            'title': 'Invoice',
            'type': 'object',
            'required': <String>['code', 'total'],
            'properties': <String, Object?>{
              'code': <String, Object?>{'type': 'string', 'minLength': 2},
              'total': <String, Object?>{'type': 'number', 'minimum': 0},
              if (includeCurrencyField)
                'currency': <String, Object?>{'type': 'string'},
            },
          },
          'domainLayer': <String, Object?>{
            'invariants': <Map<String, Object?>>[
              <String, Object?>{
                'code': 'INV-001',
                'description': 'Le montant total doit être positif',
              },
            ],
            'persistencePolicy': <String, Object?>{
              'repositoryPortName': 'InvoiceRepository',
              'concurrencyStrategy': 'optimisticVersion',
              'deletionStrategy': 'softDelete',
            },
          },
        },
      ],
    },
    'useCaseOrchestration': <String, Object?>{
      'useCases': <Map<String, Object?>>[
        <String, Object?>{
          'spec': <String, Object?>{
            'id': 'uc_issue_invoice',
            'code': 'UC-001',
            'name': 'IssueInvoice',
            'title': 'Émettre une facture',
            'version': '1.0.0',
            'boundedContext': 'Billing',
            'cqrsType': 'command',
            'targetAggregate': 'Invoice',
            'emittedEvents': <String>['InvoiceIssued'],
          },
          'inputJsonSchema': <String, Object?>{
            'type': 'object',
            'required': <String>['code', 'total'],
            'properties': <String, Object?>{
              'code': <String, Object?>{'type': 'string'},
              'total': <String, Object?>{'type': 'number', 'minimum': 0},
            },
          },
          'outputJsonSchema': <String, Object?>{
            'type': 'object',
          },
        },
      ],
      'sagas': <Map<String, Object?>>[
        <String, Object?>{
          'id': 'saga_payment',
          'code': 'SAGA-001',
          'name': 'InvoicePaymentSaga',
          'title': 'Saga de règlement facture',
          'version': '1.0.0',
          'coordinationMode': 'orchestration',
          'triggerEvent': 'InvoiceIssued',
          'mermaidDiagram': 'sequenceDiagram\nBilling->>Payment: Charge',
        },
      ],
    },
  });
}

void main() {
  late Directory tempDir;

  Future<void> pumpUi(
    WidgetTester tester, [
    BackendEditorController? controller,
  ]) async {
    await tester.pump();
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (controller == null || !controller.isBusy) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 250));
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sbe_shell_widget_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'renders empty state, imports a domain spec, navigates all 6 sections, seeds data, and applies re-import + AI suggestions',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeAi = _FakeBackendAiService(<String, Object?>{
        'reply': 'Voici deux factures de démonstration.',
        'suggestions': <Map<String, Object?>>[
          <String, Object?>{
            'kind': 'seed_entities',
            'targetId': 'invoices',
            'title': 'Factures de seed',
            'entities': <Map<String, Object?>>[
              <String, Object?>{'code': 'FAC-2026-001', 'total': 1250.0},
              <String, Object?>{'code': 'FAC-2026-002', 'total': 490.5},
            ],
          },
        ],
      });

      final controller = BackendEditorController(
        workspaceStore: BackendWorkspaceStore(tempDir),
        aiService: fakeAi,
        useInMemorySqlite: true,
      );
      await tester.runAsync(() => controller.initialize());

      await tester.pumpWidget(
        SuperBackendEditorApp(controller: controller),
      );
      await pumpUi(tester);

      // 1. État initial vide.
      expect(find.byKey(const ValueKey('shell-empty-state')), findsOneWidget);
      expect(find.text('Bienvenue dans SuperBackendEditor'), findsOneWidget);

      // 2. Import initial du domaine Facturation.
      final specV1 = _buildSampleBillingDesignSpec();
      await tester.runAsync(
        () => controller.commitImport(
          specV1,
          sourceLabel: 'billing.domain-design.json',
          notes: 'Import initial V1',
        ),
      );
      await pumpUi(tester);

      expect(find.byKey(const ValueKey('shell-navigation-rail')), findsOneWidget);
      expect(find.textContaining('SuperBackendEditor › Facturation'), findsOneWidget);
      expect(controller.activeProject?.domainCode, 'billing');
      // Le secret STRIPE_SECRET_KEY ne contient aucune valeur déchiffrée ni chiffrée.
      final stripeCfg = controller.activeProject!.designSpec.configurations
          .firstWhere((c) => c.configKey == 'STRIPE_SECRET_KEY');
      expect(stripeCfg.isSecret, isTrue);
      expect(stripeCfg.plainValue, isNull);

      // 3. Parcours des 6 sections du NavigationRail sans erreur de rendu.
      for (final section in BackendEditorSection.values) {
        await tester.tap(find.byKey(ValueKey('nav-rail-${section.name}')));
        await pumpUi(tester);
        expect(controller.activeSection, section);
        expect(tester.takeException(), isNull);
      }

      // 4. Amorçage de seeds et application d'une suggestion IA.
      await tester.runAsync(
        () => controller.seedCollection('invoices', count: 3),
      );
      expect(controller.collectionRowCounts['invoices'], 3);

      final aiFeedback = await tester.runAsync(
        () => controller.applyAiSuggestion(
          BackendAiSuggestion(
            kind: 'seed_entities',
            targetId: 'invoices',
            title: 'Extra seeds',
            entities: const <Map<String, Object?>>[
              <String, Object?>{'code': 'FAC-AI-100', 'total': 999.0},
            ],
          ),
        ),
      );
      expect(aiFeedback, contains('1 entité(s)'));
      expect(controller.collectionRowCounts['invoices'], 4);
      await pumpUi(tester);

      // 5. Ouverture du volet IA latéral.
      await tester.tap(find.byKey(const ValueKey('shell-toggle-ai-btn')));
      await pumpUi(tester);
      expect(find.byKey(const ValueKey('ai-chat-pane-billing')), findsOneWidget);

      // 6. Prévisualisation et ré-import incrémental V2 (préserve les 4 lignes SQLite !).
      final specV2 = _buildSampleBillingDesignSpec(
        invoiceVersion: '1.1.0',
        includeCurrencyField: true,
      );
      final preview = await tester.runAsync(
        () => controller.prepareImportOrPreview(
          specV2,
          sourceLabel: 'billing-v2.domain-design.json',
        ),
      );
      expect(preview, isNotNull);
      expect(preview!.diff.modifiedCount, greaterThanOrEqualTo(1));

      await tester.runAsync(
        () => controller.commitImport(
          specV2,
          sourceLabel: 'billing-v2.domain-design.json',
          notes: 'Ajout devise',
        ),
      );
      await pumpUi(tester);

      expect(
        controller.activeProject!.designSpec.models.first.version,
        '1.1.0',
      );
      expect(controller.collectionRowCounts['invoices'], 4);
      expect(controller.activeProject!.importHistory.length, 2);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => controller.disposeAsync());
      controller.dispose();
    },
  );

  testWidgets(
    'ImportDomainDesignDialog and ReimportDiffPreviewDialog complete full UI import and incremental re-import flows',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final bundleFileV1 = File('${tempDir.path}${Platform.pathSeparator}v1.json');
      final bundleFileV2 = File('${tempDir.path}${Platform.pathSeparator}v2.json');
      await tester.runAsync(() async {
        await bundleFileV1.writeAsString(
          jsonEncode(_buildSampleBillingDesignSpec().toJson()),
        );
        await bundleFileV2.writeAsString(
          jsonEncode(
            _buildSampleBillingDesignSpec(
              invoiceVersion: '1.2.0',
              includeCurrencyField: true,
            ).toJson(),
          ),
        );
      });

      final workspaceRoot = Directory(
        '${tempDir.path}${Platform.pathSeparator}ws',
      );
      final controller = BackendEditorController(
        workspaceStore: BackendWorkspaceStore(workspaceRoot),
        useInMemorySqlite: true,
      );
      await tester.runAsync(() => controller.initialize());

      await tester.pumpWidget(SuperBackendEditorApp(controller: controller));
      await pumpUi(tester);

      // 1. Ouverture du dialogue d'import depuis l'état vide (mode Collage JSON).
      await tester.tap(find.byKey(const ValueKey('empty-import-design-btn')));
      await pumpUi(tester);

      await tester.tap(find.byKey(const ValueKey('import-mode-paste')));
      await pumpUi(tester);

      final jsonV1Text = await tester.runAsync(bundleFileV1.readAsString);
      await tester.enterText(
        find.byKey(const ValueKey('import-paste-json-field')),
        jsonV1Text!,
      );
      await pumpUi(tester);

      await tester.tap(find.byKey(const ValueKey('confirm-import-domain-btn')));
      await tester.pump();
      await pumpUi(tester, controller);

      expect(controller.activeProject?.domainCode, 'billing');
      expect(
        controller.activeProject?.designSpec.models.first.version,
        '1.0.0',
      );

      // 2. Ré-import V2 déclenchant ReimportDiffPreviewDialog puis confirmation.
      await tester.tap(find.byKey(const ValueKey('shell-import-design-btn')));
      await pumpUi(tester, controller);

      await tester.tap(find.byKey(const ValueKey('import-mode-paste')));
      await pumpUi(tester, controller);

      final jsonV2Text = await tester.runAsync(bundleFileV2.readAsString);
      await tester.enterText(
        find.byKey(const ValueKey('import-paste-json-field')),
        jsonV2Text!,
      );
      await pumpUi(tester, controller);

      await tester.tap(find.byKey(const ValueKey('confirm-import-domain-btn')));
      await tester.pump();
      await pumpUi(tester, controller);

      // Le dialogue d'aperçu différentiel doit être affiché avant application.
      expect(
        find.byKey(const ValueKey('confirm-reimport-diff-btn')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('confirm-reimport-diff-btn')));
      await tester.pump();
      await pumpUi(tester, controller);

      expect(
        controller.activeProject?.designSpec.models.first.version,
        '1.2.0',
      );
      expect(controller.activeProject?.importHistory.length, 2);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => controller.disposeAsync());
      controller.dispose();
    },
  );

  testWidgets(
    'AppBar trailing settings button opens theme settings with system default and live seed color',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = BackendEditorController(
        workspaceStore: BackendWorkspaceStore(tempDir),
        useInMemorySqlite: true,
      );
      await tester.runAsync(() => controller.initialize());

      await tester.pumpWidget(SuperBackendEditorApp(controller: controller));
      await pumpUi(tester);

      // Mode système par défaut.
      final initialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(initialApp.themeMode, ThemeMode.system);

      // Le bouton Paramètres est présent en bout de l'AppBar.
      final settingsFinder = find.byKey(const ValueKey('shell-settings-btn'));
      expect(settingsFinder, findsOneWidget);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      final actionButtons = appBar.actions!
          .whereType<IconButton>()
          .toList(growable: false);
      expect(actionButtons.last.key, const ValueKey('shell-settings-btn'));

      // Ouverture du dialogue Paramètres.
      await tester.tap(settingsFinder);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsOneWidget);
      expect(find.byType(EditorColorTile), findsOneWidget);

      // Changement de mode -> Sombre, puis Clair.
      await tester.tap(find.text('Sombre'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.tap(find.text('Clair'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      // Changement de couleur seed via EditorColorTile.
      const customSeed = Color(0xFFE65100);
      final colorTile = tester.widget<EditorColorTile>(
        find.byType(EditorColorTile),
      );
      colorTile.onChanged(customSeed);
      await tester.pumpAndSettle();

      final updatedApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(
        updatedApp.theme!.colorScheme.primary,
        ColorScheme.fromSeed(
          seedColor: customSeed,
          brightness: Brightness.light,
        ).primary,
      );

      // Réinitialisation -> retour au mode Système et à la couleur seed par défaut.
      await tester.tap(find.byKey(const ValueKey('theme-settings-reset-btn')));
      await tester.pumpAndSettle();

      final resetApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(resetApp.themeMode, ThemeMode.system);
      expect(
        resetApp.theme!.colorScheme.primary,
        ColorScheme.fromSeed(
          seedColor: SuperBackendEditorApp.defaultSeedColor,
          brightness: Brightness.light,
        ).primary,
      );

      await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => controller.disposeAsync());
      controller.dispose();
    },
  );
}
