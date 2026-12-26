import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/build_tech_stack_profile.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/widgets/design/systems_services_chat_pane.dart';

void main() {
  const domain = FunctionalDomain(
    id: 'dom_socle',
    domainCode: 'socle-technique',
    name: 'Socle Technique & Intégrations',
  );

  test(
    'Domaine vide : propose les 4 actions cœur sans les actions contextuelles d’écart',
    () {
      final catalog = DomainCatalog(domains: const [domain]);

      final actions = buildSystemsServicesQuickActions(
        domain: domain,
        catalog: catalog,
        activeFilterKinds: const <DomainSystemKind>{},
        onSendPrompt: (_) {},
      );

      expect(
        actions.map((a) => a.id),
        equals(<String>[
          'ss-qa-discover',
          'ss-qa-ext-oss',
          'ss-qa-data-infra',
          'ss-qa-slicing',
        ]),
      );
      expect(actions.first.label, 'Cartographier les applicatifs');
      expect(
        actions.firstWhere((a) => a.id == 'ss-qa-data-infra').label,
        'Ajouter Données, Brokers & Workers',
      );
    },
  );

  test(
    'Domaine peuplé avec écarts : détecte reclassification, éditeurs/desc. incomplets, stacks manquantes et ADR',
    () {
      final stack = BuildTechStackProfile(
        id: 'stack_nest',
        code: 'nestjs-ts',
        name: 'NestJS TypeScript',
      );
      final catalog = DomainCatalog(
        domains: const [domain],
        techStacks: [stack],
        microservices: const [
          Microservice(
            id: 'svc_api',
            domainId: 'dom_socle',
            serviceCode: 'socle-api',
            name: 'Socle API',
            kind: DomainSystemKind.microservice,
            description: 'API interne du socle.',
          ),
          Microservice(
            id: 'svc_bq',
            domainId: 'dom_socle',
            serviceCode: 'google-bigquery',
            name: 'Google BigQuery',
            kind: DomainSystemKind.externalApp,
            vendor: 'Google Cloud Platform',
            description: 'Entrepôt analytique.',
          ),
          Microservice(
            id: 'svc_pubsub',
            domainId: 'dom_socle',
            serviceCode: 'google-pub-sub',
            name: 'Google Pub/Sub',
            kind: DomainSystemKind.externalApp,
            vendor: 'Google Cloud Platform',
            description: 'Bus d’événements asynchrone.',
          ),
          Microservice(
            id: 'svc_sage',
            domainId: 'dom_socle',
            serviceCode: 'sage-x3',
            name: 'Sage X3',
            kind: DomainSystemKind.externalApp,
            vendor: '',
            description: 'ERP comptable.',
          ),
        ],
      );
      final adrCatalog = AdrCatalog(
        records: [
          ArchitectureDecisionRecord(
            id: 'adr_1',
            number: 1,
            title: 'Usage de GCP Pub/Sub',
            scope: AdrScope.domain,
            domainId: 'dom_socle',
            status: AdrStatus.accepted,
            context: 'Bus asynchrone requis.',
            decision: 'Utiliser Google Pub/Sub.',
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        ],
      );

      final sent = <String>[];
      final actions = buildSystemsServicesQuickActions(
        domain: domain,
        catalog: catalog,
        activeFilterKinds: const <DomainSystemKind>{DomainSystemKind.dataStore},
        adrCatalog: adrCatalog,
        onSendPrompt: sent.add,
      );

      expect(
        actions.firstWhere((a) => a.id == 'ss-qa-discover').label,
        'Enrichir (Base / Stockage)',
      );
      final reclassify = actions.firstWhere(
        (a) => a.id == 'ss-qa-reclassify',
      );
      expect(reclassify.label, 'Reclassifier (2 à vérifier)');
      reclassify.onPressed();
      expect(sent.last, contains('Google BigQuery'));
      expect(sent.last, contains('Google Pub/Sub'));

      final vendors = actions.firstWhere(
        (a) => a.id == 'ss-qa-vendors-desc',
      );
      expect(vendors.label, 'Compléter éditeurs & desc. (1)');
      vendors.onPressed();
      expect(sent.last, contains('Sage X3'));

      expect(
        actions.firstWhere((a) => a.id == 'ss-qa-stacks').label,
        'Associer stacks (1)',
      );
      expect(
        actions.firstWhere((a) => a.id == 'ss-qa-adr-dups').label,
        'Aligner ADR & doublons',
      );
    },
  );
}
