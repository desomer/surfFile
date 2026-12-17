/// Agent IA de structuration Projet / Initiatives / Features à partir d'un
/// [ReverseSpecBundle] sélectionné par Bounded Contexts ([ReverseSpecImportAiAgent],
/// [ReverseSpecImportAiResult]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show AiUsageMetrics;

import '../models/reverse_spec_bundle.dart';
import '../models/spec_cahier_des_charges.dart';

/// Résultat d'un tour d'assistance IA sur le plan d'import Reverse Spec.
@immutable
class ReverseSpecImportAiResult {
  /// Construit le résultat IA.
  const ReverseSpecImportAiResult({
    required this.message,
    required this.plan,
    required this.usage,
  });

  /// Synthèse explicative en français retournée par l'IA.
  final String message;

  /// Plan Projet / Initiatives / Features mis à jour.
  final ReverseSpecImportPlan plan;

  /// Métriques d'appel IA (modèle, tokens, durée).
  final AiUsageMetrics usage;
}

/// Orchestre le prompt et l'application du patch JSON de structuration
/// Projet → Initiatives → Features pour l'étape d'import du wizard Reverse Spec.
abstract final class ReverseSpecImportAiAgent {
  /// Instruction système de l'agent IA d'import Reverse Spec.
  static const String systemInstruction = '''
Tu es le « Reverse Engineering Product Architect » de SuperSpecForge.
Ta mission :
1. À partir des Bounded Contexts sélectionnés d'un audit reverse engineering (domaines, capacités, features observées, objets métier, règles de gestion, flux Event Storming et exigences BDD), propose une structuration produit claire, consolidée et pragmatique pour initialiser un projet SuperSpecForge :
   - un nom de projet (`projectName`) et une synthèse métier (`projectSummary`),
   - des **Initiatives stratégiques** (`INIT-01`, `INIT-02`… — cible : **2 à 6 initiatives** transverses et équilibrées),
   - des **Features verticales** (`FEAT-01`, `FEAT-02`… — cible : **2 à 5 features par Bounded Context**, soit typiquement **8 à 20 features max** sur un projet multi-contextes sauf consigne utilisateur contraire) prêtes à alimenter individuellement les wizards d'initialisation du projet (Vision, Lexique, Cahier des charges, Event Storming, Objets métier, Règles de gestion, BDD/Gherkin).
2. **Consolidation N-vers-1 obligatoire des micro-features sources** : un audit reverse engineering contient souvent trop de micro-features (1 endpoint / 1 use case = 1 feature). Tu DOIS **fusionner plusieurs `sourceFeatureIds` dans une même `FEAT-xx`** pour éviter une explosion de features dans SuperSpecForge :
   - regroupe le cycle de vie CRUD et les consultations/recherches d'un même concept (ex. créer + consulter + rechercher + modifier → 1 seule feature),
   - regroupe les opérations symétriques ou inverses (`Activer / Désactiver`, `Suspendre / Réactiver`, `Affilier / Désaffilier`, `Consulter / Remplacer`),
   - fusionne les endpoints de lecture / recherche / annuaire simples (`rulesCount <= 2` et `eventsCount == 0` / `flowsCount == 0`) dans leur feature métier parente ou dans 1 seule feature d'annuaire/consultation si le parcours est autonome,
   - rattache les opérations techniques / ops / rattrapage (`resendEvent`, `forceSync`, `reconcile`, expiration technique) à leur feature métier parente (ou regroupe-les en 1 seule feature transverse d'exploitation/résilience).
3. **Couverture complète et rattachement strict** : rattache chaque initiative et chaque feature aux `boundedContextIds` pertinents (strictement parmi les IDs sélectionnés fournis dans le contexte) et veille à ce que **chaque `sourceFeatureId` pertinent** des contextes sélectionnés soit rattaché à au moins une `FEAT-xx` afin que l'importeur injecte tous les artefacts (RG, objets, flux, scénarios BDD) sans perte.
4. Évite les découpages purement techniques (ex. « Backend », « Base de données ») : privilégie des tranches verticales orientées valeur métier.

Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON).
Place impérativement la clé "message" EN PREMIER pour le streaming :
{
  "message": "Synthèse claire de la proposition de structuration en français (mentionnant notamment les regroupements opérés)",
  "specPatch": { ... }
}
''';

  /// Guide de schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR L'IMPORT REVERSE SPEC :
{
  "projectName": "Nom concis du projet",
  "projectSummary": "Synthèse de la valeur produit et du périmètre audité (2 à 4 phrases)",
  "initiatives": [
    {
      "code": "INIT-01",
      "name": "Nom de l'initiative",
      "description": "Objectif produit et valeur métier",
      "priority": "must",
      "boundedContextIds": ["bc-ordering"],
      "features": [
        {
          "code": "FEAT-01",
          "name": "Gestion du cycle de vie des commandes",
          "description": "Résultat utilisateur et périmètre fonctionnel consolidé",
          "targetRelease": "MVP",
          "priority": "must",
          "boundedContextIds": ["bc-ordering"],
          "sourceFeatureIds": ["feat-order-create", "feat-order-read", "feat-submit-order"]
        }
      ]
    }
  ]
}
Règles strictes :
- Utilise uniquement des `boundedContextIds` figurant dans la liste des contextes sélectionnés.
- Chaque initiative doit contenir au moins 1 feature.
- `sourceFeatureIds` accepte plusieurs identifiants sources pour fusionner plusieurs micro-features d'audit en une seule feature verticale cohérente.
- `priority` vaut `"must"`, `"should"`, `"could"` ou `"wont"`.
''';

  /// Construit le prompt utilisateur injectant le résumé des Bounded Contexts
  /// sélectionnés, le plan courant et la consigne libre de l'utilisateur.
  static String buildPrompt({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan currentPlan,
    String userInstruction = '',
  }) {
    final selectedBcs = bundle.boundedContexts
        .where((bc) => currentPlan.selectedBoundedContextIds.contains(bc.id))
        .toList(growable: false);

    final contextSummary = <Map<String, Object?>>[
      for (final bc in selectedBcs)
        () {
          final ctx = bundle.contextFilesByBcId[bc.id];
          final bdd = bundle.bddFilesByBcId[bc.id];
          return <String, Object?>{
            'id': bc.id,
            'slug': bc.slug,
            'name': bc.name,
            'strategicType': bc.strategicType,
            'description': bc.description,
            'domain': bundle.primaryDomainNameFor(bc),
            'features': [
              if (ctx != null)
                for (final f in ctx.features)
                  {
                    'id': f.id,
                    'name': f.name,
                    'description': f.description,
                    'initiativeId': f.initiativeId,
                    'rulesCount': ctx.businessRules
                        .where((r) => r.featureIds.contains(f.id))
                        .length,
                    'eventsCount': ctx.domainEvents
                        .where((e) => e.featureIds.contains(f.id))
                        .length,
                    'flowsCount': ctx.eventStormFlows
                        .where((fl) => fl.featureIds.contains(f.id))
                        .length,
                  },
            ],
            'capabilities': [
              if (bdd != null)
                for (final c in bdd.capabilities)
                  {
                    'name': c.name,
                    'requirementsCount': c.requirements.length,
                    'scenariosCount': c.requirements.fold<int>(
                      0,
                      (sum, r) => sum + r.scenarios.length,
                    ),
                  },
            ],
            'businessObjects': [
              if (ctx != null)
                for (final o in ctx.businessObjects) o.name,
            ],
            'businessRulesCount': ctx?.businessRules.length ?? 0,
            'eventStormFlows': [
              if (ctx != null)
                for (final flow in ctx.eventStormFlows) flow.name,
            ],
          };
        }(),
    ];

    final currentPlanJson = <String, Object?>{
      'projectName': currentPlan.projectName,
      'projectSummary': currentPlan.projectSummary,
      'initiatives': [
        for (final init in currentPlan.initiatives)
          {
            'code': init.code,
            'name': init.name,
            'description': init.description,
            'priority': init.priority.name,
            'boundedContextIds': init.boundedContextIds,
            'features': [
              for (final feat in init.features)
                {
                  'code': feat.code,
                  'name': feat.name,
                  'description': feat.description,
                  'targetRelease': feat.targetRelease,
                  'priority': feat.priority.name,
                  'boundedContextIds': feat.boundedContextIds,
                  'sourceFeatureIds': feat.sourceFeatureIds,
                },
            ],
          },
      ],
    };

    const encoder = JsonEncoder.withIndent('  ');
    final guidance = userInstruction.trim().isEmpty
        ? 'Propose la meilleure organisation Projet → Initiatives → Features verticale et équilibrée (2 à 6 initiatives, 2 à 5 features par Bounded Context) en fusionnant les micro-features CRUD, symétriques, lectures simples et opérations ops via sourceFeatureIds.'
        : userInstruction.trim();

    return '''## Audit source
Dépôt : ${bundle.audit.repository.isEmpty ? 'Non renseigné' : bundle.audit.repository}
Synthèse d'audit : ${bundle.audit.summary.isEmpty ? 'Non renseignée' : bundle.audit.summary}

## Bounded Contexts sélectionnés
${encoder.convert(contextSummary)}

## Plan d'import actuel
${encoder.convert(currentPlanJson)}

## Consigne utilisateur
$guidance
''';
  }

  /// Applique le `specPatch` retourné par l'IA sur [currentPlan] en sécurisant
  /// tous les identifiants de Bounded Contexts et de features sources.
  static ReverseSpecImportAiResult applyPatch({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan currentPlan,
    required String message,
    required Map<String, Object?>? specPatch,
    required AiUsageMetrics usage,
  }) {
    if (specPatch == null || specPatch.isEmpty) {
      return ReverseSpecImportAiResult(
        message: message,
        plan: currentPlan.copyWith(aiSummary: message),
        usage: usage,
      );
    }

    final allowedBcIds = currentPlan.selectedBoundedContextIds;
    final defaultBcIds = allowedBcIds.toList(growable: false);
    final knownSourceFeatIds = <String>{
      for (final bcId in allowedBcIds)
        if (bundle.contextFilesByBcId[bcId] case final ctx?)
          for (final f in ctx.features) f.id,
    };

    final nextProjectName = _str(specPatch['projectName']).isNotEmpty
        ? _str(specPatch['projectName'])
        : currentPlan.projectName;
    final nextProjectSummary = _str(specPatch['projectSummary']).isNotEmpty
        ? _str(specPatch['projectSummary'])
        : currentPlan.projectSummary;

    final rawInitiatives = specPatch['initiatives'];
    final nextInitiatives = <ReverseSpecInitiativePlan>[];
    if (rawInitiatives is List) {
      var initSeq = 1;
      var featSeq = 1;
      for (final rawInit in rawInitiatives) {
        if (rawInit is! Map) continue;
        final initName = _str(rawInit['name']);
        if (initName.isEmpty) continue;
        final initBcIds = _filterAllowed(
          _strList(rawInit['boundedContextIds']),
          allowedBcIds,
          fallback: defaultBcIds,
        );
        final rawFeatures = rawInit['features'];
        final featPlans = <ReverseSpecFeaturePlan>[];
        if (rawFeatures is List) {
          for (final rawFeat in rawFeatures) {
            if (rawFeat is! Map) continue;
            final featName = _str(rawFeat['name']);
            if (featName.isEmpty) continue;
            final featBcIds = _filterAllowed(
              _strList(rawFeat['boundedContextIds']),
              allowedBcIds,
              fallback: initBcIds,
            );
            final sourceFeats = _strList(rawFeat['sourceFeatureIds'])
                .where(knownSourceFeatIds.contains)
                .toList(growable: false);
            featPlans.add(
              ReverseSpecFeaturePlan(
                id: 'plan_feat_${featSeq.toString().padLeft(2, '0')}',
                code: _str(rawFeat['code']).isNotEmpty
                    ? _str(rawFeat['code'])
                    : 'FEAT-${featSeq.toString().padLeft(2, '0')}',
                name: featName,
                description: _str(rawFeat['description']),
                targetRelease: _str(rawFeat['targetRelease']).isEmpty
                    ? 'MVP'
                    : _str(rawFeat['targetRelease']),
                priority: RequirementPriority.fromJson(rawFeat['priority']),
                boundedContextIds: featBcIds,
                sourceFeatureIds: sourceFeats,
              ),
            );
            featSeq++;
          }
        }
        if (featPlans.isEmpty) {
          featPlans.add(
            ReverseSpecFeaturePlan(
              id: 'plan_feat_${featSeq.toString().padLeft(2, '0')}',
              code: 'FEAT-${featSeq.toString().padLeft(2, '0')}',
              name: initName,
              description: _str(rawInit['description']),
              targetRelease: 'MVP',
              priority: RequirementPriority.fromJson(rawInit['priority']),
              boundedContextIds: initBcIds,
            ),
          );
          featSeq++;
        }
        nextInitiatives.add(
          ReverseSpecInitiativePlan(
            id: 'plan_init_${initSeq.toString().padLeft(2, '0')}',
            code: _str(rawInit['code']).isNotEmpty
                ? _str(rawInit['code'])
                : 'INIT-${initSeq.toString().padLeft(2, '0')}',
            name: initName,
            description: _str(rawInit['description']),
            priority: RequirementPriority.fromJson(rawInit['priority']),
            boundedContextIds: initBcIds,
            features: featPlans,
          ),
        );
        initSeq++;
      }
    }

    final effectiveInitiatives = nextInitiatives.isNotEmpty
        ? nextInitiatives
        : currentPlan.initiatives;

    return ReverseSpecImportAiResult(
      message: message,
      plan: currentPlan.copyWith(
        projectName: nextProjectName,
        projectSummary: nextProjectSummary,
        initiatives: effectiveInitiatives,
        aiSummary: message,
      ),
      usage: usage,
    );
  }

  static List<String> _filterAllowed(
    List<String> candidates,
    Set<String> allowed, {
    required List<String> fallback,
  }) {
    final valid = <String>[
      for (final id in candidates)
        if (allowed.contains(id)) id,
    ];
    return valid.isNotEmpty ? valid : fallback;
  }

  static String _str(Object? raw) => raw is String ? raw.trim() : '';

  static List<String> _strList(Object? raw) {
    if (raw is! List) return const <String>[];
    return [
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }
}
