import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/widgets/design/adr_chat_pane.dart';

void main() {
  final now = DateTime.utc(2026, 12, 24);

  test(
    'Catalogue ADR vide sans sélection : propose uniquement les 2 actions de création',
    () {
      final actions = buildAdrQuickActions(
        adrCatalog: AdrCatalog.empty,
        domainCatalog: DomainCatalog(),
        now: now,
        onSendPrompt: (_) {},
      );

      expect(
        actions.map((a) => a.id),
        equals(<String>['adr-qa-discover', 'adr-qa-build']),
      );
      expect(actions.first.label, 'Proposer ADR manquants');
    },
  );

  test(
    'ADR accepté sélectionné avec champs manquants + gouvernance : expose toutes les actions contextuelles',
    () {
      final adrAccepted = ArchitectureDecisionRecord(
        id: 'adr_5',
        number: 5,
        title: 'Adopter MailJet comme moteur d’envoi',
        status: AdrStatus.accepted,
        scope: AdrScope.workspace,
        context: 'Besoin d’un moteur unique e-mails/SMS.',
        decision: 'Utiliser MailJet via Pub/Sub.',
        reviewDate: DateTime.utc(2027, 1, 10),
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
      );
      final adrProposed = ArchitectureDecisionRecord(
        id: 'adr_6',
        number: 6,
        title: 'Stratégie de cache Redis',
        status: AdrStatus.proposed,
        scope: AdrScope.workspace,
        context: 'Latence élevée.',
        decision: 'Déployer Redis managé.',
        createdAt: DateTime.utc(2026, 12, 15),
        updatedAt: DateTime.utc(2026, 12, 15),
      );
      final catalog = AdrCatalog(records: [adrAccepted, adrProposed]);
      final sent = <String>[];

      final actions = buildAdrQuickActions(
        adrCatalog: catalog,
        domainCatalog: DomainCatalog(),
        selectedAdr: adrAccepted,
        now: now,
        onSendPrompt: sent.add,
      );

      expect(
        actions.map((a) => a.id),
        containsAll(<String>[
          'adr-qa-discover',
          'adr-qa-build',
          'adr-qa-audit-coherence',
          'adr-qa-challenge-selected',
          'adr-qa-impacts-selected',
          'adr-qa-rules-finops-selected',
          'adr-qa-mermaid-selected',
          'adr-qa-supersede-selected',
          'adr-qa-governance-pending',
        ]),
      );
      expect(
        actions.map((a) => a.id),
        isNot(contains('adr-qa-accept-selected')),
      );
      expect(
        actions.firstWhere((a) => a.id == 'adr-qa-impacts-selected').label,
        'Impacts & liens (à compléter)',
      );
      expect(
        actions.firstWhere((a) => a.id == 'adr-qa-supersede-selected').label,
        'Remplacer ADR-0005',
      );
      final gov = actions.firstWhere(
        (a) => a.id == 'adr-qa-governance-pending',
      );
      expect(gov.label, 'Arbitrer (1 prop. · 1 rév.)');
      gov.onPressed();
      expect(sent.last, contains('ADR-0006'));
      expect(sent.last, contains('ADR-0005'));
    },
  );

  test(
    'ADR proposé sélectionné déjà muni d’un schéma Mermaid : propose Valider et masque Schéma Mermaid',
    () {
      final adrProposed = ArchitectureDecisionRecord(
        id: 'adr_7',
        number: 7,
        title: 'Authentification OIDC',
        status: AdrStatus.proposed,
        scope: AdrScope.workspace,
        context: 'SSO requis.',
        decision: 'Utiliser OIDC.',
        mermaidDiagram: 'flowchart LR\n  A --> B',
        createdAt: DateTime.utc(2026, 12, 15),
        updatedAt: DateTime.utc(2026, 12, 15),
      );
      final actions = buildAdrQuickActions(
        adrCatalog: AdrCatalog(records: [adrProposed]),
        domainCatalog: DomainCatalog(),
        selectedAdr: adrProposed,
        now: now,
        onSendPrompt: (_) {},
      );

      expect(
        actions.map((a) => a.id),
        isNot(contains('adr-qa-mermaid-selected')),
      );
      expect(
        actions.map((a) => a.id),
        isNot(contains('adr-qa-supersede-selected')),
      );
      expect(
        actions.firstWhere((a) => a.id == 'adr-qa-accept-selected').label,
        'Valider ADR-0007',
      );
    },
  );
}
