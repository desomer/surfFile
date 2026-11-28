import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('ArchitectureDecisionRecord & AdrCatalog', () {
    test('sérialisation JSON aller-retour, validation et acceptedForDomain', () {
      final workspaceAccepted = ArchitectureDecisionRecord(
        id: 'adr_ws_kafka',
        number: 1,
        title: 'Utiliser Kafka et le pattern Outbox',
        status: AdrStatus.accepted,
        scope: AdrScope.workspace,
        category: AdrCategory.integration,
        context: 'Besoin de fiabilité at-least-once entre domaines.',
        decision: 'Toute publication passe par une table outbox transactionnelle.',
        optionsConsidered: [
          AdrOptionConsidered(
            title: 'Publication directe post-commit',
            pros: const ['Simple'],
            cons: const ['Risque de perte'],
          ),
          AdrOptionConsidered(
            title: 'Outbox transactionnel',
            pros: const ['Atomique'],
            cons: const ['Table dédiée'],
            isChosen: true,
          ),
        ],
        positiveConsequences: const ['Cohérence garantie'],
        negativeConsequences: const ['Idempotence requise côté consommateurs'],
        risks: const ['Surveiller le lag du relais'],
        linkedSpecRefs: const ['NFR-001'],
        tags: const ['messaging', 'outbox'],
        deciders: const ['Architecte SI'],
      );

      final domainAccepted = ArchitectureDecisionRecord(
        id: 'adr_dom_billing',
        number: 2,
        title: 'Numérotation séquentielle sans trou pour les factures',
        status: AdrStatus.accepted,
        scope: AdrScope.domain,
        domainId: 'dom_billing',
        category: AdrCategory.data,
        decision: 'Séquence dédiée verrouillée par exercice fiscal.',
      );

      final otherDomainAccepted = ArchitectureDecisionRecord(
        id: 'adr_dom_shipping',
        number: 3,
        title: 'Utiliser un transporteur synchrone',
        status: AdrStatus.accepted,
        scope: AdrScope.domain,
        domainId: 'dom_shipping',
      );

      final proposedWorkspace = ArchitectureDecisionRecord(
        id: 'adr_ws_proposed',
        number: 4,
        title: 'Migration vers OpenTelemetry',
        status: AdrStatus.proposed,
        scope: AdrScope.workspace,
      );

      final catalog = AdrCatalog(
        records: [
          proposedWorkspace,
          otherDomainAccepted,
          domainAccepted,
          workspaceAccepted,
        ],
      );

      // Trié par numéro croissant
      expect(catalog.records.map((r) => r.number).toList(), [1, 2, 3, 4]);
      expect(catalog.nextNumber, 5);
      expect(workspaceAccepted.code, 'ADR-0001');

      // Round-trip JSON
      final roundTrip = AdrCatalog.fromJson(catalog.toJson());
      expect(roundTrip, equals(catalog));

      // Filtrage acceptedForDomain : inclut workspace accepted + domaine ciblé accepted uniquement
      final billingAccepted = catalog.acceptedForDomain('dom_billing');
      expect(
        billingAccepted.map((r) => r.id).toList(),
        ['adr_ws_kafka', 'adr_dom_billing'],
      );

      final constraints = catalog.formatPromptConstraintsSection(
        domainId: 'dom_billing',
      );
      expect(constraints, contains('ADR-0001'));
      expect(constraints, contains('ADR-0002'));
      expect(constraints, isNot(contains('ADR-0003')));
      expect(constraints, isNot(contains('ADR-0004')));

      // Invariant : portée domain exige un domainId non vide
      expect(
        () => ArchitectureDecisionRecord(
          id: 'adr_bad',
          number: 5,
          title: 'Sans domaine',
          scope: AdrScope.domain,
        ).validate(),
        throwsFormatException,
      );
    });
  });

  group('AdrCatalogStore & AdrMarkdownExporter', () {
    test('persiste atomiquement dans adrs/ et exporte docs/adr/*.md', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_adr_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = AdrCatalogStore(tempDir);
      final domain = const FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
      );
      final domainCatalog = DomainCatalog(domains: [domain]);

      final adr1 = ArchitectureDecisionRecord(
        id: 'adr_1',
        number: 1,
        title: 'Architecture Hexagonale stricte',
        status: AdrStatus.superseded,
        scope: AdrScope.workspace,
        supersededById: 'adr_2',
        context: 'Isoler le métier de l’infrastructure.',
        decision: 'Ports & Adapters obligatoires.',
      );
      final adr2 = ArchitectureDecisionRecord(
        id: 'adr_2',
        number: 2,
        title: 'Hexagonale + CQRS léger',
        status: AdrStatus.accepted,
        scope: AdrScope.domain,
        domainId: 'dom_orders',
        supersedesIds: const ['adr_1'],
        context: 'Séparer lectures et écritures sur Commandes.',
        decision: 'UseCases Command et Query distincts.',
        positiveConsequences: const ['Lisibilité accrue'],
        negativeConsequences: const ['Plus de classes DTO'],
      );

      final catalog = AdrCatalog(
        records: [adr1, adr2],
        updatedAt: DateTime.utc(2026, 11, 27),
      );
      await store.saveCatalog(catalog);
      await store.saveChatMessages([
        SpecChatMessage(id: 'm1', isUser: true, text: 'Pourquoi CQRS ?'),
      ]);

      final reloaded = await store.loadCatalog();
      expect(reloaded.records.length, 2);
      expect(reloaded.records.first.supersededById, 'adr_2');
      expect((await store.loadChatMessages()).single.text, 'Pourquoi CQRS ?');

      // Suppression d'un ADR supprime aussi son fichier sur disque
      await store.saveCatalog(AdrCatalog(records: [adr2]));
      final recordsDirFiles = await store.recordsDirectory
          .list()
          .where((e) => e is File && e.path.endsWith('.json'))
          .toList();
      // 1 fichier ADR + _order.json
      expect(recordsDirFiles.length, 2);

      // Export Markdown MADR
      final docsDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}docs${Platform.pathSeparator}adr',
      );
      final exportResult = await AdrMarkdownExporter.exportToDirectory(
        docsDir,
        catalog,
        domainCatalog: domainCatalog,
      );
      expect(await exportResult.indexFile.exists(), isTrue);
      expect(exportResult.exportedFiles.length, 2);

      final indexText = await exportResult.indexFile.readAsString();
      expect(indexText, contains('ADR-0001'));
      expect(indexText, contains('ADR-0002'));
      expect(indexText, contains('Commandes'));

      final adr2Md = await exportResult.exportedFiles.last.readAsString();
      expect(adr2Md, contains('# ADR-0002 — Hexagonale + CQRS léger'));
      expect(adr2Md, contains('Remplace'));
      expect(adr2Md, contains('ADR-0001'));
    });

    test('sérialisation et export MADR des champs Phase 2 (impacts systèmes, Mermaid, checklist, FinOps, Qualité)', () async {
      final svc = const Microservice(
        id: 'svc_orders_api',
        domainId: 'dom_orders',
        serviceCode: 'orders-api',
        name: 'Orders API',
        kind: DomainSystemKind.microservice,
      );
      final domain = const FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
      );
      final domainCatalog = DomainCatalog(
        domains: [domain],
        microservices: [svc],
      );

      final enriched = ArchitectureDecisionRecord(
        id: 'adr_p2',
        number: 10,
        title: 'Migration vers Kafka + Outbox',
        status: AdrStatus.accepted,
        scope: AdrScope.workspace,
        decisionDrivers: const ['Zéro perte d’événement', 'Latence < 150ms'],
        decision: 'Adopter le pattern Outbox sur tous les producteurs.',
        mermaidDiagram: 'flowchart LR\n  OrdersAPI --> Outbox[(Outbox)]',
        reviewDate: DateTime.utc(2025, 1, 1),
        reviewTrigger: 'Si débit > 5000 msg/s',
        systemImpacts: [
          AdrSystemImpact(
            systemId: 'svc_orders_api',
            domainId: 'dom_orders',
            systemLabel: 'Orders API',
            impactType: AdrSystemImpactType.migration,
            severity: AdrImpactSeverity.high,
            breakingChange: true,
            summary: 'Ajout table outbox et modification du contrat OrderPlaced.',
            requiredActions: const ['Créer table outbox', 'Déployer worker'],
          ),
        ],
        enforcementRules: const ['Toujours écrire dans OutboxPort'],
        verificationCriteria: const ['Test rollback atomique'],
        implementationSteps: const [
          AdrImplementationStep(title: 'Migration SQL', done: true, owner: 'DBA'),
          AdrImplementationStep(title: 'Worker relais', done: false, owner: 'Backend'),
        ],
        costImpact: const AdrCostImpact(
          buildEffortDelta: '+4 j/h',
          monthlyRunDelta: '+30 EUR/mois',
          summary: 'Relais léger sur cluster existant.',
        ),
        qualityImpacts: const [
          AdrQualityImpact(
            attribute: AdrQualityAttribute.reliability,
            direction: AdrQualityDirection.improved,
            notes: 'Livraison garantie',
          ),
        ],
        linkedValueObjectIds: const ['vo_order_id'],
      );

      expect(enriched.allImpactedServiceIds, {'svc_orders_api'});
      expect(enriched.impactsSystem('svc_orders_api'), isTrue);
      expect(enriched.isReviewOverdue(DateTime.utc(2026, 1, 1)), isTrue);

      final roundTrip = ArchitectureDecisionRecord.fromJson(enriched.toJson());
      expect(roundTrip, equals(enriched));

      final md = AdrMarkdownExporter.formatAdrMarkdown(
        enriched,
        domainCatalog: domainCatalog,
      );
      expect(md, contains('## Critères de décision (Drivers)'));
      expect(md, contains('Zéro perte d’événement'));
      expect(md, contains('```mermaid'));
      expect(md, contains('## Impacts envisagés sur les systèmes & services existants'));
      expect(md, contains('Orders API (`orders-api`'));
      expect(md, contains('⚠️ Oui'));
      expect(md, contains('## Règles d’application & Vérification'));
      expect(md, contains('Toujours écrire dans OutboxPort'));
      expect(md, contains('- [x] Migration SQL _(DBA)_'));
      expect(md, contains('- [ ] Worker relais _(Backend)_'));
      expect(md, contains('## Impact FinOps & Attributs Qualité'));
      expect(md, contains('+4 j/h'));
      expect(md, contains('Fiabilité & Résilience'));

      final adrCatalog = AdrCatalog(records: [enriched]);
      expect(adrCatalog.forSystem('svc_orders_api').single.id, 'adr_p2');
      final constraints = adrCatalog.formatPromptConstraintsSection(
        domainId: 'dom_orders',
        catalog: domainCatalog,
      );
      expect(constraints, contains('Toujours écrire dans OutboxPort'));
      expect(constraints, contains('BREAKING'));
    });
  });

  group('Injection des ADR Acceptés dans BuildHexaPromptGenerator', () {
    test('injecte la section ADR avant Extension Stack Technique et Documentation IA', () {
      final stack = BuildTechStackProfile(
        id: 'ts-nestjs',
        code: 'ts-nestjs',
        name: 'TypeScript / NestJS',
        technicalStack: 'TypeScript 5, NestJS',
        aiDocumentation: 'Toujours vérifier la couverture des tests.',
      );
      final domain = FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
        techStackId: 'ts-nestjs',
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: [
            ApplicationUseCaseSpec(
              id: 'uc_1',
              code: 'UC-001',
              name: 'CreateOrder',
              title: 'Créer une commande',
            ),
          ],
        ),
      );
      final domainCatalog = DomainCatalog(
        domains: [domain],
        techStacks: [stack],
      );
      final adrCatalog = AdrCatalog(
        records: [
          ArchitectureDecisionRecord(
            id: 'adr_ws',
            number: 1,
            title: 'Identifiants UUID v7 obligatoires',
            status: AdrStatus.accepted,
            scope: AdrScope.workspace,
            decision: 'Tous les agrégats utilisent des UUID v7 générés côté application.',
          ),
          ArchitectureDecisionRecord(
            id: 'adr_prop',
            number: 2,
            title: 'Cache Redis expérimental',
            status: AdrStatus.proposed,
            scope: AdrScope.domain,
            domainId: 'dom_orders',
            decision: 'Ne doit pas être injecté tant que proposé.',
          ),
        ],
      );

      final item = BuildDesignItem(
        domainId: 'dom_orders',
        id: 'uc_1',
        kind: BuildDesignItemKind.useCase,
        name: 'CreateOrder',
        subtitle: 'Créer une commande',
        primaryBadge: 'UC-001',
        version: '1.0.0',
        states: ContractDetails.defaults.states,
      );

      final groups = BuildHexaPromptGenerator.generateGroups(
        domain: domain,
        selectedItems: [item],
        catalog: domainCatalog,
        adrCatalog: adrCatalog,
      );

      final ucPrompt = groups.first.prompts.first.promptMarkdown;
      expect(
        ucPrompt,
        contains('## Décisions d’Architecture Applicables (ADR Acceptés)'),
      );
      expect(ucPrompt, contains('ADR-0001'));
      expect(ucPrompt, contains('UUID v7'));
      expect(ucPrompt, isNot(contains('ADR-0002')));

      final adrIdx = ucPrompt.indexOf(
        '## Décisions d’Architecture Applicables (ADR Acceptés)',
      );
      final stackIdx = ucPrompt.indexOf(
        '## Extension Stack Technique & Structure des Dossiers',
      );
      final docIdx = ucPrompt.indexOf('## Documentation IA');
      expect(adrIdx, greaterThan(0));
      expect(stackIdx, greaterThan(adrIdx));
      expect(docIdx, greaterThan(stackIdx));
    });
  });
}
