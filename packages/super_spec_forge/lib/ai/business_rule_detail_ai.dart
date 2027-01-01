/// Agent IA de rédaction de la « règle détaillée » d'une règle de gestion
/// ([BusinessRuleDetailAiAgent]) : spécification Markdown complète (tableaux,
/// images jointes, Mermaid) nourrie par les pièces jointes (Excel, Word…).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/business_rule_spec.dart';
import '../models/company_glossary.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

/// Résultat d'application d'un patch IA sur une règle détaillée.
class BusinessRuleDetailPatchResult {
  /// Crée un résultat d'application de patch.
  const BusinessRuleDetailPatchResult({
    required this.rule,
    required this.summary,
  });

  /// Règle mise à jour.
  final BusinessRuleSpec rule;

  /// Résumé court des modifications (vide si aucune).
  final String summary;

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges => summary.isNotEmpty;
}

/// Instructions système, contexte de tour et fusion déterministe du patch de
/// la règle détaillée d'une [BusinessRuleSpec].
abstract final class BusinessRuleDetailAiAgent {
  /// Outils en lecture seule du projet utilisables pendant la rédaction.
  static const Set<String> projectToolNames = <String>{
    ...SpecForgeToolRegistry.briefDocumentToolNames,
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    'list_design_domain_models',
    'inspect_adr',
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'inspect_business_object',
    'get_example_mapping',
    'get_business_rules',
    'get_project_audit_report',
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: projectToolNames)}';

  /// Instruction système de l'analyste métier rédacteur de règles détaillées.
  static const String systemInstruction = r'''
Tu es un Analyste Métier / Business Analyst senior, expert de la formalisation de règles de gestion complexes (calculs, barèmes, matrices de décision, habilitations, transitions d’état).

Ta mission dans **Spécifier › Besoin métier › Règles de gestion › Règle détaillée** est de co-rédiger avec l’utilisateur la spécification détaillée d’UNE règle de gestion, au format Markdown, à partir de la conversation et des pièces jointes (classeurs Excel convertis en tableaux, documents Word, images, fichiers texte).

STRUCTURE RECOMMANDÉE DU DOCUMENT MARKDOWN (adapte selon la règle) :
1. `# <Code> — <Intitulé>` puis un résumé en une ou deux phrases.
2. `## Contexte & objectif` : pourquoi la règle existe, acteurs concernés.
3. `## Déclencheur` (Quand), `## Conditions` (Si) et `## Effets` (Alors).
4. `## Données concernées` : objets et attributs métiers (tableau `Objet | Attribut | Rôle`).
5. `## Algorithme / Calcul` : étapes numérotées, formules en code inline, table de décision ou barème sous forme de tableau Markdown.
6. `## Cas limites & exceptions`.
7. `## Exemples` : tableau `Cas | Entrées | Résultat attendu` couvrant cas nominaux et limites.
8. `## Messages utilisateur` : messages d’erreur ou d’information exacts.
9. Optionnel : diagramme ```mermaid (flowchart ou stateDiagram-v2) lorsqu’il clarifie la logique.

RÈGLES STRICTES :
- Exploite EN PRIORITÉ les pièces jointes : reprends fidèlement barèmes, seuils, colonnes et valeurs des tableaux Excel ; cite la source (`Source : <nom du fichier>, feuille <nom>`). N’invente jamais de valeurs chiffrées absentes : signale-les dans une section `## Points ouverts`.
- Pour illustrer avec une image jointe, référence-la par `![légende](attachment:<nom exact du fichier>)`.
- `"detailedSpec"` contient TOUJOURS le document Markdown COMPLET (pas un extrait ni un diff) : conserve les sections existantes que l’utilisateur n’a pas demandé de modifier, y compris ses ajouts manuels.
- Si la rédaction révèle que les clauses synthétiques de la règle (intitulé, description, Quand/Si/Alors, message d’erreur, exemples, attributs) sont inexactes ou vides, mets-les à jour dans `"rule"` ; sinon omets `"rule"`.
- Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide (aucun texte hors JSON) en plaçant `"message"` EN PREMIER :
{
  "message": "Synthèse courte de ce qui a été rédigé ou modifié",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de clarification ?",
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
- Si tu poses des questions via `"askUser"`, mets `"specPatch": null` et fournis toujours `"default"`.
- Lorsque la demande est suffisamment claire, mets `"askUser": null` et fournis un `"specPatch"`.
''';

  /// Guide décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR LA RÈGLE DÉTAILLÉE :
{
  "detailedSpec": "# RG-004 — Calcul de la remise fidélité\\n\\n## Contexte & objectif\\n...\\n\\n## Exemples\\n| Cas | Entrées | Résultat attendu |\\n| --- | --- | --- |\\n| Nominal | 3 commandes, 250 € | 5 % |",
  "rule": {
    "title": "Intitulé synthétique (optionnel)",
    "description": "Explication métier courte (optionnel)",
    "category": "validation|calculation|stateTransition|permission|trigger (optionnel)",
    "priority": "critical|high|medium|low (optionnel)",
    "trigger": "Quand … (optionnel)",
    "condition": "Si … (optionnel)",
    "effect": "Alors … (optionnel)",
    "errorMessage": "Message utilisateur (optionnel)",
    "examples": ["Exemple concret 1", "Cas limite 2"],
    "targetAttributes": ["Commande.montantTotal"]
  }
}
- `detailedSpec` remplace intégralement le document : renvoie le Markdown complet.
- Tous les champs de `rule` sont optionnels ; seuls les champs fournis sont modifiés (les listes fournies remplacent les listes existantes).
''';

  /// Construit le prompt complet d'un tour de chat de la règle détaillée.
  static String buildTurnPrompt({
    required SpecForgeProject project,
    required BusinessRuleSpec rule,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    CompanyGlossary? companyGlossary,
    int maxHistoryEntries = 12,
  }) {
    final buf = StringBuffer()
      ..writeln('CONTEXTE : SPEC › RÈGLES DE GESTION › RÈGLE DÉTAILLÉE')
      ..writeln(
        SpecPromptBuilder.questioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );

    final glossaryBlock = companyGlossary == null
        ? ''
        : SpecPromptBuilder.companyGlossaryBlock(companyGlossary);
    if (glossaryBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(glossaryBlock);
    }

    final summary = project.vision.ideaSummary.isNotEmpty
        ? project.vision.ideaSummary
        : project.initialIdea;
    buf
      ..writeln()
      ..writeln('PROJET : « ${project.name} » — $summary');

    final ruleJson = rule.toJson()
      ..remove('detailedSpec')
      ..remove('detailAttachments')
      ..remove('detailChatMessages');
    buf
      ..writeln()
      ..writeln('RÈGLE DE GESTION CIBLE (clauses synthétiques) :')
      ..writeln(const JsonEncoder.withIndent('  ').convert(ruleJson));

    final targets = [
      for (final id in rule.targetObjectIds) ?project.findBusinessObject(id),
    ];
    if (targets.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('OBJETS MÉTIERS CIBLÉS :');
      for (final obj in targets) {
        final attributes = obj.attributes.map((a) => a.name).join(', ');
        buf.writeln(
          '- ${obj.name} (id=${obj.id})'
          '${attributes.isEmpty ? '' : ' : $attributes'}',
        );
      }
    }

    final others = [
      for (final r in project.businessRules)
        if (r.id != rule.id) r,
    ];
    if (others.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('AUTRES RÈGLES DU PROJET (pour cohérence) :');
      for (final r in others.take(40)) {
        buf.writeln('- ${r.code} : ${r.title}');
      }
      if (others.length > 40) {
        buf.writeln('- … ${others.length - 40} autre(s) règle(s).');
      }
    }

    buf
      ..writeln()
      ..writeln(
        'PIÈCES JOINTES DE LA RÈGLE (${rule.detailAttachments.length}) :',
      );
    if (rule.detailAttachments.isEmpty) {
      buf.writeln('- Aucune.');
    } else {
      for (final a in rule.detailAttachments) {
        final kind = a.isImage
            ? 'image — référençable via attachment:${a.name}'
            : a.isText
            ? 'contenu texte transmis ci-après'
            : 'fichier binaire non lisible';
        buf.writeln('- ${a.name} (${a.mimeType}) : $kind');
      }
    }

    buf
      ..writeln()
      ..writeln('RÈGLE DÉTAILLÉE ACTUELLE (Markdown) :');
    final detail = rule.detailedSpec.trim();
    buf.writeln(detail.isEmpty ? '(vide — à rédiger)' : detail);

    if (history.isNotEmpty) {
      final recent = history.length > maxHistoryEntries
          ? history.sublist(history.length - maxHistoryEntries)
          : history;
      buf
        ..writeln()
        ..writeln('HISTORIQUE RÉCENT DE LA CONVERSATION :');
      for (final msg in recent) {
        buf.writeln(msg.toConversationEntry());
      }
    }

    buf
      ..writeln()
      ..writeln('DEMANDE UTILISATEUR :')
      ..writeln(userInput.trim());

    return buf.toString().trimRight();
  }

  /// Applique de façon déterministe un `"specPatch"` sur [current].
  static BusinessRuleDetailPatchResult applyPatch(
    BusinessRuleSpec current,
    Map<String, Object?> patch,
  ) {
    var next = current;
    final changes = <String>[];

    final detailed = patch['detailedSpec'];
    if (detailed is String && detailed.trim().isNotEmpty) {
      final normalized = detailed.trimRight();
      if (normalized != current.detailedSpec.trimRight()) {
        next = next.copyWith(detailedSpec: normalized);
        changes.add('règle détaillée');
      }
    }

    final rawRule = patch['rule'];
    if (rawRule is Map) {
      String? text(String key) {
        final value = rawRule[key];
        return value is String && value.trim().isNotEmpty ? value.trim() : null;
      }

      List<String>? list(String key) {
        final value = rawRule[key];
        if (value is! List) return null;
        return [
          for (final item in value)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
      }

      final updated = next.copyWith(
        title: text('title'),
        description: text('description'),
        category: text('category') == null
            ? null
            : BusinessRuleCategory.fromJson(rawRule['category']),
        priority: text('priority') == null
            ? null
            : BusinessRulePriority.fromJson(rawRule['priority']),
        trigger: text('trigger'),
        condition: text('condition'),
        effect: text('effect'),
        errorMessage: text('errorMessage'),
        examples: list('examples'),
        targetAttributes: list('targetAttributes'),
      );
      if (updated != next) {
        next = updated;
        changes.add('clauses de ${current.code}');
      }
    }

    next.validate();
    return BusinessRuleDetailPatchResult(
      rule: next,
      summary: changes.isEmpty ? '' : 'Mis à jour : ${changes.join(', ')}',
    );
  }
}
