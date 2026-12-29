import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

const _bff = Microservice(
  id: 'svc_bff',
  domainId: 'dom_shop',
  serviceCode: 'portail-bff',
  name: 'Portail BFF',
  kind: DomainSystemKind.bff,
);
const _orders = Microservice(
  id: 'svc_orders',
  domainId: 'dom_shop',
  serviceCode: 'orders-api',
  name: 'Orders API',
  kind: DomainSystemKind.microservice,
);

FunctionalDomain _domain() {
  var contracts = DomainContracts.empty.patch(
    'dto:\n  HomeViewModel: xresponsedto\n',
    null,
    _bff.id,
  );
  contracts = contracts.patch(
    'dto:\n  HomeViewModel: xresponsedto\n  OrderInternalDto: xresponsedto\n',
    null,
    _orders.id,
  );

  var inbound = DomainInboundEndpoints.empty.patch(
    'home:\n  GET /home:\n',
    defaultServiceId: _bff.id,
    externalTypes: const {'HomeViewModel'},
  );
  final home = inbound.endpoints.single;
  inbound = inbound.withDetails(
    home.id,
    inbound.detailsFor(home.id).copyWith(
      title: 'Accueil',
      security: 'bearerAuth',
      responsesSource: '200:\n  home: HomeViewModel\n',
      linkedUseCaseIds: const ['uc_home'],
    ),
  );
  inbound = inbound.patch(
    'home:\n  GET /home:\norders:\n  GET /internal/orders:\n',
    defaultServiceId: _orders.id,
  );

  var outbound = DomainOutboundMappings.empty.patch(
    'orders:\n  GET /orders:\n',
    defaultServiceId: _bff.id,
  );
  final call = outbound.calls.single;
  outbound = outbound.withDetails(
    call.id,
    outbound.detailsFor(call.id).copyWith(
      targetServiceId: _orders.id,
      outboundPortName: 'OrdersPort',
      outboundPortMethod: 'list',
      responsesSource: '200:\n  orderId: string!\n',
      resilience: OutboundResiliencePolicy(timeoutMs: 1234),
    ),
  );
  outbound = outbound.patch(
    'orders:\n  GET /orders:\nstripe:\n  POST /v1/charges:\n',
    defaultServiceId: _orders.id,
  );

  return FunctionalDomain(
    id: 'dom_shop',
    domainCode: 'shop',
    name: 'Boutique',
    contracts: contracts,
    inboundEndpoints: inbound,
    outboundMappings: outbound,
    useCaseOrchestration: UseCaseOrchestrationSpec(
      useCases: [
        ApplicationUseCaseSpec(
          id: 'uc_home',
          code: 'UC-001',
          name: 'GetHome',
          serviceId: _bff.id,
          outboundPorts: const ['OrdersPort'],
          scenarios: [
            UseCaseScenarioSpec(
              id: 's1',
              name: 'Commandes indisponibles',
              given: const ['Orders API en panne'],
              when: const ['la page est chargée'],
              then: const ['le bloc commandes est vide'],
            ),
          ],
        ),
        ApplicationUseCaseSpec(
          id: 'uc_ship',
          code: 'UC-002',
          name: 'ShipOrder',
          serviceId: _orders.id,
        ),
      ],
    ),
  );
}

String Function(BuildTechStackSection, [BuildHexaPromptRole]) _prompts(
  FunctionalDomain domain, {
  Microservice? target,
}) {
  final groups = BuildHexaPromptGenerator.generateGroups(
    domain: domain,
    selectedItems: const [],
    catalog: DomainCatalog(
      domains: [domain],
      microservices: const [_bff, _orders],
    ),
    techStack: BuildTechStackProfile.bffTsNestJsPreset,
    targetService: target,
    referenceDate: DateTime.utc(2026, 12, 29),
  );
  return (section, [role = BuildHexaPromptRole.implementation]) => groups
      .firstWhere((g) => g.standaloneSection == section)
      .prompts
      .firstWhere((p) => p.role == role)
      .promptMarkdown;
}

void main() {
  // Sans cible, le BFF déclaré dans le domaine délimite le périmètre.
  for (final target in <Microservice?>[_bff, null]) {
    group('Prompts BFF (cible : ${target?.name ?? 'domaine global'})', () {
      final prompt = _prompts(_domain(), target: target);

      test('Contrats : endpoints et ViewModels du BFF seulement', () {
        final text = prompt(BuildTechStackSection.bffContracts);
        expect(text, contains('### `GET /home` — Accueil'));
        expect(text, contains('home: HomeViewModel'));
        expect(text, contains('`UC-001` · `GetHome`'));
        expect(text, contains('"title": "HomeViewModel"'));
        expect(text, isNot(contains('/internal/orders')));
        expect(text, isNot(contains('OrderInternalDto')));
      });

      test('Agrégation : cas d’usage reliés aux appels downstream', () {
        final text = prompt(BuildTechStackSection.bffOrchestration);
        expect(text, contains('**Endpoints servis** : `GET /home`'));
        expect(
          text,
          contains('`GET /orders` → `Orders API` via `OrdersPort.list`'),
        );
        expect(text, isNot(contains('ShipOrder')));
        expect(text, isNot(contains('sans cas d’usage lié')));
        expect(
          prompt(
            BuildTechStackSection.bffOrchestration,
            BuildHexaPromptRole.unitTest,
          ),
          contains('Given Orders API en panne'),
        );
      });

      test('Downstream : cible, contrat et résilience', () {
        final text = prompt(BuildTechStackSection.bffDownstream);
        expect(text, contains('**Système cible** : `Orders API`'));
        expect(text, contains('timeout=`1234ms`'));
        expect(text, contains('orderId: string!'));
        expect(text, isNot(contains('/v1/charges')));
      });

      test('Auth : sécurité déclarée par endpoint', () {
        expect(
          prompt(BuildTechStackSection.bffAuthSession),
          contains('- `GET /home` : `bearerAuth`'),
        );
      });
    });
  }

  test('Sans conception, chaque prompt signale le manque', () {
    final prompt = _prompts(
      FunctionalDomain(id: 'dom_shop', domainCode: 'shop', name: 'Boutique'),
      target: _bff,
    );
    for (final section in const [
      BuildTechStackSection.bffContracts,
      BuildTechStackSection.bffOrchestration,
      BuildTechStackSection.bffDownstream,
      BuildTechStackSection.bffAuthSession,
    ]) {
      expect(prompt(section), contains('N’en invente pas'));
    }
  });
}
