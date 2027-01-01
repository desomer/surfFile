import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/spec_chat_focus.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_outbound_store'));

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
  _MemoryDomainCatalogStore(this._catalog)
    : super(Directory('memory_outbound_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _FakeOutboundAiService implements SpecAiService {
  _FakeOutboundAiService(this.responseJson);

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

void main() {
  test('une écriture sortante ne prévoit aucune relance par défaut', () {
    var mappings = DomainOutboundMappings.parse(
      'partenaire:\n'
      '  GET /stock/{sku}:\n'
      '  POST /reservations:\n'
      '  PUT /stock/{sku}:\n'
      '  MUTATION reserver:\n'
      '  QUERY stock:\n'
      '  PUBLISH stock.reserve:\n',
    );
    Map<String, int> retries() => {
      for (final call in mappings.calls)
        DomainOutboundMappings.methodOf(call): mappings
            .detailsFor(call.id)
            .resilience
            .maxRetries,
    };
    expect(retries(), {
      'GET': 2,
      'POST': 0,
      'PUT': 0,
      'MUTATION': 0,
      'QUERY': 2,
      'PUBLISH': 2,
    });

    // Un réglage enregistré survit à la relecture et aux modifications du DSL.
    final post = mappings.calls.firstWhere(
      (c) => DomainOutboundMappings.methodOf(c) == 'POST',
    );
    mappings = mappings.withDetails(
      post.id,
      mappings
          .detailsFor(post.id)
          .copyWith(resilience: OutboundResiliencePolicy.defaults),
    );
    mappings = mappings.patch('${mappings.source}  DELETE /reservations/{id}:\n');
    expect(retries()['POST'], 2);
    expect(retries()['DELETE'], 0);
    expect(
      OutboundCallDetails.fromJson(
        mappings.detailsFor(post.id).toJson(),
      ).resilience.maxRetries,
      2,
    );
  });

  group('DomainOutboundMappings — modèle, auto-mapping, ACL & prompts Build', () {
    test(
      'accepte REST + PUBLISH/SEND, rejette SUBSCRIBE/RECEIVE, persiste en JSON et auto-mappe camelCase ↔ snake_case',
      () {
        expect(
          () => DomainOutboundMappings.parse(
            'events:\n  SUBSCRIBE orders.created:\n',
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('non autorisée dans le Mapping sortant'),
            ),
          ),
        );
        expect(
          () => DomainOutboundMappings.parse('RECEIVE payments.authorized:\n'),
          throwsFormatException,
        );

        final doc = DomainOutboundMappings.parse('''
stripe:
  POST /v1/payment_intents:
events:
  PUBLISH pricing.{region:string}.updated:
''');
        expect(doc.calls, hasLength(2));
        final stripeCall = doc.calls[0];
        final pubCall = doc.calls[1];
        expect(DomainOutboundMappings.isAsyncCall(stripeCall), isFalse);
        expect(DomainOutboundMappings.isAsyncCall(pubCall), isTrue);
        expect(
          doc.detailsFor(pubCall.id).requestSource,
          contains('parameters:\n  region: string!\n'),
        );

        final orderModel = BusinessObjectSpec(
          id: 'obj_order',
          name: 'Commande',
          technicalName: 'Order',
          attributes: [
            BusinessAttribute(
              id: 'a1',
              name: 'customerEmail',
              type: BusinessAttributeType.email,
              required: true,
            ),
            BusinessAttribute(
              id: 'a2',
              name: 'currency',
              type: BusinessAttributeType.string,
              required: true,
            ),
          ],
        );

        final extSections = Yaml2JsonSchemasParser().parse('''
path:
query:
header:
cookie:
body:
  customer_email: email!
  currency: string!
  amount_cents: int!
''');

        final autoMapped = DomainOutboundMappings.autoMatchFields(
          domainObject: orderModel,
          externalSections: extSections,
          existingRules: const [],
          isRequestDirection: true,
        );
        expect(autoMapped, hasLength(2));
        expect(autoMapped[0].sourcePath, 'customerEmail');
        expect(autoMapped[0].targetPath, 'body.customer_email');
        expect(autoMapped[0].transformKind, OutboundTransformKind.rename);
        expect(autoMapped[1].sourcePath, 'currency');
        expect(autoMapped[1].targetPath, 'body.currency');
        expect(autoMapped[1].transformKind, OutboundTransformKind.direct);

        final enriched = doc.withDetails(
          stripeCall.id,
          OutboundCallDetails(
            title: 'Créer un PaymentIntent Stripe',
            outboundPortName: 'PaymentGatewayPort',
            outboundPortMethod: 'createIntent',
            requestMappings: autoMapped,
            errorMappings: [
              OutboundErrorMappingRule(
                id: 'err_402',
                externalStatusOrCode: '402',
                domainErrorName: 'PaymentDeclinedError',
                retryable: false,
                fallbackStrategy: 'Refus immédiat',
              ),
            ],
            resilience: OutboundResiliencePolicy(
              authScheme: 'bearerAuth',
              secretConfigKey: 'STRIPE_SECRET_KEY',
              timeoutMs: 4000,
              maxRetries: 3,
            ),
          ),
        );

        final restored = DomainOutboundMappings.fromJson(
          jsonDecode(jsonEncode(enriched.toJson())),
        );
        expect(restored, enriched);
        expect(restored.totalMappingsCount, 3);
      },
    );

    test(
      'injecte les mappings ACL, erreurs et résilience dans Build › Outbound',
      () {
        var contracts = DomainContracts.parse('models:\n  Order: model\n');
        final orderEntry = contracts.groups.first.children.first;
        contracts = contracts.withModel(
          orderEntry.id,
          object: BusinessObjectSpec(
            id: orderEntry.id,
            name: 'Order',
            technicalName: 'Order',
            attributes: [
              BusinessAttribute(
                id: 'a_amt',
                name: 'totalAmount',
                type: BusinessAttributeType.number,
                required: true,
              ),
            ],
          ),
        );

        var outbound = DomainOutboundMappings.parse(
          'stripe:\n  POST /v1/payment_intents:\n',
        );
        final call = outbound.calls.single;
        outbound = outbound.withDetails(
          call.id,
          OutboundCallDetails(
            title: 'Paiement Stripe',
            targetServiceId: 'svc_stripe',
            outboundPortName: 'PaymentGatewayPort',
            outboundPortMethod: 'charge',
            requestDomainEntryId: orderEntry.id,
            requestMappings: [
              OutboundFieldMappingRule(
                id: 'r1',
                sourcePath: 'totalAmount',
                targetPath: 'body.amount_cents',
                transformKind: OutboundTransformKind.formula,
                transformExpression: '(totalAmount * 100).round()',
              ),
            ],
            errorMappings: [
              OutboundErrorMappingRule(
                id: 'e1',
                externalStatusOrCode: '402',
                domainErrorName: 'PaymentDeclinedError',
              ),
            ],
            resilience: OutboundResiliencePolicy(
              secretConfigKey: 'STRIPE_SECRET_KEY',
              timeoutMs: 3500,
            ),
          ),
        );

        final domain = FunctionalDomain(
          id: 'dom_pay',
          domainCode: 'payments',
          name: 'Paiements',
          contracts: contracts,
          outboundMappings: outbound,
        );
        final catalog = DomainCatalog(
          domains: [domain],
          microservices: const [
            Microservice(
              id: 'svc_stripe',
              domainId: 'dom_pay',
              serviceCode: 'stripe',
              name: 'Stripe API',
              kind: DomainSystemKind.externalApp,
              vendor: 'Stripe',
            ),
          ],
        );

        final groups = BuildHexaPromptGenerator.generateGroups(
          domain: domain,
          selectedItems: const [],
          catalog: catalog,
          referenceDate: DateTime.utc(2026, 11, 30),
        );
        final outboundGroup = groups.firstWhere(
          (g) => g.prompts.any((p) => p.section == BuildTechStackSection.outbound),
        );
        final implPrompt = outboundGroup.prompts.first.promptMarkdown;
        final testPrompt = outboundGroup.prompts.last.promptMarkdown;

        expect(implPrompt, contains('POST /v1/payment_intents'));
        expect(implPrompt, contains('Stripe API'));
        expect(implPrompt, contains('PaymentGatewayPort.charge'));
        expect(implPrompt, contains('(totalAmount * 100).round()'));
        expect(implPrompt, contains('402'));
        expect(implPrompt, contains('PaymentDeclinedError'));
        expect(implPrompt, contains('STRIPE_SECRET_KEY'));
        expect(testPrompt, contains('402→PaymentDeclinedError'));
      },
    );

    test(
      'supporte GraphQL en Mapping sortant (QUERY/MUTATION/SUBSCRIPTION), ACL, SDL et opération cliente',
      () {
        final doc = DomainOutboundMappings.parse('''
github:
  QUERY repositoryByName:
  MUTATION createIssue:
  SUBSCRIPTION issueUpdated:
''');
        expect(doc.calls, hasLength(3));
        final queryCall = doc.calls[0];
        expect(DomainOutboundMappings.isGraphQlCall(queryCall), isTrue);
        expect(DomainOutboundMappings.isRestCall(queryCall), isFalse);
        expect(DomainOutboundMappings.isAsyncCall(queryCall), isFalse);

        final defaultDetail = doc.detailsFor(queryCall.id);
        expect(defaultDetail.effectiveGraphQlEndpoint, '/graphql');
        expect(defaultDetail.requestSource, contains('arguments:'));
        expect(defaultDetail.responsesSource, contains('data:'));

        final patched = OutboundMappingsAiAgent.applyPatch(doc, <String, Object?>{
          'calls': <Object?>[
            <String, Object?>{
              'group': 'github',
              'method': 'MUTATION',
              'path': 'createIssue',
              'graphqlEndpoint': '/graphql',
              'title': 'Créer une issue GitHub',
              'outboundPortName': 'IssueTrackerPort',
              'outboundPortMethod': 'openIssue',
              'requestSource':
                  'headers:\n  Authorization: string!\narguments:\n  repositoryId: uuid!\n  title: string!\n',
              'responsesSource':
                  'data:\n  issueId: uuid!\n  url: url!\nerrors:\n  code: string!\n',
              'requestMappings': <Object?>[
                <String, Object?>{
                  'sourcePath': 'subject',
                  'targetPath': 'arguments.title',
                  'transformKind': 'rename',
                },
              ],
              'responseMappings': <Object?>[
                <String, Object?>{
                  'sourcePath': 'data.issueId',
                  'targetPath': 'externalRef',
                },
              ],
              'errorMappings': <Object?>[
                <String, Object?>{
                  'externalStatusOrCode': 'FORBIDDEN',
                  'domainErrorName': 'IssueTrackerAccessDenied',
                },
              ],
            },
          ],
        });

        final mutCall = patched.document.calls.firstWhere(
          (c) => DomainOutboundMappings.operationNameOf(c) == 'createIssue',
        );
        final mutDetail = patched.document.detailsFor(mutCall.id);
        expect(mutDetail.requestMappings, hasLength(1));
        expect(mutDetail.responseMappings, hasLength(1));
        expect(mutDetail.errorMappings, hasLength(1));

        final md = OutboundAclExporter.toAclMarkdown(
          call: mutCall,
          details: mutDetail,
        );
        expect(md, contains('GraphQL (`/graphql`)'));
        expect(md, contains('arguments.title'));
        expect(md, contains('data.issueId'));
        expect(md, contains('FORBIDDEN'));

        final parser = Yaml2JsonSchemasParser();
        final reqSections = parser.parse(mutDetail.requestSource);
        final resSections = parser.parse(mutDetail.responsesSource);
        final sdl = OutboundAclExporter.buildGraphQlSdl(
          call: mutCall,
          details: mutDetail,
          requestSections: reqSections,
          responseSections: resSections,
        );
        expect(sdl, contains('type Mutation {'));
        expect(sdl, contains('createIssue(repositoryId: UUID!, title: String!): CreateIssuePayload!'));

        final clientOp = OutboundAclExporter.buildGraphQlClientOperation(
          call: mutCall,
          details: mutDetail,
          requestSections: reqSections,
          responseSections: resSections,
        );
        expect(clientOp, contains('mutation CreateIssue(\$repositoryId: UUID!, \$title: String!)'));
        expect(clientOp, contains('createIssue(repositoryId: \$repositoryId, title: \$title)'));
        expect(clientOp, contains('issueId'));

        final restored = DomainOutboundMappings.fromJson(
          jsonDecode(jsonEncode(patched.document.toJson())),
        );
        expect(restored.calls, hasLength(3));
        expect(
          restored.detailsFor(mutCall.id).effectiveGraphQlEndpoint,
          '/graphql',
        );
      },
    );

    test(
      'synchronise les signatures GraphQL inline et types partagés en Mapping sortant (SDL + opération cliente union)',
      () {
        final doc = DomainOutboundMappings.parse('''
interface Node:
  id: id!

type Issue implements Node:
  id: id!
  title: string!

type RateLimitError:
  retryAfter: int!

github:
  QUERY issueById(id:id!): Issue | RateLimitError
''');
        expect(doc.calls, hasLength(1));
        expect(doc.schemaTypes, hasLength(3));
        final call = doc.calls.single;
        final detail = doc.detailsFor(call.id);
        expect(detail.requestSource, contains('id: id!'));
        expect(detail.responsesSource, contains('data: Issue | RateLimitError'));

        final parser = Yaml2JsonSchemasParser(externalTypes: doc.schemaTypeNames);
        final reqSections = parser.parse(detail.requestSource);
        final resSections = parser.parse(detail.responsesSource);

        final sdl = OutboundAclExporter.buildGraphQlSdl(
          call: call,
          details: detail,
          requestSections: reqSections,
          responseSections: resSections,
          sharedTypes: doc.schemaTypes,
        );
        expect(sdl, contains('interface Node {\n  id: ID!\n}'));
        expect(sdl, contains('type Issue implements Node {\n  id: ID!\n  title: String!\n}'));
        expect(sdl, contains('union IssueByIdResult = Issue | RateLimitError'));
        expect(sdl, contains('issueById(id: ID!): IssueByIdResult'));

        final clientOp = OutboundAclExporter.buildGraphQlClientOperation(
          call: call,
          details: detail,
          requestSections: reqSections,
          responseSections: resSections,
          sharedTypes: doc.schemaTypes,
        );
        expect(clientOp, contains('query IssueById(\$id: ID!)'));
        expect(clientOp, contains('__typename'));
        expect(clientOp, contains('... on Issue {'));
        expect(clientOp, contains('... on RateLimitError {'));
      },
    );
  });

  group('OutboundMappingView — Chat IA, Double Arbre Modèle ↔ API & Systèmes', () {
    Future<({SpecForgeController controller, _FakeOutboundAiService ai})>
    buildFixture({DomainOutboundMappings? outboundMappings}) async {
      var contracts = DomainContracts.parse(
        'models:\n  Order: model\n  PaymentResult: xresponsedto\n',
      );
      final orderNode = contracts.groups.first.children[0];
      contracts = contracts.withModel(
        orderNode.id,
        object: BusinessObjectSpec(
          id: orderNode.id,
          name: 'Commande',
          technicalName: 'Order',
          attributes: [
            BusinessAttribute(
              id: 'attr_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_email',
              name: 'customerEmail',
              type: BusinessAttributeType.email,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_total',
              name: 'totalAmount',
              type: BusinessAttributeType.number,
              required: true,
            ),
          ],
        ),
      );

      final ai = _FakeOutboundAiService(
        jsonEncode({
          'message': 'Appel Stripe et mapping ACL proposés.',
          'askUser': null,
          'specPatch': {
            'calls': [
              {
                'group': 'stripe',
                'method': 'POST',
                'path': '/v1/payment_intents',
                'title': 'Créer une intention de paiement',
                'targetService': 'stripe',
                'outboundPortName': 'PaymentGatewayPort',
                'outboundPortMethod': 'createIntent',
                'requestDomainModel': 'Order',
                'responseDomainModel': 'PaymentResult',
                'requestSource':
                    'path:\nquery:\nheader:\n  Idempotency-Key: string!\ncookie:\nbody:\n  customer_email: email!\n  amount_cents: int!\n',
                'responsesSource': '200:\n  id: string!\n  status: string!\n',
                'requestMappings': [
                  {
                    'sourceKind': 'domainField',
                    'sourcePath': 'totalAmount',
                    'targetPath': 'body.amount_cents',
                    'transformKind': 'formula',
                    'transformExpression': '(totalAmount * 100).round()',
                  },
                ],
                'errorMappings': [
                  {
                    'externalStatusOrCode': '402',
                    'domainErrorName': 'PaymentDeclinedError',
                    'retryable': false,
                  },
                ],
              },
            ],
          },
        }),
      );

      final catalog = DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom_sales',
            domainCode: 'sales',
            name: 'Ventes',
            contracts: contracts,
            outboundMappings: outboundMappings,
            useCaseOrchestration: UseCaseOrchestrationSpec(
              useCases: [
                ApplicationUseCaseSpec(
                  id: 'uc_pay',
                  code: 'UC-001',
                  name: 'CheckoutOrder',
                  title: 'Payer la commande',
                  outboundPorts: const ['PaymentGatewayPort'],
                  possibleErrors: const ['PaymentDeclinedError'],
                ),
              ],
            ),
          ),
        ],
        microservices: const [
          Microservice(
            id: 'svc_stripe',
            domainId: 'dom_sales',
            serviceCode: 'stripe',
            name: 'Stripe',
            kind: DomainSystemKind.externalApp,
            vendor: 'Stripe Inc.',
          ),
        ],
      );

      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        aiService: ai,
      );
      await controller.updateDomainCatalog(catalog);
      return (controller: controller, ai: ai);
    }

    testWidgets(
      'génère un appel externe via le chat IA puis édite le mapping dans le Double Arbre côte-à-côte',
      (tester) async {
        tester.view.physicalSize = const Size(1680, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final (:controller, :ai) = await buildFixture();
        final nav = OutboundMappingNavigationController();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OutboundMappingView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
                navigationController: nav,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Vérifie que la carte DesignLinksView n'est plus grisée
        final sections = DesignLinksView.buildDefaultSections(
          domainCatalog: controller.domainCatalog,
        );
        final outboundLink = sections
            .expand((s) => s.items)
            .firstWhere((i) => i.id == 'outbound_mapping');
        expect(outboundLink.isComingSoon, isFalse);

        // Chat IA à gauche : envoie la 1re suggestion rapide
        expect(
          find.byKey(const ValueKey('outbound-mappings-chat-pane')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('outbound-mappings-chat-quick-0')),
        );
        await tester.pumpAndSettle();

        // Le prompt contient bien Stripe, PaymentGatewayPort et Order
        expect(ai.lastPrompt, contains('Stripe'));
        expect(ai.lastPrompt, contains('PaymentGatewayPort'));
        expect(ai.lastPrompt, contains('Order'));

        // L'appel généré apparaît dans le TreeView avec le badge Stripe et 2 ACL
        expect(find.text('/v1/payment_intents'), findsOneWidget);
        expect(find.text('2 ACL'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SpecChatFocusToggle),
            matching: find.byType(SpecChatFocusButton),
          ),
          findsNothing,
        );

        // Clic sur la route pour ouvrir la fiche Niveau 1 et son Double Arbre
        await tester.tap(
          find.byKey(
            const ValueKey('open-outbound-stripe.POST /v1/payment_intents'),
          ),
        );
        await tester.pumpAndSettle();
        expect(nav.level, 1);

        // Les 3 colonnes du Double Arbre sont présentes
        expect(
          find.byKey(const ValueKey('outbound-dual-domain-column')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('outbound-dual-rules-column')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('outbound-dual-external-column')),
          findsOneWidget,
        );

        // Couverture initiale : 1/3 champs externes obligatoires mappés (amount_cents)
        expect(find.text('1/3 requis mappé(s)'), findsOneWidget);

        // Clique sur « Auto-mapper » -> customerEmail est automatiquement lié à body.customer_email
        await tester.tap(find.byKey(const ValueKey('outbound-auto-map-btn')));
        await tester.pumpAndSettle();
        expect(find.text('2/3 requis mappé(s)'), findsOneWidget);

        // Sélectionne `id` dans l'arbre Modèle à gauche et `header.Idempotency-Key` à droite puis « Lier la sélection »
        await tester.tap(find.byKey(const ValueKey('domain-leaf-id')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('external-leaf-header.Idempotency-Key')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('outbound-link-selection-btn')),
        );
        await tester.pumpAndSettle();

        // Couverture 100 % : 3/3 requis mappés !
        expect(find.text('3/3 requis mappé(s)'), findsOneWidget);

        // Bascule sur l'aperçu ACL & OpenAPI
        await tester.tap(
          find.byKey(const ValueKey('outbound-tab-acl-preview')),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Anti-Corruption Layer — `POST /v1/payment_intents`'),
          findsOneWidget,
        );

        nav.dispose();
        controller.dispose();
      },
    );

    testWidgets(
      'le focus des appels sortants reste indépendant de la fiche ouverte',
      (tester) async {
        tester.view.physicalSize = const Size(1680, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final document = DomainOutboundMappings.parse(
          'stripe:\n  POST /v1/payment_intents:\n  GET /v1/payment_intents:\n',
        );
        final (:controller, :ai) = await buildFixture(outboundMappings: document);
        final nav = OutboundMappingNavigationController();
        addTearDown(controller.dispose);
        addTearDown(nav.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OutboundMappingView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
                navigationController: nav,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final getCall = document.calls.firstWhere(
          (node) => DomainOutboundMappings.methodOf(node) == 'GET',
        );
        await tester.tap(
          find.descendant(
            of: find.byWidgetPredicate(
              (widget) => widget is SpecChatFocusToggle && widget.itemId == getCall.id,
            ),
            matching: find.byType(SpecChatFocusButton),
          ),
        );
        await tester.pumpAndSettle();
        expect(nav.level, 0);
        await tester.tap(
          find.byKey(
            const ValueKey('open-outbound-stripe.POST /v1/payment_intents'),
          ),
        );
        await tester.pumpAndSettle();
        expect(nav.level, 1);
        expect(
          find.text('Focus IA (1)'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('outbound-mappings-chat-input')),
          'Vérifie le mapping.',
        );
        await tester.tap(
          find.byKey(const ValueKey('outbound-mappings-chat-send')),
        );
        await tester.pumpAndSettle();
        expect(
          ai.lastPrompt,
          contains('- GET /v1/payment_intents (id: ${getCall.id})'),
        );
      },
    );

    testWidgets(
      'redimensionne les 3 colonnes via les 2 split handles et tronque les formules longues sans overflow',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final domain = FunctionalDomain(
          id: 'dom_mail',
          domainCode: 'tools',
          name: 'Outils',
        );
        final details = OutboundCallDetails(
          requestMappings: [
            OutboundFieldMappingRule(
              id: 'rule_long',
              sourcePath: 'campaign',
              targetPath: 'body.Messages',
              transformKind: OutboundTransformKind.formula,
              transformExpression:
                  '{{ From: { Email: "noreply@budget-it.internal", Name: "Socle Paramétrique IT" }, CustomID: id, Variables: { fiscalYearId, openDate, closeDate, hasTriggerFailureAlert } }}',
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OutboundDualTreeMapper(
                domain: domain,
                catalog: DomainCatalog(domains: [domain]),
                details: details,
                requestSections: Yaml2JsonSchemasParser().parse(
                  'body:\n  Messages: json!\n',
                ),
                responseSections: const [],
                onSaveDetails: (_) async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final leftHandle = find.byKey(
          const ValueKey('outbound-dual-left-split-handle'),
        );
        final rightHandle = find.byKey(
          const ValueKey('outbound-dual-right-split-handle'),
        );
        final domainCol = find.byKey(
          const ValueKey('outbound-dual-domain-column'),
        );
        final externalCol = find.byKey(
          const ValueKey('outbound-dual-external-column'),
        );

        expect(leftHandle, findsOneWidget);
        expect(rightHandle, findsOneWidget);

        final initialDomainW = tester.getSize(domainCol).width;
        final initialExternalW = tester.getSize(externalCol).width;

        // Glisse le split gauche vers la droite (+80 px)
        await tester.drag(leftHandle, const Offset(80, 0));
        await tester.pumpAndSettle();
        expect(tester.getSize(domainCol).width, greaterThan(initialDomainW));

        // Glisse le split droit vers la gauche (-80 px -> élargit la colonne droite)
        await tester.drag(rightHandle, const Offset(-80, 0));
        await tester.pumpAndSettle();
        expect(
          tester.getSize(externalCol).width,
          greaterThan(initialExternalW),
        );

        // Double-clic sur chaque split pour réinitialiser la largeur
        await tester.tap(leftHandle);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(leftHandle);
        await tester.pumpAndSettle();
        expect(tester.getSize(domainCol).width, closeTo(initialDomainW, 1.0));

        await tester.tap(rightHandle);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(rightHandle);
        await tester.pumpAndSettle();
        expect(
          tester.getSize(externalCol).width,
          closeTo(initialExternalW, 1.0),
        );
      },
    );

    testWidgets(
      'onglet Use Cases & RG détecte automatiquement les dépendances et persiste les liens manuels',
      (tester) async {
        tester.view.physicalSize = const Size(1500, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        var contracts = DomainContracts.parse('models:\n  Sale: model\n');
        final saleNode = contracts.groups.single.children.single;
        final rg1 = BusinessRuleSpec(
          id: 'rg_sale_001',
          code: 'RG-001',
          title: 'Secret opérateur valide requis',
        );
        final rg2 = BusinessRuleSpec(
          id: 'rg_sale_002',
          code: 'RG-002',
          title: 'Clé PGP vérifiée',
        );
        contracts = contracts.withBusinessRules(saleNode.id, [rg1, rg2]);

        final uc1 = ApplicationUseCaseSpec(
          id: 'uc_067',
          code: 'UC-067',
          name: 'ExecuteBulkStrategyAction',
          title: 'Exécuter une action de masse',
          outboundPorts: const ['UserPasswordHashService'],
          linkedSpecRefs: const ['RG-001'],
          businessRules: const ['Fallback CRON si cache expiré'],
        );
        final uc2 = ApplicationUseCaseSpec(
          id: 'uc_051',
          code: 'UC-051',
          name: 'TransmitEnrichedOrder',
          title: 'Transmettre une commande enrichie',
        );

        var outboundDoc = DomainOutboundMappings.parse('''
external:
  GET /v1/projects/{projectId}/secrets/{secretId}/versions/{version}:access:
''');
        final call = outboundDoc.calls.single;
        outboundDoc = outboundDoc.withDetails(
          call.id,
          outboundDoc.detailsFor(call.id).copyWith(
            outboundPortName: 'UserPasswordHashService',
            requestDomainEntryId: saleNode.id,
          ),
        );

        final domain = FunctionalDomain(
          id: 'dom_oms',
          domainCode: 'oms',
          name: 'OMS',
          contracts: contracts,
          useCaseOrchestration: UseCaseOrchestrationSpec(
            useCases: [uc1, uc2],
            sagas: [
              OrchestrationSagaSpec(
                id: 'saga_sale',
                code: 'SAGA-001',
                name: 'SaleSaga',
                title: 'Saga vente',
              ),
            ],
          ),
          outboundMappings: outboundDoc,
        );
        final catalog = DomainCatalog(domains: [domain]);
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(catalog);

        CapabilityUseCaseJumpTarget? jumpedUc;
        CapabilityBusinessRuleJumpTarget? jumpedRg;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OutboundMappingDetailView(
                controller: controller,
                domainId: domain.id,
                document: outboundDoc,
                call: call,
                onJumpToUseCase: (t) => jumpedUc = t,
                onJumpToBusinessRule: (t) => jumpedRg = t,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Ouvre le 5e onglet Use Cases & RG
        final tabFinder = find.byKey(const ValueKey('outbound-tab-usecases-rules'));
        expect(tabFinder, findsOneWidget);
        await tester.tap(tabFinder);
        await tester.pumpAndSettle();

        // UC-067 détecté auto via Port UserPasswordHashService + RG-001/RG-002 via UC & modèle + règle inline
        expect(find.byKey(const ValueKey('outbound-links-uc-card-uc_067')), findsOneWidget);
        expect(find.byKey(const ValueKey('outbound-links-uc-card-uc_051')), findsNothing);
        expect(find.byKey(const ValueKey('outbound-links-rg-card-rg_sale_001')), findsOneWidget);
        expect(find.text('Fallback CRON si cache expiré'), findsOneWidget);

        // Épingle le lien auto UC-067 -> persisté dans le contrôleur
        await tester.tap(find.byKey(const ValueKey('outbound-links-pin-uc-uc_067')));
        await tester.pumpAndSettle();
        var savedDetails = controller.domainCatalog.domains.single.outboundMappings!
            .detailsFor(call.id);
        expect(savedDetails.linkedUseCaseIds, equals(['uc_067']));

        // Bascule en mode « Gérer les liens » et coche UC-051 + RG-002
        await tester.tap(find.textContaining('Gérer les liens ('));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('outbound-links-uc-checkbox-uc_051')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('outbound-links-rg-checkbox-rg_sale_002')));
        await tester.pumpAndSettle();
        final sagaCheckbox = find.byKey(
          const ValueKey('outbound-links-saga-checkbox-saga_sale'),
        );
        await tester.ensureVisible(sagaCheckbox);
        await tester.tap(sagaCheckbox);
        await tester.pumpAndSettle();

        savedDetails = controller.domainCatalog.domains.single.outboundMappings!
            .detailsFor(call.id);
        expect(savedDetails.linkedUseCaseIds, containsAll(['uc_067', 'uc_051']));
        expect(savedDetails.linkedBusinessRuleIds, equals(['rg_sale_002']));
        expect(savedDetails.linkedSagaIds, equals(['saga_sale']));

        // Round-trip JSON des liens persistés
        final restored = DomainOutboundMappings.fromJson(
          jsonDecode(
            jsonEncode(
              controller.domainCatalog.domains.single.outboundMappings!.toJson(),
            ),
          ),
        );
        expect(
          restored.detailsFor(call.id).linkedUseCaseIds,
          equals(['uc_067', 'uc_051']),
        );
        expect(
          restored.detailsFor(call.id).linkedBusinessRuleIds,
          equals(['rg_sale_002']),
        );
        expect(restored.detailsFor(call.id).linkedSagaIds, equals(['saga_sale']));

        // Saut vers Use Case et RG
        await tester.tap(find.byKey(const ValueKey('outbound-links-jump-uc-uc_067')));
        await tester.pumpAndSettle();
        expect(jumpedUc?.useCaseId, 'uc_067');
        await tester.tap(find.byKey(const ValueKey('outbound-links-jump-rg-rg_sale_001')));
        await tester.pumpAndSettle();
        expect(jumpedRg?.ruleId, 'rg_sale_001');
      },
    );

    testWidgets(
      'résout et déplie les références (modèles, VO composites, types SDL partagés) dans le Double Arbre et l’onglet Contrat externe en stoppant les cycles',
      (tester) async {
        tester.view.physicalSize = const Size(1800, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        var contracts = DomainContracts.parse('''
models:
  SaleData: model
  SaleIdentifiers: model
  SaleStatus: model
''');
        final entries = contracts.groups.single.children;
        final saleDataEntry = entries.firstWhere(
          (e) => DomainContracts.technicalNameOf(e) == 'SaleData',
        );
        final identifiersEntry = entries.firstWhere(
          (e) => DomainContracts.technicalNameOf(e) == 'SaleIdentifiers',
        );
        final statusEntry = entries.firstWhere(
          (e) => DomainContracts.technicalNameOf(e) == 'SaleStatus',
        );

        final addressVo = ValueObjectSpec(
          id: 'vo_postal_address',
          name: 'Adresse postale',
          technicalName: 'PostalAddress',
          kind: ValueObjectKind.composite,
          fields: [
            BusinessAttribute(
              id: 'attr_street',
              name: 'streetLine',
              type: BusinessAttributeType.string,
              required: true,
              description: 'Libellé de voie',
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
          identifiersEntry.id,
          object: BusinessObjectSpec(
            id: identifiersEntry.id,
            name: 'Identifiants commande',
            technicalName: 'SaleIdentifiers',
            attributes: [
              BusinessAttribute(
                id: 'id_order',
                name: 'orderId',
                type: BusinessAttributeType.string,
                required: true,
                description: 'Numéro de commande OMS',
              ),
              BusinessAttribute(
                id: 'id_customer',
                name: 'customerId',
                type: BusinessAttributeType.string,
                required: true,
              ),
              BusinessAttribute(
                id: 'id_addr',
                name: 'billingAddress',
                type: BusinessAttributeType.valueObject,
                valueObjectId: addressVo.id,
              ),
            ],
          ),
        );
        contracts = contracts.withModel(
          statusEntry.id,
          object: BusinessObjectSpec(
            id: statusEntry.id,
            name: 'Statut de vente',
            technicalName: 'SaleStatus',
            attributes: [
              BusinessAttribute(
                id: 'st_code',
                name: 'statusCode',
                type: BusinessAttributeType.string,
                required: true,
              ),
            ],
          ),
        );
        contracts = contracts.withModel(
          saleDataEntry.id,
          object: BusinessObjectSpec(
            id: saleDataEntry.id,
            name: 'SaleData',
            technicalName: 'SaleData',
            attributes: [
              BusinessAttribute(
                id: 's_identifiers',
                name: 'identifiers',
                type: BusinessAttributeType.reference,
                referenceObjectId: identifiersEntry.id,
                required: true,
              ),
              BusinessAttribute(
                id: 's_status',
                name: 'saleStatus',
                type: BusinessAttributeType.reference,
                referenceObjectId: statusEntry.id,
                required: true,
                isArray: true,
              ),
              BusinessAttribute(
                id: 's_parent',
                name: 'parentSale',
                type: BusinessAttributeType.reference,
                referenceObjectId: saleDataEntry.id,
                nullable: true,
              ),
            ],
          ),
        );

        var outboundDoc = DomainOutboundMappings.parse(
          '''
input CreateOrUpdateBillingCustomerRequest:
  customerId: string!
  companyName: string!
  billingAddress: PostalAddress

sage:
  MUTATION CreateCustomer:
''',
          externalTypes: const {
            'SaleData',
            'SaleIdentifiers',
            'SaleStatus',
            'PostalAddress',
            'CreateOrUpdateBillingCustomerRequest',
          },
        );
        final call = outboundDoc.calls.single;
        outboundDoc = outboundDoc.withDetails(
          call.id,
          outboundDoc.detailsFor(call.id).copyWith(
            requestDomainEntryId: saleDataEntry.id,
            requestSource: '''
headers:
  Authorization: string!
arguments:
  data: CreateOrUpdateBillingCustomerRequest!
''',
            responsesSource: '''
data:
  customerId: string!
''',
          ),
        );

        final domain = FunctionalDomain(
          id: 'dom_orders',
          domainCode: 'orders',
          name: 'Gestion des commandes',
          contracts: contracts,
          valueObjects: [addressVo],
          outboundMappings: outboundDoc,
        );
        final catalog = DomainCatalog(domains: [domain]);
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(catalog),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(catalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OutboundMappingDetailView(
                controller: controller,
                domainId: domain.id,
                document: outboundDoc,
                call: call,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Aucun libellé brut "ref" / "ref[]" : les vrais noms de types apparaissent en pastille
        expect(find.text('ref'), findsNothing);
        expect(find.text('ref[]'), findsNothing);
        expect(find.text('SaleIdentifiers'), findsOneWidget);
        expect(find.text('SaleStatus[]'), findsOneWidget);
        expect(find.text('SaleData?'), findsOneWidget);
        expect(find.text('↻ récursif'), findsOneWidget);

        // Les sous-attributs du modèle domaine et du VO composite sont dépliés
        expect(find.text('orderId*'), findsOneWidget);
        expect(find.text('statusCode*'), findsOneWidget);
        expect(find.text('Numéro de commande OMS'), findsOneWidget);

        // Côté contrat externe, CreateOrUpdateBillingCustomerRequest est déplié (y compris son VO PostalAddress)
        expect(
          find.text('CreateOrUpdateBillingCustomerRequest'),
          findsOneWidget,
        );
        expect(find.text('companyName*'), findsOneWidget);
        expect(find.text('streetLine*'), findsNWidgets(2));

        // Couverture des champs requis externes : Authorization + customerId + companyName = 3 requis
        expect(find.text('0/3 requis mappé(s)'), findsOneWidget);

        // Liaison manuelle de deux champs feuilles imbriqués :
        // identifiers.customerId -> arguments.data.customerId
        await tester.tap(
          find.byKey(const ValueKey('domain-leaf-identifiers.customerId')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey('external-leaf-arguments.data.customerId'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('outbound-link-selection-btn')),
        );
        await tester.pumpAndSettle();

        expect(find.text('1/3 requis mappé(s)'), findsOneWidget);
        final savedRules = controller
            .domainCatalog
            .domains
            .single
            .outboundMappings!
            .detailsFor(call.id)
            .requestMappings;
        expect(savedRules, hasLength(1));
        expect(savedRules.single.sourcePath, 'identifiers.customerId');
        expect(savedRules.single.targetPath, 'arguments.data.customerId');

        // Auto-mapper détecte aussi les champs imbriqués dans le VO composite (streetLine & zipCode)
        await tester.tap(find.byKey(const ValueKey('outbound-auto-map-btn')));
        await tester.pumpAndSettle();
        final afterAuto = controller
            .domainCatalog
            .domains
            .single
            .outboundMappings!
            .detailsFor(call.id)
            .requestMappings;
        expect(
          afterAuto.any(
            (r) =>
                r.sourcePath == 'identifiers.billingAddress.streetLine' &&
                r.targetPath == 'arguments.data.billingAddress.streetLine',
          ),
          isTrue,
        );

        // Vérifie aussi que l'onglet « Contrat externe » déplie CreateOrUpdateBillingCustomerRequest
        await tester.tap(
          find.byKey(const ValueKey('outbound-tab-external-contract')),
        );
        await tester.pumpAndSettle();
        expect(find.text('companyName*'), findsOneWidget);
        expect(find.text('streetLine*'), findsOneWidget);
      },
    );
  });
}
