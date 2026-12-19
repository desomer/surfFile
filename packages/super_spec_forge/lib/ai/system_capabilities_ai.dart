/// Agent IA spécialisé pour la cartographie des Capabilities et Sous-capabilities
/// portées par un système ou service ([SystemCapabilitiesAiAgent]) :
/// - mode chat éditeur (`specPatch` appliqué directement),
/// - mode découverte / proposition sélectionnable ([CapabilityDiscoveryResult])
///   sans mutation préalable du catalogue.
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
import '../models/system_capability.dart';
import '../services/capability_links_resolver.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';
import 'systems_services_ai.dart';

/// Résultat d'application d'un patch ou d'une sélection de propositions IA
/// sur les capabilities d'un système/service.
class SystemCapabilitiesPatchResult {
  /// Crée un résultat d'application de patch capabilities.
  const SystemCapabilitiesPatchResult({
    required this.catalog,
    required this.summary,
    required this.addedCapabilities,
    required this.updatedCapabilities,
    required this.removedCapabilities,
    required this.addedSubCapabilities,
    required this.updatedSubCapabilities,
    required this.removedSubCapabilities,
  });

  /// Catalogue de domaines mis à jour et validé (avec journal d'audit).
  final DomainCatalog catalog;

  /// Résumé synthétique en français affiché dans le chat ou les notifications.
  final String summary;

  /// Nombre de capabilities créées.
  final int addedCapabilities;

  /// Nombre de capabilities modifiées.
  final int updatedCapabilities;

  /// Nombre de capabilities supprimées.
  final int removedCapabilities;

  /// Nombre de sous-capabilities créées.
  final int addedSubCapabilities;

  /// Nombre de sous-capabilities modifiées.
  final int updatedSubCapabilities;

  /// Nombre de sous-capabilities supprimées.
  final int removedSubCapabilities;

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges =>
      addedCapabilities > 0 ||
      updatedCapabilities > 0 ||
      removedCapabilities > 0 ||
      addedSubCapabilities > 0 ||
      updatedSubCapabilities > 0 ||
      removedSubCapabilities > 0;
}

/// Orchestre les prompts, l'analyse de propositions sélectionnables et la
/// fusion déterministe des Capabilities / Sous-capabilities d'un système.
abstract final class SystemCapabilitiesAiAgent {
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames =
      SystemsServicesAiAgent.workspaceToolNames;

  /// Outils d'inspection en lecture seule du projet Spec actif et du catalogue Design.
  static const Set<String> toolNames = SystemsServicesAiAgent.toolNames;

  /// Guide statique combinant le schéma `"specPatch"` et les outils du projet.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Guide statique dédié au mode découverte / proposition sélectionnable.
  static String get discoveryStaticGuide =>
      '$discoverySchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte Applicatif en mode chat éditeur.
  static const String systemInstruction = r'''
Tu es un Architecte Applicatif et Urbaniste SI senior, expert en ArchiMate 3.2 (couche Application : Application Components & Application Functions) et en Domain-Driven Design (DDD).
Ta mission est de cartographier, structurer et enrichir les **Fonctions applicatives** (ArchiMate *Application Functions*, niveau 1) et **Sous-fonctions applicatives** (niveau 2) portées par l'applicatif (`Application Component`) sélectionné au sein du domaine fonctionnel actif.

DÉFINITIONS ET RÈGLES D’ARCHITECTURE (ARCHIMATE 3.2) :
1. **Fonction applicative (niveau 1, clé JSON `capabilities`)** : comportement interne porté par cet applicatif/microservice décrivant *ce que réalise ce composant* (ex. « Authentification des bénéficiaires sur le portail CSE », « Orchestration du paiement », « Synchronisation des profils RCU »). Ne la confonds pas avec une Business Capability SI haut niveau (couche Strategy).
2. **Sous-fonction applicative (niveau 2, clé JSON `subCapabilities`)** : découpage opérationnel cohérent et non redondant d'une Fonction applicative parente (2 à 6 sous-fonctions en moyenne).
3. **Codes canoniques (`code`)** : strictement en `kebab-case` minuscule (`^[a-z0-9]+(?:-[a-z0-9]+)*$`, 2 à 64 caractères), unique par applicatif pour les fonctions niveau 1 et unique par fonction parente pour les sous-fonctions.
4. **Type stratégique DDD (`strategicType`)** :
   - `core` : cœur métier différenciant, source d’avantage concurrentiel.
   - `supporting` : support spécifique nécessaire au métier mais non différenciant.
   - `generic` : commodité / fonction standard (IAM, notification, audit, paiement standard…).
5. **Maturité (`maturity`)** :
   - `target` : Cible (à construire).
   - `existing` : Existante (en production).
   - `evolving` : En évolution (refonte / enrichissement).
   - `decommissioning` : À décommissionner.
6. **Responsable (`owner`)** : équipe produit/engineering responsable (ex. `"Équipe Checkout"`, `"Squad Paiement"`, `""` si inconnu).
7. **Applicatifs associés (`linkedSystemIds`)** : codes (`serviceCode`) ou `id` d'autres applicatifs du MÊME domaine qui collaborent à cette fonction ou sous-fonction (ex. `["stripe-psp", "keycloak-iam"]`). N'invente jamais un applicatif absent de la liste fournie dans le contexte et ne référence pas le composant lui-même.
8. **Règles de gestion (`linkedBusinessRuleIds`) & Use Cases Design (`linkedUseCaseIds`)** : associe les `id` (ou codes exacts `RG-xxx` / `UC-xxx`) des Règles de gestion (promues ou non promues) et des Use Cases Design fournis dans le contexte :
   - **Règle de placement impérative** : rattache `linkedBusinessRuleIds` et `linkedUseCaseIds` **sur les sous-fonctions applicatives (`subCapabilities`, L2) de préférence** ; ne les renseigne sur une fonction parente (L1) que lorsqu'elle ne possède **aucune** sous-fonction (`subCapabilities` vide).
   - N'invente jamais une RG ou un Use Case absent des listes fournies dans le contexte.
9. **Préservation de l’existant** : conserve les `id`, `code` et liens existants lors d'une modification et ne supprime jamais de fonctions applicatives sans demande explicite.

Réponds EXCLUSIVEMENT en français pour les textes métier (`message`, `askUser`, `name`, `description`, `owner`) et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON) en plaçant `"message"` EN PREMIER :
{
  "message": "Synthèse claire en français des fonctions et sous-fonctions applicatives proposées ou modifiées",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de cadrage applicatif ?",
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
- Si tu poses des questions via `"askUser"`, mets `"specPatch": null` et fournis toujours `"default"`.
- Lorsque l'action est claire, mets `"askUser": null` et fournis un `"specPatch"`.
''';

  /// Schéma JSON attendu dans `"specPatch"` en mode chat éditeur.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR LES CAPABILITIES & SOUS-CAPABILITIES D’UN SYSTÈME :
{
  "capabilities": [
    {
      "id": "cap_existant (optionnel — conserver si modification)",
      "code": "gestion-commandes",
      "name": "Gestion des commandes",
      "description": "Création, validation, suivi et annulation du cycle de vie des commandes clients.",
      "strategicType": "core|supporting|generic",
      "maturity": "target|existing|evolving|decommissioning",
      "owner": "Équipe Commerce",
      "linkedSystemIds": ["stripe-psp"],
      "linkedBusinessRuleIds": [],
      "linkedUseCaseIds": [],
      "isActive": true,
      "subCapabilities": [
        {
          "id": "subcap_existant (optionnel)",
          "code": "validation-commande",
          "name": "Validation de commande",
          "description": "Contrôle des stocks, règles tarifaires et conformité avant confirmation.",
          "strategicType": "core|supporting|generic",
          "maturity": "target|existing|evolving|decommissioning",
          "owner": "Équipe Commerce",
          "linkedSystemIds": [],
          "linkedBusinessRuleIds": ["rule_id_ou_RG-001"],
          "linkedUseCaseIds": ["uc_id_ou_UC-001"],
          "isActive": true
        }
      ]
    }
  ],
  "removeCapabilities": ["id ou code de capability à supprimer"],
  "removeSubCapabilities": [
    {
      "capability": "id ou code de la capability parente",
      "subCapability": "id ou code de la sous-capability à supprimer"
    }
  ]
}
Note : lorsqu'une capability existante est mise à jour dans `"capabilities"`, ses sous-capabilities existantes non mentionnées sont conservées (fusion par `id` ou `code`), sauf suppression explicite dans `"removeSubCapabilities"`.
''';

  /// Instruction système dédiée à la découverte / proposition sélectionnable.
  static const String discoverySystemInstruction = r'''
Tu es un Architecte d’Entreprise et Urbaniste SI senior, expert en Business Capability Mapping (BCM) et DDD.
Ta mission est de **proposer** des Capabilities et Sous-capabilities pertinentes à ajouter ou enrichir pour le système/service cible, afin que l'utilisateur puisse les examiner et cocher librement celles qu'il souhaite retenir.

RÈGLES STRICTES :
- Propose des capabilities concrètes, actionnables, sans doublon avec l'existant sauf si tu proposes explicitement d'enrichir une capability existante (dans ce cas reprends son `code` exact et propose les nouvelles sous-capabilities ou enrichissements utiles).
- Pour CHAQUE capability et CHAQUE sous-capability proposée, renseigne `"rationale"` : une phrase concise en français justifiant son intérêt au regard du système, du domaine ou du projet actif.
- Respecte strictement `code` en `kebab-case`, `strategicType` (`core|supporting|generic`), `maturity` (`target|existing|evolving|decommissioning`), `owner`, `linkedSystemIds` (uniquement des `serviceCode` ou `id` d'autres systèmes existants du même domaine), `linkedBusinessRuleIds` (RG du contexte) et `linkedUseCaseIds` (Use Cases Design du contexte).
- Place `linkedBusinessRuleIds` et `linkedUseCaseIds` **sur les sous-fonctions (`subCapabilities`, L2) de préférence**, et sur la fonction parente (L1) uniquement si elle n'a pas de sous-fonctions.
- Renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON) avec `"message"` en premier et `"proposals"` en second.
''';

  /// Schéma JSON attendu en mode découverte / proposition sélectionnable.
  static const String discoverySchemaGuide = '''
SCHÉMA JSON DE DÉCOUVERTE / PROPOSITIONS CAPABILITIES :
{
  "message": "Synthèse claire en français de l'analyse et des propositions générées",
  "proposals": [
    {
      "code": "orchestration-paiement",
      "name": "Orchestration du paiement",
      "description": "Pilotage des autorisations, captures, remboursements et rapprochements.",
      "strategicType": "core|supporting|generic",
      "maturity": "target|existing|evolving|decommissioning",
      "owner": "Squad Paiement",
      "linkedSystemIds": ["stripe-psp"],
      "linkedBusinessRuleIds": [],
      "linkedUseCaseIds": [],
      "rationale": "Responsabilité centrale identifiée à partir du flux de commande et du PSP Stripe.",
      "subCapabilities": [
        {
          "code": "autorisation-carte",
          "name": "Autorisation bancaire",
          "description": "Pré-autorisation 3DS et gestion des refus temporaires.",
          "strategicType": "supporting",
          "maturity": "target",
          "owner": "Squad Paiement",
          "linkedSystemIds": ["stripe-psp"],
          "linkedBusinessRuleIds": ["rule_id_ou_RG-001"],
          "linkedUseCaseIds": ["uc_id_ou_UC-001"],
          "rationale": "Indispensable pour sécuriser l'encaissement avant expédition."
        }
      ]
    }
  ]
}
Si la demande cible une capability parente existante (découverte de sous-capabilities), renvoie dans `"proposals"` un seul objet reprenant le `"code"` exact de cette capability parente avec la liste des `"subCapabilities"` proposées.
''';

  /// Construit le prompt complet d'un tour de chat IA pour les capabilities de [service].
  static String buildTurnPrompt({
    required FunctionalDomain domain,
    required Microservice service,
    required DomainCatalog catalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    CompanyGlossary? companyGlossary,
    AdrCatalog? adrCatalog,
    int maxHistoryEntries = 10,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'CONTEXTE : ATELIER « CAPABILITIES & SOUS-CAPABILITIES » DE L’APPLICATIF '
        '« ${service.name} » (${service.serviceCode}) — DOMAINE APPLICATIF « ${domain.name} » (${domain.domainCode})',
      )
      ..writeln(
        SpecPromptBuilder.questioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );

    _writeSharedContext(
      buf,
      domain: domain,
      service: service,
      catalog: catalog,
      activeProject: activeProject,
      workspaceProjects: workspaceProjects,
      companyGlossary: companyGlossary,
      adrCatalog: adrCatalog,
    );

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

  /// Construit le prompt de découverte / proposition sélectionnable (sans mutation).
  static String buildDiscoveryPrompt({
    required FunctionalDomain domain,
    required Microservice service,
    required DomainCatalog catalog,
    SystemCapability? parentCapability,
    String? userGuidance,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    CompanyGlossary? companyGlossary,
    AdrCatalog? adrCatalog,
  }) {
    final buf = StringBuffer()
      ..writeln(
        parentCapability == null
            ? 'MISSION : DÉCOUVERTE ET PROPOSITION DE CAPABILITIES & SOUS-CAPABILITIES '
                'POUR LE SYSTÈME « ${service.name} » (${service.serviceCode})'
            : 'MISSION : DÉCOUVERTE ET PROPOSITION DE SOUS-CAPABILITIES POUR LA CAPABILITY '
                '« ${parentCapability.name} » (${parentCapability.code}) DU SYSTÈME '
                '« ${service.name} » (${service.serviceCode})',
      );

    _writeSharedContext(
      buf,
      domain: domain,
      service: service,
      catalog: catalog,
      activeProject: activeProject,
      workspaceProjects: workspaceProjects,
      companyGlossary: companyGlossary,
      adrCatalog: adrCatalog,
    );

    if (parentCapability != null) {
      buf
        ..writeln()
        ..writeln('CAPABILITY PARENTE CIBLÉE POUR LA DÉCOUVERTE DE SOUS-CAPABILITIES :')
        ..writeln(
          const JsonEncoder.withIndent('  ').convert(parentCapability.toJson()),
        )
        ..writeln(
          'Propose uniquement des sous-capabilities pertinentes (nouvelles ou enrichissements utiles) '
          'rattachées à cette capability parente (reprends exactement le code "${parentCapability.code}").',
        );
    } else {
      buf
        ..writeln()
        ..writeln(
          'Propose entre 3 et 6 capabilities structurées (avec leurs sous-capabilities) '
          'adaptées au rôle exact de « ${service.name} » (${service.kind.label}). '
          'Complète l’existant sans recréer de doublons inutiles.',
        );
    }

    final guidance = userGuidance?.trim() ?? '';
    if (guidance.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('CONSIGNE COMPLÉMENTAIRE DE L’UTILISATEUR :')
        ..writeln(guidance);
    }

    return buf.toString();
  }

  static void _writeSharedContext(
    StringBuffer buf, {
    required FunctionalDomain domain,
    required Microservice service,
    required DomainCatalog catalog,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    CompanyGlossary? companyGlossary,
    AdrCatalog? adrCatalog,
  }) {
    final glossaryBlock = SpecPromptBuilder.companyGlossaryBlock(
      companyGlossary,
    );
    if (glossaryBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(glossaryBlock);
    }

    final adrBlock = adrCatalog?.formatPromptConstraintsSection(
      domainId: domain.id,
      catalog: catalog,
      forDesign: true,
    );
    if (adrBlock != null && adrBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(adrBlock);
    }

    final stack = catalog.techStackForService(service);
    final siblingSystems = catalog.microservices
        .where((s) => s.domainId == domain.id && s.id != service.id)
        .toList();
    final contracts = domain.contracts ?? DomainContracts.empty;

    buf
      ..writeln()
      ..writeln('DOMAINE APPLICATIF EN COURS :')
      ..writeln('- id : ${domain.id}')
      ..writeln('- code : ${domain.domainCode}')
      ..writeln('- nom : ${domain.name}')
      ..writeln(
        '- description : ${domain.description.isEmpty ? '(aucune)' : domain.description}',
      )
      ..writeln()
      ..writeln('APPLICATIF CIBLE :')
      ..writeln('- id : ${service.id}')
      ..writeln('- serviceCode : ${service.serviceCode}')
      ..writeln('- nom : ${service.name}')
      ..writeln('- catégorie : ${service.kind.label} (${service.kind.name})')
      ..writeln(
        '- fournisseur / éditeur : ${service.vendor.isEmpty ? '(interne)' : service.vendor}',
      )
      ..writeln(
        '- stack technique : ${stack == null ? '(aucune)' : '${stack.name} (${stack.code})'}',
      )
      ..writeln(
        '- description : ${service.description.isEmpty ? '(aucune)' : service.description}',
      );

    buf
      ..writeln()
      ..writeln(
        'AUTRES APPLICATIFS DU MÊME DOMAINE APPLICATIF (UTILISABLES DANS linkedSystemIds) :',
      );
    if (siblingSystems.isEmpty) {
      buf.writeln(
        '(aucun autre applicatif déclaré dans ce domaine applicatif — laisse linkedSystemIds vide [])',
      );
    } else {
      for (final other in siblingSystems) {
        buf.writeln(
          '- id: "${other.id}" | serviceCode: "${other.serviceCode}" | nom: "${other.name}" '
          '[${other.kind.shortLabel}]'
          '${other.description.isEmpty ? '' : ' — ${other.description}'}',
        );
      }
    }

    final allEntries = contracts.groups.expand((g) => g.children).toList();
    if (allEntries.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('MODÈLES & CONTRATS DU DOMAINE APPLICATIF :');
      for (final entry in allEntries.take(25)) {
        final obj = contracts.objectFor(entry);
        buf.writeln(
          '- [${entry.type}] ${obj.technicalName}'
          '${obj.description.isEmpty ? '' : ' — ${obj.description}'}',
        );
      }
    }

    buf.writeln();
    if (activeProject == null) {
      buf.writeln(
        'PROJET SPEC ACTIF : (aucun projet Spec ouvert — appuie-toi sur le domaine, le système et les contrats).',
      );
    } else {
      buf.writeln(
        'ARTEFACTS DU PROJET SPEC ACTIF « ${activeProject.name} » (${activeProject.id}) :',
      );
      if (activeProject.vision.ideaSummary.isNotEmpty) {
        buf.writeln('- Vision : ${activeProject.vision.ideaSummary}');
      }
      if (activeProject.vision.personas.isNotEmpty) {
        buf.writeln(
          '- Acteurs / Personas : '
          '${activeProject.vision.personas.map((p) => '${p.name}${p.role.isEmpty ? '' : ' (${p.role})'}').join(', ')}',
        );
      }
      if (activeProject.cahierDesCharges.modules.isNotEmpty) {
        buf.writeln(
          '- Modules du cahier d’exigence : '
          '${activeProject.cahierDesCharges.modules.map((m) => m.name).join(', ')}',
        );
      }
      if (activeProject.uxSpec.screens.isNotEmpty) {
        buf.writeln(
          '- Écrans UX (${activeProject.uxSpec.screens.length}) : '
          '${activeProject.uxSpec.screens.take(15).map((s) => s.name).join(', ')}',
        );
      }
      if (activeProject.businessRules.isNotEmpty) {
        buf.writeln(
          '- Règles métier (${activeProject.businessRules.length}) : '
          '${activeProject.businessRules.take(10).map((r) => '${r.code}: ${r.title}').join(' ; ')}',
        );
      }
    }

    final linksCatalog = CapabilityLinksResolver.build(
      catalog: catalog,
      domain: domain,
      service: service,
      activeProject: activeProject,
      workspaceProjects: workspaceProjects,
    );

    buf
      ..writeln()
      ..writeln(
        'USE CASES DESIGN DU DOMAINE APPLICATIF (UTILISABLES DANS linkedUseCaseIds) :',
      );
    if (linksCatalog.useCases.isEmpty) {
      buf.writeln(
        '(aucun Use Case Design déclaré sur ce domaine — laisse linkedUseCaseIds vide [])',
      );
    } else {
      for (final opt in linksCatalog.useCases.take(60)) {
        final uc = opt.useCase;
        final svcTag = opt.serviceName.isEmpty
            ? 'partagé'
            : opt.serviceName;
        buf.writeln(
          '- id: "${uc.id}" | code: "${uc.code}" | nom: "${uc.name}" '
          '[${uc.cqrsType.label}, $svcTag]'
          '${uc.title.trim().isEmpty ? '' : ' — ${uc.title.trim()}'}',
        );
      }
      if (linksCatalog.useCases.length > 60) {
        buf.writeln(
          '… (+${linksCatalog.useCases.length - 60} autre(s) Use Case(s))',
        );
      }
    }

    buf
      ..writeln()
      ..writeln(
        'RÈGLES DE GESTION (RG) DISPONIBLES (UTILISABLES DANS linkedBusinessRuleIds — '
        'à rattacher sur les sous-fonctions L2 de préférence, ou L1 si pas de L2) :',
      );
    if (linksCatalog.businessRules.isEmpty) {
      buf.writeln(
        '(aucune règle de gestion trouvée — laisse linkedBusinessRuleIds vide [])',
      );
    } else {
      for (final opt in linksCatalog.businessRules.take(80)) {
        final r = opt.rule;
        final statusTag = opt.isPromoted ? 'Promue' : 'Non promue';
        final origin = opt.hasSpecOrigin
            ? 'Spec: ${opt.specOriginLabel}'
            : (opt.promotedLocations.isNotEmpty
                  ? 'Design: ${opt.promotedLocations.first.label}'
                  : 'Design');
        buf.writeln(
          '- id: "${r.id}" | code: "${r.code}" | [$statusTag | $origin] ${r.title}'
          '${r.description.trim().isEmpty ? '' : ' — ${r.description.trim()}'}',
        );
      }
      if (linksCatalog.businessRules.length > 80) {
        buf.writeln(
          '… (+${linksCatalog.businessRules.length - 80} autre(s) RG)',
        );
      }
    }

    final currentSnapshot = const JsonEncoder.withIndent('  ').convert({
      'capabilities': [for (final c in service.capabilities) c.toJson()],
    });
    buf
      ..writeln()
      ..writeln('CAPABILITIES ACTUELLES DU SYSTÈME « ${service.name} » (JSON) :')
      ..writeln(currentSnapshot);
  }

  /// Parse une réponse JSON de découverte IA en [CapabilityDiscoveryResult]
  /// sans modifier le catalogue.
  static CapabilityDiscoveryResult parseDiscoveryResponse(
    String rawText, {
    required DomainCatalog catalog,
    required String domainId,
    required String serviceId,
    String? parentCapabilityId,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
  }) {
    final domain = catalog.domains.where((d) => d.id == domainId).firstOrNull;
    final service = catalog.microservices
        .where((s) => s.id == serviceId && s.domainId == domainId)
        .firstOrNull;
    if (domain == null || service == null) {
      throw FormatException('Système introuvable dans le domaine : $serviceId');
    }
    final siblingSystems = catalog.microservices
        .where((s) => s.domainId == domainId && s.id != service.id)
        .toList();
    final linksCatalog = CapabilityLinksResolver.build(
      catalog: catalog,
      domain: domain,
      service: service,
      activeProject: activeProject,
      workspaceProjects: workspaceProjects,
    );

    final decoded = _decodeJsonObject(rawText);
    final message = (decoded['message']?.toString() ?? '').trim();

    final parentCap = parentCapabilityId == null
        ? null
        : service.capabilities
              .where((c) => c.id == parentCapabilityId)
              .firstOrNull;

    final rawProposals =
        decoded['proposals'] ??
        decoded['capabilities'] ??
        (decoded['specPatch'] is Map
            ? (decoded['specPatch'] as Map)['capabilities']
            : null);

    final proposals = <CapabilityProposal>[];
    final usedCapCodes = <String>{};

    if (rawProposals is List) {
      for (final rawItem in rawProposals) {
        if (rawItem is! Map) continue;
        final map = Map<String, Object?>.from(rawItem);
        final parsed = _parseSingleCapabilityProposal(
          map,
          existingCapabilities: service.capabilities,
          siblingSystems: siblingSystems,
          linksCatalog: linksCatalog,
          forcedParent: parentCap,
          usedCapCodes: usedCapCodes,
        );
        if (parsed != null) {
          proposals.add(parsed);
        }
      }
    } else if (parentCap != null && decoded['subCapabilities'] is List) {
      // Tolérance si l'IA a renvoyé directement `subCapabilities` à la racine.
      final synthetic = _parseSingleCapabilityProposal(
        <String, Object?>{
          'id': parentCap.id,
          'code': parentCap.code,
          'name': parentCap.name,
          'description': parentCap.description,
          'strategicType': parentCap.strategicType.name,
          'maturity': parentCap.maturity.name,
          'owner': parentCap.owner,
          'linkedSystemIds': parentCap.linkedSystemIds,
          'linkedBusinessRuleIds': parentCap.linkedBusinessRuleIds,
          'linkedUseCaseIds': parentCap.linkedUseCaseIds,
          'subCapabilities': decoded['subCapabilities'],
        },
        existingCapabilities: service.capabilities,
        siblingSystems: siblingSystems,
        linksCatalog: linksCatalog,
        forcedParent: parentCap,
        usedCapCodes: usedCapCodes,
      );
      if (synthetic != null) {
        proposals.add(synthetic);
      }
    }

    return CapabilityDiscoveryResult(
      message: message.isEmpty
          ? 'Analyse terminée : ${proposals.length} proposition(s) générée(s).'
          : message,
      proposals: proposals,
      parentCapabilityId: parentCap?.id,
    );
  }

  static CapabilityProposal? _parseSingleCapabilityProposal(
    Map<String, Object?> map, {
    required List<SystemCapability> existingCapabilities,
    required List<Microservice> siblingSystems,
    required CapabilityLinksCatalog linksCatalog,
    required SystemCapability? forcedParent,
    required Set<String> usedCapCodes,
  }) {
    final rawId = (map['id']?.toString() ?? '').trim();
    final rawCode = (map['code']?.toString() ?? '').trim();
    final rawName = (map['name']?.toString() ?? '').trim();
    final rationale = (map['rationale'] ?? map['reason'] ?? '').toString().trim();

    final existing =
        forcedParent ??
        existingCapabilities.where((c) {
          if (rawId.isNotEmpty && c.id == rawId) return true;
          if (rawCode.isNotEmpty &&
              c.code.toLowerCase() == rawCode.toLowerCase()) {
            return true;
          }
          if (rawCode.isEmpty &&
              rawName.isNotEmpty &&
              c.name.toLowerCase() == rawName.toLowerCase()) {
            return true;
          }
          return false;
        }).firstOrNull;

    final effectiveName = forcedParent != null
        ? forcedParent.name
        : (rawName.isNotEmpty
              ? rawName
              : (existing?.name ?? _humanizeCode(rawCode)));
    if (effectiveName.trim().length < 2) return null;

    var normalizedCode = forcedParent != null
        ? forcedParent.code
        : (rawCode.isNotEmpty
              ? SystemsServicesAiAgent.normalizeKebabCode(rawCode)
              : (existing?.code ??
                    SystemsServicesAiAgent.normalizeKebabCode(effectiveName)));
    if (forcedParent == null && !usedCapCodes.add(normalizedCode)) {
      normalizedCode = _nextUniqueSlug(normalizedCode, usedCapCodes);
      usedCapCodes.add(normalizedCode);
    }

    final strategicType = forcedParent != null
        ? forcedParent.strategicType
        : (map.containsKey('strategicType')
              ? _safeParseStrategicType(
                  map['strategicType'],
                  existing?.strategicType ?? CapabilityStrategicType.core,
                )
              : (existing?.strategicType ?? CapabilityStrategicType.core));

    final maturity = forcedParent != null
        ? forcedParent.maturity
        : (map.containsKey('maturity')
              ? _safeParseMaturity(
                  map['maturity'],
                  existing?.maturity ?? CapabilityMaturity.target,
                )
              : (existing?.maturity ?? CapabilityMaturity.target));

    final description = forcedParent != null
        ? forcedParent.description
        : (map.containsKey('description')
              ? (map['description']?.toString() ?? '').trim()
              : (existing?.description ?? ''));

    final owner = forcedParent != null
        ? forcedParent.owner
        : (map.containsKey('owner')
              ? (map['owner']?.toString() ?? '').trim()
              : (existing?.owner ?? ''));

    final linkedIds = forcedParent != null
        ? forcedParent.linkedSystemIds
        : (map.containsKey('linkedSystemIds') ||
                  map.containsKey('linkedSystems')
              ? _resolveLinkedSystemIds(
                  map['linkedSystemIds'] ?? map['linkedSystems'],
                  siblingSystems,
                )
              : (existing?.linkedSystemIds ?? const <String>[]));

    final linkedRuleIds = forcedParent != null
        ? forcedParent.linkedBusinessRuleIds
        : (_hasBusinessRuleLinksKey(map)
              ? linksCatalog.resolveBusinessRuleIds(_extractBusinessRuleLinks(map))
              : (existing?.linkedBusinessRuleIds ?? const <String>[]));

    final linkedUseCaseIds = forcedParent != null
        ? forcedParent.linkedUseCaseIds
        : (_hasUseCaseLinksKey(map)
              ? linksCatalog.resolveUseCaseIds(_extractUseCaseLinks(map))
              : (existing?.linkedUseCaseIds ?? const <String>[]));

    final isActive = forcedParent != null
        ? forcedParent.isActive
        : (map['isActive'] is bool
              ? map['isActive'] as bool
              : (existing?.isActive ?? true));

    final existingSubs = existing?.subCapabilities ?? const <SystemSubCapability>[];
    final subProposals = <SubCapabilityProposal>[];
    final usedSubCodes = <String>{};
    final rawSubs = map['subCapabilities'];
    if (rawSubs is List) {
      for (final rawSub in rawSubs) {
        if (rawSub is! Map) continue;
        final subMap = Map<String, Object?>.from(rawSub);
        final subProposal = _parseSingleSubCapabilityProposal(
          subMap,
          existingSubs: existingSubs,
          siblingSystems: siblingSystems,
          linksCatalog: linksCatalog,
          usedSubCodes: usedSubCodes,
          defaultStrategicType: strategicType,
          defaultMaturity: maturity,
          defaultOwner: owner,
        );
        if (subProposal != null) {
          subProposals.add(subProposal);
        }
      }
    }

    final capability = SystemCapability(
      id: existing?.id ?? 'cap_${shortid.generate()}',
      code: normalizedCode,
      name: effectiveName.trim(),
      description: description,
      strategicType: strategicType,
      maturity: maturity,
      owner: owner,
      linkedSystemIds: linkedIds,
      linkedBusinessRuleIds: linkedRuleIds,
      linkedUseCaseIds: linkedUseCaseIds,
      subCapabilities: [for (final sp in subProposals) sp.subCapability],
      isActive: isActive,
    );
    capability.validate();

    return CapabilityProposal(
      capability: capability,
      action: existing != null
          ? CapabilityProposalAction.update
          : CapabilityProposalAction.create,
      rationale: rationale,
      subCapabilityProposals: subProposals,
    );
  }

  static SubCapabilityProposal? _parseSingleSubCapabilityProposal(
    Map<String, Object?> map, {
    required List<SystemSubCapability> existingSubs,
    required List<Microservice> siblingSystems,
    required CapabilityLinksCatalog linksCatalog,
    required Set<String> usedSubCodes,
    required CapabilityStrategicType defaultStrategicType,
    required CapabilityMaturity defaultMaturity,
    required String defaultOwner,
  }) {
    final rawId = (map['id']?.toString() ?? '').trim();
    final rawCode = (map['code']?.toString() ?? '').trim();
    final rawName = (map['name']?.toString() ?? '').trim();
    final rationale = (map['rationale'] ?? map['reason'] ?? '').toString().trim();

    final existing = existingSubs.where((s) {
      if (rawId.isNotEmpty && s.id == rawId) return true;
      if (rawCode.isNotEmpty &&
          s.code.toLowerCase() == rawCode.toLowerCase()) {
        return true;
      }
      if (rawCode.isEmpty &&
          rawName.isNotEmpty &&
          s.name.toLowerCase() == rawName.toLowerCase()) {
        return true;
      }
      return false;
    }).firstOrNull;

    final effectiveName = rawName.isNotEmpty
        ? rawName
        : (existing?.name ?? _humanizeCode(rawCode));
    if (effectiveName.trim().length < 2) return null;

    var normalizedCode = rawCode.isNotEmpty
        ? SystemsServicesAiAgent.normalizeKebabCode(rawCode)
        : (existing?.code ??
              SystemsServicesAiAgent.normalizeKebabCode(effectiveName));
    if (!usedSubCodes.add(normalizedCode)) {
      normalizedCode = _nextUniqueSlug(normalizedCode, usedSubCodes);
      usedSubCodes.add(normalizedCode);
    }

    final strategicType = map.containsKey('strategicType')
        ? _safeParseStrategicType(
            map['strategicType'],
            existing?.strategicType ?? defaultStrategicType,
          )
        : (existing?.strategicType ?? defaultStrategicType);

    final maturity = map.containsKey('maturity')
        ? _safeParseMaturity(
            map['maturity'],
            existing?.maturity ?? defaultMaturity,
          )
        : (existing?.maturity ?? defaultMaturity);

    final description = map.containsKey('description')
        ? (map['description']?.toString() ?? '').trim()
        : (existing?.description ?? '');

    final owner = map.containsKey('owner')
        ? (map['owner']?.toString() ?? '').trim()
        : (existing?.owner ?? defaultOwner);

    final linkedIds =
        map.containsKey('linkedSystemIds') || map.containsKey('linkedSystems')
        ? _resolveLinkedSystemIds(
            map['linkedSystemIds'] ?? map['linkedSystems'],
            siblingSystems,
          )
        : (existing?.linkedSystemIds ?? const <String>[]);

    final linkedRuleIds = _hasBusinessRuleLinksKey(map)
        ? linksCatalog.resolveBusinessRuleIds(_extractBusinessRuleLinks(map))
        : (existing?.linkedBusinessRuleIds ?? const <String>[]);

    final linkedUseCaseIds = _hasUseCaseLinksKey(map)
        ? linksCatalog.resolveUseCaseIds(_extractUseCaseLinks(map))
        : (existing?.linkedUseCaseIds ?? const <String>[]);

    final isActive = map['isActive'] is bool
        ? map['isActive'] as bool
        : (existing?.isActive ?? true);

    final sub = SystemSubCapability(
      id: existing?.id ?? 'subcap_${shortid.generate()}',
      code: normalizedCode,
      name: effectiveName.trim(),
      description: description,
      strategicType: strategicType,
      maturity: maturity,
      owner: owner,
      linkedSystemIds: linkedIds,
      linkedBusinessRuleIds: linkedRuleIds,
      linkedUseCaseIds: linkedUseCaseIds,
      isActive: isActive,
    );
    sub.validate();

    return SubCapabilityProposal(
      subCapability: sub,
      action: existing != null
          ? CapabilityProposalAction.update
          : CapabilityProposalAction.create,
      rationale: rationale,
    );
  }

  /// Applique les [selectedProposals] validées par l'utilisateur sur [serviceId].
  static SystemCapabilitiesPatchResult applyProposals(
    DomainCatalog catalog, {
    required String domainId,
    required String serviceId,
    required List<CapabilityProposal> selectedProposals,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    String actorUsername = 'ai-assistant',
    DateTime? now,
  }) {
    final patchCapabilities = <Map<String, Object?>>[
      for (final proposal in selectedProposals)
        <String, Object?>{
          'id': proposal.capability.id,
          'code': proposal.capability.code,
          'name': proposal.capability.name,
          'description': proposal.capability.description,
          'strategicType': proposal.capability.strategicType.name,
          'maturity': proposal.capability.maturity.name,
          'owner': proposal.capability.owner,
          'linkedSystemIds': proposal.capability.linkedSystemIds,
          'linkedBusinessRuleIds': proposal.capability.linkedBusinessRuleIds,
          'linkedUseCaseIds': proposal.capability.linkedUseCaseIds,
          'isActive': proposal.capability.isActive,
          'subCapabilities': <Map<String, Object?>>[
            for (final subProposal in proposal.subCapabilityProposals)
              subProposal.subCapability.toJson(),
          ],
        },
    ];
    return applyPatch(
      catalog,
      domainId: domainId,
      serviceId: serviceId,
      patch: <String, Object?>{'capabilities': patchCapabilities},
      activeProject: activeProject,
      workspaceProjects: workspaceProjects,
      trustResolvedLinkIds: true,
      actorUsername: actorUsername,
      now: now,
    );
  }

  /// Applique un `specPatch` sur les capabilities du système [serviceId].
  static SystemCapabilitiesPatchResult applyPatch(
    DomainCatalog catalog, {
    required String domainId,
    required String serviceId,
    required Map<String, Object?> patch,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    bool trustResolvedLinkIds = false,
    String actorUsername = 'ai-assistant',
    DateTime? now,
  }) {
    final domain = catalog.domains.where((d) => d.id == domainId).firstOrNull;
    if (domain == null) {
      throw FormatException('Domaine introuvable : $domainId');
    }
    final serviceIndex = catalog.microservices.indexWhere(
      (s) => s.id == serviceId && s.domainId == domainId,
    );
    if (serviceIndex < 0) {
      throw FormatException('Système introuvable dans le domaine : $serviceId');
    }

    final service = catalog.microservices[serviceIndex];
    final siblingSystems = catalog.microservices
        .where((s) => s.domainId == domainId && s.id != service.id)
        .toList();
    final linksCatalog = CapabilityLinksResolver.build(
      catalog: catalog,
      domain: domain,
      service: service,
      activeProject: activeProject,
      workspaceProjects: workspaceProjects,
    );
    final working = List<SystemCapability>.from(service.capabilities);

    var addedCaps = 0;
    var updatedCaps = 0;
    var removedCaps = 0;
    var addedSubs = 0;
    var updatedSubs = 0;
    var removedSubs = 0;

    // 1. Suppression de capabilities
    final rawRemoveCaps = patch['removeCapabilities'];
    if (rawRemoveCaps is List) {
      for (final rawKey in rawRemoveCaps) {
        final key = (rawKey?.toString() ?? '').trim();
        if (key.isEmpty) continue;
        final keyLower = key.toLowerCase();
        final idx = working.indexWhere(
          (c) =>
              c.id == key ||
              c.code.toLowerCase() == keyLower ||
              c.name.toLowerCase() == keyLower,
        );
        if (idx >= 0) {
          working.removeAt(idx);
          removedCaps++;
        }
      }
    }

    // 2. Suppression ciblée de sous-capabilities
    final rawRemoveSubs = patch['removeSubCapabilities'];
    if (rawRemoveSubs is List) {
      for (final rawItem in rawRemoveSubs) {
        if (rawItem is! Map) continue;
        final parentKey =
            (rawItem['capability'] ?? rawItem['capabilityId'] ?? rawItem['parent'])
                ?.toString()
                .trim() ??
            '';
        final subKey =
            (rawItem['subCapability'] ?? rawItem['subCapabilityId'] ?? rawItem['code'])
                ?.toString()
                .trim() ??
            '';
        if (parentKey.isEmpty || subKey.isEmpty) continue;
        final parentLower = parentKey.toLowerCase();
        final subLower = subKey.toLowerCase();
        final parentIdx = working.indexWhere(
          (c) =>
              c.id == parentKey ||
              c.code.toLowerCase() == parentLower ||
              c.name.toLowerCase() == parentLower,
        );
        if (parentIdx < 0) continue;
        final parent = working[parentIdx];
        final remaining = parent.subCapabilities.where((sub) {
          final matches =
              sub.id == subKey ||
              sub.code.toLowerCase() == subLower ||
              sub.name.toLowerCase() == subLower;
          if (matches) removedSubs++;
          return !matches;
        }).toList();
        if (remaining.length != parent.subCapabilities.length) {
          working[parentIdx] = parent.copyWith(subCapabilities: remaining);
        }
      }
    }

    // 3. Upsert capabilities + fusion des sous-capabilities
    final rawCaps = patch['capabilities'] ?? patch['upsertCapabilities'];
    if (rawCaps is List) {
      for (final rawItem in rawCaps) {
        if (rawItem is! Map) continue;
        final map = Map<String, Object?>.from(rawItem);
        final rawId = (map['id']?.toString() ?? '').trim();
        final rawCode = (map['code']?.toString() ?? '').trim();
        final rawName = (map['name']?.toString() ?? '').trim();

        final existingIdx = working.indexWhere((c) {
          if (rawId.isNotEmpty && c.id == rawId) return true;
          if (rawCode.isNotEmpty &&
              c.code.toLowerCase() == rawCode.toLowerCase()) {
            return true;
          }
          if (rawCode.isEmpty &&
              rawName.isNotEmpty &&
              c.name.toLowerCase() == rawName.toLowerCase()) {
            return true;
          }
          return false;
        });
        final existing = existingIdx >= 0 ? working[existingIdx] : null;

        final effectiveName = rawName.isNotEmpty
            ? rawName
            : (existing?.name ?? _humanizeCode(rawCode));
        if (effectiveName.trim().length < 2) {
          throw const FormatException(
            'Chaque capability doit posséder un nom d’au moins 2 caractères.',
          );
        }

        final existingCodes = working
            .where((c) => c.id != existing?.id)
            .map((c) => c.code.toLowerCase())
            .toSet();
        var normalizedCode = rawCode.isNotEmpty
            ? SystemsServicesAiAgent.normalizeKebabCode(rawCode)
            : (existing?.code ??
                  SystemsServicesAiAgent.normalizeKebabCode(effectiveName));
        if (existingCodes.contains(normalizedCode.toLowerCase())) {
          normalizedCode = _nextUniqueSlug(normalizedCode, existingCodes);
        }

        final strategicType = map.containsKey('strategicType')
            ? _safeParseStrategicType(
                map['strategicType'],
                existing?.strategicType ?? CapabilityStrategicType.core,
              )
            : (existing?.strategicType ?? CapabilityStrategicType.core);

        final maturity = map.containsKey('maturity')
            ? _safeParseMaturity(
                map['maturity'],
                existing?.maturity ?? CapabilityMaturity.target,
              )
            : (existing?.maturity ?? CapabilityMaturity.target);

        final description = map.containsKey('description')
            ? (map['description']?.toString() ?? '').trim()
            : (existing?.description ?? '');

        final owner = map.containsKey('owner')
            ? (map['owner']?.toString() ?? '').trim()
            : (existing?.owner ?? '');

        final linkedIds =
            map.containsKey('linkedSystemIds') ||
                map.containsKey('linkedSystems')
            ? _resolveLinkedSystemIds(
                map['linkedSystemIds'] ?? map['linkedSystems'],
                siblingSystems,
              )
            : (existing?.linkedSystemIds ?? const <String>[]);

        final linkedRuleIds = _hasBusinessRuleLinksKey(map)
            ? _resolvePatchBusinessRuleIds(
                _extractBusinessRuleLinks(map),
                linksCatalog,
                trustResolved: trustResolvedLinkIds,
              )
            : (existing?.linkedBusinessRuleIds ?? const <String>[]);

        final linkedUseCaseIds = _hasUseCaseLinksKey(map)
            ? _resolvePatchUseCaseIds(
                _extractUseCaseLinks(map),
                linksCatalog,
                trustResolved: trustResolvedLinkIds,
              )
            : (existing?.linkedUseCaseIds ?? const <String>[]);

        final isActive = map['isActive'] is bool
            ? map['isActive'] as bool
            : (existing?.isActive ?? true);

        // Fusion des sous-capabilities
        final mergedSubs = List<SystemSubCapability>.from(
          existing?.subCapabilities ?? const <SystemSubCapability>[],
        );
        final rawSubs = map['subCapabilities'];
        if (rawSubs is List) {
          for (final rawSub in rawSubs) {
            if (rawSub is! Map) continue;
            final subMap = Map<String, Object?>.from(rawSub);
            final subId = (subMap['id']?.toString() ?? '').trim();
            final subCode = (subMap['code']?.toString() ?? '').trim();
            final subName = (subMap['name']?.toString() ?? '').trim();

            final subIdx = mergedSubs.indexWhere((s) {
              if (subId.isNotEmpty && s.id == subId) return true;
              if (subCode.isNotEmpty &&
                  s.code.toLowerCase() == subCode.toLowerCase()) {
                return true;
              }
              if (subCode.isEmpty &&
                  subName.isNotEmpty &&
                  s.name.toLowerCase() == subName.toLowerCase()) {
                return true;
              }
              return false;
            });
            final existingSub = subIdx >= 0 ? mergedSubs[subIdx] : null;
            final effSubName = subName.isNotEmpty
                ? subName
                : (existingSub?.name ?? _humanizeCode(subCode));
            if (effSubName.trim().length < 2) {
              throw const FormatException(
                'Chaque sous-capability doit posséder un nom d’au moins 2 caractères.',
              );
            }

            final takenSubCodes = mergedSubs
                .where((s) => s.id != existingSub?.id)
                .map((s) => s.code.toLowerCase())
                .toSet();
            var normSubCode = subCode.isNotEmpty
                ? SystemsServicesAiAgent.normalizeKebabCode(subCode)
                : (existingSub?.code ??
                      SystemsServicesAiAgent.normalizeKebabCode(effSubName));
            if (takenSubCodes.contains(normSubCode.toLowerCase())) {
              normSubCode = _nextUniqueSlug(normSubCode, takenSubCodes);
            }

            final subCandidate = SystemSubCapability(
              id: existingSub?.id ?? 'subcap_${shortid.generate()}',
              code: normSubCode,
              name: effSubName.trim(),
              description: subMap.containsKey('description')
                  ? (subMap['description']?.toString() ?? '').trim()
                  : (existingSub?.description ?? ''),
              strategicType: subMap.containsKey('strategicType')
                  ? _safeParseStrategicType(
                      subMap['strategicType'],
                      existingSub?.strategicType ?? strategicType,
                    )
                  : (existingSub?.strategicType ?? strategicType),
              maturity: subMap.containsKey('maturity')
                  ? _safeParseMaturity(
                      subMap['maturity'],
                      existingSub?.maturity ?? maturity,
                    )
                  : (existingSub?.maturity ?? maturity),
              owner: subMap.containsKey('owner')
                  ? (subMap['owner']?.toString() ?? '').trim()
                  : (existingSub?.owner ?? owner),
              linkedSystemIds:
                  subMap.containsKey('linkedSystemIds') ||
                      subMap.containsKey('linkedSystems')
                  ? _resolveLinkedSystemIds(
                      subMap['linkedSystemIds'] ?? subMap['linkedSystems'],
                      siblingSystems,
                    )
                  : (existingSub?.linkedSystemIds ?? const <String>[]),
              linkedBusinessRuleIds: _hasBusinessRuleLinksKey(subMap)
                  ? _resolvePatchBusinessRuleIds(
                      _extractBusinessRuleLinks(subMap),
                      linksCatalog,
                      trustResolved: trustResolvedLinkIds,
                    )
                  : (existingSub?.linkedBusinessRuleIds ?? const <String>[]),
              linkedUseCaseIds: _hasUseCaseLinksKey(subMap)
                  ? _resolvePatchUseCaseIds(
                      _extractUseCaseLinks(subMap),
                      linksCatalog,
                      trustResolved: trustResolvedLinkIds,
                    )
                  : (existingSub?.linkedUseCaseIds ?? const <String>[]),
              isActive: subMap['isActive'] is bool
                  ? subMap['isActive'] as bool
                  : (existingSub?.isActive ?? true),
            );
            subCandidate.validate();

            if (existingSub != null) {
              if (subCandidate != existingSub) {
                mergedSubs[subIdx] = subCandidate;
                updatedSubs++;
              }
            } else {
              mergedSubs.add(subCandidate);
              addedSubs++;
            }
          }
        }

        final candidate = SystemCapability(
          id: existing?.id ?? 'cap_${shortid.generate()}',
          code: normalizedCode,
          name: effectiveName.trim(),
          description: description,
          strategicType: strategicType,
          maturity: maturity,
          owner: owner,
          linkedSystemIds: linkedIds,
          linkedBusinessRuleIds: linkedRuleIds,
          linkedUseCaseIds: linkedUseCaseIds,
          subCapabilities: mergedSubs,
          isActive: isActive,
        );
        candidate.validate();

        if (existing != null) {
          final capMetadataChanged =
              existing.code != candidate.code ||
              existing.name != candidate.name ||
              existing.description != candidate.description ||
              existing.strategicType != candidate.strategicType ||
              existing.maturity != candidate.maturity ||
              existing.owner != candidate.owner ||
              existing.isActive != candidate.isActive ||
              existing.linkedSystemIds.length !=
                  candidate.linkedSystemIds.length ||
              !existing.linkedSystemIds.every(
                candidate.linkedSystemIds.contains,
              ) ||
              existing.linkedBusinessRuleIds.length !=
                  candidate.linkedBusinessRuleIds.length ||
              !existing.linkedBusinessRuleIds.every(
                candidate.linkedBusinessRuleIds.contains,
              ) ||
              existing.linkedUseCaseIds.length !=
                  candidate.linkedUseCaseIds.length ||
              !existing.linkedUseCaseIds.every(
                candidate.linkedUseCaseIds.contains,
              );
          if (candidate != existing) {
            working[existingIdx] = candidate;
            if (capMetadataChanged) updatedCaps++;
          }
        } else {
          working.add(candidate);
          addedCaps++;
        }
      }
    }

    final hasChanges =
        addedCaps > 0 ||
        updatedCaps > 0 ||
        removedCaps > 0 ||
        addedSubs > 0 ||
        updatedSubs > 0 ||
        removedSubs > 0;
    if (!hasChanges) {
      return SystemCapabilitiesPatchResult(
        catalog: catalog,
        summary: '',
        addedCapabilities: 0,
        updatedCapabilities: 0,
        removedCapabilities: 0,
        addedSubCapabilities: 0,
        updatedSubCapabilities: 0,
        removedSubCapabilities: 0,
      );
    }

    final timestamp = (now ?? DateTime.now()).toUtc();
    final parts = <String>[
      if (addedCaps > 0) '+$addedCaps cap.',
      if (updatedCaps > 0) '$updatedCaps cap. maj',
      if (removedCaps > 0) '-$removedCaps cap.',
      if (addedSubs > 0) '+$addedSubs sous-cap.',
      if (updatedSubs > 0) '$updatedSubs sous-cap. maj',
      if (removedSubs > 0) '-$removedSubs sous-cap.',
    ];
    final summary = '${service.name} (${parts.join(', ')})';
    final auditAction =
        (addedCaps > 0 || addedSubs > 0) &&
            updatedCaps == 0 &&
            updatedSubs == 0 &&
            removedCaps == 0 &&
            removedSubs == 0
        ? DomainAuditAction.create
        : ((removedCaps > 0 || removedSubs > 0) &&
                  addedCaps == 0 &&
                  addedSubs == 0 &&
                  updatedCaps == 0 &&
                  updatedSubs == 0
              ? DomainAuditAction.delete
              : DomainAuditAction.update);

    final auditEntry = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: timestamp,
      actorUsername: actorUsername,
      domainId: domainId,
      actionType: auditAction,
      details: 'Capabilities IA (${service.serviceCode}) : ${parts.join(', ')}.',
    );

    final updatedService = service.copyWith(capabilities: working);
    final nextServices = [
      for (var i = 0; i < catalog.microservices.length; i++)
        if (i == serviceIndex) updatedService else catalog.microservices[i],
    ];
    final nextCatalog = catalog.copyWith(
      microservices: nextServices,
      auditLog: <AuditLogEntry>[...catalog.auditLog, auditEntry],
      updatedAt: timestamp,
    );
    nextCatalog.validate();

    return SystemCapabilitiesPatchResult(
      catalog: nextCatalog,
      summary: summary,
      addedCapabilities: addedCaps,
      updatedCapabilities: updatedCaps,
      removedCapabilities: removedCaps,
      addedSubCapabilities: addedSubs,
      updatedSubCapabilities: updatedSubs,
      removedSubCapabilities: removedSubs,
    );
  }

  static bool _hasBusinessRuleLinksKey(Map<String, Object?> map) =>
      map.containsKey('linkedBusinessRuleIds') ||
      map.containsKey('linkedBusinessRules') ||
      map.containsKey('businessRuleIds');

  static Object? _extractBusinessRuleLinks(Map<String, Object?> map) =>
      map['linkedBusinessRuleIds'] ??
      map['linkedBusinessRules'] ??
      map['businessRuleIds'];

  static bool _hasUseCaseLinksKey(Map<String, Object?> map) =>
      map.containsKey('linkedUseCaseIds') ||
      map.containsKey('linkedUseCases') ||
      map.containsKey('useCaseIds');

  static Object? _extractUseCaseLinks(Map<String, Object?> map) =>
      map['linkedUseCaseIds'] ?? map['linkedUseCases'] ?? map['useCaseIds'];

  static List<String> _resolvePatchBusinessRuleIds(
    Object? raw,
    CapabilityLinksCatalog linksCatalog, {
    required bool trustResolved,
  }) {
    if (raw is! List) return const <String>[];
    final resolved = linksCatalog.resolveBusinessRuleIds(raw);
    if (!trustResolved) return resolved;
    final out = <String>[...resolved];
    final seen = out.toSet();
    for (final item in raw) {
      final token = (item?.toString() ?? '').trim();
      if (token.isNotEmpty && seen.add(token)) {
        out.add(token);
      }
    }
    return out;
  }

  static List<String> _resolvePatchUseCaseIds(
    Object? raw,
    CapabilityLinksCatalog linksCatalog, {
    required bool trustResolved,
  }) {
    if (raw is! List) return const <String>[];
    final resolved = linksCatalog.resolveUseCaseIds(raw);
    if (!trustResolved) return resolved;
    final out = <String>[...resolved];
    final seen = out.toSet();
    for (final item in raw) {
      final token = (item?.toString() ?? '').trim();
      if (token.isNotEmpty && seen.add(token)) {
        out.add(token);
      }
    }
    return out;
  }

  static List<String> _resolveLinkedSystemIds(
    Object? raw,
    List<Microservice> siblingSystems,
  ) {
    if (raw is! List) return const <String>[];
    final resolved = <String>[];
    final seen = <String>{};
    for (final entry in raw) {
      final token = (entry?.toString() ?? '').trim();
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      final match = siblingSystems.where((s) {
        return s.id == token ||
            s.serviceCode.toLowerCase() == lower ||
            s.name.toLowerCase() == lower;
      }).firstOrNull;
      if (match != null && seen.add(match.id)) {
        resolved.add(match.id);
      }
    }
    return resolved;
  }

  static CapabilityStrategicType _safeParseStrategicType(
    Object? raw,
    CapabilityStrategicType fallback,
  ) {
    try {
      return CapabilityStrategicType.fromJson(raw, defaultValue: fallback);
    } on FormatException {
      return fallback;
    }
  }

  static CapabilityMaturity _safeParseMaturity(
    Object? raw,
    CapabilityMaturity fallback,
  ) {
    try {
      return CapabilityMaturity.fromJson(raw);
    } on FormatException {
      return fallback;
    }
  }

  static Map<String, Object?> _decodeJsonObject(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      final firstNewline = trimmed.indexOf('\n');
      if (firstNewline >= 0) {
        trimmed = trimmed.substring(firstNewline + 1);
      }
      if (trimmed.endsWith('```')) {
        trimmed = trimmed.substring(0, trimmed.length - 3).trim();
      }
    }
    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start >= 0 && end > start) {
      trimmed = trimmed.substring(start, end + 1);
    }
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      throw const FormatException(
        'La réponse IA de découverte des capabilities doit être un objet JSON.',
      );
    }
    return Map<String, Object?>.from(decoded);
  }

  static String _nextUniqueSlug(String base, Set<String> takenLower) {
    for (var i = 2; i < 1000; i++) {
      final suffix = '-$i';
      final prefix = base.length + suffix.length > 64
          ? base
                .substring(0, 64 - suffix.length)
                .replaceAll(RegExp(r'-+$'), '')
          : base;
      final candidate = '$prefix$suffix';
      if (!takenLower.contains(candidate.toLowerCase())) return candidate;
    }
    return '${base.substring(0, base.length > 50 ? 50 : base.length)}-${shortid.generate().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}';
  }

  static String _humanizeCode(String code) {
    final parts = code
        .split(RegExp(r'[-_\s]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    return parts
        .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
        .join(' ');
  }
}
