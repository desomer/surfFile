/// Modèles immuables du lexique métier / Ubiquitous Language ([SpecLexicon], [LexiconTerm]).
library;

import 'package:flutter/foundation.dart';

/// Nature d'un terme dans le lexique métier (`spec-practice` : concepts avant actions).
enum LexiconTermKind {
  /// Concept métier (nom, ex. « Facture », « Commande »).
  concept('Concept'),

  /// Action métier (verbe à l'infinitif indiquant ce qui change dans le métier, ex. « Émettre », « Soumettre »).
  action('Action');

  /// Construit une nature de terme métier.
  const LexiconTermKind(this.label);

  /// Libellé court affiché dans l'UI.
  final String label;

  /// Résout la nature depuis JSON avec repli sur [concept].
  static LexiconTermKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'action' || norm == 'verb' || norm == 'verbe') {
        return LexiconTermKind.action;
      }
    }
    return LexiconTermKind.concept;
  }
}

/// Terme métier défini de manière univoque dans le lexique du projet.
@immutable
class LexiconTerm {
  /// Construit un terme de lexique immuable.
  LexiconTerm({
    required this.id,
    required this.term,
    this.kind = LexiconTermKind.concept,
    this.codeTerm = '',
    this.definition = '',
    List<String> synonyms = const <String>[],
    this.domain = '',
    List<String> examples = const <String>[],
  }) : synonyms = List<String>.unmodifiable(synonyms),
       examples = List<String>.unmodifiable(examples);

  /// Identifiant technique stable du terme.
  final String id;

  /// Terme canonique retenu dans le langage omniprésent (ex. `Bon de livraison`).
  final String term;

  /// Nature du terme métier (`concept` ou `action` à l'infinitif pour les gestes BDD).
  final LexiconTermKind kind;

  /// Terme anglais unique utilisé dans le code source (ex. `Invoice`, `Issue`).
  final String codeTerm;

  /// Définition métier claire et sans ambiguïté.
  final String definition;

  /// Synonymes ou variantes de vocabulaire à unifier vers [term].
  final List<String> synonyms;

  /// Domaine ou sous-domaine métier associé (optionnel).
  final String domain;

  /// Exemples concrets d'utilisation.
  final List<String> examples;

  /// Vérifie les invariants du terme.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('LexiconTerm.id ne peut pas être vide.');
    }
    if (term.trim().isEmpty) {
      throw const FormatException('LexiconTerm.term ne peut pas être vide.');
    }
  }

  /// Copie modifiée.
  LexiconTerm copyWith({
    String? id,
    String? term,
    LexiconTermKind? kind,
    String? codeTerm,
    String? definition,
    List<String>? synonyms,
    String? domain,
    List<String>? examples,
  }) => LexiconTerm(
    id: id ?? this.id,
    term: term ?? this.term,
    kind: kind ?? this.kind,
    codeTerm: codeTerm ?? this.codeTerm,
    definition: definition ?? this.definition,
    synonyms: synonyms ?? this.synonyms,
    domain: domain ?? this.domain,
    examples: examples ?? this.examples,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'term': term,
    if (kind != LexiconTermKind.concept) 'kind': kind.name,
    if (codeTerm.trim().isNotEmpty) 'codeTerm': codeTerm.trim(),
    'definition': definition,
    'synonyms': synonyms,
    'domain': domain,
    'examples': examples,
  };

  /// Désérialise depuis JSON.
  factory LexiconTerm.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('LexiconTerm doit être un objet JSON.');
    }
    final term = (raw['term'] as String?)?.trim() ?? '';
    final id = (raw['id'] as String?)?.trim() ?? '';
    final item = LexiconTerm(
      id: id.isEmpty ? 'term_${term.hashCode.abs()}' : id,
      term: term.isEmpty ? 'Terme sans nom' : term,
      kind: LexiconTermKind.fromJson(raw['kind']),
      codeTerm: (raw['codeTerm'] as String?)?.trim() ?? '',
      definition: (raw['definition'] as String?)?.trim() ?? '',
      synonyms: _stringList(raw['synonyms']),
      domain: (raw['domain'] as String?)?.trim() ?? '',
      examples: _stringList(raw['examples']),
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LexiconTerm &&
          other.id == id &&
          other.term == term &&
          other.kind == kind &&
          other.codeTerm == codeTerm &&
          other.definition == definition &&
          listEquals(other.synonyms, synonyms) &&
          other.domain == domain &&
          listEquals(other.examples, examples);

  @override
  int get hashCode => Object.hash(
    id,
    term,
    kind,
    codeTerm,
    definition,
    Object.hashAll(synonyms),
    domain,
    Object.hashAll(examples),
  );
}

/// Lexique métier complet (étape 2 du wizard et référentiel transverse partagé du projet).
@immutable
class SpecLexicon {
  /// Construit un lexique métier immuable.
  SpecLexicon({
    List<LexiconTerm> terms = const <LexiconTerm>[],
    List<String> ambiguousTerms = const <String>[],
    List<String> conventions = const <String>[],
  }) : terms = List<LexiconTerm>.unmodifiable(terms),
       ambiguousTerms = List<String>.unmodifiable(ambiguousTerms),
       conventions = List<String>.unmodifiable(conventions);

  /// Lexique vide initial.
  static final SpecLexicon empty = SpecLexicon();

  /// Termes canoniques définis avec l'utilisateur.
  final List<LexiconTerm> terms;

  /// Termes ambigus ou polysémiques identifiés et à surveiller.
  final List<String> ambiguousTerms;

  /// Conventions de vocabulaire, unités ou sigles du projet.
  final List<String> conventions;

  /// Vrai si au moins un élément est renseigné.
  bool get hasContent =>
      terms.isNotEmpty || ambiguousTerms.isNotEmpty || conventions.isNotEmpty;

  /// Valide l'unicité des identifiants de termes.
  void validate() {
    final ids = <String>{};
    for (final term in terms) {
      term.validate();
      if (!ids.add(term.id)) {
        throw FormatException('Identifiant de terme dupliqué : ${term.id}');
      }
    }
  }

  /// Copie modifiée.
  SpecLexicon copyWith({
    List<LexiconTerm>? terms,
    List<String>? ambiguousTerms,
    List<String>? conventions,
  }) => SpecLexicon(
    terms: terms ?? this.terms,
    ambiguousTerms: ambiguousTerms ?? this.ambiguousTerms,
    conventions: conventions ?? this.conventions,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'terms': [for (final t in terms) t.toJson()],
    'ambiguousTerms': ambiguousTerms,
    'conventions': conventions,
  };

  /// Désérialise depuis JSON.
  factory SpecLexicon.fromJson(Object? raw) {
    if (raw == null) return SpecLexicon.empty;
    if (raw is! Map) {
      throw const FormatException('SpecLexicon doit être un objet JSON.');
    }
    final lexicon = SpecLexicon(
      terms: [
        if (raw['terms'] is List)
          for (final item in raw['terms'] as List) LexiconTerm.fromJson(item),
      ],
      ambiguousTerms: _stringList(raw['ambiguousTerms']),
      conventions: _stringList(raw['conventions']),
    );
    lexicon.validate();
    return lexicon;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecLexicon &&
          listEquals(other.terms, terms) &&
          listEquals(other.ambiguousTerms, ambiguousTerms) &&
          listEquals(other.conventions, conventions);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(terms),
    Object.hashAll(ambiguousTerms),
    Object.hashAll(conventions),
  );
}

/// Nature d'une modification appliquée par l'IA sur une entrée du lexique
/// au cours d'un tour d'étape.
enum LexiconAiChangeKind {
  /// Terme ajouté par l'IA dans ce tour d'étape.
  added,

  /// Terme existant modifié par l'IA dans ce tour d'étape.
  modified,
}

/// Instantané immuable des éléments du [SpecLexicon] ajoutés ou modifiés par
/// l'IA au cours du dernier tour d'étape.
@immutable
class LexiconAiTurnChanges {
  /// Construit un ensemble immuable de changements IA du tour courant.
  LexiconAiTurnChanges({
    Map<String, LexiconAiChangeKind> termChanges =
        const <String, LexiconAiChangeKind>{},
    Set<String> addedConventions = const <String>{},
    Set<String> addedAmbiguousTerms = const <String>{},
  }) : termChanges = Map<String, LexiconAiChangeKind>.unmodifiable(termChanges),
       addedConventions = Set<String>.unmodifiable(addedConventions),
       addedAmbiguousTerms = Set<String>.unmodifiable(addedAmbiguousTerms);

  /// Aucun changement IA sur le tour courant.
  static final LexiconAiTurnChanges empty = LexiconAiTurnChanges();

  /// Changements par identifiant de [LexiconTerm] (`added` ou `modified`).
  final Map<String, LexiconAiChangeKind> termChanges;

  /// Conventions nouvellement ajoutées ou modifiées sur ce tour.
  final Set<String> addedConventions;

  /// Points d'ambiguïté nouvellement ajoutés ou modifiés sur ce tour.
  final Set<String> addedAmbiguousTerms;

  /// Vrai si au moins un terme, une convention ou une ambiguïté a changé.
  bool get hasChanges =>
      termChanges.isNotEmpty ||
      addedConventions.isNotEmpty ||
      addedAmbiguousTerms.isNotEmpty;

  /// Retourne la nature du changement IA pour [termId], ou `null` si inchangé.
  LexiconAiChangeKind? changeForTerm(String termId) => termChanges[termId];

  /// Nombre de termes ajoutés par l'IA sur ce tour.
  int get addedTermsCount =>
      termChanges.values.where((k) => k == LexiconAiChangeKind.added).length;

  /// Nombre de termes modifiés par l'IA sur ce tour.
  int get modifiedTermsCount =>
      termChanges.values.where((k) => k == LexiconAiChangeKind.modified).length;

  /// Nombre total de termes ajoutés ou modifiés sur ce tour.
  int get touchedTermsCount => termChanges.length;

  /// Calcule les ajouts et modifications entre [before] et [after].
  factory LexiconAiTurnChanges.diff({
    required SpecLexicon before,
    required SpecLexicon after,
  }) {
    final beforeById = <String, LexiconTerm>{
      for (final t in before.terms) t.id: t,
    };
    final termChanges = <String, LexiconAiChangeKind>{};
    for (final term in after.terms) {
      final previous = beforeById[term.id];
      if (previous == null) {
        termChanges[term.id] = LexiconAiChangeKind.added;
      } else if (previous != term) {
        termChanges[term.id] = LexiconAiChangeKind.modified;
      }
    }

    final beforeConventions = before.conventions.toSet();
    final addedConventions = <String>{
      for (final item in after.conventions)
        if (!beforeConventions.contains(item)) item,
    };

    final beforeAmbiguous = before.ambiguousTerms.toSet();
    final addedAmbiguousTerms = <String>{
      for (final item in after.ambiguousTerms)
        if (!beforeAmbiguous.contains(item)) item,
    };

    if (termChanges.isEmpty &&
        addedConventions.isEmpty &&
        addedAmbiguousTerms.isEmpty) {
      return LexiconAiTurnChanges.empty;
    }

    return LexiconAiTurnChanges(
      termChanges: termChanges,
      addedConventions: addedConventions,
      addedAmbiguousTerms: addedAmbiguousTerms,
    );
  }

  /// Ne conserve que les changements encore présents dans [current].
  LexiconAiTurnChanges intersectWith(SpecLexicon current) {
    if (!hasChanges) return LexiconAiTurnChanges.empty;
    final currentIds = <String>{for (final t in current.terms) t.id};
    final nextTermChanges = <String, LexiconAiChangeKind>{
      for (final entry in termChanges.entries)
        if (currentIds.contains(entry.key)) entry.key: entry.value,
    };
    final currentConventions = current.conventions.toSet();
    final nextConventions = <String>{
      for (final c in addedConventions)
        if (currentConventions.contains(c)) c,
    };
    final currentAmbiguous = current.ambiguousTerms.toSet();
    final nextAmbiguous = <String>{
      for (final a in addedAmbiguousTerms)
        if (currentAmbiguous.contains(a)) a,
    };
    if (nextTermChanges.isEmpty &&
        nextConventions.isEmpty &&
        nextAmbiguous.isEmpty) {
      return LexiconAiTurnChanges.empty;
    }
    return LexiconAiTurnChanges(
      termChanges: nextTermChanges,
      addedConventions: nextConventions,
      addedAmbiguousTerms: nextAmbiguous,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LexiconAiTurnChanges &&
          mapEquals(other.termChanges, termChanges) &&
          setEquals(other.addedConventions, addedConventions) &&
          setEquals(other.addedAmbiguousTerms, addedAmbiguousTerms);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      termChanges.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(addedConventions),
    Object.hashAllUnordered(addedAmbiguousTerms),
  );
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return [
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}
