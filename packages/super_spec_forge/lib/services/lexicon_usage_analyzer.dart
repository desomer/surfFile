/// Analyseur déterministe d'utilisation des lexiques et glossaires à travers
/// les projets, features et règles de gestion (`RG`) du workspace
/// ([LexiconUsageAnalyzer]).
library;

import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/company_glossary.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_lexicon.dart';

/// Règle de gestion (`RG-xxx`) utilisant un terme ou un lexique.
@immutable
class LexiconRuleUsage {
  /// Construit une référence immuable vers une règle de gestion utilisatrice.
  LexiconRuleUsage({
    required this.ruleId,
    required this.ruleCode,
    required this.ruleTitle,
    required this.active,
    List<String> matchSources = const <String>[],
  }) : matchSources = List<String>.unmodifiable(matchSources);

  /// Identifiant technique de la règle ([BusinessRuleSpec.id]).
  final String ruleId;

  /// Code métier de la règle (ex. `RG-001`).
  final String ruleCode;

  /// Intitulé de la règle.
  final String ruleTitle;

  /// Indique si la règle est active dans son périmètre.
  final bool active;

  /// Origines de détection dans la règle (ex. `Titre`, `Clauses`, `Objet cible`).
  final List<String> matchSources;

  /// Libellé combinant code et intitulé.
  String get displayLabel {
    final c = ruleCode.trim();
    final t = ruleTitle.trim();
    if (c.isEmpty) return t;
    if (t.isEmpty) return c;
    return '$c · $t';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LexiconRuleUsage &&
          other.ruleId == ruleId &&
          other.ruleCode == ruleCode &&
          other.ruleTitle == ruleTitle &&
          other.active == active &&
          listEquals(other.matchSources, matchSources);

  @override
  int get hashCode => Object.hash(
    ruleId,
    ruleCode,
    ruleTitle,
    active,
    Object.hashAll(matchSources),
  );
}

/// Feature utilisant un terme ou un lexique dans ses livrables et/ou ses RG.
@immutable
class LexiconFeatureUsage {
  /// Construit une fiche immuable d'utilisation dans une feature.
  LexiconFeatureUsage({
    required this.initiativeId,
    required this.initiativeCode,
    required this.initiativeName,
    required this.featureId,
    required this.featureCode,
    required this.featureName,
    required this.isArchived,
    List<String> artifactSources = const <String>[],
    List<LexiconRuleUsage> rules = const <LexiconRuleUsage>[],
  }) : artifactSources = List<String>.unmodifiable(artifactSources),
       rules = List<LexiconRuleUsage>.unmodifiable(rules);

  /// Identifiant de l'initiative parente.
  final String initiativeId;

  /// Code court de l'initiative parente.
  final String initiativeCode;

  /// Nom de l'initiative parente.
  final String initiativeName;

  /// Identifiant de la feature.
  final String featureId;

  /// Code court de la feature (ex. `FEAT-01`).
  final String featureCode;

  /// Nom lisible de la feature.
  final String featureName;

  /// Vrai si la feature ou son initiative est archivée.
  final bool isArchived;

  /// Artefacts de la feature dans lesquels le terme a été détecté
  /// (ex. `Cadrage`, `Objets métiers`, `Event Storming`).
  final List<String> artifactSources;

  /// Règles de gestion (`RG`) de cette feature utilisant le terme/lexique.
  final List<LexiconRuleUsage> rules;

  /// Libellé lisible combinant code et nom de la feature.
  String get displayLabel {
    final c = featureCode.trim();
    final n = featureName.trim();
    if (c.isEmpty) return n;
    if (n.isEmpty) return c;
    return '$c — $n';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LexiconFeatureUsage &&
          other.initiativeId == initiativeId &&
          other.initiativeCode == initiativeCode &&
          other.initiativeName == initiativeName &&
          other.featureId == featureId &&
          other.featureCode == featureCode &&
          other.featureName == featureName &&
          other.isArchived == isArchived &&
          listEquals(other.artifactSources, artifactSources) &&
          listEquals(other.rules, rules);

  @override
  int get hashCode => Object.hash(
    initiativeId,
    initiativeCode,
    initiativeName,
    featureId,
    featureCode,
    featureName,
    isArchived,
    Object.hashAll(artifactSources),
    Object.hashAll(rules),
  );
}

/// Projet utilisant un terme ou un lexique dans son propre lexique, ses features et/ou ses RG.
@immutable
class LexiconProjectUsage {
  /// Construit une fiche immuable d'utilisation pour un projet.
  LexiconProjectUsage({
    required this.projectId,
    required this.projectName,
    required this.isActiveProject,
    required this.inProjectLexicon,
    this.lexiconMatchKind,
    List<String> matchedLexiconTerms = const <String>[],
    List<LexiconFeatureUsage> features = const <LexiconFeatureUsage>[],
  }) : matchedLexiconTerms = List<String>.unmodifiable(matchedLexiconTerms),
       features = List<LexiconFeatureUsage>.unmodifiable(features);

  /// Identifiant du projet.
  final String projectId;

  /// Nom du projet.
  final String projectName;

  /// Vrai s'il s'agit du projet actuellement ouvert dans le contrôleur.
  final bool isActiveProject;

  /// Vrai si le lexique du projet (`SpecLexicon`) référence ce terme/lexique.
  final bool inProjectLexicon;

  /// Nature de la correspondance avec le glossaire d'entreprise, le cas échéant.
  final CompanyGlossaryMatchKind? lexiconMatchKind;

  /// Libellés des termes du lexique projet ayant correspondu.
  final List<String> matchedLexiconTerms;

  /// Features du projet utilisant le terme ou le lexique.
  final List<LexiconFeatureUsage> features;

  /// Nombre de features du projet concernées.
  int get featuresCount => features.length;

  /// Nombre total de règles de gestion (`RG`) du projet concernées.
  int get rulesCount =>
      features.fold<int>(0, (sum, feat) => sum + feat.rules.length);

  /// Liste aplatie `(feature, rule)` de toutes les RG concernées dans ce projet.
  List<({LexiconFeatureUsage feature, LexiconRuleUsage rule})> get allRules =>
      <({LexiconFeatureUsage feature, LexiconRuleUsage rule})>[
        for (final feature in features)
          for (final rule in feature.rules) (feature: feature, rule: rule),
      ];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LexiconProjectUsage &&
          other.projectId == projectId &&
          other.projectName == projectName &&
          other.isActiveProject == isActiveProject &&
          other.inProjectLexicon == inProjectLexicon &&
          other.lexiconMatchKind == lexiconMatchKind &&
          listEquals(other.matchedLexiconTerms, matchedLexiconTerms) &&
          listEquals(other.features, features);

  @override
  int get hashCode => Object.hash(
    projectId,
    projectName,
    isActiveProject,
    inProjectLexicon,
    lexiconMatchKind,
    Object.hashAll(matchedLexiconTerms),
    Object.hashAll(features),
  );
}

/// Rapport d'utilisation d'un terme unitaire (glossaire d'entreprise ou lexique projet).
@immutable
class LexiconTermUsage {
  /// Construit un rapport d'utilisation pour un terme.
  LexiconTermUsage({
    required this.termId,
    required this.termLabel,
    List<LexiconProjectUsage> projects = const <LexiconProjectUsage>[],
  }) : projects = List<LexiconProjectUsage>.unmodifiable(projects);

  /// Identifiant du terme.
  final String termId;

  /// Libellé canonique du terme.
  final String termLabel;

  /// Projets utilisateurs (triés : projet actif en premier puis ordre alphabétique).
  final List<LexiconProjectUsage> projects;

  /// Nombre total de projets utilisateurs.
  int get projectsCount => projects.length;

  /// Nombre total de features utilisatrices à travers les projets.
  int get featuresCount =>
      projects.fold<int>(0, (sum, proj) => sum + proj.featuresCount);

  /// Nombre total de règles de gestion (`RG`) utilisatrices à travers les projets.
  int get rulesCount =>
      projects.fold<int>(0, (sum, proj) => sum + proj.rulesCount);

  /// Vrai lorsqu'aucun projet, feature ni RG n'utilise ce terme.
  bool get isEmpty => projects.isEmpty;

  /// Retourne l'utilisation de ce terme dans la feature [featureId] du projet
  /// [projectId], ou `null` s'il n'y est pas détecté.
  LexiconFeatureUsage? usageInFeature({
    required String projectId,
    required String featureId,
  }) {
    for (final proj in projects) {
      if (proj.projectId != projectId) continue;
      for (final feat in proj.features) {
        if (feat.featureId == featureId) return feat;
      }
    }
    return null;
  }

  /// Indique si ce terme est utilisé dans la feature [featureId] du projet
  /// [projectId].
  bool isUsedInFeature({
    required String projectId,
    required String featureId,
  }) => usageInFeature(projectId: projectId, featureId: featureId) != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LexiconTermUsage &&
          other.termId == termId &&
          other.termLabel == termLabel &&
          listEquals(other.projects, projects);

  @override
  int get hashCode => Object.hash(termId, termLabel, Object.hashAll(projects));
}

/// Synthèse consolidée d'utilisation d'un lexique ou glossaire entier
/// (`projects`, `features`, `RG` globaux + détail par terme).
@immutable
class LexiconUsageSummary {
  /// Construit une synthèse d'utilisation pour un lexique complet.
  LexiconUsageSummary({
    Map<String, LexiconTermUsage> byTermId = const <String, LexiconTermUsage>{},
    List<LexiconProjectUsage> projects = const <LexiconProjectUsage>[],
  }) : byTermId = Map<String, LexiconTermUsage>.unmodifiable(byTermId),
       projects = List<LexiconProjectUsage>.unmodifiable(projects);

  /// Synthèse vide.
  static final LexiconUsageSummary empty = LexiconUsageSummary();

  /// Rapports unitaires indexés par identifiant de terme.
  final Map<String, LexiconTermUsage> byTermId;

  /// Projets consolidés utilisant au moins un terme de ce lexique
  /// (avec leurs features et RG dédupliquées).
  final List<LexiconProjectUsage> projects;

  /// Nombre de projets utilisateurs.
  int get projectsCount => projects.length;

  /// Nombre total de features utilisatrices.
  int get featuresCount =>
      projects.fold<int>(0, (sum, proj) => sum + proj.featuresCount);

  /// Nombre total de règles de gestion (`RG`) utilisatrices.
  int get rulesCount =>
      projects.fold<int>(0, (sum, proj) => sum + proj.rulesCount);

  /// Vrai si aucun projet, feature ni RG n'utilise ce lexique.
  bool get isEmpty => projects.isEmpty;

  /// Retourne le rapport d'utilisation de [termId] (ou un rapport vide).
  LexiconTermUsage usageForTerm(String termId, {String termLabel = ''}) =>
      byTermId[termId] ??
      LexiconTermUsage(termId: termId, termLabel: termLabel);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LexiconUsageSummary &&
          mapEquals(other.byTermId, byTermId) &&
          listEquals(other.projects, projects);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(byTermId.entries),
    Object.hashAll(projects),
  );
}

/// Moteur pur d'analyse des usages de lexiques (Glossaire d'entreprise et Lexique projet)
/// dans les projets, features et règles de gestion (`RG`).
abstract final class LexiconUsageAnalyzer {
  /// Seuil `(nb termes × nb features)` au-delà duquel les méthodes `*Async`
  /// déportent le calcul dans un [Isolate] dédié pour ne jamais bloquer le thread UI.
  static const int isolateWorkloadThreshold = 150;

  /// Analyse l'utilisation de tous les termes du [glossary] d'entreprise
  /// à travers l'ensemble des [projects] fournis.
  static LexiconUsageSummary analyzeCompanyGlossary({
    required CompanyGlossary glossary,
    required List<SpecForgeProject> projects,
    String? activeProjectId,
  }) {
    final dedupedProjects = _deduplicateProjects(
      projects,
      activeProjectId: activeProjectId,
    );
    if (glossary.terms.isEmpty || dedupedProjects.isEmpty) {
      return LexiconUsageSummary.empty;
    }

    final indexedProjects = <_IndexedProject>[
      for (final project in dedupedProjects)
        _IndexedProject.fromProject(
          project,
          isActiveProject: project.id == activeProjectId,
          companyGlossary: glossary,
        ),
    ];

    final byTermId = <String, LexiconTermUsage>{};
    for (final cgTerm in glossary.terms) {
      final matcher = _TermMatcher.fromCompanyGlossaryTerm(cgTerm);
      final termProjects = <LexiconProjectUsage>[];
      for (final indexed in indexedProjects) {
        final projectUsage = _analyzeIndexedProjectForCompanyTerm(
          indexed: indexed,
          cgTerm: cgTerm,
          matcher: matcher,
        );
        if (projectUsage != null) {
          termProjects.add(projectUsage);
        }
      }
      byTermId[cgTerm.id] = LexiconTermUsage(
        termId: cgTerm.id,
        termLabel: cgTerm.term,
        projects: _sortProjects(termProjects),
      );
    }

    final consolidated = _consolidateProjects(
      byTermId.values,
      activeProjectId: activeProjectId,
    );
    return LexiconUsageSummary(byTermId: byTermId, projects: consolidated);
  }

  /// Version asynchrone de [analyzeCompanyGlossary] qui déporte le calcul dans
  /// un [Isolate] dès que la volumétrie dépasse [isolateWorkloadThreshold].
  static Future<LexiconUsageSummary> analyzeCompanyGlossaryAsync({
    required CompanyGlossary glossary,
    required List<SpecForgeProject> projects,
    String? activeProjectId,
  }) async {
    final deduped = _deduplicateProjects(
      projects,
      activeProjectId: activeProjectId,
    );
    if (glossary.terms.isEmpty || deduped.isEmpty) {
      return LexiconUsageSummary.empty;
    }
    final totalFeatures = deduped.fold<int>(
      0,
      (sum, p) => sum + p.totalFeatureCount,
    );
    if (glossary.terms.length * totalFeatures <= isolateWorkloadThreshold) {
      return analyzeCompanyGlossary(
        glossary: glossary,
        projects: deduped,
        activeProjectId: activeProjectId,
      );
    }
    return Isolate.run(
      () => analyzeCompanyGlossary(
        glossary: glossary,
        projects: deduped,
        activeProjectId: activeProjectId,
      ),
    );
  }

  /// Analyse l'utilisation du lexique du projet [activeProject] dans ses features
  /// et ses règles de gestion, ainsi que dans les éventuels [workspaceProjects]
  /// partageant les mêmes notions.
  static LexiconUsageSummary analyzeProjectLexicon({
    required SpecForgeProject activeProject,
    List<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    CompanyGlossary? companyGlossary,
  }) {
    final dedupedProjects = _deduplicateProjects(<SpecForgeProject>[
      activeProject,
      ...workspaceProjects,
    ], activeProjectId: activeProject.id);

    final terms = activeProject.lexicon.terms;
    if (terms.isEmpty) {
      if (!activeProject.lexicon.hasContent) {
        return LexiconUsageSummary.empty;
      }
      return LexiconUsageSummary(
        projects: <LexiconProjectUsage>[
          LexiconProjectUsage(
            projectId: activeProject.id,
            projectName: activeProject.name,
            isActiveProject: true,
            inProjectLexicon: true,
          ),
        ],
      );
    }

    final indexedProjects = <_IndexedProject>[
      for (final project in dedupedProjects)
        _IndexedProject.fromProject(
          project,
          isActiveProject: project.id == activeProject.id,
        ),
    ];

    final byTermId = <String, LexiconTermUsage>{};
    for (final lexTerm in terms) {
      final cgMatch = companyGlossary?.matchLexiconTerm(lexTerm);
      final matcher = _TermMatcher.fromLexiconTerm(
        lexTerm,
        technicalNameHint: cgMatch?.term.technicalNameHint ?? '',
      );
      final termProjects = <LexiconProjectUsage>[];
      for (final indexed in indexedProjects) {
        final projectUsage = _analyzeIndexedProjectForLexiconTerm(
          indexed: indexed,
          sourceTerm: lexTerm,
          matcher: matcher,
        );
        if (projectUsage != null) {
          termProjects.add(projectUsage);
        }
      }
      byTermId[lexTerm.id] = LexiconTermUsage(
        termId: lexTerm.id,
        termLabel: lexTerm.term,
        projects: _sortProjects(termProjects),
      );
    }

    final consolidated = _consolidateProjects(
      byTermId.values,
      activeProjectId: activeProject.id,
      guaranteedProject: activeProject,
    );
    return LexiconUsageSummary(byTermId: byTermId, projects: consolidated);
  }

  /// Analyse rapide ciblée uniquement sur la feature active de [activeProject]
  /// (Phase 1 instantanée du filtre « Utiles dans FEAT-xx » avant le scan global).
  static LexiconUsageSummary analyzeProjectLexiconForActiveFeature({
    required SpecForgeProject activeProject,
    CompanyGlossary? companyGlossary,
  }) {
    final terms = activeProject.lexicon.terms;
    if (terms.isEmpty) {
      if (!activeProject.lexicon.hasContent) {
        return LexiconUsageSummary.empty;
      }
      return LexiconUsageSummary(
        projects: <LexiconProjectUsage>[
          LexiconProjectUsage(
            projectId: activeProject.id,
            projectName: activeProject.name,
            isActiveProject: true,
            inProjectLexicon: true,
          ),
        ],
      );
    }

    final activeInit = activeProject.activeInitiative;
    final activeFeat = activeProject.activeFeature;
    final isArchived =
        activeInit.status == SpecPortfolioStatus.archived ||
        activeFeat.status == SpecPortfolioStatus.archived;
    final indexedFeature = _IndexedFeature.fromFeature(
      initiative: activeInit,
      feature: activeFeat,
      isArchived: isArchived,
    );

    final byTermId = <String, LexiconTermUsage>{};
    for (final lexTerm in terms) {
      final cgMatch = companyGlossary?.matchLexiconTerm(lexTerm);
      final matcher = _TermMatcher.fromLexiconTerm(
        lexTerm,
        technicalNameHint: cgMatch?.term.technicalNameHint ?? '',
      );
      final featUsage = _scanIndexedFeature(indexedFeature, matcher);
      byTermId[lexTerm.id] = LexiconTermUsage(
        termId: lexTerm.id,
        termLabel: lexTerm.term,
        projects: <LexiconProjectUsage>[
          LexiconProjectUsage(
            projectId: activeProject.id,
            projectName: activeProject.name,
            isActiveProject: true,
            inProjectLexicon: true,
            matchedLexiconTerms: <String>[lexTerm.term],
            features: featUsage == null
                ? const <LexiconFeatureUsage>[]
                : <LexiconFeatureUsage>[featUsage],
          ),
        ],
      );
    }

    final consolidated = _consolidateProjects(
      byTermId.values,
      activeProjectId: activeProject.id,
      guaranteedProject: activeProject,
    );
    return LexiconUsageSummary(byTermId: byTermId, projects: consolidated);
  }

  /// Indique rapidement si [term] est utilisé dans la feature active de [project]
  /// (sans indexer les autres features ni les autres termes).
  static bool isTermUsedInActiveFeature({
    required SpecForgeProject project,
    required LexiconTerm term,
    CompanyGlossary? companyGlossary,
  }) {
    final activeInit = project.activeInitiative;
    final activeFeat = project.activeFeature;
    final indexed = _IndexedFeature.fromFeature(
      initiative: activeInit,
      feature: activeFeat,
      isArchived:
          activeInit.status == SpecPortfolioStatus.archived ||
          activeFeat.status == SpecPortfolioStatus.archived,
    );
    final cgMatch = companyGlossary?.matchLexiconTerm(term);
    final matcher = _TermMatcher.fromLexiconTerm(
      term,
      technicalNameHint: cgMatch?.term.technicalNameHint ?? '',
    );
    return _scanIndexedFeature(indexed, matcher) != null;
  }

  /// Version asynchrone de [analyzeProjectLexicon] qui déporte le calcul dans
  /// un [Isolate] dès que la volumétrie dépasse [isolateWorkloadThreshold].
  static Future<LexiconUsageSummary> analyzeProjectLexiconAsync({
    required SpecForgeProject activeProject,
    List<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    CompanyGlossary? companyGlossary,
  }) async {
    final deduped = _deduplicateProjects(<SpecForgeProject>[
      activeProject,
      ...workspaceProjects,
    ], activeProjectId: activeProject.id);
    final terms = activeProject.lexicon.terms;
    if (terms.isEmpty) {
      return analyzeProjectLexicon(
        activeProject: activeProject,
        workspaceProjects: const <SpecForgeProject>[],
        companyGlossary: companyGlossary,
      );
    }
    final totalFeatures = deduped.fold<int>(
      0,
      (sum, p) => sum + p.totalFeatureCount,
    );
    if (terms.length * totalFeatures <= isolateWorkloadThreshold) {
      return analyzeProjectLexicon(
        activeProject: activeProject,
        workspaceProjects: deduped,
        companyGlossary: companyGlossary,
      );
    }
    return Isolate.run(
      () => analyzeProjectLexicon(
        activeProject: activeProject,
        workspaceProjects: deduped,
        companyGlossary: companyGlossary,
      ),
    );
  }

  static List<SpecForgeProject> _deduplicateProjects(
    List<SpecForgeProject> projects, {
    String? activeProjectId,
  }) {
    final byId = <String, SpecForgeProject>{};
    for (final project in projects) {
      final existing = byId[project.id];
      if (existing == null || project.id == activeProjectId) {
        byId[project.id] = project;
      }
    }
    return byId.values.toList();
  }

  static List<LexiconProjectUsage> _sortProjects(
    List<LexiconProjectUsage> list,
  ) {
    final sorted = List<LexiconProjectUsage>.from(list);
    sorted.sort((a, b) {
      if (a.isActiveProject != b.isActiveProject) {
        return a.isActiveProject ? -1 : 1;
      }
      return a.projectName.toLowerCase().compareTo(b.projectName.toLowerCase());
    });
    return sorted;
  }

  static LexiconProjectUsage? _analyzeIndexedProjectForCompanyTerm({
    required _IndexedProject indexed,
    required CompanyGlossaryTerm cgTerm,
    required _TermMatcher matcher,
  }) {
    final matchedLexTerms = <String>[];
    CompanyGlossaryMatchKind? matchKind;

    final preMatched = indexed.companyMatchByCgTermId[cgTerm.id];
    if (preMatched != null) {
      matchedLexTerms.addAll(preMatched.labels);
      matchKind = preMatched.kind;
    }

    for (final entry in indexed.lexiconEntries) {
      if (preMatched != null && preMatched.termIds.contains(entry.id)) {
        continue;
      }
      if (matcher.matchesExactLower(entry.termLower) ||
          entry.synonymsLower.any(matcher.matchesExactLower)) {
        matchedLexTerms.add(entry.term);
        matchKind ??= CompanyGlossaryMatchKind.synonym;
      }
    }

    final inProjectLexicon = matchedLexTerms.isNotEmpty;
    final features = _scanIndexedProjectFeatures(indexed, matcher);
    if (!inProjectLexicon && features.isEmpty) {
      return null;
    }

    return LexiconProjectUsage(
      projectId: indexed.projectId,
      projectName: indexed.projectName,
      isActiveProject: indexed.isActiveProject,
      inProjectLexicon: inProjectLexicon,
      lexiconMatchKind: matchKind,
      matchedLexiconTerms: _dedupePreserveOrder(matchedLexTerms),
      features: features,
    );
  }

  static LexiconProjectUsage? _analyzeIndexedProjectForLexiconTerm({
    required _IndexedProject indexed,
    required LexiconTerm sourceTerm,
    required _TermMatcher matcher,
  }) {
    final matchedLexTerms = <String>[];
    if (indexed.isActiveProject) {
      matchedLexTerms.add(sourceTerm.term);
    } else {
      for (final candidate in indexed.lexiconEntries) {
        if (candidate.id == sourceTerm.id ||
            matcher.matchesExactLower(candidate.termLower) ||
            candidate.synonymsLower.any(matcher.matchesExactLower)) {
          matchedLexTerms.add(candidate.term);
        }
      }
    }

    final inProjectLexicon = matchedLexTerms.isNotEmpty;
    final features = _scanIndexedProjectFeatures(indexed, matcher);
    if (!inProjectLexicon && features.isEmpty) {
      return null;
    }

    return LexiconProjectUsage(
      projectId: indexed.projectId,
      projectName: indexed.projectName,
      isActiveProject: indexed.isActiveProject,
      inProjectLexicon: inProjectLexicon,
      matchedLexiconTerms: _dedupePreserveOrder(matchedLexTerms),
      features: features,
    );
  }

  static List<LexiconFeatureUsage> _scanIndexedProjectFeatures(
    _IndexedProject indexed,
    _TermMatcher matcher,
  ) {
    final result = <LexiconFeatureUsage>[];
    for (final feature in indexed.features) {
      final usage = _scanIndexedFeature(feature, matcher);
      if (usage != null) {
        result.add(usage);
      }
    }
    return result;
  }

  static LexiconFeatureUsage? _scanIndexedFeature(
    _IndexedFeature indexed,
    _TermMatcher matcher,
  ) {
    // Pré-filtrage O(1) par tokens/labels exacts : élimine ~90 % des paires
    // (terme, feature) sans exécuter la moindre RegExp Unicode.
    if (!matcher.mightMatchCorpus(
      indexed.allTokensLower,
      indexed.exactLabelsLower,
    )) {
      return null;
    }

    final artifactSources = <String>[];
    final matchedObjectIds = <String>{};
    final matchedObjectNamesById = <String, String>{};

    // 1. Feature metadata
    if (indexed.featureText.isNotEmpty &&
        matcher.matchesText(indexed.featureText)) {
      artifactSources.add('Feature');
    }

    // 2. Cadrage (Vision)
    if (indexed.visionText.isNotEmpty &&
        matcher.matchesText(indexed.visionText)) {
      artifactSources.add('Cadrage');
    }

    // 3. Cahier d'exigence
    if (indexed.cdcText.isNotEmpty && matcher.matchesText(indexed.cdcText)) {
      artifactSources.add('Cahier d’exigence');
    }

    // 4. Event Storming
    if (indexed.eventStormingText.isNotEmpty &&
        matcher.matchesText(indexed.eventStormingText)) {
      artifactSources.add('Event Storming');
    }

    // 4b. Analyse d'impact & similitudes
    if (indexed.hasImpact &&
        (matcher.matchesAnyExactLower(indexed.impactExactLabels) ||
            (indexed.impactText.isNotEmpty &&
                matcher.matchesText(indexed.impactText)))) {
      artifactSources.add('Analyse d’impact');
    }

    // 5. Objets métiers
    var objectsHit = false;
    for (final obj in indexed.objects) {
      final directObjHit =
          matcher.matchesExactLower(obj.nameLower) ||
          matcher.matchesExactLower(obj.technicalNameLower) ||
          (obj.nameAndTechText.isNotEmpty &&
              matcher.matchesText(obj.nameAndTechText));
      if (directObjHit) {
        matchedObjectIds.add(obj.id);
        matchedObjectNamesById[obj.id] = obj.name;
      }
      final anyObjHit =
          directObjHit ||
          matcher.matchesAnyExactLower(obj.attrExactLabels) ||
          (obj.extraText.isNotEmpty && matcher.matchesText(obj.extraText));
      if (anyObjHit) {
        objectsHit = true;
      }
    }
    if (objectsHit) {
      artifactSources.add('Objets métiers');
    }

    // 6. Example Mapping
    if (indexed.exampleText.isNotEmpty &&
        matcher.matchesText(indexed.exampleText)) {
      artifactSources.add('Example Mapping');
    }

    // 7. UX
    if (indexed.uxText.isNotEmpty && matcher.matchesText(indexed.uxText)) {
      artifactSources.add('UX');
    }

    // 8. QA
    if (indexed.qaText.isNotEmpty && matcher.matchesText(indexed.qaText)) {
      artifactSources.add('QA');
    }

    // 9. Règles de gestion (RG)
    final matchedRules = <LexiconRuleUsage>[];
    for (final rule in indexed.rules) {
      final hasObjRef =
          matchedObjectIds.isNotEmpty &&
          rule.targetObjectIds.any(matchedObjectIds.contains);
      final mightMatchRuleText = matcher.mightMatchCorpus(
        rule.tokensLower,
        const <String>{},
      );
      if (!hasObjRef && !mightMatchRuleText) {
        continue;
      }

      final sources = <String>[];
      if (hasObjRef) {
        for (final objId in rule.targetObjectIds) {
          if (matchedObjectIds.contains(objId)) {
            final objName = matchedObjectNamesById[objId] ?? objId;
            sources.add('Objet « $objName »');
          }
        }
      }
      if (mightMatchRuleText) {
        if (rule.targetAttributesText.isNotEmpty &&
            matcher.matchesText(rule.targetAttributesText)) {
          sources.add('Attribut cible');
        }
        if (rule.title.isNotEmpty && matcher.matchesText(rule.title)) {
          sources.add('Titre');
        }
        if (rule.description.isNotEmpty &&
            matcher.matchesText(rule.description)) {
          sources.add('Description');
        }
        if (rule.clausesText.isNotEmpty &&
            matcher.matchesText(rule.clausesText)) {
          sources.add('Clauses');
        }
        if (rule.detailsText.isNotEmpty &&
            matcher.matchesText(rule.detailsText)) {
          sources.add('Détails / Exemples');
        }
      }

      if (sources.isNotEmpty) {
        matchedRules.add(
          LexiconRuleUsage(
            ruleId: rule.ruleId,
            ruleCode: rule.ruleCode,
            ruleTitle: rule.ruleTitle,
            active: rule.active,
            matchSources: _dedupePreserveOrder(sources),
          ),
        );
      }
    }

    if (artifactSources.isEmpty && matchedRules.isEmpty) {
      return null;
    }

    return LexiconFeatureUsage(
      initiativeId: indexed.initiativeId,
      initiativeCode: indexed.initiativeCode,
      initiativeName: indexed.initiativeName,
      featureId: indexed.featureId,
      featureCode: indexed.featureCode,
      featureName: indexed.featureName,
      isArchived: indexed.isArchived,
      artifactSources: artifactSources,
      rules: matchedRules,
    );
  }

  static List<LexiconProjectUsage> _consolidateProjects(
    Iterable<LexiconTermUsage> termUsages, {
    String? activeProjectId,
    SpecForgeProject? guaranteedProject,
  }) {
    final projectBuilders = <String, _ProjectUsageAccumulator>{};

    if (guaranteedProject != null) {
      projectBuilders[guaranteedProject.id] = _ProjectUsageAccumulator(
        projectId: guaranteedProject.id,
        projectName: guaranteedProject.name,
        isActiveProject: true,
        inProjectLexicon: true,
      );
    }

    for (final termUsage in termUsages) {
      for (final proj in termUsage.projects) {
        final acc = projectBuilders.putIfAbsent(
          proj.projectId,
          () => _ProjectUsageAccumulator(
            projectId: proj.projectId,
            projectName: proj.projectName,
            isActiveProject: proj.isActiveProject,
            inProjectLexicon: proj.inProjectLexicon,
            lexiconMatchKind: proj.lexiconMatchKind,
          ),
        );
        acc.merge(proj);
      }
    }

    final result = <LexiconProjectUsage>[
      for (final acc in projectBuilders.values) acc.build(),
    ];
    return _sortProjects(result);
  }
}

class _ProjectUsageAccumulator {
  _ProjectUsageAccumulator({
    required this.projectId,
    required this.projectName,
    required this.isActiveProject,
    required this.inProjectLexicon,
    this.lexiconMatchKind,
  });

  final String projectId;
  final String projectName;
  final bool isActiveProject;
  bool inProjectLexicon;
  CompanyGlossaryMatchKind? lexiconMatchKind;
  final List<String> matchedLexiconTerms = <String>[];
  final Map<String, _FeatureUsageAccumulator> featuresById =
      <String, _FeatureUsageAccumulator>{};

  void merge(LexiconProjectUsage proj) {
    if (proj.inProjectLexicon) {
      inProjectLexicon = true;
    }
    if (proj.lexiconMatchKind == CompanyGlossaryMatchKind.exact ||
        lexiconMatchKind == null) {
      lexiconMatchKind = proj.lexiconMatchKind ?? lexiconMatchKind;
    }
    matchedLexiconTerms.addAll(proj.matchedLexiconTerms);
    for (final feat in proj.features) {
      final fAcc = featuresById.putIfAbsent(
        feat.featureId,
        () => _FeatureUsageAccumulator(feat),
      );
      fAcc.merge(feat);
    }
  }

  LexiconProjectUsage build() => LexiconProjectUsage(
    projectId: projectId,
    projectName: projectName,
    isActiveProject: isActiveProject,
    inProjectLexicon: inProjectLexicon,
    lexiconMatchKind: lexiconMatchKind,
    matchedLexiconTerms: _dedupePreserveOrder(matchedLexiconTerms),
    features: [for (final fAcc in featuresById.values) fAcc.build()],
  );
}

class _FeatureUsageAccumulator {
  _FeatureUsageAccumulator(LexiconFeatureUsage seed)
    : initiativeId = seed.initiativeId,
      initiativeCode = seed.initiativeCode,
      initiativeName = seed.initiativeName,
      featureId = seed.featureId,
      featureCode = seed.featureCode,
      featureName = seed.featureName,
      isArchived = seed.isArchived;

  final String initiativeId;
  final String initiativeCode;
  final String initiativeName;
  final String featureId;
  final String featureCode;
  final String featureName;
  final bool isArchived;
  final List<String> artifactSources = <String>[];
  final Map<String, _RuleUsageAccumulator> rulesById =
      <String, _RuleUsageAccumulator>{};

  void merge(LexiconFeatureUsage feat) {
    artifactSources.addAll(feat.artifactSources);
    for (final rule in feat.rules) {
      final rAcc = rulesById.putIfAbsent(
        rule.ruleId,
        () => _RuleUsageAccumulator(rule),
      );
      rAcc.merge(rule);
    }
  }

  LexiconFeatureUsage build() => LexiconFeatureUsage(
    initiativeId: initiativeId,
    initiativeCode: initiativeCode,
    initiativeName: initiativeName,
    featureId: featureId,
    featureCode: featureCode,
    featureName: featureName,
    isArchived: isArchived,
    artifactSources: _dedupePreserveOrder(artifactSources),
    rules: [for (final rAcc in rulesById.values) rAcc.build()],
  );
}

class _RuleUsageAccumulator {
  _RuleUsageAccumulator(LexiconRuleUsage seed)
    : ruleId = seed.ruleId,
      ruleCode = seed.ruleCode,
      ruleTitle = seed.ruleTitle,
      active = seed.active;

  final String ruleId;
  final String ruleCode;
  final String ruleTitle;
  final bool active;
  final List<String> matchSources = <String>[];

  void merge(LexiconRuleUsage rule) {
    matchSources.addAll(rule.matchSources);
  }

  LexiconRuleUsage build() => LexiconRuleUsage(
    ruleId: ruleId,
    ruleCode: ruleCode,
    ruleTitle: ruleTitle,
    active: active,
    matchSources: _dedupePreserveOrder(matchSources),
  );
}

final RegExp _wordTokenRegex = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ0-9_]+', unicode: true);
final RegExp _endsWithWordCharRegex = RegExp(
  r'[A-Za-zÀ-ÖØ-öø-ÿ0-9_]$',
  unicode: true,
);

const String _fieldSeparator = '\u0000';

void _collectTokens(String text, Set<String> target) {
  if (text.isEmpty) return;
  for (final match in _wordTokenRegex.allMatches(text)) {
    final token = match.group(0);
    if (token != null && token.isNotEmpty) {
      target.add(token.toLowerCase());
    }
  }
}

class _LexiconEntryIndex {
  const _LexiconEntryIndex({
    required this.id,
    required this.term,
    required this.termLower,
    required this.synonymsLower,
  });

  final String id;
  final String term;
  final String termLower;
  final List<String> synonymsLower;
}

class _CompanyPreMatch {
  _CompanyPreMatch(this.kind);

  CompanyGlossaryMatchKind kind;
  final List<String> labels = <String>[];
  final Set<String> termIds = <String>{};
}

class _IndexedProject {
  _IndexedProject({
    required this.projectId,
    required this.projectName,
    required this.isActiveProject,
    required this.lexiconEntries,
    required this.companyMatchByCgTermId,
    required this.features,
  });

  factory _IndexedProject.fromProject(
    SpecForgeProject project, {
    required bool isActiveProject,
    CompanyGlossary? companyGlossary,
  }) {
    final lexiconEntries = <_LexiconEntryIndex>[];
    final companyMatches = <String, _CompanyPreMatch>{};
    for (final lexTerm in project.lexicon.terms) {
      lexiconEntries.add(
        _LexiconEntryIndex(
          id: lexTerm.id,
          term: lexTerm.term,
          termLower: lexTerm.term.trim().toLowerCase(),
          synonymsLower: <String>[
            for (final s in lexTerm.synonyms)
              if (s.trim().isNotEmpty) s.trim().toLowerCase(),
          ],
        ),
      );
      if (companyGlossary != null) {
        final match = companyGlossary.matchLexiconTerm(lexTerm);
        if (match != null) {
          final bucket = companyMatches.putIfAbsent(
            match.term.id,
            () => _CompanyPreMatch(match.kind),
          );
          if (match.kind == CompanyGlossaryMatchKind.exact) {
            bucket.kind = CompanyGlossaryMatchKind.exact;
          }
          bucket.labels.add(lexTerm.term);
          bucket.termIds.add(lexTerm.id);
        }
      }
    }

    final features = <_IndexedFeature>[];
    for (final init in project.initiatives) {
      for (final feature in init.features) {
        final isArchived =
            init.status == SpecPortfolioStatus.archived ||
            feature.status == SpecPortfolioStatus.archived;
        features.add(
          _IndexedFeature.fromFeature(
            initiative: init,
            feature: feature,
            isArchived: isArchived,
          ),
        );
      }
    }

    return _IndexedProject(
      projectId: project.id,
      projectName: project.name,
      isActiveProject: isActiveProject,
      lexiconEntries: lexiconEntries,
      companyMatchByCgTermId: companyMatches,
      features: features,
    );
  }

  final String projectId;
  final String projectName;
  final bool isActiveProject;
  final List<_LexiconEntryIndex> lexiconEntries;
  final Map<String, _CompanyPreMatch> companyMatchByCgTermId;
  final List<_IndexedFeature> features;
}

class _IndexedObject {
  const _IndexedObject({
    required this.id,
    required this.name,
    required this.nameLower,
    required this.technicalNameLower,
    required this.nameAndTechText,
    required this.extraText,
    required this.attrExactLabels,
  });

  final String id;
  final String name;
  final String nameLower;
  final String technicalNameLower;
  final String nameAndTechText;
  final String extraText;
  final Set<String> attrExactLabels;
}

class _IndexedRule {
  const _IndexedRule({
    required this.ruleId,
    required this.ruleCode,
    required this.ruleTitle,
    required this.active,
    required this.targetObjectIds,
    required this.targetAttributesText,
    required this.title,
    required this.description,
    required this.clausesText,
    required this.detailsText,
    required this.tokensLower,
  });

  final String ruleId;
  final String ruleCode;
  final String ruleTitle;
  final bool active;
  final List<String> targetObjectIds;
  final String targetAttributesText;
  final String title;
  final String description;
  final String clausesText;
  final String detailsText;
  final Set<String> tokensLower;
}

class _IndexedFeature {
  const _IndexedFeature({
    required this.initiativeId,
    required this.initiativeCode,
    required this.initiativeName,
    required this.featureId,
    required this.featureCode,
    required this.featureName,
    required this.isArchived,
    required this.featureText,
    required this.visionText,
    required this.cdcText,
    required this.eventStormingText,
    required this.hasImpact,
    required this.impactText,
    required this.impactExactLabels,
    required this.objects,
    required this.exampleText,
    required this.uxText,
    required this.qaText,
    required this.rules,
    required this.allTokensLower,
    required this.exactLabelsLower,
  });

  factory _IndexedFeature.fromFeature({
    required SpecInitiative initiative,
    required SpecFeatureSpec feature,
    required bool isArchived,
  }) {
    final allTokens = <String>{};
    final exactLabels = <String>{};

    String joinParts(List<String> parts) {
      if (parts.isEmpty) return '';
      final sb = StringBuffer();
      var first = true;
      for (final p in parts) {
        if (p.trim().isEmpty) continue;
        if (!first) sb.write(_fieldSeparator);
        sb.write(p);
        first = false;
      }
      final joined = sb.toString();
      _collectTokens(joined, allTokens);
      return joined;
    }

    // 1. Feature metadata
    final featureText = joinParts(<String>[feature.name, feature.description]);

    // 2. Cadrage (Vision)
    final vision = feature.vision;
    final visionText = joinParts(<String>[
      vision.ideaSummary,
      vision.problemStatement,
      vision.valueProposition,
      ...vision.objectives,
      ...vision.constraints,
      ...vision.outOfScope,
      for (final p in vision.personas) ...<String>[
        p.name,
        p.role,
        ...p.goals,
        ...p.painPoints,
      ],
    ]);

    // 3. Cahier d'exigence
    final cdc = feature.cahierDesCharges;
    final cdcText = joinParts(<String>[
      for (final m in cdc.modules) ...<String>[m.name, m.description],
      for (final r in cdc.functionalRequirements) ...<String>[
        r.title,
        r.description,
      ],
      for (final r in cdc.nonFunctionalRequirements) ...<String>[
        r.title,
        r.description,
      ],
      for (final uc in cdc.useCases) ...<String>[
        uc.title,
        uc.actorId,
        ...uc.preconditions,
        ...uc.mainFlow,
        ...uc.alternativeFlows,
        ...uc.postconditions,
      ],
    ]);

    // 4. Event Storming
    final esParts = <String>[];
    for (final doc in feature.eventStorming.documents) {
      esParts
        ..add(doc.meta.boundedContext)
        ..add(doc.meta.domain);
      for (final item in doc.catalog.actors) {
        esParts.add(item.name);
      }
      for (final item in doc.catalog.aggregates) {
        esParts.add(item.name);
      }
      for (final step in doc.flow) {
        esParts
          ..add(step.actor)
          ..add(step.aggregate)
          ..add(step.command.name)
          ..addAll(step.command.payload);
        if (step.policy != null) {
          esParts
            ..add(step.policy!.name)
            ..add(step.policy!.rule);
        }
        if (step.readModel != null) {
          esParts
            ..add(step.readModel!.name)
            ..addAll(step.readModel!.fields);
        }
        for (final event in step.emittedEvents) {
          esParts
            ..add(event.name)
            ..addAll(event.data);
        }
        for (final hotspot in step.hotspots) {
          esParts.add(hotspot.question);
        }
      }
    }
    final eventStormingText = joinParts(esParts);

    // 4b. Analyse d'impact & similitudes
    final impact = feature.impactAnalysis;
    final hasImpact = !impact.isEmpty;
    final impactExactLabels = <String>{};
    var impactText = '';
    if (hasImpact) {
      final impactParts = <String>[impact.summary, ...impact.risks];
      for (final f in impact.findings) {
        impactParts
          ..add(f.targetName)
          ..add(f.targetCode)
          ..addAll(f.matchedTerms)
          ..add(f.rationale)
          ..add(f.proposedChanges);
        final tn = f.targetName.trim().toLowerCase();
        if (tn.isNotEmpty) {
          impactExactLabels.add(tn);
          exactLabels.add(tn);
        }
        final tc = f.targetCode.trim().toLowerCase();
        if (tc.isNotEmpty) {
          impactExactLabels.add(tc);
          exactLabels.add(tc);
        }
        for (final mt in f.matchedTerms) {
          final norm = mt.trim().toLowerCase();
          if (norm.isNotEmpty) {
            impactExactLabels.add(norm);
            exactLabels.add(norm);
          }
        }
      }
      for (final s in impact.similarities) {
        impactParts
          ..add(s.title)
          ..add(s.sourceLabel)
          ..add(s.similarityDescription)
          ..add(s.designRecommendation)
          ..addAll(s.reusableElements)
          ..add(s.tradeoffs);
      }
      impactText = joinParts(impactParts);
    }

    // 5. Objets métiers
    void collectAttrParts(
      List<BusinessAttribute> attrs,
      List<String> parts,
      Set<String> attrExact,
    ) {
      for (final attr in attrs) {
        final normName = attr.name.trim().toLowerCase();
        if (normName.isNotEmpty) {
          attrExact.add(normName);
          exactLabels.add(normName);
        }
        parts
          ..add(attr.name)
          ..add(attr.description)
          ..addAll(attr.enumValues);
        if (attr.children.isNotEmpty) {
          collectAttrParts(attr.children, parts, attrExact);
        }
      }
    }

    final indexedObjects = <_IndexedObject>[];
    for (final obj in feature.businessObjects) {
      final nameLower = obj.name.trim().toLowerCase();
      final techLower = obj.technicalName.trim().toLowerCase();
      if (nameLower.isNotEmpty) exactLabels.add(nameLower);
      if (techLower.isNotEmpty) exactLabels.add(techLower);
      final nameAndTechText = joinParts(<String>[obj.name, obj.technicalName]);
      final attrExact = <String>{};
      final extraParts = <String>[
        obj.description,
        for (final s in obj.lifecycleStates) ...<String>[
          s.name,
          s.label,
          s.description,
        ],
        for (final rel in obj.relations) ...<String>[rel.name, rel.description],
      ];
      collectAttrParts(obj.attributes, extraParts, attrExact);
      final extraText = joinParts(extraParts);
      indexedObjects.add(
        _IndexedObject(
          id: obj.id,
          name: obj.name,
          nameLower: nameLower,
          technicalNameLower: techLower,
          nameAndTechText: nameAndTechText,
          extraText: extraText,
          attrExactLabels: attrExact,
        ),
      );
    }

    // 6. Example Mapping
    final exampleText = joinParts(<String>[
      for (final story in feature.exampleMappings) ...<String>[
        story.title,
        story.description,
        for (final r in story.rules) ...<String>[
          r.title,
          r.description,
          for (final ex in r.examples) ...<String>[
            ex.title,
            ex.given,
            ex.when,
            ex.then,
            ex.notes,
          ],
        ],
        for (final q in story.questions) ...<String>[
          q.question,
          q.impact,
          q.answer,
        ],
      ],
    ]);

    // 7. UX
    final uxText = joinParts(<String>[
      for (final j in feature.uxSpec.journeys) ...<String>[
        j.name,
        j.goal,
        for (final s in j.steps) ...<String>[
          s.title,
          s.actorAction,
          s.systemResponse,
        ],
      ],
      for (final s in feature.uxSpec.screens) ...<String>[
        s.name,
        s.purpose,
        for (final a in s.actions) a.label,
        for (final z in s.zones)
          for (final slot in z.slots) ...<String>[
            slot.title,
            slot.summary,
            ...slot.attributeNames,
          ],
      ],
    ]);

    // 8. QA
    final qaText = joinParts(<String>[
      for (final f in feature.qaSpec.fixtures) ...<String>[
        f.name,
        f.description,
      ],
      for (final f in feature.qaSpec.features) ...<String>[
        f.title,
        f.narrative,
        for (final s in f.scenarios) ...<String>[
          s.title,
          for (final st in s.steps) st.text,
        ],
      ],
      for (final t in feature.qaSpec.tddSuites) ...<String>[
        t.name,
        t.description,
        for (final c in t.cases) ...<String>[
          c.title,
          c.arrange,
          c.act,
          c.assertExpected,
          c.expectedErrorMessage,
        ],
      ],
    ]);

    // 9. Règles de gestion (RG)
    final indexedRules = <_IndexedRule>[];
    for (final rule in feature.businessRules) {
      final ruleTokens = <String>{};
      String joinRuleParts(List<String> parts) {
        if (parts.isEmpty) return '';
        final sb = StringBuffer();
        var first = true;
        for (final p in parts) {
          if (p.trim().isEmpty) continue;
          if (!first) sb.write(_fieldSeparator);
          sb.write(p);
          first = false;
        }
        final joined = sb.toString();
        _collectTokens(joined, ruleTokens);
        return joined;
      }

      final targetAttributesText = joinRuleParts(rule.targetAttributes);
      final title = rule.title.trim().isEmpty ? '' : rule.title;
      _collectTokens(title, ruleTokens);
      final description = rule.description.trim().isEmpty
          ? ''
          : rule.description;
      _collectTokens(description, ruleTokens);
      final clausesText = joinRuleParts(<String>[
        rule.trigger,
        rule.condition,
        rule.effect,
        rule.errorMessage,
      ]);
      final detailsText = joinRuleParts(<String>[
        ...rule.examples,
        rule.detailedSpec,
      ]);
      allTokens.addAll(ruleTokens);

      indexedRules.add(
        _IndexedRule(
          ruleId: rule.id,
          ruleCode: rule.code,
          ruleTitle: rule.title,
          active: rule.active,
          targetObjectIds: rule.targetObjectIds,
          targetAttributesText: targetAttributesText,
          title: title,
          description: description,
          clausesText: clausesText,
          detailsText: detailsText,
          tokensLower: ruleTokens,
        ),
      );
    }

    return _IndexedFeature(
      initiativeId: initiative.id,
      initiativeCode: initiative.code,
      initiativeName: initiative.name,
      featureId: feature.id,
      featureCode: feature.code,
      featureName: feature.name,
      isArchived: isArchived,
      featureText: featureText,
      visionText: visionText,
      cdcText: cdcText,
      eventStormingText: eventStormingText,
      hasImpact: hasImpact,
      impactText: impactText,
      impactExactLabels: impactExactLabels,
      objects: indexedObjects,
      exampleText: exampleText,
      uxText: uxText,
      qaText: qaText,
      rules: indexedRules,
      allTokensLower: allTokens,
      exactLabelsLower: exactLabels,
    );
  }

  final String initiativeId;
  final String initiativeCode;
  final String initiativeName;
  final String featureId;
  final String featureCode;
  final String featureName;
  final bool isArchived;
  final String featureText;
  final String visionText;
  final String cdcText;
  final String eventStormingText;
  final bool hasImpact;
  final String impactText;
  final Set<String> impactExactLabels;
  final List<_IndexedObject> objects;
  final String exampleText;
  final String uxText;
  final String qaText;
  final List<_IndexedRule> rules;
  final Set<String> allTokensLower;
  final Set<String> exactLabelsLower;
}

class _PatternPreFilter {
  const _PatternPreFilter({
    required this.requiredTokens,
    this.pluralizableLastToken,
    this.pluralizableLastTokenWithS,
  });

  final List<String> requiredTokens;
  final String? pluralizableLastToken;
  final String? pluralizableLastTokenWithS;

  bool matchesTokenSet(Set<String> tokensLower) {
    for (final tok in requiredTokens) {
      if (!tokensLower.contains(tok)) return false;
    }
    if (pluralizableLastToken != null) {
      if (!tokensLower.contains(pluralizableLastToken) &&
          !tokensLower.contains(pluralizableLastTokenWithS)) {
        return false;
      }
    }
    return true;
  }
}

class _TermMatcher {
  _TermMatcher._({
    required this.exactLowerLabels,
    required this.patterns,
    required this.preFilters,
    required this.hasUnfilteredPattern,
  });

  factory _TermMatcher.fromCompanyGlossaryTerm(CompanyGlossaryTerm cgTerm) {
    final rawLabels = <String>[
      cgTerm.term,
      if (cgTerm.technicalNameHint.trim().isNotEmpty) cgTerm.technicalNameHint,
      ...cgTerm.synonyms,
      ...cgTerm.forbiddenTerms,
    ];
    return _TermMatcher._fromRawLabels(rawLabels);
  }

  factory _TermMatcher.fromLexiconTerm(
    LexiconTerm lexTerm, {
    String technicalNameHint = '',
  }) {
    final rawLabels = <String>[
      lexTerm.term,
      if (technicalNameHint.trim().isNotEmpty) technicalNameHint,
      ...lexTerm.synonyms,
    ];
    return _TermMatcher._fromRawLabels(rawLabels);
  }

  factory _TermMatcher._fromRawLabels(List<String> rawLabels) {
    final exact = <String>{};
    final patterns = <RegExp>[];
    final preFilters = <_PatternPreFilter>[];
    var hasUnfilteredPattern = false;
    final seenPatterns = <String>{};

    for (final raw in rawLabels) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      exact.add(trimmed.toLowerCase());
      if (trimmed.length < 2) continue;

      final isUpperAcronym =
          trimmed.length <= 3 && trimmed == trimmed.toUpperCase();
      final isSingleWord = !RegExp(r'\s').hasMatch(trimmed);
      final allowPluralS =
          isSingleWord &&
          !isUpperAcronym &&
          trimmed.length >= 4 &&
          !trimmed.toLowerCase().endsWith('s') &&
          !trimmed.toLowerCase().endsWith('x') &&
          !trimmed.toLowerCase().endsWith('z');
      final escaped = RegExp.escape(trimmed);
      final body = allowPluralS ? '${escaped}s?' : escaped;
      final source =
          '(?<![A-Za-zÀ-ÖØ-öø-ÿ0-9_])$body(?![A-Za-zÀ-ÖØ-öø-ÿ0-9_])';
      final key = '$isUpperAcronym:$source';
      if (seenPatterns.add(key)) {
        patterns.add(
          RegExp(
            source,
            caseSensitive: isUpperAcronym,
            unicode: true,
          ),
        );
        final wordTokens = <String>[
          for (final m in _wordTokenRegex.allMatches(trimmed))
            if (m.group(0) != null && m.group(0)!.isNotEmpty)
              m.group(0)!.toLowerCase(),
        ];
        if (wordTokens.isEmpty) {
          hasUnfilteredPattern = true;
        } else if (allowPluralS && _endsWithWordCharRegex.hasMatch(trimmed)) {
          final last = wordTokens.last;
          preFilters.add(
            _PatternPreFilter(
              requiredTokens: wordTokens.length > 1
                  ? wordTokens.sublist(0, wordTokens.length - 1)
                  : const <String>[],
              pluralizableLastToken: last,
              pluralizableLastTokenWithS: '${last}s',
            ),
          );
        } else {
          preFilters.add(_PatternPreFilter(requiredTokens: wordTokens));
        }
      }
    }

    return _TermMatcher._(
      exactLowerLabels: exact,
      patterns: patterns,
      preFilters: preFilters,
      hasUnfilteredPattern: hasUnfilteredPattern,
    );
  }

  final Set<String> exactLowerLabels;
  final List<RegExp> patterns;
  final List<_PatternPreFilter> preFilters;
  final bool hasUnfilteredPattern;

  bool matchesExactLower(String normalizedLower) =>
      normalizedLower.isNotEmpty && exactLowerLabels.contains(normalizedLower);

  bool matchesAnyExactLower(Set<String> candidatesLower) {
    if (candidatesLower.isEmpty || exactLowerLabels.isEmpty) return false;
    for (final label in exactLowerLabels) {
      if (candidatesLower.contains(label)) return true;
    }
    return false;
  }

  bool mightMatchCorpus(
    Set<String> tokensLower,
    Set<String> exactCandidatesLower,
  ) {
    if (matchesAnyExactLower(exactCandidatesLower)) return true;
    if (hasUnfilteredPattern) return true;
    if (tokensLower.isEmpty) return false;
    for (final pf in preFilters) {
      if (pf.matchesTokenSet(tokensLower)) return true;
    }
    return false;
  }

  bool matchesText(String text) {
    if (text.trim().isEmpty) return false;
    for (final pattern in patterns) {
      if (pattern.hasMatch(text)) {
        return true;
      }
    }
    return false;
  }
}

List<String> _dedupePreserveOrder(List<String> items) {
  final seen = <String>{};
  final result = <String>[];
  for (final item in items) {
    final trimmed = item.trim();
    if (trimmed.isEmpty) continue;
    if (seen.add(trimmed.toLowerCase())) {
      result.add(trimmed);
    }
  }
  return result;
}
