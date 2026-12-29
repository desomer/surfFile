/// Cache réactif à invalidation stricte pour l'atelier « Objets métiers »
/// ([BusinessObjectsWorkspaceCache], [BusinessObjectSchemaValidationSummary],
/// [BusinessObjectSyncUpToDateStatus], [BusinessObjectsDiffSnapshot]).
///
/// Hébergé au niveau de [SpecForgeController] afin de survivre aux changements
/// d'étape du wizard tout en garantissant un rafraîchissement immédiat dès qu'un
/// objet métier, une baseline de synchro, une feature sœur, le catalogue Design
/// ou les préférences de modélisation changent.
library;

import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/value_object_spec.dart';
import '../widgets/spec_anomaly_dialog.dart';
import 'business_object_diff_analyzer.dart';
import 'cross_feature_object_analyzer.dart';
import 'exporters/spec_super_designer_exporter.dart';
import 'feature_object_sync_engine.dart';

/// Résumé immuable de la validation JSON Schema d'un [BusinessObjectSpec].
@immutable
class BusinessObjectSchemaValidationSummary {
  /// Construit un résumé immuable de validation JSON Schema.
  BusinessObjectSchemaValidationSummary({
    required this.isValid,
    required this.issueCount,
    List<SpecAnomalyCauseItem> anomalies = const <SpecAnomalyCauseItem>[],
  }) : anomalies = List<SpecAnomalyCauseItem>.unmodifiable(anomalies);

  /// Indique si le document de seed généré respecte le JSON Schema Draft 2020-12.
  final bool isValid;

  /// Nombre d'anomalies détectées.
  final int issueCount;

  /// Causes détaillées exploitables dans le dialogue d'anomalies.
  final List<SpecAnomalyCauseItem> anomalies;

  /// Résumé neutre lorsque la validation n'a pas encore abouti.
  static final BusinessObjectSchemaValidationSummary validEmpty =
      BusinessObjectSchemaValidationSummary(isValid: true, issueCount: 0);
}

/// Statuts pré-calculés de synchronisation 3-voies pour un objet métier.
@immutable
class BusinessObjectSyncUpToDateStatus {
  /// Construit un statut immuable de synchronisation 3-voies.
  const BusinessObjectSyncUpToDateStatus({
    this.isFeatureSyncedUpToDate = false,
    this.isDesignSyncedUpToDate = false,
    this.isPrimaryTargetSyncedUpToDate = false,
  });

  /// Vrai si la baseline Feature sœur de cet objet est à jour sans dérive.
  final bool isFeatureSyncedUpToDate;

  /// Vrai si la baseline Domaine Design de cet objet est à jour sans dérive.
  final bool isDesignSyncedUpToDate;

  /// Vrai si la cible principale du diff (`primaryReport`) est synchronisée et à jour.
  final bool isPrimaryTargetSyncedUpToDate;

  /// Statut par défaut (aucune synchronisation 3-voies confirmée).
  static const BusinessObjectSyncUpToDateStatus none =
      BusinessObjectSyncUpToDateStatus();
}

/// Résultat groupé des diffs multi-sources et des statuts de synchro 3-voies
/// pour tous les objets de la feature active.
@immutable
class BusinessObjectsDiffSnapshot {
  /// Construit un instantané immuable de diffs et de statuts de synchro.
  BusinessObjectsDiffSnapshot({
    Map<String, ObjectMultiSourceDiffBundle> bundles =
        const <String, ObjectMultiSourceDiffBundle>{},
    Map<String, BusinessObjectSyncUpToDateStatus> syncStatusByObjectId =
        const <String, BusinessObjectSyncUpToDateStatus>{},
  }) : bundles = Map<String, ObjectMultiSourceDiffBundle>.unmodifiable(bundles),
       syncStatusByObjectId =
           Map<String, BusinessObjectSyncUpToDateStatus>.unmodifiable(
             syncStatusByObjectId,
           );

  /// Bundles de diff multi-sources indexés par `object.id`.
  final Map<String, ObjectMultiSourceDiffBundle> bundles;

  /// Statuts de synchro 3-voies pré-calculés indexés par `object.id`.
  final Map<String, BusinessObjectSyncUpToDateStatus> syncStatusByObjectId;

  /// Instantané vide.
  static final BusinessObjectsDiffSnapshot empty =
      BusinessObjectsDiffSnapshot();
}

bool _listIdenticalElements<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!identical(a[i], b[i])) return false;
  }
  return true;
}

bool _mapIdenticalValues<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) || !identical(b[entry.key], entry.value)) {
      return false;
    }
  }
  return true;
}

/// Signature structurelle légère d'une feature pour la détection de changement
/// d'analyse inter-features (inclut objets, règles, UX, QA et statut).
class _CrossFeatureEntryKey {
  const _CrossFeatureEntryKey({
    required this.featureId,
    required this.code,
    required this.name,
    required this.status,
    required this.businessObjects,
    required this.businessRules,
    required this.uxSpec,
    required this.qaSpec,
  });

  final String featureId;
  final String code;
  final String name;
  final SpecPortfolioStatus status;
  final List<BusinessObjectSpec> businessObjects;
  final List<BusinessRuleSpec> businessRules;
  final Object uxSpec;
  final Object qaSpec;

  bool matches(_CrossFeatureEntryKey other) =>
      featureId == other.featureId &&
      code == other.code &&
      name == other.name &&
      status == other.status &&
      _listIdenticalElements(businessObjects, other.businessObjects) &&
      _listIdenticalElements(businessRules, other.businessRules) &&
      identical(uxSpec, other.uxSpec) &&
      identical(qaSpec, other.qaSpec);
}

class _CrossFeatureSignature {
  const _CrossFeatureSignature({
    required this.projectId,
    required this.activeFeatureId,
    required this.entries,
  });

  factory _CrossFeatureSignature.fromProject(SpecForgeProject project) {
    final entries = <_CrossFeatureEntryKey>[
      for (final f in project.allFeatures)
        if (f.effectiveStatus != SpecPortfolioStatus.archived)
          _CrossFeatureEntryKey(
            featureId: f.id,
            code: f.code,
            name: f.name,
            status: f.effectiveStatus,
            businessObjects: f.businessObjects,
            businessRules: f.businessRules,
            uxSpec: f.uxSpec,
            qaSpec: f.qaSpec,
          ),
    ];
    return _CrossFeatureSignature(
      projectId: project.id,
      activeFeatureId: project.activeFeatureId,
      entries: entries,
    );
  }

  final String projectId;
  final String activeFeatureId;
  final List<_CrossFeatureEntryKey> entries;

  bool matches(_CrossFeatureSignature? other) {
    if (other == null) return false;
    if (projectId != other.projectId ||
        activeFeatureId != other.activeFeatureId ||
        entries.length != other.entries.length) {
      return false;
    }
    for (var i = 0; i < entries.length; i++) {
      if (!entries[i].matches(other.entries[i])) return false;
    }
    return true;
  }
}

/// Signature structurelle légère pour les diffs multi-sources et synchro 3-voies.
class _DiffFeatureEntryKey {
  const _DiffFeatureEntryKey({
    required this.featureId,
    required this.code,
    required this.name,
    required this.status,
    required this.businessObjects,
    required this.syncBaselines,
  });

  final String featureId;
  final String code;
  final String name;
  final SpecPortfolioStatus status;
  final List<BusinessObjectSpec> businessObjects;
  final Map<String, FeatureObjectSyncBaseline> syncBaselines;

  bool matches(_DiffFeatureEntryKey other) =>
      featureId == other.featureId &&
      code == other.code &&
      name == other.name &&
      status == other.status &&
      _listIdenticalElements(businessObjects, other.businessObjects) &&
      _mapIdenticalValues(syncBaselines, other.syncBaselines);
}

class _DiffSignature {
  const _DiffSignature({
    required this.projectId,
    required this.activeFeatureId,
    required this.domainCatalog,
    required this.modelPreferences,
    required this.entries,
  });

  factory _DiffSignature.from({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    required BusinessObjectModelPreferences modelPreferences,
  }) {
    final entries = <_DiffFeatureEntryKey>[
      for (final f in project.allFeatures)
        if (f.effectiveStatus != SpecPortfolioStatus.archived)
          _DiffFeatureEntryKey(
            featureId: f.id,
            code: f.code,
            name: f.name,
            status: f.effectiveStatus,
            businessObjects: f.businessObjects,
            syncBaselines: f.objectSyncBaselines,
          ),
    ];
    return _DiffSignature(
      projectId: project.id,
      activeFeatureId: project.activeFeatureId,
      domainCatalog: domainCatalog,
      modelPreferences: modelPreferences,
      entries: entries,
    );
  }

  final String projectId;
  final String activeFeatureId;
  final DomainCatalog domainCatalog;
  final BusinessObjectModelPreferences modelPreferences;
  final List<_DiffFeatureEntryKey> entries;

  bool matches(_DiffSignature? other) {
    if (other == null) return false;
    if (projectId != other.projectId ||
        activeFeatureId != other.activeFeatureId ||
        !identical(domainCatalog, other.domainCatalog) ||
        modelPreferences != other.modelPreferences ||
        entries.length != other.entries.length) {
      return false;
    }
    for (var i = 0; i < entries.length; i++) {
      if (!entries[i].matches(other.entries[i])) return false;
    }
    return true;
  }
}

class _SchemaValidationSignature {
  const _SchemaValidationSignature({
    required this.projectId,
    required this.activeFeatureId,
    required this.businessObjects,
    required this.domainCatalog,
    required this.modelPreferences,
  });

  final String projectId;
  final String activeFeatureId;
  final List<BusinessObjectSpec> businessObjects;
  final DomainCatalog domainCatalog;
  final BusinessObjectModelPreferences modelPreferences;

  bool matches(_SchemaValidationSignature? other) =>
      other != null &&
      projectId == other.projectId &&
      activeFeatureId == other.activeFeatureId &&
      _listIdenticalElements(businessObjects, other.businessObjects) &&
      identical(domainCatalog, other.domainCatalog) &&
      modelPreferences == other.modelPreferences;
}

/// Cache réactif partagé pour les analyses coûteuses de l'étape « Objets métiers ».
///
/// Pour les features légères (`< asyncAttributeThreshold` attributs cumulés),
/// les résultats sont calculés synchroniquement et mis en cache immédiatement.
/// Au-delà de ce seuil, les analyses lourdes (validation JSON Schema, diffs
/// multi-sources, analyse inter-features) sont déportées dans un [Isolate] dédié
/// afin de ne jamais bloquer le thread UI à l'ouverture de l'étape.
class BusinessObjectsWorkspaceCache extends ChangeNotifier {
  /// Seuil d'attributs cumulés à partir duquel les calculs lourds sont déportés
  /// en arrière-plan via [Isolate.run].
  static const int asyncAttributeThreshold = 40;

  bool _disposed = false;

  // 1. Cache des Value Objects aplatis du workspace.
  DomainCatalog? _voCatalog;
  List<ValueObjectSpec> _voSpecs = const <ValueObjectSpec>[];
  Map<String, ValueObjectScope> _voScopes = const <String, ValueObjectScope>{};

  // 2. Cache de l'analyse inter-features.
  _CrossFeatureSignature? _crossSig;
  FeatureCrossObjectReport? _crossReport;
  _CrossFeatureSignature? _crossInFlightSig;
  int _crossGeneration = 0;

  // 3. Cache des diffs multi-sources + statuts synchro 3-voies.
  _DiffSignature? _diffSig;
  BusinessObjectsDiffSnapshot? _diffSnapshot;
  _DiffSignature? _diffInFlightSig;
  int _diffGeneration = 0;

  // 4. Cache de validation JSON Schema par objet métier.
  _SchemaValidationSignature? _schemaSig;
  Map<String, BusinessObjectSchemaValidationSummary>? _schemaValidations;
  _SchemaValidationSignature? _schemaInFlightSig;
  int _schemaGeneration = 0;

  /// Vrai lorsqu'au moins une analyse asynchrone est en cours.
  bool get hasPendingWork =>
      _crossInFlightSig != null ||
      _diffInFlightSig != null ||
      _schemaInFlightSig != null;

  /// Retourne le nombre total d'attributs cumulés sur la feature active.
  static int totalAttributeCountFor(SpecForgeProject project) {
    var total = 0;
    for (final obj in project.businessObjects) {
      total += obj.totalAttributeCount;
    }
    return total;
  }

  /// Résout et met en cache les Value Objects du workspace à partir de [catalog].
  ({List<ValueObjectSpec> specs, Map<String, ValueObjectScope> scopes})
  resolveValueObjects(DomainCatalog catalog) {
    if (identical(_voCatalog, catalog)) {
      return (specs: _voSpecs, scopes: _voScopes);
    }
    final resolved = _flattenValueObjects(catalog);
    _voCatalog = catalog;
    _voSpecs = resolved.specs;
    _voScopes = resolved.scopes;
    return resolved;
  }

  /// Résout le rapport inter-features pour la feature active de [project].
  ///
  /// Retourne immédiatement le rapport en cache si la signature structurelle
  /// correspond. Sur cache miss :
  /// - si la feature est légère (`< asyncAttributeThreshold` attributs) ou si
  ///   [allowAsync] vaut `false`, calcule synchroniquement ;
  /// - sinon déclenche un calcul dans un [Isolate] dédié, notifie les abonnés
  ///   à réception et retourne temporairement un rapport vide (non bloquant).
  FeatureCrossObjectReport resolveCrossReport(
    SpecForgeProject project, {
    bool allowAsync = true,
  }) {
    if (project.businessObjects.isEmpty) {
      return FeatureCrossObjectReport(featureId: project.activeFeatureId);
    }
    final sig = _CrossFeatureSignature.fromProject(project);
    if (sig.matches(_crossSig) && _crossReport != null) {
      return _crossReport!;
    }
    if (!allowAsync ||
        totalAttributeCountFor(project) < asyncAttributeThreshold) {
      final report = CrossFeatureObjectAnalyzer.analyzeFeature(project);
      _crossSig = sig;
      _crossReport = report;
      _crossInFlightSig = null;
      _crossGeneration++;
      return report;
    }
    if (!sig.matches(_crossInFlightSig)) {
      _crossInFlightSig = sig;
      final gen = ++_crossGeneration;
      unawaited(
        _runIsolateOrDirect(() => CrossFeatureObjectAnalyzer.analyzeFeature(project))
            .then((report) {
              if (_disposed || gen != _crossGeneration) return;
              _crossSig = sig;
              _crossReport = report;
              _crossInFlightSig = null;
              notifyListeners();
            }),
      );
    }
    return FeatureCrossObjectReport(featureId: project.activeFeatureId);
  }

  /// Résout les diffs multi-sources et les statuts de synchro 3-voies pour la
  /// feature active de [project].
  ///
  /// Sur cache hit, retourne immédiatement sans aucun calcul. Sur cache miss
  /// avec feature volumineuse (`>= asyncAttributeThreshold` attributs), déporte
  /// le calcul en [Isolate.run] et retourne temporairement un instantané vide.
  BusinessObjectsDiffSnapshot resolveDiffSnapshot({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    required BusinessObjectModelPreferences modelPreferences,
    bool allowAsync = true,
  }) {
    if (project.businessObjects.isEmpty) {
      return BusinessObjectsDiffSnapshot.empty;
    }
    final sig = _DiffSignature.from(
      project: project,
      domainCatalog: domainCatalog,
      modelPreferences: modelPreferences,
    );
    if (sig.matches(_diffSig) && _diffSnapshot != null) {
      return _diffSnapshot!;
    }
    if (!allowAsync ||
        totalAttributeCountFor(project) < asyncAttributeThreshold) {
      final snap = _computeDiffSnapshot(
        project: project,
        domainCatalog: domainCatalog,
        modelPreferences: modelPreferences,
      );
      _diffSig = sig;
      _diffSnapshot = snap;
      _diffInFlightSig = null;
      _diffGeneration++;
      return snap;
    }
    if (!sig.matches(_diffInFlightSig)) {
      _diffInFlightSig = sig;
      final gen = ++_diffGeneration;
      unawaited(
        _runIsolateOrDirect(
          () => _computeDiffSnapshot(
            project: project,
            domainCatalog: domainCatalog,
            modelPreferences: modelPreferences,
          ),
        ).then((snap) {
          if (_disposed || gen != _diffGeneration) return;
          _diffSig = sig;
          _diffSnapshot = snap;
          _diffInFlightSig = null;
          notifyListeners();
        }),
      );
    }
    return BusinessObjectsDiffSnapshot.empty;
  }

  /// Résout la validation JSON Schema (badge `Valide` / anomalies) pour tous
  /// les objets métiers de la feature active.
  ///
  /// Retourne `null` lorsque la validation asynchrone est en cours sur une
  /// feature volumineuse (permettant d'afficher l'arbre sans attendre la
  /// génération des schémas/seeds de tous les objets).
  Map<String, BusinessObjectSchemaValidationSummary>? resolveSchemaValidations({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    required BusinessObjectModelPreferences modelPreferences,
    bool allowAsync = true,
  }) {
    if (project.businessObjects.isEmpty) {
      return const <String, BusinessObjectSchemaValidationSummary>{};
    }
    final sig = _SchemaValidationSignature(
      projectId: project.id,
      activeFeatureId: project.activeFeatureId,
      businessObjects: project.businessObjects,
      domainCatalog: domainCatalog,
      modelPreferences: modelPreferences,
    );
    if (sig.matches(_schemaSig) && _schemaValidations != null) {
      return _schemaValidations!;
    }
    final vos = resolveValueObjects(domainCatalog);
    if (!allowAsync ||
        totalAttributeCountFor(project) < asyncAttributeThreshold) {
      final results = _computeSchemaValidations(
        project: project,
        modelPreferences: modelPreferences,
        valueObjects: vos.specs,
        valueObjectScopes: vos.scopes,
      );
      _schemaSig = sig;
      _schemaValidations = results;
      _schemaInFlightSig = null;
      _schemaGeneration++;
      return results;
    }
    if (!sig.matches(_schemaInFlightSig)) {
      _schemaInFlightSig = sig;
      final gen = ++_schemaGeneration;
      final specsCopy = vos.specs;
      final scopesCopy = vos.scopes;
      unawaited(
        _runIsolateOrDirect(
          () => _computeSchemaValidations(
            project: project,
            modelPreferences: modelPreferences,
            valueObjects: specsCopy,
            valueObjectScopes: scopesCopy,
          ),
        ).then((results) {
          if (_disposed || gen != _schemaGeneration) return;
          _schemaSig = sig;
          _schemaValidations = results;
          _schemaInFlightSig = null;
          notifyListeners();
        }),
      );
    }
    return null;
  }

  /// Vide explicitement tous les caches (ex. changement de workspace ou hot reload).
  void clear() {
    _voCatalog = null;
    _voSpecs = const <ValueObjectSpec>[];
    _voScopes = const <String, ValueObjectScope>{};
    _crossSig = null;
    _crossReport = null;
    _crossInFlightSig = null;
    _crossGeneration++;
    _diffSig = null;
    _diffSnapshot = null;
    _diffInFlightSig = null;
    _diffGeneration++;
    _schemaSig = null;
    _schemaValidations = null;
    _schemaInFlightSig = null;
    _schemaGeneration++;
  }

  @override
  void dispose() {
    _disposed = true;
    clear();
    super.dispose();
  }

  static Future<T> _runIsolateOrDirect<T>(T Function() computation) async {
    try {
      return await Isolate.run(computation);
    } on Object {
      return computation();
    }
  }

  static ({List<ValueObjectSpec> specs, Map<String, ValueObjectScope> scopes})
  _flattenValueObjects(DomainCatalog catalog) {
    final specs = <ValueObjectSpec>[];
    final scopes = <String, ValueObjectScope>{};
    final seenIds = <String>{};
    final seenTech = <String>{};
    for (final vo in catalog.sharedValueObjects) {
      if (seenIds.add(vo.id) && seenTech.add(vo.technicalName.toLowerCase())) {
        specs.add(vo);
        scopes[vo.id] = ValueObjectScope.shared;
      }
    }
    for (final domain in catalog.domains) {
      for (final vo in domain.valueObjects) {
        if (seenIds.add(vo.id) && seenTech.add(vo.technicalName.toLowerCase())) {
          specs.add(vo);
          scopes[vo.id] = ValueObjectScope.domain;
        }
      }
    }
    return (
      specs: List<ValueObjectSpec>.unmodifiable(specs),
      scopes: Map<String, ValueObjectScope>.unmodifiable(scopes),
    );
  }

  static BusinessObjectsDiffSnapshot _computeDiffSnapshot({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    required BusinessObjectModelPreferences modelPreferences,
  }) {
    final detailed = BusinessObjectDiffAnalyzer.analyzeActiveFeatureDetailed(
      project: project,
      domainCatalog: domainCatalog,
    );
    final bundles = detailed.bundles;
    final projectedDesignCandidates = detailed.projectedDesignCandidates;

    final syncStatuses = <String, BusinessObjectSyncUpToDateStatus>{};
    for (final obj in project.businessObjects) {
      final syncBase = project.activeFeature.syncBaselineFor(obj.id);
      if (syncBase == null) {
        syncStatuses[obj.id] = BusinessObjectSyncUpToDateStatus.none;
        continue;
      }
      final bundle = bundles[obj.id];

      // 1. Statut synchro Feature sœur (si la baseline pointe sur une Feature).
      var isFeatureUpToDate = false;
      if (syncBase.sourceKind == ObjectSyncSourceKind.feature &&
          syncBase.sourceFeatureId.trim().isNotEmpty) {
        final matchedSiblingId = syncBase.sourceFeatureId.trim();
        isFeatureUpToDate = FeatureObjectSyncEngine.isSyncedUpToDateWithSource(
          project: project,
          objectId: obj.id,
          sourceKind: ObjectSyncSourceKind.feature,
          sourceFeatureId: matchedSiblingId,
          catalog: domainCatalog,
          modelPreferences: modelPreferences,
          precomputedDomainCandidates: projectedDesignCandidates,
        );
      }

      // 2. Statut synchro Domaine Design (si la baseline pointe sur Design).
      var isDesignUpToDate = false;
      if (syncBase.sourceKind == ObjectSyncSourceKind.designDomain &&
          syncBase.sourceDomainId.trim().isNotEmpty) {
        isDesignUpToDate = FeatureObjectSyncEngine.isSyncedUpToDateWithSource(
          project: project,
          objectId: obj.id,
          sourceKind: ObjectSyncSourceKind.designDomain,
          sourceDomainId: syncBase.sourceDomainId,
          catalog: domainCatalog,
          modelPreferences: modelPreferences,
          precomputedDomainCandidates: projectedDesignCandidates,
        );
      }

      // 3. Statut synchro pour la cible principale du diff (inspecteur).
      var isPrimaryUpToDate = false;
      final primaryTarget = bundle?.primaryReport?.target;
      if (primaryTarget != null) {
        switch (primaryTarget.kind) {
          case ObjectDiffReferenceKind.siblingFeature:
            if (syncBase.sourceKind == ObjectSyncSourceKind.feature &&
                syncBase.sourceFeatureId.trim() ==
                    (primaryTarget.featureId ?? '').trim()) {
              isPrimaryUpToDate = isFeatureUpToDate;
            }
          case ObjectDiffReferenceKind.designDomain:
            if (syncBase.sourceKind == ObjectSyncSourceKind.designDomain &&
                syncBase.sourceDomainId.trim() ==
                    (primaryTarget.domainId ?? '').trim()) {
              isPrimaryUpToDate = isDesignUpToDate;
            }
          case ObjectDiffReferenceKind.syncBaseline:
            if (primaryTarget.domainId != null &&
                syncBase.sourceKind == ObjectSyncSourceKind.designDomain &&
                syncBase.sourceDomainId.trim() ==
                    primaryTarget.domainId!.trim()) {
              isPrimaryUpToDate = isDesignUpToDate;
            } else if (primaryTarget.featureId != null &&
                syncBase.sourceKind == ObjectSyncSourceKind.feature &&
                syncBase.sourceFeatureId.trim() ==
                    primaryTarget.featureId!.trim()) {
              isPrimaryUpToDate = isFeatureUpToDate;
            }
        }
      }

      syncStatuses[obj.id] = BusinessObjectSyncUpToDateStatus(
        isFeatureSyncedUpToDate: isFeatureUpToDate,
        isDesignSyncedUpToDate: isDesignUpToDate,
        isPrimaryTargetSyncedUpToDate: isPrimaryUpToDate,
      );
    }

    return BusinessObjectsDiffSnapshot(
      bundles: bundles,
      syncStatusByObjectId: syncStatuses,
    );
  }

  static Map<String, BusinessObjectSchemaValidationSummary>
  _computeSchemaValidations({
    required SpecForgeProject project,
    required BusinessObjectModelPreferences modelPreferences,
    required List<ValueObjectSpec> valueObjects,
    required Map<String, ValueObjectScope> valueObjectScopes,
  }) {
    final resolvedAliases = SpecSuperDesignerExporter.resolveRepositoryAliases(
      project,
    );
    final results = <String, BusinessObjectSchemaValidationSummary>{};
    for (final obj in project.businessObjects) {
      final alias = resolvedAliases[obj.id];
      try {
        final preview =
            SpecSuperDesignerExporter.buildRepositoryPreviewWithValidation(
              project,
              obj,
              modelPreferencesOverride: modelPreferences,
              valueObjects: valueObjects,
              valueObjectScopes: valueObjectScopes,
              aliasOverride: alias,
              resolvedAliases: resolvedAliases,
            );
        final validation = preview.validation;
        if (validation.isValid) {
          results[obj.id] = BusinessObjectSchemaValidationSummary.validEmpty;
        } else {
          results[obj.id] = BusinessObjectSchemaValidationSummary(
            isValid: false,
            issueCount: validation.issues.length,
            anomalies: <SpecAnomalyCauseItem>[
              for (final issue in validation.issues)
                SpecAnomalyCauseItem(
                  code: '${issue.instancePath} · ${issue.keyword}',
                  title: 'Violation sur ${issue.instancePath}',
                  description: issue.message,
                  suggestion:
                      'Vérifiez les contraintes JSON Schema ou la valeur d’exemple associée à cet attribut.',
                ),
            ],
          );
        }
      } on FormatException catch (e) {
        results[obj.id] = BusinessObjectSchemaValidationSummary(
          isValid: false,
          issueCount: 1,
          anomalies: <SpecAnomalyCauseItem>[
            SpecAnomalyCauseItem(
              code: alias ?? SpecSuperDesignerExporter.repoAliasFor(obj),
              title: 'JSON Schema invalide',
              description: e.message,
              suggestion:
                  'Corrigez le type, l’expression régulière ou les bornes définies sur les attributs de cet objet.',
            ),
          ],
        );
      }
    }
    return Map<String, BusinessObjectSchemaValidationSummary>.unmodifiable(
      results,
    );
  }
}
