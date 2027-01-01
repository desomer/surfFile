import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/ai/spec_ai_service.dart';
import 'package:super_spec_forge/models/collab/workshop_collab_session.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/business_rule_spec.dart';
import 'package:super_spec_forge/models/company_glossary.dart';
import 'package:super_spec_forge/models/contract_stage.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/enterprise_rate_card.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_forge_stage.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/models/ux/ux_forge_spec.dart';
import 'package:super_spec_forge/models/ux/ux_navigation_spec.dart';
import 'package:super_spec_forge/models/ux/ux_screen_spec.dart';
import 'package:super_spec_forge/services/adr_catalog_store.dart';
import 'package:super_spec_forge/services/company_glossary_store.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/enterprise_rate_card_store.dart';
import 'package:super_spec_forge/services/figma_frame_reader.dart';
import 'package:super_spec_forge/services/figma_token_store.dart';
import 'package:super_spec_forge/services/model_dictionary_store.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/collab/workshop_collab_dialog.dart';
import 'package:super_spec_forge/widgets/design/frontend/design_system_components_view.dart';
import 'package:super_spec_forge/widgets/design/frontend/frontend_screens_views_view.dart';

/// PNG 1×1 transparent valide pour les tests de rendu `Image.file` et d'attachement IA.
final Uint8List _validOnePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore(super.rootDirectory);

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
      const <SpecProjectSummary>[];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore(super.rootDirectory, [DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty;

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore(super.rootDirectory);

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async =>
      const <SpecChatMessage>[];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore(super.rootDirectory);

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore(super.rootDirectory);

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore(super.rootDirectory);

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async =>
      const <SpecChatMessage>[];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _RecordedAiTurn {
  const _RecordedAiTurn({
    required this.prompt,
    required this.attachments,
    required this.systemInstruction,
  });

  final String prompt;
  final List<VibeChatAttachment> attachments;
  final String? systemInstruction;
}

class _FakeFrontendAiService implements SpecAiService {
  _FakeFrontendAiService({required this.responseBuilder});

  final Map<String, Object?> Function(
    String prompt,
    List<VibeChatAttachment> attachments,
  )
  responseBuilder;

  final List<_RecordedAiTurn> recordedTurns = <_RecordedAiTurn>[];

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}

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
  }) async* {
    recordedTurns.add(
      _RecordedAiTurn(
        prompt: prompt,
        attachments: List<VibeChatAttachment>.unmodifiable(attachments),
        systemInstruction: systemInstructionOverride,
      ),
    );
    final payload = jsonEncode(responseBuilder(prompt, attachments));
    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

Future<void> _pumpWithRealIo(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

SpecForgeController _createTestController({
  required Directory workspaceDir,
  required DomainCatalog initialCatalog,
  required SpecAiService aiService,
}) {
  return SpecForgeController(
    store: _MemorySpecProjectStore(workspaceDir),
    domainCatalogStore: _MemoryDomainCatalogStore(workspaceDir, initialCatalog),
    glossaryStore: _MemoryCompanyGlossaryStore(workspaceDir),
    modelDictionaryStore: _MemoryModelDictionaryStore(workspaceDir),
    enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(workspaceDir),
    adrCatalogStore: _MemoryAdrCatalogStore(workspaceDir),
    aiService: aiService,
    initialQuestioningLevel: VibeQuestioningLevel.none,
  );
}

void main() {
  testWidgets('même focus des écrans pour le chat, Party Mode et Élicitation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tempDir = Directory.systemTemp.createTempSync('ssf_fe_scope_');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final domain = FunctionalDomain(
      id: 'dom_sales',
      domainCode: 'sales',
      name: 'Ventes',
      frontendDesign: FrontendDesignSpec(
        screens: [
          for (final (id, app) in [
            ('Orders', 'web'),
            ('Invoices', 'web'),
            ('Archive', 'web'),
            ('MobileHome', 'mobile'),
          ])
            FrontendScreenDesignSpec(
              id: 'scr_$id',
              technicalName: '${id}Screen',
              name: id,
              applicationId: app,
            ),
        ],
      ),
    );
    final fakeAi = _FakeFrontendAiService(
      responseBuilder: (_, _) => {'message': 'Décisions traitées.'},
    );
    const web = Microservice(
      id: 'web',
      domainId: 'dom_sales',
      serviceCode: 'web',
      name: 'Portail Web',
      kind: DomainSystemKind.webFront,
    );
    const mobile = Microservice(
      id: 'mobile',
      domainId: 'dom_sales',
      serviceCode: 'mobile',
      name: 'Portail Mobile',
      kind: DomainSystemKind.mobileApp,
    );
    final controller = _createTestController(
      workspaceDir: tempDir,
      initialCatalog: DomainCatalog(
        domains: [domain],
        microservices: const [web, mobile],
      ),
      aiService: fakeAi,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FrontendScreensViewsView(
            controller: controller,
            initialScreenId: 'scr_Orders',
          ),
        ),
      ),
    );
    const prefix = 'frontend-chat-screensAndForms';
    Finder key(String value) => find.byKey(ValueKey(value));
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final party = key('$prefix-party-mode-btn');
    final elicitation = key('$prefix-elicitation-menu-btn');
    final orders = key('front-screen-focus-scr_Orders');
    final invoices = key('front-screen-focus-scr_Invoices');
    final workshop = find.byType(WorkshopCollabDialog);
    final summary = find.textContaining('Focus IA (2)');

    await tap(key('frontend-app-scope-selector'));
    await tap(find.text('${web.name} (${web.kind.shortLabel})').last);
    expect(
      find.descendant(
        of: orders,
        matching: find.byIcon(Icons.center_focus_weak_outlined),
      ),
      findsOneWidget,
    );
    await tap(orders);
    await tap(invoices);
    expect(
      find.descendant(
        of: orders,
        matching: find.byIcon(Icons.center_focus_strong_rounded),
      ),
      findsOneWidget,
    );
    expect(summary, findsOneWidget);
    await tap(key('front-screen-item-scr_Archive'));
    expect(summary, findsOneWidget);
    expect(
      tester.widget<Text>(key('$prefix-scope-subtitle')).data,
      contains('Archive'),
    );
    await tester.enterText(key('$prefix-input'), 'Compare ces écrans.');
    await tap(key('$prefix-send'));
    final chatPrompt = fakeAi.recordedTurns.single.prompt;
    expect(chatPrompt, contains('id: scr_Orders'));
    expect(chatPrompt, contains('id: scr_Invoices'));
    expect(chatPrompt, isNot(contains('scr_Archive')));
    expect(chatPrompt, isNot(contains('scr_MobileHome')));

    await tap(party);
    final partyDialog = tester.widget<WorkshopCollabDialog>(workshop);
    expect(partyDialog.initialMode, WorkshopCollabMode.partyMode);
    final partyPrompt =
        partyDialog.target.contextInspectionBuilder()!.preview.prompt;
    expect(partyPrompt, contains('id: scr_Orders'));
    expect(partyPrompt, contains('id: scr_Invoices'));
    expect(partyPrompt, isNot(contains('scr_MobileHome')));
    expect(partyPrompt, isNot(contains('scr_Archive')));
    expect(partyPrompt, isNot(contains('FOCUS ACTUEL')));
    await tap(key('workshop-collab-close-btn'));

    await tap(elicitation);
    await tap(find.text('Toutes les lentilles (10+) & multi-sélection…'));
    final elicitationDialog = tester.widget<WorkshopCollabDialog>(workshop);
    expect(elicitationDialog.initialMode, WorkshopCollabMode.elicitation);
    expect(elicitationDialog.target.scopeKey, partyDialog.target.scopeKey);
    final target = elicitationDialog.target;
    await tap(key('workshop-collab-close-btn'));

    await target.onApplyToNativeAgent!('Applique les décisions.');
    expect(fakeAi.recordedTurns.last.prompt, contains('id: scr_Invoices'));
    expect(fakeAi.recordedTurns.last.prompt, isNot(contains('scr_Archive')));
    await tester.pumpAndSettle();

    final ordersChip = key('$prefix-focus-chip-scr_Orders');
    final invoicesChip = key('$prefix-focus-chip-scr_Invoices');
    expect(ordersChip, findsOneWidget);
    expect(invoicesChip, findsOneWidget);
    await tap(
      find.descendant(
        of: ordersChip,
        matching: find.byTooltip('Retirer du focus IA'),
      ),
    );
    expect(ordersChip, findsNothing);
    expect(invoicesChip, findsOneWidget);
    expect(find.byTooltip('Cibler Orders dans le focus IA'), findsOneWidget);
    await tap(find.text('Tout retirer'));
    expect(key('$prefix-focus-bar'), findsNothing);
    await tap(orders);

    await tap(key('frontend-app-scope-selector'));
    await tap(find.text('${mobile.name} (${mobile.kind.shortLabel})').last);
    expect(key('$prefix-focus-bar'), findsNothing);
    expect(
      find.descendant(
        of: key('front-screen-focus-scr_MobileHome'),
        matching: find.byIcon(Icons.center_focus_weak_outlined),
      ),
      findsNothing,
    );
  });

  testWidgets('lit la frame Figma et la joint uniquement au chat de son écran', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final tempDir = Directory.systemTemp.createTempSync('ssf_figma_frame_');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final secretFile = File.fromUri(
      tempDir.uri.resolve('.local/figma_token.enc'),
    );
    final domain = FunctionalDomain(
      id: 'dom_figma',
      domainCode: 'figma',
      name: 'Maquettes',
      frontendDesign: FrontendDesignSpec(
        screens: [
          FrontendScreenDesignSpec(
            id: 'scr_figma',
            code: 'SCR-001',
            technicalName: 'OrdersScreen',
            name: 'Commandes',
            figmaRef: FigmaNodeReference.fromUrl(
              'https://www.figma.com/design/MainKey/branch/BranchKey/Orders?node-id=12-34',
            ),
          ),
          FrontendScreenDesignSpec(
            id: 'scr_other',
            code: 'SCR-002',
            technicalName: 'OtherScreen',
            name: 'Autre écran',
          ),
        ],
      ),
    );
    final fakeAi = _FakeFrontendAiService(
      responseBuilder: (_, _) => {'message': 'Maquette reçue.'},
    );
    final controller = _createTestController(
      workspaceDir: tempDir,
      initialCatalog: DomainCatalog(domains: [domain]),
      aiService: fakeAi,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final requests = <Uri>[];
    var expectedToken = 'valid-test-token';
    String? figmaError;
    const imageUrl =
        'https://figma-alpha-api.s3.us-west-2.amazonaws.com/images/test';
    final client = MockClient((request) async {
      requests.add(request.url);
      if (request.url.host == 'api.figma.com') {
        expect(request.headers['x-figma-token'], expectedToken);
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/images/BranchKey');
        expect(request.url.queryParameters, {'ids': '12:34', 'format': 'png'});
        if (figmaError case final error?) {
          return http.Response(jsonEncode({'err': error, 'status': 403}), 403);
        }
        return http.Response('{"images":{"12:34":"$imageUrl"}}', 200);
      }
      expect(request.url.toString(), imageUrl);
      expect(request.headers.containsKey('x-figma-token'), isFalse);
      return http.Response.bytes(_validOnePixelPng, 200);
    });
    addTearDown(client.close);
    Future<void> openPage() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FrontendScreensViewsView(
            controller: controller,
            initialScreenId: 'scr_figma',
            figmaFrameReader: FigmaFrameReader(client: client),
          ),
        ),
      ),
    );
    await openPage();
    await tester.pumpAndSettle();

    Finder key(String value) => find.byKey(ValueKey(value));
    Future<void> tap(String value, {bool disk = false}) async {
      final target = key(value);
      await tester.ensureVisible(target);
      await tester.tap(target);
      if (disk) {
        await _pumpWithRealIo(tester);
      } else {
        await tester.pumpAndSettle();
      }
    }

    Future<void> enterToken(String token) async {
      final field = key('front-screen-figma-token-field');
      expect(tester.widget<TextField>(field).obscureText, isTrue);
      await tester.enterText(field, token);
      await tester.pump();
      await tap('front-screen-figma-token-submit', disk: true);
    }

    await tap('front-screen-tab-mockups');
    expect(requests, isEmpty);
    await tap('front-screen-figma-load-btn', disk: true);
    await enterToken(expectedToken);
    expect(key('front-screen-figma-preview'), findsOneWidget);
    expect(requests, hasLength(2));
    final encrypted = secretFile.readAsStringSync();
    expect(encrypted, isNot(contains(expectedToken)));
    final otherStore = FigmaTokenStore(
      Directory.fromUri(tempDir.uri.resolve('other-workspace/')),
    );
    final otherToken = await tester.runAsync(otherStore.load);
    expect(otherToken, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await openPage();
    await tester.pumpAndSettle();
    await tap('front-screen-tab-mockups');
    await tap('front-screen-figma-load-btn', disk: true);
    expect(key('front-screen-figma-token-field'), findsNothing);
    expect(key('front-screen-figma-preview'), findsOneWidget);
    expect(requests, hasLength(4));

    figmaError = 'Permission denied';
    await tap('front-screen-figma-load-btn', disk: true);
    expect(find.textContaining('Accès Figma refusé.'), findsOneWidget);
    expect(secretFile.readAsStringSync(), encrypted);

    figmaError = 'Invalid token';
    await tap('front-screen-figma-load-btn', disk: true);
    expect(find.textContaining('Jeton Figma expiré'), findsOneWidget);
    expect(key('front-screen-figma-preview'), findsNothing);
    expect(secretFile.existsSync(), isFalse);
    expect(requests, hasLength(6));

    expectedToken = 'replacement-test-token';
    figmaError = null;
    await tap('front-screen-figma-load-btn', disk: true);
    await enterToken(expectedToken);
    expect(key('front-screen-figma-preview'), findsOneWidget);
    expect(fakeAi.recordedTurns, isEmpty);
    expect(requests, hasLength(8));
    expect(secretFile.readAsStringSync(), isNot(contains(expectedToken)));

    await tap('front-screen-figma-attach-btn');
    const prefix = 'frontend-chat-screensAndForms';
    final chip = key('$prefix-pending-attachment-0');
    expect(chip, findsOneWidget);
    expect(fakeAi.recordedTurns, isEmpty);
    await tap('front-screen-item-scr_other');
    expect(chip, findsNothing);
    await tap('front-screen-item-scr_figma');
    expect(chip, findsOneWidget);

    await tester.enterText(key('$prefix-input'), 'Décris la maquette.');
    await tap('$prefix-send');
    expect(chip, findsNothing);
    final turn = fakeAi.recordedTurns.single;
    expect(turn.attachments.single.bytes, _validOnePixelPng);
    expect(turn.attachments.single.mimeType, 'image/png');
    expect(turn.prompt, contains('Décris la maquette.'));
    expect(turn.prompt, contains('- id: scr_figma'));
    expect(turn.prompt, isNot(contains(expectedToken)));
    expect(
      controller.frontendDesignForDomain(domain.id).screens.first.mockups,
      isEmpty,
    );
  });

  group('Frontend Design Lot 2 — Vues UI & Chat IA', () {
    testWidgets(
      'DesignSystemComponentsView : Tokens, Bibliothèque Figma (fileKey/nodeId live & ouverture URL), CRUD Composants, jalons ContractStage et Chat IA',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1500, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final tempDir = Directory.systemTemp.createTempSync(
          'ssf_fe_ds_widget_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        const domain = FunctionalDomain(
          id: 'dom_sales',
          domainCode: 'sales',
          name: 'Ventes B2B',
        );
        const webApp = Microservice(
          id: 'svc_sales_web',
          domainId: 'dom_sales',
          serviceCode: 'sales-web',
          name: 'Portail Ventes Web',
          kind: DomainSystemKind.webFront,
        );
        const mobileApp = Microservice(
          id: 'svc_sales_mobile',
          domainId: 'dom_sales',
          serviceCode: 'sales-mobile',
          name: 'App Ventes Mobile',
          kind: DomainSystemKind.mobileApp,
        );

        final fakeAi = _FakeFrontendAiService(
          responseBuilder: (prompt, attachments) => <String, Object?>{
            'message': 'Composant OrderFilterBar généré avec succès.',
            'askUser': null,
            'specPatch': <String, Object?>{
              'upsertComponents': <Object?>[
                <String, Object?>{
                  'id': 'comp_ai_filter_bar',
                  'technicalName': 'OrderFilterBar',
                  'name': 'Barre de filtres commandes',
                  'atomicLevel': 'organism',
                  'variants': <Object?>['expanded', 'compact'],
                  'emittedEvents': <Object?>['onFilterChanged'],
                  'testKeyPattern': 'order-filter-bar',
                },
              ],
            },
          },
        );

        final controller = _createTestController(
          workspaceDir: tempDir,
          initialCatalog: DomainCatalog(
            domains: const <FunctionalDomain>[domain],
            microservices: const <Microservice>[webApp, mobileApp],
          ),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        final launchedUrls = <String>[];

        const sampleGetDesignMd = '''
---
name: Imported-DS
colors:
  primary: "#ff385c"
  ink: "#222222"
rounded:
  md: 14px
  full: 9999px
spacing:
  xs: 4px
  lg: 24px
typography:
  display-xl:
    fontFamily: "'Airbnb Cereal VF', sans-serif"
    fontSize: 28px
    fontWeight: 700
---

## Overview
Marketplace lumineuse centrée sur la photo.

## Elevation
Ombre unique au survol.

## Known Gaps
Pas de mode sombre V1.
''';

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DesignSystemComponentsView(
                controller: controller,
                pickAttachments: () async => <VibeChatAttachment>[
                  VibeChatAttachment(
                    name: 'DESIGN.md',
                    mimeType: 'text/markdown',
                    bytes: Uint8List.fromList(utf8.encode(sampleGetDesignMd)),
                  ),
                ],
                urlLauncher: (url) async {
                  launchedUrls.add(url);
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('design-system-components-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('frontend-app-scope-selector')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Fondations visuelles'),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('front-ds-design-md-card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('front-ds-tokens-json-card')),
          findsOneWidget,
        );
        expect(
          find.text('Figma — Source visuelle officielle'),
          findsOneWidget,
        );

        // 1a. Import unifié getdesign.md -> alimente DESIGN.md ET TOKENS.json.
        await tester.tap(
          find.byKey(const ValueKey('front-ds-design-md-import-btn')),
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        var savedTokens = controller.frontendDesignForDomain(domain.id).tokens;
        expect(savedTokens.primaryHex, '#FF385C');
        expect(savedTokens.colorTokens['ink'], '#222222');
        expect(savedTokens.radiusTokens['full'], '9999px');
        expect(savedTokens.fontFamily, 'Airbnb Cereal VF');
        expect(
          savedTokens.visualThemeOverview,
          contains('Marketplace lumineuse'),
        );
        expect(savedTokens.depthAndElevation, contains('Ombre unique'));
        expect(savedTokens.knownGaps, contains('Pas de mode sombre V1'));

        // 1b. Édition manuelle des sections DESIGN.md et sauvegarde.
        await tester.enterText(
          find.byKey(const ValueKey('front-ds-design-md-ux-rules-field')),
          '- Un seul CTA primaire par écran',
        );
        await tester.enterText(
          find.byKey(const ValueKey('front-ds-design-md-a11y-rules-field')),
          '- Contraste WCAG 2.2 AA >= 4.5:1',
        );
        await tester.enterText(
          find.byKey(const ValueKey('front-ds-design-md-responsive-field')),
          '- Desktop >= 1200px : Master-Detail',
        );
        final dosDontsField = find.byKey(
          const ValueKey('front-ds-design-md-dos-donts-field'),
        );
        await tester.ensureVisible(dosDontsField);
        await tester.pumpAndSettle();
        await tester.enterText(dosDontsField, '- Don’t : aucun hex en dur');
        final saveDesignMdBtn = find.byKey(
          const ValueKey('front-ds-design-md-save-btn'),
        );
        await tester.ensureVisible(saveDesignMdBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveDesignMdBtn);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        savedTokens = controller.frontendDesignForDomain(domain.id).tokens;
        expect(savedTokens.uxRules, '- Un seul CTA primaire par écran');
        expect(
          savedTokens.accessibilityRules,
          '- Contraste WCAG 2.2 AA >= 4.5:1',
        );
        expect(
          savedTokens.responsiveConventions,
          '- Desktop >= 1200px : Master-Detail',
        );
        expect(savedTokens.dosAndDonts, '- Don’t : aucun hex en dur');

        // 1c. Édition de TOKENS.json (couleurs, espacements, typographie) + ajout d'un token couleur et sauvegarde.
        final primaryHexField = find.byKey(
          const ValueKey('front-ds-primary-hex-field'),
        );
        await tester.ensureVisible(primaryHexField);
        await tester.pumpAndSettle();
        await tester.enterText(primaryHexField, '#1D4ED8');
        final fontField = find.byKey(
          const ValueKey('front-ds-font-family-field'),
        );
        await tester.ensureVisible(fontField);
        await tester.pumpAndSettle();
        await tester.enterText(fontField, 'Plus Jakarta Sans');
        final spacingField = find.byKey(
          const ValueKey('front-ds-spacing-field'),
        );
        await tester.ensureVisible(spacingField);
        await tester.pumpAndSettle();
        await tester.enterText(spacingField, '4');
        final saveTokensBtn = find.byKey(
          const ValueKey('front-ds-save-tokens-btn'),
        );
        await tester.ensureVisible(saveTokensBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveTokensBtn);
        await tester.pumpAndSettle();
        // Laisse expirer le SnackBar flottant afin qu'il ne masque pas le bas de l'écran.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        savedTokens = controller.frontendDesignForDomain(domain.id).tokens;
        expect(savedTokens.primaryHex, '#1D4ED8');
        expect(savedTokens.fontFamily, 'Plus Jakarta Sans');
        expect(savedTokens.spacingUnitPx, 4);

        final addColorBtn = find.byKey(
          const ValueKey('front-ds-add-color-token-btn'),
        );
        await tester.ensureVisible(addColorBtn);
        await tester.pumpAndSettle();
        await tester.tap(addColorBtn);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('front-ds-token-dialog-key')),
          'surface',
        );
        await tester.enterText(
          find.byKey(const ValueKey('front-ds-token-dialog-value')),
          '#f8fafc',
        );
        await tester.tap(
          find.byKey(const ValueKey('front-ds-token-dialog-save-btn')),
        );
        await tester.pumpAndSettle();

        savedTokens = controller.frontendDesignForDomain(domain.id).tokens;
        expect(savedTokens.colorTokens['surface'], '#F8FAFC');

        // 2. Référence Figma (source visuelle officielle) : badges live fileKey/nodeId, sauvegarde et lancement externe.
        const figmaLibraryUrl =
            'https://www.figma.com/design/LibKey99/UI-Kit?node-id=10-25';
        final figmaUrlField = find.byKey(
          const ValueKey('front-ds-library-figma-url-field'),
        );
        await tester.ensureVisible(figmaUrlField);
        await tester.pumpAndSettle();
        await tester.enterText(figmaUrlField, figmaLibraryUrl);
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey('front-ds-library-figma-file-key-badge'),
            ),
            matching: find.text('fileKey: LibKey99'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey('front-ds-library-figma-node-id-badge'),
            ),
            matching: find.text('nodeId: 10:25'),
          ),
          findsOneWidget,
        );

        final figmaSaveBtn = find.byKey(
          const ValueKey('front-ds-library-figma-save-btn'),
        );
        await tester.ensureVisible(figmaSaveBtn);
        await tester.pumpAndSettle();
        await tester.tap(figmaSaveBtn);
        await tester.pumpAndSettle();

        savedTokens = controller.frontendDesignForDomain(domain.id).tokens;
        expect(savedTokens.figmaLibrary, isNotNull);
        expect(savedTokens.figmaLibrary!.fileKey, 'LibKey99');
        expect(savedTokens.figmaLibrary!.nodeId, '10:25');

        final figmaOpenBtn = find.byKey(
          const ValueKey('front-ds-library-figma-open-btn'),
        );
        await tester.ensureVisible(figmaOpenBtn);
        await tester.pumpAndSettle();
        await tester.tap(figmaOpenBtn);
        await tester.pumpAndSettle();
        expect(launchedUrls, <String>[figmaLibraryUrl]);

        // 3. Bascule sur l'onglet « Composants UI », aide Atomic Design, création manuelle et génération via Chat IA.
        await tester.tap(find.byKey(const ValueKey('front-ds-tab-components')));
        await tester.pumpAndSettle();

        // Ouvre et vérifie la boîte d'aide Atome / Molécule / Organisme / Template.
        await tester.tap(
          find.byKey(const ValueKey('front-ds-atomic-help-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('front-ds-atomic-help-dialog')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Atome → Molécule → Organisme → Template'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('front-ds-atomic-help-close-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('front-ds-atomic-help-dialog')),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey('front-ds-add-component-btn')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('front-comp-dialog-name')),
          'Badge statut commande',
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('front-comp-dialog-tech-name')),
          'OrderStatusBadge',
        );
        await tester.enterText(
          find.byKey(const ValueKey('front-comp-dialog-variants')),
          'draft, validated',
        );
        await tester.tap(
          find.byKey(const ValueKey('front-comp-dialog-save-btn')),
        );
        await tester.pumpAndSettle();

        final manualComp = controller
            .frontendDesignForDomain(domain.id)
            .components
            .singleWhere((c) => c.technicalName == 'OrderStatusBadge');
        expect(
          find.byKey(ValueKey('front-comp-item-${manualComp.id}')),
          findsOneWidget,
        );

        // Génération d'un second composant via le volet FrontendDesignChatPane.
        await tester.enterText(
          find.byKey(const ValueKey('frontend-chat-designSystem-input')),
          'Ajoute un organisme de filtrage des commandes.',
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('frontend-chat-designSystem-send')),
        );
        await tester.pumpAndSettle();

        expect(fakeAi.recordedTurns, hasLength(1));
        expect(
          find.byKey(const ValueKey('front-comp-item-comp_ai_filter_bar')),
          findsOneWidget,
        );

        // Sélectionne OrderFilterBar et cycle son jalon ContractStage.design (pending -> inProgress -> done).
        await tester.tap(
          find.byKey(const ValueKey('front-comp-item-comp_ai_filter_bar')),
        );
        await tester.pumpAndSettle();

        final designStageBtn = find.byKey(
          const ValueKey('front-comp-stage-comp_ai_filter_bar-design'),
        );
        await tester.ensureVisible(designStageBtn);
        await tester.tap(designStageBtn);
        await tester.pumpAndSettle();
        expect(
          controller
              .frontendDesignForDomain(domain.id)
              .componentById('comp_ai_filter_bar')!
              .statusOf(ContractStage.design),
          ContractStatus.inProgress,
        );

        await tester.tap(designStageBtn);
        await tester.pumpAndSettle();
        expect(
          controller
              .frontendDesignForDomain(domain.id)
              .componentById('comp_ai_filter_bar')!
              .statusOf(ContractStage.design),
          ContractStatus.done,
        );
      },
    );

    testWidgets(
      'FrontendScreensViewsView : Sélecteur d’applicatif Front, Promotion 1-clic Spec UX, 4 sous-onglets, Maquette locale & Analyse visuelle IA',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1500, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final tempDir = Directory.systemTemp.createTempSync(
          'ssf_fe_screens_widget_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        const domain = FunctionalDomain(
          id: 'dom_orders',
          domainCode: 'orders',
          name: 'Commandes',
        );
        const webApp = Microservice(
          id: 'svc_orders_web',
          domainId: 'dom_orders',
          serviceCode: 'orders-web',
          name: 'Front Web',
          kind: DomainSystemKind.webFront,
        );
        const mobileApp = Microservice(
          id: 'svc_orders_mobile',
          domainId: 'dom_orders',
          serviceCode: 'orders-mobile',
          name: 'App Mobile',
          kind: DomainSystemKind.mobileApp,
        );

        final fakeAi = _FakeFrontendAiService(
          responseBuilder: (prompt, attachments) => <String, Object?>{
            'message': 'Maquette analysée : états visuels et notes responsive enrichis.',
            'askUser': null,
            'specPatch': <String, Object?>{
              'upsertScreens': <Object?>[
                <String, Object?>{
                  'code': 'SCR-010',
                  'name': 'Saisie nouvelle commande',
                  'loadingState':
                      'Skeleton 4 champs extrait de la maquette PNG',
                  'emptyState': 'Formulaire vierge prérempli client actif',
                  'errorState': 'Bannière erreur inline + focus premier champ',
                  'responsiveNotes':
                      '2 colonnes Desktop >= 1200px, 1 colonne empilée Mobile.',
                },
              ],
            },
          },
        );

        final controller = _createTestController(
          workspaceDir: tempDir,
          initialCatalog: DomainCatalog(
            domains: const <FunctionalDomain>[domain],
            microservices: const <Microservice>[webApp, mobileApp],
          ),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        // Crée un projet actif contenant un thème visuel UX, un objet métier,
        // une règle RG-001 et un écran UX avec zones et section de formulaire.
        await controller.createProjectFromIdea(
          idea: 'Prise de commande B2B',
          name: 'OrdersPortal',
          autoKickoff: false,
        );
        final orderObject = BusinessObjectSpec(
          id: 'obj_order',
          name: 'Commande client',
          technicalName: 'CustomerOrder',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_email',
              name: 'customerEmail',
              type: BusinessAttributeType.valueObject,
              valueObjectId: 'EmailAddress',
              required: true,
              constraints: 'RFC 5322',
            ),
            BusinessAttribute(
              id: 'attr_qty',
              name: 'itemQuantity',
              type: BusinessAttributeType.integer,
              required: true,
            ),
          ],
        );
        final ruleEmail = BusinessRuleSpec(
          id: 'rule_email',
          code: 'RG-001',
          title: 'Courriel client vérifié',
          targetObjectIds: const <String>['obj_order'],
          targetAttributes: const <String>['CustomerOrder.customerEmail'],
          errorMessage: 'Courriel valide obligatoire.',
        );
        final seededUxSpec = UxForgeSpec(
          navigation: UxNavigationSpec(
            visualTheme: const UxVisualThemeSeed(
              accentHex: '#0D9488',
              themeMode: 'dark',
              fontFamily: 'Plus Jakarta Sans',
              density: UxDensityProfile.comfortable,
            ),
            routes: <UxRouteNode>[
              UxRouteNode(
                id: 'route_order_new',
                path: '/orders/new',
                title: 'Nouvelle commande',
              ),
            ],
          ),
          screens: <UxScreenSpec>[
            UxScreenSpec(
              id: 'ux_scr_order_new',
              code: 'SCR-010',
              name: 'Saisie nouvelle commande',
              routeId: 'route_order_new',
              pattern: UxScreenPattern.form,
              primaryObjectId: 'obj_order',
              zones: <UxScreenZoneSpec>[
                UxScreenZoneSpec(
                  zone: UxLayoutZoneName.north,
                  slots: <UxZoneWidgetSlot>[
                    UxZoneWidgetSlot(
                      id: 'slot_banner',
                      title: 'Bandeau plafond encours',
                      kind: UxWidgetKind.statusBanner,
                      businessObjectId: 'obj_order',
                    ),
                  ],
                ),
                UxScreenZoneSpec(
                  zone: UxLayoutZoneName.center,
                  slots: <UxZoneWidgetSlot>[
                    UxZoneWidgetSlot(
                      id: 'slot_order_form',
                      title: 'Formulaire commande',
                      kind: UxWidgetKind.formSection,
                      businessObjectId: 'obj_order',
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
        await controller.updateProject(
          controller.project!.copyWith(
            businessObjects: <BusinessObjectSpec>[orderObject],
            businessRules: <BusinessRuleSpec>[ruleEmail],
            uxSpec: seededUxSpec,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FrontendScreensViewsView(
                controller: controller,
                pickAttachments: () async => <VibeChatAttachment>[
                  VibeChatAttachment(
                    name: 'order-form-mockup.png',
                    mimeType: 'image/png',
                    bytes: _validOnePixelPng,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('frontend-screens-views-view')),
          findsOneWidget,
        );

        // 1. Sélectionne l'applicatif « Front Web » dans frontend-app-scope-selector.
        await tester.tap(
          find.byKey(const ValueKey('frontend-app-scope-selector')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('${webApp.name} (${webApp.kind.shortLabel})').last,
        );
        await tester.pumpAndSettle();

        // 2. Clique « Importer depuis Spec UX » et vérifie le rattachement à webApp.id.
        await tester.tap(
          find.byKey(const ValueKey('front-screens-promote-ux-btn')),
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        var feSpec = controller.frontendDesignForDomain(domain.id);
        expect(feSpec.tokens.primaryHex, '#0D9488');
        expect(feSpec.screens, hasLength(1));
        final promotedScreen = feSpec.screens.single;
        expect(promotedScreen.applicationId, webApp.id);
        expect(promotedScreen.code, 'SCR-010');
        expect(promotedScreen.slots, hasLength(2));
        expect(promotedScreen.formFields, isNotEmpty);
        expect(
          find.byKey(ValueKey('front-screen-item-${promotedScreen.id}')),
          findsOneWidget,
        );

        // Bascule sur l'autre applicatif exclusif « App Mobile » : l'écran Web est masqué,
        // tandis qu'un écran partagé (applicationId == null) reste visible partout.
        await tester.tap(
          find.byKey(const ValueKey('frontend-app-scope-selector')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('${mobileApp.name} (${mobileApp.kind.shortLabel})').last,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('front-screen-item-${promotedScreen.id}')),
          findsNothing,
        );

        await controller.upsertFrontendScreen(
          domain.id,
          FrontendScreenDesignSpec(
            id: 'scr_shared_login',
            code: 'SCR-000',
            technicalName: 'SharedAuthScreen',
            name: 'Authentification SSO partagée',
            routePath: '/login',
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('front-screen-item-scr_shared_login')),
          findsOneWidget,
        );

        // Revient sur « Front Web » et sélectionne l'écran promu SCR-010.
        await tester.tap(
          find.byKey(const ValueKey('frontend-app-scope-selector')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('${webApp.name} (${webApp.kind.shortLabel})').last,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey('front-screen-item-${promotedScreen.id}')),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(
                find.byKey(
                  const ValueKey('frontend-chat-screensAndForms-scope-subtitle'),
                ),
              )
              .data,
          startsWith('Focus : SCR-010 · Saisie nouvelle commande'),
        );

        // 3. Inspecte les 4 sous-onglets de l'écran.
        // Sous-onglet 1 : Composition & Zones (actif par défaut)
        expect(find.text('Bandeau plafond encours'), findsOneWidget);
        expect(find.text('Formulaire commande'), findsOneWidget);

        // Sous-onglet 2 : Formulaires & Règles
        final formsTab = find.byKey(const ValueKey('front-screen-tab-forms'));
        await tester.ensureVisible(formsTab);
        await tester.pumpAndSettle();
        await tester.tap(formsTab);
        await tester.pumpAndSettle();
        expect(find.text('(customerEmail)'), findsOneWidget);
        expect(find.text('RG-001'), findsOneWidget);
        expect(find.text('EmailAddress'), findsOneWidget);

        // Sous-onglet 3 : 4 États & Responsive
        final statesTab = find.byKey(const ValueKey('front-screen-tab-states'));
        await tester.ensureVisible(statesTab);
        await tester.pumpAndSettle();
        await tester.tap(statesTab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('front-screen-loading-state-field')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('front-screen-responsive-notes-field')),
          findsOneWidget,
        );

        // Sous-onglet 4 : Maquettes & Figma
        final mockupsTab = find.byKey(
          const ValueKey('front-screen-tab-mockups'),
        );
        expect(find.text('Maquettes & Figma (0)'), findsOneWidget);
        await tester.ensureVisible(mockupsTab);
        await tester.pumpAndSettle();
        await tester.tap(mockupsTab);
        await tester.pumpAndSettle();

        final listSplitter = find.byKey(
          const ValueKey('front-screens-list-split-handle'),
        );
        final screenFilter = find.byKey(
          const ValueKey('front-screens-search-field'),
        );
        final initialWidth = tester.getSize(screenFilter).width;
        await tester.drag(listSplitter, const Offset(120, 0));
        await tester.pumpAndSettle();
        expect(tester.getSize(screenFilter).width, greaterThan(initialWidth));
        expect(find.text('Maquettes & Figma (0)'), findsOneWidget);

        await tester.drag(listSplitter, const Offset(500, 0));
        await tester.pumpAndSettle();
        final inspectorWidth =
            tester.getTopRight(find.byType(FrontendScreensViewsView)).dx -
            tester.getTopRight(listSplitter).dx;
        expect(inspectorWidth, closeTo(460, 1));

        await tester.tap(listSplitter);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(listSplitter);
        await tester.pumpAndSettle();
        expect(tester.getSize(screenFilter).width, closeTo(initialWidth, 1));

        // 4. Importe une maquette PNG sur disque via pickAttachments et lance « Analyser avec l’IA ».
        final addMockupBtn = find.byKey(
          const ValueKey('front-screen-mockup-add-file-btn'),
        );
        await tester.ensureVisible(addMockupBtn);
        await tester.pumpAndSettle();
        await tester.tap(addMockupBtn);
        await _pumpWithRealIo(tester);

        feSpec = controller.frontendDesignForDomain(domain.id);
        final screenWithMockup = feSpec.screens.singleWhere(
          (s) => s.id == promotedScreen.id,
        );
        expect(screenWithMockup.mockups, hasLength(1));
        expect(find.text('Maquettes & Figma (1)'), findsOneWidget);
        final savedSnapshot = screenWithMockup.mockups.single;
        final storedFile = controller.frontendMockupStore.resolveFile(
          savedSnapshot,
        );
        final fileExists = await tester.runAsync(() => storedFile.exists());
        expect(fileExists, isTrue);

        final figmaUrlField = find.byKey(
          const ValueKey('front-screen-figma-url-field'),
        );
        await tester.ensureVisible(figmaUrlField);
        await tester.enterText(
          figmaUrlField,
          'https://www.figma.com/design/OrdersKey/Orders?node-id=12-34',
        );
        await tester.pumpAndSettle();
        expect(find.text('Maquettes & Figma (1)'), findsOneWidget);

        final saveFigma = find.byKey(
          const ValueKey('front-screen-figma-save-btn'),
        );
        await tester.ensureVisible(saveFigma);
        await tester.tap(saveFigma);
        await tester.pumpAndSettle();
        expect(find.text('Maquettes & Figma (2)'), findsOneWidget);
        expect(find.text('Maquettes & Captures visuelles (1)'), findsOneWidget);

        final clearFigma = find.byKey(
          const ValueKey('front-screen-figma-clear-btn'),
        );
        await tester.ensureVisible(clearFigma);
        await tester.tap(clearFigma);
        await tester.pumpAndSettle();
        expect(find.text('Maquettes & Figma (1)'), findsOneWidget);

        final analyzeAiBtn = find.byKey(
          const ValueKey('front-screen-mockup-analyze-ai-btn'),
        );
        await tester.ensureVisible(analyzeAiBtn);
        await tester.pumpAndSettle();
        await tester.tap(analyzeAiBtn);
        await _pumpWithRealIo(tester);

        // Vérifie que Fake SpecAiService a bien reçu l'image VibeChatAttachment et appliqué le specPatch.
        expect(fakeAi.recordedTurns, hasLength(1));
        final turn = fakeAi.recordedTurns.single;
        expect(turn.attachments, hasLength(1));
        expect(turn.attachments.single.mimeType, 'image/png');
        expect(turn.attachments.single.bytes, equals(_validOnePixelPng));
        expect(turn.prompt, contains(savedSnapshot.id));
        expect(
          turn.prompt,
          contains('FOCUS ACTUEL (ÉCRAN SÉLECTIONNÉ PAR L’UTILISATEUR) : SCR-010'),
        );
        expect(turn.prompt, contains('- id: ${promotedScreen.id}'));

        final patchedScreen = controller
            .frontendDesignForDomain(domain.id)
            .screens
            .singleWhere((s) => s.id == promotedScreen.id);
        expect(
          patchedScreen.loadingState,
          'Skeleton 4 champs extrait de la maquette PNG',
        );
        expect(
          patchedScreen.responsiveNotes,
          '2 colonnes Desktop >= 1200px, 1 colonne empilée Mobile.',
        );

        // 5. Conception + validation terminées : l'écran est signalé « Prêt dev ».
        final readyBadge = find.byKey(
          ValueKey('front-screen-ready-badge-${promotedScreen.id}'),
        );
        expect(readyBadge, findsNothing);
        await controller.upsertFrontendScreen(
          domain.id,
          patchedScreen.copyWith(
            states: const <ContractStage, ContractStatus>{
              ContractStage.design: ContractStatus.done,
              ContractStage.validation: ContractStatus.done,
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(readyBadge, findsOneWidget);
      },
    );
  });
}
