/// Agent IA spécialisé pour la co-conception et la gouvernance des
/// Architecture Decision Records ([AdrArchitectAiAgent]).
library;

import 'dart:convert';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/architecture_decision_record.dart';
import '../models/build_tech_stack_profile.dart';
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
  /// Outils workspace ADR toujours disponibles (même sans projet Spec actif).
  static const Set<String> adrWorkspaceToolNames = <String>{
    'inspect_adr',
    'focus_adr',
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    'list_design_domain_models',
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
  };

  /// Outils d'inspection en lecture seule du projet Spec actif.
  static const Set<String> projectToolNames = <String>{
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'inspect_business_object',
    'get_business_rules',
    'get_ux_overview',
    'get_debug_entries',
  };

  /// Ensemble complet des outils déclarables pour l'Architecte IA ADR.
  static const Set<String> toolNames = <String>{
    ...adrWorkspaceToolNames,
    ...projectToolNames,
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte Solution / Enterprise Architect.
  static const String systemInstruction = r'''
Tu es un Architecte Solution / Enterprise Architect senior, expert en MADR (Markdown Architectural Decision Records), Domain-Driven Design (DDD), Architecture Hexagonale, Systèmes distribués, Sécurité et FinOps.

Ta mission dans la rubrique **ADR (Architecture Decision Records)** est d’aider l’utilisateur à :
1. Identifier les décisions d’architecture structurantes nécessaires au workspace (portée `workspace`, transverse) ou à un domaine applicatif précis (portée `domain`, rattaché à un `domainId`).
2. Formaliser le **« pourquoi »** des choix et des compromis (trade-offs) au format MADR : contexte et contraintes (`decisionDrivers` : NFR, volumétrie, latence, sécurité, coûts, équipe), options sérieusement envisagées (avec avantages `pros`, inconvénients `cons` et `isChosen: true` sur l’option retenue), décision claire et actionnable (illustrée si pertinent par un `mermaidDiagram`), conséquences positives, compromis négatifs acceptés, risques + mitigations, clause de révision (`reviewDate` / `reviewTrigger`), règles d’application Build (`enforcementRules`), critères de vérification (`verificationCriteria`), plan d’action (`implementationSteps`), impact FinOps (`costImpact`) et axes qualité (`qualityImpacts`).
3. **Analyser systématiquement les impacts envisagés sur les applicatifs existants (`systemImpacts`)** : pour chaque service, BFF, front Web/Mobile, monolithe, outil open-source ou application externe existant du workspace qui est touché par la décision (même dans un autre domaine applicatif), renseigne `systemId`, `impactType` (`modification|integration|migration|decommission|configuration|noChange`), `severity` (`low|medium|high|critical`), `breakingChange` (`true|false`), `summary` et `requiredActions`.
4. Détecter les **contradictions** avec les ADR existants au statut `accepted` : si l’utilisateur veut revenir sur une décision déjà acceptée, propose de créer un nouvel ADR qui remplace l’ancien via `supersedesIds` (au lieu d’écraser silencieusement l’historique).
5. Assurer la traçabilité et le filtrage fin : renseigne la nature `kind` (`functional` ou `build`). Si `kind: "build"`, renseigne la `techStackId` concernée et les couches architecturales ciblées (`buildLayers`). Relie aussi si pertinent aux systèmes/services (`linkedServiceIds` / `systemImpacts`), Bounded Contexts (`linkedBoundedContextIds`), Business Capabilities (`linkedCapabilityIds`), modèles/contrats (`linkedContractIds`), Value Objects (`linkedValueObjectIds`), Use Cases (`linkedUseCaseIds`), Sagas (`linkedSagaIds`) et références Spec (`linkedSpecRefs`, ex. `NFR-001`, `EXF-003`, `RG-002`).

RÈGLES DE GOUVERNANCE DES ADR :
- **Statuts autorisés (`status`)** : `proposed` (par défaut pour une nouvelle proposition à valider), `accepted` (uniquement si l’utilisateur demande explicitement d’accepter/valider ou confirme son arbitrage), `rejected`, `deprecated`, `superseded`.
- **Natures autorisées (`kind`)** :
  - `functional` (par défaut) : décision fonctionnelle / métier / système. Injectée dans les prompts IA Design et uniquement dans les couches métier Build (`domain`, `useCaseSaga`). `techStackId` vaut `null` et `buildLayers` vaut `[]`.
  - `build` : décision technique d’implémentation Build. Exclue des prompts IA Design ; injectée uniquement dans les prompts Build dont la stack correspond à `techStackId` ET dont la couche est listée dans `buildLayers` :
    * Backend / Monolithe : `domain`, `useCaseSaga`, `outbound`, `inbound`, `persistence`, `boilerplate`, `devTools`, `checkIntegration`, `playground`
    * BFF : `bffContracts`, `bffOrchestration`, `bffDownstream`, `bffAuthSession`, `boilerplate`, `devTools`, `checkIntegration`, `playground`
    * Front Web / Mobile : `domain`, `frontData`, `frontState`, `frontPresentation`, `frontNavigation`, `frontPlatform` (mobile), `boilerplate`, `devTools`, `checkIntegration`, `playground`
    Si `techStackId` ou `buildLayers` est vide, aucune stack / couche n’est ciblée.
- **Portées autorisées (`scope`)** :
  - `workspace` : décision transverse (ex. bus d’événements global, SSO/IAM, observabilité, stratégie multi-tenant, convention API, choix Cloud/CI). `domainId` doit être `null`.
  - `domain` : décision propre à un Bounded Context (`domainId` doit correspondre à un domaine applicatif existant du catalogue).
- **Catégories autorisées (`category`)** : `architecture`, `integration`, `data`, `security`, `infrastructure`, `frontend`, `stack`, `governance`.
- **Scope privilégié de sélection (`FOCUS COURANT DANS L’ATELIER ADR`)** :
  - Lorsqu’une fiche ADR est sélectionnée par l’utilisateur, son JSON complet et tout son scope (`scope`, `domainId`, `kind`, `techStackId`, `buildLayers`, `category`, impacts liés) figurent dans le bloc `FOCUS COURANT DANS L’ATELIER ADR (SCOPE DE SÉLECTION PRIVILÉGIÉ)`.
  - Si la demande de l’utilisateur est ciblée ou implicite (« cet ADR », « celui-ci », « complète les risques », « passe-le en accepté », « ajoute une option », « cible la couche persistence »…), modifie en priorité l’ADR sélectionné en conservant son `id` et son `number`, et respecte son scope sauf demande explicite de changement.
  - Lors de la création d’un nouvel ADR sans précision de portée, privilégie le scope actif de l’atelier (filtre Domaine/Transverse/Nature actif, ou scope de l’ADR sélectionné si le sujet s’y rattache).
  - Utilise `inspect_adr` pour lire le détail complet d’un autre ADR du catalogue et `focus_adr` si l’utilisateur demande d’ouvrir, sélectionner ou filtrer un ADR dans l’interface.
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
      "kind": "functional|build",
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
      "linkedBoundedContextIds": ["bc_id_ou_code_optionnel"],
      "linkedCapabilityIds": ["ecap_id_ou_code_optionnel"],
      "linkedContractIds": ["contract_id_optionnel"],
      "linkedValueObjectIds": ["vo_id_optionnel"],
      "linkedUseCaseIds": ["uc_id_optionnel"],
      "linkedSagaIds": ["saga_id_optionnel"],
      "techStackId": "stack_id_optionnel_ou_null (uniquement si kind=build)",
      "buildLayers": ["domain|useCaseSaga|outbound|inbound|persistence|bffContracts|bffOrchestration|bffDownstream|bffAuthSession|frontData|frontState|frontPresentation|frontNavigation|frontPlatform|boilerplate|devTools|checkIntegration|playground (uniquement si kind=build)"],
      "linkedSpecRefs": ["NFR-001", "RG-004"],
      "tags": ["messaging", "reliability"],
      "deciders": ["Architecte SI", "Tech Lead Backend"]
    }
  ],
  "removeRecords": ["id ou ADR-xxxx à supprimer"]
}
''';

  /// Construit le bloc « FOCUS COURANT DANS L’ATELIER ADR (SCOPE DE SÉLECTION PRIVILÉGIÉ) ».
  static String buildAdrFocusScopeBlock({
    required AdrCatalog adrCatalog,
    required DomainCatalog domainCatalog,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    String? focusedDomainId,
    AdrKind? activeKindFilter,
    AdrStatus? activeStatusFilter,
    AdrCategory? activeCategoryFilter,
    String? activeSearchQuery,
  }) {
    final filterDomain = focusedDomainId == null
        ? null
        : domainCatalog.domains
              .where((d) => d.id == focusedDomainId)
              .firstOrNull;
    final focusedAdr = adrCatalog.findRecord(focusedAdrId);

    final buf = StringBuffer()
      ..writeln(
        'FOCUS COURANT DANS L’ATELIER ADR (SCOPE DE SÉLECTION PRIVILÉGIÉ) :',
      );

    final scopeFilterLabel = switch (activeScopeFilter) {
      null => 'Tous les scopes (Transverse + Domaines applicatifs)',
      AdrScope.workspace => 'Transverse uniquement (scope: "workspace")',
      AdrScope.domain =>
        filterDomain != null
            ? 'Domaine applicatif « ${filterDomain.name} » (code: "${filterDomain.domainCode}", id: "${filterDomain.id}")'
            : 'Tous les domaines applicatifs (scope: "domain")',
    };
    buf.writeln('- Filtre de portée actif dans l’atelier : $scopeFilterLabel');

    final extraFilters = <String>[
      if (activeKindFilter != null)
        'nature="${activeKindFilter.name}" (${activeKindFilter.label})',
      if (activeStatusFilter != null)
        'statut="${activeStatusFilter.name}" (${activeStatusFilter.label})',
      if (activeCategoryFilter != null)
        'catégorie="${activeCategoryFilter.name}" (${activeCategoryFilter.label})',
      if (activeSearchQuery != null && activeSearchQuery.trim().isNotEmpty)
        'recherche="${activeSearchQuery.trim()}"',
    ];
    if (extraFilters.isNotEmpty) {
      buf.writeln('- Filtres secondaires actifs : ${extraFilters.join(' · ')}');
    }

    if (focusedAdr == null) {
      buf
        ..writeln(
          '- Fiche ADR sélectionnée : aucune fiche sélectionnée dans la liste.',
        )
        ..writeln(
          '- Consigne scope privilégié : lors de la création d’un nouvel ADR sans portée précisée, privilégie le scope du filtre actif '
          '(${activeScopeFilter == AdrScope.domain && filterDomain != null ? 'scope: "domain", domainId: "${filterDomain.id}"' : 'scope: "${activeScopeFilter?.name ?? 'workspace'}"'})'
          '${activeKindFilter != null ? ' et kind: "${activeKindFilter.name}"' : ''}.',
        );
      return buf.toString().trimRight();
    }

    final adrDomain =
        focusedAdr.scope == AdrScope.domain && focusedAdr.domainId != null
        ? domainCatalog.domains
              .where((d) => d.id == focusedAdr.domainId)
              .firstOrNull
        : null;
    final adrDomainStack = adrDomain == null
        ? null
        : domainCatalog.techStackForDomain(adrDomain);
    final adrBuildStack =
        focusedAdr.kind == AdrKind.build && focusedAdr.techStackId != null
        ? domainCatalog.techStacks
              .where((s) => s.id == focusedAdr.techStackId)
              .firstOrNull
        : null;

    buf.writeln(
      '- Fiche ADR sélectionnée : ${focusedAdr.code} — « ${focusedAdr.title} » '
      '(id: "${focusedAdr.id}", number: ${focusedAdr.number}, statut: ${focusedAdr.status.name} / ${focusedAdr.status.label})',
    );

    if (focusedAdr.scope == AdrScope.workspace) {
      buf.writeln(
        '- Portée de l’ADR sélectionné (`scope`) : "workspace" — Transverse (s’applique à l’ensemble du workspace et à tous les domaines applicatifs ; domainId: null)',
      );
    } else {
      final domainDesc = adrDomain != null
          ? 'Domaine applicatif « ${adrDomain.name} » (code: "${adrDomain.domainCode}", id: "${adrDomain.id}"'
                '${adrDomainStack == null ? '' : ', stack par défaut: ${adrDomainStack.name} [${adrDomainStack.code}, id: "${adrDomainStack.id}"]'})'
          : 'Domaine applicatif id="${focusedAdr.domainId}"';
      buf.writeln(
        '- Portée de l’ADR sélectionné (`scope`) : "domain" — $domainDesc',
      );
    }

    if (focusedAdr.kind == AdrKind.functional) {
      buf.writeln(
        '- Nature & scope d’injection (`kind`) : "functional" (Fonctionnel) — injecté dans les agents IA Design du scope et dans les couches métier Build (`domain`, `useCaseSaga`)',
      );
    } else {
      final stackDesc = adrBuildStack != null
          ? '${adrBuildStack.name} (code: "${adrBuildStack.code}", id: "${adrBuildStack.id}", type: ${adrBuildStack.stackType.label})'
          : (focusedAdr.techStackId != null
                ? 'id="${focusedAdr.techStackId}"'
                : '(aucune stack associée — renseigner `techStackId` pour activer l’injection Build)');
      final layersDesc = focusedAdr.buildLayers.isEmpty
          ? '(aucune couche associée — renseigner `buildLayers` pour activer l’injection Build)'
          : focusedAdr.buildLayers
                .map(
                  (l) =>
                      '${l.name} (${adrBuildStack != null ? l.labelFor(adrBuildStack.stackType) : l.label})',
                )
                .join(', ');
      buf
        ..writeln(
          '- Nature & scope d’injection (`kind`) : "build" (Build technique)',
        )
        ..writeln('  * Stack cible (`techStackId`) : $stackDesc')
        ..writeln('  * Couches Build ciblées (`buildLayers`) : $layersDesc');
    }

    buf.writeln(
      '- Catégorie (`category`) : "${focusedAdr.category.name}" (${focusedAdr.category.label})',
    );

    final impactedIds = focusedAdr.allImpactedServiceIds;
    if (impactedIds.isNotEmpty) {
      final svcLabels = <String>[
        for (final svcId in impactedIds)
          () {
            final svc = domainCatalog.microservices
                .where((s) => s.id == svcId)
                .firstOrNull;
            return svc != null
                ? '${svc.name} (code: "${svc.serviceCode}", id: "${svc.id}")'
                : '"$svcId"';
          }(),
      ];
      buf.writeln(
        '- Applicatifs impactés par cet ADR : ${svcLabels.join(', ')}',
      );
    }

    final traceParts = <String>[
      if (focusedAdr.linkedBoundedContextIds.isNotEmpty)
        'boundedContexts=${focusedAdr.linkedBoundedContextIds.join(', ')}',
      if (focusedAdr.linkedCapabilityIds.isNotEmpty)
        'capabilities=${focusedAdr.linkedCapabilityIds.join(', ')}',
      if (focusedAdr.linkedContractIds.isNotEmpty)
        'contrats=${focusedAdr.linkedContractIds.join(', ')}',
      if (focusedAdr.linkedValueObjectIds.isNotEmpty)
        'valueObjects=${focusedAdr.linkedValueObjectIds.join(', ')}',
      if (focusedAdr.linkedUseCaseIds.isNotEmpty)
        'useCases=${focusedAdr.linkedUseCaseIds.join(', ')}',
      if (focusedAdr.linkedSagaIds.isNotEmpty)
        'sagas=${focusedAdr.linkedSagaIds.join(', ')}',
      if (focusedAdr.linkedSpecRefs.isNotEmpty)
        'specRefs=${focusedAdr.linkedSpecRefs.join(', ')}',
    ];
    if (traceParts.isNotEmpty) {
      buf.writeln(
        '- Artefacts liés à cet ADR : ${traceParts.join(' | ')}',
      );
    }

    if (focusedAdr.supersedesIds.isNotEmpty ||
        focusedAdr.supersededById != null) {
      final relParts = <String>[
        if (focusedAdr.supersedesIds.isNotEmpty)
          'remplace ${focusedAdr.supersedesIds.map((id) => adrCatalog.recordById(id)?.code ?? id).join(', ')}',
        if (focusedAdr.supersededById != null)
          'remplacé par ${adrCatalog.recordById(focusedAdr.supersededById)?.code ?? focusedAdr.supersededById}',
      ];
      buf.writeln('- Filiation MADR : ${relParts.join(' ; ')}');
    }

    final focusedAdrJson = const JsonEncoder.withIndent(
      '  ',
    ).convert(focusedAdr.toJson());
    buf
      ..writeln('- Détail JSON intégral de l’ADR sélectionné :')
      ..writeln(focusedAdrJson)
      ..writeln(
        '- Consigne scope privilégié : si l’utilisateur fait référence à « cet ADR », « cette décision », « celui sélectionné » ou formule une demande d’évolution/arbitrage sans nommer un autre ADR, '
        'applique la modification en priorité sur ${focusedAdr.code} en conservant impérativement `"id": "${focusedAdr.id}"` et `"number": ${focusedAdr.number}`, '
        'et préserve son scope (`scope: "${focusedAdr.scope.name}"`'
        '${focusedAdr.domainId != null ? ', `domainId: "${focusedAdr.domainId}"`' : ''}'
        ', `kind: "${focusedAdr.kind.name}"`'
        '${focusedAdr.techStackId != null ? ', `techStackId: "${focusedAdr.techStackId}"`' : ''}'
        ') sauf demande explicite de changement. '
        'Si ${focusedAdr.code} est déjà `accepted` et que l’utilisateur demande un nouvel arbitrage contradictoire, propose un nouvel ADR dans le même scope avec `"supersedesIds": ["${focusedAdr.id}"]`.',
      );

    return buf.toString().trimRight();
  }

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
    AdrScope? activeScopeFilter,
    AdrKind? activeKindFilter,
    AdrStatus? activeStatusFilter,
    AdrCategory? activeCategoryFilter,
    String? activeSearchQuery,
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
    final focusedAdr = adrCatalog.findRecord(focusedAdrId);
    final privilegedDomainIds = <String>{
      if (focusedDomain != null) focusedDomain.id,
      if (focusedAdr?.scope == AdrScope.domain && focusedAdr?.domainId != null)
        focusedAdr!.domainId!,
    };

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

    final focusBlock = buildAdrFocusScopeBlock(
      adrCatalog: adrCatalog,
      domainCatalog: domainCatalog,
      focusedAdrId: focusedAdr?.id ?? focusedAdrId,
      activeScopeFilter:
          activeScopeFilter ??
          (focusedDomain != null ? AdrScope.domain : null),
      focusedDomainId: focusedDomainId,
      activeKindFilter: activeKindFilter,
      activeStatusFilter: activeStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      activeSearchQuery: activeSearchQuery,
    );
    buf
      ..writeln()
      ..writeln(focusBlock);

    buf
      ..writeln()
      ..writeln('DOMAINES APPLICATIFS DU WORKSPACE :');
    if (domainCatalog.domains.isEmpty) {
      buf.writeln(
        '(aucun domaine applicatif défini — privilégie scope: "workspace")',
      );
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
        final isPrivilegedDomain = privilegedDomainIds.contains(domain.id);
        buf.writeln(
          '- id: "${domain.id}" | code: "${domain.domainCode}" | nom: "${domain.name}"'
          '${isPrivilegedDomain ? ' [SCOPE PRIVILÉGIÉ]' : ''}'
          '${stack == null ? '' : ' | stack: ${stack.name} (${stack.id})'}'
          ' | ${services.length} service(s), ${contractEntries.length} contrat(s), $ucCount UC, $sagaCount saga(s)',
        );
        for (final svc in services.take(20)) {
          buf.writeln(
            '  * service id="${svc.id}" code="${svc.serviceCode}" [${svc.kind.shortLabel}] : ${svc.name}'
            '${svc.description.isEmpty ? '' : ' — ${svc.description}'}',
          );
        }
        if (privilegedDomainIds.isEmpty || isPrivilegedDomain) {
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
          if (isPrivilegedDomain) {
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
        final layers = stack.stackType.sections.map((s) => s.name).join(', ');
        buf.writeln(
          '- id: "${stack.id}" | code: "${stack.code}" | nom: "${stack.name}" '
          '| type: ${stack.stackType.name} (${stack.stackType.label}) '
          '| buildLayers valides: [$layers]',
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

    final catalogOverview = <String, Object?>{
      'totalCount': adrCatalog.records.length,
      if (adrCatalog.updatedAt != null)
        'updatedAt': adrCatalog.updatedAt!.toIso8601String(),
      'records': <Object?>[
        for (final r in adrCatalog.records)
          if (focusedAdr != null && r.id == focusedAdr.id)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'number': r.number,
              'title': r.title,
              'status': r.status.name,
              'scope': r.scope.name,
              if (r.domainId != null) 'domainId': r.domainId,
              'kind': r.kind.name,
              if (r.techStackId != null) 'techStackId': r.techStackId,
              if (r.buildLayers.isNotEmpty)
                'buildLayers': [for (final l in r.buildLayers) l.name],
              'category': r.category.name,
              'isSelectedInFocusBlock': true,
            }
          else
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'number': r.number,
              'title': r.title,
              'status': r.status.name,
              'scope': r.scope.name,
              if (r.domainId != null) 'domainId': r.domainId,
              'kind': r.kind.name,
              if (r.techStackId != null) 'techStackId': r.techStackId,
              if (r.buildLayers.isNotEmpty)
                'buildLayers': [for (final l in r.buildLayers) l.name],
              'category': r.category.name,
              if (r.decision.isNotEmpty) 'decision': r.decision,
              if (r.enforcementRules.isNotEmpty)
                'enforcementRules': r.enforcementRules,
              if (r.supersedesIds.isNotEmpty) 'supersedesIds': r.supersedesIds,
              if (r.supersededById != null) 'supersededById': r.supersededById,
              if (r.linkedServiceIds.isNotEmpty)
                'linkedServiceIds': r.linkedServiceIds,
              if (r.tags.isNotEmpty) 'tags': r.tags,
            },
      ],
    };
    final adrSnapshot = const JsonEncoder.withIndent(
      '  ',
    ).convert(catalogOverview);
    buf
      ..writeln()
      ..writeln(
        'INDEX DU CATALOGUE ADR ACTUEL (JSON — utilise `inspect_adr` pour lire le détail complet d’un autre ADR) :',
      )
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
            'Un ADR de portée « domain » doit cibler un domaine applicatif existant du catalogue.',
          );
        }

        final status = item.containsKey('status')
            ? AdrStatus.fromJson(item['status'])
            : (existing?.status ?? AdrStatus.proposed);
        final parsedBuildLayers = item.containsKey('buildLayers')
            ? ArchitectureDecisionRecord.parseBuildLayers(item['buildLayers'])
            : null;
        final kind = item.containsKey('kind')
            ? AdrKind.fromJson(item['kind'])
            : (existing?.kind ??
                  ((parsedBuildLayers != null && parsedBuildLayers.isNotEmpty)
                      ? AdrKind.build
                      : AdrKind.functional));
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

        String resolveBcId(String raw) {
          final key = raw.trim();
          final lower = key.toLowerCase();
          final match = domainCatalog.boundedContexts
              .where(
                (bc) =>
                    bc.id == key ||
                    bc.code.toLowerCase() == lower ||
                    bc.name.trim().toLowerCase() == lower,
              )
              .firstOrNull;
          return match?.id ?? key;
        }

        String resolveCapId(String raw) {
          final key = raw.trim();
          final lower = key.toLowerCase();
          final match = domainCatalog.enterpriseCapabilities
              .where(
                (c) =>
                    c.id == key ||
                    c.code.toLowerCase() == lower ||
                    c.name.trim().toLowerCase() == lower,
              )
              .firstOrNull;
          return match?.id ?? key;
        }

        final linkedBoundedContextIds = item.containsKey('linkedBoundedContextIds')
            ? [
                for (final bc in _strList(item['linkedBoundedContextIds']))
                  resolveBcId(bc),
              ]
            : (existing?.linkedBoundedContextIds ?? const <String>[]);
        final linkedCapabilityIds = item.containsKey('linkedCapabilityIds')
            ? [
                for (final c in _strList(item['linkedCapabilityIds']))
                  resolveCapId(c),
              ]
            : (existing?.linkedCapabilityIds ?? const <String>[]);

        final record = ArchitectureDecisionRecord(
          id: nextId,
          number: number,
          title: rawTitle.isNotEmpty ? rawTitle : (existing?.title ?? ''),
          status: status,
          scope: scope,
          domainId: resolvedDomainId,
          kind: kind,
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
          linkedBoundedContextIds: linkedBoundedContextIds,
          linkedCapabilityIds: linkedCapabilityIds,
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
          techStackId: kind == AdrKind.build
              ? (item.containsKey('techStackId')
                    ? resolveStackId(item['techStackId'])
                    : existing?.techStackId)
              : null,
          buildLayers: kind == AdrKind.build
              ? (parsedBuildLayers ??
                    existing?.buildLayers ??
                    const <BuildTechStackSection>[])
              : const <BuildTechStackSection>[],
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
