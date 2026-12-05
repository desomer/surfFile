/// Analyseur déterministe d'utilisation des lexiques et glossaires à travers
/// les projets, features et règles de gestion (`RG`) du workspace
/// ([LexiconUsageAnalyzer]).
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/company_glossary.dart';
import '../models/event_storming_spec.dart';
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

    final byTermId = <String, LexiconTermUsage>{};
    for (final cgTerm in glossary.terms) {
      final matcher = _TermMatcher.fromCompanyGlossaryTerm(cgTerm);
      final termProjects = <LexiconProjectUsage>[];
      for (final project in dedupedProjects) {
        final projectUsage = _analyzeProjectForCompanyTerm(
          project: project,
          cgTerm: cgTerm,
          glossary: glossary,
          matcher: matcher,
          isActiveProject: project.id == activeProjectId,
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

    final byTermId = <String, LexiconTermUsage>{};
    for (final lexTerm in terms) {
      final cgMatch = companyGlossary?.matchLexiconTerm(lexTerm);
      final matcher = _TermMatcher.fromLexiconTerm(
        lexTerm,
        technicalNameHint: cgMatch?.term.technicalNameHint ?? '',
      );
      final termProjects = <LexiconProjectUsage>[];
      for (final project in dedupedProjects) {
        final isActive = project.id == activeProject.id;
        final projectUsage = _analyzeProjectForLexiconTerm(
          project: project,
          sourceTerm: lexTerm,
          matcher: matcher,
          isActiveProject: isActive,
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

  static LexiconProjectUsage? _analyzeProjectForCompanyTerm({
    required SpecForgeProject project,
    required CompanyGlossaryTerm cgTerm,
    required CompanyGlossary glossary,
    required _TermMatcher matcher,
    required bool isActiveProject,
  }) {
    final matchedLexTerms = <String>[];
    CompanyGlossaryMatchKind? matchKind;

    for (final lexTerm in project.lexicon.terms) {
      final match = glossary.matchLexiconTerm(lexTerm);
      if (match != null && match.term.id == cgTerm.id) {
        matchedLexTerms.add(lexTerm.term);
        matchKind ??= match.kind;
        if (match.kind == CompanyGlossaryMatchKind.exact) {
          matchKind = CompanyGlossaryMatchKind.exact;
        }
      } else if (matcher.matchesExactLabel(lexTerm.term) ||
          lexTerm.synonyms.any(matcher.matchesExactLabel)) {
        matchedLexTerms.add(lexTerm.term);
        matchKind ??= CompanyGlossaryMatchKind.synonym;
      }
    }

    final inProjectLexicon = matchedLexTerms.isNotEmpty;
    final features = _scanProjectFeatures(project, matcher);
    if (!inProjectLexicon && features.isEmpty) {
      return null;
    }

    return LexiconProjectUsage(
      projectId: project.id,
      projectName: project.name,
      isActiveProject: isActiveProject,
      inProjectLexicon: inProjectLexicon,
      lexiconMatchKind: matchKind,
      matchedLexiconTerms: _dedupePreserveOrder(matchedLexTerms),
      features: features,
    );
  }

  static LexiconProjectUsage? _analyzeProjectForLexiconTerm({
    required SpecForgeProject project,
    required LexiconTerm sourceTerm,
    required _TermMatcher matcher,
    required bool isActiveProject,
  }) {
    final matchedLexTerms = <String>[];
    if (isActiveProject) {
      matchedLexTerms.add(sourceTerm.term);
    } else {
      for (final candidate in project.lexicon.terms) {
        if (candidate.id == sourceTerm.id ||
            matcher.matchesExactLabel(candidate.term) ||
            candidate.synonyms.any(matcher.matchesExactLabel)) {
          matchedLexTerms.add(candidate.term);
        }
      }
    }

    final inProjectLexicon = matchedLexTerms.isNotEmpty;
    final features = _scanProjectFeatures(project, matcher);
    if (!inProjectLexicon && features.isEmpty) {
      return null;
    }

    return LexiconProjectUsage(
      projectId: project.id,
      projectName: project.name,
      isActiveProject: isActiveProject,
      inProjectLexicon: inProjectLexicon,
      matchedLexiconTerms: _dedupePreserveOrder(matchedLexTerms),
      features: features,
    );
  }

  static List<LexiconFeatureUsage> _scanProjectFeatures(
    SpecForgeProject project,
    _TermMatcher matcher,
  ) {
    final result = <LexiconFeatureUsage>[];
    for (final init in project.initiatives) {
      for (final feature in init.features) {
        final isArchived =
            init.status == SpecPortfolioStatus.archived ||
            feature.status == SpecPortfolioStatus.archived;
        final usage = _scanFeature(
          initiative: init,
          feature: feature,
          isArchived: isArchived,
          matcher: matcher,
        );
        if (usage != null) {
          result.add(usage);
        }
      }
    }
    return result;
  }

  static LexiconFeatureUsage? _scanFeature({
    required SpecInitiative initiative,
    required SpecFeatureSpec feature,
    required bool isArchived,
    required _TermMatcher matcher,
  }) {
    final artifactSources = <String>[];
    final matchedObjectIds = <String>{};
    final matchedObjectNamesById = <String, String>{};

    // 1. Feature metadata
    if (matcher.matchesText(feature.name) ||
        matcher.matchesText(feature.description)) {
      artifactSources.add('Feature');
    }

    // 2. Cadrage (Vision)
    final vision = feature.vision;
    final visionHit =
        matcher.matchesText(vision.ideaSummary) ||
        matcher.matchesText(vision.problemStatement) ||
        matcher.matchesText(vision.valueProposition) ||
        vision.objectives.any(matcher.matchesText) ||
        vision.constraints.any(matcher.matchesText) ||
        vision.outOfScope.any(matcher.matchesText) ||
        vision.personas.any(
          (p) =>
              matcher.matchesText(p.name) ||
              matcher.matchesText(p.role) ||
              p.goals.any(matcher.matchesText) ||
              p.painPoints.any(matcher.matchesText),
        );
    if (visionHit) {
      artifactSources.add('Cadrage');
    }

    // 3. Cahier d'exigence
    final cdc = feature.cahierDesCharges;
    final cdcHit =
        cdc.modules.any(
          (m) =>
              matcher.matchesText(m.name) || matcher.matchesText(m.description),
        ) ||
        cdc.functionalRequirements.any(
          (r) =>
              matcher.matchesText(r.title) ||
              matcher.matchesText(r.description),
        ) ||
        cdc.nonFunctionalRequirements.any(
          (r) =>
              matcher.matchesText(r.title) ||
              matcher.matchesText(r.description),
        ) ||
        cdc.useCases.any(
          (uc) =>
              matcher.matchesText(uc.title) ||
              matcher.matchesText(uc.actorId) ||
              uc.preconditions.any(matcher.matchesText) ||
              uc.mainFlow.any(matcher.matchesText) ||
              uc.alternativeFlows.any(matcher.matchesText) ||
              uc.postconditions.any(matcher.matchesText),
        );
    if (cdcHit) {
      artifactSources.add('Cahier d’exigence');
    }

    // 4. Event Storming
    if (_matchesEventStorming(feature.eventStorming, matcher)) {
      artifactSources.add('Event Storming');
    }

    // 4b. Analyse d'impact & similitudes
    final impact = feature.impactAnalysis;
    if (!impact.isEmpty) {
      final impactHit =
          matcher.matchesText(impact.summary) ||
          impact.risks.any(matcher.matchesText) ||
          impact.findings.any(
            (f) =>
                matcher.matchesExactLabel(f.targetName) ||
                matcher.matchesText(f.targetName) ||
                matcher.matchesExactLabel(f.targetCode) ||
                matcher.matchesText(f.targetCode) ||
                f.matchedTerms.any(
                  (t) => matcher.matchesExactLabel(t) || matcher.matchesText(t),
                ) ||
                matcher.matchesText(f.rationale) ||
                matcher.matchesText(f.proposedChanges),
          ) ||
          impact.similarities.any(
            (s) =>
                matcher.matchesText(s.title) ||
                matcher.matchesText(s.sourceLabel) ||
                matcher.matchesText(s.similarityDescription) ||
                matcher.matchesText(s.designRecommendation) ||
                s.reusableElements.any(matcher.matchesText) ||
                matcher.matchesText(s.tradeoffs),
          );
      if (impactHit) {
        artifactSources.add('Analyse d’impact');
      }
    }

    // 5. Objets métiers
    var objectsHit = false;
    for (final obj in feature.businessObjects) {
      final directObjHit =
          matcher.matchesExactLabel(obj.name) ||
          matcher.matchesExactLabel(obj.technicalName) ||
          matcher.matchesText(obj.name) ||
          matcher.matchesText(obj.technicalName);
      if (directObjHit) {
        matchedObjectIds.add(obj.id);
        matchedObjectNamesById[obj.id] = obj.name;
      }
      final anyObjHit =
          directObjHit ||
          matcher.matchesText(obj.description) ||
          obj.lifecycleStates.any(
            (s) =>
                matcher.matchesText(s.name) ||
                matcher.matchesText(s.label) ||
                matcher.matchesText(s.description),
          ) ||
          obj.relations.any(
            (rel) =>
                matcher.matchesText(rel.name) ||
                matcher.matchesText(rel.description),
          ) ||
          _matchesAttributes(obj.attributes, matcher);
      if (anyObjHit) {
        objectsHit = true;
      }
    }
    if (objectsHit) {
      artifactSources.add('Objets métiers');
    }

    // 6. Example Mapping
    final exampleHit = feature.exampleMappings.any(
      (story) =>
          matcher.matchesText(story.title) ||
          matcher.matchesText(story.description) ||
          story.rules.any(
            (r) =>
                matcher.matchesText(r.title) ||
                matcher.matchesText(r.description) ||
                r.examples.any(
                  (ex) =>
                      matcher.matchesText(ex.title) ||
                      matcher.matchesText(ex.given) ||
                      matcher.matchesText(ex.when) ||
                      matcher.matchesText(ex.then) ||
                      matcher.matchesText(ex.notes),
                ),
          ) ||
          story.questions.any(
            (q) =>
                matcher.matchesText(q.question) ||
                matcher.matchesText(q.impact) ||
                matcher.matchesText(q.answer),
          ),
    );
    if (exampleHit) {
      artifactSources.add('Example Mapping');
    }

    // 7. UX
    final uxHit =
        feature.uxSpec.journeys.any(
          (j) =>
              matcher.matchesText(j.name) ||
              matcher.matchesText(j.goal) ||
              j.steps.any(
                (s) =>
                    matcher.matchesText(s.title) ||
                    matcher.matchesText(s.actorAction) ||
                    matcher.matchesText(s.systemResponse),
              ),
        ) ||
        feature.uxSpec.screens.any(
          (s) =>
              matcher.matchesText(s.name) ||
              matcher.matchesText(s.purpose) ||
              s.actions.any((a) => matcher.matchesText(a.label)) ||
              s.zones.any(
                (z) => z.slots.any(
                  (slot) =>
                      matcher.matchesText(slot.title) ||
                      matcher.matchesText(slot.summary) ||
                      slot.attributeNames.any(matcher.matchesText),
                ),
              ),
        );
    if (uxHit) {
      artifactSources.add('UX');
    }

    // 8. QA
    final qaHit =
        feature.qaSpec.fixtures.any(
          (f) =>
              matcher.matchesText(f.name) ||
              matcher.matchesText(f.description),
        ) ||
        feature.qaSpec.features.any(
          (f) =>
              matcher.matchesText(f.title) ||
              matcher.matchesText(f.narrative) ||
              f.scenarios.any(
                (s) =>
                    matcher.matchesText(s.title) ||
                    s.steps.any((st) => matcher.matchesText(st.text)),
              ),
        ) ||
        feature.qaSpec.tddSuites.any(
          (t) =>
              matcher.matchesText(t.name) ||
              matcher.matchesText(t.description) ||
              t.cases.any(
                (c) =>
                    matcher.matchesText(c.title) ||
                    matcher.matchesText(c.arrange) ||
                    matcher.matchesText(c.act) ||
                    matcher.matchesText(c.assertExpected) ||
                    matcher.matchesText(c.expectedErrorMessage),
              ),
        );
    if (qaHit) {
      artifactSources.add('QA');
    }

    // 9. Règles de gestion (RG)
    final matchedRules = <LexiconRuleUsage>[];
    for (final rule in feature.businessRules) {
      final sources = <String>[];
      for (final objId in rule.targetObjectIds) {
        if (matchedObjectIds.contains(objId)) {
          final objName = matchedObjectNamesById[objId] ?? objId;
          sources.add('Objet « $objName »');
        }
      }
      if (rule.targetAttributes.any(matcher.matchesText)) {
        sources.add('Attribut cible');
      }
      if (matcher.matchesText(rule.title)) {
        sources.add('Titre');
      }
      if (matcher.matchesText(rule.description)) {
        sources.add('Description');
      }
      if (matcher.matchesText(rule.trigger) ||
          matcher.matchesText(rule.condition) ||
          matcher.matchesText(rule.effect) ||
          matcher.matchesText(rule.errorMessage)) {
        sources.add('Clauses');
      }
      if (rule.examples.any(matcher.matchesText) ||
          matcher.matchesText(rule.detailedSpec)) {
        sources.add('Détails / Exemples');
      }

      if (sources.isNotEmpty) {
        matchedRules.add(
          LexiconRuleUsage(
            ruleId: rule.id,
            ruleCode: rule.code,
            ruleTitle: rule.title,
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
      initiativeId: initiative.id,
      initiativeCode: initiative.code,
      initiativeName: initiative.name,
      featureId: feature.id,
      featureCode: feature.code,
      featureName: feature.name,
      isArchived: isArchived,
      artifactSources: artifactSources,
      rules: matchedRules,
    );
  }

  static bool _matchesAttributes(
    List<BusinessAttribute> attributes,
    _TermMatcher matcher,
  ) {
    for (final attr in attributes) {
      if (matcher.matchesExactLabel(attr.name) ||
          matcher.matchesText(attr.name) ||
          matcher.matchesText(attr.description) ||
          attr.enumValues.any(matcher.matchesText) ||
          _matchesAttributes(attr.children, matcher)) {
        return true;
      }
    }
    return false;
  }

  static bool _matchesEventStorming(
    EventStormingSpec spec,
    _TermMatcher matcher,
  ) {
    for (final doc in spec.documents) {
      if (matcher.matchesText(doc.meta.boundedContext) ||
          matcher.matchesText(doc.meta.domain)) {
        return true;
      }
      for (final item in doc.catalog.actors) {
        if (matcher.matchesText(item.name)) {
          return true;
        }
      }
      for (final item in doc.catalog.aggregates) {
        if (matcher.matchesText(item.name)) {
          return true;
        }
      }
      for (final step in doc.flow) {
        if (_matchesEventStormStep(step, matcher)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _matchesEventStormStep(
    EventStormStep step,
    _TermMatcher matcher,
  ) {
    if (matcher.matchesText(step.actor) ||
        matcher.matchesText(step.aggregate) ||
        matcher.matchesText(step.command.name) ||
        step.command.payload.any(matcher.matchesText) ||
        (step.policy != null &&
            (matcher.matchesText(step.policy!.name) ||
                matcher.matchesText(step.policy!.rule))) ||
        (step.readModel != null &&
            (matcher.matchesText(step.readModel!.name) ||
                step.readModel!.fields.any(matcher.matchesText)))) {
      return true;
    }
    for (final event in step.emittedEvents) {
      if (matcher.matchesText(event.name) ||
          event.data.any(matcher.matchesText)) {
        return true;
      }
    }
    for (final hotspot in step.hotspots) {
      if (matcher.matchesText(hotspot.question)) {
        return true;
      }
    }
    return false;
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

class _TermMatcher {
  _TermMatcher._({
    required this.exactLowerLabels,
    required this.patterns,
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
      }
    }

    return _TermMatcher._(exactLowerLabels: exact, patterns: patterns);
  }

  final Set<String> exactLowerLabels;
  final List<RegExp> patterns;

  bool matchesExactLabel(String candidate) {
    final norm = candidate.trim().toLowerCase();
    if (norm.isEmpty) return false;
    return exactLowerLabels.contains(norm);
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
