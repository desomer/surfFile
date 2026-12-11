/// Modèle immuable d'une entrée réutilisable du catalogue d'étapes BDD
/// ([BddStepCatalogEntry]) inspiré de `spec-practice` : une phrase d'étape
/// paramétrée liée une seule fois au code et réutilisée mot pour mot dans
/// tous les scénarios.
library;

import 'package:flutter/foundation.dart';

import 'gherkin_feature_spec.dart';

/// Phrase d'étape BDD paramétrée réutilisable dans les scénarios Gherkin.
@immutable
class BddStepCatalogEntry {
  /// Construit une entrée immuable du catalogue d'étapes BDD.
  BddStepCatalogEntry({
    required this.id,
    this.keyword = GherkinStepKeyword.given,
    required this.pattern,
    List<String> glossaryTermIds = const <String>[],
    List<String> consideredExistingStepIds = const <String>[],
    this.notes = '',
  }) : glossaryTermIds = List<String>.unmodifiable(glossaryTermIds),
       consideredExistingStepIds = List<String>.unmodifiable(
         consideredExistingStepIds,
       );

  static final RegExp _placeholderRegex = RegExp(r'\{([A-Za-z0-9_-]+)\}');
  static final RegExp _quotedValueRegex = RegExp(r'"([^"]+)"');
  static final RegExp _standaloneNumberRegex = RegExp(
    r'(?<![A-Za-z0-9_"{-])\d+(?:[.,]\d+)?(?![A-Za-z0-9_"}])',
  );

  /// Identifiant unique et stable (ex. `step-given-draft-order`).
  final String id;

  /// Mot-clé canonique (`given`, `when` ou `then`).
  final GherkinStepKeyword keyword;

  /// Phrase paramétrée réutilisable (ex. `la commande "{orderId}" a le statut "{status}"`).
  final String pattern;

  /// Identifiants des termes du lexique (`LexiconTerm.id`) employés dans cette étape.
  final List<String> glossaryTermIds;

  /// Identifiants d'étapes existantes envisagées avant de créer cette nouvelle phrase.
  final List<String> consideredExistingStepIds;

  /// Précision sur le geste métier ou l'observable vérifié.
  final String notes;

  /// Noms des paramètres `{param}` extraits dans l'ordre d'apparition.
  List<String> get parameterNames => [
    for (final m in _placeholderRegex.allMatches(pattern)) ?m.group(1),
  ];

  /// Retourne `true` si [stepText] correspond au [pattern] (insensible à la casse).
  bool matchesStepText(String stepText) {
    final trimmed = stepText.trim();
    if (trimmed.isEmpty || pattern.trim().isEmpty) return false;
    final regexBuf = StringBuffer('^');
    var cursor = 0;
    for (final match in _placeholderRegex.allMatches(pattern.trim())) {
      if (match.start > cursor) {
        regexBuf.write(RegExp.escape(pattern.trim().substring(cursor, match.start)));
      }
      final beforeChar = match.start > 0 ? pattern.trim()[match.start - 1] : '';
      final afterChar =
          match.end < pattern.trim().length ? pattern.trim()[match.end] : '';
      if (beforeChar == '"' && afterChar == '"') {
        regexBuf.write(r'[^"]+');
      } else {
        regexBuf.write(r'[^\s]+');
      }
      cursor = match.end;
    }
    if (cursor < pattern.trim().length) {
      regexBuf.write(RegExp.escape(pattern.trim().substring(cursor)));
    }
    regexBuf.write(r'$');
    return RegExp(regexBuf.toString(), caseSensitive: false).hasMatch(trimmed);
  }

  /// Instancie le [pattern] avec les valeurs de [arguments] (conserve `{param}` si absent).
  String instantiate(Map<String, String> arguments) => pattern.replaceAllMapped(
    _placeholderRegex,
    (m) {
      final name = m.group(1);
      if (name != null && arguments.containsKey(name)) {
        return arguments[name]!;
      }
      return m.group(0)!;
    },
  );

  /// Dérive un pattern paramétré canonique depuis une phrase d'étape concrète
  /// (remplace les chaînes entre guillemets par `"{val1}"` et les nombres par `{num1}`).
  static String derivePatternFromStepText(String rawText) {
    var result = rawText.trim();
    if (result.isEmpty) return '';
    var strIdx = 1;
    result = result.replaceAllMapped(_quotedValueRegex, (_) {
      final token = '"{val${strIdx++}}"';
      return token;
    });
    var numIdx = 1;
    result = result.replaceAllMapped(_standaloneNumberRegex, (_) {
      final token = '{num${numIdx++}}';
      return token;
    });
    return result;
  }

  /// Vérifie les invariants de l'entrée de catalogue.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('BddStepCatalogEntry.id ne peut pas être vide.');
    }
    if (pattern.trim().isEmpty) {
      throw const FormatException(
        'BddStepCatalogEntry.pattern ne peut pas être vide.',
      );
    }
  }

  /// Retourne une copie modifiée.
  BddStepCatalogEntry copyWith({
    String? id,
    GherkinStepKeyword? keyword,
    String? pattern,
    List<String>? glossaryTermIds,
    List<String>? consideredExistingStepIds,
    String? notes,
  }) => BddStepCatalogEntry(
    id: id ?? this.id,
    keyword: keyword ?? this.keyword,
    pattern: pattern ?? this.pattern,
    glossaryTermIds: glossaryTermIds ?? this.glossaryTermIds,
    consideredExistingStepIds:
        consideredExistingStepIds ?? this.consideredExistingStepIds,
    notes: notes ?? this.notes,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'keyword': keyword.name,
    'pattern': pattern,
    if (glossaryTermIds.isNotEmpty) 'glossaryTermIds': glossaryTermIds,
    if (consideredExistingStepIds.isNotEmpty)
      'consideredExistingStepIds': consideredExistingStepIds,
    if (notes.trim().isNotEmpty) 'notes': notes.trim(),
  };

  /// Désérialise depuis JSON.
  factory BddStepCatalogEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'BddStepCatalogEntry doit être un objet JSON.',
      );
    }
    final pattern = (raw['pattern'] as String?)?.trim() ?? '';
    final id = (raw['id'] as String?)?.trim() ?? '';
    final rawKw = GherkinStepKeyword.fromJson(raw['keyword']);
    final canonicalKw = switch (rawKw) {
      GherkinStepKeyword.given ||
      GherkinStepKeyword.when ||
      GherkinStepKeyword.then => rawKw,
      GherkinStepKeyword.and || GherkinStepKeyword.but => GherkinStepKeyword.given,
    };
    final entry = BddStepCatalogEntry(
      id: id.isEmpty ? 'step_${pattern.hashCode.abs()}' : id,
      keyword: canonicalKw,
      pattern: pattern.isEmpty ? 'étape réutilisable' : pattern,
      glossaryTermIds: _strList(raw['glossaryTermIds']),
      consideredExistingStepIds: _strList(raw['consideredExistingStepIds']),
      notes: (raw['notes'] as String?)?.trim() ?? '',
    );
    entry.validate();
    return entry;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BddStepCatalogEntry &&
          other.id == id &&
          other.keyword == keyword &&
          other.pattern == pattern &&
          listEquals(other.glossaryTermIds, glossaryTermIds) &&
          listEquals(
            other.consideredExistingStepIds,
            consideredExistingStepIds,
          ) &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(
    id,
    keyword,
    pattern,
    Object.hashAll(glossaryTermIds),
    Object.hashAll(consideredExistingStepIds),
    notes,
  );
}

List<String> _strList(Object? raw) {
  if (raw is! List) return const <String>[];
  return [
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}
