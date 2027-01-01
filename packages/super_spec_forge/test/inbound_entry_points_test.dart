import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/spec_chat_focus.dart';

class _FakeInboundAiService implements SpecAiService {
  _FakeInboundAiService(this.responseJson);

  final String responseJson;
  String? lastPrompt;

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
    lastPrompt = prompt;
    yield GeminiStreamEvent(
      deltaText: responseJson,
      accumulatedText: responseJson,
      isDone: true,
      usedContextCache: false,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_store'));

  @override
  Future<void> saveProject(SpecForgeProject project) async {}

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async => null;

  @override
  Future<void> deleteProject(String projectId) async {}

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => null;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore(this._catalog) : super(Directory('memory_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

void main() {
  group('DomainInboundEndpoints — modèle DSL, IDs stables & JSON', () {
    test('parse routes regroupées et racines, conserve les IDs lors des patches', () {
      final doc = DomainInboundEndpoints.parse('''
prices:
  GET /root/price:
  POST /root/price:
DELETE /legacy/price:
''');
      expect(doc.endpoints, hasLength(3));
      final getPrice = doc.endpoints[0];
      expect(DomainInboundEndpoints.methodOf(getPrice), 'GET');
      expect(DomainInboundEndpoints.pathOf(getPrice), '/root/price');

      final withMeta = doc.withDetails(
        getPrice.id,
        EndpointDetails(
          title: 'Consulter le prix',
          version: '1.2.0',
          security: 'bearerAuth',
          requestSource: '''
path:
query:
  currency: enum(EUR, USD) = EUR
header:
cookie:
body:
''',
          responsesSource: '''
200:
  price: decimal!
  currency: string!
404:
  message: string!
''',
        ),
      );

      // Changement de méthode via edit() : préserve l'ID et les métadonnées.
      final edited = withMeta.edit(getPrice, method: 'PUT');
      final updated = edited.endpointById(getPrice.id);
      expect(updated, isNotNull);
      expect(DomainInboundEndpoints.methodOf(updated!), 'PUT');
      expect(DomainInboundEndpoints.pathOf(updated), '/root/price');
      expect(edited.detailsFor(getPrice.id).title, 'Consulter le prix');
      expect(edited.detailsFor(getPrice.id).version, '1.2.0');

      // Round-trip JSON complet
      final encoded = jsonDecode(jsonEncode(edited.toJson()));
      final restored = DomainInboundEndpoints.fromJson(encoded);
      expect(restored.endpoints, hasLength(3));
      expect(restored.endpointById(getPrice.id)?.properties['method'], 'PUT');
      expect(restored.detailsFor(getPrice.id).security, 'bearerAuth');
      expect(restored.detailsFor(getPrice.id).title, 'Consulter le prix');
    });

    test('EndpointOpenApiExporter génère un document OpenAPI 3.0.3 valide en YAML et JSON', () {
      final doc = DomainInboundEndpoints.parse('''
pricing:
  GET /root/price/{sku}:
''');
      final ep = doc.endpoints.single;
      final detail = EndpointDetails(
        title: 'Tarif produit',
        description: 'Retourne le tarif actif pour un SKU.',
        operationId: 'getRootPrice',
        version: '1.0.0',
        security: 'bearerAuth',
        requestSource: '''
path:
  sku: string!
query:
  currency: enum(EUR, USD) = EUR
header:
  X-Tenant-Id: uuid!
cookie:
body:
''',
        responsesSource: '''
200:
  amount: decimal!
  currency: string!
404:
  error: string!
''',
        requestPropertyMeta: const {
          'path.sku': EndpointPropertyMeta(
            description: 'Code article',
            example: 'SKU-42',
          ),
        },
      );

      final parser = Yaml2JsonSchemasParser();
      final reqSections = parser.parse(detail.requestSource);
      final resSections = parser.parse(detail.responsesSource);
      const env = LogicalEnvironment(
        id: 'env_prod',
        domainId: 'dom_pricing',
        environmentCode: 'prod',
        name: 'Prod',
      );
      const domain = FunctionalDomain(
        id: 'dom_pricing',
        domainCode: 'pricing',
        name: 'Tarification',
      );

      final openApi = EndpointOpenApiExporter.buildDocument(
        endpoint: ep,
        details: detail,
        requestSections: reqSections,
        responseSections: resSections,
        domain: domain,
        environment: env,
      );
      expect(openApi['openapi'], '3.0.3');
      final paths = openApi['paths']! as Map<String, Object?>;
      final pathItem = paths['/root/price/{sku}']! as Map<String, Object?>;
      final getOp = pathItem['get']! as Map<String, Object?>;
      expect(getOp['summary'], 'Tarif produit');
      expect(getOp['operationId'], 'getRootPrice');
      expect(getOp['parameters'], hasLength(3));

      final yamlText = EndpointOpenApiExporter.toYaml(openApi);
      expect(yamlText, contains("openapi: 3.0.3"));
      expect(yamlText, contains('/root/price/{sku}'));
      expect(yamlText, contains('bearerAuth'));

      final jsonText = EndpointOpenApiExporter.toPrettyJson(openApi);
      expect(jsonDecode(jsonText), isA<Map<String, Object?>>());
    });

    test('synchronise automatiquement les paramètres path et query depuis l’URL OpenAPI 3.0.3 typée', () {
      final doc = DomainInboundEndpoints.parse('''
pricing:
  GET /root/price/{sku:uuid}/tier/{tier}?currency:string!&limit:int=20&active=false:
''');
      final ep = doc.endpoints.single;
      expect(DomainInboundEndpoints.openApiPathOf(ep), '/root/price/{sku}/tier/{tier}');

      final reqSource = doc.detailsFor(ep.id).requestSource;
      expect(reqSource, contains('path:\n  sku: uuid!\n  tier: string!\n'));
      expect(
        reqSource,
        contains('query:\n  currency: string!\n  limit: int = 20\n  active: bool = false\n'),
      );

      // L'utilisateur affine le type de `tier` manuellement dans Request : il est préservé
      // tant que `{tier}` reste sans type explicite dans l'URL.
      final refined = doc.withDetails(
        ep.id,
        doc.detailsFor(ep.id).copyWith(
          requestSource: reqSource.replaceFirst('tier: string!', 'tier: int!'),
        ),
      );
      final patched = refined.patch('''
pricing:
  GET /root/price/{sku:string}/tier/{tier}?currency:string!:
''');
      final patchedEp = patched.endpointById(ep.id)!;
      final patchedReq = patched.detailsFor(patchedEp.id).requestSource;
      // `sku` a changé de type explicite dans l'URL -> mis à jour
      expect(patchedReq, contains('  sku: string!'));
      // `tier` affiné manuellement -> préservé
      expect(patchedReq, contains('  tier: int!'));
      // `limit` et `active` retirés de l'URL -> supprimés de query:
      expect(patchedReq, isNot(contains('limit:')));
      expect(patchedReq, isNot(contains('active:')));
      expect(patchedReq, contains('  currency: string!'));

      // Vérifie que l'export OpenAPI normalise le chemin et garde les bons types
      final parser = Yaml2JsonSchemasParser();
      final openApi = EndpointOpenApiExporter.buildDocument(
        endpoint: patchedEp,
        details: patched.detailsFor(patchedEp.id),
        requestSections: parser.parse(patchedReq),
        responseSections: parser.parse(patched.detailsFor(patchedEp.id).responsesSource),
      );
      final paths = openApi['paths']! as Map<String, Object?>;
      expect(paths.keys, ['/root/price/{sku}/tier/{tier}']);
    });

    test('supporte les canaux AsyncAPI 3.0.0 entrants (SUBSCRIBE/RECEIVE), rejette PUBLISH/SEND et exporte AsyncAPI 3.0.0', () {
      expect(
        () => DomainInboundEndpoints.parse('events:\n  PUBLISH pricing.price.updated:\n'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('non autorisée dans les points d’entrée entrants'),
          ),
        ),
      );
      expect(
        () => DomainInboundEndpoints.parse('SEND invoices.issued:\n'),
        throwsFormatException,
      );
      expect(
        () => InboundEndpointsAiAgent.applyPatch(
          DomainInboundEndpoints.empty,
          {
            'endpoints': [
              {'group': 'events', 'method': 'PUBLISH', 'path': 'orders.created'},
            ],
          },
        ),
        throwsFormatException,
      );

      final doc = DomainInboundEndpoints.parse('''
events:
  SUBSCRIBE orders.{orderId:uuid}.created:
  RECEIVE payments.authorized:
''');
      expect(doc.endpoints, hasLength(2));
      final sub = doc.endpoints[0];
      expect(DomainInboundEndpoints.isAsyncEndpoint(sub), isTrue);
      expect(DomainInboundEndpoints.methodOf(sub), 'SUBSCRIBE');
      expect(DomainInboundEndpoints.openApiPathOf(sub), 'orders.{orderId}.created');

      final subDetail = doc.detailsFor(sub.id);
      expect(subDetail.asyncProtocol, 'kafka');
      expect(subDetail.requestSource, contains('parameters:\n  orderId: uuid!\n'));
      expect(subDetail.requestSource, contains('headers:\n'));
      expect(subDetail.requestSource, contains('payload:\n'));

      final enrichedDetail = subDetail.copyWith(
        title: 'Réception commande créée',
        messageName: 'OrderCreatedEvent',
        correlationId: r'$message.header#/correlationId',
        requestSource: '''
parameters:
  orderId: uuid!
headers:
  correlationId: uuid!
payload:
  orderId: uuid!
  totalAmount: decimal!
''',
        responsesSource: '''
reply:
  accepted: bool!
dlq:
  reason: string!
''',
      );

      final parser = Yaml2JsonSchemasParser();
      final asyncDoc = EndpointAsyncApiExporter.buildDocument(
        endpoint: sub,
        details: enrichedDetail,
        messageSections: parser.parse(enrichedDetail.requestSource),
        replySections: parser.parse(enrichedDetail.responsesSource),
        domain: const FunctionalDomain(
          id: 'dom_orders',
          domainCode: 'orders',
          name: 'Commandes',
        ),
        environment: const LogicalEnvironment(
          id: 'env_prod',
          domainId: 'dom_orders',
          environmentCode: 'prod',
          name: 'Prod',
        ),
      );

      expect(asyncDoc['asyncapi'], '3.0.0');
      final channels = asyncDoc['channels']! as Map<String, Object?>;
      expect(channels.keys, containsAll(['ordersCreated', 'ordersCreatedReply', 'ordersCreatedDlq']));
      final operations = asyncDoc['operations']! as Map<String, Object?>;
      final op = operations.values.first! as Map<String, Object?>;
      expect(op['action'], 'receive');

      final yaml = EndpointAsyncApiExporter.toYaml(asyncDoc);
      expect(yaml, contains('asyncapi: 3.0.0'));
      expect(yaml, contains('protocol: kafka'));
      expect(yaml, contains('orders.{orderId}.created'));
      expect(yaml, contains('OrderCreatedEvent'));
      expect(jsonDecode(EndpointAsyncApiExporter.toPrettyJson(asyncDoc)), isA<Map<String, Object?>>());
    });

    test('supporte les opérations GraphQL (QUERY/MUTATION/SUBSCRIPTION), exporte GraphQL SDL et applique le patch IA', () {
      final doc = DomainInboundEndpoints.parse('''
graphql:
  QUERY companyById:
  MUTATION createCompany:
  SUBSCRIPTION companyUpdated:
''');
      expect(doc.endpoints, hasLength(3));
      final queryNode = doc.endpoints[0];
      final mutationNode = doc.endpoints[1];
      final subNode = doc.endpoints[2];

      expect(DomainInboundEndpoints.isGraphQlEndpoint(queryNode), isTrue);
      expect(DomainInboundEndpoints.isRestEndpoint(queryNode), isFalse);
      expect(DomainInboundEndpoints.isAsyncEndpoint(queryNode), isFalse);
      expect(DomainInboundEndpoints.methodOf(queryNode), 'QUERY');
      expect(DomainInboundEndpoints.operationNameOf(queryNode), 'companyById');
      expect(DomainInboundEndpoints.methodOf(mutationNode), 'MUTATION');
      expect(DomainInboundEndpoints.methodOf(subNode), 'SUBSCRIPTION');

      final defaultDetail = doc.detailsFor(queryNode.id);
      expect(defaultDetail.effectiveGraphQlEndpoint, '/graphql');
      expect(defaultDetail.requestSource, contains('headers:'));
      expect(defaultDetail.requestSource, contains('arguments:'));
      expect(defaultDetail.responsesSource, contains('data:'));
      expect(defaultDetail.responsesSource, contains('errors:'));

      final patched = InboundEndpointsAiAgent.applyPatch(doc, <String, Object?>{
        'endpoints': <Object?>[
          <String, Object?>{
            'group': 'graphql',
            'method': 'QUERY',
            'path': '/companyById',
            'graphqlEndpoint': '/api/graphql',
            'title': 'Récupérer une entreprise par identifiant',
            'requestSource':
                'headers:\n  Authorization: string!\narguments:\n  id: uuid!\n  includeArchived: bool = false\n',
            'responsesSource':
                'data:\n  id: uuid!\n  name: string!\n  status: enum(active, closed)!\nerrors:\n  code: string!\n  message: string!\n',
          },
        ],
      });

      final updatedQuery = patched.document.endpoints.firstWhere(
        (e) => DomainInboundEndpoints.operationNameOf(e) == 'companyById',
      );
      final updatedDetail = patched.document.detailsFor(updatedQuery.id);
      expect(updatedDetail.graphqlEndpoint, '/api/graphql');

      // Round-trip JSON
      final restored = DomainInboundEndpoints.fromJson(
        jsonDecode(jsonEncode(patched.document.toJson())),
      );
      expect(
        restored.detailsFor(updatedQuery.id).graphqlEndpoint,
        '/api/graphql',
      );

      // Export GraphQL SDL
      final parser = Yaml2JsonSchemasParser();
      final sdl = EndpointGraphQlExporter.buildOperationSdl(
        endpoint: updatedQuery,
        details: updatedDetail,
        requestSections: parser.parse(updatedDetail.requestSource),
        responseSections: parser.parse(updatedDetail.responsesSource),
        domain: const FunctionalDomain(
          id: 'dom_companies',
          domainCode: 'companies',
          name: 'Entreprises',
        ),
      );
      expect(sdl, contains('scalar UUID'));
      expect(sdl, contains('type Query {'));
      expect(
        sdl,
        contains('companyById(id: UUID!, includeArchived: Boolean = false): CompanyByIdPayload!'),
      );
      expect(sdl, contains('type CompanyByIdPayload {'));
      expect(sdl, contains('enum CompanyByIdPayloadStatus {'));
      expect(sdl, contains('/api/graphql'));
    });

    test('synchronise les signatures GraphQL inline, exporte ID / union / interface / implements / input et préserve les args lors de edit()', () {
      final doc = DomainInboundEndpoints.parse('''
interface Node:
  id: id!

type Company implements Node:
  id: id!
  name: string!

type NotFoundError:
  message: string!

input CreateCompanyInput:
  name: string!

graphql:
  QUERY companyById(id:id!, includeArchived:bool=false): Company | NotFoundError
  MUTATION createCompany(input:CreateCompanyInput!): Company!
''');

      expect(doc.endpoints, hasLength(2));
      expect(doc.schemaTypes, hasLength(4));
      expect(
        doc.schemaTypeNames,
        containsAll(['Node', 'Company', 'NotFoundError', 'CreateCompanyInput']),
      );

      final queryNode = doc.endpoints[0];
      final mutationNode = doc.endpoints[1];
      expect(DomainInboundEndpoints.operationNameOf(queryNode), 'companyById');

      final queryDetail = doc.detailsFor(queryNode.id);
      expect(queryDetail.requestSource, contains('id: id!'));
      expect(queryDetail.requestSource, contains('includeArchived: bool = false'));
      expect(queryDetail.responsesSource, contains('data: Company | NotFoundError'));

      final mutDetail = doc.detailsFor(mutationNode.id);
      expect(mutDetail.requestSource, contains('input: CreateCompanyInput!'));
      expect(mutDetail.responsesSource, contains('data: Company!'));

      // Patching signature updates arguments & return type while keeping IDs.
      final patched = doc.patch('''
interface Node:
  id: id!

type Company implements Node:
  id: id!
  name: string!

type NotFoundError:
  message: string!

input CreateCompanyInput:
  name: string!

graphql:
  QUERY companyById(id:id!): Company?
  MUTATION createCompany(input:CreateCompanyInput!): Company!
''');
      final patchedQuery = patched.endpoints[0];
      expect(patchedQuery.id, queryNode.id);
      final patchedDetail = patched.detailsFor(patchedQuery.id);
      expect(patchedDetail.requestSource, contains('id: id!'));
      expect(patchedDetail.requestSource, isNot(contains('includeArchived')));
      expect(patchedDetail.responsesSource, contains('data: Company?'));

      // edit(method:) preserves inline argument list.
      final edited = patched.edit(patchedQuery, method: 'SUBSCRIPTION');
      expect(edited.source, contains('SUBSCRIPTION companyById(id:id!): Company?'));

      // Export SDL consolidé avec sharedTypes.
      final parser = Yaml2JsonSchemasParser(externalTypes: doc.schemaTypeNames);
      final sdl = EndpointGraphQlExporter.buildConsolidatedSdl(
        operations: [
          for (final ep in doc.endpoints)
            GraphQlOperationInput(
              endpoint: ep,
              details: doc.detailsFor(ep.id),
              requestSections: parser.parse(doc.detailsFor(ep.id).requestSource),
              responseSections: parser.parse(doc.detailsFor(ep.id).responsesSource),
            ),
        ],
        sharedTypes: doc.schemaTypes,
      );
      expect(sdl, contains('interface Node {\n  id: ID!\n}'));
      expect(sdl, contains('type Company implements Node {\n  id: ID!\n  name: String!\n}'));
      expect(sdl, contains('input CreateCompanyInput {\n  name: String!\n}'));
      expect(sdl, contains('union CompanyByIdResult = Company | NotFoundError'));
      expect(
        sdl,
        contains('companyById(id: ID!, includeArchived: Boolean = false): CompanyByIdResult'),
      );
      expect(
        sdl,
        contains('createCompany(input: CreateCompanyInput!): Company!'),
      );
      expect(sdl, isNot(contains('CreateCompanyInputInput')));
      expect(sdl, isNot(contains('scalar JSON')));
    });
  });

  group('InboundEntryPointsView — liste DSL+TreeView et fiche détaillée', () {
    Future<SpecForgeController> createController({SpecAiService? aiService}) async {
      final initialEndpoints = DomainInboundEndpoints.parse('''
pricing:
  GET /root/price:
  POST /root/price:
''');
      final getPriceId = initialEndpoints.endpoints.first.id;
      final enriched = initialEndpoints.withDetails(
        getPriceId,
        EndpointDetails(
          title: 'Prix courant',
          version: '0.1.0',
          requestSource: '''
path:
query:
  currency: string!
header:
cookie:
body:
''',
          responsesSource: '''
200:
  price: decimal!
404:
  message: string!
''',
        ),
      );
      final catalog = DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom_pricing',
            domainCode: 'pricing',
            name: 'Tarification',
            inboundEndpoints: enriched,
          ),
        ],
        environments: const [
          LogicalEnvironment(
            id: 'env_prod',
            domainId: 'dom_pricing',
            environmentCode: 'prod',
            name: 'Prod',
          ),
          LogicalEnvironment(
            id: 'env_staging',
            domainId: 'dom_pricing',
            environmentCode: 'staging',
            name: 'Staging',
          ),
        ],
      );
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        aiService: aiService,
      );
      await controller.updateDomainCatalog(catalog);
      return controller;
    }

    testWidgets(
      'affiche le DSL + TreeView puis ouvre la fiche endpoint au clic sur la route',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final ai = _FakeInboundAiService('{"message":"Routes examinées."}');
        final controller = await createController(aiService: ai);
        final navController = InboundEntryPointsNavigationController();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: InboundEntryPointsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
                navigationController: navController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Volet gauche DSL et volet droit TreeView présents
        expect(find.byKey(const ValueKey('domain-inbound-code-pane')), findsOneWidget);
        expect(find.text('pricing'), findsOneWidget);

        // Icône d'aide DSL présente et fonctionnelle
        final helpBtn = find.byKey(const ValueKey('inbound-list-dsl-help-btn'));
        expect(helpBtn, findsOneWidget);
        await tester.tap(helpBtn);
        await tester.pumpAndSettle();
        expect(
          find.text('Aide syntaxe DSL — Endpoints & paramètres URL'),
          findsOneWidget,
        );
        await tester.tap(find.text('Fermer'));
        await tester.pumpAndSettle();

        // Route cliquable visible dans le TreeView
        final openPriceFinder = find.byKey(
          const ValueKey('open-endpoint-pricing.GET /root/price'),
        );
        expect(openPriceFinder, findsOneWidget);

        final postPrice = controller.domainCatalog.domains.single
            .inboundEndpoints!.endpoints
            .firstWhere((node) => DomainInboundEndpoints.methodOf(node) == 'POST');
        final postCheckbox = find.descendant(
          of: find.byWidgetPredicate(
            (widget) => widget is SpecChatFocusToggle && widget.itemId == postPrice.id,
          ),
          matching: find.byType(SpecChatFocusButton),
        );
        await tester.tap(postCheckbox);
        await tester.pumpAndSettle();
        expect(navController.level, 0);
        expect(find.text('Focus IA (1)'), findsOneWidget);

        // Clic sur le nom de la route -> ouverture de la fiche détaillée
        await tester.tap(openPriceFinder);
        await tester.pumpAndSettle();

        expect(navController.level, 1);

        await tester.tap(
          find.byKey(const ValueKey('inbound-endpoints-chat-context-btn')),
        );
        await tester.pumpAndSettle();
        final preview = tester.widget<SelectableText>(
          find.byKey(const ValueKey('spec-ai-context-content')),
        ).textSpan!.toPlainText();
        expect(preview, contains('- POST /root/price (id: ${postPrice.id})'));
        expect('PÉRIMÈTRE ACTUEL DU FOCUS IA'.allMatches(preview), hasLength(1));
        await tester.tap(find.byKey(const ValueKey('spec-ai-context-close-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('inbound-endpoints-chat-quick-0')));
        await tester.pumpAndSettle();
        expect(ai.lastPrompt, contains('- POST /root/price (id: ${postPrice.id})'));
        await tester.tap(find.text('Tout retirer'));
        await tester.pumpAndSettle();
        expect(find.text('Focus : GET /root/price'), findsOneWidget);

        // Vérification des 4 onglets principaux (fidèles à la capture)
        expect(find.byKey(const ValueKey('inbound-tab-definition')), findsOneWidget);
        expect(find.byKey(const ValueKey('inbound-tab-documentation')), findsOneWidget);
        expect(find.byKey(const ValueKey('inbound-tab-parameters-book')), findsOneWidget);
        expect(find.byKey(const ValueKey('inbound-tab-swagger-preview')), findsOneWidget);

        // Bandeau METHOD + route + environnement Prod
        expect(find.byKey(const ValueKey('inbound-detail-route-path')), findsOneWidget);
        expect(find.text('/root/price'), findsWidgets);
        expect(find.text('Prod'), findsOneWidget);

        // Sous-onglets Definition : Request, Responses, Version
        expect(find.byKey(const ValueKey('inbound-subtab-request')), findsOneWidget);
        expect(find.byKey(const ValueKey('inbound-subtab-responses')), findsOneWidget);
        expect(find.byKey(const ValueKey('inbound-subtab-version')), findsOneWidget);

        // En-têtes Request : panneau DSL + compteur de propriétés
        expect(find.text('Parameters query, header, cookie...'), findsOneWidget);
        expect(find.text('1 properties'), findsOneWidget);

        // Passage sur l'onglet Responses
        await tester.tap(find.byKey(const ValueKey('inbound-subtab-responses')));
        await tester.pumpAndSettle();
        expect(find.text('2 status · 2 properties'), findsOneWidget);

        // Passage sur l'onglet Version et incrément Patch
        await tester.tap(find.byKey(const ValueKey('inbound-subtab-version')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('inbound-bump-patch-btn')));
        await tester.pumpAndSettle();
        final epId = controller
            .domainCatalog
            .domains
            .first
            .inboundEndpoints!
            .endpoints
            .first
            .id;
        expect(
          controller.domainCatalog.domains.first.inboundEndpoints!
              .detailsFor(epId)
              .version,
          '0.1.1',
        );

        // Passage sur Parameters book
        await tester.tap(find.byKey(const ValueKey('inbound-tab-parameters-book')));
        await tester.pumpAndSettle();
        expect(find.text('currency'), findsWidgets);

        // Passage sur Swagger spec preview + bascule JSON
        await tester.tap(find.byKey(const ValueKey('inbound-tab-swagger-preview')));
        await tester.pumpAndSettle();
        expect(find.text('OpenAPI 3.0.3'), findsOneWidget);

        // Retour à la liste via le contrôleur de navigation
        navController.goBack();
        await tester.pumpAndSettle();
        expect(navController.level, 0);
        expect(find.byKey(const ValueKey('domain-inbound-code-pane')), findsOneWidget);

        navController.dispose();
        controller.dispose();
      },
    );

    testWidgets(
      'DesignLinksView affiche le compteur dynamique des endpoints entrants',
      (tester) async {
        final controller = await createController();
        final sections = DesignLinksView.buildDefaultSections(
          domainCatalog: controller.domainCatalog,
        );
        final backendSection = sections.firstWhere(
          (s) => s.id == 'backend_designer',
        );
        final inboundItem = backendSection.items.firstWhere(
          (i) => i.id == 'inbound_entry_points',
        );
        expect(inboundItem.subtitle, '2 endpoint(s) défini(s)');
        controller.dispose();
      },
    );

    testWidgets(
      'chat IA à gauche injecte Cas d’usage & orchestration et propose des routes API',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeAi = _FakeInboundAiService(
          jsonEncode({
            'message':
                'Voici la route proposée pour le Use Case UC-001 (UpdateProductPrice).',
            'askUser': null,
            'specPatch': {
              'endpoints': [
                {
                  'group': 'products',
                  'method': 'PATCH',
                  'path': '/products/{productId:uuid}/price?currency:string!',
                  'title': 'Mettre à jour le prix d’un produit',
                  'operationId': 'updateProductPrice',
                  'security': 'bearerAuth',
                  'requestSource':
                      'path:\n  productId: uuid!\nquery:\n  currency: string!\nheader:\ncookie:\nbody:\n  newPrice: decimal!\n',
                  'responsesSource':
                      '200:\n  productId: uuid!\n  newPrice: decimal!\n404:\n  message: string!\n',
                },
              ],
            },
          }),
        );

        final orchestration = UseCaseOrchestrationSpec(
          useCases: [
            ApplicationUseCaseSpec(
              id: 'uc_1',
              code: 'UC-001',
              name: 'UpdateProductPrice',
              title: 'Mise à jour du prix d’un produit',
              boundedContext: 'Tarification',
              cqrsType: UseCaseCqrsType.command,
              targetAggregate: 'Product',
              businessGoal: 'Mettre à jour le tarif actif d’un produit.',
              inboundPort: 'UpdateProductPriceUseCase',
              triggerInputs: const [
                UseCaseFieldSpec(
                  name: 'productId',
                  type: 'uuid',
                  required: true,
                ),
                UseCaseFieldSpec(
                  name: 'newPrice',
                  type: 'decimal',
                  required: true,
                ),
              ],
              outputs: const [
                UseCaseFieldSpec(name: 'productId', type: 'uuid'),
                UseCaseFieldSpec(name: 'newPrice', type: 'decimal'),
              ],
              possibleErrors: const ['ProductNotFound', 'InvalidPrice'],
            ),
          ],
        );

        final catalog = DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_pricing',
              domainCode: 'pricing',
              name: 'Tarification',
              useCaseOrchestration: orchestration,
            ),
          ],
        );

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
          aiService: fakeAi,
        );
        await controller.updateDomainCatalog(catalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: InboundEntryPointsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Chat IA affiché à gauche du DSL
        final chatFinder = find.byKey(
          const ValueKey('inbound-endpoints-chat-pane'),
        );
        final codeFinder = find.byKey(
          const ValueKey('domain-inbound-code-pane'),
        );
        expect(chatFinder, findsOneWidget);
        expect(codeFinder, findsOneWidget);
        expect(
          tester.getTopRight(chatFinder).dx,
          lessThanOrEqualTo(tester.getTopLeft(codeFinder).dx + 16),
        );
        expect(find.textContaining('1 Use Case(s)'), findsWidgets);

        // Repli et dépli du chat IA
        await tester.tap(
          find.byKey(const ValueKey('inbound-endpoints-chat-collapse')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('inbound-endpoints-chat-collapsed')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('inbound-endpoints-chat-expand')),
        );
        await tester.pumpAndSettle();
        expect(chatFinder, findsOneWidget);

        // Envoi d'une suggestion rapide : l'IA reçoit les Use Cases et applique la route
        await tester.tap(
          find.byKey(const ValueKey('inbound-endpoints-chat-quick-0')),
        );
        await tester.pumpAndSettle();

        expect(fakeAi.lastPrompt, contains('UpdateProductPrice'));
        expect(fakeAi.lastPrompt, contains('ProductNotFound'));

        final updatedDoc = controller.inboundEndpointsOf('dom_pricing');
        expect(updatedDoc.endpoints, hasLength(1));
        final ep = updatedDoc.endpoints.single;
        expect(DomainInboundEndpoints.methodOf(ep), 'PATCH');
        expect(
          DomainInboundEndpoints.openApiPathOf(ep),
          '/products/{productId}/price',
        );
        expect(
          updatedDoc.detailsFor(ep.id).title,
          'Mettre à jour le prix d’un produit',
        );
        expect(find.text('/products/{productId}/price'), findsOneWidget);

        controller.dispose();
      },
    );

    testWidgets(
      'ouvre la fiche AsyncAPI (Message, Reply / DLQ, sélecteur broker et AsyncAPI spec preview)',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final asyncDoc = DomainInboundEndpoints.parse('''
events:
  SUBSCRIBE orders.{orderId:uuid}.created:
''');
        final catalog = DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'orders',
              name: 'Commandes',
              inboundEndpoints: asyncDoc,
            ),
          ],
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        );
        await controller.updateDomainCatalog(catalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: InboundEntryPointsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('SUBSCRIBE'), findsOneWidget);
        expect(find.text('KAFKA'), findsOneWidget);

        // Ouvre la fiche AsyncAPI par clic sur l'adresse du canal
        await tester.tap(
          find.byKey(
            const ValueKey(
              'open-endpoint-events.SUBSCRIBE orders.{orderId:uuid}.created',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Message'), findsOneWidget);
        expect(find.text('Reply / DLQ'), findsOneWidget);
        expect(find.text('AsyncAPI spec preview'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('inbound-detail-broker-picker')),
          findsOneWidget,
        );

        // Bascule sur l'aperçu AsyncAPI 3.0.0
        await tester.tap(
          find.byKey(const ValueKey('inbound-tab-swagger-preview')),
        );
        await tester.pumpAndSettle();
        expect(find.text('AsyncAPI 3.0.0'), findsOneWidget);

        controller.dispose();
      },
    );

    testWidgets(
      'barre au-dessus du TreeView : filtres (recherche, REST/AsyncAPI, méthode), tout ouvrir/fermer et un seul à la fois',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final mixedDoc = DomainInboundEndpoints.parse('''
pricing:
  GET /root/price:
  POST /root/price:
events:
  SUBSCRIBE orders.created:
''');
        final catalog = DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_mixed',
              domainCode: 'mixed',
              name: 'Mixte',
              inboundEndpoints: mixedDoc,
            ),
          ],
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        );
        await controller.updateDomainCatalog(catalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: InboundEntryPointsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // « Un seul à la fois » est coché par défaut : seul le 1er groupe
        // (pricing) est déplié, le 2e groupe frère (events) est refermé.
        final singleExpandChip = tester.widget<FilterChip>(
          find.byKey(const ValueKey('inbound-tree-single-expand')),
        );
        expect(singleExpandChip.selected, isTrue);
        expect(find.text('pricing').hitTestable(), findsOneWidget);
        expect(find.text('events').hitTestable(), findsOneWidget);
        expect(find.text('/root/price').hitTestable(), findsNWidgets(2));
        expect(find.text('orders.created').hitTestable(), findsNothing);

        // Filtre AsyncAPI uniquement
        await tester.tap(
          find.byKey(const ValueKey('inbound-filter-protocol-asyncapi')),
        );
        await tester.pumpAndSettle();
        expect(find.text('/root/price'), findsNothing);
        expect(find.text('orders.created').hitTestable(), findsOneWidget);

        // Retour à Tous + filtre texte "orders"
        await tester.tap(
          find.byKey(const ValueKey('inbound-filter-protocol-all')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('inbound-tree-search')),
          'orders',
        );
        await tester.pumpAndSettle();
        expect(find.text('/root/price'), findsNothing);
        expect(find.text('orders.created').hitTestable(), findsOneWidget);

        // Réinitialisation des filtres
        await tester.tap(
          find.byKey(const ValueKey('inbound-tree-reset-filters')),
        );
        await tester.pumpAndSettle();
        expect(find.text('/root/price').hitTestable(), findsNWidgets(2));
        expect(find.text('orders.created').hitTestable(), findsNothing);

        // Tout fermer : les routes enfants des groupes ont une hauteur nulle (non visibles)
        await tester.tap(
          find.byKey(const ValueKey('inbound-tree-collapse-all')),
        );
        await tester.pumpAndSettle();
        expect(find.text('pricing').hitTestable(), findsOneWidget);
        expect(find.text('events').hitTestable(), findsOneWidget);
        expect(find.text('/root/price').hitTestable(), findsNothing);
        expect(find.text('orders.created').hitTestable(), findsNothing);

        // Tout ouvrir : désactive « Un seul à la fois » et toutes les routes redeviennent visibles
        await tester.tap(
          find.byKey(const ValueKey('inbound-tree-expand-all')),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilterChip>(
                find.byKey(const ValueKey('inbound-tree-single-expand')),
              )
              .selected,
          isFalse,
        );
        expect(find.text('/root/price').hitTestable(), findsNWidgets(2));
        expect(find.text('orders.created').hitTestable(), findsOneWidget);

        // Un seul à la fois (accordéon) : seul le 1er groupe (pricing) reste ouvert,
        // le 2e groupe frère (events) est automatiquement refermé
        await tester.tap(
          find.byKey(const ValueKey('inbound-tree-single-expand')),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilterChip>(
                find.byKey(const ValueKey('inbound-tree-single-expand')),
              )
              .selected,
          isTrue,
        );
        expect(find.text('/root/price').hitTestable(), findsNWidgets(2));
        expect(find.text('orders.created').hitTestable(), findsNothing);

        controller.dispose();
      },
    );

    testWidgets(
      'déplie le contenu des sous-objets référencés (contrats, VO composites, diamants) en stoppant les cycles récursifs',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        var contracts = DomainContracts.parse('''
entities:
  CompanyEntity: model
  CompanyGroup: model
''');
        final companyEntry = contracts.groups.single.children.firstWhere(
          (e) => DomainContracts.technicalNameOf(e) == 'CompanyEntity',
        );
        final groupEntry = contracts.groups.single.children.firstWhere(
          (e) => DomainContracts.technicalNameOf(e) == 'CompanyGroup',
        );

        final addressVo = ValueObjectSpec(
          id: 'vo_address',
          name: 'Adresse postale',
          technicalName: 'PostalAddress',
          kind: ValueObjectKind.composite,
          fields: [
            BusinessAttribute(
              id: 'attr_street',
              name: 'streetLine',
              type: BusinessAttributeType.string,
              required: true,
              description: 'Voie postale',
            ),
            BusinessAttribute(
              id: 'attr_zip',
              name: 'zipCode',
              type: BusinessAttributeType.string,
              required: true,
            ),
          ],
        );

        contracts = contracts.withModel(
          companyEntry.id,
          object: BusinessObjectSpec(
            id: companyEntry.id,
            name: 'Entreprise',
            technicalName: 'CompanyEntity',
            attributes: [
              BusinessAttribute(
                id: 'a_siren',
                name: 'sirenNumber',
                type: BusinessAttributeType.string,
                required: true,
                description: 'Numéro SIREN 9 chiffres',
              ),
              BusinessAttribute(
                id: 'a_hq',
                name: 'headquarters',
                type: BusinessAttributeType.valueObject,
                valueObjectId: addressVo.id,
              ),
              BusinessAttribute(
                id: 'a_billing',
                name: 'billingAddress',
                type: BusinessAttributeType.valueObject,
                valueObjectId: addressVo.id,
              ),
              // Cycle direct : CompanyEntity -> CompanyEntity
              BusinessAttribute(
                id: 'a_parent',
                name: 'parentCompany',
                type: BusinessAttributeType.reference,
                referenceObjectId: companyEntry.id,
                nullable: true,
              ),
              // Cycle indirect : CompanyEntity -> CompanyGroup -> CompanyEntity
              BusinessAttribute(
                id: 'a_group',
                name: 'holdingGroup',
                type: BusinessAttributeType.reference,
                referenceObjectId: groupEntry.id,
                nullable: true,
              ),
            ],
          ),
        );
        contracts = contracts.withModel(
          groupEntry.id,
          object: BusinessObjectSpec(
            id: groupEntry.id,
            name: 'Groupe',
            technicalName: 'CompanyGroup',
            attributes: [
              BusinessAttribute(
                id: 'g_label',
                name: 'groupLabel',
                type: BusinessAttributeType.string,
                required: true,
              ),
              BusinessAttribute(
                id: 'g_members',
                name: 'memberCompanies',
                type: BusinessAttributeType.reference,
                referenceObjectId: companyEntry.id,
                isArray: true,
              ),
            ],
          ),
        );

        var inboundDoc = DomainInboundEndpoints.parse(
          '''
companies_v2:
  POST /v2/companies/{country}/search:
''',
          externalTypes: const {'CompanyEntity', 'CompanyGroup', 'PostalAddress'},
        );
        final ep = inboundDoc.endpoints.single;
        inboundDoc = inboundDoc.withDetails(
          ep.id,
          inboundDoc.detailsFor(ep.id).copyWith(
            responsesSource: '''
200:
  companies[]: CompanyEntity!
  count: int!
''',
          ),
        );

        final catalog = DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_comp',
              domainCode: 'companies',
              name: 'Référentiel entreprises',
              contracts: contracts,
              valueObjects: [addressVo],
              inboundEndpoints: inboundDoc,
            ),
          ],
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        );
        await controller.updateDomainCatalog(catalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: InboundEndpointDetailView(
                controller: controller,
                domainId: 'dom_comp',
                document: inboundDoc,
                endpoint: ep,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Ouvrir l'onglet Responses
        await tester.tap(
          find.byKey(const ValueKey('inbound-subtab-responses')),
        );
        await tester.pumpAndSettle();

        // Les champs de CompanyEntity sont dépliés dans l'arbre
        expect(find.text('sirenNumber*'), findsOneWidget);
        expect(find.text('Numéro SIREN 9 chiffres'), findsOneWidget);

        // Le VO composite PostalAddress est déplié dans les DEUX branches du diamant (headquarters & billingAddress)
        expect(find.text('headquarters'), findsOneWidget);
        expect(find.text('billingAddress'), findsOneWidget);
        expect(find.text('streetLine*'), findsNWidgets(2));

        // Le cycle indirect passe par CompanyGroup (groupLabel visible) puis s'arrête sur memberCompanies
        expect(find.text('holdingGroup'), findsOneWidget);
        expect(find.text('groupLabel*'), findsOneWidget);
        expect(find.text('memberCompanies'), findsOneWidget);

        // Les 2 boucles récursives (parentCompany direct + memberCompanies indirect) affichent le badge "↻ récursif"
        expect(find.text('parentCompany'), findsOneWidget);
        expect(find.text('↻ récursif'), findsNWidgets(2));

        // La recherche filtre aussi à l'intérieur des sous-objets dépliés
        await tester.enterText(
          find.byKey(const ValueKey('schema-tree-search-inbound_responses')),
          'groupLabel',
        );
        await tester.pumpAndSettle();
        expect(find.text('groupLabel*'), findsOneWidget);
        expect(find.text('sirenNumber*'), findsNothing);

        expect(tester.takeException(), isNull);
        controller.dispose();
      },
    );

    testWidgets(
      'virtualise efficacement un catalogue volumineux de 65 endpoints (ouverture, scroll et filtrage)',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final buf = StringBuffer();
        buf.writeln('customer_profiles:');
        for (var i = 0; i < 34; i++) {
          buf.writeln('  GET /v1/customer-profiles/route-$i:');
        }
        buf.writeln('convergence_sessions:');
        for (var i = 0; i < 31; i++) {
          buf.writeln('  POST /v1/convergence-sessions/route-$i:');
        }
        var doc = DomainInboundEndpoints.parse(buf.toString());
        for (final ep in doc.endpoints) {
          doc = doc.withDetails(
            ep.id,
            doc.detailsFor(ep.id).copyWith(
              title: 'Opération ${DomainInboundEndpoints.pathOf(ep)}',
              requestSource: '''
header:
  x-application-name: string!
  x-updated-by: string?
body:
  reference: string!
  status: string!
  country: string!
''',
              responsesSource: '''
200:
  id: uuid!
  payload: string!
400:
  error: string!
409:
  conflict: string!
''',
            ),
          );
        }

        final catalog = DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_customers',
              domainCode: 'customers',
              name: 'Référentiel Clients & Identité',
              inboundEndpoints: doc,
            ),
          ],
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        );
        await controller.updateDomainCatalog(catalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: InboundEntryPointsView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Le TreeView utilise la virtualisation (shrinkWrap == false) et ne monte
        // que les lignes visibles + cacheExtent, jamais les ~1000 nœuds du catalogue.
        final treeFinder = find.byType(SuperTreeView);
        final treeListView = tester.widget<ListView>(
          find.descendant(of: treeFinder, matching: find.byType(ListView)),
        );
        expect(treeListView.shrinkWrap, isFalse);
        expect(
          tester
              .widgetList(
                find.descendant(
                  of: treeFinder,
                  matching: find.byType(IterableContent),
                ),
              )
              .length,
          lessThan(55),
        );

        // Filtrage rapide par texte vers une route précise (et retour à vide)
        await tester.enterText(
          find.byKey(const ValueKey('inbound-tree-search')),
          'convergence-sessions/route-30',
        );
        await tester.pumpAndSettle();
        expect(find.text('/v1/convergence-sessions/route-30'), findsOneWidget);
        expect(find.text('/v1/customer-profiles/route-0'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey('inbound-tree-reset-filters')),
        );
        await tester.pumpAndSettle();
        expect(find.text('/v1/customer-profiles/route-0'), findsOneWidget);

        // Scroll jusqu'au bas du 1er groupe
        await tester.drag(
          find.descendant(of: treeFinder, matching: find.byType(ListView)),
          const Offset(0, -1500),
        );
        await tester.pumpAndSettle();
        expect(find.text('convergence_sessions'), findsOneWidget);

        expect(tester.takeException(), isNull);
        controller.dispose();
      },
    );

    testWidgets(
      'OpenSpecSddExporter et ApiContractNativeViewer rendent un SDL GraphQL avec interface, implements, input, union et ID',
      (tester) async {
        final inboundDoc = DomainInboundEndpoints.parse('''
interface Node:
  id: id!

type Company implements Node:
  id: id!
  name: string!

type NotFoundError:
  message: string!

input CreateCompanyInput:
  name: string!

graphql:
  QUERY companyById(id:id!): Company | NotFoundError
  MUTATION createCompany(input:CreateCompanyInput!): Company!
''');
        final domain = FunctionalDomain(
          id: 'dom_gql',
          domainCode: 'companies',
          name: 'Entreprises',
          inboundEndpoints: inboundDoc,
        );
        final catalog = DomainCatalog(domains: [domain]);
        final bundle = OpenSpecSddExporter.buildBundle(
          domain: domain,
          catalog: catalog,
          generatedAt: DateTime.utc(2026, 12, 18),
        );
        final gqlFile = bundle.files.firstWhere(
          (f) => f.relativePath == 'specs/contracts/graphql/schema-companies.graphql',
        );
        expect(gqlFile.content, contains('interface Node {'));
        expect(gqlFile.content, contains('type Company implements Node {'));
        expect(gqlFile.content, contains('input CreateCompanyInput {'));
        expect(gqlFile.content, contains('union CompanyByIdResult = Company | NotFoundError'));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ApiContractNativeViewer(
                yamlSource: gqlFile.content,
                fileLabel: gqlFile.title,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('api-contract-graphql-viewer')), findsOneWidget);
        expect(find.textContaining('union CompanyByIdResult = Company | NotFoundError'), findsOneWidget);
        expect(find.textContaining('type Company implements Node {'), findsOneWidget);
        expect(find.textContaining('interface Node {'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'onglet Use Cases & RG en Inbound résout automatiquement et persiste les liens manuels',
      (tester) async {
        tester.view.physicalSize = const Size(1500, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        var contracts = DomainContracts.parse('models:\n  Order: model\n');
        final orderNode = contracts.groups.single.children.single;
        final rgOrder = BusinessRuleSpec(
          id: 'rg_order_001',
          code: 'RG-010',
          title: 'Montant commande positif',
        );
        contracts = contracts.withBusinessRules(orderNode.id, [rgOrder]);

        final ucConfirm = ApplicationUseCaseSpec(
          id: 'uc_confirm',
          code: 'UC-010',
          name: 'ConfirmOrder',
          title: 'Confirmer une commande',
          inboundPort: 'ConfirmOrderUseCase',
          linkedSpecRefs: const ['RG-010'],
        );
        final ucCancel = ApplicationUseCaseSpec(
          id: 'uc_cancel',
          code: 'UC-011',
          name: 'CancelOrder',
          title: 'Annuler une commande',
        );

        var inboundDoc = DomainInboundEndpoints.parse(
          'orders:\n  POST /api/v1/orders/{orderId}/confirm:\n',
          externalTypes: const {'Order'},
        );
        final ep = inboundDoc.endpoints.single;
        inboundDoc = inboundDoc.withDetails(
          ep.id,
          inboundDoc.detailsFor(ep.id).copyWith(
            operationId: 'confirmOrder',
            responsesSource: '200:\n  order: Order!\n',
          ),
        );

        final domain = FunctionalDomain(
          id: 'dom_orders',
          domainCode: 'orders',
          name: 'Commandes',
          contracts: contracts,
          useCaseOrchestration: UseCaseOrchestrationSpec(
            useCases: [ucConfirm, ucCancel],
            sagas: [
              OrchestrationSagaSpec(
                id: 'saga_order',
                code: 'SAGA-001',
                name: 'OrderSaga',
                title: 'Saga commande',
              ),
            ],
          ),
          inboundEndpoints: inboundDoc,
        );
        final catalog = DomainCatalog(domains: [domain]);
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(catalog);

        CapabilityUseCaseJumpTarget? jumpedUc;
        String? jumpedSaga;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: InboundEndpointDetailView(
                controller: controller,
                domainId: domain.id,
                document: inboundDoc,
                endpoint: ep,
                onJumpToUseCase: (t) => jumpedUc = t,
                onJumpToSaga: (domainId, sagaId) =>
                    jumpedSaga = '$domainId/$sagaId',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final tabFinder = find.byKey(const ValueKey('inbound-tab-usecases-rules'));
        expect(tabFinder, findsOneWidget);
        await tester.tap(tabFinder);
        await tester.pumpAndSettle();

        // UC-010 auto-détecté via operationId <-> ConfirmOrderUseCase et RG-010 via UC + Contrat Réponse
        expect(find.byKey(const ValueKey('inbound-links-uc-card-uc_confirm')), findsOneWidget);
        expect(find.byKey(const ValueKey('inbound-links-rg-card-rg_order_001')), findsOneWidget);

        // Bascule en mode gestion et associe manuellement UC-011 + RG-010
        await tester.tap(find.textContaining('Gérer les liens'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('inbound-links-uc-checkbox-uc_cancel')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('inbound-links-rg-checkbox-rg_order_001')));
        await tester.pumpAndSettle();
        final sagaCheckbox = find.byKey(
          const ValueKey('inbound-links-saga-checkbox-saga_order'),
        );
        await tester.ensureVisible(sagaCheckbox);
        await tester.tap(sagaCheckbox);
        await tester.pumpAndSettle();

        final saved = controller.domainCatalog.domains.single.inboundEndpoints!
            .detailsFor(ep.id);
        expect(saved.linkedUseCaseIds, equals(['uc_cancel']));
        expect(saved.linkedBusinessRuleIds, equals(['rg_order_001']));
        expect(saved.linkedSagaIds, equals(['saga_order']));

        // Round-trip JSON
        final restored = DomainInboundEndpoints.fromJson(
          jsonDecode(
            jsonEncode(
              controller.domainCatalog.domains.single.inboundEndpoints!.toJson(),
            ),
          ),
        );
        expect(restored.detailsFor(ep.id).linkedUseCaseIds, equals(['uc_cancel']));
        expect(
          restored.detailsFor(ep.id).linkedBusinessRuleIds,
          equals(['rg_order_001']),
        );
        expect(restored.detailsFor(ep.id).linkedSagaIds, equals(['saga_order']));

        final jumpSaga = find.byKey(
          const ValueKey('inbound-links-jump-saga-saga_order'),
        );
        await tester.ensureVisible(jumpSaga);
        await tester.tap(jumpSaga);
        await tester.pumpAndSettle();
        expect(jumpedSaga, 'dom_orders/saga_order');

        await tester.tap(find.byKey(const ValueKey('inbound-links-jump-uc-uc_confirm')));
        await tester.pumpAndSettle();
        expect(jumpedUc?.useCaseId, 'uc_confirm');
      },
    );
  });
}
