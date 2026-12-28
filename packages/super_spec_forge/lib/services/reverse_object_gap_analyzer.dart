/// Contrôle d'écart entre les objets métier d'un Reverse Spec et les modèles
/// métier d'un Reverse Design Backend ([ReverseObjectGapAnalyzer]).
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_spec_bundle.dart';
import '../models/value_object_spec.dart';
import 'reverse_spec_attribute_catalog.dart';

/// Modèle métier Backend sans équivalent parmi les objets métier Spec.
@immutable
class ReverseObjectGap {
  /// Construit un écart à arbitrer.
  ReverseObjectGap({
    required this.technicalName,
    required this.title,
    required this.contractType,
    required List<String> criteria,
    required List<String> usedBy,
    required List<String> fields,
    required List<String> evidenceRefs,
  }) : criteria = List<String>.unmodifiable(criteria),
       usedBy = List<String>.unmodifiable(usedBy),
       fields = List<String>.unmodifiable(fields),
       evidenceRefs = List<String>.unmodifiable(evidenceRefs);

  /// Nom technique du modèle Backend.
  final String technicalName;

  /// Libellé métier.
  final String title;

  /// `model`, `part` ou `valueObject` (Value Object composite).
  final String contractType;

  /// Critères d'objet métier remplis : `identity`, `rules`, `shared`.
  final List<String> criteria;

  /// Modèles Backend qui utilisent celui-ci.
  final List<String> usedBy;

  /// Noms des champs.
  final List<String> fields;

  /// Preuves source.
  final List<String> evidenceRefs;

  /// Sérialise l'écart en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'technicalName': technicalName,
    'title': title,
    'contractType': contractType,
    'criteria': criteria,
    'usedBy': usedBy,
    'fields': fields,
    if (evidenceRefs.isNotEmpty) 'evidenceRefs': evidenceRefs,
  };
}

/// Rapport d'écart Spec ↔ Backend.
@immutable
class ReverseObjectGapReport {
  /// Construit un rapport immuable.
  ReverseObjectGapReport({
    required this.comparedCount,
    required this.matchedCount,
    required this.ignoredContractsCount,
    required List<ReverseObjectGap> gaps,
    required List<ReverseSpecObjectExclusion> excluded,
    required List<String> specOnly,
    List<String> embedded = const <String>[],
  }) : gaps = List<ReverseObjectGap>.unmodifiable(gaps),
       excluded = List<ReverseSpecObjectExclusion>.unmodifiable(excluded),
       specOnly = List<String>.unmodifiable(specOnly),
       embedded = List<String>.unmodifiable(embedded);

  /// Modèles métier Backend comparés.
  final int comparedCount;

  /// Modèles disposant d'un équivalent Spec.
  final int matchedCount;

  /// Contrats hors comparaison (DTO, messages, composants techniques).
  final int ignoredContractsCount;

  /// Modèles à créer en Spec ou à écarter, du plus au moins probable.
  final List<ReverseObjectGap> gaps;

  /// Modèles déjà écartés avec une raison.
  final List<ReverseSpecObjectExclusion> excluded;

  /// Objets métier Spec introuvables côté Backend.
  final List<String> specOnly;

  /// Modèles sans identité, règle ni partage : ils restent des sous-objets de
  /// l'attribut qui les porte, sans objet métier à créer.
  final List<String> embedded;
}

/// Compare les objets métier des deux audits par nom technique.
abstract final class ReverseObjectGapAnalyzer {
  static const Set<String> _businessContractTypes = <String>{'model', 'part'};

  /// Compare [spec] et [backend].
  static ReverseObjectGapReport compare(
    ReverseSpecBundle spec,
    ReverseDesignBackendBundle backend,
  ) {
    final specNames = <String>{};
    final specObjects = [
      for (final ctx in spec.contextFilesByBcId.values) ...ctx.businessObjects,
    ];
    for (final object in specObjects) {
      specNames.addAll(object.technicalNames.map(_key));
    }
    final exclusions = {
      for (final e in spec.objectExclusions)
        if (e.technicalName.isNotEmpty && e.reason.isNotEmpty)
          _key(e.technicalName): e,
    };

    final contracts = [
      for (final c in backend.contracts)
        if (_businessContractTypes.contains(c.contractType)) c,
    ];
    final valueObjects = [
      for (final v in backend.valueObjects)
        if (v.spec.kind == ValueObjectKind.composite) v,
    ];

    // Les références pointent un identifiant ou un nom technique.
    final nameByRef = <String, String>{
      for (final c in contracts) ...{
        _key(c.object.id): _key(c.technicalName),
        _key(c.technicalName): _key(c.technicalName),
      },
      for (final v in valueObjects) ...{
        _key(v.spec.id): _key(v.spec.technicalName),
        _key(v.spec.technicalName): _key(v.spec.technicalName),
      },
    };
    final usedBy = <String, Set<String>>{};
    void link(String owner, String ref) {
      final target = nameByRef[_key(ref)];
      if (target != null && target != _key(owner)) {
        usedBy.putIfAbsent(target, () => <String>{}).add(owner);
      }
    }

    void linkAttributes(String owner, List<BusinessAttribute> attributes) {
      for (final attribute in attributes) {
        link(owner, attribute.referenceObjectId);
        link(owner, attribute.valueObjectId);
        linkAttributes(owner, attribute.children);
      }
    }

    for (final c in contracts) {
      linkAttributes(c.technicalName, c.object.attributes);
      for (final relation in c.object.relations) {
        link(c.technicalName, relation.targetObjectId);
      }
    }
    for (final v in valueObjects) {
      linkAttributes(v.spec.technicalName, v.spec.fields);
    }

    final gaps = <ReverseObjectGap>[];
    final excluded = <ReverseSpecObjectExclusion>[];
    final embedded = <String>[];
    final compared = <String>{};
    var matchedCount = 0;

    void inspect({
      required String technicalName,
      required String title,
      required String contractType,
      required bool hasIdentity,
      required bool hasRules,
      required List<BusinessAttribute> fields,
      required List<String> evidenceRefs,
    }) {
      final key = _key(technicalName);
      if (!compared.add(key)) return;
      if (specNames.contains(key)) {
        matchedCount++;
        return;
      }
      if (exclusions[key] case final exclusion?) {
        excluded.add(exclusion);
        return;
      }
      final owners = usedBy[key] ?? const <String>{};
      final criteria = [
        if (hasIdentity) 'identity',
        if (hasRules) 'rules',
        // `CreateSaleData` et `SaleData` décrivent le même parent.
        if (owners.map(ReverseSpecAttributeCatalog.technicalStem).toSet().length >
            1)
          'shared',
      ];
      if (criteria.isEmpty) {
        embedded.add(technicalName);
        return;
      }
      gaps.add(
        ReverseObjectGap(
          technicalName: technicalName,
          title: title,
          contractType: contractType,
          criteria: criteria,
          usedBy: owners.toList()..sort(),
          fields: [for (final f in fields) f.name],
          evidenceRefs: evidenceRefs,
        ),
      );
    }

    for (final c in contracts) {
      inspect(
        technicalName: c.technicalName,
        title: c.title,
        contractType: c.contractType,
        hasIdentity:
            c.object.aggregateRoot ||
            c.object.lifecycleStates.isNotEmpty ||
            c.object.attributes.any((a) => a.unique || a.name == 'id'),
        hasRules: c.businessRules.isNotEmpty,
        fields: c.object.attributes,
        evidenceRefs: c.evidenceRefs,
      );
    }
    for (final v in valueObjects) {
      inspect(
        technicalName: v.spec.technicalName,
        title: v.spec.name,
        contractType: 'valueObject',
        hasIdentity: false,
        hasRules: v.spec.crossFieldRules.isNotEmpty,
        fields: v.spec.fields,
        evidenceRefs: v.evidenceRefs,
      );
    }
    gaps.sort((a, b) {
      final byCriteria = b.criteria.length.compareTo(a.criteria.length);
      return byCriteria != 0
          ? byCriteria
          : a.technicalName.compareTo(b.technicalName);
    });

    final backendNames = {
      for (final c in backend.contracts) _key(c.technicalName),
      for (final v in backend.valueObjects) _key(v.spec.technicalName),
    };
    return ReverseObjectGapReport(
      comparedCount: compared.length,
      matchedCount: matchedCount,
      ignoredContractsCount: backend.contracts.length - contracts.length,
      gaps: gaps,
      excluded: excluded,
      embedded: embedded..sort(),
      specOnly: [
        for (final object in specObjects)
          if (!object.technicalNames.map(_key).any(backendNames.contains))
            object.name,
      ],
    );
  }

  static String _key(String raw) => raw.trim().toLowerCase();
}
