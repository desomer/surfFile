import 'package:flutter_test/flutter_test.dart';
import 'package:super_schema_dsl/json_browser.dart';
import 'package:super_schema_dsl/yaml2jsonschemas_parser.dart';

const _example = '''
User:
  id: uuid!
  firstname: string!
  lastname: string!
  age: int
  status : string(enum)

  email: email | null

  tags[]: string

  address:
    street: string!
    city: string!
    zipCode: string!

Company:
  id: uuid!
  name: string!

  employees[]: User

Page:
  title: string!
  content[]: TextBlock | ImageBlock | VideoBlock
  content2:
     oneOf:
       - TextBlock
       - ImageBlock
       - VideoBlock


TextBlock:
  text: string!

ImageBlock:
  url: url!
  alt: string

VideoBlock:
  url: url!

Webhook:
  headers: json
  payload: json

Response:
  data: User | Company | Error

Error:
  code: int(enum)
  level: enum(low, high, 3)
''';

void main() {
  test('external types are opt-in and do not become root definitions', () {
    const source = 'models:\n  sale: model';
    expect(() => Yaml2JsonSchemasParser().parse(source), throwsFormatException);
    final parser = Yaml2JsonSchemasParser(externalTypes: {'model'});
    expect(parser.parse(source).single.children.single.type, 'model');
    expect(() => parser.parse('models:\n  sale: other'), throwsFormatException);
  });
  late Yaml2JsonSchemasParser parser;

  setUp(() {
    var next = 0;
    parser = Yaml2JsonSchemasParser(generateId: () => 'id${next++}');
  });

  JsonNode at(List<JsonNode> roots, String path) {
    Iterable<JsonNode> walk(List<JsonNode> nodes) sync* {
      for (final node in nodes) {
        yield node;
        yield* walk(node.children);
      }
    }

    return walk(roots).firstWhere((node) => node.path == path);
  }

  test('parses the example into one root node per definition', () {
    final roots = parser.parse(_example);

    expect(roots.map((node) => node.name), [
      'User',
      'Company',
      'Page',
      'TextBlock',
      'ImageBlock',
      'VideoBlock',
      'Webhook',
      'Response',
      'Error',
    ]);
    expect(roots.every((node) => node.type == 'object'), isTrue);

    final id = at(roots, 'User.id');
    expect(id.type, 'uuid');
    expect(id.properties, {'required': true});
    expect(id.value, 'uuid!');
    expect(at(roots, 'User.age').properties, isEmpty);
    expect(at(roots, 'User.status').type, 'string');
    expect(at(roots, 'User.status').properties, {'enum': []});
    expect(at(roots, 'User.email').type, 'email');
    expect(at(roots, 'User.email').properties, {'nullable': true});
    expect(at(roots, 'User.tags').type, 'string');
    expect(at(roots, 'User.tags').properties, {'array': true});

    final address = at(roots, 'User.address');
    expect(address.type, 'object');
    expect(address.children.map((node) => node.name), [
      'street',
      'city',
      'zipCode',
    ]);
    expect(at(roots, 'User.address.zipCode').properties, {'required': true});

    final employees = at(roots, 'Company.employees');
    expect(employees.type, 'User');
    expect(employees.properties, {'array': true});

    final content = at(roots, 'Page.content');
    expect(content.type, 'union');
    expect(content.properties, {'array': true});
    expect(content.children.map((node) => (node.name, node.type)), [
      ('[0]', 'TextBlock'),
      ('[1]', 'ImageBlock'),
      ('[2]', 'VideoBlock'),
    ]);

    final content2 = at(roots, 'Page.content2');
    expect(content2.type, 'oneOf');
    expect(content2.children.map((node) => node.type), [
      'TextBlock',
      'ImageBlock',
      'VideoBlock',
    ]);

    expect(at(roots, 'Webhook.headers').type, 'json');
    expect(at(roots, 'Response.data').type, 'union');
    expect(at(roots, 'Error.code').type, 'int');
    expect(at(roots, 'Error.code').properties, {'enum': []});
    expect(at(roots, 'Error.level').type, 'enum');
    expect(at(roots, 'Error.level').properties, {
      'enum': ['low', 'high', 3],
    });

    final json = content.toJson();
    expect(json['properties'], {'array': true});
    expect(json['propertiesText'], '{array: true}');
    expect(json['children'], hasLength(3));
    expect(json['description'], 'TextBlock | ImageBlock | VideoBlock');
  });

  test('supports value suffixes, nullable unions and inline compositions', () {
    final roots = parser.parse('''
A:
  ids: uuid[]!
  typed: string(red, "blue, dark")
  scores: number(1, 2.5)
  either: A | B | null
  mixed:
    allOf:
      - A
      - extra: string
  loose:
    anyOf: A | B
  tag!: string
  list[]!:
    name: string
B: json
''');
    expect(at(roots, 'A.ids').properties, {'array': true, 'required': true});
    expect(at(roots, 'A.typed').properties, {
      'enum': ['red', 'blue, dark'],
    });
    expect(at(roots, 'A.scores').properties, {
      'enum': [1, 2.5],
    });
    final either = at(roots, 'A.either');
    expect(either.type, 'union');
    expect(either.properties, {'nullable': true});
    expect(either.children.map((node) => node.type), ['A', 'B']);
    expect(at(roots, 'A.mixed[1]').type, 'object');
    expect(at(roots, 'A.mixed[1].extra').type, 'string');
    expect(at(roots, 'A.loose').type, 'anyOf');
    expect(at(roots, 'A.loose').children, hasLength(2));
    expect(at(roots, 'A.tag').properties, {'required': true});
    expect(at(roots, 'A.list').type, 'object');
    expect(at(roots, 'A.list').properties, {'array': true, 'required': true});
    expect(at(roots, 'B').type, 'json');
    expect(parser.parse(''), isEmpty);
  });

  test('supports nullable modifier ? and default values =', () {
    final roots = parser.parse('''
Order:
  quantity: int! = 1
  completed: bool = false
  message: string?
  nullableDefault: string? = null
  title: string = "Mon titre"
  rate: number = 3.14
  tags[]: string = ["urgent"]
  role: enum(admin, guest) = admin
  flag!?: bool = true
  optionalKey?: int = 10
''');
    final quantity = at(roots, 'Order.quantity');
    expect(quantity.type, 'int');
    expect(quantity.properties, {'required': true, 'default': 1});

    final completed = at(roots, 'Order.completed');
    expect(completed.type, 'bool');
    expect(completed.properties, {'default': false});

    final message = at(roots, 'Order.message');
    expect(message.type, 'string');
    expect(message.properties, {'nullable': true});

    final nullableDefault = at(roots, 'Order.nullableDefault');
    expect(nullableDefault.type, 'string');
    expect(nullableDefault.properties, {'nullable': true, 'default': null});

    final title = at(roots, 'Order.title');
    expect(title.type, 'string');
    expect(title.properties, {'default': 'Mon titre'});

    final rate = at(roots, 'Order.rate');
    expect(rate.type, 'number');
    expect(rate.properties, {'default': 3.14});

    final tags = at(roots, 'Order.tags');
    expect(tags.type, 'string');
    expect(tags.properties, {
      'array': true,
      'default': ['urgent'],
    });

    final role = at(roots, 'Order.role');
    expect(role.type, 'enum');
    expect(role.properties, {
      'enum': ['admin', 'guest'],
      'default': 'admin',
    });

    final flag = at(roots, 'Order.flag');
    expect(flag.type, 'bool');
    expect(flag.properties, {
      'required': true,
      'nullable': true,
      'default': true,
    });

    final optionalKey = at(roots, 'Order.optionalKey');
    expect(optionalKey.type, 'int');
    expect(optionalKey.properties, {'nullable': true, 'default': 10});

    // Validations d'erreurs sur les valeurs par défaut
    expect(
      () => parser.parse('A:\n  qty: int ='),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('valeur par défaut attendue après « = »'),
        ),
      ),
    );
    expect(
      () => parser.parse('A:\n  qty: int = abc'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('doit être un entier'),
        ),
      ),
    );
    expect(
      () => parser.parse('A:\n  flag: bool = 123'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('doit être un booléen'),
        ),
      ),
    );
    expect(
      () => parser.parse('A:\n  qty: int = null'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('ne peut pas être null sur un champ non nullable'),
        ),
      ),
    );
  });

  test('parses openAPI-style endpoints (METHOD /path) and nested schemas', () {
    final roots = parser.parse('''
Pet:
  id: uuid!
  name: string!
  tag: string?

GET /pets/{petId}:
  params:
    petId: uuid!
  response: Pet?

POST /pets:
  body:
    name: string!
    tag: string? = null
  response: Pet

DELETE /pets/{petId}:
  params:
    petId: uuid!
  response: bool
''');

    expect(roots.map((node) => node.name), [
      'Pet',
      'GET /pets/{petId}',
      'POST /pets',
      'DELETE /pets/{petId}',
    ]);

    final petModel = at(roots, 'Pet');
    expect(petModel.type, 'object');

    final getEndpoint = at(roots, 'GET /pets/{petId}');
    expect(getEndpoint.type, 'endpoint');
    expect(getEndpoint.properties, {
      'method': 'GET',
      'path': '/pets/{petId}',
    });

    final params = at(roots, 'GET /pets/{petId}.params');
    expect(params.type, 'object');

    final petId = at(roots, 'GET /pets/{petId}.params.petId');
    expect(petId.type, 'uuid');
    expect(petId.properties, {'required': true});

    final getResponse = at(roots, 'GET /pets/{petId}.response');
    expect(getResponse.type, 'Pet');
    expect(getResponse.properties, {'nullable': true});

    final postEndpoint = at(roots, 'POST /pets');
    expect(postEndpoint.type, 'endpoint');
    expect(postEndpoint.properties, {
      'method': 'POST',
      'path': '/pets',
    });
    expect(at(roots, 'POST /pets.body.name').properties, {'required': true});
    expect(at(roots, 'POST /pets.body.tag').properties, {
      'nullable': true,
      'default': null,
    });
    expect(at(roots, 'POST /pets.response').type, 'Pet');

    final deleteEndpoint = at(roots, 'DELETE /pets/{petId}');
    expect(deleteEndpoint.type, 'endpoint');
    expect(deleteEndpoint.properties, {
      'method': 'DELETE',
      'path': '/pets/{petId}',
    });
    expect(at(roots, 'DELETE /pets/{petId}.response').type, 'bool');

    // Rejets d'erreurs
    expect(
      () => parser.parse('GET /invalid: "not an object"'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('un endpoint attend un objet de sections'),
        ),
      ),
    );
    expect(
      () => parser.parse('GET /missing:\n  response: UnknownModel'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('type inconnu « UnknownModel »'),
        ),
      ),
    );
  });

  test('parses conditional fields and exposes their condition in the tree', () {
    final roots = parser.parse('''
Payment:
  paymentType: enum(card, transfer)!
  when paymentType == card:
    cardNumber: string!
    expiryDate: string!
  when paymentType == transfer:
    iban: string!
''');
    final payment = roots.single;
    expect(payment.children.first.properties, {
      'enum': ['card', 'transfer'],
      'required': true,
    });
    final when = payment.children[1];
    expect(when.name, 'when paymentType == card');
    expect(when.type, 'when');
    expect(when.properties, {
      'condition': {'field': 'paymentType', 'operator': '==', 'value': 'card'},
    });
    expect(when.children.map((node) => node.name), [
      'cardNumber',
      'expiryDate',
    ]);
    expect(
      when.children.every((node) => node.properties['required'] == true),
      isTrue,
    );
    expect(when.children.every((node) => identical(node.parent, when)), isTrue);
    expect(when.toJson()['children'], hasLength(2));
    expect(when.toJson()['propertiesText'], contains('value: card'));
    expect(payment.children[2].properties['condition'], {
      'field': 'paymentType',
      'operator': '==',
      'value': 'transfer',
    });
  });

  test(
    'conditions accept scalar literals, forward fields and nested objects',
    () {
      final roots = parser.parse('''
Payment:
  details:
    when enabled == true:
      note: string
    when count == 2:
      note: string
    when label == "credit card":
      note: string
    when label == null:
      note: string
    enabled: bool
    count: int
    label: string | null
''');
      final conditions = roots.single.children.single.children.take(4);
      expect(
        conditions.map(
          (node) => (node.properties['condition'] as Map)['value'],
        ),
        [true, 2, 'credit card', null],
      );
    },
  );

  test('patch updates conditions while keeping IDs and UI properties', () {
    final model = parser.model('Payment', '''
Payment:
  paymentType: enum(card, transfer)!
  when paymentType == card:
    cardNumber: string!
    expiryDate: string!
''');
    final when = model.nodes.single.children.last;
    final cardNumber = when.children.first;
    when.properties['description'] = 'Payment details';
    parser.patch(model, '''
Payment:
  paymentType: enum(card, transfer)!
  when paymentType == transfer:
    cardNumber: string
    expiryDate: string!
''');
    final patched = model.nodes.single.children.last;
    expect(patched.id, when.id);
    expect(patched.children.first.id, cardNumber.id);
    expect(patched.children.first.properties, isEmpty);
    expect(patched.properties['description'], 'Payment details');
    expect(patched.properties['condition'], {
      'field': 'paymentType',
      'operator': '==',
      'value': 'transfer',
    });
    expect(
      () =>
          parser.patch(model, 'Payment:\n  when missing == card:\n    x: int'),
      throwsFormatException,
    );
    expect(identical(model.nodes.single.children.last, patched), isTrue);
  });

  test('rejects invalid conditional blocks with their location', () {
    for (final entry in {
      'when paymentType = card:\n    x: string': 'condition attendue',
      'when paymentType != card:\n    x: string': 'condition attendue',
      'when paymentType == :\n    x: string': 'condition attendue',
      'when missing == card:\n    x: string': 'champ de condition inconnu',
      'when paymentType == card: string': 'objet de champs non vide',
      'when paymentType == card: {}': 'objet de champs non vide',
      'when paymentType == [card]:\n    x: string': 'valeur scalaire',
      'when paymentType == card == transfer:\n    x: string': 'valeur scalaire',
    }.entries) {
      expect(
        () => parser.parse('Payment:\n  paymentType: string\n  ${entry.key}'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            allOf(contains('Payment.when'), contains(entry.value)),
          ),
        ),
      );
    }
    expect(() => parser.parse('A: when'), throwsFormatException);
    expect(() => parser.parse('when: {}'), throwsFormatException);
  });

  test('parses GraphQL operations (QUERY/MUTATION/SUBSCRIPTION) without conflicting with REST query section', () {
    final roots = parser.parse('''
graphql:
  QUERY companyById:
  MUTATION createCompany:
  SUBSCRIPTION companyUpdated:
rest:
  GET /companies:
    query:
      limit: int = 20
''');
    final gqlGroup = roots.first;
    expect(gqlGroup.name, 'graphql');
    expect(gqlGroup.children, hasLength(3));

    final q = gqlGroup.children[0];
    expect(q.type, Yaml2JsonSchemasParser.endpointType);
    expect(q.properties['method'], 'QUERY');
    expect(q.properties['path'], 'companyById');
    expect(q.properties['protocol'], 'graphql');

    final m = gqlGroup.children[1];
    expect(m.type, Yaml2JsonSchemasParser.endpointType);
    expect(m.properties['method'], 'MUTATION');
    expect(m.properties['path'], 'createCompany');
    expect(m.properties['protocol'], 'graphql');

    final s = gqlGroup.children[2];
    expect(s.type, Yaml2JsonSchemasParser.endpointType);
    expect(s.properties['method'], 'SUBSCRIPTION');
    expect(s.properties['path'], 'companyUpdated');
    expect(s.properties['protocol'], 'graphql');

    // REST query: section remains a regular object section, not a GraphQL operation.
    final restEp = roots[1].children.single;
    expect(restEp.properties['protocol'], isNull);
    expect(restEp.children.single.name, 'query');
    expect(restEp.children.single.type, Yaml2JsonSchemasParser.objectType);

    // Patching keeps stable IDs.
    final model = parser.model('gql', 'QUERY companyById:\n');
    final initialId = model.nodes.single.id;
    parser.patch(model, 'QUERY companyById:\nMUTATION createCompany:\n');
    expect(model.nodes.first.id, initialId);
    expect(model.nodes[1].properties['protocol'], 'graphql');
  });

  test('accepts OpenAPI HTTP status range keys such as 4xx and 5XX', () {
    final roots = parser.parse('''
200:
  id: string!
4xx:
  errorCode: int
5XX:
  message: string!
''');
    expect(roots.map((n) => n.name), ['200', '4xx', '5XX']);
    expect(roots[1].children.single.name, 'errorCode');
    expect(roots[2].children.single.name, 'message');
  });

  test('reports invalid schemas with their location', () {
    void fails(String yaml, String message) => expect(
      () => parser.parse(yaml),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains(message),
        ),
      ),
    );

    fails('A:\n  b: Unknown', 'A.b : type inconnu « Unknown »');
    fails('A:\n  c[]: A | Missing', 'A.c[1] : type inconnu « Missing »');
    fails('A:\n  bad key: string', 'nom de champ invalide');
    fails('A:\n  b: [string]', 'A.b : liste inattendue');
    fails('A:\n  b:\n    oneOf: [A]\n    other: string', 'seule clé');
    fails('A:\n  b: int(1, x)', 'n’est pas un nombre');
    fails('A:\n  b: string |', 'expression de type vide');
    fails('string: int', 'nom de définition réservé');
    fails('- A', 'objet YAML de définitions');
    fails('A: [1', 'line');
  });

  test('patch keeps IDs and properties entered in the UI', () {
    final model = parser.model('Schema', '''
User:
  id: uuid!
  status: string(enum)
  email: email
''');
    final user = model.nodes.single;
    final status = at(model.nodes, 'User.status');
    final email = at(model.nodes, 'User.email');
    status.properties['enum'] = ['active', 'blocked'];
    email.properties['description'] = 'Adresse de contact';
    email.properties['required'] = true;

    parser.patch(model, '''
User:
  id: uuid!
  state: string(enum)
  email: email | null
  age: int
''');
    expect(model.nodes.single.id, user.id);

    parser.patch(model, '''
Account:
  id: uuid!
  state: string(enum)
  email: email | null
  age: int
''');

    final account = model.nodes.single;
    expect(account.id, user.id);
    expect(account.name, 'Account');
    final state = at(model.nodes, 'Account.state');
    expect(state.id, status.id);
    expect(state.properties, {
      'enum': ['active', 'blocked'],
    });
    final newEmail = at(model.nodes, 'Account.email');
    expect(newEmail.id, email.id);
    // DSL properties are recomputed, UI properties are kept.
    expect(newEmail.properties, {
      'description': 'Adresse de contact',
      'nullable': true,
    });
    expect(at(model.nodes, 'Account.age').properties, isEmpty);

    parser.patch(model, '''
Account:
  id: uuid!
  state: int(enum)
''');
    expect(at(model.nodes, 'Account.state').properties, {'enum': []});

    // Test patch avec default et nullable ?
    parser.patch(model, '''
Account:
  id: uuid!
  count: int! = 1
  info: string?
''');
    final count = at(model.nodes, 'Account.count');
    expect(count.properties, {'required': true, 'default': 1});
    final info = at(model.nodes, 'Account.info');
    expect(info.properties, {'nullable': true});

    // Patch met à jour default depuis le DSL
    parser.patch(model, '''
Account:
  id: uuid!
  count: int! = 42
  info: string?
''');
    expect(at(model.nodes, 'Account.count').properties['default'], 42);

    // Patch avec endpoint OpenAPI
    parser.patch(model, '''
Account:
  id: uuid!

GET /users/{id}:
  params:
    id: uuid!
  response: Account
''');
    final endpoint = at(model.nodes, 'GET /users/{id}');
    expect(endpoint.type, 'endpoint');
    expect(endpoint.properties['method'], 'GET');
    expect(endpoint.properties['path'], '/users/{id}');
    expect(at(model.nodes, 'GET /users/{id}.response').type, 'Account');

    expect(
      () => parser.patch(model, 'Account:\n  x: Nope'),
      throwsFormatException,
    );
    expect(model.nodes.first.id, user.id);
  });

  test('supports grouped endpoints and numeric HTTP status response keys', () {
    final roots = parser.parse('''
prices:
  GET /root/price:
  POST /root/price:
    body:
      amount: decimal!
''');
    expect(roots.single.name, 'prices');
    expect(roots.single.type, 'object');
    expect(roots.single.children, hasLength(2));
    final getPrice = at(roots, 'prices.GET /root/price');
    expect(getPrice.type, 'endpoint');
    expect(getPrice.properties, {'method': 'GET', 'path': '/root/price'});

    final postPrice = at(roots, 'prices.POST /root/price');
    expect(postPrice.type, 'endpoint');
    expect(
      at(roots, 'prices.POST /root/price.body.amount').properties,
      {'required': true},
    );

    final responses = parser.parse('''
200:
  price: decimal!
404:
  message: string!
''');
    expect(responses.map((n) => n.name), ['200', '404']);
    expect(at(responses, '200.price').type, 'decimal');
    expect(at(responses, '404.message').properties, {'required': true});
  });

  test('parseEndpointUrl extracts typed OpenAPI path params, Postman params and query params', () {
    final openApi = Yaml2JsonSchemasParser.parseEndpointUrl(
      '/users/{userId:uuid}/prices/{sku}?currency:string!&limit:int=20&includeTax=false&tags[]:string',
    );
    expect(openApi.openApiPath, '/users/{userId}/prices/{sku}');
    expect(openApi.pathParams, [
      const ParsedUrlParam(
        name: 'userId',
        typeExpression: 'uuid!',
        hasExplicitType: true,
      ),
      const ParsedUrlParam(
        name: 'sku',
        typeExpression: 'string!',
        hasExplicitType: false,
      ),
    ]);
    expect(openApi.queryParams, [
      const ParsedUrlParam(
        name: 'currency',
        typeExpression: 'string!',
        hasExplicitType: true,
      ),
      const ParsedUrlParam(
        name: 'limit',
        typeExpression: 'int = 20',
        hasExplicitType: true,
      ),
      const ParsedUrlParam(
        name: 'includeTax',
        typeExpression: 'bool = false',
        hasExplicitType: true,
      ),
      const ParsedUrlParam(
        name: 'tags',
        typeExpression: 'string[]',
        hasExplicitType: true,
      ),
    ]);

    final postman = Yaml2JsonSchemasParser.parseEndpointUrl(
      '/orders/:orderId(uuid)/items/:itemId?page=1&sort',
    );
    expect(postman.openApiPath, '/orders/{orderId}/items/{itemId}');
    expect(postman.pathParams.map((p) => p.toString()), [
      'orderId: uuid!',
      'itemId: string!',
    ]);
    expect(postman.queryParams.map((p) => p.toString()), [
      'page: int = 1',
      'sort: string',
    ]);

    // Vérifie aussi que le parser YAML accepte directement cette clé d'endpoint sans guillemets
    final nodes = parser.parse('''
pricing:
  GET /users/{userId:uuid}/prices/{sku}?currency:string!&limit:int=20:
''');
    final ep = at(
      nodes,
      'pricing.GET /users/{userId:uuid}/prices/{sku}?currency:string!&limit:int=20',
    );
    expect(ep.type, 'endpoint');
    expect(ep.properties['method'], 'GET');
    expect(
      ep.properties['path'],
      '/users/{userId:uuid}/prices/{sku}?currency:string!&limit:int=20',
    );

    // Vérifie la prise en charge des canaux AsyncAPI (SUBSCRIBE, PUBLISH, RECEIVE, SEND)
    final asyncNodes = parser.parse('''
events:
  SUBSCRIBE orders.{orderId:uuid}.created:
  PUBLISH pricing/price/{sku:string}/updated:
RECEIVE payments.authorized:
SEND invoices.issued:
''');
    final sub = at(asyncNodes, 'events.SUBSCRIBE orders.{orderId:uuid}.created');
    expect(sub.type, 'endpoint');
    expect(sub.properties, {
      'method': 'SUBSCRIBE',
      'path': 'orders.{orderId:uuid}.created',
      'protocol': 'asyncapi',
    });
    final parsedChannel = Yaml2JsonSchemasParser.parseEndpointUrl(
      sub.properties['path']! as String,
    );
    expect(parsedChannel.openApiPath, 'orders.{orderId}.created');
    expect(parsedChannel.pathParams.map((p) => p.toString()), [
      'orderId: uuid!',
    ]);
    expect(
      at(asyncNodes, 'RECEIVE payments.authorized').properties['protocol'],
      'asyncapi',
    );
  });

  test('supports id primitive, inline GraphQL operation signatures, and interface/input/implements definitions', () {
    final nodes = parser.parse('''
interface Node:
  id: id!

interface Timestamped:
  createdAt: datetime!

type Company implements Node, Timestamped:
  id: id!
  name: string!
  createdAt: datetime!

input CreateCompanyInput:
  name: string!

graphql:
  QUERY companyById(id:id!, includeArchived:bool=false): Company?
  MUTATION createCompany(input:CreateCompanyInput!, tags[]:string!): Company!
  SUBSCRIPTION companyUpdated(companyId:id!): Company | NotFoundError
''');

    final nodeIface = at(nodes, 'Node');
    expect(nodeIface.type, Yaml2JsonSchemasParser.objectType);
    expect(nodeIface.properties['kind'], 'interface');
    expect(at(nodes, 'Node.id').type, 'id');
    expect(at(nodes, 'Node.id').properties['required'], true);

    final company = at(nodes, 'Company');
    expect(company.type, Yaml2JsonSchemasParser.objectType);
    expect(company.properties['kind'], 'type');
    expect(company.properties['implements'], ['Node', 'Timestamped']);

    final inputDef = at(nodes, 'CreateCompanyInput');
    expect(inputDef.type, Yaml2JsonSchemasParser.objectType);
    expect(inputDef.properties['kind'], 'input');

    final gqlGroup = at(nodes, 'graphql');
    expect(gqlGroup.children, hasLength(3));

    final queryNode = gqlGroup.children[0];
    expect(queryNode.type, Yaml2JsonSchemasParser.endpointType);
    expect(queryNode.properties['method'], 'QUERY');
    expect(queryNode.properties['path'], 'companyById');
    expect(queryNode.properties['protocol'], 'graphql');
    expect(queryNode.properties['returns'], 'Company?');
    expect(queryNode.properties['args'], [
      {'name': 'id', 'type': 'id!'},
      {'name': 'includeArchived', 'type': 'bool = false'},
    ]);

    final mutationNode = gqlGroup.children[1];
    expect(mutationNode.properties['path'], 'createCompany');
    expect(mutationNode.properties['returns'], 'Company!');
    expect(mutationNode.properties['args'], [
      {'name': 'input', 'type': 'CreateCompanyInput!'},
      {'name': 'tags', 'type': 'string[]!'},
    ]);

    final subNode = gqlGroup.children[2];
    expect(subNode.properties['returns'], 'Company | NotFoundError');

    final parsedOp = Yaml2JsonSchemasParser.parseGraphQlOperation(
      queryNode.name,
      returnType: queryNode.properties['returns'] as String?,
    );
    expect(parsedOp.method, 'QUERY');
    expect(parsedOp.name, 'companyById');
    expect(parsedOp.returnType, 'Company?');
    expect(parsedOp.arguments.map((a) => a.toString()), [
      'id: id!',
      'includeArchived: bool = false',
    ]);

    // Field named "type" or "input" inside an object keeps working normally.
    final normalObj = parser.parse('''
Event:
  type: string!
  input: string
''');
    expect(at(normalObj, 'Event.type').type, 'string');
    expect(at(normalObj, 'Event.input').type, 'string');

    // Validation errors: unknown interface, input implements, invalid inline args/return.
    expect(
      () => parser.parse('type Broken implements UnknownIface:\n  id: id!\n'),
      throwsFormatException,
    );
    expect(
      () => parser.parse('interface Node:\n  id: id!\ninput Bad implements Node:\n  id: id!\n'),
      throwsFormatException,
    );
    expect(
      () => parser.parse('QUERY bad(123invalid): string\n'),
      throwsFormatException,
    );
    expect(
      () => parser.parse('QUERY bad: 123!!!\n'),
      throwsFormatException,
    );

    // Patching preserves stable IDs while recalculating kind/implements/args/returns.
    final model = parser.model(
      'gql_sdl',
      'interface Node:\n  id: id!\ntype Company implements Node:\n  id: id!\nQUERY companyById(id:id!): Company?\n',
    );
    final companyId = model.nodes[1].id;
    final queryId = model.nodes[2].id;
    parser.patch(
      model,
      'interface Node:\n  id: id!\ninterface Auditable:\n  updatedAt: datetime\ntype Company implements Node, Auditable:\n  id: id!\nQUERY companyById(id:id!, includeArchived:bool=false): Company!\n',
    );
    expect(model.nodes[2].id, companyId);
    expect(model.nodes[2].properties['implements'], ['Node', 'Auditable']);
    expect(model.nodes[3].id, queryId);
    expect(model.nodes[3].properties['returns'], 'Company!');
  });
}
