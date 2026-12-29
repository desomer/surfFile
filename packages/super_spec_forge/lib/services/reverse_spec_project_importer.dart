/// Moteur déterministe de pré-découpage et d'import d'un [ReverseSpecBundle]
/// dans un [SpecForgeProject] complet (Initiatives, Features et livrables
/// initiaux des wizards Vision, Lexique, Cahier des charges, Event Storming,
/// Objets métier, Règles de gestion et BDD/Gherkin) ([ReverseSpecProjectImporter]).
library;

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/event_storming_spec.dart';
import '../models/example_mapping_spec.dart';
import '../models/impact_analysis_spec.dart';
import '../models/qa/bdd_step_catalog_entry.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_fixture_spec.dart';
import '../models/qa/qa_forge_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/reverse_spec_bundle.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../models/spec_lexicon.dart';
import '../models/spec_stage_chat.dart';
import '../models/spec_vision.dart';
import 'reverse_spec_attribute_catalog.dart';
import 'reverse_kept_difference.dart';
import 'reverse_spec_feature_merger.dart';
import 'reverse_spec_object_folding.dart';
import 'spec_coherence_analyzer.dart';

/// Statistiques consolidées des artefacts importés dans un projet.
@immutable
class ReverseSpecImportStats {
  /// Construit un récapitulatif chiffré d'import.
  const ReverseSpecImportStats({
    this.initiativesCount = 0,
    this.featuresCount = 0,
    this.lexiconTermsCount = 0,
    this.personasCount = 0,
    this.requirementsCount = 0,
    this.useCasesCount = 0,
    this.eventStormStepsCount = 0,
    this.impactFindingsCount = 0,
    this.businessObjectsCount = 0,
    this.businessRulesCount = 0,
    this.openQuestionsCount = 0,
    this.qaFixturesCount = 0,
    this.qaFixturesSkippedCount = 0,
    this.gherkinScenariosCount = 0,
    this.tddExistingCasesCount = 0,
    this.tddMissingCasesCount = 0,
    this.moderationPendingCount = 0,
    this.mergedInitiativesCount = 0,
    this.mergedFeaturesCount = 0,
    this.divergentRuleCodes = const <String>[],
    this.externalObjectLinksCount = 0,
    this.attachedObjectNames = const <String>[],
    this.foldedObjects = const <String, String>{},
    this.keptFoldableObjects = const <String, String>{},
    this.ruleDivergences = const <ReverseSpecRuleDivergence>[],
    this.keptDifferences = const <ReverseKeptDifference>[],
    this.absentFromAudit = const <String, List<String>>{},
  });

  /// Nombre d'initiatives importées.
  final int initiativesCount;

  /// Nombre de features importées.
  final int featuresCount;

  /// Nombre de termes de lexique importés.
  final int lexiconTermsCount;

  /// Nombre total de personas injectés dans Vision.
  final int personasCount;

  /// Nombre d'exigences fonctionnelles injectées dans le Cahier des charges.
  final int requirementsCount;

  /// Nombre de Use Cases injectés dans le Cahier des charges.
  final int useCasesCount;

  /// Nombre d'étapes Event Storming injectées.
  final int eventStormStepsCount;

  /// Nombre de constats d'impact injectés à l'étape 5.
  final int impactFindingsCount;

  /// Nombre d'objets métier injectés.
  final int businessObjectsCount;

  /// Nombre de règles de gestion injectées.
  final int businessRulesCount;

  /// Nombre de questions ouvertes injectées dans Example Mapping et le Lexique.
  final int openQuestionsCount;

  /// Nombre de fixtures QA (`FIX-xxx`) générées.
  final int qaFixturesCount;

  /// Jeux partiels tirés des scénarios et non repris, au-delà de la limite par
  /// feature.
  final int qaFixturesSkippedCount;

  /// Nombre de scénarios Gherkin BDD injectés.
  final int gherkinScenariosCount;

  /// Nombre de tests unitaires existants repris dans les suites TDD.
  final int tddExistingCasesCount;

  /// Nombre de tests unitaires à écrire proposés dans les suites TDD.
  final int tddMissingCasesCount;

  /// Nombre total d'artefacts marqués « À modérer » (Reverse Spec).
  final int moderationPendingCount;

  /// Parmi [initiativesCount], initiatives rattachées à une initiative existante.
  final int mergedInitiativesCount;

  /// Parmi [featuresCount], features fusionnées dans une feature existante.
  final int mergedFeaturesCount;

  /// Règles existantes conservées alors que l'audit les décrit différemment.
  final List<String> divergentRuleCodes;

  /// Liens vers un objet d'une autre feature, conservés sous forme
  /// d'identifiants (`invoiceId`).
  final int externalObjectLinksCount;

  /// Objets cités par aucune règle, aucun flux ni aucune relation, rattachés
  /// par défaut à une feature de leur contexte.
  final List<String> attachedObjectNames;

  /// Objets sans raison d'être nommés, intégrés à leur parent : nom de l'objet
  /// → attribut qui porte désormais ses champs (`Vente.customerReference`).
  final Map<String, String> foldedObjects;

  /// Objets déjà présents dans le projet qui auraient pu être intégrés à leur
  /// parent, mais laissés tels quels : nom de l'objet → raison.
  final Map<String, String> keptFoldableObjects;

  /// Règles décrites autrement par l'audit, à arbitrer.
  final List<ReverseSpecRuleDivergence> ruleDivergences;

  /// Autres valeurs du projet conservées malgré un audit différent.
  final List<ReverseKeptDifference> keptDifferences;

  /// Éléments issus d'un import précédent que cet audit ne retrouve plus, par
  /// nature (`features`, `objects`, `rules`). Rien n'est supprimé.
  final Map<String, List<String>> absentFromAudit;
}

/// Résultat complet d'un import Reverse Spec prêt à être persisté.
@immutable
class ReverseSpecImportResult {
  /// Construit le résultat d'import.
  const ReverseSpecImportResult({
    required this.project,
    required this.stats,
  });

  /// Projet SuperSpecForge créé ou enrichi (validé).
  final SpecForgeProject project;

  /// Compteurs des éléments injectés par atelier.
  final ReverseSpecImportStats stats;
}

/// Prépare le plan d'import par défaut et construit le [SpecForgeProject] cible
/// à partir d'un [ReverseSpecBundle] et d'un [ReverseSpecImportPlan].
abstract final class ReverseSpecProjectImporter {
  /// Génère un plan déterministe Projet → Initiatives → Features pour les
  /// [selectedBoundedContextIds] de [bundle].
  static ReverseSpecImportPlan buildDefaultPlan(
    ReverseSpecBundle bundle, {
    required Set<String> selectedBoundedContextIds,
  }) {
    final selectedBcs = bundle.boundedContexts
        .where((bc) => selectedBoundedContextIds.contains(bc.id))
        .toList(growable: false);
    if (selectedBcs.isEmpty) {
      return ReverseSpecImportPlan(
        projectName: _deriveProjectName(bundle, const <ReverseSpecBoundedContext>[]),
        projectSummary: bundle.audit.summary,
        selectedBoundedContextIds: const <String>{},
        initiatives: const <ReverseSpecInitiativePlan>[],
      );
    }

    final projectName = _deriveProjectName(bundle, selectedBcs);
    final summaryParts = <String>[
      if (bundle.audit.summary.trim().isNotEmpty) bundle.audit.summary.trim(),
      'Périmètre importé : ${selectedBcs.map((b) => b.name).join(', ')}.',
    ];

    // Collecter les initiatives globales + locales des contextes sélectionnés.
    final initById = <String, ReverseSpecInitiative>{
      for (final init in bundle.initiatives) init.id: init,
    };
    final featuresByInitId = <String, List<({String bcId, ReverseSpecFeature feature})>>{};
    final orphanFeaturesByBcId = <String, List<ReverseSpecFeature>>{};

    for (final bc in selectedBcs) {
      final ctxFile = bundle.contextFilesByBcId[bc.id];
      if (ctxFile == null) continue;
      for (final init in ctxFile.initiatives) {
        initById.putIfAbsent(init.id, () => init);
      }
      for (final feat in ctxFile.features) {
        if (feat.initiativeId.isNotEmpty && initById.containsKey(feat.initiativeId)) {
          featuresByInitId
              .putIfAbsent(
                feat.initiativeId,
                () => <({String bcId, ReverseSpecFeature feature})>[],
              )
              .add((bcId: bc.id, feature: feat));
        } else {
          orphanFeaturesByBcId
              .putIfAbsent(bc.id, () => <ReverseSpecFeature>[])
              .add(feat);
        }
      }
    }

    final initiativePlans = <ReverseSpecInitiativePlan>[];
    var initSeq = 1;
    var featSeq = 1;
    final coveredBcIds = <String>{};

    // 1) Initiatives ayant des features rattachées dans les BC sélectionnés.
    for (final entry in featuresByInitId.entries) {
      final init = initById[entry.key]!;
      final seenFeatIds = <String>{};
      final featPlans = <ReverseSpecFeaturePlan>[];
      final initBcIds = <String>{};
      for (final item in entry.value) {
        initBcIds.add(item.bcId);
        coveredBcIds.add(item.bcId);
        if (!seenFeatIds.add(item.feature.id)) continue;
        featPlans.add(
          ReverseSpecFeaturePlan(
            id: 'plan_feat_${featSeq.toString().padLeft(2, '0')}',
            code: 'FEAT-${featSeq.toString().padLeft(2, '0')}',
            name: item.feature.name,
            description: item.feature.description,
            targetRelease: 'MVP',
            priority: RequirementPriority.must,
            boundedContextIds: <String>[item.bcId],
            sourceFeatureIds: <String>[item.feature.id],
          ),
        );
        featSeq++;
      }
      if (featPlans.isNotEmpty) {
        initiativePlans.add(
          ReverseSpecInitiativePlan(
            id: 'plan_init_${initSeq.toString().padLeft(2, '0')}',
            code: 'INIT-${initSeq.toString().padLeft(2, '0')}',
            name: init.name,
            description: init.description,
            priority: RequirementPriority.must,
            boundedContextIds: initBcIds.toList(growable: false),
            features: featPlans,
          ),
        );
        initSeq++;
      }
    }

    // 2) Bounded Contexts ayant des features sans initiative ou aucune feature détaillée.
    for (final bc in selectedBcs) {
      final orphans = orphanFeaturesByBcId[bc.id] ?? const <ReverseSpecFeature>[];
      if (orphans.isNotEmpty) {
        final featPlans = <ReverseSpecFeaturePlan>[];
        for (final feat in orphans) {
          featPlans.add(
            ReverseSpecFeaturePlan(
              id: 'plan_feat_${featSeq.toString().padLeft(2, '0')}',
              code: 'FEAT-${featSeq.toString().padLeft(2, '0')}',
              name: feat.name,
              description: feat.description,
              targetRelease: 'MVP',
              priority: RequirementPriority.must,
              boundedContextIds: <String>[bc.id],
              sourceFeatureIds: <String>[feat.id],
            ),
          );
          featSeq++;
        }
        initiativePlans.add(
          ReverseSpecInitiativePlan(
            id: 'plan_init_${initSeq.toString().padLeft(2, '0')}',
            code: 'INIT-${initSeq.toString().padLeft(2, '0')}',
            name: bc.name,
            description: bc.description,
            priority: RequirementPriority.must,
            boundedContextIds: <String>[bc.id],
            features: featPlans,
          ),
        );
        initSeq++;
        coveredBcIds.add(bc.id);
      } else if (!coveredBcIds.contains(bc.id)) {
        // Aucun détail de feature dans ce BC : créer 1 initiative + 1 feature par capacité BDD ou par BC.
        final bddFile = bundle.bddFilesByBcId[bc.id];
        final featPlans = <ReverseSpecFeaturePlan>[];
        if (bddFile != null && bddFile.capabilities.isNotEmpty) {
          for (final cap in bddFile.capabilities) {
            featPlans.add(
              ReverseSpecFeaturePlan(
                id: 'plan_feat_${featSeq.toString().padLeft(2, '0')}',
                code: 'FEAT-${featSeq.toString().padLeft(2, '0')}',
                name: cap.name,
                description: cap.description,
                targetRelease: 'MVP',
                priority: RequirementPriority.must,
                boundedContextIds: <String>[bc.id],
              ),
            );
            featSeq++;
          }
        } else {
          featPlans.add(
            ReverseSpecFeaturePlan(
              id: 'plan_feat_${featSeq.toString().padLeft(2, '0')}',
              code: 'FEAT-${featSeq.toString().padLeft(2, '0')}',
              name: bc.name,
              description: bc.description,
              targetRelease: 'MVP',
              priority: RequirementPriority.must,
              boundedContextIds: <String>[bc.id],
            ),
          );
          featSeq++;
        }
        initiativePlans.add(
          ReverseSpecInitiativePlan(
            id: 'plan_init_${initSeq.toString().padLeft(2, '0')}',
            code: 'INIT-${initSeq.toString().padLeft(2, '0')}',
            name: bc.name,
            description: bc.description,
            priority: RequirementPriority.must,
            boundedContextIds: <String>[bc.id],
            features: featPlans,
          ),
        );
        initSeq++;
      }
    }

    return ReverseSpecImportPlan(
      projectName: projectName,
      projectSummary: summaryParts.join('\n'),
      selectedBoundedContextIds: selectedBcs.map((b) => b.id).toSet(),
      initiatives: initiativePlans,
    );
  }

  /// Construit (ou enrichit [existingProject]) le [SpecForgeProject] complet
  /// avec ses initiatives, features et livrables initiaux des wizards.
  ///
  /// La fusion est idempotente : une feature déjà importée (même exigences
  /// d'audit ou même nom) est enrichie par [ReverseSpecFeatureMerger] au lieu
  /// d'être dupliquée, et son contenu existant est conservé.
  static ReverseSpecImportResult buildProject({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan plan,
    required ReverseSpecImportOptions options,
    SpecForgeProject? existingProject,
  }) {
    if (plan.initiatives.isEmpty || plan.totalFeaturesCount == 0) {
      throw const FormatException(
        'Le plan d’import doit contenir au moins une initiative et une feature.',
      );
    }

    final now = DateTime.now().toUtc();
    if (!options.createNewProject && existingProject == null) {
      throw const FormatException(
        'Aucun projet existant à enrichir : ouvrez ou désignez le projet cible, ou créez un nouveau projet.',
      );
    }
    final isMerge = !options.createNewProject && existingProject != null;
    final existingFeatureIdByPlan = isMerge
        ? _matchExistingFeatures(
            bundle: bundle,
            plan: plan,
            existingProject: existingProject,
          )
        : const <ReverseSpecFeaturePlan, String>{};

    // 1) Lexique projet partagé (étape 2) + modération projet
    final lexiconModEntries = <ReverseSpecModerationEntry>[];
    final importedLexicon = options.importLexicon || options.importOpenQuestions
        ? _buildLexicon(
            bundle,
            plan.selectedBoundedContextIds,
            includeTerms: options.importLexicon,
            includeGlossaryOpenQuestions: options.importOpenQuestions,
            moderationCollector: lexiconModEntries,
          )
        : SpecLexicon.empty;
    final mergedLexicon = isMerge
        ? _mergeLexicons(existingProject.lexicon, importedLexicon)
        : importedLexicon;
    final importedProjectModeration =
        ReverseSpecModerationRegistry.fromEntries(lexiconModEntries);
    // Ne suivre que les termes réellement ajoutés : un terme déjà présent (et
    // éventuellement déjà relu) ne doit pas revenir « à modérer ».
    final knownTermIds = <String>{
      if (isMerge)
        for (final term in existingProject.lexicon.terms) term.id,
    };
    final mergedTermIds = {for (final term in mergedLexicon.terms) term.id};
    final mergedProjectModeration = isMerge
        ? existingProject.reverseSpecModeration.merge(
            importedProjectModeration.whereEntries(
              (entry) =>
                  entry.artifactKind != ReverseSpecArtifactKind.lexiconTerm ||
                  (mergedTermIds.contains(entry.artifactId) &&
                      !knownTermIds.contains(entry.artifactId)),
            ),
          )
        : importedProjectModeration;

    // 2) Construction des Initiatives & Features pré-remplies
    var totalPersonas = 0;
    var totalRequirements = 0;
    var totalUseCases = 0;
    var totalEsSteps = 0;
    var totalImpactFindings = 0;
    var totalObjects = 0;
    var totalRules = 0;
    var totalOpenQuestions = importedLexicon.ambiguousTerms.length;
    var totalQaFixtures = 0;
    var totalQaFixturesSkipped = 0;
    var totalGherkinScenarios = 0;
    var totalTddExisting = 0;
    var totalTddMissing = 0;
    var totalPendingModeration = mergedProjectModeration.pendingCount;

    final createdInitiatives = <SpecInitiative>[];
    String? firstFeatureId;

    // Conservation du code d'origine des règles (ex. RG-M-001, RG-ORD-001)
    // avec repli sans collision en séquence globale RG-NNN lorsque le code est
    // absent, générique ("RG") ou déjà attribué à une autre règle.
    var nextRuleSeq = 1;
    final rgNumericPattern = RegExp(r'^RG-(\d+)$', caseSensitive: false);
    void bumpNextRuleSeq(String rawCode) {
      final m = rgNumericPattern.firstMatch(rawCode.trim());
      if (m != null) {
        final numVal = int.tryParse(m.group(1)!) ?? 0;
        if (numVal >= nextRuleSeq) nextRuleSeq = numVal + 1;
      }
    }

    final usedRuleCodes = <String>{};
    final existingTitlesByCodeLower = <String, Set<String>>{};
    // Règles déjà importées dans une feature rapprochée : leur code est repris
    // même si l'audit a reformulé leur titre.
    final knownCodeBySpecRuleId = <String, String>{};
    if (isMerge) {
      final matchedFeatureIds = existingFeatureIdByPlan.values.toSet();
      for (final feat in existingProject.allFeatures) {
        if (!matchedFeatureIds.contains(feat.id)) continue;
        for (final rule in feat.businessRules) {
          if (rule.code.trim().isNotEmpty) {
            knownCodeBySpecRuleId.putIfAbsent(rule.id, () => rule.code.trim());
          }
        }
      }
      for (final existingFeat in existingProject.allFeatures) {
        for (final existingRule in existingFeat.businessRules) {
          final codeTrimmed = existingRule.code.trim();
          if (codeTrimmed.isEmpty) continue;
          final codeLower = codeTrimmed.toLowerCase();
          usedRuleCodes.add(codeLower);
          bumpNextRuleSeq(codeTrimmed);
          final titleLower = existingRule.title.trim().toLowerCase();
          if (titleLower.isNotEmpty) {
            existingTitlesByCodeLower
                .putIfAbsent(codeLower, () => <String>{})
                .add(titleLower);
          }
        }
      }
    }
    // Réserver la plage numérique des codes RG-NNN déjà présents dans le bundle
    // pour qu'un repli n'entre pas en collision avec une règle visitée plus tard.
    for (final macroRule in bundle.macroBusinessRules) {
      bumpNextRuleSeq(macroRule.code);
    }
    for (final ctx in bundle.contextFilesByBcId.values) {
      for (final rule in ctx.businessRules) {
        bumpNextRuleSeq(rule.code);
      }
    }

    final globalRuleCodeByReverseId = <String, String>{};
    final globalRuleCodeByNormalizedTitle = <String, String>{};
    final allocatedOwnerByCodeLower = <String, String>{};

    String allocateGlobalRuleCode(ReverseSpecBusinessRule rule) {
      final idKey = rule.id.trim();
      final existingById = idKey.isNotEmpty
          ? globalRuleCodeByReverseId[idKey]
          : null;
      if (existingById != null) return existingById;

      final knownCode = idKey.isNotEmpty
          ? knownCodeBySpecRuleId[_safeId('rg', idKey)]
          : null;
      if (knownCode != null) {
        globalRuleCodeByReverseId[idKey] = knownCode;
        allocatedOwnerByCodeLower[knownCode.toLowerCase()] = idKey;
        return knownCode;
      }

      final titleKey = rule.title.trim().toLowerCase();
      if (titleKey.isNotEmpty &&
          globalRuleCodeByNormalizedTitle.containsKey(titleKey)) {
        final existingByTitle = globalRuleCodeByNormalizedTitle[titleKey]!;
        if (idKey.isNotEmpty) {
          globalRuleCodeByReverseId[idKey] = existingByTitle;
        }
        return existingByTitle;
      }

      final rawCode = rule.code.trim();
      final rawCodeLower = rawCode.toLowerCase();
      final hasExplicitCode = rawCode.isNotEmpty && rawCodeLower != 'rg';
      final matchesExistingSameRule =
          hasExplicitCode &&
          titleKey.isNotEmpty &&
          (existingTitlesByCodeLower[rawCodeLower]?.contains(titleKey) ??
              false);
      final alreadyOwnedByAnother =
          allocatedOwnerByCodeLower.containsKey(rawCodeLower) &&
          allocatedOwnerByCodeLower[rawCodeLower] != idKey;
      final canPreserveOriginalCode =
          hasExplicitCode &&
          !alreadyOwnedByAnother &&
          (!usedRuleCodes.contains(rawCodeLower) || matchesExistingSameRule);

      String code;
      if (canPreserveOriginalCode) {
        code = rawCode;
      } else {
        do {
          code = 'RG-${nextRuleSeq.toString().padLeft(3, '0')}';
          nextRuleSeq++;
        } while (usedRuleCodes.contains(code.toLowerCase()));
      }

      final finalLower = code.toLowerCase();
      usedRuleCodes.add(finalLower);
      if (idKey.isNotEmpty) {
        globalRuleCodeByReverseId[idKey] = code;
        allocatedOwnerByCodeLower[finalLower] = idKey;
      } else {
        allocatedOwnerByCodeLower[finalLower] = titleKey;
      }
      if (titleKey.isNotEmpty) {
        globalRuleCodeByNormalizedTitle[titleKey] = code;
      }
      return code;
    }

    // Pré-allouer les codes des règles macro pour résoudre parentRuleCode dès
    // la première feature, même si la règle macro ne s'applique pas à toutes.
    for (final macroRule in bundle.macroBusinessRules) {
      allocateGlobalRuleCode(macroRule);
    }

    // Réunir les featureIds explicites de chaque règle macro à travers tous
    // les fichiers bounded-contexts/*.json (et index.json s'il en déclare).
    final explicitMacroFeatureIdsByRuleId =
        _collectExplicitMacroFeatureIds(bundle);
    final attributeCatalog = ReverseSpecAttributeCatalog(bundle);
    final folded = options.importBusinessObjects
        ? ReverseSpecObjectFolding.analyze(
            bundle,
            contextIds: plan.selectedBoundedContextIds.toSet(),
            catalog: attributeCatalog,
          )
        : const <String, ReverseSpecFoldedObject>{};
    final foldedObjects = <String, String>{};
    final keptFoldableObjects = <String, String>{};
    final ruleDivergences = <ReverseSpecRuleDivergence>[];
    final keptDifferences = <ReverseKeptDifference>[];
    final isolatedObjects = _assignIsolatedObjects(
      bundle,
      plan,
      attributeCatalog,
      folded.keys.toSet(),
    );
    var externalObjectLinksCount = 0;

    final mergedFeaturesById = <String, SpecFeatureSpec>{
      if (isMerge)
        for (final feat in existingProject.allFeatures) feat.id: feat,
    };
    final addedFeaturesByInitiativeId = <String, List<SpecFeatureSpec>>{};
    final usedFeatureCodes = <String>{
      if (isMerge)
        for (final feat in existingProject.allFeatures)
          feat.code.trim().toUpperCase(),
    };
    final usedInitiativeCodes = <String>{
      if (isMerge)
        for (final init in existingProject.initiatives)
          init.code.trim().toUpperCase(),
    };
    final divergentRuleCodes = <String>{};
    var featuresCount = 0;
    var mergedFeaturesCount = 0;
    var initiativesCount = 0;
    var mergedInitiativesCount = 0;

    for (final initPlan in plan.initiatives) {
      if (initPlan.features.isEmpty) continue;
      final createdFeatures = <SpecFeatureSpec>[];
      String? siblingInitiativeId;
      for (final featPlan in initPlan.features) {
        final built = _buildFeatureSpec(
          bundle: bundle,
          plan: plan,
          initPlan: initPlan,
          featPlan: featPlan,
          options: options,
          allocateRuleCode: allocateGlobalRuleCode,
          globalRuleCodeByReverseId: globalRuleCodeByReverseId,
          explicitMacroFeatureIdsByRuleId: explicitMacroFeatureIdsByRuleId,
          isolatedObjectIds:
              isolatedObjects.idsByPlan[featPlan] ?? const <String>{},
          attributeCatalog: attributeCatalog,
          folded: folded,
        );
        featuresCount++;
        for (final object in built.foldedObjects) {
          final fold = folded.values.firstWhere(
            (f) => _safeId('obj', f.object.id) == object.id,
          );
          foldedObjects[object.name] =
              '${fold.parent.name}.${fold.attributePath}';
        }
        externalObjectLinksCount += built.externalObjectLinksCount;
        totalPersonas += built.personasCount;
        totalRequirements += built.requirementsCount;
        totalUseCases += built.useCasesCount;
        totalEsSteps += built.eventStormStepsCount;
        totalImpactFindings += built.impactFindingsCount;
        totalObjects += built.businessObjectsCount;
        totalRules += built.businessRulesCount;
        totalOpenQuestions += built.openQuestionsCount;
        totalQaFixtures += built.qaFixturesCount;
        totalQaFixturesSkipped += built.qaFixturesSkippedCount;
        totalGherkinScenarios += built.gherkinScenariosCount;
        for (final suite in built.feature.qaSpec.tddSuites) {
          for (final testCase in suite.cases) {
            testCase.presence == TddTestPresence.existing
                ? totalTddExisting++
                : totalTddMissing++;
          }
        }

        final matchedId = existingFeatureIdByPlan[featPlan];
        final matched = matchedId == null ? null : mergedFeaturesById[matchedId];
        if (isMerge && matched != null) {
          final outcome = ReverseSpecFeatureMerger.merge(
            existing: matched,
            imported: built.feature,
            foldedObjects: built.foldedObjects,
            acceptedRuleKeys: options.acceptedAuditRuleKeys,
            auditedAt: DateTime.tryParse(bundle.audit.generatedAt),
          );
          keptFoldableObjects.addAll(outcome.keptFoldableObjects);
          ruleDivergences.addAll(outcome.ruleDivergences);
          keptDifferences.addAll(outcome.keptDifferences);
          mergedFeaturesById[matched.id] = outcome.feature;
          divergentRuleCodes.addAll(outcome.divergentRuleCodes);
          mergedFeaturesCount++;
          siblingInitiativeId ??= existingProject.initiatives
              .where((i) => i.featureById(matched.id) != null)
              .firstOrNull
              ?.id;
          continue;
        }
        totalPendingModeration += built.feature.reverseSpecModeration.pendingCount;
        firstFeatureId ??= built.feature.id;
        createdFeatures.add(
          isMerge
              ? built.feature.copyWith(
                  code: _freeCode(built.feature.code, 'FEAT', usedFeatureCodes),
                )
              : built.feature,
        );
      }
      initiativesCount++;
      final existingInitiativeId = isMerge
          ? (existingProject.initiatives
                    .where(
                      (i) =>
                          i.name.trim().toLowerCase() ==
                          initPlan.name.trim().toLowerCase(),
                    )
                    .firstOrNull
                    ?.id ??
                siblingInitiativeId)
          : null;
      if (existingInitiativeId != null) {
        mergedInitiativesCount++;
        addedFeaturesByInitiativeId
            .putIfAbsent(existingInitiativeId, () => <SpecFeatureSpec>[])
            .addAll(createdFeatures);
        continue;
      }
      if (createdFeatures.isEmpty) continue;
      createdInitiatives.add(
        SpecInitiative.create(
          code: isMerge
              ? _freeCode(initPlan.code, 'INIT', usedInitiativeCodes)
              : (initPlan.code.trim().isNotEmpty
                    ? initPlan.code.trim()
                    : 'INIT'),
          name: initPlan.name.trim().isNotEmpty
              ? initPlan.name.trim()
              : 'Initiative importée',
          description: initPlan.description.trim(),
          priority: initPlan.priority,
          status: SpecPortfolioStatus.inProgress,
          features: createdFeatures,
        ),
      );
    }

    if (mergedFeaturesCount == 0 && firstFeatureId == null) {
      throw const FormatException(
        'Aucune feature valide n’a pu être construite depuis le plan d’import.',
      );
    }

    final lexiconStageState = mergedLexicon.hasContent
        ? SpecStageState(
            stage: SpecForgeStage.lexicon,
            status: SpecStageStatus.inProgress,
            stageSummary:
                '${mergedLexicon.terms.length} terme(s) importé(s) depuis l’audit reverse engineering.',
          )
        : SpecStageState(stage: SpecForgeStage.lexicon);

    final importedAuditReport = _buildAuditReport(
      bundle,
      selectedBcIds: plan.selectedBoundedContextIds,
      importedAt: now,
    );
    final mergedAuditReport = isMerge && existingProject.reverseSpecAuditReport != null
        ? (importedAuditReport != null
              ? existingProject.reverseSpecAuditReport!.merge(importedAuditReport)
              : existingProject.reverseSpecAuditReport)
        : importedAuditReport;

    final SpecForgeProject rawProject;
    if (isMerge) {
      rawProject = existingProject.copyWith(
        updatedAt: now,
        lexicon: mergedLexicon,
        lexiconStageState: mergedLexicon == existingProject.lexicon
            ? existingProject.lexiconStageState
            : existingProject.lexiconStageState.copyWith(
                status: lexiconStageState.status,
                stageSummary: lexiconStageState.stageSummary,
              ),
        reverseSpecModeration: mergedProjectModeration,
        reverseSpecAuditReport: mergedAuditReport,
        initiatives: <SpecInitiative>[
          for (final init in existingProject.initiatives)
            init.copyWith(
              features: <SpecFeatureSpec>[
                for (final feat in init.features) mergedFeaturesById[feat.id]!,
                ...?addedFeaturesByInitiativeId[init.id],
              ],
            ),
          ...createdInitiatives,
        ],
        // Garder la feature en cours si l'import n'en ajoute aucune.
        activeFeatureId: firstFeatureId ?? existingProject.activeFeatureId,
      );
    } else {
      final projectName = plan.projectName.trim().isNotEmpty
          ? plan.projectName.trim()
          : 'Projet Reverse Engineering';
      final initialIdea = plan.projectSummary.trim().isNotEmpty
          ? plan.projectSummary.trim()
          : 'Spécification initialisée par reverse engineering ($projectName).';
      rawProject = SpecForgeProject(
        id: 'proj_${shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')}',
        name: projectName,
        initialIdea: initialIdea,
        createdAt: now,
        updatedAt: now,
        lexicon: mergedLexicon,
        lexiconStageState: lexiconStageState,
        reverseSpecModeration: mergedProjectModeration,
        reverseSpecAuditReport: mergedAuditReport,
        initiatives: createdInitiatives,
        activeFeatureId: firstFeatureId,
      );
    }

    final issues = SpecCoherenceAnalyzer.analyze(rawProject);
    final finalProject = rawProject.copyWith(coherenceIssues: issues);
    finalProject.validate();

    return ReverseSpecImportResult(
      project: finalProject,
      stats: ReverseSpecImportStats(
        initiativesCount: initiativesCount,
        featuresCount: featuresCount,
        mergedInitiativesCount: mergedInitiativesCount,
        mergedFeaturesCount: mergedFeaturesCount,
        divergentRuleCodes: divergentRuleCodes.toList(growable: false),
        externalObjectLinksCount: externalObjectLinksCount,
        foldedObjects: {
          for (final entry in foldedObjects.entries)
            if (!keptFoldableObjects.containsKey(entry.key))
              entry.key: entry.value,
        },
        keptFoldableObjects: keptFoldableObjects,
        ruleDivergences: ruleDivergences,
        keptDifferences: keptDifferences,
        absentFromAudit: isMerge
            ? _absentFromAudit(
                existingProject,
                bundle,
                plan,
                options,
                matchedFeatureIds: existingFeatureIdByPlan.values.toSet(),
              )
            : const <String, List<String>>{},
        attachedObjectNames: options.importBusinessObjects
            ? isolatedObjects.names
            : const <String>[],
        lexiconTermsCount: importedLexicon.terms.length,
        personasCount: totalPersonas,
        requirementsCount: totalRequirements,
        useCasesCount: totalUseCases,
        eventStormStepsCount: totalEsSteps,
        impactFindingsCount: totalImpactFindings,
        businessObjectsCount: totalObjects,
        businessRulesCount: totalRules,
        openQuestionsCount: totalOpenQuestions,
        qaFixturesCount: totalQaFixtures,
        qaFixturesSkippedCount: totalQaFixturesSkipped,
        gherkinScenariosCount: totalGherkinScenarios,
        tddExistingCasesCount: totalTddExisting,
        tddMissingCasesCount: totalTddMissing,
        moderationPendingCount: isMerge
            ? finalProject.reverseSpecModeration.pendingCount +
                  finalProject.allFeatures.fold<int>(
                    0,
                    (sum, f) => sum + f.reverseSpecModeration.pendingCount,
                  )
            : totalPendingModeration,
      ),
    );
  }

  /// Éléments importés auparavant et absents de [bundle].
  ///
  /// Un audit partiel ne prouve aucune disparition. Une saisie manuelle n'est
  /// jamais signalée : seuls comptent les éléments suivis en modération ou
  /// portant un identifiant d'audit.
  static Map<String, List<String>> _absentFromAudit(
    SpecForgeProject existing,
    ReverseSpecBundle bundle,
    ReverseSpecImportPlan plan,
    ReverseSpecImportOptions options, {
    required Set<String> matchedFeatureIds,
  }) {
    if (bundle.audit.status != 'complete') return const <String, List<String>>{};
    String key(String raw) => raw.trim().toLowerCase();
    final contexts = bundle.contextFilesByBcId.values;
    final objects = {
      for (final ctx in contexts)
        for (final o in ctx.businessObjects) ...{
          _safeId('obj', o.id),
          key(o.name),
          ...o.technicalNames.map(key),
        },
    };
    final rules = {
      for (final r in [
        ...bundle.macroBusinessRules,
        for (final ctx in contexts) ...ctx.businessRules,
      ]) ...{_safeId('rg', r.id), key(r.code), key(r.title)},
    };
    final contextNames = {
      for (final bc in bundle.boundedContexts)
        if (plan.selectedBoundedContextIds.contains(bc.id)) bc.name,
    };
    final absentFeatures = <String>[];
    final absentObjects = <String>{};
    final absentRules = <String>{};
    for (final feature in existing.allFeatures) {
      final registry = feature.reverseSpecModeration;
      if (!matchedFeatureIds.contains(feature.id)) {
        // Une feature d'un autre contexte ou dépôt n'est pas concernée.
        if (registry.entries.values.any(
          (e) => contextNames.contains(e.sourceContext),
        )) {
          absentFeatures.add(feature.name);
        }
        continue;
      }
      bool imported(ReverseSpecArtifactKind kind, String id, String prefix) =>
          id.startsWith(prefix) || registry.entryFor(kind, id) != null;
      if (options.importBusinessObjects) {
        for (final o in feature.businessObjects) {
          if (imported(ReverseSpecArtifactKind.businessObject, o.id, 'obj-') &&
              !objects.contains(o.id) &&
              !objects.contains(key(o.technicalName)) &&
              !objects.contains(key(o.name))) {
            absentObjects.add('${o.name} (${o.technicalName})');
          }
        }
      }
      if (options.importBusinessRules) {
        for (final r in feature.businessRules) {
          if (imported(ReverseSpecArtifactKind.businessRule, r.id, 'rg-') &&
              !rules.contains(r.id) &&
              !rules.contains(key(r.code)) &&
              !rules.contains(key(r.title))) {
            absentRules.add('${r.code} : ${r.title}');
          }
        }
      }
    }
    return <String, List<String>>{
      if (absentFeatures.isNotEmpty) 'features': absentFeatures,
      if (absentObjects.isNotEmpty) 'objects': absentObjects.toList(),
      if (absentRules.isNotEmpty) 'rules': absentRules.toList(),
    };
  }

  /// Associe chaque feature de [plan] à la feature de [existingProject] issue
  /// du même périmètre d'audit, le cas échéant.
  ///
  /// Les exigences importées propres à la feature sont comparées d'abord (ce
  /// qui retrouve une feature renommée ou consolidée depuis), puis le nom.
  static Map<ReverseSpecFeaturePlan, String> _matchExistingFeatures({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan plan,
    required SpecForgeProject existingProject,
  }) {
    final matches = Map<ReverseSpecFeaturePlan, String>.identity();
    final existing = existingProject.allFeatures;
    final planned = <ReverseSpecFeaturePlan>[
      for (final initPlan in plan.initiatives) ...initPlan.features,
    ];

    // Une exigence partagée par plusieurs features du plan n'identifie rien.
    final requirementIds = [
      for (final featPlan in planned)
        _plannedRequirementIds(bundle, plan, featPlan),
    ];
    final occurrences = <String, int>{};
    for (final ids in requirementIds) {
      for (final id in ids) {
        occurrences[id] = (occurrences[id] ?? 0) + 1;
      }
    }
    final claimed = <String>{};
    for (var i = 0; i < planned.length; i++) {
      final exclusiveIds = requirementIds[i]
          .where((id) => occurrences[id] == 1)
          .toSet();
      String? bestId;
      var bestScore = 0;
      for (final feat in existing) {
        final score = feat.cahierDesCharges.functionalRequirements
            .where((r) => exclusiveIds.contains(r.id))
            .length;
        if (score > bestScore) {
          bestScore = score;
          bestId = feat.id;
        }
      }
      if (bestId != null && bestScore * 2 >= exclusiveIds.length) {
        matches[planned[i]] = bestId;
        claimed.add(bestId);
      }
    }
    for (final featPlan in planned) {
      if (matches.containsKey(featPlan)) continue;
      final name = featPlan.name.trim().toLowerCase();
      final sameName = existing
          .where(
            (f) =>
                !claimed.contains(f.id) && f.name.trim().toLowerCase() == name,
          )
          .firstOrNull;
      if (sameName == null) continue;
      matches[featPlan] = sameName.id;
      claimed.add(sameName.id);
    }
    return matches;
  }

  /// Identifiants d'exigences que [_buildFeatureSpec] produira pour [featPlan].
  static Set<String> _plannedRequirementIds(
    ReverseSpecBundle bundle,
    ReverseSpecImportPlan plan,
    ReverseSpecFeaturePlan featPlan,
  ) {
    final bcIds = featPlan.boundedContextIds.isNotEmpty
        ? featPlan.boundedContextIds
        : plan.selectedBoundedContextIds.toList(growable: false);
    final sourceFeatIds = featPlan.sourceFeatureIds.toSet();
    final ids = <String>{
      for (final bcId in bcIds)
        if (bundle.bddFilesByBcId[bcId] case final bdd?)
          for (final cap in bdd.capabilities)
            for (final req in _scopedBddRequirementsForCapability(
              bdd,
              cap,
              sourceFeatIds,
            ))
              _safeId('exf', '${bcId}_${req.id}'),
    };
    if (ids.isNotEmpty) return ids;
    return <String>{
      for (final bcId in bcIds)
        if (bundle.contextFilesByBcId[bcId] case final ctx?)
          for (final feat in ctx.features)
            if (sourceFeatIds.isEmpty || sourceFeatIds.contains(feat.id))
              _safeId('exf', '${bcId}_${feat.id}'),
    };
  }

  /// Retourne [code] s'il est libre, sinon le prochain `PREFIX-NN` disponible.
  static String _freeCode(String code, String prefix, Set<String> used) {
    final trimmed = code.trim();
    if (trimmed.isNotEmpty && used.add(trimmed.toUpperCase())) return trimmed;
    var index = 1;
    while (!used.add('$prefix-${index.toString().padLeft(2, '0')}')) {
      index++;
    }
    return '$prefix-${index.toString().padLeft(2, '0')}';
  }

  /// Estime rapidement le nombre d'artefacts qui seront injectés dans [featPlan]
  /// pour l'aperçu dans l'UI de l'étape 3.
  static ({
    int objects,
    int rules,
    int flows,
    int openQuestions,
    int bddRequirements,
    int bddScenarios,
    int tddCases,
  })
  previewCountsForFeature(
    ReverseSpecBundle bundle,
    ReverseSpecFeaturePlan featPlan,
  ) {
    final bcIds = featPlan.boundedContextIds.toSet();
    final sourceFeatIds = featPlan.sourceFeatureIds.toSet();
    final objIds = <String>{};
    final ruleIds = <String>{};
    final flowIds = <String>{};
    final questionIds = <String>{};
    var bddReqs = 0;
    var bddScns = 0;
    var tddCases = 0;

    for (final bcId in bcIds) {
      final ctx = bundle.contextFilesByBcId[bcId];
      final bdd = bundle.bddFilesByBcId[bcId];
      final scopedRules = ctx == null
          ? const <ReverseSpecBusinessRule>[]
          : _filterByFeatureScope(
              ctx.businessRules,
              (r) => r.featureIds,
              sourceFeatIds,
            );
      final scopedFlows = ctx == null
          ? const <ReverseSpecEventStormFlow>[]
          : _filterByFeatureScope(
              ctx.eventStormFlows,
              (f) => f.featureIds,
              sourceFeatIds,
            );
      final scopedBddReqs = bdd == null
          ? const <ReverseSpecBddRequirement>[]
          : [
              for (final cap in bdd.capabilities)
                ..._scopedBddRequirementsForCapability(
                  bdd,
                  cap,
                  sourceFeatIds,
                ),
            ];
      if (ctx != null) {
        final scopedObjs = _scopedBusinessObjectsForFeature(
          ctx: ctx,
          sourceFeatIds: sourceFeatIds,
          scopedRules: scopedRules,
          scopedFlows: scopedFlows,
          scopedBddReqs: scopedBddReqs,
        );
        for (final obj in scopedObjs) {
          objIds.add(obj.id);
        }
        for (final rule in scopedRules) {
          ruleIds.add(rule.id);
        }
        for (final flow in scopedFlows) {
          flowIds.add(flow.id);
        }
        final scopedLocalIds = <String>{
          ...sourceFeatIds,
          for (final o in scopedObjs) o.id,
          for (final r in scopedRules) r.id,
          for (final e in ctx.domainEvents)
            if (_matchesFeatureScope(e.featureIds, sourceFeatIds)) e.id,
        };
        for (final q in ctx.openQuestions) {
          if (_matchesQuestionScope(
            q,
            sourceFeatIds: sourceFeatIds,
            bcIds: bcIds,
            scopedArtifactIds: scopedLocalIds,
          )) {
            questionIds.add(q.id);
          }
        }
      }
      if (bdd != null) {
        for (final q in bdd.openQuestions) {
          if (_matchesQuestionScope(
            q,
            sourceFeatIds: sourceFeatIds,
            bcIds: bcIds,
            scopedArtifactIds: <String>{...sourceFeatIds, ...objIds, ...ruleIds},
          )) {
            questionIds.add(q.id);
          }
        }
        for (final suite in _scopedTddSuites(bundle, bdd, sourceFeatIds)) {
          tddCases += suite.cases.length;
        }
        for (final req in scopedBddReqs) {
          bddReqs++;
          bddScns += req.scenarios.length;
        }
      }
    }
    final explicitMacroFeatureIdsByRuleId =
        _collectExplicitMacroFeatureIds(bundle);
    for (final macroRule in bundle.macroBusinessRules) {
      if (_macroRuleAppliesToFeature(
        macroRule: macroRule,
        bcIds: bcIds,
        sourceFeatIds: sourceFeatIds,
        explicitMacroFeatureIdsByRuleId: explicitMacroFeatureIdsByRuleId,
      )) {
        ruleIds.add(macroRule.id);
      }
    }
    for (final q in _collectIndexQuestionsForScope(
      bundle,
      bcIds: bcIds,
      localArtifactIds: <String>{...bcIds, ...objIds, ...ruleIds, ...sourceFeatIds},
    )) {
      questionIds.add(q.id);
    }
    return (
      objects: objIds.length,
      rules: ruleIds.length,
      flows: flowIds.length,
      openQuestions: questionIds.length,
      bddRequirements: bddReqs,
      bddScenarios: bddScns,
      tddCases: tddCases,
    );
  }

  static ({
    SpecFeatureSpec feature,
    int personasCount,
    int requirementsCount,
    int useCasesCount,
    int eventStormStepsCount,
    int impactFindingsCount,
    int businessObjectsCount,
    int businessRulesCount,
    int openQuestionsCount,
    int qaFixturesCount,
    int qaFixturesSkippedCount,
    int gherkinScenariosCount,
    int externalObjectLinksCount,
    List<BusinessObjectSpec> foldedObjects,
  })
  _buildFeatureSpec({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan plan,
    required ReverseSpecInitiativePlan initPlan,
    required ReverseSpecFeaturePlan featPlan,
    required ReverseSpecImportOptions options,
    required String Function(ReverseSpecBusinessRule rule) allocateRuleCode,
    required Map<String, String> globalRuleCodeByReverseId,
    required Map<String, Set<String>> explicitMacroFeatureIdsByRuleId,
    Set<String> isolatedObjectIds = const <String>{},
    required ReverseSpecAttributeCatalog attributeCatalog,
    Map<String, ReverseSpecFoldedObject> folded =
        const <String, ReverseSpecFoldedObject>{},
  }) {
    var externalObjectLinksCount = 0;
    final foldedObjects = <BusinessObjectSpec>[];
    final bcIds = featPlan.boundedContextIds.isNotEmpty
        ? featPlan.boundedContextIds
        : plan.selectedBoundedContextIds.toList(growable: false);
    final bcIdSet = bcIds.toSet();
    final sourceFeatIds = featPlan.sourceFeatureIds.toSet();
    final ctxFiles = <ReverseSpecContextFile>[
      for (final bcId in bcIds) ?bundle.contextFilesByBcId[bcId],
    ];
    final moderationEntries = <ReverseSpecModerationEntry>[];
    final primaryContextLabel = bcIds
        .map((id) => bundle.boundedContextById(id)?.name ?? id)
        .join(', ');

    void trackModeration({
      required ReverseSpecArtifactKind kind,
      required String id,
      String assessment = 'observed',
      String? sourceContext,
      List<String> evidenceIds = const <String>[],
    }) {
      if (id.trim().isEmpty) return;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: kind,
          artifactId: id,
          assessment: ReverseSpecAssessment.fromJson(assessment),
          sourceContext: sourceContext ?? primaryContextLabel,
          evidenceRefs: bundle.resolveEvidenceRefs(evidenceIds),
        ),
      );
    }

    // Personas & Rôles
    final personasById = <String, ReverseSpecPersona>{};
    final rolesById = <String, ReverseSpecRole>{
      for (final r in bundle.roles) r.id: r,
    };
    for (final p in bundle.personas) {
      personasById[p.id] = p;
    }
    for (final ctx in ctxFiles) {
      for (final r in ctx.roles) {
        rolesById[r.id] = r;
      }
      for (final p in ctx.personas) {
        personasById[p.id] = p;
      }
    }

    // 1) Vision (étape 1) : personas + rôles d'habilitation orphelins
    final specPersonas = <SpecPersona>[];
    if (options.importVision) {
      final usedPersonaIds = <String>{};
      final coveredRoleIds = <String>{};
      for (final ctx in ctxFiles) {
        final bcName =
            bundle.boundedContextById(ctx.boundedContextId)?.name ?? ctx.slug;
        for (final p in ctx.personas) {
          if (!usedPersonaIds.add(p.id)) continue;
          coveredRoleIds.addAll(p.roleIds);
          final specPersonaId = _safeId('persona', p.id);
          final roleDesc = [
            if (p.description.isNotEmpty) p.description,
            for (final roleId in p.roleIds)
              if (rolesById[roleId] case final role?)
                'Rôle ${role.name}${role.permissions.isNotEmpty ? ' (${role.permissions.join(', ')})' : ''}',
          ].join(' — ');
          specPersonas.add(
            SpecPersona(
              id: specPersonaId,
              name: p.name,
              role: roleDesc,
              goals: p.goals,
              painPoints: p.painPoints,
            ),
          );
          trackModeration(
            kind: ReverseSpecArtifactKind.persona,
            id: specPersonaId,
            assessment: p.assessment,
            sourceContext: bcName,
            evidenceIds: p.evidenceIds,
          );
        }
      }
      if (specPersonas.isEmpty) {
        for (final p in personasById.values) {
          coveredRoleIds.addAll(p.roleIds);
          final specPersonaId = _safeId('persona', p.id);
          final roleDesc = [
            if (p.description.isNotEmpty) p.description,
            for (final roleId in p.roleIds)
              if (rolesById[roleId] case final role?)
                'Rôle ${role.name}${role.permissions.isNotEmpty ? ' (${role.permissions.join(', ')})' : ''}',
          ].join(' — ');
          specPersonas.add(
            SpecPersona(
              id: specPersonaId,
              name: p.name,
              role: roleDesc,
              goals: p.goals,
              painPoints: p.painPoints,
            ),
          );
          trackModeration(
            kind: ReverseSpecArtifactKind.persona,
            id: specPersonaId,
            assessment: p.assessment,
            evidenceIds: p.evidenceIds,
          );
        }
      }

      // Ajouter les rôles d'habilitation orphelins (non rattachés à un persona)
      final scopedRoles = <({String sourceCtx, ReverseSpecRole role})>[];
      final seenRoleIds = <String>{};
      for (final ctx in ctxFiles) {
        final bcName =
            bundle.boundedContextById(ctx.boundedContextId)?.name ?? ctx.slug;
        for (final r in ctx.roles) {
          if (seenRoleIds.add(r.id)) {
            scopedRoles.add((sourceCtx: bcName, role: r));
          }
        }
      }
      if (scopedRoles.isEmpty) {
        for (final r in bundle.roles) {
          if (seenRoleIds.add(r.id)) {
            scopedRoles.add((sourceCtx: primaryContextLabel, role: r));
          }
        }
      }
      for (final entry in scopedRoles) {
        final r = entry.role;
        if (coveredRoleIds.contains(r.id)) continue;
        final rolePersonaId = _safeId('role', r.id);
        specPersonas.add(
          SpecPersona(
            id: rolePersonaId,
            name: r.name,
            role: r.description.isNotEmpty
                ? 'Rôle d’habilitation — ${r.description}'
                : 'Rôle d’habilitation',
            goals: r.permissions,
          ),
        );
        trackModeration(
          kind: ReverseSpecArtifactKind.persona,
          id: rolePersonaId,
          assessment: r.assessment,
          sourceContext: entry.sourceCtx,
          evidenceIds: r.evidenceIds,
        );
      }
    }

    final bcNames = [
      for (final bcId in bcIds)
        bundle.boundedContextById(bcId)?.name ?? bcId,
    ];
    final vision = options.importVision
        ? SpecVision(
            ideaSummary: featPlan.description.trim().isNotEmpty
                ? featPlan.description.trim()
                : '${featPlan.name} (${bcNames.join(', ')})',
            valueProposition: initPlan.description.trim(),
            objectives: [
              if (initPlan.name.trim().isNotEmpty)
                'Contribuer à l’initiative : ${initPlan.name.trim()}',
              for (final bcName in bcNames)
                'Couvrir les comportements du Bounded Context « $bcName »',
            ],
            personas: specPersonas,
          )
        : SpecVision.empty;

    // Pré-filtrage déterministe des artefacts par featureIds (évite la
    // duplication intégrale du Bounded Context sur chaque feature).
    final scopedRulesByBcId = <String, List<ReverseSpecBusinessRule>>{
      for (final ctx in ctxFiles)
        ctx.boundedContextId: _filterByFeatureScope(
          ctx.businessRules,
          (r) => r.featureIds,
          sourceFeatIds,
        ),
    };
    final scopedFlowsByBcId = <String, List<ReverseSpecEventStormFlow>>{
      for (final ctx in ctxFiles)
        ctx.boundedContextId: _filterByFeatureScope(
          ctx.eventStormFlows,
          (f) => f.featureIds,
          sourceFeatIds,
        ),
    };
    final scopedBddReqsByBcId = <String, List<ReverseSpecBddRequirement>>{
      for (final bcId in bcIds)
        if (bundle.bddFilesByBcId[bcId] case final bddFile?)
          bcId: [
            for (final cap in bddFile.capabilities)
              ..._scopedBddRequirementsForCapability(
                bddFile,
                cap,
                sourceFeatIds,
              ),
          ],
    };

    // 2) Objets métier (étape 6) — construits avant les RG pour résoudre les targetObjectIds
    final businessObjects = <BusinessObjectSpec>[];
    final reverseObjIdToSpecId = <String, String>{};
    final scopedSourceObjIds = <String>{};
    if (options.importBusinessObjects) {
      final attrsByObjId = <String, Set<String>>{};
      final sourceObjects = <({String bcName, ReverseSpecBusinessObject obj})>[];
      final seenObjIds = <String>{};
      final foldedHere = <String, ReverseSpecBusinessObject>{};

      for (final ctx in ctxFiles) {
        final bcName =
            bundle.boundedContextById(ctx.boundedContextId)?.name ?? ctx.slug;
        final scopedObjs = _scopedBusinessObjectsForFeature(
          ctx: ctx,
          sourceFeatIds: sourceFeatIds,
          scopedRules:
              scopedRulesByBcId[ctx.boundedContextId] ??
              const <ReverseSpecBusinessRule>[],
          scopedFlows:
              scopedFlowsByBcId[ctx.boundedContextId] ??
              const <ReverseSpecEventStormFlow>[],
          scopedBddReqs:
              scopedBddReqsByBcId[ctx.boundedContextId] ??
              const <ReverseSpecBddRequirement>[],
          extraObjectIds: isolatedObjectIds,
          linkedObjectIds: attributeCatalog.linkedObjectIds,
        );
        for (final obj in scopedObjs) {
          if (folded.containsKey(obj.id)) {
            foldedHere[obj.id] = obj;
            continue;
          }
          scopedSourceObjIds.add(obj.id);
          if (seenObjIds.add(obj.id)) {
            final specId = _safeId('obj', obj.id);
            reverseObjIdToSpecId[obj.id] = specId;
            sourceObjects.add((bcName: bcName, obj: obj));
          }
        }
        for (final rule in ctx.businessRules) {
          for (final rawAttr in rule.targetAttributes) {
            // `Order.status` ne concerne que l'objet nommé `Order`, même si la
            // règle vise aussi d'autres objets. Un chemin plus long décrit un
            // sous-objet, jamais un attribut du parent.
            final parts = rawAttr.split('.');
            if (parts.length != 2) continue;
            final owner = parts.first.trim().toLowerCase();
            for (final objId in rule.targetObjectIds) {
              final target = _findObject(bundle, objId)?.obj;
              final named =
                  target != null &&
                  [
                    target.name,
                    ...target.technicalNames,
                  ].any((name) => name.trim().toLowerCase() == owner);
              if (named || rule.targetObjectIds.length == 1) {
                attrsByObjId
                    .putIfAbsent(objId, () => <String>{})
                    .add(parts.last.trim());
              }
            }
          }
        }
        for (final evt in ctx.domainEvents) {
          for (final objId in evt.businessObjectIds) {
            // Les données d'un événement ne décrivent un objet qu'à défaut
            // d'attributs observés sur celui-ci.
            if (_findObject(bundle, objId)?.obj.attributes.isNotEmpty ??
                false) {
              continue;
            }
            attrsByObjId
                .putIfAbsent(objId, () => <String>{})
                .addAll(evt.data);
          }
        }
      }

      for (final entry in sourceObjects) {
        final obj = entry.obj;
        final specId = reverseObjIdToSpecId[obj.id]!;
        // Un attribut qui désigne un sous-objet importé devient une référence
        // vers lui : la relation équivalente serait redondante.
        final linkedRelations = Set<ReverseSpecObjectRelation>.identity();
        final builtAttrs = <BusinessAttribute>[];
        final seenAttrNames = <String>{};
        final known = attributeCatalog.attributesOf(obj);
        final knownNames = {for (final a in known) a.name.toLowerCase()};
        final details = <BusinessAttribute>[
          ...known,
          for (final name in attrsByObjId[obj.id] ?? const <String>{})
            if (!name.contains('.') && !knownNames.contains(name.toLowerCase()))
              BusinessAttribute(
                id: 'attr',
                name: name,
                type: ReverseSpecAttributeCatalog.guessAttributeType(name),
              ),
        ];
        var attrIdx = 1;
        var budget = BusinessObjectSpec.maxAttributesPerObject;
        for (final detail in details) {
          if (budget <= 0) break;
          final attrName = _toDslIdentifier(
            detail.name,
            fallback: 'champ_$attrIdx',
          );
          if (seenAttrNames.any(
            (name) => name.toLowerCase() == attrName.toLowerCase(),
          )) {
            continue;
          }
          seenAttrNames.add(attrName);
          final link = obj.relations
              .where(
                (rel) =>
                    !linkedRelations.contains(rel) &&
                    reverseObjIdToSpecId.containsKey(rel.targetObjectId) &&
                    (detail.type == BusinessAttributeType.reference
                        ? rel.targetObjectId == detail.referenceObjectId &&
                              (rel.attribute.isEmpty ||
                                  rel.attribute == detail.name)
                        : _attributeCarriesRelation(
                            bundle,
                            obj,
                            detail.name,
                            rel,
                          )),
              )
              .firstOrNull;
          if (link != null) linkedRelations.add(link);
          var resolved = detail;
          if (link != null && detail.type != BusinessAttributeType.reference) {
            resolved = detail.copyWith(
              type: BusinessAttributeType.reference,
              referenceObjectId: link.targetObjectId,
              isArray: link.hasCardinality ? link.isMany : detail.isArray,
              children: const <BusinessAttribute>[],
            );
          }
          if (link != null && link.required && !resolved.required) {
            resolved = resolved.copyWith(required: true);
          }
          if (link != null && resolved.description.isEmpty) {
            resolved = resolved.copyWith(description: link.description);
          }
          var built = _projectAttribute(
            bundle,
            attributeCatalog,
            resolved.copyWith(name: attrName),
            id: '${specId}_attr_$attrIdx',
            specIdByObjectId: reverseObjIdToSpecId,
            owners: {obj.id},
          );
          if (built.totalAttributeCount > budget) {
            built = built.copyWith(
              type: BusinessAttributeType.json,
              children: const <BusinessAttribute>[],
            );
          }
          budget -= built.totalAttributeCount;
          if (resolved.type == BusinessAttributeType.reference &&
              built.type != BusinessAttributeType.reference) {
            if (!folded.containsKey(resolved.referenceObjectId)) {
              externalObjectLinksCount++;
            }
            // Le lien est porté par cet attribut : pas d'identifiant en double.
            linkedRelations.addAll(
              obj.relations.where(
                (rel) =>
                    rel.targetObjectId == resolved.referenceObjectId &&
                    (rel.attribute.isEmpty || rel.attribute == detail.name),
              ),
            );
          }
          builtAttrs.add(built);
          attrIdx++;
        }

        final (:lifecycleStates, :lifecycleTransitions) = _buildLifecycle(
          obj,
          attributeCatalog.backendObjectOf(obj),
        );

        final relations = <BusinessRelation>[];
        final seenRelNames = <String>{};
        var relIdx = 1;
        for (final rel in obj.relations) {
          if (linkedRelations.contains(rel)) continue;
          final targetSpecId = reverseObjIdToSpecId[rel.targetObjectId];
          if (targetSpecId == null) {
            // Objet d'une autre feature : une relation y serait orpheline, le
            // lien est donc conservé comme identifiant.
            final external = _findObject(bundle, rel.targetObjectId);
            if (external == null) continue;
            final many = rel.isMany;
            final attrName = _externalLinkName(external.obj, many: many);
            externalObjectLinksCount++;
            if (budget <= 0 || !seenAttrNames.add(attrName)) continue;
            budget--;
            builtAttrs.add(
              BusinessAttribute(
                id: '${specId}_attr_${attrIdx++}',
                name: attrName,
                type: BusinessAttributeType.string,
                isArray: many,
                required: rel.required,
                description: [
                  'Référence vers l’objet « ${external.obj.name} » (${external.contextName}).',
                  if (rel.description.isNotEmpty) rel.description,
                ].join(' '),
              ),
            );
            continue;
          }
          if (targetSpecId == specId) continue;
          final targetObj = sourceObjects
              .where((e) => e.obj.id == rel.targetObjectId)
              .firstOrNull;
          var relName = _toDslIdentifier(
            rel.name.isNotEmpty
                ? rel.name
                : (targetObj?.obj.name ?? 'lien_$relIdx'),
            fallback: 'lien_$relIdx',
          );
          // Un attribut et une relation ne peuvent pas porter le même nom.
          if (seenAttrNames.any(
            (name) => name.toLowerCase() == relName.toLowerCase(),
          )) {
            relName = '${relName}_lien';
          }
          if (!seenRelNames.add(relName)) {
            relName = '${relName}_$relIdx';
            seenRelNames.add(relName);
          }
          relations.add(
            BusinessRelation(
              id: '${specId}_rel_$relIdx',
              name: relName,
              targetObjectId: targetSpecId,
              cardinality: rel.resolvedCardinality,
              description: rel.description,
              required: rel.required,
            ),
          );
          relIdx++;
        }

        final candidateTechNames = obj.technicalNames.isNotEmpty
            ? obj.technicalNames
            : extractTechnicalNamesFromDisplayName(obj.name);
        final usedTechLower = <String>{
          for (final existing in businessObjects)
            existing.technicalName.trim().toLowerCase(),
        };
        String? techName;
        for (final candidate in candidateTechNames) {
          final pascal = _toPascalIdentifier(candidate);
          if (pascal.isNotEmpty && !usedTechLower.contains(pascal.toLowerCase())) {
            techName = pascal;
            break;
          }
        }
        techName ??= candidateTechNames.isNotEmpty
            ? _toPascalIdentifier(candidateTechNames.first)
            : null;
        final descParts = <String>[
          if (obj.description.isNotEmpty)
            _annotateWithAssessment(obj.description, obj.assessment),
          if (candidateTechNames.isNotEmpty)
            'Alias code : ${candidateTechNames.join(', ')}',
          if (obj.invariants.isNotEmpty)
            'Invariants :\n${obj.invariants.map((inv) => '- $inv').join('\n')}',
          if (obj.relationNotes.isNotEmpty)
            'Relations observées :\n${obj.relationNotes.map((r) => '- $r').join('\n')}',
        ];
        businessObjects.add(
          BusinessObjectSpec(
            id: specId,
            name: obj.name,
            technicalName: techName,
            aggregateRoot: obj.isAggregateRoot,
            valueObject: obj.isValueObject,
            description: descParts.join('\n'),
            attributes: builtAttrs,
            relations: relations,
            lifecycleStates: lifecycleStates,
            lifecycleTransitions: lifecycleTransitions,
          ),
        );
        trackModeration(
          kind: ReverseSpecArtifactKind.businessObject,
          id: specId,
          assessment: obj.assessment,
          sourceContext: entry.bcName,
          evidenceIds: obj.evidenceIds,
        );
      }

      // Forme qu'auraient les objets repliés s'ils restaient nommés : elle
      // permet à la fusion de reconnaître ceux que l'utilisateur a modifiés.
      final namedIds = <String, String>{
        ...reverseObjIdToSpecId,
        for (final id in foldedHere.keys) id: _safeId('obj', id),
      };
      for (final obj in foldedHere.values) {
        final specId = namedIds[obj.id]!;
        final names = <String>{};
        foldedObjects.add(
          BusinessObjectSpec(
            id: specId,
            name: obj.name,
            aggregateRoot: false,
            valueObject: true,
            attributes: [
              for (final attribute in attributeCatalog.attributesOf(obj))
                if (names.add(
                  _toDslIdentifier(
                    attribute.name,
                    fallback: 'champ_${names.length + 1}',
                  ).toLowerCase(),
                ))
                  _projectAttribute(
                    bundle,
                    attributeCatalog,
                    attribute.copyWith(
                      name: _toDslIdentifier(
                        attribute.name,
                        fallback: 'champ_${names.length}',
                      ),
                    ),
                    id: '${specId}_attr_${names.length}',
                    specIdByObjectId: namedIds,
                    owners: {obj.id},
                  ),
            ],
          ),
        );
      }
    }

    // 3) Règles de gestion (étape 8) : contextes + macroBusinessRules transverses
    // Résolution en 2 passes pour renseigner parentRuleCode (RG macro → RG micro)
    final businessRules = <BusinessRuleSpec>[];
    final reverseRuleIdToCode = <String, String>{};
    if (options.importBusinessRules) {
      final seenRuleIds = <String>{};
      final seenRuleCodesInFeature = <String>{};
      final stagedRules =
          <({ReverseSpecBusinessRule rule, String sourceCtx, String code, String specRuleId})>[];

      void stageRule(ReverseSpecBusinessRule rule, {required String sourceCtx}) {
        if (!seenRuleIds.add(rule.id)) return;
        final code = allocateRuleCode(rule);
        reverseRuleIdToCode[rule.id] = code;
        if (!seenRuleCodesInFeature.add(code.toLowerCase())) return;
        final specRuleId = _safeId('rg', rule.id);
        stagedRules.add((
          rule: rule,
          sourceCtx: sourceCtx,
          code: code,
          specRuleId: specRuleId,
        ));
      }

      for (final ctx in ctxFiles) {
        final bcName =
            bundle.boundedContextById(ctx.boundedContextId)?.name ?? ctx.slug;
        final effectiveRules =
            scopedRulesByBcId[ctx.boundedContextId] ??
            const <ReverseSpecBusinessRule>[];
        for (final rule in effectiveRules) {
          stageRule(rule, sourceCtx: bcName);
        }
      }

      // Inclure les RG macro transverses de index.json en respectant la réunion
      // des featureIds explicites déclarés dans les fichiers de contexte.
      for (final macroRule in bundle.macroBusinessRules) {
        final applies = _macroRuleAppliesToFeature(
          macroRule: macroRule,
          bcIds: bcIdSet,
          sourceFeatIds: sourceFeatIds,
          explicitMacroFeatureIdsByRuleId: explicitMacroFeatureIdsByRuleId,
        );
        if (applies) {
          stageRule(macroRule, sourceCtx: 'Index global (RG macro)');
        }
      }

      for (final staged in stagedRules) {
        final rule = staged.rule;
        final parentCode = rule.parentRuleId.isNotEmpty
            ? (reverseRuleIdToCode[rule.parentRuleId] ??
                  globalRuleCodeByReverseId[rule.parentRuleId] ??
                  '')
            : '';
        final baseEvidenceMd = _buildEvidenceMarkdown(
          bundle,
          evidenceIds: rule.evidenceIds,
          assessment: rule.assessment,
          sourceContext: staged.sourceCtx,
          enforcement: rule.enforcement,
        );
        final evidenceMd = parentCode.isNotEmpty
            ? '- **Règle macro parente** : `$parentCode`\n$baseEvidenceMd'
            : baseEvidenceMd;
        businessRules.add(
          BusinessRuleSpec(
            id: staged.specRuleId,
            code: staged.code,
            title: rule.title,
            category: BusinessRuleCategory.fromJson(rule.category),
            priority: rule.level == 'macro'
                ? BusinessRulePriority.critical
                : BusinessRulePriority.high,
            parentRuleCode: parentCode,
            description: _annotateWithAssessment(
              rule.description,
              rule.assessment,
            ),
            targetObjectIds: [
              for (final oid in rule.targetObjectIds)
                ?reverseObjIdToSpecId[oid],
            ],
            targetAttributes: rule.targetAttributes,
            trigger: rule.trigger,
            condition: rule.condition,
            effect: rule.effect,
            errorMessage: rule.errorMessage,
            examples: rule.examples,
            detailedSpec: evidenceMd,
          ),
        );
        trackModeration(
          kind: ReverseSpecArtifactKind.businessRule,
          id: staged.specRuleId,
          assessment: rule.assessment,
          sourceContext: staged.sourceCtx,
          evidenceIds: rule.evidenceIds,
        );
      }
    }

    // Jeux d'essai FIX-xxx (étape QA 1), avant les tests qui les utilisent.
    final (
      fixtures: qaFixtures,
      skipped: skippedFixtures,
      idsByScenario: fixtureIdsByScenario,
      idByAuditId: fixtureIdByAuditId,
    ) = options.importQaFixtures
        ? _buildQaFixturesFromBdd(
            bundle: bundle,
            bcIds: bcIds,
            sourceFeatIds: sourceFeatIds,
            reverseObjIdToSpecId: reverseObjIdToSpecId,
            reverseRuleIdToCode: reverseRuleIdToCode,
            onTrack: trackModeration,
          )
        : (
            fixtures: const <QaFixtureSpec>[],
            skipped: 0,
            idsByScenario: const <String, List<String>>{},
            idByAuditId: const <String, String>{},
          );

    // 4) Cahier des charges (étape 3) & BDD Gherkin (Wizard QA étape 2)
    final specModules = <SpecModule>[];
    final functionalRequirements = <FunctionalRequirement>[];
    final gherkinFeatures = <GherkinFeatureSpec>[];
    final exfCodeByReqId = <String, String>{};
    final seenModuleIds = <String>{};
    var exfSeq = 1;
    var bddFeatSeq = 1;

    for (final bcId in bcIds) {
      final bc = bundle.boundedContextById(bcId);
      final modId = _safeId('mod', bcId);
      if (options.importSpecifications && seenModuleIds.add(modId)) {
        specModules.add(
          SpecModule(
            id: modId,
            name: bc?.name ?? bcId,
            description: bc?.description ?? '',
          ),
        );
      }

      final bddFile = bundle.bddFilesByBcId[bcId];
      final bcName = bc?.name ?? bcId;
      if (bddFile != null) {
        for (final cap in bddFile.capabilities) {
          final effectiveReqs = _scopedBddRequirementsForCapability(
            bddFile,
            cap,
            sourceFeatIds,
          );
          if (effectiveReqs.isEmpty) continue;

          final scenariosForCap = <GherkinScenarioSpec>[];
          final capEvidenceIds = <String>{};
          var scnSeq = 1;
          for (final req in effectiveReqs) {
            capEvidenceIds.addAll(req.evidenceIds);
            final exfCode = 'EXF-${exfSeq.toString().padLeft(3, '0')}';
            final exfId = _safeId('exf', '${bcId}_${req.id}');
            if (options.importSpecifications) {
              exfCodeByReqId['$bcId|${req.id}'] = exfCode;
              functionalRequirements.add(
                FunctionalRequirement(
                  id: exfId,
                  code: exfCode,
                  title: req.name,
                  description: req.statement,
                  moduleId: modId,
                  priority: featPlan.priority,
                  acceptanceCriteria: [
                    for (final scn in req.scenarios)
                      '[${scn.category}] ${scn.name}',
                  ],
                ),
              );
              trackModeration(
                kind: ReverseSpecArtifactKind.requirement,
                id: exfId,
                assessment: req.assessment,
                sourceContext: bcName,
                evidenceIds: req.evidenceIds,
              );
              exfSeq++;
            }

            if (options.importBddGherkin) {
              for (final scn in req.scenarios) {
                final steps = <GherkinStep>[
                  for (var i = 0; i < scn.steps.length; i++)
                    GherkinStep(
                      id: 'step_${scnSeq}_${i + 1}',
                      keyword: GherkinStepKeyword.fromJson(
                        scn.steps[i].keyword,
                      ),
                      text: scn.steps[i].text.isNotEmpty
                          ? scn.steps[i].text
                          : 'étape ${i + 1}',
                      stepCatalogId: scn.steps[i].stepCatalogId,
                    ),
                ];
                final mappedRuleCodes = <String>[
                  for (final rId in <String>{
                    ...req.businessRuleIds,
                    ...scn.businessRuleIds,
                  })
                    reverseRuleIdToCode[rId] ?? rId,
                ];
                final scnSpecId = _safeId('scn', '${bddFeatSeq}_${scnSeq}_${scn.id}');
                scenariosForCap.add(
                  GherkinScenarioSpec(
                    id: scnSpecId,
                    code: 'SCN-${scnSeq.toString().padLeft(3, '0')}',
                    title: scn.name,
                    tags: <String>[
                      scn.category,
                      if (bc != null) bc.slug,
                    ],
                    steps: steps,
                    requirementIds: options.importSpecifications
                        ? <String>[exfCode]
                        : const <String>[],
                    businessRuleIds: mappedRuleCodes,
                    fixtureIds:
                        fixtureIdsByScenario['$bcId|${req.id}|${scn.id}'] ??
                        const <String>[],
                  ),
                );
                trackModeration(
                  kind: ReverseSpecArtifactKind.gherkinScenario,
                  id: scnSpecId,
                  assessment: scn.assessment,
                  sourceContext: bcName,
                  evidenceIds: scn.evidenceIds.isNotEmpty
                      ? scn.evidenceIds
                      : req.evidenceIds,
                );
                scnSeq++;
              }
            }
          }

          if (options.importBddGherkin && scenariosForCap.isNotEmpty) {
            final gfId = _safeId('gherkin', '${bcId}_${cap.id}_$bddFeatSeq');
            gherkinFeatures.add(
              GherkinFeatureSpec(
                id: gfId,
                code: 'BDD-${bddFeatSeq.toString().padLeft(3, '0')}',
                title: cap.name,
                moduleId: options.importSpecifications ? modId : '',
                narrative: cap.description,
                tags: <String>[if (bc != null) bc.slug],
                scenarios: scenariosForCap,
              ),
            );
            trackModeration(
              kind: ReverseSpecArtifactKind.gherkinFeature,
              id: gfId,
              sourceContext: bcName,
              evidenceIds: capEvidenceIds.toList(growable: false),
            );
            bddFeatSeq++;
          }
        }
      }
    }

    // Fallback Cahier des charges si aucun fichier BDD n'a fourni d'exigences
    if (options.importSpecifications && functionalRequirements.isEmpty) {
      for (final ctx in ctxFiles) {
        final modId = _safeId('mod', ctx.boundedContextId);
        final bcName =
            bundle.boundedContextById(ctx.boundedContextId)?.name ?? ctx.slug;
        final scopedFeats = ctx.features
            .where((f) => sourceFeatIds.isEmpty || sourceFeatIds.contains(f.id))
            .toList(growable: false);
        for (final feat in scopedFeats) {
          final exfId = _safeId('exf', '${ctx.boundedContextId}_${feat.id}');
          functionalRequirements.add(
            FunctionalRequirement(
              id: exfId,
              code: 'EXF-${exfSeq.toString().padLeft(3, '0')}',
              title: feat.name,
              description: feat.description,
              moduleId: modId,
              priority: featPlan.priority,
            ),
          );
          trackModeration(
            kind: ReverseSpecArtifactKind.requirement,
            id: exfId,
            assessment: feat.assessment,
            sourceContext: bcName,
            evidenceIds: feat.evidenceIds,
          );
          exfSeq++;
        }
      }
    }

    // UseCases (étape 3) depuis les flux Event Storming & exigences BDD
    final useCases = <UseCaseSpec>[];
    if (options.importSpecifications) {
      final seenUcTitles = <String>{};
      var ucSeq = 1;
      for (final ctx in ctxFiles) {
        final bcName =
            bundle.boundedContextById(ctx.boundedContextId)?.name ?? ctx.slug;
        final effectiveFlows =
            scopedFlowsByBcId[ctx.boundedContextId] ??
            const <ReverseSpecEventStormFlow>[];
        for (final flow in effectiveFlows) {
          if (!seenUcTitles.add(flow.name.trim().toLowerCase())) continue;
          final ucId = _safeId('uc', '${ucSeq++}_${flow.id}');
          final actorId = flow.steps.isNotEmpty && flow.steps.first.actorId.isNotEmpty
              ? flow.steps.first.actorId
              : (specPersonas.isNotEmpty ? specPersonas.first.id : '');
          useCases.add(
            UseCaseSpec(
              id: ucId,
              title: flow.name,
              actorId: actorId,
              mainFlow: [
                for (final st in flow.steps)
                  if (st.policyName.isNotEmpty)
                    '${st.policyName} → ${st.commandName}'
                  else
                    st.commandName,
              ],
              postconditions: [
                for (final st in flow.steps) ...[
                  for (final evId in st.emittedEventIds)
                    ctx.domainEvents
                            .where((e) => e.id == evId)
                            .firstOrNull
                            ?.name ??
                        evId,
                  ...st.emittedEventLabels,
                ],
              ],
            ),
          );
          trackModeration(
            kind: ReverseSpecArtifactKind.useCase,
            id: ucId,
            assessment: flow.assessment,
            sourceContext: bcName,
            evidenceIds: flow.evidenceIds,
          );
        }
      }
      // Compléter avec les exigences BDD du périmètre si aucun flux n'a produit ce UseCase
      for (final bcId in bcIds) {
        final bddFile = bundle.bddFilesByBcId[bcId];
        if (bddFile == null) continue;
        final bcName = bundle.boundedContextById(bcId)?.name ?? bddFile.slug;
        final effectiveReqs =
            scopedBddReqsByBcId[bcId] ?? const <ReverseSpecBddRequirement>[];
        for (final req in effectiveReqs) {
          if (!seenUcTitles.add(req.name.trim().toLowerCase())) continue;
          final ucId = _safeId('uc', '${ucSeq++}_${req.id}');
          final nominal = req.scenarios
              .where((s) => s.category == 'nominal')
              .firstOrNull;
          final pre = <String>[];
          final main = <String>[];
          final post = <String>[];
          if (nominal != null) {
            var phase = 'GIVEN';
            for (final step in nominal.steps) {
              final kw = step.keyword.toUpperCase();
              if (kw == 'GIVEN' || kw == 'WHEN' || kw == 'THEN') phase = kw;
              if (phase == 'GIVEN') pre.add(step.text);
              if (phase == 'WHEN') main.add(step.text);
              if (phase == 'THEN') post.add(step.text);
            }
          }
          final alts = <String>[
            for (final s in req.scenarios)
              if (s.category != 'nominal') '[${s.category}] ${s.name}',
          ];
          useCases.add(
            UseCaseSpec(
              id: ucId,
              title: req.name,
              actorId: specPersonas.isNotEmpty ? specPersonas.first.id : '',
              preconditions: pre,
              mainFlow: main.isNotEmpty ? main : <String>[req.statement],
              alternativeFlows: alts,
              postconditions: post,
            ),
          );
          trackModeration(
            kind: ReverseSpecArtifactKind.useCase,
            id: ucId,
            assessment: req.assessment,
            sourceContext: bcName,
            evidenceIds: req.evidenceIds,
          );
        }
      }
    }

    final cahierDesCharges = options.importSpecifications
        ? SpecCahierDesCharges(
            modules: specModules,
            functionalRequirements: functionalRequirements,
            useCases: useCases,
          )
        : SpecCahierDesCharges.empty;

    // 5) Event Storming DSL v1.0 (étape 4)
    final eventStormDocs = <EventStormDocument>[];
    if (options.importEventStorming) {
      for (final ctx in ctxFiles) {
        final doc = _buildEventStormDocument(
          bundle: bundle,
          ctx: ctx,
          sourceFeatIds: sourceFeatIds,
          rolesById: rolesById,
          personasById: personasById,
        );
        if (doc != null) {
          eventStormDocs.add(doc);
          final esEvidenceIds = <String>{
            for (final fl in scopedFlowsByBcId[ctx.boundedContextId] ??
                const <ReverseSpecEventStormFlow>[])
              ...fl.evidenceIds,
          };
          trackModeration(
            kind: ReverseSpecArtifactKind.eventStorm,
            id: doc.id,
            sourceContext:
                bundle.boundedContextById(ctx.boundedContextId)?.name ??
                ctx.slug,
            evidenceIds: esEvidenceIds.toList(growable: false),
          );
        }
      }
    }
    final eventStorming = eventStormDocs.isNotEmpty
        ? EventStormingSpec(documents: eventStormDocs)
        : EventStormingSpec.empty;

    // 5b) Recherche d'impact (étape 5) depuis crossContextReferences, dependencies & systems
    final impactAnalysis = options.importImpactAnalysis
        ? _buildImpactAnalysis(
            bundle: bundle,
            bcIds: bcIdSet,
            ctxFiles: ctxFiles,
            onTrack: trackModeration,
          )
        : ImpactAnalysisSpec.empty;

    // 6) Example Mapping complet (étape 7) : cartes bleues (RG), vertes (exemples/BDD) & rouges (questions)
    final exampleMappings = options.importOpenQuestions
        ? _buildExampleMappingsForOpenQuestions(
            bundle: bundle,
            featPlan: featPlan,
            bcIds: bcIdSet,
            ctxFiles: ctxFiles,
            sourceFeatIds: sourceFeatIds,
            scopedSourceObjIds: scopedSourceObjIds,
            scopedRulesByBcId: scopedRulesByBcId,
            reverseObjIdToSpecId: reverseObjIdToSpecId,
            businessObjects: businessObjects,
            businessRules: businessRules,
            gherkinFeatures: gherkinFeatures,
          )
        : const <ExampleMapStory>[];
    for (final story in exampleMappings) {
      trackModeration(
        kind: ReverseSpecArtifactKind.exampleMapping,
        id: story.id,
      );
    }
    final openQuestionsCount = exampleMappings.fold<int>(
      0,
      (sum, story) => sum + story.questions.length,
    );

    // 7) QA : BDD Gherkin & Catalogue (étape QA 2)
    final importedStepCatalog = options.importBddGherkin
        ? _buildStepCatalogForFeature(
            bundle: bundle,
            bcIds: bcIdSet,
            gherkinFeatures: gherkinFeatures,
          )
        : const <BddStepCatalogEntry>[];
    final validCatalogIds = <String>{
      for (final entry in importedStepCatalog) entry.id,
    };
    final sanitizedGherkinFeatures =
        options.importBddGherkin && gherkinFeatures.isNotEmpty
        ? _stripUnresolvedStepCatalogIds(gherkinFeatures, validCatalogIds)
        : gherkinFeatures;
    final tddSuites = options.importTddSuites
        ? _buildTddSuites(
            bundle: bundle,
            bcIds: bcIds,
            sourceFeatIds: sourceFeatIds,
            reverseObjIdToSpecId: reverseObjIdToSpecId,
            reverseRuleIdToCode: reverseRuleIdToCode,
            exfCodeByReqId: exfCodeByReqId,
            fixtureIdByAuditId: fixtureIdByAuditId,
            withModules: options.importSpecifications,
            onTrack: trackModeration,
          )
        : const <TddTestSuiteSpec>[];
    final hasQaContent =
        tddSuites.isNotEmpty ||
        qaFixtures.isNotEmpty ||
        sanitizedGherkinFeatures.isNotEmpty ||
        importedStepCatalog.isNotEmpty;
    final qaSpec = hasQaContent
        ? QaForgeSpec(
            currentStage: sanitizedGherkinFeatures.isNotEmpty
                ? QaForgeStage.gherkinFeatures
                : (qaFixtures.isEmpty && tddSuites.isNotEmpty
                      ? QaForgeStage.tddSuites
                      : QaForgeStage.testFixtures),
            tddSuites: tddSuites,
            fixtures: qaFixtures,
            features: sanitizedGherkinFeatures,
            stepCatalog: importedStepCatalog,
            stageStates: <QaForgeStage, QaStageState>{
              for (final stage in QaForgeStage.values)
                stage: QaStageState(
                  stage: stage,
                  status:
                      (stage == QaForgeStage.testFixtures &&
                              qaFixtures.isNotEmpty) ||
                          (stage == QaForgeStage.gherkinFeatures &&
                              sanitizedGherkinFeatures.isNotEmpty) ||
                          (stage == QaForgeStage.tddSuites &&
                              tddSuites.isNotEmpty)
                      ? SpecStageStatus.inProgress
                      : SpecStageStatus.notStarted,
                  stageSummary: switch (stage) {
                    QaForgeStage.testFixtures when qaFixtures.isNotEmpty =>
                      '${qaFixtures.length} fixture(s) extraite(s) des scénarios BDD.',
                    QaForgeStage.gherkinFeatures
                        when sanitizedGherkinFeatures.isNotEmpty =>
                      '${sanitizedGherkinFeatures.length} feature(s) BDD et ${importedStepCatalog.length} étape(s) de catalogue importée(s) depuis l’audit.',
                    QaForgeStage.tddSuites when tddSuites.isNotEmpty =>
                      '${tddSuites.length} suite(s) TDD importée(s) depuis l’audit.',
                    _ => '',
                  },
                ),
            },
          )
        : QaForgeSpec.empty;

    // 8) Statuts des étapes du wizard Spec
    final stageStates = <SpecForgeStage, SpecStageState>{
      SpecForgeStage.vision: SpecStageState(
        stage: SpecForgeStage.vision,
        status: options.importVision
            ? SpecStageStatus.inProgress
            : SpecStageStatus.notStarted,
      ),
      SpecForgeStage.specifications: SpecStageState(
        stage: SpecForgeStage.specifications,
        status:
            cahierDesCharges.functionalRequirements.isNotEmpty ||
                cahierDesCharges.useCases.isNotEmpty
            ? SpecStageStatus.inProgress
            : SpecStageStatus.notStarted,
      ),
      SpecForgeStage.eventStorming: SpecStageState(
        stage: SpecForgeStage.eventStorming,
        status: eventStorming.documents.isNotEmpty
            ? SpecStageStatus.inProgress
            : SpecStageStatus.notStarted,
      ),
      SpecForgeStage.impactAnalysis: SpecStageState(
        stage: SpecForgeStage.impactAnalysis,
        status: impactAnalysis.hasContent
            ? SpecStageStatus.inProgress
            : SpecStageStatus.notStarted,
      ),
      SpecForgeStage.businessObjects: SpecStageState(
        stage: SpecForgeStage.businessObjects,
        status: businessObjects.isNotEmpty
            ? SpecStageStatus.inProgress
            : SpecStageStatus.notStarted,
      ),
      SpecForgeStage.exampleMapping: SpecStageState(
        stage: SpecForgeStage.exampleMapping,
        status: exampleMappings.isNotEmpty
            ? SpecStageStatus.inProgress
            : SpecStageStatus.notStarted,
      ),
      SpecForgeStage.businessRules: SpecStageState(
        stage: SpecForgeStage.businessRules,
        status: businessRules.isNotEmpty
            ? SpecStageStatus.inProgress
            : SpecStageStatus.notStarted,
      ),
      SpecForgeStage.reviewExport: SpecStageState(
        stage: SpecForgeStage.reviewExport,
      ),
    };

    final featureModeration = ReverseSpecModerationRegistry.fromEntries(
      moderationEntries,
    );

    final feature = SpecFeatureSpec(
      id: 'feat_${shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')}',
      code: featPlan.code.trim().isNotEmpty ? featPlan.code.trim() : 'FEAT',
      name: featPlan.name.trim().isNotEmpty
          ? featPlan.name.trim()
          : 'Feature importée',
      description: featPlan.description.trim(),
      targetRelease: featPlan.targetRelease.trim(),
      priority: featPlan.priority,
      status: SpecPortfolioStatus.inProgress,
      currentStage: SpecForgeStage.vision,
      vision: vision,
      cahierDesCharges: cahierDesCharges,
      eventStorming: eventStorming,
      impactAnalysis: impactAnalysis,
      businessObjects: businessObjects,
      exampleMappings: exampleMappings,
      businessRules: businessRules,
      stageStates: stageStates,
      qaSpec: qaSpec,
      reverseSpecModeration: featureModeration,
    ).withInferredImplementationStates();

    return (
      feature: feature,
      personasCount: specPersonas.length,
      requirementsCount: cahierDesCharges.functionalRequirements.length,
      useCasesCount: cahierDesCharges.useCases.length,
      eventStormStepsCount: eventStorming.totalStepCount,
      impactFindingsCount: impactAnalysis.findings.length,
      businessObjectsCount: businessObjects.length,
      businessRulesCount: businessRules.length,
      openQuestionsCount: openQuestionsCount,
      qaFixturesCount: qaFixtures.length,
      qaFixturesSkippedCount: skippedFixtures,
      gherkinScenariosCount: qaSpec.totalScenarioCount,
      externalObjectLinksCount: externalObjectLinksCount,
      foldedObjects: foldedObjects,
    );
  }

  static EventStormDocument? _buildEventStormDocument({
    required ReverseSpecBundle bundle,
    required ReverseSpecContextFile ctx,
    required Set<String> sourceFeatIds,
    required Map<String, ReverseSpecRole> rolesById,
    required Map<String, ReverseSpecPersona> personasById,
  }) {
    final effectiveFlows = _filterByFeatureScope(
      ctx.eventStormFlows,
      (f) => f.featureIds,
      sourceFeatIds,
    );
    if (effectiveFlows.isEmpty) return null;

    final bc = bundle.boundedContextById(ctx.boundedContextId);
    final domainName = bc != null && bundle.primaryDomainNameFor(bc).isNotEmpty
        ? bundle.primaryDomainNameFor(bc)
        : (ctx.domains.isNotEmpty ? ctx.domains.first.name : 'Domaine métier');
    final contextName = bc?.name ?? ctx.slug;

    final eventsById = <String, ReverseSpecDomainEvent>{
      for (final e in ctx.domainEvents) e.id: e,
    };
    final objectsById = <String, ReverseSpecBusinessObject>{
      for (final o in ctx.businessObjects) o.id: o,
    };
    final systemsById = <String, ReverseSpecSystem>{
      for (final s in bundle.systems) s.id: s,
      for (final s in ctx.systems) s.id: s,
    };
    final questionsById = <String, ReverseSpecOpenQuestion>{
      for (final q in bundle.openQuestions) q.id: q,
      for (final q in ctx.openQuestions) q.id: q,
    };

    final actorsCatalog = <String, EventStormCatalogItem>{};
    final aggregatesCatalog = <String, EventStormCatalogItem>{};
    final systemsCatalog = <String, EventStormCatalogItem>{};
    final rawEventIdToDslId = <String, String>{};

    var evtSeq = 1;
    String dslEventIdFor(String rawId) => rawEventIdToDslId.putIfAbsent(
      rawId,
      () => 'EVT-${(evtSeq++).toString().padLeft(2, '0')}',
    );

    final steps = <EventStormStep>[];
    var stepSeq = 1;
    var hsSeq = 1;

    for (final flow in effectiveFlows) {
      for (final rawStep in flow.steps) {
        // Acteur
        var actorCatalogId = '';
        if (rawStep.actorType.isNotEmpty) {
          final isTimer = rawStep.actorType == 'timer';
          final isSystem = rawStep.actorType == 'system';
          final actorName = isTimer
              ? (rawStep.actorName.isNotEmpty ? rawStep.actorName : 'Planificateur')
              : (personasById[rawStep.actorId]?.name ??
                    rolesById[rawStep.actorId]?.name ??
                    systemsById[rawStep.actorId]?.name ??
                    (rawStep.actorName.isNotEmpty
                        ? rawStep.actorName
                        : rawStep.actorId));
          if (actorName.isNotEmpty) {
            final key = _toCatalogId('ACT', rawStep.actorId.isNotEmpty ? rawStep.actorId : actorName);
            actorsCatalog.putIfAbsent(
              key,
              () => EventStormCatalogItem(
                id: key,
                name: actorName,
                type: isTimer
                    ? EventStormActorType.timer
                    : (isSystem
                          ? EventStormActorType.system
                          : EventStormActorType.human),
              ),
            );
            actorCatalogId = key;
          }
        }

        // Agrégat
        var aggregateCatalogId = '';
        if (rawStep.aggregateObjectId.isNotEmpty) {
          final objName =
              objectsById[rawStep.aggregateObjectId]?.name ??
              rawStep.aggregateObjectId;
          final key = _toCatalogId('AGG', rawStep.aggregateObjectId);
          aggregatesCatalog.putIfAbsent(
            key,
            () => EventStormCatalogItem(id: key, name: objName),
          );
          aggregateCatalogId = key;
        }

        // Système externe
        var extSystemCatalogId = '';
        if (rawStep.externalSystemId.isNotEmpty) {
          final sysName =
              systemsById[rawStep.externalSystemId]?.name ??
              rawStep.externalSystemId;
          final key = _toCatalogId('EXT', rawStep.externalSystemId);
          systemsCatalog.putIfAbsent(
            key,
            () => EventStormCatalogItem(id: key, name: sysName),
          );
          extSystemCatalogId = key;
        }

        // Trigger
        EventStormTrigger? trigger;
        final validTriggers = [
          for (final tid in rawStep.triggeredByEventIds)
            ?rawEventIdToDslId[tid],
        ];
        if (validTriggers.length == 1) {
          trigger = EventStormTrigger.single(validTriggers.first);
        } else if (validTriggers.length >= 2) {
          trigger = EventStormTrigger.allOf(validTriggers);
        }

        // Hotspots
        final hotspots = <EventStormHotspot>[];
        for (final qId in rawStep.openQuestionIds) {
          final q = questionsById[qId];
          if (q != null) {
            hotspots.add(
              EventStormHotspot(
                id: 'HS-${(hsSeq++).toString().padLeft(2, '0')}',
                question: q.question,
              ),
            );
          }
        }

        // Événement(s) émis — invariant DSL v1.0 : exactement domainEvent OU outcomes (>= 2)
        EventStormDomainEvent? singleEvent;
        var outcomes = const <EventStormOutcome>[];
        if (rawStep.emittedEventIds.length == 1) {
          final rawId = rawStep.emittedEventIds.first;
          final ev = eventsById[rawId];
          singleEvent = EventStormDomainEvent(
            id: dslEventIdFor(rawId),
            name: ev?.name ?? rawId,
            data: ev?.data ?? const <String>[],
          );
        } else if (rawStep.emittedEventIds.length >= 2) {
          outcomes = [
            for (var i = 0; i < rawStep.emittedEventIds.length; i++)
              () {
                final rawId = rawStep.emittedEventIds[i];
                final ev = eventsById[rawId];
                return EventStormOutcome(
                  condition: ev?.name ?? 'Branche ${i + 1}',
                  domainEvent: EventStormDomainEvent(
                    id: dslEventIdFor(rawId),
                    name: ev?.name ?? rawId,
                    data: ev?.data ?? const <String>[],
                  ),
                );
              }(),
          ];
        } else if (rawStep.emittedEventLabels.length == 1) {
          final synthId = 'EVT-${(evtSeq++).toString().padLeft(2, '0')}';
          singleEvent = EventStormDomainEvent(
            id: synthId,
            name: rawStep.emittedEventLabels.first,
          );
        } else if (rawStep.emittedEventLabels.length >= 2) {
          outcomes = [
            for (final label in rawStep.emittedEventLabels)
              EventStormOutcome(
                condition: label,
                domainEvent: EventStormDomainEvent(
                  id: 'EVT-${(evtSeq++).toString().padLeft(2, '0')}',
                  name: label,
                ),
              ),
          ];
        } else {
          final synthId = 'EVT-${(evtSeq++).toString().padLeft(2, '0')}';
          singleEvent = EventStormDomainEvent(
            id: synthId,
            name: '${rawStep.commandName} — résultat à confirmer',
          );
          if (rawStep.noEventReason.isNotEmpty) {
            hotspots.add(
              EventStormHotspot(
                id: 'HS-${(hsSeq++).toString().padLeft(2, '0')}',
                question:
                    'Aucun événement observé : ${rawStep.noEventReason}',
              ),
            );
          }
        }

        final policy = rawStep.policyName.isNotEmpty
            ? EventStormPolicy(
                name: rawStep.policyName,
                rule: rawStep.notes.isNotEmpty
                    ? rawStep.notes
                    : rawStep.policyName,
              )
            : null;

        steps.add(
          EventStormStep(
            step: stepSeq++,
            triggeredBy: trigger,
            policy: policy,
            actor: actorCatalogId,
            command: EventStormCommand(
              name: rawStep.commandName,
              payload: rawStep.inputFields,
            ),
            aggregate: aggregateCatalogId,
            externalSystem: extSystemCatalogId,
            domainEvent: singleEvent,
            outcomes: outcomes,
            hotspots: hotspots,
          ),
        );
      }
    }

    if (steps.isEmpty) return null;

    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    return EventStormDocument(
      id: _safeId('es', ctx.boundedContextId),
      meta: EventStormMeta(
        domain: domainName,
        boundedContext: contextName,
        date: today,
        facilitator: 'Reverse Engineering Import',
      ),
      catalog: EventStormCatalog(
        actors: actorsCatalog.values.toList(growable: false),
        aggregates: aggregatesCatalog.values.toList(growable: false),
        externalSystems: systemsCatalog.values.toList(growable: false),
      ),
      flow: steps,
    );
  }

  static List<BddStepCatalogEntry> _buildStepCatalogForFeature({
    required ReverseSpecBundle bundle,
    required Set<String> bcIds,
    required List<GherkinFeatureSpec> gherkinFeatures,
  }) {
    final referencedSamples =
        <String, ({GherkinStepKeyword keyword, String text})>{};

    void scanSteps(List<GherkinStep> steps) {
      var phase = GherkinStepKeyword.given;
      for (final step in steps) {
        if (step.keyword == GherkinStepKeyword.given ||
            step.keyword == GherkinStepKeyword.when ||
            step.keyword == GherkinStepKeyword.then) {
          phase = step.keyword;
        }
        final catId = step.stepCatalogId.trim();
        if (catId.isNotEmpty) {
          referencedSamples.putIfAbsent(
            catId,
            () => (keyword: phase, text: step.text.trim()),
          );
        }
      }
    }

    for (final f in gherkinFeatures) {
      scanSteps(f.backgroundSteps);
      for (final scn in f.scenarios) {
        scanSteps(scn.steps);
      }
    }

    if (bundle.stepCatalogEntries.isEmpty && referencedSamples.isEmpty) {
      return const <BddStepCatalogEntry>[];
    }

    final result = <BddStepCatalogEntry>[];
    final seenIds = <String>{};
    final restrictToReferenced = referencedSamples.isNotEmpty;
    for (final entry in bundle.stepCatalogEntries) {
      final matchesScope = restrictToReferenced
          ? referencedSamples.containsKey(entry.id)
          : (entry.boundedContextIds.isEmpty ||
                entry.boundedContextIds.any(bcIds.contains));
      if (!matchesScope || !seenIds.add(entry.id)) continue;
      final kw = GherkinStepKeyword.fromJson(entry.keyword);
      final canonicalKw = switch (kw) {
        GherkinStepKeyword.given ||
        GherkinStepKeyword.when ||
        GherkinStepKeyword.then => kw,
        GherkinStepKeyword.and || GherkinStepKeyword.but => GherkinStepKeyword.given,
      };
      result.add(
        BddStepCatalogEntry(
          id: entry.id,
          keyword: canonicalKw,
          pattern: entry.pattern,
          glossaryTermIds: [
            for (final tid in entry.glossaryTermIds) _safeId('term', tid),
          ],
          consideredExistingStepIds: entry.consideredExistingStepIds,
          notes: entry.notes,
        ),
      );
    }

    // Défense en profondeur : si un stepCatalogId référencé par un scénario est
    // absent de bdd/step-catalog.json, synthétiser l'entrée manquante depuis le
    // texte de l'étape afin d'éviter toute erreur orpheline COH-QA-BDD-004.
    for (final missing in referencedSamples.entries) {
      if (seenIds.contains(missing.key)) continue;
      final sampleText = missing.value.text;
      if (sampleText.isEmpty) continue;
      final derivedPattern =
          BddStepCatalogEntry.derivePatternFromStepText(sampleText);
      final effectivePattern = derivedPattern.isNotEmpty
          ? derivedPattern
          : sampleText;
      seenIds.add(missing.key);
      result.add(
        BddStepCatalogEntry(
          id: missing.key,
          keyword: missing.value.keyword,
          pattern: effectivePattern,
          notes:
              'Entrée synthétisée automatiquement lors de l’import Reverse Spec (absente de bdd/step-catalog.json).',
        ),
      );
    }

    return result;
  }

  /// Supprime tout `stepCatalogId` non résolu des étapes Gherkin (repli sûr si
  /// aucune entrée de catalogue n'a pu être importée ni synthétisée).
  static List<GherkinFeatureSpec> _stripUnresolvedStepCatalogIds(
    List<GherkinFeatureSpec> features,
    Set<String> validCatalogIds,
  ) {
    List<GherkinStep> sanitizeSteps(List<GherkinStep> steps) => [
      for (final step in steps)
        if (step.stepCatalogId.isNotEmpty &&
            !validCatalogIds.contains(step.stepCatalogId))
          step.copyWith(stepCatalogId: '')
        else
          step,
    ];

    return [
      for (final feat in features)
        feat.copyWith(
          backgroundSteps: sanitizeSteps(feat.backgroundSteps),
          scenarios: [
            for (final scn in feat.scenarios)
              scn.copyWith(steps: sanitizeSteps(scn.steps)),
          ],
        ),
    ];
  }

  static ImpactAnalysisSpec _buildImpactAnalysis({
    required ReverseSpecBundle bundle,
    required Set<String> bcIds,
    required List<ReverseSpecContextFile> ctxFiles,
    required void Function({
      required ReverseSpecArtifactKind kind,
      required String id,
      String assessment,
      String? sourceContext,
      List<String> evidenceIds,
    })
    onTrack,
  }) {
    final findings = <ImpactFindingSpec>[];
    final seenKeys = <String>{};
    var seq = 1;

    // 1) Références inter-contextes locales
    for (final ctx in ctxFiles) {
      final srcBcName =
          bundle.boundedContextById(ctx.boundedContextId)?.name ?? ctx.slug;
      for (final ref in ctx.crossContextReferences) {
        if (ref.targetBoundedContextId.isEmpty) continue;
        final key = 'bc:${ref.targetBoundedContextId}';
        if (!seenKeys.add(key)) continue;
        final targetBc = bundle.boundedContextById(ref.targetBoundedContextId);
        final findingId = _safeId('imp', '${seq}_${ref.targetBoundedContextId}');
        findings.add(
          ImpactFindingSpec(
            id: findingId,
            code: 'IMP-${seq.toString().padLeft(3, '0')}',
            targetKind: ImpactTargetKind.domain,
            targetId: ref.targetBoundedContextId,
            targetCode: targetBc?.slug ?? ref.targetBoundedContextId,
            targetName: targetBc?.name ?? ref.targetBoundedContextId,
            sourceScope: 'reverse_spec',
            impactLevel: ImpactLevel.high,
            actionType: ImpactActionType.integrate,
            rationale:
                'Lien inter-contextes depuis $srcBcName (${ref.relationshipType.isEmpty ? 'dépendance' : ref.relationshipType}) : ${ref.description}',
          ),
        );
        onTrack(
          kind: ReverseSpecArtifactKind.impactFinding,
          id: findingId,
          assessment: ref.assessment,
          sourceContext: srcBcName,
          evidenceIds: ref.evidenceIds,
        );
        seq++;
      }
    }

    // 2) Dépendances techniques dans index.json impliquant ces BC
    final systemsById = <String, ReverseSpecSystem>{
      for (final s in bundle.systems) s.id: s,
    };
    for (final dep in bundle.dependencies) {
      final touches =
          bcIds.contains(dep.sourceContextId) ||
          bcIds.contains(dep.targetContextId);
      if (!touches) continue;
      final isSystem = dep.targetSystemId.isNotEmpty;
      final targetId = isSystem ? dep.targetSystemId : dep.targetContextId;
      if (targetId.isEmpty) continue;
      final key = '${isSystem ? 'sys' : 'bc'}:$targetId';
      if (!seenKeys.add(key)) continue;
      final targetName = isSystem
          ? (systemsById[targetId]?.name ?? targetId)
          : (bundle.boundedContextById(targetId)?.name ?? targetId);
      final findingId = _safeId('imp', '${seq}_$targetId');
      findings.add(
        ImpactFindingSpec(
          id: findingId,
          code: 'IMP-${seq.toString().padLeft(3, '0')}',
          targetKind: isSystem
              ? ImpactTargetKind.service
              : ImpactTargetKind.domain,
          targetId: targetId,
          targetName: targetName,
          sourceScope: 'reverse_spec',
          impactLevel: dep.criticality == 'critical'
              ? ImpactLevel.high
              : ImpactLevel.medium,
          actionType: ImpactActionType.integrate,
          rationale: [
            'Dépendance ${dep.mode}',
            if (dep.protocol.isNotEmpty) '(${dep.protocol})',
            if (dep.description.isNotEmpty) '— ${dep.description}',
          ].join(' '),
        ),
      );
      onTrack(
        kind: ReverseSpecArtifactKind.impactFinding,
        id: findingId,
        assessment: dep.assessment,
        sourceContext: 'Index global',
        evidenceIds: dep.evidenceIds,
      );
      seq++;
    }

    // 3) Flux inter-contextes (`index.json -> crossContextFlows`)
    for (final flow in bundle.crossContextFlows) {
      final touches =
          bcIds.contains(flow.sourceContextId) ||
          bcIds.contains(flow.targetContextId);
      if (!touches) continue;
      final peerBcId = bcIds.contains(flow.sourceContextId) &&
              flow.targetContextId.isNotEmpty
          ? flow.targetContextId
          : (flow.sourceContextId.isNotEmpty
                ? flow.sourceContextId
                : flow.targetContextId);
      final key = 'ccflow:${flow.id}';
      if (!seenKeys.add(key)) continue;
      final srcName =
          bundle.boundedContextById(flow.sourceContextId)?.name ??
          flow.sourceContextId;
      final tgtName =
          bundle.boundedContextById(flow.targetContextId)?.name ??
          flow.targetContextId;
      final peerBc = bundle.boundedContextById(peerBcId);
      final findingId = _safeId('imp', '${seq}_${flow.id}');
      findings.add(
        ImpactFindingSpec(
          id: findingId,
          code: 'IMP-${seq.toString().padLeft(3, '0')}',
          targetKind: ImpactTargetKind.domain,
          targetId: peerBcId.isNotEmpty ? peerBcId : flow.id,
          targetCode: peerBc?.slug ?? peerBcId,
          targetName: peerBc?.name ?? flow.name,
          sourceScope: 'reverse_spec',
          impactLevel: ImpactLevel.high,
          actionType: ImpactActionType.integrate,
          rationale: [
            'Flux inter-contextes « ${flow.name} » ($srcName → $tgtName)',
            if (flow.targetCommand.isNotEmpty)
              'Commande cible : ${flow.targetCommand}',
            if (flow.policy.isNotEmpty) 'Politique : ${flow.policy}',
            if (flow.description.isNotEmpty) flow.description,
          ].join(' · '),
        ),
      );
      onTrack(
        kind: ReverseSpecArtifactKind.impactFinding,
        id: findingId,
        assessment: flow.assessment,
        sourceContext: 'Flux inter-contextes',
        evidenceIds: flow.evidenceIds,
      );
      seq++;
    }

    if (findings.isEmpty) return ImpactAnalysisSpec.empty;
    return ImpactAnalysisSpec(
      summary:
          '${findings.length} dépendance(s) et interaction(s) inter-contextes détectée(s) lors du reverse engineering.',
      findings: findings,
    );
  }

  static ReverseSpecAuditReport? _buildAuditReport(
    ReverseSpecBundle bundle, {
    required Set<String> selectedBcIds,
    required DateTime importedAt,
  }) {
    final exposedApisCount = bundle.boundedContexts
        .where((bc) => selectedBcIds.isEmpty || selectedBcIds.contains(bc.id))
        .fold<int>(0, (sum, bc) => sum + bc.exposedApis.length);
    final crossContextFlowsCount = bundle.crossContextFlows
        .where(
          (f) =>
              selectedBcIds.isEmpty ||
              selectedBcIds.contains(f.sourceContextId) ||
              selectedBcIds.contains(f.targetContextId),
        )
        .length;
    final report = ReverseSpecAuditReport(
      repository: bundle.audit.repository.isNotEmpty
          ? bundle.audit.repository
          : bundle.sourceLocation,
      revision: bundle.audit.revision,
      status: bundle.audit.status,
      executionMode: bundle.audit.executionMode,
      summary: bundle.audit.summary,
      importedAt: importedAt,
      coverage: [
        for (final cov in bundle.coverage)
          ReverseSpecAuditCoverageItem(
            path: cov.path,
            status: cov.status,
            reason: cov.reason,
            boundedContextId: cov.boundedContextId,
          ),
      ],
      nextSteps: bundle.audit.nextSteps,
      crossContextFlowsCount: crossContextFlowsCount,
      exposedApisCount: exposedApisCount,
    );
    return report.hasContent ? report : null;
  }

  static List<ReverseSpecTddSuite> _scopedTddSuites(
    ReverseSpecBundle bundle,
    ReverseSpecBddFile bdd,
    Set<String> sourceFeatIds,
  ) => sourceFeatIds.isEmpty
      ? bdd.tddSuites
      : [
          for (final suite in bdd.tddSuites)
            if (bundle.featureIdsOfTddSuite(suite).any(sourceFeatIds.contains))
              suite,
        ];

  /// Construit les suites TDD de l'étape QA 3. Les identifiants ne dépendent pas
  /// du rang : un réimport retrouve les mêmes suites et les mêmes cas.
  static List<TddTestSuiteSpec> _buildTddSuites({
    required ReverseSpecBundle bundle,
    required List<String> bcIds,
    required Set<String> sourceFeatIds,
    required Map<String, String> reverseObjIdToSpecId,
    required Map<String, String> reverseRuleIdToCode,
    required Map<String, String> exfCodeByReqId,
    required Map<String, String> fixtureIdByAuditId,
    required bool withModules,
    required void Function({
      required ReverseSpecArtifactKind kind,
      required String id,
      String assessment,
      String? sourceContext,
      List<String> evidenceIds,
    })
    onTrack,
  }) {
    final suites = <TddTestSuiteSpec>[];
    for (final bcId in bcIds) {
      final bdd = bundle.bddFilesByBcId[bcId];
      if (bdd == null) continue;
      for (final suite in _scopedTddSuites(bundle, bdd, sourceFeatIds)) {
        final cases = <TddTestCaseSpec>[];
        for (final (i, source) in suite.cases.indexed) {
          final test = bundle.testEvidenceOf(source);
          final presence =
              TddTestPresence.tryFromJson(source.status) ??
              (test == null
                  ? TddTestPresence.missing
                  : TddTestPresence.existing);
          cases.add(
            TddTestCaseSpec(
              id: _safeId('tc', source.id),
              code: 'TC-${(i + 1).toString().padLeft(3, '0')}',
              order: i + 1,
              title: source.title,
              arrange: source.arrange,
              act: source.act,
              outcomeKind: source.outcomeKind.isEmpty
                  ? (source.expectedErrorMessage.isEmpty
                        ? TddExpectedOutcomeKind.returnsValue
                        : TddExpectedOutcomeKind.rejectsWithError)
                  : TddExpectedOutcomeKind.fromJson(source.outcomeKind),
              assertExpected: source.assertExpected,
              expectedErrorMessage: source.expectedErrorMessage,
              businessRuleIds: [
                for (final id in source.businessRuleIds)
                  reverseRuleIdToCode[id] ?? id,
              ],
              requirementIds: [
                for (final id in source.requirementIds)
                  ?exfCodeByReqId['$bcId|$id'],
              ],
              fixtureId:
                  fixtureIdByAuditId['$bcId|${source.fixtureId}'] ?? '',
              presence: presence,
              // Sans les lignes : elles bougent à chaque modification du
              // fichier et rouvriraient la modération sans raison.
              testRef: presence == TddTestPresence.existing && test != null
                  ? '${test.path}${test.symbol.isEmpty ? '' : ' (${test.symbol})'}'
                  : '',
            ),
          );
        }
        final id = _safeId('tdd', '${bcId}_${suite.id}');
        suites.add(
          TddTestSuiteSpec(
            id: id,
            code: 'TDD-${(suites.length + 1).toString().padLeft(3, '0')}',
            name: suite.name,
            layer: TddTargetLayer.fromJson(suite.layer),
            targetObjectId: reverseObjIdToSpecId[suite.targetObjectId] ?? '',
            moduleId: withModules ? _safeId('mod', bcId) : '',
            description: suite.description,
            cases: cases,
          ),
        );
        onTrack(
          kind: ReverseSpecArtifactKind.tddSuite,
          id: id,
          assessment: cases.any((c) => c.presence == TddTestPresence.missing)
              ? 'inferred'
              : 'observed',
          sourceContext: bundle.boundedContextById(bcId)?.name ?? bdd.slug,
          evidenceIds: {
            for (final source in suite.cases) ...source.evidenceIds,
          }.toList(growable: false),
        );
      }
    }
    return suites;
  }

  /// Nombre de jeux partiels tirés des scénarios par feature. Les jeux relevés
  /// dans le dépôt ne sont pas limités.
  static const int maxScenarioFixturesPerFeature = 25;

  /// Objet que représentent les données [payload] d'un scénario : parmi ceux des
  /// règles testées puis de l'exigence, celui qui en porte le plus de champs.
  static String _fixtureObjectId({
    required Map<String, Object?> payload,
    required List<String> ruleObjectIds,
    required List<String> requirementObjectIds,
    required Map<String, String> reverseObjIdToSpecId,
    required Map<String, Set<String>> attributeNamesByObjectId,
  }) {
    final fields = {
      for (final key in payload.keys) key.split('.').last.trim().toLowerCase(),
    };
    String? best;
    var bestScore = -1;
    for (final id in {...ruleObjectIds, ...requirementObjectIds}) {
      if (!reverseObjIdToSpecId.containsKey(id)) continue;
      final score = fields
          .intersection(attributeNamesByObjectId[id] ?? const <String>{})
          .length;
      if (score > bestScore) {
        best = id;
        bestScore = score;
      }
    }
    return best == null ? '' : reverseObjIdToSpecId[best]!;
  }

  /// Construit les jeux d'essai de l'étape QA 1 : d'abord ceux relevés dans le
  /// dépôt, puis les valeurs citées par les scénarios. `skipped` compte les jeux
  /// partiels écartés par [maxScenarioFixturesPerFeature], `idsByScenario` donne
  /// les jeux de chaque scénario (`bc|exigence|scénario`) et `idByAuditId` celui
  /// de chaque jeu relevé (`bc|fix-...`).
  static ({
    List<QaFixtureSpec> fixtures,
    int skipped,
    Map<String, List<String>> idsByScenario,
    Map<String, String> idByAuditId,
  })
  _buildQaFixturesFromBdd({
    required ReverseSpecBundle bundle,
    required List<String> bcIds,
    required Set<String> sourceFeatIds,
    required Map<String, String> reverseObjIdToSpecId,
    required Map<String, String> reverseRuleIdToCode,
    required void Function({
      required ReverseSpecArtifactKind kind,
      required String id,
      String assessment,
      String? sourceContext,
      List<String> evidenceIds,
    })
    onTrack,
  }) {
    final fixtures = <QaFixtureSpec>[];
    var seq = 1;
    var skipped = 0;
    final idsByScenario = <String, List<String>>{};
    final idByAuditId = <String, String>{};
    // `null` : jeu écarté par la limite.
    final idBySignature = <String, String?>{};

    for (final bcId in bcIds) {
      final bdd = bundle.bddFilesByBcId[bcId];
      if (bdd == null) continue;
      // Un jeu cité par un test de la feature la suit, quelles que soient les
      // features qu'il déclare.
      final usedIds = <String>{
        for (final cap in bdd.capabilities)
          for (final req in _scopedBddRequirementsForCapability(
            bdd,
            cap,
            sourceFeatIds,
          ))
            for (final scn in req.scenarios) ...scn.fixtureIds,
        for (final suite in _scopedTddSuites(bundle, bdd, sourceFeatIds))
          for (final testCase in suite.cases) testCase.fixtureId,
      };
      for (final source in bdd.fixtures) {
        if (sourceFeatIds.isNotEmpty &&
            !usedIds.contains(source.id) &&
            !bundle.featureIdsOfFixture(source).any(sourceFeatIds.contains)) {
          continue;
        }
        final evidence = source.evidenceIds
            .map((id) => bundle.evidenceById[id])
            .nonNulls
            .firstOrNull;
        final id = _safeId('fix', '${bcId}_${source.id}');
        idByAuditId['$bcId|${source.id}'] = id;
        fixtures.add(
          QaFixtureSpec(
            id: id,
            code: 'FIX-${fixtures.length + 1}'.replaceFirstMapped(
              RegExp(r'\d+$'),
              (m) => m.group(0)!.padLeft(3, '0'),
            ),
            name: source.name,
            kind: source.kind.isEmpty && !source.expectedValid
                ? QaFixtureKind.invalid
                : QaFixtureKind.fromJson(source.kind),
            businessObjectId:
                reverseObjIdToSpecId[source.businessObjectId] ?? '',
            businessRuleIds: [
              for (final ruleId in source.businessRuleIds)
                reverseRuleIdToCode[ruleId] ?? ruleId,
            ],
            description: source.description,
            payload: source.payload,
            expectedValid: source.expectedValid,
            expectedErrorHint: source.expectedErrorMessage,
            completeness:
                QaFixtureCompleteness.tryFromJson(source.completeness) ??
                QaFixtureCompleteness.partial,
            sourceRef: evidence == null
                ? ''
                : '${evidence.path}${evidence.symbol.isEmpty ? '' : ' (${evidence.symbol})'}',
          ),
        );
        onTrack(
          kind: ReverseSpecArtifactKind.qaFixture,
          id: id,
          assessment: source.assessment,
          sourceContext: bundle.boundedContextById(bcId)?.name ?? bdd.slug,
          evidenceIds: source.evidenceIds,
        );
      }
    }
    final auditedCount = fixtures.length;

    final ruleObjectIds = <String, List<String>>{
      for (final rule in bundle.macroBusinessRules)
        rule.id: rule.targetObjectIds,
      for (final context in bundle.contextFilesByBcId.values)
        for (final rule in context.businessRules)
          rule.id: rule.targetObjectIds,
    };
    final attributeNamesByObjectId = <String, Set<String>>{
      for (final context in bundle.contextFilesByBcId.values)
        for (final object in context.businessObjects)
          object.id: {
            for (final attribute in object.attributes)
              attribute.trim().toLowerCase(),
          },
    };

    for (final bcId in bcIds) {
      final bdd = bundle.bddFilesByBcId[bcId];
      if (bdd == null) continue;
      final bcName = bundle.boundedContextById(bcId)?.name ?? bdd.slug;
      for (final cap in bdd.capabilities) {
        final effectiveReqs = _scopedBddRequirementsForCapability(
          bdd,
          cap,
          sourceFeatIds,
        );
        if (effectiveReqs.isEmpty) continue;
        for (final req in effectiveReqs) {
          for (final scn in req.scenarios) {
            // Le jeu relevé dans le dépôt d'abord, puis les valeurs des étapes.
            final linkedIds = idsByScenario['$bcId|${req.id}|${scn.id}'] = [
              for (final id in scn.fixtureIds.toSet())
                ?idByAuditId['$bcId|$id'],
            ];
            final payload = <String, Object?>{};
            for (final step in scn.steps) {
              payload.addAll(step.arguments);
            }
            if (payload.isEmpty) continue;
            final sig = '${scn.category}|${payload.toString()}';
            if (idBySignature.containsKey(sig)) {
              if (idBySignature[sig] case final sharedId?) {
                linkedIds.add(sharedId);
              }
              continue;
            }
            if (seq > maxScenarioFixturesPerFeature) {
              idBySignature[sig] = null;
              skipped++;
              continue;
            }
            final fixId = _safeId('fix', '${seq}_${scn.id}');
            idBySignature[sig] = fixId;
            linkedIds.add(fixId);
            final kind = switch (scn.category) {
              'edge' || 'empty' => QaFixtureKind.boundary,
              'refusal' || 'error' => QaFixtureKind.invalid,
              _ => QaFixtureKind.nominal,
            };
            final ruleCodes = <String>[
              for (final rId in <String>{
                ...req.businessRuleIds,
                ...scn.businessRuleIds,
              })
                reverseRuleIdToCode[rId] ?? rId,
            ];
            fixtures.add(
              QaFixtureSpec(
                id: fixId,
                code: 'FIX-${(auditedCount + seq).toString().padLeft(3, '0')}',
                name: '${scn.name} (${scn.category})',
                kind: kind,
                businessObjectId: _fixtureObjectId(
                  payload: payload,
                  ruleObjectIds: [
                    for (final id
                        in scn.businessRuleIds.isEmpty
                            ? req.businessRuleIds
                            : scn.businessRuleIds)
                      ...?ruleObjectIds[id],
                  ],
                  requirementObjectIds: req.businessObjectIds,
                  reverseObjIdToSpecId: reverseObjIdToSpecId,
                  attributeNamesByObjectId: attributeNamesByObjectId,
                ),
                businessRuleIds: ruleCodes,
                description:
                    'Jeu de données concret extrait des arguments du scénario BDD « ${scn.name} ».',
                payload: payload,
                expectedValid: kind != QaFixtureKind.invalid,
                completeness: QaFixtureCompleteness.partial,
              ),
            );
            onTrack(
              kind: ReverseSpecArtifactKind.qaFixture,
              id: fixId,
              assessment: scn.assessment,
              sourceContext: bcName,
              evidenceIds: scn.evidenceIds,
            );
            seq++;
          }
        }
      }
    }
    return (
      fixtures: fixtures,
      skipped: skipped,
      idsByScenario: idsByScenario,
      idByAuditId: idByAuditId,
    );
  }

  static List<ExampleMapStory> _buildExampleMappingsForOpenQuestions({
    required ReverseSpecBundle bundle,
    required ReverseSpecFeaturePlan featPlan,
    required Set<String> bcIds,
    required List<ReverseSpecContextFile> ctxFiles,
    required Set<String> sourceFeatIds,
    required Set<String> scopedSourceObjIds,
    required Map<String, List<ReverseSpecBusinessRule>> scopedRulesByBcId,
    required Map<String, String> reverseObjIdToSpecId,
    required List<BusinessObjectSpec> businessObjects,
    required List<BusinessRuleSpec> businessRules,
    required List<GherkinFeatureSpec> gherkinFeatures,
  }) {
    final collected = <({String sourceLabel, ReverseSpecOpenQuestion question})>[];
    final seenQuestionIds = <String>{};
    final localArtifactIds = <String>{
      ...bcIds,
      ...sourceFeatIds,
      ...scopedSourceObjIds,
    };
    final ruleTargetObjectIds = <String, List<String>>{};

    for (final ctx in ctxFiles) {
      for (final rule in ctx.businessRules) {
        ruleTargetObjectIds[rule.id] = rule.targetObjectIds;
      }
      final scopedRules =
          scopedRulesByBcId[ctx.boundedContextId] ??
          const <ReverseSpecBusinessRule>[];
      for (final rule in scopedRules) {
        localArtifactIds.add(rule.id);
      }
      if (sourceFeatIds.isEmpty) {
        for (final obj in ctx.businessObjects) {
          localArtifactIds.add(obj.id);
        }
        for (final feat in ctx.features) {
          localArtifactIds.add(feat.id);
        }
      }
      for (final evt in ctx.domainEvents) {
        if (_matchesFeatureScope(evt.featureIds, sourceFeatIds)) {
          localArtifactIds.add(evt.id);
        }
      }
    }

    for (final ctx in ctxFiles) {
      final bcName =
          bundle.boundedContextById(ctx.boundedContextId)?.name ?? ctx.slug;
      for (final q in ctx.openQuestions) {
        if (!_matchesQuestionScope(
          q,
          sourceFeatIds: sourceFeatIds,
          bcIds: bcIds,
          scopedArtifactIds: localArtifactIds,
        )) {
          continue;
        }
        if (seenQuestionIds.add(q.id)) {
          collected.add((sourceLabel: 'Contexte $bcName', question: q));
        }
      }
    }

    for (final bcId in bcIds) {
      final bdd = bundle.bddFilesByBcId[bcId];
      if (bdd == null) continue;
      final bcName = bundle.boundedContextById(bcId)?.name ?? bdd.slug;
      for (final q in bdd.openQuestions) {
        if (!_matchesQuestionScope(
          q,
          sourceFeatIds: sourceFeatIds,
          bcIds: bcIds,
          scopedArtifactIds: localArtifactIds,
        )) {
          continue;
        }
        if (seenQuestionIds.add(q.id)) {
          collected.add((sourceLabel: 'BDD $bcName', question: q));
        }
      }
    }

    for (final q in _collectIndexQuestionsForScope(
      bundle,
      bcIds: bcIds,
      localArtifactIds: localArtifactIds,
    )) {
      if (seenQuestionIds.add(q.id)) {
        collected.add((sourceLabel: 'Index global', question: q));
      }
    }

    // Cartes bleues (règles) + vertes (exemples issus des RG et scénarios BDD)
    final mapRules = <ExampleMapRule>[];
    final scenariosByRuleCode = <String, List<GherkinScenarioSpec>>{};
    for (final gf in gherkinFeatures) {
      for (final scn in gf.scenarios) {
        for (final rCode in scn.businessRuleIds) {
          scenariosByRuleCode
              .putIfAbsent(rCode, () => <GherkinScenarioSpec>[])
              .add(scn);
        }
      }
    }
    var emRuleSeq = 1;
    for (final rule in businessRules.take(20)) {
      final examples = <ExampleMapExample>[];
      var exSeq = 1;
      for (final rawEx in rule.examples) {
        examples.add(
          ExampleMapExample(
            id: _safeId('emex', '${emRuleSeq}_${exSeq++}_${rule.id}'),
            title: rawEx,
            kind: ExampleMapExampleKind.nominal,
            notes: rawEx,
          ),
        );
      }
      for (final scn in scenariosByRuleCode[rule.code] ?? const <GherkinScenarioSpec>[]) {
        final tags = scn.tags.map((t) => t.toLowerCase()).toSet();
        final kind = tags.contains('@refusal') || tags.contains('@error')
            ? ExampleMapExampleKind.error
            : (tags.contains('@edge') || tags.contains('@empty')
                  ? ExampleMapExampleKind.boundary
                  : ExampleMapExampleKind.nominal);
        final givenText = scn.steps
            .where((s) => s.keyword == GherkinStepKeyword.given)
            .map((s) => s.text)
            .join(' ; ');
        final whenText = scn.steps
            .where((s) => s.keyword == GherkinStepKeyword.when)
            .map((s) => s.text)
            .join(' ; ');
        final thenText = scn.steps
            .where((s) => s.keyword == GherkinStepKeyword.then)
            .map((s) => s.text)
            .join(' ; ');
        examples.add(
          ExampleMapExample(
            id: _safeId('emex', '${emRuleSeq}_${exSeq++}_${scn.id}'),
            title: scn.title,
            kind: kind,
            given: givenText,
            when: whenText,
            then: thenText,
          ),
        );
      }
      mapRules.add(
        ExampleMapRule(
          id: _safeId('emr', '${emRuleSeq++}_${rule.id}'),
          title: '${rule.code} — ${rule.title}',
          description: rule.description,
          category: rule.category,
          linkedRuleId: rule.code,
          targetObjectIds: rule.targetObjectIds,
          targetAttributes: rule.targetAttributes,
          examples: examples,
        ),
      );
    }

    if (collected.isEmpty && mapRules.isEmpty) return const <ExampleMapStory>[];

    final mapQuestions = <ExampleMapQuestion>[];
    var qSeq = 1;
    for (final item in collected) {
      final q = item.question;
      var linkedObjId = '';
      for (final rel in q.relatedIds) {
        if (reverseObjIdToSpecId[rel] case final mapped?) {
          linkedObjId = mapped;
          break;
        }
        final ruleTargets = ruleTargetObjectIds[rel];
        if (ruleTargets != null) {
          for (final target in ruleTargets) {
            if (reverseObjIdToSpecId[target] case final mapped?) {
              linkedObjId = mapped;
              break;
            }
          }
        }
        if (linkedObjId.isNotEmpty) break;
      }
      final impactParts = <String>[
        'Source : ${item.sourceLabel}',
        if (q.impact.isNotEmpty) 'Impact : ${q.impact}',
        if (q.context.isNotEmpty) 'Contexte : ${q.context}',
        if (q.rationale.isNotEmpty) 'Origine : ${q.rationale}',
        if (q.relatedIds.isNotEmpty) 'Liens : ${q.relatedIds.join(', ')}',
      ];
      mapQuestions.add(
        ExampleMapQuestion(
          id: _safeId('emq', '${qSeq++}_${q.id}'),
          question: q.question,
          impact: impactParts.join(' · '),
          linkedObjectId: linkedObjId,
        ),
      );
    }

    return <ExampleMapStory>[
      ExampleMapStory(
        id: _safeId('em', 'story_${featPlan.id}'),
        code: 'EM-001',
        title: 'Example Mapping & zones d’ombre — ${featPlan.name}',
        description:
            'Règles métier (cartes bleues), exemples concrets (cartes vertes) et '
            'questions ouvertes (cartes rouges) consolidés depuis l’audit reverse engineering.',
        targetObjectId:
            businessObjects.isNotEmpty ? businessObjects.first.id : '',
        rules: mapRules,
        questions: mapQuestions,
      ),
    ];
  }

  static List<ReverseSpecOpenQuestion> _collectIndexQuestionsForScope(
    ReverseSpecBundle bundle, {
    required Set<String> bcIds,
    required Set<String> localArtifactIds,
  }) {
    final result = <ReverseSpecOpenQuestion>[];
    for (final q in bundle.openQuestions) {
      final matchesScope =
          q.relatedIds.isEmpty ||
          q.relatedIds.any(
            (id) => bcIds.contains(id) || localArtifactIds.contains(id),
          );
      if (matchesScope) result.add(q);
    }
    return result;
  }

  static String _annotateWithAssessment(String text, String assessment) {
    final trimmed = text.trim();
    final norm = assessment.trim().toLowerCase();
    if (norm == 'inferred') {
      return trimmed.isEmpty ? '[Inféré]' : '[Inféré] $trimmed';
    }
    if (norm == 'documentedonly' || norm == 'documented_only') {
      return trimmed.isEmpty ? '[Doc uniquement]' : '[Doc uniquement] $trimmed';
    }
    return trimmed;
  }

  static String _buildEvidenceMarkdown(
    ReverseSpecBundle bundle, {
    required List<String> evidenceIds,
    required String assessment,
    required String sourceContext,
    String enforcement = '',
  }) {
    final evs = <ReverseSpecEvidence>[
      for (final id in evidenceIds) ?bundle.evidenceById[id],
    ];
    if (evs.isEmpty && enforcement.isEmpty && assessment == 'observed') {
      return '';
    }
    final buf = StringBuffer()
      ..writeln('## Preuves source (Reverse Engineering)')
      ..writeln(
        '- **Contexte** : $sourceContext · **Certitude** : ${ReverseSpecAssessment.fromJson(assessment).label}',
      );
    if (enforcement.isNotEmpty) {
      buf.writeln('- **Application observée** : $enforcement');
    }
    for (final ev in evs) {
      buf.writeln(
        '- `${ev.compactRef}` _(${ev.kind})_${ev.summary.isNotEmpty ? ' — ${ev.summary}' : ''}',
      );
    }
    return buf.toString().trimRight();
  }

  static SpecLexicon _buildLexicon(
    ReverseSpecBundle bundle,
    Set<String> selectedBcIds, {
    bool includeTerms = true,
    bool includeGlossaryOpenQuestions = true,
    List<ReverseSpecModerationEntry>? moderationCollector,
  }) {
    final terms = <LexiconTerm>[];
    final seenNames = <String>{};

    if (includeTerms) {
      // 1) Priorité au glossaire BDD (concepts avant actions avec codeTerm anglais)
      final sortedGlossary = List<ReverseSpecGlossaryTerm>.from(
        bundle.glossaryTerms,
      )..sort((a, b) => a.discoveryOrder.compareTo(b.discoveryOrder));

      for (final entry in sortedGlossary) {
        final matchesBc =
            entry.boundedContextIds.isEmpty ||
            entry.boundedContextIds.any(selectedBcIds.contains);
        if (!matchesBc) continue;
        final normKey = entry.term.trim().toLowerCase();
        if (!seenNames.add(normKey)) continue;
        final domainLabel = entry.boundedContextIds
            .map((id) => bundle.boundedContextById(id)?.name ?? id)
            .join(', ');
        final termId = _safeId('term', entry.id);
        terms.add(
          LexiconTerm(
            id: termId,
            term: entry.term,
            kind: LexiconTermKind.fromJson(entry.kind),
            codeTerm: entry.codeTerm,
            definition: entry.definition.trim(),
            synonyms: entry.aliasesFoundInCode,
            domain: domainLabel,
          ),
        );
        moderationCollector?.add(
          ReverseSpecModerationEntry(
            artifactKind: ReverseSpecArtifactKind.lexiconTerm,
            artifactId: termId,
            sourceContext: domainLabel.isNotEmpty ? domainLabel : 'Glossaire BDD',
          ),
        );
      }

      // 2) Compléter avec les objets métier des BC sélectionnés non encore présents
      for (final bcId in selectedBcIds) {
        final ctx = bundle.contextFilesByBcId[bcId];
        if (ctx == null) continue;
        final bcName = bundle.boundedContextById(bcId)?.name ?? bcId;
        for (final obj in ctx.businessObjects) {
          final normKey = obj.name.trim().toLowerCase();
          if (!seenNames.add(normKey)) continue;
          final termId = _safeId('term', obj.id);
          final resolvedTechNames = obj.technicalNames.isNotEmpty
              ? obj.technicalNames
              : extractTechnicalNamesFromDisplayName(obj.name);
          terms.add(
            LexiconTerm(
              id: termId,
              term: obj.name,
              kind: LexiconTermKind.concept,
              codeTerm: resolvedTechNames.isNotEmpty
                  ? resolvedTechNames.first
                  : '',
              definition: obj.description,
              synonyms: resolvedTechNames.length > 1
                  ? resolvedTechNames.sublist(1)
                  : const <String>[],
              domain: bcName,
            ),
          );
          moderationCollector?.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.lexiconTerm,
              artifactId: termId,
              assessment: ReverseSpecAssessment.fromJson(obj.assessment),
              sourceContext: bcName,
              evidenceRefs: bundle.resolveEvidenceRefs(obj.evidenceIds),
            ),
          );
        }
      }
    }

    final ambiguousTerms = <String>[];
    if (includeGlossaryOpenQuestions) {
      final seenQuestions = <String>{};
      for (final q in bundle.glossaryOpenQuestions) {
        final label = q.relatedIds.isNotEmpty
            ? '${q.question} (${q.relatedIds.join(', ')})'
            : q.question;
        if (seenQuestions.add(label.toLowerCase())) {
          ambiguousTerms.add(label);
        }
      }
    }

    return SpecLexicon(terms: terms, ambiguousTerms: ambiguousTerms);
  }

  static SpecLexicon _mergeLexicons(SpecLexicon existing, SpecLexicon imported) {
    if (!imported.hasContent) return existing;
    final seenIds = <String>{for (final t in existing.terms) t.id};
    final seenNames = <String>{
      for (final t in existing.terms) t.term.trim().toLowerCase(),
    };
    final mergedTerms = <LexiconTerm>[
      ...existing.terms,
      for (final t in imported.terms)
        if (seenNames.add(t.term.trim().toLowerCase()))
          seenIds.add(t.id)
              ? t
              : t.copyWith(id: '${t.id}_${shortid.generate()}'),
    ];
    final seenAmbiguous = <String>{
      for (final a in existing.ambiguousTerms) a.trim().toLowerCase(),
    };
    final mergedAmbiguous = <String>[
      ...existing.ambiguousTerms,
      for (final a in imported.ambiguousTerms)
        if (seenAmbiguous.add(a.trim().toLowerCase())) a,
    ];
    return existing.copyWith(
      terms: mergedTerms,
      ambiguousTerms: mergedAmbiguous,
    );
  }

  static bool _matchesFeatureScope(
    List<String> artifactFeatureIds,
    Set<String> planSourceFeatureIds,
  ) {
    if (planSourceFeatureIds.isEmpty || artifactFeatureIds.isEmpty) {
      return true;
    }
    return artifactFeatureIds.any(planSourceFeatureIds.contains);
  }

  /// Réunit pour chaque règle (`rule.id`) l'ensemble des `featureIds` explicites
  /// déclarés dans `index.json -> macroBusinessRules` et dans l'ensemble des
  /// fichiers `bounded-contexts/*.json`.
  static Map<String, Set<String>> _collectExplicitMacroFeatureIds(
    ReverseSpecBundle bundle,
  ) {
    final byRuleId = <String, Set<String>>{};
    void collect(ReverseSpecBusinessRule rule) {
      final id = rule.id.trim();
      if (id.isEmpty || rule.featureIds.isEmpty) return;
      final bucket = byRuleId.putIfAbsent(id, () => <String>{});
      for (final fid in rule.featureIds) {
        final trimmed = fid.trim();
        if (trimmed.isNotEmpty) bucket.add(trimmed);
      }
    }

    for (final macro in bundle.macroBusinessRules) {
      collect(macro);
    }
    for (final ctx in bundle.contextFilesByBcId.values) {
      for (final rule in ctx.businessRules) {
        collect(rule);
      }
    }
    return byRuleId;
  }

  /// Détermine si une règle macro transverse de `index.json` s'applique à une
  /// feature cible en respectant la réunion des `featureIds` explicites lorsqu'ils
  /// sont renseignés dans les fichiers du bundle.
  static bool _macroRuleAppliesToFeature({
    required ReverseSpecBusinessRule macroRule,
    required Set<String> bcIds,
    required Set<String> sourceFeatIds,
    required Map<String, Set<String>> explicitMacroFeatureIdsByRuleId,
  }) {
    final matchesBc =
        macroRule.boundedContextIds.isEmpty ||
        macroRule.boundedContextIds.any(bcIds.contains);
    if (!matchesBc) return false;
    final explicitFeatureIds =
        explicitMacroFeatureIdsByRuleId[macroRule.id.trim()];
    if (explicitFeatureIds != null &&
        explicitFeatureIds.isNotEmpty &&
        sourceFeatIds.isNotEmpty) {
      return sourceFeatIds.any(explicitFeatureIds.contains);
    }
    return true;
  }

  /// Filtre [items] selon [sourceFeatIds] :
  /// - si [sourceFeatIds] est vide ou qu'aucun élément de [items] ne renseigne
  ///   `featureIds`, conserve tous les éléments ;
  /// - sinon, conserve uniquement les éléments liés à [sourceFeatIds] (ou non
  ///   tagués), sans jamais injecter les éléments explicitement rattachés à
  ///   d'autres features.
  static List<T> _filterByFeatureScope<T>(
    List<T> items,
    List<String> Function(T item) featureIdsOf,
    Set<String> sourceFeatIds,
  ) {
    if (sourceFeatIds.isEmpty || items.isEmpty) return items;
    final anyTagged = items.any((item) => featureIdsOf(item).isNotEmpty);
    if (!anyTagged) return items;
    return items
        .where((item) => _matchesFeatureScope(featureIdsOf(item), sourceFeatIds))
        .toList(growable: false);
  }

  /// Retourne les exigences BDD de [cap] applicables à [sourceFeatIds].
  ///
  /// Le test de présence de tags `featureIds` porte sur l'ensemble du fichier
  /// [bddFile] (et non capability par capability) afin d'éviter qu'une
  /// capability sans correspondance ne soit recopiée intégralement sur toutes
  /// les features du Bounded Context.
  static List<ReverseSpecBddRequirement> _scopedBddRequirementsForCapability(
    ReverseSpecBddFile bddFile,
    ReverseSpecBddCapability cap,
    Set<String> sourceFeatIds,
  ) {
    if (sourceFeatIds.isEmpty || cap.requirements.isEmpty) {
      return cap.requirements;
    }
    final anyTaggedInFile = bddFile.capabilities.any(
      (c) => c.requirements.any((r) => r.featureIds.isNotEmpty),
    );
    if (!anyTaggedInFile) return cap.requirements;
    return cap.requirements
        .where((r) => _matchesFeatureScope(r.featureIds, sourceFeatIds))
        .toList(growable: false);
  }

  /// Retourne les objets métier de [ctx] pertinents pour la feature courante.
  ///
  /// Lorsque [sourceFeatIds] est renseigné et que les règles/flux/événements/
  /// exigences BDD du périmètre référencent explicitement des objets métier,
  /// seuls ces objets (et leurs cibles de relations directes) sont retenus.
  /// À défaut de tout lien explicite, tous les objets du Bounded Context sont
  /// conservés en repli.
  static List<ReverseSpecBusinessObject> _scopedBusinessObjectsForFeature({
    required ReverseSpecContextFile ctx,
    required Set<String> sourceFeatIds,
    required List<ReverseSpecBusinessRule> scopedRules,
    required List<ReverseSpecEventStormFlow> scopedFlows,
    required List<ReverseSpecBddRequirement> scopedBddReqs,
    Set<String> extraObjectIds = const <String>{},
    Set<String> Function(ReverseSpecBusinessObject object)? linkedObjectIds,
  }) {
    if (sourceFeatIds.isEmpty || ctx.businessObjects.length <= 1) {
      return ctx.businessObjects;
    }
    final eventsById = <String, ReverseSpecDomainEvent>{
      for (final e in ctx.domainEvents) e.id: e,
    };
    final referencedIds = <String>{};
    for (final rule in scopedRules) {
      referencedIds.addAll(rule.targetObjectIds);
    }
    for (final req in scopedBddReqs) {
      referencedIds.addAll(req.businessObjectIds);
    }
    final scopedEvents = _filterByFeatureScope(
      ctx.domainEvents,
      (e) => e.featureIds,
      sourceFeatIds,
    );
    for (final evt in scopedEvents) {
      referencedIds.addAll(evt.businessObjectIds);
    }
    for (final flow in scopedFlows) {
      for (final step in flow.steps) {
        if (step.aggregateObjectId.isNotEmpty) {
          referencedIds.add(step.aggregateObjectId);
        }
        for (final evId in step.emittedEventIds) {
          final ev = eventsById[evId];
          if (ev != null) referencedIds.addAll(ev.businessObjectIds);
        }
      }
    }
    if (referencedIds.isEmpty) return ctx.businessObjects;
    referencedIds.addAll(extraObjectIds);

    // Suivre les relations sur toute leur profondeur pour garder les
    // sous-objets imbriqués, sans traverser un autre agrégat racine : la
    // feature embarquerait sinon tout le contexte.
    final objectsById = {for (final o in ctx.businessObjects) o.id: o};
    final expandedIds = Set<String>.from(referencedIds);
    final toExpand = referencedIds.toList();
    while (toExpand.isNotEmpty) {
      final obj = objectsById[toExpand.removeLast()];
      if (obj == null) continue;
      final links =
          linkedObjectIds?.call(obj) ??
          obj.relations.map((rel) => rel.targetObjectId).toSet();
      for (final targetId in links) {
        final target = objectsById[targetId];
        if (target == null || !expandedIds.add(target.id)) continue;
        if (!target.isAggregateRoot) toExpand.add(target.id);
      }
    }
    final filtered = ctx.businessObjects
        .where((o) => expandedIds.contains(o.id))
        .toList(growable: false);
    return filtered.isNotEmpty ? filtered : ctx.businessObjects;
  }

  /// Rattache à une feature les objets que son périmètre n'atteint pas, pour
  /// qu'aucun objet de l'audit ne soit perdu.
  ///
  /// Un objet isolé rejoint la feature qui contient un objet auquel il est
  /// relié, à défaut la première feature de son Bounded Context.
  static ({
    Map<ReverseSpecFeaturePlan, Set<String>> idsByPlan,
    List<String> names,
  })
  _assignIsolatedObjects(
    ReverseSpecBundle bundle,
    ReverseSpecImportPlan plan,
    ReverseSpecAttributeCatalog attributeCatalog,
    Set<String> foldedIds,
  ) {
    final idsByPlan = Map<ReverseSpecFeaturePlan, Set<String>>.identity();
    final names = <String>[];
    for (final bcId in plan.selectedBoundedContextIds) {
      final ctx = bundle.contextFilesByBcId[bcId];
      if (ctx == null) continue;
      final scopes = [
        for (final initPlan in plan.initiatives)
          for (final featPlan in initPlan.features)
            if (featPlan.boundedContextIds.isEmpty ||
                featPlan.boundedContextIds.contains(bcId))
              (
                plan: featPlan,
                ids: _objectIdsInScope(
                  bundle,
                  ctx,
                  featPlan.sourceFeatureIds.toSet(),
                  attributeCatalog,
                ),
              ),
      ];
      if (scopes.isEmpty) continue;
      final covered = {for (final scope in scopes) ...scope.ids};
      for (final obj in ctx.businessObjects) {
        if (covered.contains(obj.id) || foldedIds.contains(obj.id)) continue;
        final linkedIds = attributeCatalog.linkedObjectIds(obj);
        final host =
            scopes
                .where((scope) => scope.ids.any(linkedIds.contains))
                .firstOrNull ??
            scopes.first;
        idsByPlan.putIfAbsent(host.plan, () => <String>{}).add(obj.id);
        names.add(obj.name);
      }
    }
    return (idsByPlan: idsByPlan, names: names);
  }

  static Set<String> _objectIdsInScope(
    ReverseSpecBundle bundle,
    ReverseSpecContextFile ctx,
    Set<String> sourceFeatIds,
    ReverseSpecAttributeCatalog attributeCatalog,
  ) {
    final bdd = bundle.bddFilesByBcId[ctx.boundedContextId];
    return {
      for (final obj in _scopedBusinessObjectsForFeature(
        ctx: ctx,
        sourceFeatIds: sourceFeatIds,
        scopedRules: _filterByFeatureScope(
          ctx.businessRules,
          (r) => r.featureIds,
          sourceFeatIds,
        ),
        scopedFlows: _filterByFeatureScope(
          ctx.eventStormFlows,
          (f) => f.featureIds,
          sourceFeatIds,
        ),
        scopedBddReqs: [
          if (bdd != null)
            for (final cap in bdd.capabilities)
              ..._scopedBddRequirementsForCapability(bdd, cap, sourceFeatIds),
        ],
        linkedObjectIds: attributeCatalog.linkedObjectIds,
      ))
        obj.id,
    };
  }

  static ({ReverseSpecBusinessObject obj, String contextName})? _findObject(
    ReverseSpecBundle bundle,
    String objectId,
  ) {
    for (final ctx in bundle.contextFilesByBcId.values) {
      for (final obj in ctx.businessObjects) {
        if (obj.id != objectId) continue;
        return (
          obj: obj,
          contextName:
              bundle.boundedContextById(ctx.boundedContextId)?.name ??
              ctx.slug,
        );
      }
    }
    return null;
  }

  /// Vrai si [rawAttr] de [source] porte la relation [rel], dont l'audit n'a pas
  /// précisé l'attribut : nom identique à celui du sous-objet (`billing` → `Billing`
  /// ou `OrderBilling`).
  static bool _attributeCarriesRelation(
    ReverseSpecBundle bundle,
    ReverseSpecBusinessObject source,
    String rawAttr,
    ReverseSpecObjectRelation rel,
  ) {
    // Un lien déclaré est déjà résolu par le catalogue d'attributs.
    if (rel.attribute.isNotEmpty) return false;
    final target = _findObject(bundle, rel.targetObjectId)?.obj;
    if (target == null) return false;
    String norm(String raw) => _stripAccents(
      raw,
    ).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
    final attr = norm(rawAttr);
    if (attr.isEmpty) return false;
    final forms = {
      attr,
      if (rel.isMany && attr.endsWith('ies'))
        '${attr.substring(0, attr.length - 3)}y',
      if (rel.isMany && attr.endsWith('s'))
        attr.substring(0, attr.length - 1),
    };
    // `billing` désigne aussi bien `Billing` que `BillingData`.
    String bare(String name) {
      final key = norm(name);
      return key.length > 4 && key.endsWith('data')
          ? key.substring(0, key.length - 4)
          : key;
    }

    final owners = {'', for (final name in source.technicalNames) bare(name)};
    final targetNames = {
      for (final name in [target.name, ...target.technicalNames]) bare(name),
    };
    return forms.any(
      (form) => owners.any((owner) => targetNames.contains('$owner$form')),
    );
  }

  /// Nom de l'attribut identifiant un objet externe (ex. `invoiceId`).
  static String _externalLinkName(
    ReverseSpecBusinessObject target, {
    required bool many,
  }) {
    final base = _toPascalIdentifier(
      target.technicalNames.firstOrNull ?? target.name,
    );
    final safe = base.isEmpty ? 'External' : base;
    return '${safe[0].toLowerCase()}${safe.substring(1)}${many ? 'Ids' : 'Id'}';
  }

  static bool _matchesQuestionScope(
    ReverseSpecOpenQuestion question, {
    required Set<String> sourceFeatIds,
    required Set<String> bcIds,
    required Set<String> scopedArtifactIds,
  }) {
    if (sourceFeatIds.isEmpty || question.relatedIds.isEmpty) return true;
    return question.relatedIds.any(
      (id) => scopedArtifactIds.contains(id) || bcIds.contains(id),
    );
  }

  static String _deriveProjectName(
    ReverseSpecBundle bundle,
    List<ReverseSpecBoundedContext> selectedBcs,
  ) {
    if (selectedBcs.length == 1) {
      return selectedBcs.first.name;
    }
    final repo = bundle.audit.repository.trim();
    if (repo.isNotEmpty && !repo.toLowerCase().contains('effectivement')) {
      final cleaned = repo
          .replaceAll(r'\', '/')
          .split('/')
          .where((s) => s.trim().isNotEmpty)
          .lastOrNull;
      if (cleaned != null && cleaned.isNotEmpty) {
        return cleaned;
      }
    }
    if (bundle.domains.length == 1) {
      return bundle.domains.first.name;
    }
    if (selectedBcs.isNotEmpty) {
      return '${selectedBcs.first.name} & associés';
    }
    return 'Projet Reverse Spec';
  }

  static String _safeId(String prefix, String raw) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty) return '${prefix}_${shortid.generate()}';
    return cleaned.startsWith('${prefix}_') || cleaned.startsWith('$prefix-')
        ? cleaned
        : '${prefix}_$cleaned';
  }

  static String _toDslIdentifier(String raw, {required String fallback}) {
    final ascii = _stripAccents(raw)
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (ascii.isEmpty) return fallback;
    if (!RegExp(r'^[A-Za-z_]').hasMatch(ascii)) {
      return 'f_$ascii';
    }
    return ascii;
  }

  /// Extrait d'éventuels identifiants techniques placés entre parenthèses à la
  /// fin d'un libellé métier bilingue (ex. `"Vente / Commande (Sale)"` → `["Sale"]`,
  /// `"Commande à fabriquer (Sale / ManufacturingOrder)"` → `["Sale", "ManufacturingOrder"]`),
  /// en ignorant les précisions textuelles ou sigles génériques (`(TTC)`, `(personne physique)`).
  static List<String> extractTechnicalNamesFromDisplayName(String displayName) {
    final trimmed = displayName.trim();
    final match = RegExp(r'\(([^()]+)\)\s*$').firstMatch(trimmed);
    if (match == null) return const <String>[];
    final inside = match.group(1)!.trim();
    if (inside.isEmpty) return const <String>[];
    final parts = inside
        .split(RegExp(r'\s*(?:/|,|&|\||;)\s*'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return const <String>[];
    final valid = <String>[];
    for (final part in parts) {
      if (!_isLikelyCodeIdentifier(part)) {
        return const <String>[];
      }
      valid.add(part);
    }
    return valid;
  }

  static bool _isLikelyCodeIdentifier(String token) {
    if (RegExp(r'^[A-Z][A-Za-z0-9]*[a-z][A-Za-z0-9]*$').hasMatch(token)) {
      return true;
    }
    if (RegExp(r'^[a-z]+[A-Z][A-Za-z0-9]*$').hasMatch(token)) {
      return true;
    }
    if (RegExp(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)+$').hasMatch(token)) {
      return true;
    }
    return false;
  }

  static String _toPascalIdentifier(String raw) {
    final words = _stripAccents(raw)
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'ObjetMetier';
    return words
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join();
  }

  static String _toCatalogId(String prefix, String raw) {
    final cleaned = _stripAccents(raw)
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? '$prefix-01' : '$prefix-$cleaned';
  }

  /// Un tableau imbriqué est limité à
  /// [BusinessObjectSpec.maxEmbeddedArrayRows] lignes : une taille supérieure
  /// rendrait le projet invalide, elle est donc conservée en toutes lettres.
  static BusinessAttribute _boundedArray(BusinessAttribute source) {
    const limit = BusinessObjectSpec.maxEmbeddedArrayRows;
    final maxItems = source.schemaConstraints.maxItems;
    final rows = source.estimatedMaxRows ?? maxItems;
    if (!source.isArray || rows == null || rows <= limit) return source;
    final note = 'Jusqu’à $rows éléments';
    return source.copyWith(
      clearEstimatedMaxRows: true,
      schemaConstraints: maxItems != null && maxItems > limit
          ? source.schemaConstraints.copyWith(clearMaxItems: true)
          : source.schemaConstraints,
      constraints: source.constraints.contains(note)
          ? source.constraints
          : [
              if (source.constraints.isNotEmpty) source.constraints,
              note,
            ].join(' · '),
    );
  }

  /// Code technique d'un état à partir du nom ou du libellé de l'audit.
  static String lifecycleStateCode(String raw, {String fallback = 'etat'}) =>
      _toDslIdentifier(raw, fallback: fallback).toLowerCase();

  /// Convertit le cycle de vie audité. Sans détail, seul le premier état est
  /// présumé initial et aucun n'est déclaré final. Une transition vers un état
  /// inconnu est écartée (la validation la signale).
  ///
  /// [backend] complète ce que l'audit Spec ne précise pas.
  static ({
    List<LifecycleState> lifecycleStates,
    List<LifecycleTransition> lifecycleTransitions,
  })
  _buildLifecycle(
    ReverseSpecBusinessObject obj, [
    BusinessObjectSpec? backend,
  ]) {
    final states = <LifecycleState>[];
    final codeByName = <String, String>{};
    for (var i = 0; i < obj.lifecycleStates.length; i++) {
      final name = obj.lifecycleStates[i];
      final detail = obj.stateDetails[name];
      final code = lifecycleStateCode(name, fallback: 'etat_${i + 1}');
      codeByName.putIfAbsent(name.toLowerCase(), () => code);
      codeByName.putIfAbsent(code, () => code);
      if (detail != null && detail.label.isNotEmpty) {
        codeByName.putIfAbsent(detail.label.toLowerCase(), () => code);
      }
      if (states.any((s) => s.name == code)) continue;
      states.add(
        LifecycleState(
          name: code,
          label: detail == null || detail.label.isEmpty ? name : detail.label,
          isInitial: obj.stateDetails.isEmpty
              ? i == 0
              : detail?.isInitial ?? false,
          isTerminal: detail?.isTerminal ?? false,
          description: detail?.description ?? '',
        ),
      );
    }
    final transitions = <LifecycleTransition>[];
    final ids = <String>{};
    for (final source in obj.lifecycleTransitions) {
      final from = codeByName[source.fromState.toLowerCase()];
      final to = codeByName[source.toState.toLowerCase()];
      if (from == null || to == null) continue;
      if (transitions.any(
        (t) =>
            t.fromState == from &&
            t.toState == to &&
            t.trigger == source.trigger &&
            t.guardSummary == source.guardSummary,
      )) {
        continue;
      }
      var id = 'tr_${from}_$to';
      for (var i = 2; !ids.add(id); i++) {
        id = 'tr_${from}_${to}_$i';
      }
      transitions.add(source.copyWith(id: id, fromState: from, toState: to));
    }
    if (backend == null) {
      return (lifecycleStates: states, lifecycleTransitions: transitions);
    }
    final described = {
      for (final s in backend.lifecycleStates) lifecycleStateCode(s.name): s,
    };
    final proven =
        backend.lifecycleTransitions.isNotEmpty ||
        backend.lifecycleStates.any((s) => s.isTerminal);
    final completed = <LifecycleState>[
      if (states.isEmpty)
        for (final entry in described.entries)
          entry.value.copyWith(
            name: entry.key,
            label: entry.value.effectiveLabel,
          )
      else
        for (final state in states)
          if (described[state.name] case final other?)
            state.copyWith(
              label:
                  lifecycleStateCode(state.label) == state.name &&
                      other.label.isNotEmpty
                  ? other.label
                  : null,
              description: state.description.isEmpty ? other.description : null,
              // Le détail du Spec prime ; sinon, seul un Backend détaillé
              // renseigne la nature des états.
              isInitial: obj.stateDetails.isEmpty && proven
                  ? other.isInitial
                  : null,
              isTerminal: state.isTerminal || other.isTerminal,
            )
          else
            state,
    ];
    final codes = {for (final s in completed) s.name};
    return (
      lifecycleStates: completed,
      lifecycleTransitions: transitions.isNotEmpty
          ? transitions
          : [
              for (final t in backend.lifecycleTransitions)
                if (codes.contains(lifecycleStateCode(t.fromState)) &&
                    codes.contains(lifecycleStateCode(t.toState)))
                  t.copyWith(
                    fromState: lifecycleStateCode(t.fromState),
                    toState: lifecycleStateCode(t.toState),
                  ),
            ],
    );
  }

  /// Convertit un attribut du catalogue vers le projet.
  ///
  /// Une référence hors de la feature serait orpheline : un sous-objet est
  /// alors déplié sur place, un autre agrégat devient un identifiant décrit.
  static BusinessAttribute _projectAttribute(
    ReverseSpecBundle bundle,
    ReverseSpecAttributeCatalog catalog,
    BusinessAttribute source, {
    required String id,
    required Map<String, String> specIdByObjectId,
    required Set<String> owners,
  }) {
    source = _boundedArray(source);
    List<BusinessAttribute> project(
      List<BusinessAttribute> children,
      Set<String> nextOwners,
    ) {
      final names = <String>{};
      final result = <BusinessAttribute>[];
      for (final child in children) {
        final name = _toDslIdentifier(
          child.name,
          fallback: 'champ_${result.length + 1}',
        );
        if (!names.add(name.toLowerCase())) continue;
        result.add(
          _projectAttribute(
            bundle,
            catalog,
            child.copyWith(name: name),
            id: '${id}_${result.length + 1}',
            specIdByObjectId: specIdByObjectId,
            owners: nextOwners,
          ),
        );
      }
      return result;
    }

    if (source.type != BusinessAttributeType.reference) {
      return source.copyWith(id: id, children: project(source.children, owners));
    }
    final specId = specIdByObjectId[source.referenceObjectId];
    if (specId != null) {
      return source.copyWith(
        id: id,
        referenceObjectId: specId,
        children: const <BusinessAttribute>[],
      );
    }
    final external = _findObject(bundle, source.referenceObjectId);
    final target = external?.obj;
    if (target != null &&
        !target.isAggregateRoot &&
        !owners.contains(target.id) &&
        owners.length < 4) {
      return source.copyWith(
        id: id,
        type: BusinessAttributeType.object,
        referenceObjectId: '',
        description: source.description.isEmpty
            ? target.description
            : source.description,
        children: project(catalog.attributesOf(target), {...owners, target.id}),
      );
    }
    return source.copyWith(
      id: id,
      type: BusinessAttributeType.string,
      referenceObjectId: '',
      children: const <BusinessAttribute>[],
      description: [
        if (external != null)
          'Référence vers l’objet « ${external.obj.name} » (${external.contextName}).',
        if (source.description.isNotEmpty) source.description,
      ].join(' '),
    );
  }

  static String _stripAccents(String input) => input
      .replaceAll(RegExp(r'[àáâãäå]'), 'a')
      .replaceAll(RegExp(r'[ÀÁÂÃÄÅ]'), 'A')
      .replaceAll(RegExp(r'[ç]'), 'c')
      .replaceAll(RegExp(r'[Ç]'), 'C')
      .replaceAll(RegExp(r'[èéêë]'), 'e')
      .replaceAll(RegExp(r'[ÈÉÊË]'), 'E')
      .replaceAll(RegExp(r'[ìíîï]'), 'i')
      .replaceAll(RegExp(r'[ÌÍÎÏ]'), 'I')
      .replaceAll(RegExp(r'[ñ]'), 'n')
      .replaceAll(RegExp(r'[Ñ]'), 'N')
      .replaceAll(RegExp(r'[òóôõö]'), 'o')
      .replaceAll(RegExp(r'[ÒÓÔÕÖ]'), 'O')
      .replaceAll(RegExp(r'[ùúûü]'), 'u')
      .replaceAll(RegExp(r'[ÙÚÛÜ]'), 'U');
}
