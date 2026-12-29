/// Relevé des valeurs du projet qu'un import Reverse a conservées alors que
/// l'audit en propose d'autres ([ReverseKeptDifference]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Valeur conservée par une fusion alors que l'audit en propose une autre.
@immutable
class ReverseKeptDifference {
  /// Crée une différence conservée.
  const ReverseKeptDifference({
    required this.artifactName,
    required this.field,
    required this.keptValue,
    required this.auditValue,
  });

  /// Élément concerné (contrat, cas d'usage, appel, exigence…).
  final String artifactName;

  /// Chemin du champ (ex. `attributes.offset.constraints`).
  final String field;

  /// Valeur conservée (vide si absente).
  final String keptValue;

  /// Valeur proposée par l'audit et non appliquée.
  final String auditValue;

  /// Sérialise la différence pour les outils MCP.
  Map<String, Object?> toJson() => <String, Object?>{
    'artifact': artifactName,
    'field': field,
    'kept': keptValue,
    'audit': auditValue,
  };

  /// Identité, liens internes, réglages propres au projet ou valeurs par défaut
  /// que l'audit n'a pas forcément énoncées.
  static const Set<String> _untrackedKeys = <String>{
    'id',
    'code',
    'technicalName',
    'version',
    'serviceId',
    'states',
    'aggregateRoot',
    'valueObject',
    'relations',
    'targetObjectIds',
    'category',
    'priority',
    'active',
    'actorId',
    'actorIds',
    'moduleId',
    'order',
  };

  static String? _identity(Object? item) {
    if (item is! Map) return null;
    final source = item['sourcePath'];
    final target = item['targetPath'];
    if (source is String && target is String) return '$source → $target';
    for (final key in const <String>[
      'code',
      'name',
      'step',
      'title',
      'externalStatusOrCode',
    ]) {
      final value = item[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  static String _show(Object? value) => switch (value) {
    null => '',
    final String text => text.trim(),
    _ => jsonEncode(value),
  };

  static bool _isEmpty(Object? value) =>
      value == null ||
      (value is String && value.trim().isEmpty) ||
      (value is Iterable && value.isEmpty) ||
      (value is Map && value.isEmpty);

  /// Relève dans [out] ce que [audit] énonce et que [kept] ne reprend pas.
  static void collect(
    String artifactName, {
    required Map<Object?, Object?> kept,
    required Map<Object?, Object?> audit,
    required List<ReverseKeptDifference> out,
    String path = '',
  }) {
    for (final MapEntry(:key, value: audited) in audit.entries) {
      if (_untrackedKeys.contains(key) || _isEmpty(audited)) continue;
      final current = kept[key];
      final field = path.isEmpty ? '$key' : '$path.$key';
      if (audited is Map && current is Map) {
        collect(
          artifactName,
          kept: current,
          audit: audited,
          out: out,
          path: field,
        );
        continue;
      }
      if (audited is List && audited.any((e) => e is Map)) {
        for (final item in audited.whereType<Map<Object?, Object?>>()) {
          final identity = _identity(item)?.toLowerCase();
          if (identity == null || current is! List) continue;
          final match = current
              .whereType<Map<Object?, Object?>>()
              .where((e) => _identity(e)?.toLowerCase() == identity)
              .firstOrNull;
          if (match == null) continue;
          collect(
            artifactName,
            kept: match,
            audit: item,
            out: out,
            path: '$field.${_identity(item)}',
          );
        }
        continue;
      }
      final bool same;
      if (audited is List) {
        final known = <String>{
          if (current is List)
            for (final e in current) _show(e).toLowerCase(),
        };
        same = audited.every((e) => known.contains(_show(e).toLowerCase()));
      } else {
        same = _show(current) == _show(audited);
      }
      if (same) continue;
      out.add(
        ReverseKeptDifference(
          artifactName: artifactName,
          field: field,
          keptValue: _show(current),
          auditValue: _show(audited),
        ),
      );
    }
  }
}
