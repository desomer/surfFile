/// Dit ce qu'un projet ajoute, modifie ou laisse en l'état dans l'existant
/// ([ProjectChangeAnalyzer]), avec l'avant et l'après de chaque modification.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/feature_closure.dart';
import '../models/implementation_state.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import 'existing_change_tracker.dart';

/// Propriété modifiée. Vide d'un côté : ajoutée ou retirée.
typedef ProjectFieldChange = ({String label, String before, String after});

/// Élément du projet, comparé à l'existant.
@immutable
class ProjectChange {
  /// Crée une entrée.
  ProjectChange({
    required this.featureId,
    required this.featureLabel,
    required this.kind,
    required this.id,
    required this.code,
    required this.label,
    required this.state,
    List<ProjectFieldChange> fields = const [],
  }) : fields = List<ProjectFieldChange>.unmodifiable(fields);

  /// Feature qui porte l'élément.
  final String featureId;

  /// Son libellé.
  final String featureLabel;

  /// Nature de l'élément.
  final ClosureArtifactKind kind;

  /// Identifiant dans la feature.
  final String id;

  /// Code métier, ou vide.
  final String code;

  /// Libellé.
  final String label;

  /// À créer, à modifier ou existant.
  final ImplementationState state;

  /// Ce qui a changé. Vide pour un élément « À modifier » déclaré à la main :
  /// son contenu d'origine n'est pas connu.
  final List<ProjectFieldChange> fields;
}

/// Compare les éléments d'un projet à leur contenu d'origine.
abstract final class ProjectChangeAnalyzer {
  /// Éléments des features actives de [project], par feature puis par nature.
  /// Une feature abandonnée ou archivée ne change rien.
  static List<ProjectChange> analyze(SpecForgeProject project) => [
    for (final feature in project.allFeatures)
      if (!feature.effectiveStatus.isExcluded) ..._changesOf(feature),
  ];

  /// Résumé Markdown des ajouts et modifications de [changes], pour une revue.
  static String toMarkdown(String projectName, List<ProjectChange> changes) {
    final out = StringBuffer('# Ce que change « $projectName »\n');
    for (final state in [
      ImplementationState.toModify,
      ImplementationState.toCreate,
    ]) {
      final items = changes.where((c) => c.state == state).toList();
      if (items.isEmpty) continue;
      out.write('\n## ${state.label} (${items.length})\n');
      for (final item in items) {
        out.write(
          '\n- **${item.kind.label}** '
          '${item.code.isEmpty ? '' : '${item.code} · '}${item.label}',
        );
        for (final f in item.fields) {
          String flat(String text) =>
              text.isEmpty ? '∅' : text.replaceAll(RegExp(r'\s*\n\s*'), ' / ');
          out.write(
            '\n  - ${f.label} : ${flat(f.before)} → ${flat(f.after)}',
          );
        }
      }
      out.write('\n');
    }
    final kept = changes
        .where((c) => c.state == ImplementationState.existing)
        .length;
    if (kept > 0) out.write('\n$kept élément(s) existant(s) inchangé(s).\n');
    return out.toString();
  }

  static Iterable<ProjectChange> _changesOf(SpecFeatureSpec feature) {
    final names = _namesOf(feature);
    ProjectChange change(
      ClosureArtifactKind kind,
      Object item,
      String id,
      String code,
      String label,
    ) {
      final state = feature.implementationStateOf(id);
      final original = feature.existingOriginals[id] ?? '';
      return ProjectChange(
        featureId: feature.id,
        featureLabel: feature.displayLabel,
        kind: kind,
        id: id,
        code: code.trim(),
        label: label.trim().isEmpty ? id : label.trim(),
        state: state,
        fields: state == ImplementationState.toModify && original.isNotEmpty
            ? _compare(original, ExistingChangeTracker.contentOf(item), names)
            : const [],
      );
    }

    final cdc = feature.cahierDesCharges;
    return [
      for (final r in cdc.functionalRequirements)
        change(ClosureArtifactKind.requirement, r, r.id, r.code, r.title),
      for (final r in cdc.nonFunctionalRequirements)
        change(ClosureArtifactKind.requirement, r, r.id, r.code, r.title),
      for (final r in feature.businessRules)
        change(ClosureArtifactKind.businessRule, r, r.id, r.code, r.title),
      for (final o in feature.businessObjects)
        change(ClosureArtifactKind.businessObject, o, o.id, '', o.name),
      for (final s in feature.uxSpec.screens)
        change(ClosureArtifactKind.screen, s, s.id, s.code, s.name),
    ];
  }

  /// Noms lisibles des identifiants cités par les éléments.
  static Map<String, String> _namesOf(SpecFeatureSpec feature) => {
    for (final p in feature.vision.personas) p.id: p.name,
    for (final m in feature.cahierDesCharges.modules) m.id: m.name,
    for (final u in feature.cahierDesCharges.useCases) u.id: u.title,
    for (final r in feature.cahierDesCharges.functionalRequirements)
      r.id: r.code.isEmpty ? r.title : r.code,
    for (final r in feature.cahierDesCharges.nonFunctionalRequirements)
      r.id: r.code.isEmpty ? r.title : r.code,
    for (final r in feature.businessRules)
      r.id: r.code.isEmpty ? r.title : r.code,
    for (final o in feature.businessObjects) o.id: o.name,
    for (final r in feature.uxSpec.navigation.routes) r.id: r.path,
  };

  static List<ProjectFieldChange> _compare(
    String before,
    String after,
    Map<String, String> names,
  ) {
    final Object? old;
    try {
      old = jsonDecode(before);
    } on FormatException {
      return const [];
    }
    if (old is! Map) return const [];
    return _Differ(names).diff('', old, jsonDecode(after) as Map);
  }
}

/// Libellés des propriétés. Une propriété absente d'ici garde son nom technique.
const Map<String, String> _labels = {
  'name': 'Nom',
  'title': 'Titre',
  'technicalName': 'Nom technique',
  'extendsObjectId': 'Hérite de',
  'description': 'Description',
  'aggregateRoot': 'Racine d’agrégat',
  'valueObject': 'Objet valeur',
  'attributes': 'Attribut',
  'children': 'Attribut',
  'relations': 'Relation',
  'lifecycleStates': 'État',
  'lifecycleTransitions': 'Transition',
  'type': 'Type',
  'required': 'Obligatoire',
  'nullable': 'Accepte le vide',
  'unique': 'Unique',
  'isArray': 'Liste',
  'enumValues': 'Valeurs',
  'defaultValue': 'Valeur par défaut',
  'constraints': 'Contraintes',
  'schemaConstraints': 'Contraintes de schéma',
  'referenceObjectId': 'Référence',
  'targetObjectId': 'Cible',
  'cardinality': 'Cardinalité',
  'moduleId': 'Module',
  'priority': 'Priorité',
  'actorIds': 'Acteurs',
  'acceptanceCriteria': 'Critères d’acceptation',
  'category': 'Catégorie',
  'targetMetric': 'Mesure visée',
  'parentRuleCode': 'Règle parente',
  'targetObjectIds': 'Objets concernés',
  'targetAttributes': 'Attributs concernés',
  'trigger': 'Quand',
  'condition': 'Si',
  'effect': 'Alors',
  'errorMessage': 'Message d’erreur',
  'examples': 'Exemples',
  'active': 'Active',
  'detailedSpec': 'Règle détaillée',
  'detailAttachments': 'Pièce jointe',
  'routeId': 'Route',
  'pattern': 'Modèle d’écran',
  'purpose': 'But',
  'personaIds': 'Acteurs',
  'useCaseIds': 'Cas d’usage',
  'requirementIds': 'Exigences',
  'primaryObjectId': 'Objet principal',
  'businessRuleIds': 'Règles',
  'businessObjectId': 'Objet',
  'attributeNames': 'Champs',
  'zones': 'Zone',
  'slots': 'Bloc',
  'actions': 'Action',
  'states': 'États d’écran',
  'label': 'Libellé',
  'targetRouteId': 'Mène à',
};

class _Differ {
  const _Differ(this.names);

  final Map<String, String> names;

  List<ProjectFieldChange> diff(
    String prefix,
    Map<Object?, Object?> before,
    Map<Object?, Object?> after,
  ) => [
    for (final key in {...before.keys, ...after.keys})
      if (key != 'id')
        ..._field(prefix, '$key', before[key], after[key]),
  ];

  Iterable<ProjectFieldChange> _field(
    String prefix,
    String key,
    Object? before,
    Object? after,
  ) sync* {
    if (jsonEncode(before) == jsonEncode(after)) return;
    final label = _labels[key] ?? key;
    final path = prefix.isEmpty ? label : '$prefix · $label';
    if (_isMaps(before) && _isMaps(after) && (before ?? after) is List) {
      yield* _items(prefix, label, before as List? ?? [], after as List? ?? []);
    } else if (before is Map || after is Map) {
      yield* diff(
        path,
        before is Map ? before : const {},
        after is Map ? after : const {},
      );
    } else {
      final old = _text(key, before);
      final next = _text(key, after);
      if (old != next) yield (label: path, before: old, after: next);
    }
  }

  /// Vrai pour une liste d'éléments nommés, ou son absence.
  static bool _isMaps(Object? value) =>
      value == null || (value is List && value.every((item) => item is Map));

  /// Rapproche les éléments par identifiant, sinon par nom : un attribut
  /// renommé reste le même.
  Iterable<ProjectFieldChange> _items(
    String prefix,
    String label,
    List<Object?> before,
    List<Object?> after,
  ) sync* {
    final left = [...before.cast<Map<Object?, Object?>>()];
    String path(Map<Object?, Object?> item) => [
      if (prefix.isNotEmpty) prefix,
      '$label ${_nameOf(item)}'.trim(),
    ].join(' · ');
    for (final item in after.cast<Map<Object?, Object?>>()) {
      var index = item['id'] == null
          ? -1
          : left.indexWhere((old) => old['id'] == item['id']);
      if (index < 0) {
        index = left.indexWhere((old) => _nameOf(old) == _nameOf(item));
      }
      if (index < 0) {
        yield (label: path(item), before: '', after: _summary(item));
        continue;
      }
      yield* diff(path(item), left.removeAt(index), item);
    }
    for (final item in left) {
      yield (label: path(item), before: _summary(item), after: '');
    }
  }

  static String _nameOf(Map<Object?, Object?> item) {
    for (final key in const ['name', 'title', 'label', 'zone', 'trigger']) {
      if (item[key] case final String value when value.trim().isNotEmpty) {
        return '« ${value.trim()} »';
      }
    }
    return '';
  }

  String _summary(Map<Object?, Object?> item) {
    final parts = [
      for (final key in const [
        'type',
        'cardinality',
        'referenceObjectId',
        'targetObjectId',
        'description',
      ])
        if (_text(key, item[key]) case final text when text.isNotEmpty) text,
      if (item['required'] == true) 'obligatoire',
    ];
    return parts.isEmpty ? 'présent' : parts.join(', ');
  }

  String _text(String key, Object? value) => switch (value) {
    null => '',
    true => 'Oui',
    false => 'Non',
    final List<Object?> list => list.map((v) => _text(key, v)).join('\n'),
    final Map<Object?, Object?> map => map.entries
        .map((e) => '${_labels[e.key] ?? e.key} : ${_text('${e.key}', e.value)}')
        .join(', '),
    _ when key == 'type' =>
      BusinessAttributeType.values
              .where((t) => t.name == value || t.dslKeyword == value)
              .firstOrNull
              ?.label ??
          '$value',
    _ when key == 'priority' =>
      RequirementPriority.values
              .where((p) => p.name == value)
              .firstOrNull
              ?.label ??
          '$value',
    _ => names[value] ?? '$value',
  };
}
