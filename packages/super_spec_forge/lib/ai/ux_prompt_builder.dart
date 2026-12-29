/// Construction des prompts par tour et du catalogue Spec compact pour les agents UX ([UxPromptBuilder]).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/business_object_model_preferences.dart';
import '../models/company_glossary.dart';
import '../models/event_storming_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_stage_chat.dart';
import '../models/ux/ux_forge_stage.dart';
import '../models/ux/ux_screen_spec.dart';
import '../services/ux_project_aggregator.dart';
import 'brief_documents_tools.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';
import 'spec_stage_agent.dart';
import 'ux_stage_agent.dart';

/// Assemble les prompts contextuels, le catalogue Spec compact et les directives UX par étape.
abstract final class UxPromptBuilder {
  /// Construit la directive de questionnement UX adaptée au niveau choisi et au tour courant.
  static String uxQuestioningDirective({
    required VibeQuestioningLevel level,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
  }) {
    if (forceFollowUpQuestions) {
      return 'NIVEAU DE QUESTIONNEMENT : + de questions demandé (2 à 4 questions UX complémentaires OBLIGATOIRES) — '
          'Pose impérativement 2 à 4 nouvelles questions ergonomiques et fonctionnelles ciblées via "askUser" '
          '(avec des valeurs "default" pertinentes) pour approfondir cette étape UX, et laisse "uxPatch": null et "specPatch": null sur ce tour.';
    }
    if (afterAskUserReply) {
      return 'NIVEAU DE QUESTIONNEMENT : Réponses utilisateur reçues — '
          'INTERDICTION d’émettre "askUser" sur ce tour ("askUser": null obligatoire). '
          'Intègre les réponses dans un "uxPatch" complet et structuré pour cette étape UX (et un "specPatch" additif uniquement si un objet, attribut ou règle RG manque).';
    }
    return switch (level) {
      VibeQuestioningLevel.none =>
        'NIVEAU DE QUESTIONNEMENT : 0/4 (Aucun) — '
            'INTERDICTION d’émettre "askUser" ("askUser": null obligatoire). '
            'Produis directement un "uxPatch" complet avec des choix ergonomiques et métiers solides.',
      VibeQuestioningLevel.light =>
        'NIVEAU DE QUESTIONNEMENT : 1/4 (Léger, 1 à 2 questions) — '
            'Pose 1 à 2 questions UX clés via "askUser" (avec "default") pour lever les ambiguïtés majeures avant de produire "uxPatch".',
      VibeQuestioningLevel.balanced =>
        'NIVEAU DE QUESTIONNEMENT : 2/4 (Équilibré, 2 à 4 questions) — '
            'Pose 2 à 4 questions UX structurées via "askUser" (avec "default") adaptées à cette étape avant de finaliser "uxPatch".',
      VibeQuestioningLevel.thorough =>
        'NIVEAU DE QUESTIONNEMENT : 3/4 (Approfondi, 4 à 6 questions) — '
            'Pose 4 à 6 questions UX ciblées via "askUser" (avec "default") couvrant les parcours, arbitrages spatiaux, cas limites et micro-interactions de cette étape.',
      VibeQuestioningLevel.exhaustive =>
        'NIVEAU DE QUESTIONNEMENT : 4/4 (Exhaustif, 6 à 10 questions) — '
            'Pose 6 à 10 questions UX complètes via "askUser" (avec "default") pour couvrir l’ensemble des détails d’ergonomie, d’états et de traçabilité de cette étape.',
    };
  }

  /// Construit le prompt automatique d'amorce lorsqu'on entre dans une étape UX sans historique.
  static String buildStageKickoffPrompt(
    SpecForgeProject project,
    UxForgeStage stage, {
    BusinessObjectModelPreferences? modelPreferencesOverride,
    UxWorkspaceScopeMode scopeMode = UxWorkspaceScopeMode.activeFeature,
  }) {
    final targetLabel = _kickoffTargetLabel(project, scopeMode: scopeMode);
    final featureScopeNote = _kickoffFeatureScopeNote(
      project,
      scopeMode: scopeMode,
    );
    return switch (stage) {
      UxForgeStage.userJourneys =>
        'Nous démarrons l’étape UX 1 (Parcours utilisateurs & Flows) $targetLabel.$featureScopeNote '
            'En t’appuyant sur les personas, les exigences fonctionnelles (EXF) et les capacités fonctionnelles du cahier d’exigence, '
            'propose ou pose les questions nécessaires pour modéliser les parcours bout-en-bout (JRN-001…), leurs étapes, embranchements et critères de succès.',
      UxForgeStage.iaNavigation =>
        'Nous passons à l’étape UX 2 (Architecture & Navigation) $targetLabel.$featureScopeNote '
            'En t’appuyant sur les modules, les parcours utilisateurs JRN-xxx et les règles d’habilitation RG-xxx, '
            'pose tes questions ou structure l’arborescence des routes (standard, modales, et éventuelles routes a4Document pour les éditions PDF traitées à l’étape 5) ainsi que la matrice d’accès.',
      UxForgeStage.appShell =>
        'Nous passons à l’étape UX 3 (Cadre applicatif) $targetLabel.$featureScopeNote '
            'En t’appuyant sur les parcours JRN-xxx et l’arborescence des routes définies, '
            'pose tes questions ou conçois les cadres applicatifs partagés (Shells compatibles SuperDesigner : régions SuperScaffold appBar, sidebarStart, sidebarEnd, drawer, bottomNavigationBar, headerSpan, repli responsive) et rattache les routes non modales aux cadres pertinents (sans traiter l’identité visuelle ni le thème).',
      UxForgeStage.screenBlueprints =>
        'Nous passons à l’étape UX 4 (Écrans, Zones & Interactions) $targetLabel.$featureScopeNote '
            'En t’appuyant sur les parcours JRN-xxx, les routes d’écrans interactifs définies (en excluant strictement les routes a4Document et tout document A4 / PDF, qui relèvent exclusivement de l’étape UX 5 Documents), les cadres applicatifs, les objets métiers, les règles de gestion RG-xxx'
            '${project.eventStorming.hasContent ? ' et les commandes / événements de l’Event Storming' : ''}, '
            'conçois ou clarifie les schémas directeurs d’écrans interactifs (SCR-001…), leurs patterns spatiaux, leurs zones, leurs liaisons d’attributs atomiques, la hiérarchie d’actions (avec leur effet attendu `description` et leur lien Event Storming `eventStormStepRef` le cas échéant) et les états UX (sans jamais générer de pattern documentA4 ici).\n\n'
            '${SpecPromptBuilder.businessObjectPreferencesDirective(project, modelPreferencesOverride: modelPreferencesOverride)}',
      UxForgeStage.documentBlueprints =>
        'Nous passons à l’étape UX 5 (Documents & Éditions A4) $targetLabel.$featureScopeNote '
            'En t’appuyant sur les parcours JRN-xxx, les routes a4Document éventuelles, les objets métiers et les règles de gestion RG-xxx, '
            'identifie et structure les modèles de documents A4 / PDF à éditer (DOC-001… : devis, factures, bons, rapports, attestations), '
            'leur orientation (portrait/paysage), leurs sections (en-tête, corps, pied de page), leurs liaisons d’attributs et leurs mentions RG.\n\n'
            '${SpecPromptBuilder.businessObjectPreferencesDirective(project, modelPreferencesOverride: modelPreferencesOverride)}',
      UxForgeStage.uxReviewExport =>
        'Nous passons à l’étape UX 6 (Audit UX & Export SuperDesigner) $targetLabel.$featureScopeNote '
            'Exécute un audit complet de cohérence et de traçabilité Métier↔UX (personas, EXF, capacités fonctionnelles, routes, cadres applicatifs SuperDesigner, écrans SCR-xxx, documents A4 DOC-xxx, objets/attributs et règles RG-xxx), '
            'remonte les écarts éventuels et prépare le handoff vers SuperDesigner (DESIGN.md, shells partagés et squelettes d’écrans/documents) ainsi que la suite BDD/TDD.',
    };
  }

  static String _kickoffTargetLabel(
    SpecForgeProject project, {
    required UxWorkspaceScopeMode scopeMode,
  }) {
    if (scopeMode == UxWorkspaceScopeMode.wholeProject &&
        project.totalFeatureCount > 1) {
      return 'en vue consolidée « Tout le projet » (${project.totalFeatureCount} features, '
          'feature active : « ${project.activeFeature.displayLabel} ») du projet « ${project.name} »';
    }
    if (!project.hasSingleDefaultFeature) {
      return 'pour la feature « ${project.activeFeature.displayLabel} » '
          '(initiative « ${project.activeInitiative.displayLabel} ») du projet « ${project.name} »';
    }
    return 'du projet « ${project.name} »';
  }

  static String _kickoffFeatureScopeNote(
    SpecForgeProject project, {
    required UxWorkspaceScopeMode scopeMode,
  }) {
    if (project.hasSingleDefaultFeature) return '';
    final feat = project.activeFeature;
    final desc = feat.description.trim().isNotEmpty
        ? feat.description.trim()
        : feat.vision.ideaSummary.trim();
    if (scopeMode == UxWorkspaceScopeMode.wholeProject &&
        project.totalFeatureCount > 1) {
      return desc.isNotEmpty
          ? ' Périmètre de la feature active (${feat.displayLabel}) : « $desc ».'
          : '';
    }
    final descSentence = desc.isNotEmpty
        ? ' Périmètre propre de cette feature : « $desc ».'
        : '';
    return '$descSentence Concentre strictement tes propositions UX sur cette feature active tout en respectant la cohérence globale du projet.';
  }

  /// Construit le bloc de directives explicites sur la feature active (`FEAT-xx`)
  /// et le résumé UX/métier en lecture seule des features sœurs du projet.
  static String buildActiveFeatureAndSiblingsUxDirective(
    SpecForgeProject rawProject, {
    UxWorkspaceScopeMode scopeMode = UxWorkspaceScopeMode.activeFeature,
    UxForgeStage? stage,
  }) {
    if (rawProject.hasSingleDefaultFeature) return '';

    final activeInit = rawProject.activeInitiative;
    final activeFeat = rawProject.activeFeature;
    final siblingEntries = <(SpecInitiative, SpecFeatureSpec)>[
      for (final entry in UxProjectAggregator.scopedFeatures(rawProject))
        if (entry.$2.id != activeFeat.id) entry,
    ];

    final buf = StringBuffer()
      ..writeln('PÉRIMÈTRE DE LA FEATURE ACTIVE & COHÉRENCE INTER-FEATURES :')
      ..writeln(
        '- Feature active sélectionnée dans l’AppBar : **${activeFeat.displayLabel}** '
        '(id: `${activeFeat.id}`, initiative : « ${activeInit.displayLabel} », priorité : `${activeFeat.priority.code}`'
        '${activeFeat.targetRelease.trim().isNotEmpty ? ', lot : `${activeFeat.targetRelease.trim()}`' : ''}).',
      );
    if (activeFeat.description.trim().isNotEmpty) {
      buf.writeln(
        '- Description / périmètre de la feature active : « ${activeFeat.description.trim()} ».',
      );
    }
    if (activeFeat.vision.ideaSummary.trim().isNotEmpty) {
      buf.writeln(
        '- Résumé de cadrage de la feature active : « ${activeFeat.vision.ideaSummary.trim()} ».',
      );
    }
    buf.writeln(
      '- Portée d’affichage active dans le Wizard UX : '
      '${scopeMode == UxWorkspaceScopeMode.wholeProject ? '**Tout le projet consolidé** (${rawProject.totalFeatureCount} features)' : '**Uniquement la FEAT en cours (${activeFeat.displayLabel})**'}.',
    );

    if (siblingEntries.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'RÉSUMÉ UX DES AUTRES FEATURES DU PROJET (${siblingEntries.length} feature(s) sœur(s) — RÉFÉRENCE DE COHÉRENCE) :',
        );
      for (final (init, feat) in siblingEntries) {
        final ux = feat.uxSpec;
        final routeList = ux.navigation.routes
            .take(8)
            .map((r) => '${r.path} (${r.title})')
            .join(', ');
        final scrCodes = ux.screens
            .take(8)
            .map((s) => '${s.code}:${s.name}')
            .join(', ');
        final jrnCodes = ux.journeys.take(6).map((j) => j.code).join(', ');
        final docCodes = ux.documents.take(6).map((d) => d.code).join(', ');
        final shellIds = ux.navigation.shells
            .take(4)
            .map((s) => s.id)
            .join(', ');
        final isAppShellStage = stage == UxForgeStage.appShell;
        final themeInfo = isAppShellStage
            ? (shellIds.isNotEmpty
                  ? 'cadre(s) [$shellIds] / shell ${ux.navigation.shellPattern.name}'
                  : 'shell ${ux.navigation.shellPattern.name}')
            : (!ux.navigation.visualTheme.isDefault
                  ? 'thème ${ux.navigation.visualTheme.accentHex} / ${ux.navigation.visualTheme.surfaceSystem} / shell ${ux.navigation.shellPattern.name}'
                  : 'shell ${ux.navigation.shellPattern.name}');
        buf.writeln(
          '- **${feat.displayLabel}** (${init.code.isNotEmpty ? init.code : init.name}) : '
          '$themeInfo ; '
          'parcours(${ux.journeys.length})${jrnCodes.isNotEmpty ? ' [$jrnCodes]' : ''} ; '
          'routes(${ux.navigation.routes.length})${routeList.isNotEmpty ? ' [$routeList]' : ''} ; '
          'écrans(${ux.screens.length})${scrCodes.isNotEmpty ? ' [$scrCodes]' : ''}'
          '${ux.documents.isNotEmpty ? ' ; documents(${ux.documents.length}) [$docCodes]' : ''}.',
        );
      }

      final nextJrn = UxProjectAggregator.nextJourneyCode(rawProject);
      final nextScr = UxProjectAggregator.nextScreenCode(rawProject);
      final nextDoc = UxProjectAggregator.nextDocumentCode(rawProject);
      buf
        ..writeln()
        ..writeln('RÈGLES D’ARCHITECTURE UX MULTI-FEATURES :')
        ..writeln(
          scopeMode == UxWorkspaceScopeMode.wholeProject
              ? '1. **Mode Tout le projet** : tu visualises l’ensemble consolidé du projet. Toute mise à jour d’un élément existant conservera sa feature d’origine, et tout nouvel élément créé sera rattaché à **${activeFeat.displayLabel}**.'
              : '1. **Ciblage strict sur ${activeFeat.displayLabel}** : ne génère dans `uxPatch` que les parcours, routes, écrans et documents qui relèvent du périmètre fonctionnel de **${activeFeat.displayLabel}** (ne recrée pas les écrans propres aux autres features à partir de `initialIdea` globale du projet).',
        )
        ..writeln(
          '2. **Continuité des codes & unicité des routes** : pour éviter toute collision à l’échelle du projet, numérote les nouveaux éléments à partir de `$nextJrn`, `$nextScr`, `$nextDoc`, et n’utilise pas un chemin `/route` non modal déjà pris par une autre feature sauf s’il s’agit volontairement de la route d’accueil `/` partagée.',
        )
        ..write(
          stage == UxForgeStage.appShell
              ? '3. **Cohérence du Cadre applicatif (Shell)** : si une feature sœur a déjà défini un cadre applicatif partagé (`shells` / `rootShellId`), réutilise le même cadre pour garantir une navigation unifiée à l’échelle de l’application.'
              : '3. **Cohérence du Shell & Design System** : si une feature sœur a déjà défini un shell et un `visualTheme` personnalisés alors que ceux de **${activeFeat.displayLabel}** sont encore par défaut, reprends les mêmes tokens visuels pour garantir une application unifiée.',
        );

      if (scopeMode == UxWorkspaceScopeMode.activeFeature) {
        final siblingObjects =
            SpecPromptBuilder.buildSiblingFeaturesObjectsDirective(rawProject);
        if (siblingObjects.isNotEmpty) {
          buf
            ..writeln()
            ..writeln()
            ..write(siblingObjects);
        }
      }
    } else {
      buf
        ..writeln()
        ..write(
          'CONSIGNE : Concentre tous les livrables UX de cette étape sur le périmètre de **${activeFeat.displayLabel}** (sans extrapoler hors de son cadrage).',
        );
    }

    return buf.toString();
  }

  /// Construit un résumé JSON compact du modèle de spécification métier, conçu
  /// pour tenir dans un budget de tokens maîtrisé tout en invitant l'agent UX
  /// à appeler `inspect_business_object` pour les sous-attributs imbriqués.
  static Map<String, Object?> buildCompactSpecCatalogJson(
    SpecForgeProject project, {
    SpecForgeProject? rawProject,
    UxWorkspaceScopeMode scopeMode = UxWorkspaceScopeMode.activeFeature,
  }) {
    final source = rawProject ?? project;
    final activeInit = source.activeInitiative;
    final activeFeat = source.activeFeature;
    return <String, Object?>{
      'projectName': project.name,
      'initialIdea': project.initialIdea,
      'uxScopeMode': scopeMode.name,
      'totalFeatureCount': source.totalFeatureCount,
      'activeInitiative': <String, Object?>{
        'id': activeInit.id,
        if (activeInit.code.isNotEmpty) 'code': activeInit.code,
        'name': activeInit.name,
      },
      'activeFeature': <String, Object?>{
        'id': activeFeat.id,
        if (activeFeat.code.isNotEmpty) 'code': activeFeat.code,
        'name': activeFeat.name,
        if (activeFeat.description.isNotEmpty)
          'description': activeFeat.description,
        if (activeFeat.targetRelease.isNotEmpty)
          'targetRelease': activeFeat.targetRelease,
        'priority': activeFeat.priority.name,
      },
      'lexicon': <String, Object?>{
      'terms': [
        for (final t in project.lexicon.terms)
          <String, Object?>{
            'id': t.id,
            'term': t.term,
            if (t.definition.isNotEmpty) 'definition': t.definition,
            if (t.synonyms.isNotEmpty) 'synonyms': t.synonyms,
            if (t.domain.isNotEmpty) 'domain': t.domain,
          },
      ],
      if (project.lexicon.ambiguousTerms.isNotEmpty)
        'ambiguousTerms': project.lexicon.ambiguousTerms,
      if (project.lexicon.conventions.isNotEmpty)
        'conventions': project.lexicon.conventions,
    },
    'vision': <String, Object?>{
      if (project.vision.ideaSummary.isNotEmpty)
        'ideaSummary': project.vision.ideaSummary,
      if (project.vision.valueProposition.isNotEmpty)
        'valueProposition': project.vision.valueProposition,
      if (project.vision.objectives.isNotEmpty)
        'objectives': project.vision.objectives,
      'personas': [
        for (final p in project.vision.personas)
          <String, Object?>{
            'id': p.id,
            'name': p.name,
            if (p.role.isNotEmpty) 'role': p.role,
            if (p.goals.isNotEmpty) 'goals': p.goals,
            if (p.painPoints.isNotEmpty) 'painPoints': p.painPoints,
          },
      ],
      if (project.vision.constraints.isNotEmpty)
        'constraints': project.vision.constraints,
    },
    'cahierDesCharges': <String, Object?>{
      'modules': [
        for (final m in project.cahierDesCharges.modules)
          <String, Object?>{
            'id': m.id,
            'name': m.name,
            if (m.description.isNotEmpty) 'description': m.description,
          },
      ],
      'functionalRequirements': [
        for (final r in project.cahierDesCharges.functionalRequirements)
          <String, Object?>{
            'id': r.id,
            'code': r.code,
            'title': r.title,
            'priority': r.priority.name,
            if (r.moduleId.isNotEmpty) 'moduleId': r.moduleId,
            if (r.actorIds.isNotEmpty) 'actorIds': r.actorIds,
            if (r.acceptanceCriteria.isNotEmpty)
              'acceptanceCriteria': r.acceptanceCriteria,
          },
      ],
      'useCases': [
        for (final u in project.cahierDesCharges.useCases)
          <String, Object?>{
            'id': u.id,
            'title': u.title,
            if (u.actorId.isNotEmpty) 'actorId': u.actorId,
            if (u.mainFlow.isNotEmpty) 'mainFlow': u.mainFlow,
            if (u.alternativeFlows.isNotEmpty)
              'alternativeFlows': u.alternativeFlows,
          },
      ],
      'nonFunctionalRequirements': [
        for (final n in project.cahierDesCharges.nonFunctionalRequirements)
          <String, Object?>{
            'id': n.id,
            'code': n.code,
            'category': n.category.name,
            'title': n.title,
            if (n.targetMetric.isNotEmpty) 'targetMetric': n.targetMetric,
          },
      ],
    },
    if (project.implementationStates.isNotEmpty)
      'implementationStates': <String, Object?>{
        for (final entry in project.implementationStates.entries)
          entry.key: entry.value.name,
      },
    'businessObjectsHint':
        'Résumé racine uniquement : appelle `inspect_business_object(objectIdOrName: "...")` '
            'pour consulter les sous-attributs imbriqués (`children`), les exemples et `schemaConstraints` complets.',
    'businessObjects': [
      for (final o in project.businessObjects)
        <String, Object?>{
          'id': o.id,
          'name': o.name,
          'technicalName': o.technicalName,
          'aggregateRoot': o.aggregateRoot,
          'totalAttributeCount': o.totalAttributeCount,
          if (o.lifecycleStates.isNotEmpty)
            'lifecycleStates': [
              for (final s in o.lifecycleStates)
                <String, Object?>{
                  'name': s.name,
                  if (s.label.isNotEmpty) 'label': s.label,
                  if (s.isInitial) 'isInitial': true,
                  if (s.isTerminal) 'isTerminal': true,
                },
            ],
          if (o.relations.isNotEmpty)
            'relations': [
              for (final r in o.relations)
                <String, Object?>{
                  'id': r.id,
                  'name': r.name,
                  'targetObjectId': r.targetObjectId,
                  'cardinality': r.cardinality.name,
                  if (r.required) 'required': true,
                },
            ],
          'attributes': [
            for (final a in o.attributes)
              <String, Object?>{
                'name': a.name,
                'type': a.type.name,
                if (a.required) 'required': true,
                if (a.isArray) 'isArray': true,
                if (a.referenceObjectId.isNotEmpty)
                  'referenceObjectId': a.referenceObjectId,
                if (a.enumValues.isNotEmpty) 'enumValues': a.enumValues,
                if (a.children.isNotEmpty) 'childCount': a.children.length,
              },
          ],
        },
    ],
    'businessRulesHint':
        'Résumé compact : appelle `get_business_rules` pour inspecter conditions, déclencheurs, effets et messages d’erreur.',
    'businessRules': [
      for (final r in project.businessRules)
        <String, Object?>{
          'id': r.id,
          'code': r.code,
          'title': r.title,
          'category': r.category.name,
          'targetObjectIds': r.targetObjectIds,
          if (r.targetAttributes.isNotEmpty)
            'targetAttributes': r.targetAttributes,
        },
    ],
    if (project.eventStorming.hasContent) ...<String, Object?>{
      'eventStormingHint':
          'Relie chaque action UX déclenchant une commande métier à son `ref` (`"<docId>#<step>"`) via `action.eventStormStepRef` et décris l’effet produit dans `action.description`.',
      'eventStorming': [
        for (final doc in project.eventStorming.documents)
          <String, Object?>{
            'id': doc.id,
            'boundedContext': doc.meta.boundedContext,
            'steps': [
              for (final step in doc.sortedSteps)
                <String, Object?>{
                  'ref': EventStormingSpec.stepRefFor(doc.id, step.step),
                  'step': step.step,
                  'command': step.command.name,
                  if (step.command.payload.isNotEmpty)
                    'payload': step.command.payload,
                  if (step.actor.isNotEmpty) 'actor': step.actor,
                  if (step.aggregate.isNotEmpty) 'aggregate': step.aggregate,
                  if (step.externalSystem.isNotEmpty)
                    'externalSystem': step.externalSystem,
                  if (step.readModel != null) 'readModel': step.readModel!.name,
                  'emits': [
                    if (step.domainEvent != null)
                      '${step.domainEvent!.id}: ${step.domainEvent!.name}',
                    for (final o in step.outcomes)
                      '${o.isError ? '[erreur] ' : ''}${o.condition} -> ${o.domainEvent.id}: ${o.domainEvent.name}',
                  ],
                },
            ],
          },
      ],
    },
  };
  }

  /// Assemble le prompt complet envoyé à l'agent UX de [stage] pour le tour courant.
  static String buildTurnPrompt({
    required SpecForgeProject project,
    required UxForgeStage stage,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    int maxHistoryEntries = 10,
    CompanyGlossary? companyGlossary,
    BusinessObjectModelPreferences? modelPreferencesOverride,
    UxWorkspaceScopeMode scopeMode = UxWorkspaceScopeMode.activeFeature,
    String? focusedJourneyId,
    String? focusedRouteId,
    String? focusedScreenId,
    String? focusedDocumentId,
    UxLayoutZoneName? focusedZone,
    Set<String>? toolNames,
  }) {
    final effectiveProject = UxProjectAggregator.resolveEffectiveProject(
      project,
      scopeMode,
    );
    final agent = UxStageAgent.forStage(stage);
    final stageState = project.uxSpec.stageStateFor(stage);
    final specCatalogJson = const JsonEncoder.withIndent('  ').convert(
      buildCompactSpecCatalogJson(
        effectiveProject,
        rawProject: project,
        scopeMode: scopeMode,
      ),
    );
    final uxContextJson = const JsonEncoder.withIndent('  ').convert(
      effectiveProject.uxSpec.toCompactContextJson(stage),
    );

    final previousSummaries = <String>[
      for (final specStage in project.enabledSpecStages)
        if (project.stageStateFor(specStage).stageSummary.trim().isNotEmpty)
          '- Spec ${project.stepNumberFor(specStage)} (${specStage.title}) : '
              '${project.stageStateFor(specStage).stageSummary.trim()}',
      for (final uxStage in UxForgeStage.values)
        if (uxStage.index < stage.index &&
            project.uxSpec.stageStateFor(uxStage).stageSummary.trim().isNotEmpty)
          '- UX ${uxStage.stepNumber} (${uxStage.title}) : '
              '${project.uxSpec.stageStateFor(uxStage).stageSummary.trim()}',
    ];

    final history = _buildHistory(
      stageState.messages,
      maxEntries: maxHistoryEntries,
    );

    final shouldInjectModelingRules =
        stage == UxForgeStage.screenBlueprints ||
        stage == UxForgeStage.documentBlueprints ||
        stage == UxForgeStage.uxReviewExport ||
        effectiveProject.businessObjects.isNotEmpty ||
        _mentionsBusinessModeling(effectiveProject, userInput, focusedScreenId);

    final buffer = StringBuffer()
      ..writeln(
        'ÉTAPE UX ACTIVE : ${stage.stepNumber}/${UxForgeStage.values.length} — ${stage.title} (Agent : ${agent.stage.agentTitle})',
      )
      ..writeln()
      ..writeln(
        uxQuestioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );

    final featureScopeBlock = buildActiveFeatureAndSiblingsUxDirective(
      project,
      scopeMode: scopeMode,
      stage: stage,
    );
    if (featureScopeBlock.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln(featureScopeBlock);
    }

    if (shouldInjectModelingRules) {
      buffer
        ..writeln()
        ..writeln(
          SpecPromptBuilder.businessObjectPreferencesDirective(
            project,
            modelPreferencesOverride: modelPreferencesOverride,
          ),
        )
        ..writeln()
        ..writeln(
          'RÈGLES DE MODÉLISATION DES ATTRIBUTS (POUR TOUT "specPatch" ADDITIF) :\n'
          '${SpecStageAgent.attributeModelingRules}',
        );
    }

    buffer
      ..writeln()
      ..writeln(
        SpecForgeToolRegistry.toolsGuide(
          toolNames: toolNames ?? SpecForgeToolRegistry.uxStageToolNames,
        ),
      );

    final glossaryBlock = SpecPromptBuilder.companyGlossaryBlock(
      companyGlossary,
    );
    if (glossaryBlock.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln(glossaryBlock);
    }

    if (previousSummaries.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('SYNTHÈSE DES ÉTAPES PRÉCÉDENTES (SPEC & UX) :')
        ..writeln(previousSummaries.join('\n'));
    }

    buffer
      ..writeln()
      ..writeln('CATALOGUE COMPACT DES SPÉCIFICATIONS MÉTIERS (JSON) :')
      ..writeln(specCatalogJson)
      ..writeln()
      ..writeln('ÉTAT COURANT DU VOLET UX (JSON) :')
      ..writeln(uxContextJson);

    final briefBlock = BriefDocumentsToolExecutor.buildPromptBlock(project);
    if (briefBlock.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln(briefBlock);
    }

    final focusBlock = buildUxFocusScopeBlock(
      project: effectiveProject,
      rawProject: project,
      scopeMode: scopeMode,
      focusedJourneyId: focusedJourneyId,
      focusedRouteId: focusedRouteId,
      focusedScreenId: focusedScreenId,
      focusedDocumentId: focusedDocumentId,
      focusedZone: focusedZone,
    );
    if (focusBlock.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln(focusBlock);
    }

    if (history.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('HISTORIQUE RÉCENT DE CETTE ÉTAPE UX :')
        ..writeln(history);
    }

    buffer
      ..writeln()
      ..writeln('DEMANDE UTILISATEUR POUR CE TOUR :')
      ..writeln(userInput.trim());

    return buffer.toString();
  }

  /// Construit le bloc « FOCUS COURANT DANS L'ATELIER UX » (chaîne vide si aucune sélection active).
  static String buildUxFocusScopeBlock({
    required SpecForgeProject project,
    SpecForgeProject? rawProject,
    UxWorkspaceScopeMode scopeMode = UxWorkspaceScopeMode.activeFeature,
    String? focusedJourneyId,
    String? focusedRouteId,
    String? focusedScreenId,
    String? focusedDocumentId,
    UxLayoutZoneName? focusedZone,
  }) {
    final ux = project.uxSpec;
    final ownership =
        rawProject != null &&
            scopeMode == UxWorkspaceScopeMode.wholeProject &&
            rawProject.totalFeatureCount > 1
        ? UxProjectAggregator.buildOwnershipMap(rawProject, mode: scopeMode)
        : null;
    final journey =
        (focusedJourneyId != null && focusedJourneyId.trim().isNotEmpty)
        ? ux.findJourney(focusedJourneyId)
        : null;
    final route = (focusedRouteId != null && focusedRouteId.trim().isNotEmpty)
        ? ux.navigation.findRoute(focusedRouteId)
        : null;
    final screen =
        (focusedScreenId != null && focusedScreenId.trim().isNotEmpty)
        ? ux.findScreen(focusedScreenId)
        : null;
    final doc =
        (focusedDocumentId != null && focusedDocumentId.trim().isNotEmpty)
        ? ux.findDocument(focusedDocumentId)
        : null;

    if (journey == null &&
        route == null &&
        screen == null &&
        doc == null &&
        focusedZone == null) {
      return '';
    }

    final buf = StringBuffer()
      ..writeln('FOCUS COURANT DANS L’ATELIER UX (SCOPE DE SÉLECTION) :');
    if (journey != null) {
      final owner = ownership?.ownerOfJourney(journey.id);
      buf.writeln(
        '- Parcours sélectionné : ${journey.code} — ${journey.name} (id: ${journey.id}, canal: ${journey.channel.name}, ${journey.steps.length} étape(s)'
        '${owner != null ? ', feature: ${owner.displayLabel}' : ''})',
      );
    }
    if (route != null) {
      final owner = ownership?.ownerOfRoute(route.id);
      buf.writeln(
        '- Route sélectionnée : ${route.path} — ${route.title} (id: ${route.id}, pageType: ${route.pageType.name}'
        '${owner != null ? ', feature: ${owner.displayLabel}' : ''})',
      );
    }
    if (doc != null) {
      final owner = ownership?.ownerOfDocument(doc.id);
      buf.writeln(
        '- Document A4 sélectionné : ${doc.code} — ${doc.name} (id: ${doc.id}, orientation: ${doc.orientation.name}, fichier: ${doc.effectiveFileName}, objet principal: ${doc.primaryObjectId.isEmpty ? "(aucun)" : doc.primaryObjectId}'
        '${owner != null ? ', feature: ${owner.displayLabel}' : ''})',
      );
    }
    if (screen != null) {
      buf.writeln(
        '- Écran sélectionné : ${screen.code} — ${screen.name} (id: ${screen.id}, routeId: ${screen.routeId}, pattern: ${screen.pattern.name}, objet principal: ${screen.primaryObjectId.isEmpty ? "(aucun)" : screen.primaryObjectId})',
      );
      if (focusedZone != null) {
        final zoneSpec = screen.zoneFor(focusedZone);
        if (zoneSpec != null) {
          final zoneJson = const JsonEncoder.withIndent('  ')
              .convert(zoneSpec.toJson());
          buf
            ..writeln(
              '- Zone ciblée sur l’écran : ${focusedZone.name} (${focusedZone.label})',
            )
            ..writeln('- Détail JSON de la zone sélectionnée :')
            ..writeln(zoneJson);
        } else {
          buf.writeln(
            '- Zone ciblée sur l’écran : ${focusedZone.name} (${focusedZone.label}, non encore configurée sur cet écran)',
          );
        }
      }
    } else if (focusedZone != null) {
      buf.writeln(
        '- Zone ciblée : ${focusedZone.name} (${focusedZone.label})',
      );
    }
    buf.writeln(
      '- Consigne scope ciblé : si l’utilisateur fait référence à « ce parcours », « cette route », « cet écran » ou « cette zone », applique la mise à jour en priorité sur l’élément sélectionné en conservant son `id`.',
    );
    return buf.toString().trimRight();
  }

  static bool _mentionsBusinessModeling(
    SpecForgeProject project,
    String userInput,
    String? focusedScreenId,
  ) {
    if (focusedScreenId != null && focusedScreenId.trim().isNotEmpty) {
      final scr = project.uxSpec.findScreen(focusedScreenId);
      if (scr != null && scr.primaryObjectId.isNotEmpty) return true;
    }
    final lower = userInput.toLowerCase();
    const keywords = <String>[
      'objet',
      'attribut',
      'champ',
      'specpatch',
      'rg-',
      'règle',
      'regle',
      'enum',
      'statut',
      'relation',
    ];
    if (keywords.any(lower.contains)) return true;
    for (final obj in project.businessObjects) {
      if (lower.contains(obj.name.toLowerCase()) ||
          lower.contains(obj.technicalName.toLowerCase())) {
        return true;
      }
    }
    return false;
  }

  static String _buildHistory(
    List<SpecChatMessage> messages, {
    required int maxEntries,
  }) {
    if (messages.isEmpty) return '';
    final slice = messages.length <= maxEntries
        ? messages
        : messages.sublist(messages.length - maxEntries);
    return slice.map((m) => m.toConversationEntry()).join('\n');
  }
}
