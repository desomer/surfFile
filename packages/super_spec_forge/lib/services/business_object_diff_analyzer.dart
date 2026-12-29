/// Analyseur pur et déterministe d'écarts multi-sources pour les objets métiers
/// ([BusinessObjectDiffAnalyzer], [ObjectMultiSourceDiffBundle],
/// [BusinessObjectDiffReport], [AttributeDiffEntry], [FieldPropertyDiff],
/// [RelationDiffEntry], [LifecycleDiffEntry], [ObjectDiffReferenceTarget]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/domain_catalog.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import 'feature_object_sync_engine.dart';
import 'spec_design_promoter.dart';

/// Catégorie de source de référence face à laquelle un [BusinessObjectSpec] est comparé.
enum ObjectDiffReferenceKind {
  /// Empreinte capturée lors du dernier import ou de la dernière synchronisation.
  syncBaseline('Baseline Sync'),

  /// Autre Feature active (non archivée) du même portefeuille projet.
  siblingFeature('Feature sœur'),

  /// Domaine applicatif actif de l'espace Design.
  designDomain('Domaine applicatif Design');

  /// Construit une catégorie de cible de comparaison.
  const ObjectDiffReferenceKind(this.label);

  /// Libellé lisible en français affiché dans les sélecteurs et badges.
  final String label;
}

/// Cible de référence résolue et normalisée permettant de comparer un objet métier courant.
@immutable
class ObjectDiffReferenceTarget {
  /// Crée une cible immuable de référence de comparaison.
  const ObjectDiffReferenceTarget({
    required this.key,
    required this.kind,
    required this.label,
    required this.shortBadgePrefix,
    this.featureId,
    this.featureCode,
    this.featureStatus,
    this.domainId,
    this.domainName,
    this.designEntryId,
    this.designContractType,
    this.syncedAt,
    required this.referenceObject,
  });

  /// Clé unique et stable identifiant la cible (ex. `baseline:obj_cmd`, `feature:f1:obj_cmd`, `design:d1:e1`).
  final String key;

  /// Nature de la source de référence ([ObjectDiffReferenceKind]).
  final ObjectDiffReferenceKind kind;

  /// Libellé complet concis en français (ex. `Baseline · FEAT-01`, `FEAT-01 · Parc véhicules`, `Design · Facturation`).
  final String label;

  /// Préfixe compact pour les pastilles (ex. `Sync`, `FEAT-01`, `Design · Facturation`).
  final String shortBadgePrefix;

  /// Identifiant de la Feature de référence le cas échéant.
  final String? featureId;

  /// Code court de la Feature de référence (ex. `FEAT-01`) le cas échéant.
  final String? featureCode;

  /// Statut effectif de la Feature de référence dans le portefeuille le cas échéant.
  final SpecPortfolioStatus? featureStatus;

  /// Identifiant du domaine fonctionnel Design de référence le cas échéant.
  final String? domainId;

  /// Nom affiché du domaine fonctionnel Design de référence le cas échéant.
  final String? domainName;

  /// Identifiant de l'entrée dans `DomainContracts` le cas échéant.
  final String? designEntryId;

  /// Type DSL du contrat Design (`model`, `component`, `part`, etc.) le cas échéant.
  final String? designContractType;

  /// Horodatage UTC de synchronisation lorsque [kind] vaut [ObjectDiffReferenceKind.syncBaseline].
  final DateTime? syncedAt;

  /// Objet métier de référence projeté au format Spec avec références normalisées pour la comparaison.
  final BusinessObjectSpec referenceObject;

  /// Indique si la cible correspond à une Feature au statut validé ([SpecPortfolioStatus.validated]).
  bool get isValidatedFeature => featureStatus == SpecPortfolioStatus.validated;

  /// Retourne une copie modifiée de cette cible de référence.
  ObjectDiffReferenceTarget copyWith({
    String? key,
    ObjectDiffReferenceKind? kind,
    String? label,
    String? shortBadgePrefix,
    String? featureId,
    bool clearFeatureId = false,
    String? featureCode,
    bool clearFeatureCode = false,
    SpecPortfolioStatus? featureStatus,
    bool clearFeatureStatus = false,
    String? domainId,
    bool clearDomainId = false,
    String? domainName,
    bool clearDomainName = false,
    String? designEntryId,
    bool clearDesignEntryId = false,
    String? designContractType,
    bool clearDesignContractType = false,
    DateTime? syncedAt,
    bool clearSyncedAt = false,
    BusinessObjectSpec? referenceObject,
  }) => ObjectDiffReferenceTarget(
    key: key ?? this.key,
    kind: kind ?? this.kind,
    label: label ?? this.label,
    shortBadgePrefix: shortBadgePrefix ?? this.shortBadgePrefix,
    featureId: clearFeatureId ? null : (featureId ?? this.featureId),
    featureCode: clearFeatureCode ? null : (featureCode ?? this.featureCode),
    featureStatus: clearFeatureStatus
        ? null
        : (featureStatus ?? this.featureStatus),
    domainId: clearDomainId ? null : (domainId ?? this.domainId),
    domainName: clearDomainName ? null : (domainName ?? this.domainName),
    designEntryId: clearDesignEntryId
        ? null
        : (designEntryId ?? this.designEntryId),
    designContractType: clearDesignContractType
        ? null
        : (designContractType ?? this.designContractType),
    syncedAt: clearSyncedAt ? null : (syncedAt ?? this.syncedAt),
    referenceObject: referenceObject ?? this.referenceObject,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ObjectDiffReferenceTarget &&
          other.key == key &&
          other.kind == kind &&
          other.label == label &&
          other.shortBadgePrefix == shortBadgePrefix &&
          other.featureId == featureId &&
          other.featureCode == featureCode &&
          other.featureStatus == featureStatus &&
          other.domainId == domainId &&
          other.domainName == domainName &&
          other.designEntryId == designEntryId &&
          other.designContractType == designContractType &&
          other.syncedAt == syncedAt &&
          other.referenceObject == referenceObject;

  @override
  int get hashCode => Object.hash(
    key,
    kind,
    label,
    shortBadgePrefix,
    featureId,
    featureCode,
    featureStatus,
    domainId,
    domainName,
    designEntryId,
    designContractType,
    syncedAt,
    referenceObject,
  );
}

/// Statut unitaire de comparaison d'un attribut, d'une relation ou d'un élément de cycle de vie.
enum AttributeDiffKind {
  /// Élément strictement équivalent à la référence.
  unchanged('Identique', '='),

  /// Élément présent dans l'objet courant mais absent de la référence.
  added('Nouveau', '+'),

  /// Élément présent des deux côtés mais dont au moins une propriété directe diffère.
  modified('Modifié', '~'),

  /// Élément présent dans la référence mais absent de l'objet courant.
  removed('Non repris', '-');

  /// Construit une nature d'écart.
  const AttributeDiffKind(this.label, this.symbol);

  /// Libellé court en français (`Identique`, `Nouveau`, `Modifié`, `Non repris`).
  final String label;

  /// Symbole compact (`=`, `+`, `~`, `-`).
  final String symbol;

  /// Vrai dès que le statut diffère de [AttributeDiffKind.unchanged].
  bool get hasDifference => this != AttributeDiffKind.unchanged;
}

/// Écart unitaire constaté sur une propriété d'objet ou d'attribut (`avant → après`).
@immutable
class FieldPropertyDiff {
  /// Crée un écart immuable sur une propriété.
  const FieldPropertyDiff({
    required this.propertyLabel,
    required this.beforeValue,
    required this.afterValue,
    this.isContractual = true,
  });

  /// Libellé français de la propriété (`Nom`, `Type`, `Tableau`, `Obligatoire`, `Nullable`, `Unique`, `Valeur par défaut`, `Énumération`, `Contraintes JSON Schema`, `Cible de référence`, `Lignes max`, `Description`, etc.).
  final String propertyLabel;

  /// Valeur formatée dans l'objet de référence (`avant`).
  final String beforeValue;

  /// Valeur formatée dans l'objet courant (`après`).
  final String afterValue;

  /// Vrai s'il s'agit d'un changement structurel/contractuel, `false` pour une modification purement descriptive.
  final bool isContractual;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FieldPropertyDiff &&
          other.propertyLabel == propertyLabel &&
          other.beforeValue == beforeValue &&
          other.afterValue == afterValue &&
          other.isContractual == isContractual;

  @override
  int get hashCode =>
      Object.hash(propertyLabel, beforeValue, afterValue, isContractual);
}

/// Entrée hiérarchique décrivant l'écart d'un [BusinessAttribute] (et de ses sous-attributs éventuels).
@immutable
class AttributeDiffEntry {
  /// Crée une entrée immuable d'écart d'attribut.
  AttributeDiffEntry({
    required this.kind,
    List<String> currentAttributePath = const <String>[],
    required List<String> namePath,
    this.referenceAttribute,
    this.currentAttribute,
    List<FieldPropertyDiff> propertyDiffs = const <FieldPropertyDiff>[],
    List<AttributeDiffEntry> children = const <AttributeDiffEntry>[],
  }) : currentAttributePath = List<String>.unmodifiable(currentAttributePath),
       namePath = List<String>.unmodifiable(namePath),
       propertyDiffs = List<FieldPropertyDiff>.unmodifiable(propertyDiffs),
       children = List<AttributeDiffEntry>.unmodifiable(children);

  /// Statut d'écart direct de cet attribut ([AttributeDiffKind]).
  final AttributeDiffKind kind;

  /// Chemin des identifiants `BusinessAttribute.id` dans `currentObject` (vide lorsque [kind] vaut [AttributeDiffKind.removed]).
  final List<String> currentAttributePath;

  /// Chemin des noms d'attributs depuis la racine (ex. `['adresse', 'codePostal']`).
  final List<String> namePath;

  /// Attribut correspondant dans l'objet de référence (`null` si [AttributeDiffKind.added]).
  final BusinessAttribute? referenceAttribute;

  /// Attribut correspondant dans l'objet courant (`null` si [AttributeDiffKind.removed]).
  final BusinessAttribute? currentAttribute;

  /// Changements directs sur les propriétés propres à cet attribut.
  final List<FieldPropertyDiff> propertyDiffs;

  /// Écarts récursifs des sous-attributs lorsque l'attribut est un sous-objet (`object`).
  final List<AttributeDiffEntry> children;

  /// Nom technique de l'attribut courant (ou de référence s'il est non repris).
  String get name => (currentAttribute ?? referenceAttribute)?.name ?? '';

  /// Chemin pointé lisible depuis la racine de l'objet (ex. `adresse.codePostal`).
  String get displayPath => namePath.join('.');

  /// Résumé concis de type façon DSL (ex. `string!`, `number[]`, `Sous-objet`).
  String get typeSummary {
    final attr = currentAttribute ?? referenceAttribute;
    if (attr == null) return '';
    final String baseType;
    switch (attr.type) {
      case BusinessAttributeType.object:
        baseType = 'Sous-objet';
      case BusinessAttributeType.reference:
        final ref = attr.referenceObjectId.trim();
        baseType = ref.isNotEmpty ? 'ref($ref)' : 'ref';
      case BusinessAttributeType.valueObject:
        final vo = attr.valueObjectId.trim();
        baseType = vo.isNotEmpty ? 'vo($vo)' : 'vo';
      default:
        baseType = attr.type.dslKeyword;
    }
    final arraySuffix = attr.isArray ? '[]' : '';
    final reqSuffix = attr.required
        ? '!'
        : (attr.nullable ? '?' : '');
    return '$baseType$arraySuffix$reqSuffix';
  }

  /// Vrai si cet attribut ou au moins l'un de ses descendants présente une différence.
  bool get hasSubtreeChanges =>
      kind.hasDifference || children.any((c) => c.hasSubtreeChanges);

  /// Résumé lisible en français destiné aux infobulles de l'arbre et de l'inspecteur.
  String get tooltipSummary {
    switch (kind) {
      case AttributeDiffKind.added:
        return 'Nouvel attribut ajouté dans cette feature';
      case AttributeDiffKind.removed:
        return 'Attribut présent dans la référence mais non repris dans cette feature';
      case AttributeDiffKind.modified:
        if (propertyDiffs.isNotEmpty) {
          final details = propertyDiffs
              .map(
                (d) =>
                    '${d.propertyLabel} (${d.beforeValue} → ${d.afterValue})',
              )
              .join(', ');
          return 'Modifié : $details';
        }
        if (children.any((c) => c.hasSubtreeChanges)) {
          return 'Sous-objet dont des champs enfants ont été modifiés';
        }
        return 'Attribut modifié';
      case AttributeDiffKind.unchanged:
        if (children.any((c) => c.hasSubtreeChanges)) {
          return 'Sous-objet dont des champs enfants ont été modifiés';
        }
        return 'Identique à la référence';
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AttributeDiffEntry &&
          other.kind == kind &&
          listEquals(other.currentAttributePath, currentAttributePath) &&
          listEquals(other.namePath, namePath) &&
          other.referenceAttribute == referenceAttribute &&
          other.currentAttribute == currentAttribute &&
          listEquals(other.propertyDiffs, propertyDiffs) &&
          listEquals(other.children, children);

  @override
  int get hashCode => Object.hash(
    kind,
    Object.hashAll(currentAttributePath),
    Object.hashAll(namePath),
    referenceAttribute,
    currentAttribute,
    Object.hashAll(propertyDiffs),
    Object.hashAll(children),
  );
}

/// Écart constaté sur une relation sortante ([BusinessRelation]) d'un objet métier.
@immutable
class RelationDiffEntry {
  /// Crée une entrée immuable d'écart de relation.
  const RelationDiffEntry({
    required this.kind,
    this.referenceRelation,
    this.currentRelation,
    required this.summary,
  });

  /// Statut d'écart de la relation ([AttributeDiffKind]).
  final AttributeDiffKind kind;

  /// Relation dans l'objet de référence (`null` si ajoutée).
  final BusinessRelation? referenceRelation;

  /// Relation dans l'objet courant (`null` si non reprise).
  final BusinessRelation? currentRelation;

  /// Description synthétique en français de l'état ou de l'écart de la relation.
  final String summary;

  /// Nom du champ relationnel concerné.
  String get name => (currentRelation ?? referenceRelation)?.name ?? '';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RelationDiffEntry &&
          other.kind == kind &&
          other.referenceRelation == referenceRelation &&
          other.currentRelation == currentRelation &&
          other.summary == summary;

  @override
  int get hashCode =>
      Object.hash(kind, referenceRelation, currentRelation, summary);
}

/// Écart constaté sur un état ou une transition du cycle de vie d'un objet métier.
@immutable
class LifecycleDiffEntry {
  /// Crée une entrée immuable d'écart de cycle de vie.
  const LifecycleDiffEntry({
    required this.kind,
    required this.itemKind,
    required this.name,
    required this.summary,
  });

  /// Statut d'écart ([AttributeDiffKind]).
  final AttributeDiffKind kind;

  /// Catégorie d'élément du cycle de vie (`État` ou `Transition`).
  final String itemKind;

  /// Nom ou clé lisible de l'état ou de la transition.
  final String name;

  /// Résumé lisible en français de la différence constatée.
  final String summary;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LifecycleDiffEntry &&
          other.kind == kind &&
          other.itemKind == itemKind &&
          other.name == name &&
          other.summary == summary;

  @override
  int get hashCode => Object.hash(kind, itemKind, name, summary);
}

/// Rapport complet et immuable de comparaison d'un [BusinessObjectSpec] face à une [ObjectDiffReferenceTarget].
@immutable
class BusinessObjectDiffReport {
  /// Crée un rapport immuable d'écarts d'objet métier.
  factory BusinessObjectDiffReport({
    required String objectId,
    required BusinessObjectSpec currentObject,
    required ObjectDiffReferenceTarget target,
    List<FieldPropertyDiff> metadataDiffs = const <FieldPropertyDiff>[],
    List<AttributeDiffEntry> attributes = const <AttributeDiffEntry>[],
    List<RelationDiffEntry> relations = const <RelationDiffEntry>[],
    List<LifecycleDiffEntry> lifecycle = const <LifecycleDiffEntry>[],
    Map<String, AttributeDiffEntry>? byAttributePathKey,
    int? addedCount,
    int? modifiedCount,
    int? removedCount,
  }) {
    final frozenMetadata = List<FieldPropertyDiff>.unmodifiable(metadataDiffs);
    final frozenAttributes = List<AttributeDiffEntry>.unmodifiable(attributes);
    final frozenRelations = List<RelationDiffEntry>.unmodifiable(relations);
    final frozenLifecycle = List<LifecycleDiffEntry>.unmodifiable(lifecycle);

    final index = <String, AttributeDiffEntry>{};
    var computedAdded = 0;
    var computedModified = 0;
    var computedRemoved = 0;

    void walk(List<AttributeDiffEntry> entries) {
      for (final entry in entries) {
        if (entry.currentAttributePath.isNotEmpty) {
          index[entry.currentAttributePath.join('/')] = entry;
        }
        switch (entry.kind) {
          case AttributeDiffKind.added:
            computedAdded++;
          case AttributeDiffKind.modified:
            if (entry.propertyDiffs.isNotEmpty) {
              computedModified++;
            }
          case AttributeDiffKind.removed:
            computedRemoved++;
          case AttributeDiffKind.unchanged:
            break;
        }
        if (entry.children.isNotEmpty) {
          walk(entry.children);
        }
      }
    }

    walk(frozenAttributes);

    return BusinessObjectDiffReport._(
      objectId: objectId,
      currentObject: currentObject,
      target: target,
      metadataDiffs: frozenMetadata,
      attributes: frozenAttributes,
      relations: frozenRelations,
      lifecycle: frozenLifecycle,
      byAttributePathKey: Map<String, AttributeDiffEntry>.unmodifiable(
        byAttributePathKey ?? index,
      ),
      addedCount: addedCount ?? computedAdded,
      modifiedCount: modifiedCount ?? computedModified,
      removedCount: removedCount ?? computedRemoved,
    );
  }

  const BusinessObjectDiffReport._({
    required this.objectId,
    required this.currentObject,
    required this.target,
    required this.metadataDiffs,
    required this.attributes,
    required this.relations,
    required this.lifecycle,
    required this.byAttributePathKey,
    required this.addedCount,
    required this.modifiedCount,
    required this.removedCount,
  });

  /// Identifiant de l'objet métier courant.
  final String objectId;

  /// Spécification courante de l'objet métier évalué.
  final BusinessObjectSpec currentObject;

  /// Cible de référence face à laquelle la comparaison a été effectuée.
  final ObjectDiffReferenceTarget target;

  /// Écarts sur les métadonnées racines de l'objet (`name`, `technicalName`, `aggregateRoot`, `description`).
  final List<FieldPropertyDiff> metadataDiffs;

  /// Arborescence complète des entrées d'écarts d'attributs.
  final List<AttributeDiffEntry> attributes;

  /// Écarts sur les relations sortantes de l'objet.
  final List<RelationDiffEntry> relations;

  /// Écarts sur les états et transitions du cycle de vie.
  final List<LifecycleDiffEntry> lifecycle;

  /// Index en O(1) des entrées d'attributs courants par chemin `currentAttributePath.join('/')`.
  final Map<String, AttributeDiffEntry> byAttributePathKey;

  /// Nombre total d'attributs ajoutés (`+`), incluant les sous-attributs imbriqués.
  final int addedCount;

  /// Nombre total d'attributs modifiés (`~`) portant au moins un changement direct de propriété.
  final int modifiedCount;

  /// Nombre total d'attributs non repris (`-`), incluant les sous-attributs imbriqués.
  final int removedCount;

  /// Vrai lorsqu'aucun attribut, métadonnée, relation ni cycle de vie ne diffère de la référence.
  bool get isIdentical =>
      addedCount == 0 &&
      modifiedCount == 0 &&
      removedCount == 0 &&
      metadataDiffs.isEmpty &&
      relations.every((r) => !r.kind.hasDifference) &&
      lifecycle.every((l) => !l.kind.hasDifference);

  /// Libellé compact de delta destiné aux pastilles d'en-tête (`=`, `Δ +2 · ~1`, `Δ métadonnées`).
  String get compactDeltaLabel {
    if (isIdentical) return '=';
    final parts = <String>[
      if (addedCount > 0) '+$addedCount',
      if (modifiedCount > 0) '~$modifiedCount',
      if (removedCount > 0) '-$removedCount',
    ];
    if (parts.isEmpty) return 'Δ métadonnées';
    return 'Δ ${parts.join(' · ')}';
  }

  /// Libellé détaillé en français décrivant les compteurs d'écarts.
  String get detailedDeltaLabel {
    if (isIdentical) return 'Identique';
    final parts = <String>[
      if (addedCount > 0) '+$addedCount ajout(s)',
      if (modifiedCount > 0) '~$modifiedCount modifié(s)',
      if (removedCount > 0) '-$removedCount non repris',
    ];
    if (parts.isNotEmpty) return parts.join(', ');
    final relDiffs = relations.where((r) => r.kind.hasDifference).length;
    final lcDiffs = lifecycle.where((l) => l.kind.hasDifference).length;
    final extra = <String>[
      if (metadataDiffs.isNotEmpty) '${metadataDiffs.length} métadonnée(s)',
      if (relDiffs > 0) '$relDiffs relation(s)',
      if (lcDiffs > 0) '$lcDiffs élément(s) de cycle de vie',
    ];
    return extra.isEmpty
        ? 'Métadonnées modifiées'
        : 'Modifié : ${extra.join(', ')}';
  }

  /// Recherche en O(1) l'entrée d'écart correspondant au chemin d'identifiants [attributePath].
  AttributeDiffEntry? entryForAttributePath(List<String> attributePath) =>
      attributePath.isEmpty ? null : byAttributePathKey[attributePath.join('/')];

  /// Liste aplatie de tous les attributs non repris (`-`) avec leur [AttributeDiffEntry.displayPath].
  List<AttributeDiffEntry> get removedAttributes {
    final removed = <AttributeDiffEntry>[];
    void collect(List<AttributeDiffEntry> entries) {
      for (final entry in entries) {
        if (entry.kind == AttributeDiffKind.removed) {
          removed.add(entry);
        }
        if (entry.children.isNotEmpty) {
          collect(entry.children);
        }
      }
    }

    collect(attributes);
    return List<AttributeDiffEntry>.unmodifiable(removed);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BusinessObjectDiffReport &&
          other.objectId == objectId &&
          other.currentObject == currentObject &&
          other.target == target &&
          listEquals(other.metadataDiffs, metadataDiffs) &&
          listEquals(other.attributes, attributes) &&
          listEquals(other.relations, relations) &&
          listEquals(other.lifecycle, lifecycle) &&
          mapEquals(other.byAttributePathKey, byAttributePathKey) &&
          other.addedCount == addedCount &&
          other.modifiedCount == modifiedCount &&
          other.removedCount == removedCount;

  @override
  int get hashCode => Object.hash(
    objectId,
    currentObject,
    target,
    Object.hashAll(metadataDiffs),
    Object.hashAll(attributes),
    Object.hashAll(relations),
    Object.hashAll(lifecycle),
    Object.hashAllUnordered([
      for (final e in byAttributePathKey.entries) Object.hash(e.key, e.value),
    ]),
    addedCount,
    modifiedCount,
    removedCount,
  );
}

/// Agrégat multi-sources regroupant toutes les cibles de comparaison disponibles et leurs rapports pour un objet métier.
@immutable
class ObjectMultiSourceDiffBundle {
  /// Crée un agrégat immuable de comparaisons multi-sources pour [objectId].
  ObjectMultiSourceDiffBundle({
    required this.objectId,
    List<ObjectDiffReferenceTarget> availableTargets =
        const <ObjectDiffReferenceTarget>[],
    this.primaryTarget,
    Map<String, BusinessObjectDiffReport> reportsByTargetKey =
        const <String, BusinessObjectDiffReport>{},
  }) : availableTargets = List<ObjectDiffReferenceTarget>.unmodifiable(
         availableTargets,
       ),
       reportsByTargetKey =
           Map<String, BusinessObjectDiffReport>.unmodifiable(
             reportsByTargetKey,
           );

  /// Identifiant de l'objet métier analysé.
  final String objectId;

  /// Liste ordonnée des cibles de référence disponibles (`syncBaseline`, Features sœurs, domaines Design).
  final List<ObjectDiffReferenceTarget> availableTargets;

  /// Cible de référence principale sélectionnée par défaut pour les indicateurs en ligne.
  final ObjectDiffReferenceTarget? primaryTarget;

  /// Rapports de comparaison indexés par [ObjectDiffReferenceTarget.key].
  final Map<String, BusinessObjectDiffReport> reportsByTargetKey;

  /// Vrai lorsqu'au moins une source de comparaison existe pour cet objet métier.
  bool get hasAnyReference => availableTargets.isNotEmpty;

  /// Rapport associé à [primaryTarget], ou `null` si aucune référence n'est disponible.
  BusinessObjectDiffReport? get primaryReport =>
      primaryTarget == null ? null : reportsByTargetKey[primaryTarget!.key];

  /// Rapports de comparaison face aux Features sœurs du portefeuille.
  List<BusinessObjectDiffReport> get siblingFeatureReports =>
      List<BusinessObjectDiffReport>.unmodifiable(<BusinessObjectDiffReport>[
        for (final target in availableTargets)
          if (target.kind == ObjectDiffReferenceKind.siblingFeature &&
              reportsByTargetKey[target.key] != null)
            reportsByTargetKey[target.key]!,
      ]);

  /// Rapports de comparaison face aux domaines fonctionnels actifs de l'espace Design.
  List<BusinessObjectDiffReport> get designDomainReports =>
      List<BusinessObjectDiffReport>.unmodifiable(<BusinessObjectDiffReport>[
        for (final target in availableTargets)
          if (target.kind == ObjectDiffReferenceKind.designDomain &&
              reportsByTargetKey[target.key] != null)
            reportsByTargetKey[target.key]!,
      ]);

  /// Rapport de comparaison face à l'empreinte de synchronisation (`syncBaseline`), ou `null` si absente.
  BusinessObjectDiffReport? get syncBaselineReport {
    for (final target in availableTargets) {
      if (target.kind == ObjectDiffReferenceKind.syncBaseline) {
        return reportsByTargetKey[target.key];
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ObjectMultiSourceDiffBundle &&
          other.objectId == objectId &&
          listEquals(other.availableTargets, availableTargets) &&
          other.primaryTarget == primaryTarget &&
          mapEquals(other.reportsByTargetKey, reportsByTargetKey);

  @override
  int get hashCode => Object.hash(
    objectId,
    Object.hashAll(availableTargets),
    primaryTarget,
    Object.hashAllUnordered([
      for (final e in reportsByTargetKey.entries) Object.hash(e.key, e.value),
    ]),
  );
}

/// Analyseur statique pur et déterministe d'écarts entre objets métiers à travers
/// les baselines de synchronisation, les Features sœurs et les domaines Design.
abstract final class BusinessObjectDiffAnalyzer {
  static final RegExp _syntheticVoMarkerPattern = RegExp(
    r'\s*\(VO(?:\s+composite)?:\s*[^)]+\)',
    caseSensitive: false,
  );

  static final RegExp _syntheticExternalRefNotePattern = RegExp(
    r'(?:\s*—\s*|^)Référence externe vers\s+([^\n(]+?)(?:\s*\([^)]*\))?\s*$',
    caseSensitive: false,
  );

  /// Compare de manière déterministe l'objet métier [current] à la cible de référence [target].
  ///
  /// Apparie récursivement les attributs par `id` puis par `name` (insensible à la casse),
  /// normalise la résolution des références vers `technicalName` lorsque [currentProject]
  /// ou [referenceProject] est fourni, et ignore les suffixes synthétiques `(VO: ...)` /
  /// `(VO composite: ...)` générés lors de la projection inverse depuis l'espace Design.
  static BusinessObjectDiffReport compareObjects({
    required BusinessObjectSpec current,
    required ObjectDiffReferenceTarget target,
    SpecForgeProject? currentProject,
    SpecForgeProject? referenceProject,
    DomainCatalog? domainCatalog,
  }) {
    final refObj = target.referenceObject;
    final stripDesignMarkers =
        target.kind == ObjectDiffReferenceKind.designDomain ||
        (target.kind == ObjectDiffReferenceKind.syncBaseline &&
            target.domainId != null);

    // 1. Métadonnées racines de l'objet métier.
    final metadataDiffs = <FieldPropertyDiff>[];
    if (refObj.name.trim() != current.name.trim()) {
      metadataDiffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Nom',
          beforeValue: _fmtText(refObj.name),
          afterValue: _fmtText(current.name),
        ),
      );
    }
    if (refObj.technicalName.trim() != current.technicalName.trim()) {
      metadataDiffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Nom technique',
          beforeValue: _fmtText(refObj.technicalName),
          afterValue: _fmtText(current.technicalName),
        ),
      );
    }
    if (refObj.aggregateRoot != current.aggregateRoot) {
      metadataDiffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Agrégat racine',
          beforeValue: _fmtBool(refObj.aggregateRoot),
          afterValue: _fmtBool(current.aggregateRoot),
        ),
      );
    }
    final refObjDesc = _normalizeDescriptionForComparison(
      refObj.description,
      stripDesignMarkers: stripDesignMarkers,
      stripExternalRefNote: false,
    );
    final curObjDesc = _normalizeDescriptionForComparison(
      current.description,
      stripDesignMarkers: stripDesignMarkers,
      stripExternalRefNote: false,
    );
    if (refObjDesc != curObjDesc) {
      metadataDiffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Description',
          beforeValue: _fmtText(refObjDesc),
          afterValue: _fmtText(curObjDesc),
          isContractual: false,
        ),
      );
    }

    // Détection des relations Spec éventuellement matérialisées en attributs `attr_${rel.id}`
    // dans une projection Design afin d'éviter un faux doublon (- attribut / + relation).
    final materializedRefAttrIndices = <int, BusinessRelation>{};
    final matchedCurRelIndicesFromDesign = <int, BusinessAttribute>{};
    if (stripDesignMarkers &&
        refObj.relations.isEmpty &&
        current.relations.isNotEmpty) {
      final curAttrIds = <String>{for (final a in current.attributes) a.id};
      final curAttrNamesLower = <String>{
        for (final a in current.attributes) a.name.toLowerCase(),
      };
      for (var rIdx = 0; rIdx < current.relations.length; rIdx++) {
        final rel = current.relations[rIdx];
        if (curAttrIds.contains('attr_${rel.id}') ||
            curAttrNamesLower.contains(rel.name.toLowerCase())) {
          continue;
        }
        var matchedIdx = -1;
        for (var aIdx = 0; aIdx < refObj.attributes.length; aIdx++) {
          if (materializedRefAttrIndices.containsKey(aIdx)) continue;
          if (refObj.attributes[aIdx].id == 'attr_${rel.id}') {
            matchedIdx = aIdx;
            break;
          }
        }
        if (matchedIdx < 0) {
          for (var aIdx = 0; aIdx < refObj.attributes.length; aIdx++) {
            if (materializedRefAttrIndices.containsKey(aIdx)) continue;
            final cand = refObj.attributes[aIdx];
            if (cand.name.toLowerCase() == rel.name.toLowerCase() &&
                (cand.type == BusinessAttributeType.reference ||
                    _syntheticExternalRefNotePattern.hasMatch(
                      cand.description,
                    ))) {
              matchedIdx = aIdx;
              break;
            }
          }
        }
        if (matchedIdx >= 0) {
          materializedRefAttrIndices[matchedIdx] = rel;
          matchedCurRelIndicesFromDesign[rIdx] = refObj.attributes[matchedIdx];
        }
      }
    }

    // Détection symétrique des relations Design converties en attributs scalaires
    // `attr_${rel.id}` dans la Spec cible lorsque la cible est hors feature.
    final materializedCurAttrIndices = <int, BusinessRelation>{};
    final matchedRefRelIndicesFromCurAttr = <int, BusinessAttribute>{};
    if (stripDesignMarkers && refObj.relations.isNotEmpty) {
      final curRelIds = <String>{for (final r in current.relations) r.id};
      final curRelNamesLower = <String>{
        for (final r in current.relations) r.name.toLowerCase(),
      };
      for (var rIdx = 0; rIdx < refObj.relations.length; rIdx++) {
        final rel = refObj.relations[rIdx];
        if (curRelIds.contains(rel.id) ||
            curRelNamesLower.contains(rel.name.toLowerCase())) {
          continue;
        }
        var matchedIdx = -1;
        for (var aIdx = 0; aIdx < current.attributes.length; aIdx++) {
          if (materializedCurAttrIndices.containsKey(aIdx)) continue;
          if (current.attributes[aIdx].id == 'attr_${rel.id}') {
            matchedIdx = aIdx;
            break;
          }
        }
        if (matchedIdx < 0) {
          for (var aIdx = 0; aIdx < current.attributes.length; aIdx++) {
            if (materializedCurAttrIndices.containsKey(aIdx)) continue;
            final cand = current.attributes[aIdx];
            if (cand.name.toLowerCase() == rel.name.toLowerCase() &&
                (cand.type == BusinessAttributeType.reference ||
                    _syntheticExternalRefNotePattern.hasMatch(
                      cand.description,
                    ))) {
              matchedIdx = aIdx;
              break;
            }
          }
        }
        if (matchedIdx >= 0) {
          materializedCurAttrIndices[matchedIdx] = rel;
          matchedRefRelIndicesFromCurAttr[rIdx] =
              current.attributes[matchedIdx];
        }
      }
    }

    // 2. Arborescence récursive des attributs.
    final attributeDiffs = _compareAttributeLists(
      refAttrs: refObj.attributes,
      curAttrs: current.attributes,
      skippedRefIndices: materializedRefAttrIndices.keys.toSet(),
      skippedCurIndices: materializedCurAttrIndices.keys.toSet(),
      parentCurrentIdPath: const <String>[],
      parentNamePath: const <String>[],
      currentObject: current,
      referenceObject: refObj,
      target: target,
      currentProject: currentProject,
      referenceProject: referenceProject,
      domainCatalog: domainCatalog,
      stripDesignMarkers: stripDesignMarkers,
    );

    // 3. Relations sortantes.
    final relationDiffs = _compareRelations(
      refRelations: refObj.relations,
      curRelations: current.relations,
      matchedFromDesignAttrs: matchedCurRelIndicesFromDesign,
      matchedToCurrentAttrs: matchedRefRelIndicesFromCurAttr,
      currentObject: current,
      referenceObject: refObj,
      target: target,
      currentProject: currentProject,
      referenceProject: referenceProject,
      stripDesignMarkers: stripDesignMarkers,
    );

    // 4. Cycle de vie (états & transitions).
    final lifecycleDiffs = _compareLifecycle(
      refStates: refObj.lifecycleStates,
      curStates: current.lifecycleStates,
      refTransitions: refObj.lifecycleTransitions,
      curTransitions: current.lifecycleTransitions,
    );

    return BusinessObjectDiffReport(
      objectId: current.id,
      currentObject: current,
      target: target,
      metadataDiffs: metadataDiffs,
      attributes: attributeDiffs,
      relations: relationDiffs,
      lifecycle: lifecycleDiffs,
    );
  }

  /// Résout l'ensemble des cibles de référence (`syncBaseline`, Features sœurs actives
  /// et domaines Design actifs) et calcule les rapports d'écarts pour [object].
  static ObjectMultiSourceDiffBundle analyzeObject({
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    String? featureId,
    DomainCatalog? domainCatalog,
  }) => _analyzeSingleObject(
    project: project,
    object: object,
    featureId: featureId,
    domainCatalog: domainCatalog,
    designCandidatesCache: null,
  );

  /// Analyse tous les objets métiers de la Feature active de [project] et retourne
  /// leurs [ObjectMultiSourceDiffBundle] indexés par `object.id`.
  static Map<String, ObjectMultiSourceDiffBundle> analyzeActiveFeature({
    required SpecForgeProject project,
    DomainCatalog? domainCatalog,
  }) => analyzeActiveFeatureDetailed(
    project: project,
    domainCatalog: domainCatalog,
  ).bundles;

  /// Analyse tous les objets métiers de la Feature active de [project] en
  /// ne projetant depuis les domaines Design que les contrats effectivement
  /// appariés, et retourne à la fois les bundles de diff et le pool de
  /// candidats Design déjà projetés (réutilisable pour les vérifications de
  /// synchro 3-voies sans double projection).
  static ({
    Map<String, ObjectMultiSourceDiffBundle> bundles,
    Map<String, List<FeatureObjectSyncCandidate>> projectedDesignCandidates,
  })
  analyzeActiveFeatureDetailed({
    required SpecForgeProject project,
    DomainCatalog? domainCatalog,
  }) {
    final activeFeature = project.activeFeature;
    if (activeFeature.businessObjects.isEmpty) {
      return (
        bundles: const <String, ObjectMultiSourceDiffBundle>{},
        projectedDesignCandidates:
            const <String, List<FeatureObjectSyncCandidate>>{},
      );
    }

    final designCandidatesCache = <String, List<FeatureObjectSyncCandidate>>{};
    final designStubsCache = <String, List<BusinessObjectSpec>>{};
    if (domainCatalog != null) {
      for (final domain in domainCatalog.domains) {
        if (!domain.isActive || domain.contracts == null) continue;
        final matchedEntryIds = <String>{};
        for (final obj in activeFeature.businessObjects) {
          final matchedEntry =
              SpecDesignPromoter.findEntryForSpecObject(
                domain.contracts,
                obj,
                projectId: project.id,
              ) ??
              SpecDesignPromoter.findExistingEntry(
                domain.contracts,
                obj.technicalName,
              );
          if (matchedEntry != null) {
            matchedEntryIds.add(matchedEntry.id);
          }
          final syncBase = activeFeature.syncBaselineFor(obj.id);
          if (syncBase != null &&
              syncBase.sourceKind == ObjectSyncSourceKind.designDomain &&
              syncBase.sourceDomainId.trim() == domain.id &&
              syncBase.sourceEntryId.trim().isNotEmpty) {
            matchedEntryIds.add(syncBase.sourceEntryId.trim());
          }
        }
        if (matchedEntryIds.isEmpty) continue;
        designCandidatesCache[domain.id] =
            FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
              domain: domain,
              catalog: domainCatalog,
              project: project,
              modelPreferences: project.businessObjectModelPreferences,
              includeDtosAndMessages: true,
              onlyEntryIds: matchedEntryIds,
            );
        designStubsCache[domain.id] =
            FeatureObjectSyncEngine.listDesignDomainIdentityStubs(
              domain: domain,
              project: project,
            );
      }
    }

    final bundles = <String, ObjectMultiSourceDiffBundle>{};
    for (final obj in activeFeature.businessObjects) {
      bundles[obj.id] = _analyzeSingleObject(
        project: project,
        object: obj,
        featureId: activeFeature.id,
        domainCatalog: domainCatalog,
        designCandidatesCache: designCandidatesCache,
        designStubsCache: designStubsCache,
      );
    }
    return (
      bundles: Map<String, ObjectMultiSourceDiffBundle>.unmodifiable(bundles),
      projectedDesignCandidates:
          Map<String, List<FeatureObjectSyncCandidate>>.unmodifiable(
            designCandidatesCache,
          ),
    );
  }

  // ---------------------------------------------------------------------------
  // Résolution interne des cibles multi-sources
  // ---------------------------------------------------------------------------

  static ObjectMultiSourceDiffBundle _analyzeSingleObject({
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    required String? featureId,
    required DomainCatalog? domainCatalog,
    required Map<String, List<FeatureObjectSyncCandidate>>?
    designCandidatesCache,
    Map<String, List<BusinessObjectSpec>>? designStubsCache,
  }) {
    final effectiveFeatureId =
        (featureId != null && featureId.trim().isNotEmpty)
        ? featureId.trim()
        : project.activeFeature.id;
    final currentFeature =
        project.featureById(effectiveFeatureId) ?? project.activeFeature;
    final effectiveCurrentProject =
        project.activeFeature.id == currentFeature.id
        ? project
        : (project.featureById(currentFeature.id) != null
              ? project.selectFeature(currentFeature.id)
              : project);

    final availableTargets = <ObjectDiffReferenceTarget>[];

    // 1. Empreinte de synchronisation locale (`syncBaseline`).
    final baseline = currentFeature.syncBaselineFor(object.id);
    if (baseline != null) {
      final srcFeat = baseline.sourceFeatureId.trim().isNotEmpty
          ? project.featureById(baseline.sourceFeatureId.trim())
          : null;
      final String baselineLabel;
      switch (baseline.sourceKind) {
        case ObjectSyncSourceKind.feature:
          final code = baseline.sourceFeatureCode.trim().isNotEmpty
              ? baseline.sourceFeatureCode.trim()
              : (srcFeat?.code.trim() ?? '');
          final name = baseline.sourceFeatureName.trim().isNotEmpty
              ? baseline.sourceFeatureName.trim()
              : (srcFeat?.name.trim() ?? '');
          if (code.isNotEmpty) {
            baselineLabel = 'Baseline · $code';
          } else if (name.isNotEmpty) {
            baselineLabel = 'Baseline · $name';
          } else {
            baselineLabel = 'Baseline Sync';
          }
        case ObjectSyncSourceKind.designDomain:
          final domName = baseline.sourceDomainName.trim();
          baselineLabel = domName.isNotEmpty
              ? 'Baseline · Design $domName'
              : 'Baseline · Design';
      }

      final normalizedBaselineObj = _normalizeReferenceObjectForComparison(
        referenceObject: baseline.baseObject,
        currentFeatureObjects: currentFeature.businessObjects,
        sourceObjects: srcFeat?.businessObjects ?? currentFeature.businessObjects,
        project: project,
        domainCatalog: domainCatalog,
      );

      final effectiveCode = baseline.sourceFeatureCode.trim().isNotEmpty
          ? baseline.sourceFeatureCode.trim()
          : (srcFeat?.code.trim() ?? '');

      availableTargets.add(
        ObjectDiffReferenceTarget(
          key: 'baseline:${object.id}',
          kind: ObjectDiffReferenceKind.syncBaseline,
          label: baselineLabel,
          shortBadgePrefix: 'Sync',
          featureId: baseline.sourceFeatureId.trim().isEmpty
              ? null
              : baseline.sourceFeatureId.trim(),
          featureCode: effectiveCode.isEmpty ? null : effectiveCode,
          featureStatus: srcFeat?.effectiveStatus,
          domainId: baseline.sourceDomainId.trim().isEmpty
              ? null
              : baseline.sourceDomainId.trim(),
          domainName: baseline.sourceDomainName.trim().isEmpty
              ? null
              : baseline.sourceDomainName.trim(),
          designEntryId:
              baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
                  baseline.sourceEntryId.trim().isNotEmpty
              ? baseline.sourceEntryId.trim()
              : null,
          syncedAt: baseline.syncedAt,
          referenceObject: normalizedBaselineObj,
        ),
      );
    }

    // 2. Features sœurs non archivées contenant un objet correspondant.
    final objTechLower = object.technicalName.toLowerCase();
    for (final sibling in project.allFeatures) {
      if (sibling.id == currentFeature.id) continue;
      if (sibling.effectiveStatus == SpecPortfolioStatus.archived) continue;

      final siblingObj =
          sibling.businessObjects.where((o) => o.id == object.id).firstOrNull ??
          sibling.businessObjects
              .where((o) => o.technicalName.toLowerCase() == objTechLower)
              .firstOrNull;
      if (siblingObj == null) continue;

      final normalizedSiblingObj = _normalizeReferenceObjectForComparison(
        referenceObject: siblingObj,
        currentFeatureObjects: currentFeature.businessObjects,
        sourceObjects: sibling.businessObjects,
        project: project,
        domainCatalog: domainCatalog,
      );

      final code = sibling.code.trim();
      availableTargets.add(
        ObjectDiffReferenceTarget(
          key: 'feature:${sibling.id}:${siblingObj.id}',
          kind: ObjectDiffReferenceKind.siblingFeature,
          label: sibling.displayLabel,
          shortBadgePrefix: code.isNotEmpty ? code : sibling.name.trim(),
          featureId: sibling.id,
          featureCode: code.isEmpty ? null : code,
          featureStatus: sibling.effectiveStatus,
          referenceObject: normalizedSiblingObj,
        ),
      );
    }

    // 3. Domaines fonctionnels actifs de l'espace Design contenant un contrat correspondant.
    if (domainCatalog != null) {
      for (final domain in domainCatalog.domains) {
        if (!domain.isActive || domain.contracts == null) continue;

        final matchedEntry =
            SpecDesignPromoter.findEntryForSpecObject(
              domain.contracts,
              object,
              projectId: project.id,
            ) ??
            SpecDesignPromoter.findExistingEntry(
              domain.contracts,
              object.technicalName,
            );
        if (matchedEntry == null) continue;

        final candidates = designCandidatesCache != null
            ? (designCandidatesCache[domain.id] ??
                  FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
                    domain: domain,
                    catalog: domainCatalog,
                    project: project,
                    modelPreferences: project.businessObjectModelPreferences,
                    includeDtosAndMessages: true,
                    onlyEntryIds: <String>{matchedEntry.id},
                  ))
            : FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
                domain: domain,
                catalog: domainCatalog,
                project: project,
                modelPreferences: project.businessObjectModelPreferences,
                includeDtosAndMessages: true,
                onlyEntryIds: <String>{matchedEntry.id},
              );

        final candidate = candidates
            .where(
              (c) =>
                  c.sourceEntryId == matchedEntry.id || c.id == matchedEntry.id,
            )
            .firstOrNull;
        if (candidate == null) continue;

        final domainStubs =
            designStubsCache?[domain.id] ??
            FeatureObjectSyncEngine.listDesignDomainIdentityStubs(
              domain: domain,
              project: project,
            );
        final domainProjectedObjects = <BusinessObjectSpec>[
          for (final c in candidates) c.rawObject,
          ...domainStubs,
        ];
        final normalizedDesignObj = _normalizeReferenceObjectForComparison(
          referenceObject: candidate.rawObject,
          currentFeatureObjects: currentFeature.businessObjects,
          sourceObjects: domainProjectedObjects,
          project: project,
          domainCatalog: domainCatalog,
        );

        final domainLabel = 'Design · ${domain.name.trim()}';
        final contractType = candidate.contractType.trim();
        availableTargets.add(
          ObjectDiffReferenceTarget(
            key: 'design:${domain.id}:${candidate.sourceEntryId}',
            kind: ObjectDiffReferenceKind.designDomain,
            label: domainLabel,
            shortBadgePrefix: domainLabel,
            domainId: domain.id,
            domainName: domain.name.trim(),
            designEntryId: candidate.sourceEntryId,
            designContractType: contractType.isEmpty ? null : contractType,
            referenceObject: normalizedDesignObj,
          ),
        );
      }
    }

    // Sélection déterministe de la cible principale :
    // si la cible amont associée à syncBaseline a évolué depuis le dernier sync,
    // privilégier la cible live afin d'éviter un masque « Identique » obsolète ;
    // sinon syncBaseline ?? validatedSibling ?? firstSibling ?? firstDesignDomain.
    final syncTarget = availableTargets
        .where((t) => t.kind == ObjectDiffReferenceKind.syncBaseline)
        .firstOrNull;
    ObjectDiffReferenceTarget? driftedLiveTargetForSync;
    if (syncTarget != null) {
      ObjectDiffReferenceTarget? matchingLiveTarget;
      if (syncTarget.featureId != null) {
        matchingLiveTarget = availableTargets
            .where(
              (t) =>
                  t.kind == ObjectDiffReferenceKind.siblingFeature &&
                  t.featureId == syncTarget.featureId,
            )
            .firstOrNull;
      } else if (syncTarget.domainId != null) {
        matchingLiveTarget = availableTargets
            .where(
              (t) =>
                  t.kind == ObjectDiffReferenceKind.designDomain &&
                  t.domainId == syncTarget.domainId,
            )
            .firstOrNull;
      }
      if (matchingLiveTarget != null &&
          matchingLiveTarget.referenceObject != syncTarget.referenceObject) {
        final refProject =
            matchingLiveTarget.featureId != null &&
                project.featureById(matchingLiveTarget.featureId) != null
            ? project.selectFeature(matchingLiveTarget.featureId!)
            : project;
        final driftCheck = compareObjects(
          current: syncTarget.referenceObject,
          target: matchingLiveTarget,
          currentProject: effectiveCurrentProject,
          referenceProject: refProject,
          domainCatalog: domainCatalog,
        );
        if (!driftCheck.isIdentical) {
          driftedLiveTargetForSync = matchingLiveTarget;
        }
      }
    }
    final validatedSibling = availableTargets
        .where(
          (t) =>
              t.kind == ObjectDiffReferenceKind.siblingFeature &&
              t.isValidatedFeature,
        )
        .firstOrNull;
    final firstSibling = availableTargets
        .where((t) => t.kind == ObjectDiffReferenceKind.siblingFeature)
        .firstOrNull;
    final firstDesignDomain = availableTargets
        .where((t) => t.kind == ObjectDiffReferenceKind.designDomain)
        .firstOrNull;
    final primaryTarget =
        driftedLiveTargetForSync ??
        syncTarget ??
        validatedSibling ??
        firstSibling ??
        firstDesignDomain;

    final reportsByTargetKey = <String, BusinessObjectDiffReport>{};
    for (final target in availableTargets) {
      final refProject =
          target.featureId != null &&
              project.featureById(target.featureId) != null
          ? project.selectFeature(target.featureId!)
          : project;
      reportsByTargetKey[target.key] = compareObjects(
        current: object,
        target: target,
        currentProject: effectiveCurrentProject,
        referenceProject: refProject,
        domainCatalog: domainCatalog,
      );
    }

    return ObjectMultiSourceDiffBundle(
      objectId: object.id,
      availableTargets: availableTargets,
      primaryTarget: primaryTarget,
      reportsByTargetKey: reportsByTargetKey,
    );
  }

  // ---------------------------------------------------------------------------
  // Comparaison récursive des attributs
  // ---------------------------------------------------------------------------

  static List<AttributeDiffEntry> _compareAttributeLists({
    required List<BusinessAttribute> refAttrs,
    required List<BusinessAttribute> curAttrs,
    required Set<int> skippedRefIndices,
    Set<int> skippedCurIndices = const <int>{},
    required List<String> parentCurrentIdPath,
    required List<String> parentNamePath,
    required BusinessObjectSpec currentObject,
    required BusinessObjectSpec referenceObject,
    required ObjectDiffReferenceTarget target,
    required SpecForgeProject? currentProject,
    required SpecForgeProject? referenceProject,
    required DomainCatalog? domainCatalog,
    required bool stripDesignMarkers,
  }) {
    final matchedRefByCurIdx = <int, int>{};
    final usedRefIndices = <int>{...skippedRefIndices};

    // Passe 1 : correspondance exacte par `BusinessAttribute.id`.
    for (var cIdx = 0; cIdx < curAttrs.length; cIdx++) {
      if (skippedCurIndices.contains(cIdx)) continue;
      final curId = curAttrs[cIdx].id;
      for (var rIdx = 0; rIdx < refAttrs.length; rIdx++) {
        if (usedRefIndices.contains(rIdx)) continue;
        if (refAttrs[rIdx].id == curId) {
          matchedRefByCurIdx[cIdx] = rIdx;
          usedRefIndices.add(rIdx);
          break;
        }
      }
    }

    // Passe 2 : correspondance insensible à la casse par `BusinessAttribute.name`.
    for (var cIdx = 0; cIdx < curAttrs.length; cIdx++) {
      if (skippedCurIndices.contains(cIdx)) continue;
      if (matchedRefByCurIdx.containsKey(cIdx)) continue;
      final curNameLower = curAttrs[cIdx].name.toLowerCase();
      for (var rIdx = 0; rIdx < refAttrs.length; rIdx++) {
        if (usedRefIndices.contains(rIdx)) continue;
        if (refAttrs[rIdx].name.toLowerCase() == curNameLower) {
          matchedRefByCurIdx[cIdx] = rIdx;
          usedRefIndices.add(rIdx);
          break;
        }
      }
    }

    final entries = <AttributeDiffEntry>[];

    for (var cIdx = 0; cIdx < curAttrs.length; cIdx++) {
      if (skippedCurIndices.contains(cIdx)) continue;
      final curAttr = curAttrs[cIdx];
      final nextCurrentIdPath = <String>[...parentCurrentIdPath, curAttr.id];
      final nextNamePath = <String>[...parentNamePath, curAttr.name];
      final rIdx = matchedRefByCurIdx[cIdx];

      if (rIdx == null) {
        entries.add(
          AttributeDiffEntry(
            kind: AttributeDiffKind.added,
            currentAttributePath: nextCurrentIdPath,
            namePath: nextNamePath,
            currentAttribute: curAttr,
            children: _buildAddedAttributeSubtree(
              curAttr.children,
              parentCurrentIdPath: nextCurrentIdPath,
              parentNamePath: nextNamePath,
            ),
          ),
        );
        continue;
      }

      final refAttr = refAttrs[rIdx];
      final propertyDiffs = _compareAttributeProperties(
        refAttr: refAttr,
        curAttr: curAttr,
        currentObject: currentObject,
        referenceObject: referenceObject,
        target: target,
        currentProject: currentProject,
        referenceProject: referenceProject,
        domainCatalog: domainCatalog,
        stripDesignMarkers: stripDesignMarkers,
      );

      final childEntries =
          (refAttr.children.isEmpty && curAttr.children.isEmpty)
          ? const <AttributeDiffEntry>[]
          : _compareAttributeLists(
              refAttrs: refAttr.children,
              curAttrs: curAttr.children,
              skippedRefIndices: const <int>{},
              parentCurrentIdPath: nextCurrentIdPath,
              parentNamePath: nextNamePath,
              currentObject: currentObject,
              referenceObject: referenceObject,
              target: target,
              currentProject: currentProject,
              referenceProject: referenceProject,
              domainCatalog: domainCatalog,
              stripDesignMarkers: stripDesignMarkers,
            );

      entries.add(
        AttributeDiffEntry(
          kind: propertyDiffs.isNotEmpty
              ? AttributeDiffKind.modified
              : AttributeDiffKind.unchanged,
          currentAttributePath: nextCurrentIdPath,
          namePath: nextNamePath,
          referenceAttribute: refAttr,
          currentAttribute: curAttr,
          propertyDiffs: propertyDiffs,
          children: childEntries,
        ),
      );
    }

    // Attributs présents dans la référence mais absents de l'objet courant.
    for (var rIdx = 0; rIdx < refAttrs.length; rIdx++) {
      if (usedRefIndices.contains(rIdx)) continue;
      final refAttr = refAttrs[rIdx];
      final nextNamePath = <String>[...parentNamePath, refAttr.name];
      entries.add(
        AttributeDiffEntry(
          kind: AttributeDiffKind.removed,
          currentAttributePath: const <String>[],
          namePath: nextNamePath,
          referenceAttribute: refAttr,
          children: _buildRemovedAttributeSubtree(
            refAttr.children,
            parentNamePath: nextNamePath,
          ),
        ),
      );
    }

    return entries;
  }

  static List<AttributeDiffEntry> _buildAddedAttributeSubtree(
    List<BusinessAttribute> children, {
    required List<String> parentCurrentIdPath,
    required List<String> parentNamePath,
  }) {
    if (children.isEmpty) return const <AttributeDiffEntry>[];
    return <AttributeDiffEntry>[
      for (final child in children)
        AttributeDiffEntry(
          kind: AttributeDiffKind.added,
          currentAttributePath: <String>[...parentCurrentIdPath, child.id],
          namePath: <String>[...parentNamePath, child.name],
          currentAttribute: child,
          children: _buildAddedAttributeSubtree(
            child.children,
            parentCurrentIdPath: <String>[...parentCurrentIdPath, child.id],
            parentNamePath: <String>[...parentNamePath, child.name],
          ),
        ),
    ];
  }

  static List<AttributeDiffEntry> _buildRemovedAttributeSubtree(
    List<BusinessAttribute> children, {
    required List<String> parentNamePath,
  }) {
    if (children.isEmpty) return const <AttributeDiffEntry>[];
    return <AttributeDiffEntry>[
      for (final child in children)
        AttributeDiffEntry(
          kind: AttributeDiffKind.removed,
          currentAttributePath: const <String>[],
          namePath: <String>[...parentNamePath, child.name],
          referenceAttribute: child,
          children: _buildRemovedAttributeSubtree(
            child.children,
            parentNamePath: <String>[...parentNamePath, child.name],
          ),
        ),
    ];
  }

  static List<FieldPropertyDiff> _compareAttributeProperties({
    required BusinessAttribute refAttr,
    required BusinessAttribute curAttr,
    required BusinessObjectSpec currentObject,
    required BusinessObjectSpec referenceObject,
    required ObjectDiffReferenceTarget target,
    required SpecForgeProject? currentProject,
    required SpecForgeProject? referenceProject,
    required DomainCatalog? domainCatalog,
    required bool stripDesignMarkers,
  }) {
    final diffs = <FieldPropertyDiff>[];

    // 1. Nom
    if (refAttr.name != curAttr.name) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Nom',
          beforeValue: refAttr.name,
          afterValue: curAttr.name,
        ),
      );
    }

    // Détection d'une conversion synthétique de référence externe en identifiant scalaire.
    final isEquivalentExternalRef = _isEquivalentConvertedExternalReference(
      refAttr: refAttr,
      curAttr: curAttr,
      currentObject: currentObject,
      referenceObject: referenceObject,
      target: target,
      currentProject: currentProject,
      referenceProject: referenceProject,
      domainCatalog: domainCatalog,
    );

    // 2. Type
    if (!isEquivalentExternalRef) {
      if (refAttr.type != curAttr.type) {
        diffs.add(
          FieldPropertyDiff(
            propertyLabel: 'Type',
            beforeValue: refAttr.type.name,
            afterValue: curAttr.type.name,
          ),
        );
      } else if (refAttr.type == BusinessAttributeType.valueObject &&
          refAttr.valueObjectId.trim().toLowerCase() !=
              curAttr.valueObjectId.trim().toLowerCase()) {
        diffs.add(
          FieldPropertyDiff(
            propertyLabel: 'Type',
            beforeValue: 'valueObject(${_fmtText(refAttr.valueObjectId)})',
            afterValue: 'valueObject(${_fmtText(curAttr.valueObjectId)})',
          ),
        );
      }
    }

    // 3. Tableau
    if (refAttr.isArray != curAttr.isArray) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Tableau',
          beforeValue: _fmtBool(refAttr.isArray),
          afterValue: _fmtBool(curAttr.isArray),
        ),
      );
    }

    // 4. Obligatoire
    if (refAttr.required != curAttr.required) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Obligatoire',
          beforeValue: _fmtBool(refAttr.required),
          afterValue: _fmtBool(curAttr.required),
        ),
      );
    }

    // 5. Nullable
    if (refAttr.nullable != curAttr.nullable) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Nullable',
          beforeValue: _fmtBool(refAttr.nullable),
          afterValue: _fmtBool(curAttr.nullable),
        ),
      );
    }

    // 6. Unique
    if (refAttr.unique != curAttr.unique) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Unique',
          beforeValue: _fmtBool(refAttr.unique),
          afterValue: _fmtBool(curAttr.unique),
        ),
      );
    }

    // 7. Valeur par défaut
    final refDefault = (refAttr.defaultValue ?? '').trim();
    final curDefault = (curAttr.defaultValue ?? '').trim();
    if (refDefault != curDefault) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Valeur par défaut',
          beforeValue: _fmtText(refDefault),
          afterValue: _fmtText(curDefault),
        ),
      );
    }

    // 8. Énumération
    if (!listEquals(refAttr.enumValues, curAttr.enumValues)) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Énumération',
          beforeValue: refAttr.enumValues.isEmpty
              ? '—'
              : refAttr.enumValues.join(', '),
          afterValue: curAttr.enumValues.isEmpty
              ? '—'
              : curAttr.enumValues.join(', '),
        ),
      );
    }

    // 9. Contraintes JSON Schema (+ contraintes textuelles libres)
    if (!_sameAttributeConstraints(refAttr, curAttr)) {
      var beforeConstraints = _formatAttributeConstraints(refAttr);
      var afterConstraints = _formatAttributeConstraints(curAttr);
      if (beforeConstraints == afterConstraints) {
        beforeConstraints = _canonicalAttributeConstraintsJson(refAttr);
        afterConstraints = _canonicalAttributeConstraintsJson(curAttr);
      }
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Contraintes JSON Schema',
          beforeValue: beforeConstraints,
          afterValue: afterConstraints,
        ),
      );
    }

    // 10. Cible de référence
    if (!isEquivalentExternalRef &&
        (refAttr.type == BusinessAttributeType.reference ||
            curAttr.type == BusinessAttributeType.reference)) {
      final refTarget = refAttr.type == BusinessAttributeType.reference
          ? _resolveCanonicalTarget(
              rawId: refAttr.referenceObjectId,
              primaryProject: referenceProject,
              preferredFeatureId: target.featureId,
              selfObject: referenceObject,
              fallbackProject: currentProject,
            )
          : (canonicalKey: '', displayLabel: '—');
      final curTarget = curAttr.type == BusinessAttributeType.reference
          ? _resolveCanonicalTarget(
              rawId: curAttr.referenceObjectId,
              primaryProject: currentProject,
              preferredFeatureId: currentProject?.activeFeature.id,
              selfObject: currentObject,
              fallbackProject: referenceProject,
            )
          : (canonicalKey: '', displayLabel: '—');

      if (refAttr.type == BusinessAttributeType.reference &&
          curAttr.type == BusinessAttributeType.reference) {
        final sameRawId =
            refAttr.referenceObjectId.trim().isNotEmpty &&
            refAttr.referenceObjectId.trim().toLowerCase() ==
                curAttr.referenceObjectId.trim().toLowerCase();
        if (!sameRawId &&
            !_sameTargetCanonicalKey(
              refTarget.canonicalKey,
              curTarget.canonicalKey,
            )) {
          diffs.add(
            FieldPropertyDiff(
              propertyLabel: 'Cible de référence',
              beforeValue: refTarget.displayLabel,
              afterValue: curTarget.displayLabel,
            ),
          );
        }
      } else if (refTarget.canonicalKey.isNotEmpty ||
          curTarget.canonicalKey.isNotEmpty) {
        diffs.add(
          FieldPropertyDiff(
            propertyLabel: 'Cible de référence',
            beforeValue: refTarget.displayLabel,
            afterValue: curTarget.displayLabel,
          ),
        );
      }
    }

    // 11. Lignes max
    if (refAttr.estimatedMaxRows != curAttr.estimatedMaxRows) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Lignes max',
          beforeValue: refAttr.estimatedMaxRows?.toString() ?? '—',
          afterValue: curAttr.estimatedMaxRows?.toString() ?? '—',
        ),
      );
    }

    // 12. Description (non contractuel)
    final shouldStripVoOnAttr =
        stripDesignMarkers ||
        _syntheticVoMarkerPattern.hasMatch(refAttr.description) ||
        _syntheticVoMarkerPattern.hasMatch(curAttr.description);
    final refDesc = _normalizeDescriptionForComparison(
      refAttr.description,
      stripDesignMarkers: shouldStripVoOnAttr,
      stripExternalRefNote: isEquivalentExternalRef,
    );
    final curDesc = _normalizeDescriptionForComparison(
      curAttr.description,
      stripDesignMarkers: shouldStripVoOnAttr,
      stripExternalRefNote: isEquivalentExternalRef,
    );
    if (refDesc != curDesc) {
      diffs.add(
        FieldPropertyDiff(
          propertyLabel: 'Description',
          beforeValue: _fmtText(refDesc),
          afterValue: _fmtText(curDesc),
          isContractual: false,
        ),
      );
    }

    return diffs;
  }

  // ---------------------------------------------------------------------------
  // Comparaison des relations et du cycle de vie
  // ---------------------------------------------------------------------------

  static List<RelationDiffEntry> _compareRelations({
    required List<BusinessRelation> refRelations,
    required List<BusinessRelation> curRelations,
    required Map<int, BusinessAttribute> matchedFromDesignAttrs,
    Map<int, BusinessAttribute> matchedToCurrentAttrs =
        const <int, BusinessAttribute>{},
    required BusinessObjectSpec currentObject,
    required BusinessObjectSpec referenceObject,
    required ObjectDiffReferenceTarget target,
    required SpecForgeProject? currentProject,
    required SpecForgeProject? referenceProject,
    required bool stripDesignMarkers,
  }) {
    final matchedRefByCurIdx = <int, int>{};
    final usedRefIndices = <int>{...matchedToCurrentAttrs.keys};

    for (var cIdx = 0; cIdx < curRelations.length; cIdx++) {
      if (matchedFromDesignAttrs.containsKey(cIdx)) continue;
      final curId = curRelations[cIdx].id;
      for (var rIdx = 0; rIdx < refRelations.length; rIdx++) {
        if (usedRefIndices.contains(rIdx)) continue;
        if (refRelations[rIdx].id == curId) {
          matchedRefByCurIdx[cIdx] = rIdx;
          usedRefIndices.add(rIdx);
          break;
        }
      }
    }

    for (var cIdx = 0; cIdx < curRelations.length; cIdx++) {
      if (matchedFromDesignAttrs.containsKey(cIdx) ||
          matchedRefByCurIdx.containsKey(cIdx)) {
        continue;
      }
      final curNameLower = curRelations[cIdx].name.toLowerCase();
      for (var rIdx = 0; rIdx < refRelations.length; rIdx++) {
        if (usedRefIndices.contains(rIdx)) continue;
        if (refRelations[rIdx].name.toLowerCase() == curNameLower) {
          matchedRefByCurIdx[cIdx] = rIdx;
          usedRefIndices.add(rIdx);
          break;
        }
      }
    }

    final out = <RelationDiffEntry>[];

    for (var cIdx = 0; cIdx < curRelations.length; cIdx++) {
      final curRel = curRelations[cIdx];
      final curTarget = _resolveCanonicalTarget(
        rawId: curRel.targetObjectId,
        primaryProject: currentProject,
        preferredFeatureId: currentProject?.activeFeature.id,
        selfObject: currentObject,
        fallbackProject: referenceProject,
      );

      final materializedAttr = matchedFromDesignAttrs[cIdx];
      if (materializedAttr != null) {
        final expectedArray =
            curRel.cardinality == BusinessRelationCardinality.oneToMany ||
            curRel.cardinality == BusinessRelationCardinality.manyToMany;
        final syntheticRefRelation = BusinessRelation(
          id: curRel.id,
          name: materializedAttr.name,
          targetObjectId:
              materializedAttr.type == BusinessAttributeType.reference &&
                  materializedAttr.referenceObjectId.trim().isNotEmpty
              ? materializedAttr.referenceObjectId
              : curRel.targetObjectId,
          cardinality: materializedAttr.isArray == expectedArray
              ? curRel.cardinality
              : (materializedAttr.isArray
                    ? BusinessRelationCardinality.oneToMany
                    : BusinessRelationCardinality.oneToOne),
          required: materializedAttr.required,
          inverseName: curRel.inverseName,
          description: _normalizeDescriptionForComparison(
            materializedAttr.description,
            stripDesignMarkers: true,
            stripExternalRefNote: true,
          ),
        );
        final changes = _relationChangeDescriptions(
          refRel: syntheticRefRelation,
          curRel: curRel,
          currentObject: currentObject,
          referenceObject: referenceObject,
          target: target,
          currentProject: currentProject,
          referenceProject: referenceProject,
          stripDesignMarkers: true,
        );
        out.add(
          RelationDiffEntry(
            kind: changes.isEmpty
                ? AttributeDiffKind.unchanged
                : AttributeDiffKind.modified,
            referenceRelation: syntheticRefRelation,
            currentRelation: curRel,
            summary: changes.isEmpty
                ? 'Relation « ${curRel.name} » (${curRel.cardinality.symbol} → ${curTarget.displayLabel}) identique'
                : 'Relation « ${curRel.name} » modifiée : ${changes.join(', ')}',
          ),
        );
        continue;
      }

      final rIdx = matchedRefByCurIdx[cIdx];
      if (rIdx == null) {
        out.add(
          RelationDiffEntry(
            kind: AttributeDiffKind.added,
            currentRelation: curRel,
            summary:
                'Nouvelle relation « ${curRel.name} » (${curRel.cardinality.symbol} → ${curTarget.displayLabel})',
          ),
        );
        continue;
      }

      final refRel = refRelations[rIdx];
      final changes = _relationChangeDescriptions(
        refRel: refRel,
        curRel: curRel,
        currentObject: currentObject,
        referenceObject: referenceObject,
        target: target,
        currentProject: currentProject,
        referenceProject: referenceProject,
        stripDesignMarkers: stripDesignMarkers,
      );
      out.add(
        RelationDiffEntry(
          kind: changes.isEmpty
              ? AttributeDiffKind.unchanged
              : AttributeDiffKind.modified,
          referenceRelation: refRel,
          currentRelation: curRel,
          summary: changes.isEmpty
              ? 'Relation « ${curRel.name} » (${curRel.cardinality.symbol} → ${curTarget.displayLabel}) identique'
              : 'Relation « ${curRel.name} » modifiée : ${changes.join(', ')}',
        ),
      );
    }

    for (var rIdx = 0; rIdx < refRelations.length; rIdx++) {
      final materializedCurAttr = matchedToCurrentAttrs[rIdx];
      if (materializedCurAttr != null) {
        final refRel = refRelations[rIdx];
        final expectedArray =
            refRel.cardinality == BusinessRelationCardinality.oneToMany ||
            refRel.cardinality == BusinessRelationCardinality.manyToMany;
        final syntheticCurRelation = BusinessRelation(
          id: refRel.id,
          name: materializedCurAttr.name,
          targetObjectId:
              materializedCurAttr.type == BusinessAttributeType.reference &&
                  materializedCurAttr.referenceObjectId.trim().isNotEmpty
              ? materializedCurAttr.referenceObjectId
              : refRel.targetObjectId,
          cardinality: materializedCurAttr.isArray == expectedArray
              ? refRel.cardinality
              : (materializedCurAttr.isArray
                    ? BusinessRelationCardinality.oneToMany
                    : BusinessRelationCardinality.oneToOne),
          required: materializedCurAttr.required,
          inverseName: refRel.inverseName,
          description: _normalizeDescriptionForComparison(
            materializedCurAttr.description,
            stripDesignMarkers: true,
            stripExternalRefNote: true,
          ),
        );
        final refTarget = _resolveCanonicalTarget(
          rawId: refRel.targetObjectId,
          primaryProject: referenceProject,
          preferredFeatureId: target.featureId,
          selfObject: referenceObject,
          fallbackProject: currentProject,
        );
        final changes = _relationChangeDescriptions(
          refRel: refRel,
          curRel: syntheticCurRelation,
          currentObject: currentObject,
          referenceObject: referenceObject,
          target: target,
          currentProject: currentProject,
          referenceProject: referenceProject,
          stripDesignMarkers: true,
        );
        out.add(
          RelationDiffEntry(
            kind: changes.isEmpty
                ? AttributeDiffKind.unchanged
                : AttributeDiffKind.modified,
            referenceRelation: refRel,
            currentRelation: syntheticCurRelation,
            summary: changes.isEmpty
                ? 'Relation « ${refRel.name} » (${refRel.cardinality.symbol} → ${refTarget.displayLabel}) identique'
                : 'Relation « ${refRel.name} » modifiée : ${changes.join(', ')}',
          ),
        );
        continue;
      }
      if (usedRefIndices.contains(rIdx)) continue;
      final refRel = refRelations[rIdx];
      final refTarget = _resolveCanonicalTarget(
        rawId: refRel.targetObjectId,
        primaryProject: referenceProject,
        preferredFeatureId: target.featureId,
        selfObject: referenceObject,
        fallbackProject: currentProject,
      );
      out.add(
        RelationDiffEntry(
          kind: AttributeDiffKind.removed,
          referenceRelation: refRel,
          summary:
              'Relation « ${refRel.name} » (${refRel.cardinality.symbol} → ${refTarget.displayLabel}) non reprise',
        ),
      );
    }

    return out;
  }

  static List<String> _relationChangeDescriptions({
    required BusinessRelation refRel,
    required BusinessRelation curRel,
    required BusinessObjectSpec currentObject,
    required BusinessObjectSpec referenceObject,
    required ObjectDiffReferenceTarget target,
    required SpecForgeProject? currentProject,
    required SpecForgeProject? referenceProject,
    required bool stripDesignMarkers,
  }) {
    final changes = <String>[];
    if (refRel.name != curRel.name) {
      changes.add('Nom (${refRel.name} → ${curRel.name})');
    }
    final refTarget = _resolveCanonicalTarget(
      rawId: refRel.targetObjectId,
      primaryProject: referenceProject,
      preferredFeatureId: target.featureId,
      selfObject: referenceObject,
      fallbackProject: currentProject,
    );
    final curTarget = _resolveCanonicalTarget(
      rawId: curRel.targetObjectId,
      primaryProject: currentProject,
      preferredFeatureId: currentProject?.activeFeature.id,
      selfObject: currentObject,
      fallbackProject: referenceProject,
    );
    final sameRawRelId =
        refRel.targetObjectId.trim().isNotEmpty &&
        refRel.targetObjectId.trim().toLowerCase() ==
            curRel.targetObjectId.trim().toLowerCase();
    if (!sameRawRelId &&
        !_sameTargetCanonicalKey(
          refTarget.canonicalKey,
          curTarget.canonicalKey,
        )) {
      changes.add(
        'Cible (${refTarget.displayLabel} → ${curTarget.displayLabel})',
      );
    }
    if (refRel.cardinality != curRel.cardinality) {
      changes.add(
        'Cardinalité (${refRel.cardinality.symbol} → ${curRel.cardinality.symbol})',
      );
    }
    if (refRel.required != curRel.required) {
      changes.add(
        'Obligatoire (${_fmtBool(refRel.required)} → ${_fmtBool(curRel.required)})',
      );
    }
    if (refRel.inverseName.trim() != curRel.inverseName.trim()) {
      changes.add(
        'Relation inverse (${_fmtText(refRel.inverseName)} → ${_fmtText(curRel.inverseName)})',
      );
    }
    final refDesc = _normalizeDescriptionForComparison(
      refRel.description,
      stripDesignMarkers: stripDesignMarkers,
      stripExternalRefNote: false,
    );
    final curDesc = _normalizeDescriptionForComparison(
      curRel.description,
      stripDesignMarkers: stripDesignMarkers,
      stripExternalRefNote: false,
    );
    if (refDesc != curDesc) {
      changes.add('Description (${_fmtText(refDesc)} → ${_fmtText(curDesc)})');
    }
    return changes;
  }

  static List<LifecycleDiffEntry> _compareLifecycle({
    required List<LifecycleState> refStates,
    required List<LifecycleState> curStates,
    required List<LifecycleTransition> refTransitions,
    required List<LifecycleTransition> curTransitions,
  }) {
    final entries = <LifecycleDiffEntry>[];

    // États
    final usedRefStateIndices = <int>{};
    for (final curState in curStates) {
      final curKey = curState.name.trim().toLowerCase();
      var matchedIdx = -1;
      for (var rIdx = 0; rIdx < refStates.length; rIdx++) {
        if (usedRefStateIndices.contains(rIdx)) continue;
        if (refStates[rIdx].name.trim().toLowerCase() == curKey) {
          matchedIdx = rIdx;
          usedRefStateIndices.add(rIdx);
          break;
        }
      }
      if (matchedIdx < 0) {
        entries.add(
          LifecycleDiffEntry(
            kind: AttributeDiffKind.added,
            itemKind: 'État',
            name: curState.name,
            summary: 'Nouvel état « ${curState.effectiveLabel} »',
          ),
        );
        continue;
      }
      final refState = refStates[matchedIdx];
      final changes = <String>[
        if (refState.label.trim() != curState.label.trim())
          'Libellé (${_fmtText(refState.label)} → ${_fmtText(curState.label)})',
        if (refState.isInitial != curState.isInitial)
          'Initial (${_fmtBool(refState.isInitial)} → ${_fmtBool(curState.isInitial)})',
        if (refState.isTerminal != curState.isTerminal)
          'Terminal (${_fmtBool(refState.isTerminal)} → ${_fmtBool(curState.isTerminal)})',
        if (refState.description.trim() != curState.description.trim())
          'Description (${_fmtText(refState.description)} → ${_fmtText(curState.description)})',
      ];
      entries.add(
        LifecycleDiffEntry(
          kind: changes.isEmpty
              ? AttributeDiffKind.unchanged
              : AttributeDiffKind.modified,
          itemKind: 'État',
          name: curState.name,
          summary: changes.isEmpty
              ? 'État « ${curState.effectiveLabel} » identique'
              : 'État « ${curState.effectiveLabel} » modifié : ${changes.join(', ')}',
        ),
      );
    }

    for (var rIdx = 0; rIdx < refStates.length; rIdx++) {
      if (usedRefStateIndices.contains(rIdx)) continue;
      final refState = refStates[rIdx];
      entries.add(
        LifecycleDiffEntry(
          kind: AttributeDiffKind.removed,
          itemKind: 'État',
          name: refState.name,
          summary: 'État « ${refState.effectiveLabel} » non repris',
        ),
      );
    }

    // Transitions
    final matchedRefTrByCurIdx = <int, int>{};
    final usedRefTrIndices = <int>{};

    for (var cIdx = 0; cIdx < curTransitions.length; cIdx++) {
      final curTr = curTransitions[cIdx];
      for (var rIdx = 0; rIdx < refTransitions.length; rIdx++) {
        if (usedRefTrIndices.contains(rIdx)) continue;
        if (refTransitions[rIdx].id == curTr.id) {
          matchedRefTrByCurIdx[cIdx] = rIdx;
          usedRefTrIndices.add(rIdx);
          break;
        }
      }
    }

    for (var cIdx = 0; cIdx < curTransitions.length; cIdx++) {
      if (matchedRefTrByCurIdx.containsKey(cIdx)) continue;
      final curTr = curTransitions[cIdx];
      final curFrom = curTr.fromState.trim().toLowerCase();
      final curTo = curTr.toState.trim().toLowerCase();
      final curTrig = curTr.trigger.trim().toLowerCase();
      for (var rIdx = 0; rIdx < refTransitions.length; rIdx++) {
        if (usedRefTrIndices.contains(rIdx)) continue;
        final refTr = refTransitions[rIdx];
        if (refTr.fromState.trim().toLowerCase() == curFrom &&
            refTr.toState.trim().toLowerCase() == curTo &&
            (curTrig.isEmpty ||
                refTr.trigger.trim().toLowerCase() == curTrig)) {
          matchedRefTrByCurIdx[cIdx] = rIdx;
          usedRefTrIndices.add(rIdx);
          break;
        }
      }
    }

    for (var cIdx = 0; cIdx < curTransitions.length; cIdx++) {
      if (matchedRefTrByCurIdx.containsKey(cIdx)) continue;
      final curTr = curTransitions[cIdx];
      final curFrom = curTr.fromState.trim().toLowerCase();
      final curTo = curTr.toState.trim().toLowerCase();
      for (var rIdx = 0; rIdx < refTransitions.length; rIdx++) {
        if (usedRefTrIndices.contains(rIdx)) continue;
        final refTr = refTransitions[rIdx];
        if (refTr.fromState.trim().toLowerCase() == curFrom &&
            refTr.toState.trim().toLowerCase() == curTo) {
          matchedRefTrByCurIdx[cIdx] = rIdx;
          usedRefTrIndices.add(rIdx);
          break;
        }
      }
    }

    for (var cIdx = 0; cIdx < curTransitions.length; cIdx++) {
      final curTr = curTransitions[cIdx];
      final trLabel = '${curTr.fromState} → ${curTr.toState}';
      final rIdx = matchedRefTrByCurIdx[cIdx];
      if (rIdx == null) {
        entries.add(
          LifecycleDiffEntry(
            kind: AttributeDiffKind.added,
            itemKind: 'Transition',
            name: trLabel,
            summary: 'Nouvelle transition « $trLabel »',
          ),
        );
        continue;
      }
      final refTr = refTransitions[rIdx];
      final changes = <String>[
        if (refTr.fromState.trim() != curTr.fromState.trim())
          'Source (${refTr.fromState} → ${curTr.fromState})',
        if (refTr.toState.trim() != curTr.toState.trim())
          'Cible (${refTr.toState} → ${curTr.toState})',
        if (refTr.trigger.trim() != curTr.trigger.trim())
          'Déclencheur (${_fmtText(refTr.trigger)} → ${_fmtText(curTr.trigger)})',
        if (refTr.guardSummary.trim() != curTr.guardSummary.trim())
          'Garde (${_fmtText(refTr.guardSummary)} → ${_fmtText(curTr.guardSummary)})',
      ];
      entries.add(
        LifecycleDiffEntry(
          kind: changes.isEmpty
              ? AttributeDiffKind.unchanged
              : AttributeDiffKind.modified,
          itemKind: 'Transition',
          name: trLabel,
          summary: changes.isEmpty
              ? 'Transition « $trLabel » identique'
              : 'Transition « $trLabel » modifiée : ${changes.join(', ')}',
        ),
      );
    }

    for (var rIdx = 0; rIdx < refTransitions.length; rIdx++) {
      if (usedRefTrIndices.contains(rIdx)) continue;
      final refTr = refTransitions[rIdx];
      final trLabel = '${refTr.fromState} → ${refTr.toState}';
      entries.add(
        LifecycleDiffEntry(
          kind: AttributeDiffKind.removed,
          itemKind: 'Transition',
          name: trLabel,
          summary: 'Transition « $trLabel » non reprise',
        ),
      );
    }

    return entries;
  }

  // ---------------------------------------------------------------------------
  // Normalisation des références & descriptions
  // ---------------------------------------------------------------------------

  static BusinessObjectSpec _normalizeReferenceObjectForComparison({
    required BusinessObjectSpec referenceObject,
    required List<BusinessObjectSpec> currentFeatureObjects,
    required List<BusinessObjectSpec> sourceObjects,
    required SpecForgeProject project,
    required DomainCatalog? domainCatalog,
  }) {
    String normalizeTargetRef(String rawTarget) {
      final clean = rawTarget.trim();
      if (clean.isEmpty) return '';
      final lower = clean.toLowerCase();

      // 1. Résolution dans la source immédiate (Feature sœur, baseline ou domaine Design).
      final sourceMatch = _findObjectInList(sourceObjects, lower) ??
          _findObjectAcrossProjectAndCatalog(
            lower,
            project: project,
            domainCatalog: domainCatalog,
          );
      if (sourceMatch != null) {
        final techLower = sourceMatch.technicalName.toLowerCase();
        final currentMatch =
            currentFeatureObjects
                .where((o) => o.id == sourceMatch.id)
                .firstOrNull ??
            currentFeatureObjects
                .where((o) => o.technicalName.toLowerCase() == techLower)
                .firstOrNull;
        return currentMatch?.id ?? sourceMatch.technicalName;
      }

      // 2. Correspondance directe dans la Feature courante.
      final directCurrent = _findObjectInList(currentFeatureObjects, lower);
      if (directCurrent != null) {
        return directCurrent.id;
      }

      return clean;
    }

    BusinessAttribute normalizeAttr(BusinessAttribute attr) {
      final nextChildren = attr.children.isEmpty
          ? const <BusinessAttribute>[]
          : <BusinessAttribute>[
              for (final child in attr.children) normalizeAttr(child),
            ];
      if (attr.type == BusinessAttributeType.reference &&
          attr.referenceObjectId.trim().isNotEmpty) {
        final mapped = normalizeTargetRef(attr.referenceObjectId);
        return attr.copyWith(referenceObjectId: mapped, children: nextChildren);
      }
      return nextChildren.isEmpty && attr.children.isEmpty
          ? attr
          : attr.copyWith(children: nextChildren);
    }

    final normalizedAttrs = <BusinessAttribute>[
      for (final attr in referenceObject.attributes) normalizeAttr(attr),
    ];
    final normalizedRelations = <BusinessRelation>[
      for (final rel in referenceObject.relations)
        rel.copyWith(targetObjectId: normalizeTargetRef(rel.targetObjectId)),
    ];

    return referenceObject.copyWith(
      attributes: normalizedAttrs,
      relations: normalizedRelations,
    );
  }

  static BusinessObjectSpec? _findObjectInList(
    List<BusinessObjectSpec> objects,
    String lowerNeedle,
  ) {
    for (final obj in objects) {
      if (obj.id.toLowerCase() == lowerNeedle ||
          obj.technicalName.toLowerCase() == lowerNeedle) {
        return obj;
      }
    }
    return null;
  }

  static BusinessObjectSpec? _findObjectAcrossProjectAndCatalog(
    String lowerNeedle, {
    required SpecForgeProject project,
    required DomainCatalog? domainCatalog,
  }) {
    for (final feature in project.allFeatures) {
      final found = _findObjectInList(feature.businessObjects, lowerNeedle);
      if (found != null) return found;
    }
    if (domainCatalog != null) {
      for (final domain in domainCatalog.domains) {
        final contracts = domain.contracts;
        if (contracts == null) continue;
        for (final group in contracts.groups) {
          for (final entry in group.children) {
            final originId =
                contracts.details[entry.id]?.specOrigin?.specObjectId ?? '';
            final slugId =
                'obj_${BusinessAttribute.normalizeDslIdentifier(entry.name, fallback: 'objet').toLowerCase()}';
            if (entry.id.toLowerCase() == lowerNeedle ||
                entry.name.toLowerCase() == lowerNeedle ||
                slugId == lowerNeedle ||
                (originId.isNotEmpty &&
                    originId.toLowerCase() == lowerNeedle)) {
              return contracts.objectFor(entry);
            }
          }
        }
      }
    }
    return null;
  }

  static ({String canonicalKey, String displayLabel}) _resolveCanonicalTarget({
    required String rawId,
    required SpecForgeProject? primaryProject,
    required String? preferredFeatureId,
    required BusinessObjectSpec? selfObject,
    required SpecForgeProject? fallbackProject,
  }) {
    final clean = rawId.trim();
    if (clean.isEmpty) {
      return (canonicalKey: '', displayLabel: '—');
    }
    final lower = clean.toLowerCase();

    if (selfObject != null &&
        (selfObject.id.toLowerCase() == lower ||
            selfObject.technicalName.toLowerCase() == lower)) {
      return (
        canonicalKey: selfObject.technicalName.toLowerCase(),
        displayLabel: selfObject.technicalName,
      );
    }

    BusinessObjectSpec? lookupInProject(
      SpecForgeProject? proj,
      String? featId,
    ) {
      if (proj == null) return null;
      if (featId != null && featId.trim().isNotEmpty) {
        final feat = proj.featureById(featId.trim());
        if (feat != null) {
          final inFeat = _findObjectInList(feat.businessObjects, lower);
          if (inFeat != null) return inFeat;
        }
      }
      final inActive = _findObjectInList(proj.businessObjects, lower);
      if (inActive != null) return inActive;
      for (final feat in proj.allFeatures) {
        final inAny = _findObjectInList(feat.businessObjects, lower);
        if (inAny != null) return inAny;
      }
      return null;
    }

    final resolved =
        lookupInProject(primaryProject, preferredFeatureId) ??
        lookupInProject(fallbackProject, null);
    if (resolved != null) {
      return (
        canonicalKey: resolved.technicalName.toLowerCase(),
        displayLabel: resolved.technicalName,
      );
    }

    return (canonicalKey: lower, displayLabel: clean);
  }

  static bool _sameTargetCanonicalKey(String keyA, String keyB) {
    if (keyA == keyB) return true;
    final cleanA = keyA.startsWith('obj_') ? keyA.substring(4) : keyA;
    final cleanB = keyB.startsWith('obj_') ? keyB.substring(4) : keyB;
    return cleanA.isNotEmpty &&
        cleanA.replaceAll('_', '') == cleanB.replaceAll('_', '');
  }

  static bool _isEquivalentConvertedExternalReference({
    required BusinessAttribute refAttr,
    required BusinessAttribute curAttr,
    required BusinessObjectSpec currentObject,
    required BusinessObjectSpec referenceObject,
    required ObjectDiffReferenceTarget target,
    required SpecForgeProject? currentProject,
    required SpecForgeProject? referenceProject,
    DomainCatalog? domainCatalog,
  }) {
    const scalarIdTypes = <BusinessAttributeType>{
      BusinessAttributeType.uuid,
      BusinessAttributeType.integer,
      BusinessAttributeType.string,
      BusinessAttributeType.number,
    };

    bool matchesOneWay({
      required BusinessAttribute referenceSide,
      required BusinessObjectSpec referenceSideOwner,
      required SpecForgeProject? referenceSideProject,
      required String? referenceSideFeatureId,
      required SpecForgeProject? peerProject,
      required BusinessAttribute scalarSide,
    }) {
      if (referenceSide.type != BusinessAttributeType.reference ||
          !scalarIdTypes.contains(scalarSide.type)) {
        return false;
      }
      final match = _syntheticExternalRefNotePattern.firstMatch(
        scalarSide.description,
      );
      if (match == null) return false;
      final mentionedTarget = (match.group(1) ?? '').trim().toLowerCase();
      if (mentionedTarget.isEmpty) return false;

      final resolvedRef = _resolveCanonicalTarget(
        rawId: referenceSide.referenceObjectId,
        primaryProject: referenceSideProject,
        preferredFeatureId: referenceSideFeatureId,
        selfObject: referenceSideOwner,
        fallbackProject: peerProject,
      );

      // Recherche également le nom métier complet (`name`) de l'entité référencée
      // dans le projet et le catalogue Design.
      String? resolvedHumanNameLower;
      final refNeedleLower = referenceSide.referenceObjectId.trim().toLowerCase();
      for (final proj in <SpecForgeProject?>[
        referenceSideProject,
        peerProject,
      ]) {
        if (proj == null) continue;
        for (final feat in proj.allFeatures) {
          for (final o in feat.businessObjects) {
            if (o.id.toLowerCase() == refNeedleLower ||
                o.technicalName.toLowerCase() == resolvedRef.canonicalKey) {
              resolvedHumanNameLower = o.name.trim().toLowerCase();
              break;
            }
          }
          if (resolvedHumanNameLower != null) break;
        }
        if (resolvedHumanNameLower != null) break;
      }
      if (resolvedHumanNameLower == null && domainCatalog != null) {
        for (final domain in domainCatalog.domains) {
          final contracts = domain.contracts;
          if (contracts == null) continue;
          for (final group in contracts.groups) {
            for (final entry in group.children) {
              final modelObj = contracts.objectFor(entry);
              final originId =
                  contracts.details[entry.id]?.specOrigin?.specObjectId ?? '';
              final slugId =
                  'obj_${BusinessAttribute.normalizeDslIdentifier(entry.name, fallback: 'objet').toLowerCase()}';
              if (entry.id.toLowerCase() == refNeedleLower ||
                  entry.name.toLowerCase() == resolvedRef.canonicalKey ||
                  modelObj.technicalName.toLowerCase() ==
                      resolvedRef.canonicalKey ||
                  slugId == refNeedleLower ||
                  (originId.isNotEmpty &&
                      originId.toLowerCase() == refNeedleLower)) {
                resolvedHumanNameLower = modelObj.name.trim().toLowerCase();
                break;
              }
            }
            if (resolvedHumanNameLower != null) break;
          }
          if (resolvedHumanNameLower != null) break;
        }
      }

      return mentionedTarget == resolvedRef.canonicalKey ||
          mentionedTarget ==
              referenceSide.referenceObjectId.trim().toLowerCase() ||
          (resolvedHumanNameLower != null &&
              mentionedTarget == resolvedHumanNameLower);
    }

    if (target.kind != ObjectDiffReferenceKind.designDomain &&
        !(target.kind == ObjectDiffReferenceKind.syncBaseline &&
            target.domainId != null)) {
      return false;
    }

    return matchesOneWay(
          referenceSide: curAttr,
          referenceSideOwner: currentObject,
          referenceSideProject: currentProject,
          referenceSideFeatureId: currentProject?.activeFeature.id,
          peerProject: referenceProject,
          scalarSide: refAttr,
        ) ||
        matchesOneWay(
          referenceSide: refAttr,
          referenceSideOwner: referenceObject,
          referenceSideProject: referenceProject,
          referenceSideFeatureId: target.featureId,
          peerProject: currentProject,
          scalarSide: curAttr,
        );
  }

  static String _normalizeDescriptionForComparison(
    String raw, {
    required bool stripDesignMarkers,
    required bool stripExternalRefNote,
  }) {
    var value = raw.trim();
    if (value.isEmpty) return '';
    if (stripDesignMarkers) {
      value = value.replaceAll(_syntheticVoMarkerPattern, '').trim();
    }
    if (stripExternalRefNote) {
      value = value.replaceAll(_syntheticExternalRefNotePattern, '').trim();
    }
    return value;
  }

  // ---------------------------------------------------------------------------
  // Formatage des contraintes et valeurs d'affichage
  // ---------------------------------------------------------------------------

  static bool _sameAttributeConstraints(
    BusinessAttribute a,
    BusinessAttribute b,
  ) {
    if (a.constraints.trim() != b.constraints.trim()) return false;
    if (a.schemaConstraints.isEmpty && b.schemaConstraints.isEmpty) {
      return true;
    }
    return _canonicalJsonString(a.schemaConstraints.toSchemaMap()) ==
        _canonicalJsonString(b.schemaConstraints.toSchemaMap());
  }

  static String _formatAttributeConstraints(BusinessAttribute attr) {
    final parts = <String>[];
    if (attr.schemaConstraints.isNotEmpty) {
      final summary = attr.schemaConstraints.formatSummary().trim();
      parts.add(
        summary.isNotEmpty
            ? summary
            : _canonicalJsonString(attr.schemaConstraints.toSchemaMap()),
      );
    }
    final freeText = attr.constraints.trim();
    if (freeText.isNotEmpty) {
      parts.add(freeText);
    }
    return parts.isEmpty ? '—' : parts.join(' · ');
  }

  static String _canonicalAttributeConstraintsJson(BusinessAttribute attr) {
    final payload = <String, Object?>{
      if (attr.schemaConstraints.isNotEmpty)
        'schema': _canonicalizeValue(attr.schemaConstraints.toSchemaMap()),
      if (attr.constraints.trim().isNotEmpty) 'text': attr.constraints.trim(),
    };
    return payload.isEmpty ? '—' : jsonEncode(payload);
  }

  static String _canonicalJsonString(Object? value) =>
      jsonEncode(_canonicalizeValue(value));

  static Object? _canonicalizeValue(Object? value) {
    if (value is Map) {
      final sortedKeys = value.keys.map((k) => '$k').toList()..sort();
      return <String, Object?>{
        for (final k in sortedKeys) k: _canonicalizeValue(value[k]),
      };
    }
    if (value is List) {
      return <Object?>[for (final item in value) _canonicalizeValue(item)];
    }
    return value;
  }

  static String _fmtBool(bool value) => value ? 'oui' : 'non';

  static String _fmtText(String? raw) {
    final trimmed = raw?.trim() ?? '';
    return trimmed.isEmpty ? '—' : trimmed;
  }
}
