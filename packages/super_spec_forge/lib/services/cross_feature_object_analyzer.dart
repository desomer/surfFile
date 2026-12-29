/// Analyseur d'impact et de gouvernance inter-features des objets métiers
/// ([CrossFeatureObjectAnalyzer]) selon la politique `additive_warn_on_validated`.
library;

import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/json_schema_constraints.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';

/// Nature de la divergence structurelle d'un objet métier entre la feature
/// analysée et une feature sœur du portefeuille.
enum CrossFeatureDivergenceKind {
  /// Correspondance structurelle exacte entre les deux features.
  identical('Identique'),

  /// Extension purement additive et 100 % rétrocompatible (ajout d'attributs
  /// optionnels, assouplissement de contraintes, ajout de valeurs d'énumération
  /// ou d'états/transitions de cycle de vie).
  additive('Extension additive'),

  /// La feature sœur possède des attributs ou éléments optionnels supplémentaires
  /// non encore importés dans la feature analysée, sans conflit de type ni de contrainte.
  behindSibling('En retrait (attributs manquants)'),

  /// Divergence cassante (type ou cardinalité incompatible, durcissement d'obligation
  /// ou de contrainte, suppression d'attribut/état d'une feature validée ou référencé
  /// en aval, ou ajout d'attribut obligatoire sans valeur par défaut face à une feature validée).
  breaking('Divergence cassante');

  /// Construit une catégorie de divergence inter-features.
  const CrossFeatureDivergenceKind(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Domaine aval impacté par une divergence d'objet métier dans une feature.
enum CrossFeatureDownstreamArea {
  /// Règle de gestion métier (`RG-xxx`).
  businessRule('RG'),

  /// Écran ou composant du volet UX (`SCR-xxx`).
  ux('UX'),

  /// Jeu d'essai, scénario Gherkin ou suite TDD du volet QA (`FIX-xxx`, `SCN-xxx`, `TDD-xxx`).
  qa('QA');

  /// Construit un domaine aval d'impact.
  const CrossFeatureDownstreamArea(this.label);

  /// Code court affiché dans les badges (`RG`, `UX`, `QA`).
  final String label;
}

/// Impact aval détecté sur un livrable (`RG`, `UX` ou `QA`) suite à la modification
/// incompatible ou à l'absence d'un attribut ou d'un état d'objet métier.
@immutable
class CrossFeatureDownstreamImpact {
  /// Construit un diagnostic immuable d'impact aval inter-features.
  const CrossFeatureDownstreamImpact({
    required this.area,
    required this.featureId,
    required this.featureCode,
    required this.artifactRef,
    required this.artifactTitle,
    required this.attributeOrStateName,
    required this.summary,
  });

  /// Volet aval concerné (`RG`, `UX`, `QA`).
  final CrossFeatureDownstreamArea area;

  /// Identifiant unique de la feature porteuse de l'artefact impacté.
  final String featureId;

  /// Code court de la feature porteuse (ex. `FEAT-01`).
  final String featureCode;

  /// Référence courte de l'artefact impacté (ex. `RG-003`, `SCR-001`, `FIX-001`, `TDD-002`).
  final String artifactRef;

  /// Intitulé lisible de l'artefact impacté.
  final String artifactTitle;

  /// Nom ou chemin de l'attribut ou de l'état à l'origine de l'impact.
  final String attributeOrStateName;

  /// Explication synthétique en français de l'impact détecté.
  final String summary;

  /// Retourne une copie modifiée de cet impact aval.
  CrossFeatureDownstreamImpact copyWith({
    CrossFeatureDownstreamArea? area,
    String? featureId,
    String? featureCode,
    String? artifactRef,
    String? artifactTitle,
    String? attributeOrStateName,
    String? summary,
  }) => CrossFeatureDownstreamImpact(
    area: area ?? this.area,
    featureId: featureId ?? this.featureId,
    featureCode: featureCode ?? this.featureCode,
    artifactRef: artifactRef ?? this.artifactRef,
    artifactTitle: artifactTitle ?? this.artifactTitle,
    attributeOrStateName: attributeOrStateName ?? this.attributeOrStateName,
    summary: summary ?? this.summary,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CrossFeatureDownstreamImpact &&
          other.area == area &&
          other.featureId == featureId &&
          other.featureCode == featureCode &&
          other.artifactRef == artifactRef &&
          other.artifactTitle == artifactTitle &&
          other.attributeOrStateName == attributeOrStateName &&
          other.summary == summary;

  @override
  int get hashCode => Object.hash(
    area,
    featureId,
    featureCode,
    artifactRef,
    artifactTitle,
    attributeOrStateName,
    summary,
  );
}

/// Lien de comparaison et d'impact entre un objet métier de la feature analysée
/// et son homologue canonique dans une feature sœur non archivée.
@immutable
class SiblingFeatureObjectLink {
  /// Construit un lien immuable de comparaison avec une feature sœur.
  SiblingFeatureObjectLink({
    required this.featureId,
    required this.featureCode,
    required this.featureName,
    required this.initiativeCode,
    required this.effectiveStatus,
    required this.siblingObjectId,
    required this.divergence,
    List<String> differenceSummaries = const <String>[],
    List<CrossFeatureDownstreamImpact> downstreamImpacts =
        const <CrossFeatureDownstreamImpact>[],
  }) : differenceSummaries = List<String>.unmodifiable(differenceSummaries),
       downstreamImpacts = List<CrossFeatureDownstreamImpact>.unmodifiable(
         downstreamImpacts,
       );

  /// Identifiant unique de la feature sœur.
  final String featureId;

  /// Code court de la feature sœur (ex. `FEAT-01`).
  final String featureCode;

  /// Nom fonctionnel de la feature sœur.
  final String featureName;

  /// Code court de l'initiative parente de la feature sœur (ex. `INIT-01`).
  final String initiativeCode;

  /// Statut effectif de la feature sœur dans le portefeuille.
  final SpecPortfolioStatus effectiveStatus;

  /// Identifiant du [BusinessObjectSpec] homologue dans la feature sœur.
  final String siblingObjectId;

  /// Nature de la divergence constatée vis-à-vis de la feature sœur.
  final CrossFeatureDivergenceKind divergence;

  /// Lignes synthétiques en français décrivant les écarts détectés.
  final List<String> differenceSummaries;

  /// Impacts aval relevés sur les livrables `RG`, `UX` et `QA` de la feature sœur.
  final List<CrossFeatureDownstreamImpact> downstreamImpacts;

  /// Vrai lorsque la feature sœur est au statut [SpecPortfolioStatus.validated].
  bool get isSiblingValidated =>
      effectiveStatus == SpecPortfolioStatus.validated;

  /// Vrai lorsqu'une alerte de gouvernance doit être remontée (rupture face à une
  /// feature validée ou impact aval sur `RG`/`UX`/`QA`).
  bool get hasValidatedWarning =>
      (isSiblingValidated && divergence == CrossFeatureDivergenceKind.breaking) ||
      downstreamImpacts.isNotEmpty;

  /// Référence courte de la feature sœur (code court s'il est renseigné, sinon son nom).
  String get effectiveFeatureRef =>
      featureCode.trim().isNotEmpty ? featureCode.trim() : featureName.trim();

  /// Libellé complet combinant code court et nom de la feature sœur.
  String get featureDisplayLabel => featureCode.trim().isEmpty
      ? featureName
      : '${featureCode.trim()} · $featureName';

  /// Retourne une copie modifiée de ce lien inter-features.
  SiblingFeatureObjectLink copyWith({
    String? featureId,
    String? featureCode,
    String? featureName,
    String? initiativeCode,
    SpecPortfolioStatus? effectiveStatus,
    String? siblingObjectId,
    CrossFeatureDivergenceKind? divergence,
    List<String>? differenceSummaries,
    List<CrossFeatureDownstreamImpact>? downstreamImpacts,
  }) => SiblingFeatureObjectLink(
    featureId: featureId ?? this.featureId,
    featureCode: featureCode ?? this.featureCode,
    featureName: featureName ?? this.featureName,
    initiativeCode: initiativeCode ?? this.initiativeCode,
    effectiveStatus: effectiveStatus ?? this.effectiveStatus,
    siblingObjectId: siblingObjectId ?? this.siblingObjectId,
    divergence: divergence ?? this.divergence,
    differenceSummaries: differenceSummaries ?? this.differenceSummaries,
    downstreamImpacts: downstreamImpacts ?? this.downstreamImpacts,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SiblingFeatureObjectLink &&
          other.featureId == featureId &&
          other.featureCode == featureCode &&
          other.featureName == featureName &&
          other.initiativeCode == initiativeCode &&
          other.effectiveStatus == effectiveStatus &&
          other.siblingObjectId == siblingObjectId &&
          other.divergence == divergence &&
          listEquals(other.differenceSummaries, differenceSummaries) &&
          listEquals(other.downstreamImpacts, downstreamImpacts);

  @override
  int get hashCode => Object.hash(
    featureId,
    featureCode,
    featureName,
    initiativeCode,
    effectiveStatus,
    siblingObjectId,
    divergence,
    Object.hashAll(differenceSummaries),
    Object.hashAll(downstreamImpacts),
  );
}

/// Rapport de partage et d'impact inter-features pour un [BusinessObjectSpec] donné.
@immutable
class ObjectCrossFeatureReport {
  /// Construit un rapport immuable inter-features pour un objet métier.
  ObjectCrossFeatureReport({
    required this.objectId,
    required this.objectName,
    required this.technicalName,
    List<SiblingFeatureObjectLink> siblingLinks =
        const <SiblingFeatureObjectLink>[],
    List<CrossFeatureDownstreamImpact> selfValidatedImpacts =
        const <CrossFeatureDownstreamImpact>[],
  }) : siblingLinks = List<SiblingFeatureObjectLink>.unmodifiable(siblingLinks),
       selfValidatedImpacts = List<CrossFeatureDownstreamImpact>.unmodifiable(
         selfValidatedImpacts,
       );

  /// Identifiant unique de l'objet métier dans la feature analysée.
  final String objectId;

  /// Nom métier lisible de l'objet.
  final String objectName;

  /// Nom technique `PascalCase` de l'objet.
  final String technicalName;

  /// Liens vers les features sœurs non archivées partageant cet objet canonique.
  final List<SiblingFeatureObjectLink> siblingLinks;

  /// Impacts locaux détectés sur la feature analysée elle-même (lorsqu'elle est
  /// validée, possède une baseline de synchronisation ou des références locales cassées).
  final List<CrossFeatureDownstreamImpact> selfValidatedImpacts;

  /// Vrai si cet objet métier existe également dans au moins une autre feature active.
  bool get isSharedAcrossFeatures => siblingLinks.isNotEmpty;

  /// Vrai si au moins une feature sœur partageant cet objet est au statut `Validée`.
  bool get sharedWithValidatedFeature =>
      siblingLinks.any((l) => l.isSiblingValidated);

  /// Vrai si l'objet présente une divergence cassante vis-à-vis d'une feature validée
  /// ou impacte des livrables `RG`/`UX`/`QA` d'une feature sœur.
  bool get hasBreakingValidatedWarning =>
      siblingLinks.any((l) => l.hasValidatedWarning);

  /// Nombre total d'impacts aval `RG`/`UX`/`QA` cumulés sur les features sœurs.
  int get totalDownstreamImpactCount =>
      siblingLinks.fold<int>(0, (s, l) => s + l.downstreamImpacts.length);

  /// Résumé compact des codes (ou noms) des features sœurs partageant cet objet (ex. `'FEAT-01, FEAT-03'`).
  String get sharedFeaturesSummary {
    if (siblingLinks.isEmpty) return '';
    final refs = <String>[];
    final seen = <String>{};
    for (final link in siblingLinks) {
      final ref = link.effectiveFeatureRef;
      if (ref.isNotEmpty && seen.add(ref)) {
        refs.add(ref);
      }
    }
    return refs.join(', ');
  }

  /// Retourne une copie modifiée de ce rapport d'objet.
  ObjectCrossFeatureReport copyWith({
    String? objectId,
    String? objectName,
    String? technicalName,
    List<SiblingFeatureObjectLink>? siblingLinks,
    List<CrossFeatureDownstreamImpact>? selfValidatedImpacts,
  }) => ObjectCrossFeatureReport(
    objectId: objectId ?? this.objectId,
    objectName: objectName ?? this.objectName,
    technicalName: technicalName ?? this.technicalName,
    siblingLinks: siblingLinks ?? this.siblingLinks,
    selfValidatedImpacts: selfValidatedImpacts ?? this.selfValidatedImpacts,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ObjectCrossFeatureReport &&
          other.objectId == objectId &&
          other.objectName == objectName &&
          other.technicalName == technicalName &&
          listEquals(other.siblingLinks, siblingLinks) &&
          listEquals(other.selfValidatedImpacts, selfValidatedImpacts);

  @override
  int get hashCode => Object.hash(
    objectId,
    objectName,
    technicalName,
    Object.hashAll(siblingLinks),
    Object.hashAll(selfValidatedImpacts),
  );
}

/// Rapport consolidé de partage et de gouvernance inter-features à l'échelle d'une [SpecFeatureSpec].
@immutable
class FeatureCrossObjectReport {
  /// Construit un rapport immuable inter-features pour une feature donnée.
  FeatureCrossObjectReport({
    required this.featureId,
    Map<String, ObjectCrossFeatureReport> byObjectId =
        const <String, ObjectCrossFeatureReport>{},
  }) : byObjectId = Map<String, ObjectCrossFeatureReport>.unmodifiable(
         byObjectId,
       );

  /// Identifiant de la feature analysée.
  final String featureId;

  /// Rapports individuels par identifiant d'objet métier (`objectId -> report`).
  final Map<String, ObjectCrossFeatureReport> byObjectId;

  /// Nombre d'objets métiers de cette feature partagés avec au moins une feature sœur non archivée.
  int get sharedObjectCount =>
      byObjectId.values.where((r) => r.isSharedAcrossFeatures).length;

  /// Nombre d'objets métiers propres exclusivement à cette feature.
  int get localOnlyObjectCount =>
      byObjectId.values.where((r) => !r.isSharedAcrossFeatures).length;

  /// Liste des objets métiers présentant une alerte de divergence cassante ou d'impact aval.
  List<ObjectCrossFeatureReport> get warnings =>
      List<ObjectCrossFeatureReport>.unmodifiable([
        for (final report in byObjectId.values)
          if (report.hasBreakingValidatedWarning) report,
      ]);

  /// Nombre d'objets métiers de cette feature présentant une alerte inter-features.
  int get warningObjectCount =>
      byObjectId.values.where((r) => r.hasBreakingValidatedWarning).length;

  /// Recherche le rapport inter-features associé à [objectId], ou `null` si absent.
  ObjectCrossFeatureReport? reportFor(String objectId) => byObjectId[objectId];

  /// Retourne une copie modifiée de ce rapport de feature.
  FeatureCrossObjectReport copyWith({
    String? featureId,
    Map<String, ObjectCrossFeatureReport>? byObjectId,
  }) => FeatureCrossObjectReport(
    featureId: featureId ?? this.featureId,
    byObjectId: byObjectId ?? this.byObjectId,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FeatureCrossObjectReport &&
          other.featureId == featureId &&
          mapEquals(other.byObjectId, byObjectId);

  @override
  int get hashCode => Object.hash(
    featureId,
    Object.hashAllUnordered([
      for (final e in byObjectId.entries) Object.hash(e.key, e.value),
    ]),
  );
}

/// Synthèse globale du partage d'objets métiers et des alertes inter-features
/// sur l'ensemble du portefeuille d'un [SpecForgeProject].
@immutable
class PortfolioCrossObjectSummary {
  /// Construit une synthèse portefeuille immuable.
  PortfolioCrossObjectSummary({
    Map<String, FeatureCrossObjectReport> byFeatureId =
        const <String, FeatureCrossObjectReport>{},
    required this.uniqueCanonicalObjectCount,
    required this.sharedCanonicalObjectCount,
    required this.featuresWithWarningsCount,
  }) : byFeatureId = Map<String, FeatureCrossObjectReport>.unmodifiable(
         byFeatureId,
       );

  /// Rapports détaillés indexés par identifiant de feature (`featureId -> report`).
  final Map<String, FeatureCrossObjectReport> byFeatureId;

  /// Nombre total d'objets métiers canoniques distincts à travers les features non archivées.
  final int uniqueCanonicalObjectCount;

  /// Nombre d'objets métiers canoniques partagés par au moins 2 features non archivées.
  final int sharedCanonicalObjectCount;

  /// Nombre de features non archivées comportant au moins une alerte inter-features.
  final int featuresWithWarningsCount;

  /// Recherche le rapport inter-features d'une feature donnée, ou `null` si absente.
  FeatureCrossObjectReport? reportForFeature(String featureId) =>
      byFeatureId[featureId];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PortfolioCrossObjectSummary &&
          mapEquals(other.byFeatureId, byFeatureId) &&
          other.uniqueCanonicalObjectCount == uniqueCanonicalObjectCount &&
          other.sharedCanonicalObjectCount == sharedCanonicalObjectCount &&
          other.featuresWithWarningsCount == featuresWithWarningsCount;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered([
      for (final e in byFeatureId.entries) Object.hash(e.key, e.value),
    ]),
    uniqueCanonicalObjectCount,
    sharedCanonicalObjectCount,
    featuresWithWarningsCount,
  );
}

/// Moteur pur et déterministe d'analyse de gouvernance et d'impact inter-features
/// des objets métiers selon la politique `additive_warn_on_validated`.
abstract final class CrossFeatureObjectAnalyzer {
  /// Seuil minimal de features au-delà duquel [analyzePortfolioAsync] déporte
  /// l'analyse complète dans un [Isolate] dédié.
  static const int isolateFeatureThreshold = 4;

  static List<SpecInitiative>? _cachedPortfolioInitiatives;
  static PortfolioCrossObjectSummary? _cachedPortfolioSummary;

  static bool _sameInitiativeRefs(
    List<SpecInitiative>? a,
    List<SpecInitiative> b,
  ) {
    if (a == null) return false;
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  /// Retourne la synthèse portefeuille déjà en cache si les références
  /// d'initiatives de [project] sont inchangées, sinon `null`.
  static PortfolioCrossObjectSummary? cachedPortfolioFor(
    SpecForgeProject project,
  ) => _sameInitiativeRefs(_cachedPortfolioInitiatives, project.initiatives)
      ? _cachedPortfolioSummary
      : null;

  /// Vide explicitement le cache portefeuille en mémoire (utile pour les tests).
  @visibleForTesting
  static void clearPortfolioCache() {
    _cachedPortfolioInitiatives = null;
    _cachedPortfolioSummary = null;
  }

  /// Analyse le partage, les divergences (`identical`, `additive`, `behindSibling`,
  /// `breaking`) et les impacts aval (`RG`, `UX`, `QA`) des objets métiers de
  /// [featureId] (ou de `project.activeFeatureId` par défaut) vis-à-vis des
  /// features sœurs non archivées du [project].
  ///
  /// Retourne immédiatement un rapport sans liens partagés lorsque le projet ne
  /// comporte qu'une seule feature (`project.allFeatures.length <= 1`) ou que la
  /// feature ciblée est archivée.
  static FeatureCrossObjectReport analyzeFeature(
    SpecForgeProject project, {
    String? featureId,
  }) {
    final trimmedId = featureId?.trim();
    final targetId = (trimmedId == null || trimmedId.isEmpty)
        ? project.activeFeatureId
        : trimmedId;
    final cachedPortfolio = cachedPortfolioFor(project);
    if (cachedPortfolio != null) {
      final cachedReport = cachedPortfolio.byFeatureId[targetId];
      if (cachedReport != null) return cachedReport;
      if (project.featureById(targetId) == null) {
        return FeatureCrossObjectReport(featureId: trimmedId ?? '');
      }
    }

    final targetFeature = (trimmedId == null || trimmedId.isEmpty)
        ? project.activeFeature
        : project.featureById(trimmedId);

    if (targetFeature == null) {
      return FeatureCrossObjectReport(featureId: trimmedId ?? '');
    }

    if (project.totalFeatureCount <= 1 || _isArchived(targetFeature)) {
      return _buildIsolatedReport(targetFeature);
    }

    final index = _PortfolioAnalysisIndex(project.initiatives);
    return _analyzeFeatureWithIndex(
      index: index,
      targetFeature: targetFeature,
    );
  }

  static FeatureCrossObjectReport _analyzeFeatureWithIndex({
    required _PortfolioAnalysisIndex index,
    required SpecFeatureSpec targetFeature,
  }) {
    if (index.totalFeatureCount <= 1 || _isArchived(targetFeature)) {
      return _buildIsolatedReport(targetFeature);
    }

    final nonArchivedEntries = index.nonArchivedEntries;
    if (nonArchivedEntries.length <= 1) {
      return _buildIsolatedReport(targetFeature);
    }

    final activeObjIndex = index.objectIndexFor(targetFeature);
    final byObjectId = <String, ObjectCrossFeatureReport>{};
    for (final activeObj in targetFeature.businessObjects) {
      final links = <SiblingFeatureObjectLink>[];
      for (final entry in nonArchivedEntries) {
        final siblingFeat = entry.feature;
        if (siblingFeat.id == targetFeature.id) continue;
        final siblingObjIndex = index.objectIndexFor(siblingFeat);
        final siblingObj = _findMatchingSiblingObject(
          activeFeature: targetFeature,
          activeObj: activeObj,
          siblingFeature: siblingFeat,
          siblingIndex: siblingObjIndex,
        );
        if (siblingObj == null) continue;

        links.add(
          _buildSiblingLink(
            activeFeature: targetFeature,
            activeObj: activeObj,
            siblingInitiative: entry.initiative,
            siblingFeature: siblingFeat,
            siblingObj: siblingObj,
            activeIndex: activeObjIndex,
            siblingIndex: siblingObjIndex,
            portfolioIndex: index,
          ),
        );
      }

      final selfImpacts = _computeSelfValidatedImpacts(
        feature: targetFeature,
        activeObj: activeObj,
        featureObjIndex: activeObjIndex,
        portfolioIndex: index,
      );

      byObjectId[activeObj.id] = ObjectCrossFeatureReport(
        objectId: activeObj.id,
        objectName: activeObj.name,
        technicalName: activeObj.technicalName,
        siblingLinks: links,
        selfValidatedImpacts: selfImpacts,
      );
    }

    return FeatureCrossObjectReport(
      featureId: targetFeature.id,
      byObjectId: byObjectId,
    );
  }

  /// Évalue directement les divergences cassantes résiduelles entre [targetObj]
  /// (dans [targetFeature]) et [sourceObj] (dans [sourceFeature]).
  static List<String> breakingDivergenceSummaries({
    required SpecFeatureSpec sourceFeature,
    required BusinessObjectSpec sourceObj,
    required SpecFeatureSpec targetFeature,
    required BusinessObjectSpec targetObj,
    BusinessObjectSpec? syncBaselineObject,
  }) {
    final isSourceValidated =
        sourceFeature.effectiveStatus == SpecPortfolioStatus.validated;
    final isTargetValidated =
        targetFeature.effectiveStatus == SpecPortfolioStatus.validated;
    final acc = _ComparisonAccumulator(
      activeFeature: targetFeature,
      activeObj: targetObj,
      siblingFeature: sourceFeature,
      siblingObj: sourceObj,
      isSiblingValidated: isSourceValidated,
      treatUnimportedSiblingExtensionsAsBreaking:
          isSourceValidated && !isTargetValidated,
      syncBaselineObject: syncBaselineObject,
      activeIndex: _FeatureObjectIndex.fromFeature(targetFeature),
      siblingIndex: _FeatureObjectIndex.fromFeature(sourceFeature),
    );
    acc.compareObjects();
    final downstreamImpacts = _collectDownstreamImpacts(
      targetFeature: sourceFeature,
      targetObj: sourceObj,
      impactCandidates: acc.impactCandidates,
    );
    final result = <String>[...acc.breakingSummaries];
    if (!acc.hasBreaking &&
        isSourceValidated &&
        !isTargetValidated &&
        downstreamImpacts.isNotEmpty) {
      for (final impact in downstreamImpacts) {
        result.add(impact.summary);
      }
    }
    return List<String>.unmodifiable(result);
  }

  /// Construit la synthèse portefeuille complète sur `project.allFeatures` en
  /// ignorant les features archivées pour le décompte canonique et les alertes.
  ///
  /// Résultat mémoïsé tant que les références de `project.initiatives` ne changent pas.
  static PortfolioCrossObjectSummary analyzePortfolio(
    SpecForgeProject project,
  ) {
    final cached = cachedPortfolioFor(project);
    if (cached != null) return cached;

    final initiatives = project.initiatives;
    final summary = _computePortfolio(initiatives);
    _cachedPortfolioInitiatives = initiatives;
    _cachedPortfolioSummary = summary;
    return summary;
  }

  /// Version asynchrone de [analyzePortfolio] qui déporte le calcul dans un
  /// [Isolate] dédié dès que le projet atteint [isolateFeatureThreshold] features
  /// (hors plateforme Web) et met en cache le résultat sur les références
  /// d'initiatives.
  static Future<PortfolioCrossObjectSummary> analyzePortfolioAsync(
    SpecForgeProject project,
  ) async {
    final cached = cachedPortfolioFor(project);
    if (cached != null) return cached;

    final featureCount = project.totalFeatureCount;
    if (kIsWeb || featureCount <= 1 || featureCount < isolateFeatureThreshold) {
      return analyzePortfolio(project);
    }

    final initiatives = project.initiatives;
    final summary = await Isolate.run(() => _computePortfolio(initiatives));
    _cachedPortfolioInitiatives = initiatives;
    _cachedPortfolioSummary = summary;
    return summary;
  }

  static PortfolioCrossObjectSummary _computePortfolio(
    List<SpecInitiative> initiatives,
  ) {
    final index = _PortfolioAnalysisIndex(initiatives);
    final byFeatureId = <String, FeatureCrossObjectReport>{};
    final nonArchivedFeatures = <SpecFeatureSpec>[];

    for (final init in initiatives) {
      for (final feature in init.features) {
        final report = _analyzeFeatureWithIndex(
          index: index,
          targetFeature: feature,
        );
        byFeatureId[feature.id] = report;
        if (!_isArchived(feature)) {
          nonArchivedFeatures.add(feature);
        }
      }
    }

    final nodes = <({SpecFeatureSpec feature, BusinessObjectSpec object})>[
      for (final feat in nonArchivedFeatures)
        for (final obj in feat.businessObjects) (feature: feat, object: obj),
    ];

    if (nodes.isEmpty) {
      final warnFeatures = nonArchivedFeatures
          .where((f) => (byFeatureId[f.id]?.warningObjectCount ?? 0) > 0)
          .length;
      return PortfolioCrossObjectSummary(
        byFeatureId: byFeatureId,
        uniqueCanonicalObjectCount: 0,
        sharedCanonicalObjectCount: 0,
        featuresWithWarningsCount: warnFeatures,
      );
    }

    final parents = List<int>.generate(nodes.length, (i) => i);
    int findRoot(int x) {
      var r = x;
      while (parents[r] != r) {
        r = parents[r];
      }
      var curr = x;
      while (parents[curr] != r) {
        final next = parents[curr];
        parents[curr] = r;
        curr = next;
      }
      return r;
    }

    void unionNodes(int a, int b) {
      final ra = findRoot(a);
      final rb = findRoot(b);
      if (ra != rb) {
        parents[rb] = ra;
      }
    }

    void registerBucket(
      Map<String, _UnionKeyBucket> buckets,
      String key,
      int nodeIdx,
      String featId,
    ) {
      final bucket = buckets[key];
      if (bucket == null) {
        buckets[key] = _UnionKeyBucket(firstIdx: nodeIdx, firstFeatId: featId);
      } else if (bucket.secondIdx != null) {
        unionNodes(nodeIdx, bucket.firstIdx);
      } else if (bucket.firstFeatId == featId) {
        (bucket.sameFeatIndices ??= <int>[]).add(nodeIdx);
      } else {
        bucket.secondIdx = nodeIdx;
        unionNodes(nodeIdx, bucket.firstIdx);
        if (bucket.sameFeatIndices case final deferred?) {
          for (final prevIdx in deferred) {
            unionNodes(nodeIdx, prevIdx);
          }
          bucket.sameFeatIndices = null;
        }
      }
    }

    final idBuckets = <String, _UnionKeyBucket>{};
    final techBuckets = <String, _UnionKeyBucket>{};
    final nameBuckets = <String, _UnionKeyBucket>{};
    final nodeIndicesByFeatureAndId = <String, Map<String, List<int>>>{};

    for (var i = 0; i < nodes.length; i++) {
      final featId = nodes[i].feature.id;
      final obj = nodes[i].object;
      final idLower = obj.id.trim().toLowerCase();
      final techLower = obj.technicalName.trim().toLowerCase();
      final nameLower = obj.name.trim().toLowerCase();

      registerBucket(idBuckets, idLower, i, featId);
      registerBucket(techBuckets, techLower, i, featId);
      registerBucket(nameBuckets, nameLower, i, featId);

      final byId = nodeIndicesByFeatureAndId[featId] ??= <String, List<int>>{};
      (byId[idLower] ??= <int>[]).add(i);
    }

    for (var i = 0; i < nodes.length; i++) {
      final feat = nodes[i].feature;
      final base = feat.syncBaselineFor(nodes[i].object.id);
      if (base == null || base.sourceFeatureId == feat.id) continue;
      final sourceIdLower = base.sourceEntryId.trim().toLowerCase();
      final matches =
          nodeIndicesByFeatureAndId[base.sourceFeatureId]?[sourceIdLower];
      if (matches == null) continue;
      for (final targetIdx in matches) {
        unionNodes(i, targetIdx);
      }
    }

    final featureIdsByRoot = <int, Set<String>>{};
    for (var i = 0; i < nodes.length; i++) {
      final root = findRoot(i);
      (featureIdsByRoot[root] ??= <String>{}).add(nodes[i].feature.id);
    }

    final uniqueCount = featureIdsByRoot.length;
    final sharedCount = featureIdsByRoot.values
        .where((fIds) => fIds.length >= 2)
        .length;
    final featuresWithWarnings = nonArchivedFeatures
        .where((f) => (byFeatureId[f.id]?.warningObjectCount ?? 0) > 0)
        .length;

    return PortfolioCrossObjectSummary(
      byFeatureId: byFeatureId,
      uniqueCanonicalObjectCount: uniqueCount,
      sharedCanonicalObjectCount: sharedCount,
      featuresWithWarningsCount: featuresWithWarnings,
    );
  }

  static bool _isArchived(SpecFeatureSpec feature) =>
      feature.effectiveStatus == SpecPortfolioStatus.archived;

  static FeatureCrossObjectReport _buildIsolatedReport(
    SpecFeatureSpec feature,
  ) => FeatureCrossObjectReport(
    featureId: feature.id,
    byObjectId: <String, ObjectCrossFeatureReport>{
      for (final obj in feature.businessObjects)
        obj.id: ObjectCrossFeatureReport(
          objectId: obj.id,
          objectName: obj.name,
          technicalName: obj.technicalName,
        ),
    },
  );

  static BusinessObjectSpec? _findMatchingSiblingObject({
    required SpecFeatureSpec activeFeature,
    required BusinessObjectSpec activeObj,
    required SpecFeatureSpec siblingFeature,
    _FeatureObjectIndex? siblingIndex,
  }) {
    if (siblingFeature.businessObjects.isEmpty) return null;
    final idx = siblingIndex ?? _FeatureObjectIndex.fromFeature(siblingFeature);

    // 1. Lien explicite de baseline de synchronisation inter-features.
    final activeBase = activeFeature.syncBaselineFor(activeObj.id);
    if (activeBase != null &&
        activeBase.sourceFeatureId == siblingFeature.id &&
        activeBase.sourceEntryId.trim().isNotEmpty) {
      final found = idx.byIdLower[activeBase.sourceEntryId.trim().toLowerCase()];
      if (found != null) return found;
    }
    final activeIdLower = activeObj.id.trim().toLowerCase();
    final reverseFound = idx.bySyncSource[activeFeature.id]?[activeIdLower];
    if (reverseFound != null) return reverseFound;

    // 2. Identifiant technique exact (insensible à la casse).
    final byId = idx.byIdLower[activeIdLower];
    if (byId != null) return byId;

    // 3. Nom technique PascalCase exact (insensible à la casse).
    final byTech = idx.byTechLower[activeObj.technicalName.trim().toLowerCase()];
    if (byTech != null) return byTech;

    // 4. Nom métier lisible exact (insensible à la casse).
    return idx.byNameLower[activeObj.name.trim().toLowerCase()];
  }

  static SiblingFeatureObjectLink _buildSiblingLink({
    required SpecFeatureSpec activeFeature,
    required BusinessObjectSpec activeObj,
    required SpecInitiative siblingInitiative,
    required SpecFeatureSpec siblingFeature,
    required BusinessObjectSpec siblingObj,
    required _FeatureObjectIndex activeIndex,
    required _FeatureObjectIndex siblingIndex,
    required _PortfolioAnalysisIndex portfolioIndex,
  }) {
    final isSiblingValidated =
        siblingFeature.effectiveStatus == SpecPortfolioStatus.validated;
    final isActiveValidated =
        activeFeature.effectiveStatus == SpecPortfolioStatus.validated;
    final syncBaseObj = activeFeature.syncBaselineFor(activeObj.id)?.baseObject;
    final siblingSyncBase = siblingFeature.syncBaselineFor(siblingObj.id);
    final siblingSyncedFromActiveObj =
        (siblingSyncBase != null &&
            siblingSyncBase.sourceFeatureId == activeFeature.id)
        ? siblingSyncBase.baseObject
        : null;

    final acc = _ComparisonAccumulator(
      activeFeature: activeFeature,
      activeObj: activeObj,
      siblingFeature: siblingFeature,
      siblingObj: siblingObj,
      isSiblingValidated: isSiblingValidated,
      treatUnimportedSiblingExtensionsAsBreaking:
          isSiblingValidated && !isActiveValidated,
      syncBaselineObject: syncBaseObj,
      siblingSyncedFromActiveObject: siblingSyncedFromActiveObj,
      activeIndex: activeIndex,
      siblingIndex: siblingIndex,
    );
    acc.compareObjects();

    // Évaluation des impacts aval RG / UX / QA dans la feature sœur.
    final downstreamImpacts = _collectDownstreamImpacts(
      targetFeature: siblingFeature,
      targetObj: siblingObj,
      impactCandidates: acc.impactCandidates,
      downstreamIndex: acc.impactCandidates.isEmpty
          ? null
          : portfolioIndex.downstreamIndexFor(siblingFeature),
    );

    // Si la feature sœur est validée (face à une feature en cours ou suite à une
    // suppression explicite) et qu'une omission impacte RG/UX/QA, elle est cassante.
    final impactedNamesLower = <String>{
      for (final imp in downstreamImpacts)
        imp.attributeOrStateName.trim().toLowerCase(),
    };
    var hasBreaking = acc.hasBreaking;
    if (!hasBreaking &&
        isSiblingValidated &&
        !isActiveValidated &&
        impactedNamesLower.isNotEmpty) {
      hasBreaking = true;
    }

    final CrossFeatureDivergenceKind divergence;
    if (hasBreaking) {
      divergence = CrossFeatureDivergenceKind.breaking;
    } else if (acc.hasMissingOptionalFromSibling) {
      divergence = CrossFeatureDivergenceKind.behindSibling;
    } else if (acc.hasAdditive) {
      divergence = CrossFeatureDivergenceKind.additive;
    } else {
      divergence = CrossFeatureDivergenceKind.identical;
    }

    final summaries = <String>[
      ...acc.breakingSummaries,
      if (acc.addedOptionalAttrs.isNotEmpty)
        _formatCountSummary(
          count: acc.addedOptionalAttrs.length,
          singular: 'attribut(s) additif(s)',
          names: acc.addedOptionalAttrs,
          prefix: '+',
        ),
      ...acc.additiveDetailSummaries,
      ...acc.missingOptionalSummaries,
    ];

    return SiblingFeatureObjectLink(
      featureId: siblingFeature.id,
      featureCode: siblingFeature.code,
      featureName: siblingFeature.name,
      initiativeCode: siblingInitiative.code,
      effectiveStatus: siblingFeature.effectiveStatus,
      siblingObjectId: siblingObj.id,
      divergence: divergence,
      differenceSummaries: summaries,
      downstreamImpacts: downstreamImpacts,
    );
  }

  static List<CrossFeatureDownstreamImpact> _computeSelfValidatedImpacts({
    required SpecFeatureSpec feature,
    required BusinessObjectSpec activeObj,
    required _FeatureObjectIndex featureObjIndex,
    required _PortfolioAnalysisIndex portfolioIndex,
  }) {
    final candidates = <_ImpactCandidate>[];
    final seenNamesLower = <String>{};

    final baseline = feature.syncBaselineFor(activeObj.id);
    if (baseline != null) {
      final isValidated =
          feature.effectiveStatus == SpecPortfolioStatus.validated;
      final acc = _ComparisonAccumulator(
        activeFeature: feature,
        activeObj: activeObj,
        siblingFeature: feature,
        siblingObj: baseline.baseObject,
        isSiblingValidated: isValidated,
        treatUnimportedSiblingExtensionsAsBreaking: isValidated,
        syncBaselineObject: baseline.baseObject,
        activeIndex: featureObjIndex,
        siblingIndex: featureObjIndex,
      );
      acc.compareObjects();
      for (final c in acc.impactCandidates) {
        if (seenNamesLower.add(c.nameLower)) {
          candidates.add(c);
        }
      }
    }

    // Détection directe d'attributs explicitement référencés en local (RG / UX)
    // mais absents de activeObj.
    for (final rule in feature.businessRules) {
      if (!rule.active || !_ruleTargetsObject(rule, activeObj)) continue;
      for (final rawAttr in rule.targetAttributes) {
        final cleaned = _stripObjectPrefix(activeObj, rawAttr);
        if (cleaned.isEmpty) continue;
        if (!_objectHasAttributeOrRelation(activeObj, cleaned) &&
            seenNamesLower.add(cleaned.toLowerCase())) {
          candidates.add(
            _ImpactCandidate(
              name: cleaned,
              kind: _CandidateKind.attribute,
              reason: _ImpactReason.missing,
            ),
          );
        }
      }
    }

    for (final screen in feature.uxSpec.screens) {
      final screenTargetsObj =
          screen.primaryObjectId.trim().isNotEmpty &&
          _matchesObject(activeObj, screen.primaryObjectId);
      for (final zone in screen.zones) {
        for (final slot in zone.slots) {
          final slotObjId = slot.businessObjectId.trim();
          final targetsObj = slotObjId.isNotEmpty
              ? _matchesObject(activeObj, slotObjId)
              : screenTargetsObj;
          if (!targetsObj) continue;
          for (final rawAttr in slot.attributeNames) {
            final cleaned = _stripObjectPrefix(activeObj, rawAttr);
            if (cleaned.isEmpty) continue;
            if (!_objectHasAttributeOrRelation(activeObj, cleaned) &&
                seenNamesLower.add(cleaned.toLowerCase())) {
              candidates.add(
                _ImpactCandidate(
                  name: cleaned,
                  kind: _CandidateKind.attribute,
                  reason: _ImpactReason.missing,
                ),
              );
            }
          }
        }
      }
    }

    if (candidates.isEmpty) {
      return const <CrossFeatureDownstreamImpact>[];
    }
    return _collectDownstreamImpacts(
      targetFeature: feature,
      targetObj: activeObj,
      impactCandidates: candidates,
      downstreamIndex: portfolioIndex.downstreamIndexFor(feature),
    );
  }

  static String _stripObjectPrefix(BusinessObjectSpec obj, String rawAttr) {
    var cleaned = rawAttr.trim().replaceAll('[?]', '').replaceAll('[]', '');
    if (cleaned.isEmpty) return '';
    final dot = cleaned.indexOf('.');
    if (dot > 0) {
      final prefix = cleaned.substring(0, dot).trim();
      if (_matchesObject(obj, prefix)) {
        cleaned = cleaned.substring(dot + 1).trim();
      }
    }
    return cleaned;
  }

  static bool _objectHasAttributeOrRelation(
    BusinessObjectSpec obj,
    String cleanedPath,
  ) {
    final segments = cleanedPath
        .split('.')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (segments.isEmpty) return false;
    if (segments.length == 1 &&
        obj.relations.any(
          (r) => r.name.toLowerCase() == segments.first.toLowerCase(),
        )) {
      return true;
    }
    List<BusinessAttribute> level = obj.attributes;
    for (var i = 0; i < segments.length; i++) {
      final segLower = segments[i].toLowerCase();
      BusinessAttribute? found;
      for (final a in level) {
        if (a.name.toLowerCase() == segLower ||
            a.id.toLowerCase() == segLower) {
          found = a;
          break;
        }
      }
      if (found == null) return false;
      if (i < segments.length - 1) {
        level = found.children;
      }
    }
    return true;
  }

  static String _formatCountSummary({
    required int count,
    required String singular,
    required List<String> names,
    required String prefix,
  }) {
    final preview = names.length <= 3
        ? names.map((n) => "'$n'").join(', ')
        : "${names.take(3).map((n) => "'$n'").join(', ')}, …";
    return '$prefix$count $singular ($preview)';
  }

  // ---------------------------------------------------------------------------
  // Détection des impacts aval RG / UX / QA dans une feature
  // ---------------------------------------------------------------------------

  static List<CrossFeatureDownstreamImpact> _collectDownstreamImpacts({
    required SpecFeatureSpec targetFeature,
    required BusinessObjectSpec targetObj,
    required List<_ImpactCandidate> impactCandidates,
    _FeatureDownstreamIndex? downstreamIndex,
  }) {
    if (impactCandidates.isEmpty) {
      return const <CrossFeatureDownstreamImpact>[];
    }

    final idx =
        downstreamIndex ?? _FeatureDownstreamIndex.fromFeature(targetFeature);
    final impacts = <CrossFeatureDownstreamImpact>[];
    final seenKeys = <String>{};
    final featCode = idx.featCode;
    final statusLabel = idx.statusLabel;

    final objIdLower = targetObj.id.trim().toLowerCase();
    final objTechLower = targetObj.technicalName.trim().toLowerCase();
    final objNameLower = targetObj.name.trim().toLowerCase();

    bool matchesObjLower(String needleLower) =>
        needleLower.isNotEmpty &&
        (needleLower == objIdLower ||
            needleLower == objTechLower ||
            needleLower == objNameLower);

    void recordImpact({
      required CrossFeatureDownstreamArea area,
      required String artifactRef,
      required String artifactTitle,
      required _ImpactCandidate candidate,
    }) {
      final key =
          '${area.name}|${artifactRef.toLowerCase()}|${candidate.nameLower}';
      if (!seenKeys.add(key)) return;
      final summary = _buildImpactSummary(
        candidate: candidate,
        artifactRef: artifactRef,
        featureCode: featCode,
        statusLabel: statusLabel,
      );
      impacts.add(
        CrossFeatureDownstreamImpact(
          area: area,
          featureId: targetFeature.id,
          featureCode: featCode,
          artifactRef: artifactRef,
          artifactTitle: artifactTitle,
          attributeOrStateName: candidate.name,
          summary: summary,
        ),
      );
    }

    final impactedRuleRefsByAttrLower = <String, Set<String>>{};
    final impactedScreenRefsByAttrLower = <String, Set<String>>{};
    final impactedFixtureRefsByAttrLower = <String, Set<String>>{};

    // 1. Règles de gestion (RG)
    for (final rule in idx.activeRules) {
      var targetsObj = false;
      for (final ref in rule.targetObjectRefsLower) {
        if (matchesObjLower(ref)) {
          targetsObj = true;
          break;
        }
      }
      if (!targetsObj) {
        for (final attr in rule.cleanedTargetAttrs) {
          final prefix = attr.prefixLower;
          if (prefix != null && matchesObjLower(prefix)) {
            targetsObj = true;
            break;
          }
        }
      }

      for (final candidate in impactCandidates) {
        if (candidate.reason == _ImpactReason.addedRequiredWithoutDefault) {
          continue;
        }
        var matched = false;
        for (final attr in rule.cleanedTargetAttrs) {
          final prefix = attr.prefixLower;
          if (prefix != null && matchesObjLower(prefix)) {
            if (_pathLowerMatchesCandidate(attr.restLower, candidate)) {
              matched = true;
              break;
            }
            continue;
          }
          if (targetsObj &&
              _pathLowerMatchesCandidate(attr.cleanedLower, candidate)) {
            matched = true;
            break;
          }
        }
        if (!matched &&
            targetsObj &&
            _textLowerMentionsCandidate(rule.textBlobLower, candidate)) {
          matched = true;
        }

        if (matched) {
          recordImpact(
            area: CrossFeatureDownstreamArea.businessRule,
            artifactRef: rule.ruleRef,
            artifactTitle: rule.title,
            candidate: candidate,
          );
          final key = candidate.nameLower;
          final set = impactedRuleRefsByAttrLower[key] ??= <String>{};
          set.add(rule.idLower);
          if (rule.codeLower.isNotEmpty) {
            set.add(rule.codeLower);
          }
        }
      }
    }

    // 2. Écrans & blocs UX (SCR)
    for (final screen in idx.screens) {
      final screenTargetsObj = matchesObjLower(screen.primaryObjectIdLower);

      for (final candidate in impactCandidates) {
        if (candidate.reason == _ImpactReason.addedRequiredWithoutDefault) {
          continue;
        }
        var matched = false;
        for (final slot in screen.slots) {
          final slotTargetsObj = slot.businessObjectIdLower.isNotEmpty
              ? matchesObjLower(slot.businessObjectIdLower)
              : screenTargetsObj;
          if (!slotTargetsObj) continue;

          for (final attr in slot.cleanedAttrs) {
            final prefix = attr.prefixLower;
            final targetPath = (prefix != null && matchesObjLower(prefix))
                ? attr.restLower
                : attr.cleanedLower;
            if (_pathLowerMatchesCandidate(targetPath, candidate)) {
              matched = true;
              break;
            }
          }
          if (matched) break;
          if (_textLowerMentionsCandidate(slot.summaryLower, candidate)) {
            matched = true;
            break;
          }
        }

        if (matched) {
          recordImpact(
            area: CrossFeatureDownstreamArea.ux,
            artifactRef: screen.screenRef,
            artifactTitle: screen.name,
            candidate: candidate,
          );
          final key = candidate.nameLower;
          final set = impactedScreenRefsByAttrLower[key] ??= <String>{};
          set.add(screen.idLower);
          if (screen.codeLower.isNotEmpty) {
            set.add(screen.codeLower);
          }
          if (screen.routeIdLower.isNotEmpty) {
            set.add(screen.routeIdLower);
          }
        }
      }
    }

    // 3a. QA — Jeux d'essais (FIX)
    for (final fixture in idx.fixtures) {
      if (!matchesObjLower(fixture.businessObjectIdLower)) {
        continue;
      }

      for (final candidate in impactCandidates) {
        if (_indexedFixtureImpactedByCandidate(fixture, candidate)) {
          recordImpact(
            area: CrossFeatureDownstreamArea.qa,
            artifactRef: fixture.fixtureRef,
            artifactTitle: fixture.name,
            candidate: candidate,
          );
          final key = candidate.nameLower;
          final set = impactedFixtureRefsByAttrLower[key] ??= <String>{};
          set.add(fixture.idLower);
          if (fixture.codeLower.isNotEmpty) {
            set.add(fixture.codeLower);
          }
        }
      }
    }

    // 3b. QA — Suites de tests unitaires TDD (TDD)
    for (final suite in idx.tddSuites) {
      final suiteTargetsObj = matchesObjLower(suite.targetObjectIdLower);

      for (final candidate in impactCandidates) {
        final key = candidate.nameLower;
        final impactedFixSet =
            impactedFixtureRefsByAttrLower[key] ?? const <String>{};
        final impactedRuleSet =
            impactedRuleRefsByAttrLower[key] ?? const <String>{};

        var matched = false;
        if (suiteTargetsObj &&
            candidate.reason != _ImpactReason.addedRequiredWithoutDefault &&
            _textLowerMentionsCandidate(suite.descriptionLower, candidate)) {
          matched = true;
        }
        if (!matched) {
          for (final tc in suite.cases) {
            if (tc.fixtureIdLower.isNotEmpty &&
                impactedFixSet.contains(tc.fixtureIdLower)) {
              matched = true;
              break;
            }
            if (impactedRuleSet.isNotEmpty &&
                tc.businessRuleIdsLower.any(impactedRuleSet.contains) &&
                (suiteTargetsObj ||
                    _textLowerMentionsCandidate(tc.textBlobLower, candidate))) {
              matched = true;
              break;
            }
            if (suiteTargetsObj &&
                candidate.reason != _ImpactReason.addedRequiredWithoutDefault &&
                _textLowerMentionsCandidate(tc.textBlobLower, candidate)) {
              matched = true;
              break;
            }
          }
        }

        if (matched) {
          recordImpact(
            area: CrossFeatureDownstreamArea.qa,
            artifactRef: suite.suiteRef,
            artifactTitle: suite.name,
            candidate: candidate,
          );
        }
      }
    }

    // 3c. QA — Fonctionnalités / scénarios Gherkin (SCN / FEAT)
    for (final scn in idx.gherkinScenarios) {
      final titleTargetsObj =
          _textLowerMentionsTokenLower(scn.featureTitleLower, objNameLower) ||
          _textLowerMentionsTokenLower(scn.featureTitleLower, objTechLower) ||
          _textLowerMentionsTokenLower(scn.scenarioTitleLower, objNameLower) ||
          _textLowerMentionsTokenLower(scn.scenarioTitleLower, objTechLower);

      for (final candidate in impactCandidates) {
        if (candidate.reason == _ImpactReason.addedRequiredWithoutDefault) {
          continue;
        }
        final key = candidate.nameLower;
        final impactedFixSet =
            impactedFixtureRefsByAttrLower[key] ?? const <String>{};
        final impactedRuleSet =
            impactedRuleRefsByAttrLower[key] ?? const <String>{};
        final impactedScrSet =
            impactedScreenRefsByAttrLower[key] ?? const <String>{};

        final linkedToObjContext =
            titleTargetsObj ||
            (impactedFixSet.isNotEmpty &&
                scn.fixtureIdsLower.any(impactedFixSet.contains)) ||
            (impactedRuleSet.isNotEmpty &&
                scn.businessRuleIdsLower.any(impactedRuleSet.contains)) ||
            (impactedScrSet.isNotEmpty &&
                scn.screenIdsLower.any(impactedScrSet.contains));

        if (!linkedToObjContext) continue;

        final headerHit =
            scn.headersLower.contains(candidate.leafNameLower) ||
            scn.headersLower.contains(candidate.nameLower);
        if (headerHit ||
            _textLowerMentionsCandidate(scn.stepsBlobLower, candidate)) {
          recordImpact(
            area: CrossFeatureDownstreamArea.qa,
            artifactRef: scn.scnRef,
            artifactTitle: scn.title,
            candidate: candidate,
          );
        }
      }
    }

    return impacts;
  }

  static String _buildImpactSummary({
    required _ImpactCandidate candidate,
    required String artifactRef,
    required String featureCode,
    required String statusLabel,
  }) {
    final noun = switch (candidate.kind) {
      _CandidateKind.attribute => "L'attribut '${candidate.name}'",
      _CandidateKind.relation => "La relation '${candidate.name}'",
      _CandidateKind.lifecycleState => "L'état '${candidate.name}'",
    };
    return switch (candidate.reason) {
      _ImpactReason.missing =>
        '$noun absent est référencé par $artifactRef dans $featureCode ($statusLabel).',
      _ImpactReason.incompatible =>
        '$noun modifié est référencé par $artifactRef dans $featureCode ($statusLabel).',
      _ImpactReason.addedRequiredWithoutDefault =>
        "L'attribut obligatoire '${candidate.name}' (sans valeur par défaut) impacte $artifactRef dans $featureCode ($statusLabel).",
    };
  }

  static bool _matchesObject(BusinessObjectSpec obj, String rawRef) {
    final needle = rawRef.trim().toLowerCase();
    if (needle.isEmpty) return false;
    return obj.id.trim().toLowerCase() == needle ||
        obj.technicalName.trim().toLowerCase() == needle ||
        obj.name.trim().toLowerCase() == needle;
  }

  static bool _ruleTargetsObject(
    BusinessRuleSpec rule,
    BusinessObjectSpec obj,
  ) {
    for (final target in rule.targetObjectIds) {
      if (_matchesObject(obj, target)) return true;
    }
    for (final rawAttr in rule.targetAttributes) {
      final dot = rawAttr.indexOf('.');
      if (dot > 0) {
        final prefix = rawAttr.substring(0, dot).trim();
        if (_matchesObject(obj, prefix)) return true;
      }
    }
    return false;
  }

  static bool _indexedFixtureImpactedByCandidate(
    _IndexedFixture fixture,
    _ImpactCandidate candidate,
  ) {
    if (candidate.reason == _ImpactReason.addedRequiredWithoutDefault) {
      if (!fixture.expectedValid || fixture.payload.isEmpty) return false;
      return !_payloadHasPath(fixture.payload, candidate.nameLower);
    }

    if (candidate.kind == _CandidateKind.lifecycleState) {
      if (_payloadContainsScalarValue(fixture.payload, candidate.nameLower)) {
        return true;
      }
      return _textLowerMentionsCandidate(
        fixture.descAndHintBlobLower,
        candidate,
      );
    }

    if (_payloadHasPath(fixture.payload, candidate.nameLower)) {
      if (candidate.removedEnumValuesLower.isNotEmpty) {
        final val = _payloadValueAtPath(fixture.payload, candidate.nameLower);
        if (val != null) {
          final valLower = '$val'.trim().toLowerCase();
          if (candidate.removedEnumValuesLower.contains(valLower)) {
            return true;
          }
        }
      }
      return true;
    }

    return _textLowerMentionsCandidate(fixture.descAndHintBlobLower, candidate);
  }

  static bool _pathLowerMatchesCandidate(
    String lower,
    _ImpactCandidate candidate,
  ) {
    if (lower.isEmpty) return false;
    final candLower = candidate.nameLower;
    if (lower == candLower || lower.startsWith('$candLower.')) return true;
    if (!lower.contains('.') &&
        lower == candidate.leafNameLower &&
        !candLower.contains('.')) {
      return true;
    }
    return false;
  }

  static bool _payloadHasPath(Map<String, Object?> payload, String pathLower) {
    if (payload.isEmpty) return false;
    final segments = pathLower
        .split('.')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (segments.isEmpty) return false;

    bool checkNode(Object? current, int index) {
      if (index >= segments.length) return true;
      final segLower = segments[index];
      if (current is Map) {
        for (final entry in current.entries) {
          if ('${entry.key}'.trim().toLowerCase() == segLower) {
            return checkNode(entry.value, index + 1);
          }
        }
        return false;
      }
      if (current is List) {
        return current.any((item) => checkNode(item, index));
      }
      return false;
    }

    return checkNode(payload, 0);
  }

  static Object? _payloadValueAtPath(
    Map<String, Object?> payload,
    String pathLower,
  ) {
    final segments = pathLower
        .split('.')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    Object? current = payload;
    for (final segLower in segments) {
      if (current is! Map) return null;
      Object? found;
      var hit = false;
      for (final entry in current.entries) {
        if ('${entry.key}'.trim().toLowerCase() == segLower) {
          found = entry.value;
          hit = true;
          break;
        }
      }
      if (!hit) return null;
      current = found;
    }
    return current;
  }

  static bool _payloadContainsScalarValue(
    Map<String, Object?> payload,
    String expectedLower,
  ) {
    bool visit(Object? value) {
      if (value is String) return value.trim().toLowerCase() == expectedLower;
      if (value is Map) return value.values.any(visit);
      if (value is Iterable) return value.any(visit);
      return false;
    }

    return visit(payload);
  }

  static bool _textLowerMentionsCandidate(
    String textLower,
    _ImpactCandidate candidate,
  ) {
    if (textLower.isEmpty) return false;
    if (_textLowerMentionsTokenLower(textLower, candidate.nameLower)) {
      return true;
    }
    if (candidate.leafNameLower != candidate.nameLower &&
        _textLowerMentionsTokenLower(textLower, candidate.leafNameLower)) {
      return true;
    }
    for (final aliasLower in candidate.aliasesLower) {
      if (_textLowerMentionsTokenLower(textLower, aliasLower)) return true;
    }
    return false;
  }

  static bool _isAsciiWordChar(int codeUnit) =>
      (codeUnit >= 0x30 && codeUnit <= 0x39) || // 0-9
      (codeUnit >= 0x41 && codeUnit <= 0x5A) || // A-Z
      (codeUnit >= 0x61 && codeUnit <= 0x7A) || // a-z
      codeUnit == 0x5F; // _

  /// Recherche une occurrence du mot [tokenLower] délimitée par des caractères
  /// non alphanumériques ASCII (`(?<![A-Za-z0-9_])token(?![A-Za-z0-9_])`),
  /// sans compilation de `RegExp`.
  static bool _textLowerMentionsTokenLower(
    String textLower,
    String tokenLower,
  ) {
    if (textLower.isEmpty || tokenLower.isEmpty) return false;
    final tokenLen = tokenLower.length;
    final textLen = textLower.length;
    var start = 0;
    while (start <= textLen - tokenLen) {
      final idx = textLower.indexOf(tokenLower, start);
      if (idx < 0) return false;
      final leftOk =
          idx == 0 || !_isAsciiWordChar(textLower.codeUnitAt(idx - 1));
      final rightIdx = idx + tokenLen;
      final rightOk =
          rightIdx >= textLen ||
          !_isAsciiWordChar(textLower.codeUnitAt(rightIdx));
      if (leftOk && rightOk) return true;
      start = idx + 1;
    }
    return false;
  }
}

enum _CandidateKind { attribute, relation, lifecycleState }

enum _ImpactReason { missing, incompatible, addedRequiredWithoutDefault }

class _ImpactCandidate {
  _ImpactCandidate({
    required this.name,
    required this.kind,
    required this.reason,
    List<String> aliases = const <String>[],
    List<String> removedEnumValues = const <String>[],
  }) : nameLower = name.trim().toLowerCase(),
       leafNameLower = _extractLeaf(name).trim().toLowerCase(),
       aliasesLower = aliases.isEmpty
           ? const <String>[]
           : aliases
                 .map((a) => a.trim().toLowerCase())
                 .where((a) => a.isNotEmpty)
                 .toList(growable: false),
       removedEnumValuesLower = removedEnumValues.isEmpty
           ? const <String>[]
           : removedEnumValues
                 .map((v) => v.toLowerCase())
                 .toList(growable: false);

  static String _extractLeaf(String value) {
    final dot = value.lastIndexOf('.');
    return dot >= 0 ? value.substring(dot + 1) : value;
  }

  final String name;
  final _CandidateKind kind;
  final _ImpactReason reason;
  final String nameLower;
  final String leafNameLower;
  final List<String> aliasesLower;
  final List<String> removedEnumValuesLower;
}

class _ComparisonAccumulator {
  _ComparisonAccumulator({
    required this.activeFeature,
    required this.activeObj,
    required this.siblingFeature,
    required this.siblingObj,
    required this.isSiblingValidated,
    required this.treatUnimportedSiblingExtensionsAsBreaking,
    required this.syncBaselineObject,
    this.siblingSyncedFromActiveObject,
    _FeatureObjectIndex? activeIndex,
    _FeatureObjectIndex? siblingIndex,
  }) : _activeIndex = activeIndex ?? _FeatureObjectIndex.fromFeature(activeFeature),
       _siblingIndex =
           siblingIndex ?? _FeatureObjectIndex.fromFeature(siblingFeature);

  final SpecFeatureSpec activeFeature;
  final BusinessObjectSpec activeObj;
  final SpecFeatureSpec siblingFeature;
  final BusinessObjectSpec siblingObj;
  final bool isSiblingValidated;
  final bool treatUnimportedSiblingExtensionsAsBreaking;
  final BusinessObjectSpec? syncBaselineObject;
  final BusinessObjectSpec? siblingSyncedFromActiveObject;
  final _FeatureObjectIndex _activeIndex;
  final _FeatureObjectIndex _siblingIndex;

  bool hasBreaking = false;
  bool hasAdditive = false;
  bool hasMissingOptionalFromSibling = false;

  final List<String> breakingSummaries = <String>[];
  final List<String> addedOptionalAttrs = <String>[];
  final List<String> additiveDetailSummaries = <String>[];
  final List<String> missingOptionalSummaries = <String>[];
  final List<_ImpactCandidate> impactCandidates = <_ImpactCandidate>[];

  _FeatureObjectIndex _indexFor(SpecFeatureSpec feature) =>
      identical(feature, activeFeature) ? _activeIndex : _siblingIndex;

  void compareObjects() {
    if (siblingObj.aggregateRoot != activeObj.aggregateRoot) {
      hasBreaking = true;
      breakingSummaries.add(
        '~ nature Aggregate Root modifiée (${siblingObj.aggregateRoot} vs ${activeObj.aggregateRoot})',
      );
    }

    final convertedSibRelActAttrIndices = <int>{};
    final convertedActRelSibAttrIndices = <int>{};
    final convertedSibRelIndices = <int>{};
    final convertedActRelIndices = <int>{};

    _detectConvertedExternalRelations(
      relSideFeature: siblingFeature,
      relSideRelations: siblingObj.relations,
      attrSideFeature: activeFeature,
      attrSideAttrs: activeObj.attributes,
      matchedRelIndices: convertedSibRelIndices,
      matchedAttrIndices: convertedSibRelActAttrIndices,
    );
    _detectConvertedExternalRelations(
      relSideFeature: activeFeature,
      relSideRelations: activeObj.relations,
      attrSideFeature: siblingFeature,
      attrSideAttrs: siblingObj.attributes,
      matchedRelIndices: convertedActRelIndices,
      matchedAttrIndices: convertedActRelSibAttrIndices,
    );

    _compareAttributeLists(
      sibAttrs: siblingObj.attributes,
      actAttrs: activeObj.attributes,
      baseAttrs: syncBaselineObject?.attributes ?? const <BusinessAttribute>[],
      sibFromActAttrs:
          siblingSyncedFromActiveObject?.attributes ??
          const <BusinessAttribute>[],
      prefix: '',
      preMatchedSibIndices: convertedActRelSibAttrIndices,
      preMatchedActIndices: convertedSibRelActAttrIndices,
    );
    _compareRelations(
      preMatchedSibRelIndices: convertedSibRelIndices,
      preMatchedActRelIndices: convertedActRelIndices,
    );
    _compareLifecycle();
  }

  static const Set<BusinessAttributeType> _scalarIdTypes =
      <BusinessAttributeType>{
        BusinessAttributeType.uuid,
        BusinessAttributeType.integer,
        BusinessAttributeType.string,
        BusinessAttributeType.number,
      };

  BusinessObjectSpec? _resolveObjectInFeature(
    SpecFeatureSpec feature,
    String rawRef,
  ) => _indexFor(feature).resolveAnyRef(rawRef);

  bool _featureHasCanonicalObject(
    SpecFeatureSpec ownerFeature,
    BusinessObjectSpec targetObj,
    SpecFeatureSpec peerFeature,
  ) =>
      CrossFeatureObjectAnalyzer._findMatchingSiblingObject(
        activeFeature: ownerFeature,
        activeObj: targetObj,
        siblingFeature: peerFeature,
        siblingIndex: _indexFor(peerFeature),
      ) !=
      null;

  static bool _hasExternalRefMarker(BusinessAttribute attr) =>
      attr.description.toLowerCase().contains('référence externe vers');

  void _detectConvertedExternalRelations({
    required SpecFeatureSpec relSideFeature,
    required List<BusinessRelation> relSideRelations,
    required SpecFeatureSpec attrSideFeature,
    required List<BusinessAttribute> attrSideAttrs,
    required Set<int> matchedRelIndices,
    required Set<int> matchedAttrIndices,
  }) {
    for (var ri = 0; ri < relSideRelations.length; ri++) {
      final rel = relSideRelations[ri];
      final targetObj = _resolveObjectInFeature(
        relSideFeature,
        rel.targetObjectId,
      );
      if (targetObj == null ||
          _featureHasCanonicalObject(
            relSideFeature,
            targetObj,
            attrSideFeature,
          )) {
        continue;
      }
      final expectedArray =
          rel.cardinality == BusinessRelationCardinality.oneToMany ||
          rel.cardinality == BusinessRelationCardinality.manyToMany;
      final expectedId = 'attr_${rel.id}';
      final relNameLower = rel.name.trim().toLowerCase();

      int? matchedAi;
      for (var ai = 0; ai < attrSideAttrs.length; ai++) {
        if (matchedAttrIndices.contains(ai)) continue;
        final attr = attrSideAttrs[ai];
        if (!_scalarIdTypes.contains(attr.type)) continue;
        if (attr.id == expectedId) {
          matchedAi = ai;
          break;
        }
      }
      if (matchedAi == null) {
        for (var ai = 0; ai < attrSideAttrs.length; ai++) {
          if (matchedAttrIndices.contains(ai)) continue;
          final attr = attrSideAttrs[ai];
          if (!_scalarIdTypes.contains(attr.type)) continue;
          final attrLower = attr.name.trim().toLowerCase();
          if (attrLower == relNameLower ||
              (_hasExternalRefMarker(attr) &&
                  attrLower.startsWith(relNameLower))) {
            matchedAi = ai;
            break;
          }
        }
      }
      if (matchedAi == null) continue;

      final attr = attrSideAttrs[matchedAi];
      if (attr.isArray != expectedArray) {
        hasBreaking = true;
        breakingSummaries.add(
          "~ cardinalité de '${rel.name}' : ${expectedArray ? 'tableau' : 'scalaire'} vs ${attr.isArray ? 'tableau' : 'scalaire'}",
        );
      }
      if (relSideFeature.id == siblingFeature.id) {
        if (!rel.required && attr.required) {
          hasBreaking = true;
          breakingSummaries.add(
            "~ obligation durcie sur '${rel.name}' : optionnel → obligatoire",
          );
        } else if (rel.required && !attr.required) {
          hasAdditive = true;
          additiveDetailSummaries.add(
            "~ obligation assouplie sur '${rel.name}' (devenu optionnel)",
          );
        }
      } else {
        if (!attr.required && rel.required) {
          hasBreaking = true;
          breakingSummaries.add(
            "~ obligation durcie sur '${rel.name}' : optionnel → obligatoire",
          );
        } else if (attr.required && !rel.required) {
          hasAdditive = true;
          additiveDetailSummaries.add(
            "~ obligation assouplie sur '${rel.name}' (devenu optionnel)",
          );
        }
      }

      matchedRelIndices.add(ri);
      matchedAttrIndices.add(matchedAi);
    }
  }

  bool _isEquivalentExternalReferenceScalar({
    required BusinessAttribute sibAttr,
    required BusinessAttribute actAttr,
  }) {
    bool matchesDirection({
      required SpecFeatureSpec refFeature,
      required BusinessAttribute refAttr,
      required SpecFeatureSpec scalarFeature,
      required BusinessAttribute scalarAttr,
    }) {
      if (refAttr.type != BusinessAttributeType.reference ||
          !_scalarIdTypes.contains(scalarAttr.type)) {
        return false;
      }
      final targetObj = _resolveObjectInFeature(
        refFeature,
        refAttr.referenceObjectId,
      );
      if (targetObj == null ||
          _featureHasCanonicalObject(refFeature, targetObj, scalarFeature)) {
        return false;
      }
      if (_hasExternalRefMarker(scalarAttr)) return true;
      final pkAttr = targetObj.attributes
          .where((a) => a.name.toLowerCase() == 'id')
          .firstOrNull;
      if (pkAttr != null && _scalarIdTypes.contains(pkAttr.type)) {
        return scalarAttr.type == pkAttr.type;
      }
      return scalarAttr.type == BusinessAttributeType.uuid ||
          scalarAttr.type == BusinessAttributeType.string;
    }

    return matchesDirection(
          refFeature: siblingFeature,
          refAttr: sibAttr,
          scalarFeature: activeFeature,
          scalarAttr: actAttr,
        ) ||
        matchesDirection(
          refFeature: activeFeature,
          refAttr: actAttr,
          scalarFeature: siblingFeature,
          scalarAttr: sibAttr,
        );
  }

  void _compareAttributeLists({
    required List<BusinessAttribute> sibAttrs,
    required List<BusinessAttribute> actAttrs,
    required List<BusinessAttribute> baseAttrs,
    required List<BusinessAttribute> sibFromActAttrs,
    required String prefix,
    Set<int> preMatchedSibIndices = const <int>{},
    Set<int> preMatchedActIndices = const <int>{},
  }) {
    final matchedSibIndices = <int>{...preMatchedSibIndices};
    final actToSib = <int, int>{};

    // 1. Appariement par identifiant exact.
    for (var ai = 0; ai < actAttrs.length; ai++) {
      if (preMatchedActIndices.contains(ai)) continue;
      for (var si = 0; si < sibAttrs.length; si++) {
        if (matchedSibIndices.contains(si)) continue;
        if (sibAttrs[si].id == actAttrs[ai].id) {
          actToSib[ai] = si;
          matchedSibIndices.add(si);
          break;
        }
      }
    }

    // 2. Appariement par nom (insensible à la casse).
    for (var ai = 0; ai < actAttrs.length; ai++) {
      if (preMatchedActIndices.contains(ai) || actToSib.containsKey(ai)) {
        continue;
      }
      final lower = actAttrs[ai].name.toLowerCase();
      for (var si = 0; si < sibAttrs.length; si++) {
        if (matchedSibIndices.contains(si)) continue;
        if (sibAttrs[si].name.toLowerCase() == lower) {
          actToSib[ai] = si;
          matchedSibIndices.add(si);
          break;
        }
      }
    }

    // 3. Attributs présents dans activeObj (ajoutés ou partagés).
    for (var ai = 0; ai < actAttrs.length; ai++) {
      if (preMatchedActIndices.contains(ai)) continue;
      final actAttr = actAttrs[ai];
      final path = prefix.isEmpty ? actAttr.name : '$prefix.${actAttr.name}';
      final si = actToSib[ai];

      if (si == null) {
        final hasDefault =
            actAttr.defaultValue != null &&
            actAttr.defaultValue!.trim().isNotEmpty;
        if (actAttr.required && !hasDefault) {
          hasBreaking = true;
          breakingSummaries.add(
            "+ attribut obligatoire '$path' sans valeur par défaut",
          );
          impactCandidates.add(
            _ImpactCandidate(
              name: path,
              kind: _CandidateKind.attribute,
              reason: _ImpactReason.addedRequiredWithoutDefault,
            ),
          );
        } else {
          hasAdditive = true;
          addedOptionalAttrs.add(path);
        }
        continue;
      }

      final sibAttr = sibAttrs[si];
      final sibPath = prefix.isEmpty ? sibAttr.name : '$prefix.${sibAttr.name}';
      final baseChildAttrs = _findMatchingAttr(baseAttrs, sibAttr)?.children ??
          const <BusinessAttribute>[];
      final sibFromActChildAttrs =
          _findMatchingAttr(sibFromActAttrs, sibAttr)?.children ??
          const <BusinessAttribute>[];

      _compareSharedAttribute(
        sibAttr: sibAttr,
        actAttr: actAttr,
        sibPath: sibPath,
        actPath: path,
        baseChildAttrs: baseChildAttrs,
        sibFromActChildAttrs: sibFromActChildAttrs,
      );
    }

    // 4. Attributs présents dans siblingObj mais absents dans activeObj.
    for (var si = 0; si < sibAttrs.length; si++) {
      if (matchedSibIndices.contains(si)) continue;
      final sibAttr = sibAttrs[si];
      final sibPath = prefix.isEmpty ? sibAttr.name : '$prefix.${sibAttr.name}';
      final wasInSyncBaseline = _findMatchingAttr(baseAttrs, sibAttr) != null;
      final addedBySiblingOnTopOfActive =
          siblingSyncedFromActiveObject != null &&
          _findMatchingAttr(sibFromActAttrs, sibAttr) == null;

      if (sibAttr.required || wasInSyncBaseline) {
        hasBreaking = true;
        breakingSummaries.add("- attribut '$sibPath' absent");
        impactCandidates.add(
          _ImpactCandidate(
            name: sibPath,
            kind: _CandidateKind.attribute,
            reason: _ImpactReason.missing,
          ),
        );
      } else if (treatUnimportedSiblingExtensionsAsBreaking &&
          !addedBySiblingOnTopOfActive) {
        // Pour une feature sœur validée face à une feature non validée : si cet
        // attribut optionnel est référencé par RG/UX/QA de la feature validée,
        // _buildSiblingLink le promouvra en breaking.
        missingOptionalSummaries.add("- attribut '$sibPath' absent");
        hasMissingOptionalFromSibling = true;
        impactCandidates.add(
          _ImpactCandidate(
            name: sibPath,
            kind: _CandidateKind.attribute,
            reason: _ImpactReason.missing,
          ),
        );
      } else {
        hasMissingOptionalFromSibling = true;
        missingOptionalSummaries.add(
          "- attribut optionnel '$sibPath' non importé",
        );
      }
    }
  }

  BusinessAttribute? _findMatchingAttr(
    List<BusinessAttribute> list,
    BusinessAttribute needle,
  ) {
    for (final item in list) {
      if (item.id == needle.id ||
          item.name.toLowerCase() == needle.name.toLowerCase()) {
        return item;
      }
    }
    return null;
  }

  void _compareSharedAttribute({
    required BusinessAttribute sibAttr,
    required BusinessAttribute actAttr,
    required String sibPath,
    required String actPath,
    required List<BusinessAttribute> baseChildAttrs,
    required List<BusinessAttribute> sibFromActChildAttrs,
  }) {
    var attrBroken = false;
    final removedEnumValues = <String>[];

    if (sibAttr.name.toLowerCase() != actAttr.name.toLowerCase()) {
      attrBroken = true;
      breakingSummaries.add(
        "~ attribut '$sibPath' renommé en '$actPath'",
      );
    }

    if (sibAttr.type != actAttr.type &&
        !_isEquivalentExternalReferenceScalar(
          sibAttr: sibAttr,
          actAttr: actAttr,
        )) {
      attrBroken = true;
      breakingSummaries.add(
        "~ type de '$sibPath' : ${sibAttr.type.name} vs ${actAttr.type.name}",
      );
    }

    if (sibAttr.isArray != actAttr.isArray) {
      attrBroken = true;
      breakingSummaries.add(
        "~ cardinalité de '$sibPath' : ${sibAttr.isArray ? 'tableau' : 'scalaire'} vs ${actAttr.isArray ? 'tableau' : 'scalaire'}",
      );
    }

    if (sibAttr.type == BusinessAttributeType.reference &&
        actAttr.type == BusinessAttributeType.reference) {
      final sibTarget = _canonicalObjectRef(
        siblingFeature,
        sibAttr.referenceObjectId,
      );
      final actTarget = _canonicalObjectRef(
        activeFeature,
        actAttr.referenceObjectId,
      );
      if (sibTarget != actTarget) {
        attrBroken = true;
        breakingSummaries.add(
          "~ cible de référence sur '$sibPath' : $sibTarget vs $actTarget",
        );
      }
    }

    if (sibAttr.type == BusinessAttributeType.valueObject &&
        actAttr.type == BusinessAttributeType.valueObject) {
      final sibVo = sibAttr.valueObjectId.trim().toLowerCase();
      final actVo = actAttr.valueObjectId.trim().toLowerCase();
      if (sibVo != actVo) {
        attrBroken = true;
        breakingSummaries.add(
          "~ Value Object de '$sibPath' : '${sibAttr.valueObjectId}' vs '${actAttr.valueObjectId}'",
        );
      }
    }

    if (sibAttr.required != actAttr.required) {
      if (actAttr.required) {
        attrBroken = true;
        breakingSummaries.add(
          "~ obligation durcie sur '$sibPath' : optionnel → obligatoire",
        );
      } else {
        hasAdditive = true;
        additiveDetailSummaries.add(
          "~ obligation assouplie sur '$sibPath' (devenu optionnel)",
        );
      }
    }

    if (sibAttr.nullable != actAttr.nullable) {
      if (!actAttr.nullable) {
        attrBroken = true;
        breakingSummaries.add(
          "~ nullabilité durcie sur '$sibPath' : nullable → non-nullable",
        );
      } else {
        hasAdditive = true;
        additiveDetailSummaries.add(
          "~ nullabilité assouplie sur '$sibPath' (rendu nullable)",
        );
      }
    }

    if (sibAttr.unique != actAttr.unique) {
      if (actAttr.unique) {
        attrBroken = true;
        breakingSummaries.add("~ unicité imposée sur '$sibPath'");
      } else {
        hasAdditive = true;
        additiveDetailSummaries.add("~ unicité assouplie sur '$sibPath'");
      }
    }

    if (sibAttr.enumValues.isNotEmpty || actAttr.enumValues.isNotEmpty) {
      final sibSet = sibAttr.enumValues.toSet();
      final actSet = actAttr.enumValues.toSet();
      final removed = sibAttr.enumValues
          .where((v) => !actSet.contains(v))
          .toList();
      final added = actAttr.enumValues
          .where((v) => !sibSet.contains(v))
          .toList();
      if (removed.isNotEmpty) {
        attrBroken = true;
        removedEnumValues.addAll(removed);
        breakingSummaries.add(
          "- valeur(s) d'énumération retirée(s) sur '$sibPath' : ${removed.join(', ')}",
        );
      }
      if (added.isNotEmpty) {
        hasAdditive = true;
        additiveDetailSummaries.add(
          "+${added.length} valeur(s) d'énumération sur '$sibPath' (${added.join(', ')})",
        );
      }
    }

    final constraintDiff = _compareConstraints(
      sibAttr.schemaConstraints,
      actAttr.schemaConstraints,
      sibPath,
    );
    if (constraintDiff.breakingReasons.isNotEmpty) {
      attrBroken = true;
      breakingSummaries.addAll(constraintDiff.breakingReasons);
    }
    if (constraintDiff.additiveReasons.isNotEmpty) {
      hasAdditive = true;
      additiveDetailSummaries.addAll(constraintDiff.additiveReasons);
    }

    if (attrBroken) {
      hasBreaking = true;
      impactCandidates.add(
        _ImpactCandidate(
          name: sibPath,
          kind: _CandidateKind.attribute,
          reason: _ImpactReason.incompatible,
          aliases: actPath.toLowerCase() != sibPath.toLowerCase()
              ? <String>[actPath]
              : const <String>[],
          removedEnumValues: removedEnumValues,
        ),
      );
    }

    if (sibAttr.children.isNotEmpty || actAttr.children.isNotEmpty) {
      _compareAttributeLists(
        sibAttrs: sibAttr.children,
        actAttrs: actAttr.children,
        baseAttrs: baseChildAttrs,
        sibFromActAttrs: sibFromActChildAttrs,
        prefix: sibPath,
      );
    }
  }

  ({List<String> breakingReasons, List<String> additiveReasons})
  _compareConstraints(
    JsonSchemaConstraints sib,
    JsonSchemaConstraints act,
    String path,
  ) {
    if (sib == act) {
      return (
        breakingReasons: const <String>[],
        additiveReasons: const <String>[],
      );
    }
    final breaking = <String>[];
    final additive = <String>[];

    void checkLower(String kw, num? s, num? a, {bool ignoreZeroAdd = false}) {
      if (s == a) return;
      if (s == null && a != null) {
        if (ignoreZeroAdd && a <= 0) return;
        breaking.add("~ contrainte $kw ajoutée sur '$path' ($a)");
      } else if (s != null && a == null) {
        additive.add("~ contrainte $kw retirée sur '$path'");
      } else if (s != null && a != null) {
        if (a > s) {
          breaking.add("~ contrainte $kw durcie sur '$path' ($s → $a)");
        } else {
          additive.add("~ contrainte $kw assouplie sur '$path' ($s → $a)");
        }
      }
    }

    void checkUpper(String kw, num? s, num? a) {
      if (s == a) return;
      if (s == null && a != null) {
        breaking.add("~ contrainte $kw ajoutée sur '$path' ($a)");
      } else if (s != null && a == null) {
        additive.add("~ contrainte $kw retirée sur '$path'");
      } else if (s != null && a != null) {
        if (a < s) {
          breaking.add("~ contrainte $kw réduite sur '$path' ($s → $a)");
        } else {
          additive.add("~ contrainte $kw assouplie sur '$path' ($s → $a)");
        }
      }
    }

    checkLower('minimum', sib.minimum, act.minimum);
    checkUpper('maximum', sib.maximum, act.maximum);
    checkLower('exclusiveMinimum', sib.exclusiveMinimum, act.exclusiveMinimum);
    checkUpper('exclusiveMaximum', sib.exclusiveMaximum, act.exclusiveMaximum);
    checkLower(
      'minLength',
      sib.minLength,
      act.minLength,
      ignoreZeroAdd: true,
    );
    checkUpper('maxLength', sib.maxLength, act.maxLength);
    checkLower('minItems', sib.minItems, act.minItems, ignoreZeroAdd: true);
    checkUpper('maxItems', sib.maxItems, act.maxItems);
    checkLower(
      'minProperties',
      sib.minProperties,
      act.minProperties,
      ignoreZeroAdd: true,
    );
    checkUpper('maxProperties', sib.maxProperties, act.maxProperties);
    checkLower(
      'minContains',
      sib.minContains,
      act.minContains,
      ignoreZeroAdd: true,
    );
    checkUpper('maxContains', sib.maxContains, act.maxContains);

    String? cleanOpt(String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim();

    final sibPat = cleanOpt(sib.pattern);
    final actPat = cleanOpt(act.pattern);
    if (sibPat != actPat) {
      if (actPat == null) {
        additive.add("~ pattern retiré sur '$path'");
      } else {
        breaking.add("~ pattern modifié sur '$path' ($actPat)");
      }
    }

    final sibFmt = cleanOpt(sib.format);
    final actFmt = cleanOpt(act.format);
    if (sibFmt != actFmt) {
      if (actFmt == null) {
        additive.add("~ format retiré sur '$path'");
      } else {
        breaking.add("~ format modifié sur '$path' ($actFmt)");
      }
    }

    if (sib.multipleOf != act.multipleOf) {
      if (act.multipleOf == null) {
        additive.add("~ multipleOf retiré sur '$path'");
      } else {
        breaking.add("~ multipleOf modifié sur '$path' (${act.multipleOf})");
      }
    }

    final sibUnique = sib.uniqueItems == true;
    final actUnique = act.uniqueItems == true;
    if (sibUnique != actUnique) {
      if (actUnique) {
        breaking.add("~ uniqueItems activé sur '$path'");
      } else {
        additive.add("~ uniqueItems désactivé sur '$path'");
      }
    }

    if (sib.hasConst != act.hasConst ||
        (act.hasConst && sib.constValue != act.constValue)) {
      if (!act.hasConst) {
        additive.add("~ valeur constante retirée sur '$path'");
      } else {
        breaking.add("~ valeur constante imposée sur '$path'");
      }
    }

    return (breakingReasons: breaking, additiveReasons: additive);
  }

  void _compareRelations({
    Set<int> preMatchedSibRelIndices = const <int>{},
    Set<int> preMatchedActRelIndices = const <int>{},
  }) {
    final matchedSibIdx = <int>{...preMatchedSibRelIndices};
    final addedOptRels = <String>[];
    final baseRels = syncBaselineObject?.relations ?? const <BusinessRelation>[];

    for (var ai = 0; ai < activeObj.relations.length; ai++) {
      if (preMatchedActRelIndices.contains(ai)) continue;
      final actRel = activeObj.relations[ai];
      var si = -1;
      for (var i = 0; i < siblingObj.relations.length; i++) {
        if (matchedSibIdx.contains(i)) continue;
        final s = siblingObj.relations[i];
        if (s.id == actRel.id ||
            s.name.toLowerCase() == actRel.name.toLowerCase()) {
          si = i;
          break;
        }
      }
      if (si < 0) {
        if (actRel.required) {
          hasBreaking = true;
          breakingSummaries.add(
            "+ relation obligatoire '${actRel.name}' ajoutée",
          );
        } else {
          hasAdditive = true;
          addedOptRels.add(actRel.name);
        }
        continue;
      }

      matchedSibIdx.add(si);
      final sibRel = siblingObj.relations[si];
      final sibTarget = _canonicalObjectRef(
        siblingFeature,
        sibRel.targetObjectId,
      );
      final actTarget = _canonicalObjectRef(
        activeFeature,
        actRel.targetObjectId,
      );

      if (sibRel.name.toLowerCase() != actRel.name.toLowerCase() ||
          sibTarget != actTarget ||
          sibRel.cardinality != actRel.cardinality ||
          (!sibRel.required && actRel.required)) {
        hasBreaking = true;
        breakingSummaries.add("~ relation '${sibRel.name}' incompatible");
        impactCandidates.add(
          _ImpactCandidate(
            name: sibRel.name,
            kind: _CandidateKind.relation,
            reason: _ImpactReason.incompatible,
          ),
        );
      } else if (sibRel.required && !actRel.required) {
        hasAdditive = true;
        additiveDetailSummaries.add(
          "~ relation '${sibRel.name}' rendue optionnelle",
        );
      }
    }

    if (addedOptRels.isNotEmpty) {
      additiveDetailSummaries.add(
        '+${addedOptRels.length} relation(s) optionnelle(s) (${addedOptRels.join(', ')})',
      );
    }

    for (var i = 0; i < siblingObj.relations.length; i++) {
      if (matchedSibIdx.contains(i)) continue;
      final sibRel = siblingObj.relations[i];
      final wasInBase = baseRels.any(
        (r) =>
            r.id == sibRel.id ||
            r.name.toLowerCase() == sibRel.name.toLowerCase(),
      );
      if (sibRel.required || wasInBase) {
        hasBreaking = true;
        breakingSummaries.add("- relation '${sibRel.name}' absente");
        impactCandidates.add(
          _ImpactCandidate(
            name: sibRel.name,
            kind: _CandidateKind.relation,
            reason: _ImpactReason.missing,
          ),
        );
      } else if (treatUnimportedSiblingExtensionsAsBreaking) {
        hasMissingOptionalFromSibling = true;
        missingOptionalSummaries.add("- relation '${sibRel.name}' absente");
        impactCandidates.add(
          _ImpactCandidate(
            name: sibRel.name,
            kind: _CandidateKind.relation,
            reason: _ImpactReason.missing,
          ),
        );
      } else {
        hasMissingOptionalFromSibling = true;
        missingOptionalSummaries.add(
          "- relation optionnelle '${sibRel.name}' non importée",
        );
      }
    }
  }

  void _compareLifecycle() {
    final sibStatesByLower = <String, LifecycleState>{
      for (final s in siblingObj.lifecycleStates) s.name.toLowerCase(): s,
    };
    final actStatesByLower = <String, LifecycleState>{
      for (final s in activeObj.lifecycleStates) s.name.toLowerCase(): s,
    };
    final baseStatesLower = <String>{
      for (final s in syncBaselineObject?.lifecycleStates ??
          const <LifecycleState>[])
        s.name.toLowerCase(),
    };

    final addedStates = <String>[];
    for (final actState in activeObj.lifecycleStates) {
      final lower = actState.name.toLowerCase();
      final sibState = sibStatesByLower[lower];
      if (sibState == null) {
        hasAdditive = true;
        addedStates.add(actState.name);
      } else if (sibState.isInitial && !actState.isInitial) {
        hasBreaking = true;
        breakingSummaries.add(
          "~ état initial '${sibState.name}' retiré",
        );
        impactCandidates.add(
          _ImpactCandidate(
            name: sibState.name,
            kind: _CandidateKind.lifecycleState,
            reason: _ImpactReason.incompatible,
          ),
        );
      }
    }
    if (addedStates.isNotEmpty) {
      additiveDetailSummaries.add(
        '+${addedStates.length} état(s) de cycle de vie (${addedStates.join(', ')})',
      );
    }

    final sibFromActStatesLower = <String>{
      for (final s in siblingSyncedFromActiveObject?.lifecycleStates ??
          const <LifecycleState>[])
        s.name.toLowerCase(),
    };

    for (final sibState in siblingObj.lifecycleStates) {
      final lower = sibState.name.toLowerCase();
      if (actStatesByLower.containsKey(lower)) continue;
      final wasInBase = baseStatesLower.contains(lower);
      final addedBySiblingOnTopOfActive =
          siblingSyncedFromActiveObject != null &&
          !sibFromActStatesLower.contains(lower);
      if (sibState.isInitial ||
          wasInBase ||
          (treatUnimportedSiblingExtensionsAsBreaking &&
              !addedBySiblingOnTopOfActive)) {
        hasBreaking = true;
        breakingSummaries.add(
          "- état de cycle de vie '${sibState.name}' absent",
        );
        impactCandidates.add(
          _ImpactCandidate(
            name: sibState.name,
            kind: _CandidateKind.lifecycleState,
            reason: _ImpactReason.missing,
          ),
        );
      } else {
        hasMissingOptionalFromSibling = true;
        missingOptionalSummaries.add(
          "- état de cycle de vie '${sibState.name}' non importé",
        );
      }
    }

    String trKey(LifecycleTransition t) =>
        '${t.fromState.trim().toLowerCase()}->${t.toState.trim().toLowerCase()}';

    final sibTrKeys = <String, LifecycleTransition>{
      for (final t in siblingObj.lifecycleTransitions) trKey(t): t,
    };
    final actTrKeys = <String, LifecycleTransition>{
      for (final t in activeObj.lifecycleTransitions) trKey(t): t,
    };
    final baseTrKeys = <String>{
      for (final t in syncBaselineObject?.lifecycleTransitions ??
          const <LifecycleTransition>[])
        trKey(t),
    };

    var addedTrCount = 0;
    for (final key in actTrKeys.keys) {
      if (!sibTrKeys.containsKey(key)) {
        addedTrCount++;
      }
    }
    if (addedTrCount > 0) {
      hasAdditive = true;
      additiveDetailSummaries.add(
        '+$addedTrCount transition(s) de cycle de vie',
      );
    }

    final sibFromActTrKeys = <String>{
      for (final t in siblingSyncedFromActiveObject?.lifecycleTransitions ??
          const <LifecycleTransition>[])
        trKey(t),
    };

    for (final entry in sibTrKeys.entries) {
      if (actTrKeys.containsKey(entry.key)) continue;
      final tr = entry.value;
      final addedBySiblingOnTopOfActive =
          siblingSyncedFromActiveObject != null &&
          !sibFromActTrKeys.contains(entry.key);
      if (baseTrKeys.contains(entry.key) ||
          (treatUnimportedSiblingExtensionsAsBreaking &&
              !addedBySiblingOnTopOfActive)) {
        hasBreaking = true;
        breakingSummaries.add(
          "- transition '${tr.fromState} → ${tr.toState}' absente",
        );
      } else {
        hasMissingOptionalFromSibling = true;
        missingOptionalSummaries.add(
          "- transition '${tr.fromState} → ${tr.toState}' non importée",
        );
      }
    }
  }

  String _canonicalObjectRef(SpecFeatureSpec feature, String rawRef) {
    final trimmed = rawRef.trim();
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    final resolved = _indexFor(feature).resolveAnyRefLower(lower);
    if (resolved != null) {
      return resolved.technicalName.trim().toLowerCase();
    }
    return lower;
  }
}

class _UnionKeyBucket {
  _UnionKeyBucket({required this.firstIdx, required this.firstFeatId});

  final int firstIdx;
  final String firstFeatId;
  int? secondIdx;
  List<int>? sameFeatIndices;
}

class _PortfolioAnalysisIndex {
  _PortfolioAnalysisIndex(List<SpecInitiative> initiatives) {
    var count = 0;
    final entries = <({SpecInitiative initiative, SpecFeatureSpec feature})>[];
    for (final init in initiatives) {
      for (final feat in init.features) {
        count++;
        if (feat.effectiveStatus != SpecPortfolioStatus.archived) {
          entries.add((initiative: init, feature: feat));
        }
      }
    }
    totalFeatureCount = count;
    nonArchivedEntries = entries;
  }

  late final int totalFeatureCount;
  late final List<({SpecInitiative initiative, SpecFeatureSpec feature})>
  nonArchivedEntries;

  final Map<String, _FeatureObjectIndex> _objectIndexes =
      <String, _FeatureObjectIndex>{};
  final Map<String, _FeatureDownstreamIndex> _downstreamIndexes =
      <String, _FeatureDownstreamIndex>{};

  _FeatureObjectIndex objectIndexFor(SpecFeatureSpec feature) =>
      _objectIndexes[feature.id] ??= _FeatureObjectIndex.fromFeature(feature);

  _FeatureDownstreamIndex downstreamIndexFor(SpecFeatureSpec feature) =>
      _downstreamIndexes[feature.id] ??= _FeatureDownstreamIndex.fromFeature(
        feature,
      );
}

class _FeatureObjectIndex {
  _FeatureObjectIndex._({
    required this.byIdLower,
    required this.byTechLower,
    required this.byNameLower,
    required this.byAnyRefLower,
    required this.bySyncSource,
  });

  factory _FeatureObjectIndex.fromFeature(SpecFeatureSpec feature) {
    final byIdLower = <String, BusinessObjectSpec>{};
    final byTechLower = <String, BusinessObjectSpec>{};
    final byNameLower = <String, BusinessObjectSpec>{};
    final byAnyRefLower = <String, BusinessObjectSpec>{};
    final bySyncSource = <String, Map<String, BusinessObjectSpec>>{};

    for (final obj in feature.businessObjects) {
      final idLower = obj.id.trim().toLowerCase();
      final techLower = obj.technicalName.trim().toLowerCase();
      final nameLower = obj.name.trim().toLowerCase();

      byIdLower.putIfAbsent(idLower, () => obj);
      byTechLower.putIfAbsent(techLower, () => obj);
      byNameLower.putIfAbsent(nameLower, () => obj);

      if (idLower.isNotEmpty) byAnyRefLower.putIfAbsent(idLower, () => obj);
      if (techLower.isNotEmpty) byAnyRefLower.putIfAbsent(techLower, () => obj);
      if (nameLower.isNotEmpty) byAnyRefLower.putIfAbsent(nameLower, () => obj);

      final base = feature.syncBaselineFor(obj.id);
      if (base != null && base.sourceEntryId.trim().isNotEmpty) {
        final bySourceEntry =
            bySyncSource[base.sourceFeatureId] ??=
                <String, BusinessObjectSpec>{};
        bySourceEntry.putIfAbsent(
          base.sourceEntryId.trim().toLowerCase(),
          () => obj,
        );
      }
    }

    return _FeatureObjectIndex._(
      byIdLower: byIdLower,
      byTechLower: byTechLower,
      byNameLower: byNameLower,
      byAnyRefLower: byAnyRefLower,
      bySyncSource: bySyncSource,
    );
  }

  final Map<String, BusinessObjectSpec> byIdLower;
  final Map<String, BusinessObjectSpec> byTechLower;
  final Map<String, BusinessObjectSpec> byNameLower;
  final Map<String, BusinessObjectSpec> byAnyRefLower;
  final Map<String, Map<String, BusinessObjectSpec>> bySyncSource;

  BusinessObjectSpec? resolveAnyRef(String rawRef) {
    final needle = rawRef.trim().toLowerCase();
    if (needle.isEmpty) return null;
    return byAnyRefLower[needle];
  }

  BusinessObjectSpec? resolveAnyRefLower(String needleLower) =>
      needleLower.isEmpty ? null : byAnyRefLower[needleLower];
}

class _IndexedAttrRef {
  const _IndexedAttrRef({
    required this.cleanedLower,
    required this.prefixLower,
    required this.restLower,
  });

  static _IndexedAttrRef? parse(String rawAttr) {
    final cleaned = rawAttr
        .trim()
        .replaceAll('[?]', '')
        .replaceAll('[]', '');
    if (cleaned.isEmpty) return null;
    final cleanedLower = cleaned.toLowerCase();
    final dot = cleanedLower.indexOf('.');
    if (dot > 0) {
      return _IndexedAttrRef(
        cleanedLower: cleanedLower,
        prefixLower: cleanedLower.substring(0, dot).trim(),
        restLower: cleanedLower.substring(dot + 1).trim(),
      );
    }
    return _IndexedAttrRef(
      cleanedLower: cleanedLower,
      prefixLower: null,
      restLower: cleanedLower,
    );
  }

  final String cleanedLower;
  final String? prefixLower;
  final String restLower;
}

class _IndexedRule {
  const _IndexedRule({
    required this.ruleRef,
    required this.title,
    required this.idLower,
    required this.codeLower,
    required this.targetObjectRefsLower,
    required this.cleanedTargetAttrs,
    required this.textBlobLower,
  });

  final String ruleRef;
  final String title;
  final String idLower;
  final String codeLower;
  final List<String> targetObjectRefsLower;
  final List<_IndexedAttrRef> cleanedTargetAttrs;
  final String textBlobLower;
}

class _IndexedScreenSlot {
  const _IndexedScreenSlot({
    required this.businessObjectIdLower,
    required this.cleanedAttrs,
    required this.summaryLower,
  });

  final String businessObjectIdLower;
  final List<_IndexedAttrRef> cleanedAttrs;
  final String summaryLower;
}

class _IndexedScreen {
  const _IndexedScreen({
    required this.screenRef,
    required this.name,
    required this.idLower,
    required this.codeLower,
    required this.routeIdLower,
    required this.primaryObjectIdLower,
    required this.slots,
  });

  final String screenRef;
  final String name;
  final String idLower;
  final String codeLower;
  final String routeIdLower;
  final String primaryObjectIdLower;
  final List<_IndexedScreenSlot> slots;
}

class _IndexedFixture {
  const _IndexedFixture({
    required this.fixtureRef,
    required this.name,
    required this.idLower,
    required this.codeLower,
    required this.businessObjectIdLower,
    required this.expectedValid,
    required this.payload,
    required this.descAndHintBlobLower,
  });

  final String fixtureRef;
  final String name;
  final String idLower;
  final String codeLower;
  final String businessObjectIdLower;
  final bool expectedValid;
  final Map<String, Object?> payload;
  final String descAndHintBlobLower;
}

class _IndexedTddCase {
  const _IndexedTddCase({
    required this.fixtureIdLower,
    required this.businessRuleIdsLower,
    required this.textBlobLower,
  });

  final String fixtureIdLower;
  final List<String> businessRuleIdsLower;
  final String textBlobLower;
}

class _IndexedTddSuite {
  const _IndexedTddSuite({
    required this.suiteRef,
    required this.name,
    required this.targetObjectIdLower,
    required this.descriptionLower,
    required this.cases,
  });

  final String suiteRef;
  final String name;
  final String targetObjectIdLower;
  final String descriptionLower;
  final List<_IndexedTddCase> cases;
}

class _IndexedGherkinScenario {
  const _IndexedGherkinScenario({
    required this.scnRef,
    required this.title,
    required this.featureTitleLower,
    required this.scenarioTitleLower,
    required this.fixtureIdsLower,
    required this.businessRuleIdsLower,
    required this.screenIdsLower,
    required this.headersLower,
    required this.stepsBlobLower,
  });

  final String scnRef;
  final String title;
  final String featureTitleLower;
  final String scenarioTitleLower;
  final List<String> fixtureIdsLower;
  final List<String> businessRuleIdsLower;
  final List<String> screenIdsLower;
  final Set<String> headersLower;
  final String stepsBlobLower;
}

class _FeatureDownstreamIndex {
  _FeatureDownstreamIndex._({
    required this.featCode,
    required this.statusLabel,
    required this.activeRules,
    required this.screens,
    required this.fixtures,
    required this.tddSuites,
    required this.gherkinScenarios,
  });

  static String _joinNonEmptyLower(Iterable<String> parts) {
    final buf = StringBuffer();
    var first = true;
    for (final part in parts) {
      if (part.trim().isEmpty) continue;
      if (!first) buf.write('\x00');
      buf.write(part.toLowerCase());
      first = false;
    }
    return buf.toString();
  }

  factory _FeatureDownstreamIndex.fromFeature(SpecFeatureSpec feature) {
    final featCode = feature.code.trim().isNotEmpty
        ? feature.code.trim()
        : feature.name.trim();
    final statusLabel = feature.effectiveStatus.label;

    final activeRules = <_IndexedRule>[];
    for (final rule in feature.businessRules) {
      if (!rule.active) continue;
      final ruleRef = rule.code.trim().isNotEmpty ? rule.code.trim() : rule.id;
      final attrs = <_IndexedAttrRef>[];
      for (final rawAttr in rule.targetAttributes) {
        final parsed = _IndexedAttrRef.parse(rawAttr);
        if (parsed != null) attrs.add(parsed);
      }
      activeRules.add(
        _IndexedRule(
          ruleRef: ruleRef,
          title: rule.title,
          idLower: rule.id.toLowerCase(),
          codeLower: rule.code.trim().toLowerCase(),
          targetObjectRefsLower: <String>[
            for (final ref in rule.targetObjectIds)
              if (ref.trim().isNotEmpty) ref.trim().toLowerCase(),
          ],
          cleanedTargetAttrs: attrs,
          textBlobLower: _joinNonEmptyLower(<String>[
            rule.condition,
            rule.effect,
            rule.trigger,
            rule.description,
            ...rule.examples,
          ]),
        ),
      );
    }

    final screens = <_IndexedScreen>[];
    for (final screen in feature.uxSpec.screens) {
      final screenRef = screen.code.trim().isNotEmpty
          ? screen.code.trim()
          : screen.id;
      final slots = <_IndexedScreenSlot>[];
      for (final zone in screen.zones) {
        for (final slot in zone.slots) {
          final attrs = <_IndexedAttrRef>[];
          for (final rawAttr in slot.attributeNames) {
            final parsed = _IndexedAttrRef.parse(rawAttr);
            if (parsed != null) attrs.add(parsed);
          }
          slots.add(
            _IndexedScreenSlot(
              businessObjectIdLower: slot.businessObjectId.trim().toLowerCase(),
              cleanedAttrs: attrs,
              summaryLower: slot.summary.trim().isEmpty
                  ? ''
                  : slot.summary.toLowerCase(),
            ),
          );
        }
      }
      screens.add(
        _IndexedScreen(
          screenRef: screenRef,
          name: screen.name,
          idLower: screen.id.toLowerCase(),
          codeLower: screen.code.trim().toLowerCase(),
          routeIdLower: screen.routeId.trim().toLowerCase(),
          primaryObjectIdLower: screen.primaryObjectId.trim().toLowerCase(),
          slots: slots,
        ),
      );
    }

    final fixtures = <_IndexedFixture>[];
    for (final fixture in feature.qaSpec.fixtures) {
      final objIdLower = fixture.businessObjectId.trim().toLowerCase();
      if (objIdLower.isEmpty) continue;
      final fixtureRef = fixture.code.trim().isNotEmpty
          ? fixture.code.trim()
          : fixture.id;
      fixtures.add(
        _IndexedFixture(
          fixtureRef: fixtureRef,
          name: fixture.name,
          idLower: fixture.id.toLowerCase(),
          codeLower: fixture.code.trim().toLowerCase(),
          businessObjectIdLower: objIdLower,
          expectedValid: fixture.expectedValid,
          payload: fixture.payload,
          descAndHintBlobLower: _joinNonEmptyLower(<String>[
            fixture.description,
            fixture.expectedErrorHint,
          ]),
        ),
      );
    }

    final tddSuites = <_IndexedTddSuite>[];
    for (final suite in feature.qaSpec.tddSuites) {
      final suiteRef = suite.code.trim().isNotEmpty
          ? suite.code.trim()
          : suite.id;
      final cases = <_IndexedTddCase>[];
      for (final tc in suite.cases) {
        cases.add(
          _IndexedTddCase(
            fixtureIdLower: tc.fixtureId.trim().toLowerCase(),
            businessRuleIdsLower: <String>[
              for (final r in tc.businessRuleIds)
                if (r.trim().isNotEmpty) r.trim().toLowerCase(),
            ],
            textBlobLower: _joinNonEmptyLower(<String>[
              tc.title,
              tc.arrange,
              tc.act,
              tc.assertExpected,
              tc.expectedErrorMessage,
            ]),
          ),
        );
      }
      tddSuites.add(
        _IndexedTddSuite(
          suiteRef: suiteRef,
          name: suite.name,
          targetObjectIdLower: suite.targetObjectId.trim().toLowerCase(),
          descriptionLower: suite.description.trim().isEmpty
              ? ''
              : suite.description.toLowerCase(),
          cases: cases,
        ),
      );
    }

    final gherkinScenarios = <_IndexedGherkinScenario>[];
    for (final ghFeature in feature.qaSpec.features) {
      final featureTitleLower = ghFeature.title.trim().isEmpty
          ? ''
          : ghFeature.title.toLowerCase();
      for (final scenario in ghFeature.scenarios) {
        final scnRef =
            scenario.code.trim().isNotEmpty &&
                scenario.code.trim().toUpperCase() != 'SCN'
            ? scenario.code.trim()
            : (ghFeature.code.trim().isNotEmpty
                  ? ghFeature.code.trim()
                  : scenario.id);
        final stepParts = <String>[
          scenario.title,
          for (final s in scenario.steps) ...<String>[s.text, s.docString],
        ];
        gherkinScenarios.add(
          _IndexedGherkinScenario(
            scnRef: scnRef,
            title: scenario.title,
            featureTitleLower: featureTitleLower,
            scenarioTitleLower: scenario.title.trim().isEmpty
                ? ''
                : scenario.title.toLowerCase(),
            fixtureIdsLower: <String>[
              for (final f in scenario.fixtureIds)
                if (f.trim().isNotEmpty) f.trim().toLowerCase(),
            ],
            businessRuleIdsLower: <String>[
              for (final r in scenario.businessRuleIds)
                if (r.trim().isNotEmpty) r.trim().toLowerCase(),
            ],
            screenIdsLower: <String>[
              for (final s in scenario.screenIds)
                if (s.trim().isNotEmpty) s.trim().toLowerCase(),
            ],
            headersLower: <String>{
              for (final h in scenario.examples.headers)
                if (h.trim().isNotEmpty) h.trim().toLowerCase(),
            },
            stepsBlobLower: _joinNonEmptyLower(stepParts),
          ),
        );
      }
    }

    return _FeatureDownstreamIndex._(
      featCode: featCode,
      statusLabel: statusLabel,
      activeRules: activeRules,
      screens: screens,
      fixtures: fixtures,
      tddSuites: tddSuites,
      gherkinScenarios: gherkinScenarios,
    );
  }

  final String featCode;
  final String statusLabel;
  final List<_IndexedRule> activeRules;
  final List<_IndexedScreen> screens;
  final List<_IndexedFixture> fixtures;
  final List<_IndexedTddSuite> tddSuites;
  final List<_IndexedGherkinScenario> gherkinScenarios;
}

/// Objet métier partagé par plusieurs features, présenté une seule fois.
@immutable
class SharedObjectGroup {
  const SharedObjectGroup._({
    required this.key,
    required this.name,
    required this.technicalName,
    required this.featureIds,
    required this.divergence,
    required this.impacts,
    required this.links,
  });

  /// Regroupe les objets de [summary] reliés entre eux, directement ou par une
  /// autre feature ; ceux à vérifier viennent en premier.
  static List<SharedObjectGroup> fromSummary(
    SpecForgeProject project,
    PortfolioCrossObjectSummary summary,
  ) {
    final reports = <(String, String), ObjectCrossFeatureReport>{
      for (final feature in project.allFeatures)
        for (final object in feature.businessObjects)
          if (summary.reportForFeature(feature.id)?.reportFor(object.id)
              case final report? when report.isSharedAcrossFeatures)
            (feature.id, object.id): report,
    };
    final visited = <(String, String)>{};
    final groups = <SharedObjectGroup>[];
    for (final start in reports.keys) {
      if (visited.contains(start)) continue;
      final members = <(String, String)>{};
      final pending = <(String, String)>[start];
      while (pending.isNotEmpty) {
        final member = pending.removeLast();
        final report = reports[member];
        if (report == null || !visited.add(member)) continue;
        members.add(member);
        for (final link in report.siblingLinks) {
          pending.add((link.featureId, link.siblingObjectId));
        }
      }
      // Ordre du portefeuille, quel que soit le sens du parcours.
      final ordered = reports.keys.where(members.contains);
      final first = reports[ordered.first]!;
      final impacts = <CrossFeatureDownstreamImpact>{};
      final links = <String, List<SiblingFeatureObjectLink>>{};
      var divergence = CrossFeatureDivergenceKind.identical;
      for (final member in ordered) {
        final report = reports[member]!;
        impacts.addAll(report.selfValidatedImpacts);
        for (final link in report.siblingLinks) {
          impacts.addAll(link.downstreamImpacts);
          links
              .putIfAbsent(
                '${member.$1}>${link.featureId}',
                () => <SiblingFeatureObjectLink>[],
              )
              .add(link);
          if (_severity(link.divergence) > _severity(divergence)) {
            divergence = link.divergence;
          }
        }
      }
      groups.add(
        SharedObjectGroup._(
          key: '${ordered.first.$1}-${ordered.first.$2}',
          name: first.objectName.trim().isEmpty
              ? first.technicalName
              : first.objectName,
          technicalName: first.technicalName,
          featureIds: List<String>.unmodifiable(
            <String>{for (final member in ordered) member.$1},
          ),
          divergence: divergence,
          impacts: List<CrossFeatureDownstreamImpact>.unmodifiable(impacts),
          links: links,
        ),
      );
    }
    final indexed = groups.indexed.toList()
      ..sort((a, b) {
        final byDivergence = _severity(
          b.$2.divergence,
        ).compareTo(_severity(a.$2.divergence));
        if (byDivergence != 0) return byDivergence;
        final byImpacts = b.$2.impacts.length.compareTo(a.$2.impacts.length);
        return byImpacts != 0 ? byImpacts : a.$1.compareTo(b.$1);
      });
    return <SharedObjectGroup>[for (final (_, group) in indexed) group];
  }

  static int _severity(CrossFeatureDivergenceKind kind) => switch (kind) {
    CrossFeatureDivergenceKind.identical => 0,
    CrossFeatureDivergenceKind.additive => 1,
    CrossFeatureDivergenceKind.behindSibling => 2,
    CrossFeatureDivergenceKind.breaking => 3,
  };

  /// Identifiant stable du groupe.
  final String key;

  /// Nom métier.
  final String name;

  /// Nom technique.
  final String technicalName;

  /// Features concernées, dans l'ordre du portefeuille.
  final List<String> featureIds;

  /// Écart le plus grave entre deux features.
  final CrossFeatureDivergenceKind divergence;

  /// Impacts signalés, sans doublon.
  final List<CrossFeatureDownstreamImpact> impacts;

  /// Liens entre features, indexés par `source>cible`.
  final Map<String, List<SiblingFeatureObjectLink>> links;

  /// Vrai si les versions diffèrent ou si un impact est signalé.
  bool get needsReview =>
      divergence != CrossFeatureDivergenceKind.identical || impacts.isNotEmpty;

  /// Écarts constatés depuis [fromFeatureId] vers [toFeatureId].
  List<SiblingFeatureObjectLink> linksBetween(
    String fromFeatureId,
    String toFeatureId,
  ) => links['$fromFeatureId>$toFeatureId'] ?? const [];
}
