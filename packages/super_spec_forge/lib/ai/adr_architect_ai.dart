/// Agent IA spécialisé pour la co-conception et la gouvernance des
/// Architecture Decision Records ([AdrArchitectAiAgent]).
library;

import 'dart:convert';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/architecture_decision_record.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

/// Résultat d'application d'un patch IA sur le catalogue d'ADR.
class AdrPatchResult {
  /// Crée un résultat d'application de patch ADR.
  const AdrPatchResult({
    required this.catalog,
    required this.summary,
    required this.addedCount,
    required this.updatedCount,
    required this.removedCount,
    this.supersededCount = 0,
  });

  /// Catalogue ADR mis à jour et validé.
  final AdrCatalog catalog;

  /// Résumé synthétique en français affiché dans le chat.
  final String summary;

  /// Nombre d'ADR créés.
  final int addedCount;

  /// Nombre d'ADR modifiés.
  final int updatedCount;

  /// Nombre d'ADR supprimés.
  final int removedCount;

  /// Nombre d'ADR marqués `superseded` suite à remplacement.
  final int supersededCount;

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges =>
      addedCount > 0 ||
      updatedCount > 0 ||
      removedCount > 0 ||
      supersededCount > 0;
}

/// Orchestre les instructions système, la construction du contexte et la fusion
/// déterministe des patches JSON MADR pour les ADR du workspace et des domaines.
abstract final class AdrArchitectAiAgent {
  /// Outils d'inspection en lecture seule du projet Spec actif.
  static const Set<String> toolNames = <String>{
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'inspect_business_object',
    'get_business_rules',
    'get_ux_overview',
    'get_debug_entries',
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte Solution / Enterprise Architect.
  static const String systemInstruction = r'''
Tu es un Architecte Solution / Enterprise Architect senior, expert en MADR (Markdown Architectural Decision Records), Domain-Driven Design (DDD), Architecture Hexagonale, Systèmes distribués, Sécurité et FinOps.

Ta mission dans la rubrique **ADR (Architecture Decision Records)** est d’aider l’utilisateur à :
1. Identifier les décisions d’architecture structurantes nécessaires au workspace (portée `workspace`, transverse) ou à un domaine fonctionnel précis (portée `domain`, rattaché à un `domainId`).
2. Formaliser le **« pourquoi »** des choix et des compromis (trade-offs) au format MADR : contexte et contraintes (`decisionDrivers` : NFR, volumétrie, latence, sécurité, coûts, équipe), options sérieusement envisagées (avec avantages `pros`, inconvénients `cons` et `isChosen: true` sur l’option retenue), décision claire et actionnable (illustrée si pertinent par un `mermaidDiagram`), conséquences positives, compromis négatifs acceptés, risques + mitigations, clause de révision (`reviewDate` / `reviewTrigger`), règles d’application Build (`enforcementRules`), critères de vérification (`verificationCriteria`), plan d’action (`implementationSteps`), impact FinOps (`costImpact`) et axes qualité (`qualityImpacts`).
3. **Analyser systématiquement les impacts envisagés sur les systèmes & services existants (`systemImpacts`)** : pour chaque service, BFF, front Web/Mobile, monolithe, outil open-source ou application externe existant du workspace qui est touché par la décision (même dans un autre domaine), renseigne `systemId`, `impactType` (`modification|integration|migration|decommission|configuration|noChange`), `severity` (`low|medium|high|critical`), `breakingChange` (`true|false`), `summary` et `requiredActions`.
4. Détecter les **contradictions** avec les ADR existants au statut `accepted` : si l’utilisateur veut revenir sur une décision déjà acceptée, propose de créer un nouvel ADR qui remplace l’ancien via `supersedesIds` (au lieu d’écraser silencieusement l’historique).
5. Assurer la traçabilité : relie si pertinent chaque ADR à la `techStackId` concernée, aux systèmes/services (`linkedServiceIds` / `systemImpacts`), modèles/contrats (`linkedContractIds`), Value Objects (`linkedValueObjectIds`), Use Cases (`linkedUseCaseIds`), Sagas (`linkedSagaIds`) et références Spec (`linkedSpecRefs`, ex. `NFR-001`, `EXF-003`, `RG-002`).

RÈGLES DE GOUVERNANCE DES ADR :
- **Statuts autorisés (`status`)** : `proposed` (par défaut pour une nouvelle proposition à valider), `accepted` (uniquement si l’utilisateur demande explicitement d’accepter/valider ou confirme son arbitrage), `rejected`, `deprecated`, `superseded`.
- **Portées autorisées (`scope`)** :
  - `workspace` : décision transverse (ex. bus d’événements global, SSO/IAM, observabilité, stratégie multi-tenant, convention API, choix Cloud/CI). `domainId` doit être `null`.
  - `domain` : décision propre à un Bounded Context (`domainId` doit correspondre à un domaine existant du catalogue).
- **Catégories autorisées (`category`)** : `architecture`, `integration`, `data`, `security`, `infrastructure`, `frontend`, `stack`, `governance`.
- **Qualité MADR** : chaque ADR sérieux compare au moins 2 options concrètes (dont l’option retenue avec `isChosen: true`), formule une décision non ambiguë et explicite les compromis négatifs (aucune architecture n’a que des avantages).
- **Préservation des identifiants** : lors de la mise à jour d’un ADR existant, conserve son `id` et son `number`.

Réponds EXCLUSIVEMENT en français pour les explications et contenus métier (`message`, `askUser`, champs ADR) et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON) en plaçant la clé `"message"` EN PREMIER :
{
  "message": "Analyse architecturale ou synthèse en français",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question d’arbitrage architectural ?",
        "description": "Contexte court (optionnel)",
        "type": "single|multi|boolean|text",
        "options": ["Option A", "Option B"],
        "default": "Option A",
        "allowOther": true
      }
    ]
  },
  "specPatch": { ... }
}
Règles strictes :
- Si tu poses des questions via `"askUser"`, mets `"specPatch": null` (ou ne modifie que les faits acquis) et fournis toujours `"default"`.
- Lorsque l’action ou l’arbitrage est clair, mets `"askUser": null` et fournis un `"specPatch"`.
''';

  /// Guide statique décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR LES ADR :
{
  "records": [
    {
      "id": "adr_existant (optionnel — omettre pour créer)",
      "number": 1,
      "title": "Utiliser le pattern Outbox transactionnel pour les événements domaine",
      "status": "proposed|accepted|rejected|deprecated|superseded",
      "scope": "workspace|domain",
      "domainId": "domain_xxx_ou_domainCode (null si scope=workspace)",
      "category": "architecture|integration|data|security|infrastructure|frontend|stack|governance",
      "context": "Les mutations d’agrégats doivent publier des événements vers Kafka sans double-écriture risquée...",
      "decisionDrivers": ["Garantie at-least-once sans 2PC", "Latence < 200ms", "Tolérance aux pannes broker"],
      "decision": "Toutes les publications d’événements domaine passent par une table outbox écrite dans la même transaction ACID...",
      "mermaidDiagram": "flowchart LR\n  Service -->|Tx SQL| Outbox[(Table Outbox)]\n  Relay -->|Publish| Kafka[[Kafka]]",
      "optionsConsidered": [
        {
          "title": "Publication directe Kafka post-commit",
          "description": "Publier dans Kafka juste après le commit SQL.",
          "pros": ["Simple à coder", "Latence minimale"],
          "cons": ["Risque de perte d’événement si crash entre commit et publish"],
          "isChosen": false
        },
        {
          "title": "Pattern Outbox transactionnel",
          "description": "Écriture atomique en base puis relais asynchrone idempotent.",
          "pros": ["Garantie at-least-once fiable", "Aucun besoin de 2PC"],
          "cons": ["Légère latence de propagation", "Table outbox et worker relais à maintenir"],
          "isChosen": true
        }
      ],
      "systemImpacts": [
        {
          "systemId": "id_ou_serviceCode_existant",
          "impactType": "modification|integration|migration|decommission|configuration|noChange",
          "severity": "low|medium|high|critical",
          "breakingChange": false,
          "summary": "Ajout d’une table outbox et d’un worker de relais idempotent.",
          "requiredActions": ["Créer la migration SQL outbox_events", "Déployer le worker relais"]
        }
      ],
      "positiveConsequences": ["Cohérence fiable entre état persisté et événements émis"],
      "negativeConsequences": ["Nécessite idempotence côté consommateurs et purge périodique de l’outbox"],
      "risks": ["Retard de relais sous forte charge -> surveiller le lag et alerter"],
      "enforcementRules": ["Interdiction de publier directement sur Kafka depuis un handler sans passer par OutboxPort"],
      "verificationCriteria": ["Test d’intégration vérifiant l’écriture atomique agrégat + outbox sur rollback"],
      "implementationSteps": [
        { "title": "Créer la table outbox_events et son repository", "done": false, "owner": "Backend" }
      ],
      "costImpact": {
        "buildEffortDelta": "+3 j/h",
        "monthlyRunDelta": "+25 EUR/mois (worker relais)",
        "summary": "Surcoût faible au regard de la fiabilité gagnée."
      },
      "qualityImpacts": [
        { "attribute": "reliability", "direction": "improved", "notes": "Zéro perte d’événement post-commit" },
        { "attribute": "maintainability", "direction": "degraded", "notes": "Surveillance et purge de la table requises" }
      ],
      "reviewDate": "2027-06-01",
      "reviewTrigger": "Réévaluer si débit > 5 000 événements/sec",
      "supersedesIds": ["adr_ancien_optionnel"],
      "linkedServiceIds": ["svc_id_optionnel"],
      "linkedContractIds": ["contract_id_optionnel"],
      "linkedValueObjectIds": ["vo_id_optionnel"],
      "linkedUseCaseIds": ["uc_id_optionnel"],
      "linkedSagaIds": ["saga_id_optionnel"],
      "techStackId": "stack_id_optionnel_ou_null",
      "linkedSpecRefs": ["NFR-001", "RG-004"],
      "tags": ["messaging", "reliability"],
      "deciders": ["Architecte SI", "Tech Lead Backend"]
    }
  ],
  "removeRecords": ["id ou ADR-xxxx à supprimer"]
}
''';

  /// Construit le prompt complet d'un tour IA Architecte ADR.
  static String buildTurnPrompt({
    required AdrCatalog adrCatalog,
    required DomainCatalog domainCatalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    String? focusedDomainId,
    String? focusedAdrId,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
    int maxHistoryEntries = 10,
  }) {
    final focusedDomain = focusedDomainId == null
        ? null
        : domainCatalog.domains
              .where((d) => d.id == focusedDomainId)
              .firstOrNull;
    final focusedAdr = adrCatalog.recordById(focusedAdrId);

    final buf = StringBuffer()
      ..writeln('CONTEXTE : GOUVERNANCE DES ARCHITECTURE DECISION RECORDS (ADR)')
      ..writeln(
        SpecPromptBuilder.questioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );

    final glossaryBlock = SpecPromptBuilder.companyGlossaryBlock(
      companyGlossary,
    );
    if (glossaryBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(glossaryBlock);
    }

    buf
      ..writeln()
      ..writeln(
        'FOCUS COURANT : '
        '${focusedDomain == null ? 'Portée globale (Transverse + tous domaines)' : 'Domaine « ${focusedDomain.name} » (${focusedDomain.domainCode}, id: ${focusedDomain.id})'}'
        '${focusedAdr == null ? '' : ' | Fiche sélectionnée : ${focusedAdr.code} « ${focusedAdr.title} » (id: ${focusedAdr.id}, statut: ${focusedAdr.status.name})'}',
      );

    buf
      ..writeln()
      ..writeln('DOMAINES DU WORKSPACE :');
    if (domainCatalog.domains.isEmpty) {
      buf.writeln('(aucun domaine défini — privilégie scope: "workspace")');
    } else {
      for (final domain in domainCatalog.domains) {
        final services = domainCatalog.microservices
            .where((s) => s.domainId == domain.id)
            .toList();
        final contracts = domain.contracts ?? DomainContracts.empty;
        final contractEntries = contracts.groups
            .expand((g) => g.children)
            .toList();
        final ucCount = domain.useCaseOrchestration?.useCases.length ?? 0;
        final sagaCount = domain.useCaseOrchestration?.sagas.length ?? 0;
        final stack = domainCatalog.techStackForDomain(domain);
        buf.writeln(
          '- id: "${domain.id}" | code: "${domain.domainCode}" | nom: "${domain.name}"'
          '${stack == null ? '' : ' | stack: ${stack.name} (${stack.id})'}'
          ' | ${services.length} service(s), ${contractEntries.length} contrat(s), $ucCount UC, $sagaCount saga(s)',
        );
        for (final svc in services.take(20)) {
          buf.writeln(
            '  * service id="${svc.id}" code="${svc.serviceCode}" [${svc.kind.shortLabel}] : ${svc.name}'
            '${svc.description.isEmpty ? '' : ' — ${svc.description}'}',
          );
        }
        if (focusedDomain == null || focusedDomain.id == domain.id) {
          for (final entry in contractEntries.take(20)) {
            buf.writeln(
              '  * contrat id="${entry.id}" type="${entry.type}" : ${entry.name}',
            );
          }
          for (final vo in domain.valueObjects.take(20)) {
            buf.writeln(
              '  * valueObject id="${vo.id}" tech="${vo.technicalName}" : ${vo.name}',
            );
          }
          if (focusedDomain?.id == domain.id) {
            for (final uc in domain.useCaseOrchestration?.useCases ?? const []) {
              buf.writeln(
                '  * usecase id="${uc.id}" code="${uc.code}" : ${uc.name}',
              );
            }
            for (final saga in domain.useCaseOrchestration?.sagas ?? const []) {
              buf.writeln(
                '  * saga id="${saga.id}" code="${saga.code}" : ${saga.name}',
              );
            }
          }
        }
      }
    }

    if (domainCatalog.sharedValueObjects.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('VALUE OBJECTS PARTAGÉS (SHARED KERNEL) :');
      for (final vo in domainCatalog.sharedValueObjects.take(20)) {
        buf.writeln(
          '- id: "${vo.id}" | tech: "${vo.technicalName}" | nom: "${vo.name}"',
        );
      }
    }

    if (domainCatalog.techStacks.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('STACKS TECHNIQUES DISPONIBLES :');
      for (final stack in domainCatalog.techStacks) {
        buf.writeln(
          '- id: "${stack.id}" | code: "${stack.code}" | nom: "${stack.name}"',
        );
      }
    }

    if (activeProject != null) {
      buf
        ..writeln()
        ..writeln(
          'PROJET SPEC ACTIF « ${activeProject.name} » (${activeProject.id}) :',
        );
      if (activeProject.vision.ideaSummary.isNotEmpty) {
        buf.writeln('- Vision : ${activeProject.vision.ideaSummary}');
      }
      if (activeProject.vision.constraints.isNotEmpty) {
        buf.writeln(
          '- Contraintes cadrage : ${activeProject.vision.constraints.join(' ; ')}',
        );
      }
      if (activeProject.cahierDesCharges.nonFunctionalRequirements.isNotEmpty) {
        buf.writeln('- Exigences non fonctionnelles (NFR) :');
        for (final nfr
            in activeProject.cahierDesCharges.nonFunctionalRequirements.take(
              12,
            )) {
          buf.writeln(
            '  * ${nfr.id} [${nfr.category}] : ${nfr.description}',
          );
        }
      }
    }

    final adrSnapshot = const JsonEncoder.withIndent('  ').convert(
      adrCatalog.toJson(),
    );
    buf
      ..writeln()
      ..writeln('CATALOGUE ADR ACTUEL (JSON) :')
      ..writeln(adrSnapshot);

    final recent = history.length <= maxHistoryEntries
        ? history
        : history.sublist(history.length - maxHistoryEntries);
    final historyText = recent.map((m) => m.toConversationEntry()).join('\n');
    if (historyText.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('HISTORIQUE RÉCENT DE LA CONVERSATION :')
        ..writeln(historyText);
    }

    buf
      ..writeln()
      ..writeln('DEMANDE UTILISATEUR POUR CE TOUR :')
      ..writeln(userInput.trim());

    return buf.toString();
  }

  /// Applique un `"specPatch"` sur [adrCatalog] de manière immuable et validée.
  static AdrPatchResult applyPatch(
    AdrCatalog adrCatalog, {
    required DomainCatalog domainCatalog,
    required Map<String, Object?> patch,
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final working = List<ArchitectureDecisionRecord>.from(adrCatalog.records);

    var added = 0;
    var updated = 0;
    var removed = 0;
    var superseded = 0;

    final rawRemoves = patch['removeRecords'] ?? patch['removeAdrs'];
    if (rawRemoves is List) {
      for (final rawKey in rawRemoves) {
        final key = (rawKey?.toString() ?? '').trim();
        if (key.isEmpty) continue;
        final keyLower = key.toLowerCase();
        final idx = working.indexWhere(
          (r) =>
              r.id == key ||
              r.code.toLowerCase() == keyLower ||
              r.title.toLowerCase() == keyLower,
        );
        if (idx >= 0) {
          working.removeAt(idx);
          removed++;
        }
      }
    }

    int nextAvailableNumber() {
      var maxNumber = 0;
      for (final r in working) {
        if (r.number > maxNumber) maxNumber = r.number;
      }
      return maxNumber + 1;
    }

    String? resolveDomainId(Object? rawDomain) {
      final key = (rawDomain?.toString() ?? '').trim();
      if (key.isEmpty) return null;
      final byId = domainCatalog.domains
          .where((d) => d.id == key)
          .firstOrNull;
      if (byId != null) return byId.id;
      final lower = key.toLowerCase();
      final byCodeOrName = domainCatalog.domains
          .where(
            (d) =>
                d.domainCode.toLowerCase() == lower ||
                d.name.toLowerCase() == lower,
          )
          .firstOrNull;
      return byCodeOrName?.id;
    }

    String? resolveStackId(Object? rawStack) {
      final key = (rawStack?.toString() ?? '').trim();
      if (key.isEmpty) return null;
      final byId = domainCatalog.techStacks
          .where((s) => s.id == key)
          .firstOrNull;
      if (byId != null) return byId.id;
      final lower = key.toLowerCase();
      return domainCatalog.techStacks
          .where(
            (s) =>
                s.code.toLowerCase() == lower || s.name.toLowerCase() == lower,
          )
          .firstOrNull
          ?.id;
    }

    Microservice? resolveService(Object? rawService) {
      final key = (rawService?.toString() ?? '').trim();
      if (key.isEmpty) return null;
      final byId = domainCatalog.microservices
          .where((s) => s.id == key)
          .firstOrNull;
      if (byId != null) return byId;
      final lower = key.toLowerCase();
      return domainCatalog.microservices
          .where(
            (s) =>
                s.serviceCode.toLowerCase() == lower ||
                s.name.toLowerCase() == lower,
          )
          .firstOrNull;
    }

    List<AdrSystemImpact> parseSystemImpacts(Object? rawList) {
      if (rawList is! List) return const <AdrSystemImpact>[];
      final out = <AdrSystemImpact>[];
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final m = Map<String, Object?>.from(raw);
        final svc = resolveService(
          m['systemId'] ?? m['serviceCode'] ?? m['systemLabel'],
        );
        final rawSystemId = (m['systemId'] as String? ?? '').trim();
        final resolvedId = svc?.id ?? rawSystemId;
        final resolvedLabel = svc?.name ?? (m['systemLabel'] as String? ?? '').trim();
        if (resolvedId.isEmpty && resolvedLabel.isEmpty) continue;
        final resolvedImpDomainId =
            svc?.domainId ?? resolveDomainId(m['domainId']);
        out.add(
          AdrSystemImpact(
            systemId: resolvedId.isEmpty ? resolvedLabel : resolvedId,
            domainId: resolvedImpDomainId,
            systemLabel: resolvedLabel,
            impactType: AdrSystemImpactType.fromJson(m['impactType']),
            severity: AdrImpactSeverity.fromJson(m['severity']),
            breakingChange: m['breakingChange'] as bool? ?? false,
            summary: (m['summary'] as String? ?? '').trim(),
            requiredActions: _strList(m['requiredActions']),
          ),
        );
      }
      return out;
    }

    final rawRecords = patch['records'] ?? patch['adrs'];
    if (rawRecords is List) {
      for (final rawItem in rawRecords) {
        if (rawItem is! Map) {
          throw const FormatException('Chaque entrée ADR du patch doit être un objet JSON.');
        }
        final item = Map<String, Object?>.from(rawItem);
        final rawId = (item['id'] as String?)?.trim() ?? '';
        final rawNumber = (item['number'] as num?)?.toInt();
        final rawTitle = (item['title'] as String?)?.trim() ?? '';

        var existingIdx = rawId.isNotEmpty
            ? working.indexWhere((r) => r.id == rawId)
            : -1;
        if (existingIdx < 0 && rawNumber != null) {
          existingIdx = working.indexWhere((r) => r.number == rawNumber);
        }
        if (existingIdx < 0 && rawTitle.isNotEmpty) {
          existingIdx = working.indexWhere(
            (r) => r.title.toLowerCase() == rawTitle.toLowerCase(),
          );
        }

        final existing = existingIdx >= 0 ? working[existingIdx] : null;
        final scope = item.containsKey('scope')
            ? AdrScope.fromJson(item['scope'])
            : (existing?.scope ??
                  (item['domainId'] != null &&
                          item['domainId'].toString().trim().isNotEmpty
                      ? AdrScope.domain
                      : AdrScope.workspace));

        final resolvedDomainId = scope == AdrScope.domain
            ? (item.containsKey('domainId')
                  ? resolveDomainId(item['domainId'])
                  : existing?.domainId)
            : null;
        if (scope == AdrScope.domain && resolvedDomainId == null) {
          throw const FormatException(
            'Un ADR de portée « domain » doit cibler un domaine existant du catalogue.',
          );
        }

        final status = item.containsKey('status')
            ? AdrStatus.fromJson(item['status'])
            : (existing?.status ?? AdrStatus.proposed);
        final category = item.containsKey('category')
            ? AdrCategory.fromJson(item['category'])
            : (existing?.category ?? AdrCategory.architecture);

        final number = existing?.number ??
            (rawNumber != null &&
                    rawNumber >= 1 &&
                    !working.any((r) => r.number == rawNumber)
                ? rawNumber
                : nextAvailableNumber());

        final options = item.containsKey('optionsConsidered')
            ? [
                if (item['optionsConsidered'] is List)
                  for (final opt in item['optionsConsidered'] as List)
                    AdrOptionConsidered.fromJson(opt),
              ]
            : (existing?.optionsConsidered ?? const <AdrOptionConsidered>[]);

        final nextId =
            existing?.id ??
            (rawId.isNotEmpty && !working.any((r) => r.id == rawId)
                ? rawId
                : 'adr_${shortid.generate()}');

        final rawSupersedes = item['supersedesIds'];
        final supersedesIds = rawSupersedes is List
            ? [
                for (final s in rawSupersedes)
                  if (s is String && s.trim().isNotEmpty)
                    () {
                      final key = s.trim();
                      final match = working
                          .where(
                            (r) =>
                                r.id == key ||
                                r.code.toLowerCase() == key.toLowerCase(),
                          )
                          .firstOrNull;
                      return match?.id ?? key;
                    }(),
              ]
            : (existing?.supersedesIds ?? const <String>[]);

        final decidedAt = status == AdrStatus.accepted
            ? (existing?.decidedAt ?? timestamp)
            : existing?.decidedAt;

        final systemImpacts = item.containsKey('systemImpacts')
            ? parseSystemImpacts(item['systemImpacts'])
            : (existing?.systemImpacts ?? const <AdrSystemImpact>[]);

        final rawLinkedServices = item.containsKey('linkedServiceIds')
            ? [
                for (final s in _strList(item['linkedServiceIds']))
                  resolveService(s)?.id ?? s,
              ]
            : (existing?.linkedServiceIds ?? const <String>[]);
        final mergedLinkedServices = <String>{
          ...rawLinkedServices,
          for (final imp in systemImpacts)
            if (imp.systemId.trim().isNotEmpty) imp.systemId.trim(),
        }.toList();

        final reviewDate = item.containsKey('reviewDate')
            ? (item['reviewDate'] is String &&
                      (item['reviewDate'] as String).trim().isNotEmpty
                  ? DateTime.tryParse(
                      (item['reviewDate'] as String).trim(),
                    )?.toUtc()
                  : null)
            : existing?.reviewDate;

        final record = ArchitectureDecisionRecord(
          id: nextId,
          number: number,
          title: rawTitle.isNotEmpty ? rawTitle : (existing?.title ?? ''),
          status: status,
          scope: scope,
          domainId: resolvedDomainId,
          category: category,
          context: item.containsKey('context')
              ? (item['context']?.toString() ?? '').trim()
              : (existing?.context ?? ''),
          decision: item.containsKey('decision')
              ? (item['decision']?.toString() ?? '').trim()
              : (existing?.decision ?? ''),
          optionsConsidered: options,
          positiveConsequences: item.containsKey('positiveConsequences')
              ? _strList(item['positiveConsequences'])
              : (existing?.positiveConsequences ?? const <String>[]),
          negativeConsequences: item.containsKey('negativeConsequences')
              ? _strList(item['negativeConsequences'])
              : (existing?.negativeConsequences ?? const <String>[]),
          risks: item.containsKey('risks')
              ? _strList(item['risks'])
              : (existing?.risks ?? const <String>[]),
          supersededById: item.containsKey('supersededById')
              ? (item['supersededById'] as String?)
              : existing?.supersededById,
          supersedesIds: supersedesIds,
          linkedServiceIds: mergedLinkedServices,
          linkedContractIds: item.containsKey('linkedContractIds')
              ? _strList(item['linkedContractIds'])
              : (existing?.linkedContractIds ?? const <String>[]),
          linkedValueObjectIds: item.containsKey('linkedValueObjectIds')
              ? _strList(item['linkedValueObjectIds'])
              : (existing?.linkedValueObjectIds ?? const <String>[]),
          linkedUseCaseIds: item.containsKey('linkedUseCaseIds')
              ? _strList(item['linkedUseCaseIds'])
              : (existing?.linkedUseCaseIds ?? const <String>[]),
          linkedSagaIds: item.containsKey('linkedSagaIds')
              ? _strList(item['linkedSagaIds'])
              : (existing?.linkedSagaIds ?? const <String>[]),
          techStackId: item.containsKey('techStackId')
              ? resolveStackId(item['techStackId'])
              : existing?.techStackId,
          linkedSpecRefs: item.containsKey('linkedSpecRefs')
              ? _strList(item['linkedSpecRefs'])
              : (existing?.linkedSpecRefs ?? const <String>[]),
          systemImpacts: systemImpacts,
          decisionDrivers: item.containsKey('decisionDrivers')
              ? _strList(item['decisionDrivers'])
              : (existing?.decisionDrivers ?? const <String>[]),
          mermaidDiagram: item.containsKey('mermaidDiagram')
              ? (item['mermaidDiagram']?.toString() ?? '').trim()
              : (existing?.mermaidDiagram ?? ''),
          reviewDate: reviewDate,
          reviewTrigger: item.containsKey('reviewTrigger')
              ? (item['reviewTrigger']?.toString() ?? '').trim()
              : (existing?.reviewTrigger ?? ''),
          enforcementRules: item.containsKey('enforcementRules')
              ? _strList(item['enforcementRules'])
              : (existing?.enforcementRules ?? const <String>[]),
          verificationCriteria: item.containsKey('verificationCriteria')
              ? _strList(item['verificationCriteria'])
              : (existing?.verificationCriteria ?? const <String>[]),
          implementationSteps: item.containsKey('implementationSteps')
              ? [
                  if (item['implementationSteps'] is List)
                    for (final st in item['implementationSteps'] as List)
                      AdrImplementationStep.fromJson(st),
                ]
              : (existing?.implementationSteps ??
                    const <AdrImplementationStep>[]),
          costImpact: item.containsKey('costImpact')
              ? (item['costImpact'] is Map
                    ? AdrCostImpact.fromJson(item['costImpact'])
                    : null)
              : existing?.costImpact,
          qualityImpacts: item.containsKey('qualityImpacts')
              ? [
                  if (item['qualityImpacts'] is List)
                    for (final q in item['qualityImpacts'] as List)
                      AdrQualityImpact.fromJson(q),
                ]
              : (existing?.qualityImpacts ?? const <AdrQualityImpact>[]),
          tags: item.containsKey('tags')
              ? _strList(item['tags'])
              : (existing?.tags ?? const <String>[]),
          deciders: item.containsKey('deciders')
              ? _strList(item['deciders'])
              : (existing?.deciders ?? const <String>[]),
          decidedAt: decidedAt,
          createdAt: existing?.createdAt ?? timestamp,
          updatedAt: timestamp,
        );
        record.validate();

        if (existingIdx >= 0) {
          working[existingIdx] = record;
          updated++;
        } else {
          working.add(record);
          added++;
        }

        // Met à jour automatiquement les ADR antérieurs remplacés.
        for (final targetId in record.supersedesIds) {
          if (targetId == record.id) continue;
          final targetIdx = working.indexWhere((r) => r.id == targetId);
          if (targetIdx >= 0) {
            final target = working[targetIdx];
            if (target.status != AdrStatus.superseded ||
                target.supersededById != record.id) {
              working[targetIdx] = target.copyWith(
                status: AdrStatus.superseded,
                supersededById: record.id,
                updatedAt: timestamp,
              );
              superseded++;
            }
          }
        }
      }
    }

    final nextCatalog = AdrCatalog(
      records: working,
      updatedAt: timestamp,
    )..validate();

    final parts = <String>[
      if (added > 0) '$added ADR créé(s)',
      if (updated > 0) '$updated ADR mis à jour',
      if (superseded > 0) '$superseded ADR marqué(s) remplacé(s)',
      if (removed > 0) '$removed ADR supprimé(s)',
    ];

    return AdrPatchResult(
      catalog: nextCatalog,
      summary: parts.isEmpty ? '' : parts.join(', '),
      addedCount: added,
      updatedCount: updated,
      removedCount: removed,
      supersededCount: superseded,
    );
  }

  static List<String> _strList(Object? raw) {
    if (raw is! List) return const <String>[];
    return <String>[
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }
}
