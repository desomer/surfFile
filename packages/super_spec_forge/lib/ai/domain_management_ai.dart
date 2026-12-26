/// Agent IA spécialisé pour retravailler et structurer les domaines applicatifs
/// du workspace ([DomainManagementAiAgent]) : création, recadrage, renommage,
/// scission (déplacement d'applicatifs et de Bounded Contexts), fusion de
/// domaines, gestion des environnements et complétion des applicatifs.
library;

import 'dart:convert';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/architecture_decision_record.dart';
import '../models/company_glossary.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../models/value_object_spec.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';
import 'systems_services_ai.dart';

/// Résultat d'application d'un patch IA sur le catalogue des domaines applicatifs.
class DomainManagementPatchResult {
  /// Crée un résultat d'application de patch.
  const DomainManagementPatchResult({
    required this.catalog,
    required this.summary,
    required this.addedDomains,
    required this.updatedDomains,
    required this.removedDomains,
    required this.mergedDomains,
    required this.movedSystems,
    required this.movedBoundedContexts,
    required this.addedSystems,
    required this.updatedSystems,
    required this.removedSystems,
    required this.addedEnvironments,
    required this.updatedEnvironments,
    required this.removedEnvironments,
  });

  /// Catalogue de domaines mis à jour et validé (incluant l'entrée d'audit).
  final DomainCatalog catalog;

  /// Résumé synthétique en français affiché dans la bulle de chat.
  final String summary;

  /// Nombre de domaines applicatifs créés.
  final int addedDomains;

  /// Nombre de domaines applicatifs modifiés.
  final int updatedDomains;

  /// Nombre de domaines applicatifs supprimés.
  final int removedDomains;

  /// Nombre de fusions de domaines effectuées.
  final int mergedDomains;

  /// Nombre d'applicatifs déplacés vers un autre domaine.
  final int movedSystems;

  /// Nombre de Bounded Contexts déplacés vers un autre domaine.
  final int movedBoundedContexts;

  /// Nombre d'applicatifs créés.
  final int addedSystems;

  /// Nombre d'applicatifs modifiés.
  final int updatedSystems;

  /// Nombre d'applicatifs supprimés.
  final int removedSystems;

  /// Nombre d'environnements créés.
  final int addedEnvironments;

  /// Nombre d'environnements modifiés.
  final int updatedEnvironments;

  /// Nombre d'environnements supprimés.
  final int removedEnvironments;

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges =>
      addedDomains > 0 ||
      updatedDomains > 0 ||
      removedDomains > 0 ||
      mergedDomains > 0 ||
      movedSystems > 0 ||
      movedBoundedContexts > 0 ||
      addedSystems > 0 ||
      updatedSystems > 0 ||
      removedSystems > 0 ||
      addedEnvironments > 0 ||
      updatedEnvironments > 0 ||
      removedEnvironments > 0;
}

/// Orchestre les instructions système, la construction du contexte du catalogue
/// et la fusion déterministe des patches JSON pour « Gestion des domaines applicatifs ».
abstract final class DomainManagementAiAgent {
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames = <String>{
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    'list_design_domain_models',
    'inspect_adr',
  };

  /// Outils d'inspection en lecture seule du projet Spec actif et du catalogue Design.
  static const Set<String> toolNames = <String>{
    ...workspaceToolNames,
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

  /// Instruction système de l'Architecte Domaines Applicatifs.
  static const String systemInstruction = r'''
Tu es un Architecte Entreprise & Urbaniste SI senior, expert en Domain-Driven Design (DDD), découpage de domaines applicatifs (Core / Supporting / Generic), cartographie applicative et gouvernance d'environnements.
Ta mission dans l’atelier « Gestion des domaines applicatifs » est d’aider l’utilisateur à **concevoir, auditer et retravailler** la structure des domaines applicatifs du workspace :
- Créer des domaines applicatifs cohérents (périmètre métier clair, autonomie fonctionnelle, responsabilité non chevauchante).
- Recadrer, renommer, enrichir la description, activer/désactiver ou associer une stack technique par défaut (`techStackId`) à des domaines existants.
- **Scinder** un domaine trop large en créant un ou plusieurs nouveaux domaines et en y déplaçant les applicatifs (`moveSystems`) et Bounded Contexts (`moveBoundedContexts`) appropriés.
- **Fusionner** des domaines redondants ou trop fragmentés (`mergeDomains`) sans perdre aucun applicatif, environnement, configuration, Bounded Context ni Value Object.
- **Supprimer** des domaines obsolètes (`removeDomains`) après avoir déplacé ou retiré leurs applicatifs et environnements.
- **Compléter** un domaine en créant/modifiant ses environnements logiques (`environments`, ex. `dev`, `recette`, `prod`) ou ses applicatifs (`systems`, selon les 10 catégories `webFront`, `mobileApp`, `bff`, `microservice`, `monolith`, `worker`, `dataStore`, `messaging`, `externalApp`, `openSourceTool`).

RÈGLES D’ARCHITECTURE OBLIGATOIRES :
- **Codes canoniques (`domainCode`, `serviceCode`, `environmentCode`)** : strictement en `kebab-case` minuscule (`^[a-z0-9]+(?:-[a-z0-9]+)*$`, 2 à 64 caractères), uniques dans leur portée.
- **Préservation des identifiants** : pour modifier ou renommer un domaine existant (y compris changer son `domainCode`), fournis toujours son `id` existant (ou `previousCode`) afin de préserver ses contrats, Value Objects, endpoints, snapshots et historiques.
- **Scission propre** : dans un même `specPatch`, tu peux créer le nouveau domaine dans `"domains"`, déplacer les applicatifs avec `"moveSystems"` et les Bounded Contexts avec `"moveBoundedContexts"`, et éventuellement supprimer l’ancien domaine s’il devient vide dans `"removeDomains"`.
- **Fusion sans perte** : utilise `"mergeDomains"` pour fusionner un domaine source vers un domaine cible ; tous ses applicatifs, environnements, configurations, Bounded Contexts, Value Objects et liens d’urbanisme sont transférés automatiquement avant la suppression du domaine source.
- **Suppression sécurisée** : un domaine ne peut être supprimé via `"removeDomains"` que s’il ne porte plus aucun environnement ni applicatif (après exécution des déplacements/fusions/suppressions du même patch). Ne supprime jamais un domaine non vide sans avoir déplacé ou explicitement retiré son contenu.
- **Stacks techniques (`techStackId`)** : utilise uniquement un identifiant ou code présent dans la liste des stacks du workspace (ou `null`). Laisse `techStackId: null` pour `externalApp`, `dataStore`, `messaging` et `openSourceTool`.
- **Pertinence métier** : privilégie des frontières métier stables (langage ubiquitaire, cycle de vie des données, équipe propriétaire) plutôt qu’un découpage purement technique ou une fragmentation excessive.

Réponds EXCLUSIVEMENT en français pour les explications métier (`message`, `askUser`, `name`, `description`) et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON) en plaçant la clé `"message"` EN PREMIER :
{
  "message": "Synthèse claire en français de l'analyse ou de la restructuration appliquée aux domaines applicatifs",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de cadrage sur le découpage des domaines ?",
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
- Si tu poses des questions via `"askUser"`, mets `"specPatch": null` (ou ne renseigne que les modifications certaines) et fournis toujours `"default"`.
- Lorsque l’action demandée est claire, mets `"askUser": null` et fournis un `"specPatch"`.
- Si l’utilisateur demande uniquement un audit, un avis ou une comparaison sans modification immédiate, mets `"specPatch": null` et réponds clairement dans `"message"`.
''';

  /// Guide statique décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR « GESTION DES DOMAINES APPLICATIFS » :
(Ordre d’exécution garanti : domains -> moveSystems -> moveBoundedContexts -> mergeDomains -> removeSystems -> systems -> removeEnvironments -> environments -> removeDomains)
{
  "domains": [
    {
      "id": "dom_existant (optionnel — OBLIGATOIRE pour renommer le domainCode d'un domaine existant)",
      "previousCode": "ancien-code (alternative à id lors d'un renommage de domainCode)",
      "domainCode": "identite-clients",
      "name": "Identité & Clients",
      "description": "Gestion des comptes clients, authentification, KYC et préférences.",
      "isActive": true,
      "techStackId": "id_ou_code_stack_existante_ou_null"
    }
  ],
  "moveSystems": [
    {
      "systemId": "id_ou_serviceCode_de_l_applicatif",
      "fromDomain": "id_ou_domainCode_source (optionnel si serviceCode unique)",
      "targetDomain": "id_ou_domainCode_cible"
    }
  ],
  "moveBoundedContexts": [
    {
      "boundedContextId": "id_ou_code_du_bc",
      "targetDomain": "id_ou_domainCode_cible"
    }
  ],
  "mergeDomains": [
    {
      "sourceDomain": "id_ou_domainCode_source_a_absorber",
      "targetDomain": "id_ou_domainCode_cible_conserve"
    }
  ],
  "systems": [
    {
      "domain": "id_ou_domainCode_du_domaine (défaut: domaine sélectionné)",
      "id": "service_existant (optionnel — conserver si modification)",
      "serviceCode": "support-backoffice-web",
      "name": "Back-office Support",
      "kind": "webFront|mobileApp|bff|microservice|monolith|worker|dataStore|messaging|externalApp|openSourceTool",
      "vendor": "",
      "techStackId": null,
      "description": "Interface de suivi des demandes et d'assistance client.",
      "isActive": true
    }
  ],
  "removeSystems": [
    "id_ou_serviceCode"
  ],
  "environments": [
    {
      "domain": "id_ou_domainCode_du_domaine (défaut: domaine sélectionné)",
      "id": "env_existant (optionnel)",
      "environmentCode": "dev",
      "name": "Développement",
      "description": "Environnement d'intégration continue.",
      "status": "active|deprecated|archived"
    }
  ],
  "removeEnvironments": [
    {
      "domain": "id_ou_domainCode_du_domaine",
      "environment": "id_ou_environmentCode"
    }
  ],
  "removeDomains": [
    "id_ou_domainCode_du_domaine_vide_a_supprimer"
  ]
}
Notes :
- Chaque section du patch est optionnelle : ne renseigne que les sections utiles à la demande.
- Pour `systems`, les valeurs de `kind` sont : `webFront`, `mobileApp`, `bff`, `microservice`, `monolith`, `worker`, `dataStore`, `messaging`, `externalApp`, `openSourceTool`.
''';

  /// Construit le prompt complet d'un tour IA pour la gestion des domaines applicatifs.
  static String buildTurnPrompt({
    required DomainCatalog catalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    String? selectedDomainId,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
    AdrCatalog? adrCatalog,
    int maxHistoryEntries = 10,
  }) {
    final selectedDomain = selectedDomainId == null
        ? null
        : catalog.domains.where((d) => d.id == selectedDomainId).firstOrNull;

    final buf = StringBuffer()
      ..writeln(
        'CONTEXTE : ATELIER « GESTION DES DOMAINES APPLICATIFS » '
        '(${catalog.domains.length} domaine(s), '
        '${catalog.environments.length} environnement(s), '
        '${catalog.microservices.length} applicatif(s), '
        '${catalog.boundedContexts.length} Bounded Context(s))',
      )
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

    final adrBlock = adrCatalog?.formatPromptConstraintsSection(
      domainId: selectedDomain?.id,
      catalog: catalog,
      forDesign: true,
    );
    if (adrBlock != null && adrBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(adrBlock);
    }

    buf
      ..writeln()
      ..writeln(
        selectedDomain == null
            ? 'DOMAINE ACTUELLEMENT SÉLECTIONNÉ DANS L’INTERFACE : (aucun — vue globale du catalogue)'
            : 'DOMAINE ACTUELLEMENT SÉLECTIONNÉ DANS L’INTERFACE : '
                  '« ${selectedDomain.name} » (id: ${selectedDomain.id}, code: ${selectedDomain.domainCode})',
      );

    buf
      ..writeln()
      ..writeln('STACKS TECHNIQUES DISPONIBLES DANS LE WORKSPACE :');
    if (catalog.techStacks.isEmpty) {
      buf.writeln('(aucune stack technique configurée — utilise techStackId: null)');
    } else {
      for (final stack in catalog.techStacks) {
        buf.writeln(
          '- id: "${stack.id}" | code: "${stack.code}" | nom: "${stack.name}"'
          '${stack.description.isEmpty ? '' : ' — ${stack.description}'}',
        );
      }
    }

    if (catalog.enterpriseCapabilities.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('CAPABILITIES D’ENTREPRISE LIÉES (CONTEXTE URBANISME) :');
      for (final cap in catalog.enterpriseCapabilities.take(25)) {
        final linkedDomainCodes = cap.linkedDomainIds
            .map(
              (id) => catalog.domains
                  .where((d) => d.id == id)
                  .map((d) => d.domainCode)
                  .firstOrNull,
            )
            .whereType<String>()
            .toList();
        buf.writeln(
          '- [${cap.code}] ${cap.name}'
          '${linkedDomainCodes.isEmpty ? '' : ' → domaines: ${linkedDomainCodes.join(', ')}'}',
        );
      }
    }

    buf.writeln();
    if (activeProject == null) {
      buf.writeln(
        'PROJET SPEC ACTIF : (aucun projet Spec ouvert — travaille à partir du catalogue des domaines et des échanges avec l’utilisateur).',
      );
    } else {
      buf.writeln(
        'PROJET SPEC ACTIF « ${activeProject.name} » (${activeProject.id}) :',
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
      if (activeProject.eventStorming.hasContent) {
        buf.writeln('- Contextes Event Storming :');
        for (final doc in activeProject.eventStorming.documents) {
          buf.writeln(
            '  * « ${doc.meta.boundedContext} » (domaine: ${doc.meta.domain})',
          );
        }
      }
    }

    final snapshot = const JsonEncoder.withIndent('  ').convert({
      'domains': [
        for (final domain in catalog.domains)
          _domainSnapshotJson(catalog, domain),
      ],
    });
    buf
      ..writeln()
      ..writeln('ÉTAT ACTUEL DU CATALOGUE DES DOMAINES APPLICATIFS (JSON) :')
      ..writeln(snapshot);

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

  static Map<String, Object?> _domainSnapshotJson(
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) {
    final envs = catalog.environments
        .where((e) => e.domainId == domain.id)
        .toList();
    final services = catalog.microservices
        .where((s) => s.domainId == domain.id)
        .toList();
    final bcs = catalog.boundedContextsForDomain(domain.id);
    final contracts = domain.contracts ?? DomainContracts.empty;
    final contractCount = contracts.groups.fold<int>(
      0,
      (sum, g) => sum + g.children.length,
    );
    return <String, Object?>{
      'id': domain.id,
      'domainCode': domain.domainCode,
      'name': domain.name,
      'description': domain.description,
      'isActive': domain.isActive,
      if (domain.techStackId != null) 'techStackId': domain.techStackId,
      'counts': {
        'environments': envs.length,
        'systems': services.length,
        'boundedContexts': bcs.length,
        'modelsContracts': contractCount,
        'valueObjects': domain.valueObjects.length,
      },
      if (envs.isNotEmpty)
        'environments': [
          for (final e in envs)
            <String, Object?>{
              'id': e.id,
              'environmentCode': e.environmentCode,
              'name': e.name,
              'status': e.status.name,
              if (e.description.isNotEmpty) 'description': e.description,
              'configCount': catalog.configurationEntries
                  .where((c) => c.environmentId == e.id)
                  .length,
            },
        ],
      if (services.isNotEmpty)
        'systems': [
          for (final s in services)
            <String, Object?>{
              'id': s.id,
              'serviceCode': s.serviceCode,
              'name': s.name,
              'kind': s.kind.name,
              if (s.vendor.isNotEmpty) 'vendor': s.vendor,
              if (s.techStackId != null) 'techStackId': s.techStackId,
              if (s.description.isNotEmpty) 'description': s.description,
              'isActive': s.isActive,
              if (s.capabilities.isNotEmpty)
                'capabilitiesCount': s.capabilities.length,
            },
        ],
      if (bcs.isNotEmpty)
        'boundedContexts': [
          for (final bc in bcs)
            <String, Object?>{
              'id': bc.id,
              'code': bc.code,
              'name': bc.name,
              'strategicType': bc.strategicType.name,
            },
        ],
    };
  }

  /// Applique un `specPatch` sur le catalogue global des domaines applicatifs.
  static DomainManagementPatchResult applyPatch(
    DomainCatalog catalog, {
    required Map<String, Object?> patch,
    String? selectedDomainId,
    String actorUsername = 'ai-assistant',
    DateTime? now,
  }) {
    var workingCatalog = catalog;
    var domains = List<FunctionalDomain>.from(workingCatalog.domains);
    var environments = List<LogicalEnvironment>.from(
      workingCatalog.environments,
    );
    var services = List<Microservice>.from(workingCatalog.microservices);
    var configs = List<ConfigurationEntry>.from(
      workingCatalog.configurationEntries,
    );
    var boundedContexts = List<BoundedContext>.from(
      workingCatalog.boundedContexts,
    );
    var enterpriseCapabilities = List<EnterpriseCapability>.from(
      workingCatalog.enterpriseCapabilities,
    );
    var businessFunctions = List<BusinessFunctionSpec>.from(
      workingCatalog.businessFunctions,
    );
    var products = List<ProductSpec>.from(workingCatalog.products);

    var addedDomains = 0;
    var updatedDomains = 0;
    var removedDomains = 0;
    var mergedDomains = 0;
    var movedSystems = 0;
    var movedBoundedContexts = 0;
    var addedSystems = 0;
    var updatedSystems = 0;
    var removedSystems = 0;
    var addedEnvironments = 0;
    var updatedEnvironments = 0;
    var removedEnvironments = 0;
    final touchedDomainIds = <String>{};

    FunctionalDomain? resolveDomain(Object? ref, {bool fallbackSelected = false}) {
      final raw = (ref?.toString() ?? '').trim();
      if (raw.isEmpty) {
        if (!fallbackSelected || selectedDomainId == null) return null;
        return domains.where((d) => d.id == selectedDomainId).firstOrNull;
      }
      final lower = raw.toLowerCase();
      return domains.where((d) => d.id == raw).firstOrNull ??
          domains
              .where((d) => d.domainCode.toLowerCase() == lower)
              .firstOrNull ??
          domains.where((d) => d.name.toLowerCase() == lower).firstOrNull;
    }

    String? resolveTechStackId(
      Object? rawStackValue, {
      required String itemLabel,
      bool forceNull = false,
    }) {
      if (forceNull) return null;
      final raw = (rawStackValue?.toString() ?? '').trim();
      if (raw.isEmpty || raw.toLowerCase() == 'null') return null;
      final lower = raw.toLowerCase();
      final match = workingCatalog.techStacks.where((st) {
        return st.id == raw ||
            st.code.toLowerCase() == lower ||
            st.name.toLowerCase() == lower;
      }).firstOrNull;
      if (match != null) return match.id;
      throw FormatException(
        'Stack technique inconnue « $raw » pour $itemLabel. '
        'Stacks valides : ${workingCatalog.techStacks.map((s) => s.code).join(', ')}.',
      );
    }

    // -------------------------------------------------------------------------
    // 1. Upsert des domaines applicatifs (création / modification / renommage)
    // -------------------------------------------------------------------------
    final rawDomains = patch['domains'] ?? patch['upsertDomains'];
    if (rawDomains is List) {
      for (final rawItem in rawDomains) {
        if (rawItem is! Map) continue;
        final map = Map<String, Object?>.from(rawItem);
        final rawId = (map['id']?.toString() ?? '').trim();
        final rawPrevCode =
            ((map['previousCode'] ?? map['oldDomainCode'])?.toString() ?? '')
                .trim();
        final rawCode =
            ((map['domainCode'] ?? map['code'])?.toString() ?? '').trim();
        final rawName = (map['name']?.toString() ?? '').trim();

        var existingIdx = -1;
        if (rawId.isNotEmpty) {
          existingIdx = domains.indexWhere((d) => d.id == rawId);
        }
        if (existingIdx < 0 && rawPrevCode.isNotEmpty) {
          final prevLower = rawPrevCode.toLowerCase();
          existingIdx = domains.indexWhere(
            (d) => d.domainCode.toLowerCase() == prevLower,
          );
        }
        if (existingIdx < 0 && rawCode.isNotEmpty) {
          final codeLower = rawCode.toLowerCase();
          existingIdx = domains.indexWhere(
            (d) => d.domainCode.toLowerCase() == codeLower,
          );
        }
        if (existingIdx < 0 && rawCode.isEmpty && rawName.isNotEmpty) {
          final nameLower = rawName.toLowerCase();
          existingIdx = domains.indexWhere(
            (d) => d.name.toLowerCase() == nameLower,
          );
        }

        final existing = existingIdx >= 0 ? domains[existingIdx] : null;
        final effectiveName = rawName.isNotEmpty
            ? rawName
            : (existing?.name ?? _humanizeCode(rawCode));
        if (effectiveName.trim().length < 2) {
          throw const FormatException(
            'Chaque domaine applicatif doit posséder un nom d’au moins 2 caractères.',
          );
        }

        final desiredCode = rawCode.isNotEmpty
            ? SystemsServicesAiAgent.normalizeKebabCode(rawCode)
            : (existing?.domainCode ??
                  _nextUniqueCode(
                    SystemsServicesAiAgent.normalizeKebabCode(effectiveName),
                    domains.map((d) => d.domainCode).toSet(),
                  ));

        final codeCollision = domains.any(
          (d) => d.domainCode == desiredCode && d.id != existing?.id,
        );
        if (codeCollision) {
          throw FormatException(
            'Code de domaine déjà utilisé : $desiredCode. '
            'Fournis l’id du domaine existant pour le modifier, ou choisis un autre code.',
          );
        }

        final description = map.containsKey('description')
            ? (map['description']?.toString() ?? '').trim()
            : (existing?.description ?? '');
        final isActive = map['isActive'] is bool
            ? map['isActive'] as bool
            : (existing?.isActive ?? true);

        var nextTechStackId = existing?.techStackId;
        var clearTechStackId = false;
        if (map.containsKey('techStackId') || map.containsKey('techStack')) {
          final resolved = resolveTechStackId(
            map['techStackId'] ?? map['techStack'],
            itemLabel: effectiveName,
          );
          if (resolved == null) {
            nextTechStackId = null;
            clearTechStackId = true;
          } else {
            nextTechStackId = resolved;
          }
        }

        final candidate = existing != null
            ? existing.copyWith(
                domainCode: desiredCode,
                name: effectiveName,
                description: description,
                isActive: isActive,
                techStackId: nextTechStackId,
                clearTechStackId: clearTechStackId,
              )
            : FunctionalDomain(
                id: 'dom_${shortid.generate()}',
                domainCode: desiredCode,
                name: effectiveName,
                description: description,
                isActive: isActive,
                techStackId: nextTechStackId,
              );
        candidate.validate();

        if (existing != null) {
          if (candidate != existing) {
            domains[existingIdx] = candidate;
            updatedDomains++;
            touchedDomainIds.add(candidate.id);
          }
        } else {
          domains.add(candidate);
          addedDomains++;
          touchedDomainIds.add(candidate.id);
        }
      }
    }

    // -------------------------------------------------------------------------
    // 2. Déplacement d'applicatifs entre domaines (scission / réorganisation)
    // -------------------------------------------------------------------------
    final rawMoveSystems =
        patch['moveSystems'] ??
        patch['reassignSystems'] ??
        patch['moveMicroservices'];
    if (rawMoveSystems is List) {
      final movedIds = <String>{};
      for (final rawMove in rawMoveSystems) {
        if (rawMove is! Map) continue;
        final map = Map<String, Object?>.from(rawMove);
        final systemRef =
            ((map['systemId'] ??
                        map['microserviceId'] ??
                        map['serviceCode'] ??
                        map['system'] ??
                        map['id'])
                    ?.toString() ??
                '')
                .trim();
        if (systemRef.isEmpty) continue;

        final fromDomain = resolveDomain(
          map['fromDomain'] ?? map['fromDomainId'] ?? map['fromDomainCode'],
        );
        final targetDomain = resolveDomain(
          map['targetDomain'] ??
              map['targetDomainId'] ??
              map['targetDomainCode'] ??
              map['toDomain'],
        );
        if (targetDomain == null) {
          throw FormatException(
            'Domaine cible introuvable pour le déplacement de l’applicatif « $systemRef ».',
          );
        }

        final refLower = systemRef.toLowerCase();
        final idx = services.indexWhere((s) {
          if (fromDomain != null && s.domainId != fromDomain.id) return false;
          return s.id == systemRef ||
              s.serviceCode.toLowerCase() == refLower ||
              s.name.toLowerCase() == refLower;
        });
        if (idx < 0) {
          throw FormatException(
            'Applicatif introuvable à déplacer : « $systemRef ».',
          );
        }
        final current = services[idx];
        if (current.domainId == targetDomain.id) continue;

        // Vérifie si des configurations d'environnements archivés ciblent cet applicatif.
        final envById = {for (final e in environments) e.id: e};
        for (var i = 0; i < configs.length; i++) {
          final entry = configs[i];
          if (entry.microserviceId != current.id) continue;
          final env = envById[entry.environmentId];
          if (env != null && env.status == LogicalEnvironmentStatus.archived) {
            throw FormatException(
              'Impossible de déplacer « ${current.name} » : la configuration '
              '${entry.configKey} de l’environnement archivé ${env.environmentCode} le cible.',
            );
          }
          configs[i] = entry.copyWith(clearMicroserviceId: true);
        }

        final targetCodes = services
            .where((s) => s.domainId == targetDomain.id && s.id != current.id)
            .map((s) => s.serviceCode)
            .toSet();
        final nextCode = targetCodes.contains(current.serviceCode)
            ? _nextUniqueCode(current.serviceCode, targetCodes)
            : current.serviceCode;

        touchedDomainIds
          ..add(current.domainId)
          ..add(targetDomain.id);
        services[idx] = current.copyWith(
          domainId: targetDomain.id,
          serviceCode: nextCode,
        );
        movedIds.add(current.id);
        movedSystems++;
      }

      if (movedIds.isNotEmpty) {
        services = _sanitizeCrossDomainCapabilityLinks(services);
      }
    }

    // -------------------------------------------------------------------------
    // 3. Déplacement de Bounded Contexts entre domaines
    // -------------------------------------------------------------------------
    final rawMoveBcs =
        patch['moveBoundedContexts'] ?? patch['reassignBoundedContexts'];
    if (rawMoveBcs is List) {
      for (final rawMove in rawMoveBcs) {
        if (rawMove is! Map) continue;
        final map = Map<String, Object?>.from(rawMove);
        final bcRef =
            ((map['boundedContextId'] ??
                        map['bcId'] ??
                        map['code'] ??
                        map['boundedContext'] ??
                        map['id'])
                    ?.toString() ??
                '')
                .trim();
        if (bcRef.isEmpty) continue;
        final targetDomain = resolveDomain(
          map['targetDomain'] ??
              map['targetDomainId'] ??
              map['targetDomainCode'] ??
              map['toDomain'],
        );
        if (targetDomain == null) {
          throw FormatException(
            'Domaine cible introuvable pour le Bounded Context « $bcRef ».',
          );
        }
        final refLower = bcRef.toLowerCase();
        final idx = boundedContexts.indexWhere(
          (bc) =>
              bc.id == bcRef ||
              bc.code.toLowerCase() == refLower ||
              bc.name.toLowerCase() == refLower,
        );
        if (idx < 0) {
          throw FormatException(
            'Bounded Context introuvable à déplacer : « $bcRef ».',
          );
        }
        final current = boundedContexts[idx];
        if (current.domainId == targetDomain.id) continue;

        final usedCodes = boundedContexts
            .where((bc) => bc.domainId == targetDomain.id && bc.id != current.id)
            .map((bc) => bc.code.toLowerCase())
            .toSet();
        var nextCode = current.code;
        if (usedCodes.contains(nextCode.toLowerCase())) {
          var suffix = 2;
          while (usedCodes.contains('${current.code}-$suffix'.toLowerCase())) {
            suffix++;
          }
          nextCode = '${current.code}-$suffix';
        }
        touchedDomainIds
          ..add(current.domainId)
          ..add(targetDomain.id);
        boundedContexts[idx] = current.copyWith(
          domainId: targetDomain.id,
          code: nextCode,
        );
        movedBoundedContexts++;
      }
    }

    // -------------------------------------------------------------------------
    // 4. Fusion de domaines (transfert intégral source -> cible + suppression source)
    // -------------------------------------------------------------------------
    final rawMerges = patch['mergeDomains'];
    if (rawMerges is List) {
      for (final rawMerge in rawMerges) {
        if (rawMerge is! Map) continue;
        final map = Map<String, Object?>.from(rawMerge);
        final source = resolveDomain(
          map['sourceDomain'] ??
              map['sourceDomainId'] ??
              map['sourceDomainCode'] ??
              map['fromDomain'],
        );
        final target = resolveDomain(
          map['targetDomain'] ??
              map['targetDomainId'] ??
              map['targetDomainCode'] ??
              map['toDomain'],
        );
        if (source == null) {
          throw FormatException(
            'Domaine source introuvable pour la fusion : '
            '${map['sourceDomain'] ?? map['sourceDomainId'] ?? map['sourceDomainCode']}.',
          );
        }
        if (target == null) {
          throw FormatException(
            'Domaine cible introuvable pour la fusion : '
            '${map['targetDomain'] ?? map['targetDomainId'] ?? map['targetDomainCode']}.',
          );
        }
        if (source.id == target.id) continue;

        // 4a. Transférer les applicatifs de source -> target.
        final targetServiceCodes = services
            .where((s) => s.domainId == target.id)
            .map((s) => s.serviceCode)
            .toSet();
        for (var i = 0; i < services.length; i++) {
          final s = services[i];
          if (s.domainId != source.id) continue;
          final nextCode = targetServiceCodes.contains(s.serviceCode)
              ? _nextUniqueCode(s.serviceCode, targetServiceCodes)
              : s.serviceCode;
          targetServiceCodes.add(nextCode);
          services[i] = s.copyWith(
            domainId: target.id,
            serviceCode: nextCode,
          );
        }

        // 4b. Transférer les environnements et leurs configurations.
        for (final env in environments.where((e) => e.domainId == source.id)) {
          if (env.status == LogicalEnvironmentStatus.archived &&
              configs.any((c) => c.environmentId == env.id)) {
            throw FormatException(
              'Impossible de fusionner « ${source.name} » : l’environnement archivé '
              '« ${env.environmentCode} » contient des configurations en lecture seule.',
            );
          }
        }
        final targetEnvCodes = environments
            .where((e) => e.domainId == target.id)
            .map((e) => e.environmentCode)
            .toSet();
        for (var i = 0; i < environments.length; i++) {
          final env = environments[i];
          if (env.domainId != source.id) continue;
          final nextCode = targetEnvCodes.contains(env.environmentCode)
              ? _nextUniqueCode(env.environmentCode, targetEnvCodes)
              : env.environmentCode;
          targetEnvCodes.add(nextCode);
          environments[i] = env.copyWith(
            domainId: target.id,
            environmentCode: nextCode,
          );
        }
        for (var i = 0; i < configs.length; i++) {
          final entry = configs[i];
          if (entry.domainId != source.id) continue;
          configs[i] = entry.copyWith(domainId: target.id);
        }

        // 4c. Transférer les Bounded Contexts.
        final targetBcCodes = boundedContexts
            .where((bc) => bc.domainId == target.id)
            .map((bc) => bc.code.toLowerCase())
            .toSet();
        for (var i = 0; i < boundedContexts.length; i++) {
          final bc = boundedContexts[i];
          if (bc.domainId != source.id) continue;
          var nextCode = bc.code;
          if (targetBcCodes.contains(nextCode.toLowerCase())) {
            var suffix = 2;
            while (targetBcCodes.contains('${bc.code}-$suffix'.toLowerCase())) {
              suffix++;
            }
            nextCode = '${bc.code}-$suffix';
          }
          targetBcCodes.add(nextCode.toLowerCase());
          boundedContexts[i] = bc.copyWith(
            domainId: target.id,
            code: nextCode,
          );
        }

        // 4d. Réaffecter les liens d'urbanisme (Capabilities, Fonctions, Produits).
        enterpriseCapabilities = [
          for (final cap in enterpriseCapabilities)
            cap.linkedDomainIds.contains(source.id)
                ? cap.copyWith(
                    linkedDomainIds: _replaceDomainId(
                      cap.linkedDomainIds,
                      source.id,
                      target.id,
                    ),
                  )
                : cap,
        ];
        businessFunctions = [
          for (final fn in businessFunctions)
            fn.linkedDomainIds.contains(source.id)
                ? fn.copyWith(
                    linkedDomainIds: _replaceDomainId(
                      fn.linkedDomainIds,
                      source.id,
                      target.id,
                    ),
                  )
                : fn,
        ];
        products = [
          for (final prod in products)
            prod.linkedDomainIds.contains(source.id)
                ? prod.copyWith(
                    linkedDomainIds: _replaceDomainId(
                      prod.linkedDomainIds,
                      source.id,
                      target.id,
                    ),
                  )
                : prod,
        ];

        // 4e. Fusionner les Value Objects et artefacts Design non définis sur la cible.
        final targetIdx = domains.indexWhere((d) => d.id == target.id);
        if (targetIdx >= 0) {
          final currentTarget = domains[targetIdx];
          final existingNames = currentTarget.valueObjects
              .map((v) => v.technicalName.toLowerCase())
              .toSet();
          final mergedVos = <ValueObjectSpec>[
            ...currentTarget.valueObjects,
            for (final vo in source.valueObjects)
              if (existingNames.add(vo.technicalName.toLowerCase())) vo,
          ];
          domains[targetIdx] = currentTarget.copyWith(
            valueObjects: mergedVos,
            contracts: currentTarget.contracts ?? source.contracts,
            inboundEndpoints:
                currentTarget.inboundEndpoints ?? source.inboundEndpoints,
            outboundMappings:
                currentTarget.outboundMappings ?? source.outboundMappings,
            useCaseOrchestration:
                currentTarget.useCaseOrchestration ??
                source.useCaseOrchestration,
            frontendDesign:
                currentTarget.frontendDesign ?? source.frontendDesign,
          );
        }

        domains.removeWhere((d) => d.id == source.id);
        touchedDomainIds.add(target.id);
        mergedDomains++;
      }
    }

    // Reconstruire un catalogue intermédiaire cohérent avant les opérations systèmes/environnements.
    workingCatalog = workingCatalog.copyWith(
      domains: domains,
      environments: environments,
      microservices: services,
      configurationEntries: configs,
      boundedContexts: boundedContexts,
      enterpriseCapabilities: enterpriseCapabilities,
      businessFunctions: businessFunctions,
      products: products,
    );

    // -------------------------------------------------------------------------
    // 5. Suppression d'applicatifs
    // -------------------------------------------------------------------------
    final rawRemoveSystems =
        patch['removeSystems'] ?? patch['removeMicroservices'];
    if (rawRemoveSystems is List) {
      for (final rawEntry in rawRemoveSystems) {
        String key;
        FunctionalDomain? scopedDomain;
        if (rawEntry is Map) {
          final map = Map<String, Object?>.from(rawEntry);
          key =
              ((map['id'] ?? map['systemId'] ?? map['serviceCode'] ?? map['name'])
                      ?.toString() ??
                  '')
                  .trim();
          scopedDomain = resolveDomain(
            map['domain'] ?? map['domainId'] ?? map['domainCode'],
          );
        } else {
          key = (rawEntry?.toString() ?? '').trim();
        }
        if (key.isEmpty) continue;
        final lower = key.toLowerCase();
        final match = workingCatalog.microservices.where((s) {
          if (scopedDomain != null && s.domainId != scopedDomain.id) {
            return false;
          }
          return s.id == key ||
              s.serviceCode.toLowerCase() == lower ||
              s.name.toLowerCase() == lower;
        }).firstOrNull;
        if (match == null) continue;

        final boundConfigs = workingCatalog.configurationEntries
            .where((c) => c.microserviceId == match.id)
            .length;
        if (boundConfigs > 0) {
          throw FormatException(
            'Suppression refusée pour l’applicatif « ${match.name} » (${match.serviceCode}) : '
            '$boundConfigs entrée(s) de configuration y sont rattachées.',
          );
        }
        workingCatalog = workingCatalog.withoutService(match.id);
        touchedDomainIds.add(match.domainId);
        removedSystems++;
      }
    }

    // -------------------------------------------------------------------------
    // 6. Upsert d'applicatifs (regroupés par domaine cible)
    // -------------------------------------------------------------------------
    final rawSystems =
        patch['systems'] ?? patch['upsertSystems'] ?? patch['microservices'];
    if (rawSystems is List) {
      final byDomainId = <String, List<Map<String, Object?>>>{};
      for (final rawItem in rawSystems) {
        if (rawItem is! Map) continue;
        final map = Map<String, Object?>.from(rawItem);
        final target = resolveDomain(
          map['domain'] ?? map['domainId'] ?? map['domainCode'],
          fallbackSelected: true,
        );
        if (target == null) {
          throw FormatException(
            'Domaine introuvable pour l’applicatif « ${map['name'] ?? map['serviceCode'] ?? '?'} ». '
            'Précise le champ "domain" (id ou domainCode).',
          );
        }
        byDomainId.putIfAbsent(target.id, () => []).add(map);
      }
      for (final entry in byDomainId.entries) {
        final applied = SystemsServicesAiAgent.applyPatch(
          workingCatalog,
          domainId: entry.key,
          patch: <String, Object?>{'systems': entry.value},
          actorUsername: actorUsername,
          now: now,
        );
        if (applied.hasChanges) {
          // On retire l'entrée d'audit unitaire ajoutée par SystemsServicesAiAgent
          // pour émettre un seul événement d'audit consolidé en fin de patch.
          workingCatalog = applied.catalog.copyWith(
            auditLog: workingCatalog.auditLog,
          );
          addedSystems += applied.addedCount;
          updatedSystems += applied.updatedCount;
          touchedDomainIds.add(entry.key);
        }
      }
    }

    // -------------------------------------------------------------------------
    // 7. Suppression d'environnements
    // -------------------------------------------------------------------------
    environments = List<LogicalEnvironment>.from(workingCatalog.environments);
    final rawRemoveEnvs = patch['removeEnvironments'];
    if (rawRemoveEnvs is List) {
      for (final rawEntry in rawRemoveEnvs) {
        String key;
        FunctionalDomain? scopedDomain;
        if (rawEntry is Map) {
          final map = Map<String, Object?>.from(rawEntry);
          key =
              ((map['id'] ??
                          map['environmentId'] ??
                          map['environmentCode'] ??
                          map['environment'] ??
                          map['code'])
                      ?.toString() ??
                  '')
                  .trim();
          scopedDomain = resolveDomain(
            map['domain'] ?? map['domainId'] ?? map['domainCode'],
            fallbackSelected: true,
          );
        } else {
          key = (rawEntry?.toString() ?? '').trim();
          scopedDomain = resolveDomain(null, fallbackSelected: true);
        }
        if (key.isEmpty) continue;
        final lower = key.toLowerCase();
        final idx = environments.indexWhere((e) {
          if (scopedDomain != null && e.domainId != scopedDomain.id) {
            return false;
          }
          return e.id == key ||
              e.environmentCode.toLowerCase() == lower ||
              e.name.toLowerCase() == lower;
        });
        if (idx < 0) continue;
        final env = environments[idx];
        final boundConfigs = workingCatalog.configurationEntries
            .where((c) => c.environmentId == env.id)
            .length;
        if (boundConfigs > 0) {
          throw FormatException(
            'Suppression refusée pour l’environnement « ${env.name} » (${env.environmentCode}) : '
            '$boundConfigs entrée(s) de configuration y sont rattachées.',
          );
        }
        final isCloneSource = environments.any(
          (other) => other.id != env.id && other.sourceEnvironmentId == env.id,
        );
        if (isCloneSource) {
          throw FormatException(
            'Suppression refusée pour l’environnement « ${env.name} » : '
            'un autre environnement cloné y fait référence.',
          );
        }
        environments.removeAt(idx);
        touchedDomainIds.add(env.domainId);
        removedEnvironments++;
      }
    }

    // -------------------------------------------------------------------------
    // 8. Upsert d'environnements logiques
    // -------------------------------------------------------------------------
    final rawEnvs = patch['environments'] ?? patch['upsertEnvironments'];
    if (rawEnvs is List) {
      for (final rawItem in rawEnvs) {
        if (rawItem is! Map) continue;
        final map = Map<String, Object?>.from(rawItem);
        final target = resolveDomain(
          map['domain'] ?? map['domainId'] ?? map['domainCode'],
          fallbackSelected: true,
        );
        if (target == null) {
          throw FormatException(
            'Domaine introuvable pour l’environnement « ${map['name'] ?? map['environmentCode'] ?? '?'} ». '
            'Précise le champ "domain" (id ou domainCode).',
          );
        }
        final rawId = (map['id']?.toString() ?? '').trim();
        final rawCode =
            ((map['environmentCode'] ?? map['code'])?.toString() ?? '').trim();
        final rawName = (map['name']?.toString() ?? '').trim();

        var existingIdx = -1;
        if (rawId.isNotEmpty) {
          existingIdx = environments.indexWhere(
            (e) => e.id == rawId && e.domainId == target.id,
          );
        }
        if (existingIdx < 0 && rawCode.isNotEmpty) {
          final normCode = SystemsServicesAiAgent.normalizeKebabCode(rawCode);
          existingIdx = environments.indexWhere(
            (e) => e.domainId == target.id && e.environmentCode == normCode,
          );
        }
        final existing = existingIdx >= 0 ? environments[existingIdx] : null;
        final effectiveName = rawName.isNotEmpty
            ? rawName
            : (existing?.name ?? _humanizeCode(rawCode));
        if (effectiveName.trim().length < 2) {
          throw const FormatException(
            'Chaque environnement doit posséder un nom d’au moins 2 caractères.',
          );
        }
        final domainEnvCodes = environments
            .where((e) => e.domainId == target.id && e.id != existing?.id)
            .map((e) => e.environmentCode)
            .toSet();
        final effectiveCode = rawCode.isNotEmpty
            ? SystemsServicesAiAgent.normalizeKebabCode(rawCode)
            : (existing?.environmentCode ??
                  _nextUniqueCode(
                    SystemsServicesAiAgent.normalizeKebabCode(effectiveName),
                    domainEnvCodes,
                  ));
        final description = map.containsKey('description')
            ? (map['description']?.toString() ?? '').trim()
            : (existing?.description ?? '');
        final status = map.containsKey('status') && map['status'] != null
            ? LogicalEnvironmentStatus.fromJson(map['status'])
            : (existing?.status ?? LogicalEnvironmentStatus.active);

        final candidate = existing != null
            ? existing.copyWith(
                environmentCode: effectiveCode,
                name: effectiveName,
                description: description,
                status: status,
              )
            : LogicalEnvironment(
                id: 'env_${shortid.generate()}',
                domainId: target.id,
                environmentCode: effectiveCode,
                name: effectiveName,
                description: description,
                status: status,
              );
        candidate.validate();

        if (existing != null) {
          if (candidate != existing) {
            environments[existingIdx] = candidate;
            updatedEnvironments++;
            touchedDomainIds.add(target.id);
          }
        } else {
          environments.add(candidate);
          addedEnvironments++;
          touchedDomainIds.add(target.id);
        }
      }
    }

    workingCatalog = workingCatalog.copyWith(environments: environments);

    // -------------------------------------------------------------------------
    // 9. Suppression de domaines applicatifs (uniquement si vides)
    // -------------------------------------------------------------------------
    final rawRemoveDomains = patch['removeDomains'] ?? patch['removeDomainIds'];
    if (rawRemoveDomains is List) {
      for (final rawKey in rawRemoveDomains) {
        final key = rawKey is Map
            ? ((rawKey['id'] ?? rawKey['domainCode'] ?? rawKey['code'])
                      ?.toString() ??
                  '')
                  .trim()
            : (rawKey?.toString() ?? '').trim();
        if (key.isEmpty) continue;
        final lower = key.toLowerCase();
        final target = workingCatalog.domains.where((d) {
          return d.id == key ||
              d.domainCode.toLowerCase() == lower ||
              d.name.toLowerCase() == lower;
        }).firstOrNull;
        if (target == null) continue;

        final attachedEnvs = workingCatalog.environments
            .where((e) => e.domainId == target.id)
            .length;
        final attachedSystems = workingCatalog.microservices
            .where((s) => s.domainId == target.id)
            .length;
        if (attachedEnvs + attachedSystems > 0) {
          throw FormatException(
            'Suppression refusée pour le domaine « ${target.name} » (${target.domainCode}) : '
            '$attachedEnvs environnement(s) et $attachedSystems applicatif(s) y sont encore rattachés. '
            'Déplace-les avec "moveSystems" / fusionne avec "mergeDomains" ou retire-les d’abord.',
          );
        }

        workingCatalog = workingCatalog
            .withoutDomainArchitectureReferences(target.id)
            .copyWith(
              domains: workingCatalog.domains
                  .where((d) => d.id != target.id)
                  .toList(),
            );
        touchedDomainIds.add(target.id);
        removedDomains++;
      }
    }

    final hasAnyChange =
        addedDomains > 0 ||
        updatedDomains > 0 ||
        removedDomains > 0 ||
        mergedDomains > 0 ||
        movedSystems > 0 ||
        movedBoundedContexts > 0 ||
        addedSystems > 0 ||
        updatedSystems > 0 ||
        removedSystems > 0 ||
        addedEnvironments > 0 ||
        updatedEnvironments > 0 ||
        removedEnvironments > 0;

    if (!hasAnyChange) {
      return DomainManagementPatchResult(
        catalog: catalog,
        summary: '',
        addedDomains: 0,
        updatedDomains: 0,
        removedDomains: 0,
        mergedDomains: 0,
        movedSystems: 0,
        movedBoundedContexts: 0,
        addedSystems: 0,
        updatedSystems: 0,
        removedSystems: 0,
        addedEnvironments: 0,
        updatedEnvironments: 0,
        removedEnvironments: 0,
      );
    }

    final parts = <String>[
      if (addedDomains > 0) '+$addedDomains domaine(s)',
      if (updatedDomains > 0) '$updatedDomains domaine(s) mis à jour',
      if (mergedDomains > 0) '$mergedDomains fusion(s)',
      if (removedDomains > 0) '-$removedDomains domaine(s)',
      if (movedSystems > 0) '$movedSystems applicatif(s) déplacé(s)',
      if (movedBoundedContexts > 0) '$movedBoundedContexts BC déplacé(s)',
      if (addedSystems > 0) '+$addedSystems applicatif(s)',
      if (updatedSystems > 0) '$updatedSystems applicatif(s) mis à jour',
      if (removedSystems > 0) '-$removedSystems applicatif(s)',
      if (addedEnvironments > 0) '+$addedEnvironments env.',
      if (updatedEnvironments > 0) '$updatedEnvironments env. mis à jour',
      if (removedEnvironments > 0) '-$removedEnvironments env.',
    ];
    final summary = 'Domaines applicatifs (${parts.join(', ')})';
    final timestamp = (now ?? DateTime.now()).toUtc();
    final auditDomainId =
        touchedDomainIds.firstOrNull ??
        workingCatalog.domains.firstOrNull?.id ??
        'workspace';
    final auditAction =
        addedDomains > 0 &&
            updatedDomains == 0 &&
            removedDomains == 0 &&
            mergedDomains == 0
        ? DomainAuditAction.create
        : (removedDomains > 0 &&
                  addedDomains == 0 &&
                  updatedDomains == 0 &&
                  mergedDomains == 0
              ? DomainAuditAction.delete
              : DomainAuditAction.update);
    final auditEntry = AuditLogEntry(
      id: 'audit_${shortid.generate()}',
      recordedAt: timestamp,
      actorUsername: actorUsername,
      domainId: auditDomainId,
      actionType: auditAction,
      details: 'Domaines IA : ${parts.join(', ')}.',
    );

    final nextCatalog = workingCatalog.copyWith(
      auditLog: <AuditLogEntry>[...workingCatalog.auditLog, auditEntry],
      updatedAt: timestamp,
    );
    nextCatalog.validate();

    return DomainManagementPatchResult(
      catalog: nextCatalog,
      summary: summary,
      addedDomains: addedDomains,
      updatedDomains: updatedDomains,
      removedDomains: removedDomains,
      mergedDomains: mergedDomains,
      movedSystems: movedSystems,
      movedBoundedContexts: movedBoundedContexts,
      addedSystems: addedSystems,
      updatedSystems: updatedSystems,
      removedSystems: removedSystems,
      addedEnvironments: addedEnvironments,
      updatedEnvironments: updatedEnvironments,
      removedEnvironments: removedEnvironments,
    );
  }

  static List<Microservice> _sanitizeCrossDomainCapabilityLinks(
    List<Microservice> services,
  ) {
    final domainByServiceId = {for (final s in services) s.id: s.domainId};
    return [
      for (final service in services)
        if (service.capabilities.isEmpty)
          service
        else
          service.copyWith(
            capabilities: [
              for (final cap in service.capabilities)
                cap.copyWith(
                  linkedSystemIds: cap.linkedSystemIds
                      .where((id) => domainByServiceId[id] == service.domainId)
                      .toList(),
                  subCapabilities: [
                    for (final sub in cap.subCapabilities)
                      sub.copyWith(
                        linkedSystemIds: sub.linkedSystemIds
                            .where(
                              (id) => domainByServiceId[id] == service.domainId,
                            )
                            .toList(),
                      ),
                  ],
                ),
            ],
          ),
    ];
  }

  static List<String> _replaceDomainId(
    List<String> ids,
    String sourceId,
    String targetId,
  ) {
    final result = <String>[];
    final seen = <String>{};
    for (final id in ids) {
      final mapped = id == sourceId ? targetId : id;
      if (seen.add(mapped)) result.add(mapped);
    }
    return result;
  }

  static String _nextUniqueCode(String base, Set<String> usedCodes) {
    if (!usedCodes.contains(base)) return base;
    for (var i = 2; i < 100; i++) {
      final candidate = '$base-$i';
      if (candidate.length <= 64 && !usedCodes.contains(candidate)) {
        return candidate;
      }
    }
    return '${base.substring(0, base.length > 50 ? 50 : base.length)}-${shortid.generate().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}';
  }

  static String _humanizeCode(String code) {
    final cleaned = code.trim();
    if (cleaned.isEmpty) return 'Domaine';
    return cleaned
        .split(RegExp(r'[-_]+'))
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }
}
