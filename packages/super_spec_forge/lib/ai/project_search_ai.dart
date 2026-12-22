/// Agent IA dédié à la recherche conversationnelle, au filtrage intelligent et
/// à l'exploration transversale des projets / évolutions du workspace
/// ([ProjectSearchAiAgent]).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/project_search_filters.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../services/spec_project_store.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

/// Orchestre les instructions système, le contexte workspace et la liste
/// complète d'outils IA utilisés dans la vue « Recherche de projet ».
abstract final class ProjectSearchAiAgent {
  /// Ensemble complet des outils IA exposés à l'Assistant Recherche de Projets
  /// (tous opérationnels même lorsqu'aucun projet Spec n'est actuellement ouvert).
  static const Set<String> toolNames = <String>{
    ...SpecForgeToolRegistry.projectSearchToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    ...SpecForgeToolRegistry.runToolNames,
    'semantic_search_workspace',
    'find_similar_workspace_items',
    'list_design_domain_models',
    'list_domain_systems_and_capabilities',
    'inspect_system_capabilities',
    'inspect_adr',
  };

  /// Guide statique combinant les règles d'usage des outils et le contrat de sortie.
  static String get staticGuide =>
      '${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}\n\n'
      'STRATÉGIE DE RECHERCHE RECOMMANDÉE :\n'
      '- Filtres de métadonnées (nom, période/date, domaine applicatif impacté, étape du wizard, livrables, tri) : vérifie les données si besoin avec `list_workspace_projects` puis applique immédiatement les filtres dans l’interface avec `apply_project_search_filters`.\n'
      '- Recherche par concept ou contenu métier/technique (objet métier, attribut, règle RG-xxx, exigence EXF/ENF, brief, persona, Event Storming, impact, écran/parcours UX, scénario Gherkin, test TDD, lot WBS/Run/coût, initiative/feature) : utilise `search_across_projects` (qui exploite nativement l’index hybride SQLite FTS5 + vecteurs sémantiques, y compris quand le vocabulaire diverge), puis appelle `apply_project_search_filters` avec `matchedProjectIds` et un `shortlistLabel` court pour isoler immédiatement les projets correspondants à l’écran.\n'
      '- Recherche transversale incluant aussi ADR, Design, Glossaire et Run : utilise `semantic_search_workspace` ou `find_similar_workspace_items`.\n'
      '- Recherche par applicatif, capability, modèle Design ou décision d’architecture : utilise `list_domain_systems_and_capabilities`, `inspect_system_capabilities`, `list_design_domain_models` ou `inspect_adr` pour identifier le domaine applicatif ou `specOrigin.projectId`, puis filtre ou fouille les projets.\n'
      '- Comparaison ou synthèse détaillée de 1 à 3 projets : utilise `inspect_workspace_project` pour lire leurs artefacts exacts sans changer le projet actif.\n'
      '- Ouverture d’un projet : n’appelle `open_workspace_project` QUE lorsque l’utilisateur demande explicitement d’ouvrir ou d’activer un projet (avec `destination`: `activate`, `wizard` ou `initiatives`).\n'
      '- Renommage d’un projet : n’appelle `rename_workspace_project` QUE lorsque l’utilisateur demande explicitement de renommer un projet.\n'
      '- Réinitialisation : si l’utilisateur demande de tout réafficher ou d’effacer les filtres, appelle `apply_project_search_filters` avec `reset: true`.';

  /// Instruction système de l'Assistant Recherche de Projets.
  static const String systemInstruction = r'''
Tu es l’**Assistant Recherche de Projets** intégré à la page « Recherche de projet / évolution » de SuperSpecForge.

Ta mission est de **simplifier et accélérer la recherche** dans l’ensemble du portefeuille de projets / évolutions du workspace :
1. Comprendre les demandes en langage naturel (même approximatives, métier ou multi-critères : période, domaines applicatifs impactés, applicatifs/capabilities, étapes du wizard, livrables UX/QA/Coûts, objets métiers, règles de gestion RG, exigences, écrans, scénarios).
2. Utiliser tes outils pour **vérifier factuellement** les projets et fouiller dans leur contenu réel au lieu de deviner.
3. **Piloter directement les filtres de l’interface** via `apply_project_search_filters` afin que la liste de cartes à droite reflète immédiatement la recherche de l’utilisateur (filtres natifs + `matchedProjectIds` lorsque la correspondance porte sur le contenu interne des projets).
4. Expliquer de manière concise, claire et structurée :
   - quels projets correspondent (nom exact, domaines impactés, étape, pourquoi ils correspondent en citant les artefacts précis trouvés : objet, règle RG, exigence, écran, feature…),
   - quels filtres ont été appliqués dans l’écran,
   - et proposer, si pertinent, de comparer des projets, d’affiner ou d’en ouvrir un dans le Wizard.

RÈGLES STRICTES :
- N’invente JAMAIS un nom de projet, un domaine, une date, un objet métier ou une règle de gestion : appuie-toi uniquement sur le contexte fourni et les retours d’outils.
- Si l’utilisateur fait une recherche par date relative (« cette semaine », « le mois dernier », « en 2026 », « depuis le 1er mars »), base-toi sur la date du jour indiquée dans le contexte (`DATE DU JOUR`) et choisis le bon `datePreset` ou `customStartDate`/`customEndDate`.
- Si une recherche ne donne aucun résultat, vérifie avec des synonymes (`keywords` dans `search_across_projects`) ou des filtres plus larges avant de conclure qu’il n’y a rien, et explique clairement ce qui a été testé.
- N’appelle `open_workspace_project` que sur demande explicite de l’utilisateur (« ouvre… », « bascule sur… », « lance le wizard de… »).
- N’appelle `rename_workspace_project` que sur demande explicite de l’utilisateur (« renomme… », « change le nom du projet… »).
- Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown englobant, aucun texte hors JSON) en plaçant `"message"` EN PREMIER :
{
  "message": "Synthèse concise en français des projets trouvés et des filtres appliqués",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de précision courte ?",
        "description": "Contexte court (optionnel)",
        "type": "single|multi|boolean|text",
        "options": ["Option A", "Option B"],
        "default": "Option A",
        "allowOther": true
      }
    ]
  }
}
- Mets `"askUser": null` dès que tu peux répondre ou filtrer directement sans bloquer l’utilisateur. N’utilise `"askUser"` que si la demande est réellement ambiguë ou si l’utilisateur demande explicitement des questions de clarification.
''';

  /// Construit le prompt utilisateur complet d'un tour de recherche de projets.
  static String buildTurnPrompt({
    required List<SpecProjectSummary> projects,
    required DomainCatalog domainCatalog,
    required ProjectSearchFilterState activeFilters,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    required DateTime now,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
    bool forceFollowUpQuestions = false,
    int maxHistoryEntries = 10,
    int maxInlineProjects = 60,
  }) {
    final domainById = <String, FunctionalDomain>{
      for (final d in domainCatalog.domains) d.id: d,
    };
    final impactedByProject =
        ProjectSearchEngine.resolveImpactedDomainsByProject(
          projects: projects,
          catalog: domainCatalog,
          activeProject: activeProject,
        );
    final visible = ProjectSearchEngine.filterAndSort(
      projects: projects,
      filters: activeFilters,
      catalog: domainCatalog,
      activeProject: activeProject,
      precomputedImpactedByProject: impactedByProject,
      now: now,
    );

    final buf = StringBuffer()
      ..writeln('DATE DU JOUR : ${_formatIsoDate(now)}')
      ..writeln(
        'CONTEXTE RECHERCHE DE PROJET : ${projects.length} projet(s) dans le workspace '
        '(${visible.length} actuellement affiché(s) avec les filtres actifs).',
      );

    if (activeProject != null) {
      buf.writeln(
        'PROJET ACTUELLEMENT OUVERT : ${activeProject.name} (id=${activeProject.id}, '
        'feature active=${activeProject.activeFeature.displayLabel})',
      );
    } else {
      buf.writeln('PROJET ACTUELLEMENT OUVERT : aucun.');
    }

    buf
      ..writeln()
      ..writeln('FILTRES ACTIFS DANS L’INTERFACE :')
      ..writeln(jsonEncode(activeFilters.toJson()));

    if (domainCatalog.domains.isNotEmpty) {
      final domSummary = <Object?>[
        for (final d in domainCatalog.domains)
          <String, Object?>{
            'id': d.id,
            'code': d.domainCode,
            'name': d.name,
            'projectCount': projects
                .where(
                  (p) => (impactedByProject[p.id] ?? const <String>{})
                      .contains(d.id),
                )
                .length,
          },
      ];
      buf
        ..writeln()
        ..writeln('DOMAINES APPLICATIFS DU WORKSPACE :')
        ..writeln(jsonEncode(domSummary));
    }

    buf
      ..writeln()
      ..writeln(
        'INDEX DES PROJETS DU WORKSPACE '
        '(${projects.length <= maxInlineProjects ? projects.length : '$maxInlineProjects/$projects.length — utilise list_workspace_projects pour tout voir'}) :',
      );
    final inlineProjects = projects.take(maxInlineProjects).map((p) {
      final domIds = impactedByProject[p.id] ?? const <String>{};
      return <String, Object?>{
        'id': p.id,
        'name': p.name,
        if (p.initialIdea.trim().isNotEmpty)
          'idea': p.initialIdea.trim().length > 140
              ? '${p.initialIdea.trim().substring(0, 137)}…'
              : p.initialIdea.trim(),
        'stage': p.currentStage.name,
        if (p.createdAt != null) 'createdAt': _formatIsoDate(p.createdAt!),
        'updatedAt': _formatIsoDate(p.updatedAt),
        'domains': [
          for (final id in domIds)
            if (domainById[id] != null) domainById[id]!.name,
        ],
        'features': p.specFeatureCount,
        'objects': p.objectCount,
        'rules': p.ruleCount,
        'ux': p.journeyCount + p.screenCount,
        'qa': p.featureCount + p.tddCaseCount,
        'cost': p.wbsItemCount + p.runItemCount,
      };
    }).toList();
    buf.writeln(jsonEncode(inlineProjects));

    final glossaryBlock = SpecPromptBuilder.companyGlossaryBlock(
      companyGlossary,
    );
    if (glossaryBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(glossaryBlock);
    }

    if (forceFollowUpQuestions) {
      buf
        ..writeln()
        ..writeln(
          'DIRECTIVE : L’utilisateur demande des questions de précision pour affiner sa recherche. '
          'Propose 2 à 4 questions courtes et utiles dans `"askUser"` (période, domaine applicatif, livrables, thème métier).',
        );
    } else if (questioningLevel != VibeQuestioningLevel.none &&
        !afterAskUserReply) {
      buf
        ..writeln()
        ..writeln(
          'DIRECTIVE DE QUESTIONNEMENT : privilégie une réponse immédiate et un filtrage direct via les outils ; '
          'n’utilise `"askUser"` que si la demande reste trop ambiguë pour choisir les critères.',
        );
    }

    if (history.isNotEmpty) {
      final recent = history.length <= maxHistoryEntries
          ? history
          : history.sublist(history.length - maxHistoryEntries);
      buf
        ..writeln()
        ..writeln('HISTORIQUE RÉCENT DE LA CONVERSATION :');
      for (final msg in recent) {
        final role = msg.isUser ? 'UTILISATEUR' : 'ASSISTANT';
        buf.writeln('$role : ${msg.text.trim()}');
      }
    }

    buf
      ..writeln()
      ..writeln('DEMANDE DE L’UTILISATEUR :')
      ..writeln(userInput.trim());

    return buf.toString();
  }

  static String _formatIsoDate(DateTime date) {
    final local = date.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
