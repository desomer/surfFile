/// Compare le contenu d'un Reverse Spec et d'un Reverse Design Backend du même
/// code : règles de gestion, états et valeurs d'énumération
/// ([ReverseConsistencyAnalyzer]).
library;

import 'package:flutter/foundation.dart';

import '../models/business_rule_spec.dart';
import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_spec_bundle.dart';
import 'reverse_spec_attribute_catalog.dart';
import 'reverse_spec_project_importer.dart';

/// Nature d'une incohérence entre les deux audits.
enum ReverseInconsistencyKind {
  /// Règle décrite par un seul des deux audits.
  ruleMissing('Règle absente d’un audit'),

  /// Même code, contenu différent.
  ruleDifferent('Règle décrite différemment'),

  /// États différents pour le même objet.
  statesDifferent('États différents'),

  /// Valeurs d'énumération différentes pour le même attribut.
  enumDifferent('Valeurs différentes'),

  /// Valeurs de l'énumération du statut absentes du cycle de vie.
  statesIncomplete('Cycle de vie peut-être incomplet');

  /// Construit une nature.
  const ReverseInconsistencyKind(this.label);

  /// Libellé français.
  final String label;
}

/// Incohérence à vérifier dans le code.
@immutable
class ReverseInconsistency {
  /// Construit une incohérence.
  const ReverseInconsistency({
    required this.kind,
    required this.subject,
    required this.message,
  });

  /// Nature.
  final ReverseInconsistencyKind kind;

  /// Règle, objet ou attribut concerné.
  final String subject;

  /// Explication.
  final String message;

  /// Sérialise l'incohérence en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'subject': subject,
    'message': message,
  };
}

/// Relève les contradictions entre les deux audits, sans désigner le fautif :
/// le code source départage.
abstract final class ReverseConsistencyAnalyzer {
  /// Compare [spec] et [backend].
  static List<ReverseInconsistency> compare(
    ReverseSpecBundle spec,
    ReverseDesignBackendBundle backend,
  ) {
    final catalog = ReverseSpecAttributeCatalog(spec, backend: backend);
    return List<ReverseInconsistency>.unmodifiable([
      ..._compareRules(spec, backend),
      for (final ctx in spec.contextFilesByBcId.values)
        for (final object in ctx.businessObjects)
          ..._compareObject(object, catalog, backend),
    ]);
  }

  static Iterable<ReverseInconsistency> _compareRules(
    ReverseSpecBundle spec,
    ReverseDesignBackendBundle backend,
  ) sync* {
    final specRules = <String, ReverseSpecBusinessRule>{};
    for (final rule in [
      ...spec.macroBusinessRules,
      for (final ctx in spec.contextFilesByBcId.values) ...ctx.businessRules,
    ]) {
      final code = rule.code.trim().toUpperCase();
      if (code.isNotEmpty) specRules.putIfAbsent(code, () => rule);
    }
    final backendRules = <String, List<(String, BusinessRuleSpec)>>{};
    for (final contract in backend.contracts) {
      for (final rule in contract.businessRules) {
        final code = rule.code.trim().toUpperCase();
        if (code.isEmpty) continue;
        backendRules.putIfAbsent(code, () => []).add((
          contract.technicalName,
          rule,
        ));
      }
    }
    // Un audit Backend sans aucune règle n'en a pas cherché.
    if (backendRules.isEmpty || specRules.isEmpty) return;
    for (final code in specRules.keys) {
      if (backendRules.containsKey(code)) continue;
      yield ReverseInconsistency(
        kind: ReverseInconsistencyKind.ruleMissing,
        subject: code,
        message:
            'Présente dans le Reverse Spec seulement : « ${specRules[code]!.title} ».',
      );
    }
    for (final MapEntry(key: code, value: rules) in backendRules.entries) {
      final specRule = specRules[code];
      if (specRule == null) {
        yield ReverseInconsistency(
          kind: ReverseInconsistencyKind.ruleMissing,
          subject: code,
          message:
              'Présente dans le Reverse Backend seulement (${rules.first.$1}) : « ${rules.first.$2.title} ».',
        );
        continue;
      }
      for (final (owner, rule) in rules) {
        final reason = _ruleDifference(specRule, rule);
        if (reason == null) continue;
        yield ReverseInconsistency(
          kind: ReverseInconsistencyKind.ruleDifferent,
          subject: code,
          message:
              '$reason. Spec : « ${specRule.title} » ; Backend ($owner) : « ${rule.title} ».',
        );
        break;
      }
    }
  }

  static String? _ruleDifference(
    ReverseSpecBusinessRule spec,
    BusinessRuleSpec backend,
  ) {
    final specText = '${spec.title} ${spec.condition} ${spec.effect}';
    final backendText =
        '${backend.title} ${backend.condition} ${backend.effect}';
    // Un seuil différent (20 % ou 30 %) compte plus que la formulation.
    if (spec.condition.isNotEmpty && backend.condition.isNotEmpty) {
      final a = _numbers('${spec.condition} ${spec.effect}');
      final b = _numbers('${backend.condition} ${backend.effect}');
      // Un audit peut illustrer la règle par des valeurs supplémentaires.
      if (!a.containsAll(b) && !b.containsAll(a)) {
        return 'Valeurs chiffrées différentes (${a.join(', ')} / ${b.join(', ')})';
      }
    }
    final a = _words(specText);
    final b = _words(backendText);
    if (a.length < 3 || b.length < 3) return null;
    final shared = a.intersection(b).length;
    final smallest = a.length < b.length ? a.length : b.length;
    return shared / smallest < 0.25
        ? 'Les deux descriptions n’ont presque rien en commun'
        : null;
  }

  static Iterable<ReverseInconsistency> _compareObject(
    ReverseSpecBusinessObject object,
    ReverseSpecAttributeCatalog catalog,
    ReverseDesignBackendBundle backend,
  ) sync* {
    final states = {
      for (final name in object.lifecycleStates) _state(name): name,
    };
    final contract = catalog.backendObjectOf(object);
    if (states.isNotEmpty && contract != null) {
      final others = {
        for (final s in contract.lifecycleStates) _state(s.name): s.name,
      };
      if (others.isNotEmpty) {
        final difference = _difference(states, others);
        if (difference != null) {
          yield ReverseInconsistency(
            kind: ReverseInconsistencyKind.statesDifferent,
            subject: object.name,
            message: difference,
          );
        }
      }
    }

    for (final MapEntry(key: name, value: detail)
        in object.attributeDetails.entries) {
      if (detail.enumValues.isEmpty) continue;
      final other = catalog.backendAttributeOf(object, name);
      if (other == null || other.enumValues.isEmpty) continue;
      final difference = _difference(
        {for (final v in detail.enumValues) v.trim().toLowerCase(): v},
        {for (final v in other.enumValues) v.trim().toLowerCase(): v},
      );
      if (difference == null) continue;
      yield ReverseInconsistency(
        kind: ReverseInconsistencyKind.enumDifferent,
        subject: '${object.name}.$name',
        message: difference,
      );
    }

    if (states.length < 2) return;
    // Plus petite énumération qui contient tous les états décrits.
    List<String>? closest;
    for (final values in [
      for (final v in backend.valueObjects) v.spec.enumValues,
      for (final a in catalog.attributesOf(object)) a.enumValues,
    ]) {
      final keys = values.map(_state).toSet();
      if (keys.length <= states.length || !keys.containsAll(states.keys)) {
        continue;
      }
      if (closest == null || values.length < closest.length) closest = values;
    }
    if (closest == null) return;
    final missing = closest
        .where((v) => !states.containsKey(_state(v)))
        .toList(growable: false);
    yield ReverseInconsistency(
      kind: ReverseInconsistencyKind.statesIncomplete,
      subject: object.name,
      message:
          '${missing.length} valeur(s) de l’énumération du statut hors du cycle de vie : ${_list(missing)}. Vérifie lesquelles sont de vrais états.',
    );
  }

  static String? _difference(
    Map<String, String> spec,
    Map<String, String> backend,
  ) {
    final onlySpec = [
      for (final e in spec.entries)
        if (!backend.containsKey(e.key)) e.value,
    ];
    final onlyBackend = [
      for (final e in backend.entries)
        if (!spec.containsKey(e.key)) e.value,
    ];
    if (onlySpec.isEmpty && onlyBackend.isEmpty) return null;
    return [
      if (onlySpec.isNotEmpty) 'Spec seulement : ${_list(onlySpec)}.',
      if (onlyBackend.isNotEmpty) 'Backend seulement : ${_list(onlyBackend)}.',
    ].join(' ');
  }

  static String _list(List<String> values) => values.length <= 40
      ? values.join(', ')
      : '${values.take(40).join(', ')}… (+${values.length - 40})';

  static String _state(String raw) =>
      ReverseSpecProjectImporter.lifecycleStateCode(raw);

  static Set<String> _numbers(String text) => {
    for (final m in RegExp(
      r'(?<![\p{L}\d_#-])\d+(?:[.,]\d+)?(?![\p{L}\d_])',
      unicode: true,
    ).allMatches(text))
      m[0]!.replaceAll(',', '.'),
  };

  static Set<String> _words(String text) => {
    for (final m in RegExp(
      r'[\p{L}\d]{4,}',
      unicode: true,
    ).allMatches(text.toLowerCase()))
      // Rapproche les accords et conjugaisons (`facturée`, `facturer`).
      m[0]!.length > 6 ? m[0]!.substring(0, 6) : m[0]!,
  };
}
