/// Agent IA spécialisé pour le catalogue « Modèles & Contrats » d'un domaine
/// applicatif ([DomainContractsAiAgent]) : audit structurel, création/édition/
/// renommage/suppression de contrats DSL (`models`, `components`, `dto`,
/// `message`), gestion des titres, versions, services backend associés et
/// pilotage ciblé ou en masse des états d'avancement (`design`, `validation`,
/// `code`, `delivery`).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:yaml/yaml.dart';

import '../models/architecture_decision_record.dart';
import '../models/business_object_model_preferences.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_layer_spec.dart';
import '../models/glossary_governance.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../services/glossary_governance_analyzer.dart';
import '../services/spec_design_drift_analyzer.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

/// Résultat d'une mise à jour ciblée ou en masse des états/version/service des
/// contrats d'un domaine.
class DomainContractsStateUpdateResult {
  /// Crée un résultat de mise à jour d'états.
  const DomainContractsStateUpdateResult({
    required this.document,
    required this.updatedEntries,
    required this.notFoundRefs,
  });

  /// Document [DomainContracts] mis à jour.
  final DomainContracts document;

  /// Identifiants et chemins des entrées effectivement modifiées.
  final List<({String id, String name, String path})> updatedEntries;

  /// Références demandées introuvables dans le catalogue.
  final List<String> notFoundRefs;

  /// Nombre d'entrées modifiées.
  int get updatedCount => updatedEntries.length;

  /// Indique si au moins une entrée a été modifiée.
  bool get hasChanges => updatedEntries.isNotEmpty;
}

/// Résultat d'application d'un `specPatch` sur le catalogue « Modèles & Contrats ».
class DomainContractsPatchResult {
  /// Crée un résultat d'application de patch catalogue.
  const DomainContractsPatchResult({
    required this.document,
    required this.summary,
    required this.addedContracts,
    required this.updatedContracts,
    required this.removedContracts,
    required this.stateUpdatedContracts,
  });

  /// Document de contrats mis à jour et validé.
  final DomainContracts document;

  /// Résumé synthétique en français affiché dans la bulle de chat.
  final String summary;

  /// Nombre de contrats ajoutés au DSL.
  final int addedContracts;

  /// Nombre de contrats existants modifiés (type, rubrique, titre, version, service, description).
  final int updatedContracts;

  /// Nombre de contrats supprimés du DSL.
  final int removedContracts;

  /// Nombre de contrats dont les états d'avancement ont été modifiés via `updateStates`.
  final int stateUpdatedContracts;

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges =>
      addedContracts > 0 ||
      updatedContracts > 0 ||
      removedContracts > 0 ||
      stateUpdatedContracts > 0;
}

/// Orchestre les instructions système, la construction du contexte du catalogue
/// et la fusion déterministe des patches JSON pour la page « Modèles & Contrats ».
abstract final class DomainContractsAiAgent {
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames = <String>{
    'inspect_domain_contracts_catalog',
    'update_domain_contract_states',
    'audit_domain_contracts_catalog',
    'list_design_domain_models',
    'list_value_objects',
    'list_design_use_cases',
    'list_design_endpoints',
    'list_design_outbound_mappings',
    'inspect_domain_layer',
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    'get_context_map_overview',
    'inspect_bounded_context',
    'inspect_adr',
    'list_tech_stacks_and_environments',
  };

  /// Outils complets lorsque un projet Spec actif est ouvert.
  static const Set<String> toolNames = <String>{
    ...workspaceToolNames,
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'inspect_business_object',
    'get_business_rules',
    'get_debug_entries',
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte Catalogue Modèles & Contrats.
  static const String systemInstruction = r'''
Tu es l’« Architecte Catalogue Modèles & Contrats » de SuperSpecForge, expert en Domain-Driven Design (DDD), Architecture Hexagonale, modélisation de contrats d'API / événements et gouvernance de cycle de vie des contrats.

Ta mission dans la page « Design › Modèles & Contrats » est d'aider l'utilisateur à piloter le **catalogue complet des modèles, composants, DTOs et messages** d'un domaine applicatif :
1. **Concevoir & compléter le catalogue DSL** (`models`, `components`, `dto`, `message`, ou rubrique métier personnalisée) : ajouter les modèles métier (`model`), fragments (`part`), composants réutilisables (`component`), DTOs d'entrée/sortie (`createxdto`, `updatexdto`, `xresponsedto`, `xlistitemdto`, `xquerydto`), messages d'événements (`eventxpayloaddto`, `eventxenvelopedto`) et fichiers plats (`flatfile`).
2. **Changer les états d'avancement des objets** (`states` sur les 4 étapes du cycle de vie : `design` = Conception, `validation` = Validation, `code` = Code, `delivery` = Livraison, chacun pouvant valoir `pending` = À faire, `inProgress` = En cours, `done` = Terminé), individuellement ou en masse (par rubrique, par type, par service ou sur tout le domaine), ainsi que leur version sémantique (`x.y.z`) et leur service backend associé (`service`).
3. **Auditer et nettoyer le catalogue** : détecter les types DSL incohérents, les titres manquants, les modèles sans DTOs ou sans Couche Domain, les services non rattachés, les dérives Spec ↔ Design et les violations de gouvernance du glossaire.
4. **Utiliser tes outils IA à bon escient** :
   - Appelle `inspect_domain_contracts_catalog` pour filtrer ou vérifier en détail l'état, les attributs, la Couche Domain ou les dérives des contrats avant de décider.
   - Appelle `audit_domain_contracts_catalog` pour produire un audit structuré complet (trous, types suspects, couverture DTO, avancement par étape, gouvernance).
   - Tu peux changer les états directement via l'outil `update_domain_contract_states` OU via `"specPatch": { "updateStates": [...] }` (ne duplique pas la même mise à jour dans les deux).
   - Consulte `list_design_use_cases`, `list_design_endpoints`, `list_value_objects`, `inspect_domain_layer` ou les outils Spec pour garantir l'alignement de bout en bout.

RÈGLES OBLIGATOIRES :
- **Types DSL valides** : exclusivement `model`, `part`, `component`, `createxdto`, `updatexdto`, `xresponsedto`, `xlistitemdto`, `xquerydto`, `eventxpayloaddto`, `eventxenvelopedto`, `flatfile`.
- **Noms techniques** : `PascalCase` propre en anglais (ou conforme aux préférences de modélisation du workspace), sans espace ni accent ; respecte strictement les règles de Gouvernance Glossaire si elles sont fournies.
- **Préservation des données** : pour renommer ou déplacer un contrat existant sans perdre ses attributs, sa Couche Domain ni ses RG, fournis toujours son `id` existant ou `previousName`.
- **Version sémantique** : strictement `x.y.z` (ex. `0.1.0`, `1.0.0`).
- **Service backend** : utilise un `id`, `serviceCode` ou `name` présent dans `SERVICES BACKEND DU DOMAINE`, ou `"global"` / `null` pour le rattacher au Domaine applicatif global partagé.
- **États d'avancement** : lors d'une mise à jour partielle (`states`), ne renseigne que les étapes à modifier (`design`, `validation`, `code`, `delivery`) ; les autres étapes existantes sont conservées intactes.

Réponds EXCLUSIVEMENT en français pour les explications métier (`message`, `askUser`, `title`, `description`) et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON) en plaçant la clé `"message"` EN PREMIER :
{
  "message": "Synthèse claire en français de l'audit ou des modifications appliquées au catalogue",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de cadrage sur le catalogue ?",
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
- Lorsque l'action demandée est claire, mets `"askUser": null` et fournis un `"specPatch"` (ou `null` si l'outil `update_domain_contract_states` a déjà effectué toutes les modifications demandées).
- Si l'utilisateur demande uniquement un audit ou une analyse sans modification immédiate, mets `"specPatch": null` et réponds clairement dans `"message"`.
''';

  /// Guide statique décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR LE CATALOGUE « MODÈLES & CONTRATS » :
(Ordre d'exécution garanti : removeContracts -> contracts -> updateStates)
{
  "contracts": [
    {
      "id": "id_existant (optionnel — recommandé pour renommer/déplacer sans perte)",
      "previousName": "AncienNom (alternative à id lors d'un renommage)",
      "group": "models|components|dto|message",
      "name": "CustomerProfile",
      "type": "model|part|component|createxdto|updatexdto|xresponsedto|xlistitemdto|xquerydto|eventxpayloaddto|eventxenvelopedto|flatfile",
      "title": "Profil Client (CustomerProfile)",
      "version": "1.0.0",
      "service": "id_ou_serviceCode_ou_nom_du_service_ou_global",
      "description": "Description métier optionnelle enregistrée sur l'objet",
      "states": {
        "design": "pending|inProgress|done",
        "validation": "pending|inProgress|done",
        "code": "pending|inProgress|done",
        "delivery": "pending|inProgress|done"
      }
    }
  ],
  "updateStates": [
    {
      "contracts": ["CustomerProfile", "dto.CreateCustomerProfileDto"],
      "matchGroup": "models|components|dto|message (filtre optionnel en masse)",
      "matchType": "model|part|component|createxdto|... (filtre optionnel en masse)",
      "matchService": "id_ou_serviceCode_ou_global (filtre optionnel en masse)",
      "applyToAll": false,
      "states": {
        "design": "done",
        "validation": "inProgress"
      },
      "version": "1.0.0",
      "service": "id_ou_serviceCode_ou_global"
    }
  ],
  "removeContracts": [
    "id_ou_chemin_ou_nom_du_contrat_a_supprimer"
  ]
}
Notes :
- Chaque section (`contracts`, `updateStates`, `removeContracts`) est optionnelle.
- Dans `contracts`, tous les champs autres que `name` (et `type` pour une création) sont optionnels : les valeurs omises conservent l'existant.
- Dans `updateStates`, les clés omises dans `states` ne sont pas écrasées ; utilise `"applyToAll": true` uniquement pour cibler tous les contrats du périmètre sans autre filtre.
''';

  /// Convertit une chaîne souple en [ContractStage] (`design`, `validation`,
  /// `code`, `delivery`), ou `null` si inconnue.
  static ContractStage? parseStage(Object? raw) {
    if (raw is! String) return null;
    final norm = _fold(raw);
    return switch (norm) {
      'design' || 'conception' => ContractStage.design,
      'validation' || 'validate' || 'valide' => ContractStage.validation,
      'code' || 'dev' || 'implementation' || 'implement' => ContractStage.code,
      'delivery' ||
      'livraison' ||
      'deploy' ||
      'deploiement' ||
      'integration' => ContractStage.delivery,
      _ => null,
    };
  }

  /// Convertit une chaîne souple en [ContractStatus] (`pending`, `inProgress`,
  /// `done`), ou `null` si inconnue.
  static ContractStatus? parseStatus(Object? raw) {
    if (raw is! String) return null;
    final norm = _fold(raw).replaceAll('-', '_').replaceAll(' ', '_');
    return switch (norm) {
      'pending' ||
      'todo' ||
      'a_faire' ||
      'afaire' ||
      'non_demarre' ||
      'none' => ContractStatus.pending,
      'inprogress' ||
      'in_progress' ||
      'en_cours' ||
      'encours' ||
      'wip' ||
      'progress' => ContractStatus.inProgress,
      'done' ||
      'termine' ||
      'completed' ||
      'complete' ||
      'valide' ||
      'validated' ||
      'finished' => ContractStatus.done,
      _ => null,
    };
  }

  /// Extrait une table partielle `Map<ContractStage, ContractStatus>` depuis un
  /// objet JSON souple. Lève une [FormatException] si une clé ou valeur est invalide.
  static Map<ContractStage, ContractStatus> parsePartialStates(Object? raw) {
    if (raw == null) return const <ContractStage, ContractStatus>{};
    if (raw is! Map) {
      throw const FormatException(
        'Le champ "states" doit être un objet JSON {design|validation|code|delivery: pending|inProgress|done}.',
      );
    }
    final parsed = <ContractStage, ContractStatus>{};
    for (final entry in raw.entries) {
      final stage = parseStage(entry.key?.toString());
      if (stage == null) {
        throw FormatException(
          'Étape d’état inconnue : "${entry.key}". Valeurs attendues : design, validation, code, delivery.',
        );
      }
      final status = parseStatus(entry.value?.toString());
      if (status == null) {
        throw FormatException(
          'Statut d’état inconnu pour ${stage.name} : "${entry.value}". Valeurs attendues : pending, inProgress, done.',
        );
      }
      parsed[stage] = status;
    }
    return parsed;
  }

  /// Résout un identifiant, code ou nom de service backend du domaine.
  /// Retourne `(matched: true, serviceId: null)` pour `"global"` ou `""`.
  static ({bool matched, String? serviceId}) resolveServiceRef(
    Object? raw,
    List<Microservice> backendServices,
  ) {
    if (raw == null) return (matched: true, serviceId: null);
    final text = raw.toString().trim();
    if (text.isEmpty) return (matched: true, serviceId: null);
    final folded = _fold(text);
    if (folded == 'global' ||
        folded == 'domaine global' ||
        folded == 'domaine applicatif global' ||
        folded == 'shared' ||
        folded == 'partage' ||
        folded == 'none' ||
        folded == 'null') {
      return (matched: true, serviceId: null);
    }
    for (final svc in backendServices) {
      if (svc.id == text ||
          svc.serviceCode.toLowerCase() == text.toLowerCase() ||
          _fold(svc.name) == folded) {
        return (matched: true, serviceId: svc.id);
      }
    }
    return (matched: false, serviceId: null);
  }

  /// Construit le prompt complet d'un tour IA pour la page « Modèles & Contrats ».
  static String buildTurnPrompt({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required BusinessObjectModelPreferences modelPreferences,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    String? selectedServiceId,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
    GlossaryGovernanceCatalog? glossaryGovernance,
    AdrCatalog? adrCatalog,
    DomainSpecDriftReport? specDriftReport,
    int maxHistoryEntries = 10,
  }) {
    final contracts = domain.contracts ?? DomainContracts.empty;
    final backendServices = catalog.backendServicesForDomain(domain.id);
    final serviceById = <String, Microservice>{
      for (final s in backendServices) s.id: s,
    };
    final selectedService = selectedServiceId == null
        ? null
        : serviceById[selectedServiceId];
    final totalEntries = contracts.groups.fold<int>(
      0,
      (sum, g) => sum + g.children.length,
    );

    final buf = StringBuffer()
      ..writeln(
        'CONTEXTE : CATALOGUE « MODÈLES & CONTRATS » DU DOMAINE APPLICATIF '
        '« ${domain.name} » (${domain.domainCode}) — '
        '${contracts.groups.length} rubrique(s), $totalEntries contrat(s)',
      )
      ..writeln(
        SpecPromptBuilder.questioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );

    if (domain.description.trim().isNotEmpty) {
      buf.writeln('\nDESCRIPTION DU DOMAINE : ${domain.description.trim()}');
    }

    buf
      ..writeln()
      ..writeln(
        selectedService == null
            ? 'FILTRE SERVICE ACTIF : Domaine applicatif global (tous les contrats affichés)'
            : 'FILTRE SERVICE ACTIF : « ${selectedService.name} » '
                  '(id: ${selectedService.id}, code: ${selectedService.serviceCode}, '
                  'type: ${selectedService.kind.name}) — par défaut rattache les nouveaux contrats à ce service.',
      );

    buf
      ..writeln()
      ..writeln('SERVICES BACKEND DU DOMAINE :');
    if (backendServices.isEmpty) {
      buf.writeln('(aucun service backend configuré — utilise service: null)');
    } else {
      for (final svc in backendServices) {
        buf.writeln(
          '- id: "${svc.id}" | code: "${svc.serviceCode}" | nom: "${svc.name}" | type: ${svc.kind.name}',
        );
      }
    }

    buf
      ..writeln()
      ..writeln(modelPreferences.toPromptDirective());

    final glossaryBlock = SpecPromptBuilder.companyGlossaryBlock(
      companyGlossary,
    );
    if (glossaryBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(glossaryBlock);
    }

    final govBlock = SpecPromptBuilder.glossaryGovernanceBlock(
      glossaryGovernance,
    );
    if (govBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(govBlock);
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

    if (specDriftReport != null && specDriftReport.hasAnyDrift) {
      buf
        ..writeln()
        ..writeln(
          'DÉRIVE AMONT SPEC ↔ DESIGN DÉTECTÉE : '
          '${specDriftReport.driftedContractsCount} contrat(s) modifié(s) / '
          '${specDriftReport.linkedSpecRefDrifts.length} référence(s) Spec modifiée(s) :',
        );
      for (final drifted in specDriftReport.driftedContracts.take(20)) {
        buf.writeln(
          '- ${drifted.entryName} (${drifted.status.label}) : ${drifted.summary}',
        );
      }
    }

    final resolvedVos = catalog.resolvedValueObjectsForDomain(domain.id);
    if (resolvedVos.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'VALUE OBJECTS DISPONIBLES (${resolvedVos.length}) : '
          '${resolvedVos.take(30).map((v) => v.spec.technicalName).join(', ')}',
        );
    }

    if (activeProject != null) {
      buf
        ..writeln()
        ..writeln(
          'PROJET SPEC ACTIF : « ${activeProject.name} » '
          '(${activeProject.businessObjects.length} objet(s) métier, '
          '${activeProject.businessRules.length} RG).',
        );
      if (activeProject.businessObjects.isNotEmpty) {
        buf.writeln(
          'Objets Spec : ${activeProject.businessObjects.take(25).map((o) => '${o.technicalName} (${o.name})').join(', ')}',
        );
      }
    }

    final catalogSnapshot = <String, Object?>{
      'groups': [
        for (final group in contracts.groups)
          <String, Object?>{
            'name': group.name,
            'count': group.children.length,
            'entries': [
              for (final entry in group.children)
                _entrySnapshotJson(
                  contracts: contracts,
                  entry: entry,
                  serviceById: serviceById,
                  drift: specDriftReport?.driftForEntry(entry.id),
                ),
            ],
          },
      ],
    };

    buf
      ..writeln()
      ..writeln('ÉTAT ACTUEL DU CATALOGUE « MODÈLES & CONTRATS » (JSON) :')
      ..writeln(const JsonEncoder.withIndent('  ').convert(catalogSnapshot));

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

  static Map<String, Object?> _entrySnapshotJson({
    required DomainContracts contracts,
    required JsonNode entry,
    required Map<String, Microservice> serviceById,
    ContractSpecDrift? drift,
  }) {
    final detail = contracts.details[entry.id] ?? ContractDetails.defaults;
    final obj = contracts.objects[entry.id];
    final domainLayerCount = contracts.domainLayerFor(entry).totalItemsCount;
    final rulesCount = contracts.businessRulesFor(entry).length;
    final svc = detail.serviceId == null ? null : serviceById[detail.serviceId];
    return <String, Object?>{
      'id': entry.id,
      'path': entry.path,
      'name': entry.name,
      'type': entry.type,
      if (detail.title.isNotEmpty) 'title': detail.title,
      'version': detail.version,
      if (detail.serviceId != null)
        'service': svc != null ? '${svc.name} (${svc.serviceCode})' : detail.serviceId,
      'states': <String, String>{
        for (final stage in ContractStage.values)
          stage.name: (detail.states[stage] ?? ContractStatus.pending).name,
      },
      'attributeCount': obj?.totalAttributeCount ?? 0,
      if (rulesCount > 0) 'businessRuleCount': rulesCount,
      if (HexagonalDomainLayerSpec.isEligibleType(entry.type))
        'domainLayerItemsCount': domainLayerCount,
      if (drift != null && drift.hasDrift) 'specDrift': drift.summary,
    };
  }

  /// Applique une mise à jour ciblée ou en masse des états (et optionnellement
  /// de la version et/ou du service backend) sur [document].
  ///
  /// Utilisé à la fois par `applyPatch` (`updateStates`), par l'outil IA
  /// `update_domain_contract_states` et par l'action rapide UI de changement d'état.
  static DomainContractsStateUpdateResult applyStateUpdates(
    DomainContracts document, {
    List<String> contractRefs = const <String>[],
    String? matchGroup,
    String? matchType,
    Object? matchService,
    bool hasMatchService = false,
    bool applyToAll = false,
    Map<ContractStage, ContractStatus> states =
        const <ContractStage, ContractStatus>{},
    String? version,
    Object? serviceRef,
    bool hasServiceUpdate = false,
    List<Microservice> backendServices = const <Microservice>[],
  }) {
    final trimmedVersion = version?.trim();
    if (trimmedVersion != null &&
        trimmedVersion.isNotEmpty &&
        !ContractDetails.versionPattern.hasMatch(trimmedVersion)) {
      throw FormatException(
        'Version sémantique invalide : "$trimmedVersion" (format attendu : x.y.z).',
      );
    }

    String? resolvedNextServiceId;
    if (hasServiceUpdate) {
      final resolved = resolveServiceRef(serviceRef, backendServices);
      if (!resolved.matched) {
        throw FormatException(
          'Service backend introuvable dans le domaine : "$serviceRef".',
        );
      }
      resolvedNextServiceId = resolved.serviceId;
    }

    String? filterServiceId;
    var filterServiceGlobalOnly = false;
    if (hasMatchService) {
      final resolved = resolveServiceRef(matchService, backendServices);
      if (!resolved.matched) {
        return DomainContractsStateUpdateResult(
          document: document,
          updatedEntries: const [],
          notFoundRefs: [matchService.toString()],
        );
      }
      if (resolved.serviceId == null) {
        filterServiceGlobalOnly = true;
      } else {
        filterServiceId = resolved.serviceId;
      }
    }

    final normalizedGroup = matchGroup?.trim().toLowerCase();
    final normalizedType = matchType?.trim().toLowerCase();
    final hasAnyBulkFilter =
        (normalizedGroup != null && normalizedGroup.isNotEmpty) ||
        (normalizedType != null && normalizedType.isNotEmpty) ||
        hasMatchService ||
        applyToAll;

    final targets = <JsonNode>[];
    final seenIds = <String>{};
    final notFound = <String>[];

    if (contractRefs.isNotEmpty) {
      for (final rawRef in contractRefs) {
        final found = _findEntry(document, ref: rawRef);
        if (found == null) {
          notFound.add(rawRef);
        } else if (seenIds.add(found.id)) {
          targets.add(found);
        }
      }
    }

    if (hasAnyBulkFilter) {
      for (final group in document.groups) {
        if (normalizedGroup != null &&
            normalizedGroup.isNotEmpty &&
            group.name.toLowerCase() != normalizedGroup) {
          continue;
        }
        for (final entry in group.children) {
          if (normalizedType != null &&
              normalizedType.isNotEmpty &&
              entry.type.toLowerCase() != normalizedType) {
            continue;
          }
          if (hasMatchService) {
            final detail =
                document.details[entry.id] ?? ContractDetails.defaults;
            if (filterServiceGlobalOnly) {
              if (detail.serviceId != null) continue;
            } else if (detail.serviceId != filterServiceId) {
              continue;
            }
          }
          if (seenIds.add(entry.id)) {
            targets.add(entry);
          }
        }
      }
    }

    if (targets.isEmpty) {
      return DomainContractsStateUpdateResult(
        document: document,
        updatedEntries: const [],
        notFoundRefs: notFound,
      );
    }

    final nextDetails = Map<String, ContractDetails>.of(document.details);
    final updated = <({String id, String name, String path})>[];

    for (final node in targets) {
      final current = nextDetails[node.id] ?? ContractDetails.defaults;
      final mergedStates = states.isEmpty
          ? current.states
          : <ContractStage, ContractStatus>{...current.states, ...states};
      final next = current.copyWith(
        states: mergedStates,
        version: (trimmedVersion != null && trimmedVersion.isNotEmpty)
            ? trimmedVersion
            : current.version,
        serviceId: hasServiceUpdate ? resolvedNextServiceId : current.serviceId,
        clearServiceId: hasServiceUpdate && resolvedNextServiceId == null,
      );
      if (next != current) {
        nextDetails[node.id] = next;
        updated.add((id: node.id, name: node.name, path: node.path));
      }
    }

    if (updated.isEmpty) {
      return DomainContractsStateUpdateResult(
        document: document,
        updatedEntries: const [],
        notFoundRefs: notFound,
      );
    }

    final patched = document.patch(document.source, nextDetails);
    return DomainContractsStateUpdateResult(
      document: patched,
      updatedEntries: updated,
      notFoundRefs: notFound,
    );
  }

  /// Applique un `specPatch` complet sur le catalogue [document].
  static DomainContractsPatchResult applyPatch(
    DomainContracts document, {
    required Map<String, Object?> patch,
    List<Microservice> backendServices = const <Microservice>[],
    String? defaultServiceId,
    GlossaryGovernanceCatalog? glossaryGovernance,
    String domainId = '',
    String domainName = '',
  }) {
    var working = document;
    var added = 0;
    var updated = 0;
    var removed = 0;
    var stateUpdated = 0;

    // 1. Suppressions
    final rawRemove = patch['removeContracts'];
    if (rawRemove is List) {
      for (final item in rawRemove) {
        final ref = item?.toString().trim() ?? '';
        if (ref.isEmpty) continue;
        final existing = _findEntry(working, ref: ref);
        if (existing == null || existing.parent == null) continue;
        final nextSource = _removeEntryFromYaml(
          working.source,
          existing.parent!.name,
          existing.name,
        );
        if (nextSource != working.source) {
          working = working.patch(nextSource);
          removed++;
        }
      }
    }

    // 2. Créations / mises à jour / renommages / déplacements
    final rawContracts = patch['contracts'];
    if (rawContracts is List) {
      for (final rawItem in rawContracts) {
        if (rawItem is! Map) continue;
        final item = Map<String, Object?>.from(rawItem);
        final idRef = (item['id'] as String?)?.trim() ?? '';
        final prevName = (item['previousName'] as String?)?.trim() ?? '';
        final rawName = (item['name'] as String?)?.trim() ?? '';
        final rawGroup = (item['group'] as String?)?.trim() ?? '';
        final rawType = (item['type'] as String?)?.trim().toLowerCase() ?? '';

        final existing =
            (idRef.isNotEmpty ? working.entryById(idRef) : null) ??
            (prevName.isNotEmpty
                ? _findEntry(working, ref: prevName, preferredGroup: rawGroup)
                : null) ??
            (rawName.isNotEmpty
                ? _findEntry(working, ref: rawName, preferredGroup: rawGroup)
                : null);

        final targetName = rawName.isNotEmpty
            ? rawName
            : (existing?.name ?? '');
        if (targetName.isEmpty) {
          throw const FormatException(
            'Chaque entrée de "contracts" doit renseigner un nom non vide.',
          );
        }

        final targetType = rawType.isNotEmpty
            ? rawType
            : (existing?.type ?? _inferDefaultTypeForGroup(rawGroup));
        if (!DomainContracts.types.contains(targetType)) {
          throw FormatException(
            'Type DSL invalide pour "$targetName" : "$targetType". '
            'Attendu parmi : ${DomainContracts.types.join(', ')}.',
          );
        }

        final targetGroup = rawGroup.isNotEmpty
            ? rawGroup
            : (existing?.parent?.name ?? _defaultGroupForType(targetType));

        // Garde Gouvernance Glossaire lors d'une création ou d'un renommage.
        final isNewOrRenamed =
            existing == null || existing.name != targetName;
        if (isNewOrRenamed &&
            glossaryGovernance != null &&
            glossaryGovernance.policy.enforceOnCreateAndRename &&
            glossaryGovernance.activeRulesCount > 0 &&
            glossaryGovernance.policy.coversScope(
              GlossaryModelingScope.designContractsModels,
            )) {
          final check = GlossaryGovernanceAnalyzer.checkIdentifier(
            catalog: glossaryGovernance,
            identifier: targetName,
            scope: GlossaryModelingScope.designContractsModels,
            targetKind: GlossaryTargetKind.designContractEntryName,
            domainId: domainId.isEmpty ? null : domainId,
            domainName: domainName.isEmpty ? null : domainName,
          );
          if (check.hasBlockingViolation) {
            final v = check.violations.first;
            throw FormatException(
              'Gouvernance Glossaire sur "$targetName" : ${v.explanation}'
              '${v.canAutoRemediate ? ' Suggestion : « ${v.suggestedReplacement} ».' : ''}',
            );
          }
        }

        final previousId = existing?.id;
        final previousDetail = previousId != null
            ? (working.details[previousId] ?? ContractDetails.defaults)
            : ContractDetails(
                serviceId: (defaultServiceId?.trim().isNotEmpty ?? false)
                    ? defaultServiceId!.trim()
                    : null,
              );
        final previousObject = previousId != null
            ? working.objects[previousId]
            : null;
        final previousChat = previousId != null
            ? working.chats[previousId]
            : null;
        final previousDomainLayer = previousId != null
            ? working.domainLayers[previousId]
            : null;
        final previousDomainLayerChat = previousId != null
            ? working.domainLayerChats[previousId]
            : null;
        final previousRules = previousId != null
            ? working.businessRules[previousId]
            : null;

        final hasTitle = item.containsKey('title') && item['title'] != null;
        final nextTitle = hasTitle
            ? (item['title'] as String).trim()
            : previousDetail.title;

        final hasVersion =
            item.containsKey('version') &&
            item['version'] != null &&
            item['version'].toString().trim().isNotEmpty;
        final nextVersion = hasVersion
            ? item['version'].toString().trim()
            : previousDetail.version;
        if (!ContractDetails.versionPattern.hasMatch(nextVersion)) {
          throw FormatException(
            'Version invalide pour "$targetName" : "$nextVersion" (format attendu : x.y.z).',
          );
        }

        final hasServiceKey =
            item.containsKey('service') || item.containsKey('serviceId');
        var nextServiceId = previousDetail.serviceId;
        if (hasServiceKey) {
          final rawService = item.containsKey('service')
              ? item['service']
              : item['serviceId'];
          final resolved = resolveServiceRef(rawService, backendServices);
          if (!resolved.matched) {
            throw FormatException(
              'Service backend inconnu pour "$targetName" : "$rawService".',
            );
          }
          nextServiceId = resolved.serviceId;
        }

        final partialStates = item.containsKey('states') && item['states'] != null
            ? parsePartialStates(item['states'])
            : const <ContractStage, ContractStatus>{};
        final nextStates = partialStates.isEmpty
            ? previousDetail.states
            : <ContractStage, ContractStatus>{
                ...previousDetail.states,
                ...partialStates,
              };

        final nextDetail = previousDetail.copyWith(
          title: nextTitle,
          version: nextVersion,
          states: nextStates,
          serviceId: nextServiceId,
          clearServiceId: nextServiceId == null,
        );

        final hasDescription =
            item.containsKey('description') && item['description'] != null;
        final nextDescription = hasDescription
            ? item['description'].toString().trim()
            : null;

        if (existing == null) {
          final nextSource = _upsertEntryInYaml(
            working.source,
            targetGroup,
            targetName,
            targetType,
          );
          working = working.patch(nextSource, null, defaultServiceId);
          final createdNode = _findEntry(
            working,
            ref: '$targetGroup.$targetName',
          );
          if (createdNode != null) {
            working = working.patch(working.source, {
              ...working.details,
              createdNode.id: nextDetail,
            });
            if (nextDescription != null && nextDescription.isNotEmpty) {
              working = working.withModel(
                createdNode.id,
                object: working
                    .objectFor(createdNode)
                    .copyWith(description: nextDescription),
              );
            }
          }
          added++;
        } else {
          final sameGroup = existing.parent?.name == targetGroup;
          final sameName = existing.name == targetName;
          final sameType = existing.type == targetType;

          if (sameGroup && sameName && sameType) {
            if (nextDetail != previousDetail) {
              working = working.patch(working.source, {
                ...working.details,
                existing.id: nextDetail,
              });
              updated++;
            }
          } else if (sameGroup && sameName && !sameType) {
            working = working.edit(existing, targetType, nextDetail);
            updated++;
          } else {
            var nextSource = working.source;
            if (sameGroup && !sameName) {
              nextSource = _renameEntryInYaml(
                nextSource,
                targetGroup,
                existing.name,
                targetName,
                targetType,
              );
            } else {
              nextSource = _removeEntryFromYaml(
                nextSource,
                existing.parent!.name,
                existing.name,
              );
              nextSource = _upsertEntryInYaml(
                nextSource,
                targetGroup,
                targetName,
                targetType,
              );
            }
            working = working.patch(nextSource);
            final movedNode = _findEntry(
              working,
              ref: '$targetGroup.$targetName',
            );
            if (movedNode != null) {
              working = working.patch(working.source, {
                ...working.details,
                movedNode.id: nextDetail,
              });
              // Si le renommage/déplacement a généré un nouvel ID, migrer les
              // données riches associées afin qu'aucun attribut ni règle ne soit perdu.
              if (movedNode.id != previousId) {
                if (previousObject != null || previousChat != null) {
                  working = working.withModel(
                    movedNode.id,
                    object: previousObject?.copyWith(
                      id: movedNode.id,
                      technicalName: DomainContracts.technicalNameOf(movedNode),
                    ),
                    chat: previousChat,
                  );
                }
                if (previousDomainLayer != null ||
                    previousDomainLayerChat != null) {
                  working = working.withDomainLayer(
                    movedNode.id,
                    layer: previousDomainLayer,
                    chat: previousDomainLayerChat,
                  );
                }
                if (previousRules != null && previousRules.isNotEmpty) {
                  working = working.withBusinessRules(
                    movedNode.id,
                    previousRules,
                  );
                }
              }
            }
            updated++;
          }

          if (nextDescription != null) {
            final currentNode =
                _findEntry(working, ref: '$targetGroup.$targetName') ??
                working.entryById(existing.id);
            if (currentNode != null) {
              final currentObj = working.objectFor(currentNode);
              if (currentObj.description != nextDescription) {
                working = working.withModel(
                  currentNode.id,
                  object: currentObj.copyWith(description: nextDescription),
                );
                if (sameGroup &&
                    sameName &&
                    sameType &&
                    nextDetail == previousDetail) {
                  updated++;
                }
              }
            }
          }
        }
      }
    }

    // 3. Mises à jour ciblées ou en masse des états / versions / services
    final rawStateUpdates = patch['updateStates'];
    if (rawStateUpdates is List) {
      for (final rawRule in rawStateUpdates) {
        if (rawRule is! Map) continue;
        final rule = Map<String, Object?>.from(rawRule);
        final refs = <String>[
          if (rule['contract'] is String &&
              (rule['contract'] as String).trim().isNotEmpty)
            (rule['contract'] as String).trim(),
          if (rule['contracts'] is List)
            for (final c in rule['contracts'] as List)
              if (c != null && c.toString().trim().isNotEmpty)
                c.toString().trim(),
        ];
        final states = rule['states'] != null
            ? parsePartialStates(rule['states'])
            : const <ContractStage, ContractStatus>{};
        final version = (rule['version'] as String?)?.trim();
        final hasServiceUpdate =
            rule.containsKey('service') || rule.containsKey('serviceId');
        final serviceRef = rule.containsKey('service')
            ? rule['service']
            : rule['serviceId'];
        final hasMatchService =
            rule.containsKey('matchService') &&
            rule['matchService'] != null &&
            rule['matchService'].toString().trim().isNotEmpty;

        final result = applyStateUpdates(
          working,
          contractRefs: refs,
          matchGroup: (rule['matchGroup'] as String?)?.trim(),
          matchType: (rule['matchType'] as String?)?.trim(),
          matchService: rule['matchService'],
          hasMatchService: hasMatchService,
          applyToAll: rule['applyToAll'] == true,
          states: states,
          version: version,
          serviceRef: serviceRef,
          hasServiceUpdate: hasServiceUpdate,
          backendServices: backendServices,
        );
        working = result.document;
        stateUpdated += result.updatedCount;
      }
    }

    final parts = <String>[
      if (added > 0) '$added contrat(s) ajouté(s)',
      if (updated > 0) '$updated contrat(s) mis à jour',
      if (stateUpdated > 0) '$stateUpdated état(s) modifié(s)',
      if (removed > 0) '$removed contrat(s) supprimé(s)',
    ];

    return DomainContractsPatchResult(
      document: working,
      summary: parts.join(' · '),
      addedContracts: added,
      updatedContracts: updated,
      removedContracts: removed,
      stateUpdatedContracts: stateUpdated,
    );
  }

  static JsonNode? _findEntry(
    DomainContracts document, {
    required String ref,
    String? preferredGroup,
  }) {
    final trimmed = ref.trim();
    if (trimmed.isEmpty) return null;

    final byId = document.entryById(trimmed);
    if (byId != null) return byId;

    final lower = trimmed.toLowerCase();
    // Correspondance exacte sur le chemin `rubrique.nom`
    for (final group in document.groups) {
      for (final node in group.children) {
        if (node.path.toLowerCase() == lower) return node;
      }
    }

    // Correspondance sur la rubrique préférée si précisée
    if (preferredGroup != null && preferredGroup.trim().isNotEmpty) {
      final prefLower = preferredGroup.trim().toLowerCase();
      for (final group in document.groups) {
        if (group.name.toLowerCase() != prefLower) continue;
        for (final node in group.children) {
          if (node.name.toLowerCase() == lower) return node;
        }
      }
    }

    // Correspondance sur le nom ou le titre métier
    final folded = _fold(trimmed);
    for (final group in document.groups) {
      for (final node in group.children) {
        if (node.name.toLowerCase() == lower) return node;
      }
    }
    for (final group in document.groups) {
      for (final node in group.children) {
        final title = document.details[node.id]?.title.trim() ?? '';
        if (title.isNotEmpty && _fold(title) == folded) return node;
      }
    }
    return null;
  }

  static String _defaultGroupForType(String type) => switch (type) {
    'model' || 'part' => 'models',
    'component' => 'components',
    'eventxpayloaddto' || 'eventxenvelopedto' => 'message',
    _ => 'dto',
  };

  static String _inferDefaultTypeForGroup(String group) =>
      switch (group.trim().toLowerCase()) {
        'models' => 'model',
        'components' => 'component',
        'message' || 'messages' => 'eventxpayloaddto',
        'dto' || 'dtos' => 'xresponsedto',
        _ => 'model',
      };

  static String _upsertEntryInYaml(
    String source,
    String groupName,
    String entryName,
    String type,
  ) {
    final normalized = source.replaceAll('\r\n', '\n');
    final root = loadYamlNode(normalized);
    if (root is YamlMap) {
      YamlScalar? groupKey;
      YamlNode? groupValue;
      for (final e in root.nodes.entries) {
        if (e.key is YamlScalar && '${(e.key as YamlScalar).value}' == groupName) {
          groupKey = e.key as YamlScalar;
          groupValue = e.value;
          break;
        }
      }

      if (groupKey != null && groupValue != null) {
        if (groupValue is YamlMap) {
          // Entrée déjà présente dans cette rubrique -> remplace uniquement le type.
          for (final e in groupValue.nodes.entries) {
            if (e.key is YamlScalar &&
                '${(e.key as YamlScalar).value}' == entryName) {
              final valueSpan = e.value.span;
              return normalized.replaceRange(
                valueSpan.start.offset,
                valueSpan.end.offset,
                type,
              );
            }
          }
          // Rubrique existante avec enfants -> insère après la dernière entrée.
          if (groupValue.nodes.isNotEmpty) {
            final lastEntry = groupValue.nodes.entries.last;
            final firstKey = groupValue.nodes.keys.first as YamlScalar;
            final indentCount = firstKey.span.start.column;
            final indent = indentCount > 0 ? ' ' * indentCount : '  ';
            final lineEnd = _endOfLineOffset(
              normalized,
              lastEntry.value.span.end.offset,
            );
            return normalized.replaceRange(
              lineEnd,
              lineEnd,
              '\n$indent$entryName: $type',
            );
          }
        }
        // Rubrique existante mais vide (ex. `models:`).
        final lineEnd = _endOfLineOffset(normalized, groupKey.span.end.offset);
        return normalized.replaceRange(
          lineEnd,
          lineEnd,
          '\n  $entryName: $type',
        );
      }
    }

    final suffix = normalized.isEmpty
        ? '$groupName:\n  $entryName: $type\n'
        : '${normalized.endsWith('\n') ? '' : '\n'}\n$groupName:\n  $entryName: $type\n';
    return '$normalized$suffix';
  }

  static String _renameEntryInYaml(
    String source,
    String groupName,
    String oldName,
    String newName,
    String newType,
  ) {
    final normalized = source.replaceAll('\r\n', '\n');
    final root = loadYamlNode(normalized);
    if (root is YamlMap) {
      final groupNode = root.nodes[groupName];
      if (groupNode is YamlMap) {
        for (final e in groupNode.nodes.entries) {
          if (e.key is YamlScalar &&
              '${(e.key as YamlScalar).value}' == oldName) {
            final keySpan = (e.key as YamlScalar).span;
            final valSpan = e.value.span;
            return normalized.replaceRange(
              keySpan.start.offset,
              valSpan.end.offset,
              '$newName: $newType',
            );
          }
        }
      }
    }
    return _upsertEntryInYaml(
      _removeEntryFromYaml(normalized, groupName, oldName),
      groupName,
      newName,
      newType,
    );
  }

  static String _removeEntryFromYaml(
    String source,
    String groupName,
    String entryName,
  ) {
    final normalized = source.replaceAll('\r\n', '\n');
    final root = loadYamlNode(normalized);
    if (root is! YamlMap) return normalized;
    final groupNode = root.nodes[groupName];
    if (groupNode is! YamlMap) return normalized;
    for (final e in groupNode.nodes.entries) {
      if (e.key is YamlScalar && '${(e.key as YamlScalar).value}' == entryName) {
        final keyOffset = (e.key as YamlScalar).span.start.offset;
        final valEndOffset = e.value.span.end.offset;
        final lineStart = _startOfLineOffset(normalized, keyOffset);
        var lineEnd = _endOfLineOffset(normalized, valEndOffset);
        if (lineEnd < normalized.length && normalized[lineEnd] == '\n') {
          lineEnd++;
        }
        return normalized.replaceRange(lineStart, lineEnd, '');
      }
    }
    return normalized;
  }

  static int _startOfLineOffset(String text, int offset) {
    final clamped = offset.clamp(0, text.length);
    final prevNl = text.lastIndexOf('\n', clamped > 0 ? clamped - 1 : 0);
    return prevNl < 0 ? 0 : prevNl + 1;
  }

  static int _endOfLineOffset(String text, int offset) {
    final clamped = offset.clamp(0, text.length);
    final nextNl = text.indexOf('\n', clamped);
    return nextNl < 0 ? text.length : nextNl;
  }

  static String _fold(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll('é', 'e')
      .replaceAll('è', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('ë', 'e')
      .replaceAll('à', 'a')
      .replaceAll('â', 'a')
      .replaceAll('ä', 'a')
      .replaceAll('î', 'i')
      .replaceAll('ï', 'i')
      .replaceAll('ô', 'o')
      .replaceAll('ö', 'o')
      .replaceAll('ù', 'u')
      .replaceAll('û', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ç', 'c');
}
