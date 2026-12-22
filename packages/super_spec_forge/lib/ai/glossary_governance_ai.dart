/// Contrat IA, construction de prompts et application de patches pour la
/// Gouvernance Glossaire Design ([GlossaryGovernanceAiAgent]).
///
/// Détecte les synonymes toxiques sémantiques non encore déclarés dans les
/// objets métiers, attributs, modèles DSL et Value Objects du workspace, et
/// propose des règles morphologiques (terme canonique, synonymes toxiques,
/// radicaux/conjugaisons, composés autorisés et exceptions par Bounded Context).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/business_object_model_preferences.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/glossary_governance.dart';
import '../models/spec_stage_chat.dart';
import '../services/glossary_governance_analyzer.dart';
import 'spec_app_tools.dart';

/// Orchestre les instructions système, prompts et patches IA de la Gouvernance Glossaire.
abstract final class GlossaryGovernanceAiAgent {
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames = <String>{
    'list_workspace_projects',
    'search_across_projects',
    'semantic_search_workspace',
    'find_similar_workspace_items',
    'get_context_map_overview',
    'list_design_domain_models',
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
  };

  /// Outils en lecture seule supplémentaires lorsqu'un projet Spec est actif.
  static const Set<String> projectToolNames = <String>{
    'get_lexicon_and_synonyms',
    'inspect_business_object',
  };

  /// Ensemble complet des outils déclarables pour l'agent de gouvernance.
  static const Set<String> toolNames = <String>{
    ...workspaceToolNames,
    ...projectToolNames,
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte Gouvernance Glossaire (contrats & modèles).
  static const String systemInstruction = '''
Tu es l’« Architecte Gouvernance Glossaire & Contrats de Service » de SuperSpecForge.
Contrairement au Glossaire d'entreprise (orienté métier), tu gouvernes ici le **vocabulaire technique et de contrat de service** utilisé dans la modélisation des objets métiers, attributs, champs DSL et Value Objects afin d’**empêcher les synonymes toxiques**.

Ta mission :
1. Auditer EXCLUSIVEMENT les **identifiants techniques du code et des contrats de service** (noms techniques d'objets ex. `FiscalYear`/`CostCenter`, attributs, relations, modèles DSL et noms techniques de Value Objects) dans la langue technique configurée (`attributeLanguage`, ex. English `en`) pour détecter les **synonymes toxiques non encore déclarés** (ex. `price`/`cost`/`tarif` vs `amount`, `client`/`buyer`/`tiers` vs `customer`, `dateCreation`/`tsCreate` vs `createdAt`, `libelle`/`intitule` vs `label`, variantes FR/EN mélangées dans le code).
   - IMPORTANT — Séparation des langues : les **libellés / titres métier humains** (`contentLanguage`, ex. Français « Exercice fiscal », « Centre de coûts », « Montant monétaire ») sont autorisés et gouvernés par le Glossaire métier d'entreprise ; ne les confonds JAMAIS avec les noms techniques du code et ne propose JAMAIS de mélanger de l'anglais dans un libellé français (ex. ne jamais remplacer « Centre de coûts » par « Centre de amounts »).
2. Proposer des règles précises exploitant le moteur morphologique de SpecForge :
   - `canonicalTerm` : terme technique canonique unique (ex. `amount`, `customer`, `createdAt`, `invoice`).
   - `toxicSynonyms` : liste des synonymes toxiques à interdire (le moteur détecte automatiquement camelCase/snake_case, préfixes, suffixes, pluriels et conjugaisons FR/EN).
   - `toxicStems` : radicaux explicites si des conjugaisons/dérivations irrégulières doivent être captées (ex. `tarif`, `factur`, `achet`, `paie`).
   - `allowedCompounds` : composés techniques légitimes à ne PAS bloquer (ex. `clientIp`, `userAgent`).
   - `rationale` : explication concise du risque de dérive sémantique ou d'ambiguïté de contrat.
3. Gérer les **exceptions légitimes par Domaine applicatif ou Bounded Context** lorsqu'un homonyme ou terme hérité est justifié dans un contexte borné précis (ex. ACL vers un ERP externe).
4. En cas d'arbitrage ouvert entre plusieurs termes candidats (ex. garder `customer` ou `client`, français vs anglais), utilise "askUser" avec des options claires et une valeur "default" recommandée avant d'appliquer un "specPatch".

Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON).
Place impérativement la clé "message" EN PREMIER pour permettre le streaming en direct :
{
  "message": "Analyse sémantique structurée ou synthèse des règles proposées en français",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question d'arbitrage de contrat ?",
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
- Si tu poses des questions via "askUser", mets "specPatch": null (ou ne modifie que les règles incontestables) et fournis toujours des valeurs "default".
- Lorsque la demande ou l'arbitrage est clair, mets "askUser": null et fournis un "specPatch" complet et propre.
''';

  /// Guide statique décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR LA GOUVERNANCE GLOSSAIRE (CONTRATS & OBJETS MÉTIERS) :
{
  "policy": {
    "enforcementMode": "warn|block",
    "enforceOnCreateAndRename": true,
    "enforceOnPromotion": true,
    "morphology": {
      "splitIdentifiers": true,
      "ignoreAccentsAndCase": true,
      "detectPrefixes": true,
      "detectSuffixes": true,
      "detectPluralsAndConjugations": true,
      "customPrefixes": ["erp", "legacy"],
      "customSuffixes": ["ht", "ttc"]
    }
  },
  "rules": [
    {
      "id": "gg_amount",
      "canonicalTerm": "amount",
      "canonicalTypeHint": "Money VO",
      "toxicSynonyms": ["price", "cost", "prix", "cout", "tarif", "montant"],
      "toxicStems": ["tarif"],
      "allowedCompounds": ["priceListCode"],
      "matchStrategy": "morphological",
      "severity": "inherit",
      "rationale": "Unifie tous les montants monétaires dans les contrats de service sur `amount` (type Money VO).",
      "domainTag": "Finance",
      "owner": "Architecture",
      "enabled": true
    }
  ],
  "removeRuleIds": ["id_regle_a_supprimer"],
  "exceptions": [
    {
      "id": "gex_erp_client",
      "ruleId": "gg_customer",
      "termPattern": "client",
      "domainId": "",
      "boundedContextId": "",
      "contextLabel": "ERP Facturation",
      "justification": "Contrat sortant imposé par l'ERP historique.",
      "approvedBy": "Architecture"
    }
  ],
  "removeExceptionIds": ["id_exception_a_supprimer"]
}
Règles de fusion :
- "rules" fusionne par "id" (ou crée une règle si l'id n'existe pas encore).
- "exceptions" fusionne par "id".
- "policy" est optionnel : ne le renseigne que si l'utilisateur demande un changement de politique ou d'options morphologiques.
''';

  /// Construit le prompt utilisateur transmis à l'agent de Gouvernance Glossaire.
  static String buildTurnPrompt({
    required GlossaryGovernanceCatalog catalog,
    required GlossaryGovernanceReport report,
    required Map<String, Object?> vocabularySample,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    CompanyGlossary? companyGlossary,
    BusinessObjectModelPreferences? modelPreferences,
    DomainCatalog? domainCatalog,
    int maxHistoryEntries = 10,
  }) {
    const encoder = JsonEncoder.withIndent('  ');
    final snapshot = encoder.convert(catalog.toJson());
    final vocabJson = encoder.convert(vocabularySample);

    final violationsPreview = <Map<String, Object?>>[
      for (final v in report.violations.take(25))
        <String, Object?>{
          'identifier': v.identifier,
          'canonicalTerm': v.canonicalTerm,
          'matchedSynonym': v.matchedSynonym,
          'matchKind': v.matchKind.name,
          'suggestedReplacement': v.suggestedReplacement,
          'location': v.locationLabel,
          'blocking': v.isBlocking,
        },
    ];

    final recent = history.length <= maxHistoryEntries
        ? history
        : history.sublist(history.length - maxHistoryEntries);
    final historyText = recent.map((m) => m.toConversationEntry()).join('\n');

    final questioningRule = afterAskUserReply
        ? 'ARBITRAGE REÇU : "askUser": null obligatoire. Applique les réponses dans "specPatch".'
        : switch (questioningLevel) {
            VibeQuestioningLevel.none =>
              'QUESTIONNEMENT 0/4 : "askUser": null obligatoire. Produis directement "specPatch".',
            VibeQuestioningLevel.light =>
              'QUESTIONNEMENT 1/4 : Ne pose 1 à 2 questions via "askUser" que si un arbitrage critique est indispensable.',
            _ =>
              'QUESTIONNEMENT ÉQUILIBRÉ : Pose 2 à 4 questions ciblées via "askUser" uniquement en cas de choix d’arbitrage ouvert, sinon applique directement "specPatch".',
          };

    final buf = StringBuffer()
      ..writeln('CONTEXTE : GOUVERNANCE GLOSSAIRE DESIGN (CONTRATS & MODÈLES)')
      ..writeln(questioningRule)
      ..writeln()
      ..writeln('REGISTRE ACTUEL DE GOUVERNANCE GLOSSAIRE (JSON) :')
      ..writeln(snapshot)
      ..writeln()
      ..writeln(
        'SYNTHÈSE DU SCAN WORKSPACE : score=${report.complianceScore}/100, '
        'identifiants_scannés=${report.totalScannedIdentifiers}, '
        'violations=${report.violations.length} (bloquantes=${report.blockingCount}), '
        'exceptions_appliquées=${report.exemptedViolations.length}.',
      );

    if (violationsPreview.isNotEmpty) {
      buf
        ..writeln('APERÇU DES VIOLATIONS ACTUELLES :')
        ..writeln(encoder.convert(violationsPreview));
    }

    buf
      ..writeln()
      ..writeln('ÉCHANTILLON DU VOCABULAIRE MODÉLISÉ DANS LE WORKSPACE :')
      ..writeln(vocabJson);

    if (domainCatalog != null &&
        (domainCatalog.domains.isNotEmpty ||
            domainCatalog.boundedContexts.isNotEmpty)) {
      final domainsInfo = <Map<String, Object?>>[
        for (final d in domainCatalog.domains)
          <String, Object?>{'id': d.id, 'name': d.name, 'code': d.domainCode},
      ];
      final bcsInfo = <Map<String, Object?>>[
        for (final bc in domainCatalog.boundedContexts)
          <String, Object?>{
            'id': bc.id,
            'name': bc.name,
            if (bc.domainId.trim().isNotEmpty) 'domainId': bc.domainId,
          },
      ];
      buf
        ..writeln()
        ..writeln('DOMAINES APPLICATIFS & BOUNDED CONTEXTS DU WORKSPACE :')
        ..writeln(
          encoder.convert(<String, Object?>{
            'domains': domainsInfo,
            'boundedContexts': bcsInfo,
          }),
        );
    }

    if (modelPreferences != null) {
      buf
        ..writeln()
        ..writeln(
          'DICTIONNAIRE TECHNIQUE & MODÈLE ACTIF (RESPECTER STRICTEMENT LA LANGUE, LA CASSE ET LES RÈGLES *Id/*Ref/*Code/*Number/*At/*Date/is* POUR TOUTE PROPOSITION) :',
        )
        ..writeln(modelPreferences.toPromptDirective());
    }

    if (companyGlossary != null && companyGlossary.terms.isNotEmpty) {
      final businessTermsPreview = <Map<String, Object?>>[
        for (final t in companyGlossary.terms.take(25))
          <String, Object?>{
            'id': t.id,
            'term': t.term,
            if (t.technicalNameHint.isNotEmpty)
              'technicalNameHint': t.technicalNameHint,
            if (t.forbiddenTerms.isNotEmpty) 'forbiddenTerms': t.forbiddenTerms,
            if (t.domain.isNotEmpty) 'domain': t.domain,
          },
      ];
      buf
        ..writeln()
        ..writeln('GLOSSAIRE MÉTIER D’ENTREPRISE (RÉFÉRENCE COMPLÉMENTAIRE) :')
        ..writeln(encoder.convert(businessTermsPreview));
    }

    if (historyText.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('HISTORIQUE RÉCENT :')
        ..writeln(historyText);
    }

    buf
      ..writeln()
      ..writeln('DEMANDE UTILISATEUR :')
      ..writeln(userInput.trim());

    return buf.toString();
  }

  /// Applique un patch JSON `"specPatch"` sur [current] de manière immuable.
  static ({GlossaryGovernanceCatalog catalog, String summary}) applyPatch(
    GlossaryGovernanceCatalog current,
    Map<String, Object?> patch,
  ) {
    final now = DateTime.now().toUtc();
    var next = current;
    var addedRules = 0;
    var updatedRules = 0;
    var removedRules = 0;
    var addedExceptions = 0;
    var updatedExceptions = 0;
    var removedExceptions = 0;
    var policyUpdated = false;

    if (patch['policy'] is Map) {
      final rawPolicy = patch['policy'] as Map;
      final mergedMorph = rawPolicy['morphology'] is Map
          ? GlossaryMorphologyOptions.fromJson(<String, Object?>{
              ...next.policy.morphology.toJson(),
              for (final e in (rawPolicy['morphology'] as Map).entries)
                '${e.key}': e.value,
            })
          : next.policy.morphology;
      final mergedPolicy = GlossaryGovernancePolicy.fromJson(<String, Object?>{
        ...next.policy.toJson(),
        for (final e in rawPolicy.entries) '${e.key}': e.value,
        'morphology': mergedMorph.toJson(),
      });
      if (mergedPolicy != next.policy) {
        next = next.copyWith(policy: mergedPolicy, updatedAt: now);
        policyUpdated = true;
      }
    }

    if (patch['removeRuleIds'] is List) {
      for (final rawId in patch['removeRuleIds'] as List) {
        if (rawId is String && rawId.trim().isNotEmpty) {
          final before = next.rules.length;
          next = next.removeRule(rawId.trim(), now: now);
          if (next.rules.length < before) removedRules++;
        }
      }
    }

    if (patch['rules'] is List) {
      for (final item in patch['rules'] as List) {
        if (item is! Map) continue;
        final parsed = GlossaryToxicSynonymRule.fromJson(item);
        final existed = next.rules.any((r) => r.id == parsed.id);
        next = next.upsertRule(parsed, now: now);
        if (existed) {
          updatedRules++;
        } else {
          addedRules++;
        }
      }
    }

    if (patch['removeExceptionIds'] is List) {
      for (final rawId in patch['removeExceptionIds'] as List) {
        if (rawId is String && rawId.trim().isNotEmpty) {
          final before = next.exceptions.length;
          next = next.removeException(rawId.trim(), now: now);
          if (next.exceptions.length < before) removedExceptions++;
        }
      }
    }

    if (patch['exceptions'] is List) {
      for (final item in patch['exceptions'] as List) {
        if (item is! Map) continue;
        final parsed = GlossaryContextException.fromJson(item);
        final existed = next.exceptions.any((e) => e.id == parsed.id);
        next = next.upsertException(parsed, now: now);
        if (existed) {
          updatedExceptions++;
        } else {
          addedExceptions++;
        }
      }
    }

    final parts = <String>[];
    if (addedRules > 0) parts.add('+$addedRules règle(s)');
    if (updatedRules > 0) parts.add('$updatedRules règle(s) maj');
    if (removedRules > 0) parts.add('-$removedRules règle(s)');
    if (addedExceptions > 0) parts.add('+$addedExceptions exception(s)');
    if (updatedExceptions > 0) parts.add('$updatedExceptions exception(s) maj');
    if (removedExceptions > 0) parts.add('-$removedExceptions exception(s)');
    if (policyUpdated) parts.add('politique mise à jour');

    return (
      catalog: next,
      summary: parts.isEmpty
          ? 'Aucune modification appliquée.'
          : 'Gouvernance Glossaire mise à jour : ${parts.join(', ')}.',
    );
  }
}
