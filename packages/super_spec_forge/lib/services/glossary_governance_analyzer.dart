/// Moteur d'analyse morphologique et scanner anti-synonymes toxiques de la
/// Gouvernance Glossaire ([GlossaryGovernanceAnalyzer], [GlossaryViolation],
/// [GlossaryGovernanceReport]).
///
/// Analyse les identifiants de contrats de service, objets métiers, attributs,
/// relations et Value Objects en décomposant `camelCase`, `PascalCase`,
/// `snake_case` et `kebab-case`, et en détectant préfixes, suffixes, pluriels,
/// conjugaisons et radicaux FR/EN.
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/domain_catalog.dart';
import '../models/glossary_governance.dart';
import '../models/spec_forge_project.dart';
import '../models/value_object_spec.dart';

/// Nature morphologique de la correspondance ayant déclenché une violation.
enum GlossaryMatchKind {
  /// Identifiant entier égal au synonyme toxique.
  exact('Exact'),

  /// Segment(s) identifié(s) dans un nom composé (`totalPrice`, `client_id`).
  compoundToken('Segment composé'),

  /// Variante portant un préfixe ou suffixe technique/linguistique (`reprice`, `nbclient`, `prixht`).
  prefixOrSuffix('Préfixe / suffixe'),

  /// Variante au pluriel (`prices`, `clients`, `journaux`).
  plural('Pluriel'),

  /// Forme conjuguée ou dérivée FR/EN (`priced`, `pricing`, `tarifé`, `tarification`, `acheteur`).
  conjugationOrDerivation('Conjugaison / dérivation'),

  /// Correspondance via un radical explicite (`toxicStems`).
  stem('Radical'),

  /// Règle issue du Dictionnaire technique & Modèle (`*At/*Date`, `is*/has*/can*`, `*Id/*Number`, contre-exemples).
  technicalDictionaryRule('Dictionnaire technique');

  /// Construit une nature de correspondance.
  const GlossaryMatchKind(this.label);

  /// Libellé court affiché dans les badges de violation.
  final String label;
}

/// Nature précise de l'élément modélisé portant la violation (utilisé pour la remédiation).
enum GlossaryTargetKind {
  /// Nom métier d'un [BusinessObjectSpec] dans Spec.
  specBusinessObjectName('Objet métier (nom)'),

  /// Nom technique d'un [BusinessObjectSpec] dans Spec.
  specBusinessObjectTechnicalName('Objet métier (technique)'),

  /// Nom d'un [BusinessAttribute] (ou sous-attribut imbriqué) dans Spec.
  specAttributeName('Attribut Spec'),

  /// Nom d'une [BusinessRelation] dans Spec.
  specRelationName('Relation Spec'),

  /// Nom DSL d'une entrée de contrat/modèle dans Design (`DomainContracts`).
  designContractEntryName('Modèle / Contrat DSL'),

  /// Titre d'une entrée de contrat dans Design (`ContractDetails.title`).
  designContractEntryTitle('Titre de contrat'),

  /// Nom d'un attribut (ou sous-attribut) d'un modèle Design.
  designContractAttributeName('Champ de contrat Design'),

  /// Nom d'une relation d'un modèle Design.
  designContractRelationName('Relation de contrat Design'),

  /// Nom technique d'un [ValueObjectSpec] (Shared Kernel ou domaine).
  designValueObjectTechnicalName('Value Object (technique)'),

  /// Libellé métier d'un [ValueObjectSpec].
  designValueObjectName('Value Object (libellé)'),

  /// Champ interne d'un [ValueObjectSpec] composite.
  designValueObjectFieldName('Champ de Value Object');

  /// Construit une nature de cible.
  const GlossaryTargetKind(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Violation détectée par le moteur anti-synonymes toxiques.
@immutable
class GlossaryViolation {
  /// Construit une violation immuable.
  const GlossaryViolation({
    required this.id,
    required this.scope,
    required this.targetKind,
    required this.ruleId,
    required this.canonicalTerm,
    required this.matchedSynonym,
    required this.matchedSegment,
    required this.matchKind,
    required this.identifier,
    required this.suggestedReplacement,
    required this.explanation,
    required this.isBlocking,
    required this.locationLabel,
    this.isExempted = false,
    this.isDismissed = false,
    this.exemptionId,
    this.exemptionJustification,
    this.projectId,
    this.projectName,
    this.featureId,
    this.domainId,
    this.domainName,
    this.boundedContextId,
    this.boundedContextName,
    this.objectId,
    this.attributePath = const <String>[],
    this.relationId,
    this.contractEntryId,
    this.valueObjectId,
    this.isSharedValueObject = false,
  });

  /// Identifiant unique déterministe de cette occurrence.
  final String id;

  /// Périmètre de modélisation concerné.
  final GlossaryModelingScope scope;

  /// Nature exacte du champ/symbole ciblé.
  final GlossaryTargetKind targetKind;

  /// Identifiant de la [GlossaryToxicSynonymRule] déclenchée.
  final String ruleId;

  /// Terme canonique attendu.
  final String canonicalTerm;

  /// Synonyme toxique (ou radical) configuré qui a déclenché la règle.
  final String matchedSynonym;

  /// Segment effectif dans [identifier] qui a correspondu (ex. `Prices` dans `totalPrices`).
  final String matchedSegment;

  /// Nature morphologique de la détection.
  final GlossaryMatchKind matchKind;

  /// Identifiant complet incriminé (ex. `totalPrices`, `unit_price_ht`).
  final String identifier;

  /// Proposition de renommage préservant casse, préfixes et suffixes (ex. `totalAmounts`, `unit_amount_ht`).
  final String suggestedReplacement;

  /// Explication lisible de la détection morphologique.
  final String explanation;

  /// Vrai si cette violation est bloquante selon la politique et la sévérité de la règle.
  final bool isBlocking;

  /// Localisation lisible (ex. `Projet Budget › FEAT-01 › Devis.unitPrice`).
  final String locationLabel;

  /// Vrai si une exception Domaine / Bounded Context couvre cette occurrence.
  final bool isExempted;

  /// Vrai si l'utilisateur a explicitement retiré (ignoré) cette violation.
  final bool isDismissed;

  /// Identifiant de l'exception appliquée, le cas échéant.
  final String? exemptionId;

  /// Justification de l'exception appliquée, le cas échéant.
  final String? exemptionJustification;

  /// Métadonnées de ciblage pour la remédiation en 1 clic.
  final String? projectId;
  final String? projectName;
  final String? featureId;
  final String? domainId;
  final String? domainName;
  final String? boundedContextId;
  final String? boundedContextName;
  final String? objectId;
  final List<String> attributePath;
  final String? relationId;
  final String? contractEntryId;
  final String? valueObjectId;
  final bool isSharedValueObject;

  /// Vrai si une remédiation automatique sûre est disponible (suggestion différente de l'original).
  bool get canAutoRemediate =>
      !isExempted &&
      !isDismissed &&
      suggestedReplacement.trim().isNotEmpty &&
      suggestedReplacement.trim() != identifier.trim();
}

/// Rapport global d'analyse anti-synonymes toxiques sur le workspace.
@immutable
class GlossaryGovernanceReport {
  /// Construit un rapport d'audit immuable.
  GlossaryGovernanceReport({
    List<GlossaryViolation> violations = const <GlossaryViolation>[],
    List<GlossaryViolation> exemptedViolations = const <GlossaryViolation>[],
    List<GlossaryViolation> dismissedViolations = const <GlossaryViolation>[],
    this.totalScannedIdentifiers = 0,
    Map<GlossaryModelingScope, int> scannedByScope =
        const <GlossaryModelingScope, int>{},
    Map<GlossaryModelingScope, int> violationsByScope =
        const <GlossaryModelingScope, int>{},
    Map<String, int> violationsByRuleId = const <String, int>{},
  }) : violations = List<GlossaryViolation>.unmodifiable(violations),
       exemptedViolations = List<GlossaryViolation>.unmodifiable(
         exemptedViolations,
       ),
       dismissedViolations = List<GlossaryViolation>.unmodifiable(
         dismissedViolations,
       ),
       scannedByScope = Map<GlossaryModelingScope, int>.unmodifiable(
         scannedByScope,
       ),
       violationsByScope = Map<GlossaryModelingScope, int>.unmodifiable(
         violationsByScope,
       ),
       violationsByRuleId = Map<String, int>.unmodifiable(violationsByRuleId);

  /// Rapport vide.
  static final GlossaryGovernanceReport empty = GlossaryGovernanceReport();

  /// Violations actives (non exemptées et non retirées).
  final List<GlossaryViolation> violations;

  /// Violations couvertes par une exception Domaine / Bounded Context.
  final List<GlossaryViolation> exemptedViolations;

  /// Violations explicitement retirées (ignorées) par l'utilisateur.
  final List<GlossaryViolation> dismissedViolations;

  /// Nombre total d'identifiants inspectés dans le workspace.
  final int totalScannedIdentifiers;

  /// Nombre d'identifiants inspectés par périmètre.
  final Map<GlossaryModelingScope, int> scannedByScope;

  /// Nombre de violations actives par périmètre.
  final Map<GlossaryModelingScope, int> violationsByScope;

  /// Nombre de violations actives par identifiant de règle.
  final Map<String, int> violationsByRuleId;

  /// Nombre de violations bloquantes.
  int get blockingCount => violations.where((v) => v.isBlocking).length;

  /// Nombre de violations en avertissement.
  int get warningCount => violations.where((v) => !v.isBlocking).length;

  /// Score de conformité terminologique sur 100.
  int get complianceScore {
    if (totalScannedIdentifiers <= 0) return 100;
    if (violations.isEmpty) return 100;
    final ratio =
        (totalScannedIdentifiers - violations.length).clamp(
          0,
          totalScannedIdentifiers,
        ) /
        totalScannedIdentifiers;
    return (ratio * 100).round().clamp(0, 100);
  }
}

/// Résultat d'une vérification ponctuelle (garde-fou temps réel dans un éditeur).
@immutable
class GlossaryIdentifierCheckResult {
  /// Construit un résultat de vérification.
  GlossaryIdentifierCheckResult({
    required this.identifier,
    List<GlossaryViolation> violations = const <GlossaryViolation>[],
    List<GlossaryViolation> exemptedViolations = const <GlossaryViolation>[],
    List<GlossaryViolation> dismissedViolations = const <GlossaryViolation>[],
  }) : violations = List<GlossaryViolation>.unmodifiable(violations),
       exemptedViolations = List<GlossaryViolation>.unmodifiable(
         exemptedViolations,
       ),
       dismissedViolations = List<GlossaryViolation>.unmodifiable(
         dismissedViolations,
       );

  /// Identifiant contrôlé.
  final String identifier;

  /// Violations actives détectées sur [identifier].
  final List<GlossaryViolation> violations;

  /// Violations couvertes par une exception de contexte.
  final List<GlossaryViolation> exemptedViolations;

  /// Violations explicitement retirées/ignorées.
  final List<GlossaryViolation> dismissedViolations;

  /// Vrai si au moins une violation active existe.
  bool get hasViolations => violations.isNotEmpty;

  /// Vrai si au moins une violation bloquante empêche la sauvegarde.
  bool get hasBlockingViolation => violations.any((v) => v.isBlocking);

  /// Première suggestion de remplacement disponible (ou `null`).
  String? get primarySuggestion {
    for (final v in violations) {
      if (v.canAutoRemediate) return v.suggestedReplacement;
    }
    return null;
  }
}

/// Segment lexical issu de la décomposition d'un identifiant technique ou métier.
@immutable
class IdentifierToken {
  /// Construit un token avec ses bornes dans la chaîne originale.
  const IdentifierToken({
    required this.raw,
    required this.normalized,
    required this.start,
    required this.end,
  });

  /// Texte exact dans l'identifiant d'origine (ex. `Prices`).
  final String raw;

  /// Forme normalisée ASCII minuscule (ex. `prices`).
  final String normalized;

  /// Indice de début dans l'identifiant d'origine.
  final int start;

  /// Indice de fin exclusif dans l'identifiant d'origine.
  final int end;
}

/// Moteur statique d'analyse morphologique et de gouvernance anti-synonymes toxiques.
abstract final class GlossaryGovernanceAnalyzer {
  /// Préfixes techniques et morphologiques reconnus par défaut.
  static const List<String> defaultPrefixes = <String>[
    // Techniques / contrats / getters
    'is',
    'has',
    'can',
    'should',
    'nb',
    'nbr',
    'num',
    'id',
    'fk',
    'pk',
    'ref',
    'code',
    'date',
    'ts',
    'min',
    'max',
    'avg',
    'sum',
    'total',
    'sub',
    'raw',
    'old',
    'new',
    'prev',
    'next',
    'cur',
    'current',
    'init',
    'initial',
    'final',
    'last',
    'first',
    'default',
    'get',
    'set',
    'add',
    'del',
    'put',
    'req',
    'res',
    'dto',
    'vo',
    'ext',
    'int',
    'src',
    'dst',
    'tgt',
    // Morphologiques FR / EN
    'non',
    'pre',
    'post',
    'auto',
    'multi',
    'anti',
    'super',
    'micro',
    'macro',
    'hyper',
    'sous',
    'sur',
    'over',
    'under',
    'mis',
    'des',
    'de',
    're',
    'un',
    'co',
  ];

  /// Suffixes techniques reconnus par défaut lorsqu'ils sont collés sans séparateur.
  static const List<String> defaultSuffixes = <String>[
    'ids',
    'id',
    'codes',
    'code',
    'date',
    'at',
    'ts',
    'count',
    'nb',
    'list',
    'items',
    'map',
    'set',
    'dto',
    'model',
    'vo',
    'entity',
    'refs',
    'ref',
    'flag',
    'status',
    'state',
    'type',
    'kind',
    'name',
    'label',
    'title',
    'val',
    'value',
    'rate',
    'ratio',
    'pct',
    'ht',
    'ttc',
    'eur',
    'usd',
    'key',
    'keys',
    'url',
    'uri',
    'path',
    'info',
    'data',
    'meta',
    'spec',
    'event',
    'cmd',
    'req',
    'res',
    'msg',
  ];

  /// Terminaisons verbales et dérivationnelles FR/EN triées de la plus longue à la plus courte.
  static const List<String> _inflectionSuffixes = <String>[
    // FR dérivations & conjugaisons longues
    'ifications',
    'ification',
    'isations',
    'isation',
    'ications',
    'ication',
    'ements',
    'ement',
    'ations',
    'ation',
    'itions',
    'ition',
    'ifiantes',
    'ifiants',
    'ifiante',
    'ifiant',
    'ifiees',
    'ifier',
    'ifiee',
    'ifies',
    'ifie',
    'euses',
    'euse',
    'rices',
    'rice',
    'ables',
    'ibles',
    'aires',
    'aient',
    'eront',
    'erait',
    'isant',
    'isees',
    'antes',
    'elles',
    'ments',
    'ages',
    'eurs',
    'ants',
    'ante',
    'able',
    'ible',
    'aire',
    'iser',
    'isee',
    'ises',
    'erai',
    'ment',
    'elle',
    'ives',
    'eaux',
    'eux',
    'aux',
    'eur',
    'ant',
    'ais',
    'ait',
    'ons',
    'ent',
    'era',
    'ise',
    'age',
    'els',
    'ifs',
    'ive',
    'ees',
    'ies',
    'ues',
    // EN conjugaisons & dérivations
    'izing',
    'ising',
    'ized',
    'ised',
    'izes',
    'ises',
    'izer',
    'iser',
    'ness',
    'less',
    'ing',
    'ers',
    'ors',
    'ful',
    'ity',
    'ive',
    'ed',
    'er',
    'ir',
    're',
    'ez',
    'ee',
    'es',
    'ly',
    'al',
    'if',
    'el',
    'ie',
    'ue',
    'is',
    'us',
    'e',
    's',
    'x',
  ];

  /// Normalise une chaîne en retirant les diacritiques et (si demandé) en minuscules.
  static String normalizeText(String input, {bool ignoreAccentsAndCase = true}) {
    var result = input.trim();
    if (!ignoreAccentsAndCase) return result;
    result = result.toLowerCase();
    const replacements = <String, String>{
      'à': 'a',
      'á': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'å': 'a',
      'æ': 'ae',
      'ç': 'c',
      'è': 'e',
      'é': 'e',
      'ê': 'e',
      'ë': 'e',
      'ì': 'i',
      'í': 'i',
      'î': 'i',
      'ï': 'i',
      'ñ': 'n',
      'ò': 'o',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ø': 'o',
      'œ': 'oe',
      'ù': 'u',
      'ú': 'u',
      'û': 'u',
      'ü': 'u',
      'ý': 'y',
      'ÿ': 'y',
      '’': '\'',
    };
    final buf = StringBuffer();
    for (var i = 0; i < result.length; i++) {
      final ch = result[i];
      buf.write(replacements[ch] ?? ch);
    }
    return buf.toString();
  }

  /// Décompose un identifiant (`totalUnitPrice`, `client_id`, `prix-unitaire`, `Facture Client`)
  /// en [IdentifierToken] avec leurs bornes exactes dans [input].
  static List<IdentifierToken> tokenizeIdentifier(
    String input, {
    bool splitIdentifiers = true,
    bool ignoreAccentsAndCase = true,
  }) {
    if (input.trim().isEmpty) return const <IdentifierToken>[];
    if (!splitIdentifiers) {
      final trimmed = input.trim();
      final start = input.indexOf(trimmed);
      return <IdentifierToken>[
        IdentifierToken(
          raw: trimmed,
          normalized: normalizeText(
            trimmed,
            ignoreAccentsAndCase: ignoreAccentsAndCase,
          ),
          start: start,
          end: start + trimmed.length,
        ),
      ];
    }

    final tokens = <IdentifierToken>[];
    var i = 0;
    while (i < input.length) {
      if (!_isWordChar(input.codeUnitAt(i))) {
        i++;
        continue;
      }
      final wordStart = i;
      while (i < input.length && _isWordChar(input.codeUnitAt(i))) {
        i++;
      }
      final word = input.substring(wordStart, i);
      _splitCamelWord(
        word,
        wordStart,
        tokens,
        ignoreAccentsAndCase: ignoreAccentsAndCase,
      );
    }
    return tokens;
  }

  static void _splitCamelWord(
    String word,
    int baseOffset,
    List<IdentifierToken> out, {
    required bool ignoreAccentsAndCase,
  }) {
    if (word.isEmpty) return;
    var start = 0;
    for (var idx = 1; idx < word.length; idx++) {
      final prev = word[idx - 1];
      final curr = word[idx];
      final next = idx + 1 < word.length ? word[idx + 1] : '';

      final prevLower = _isLower(prev);
      final prevUpper = _isUpper(prev);
      final prevDigit = _isDigit(prev);
      final currUpper = _isUpper(curr);
      final currDigit = _isDigit(curr);
      final nextLower = next.isNotEmpty && _isLower(next);

      final isBoundary =
          (prevLower && currUpper) ||
          (prevUpper && currUpper && nextLower) ||
          (prevDigit != currDigit);

      if (isBoundary) {
        final piece = word.substring(start, idx);
        out.add(
          IdentifierToken(
            raw: piece,
            normalized: normalizeText(
              piece,
              ignoreAccentsAndCase: ignoreAccentsAndCase,
            ),
            start: baseOffset + start,
            end: baseOffset + idx,
          ),
        );
        start = idx;
      }
    }
    final tail = word.substring(start);
    if (tail.isNotEmpty) {
      out.add(
        IdentifierToken(
          raw: tail,
          normalized: normalizeText(
            tail,
            ignoreAccentsAndCase: ignoreAccentsAndCase,
          ),
          start: baseOffset + start,
          end: baseOffset + word.length,
        ),
      );
    }
  }

  static bool _isWordChar(int codeUnit) {
    // ASCII alphanum ou lettres latines étendues accentuées
    return (codeUnit >= 48 && codeUnit <= 57) ||
        (codeUnit >= 65 && codeUnit <= 90) ||
        (codeUnit >= 97 && codeUnit <= 122) ||
        (codeUnit >= 192 && codeUnit <= 255 && codeUnit != 215 && codeUnit != 247) ||
        codeUnit == 338 ||
        codeUnit == 339 ||
        codeUnit == 376;
  }

  static bool _isUpper(String ch) => ch != ch.toLowerCase() && ch == ch.toUpperCase();
  static bool _isLower(String ch) => ch != ch.toUpperCase() && ch == ch.toLowerCase();
  static bool _isDigit(String ch) =>
      ch.isNotEmpty && ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;

  /// Extrait dynamiquement les préfixes (`foo*`) et suffixes (`*bar`) déclarés
  /// dans les règles actives de « Dictionnaire technique & Modèle » ([prefs]).
  static ({List<String> prefixes, List<String> suffixes})
  extractDictionaryAffixes(BusinessObjectModelPreferences prefs) {
    final prefixes = <String>{};
    final suffixes = <String>{};

    if (prefs.booleanPrefixPolicy == BooleanPrefixPolicy.strictIsHasCan) {
      prefixes.addAll(const <String>['is', 'has', 'can', 'est', 'peut']);
    }
    if (prefs.dateTimeSuffixPolicy == DateTimeSuffixPolicy.strictAtAndDate) {
      suffixes.addAll(const <String>['at', 'date']);
    }
    if (prefs.foreignKeyStyle == ForeignKeyNamingStyle.prefixId) {
      prefixes.add('id');
    } else if (prefs.foreignKeyStyle == ForeignKeyNamingStyle.suffixId) {
      suffixes.add('id');
    }

    for (final rule in prefs.technicalRules) {
      if (!rule.enabled) continue;
      final parts = rule.suffixOrPattern.split(RegExp(r'[/,;\s]+'));
      for (final rawPart in parts) {
        final token = rawPart.trim();
        if (token.isEmpty) continue;
        if (token.startsWith('*') && !token.endsWith('*')) {
          final clean = normalizeText(token.substring(1));
          if (clean.length >= 2 && RegExp(r'^[a-z0-9]+$').hasMatch(clean)) {
            suffixes.add(clean);
          }
        } else if (token.endsWith('*') && !token.startsWith('*')) {
          final clean = normalizeText(token.substring(0, token.length - 1));
          if (clean.length >= 2 && RegExp(r'^[a-z0-9]+$').hasMatch(clean)) {
            prefixes.add(clean);
          }
        }
      }
    }

    final sortedPrefixes = prefixes.toList()..sort();
    final sortedSuffixes = suffixes.toList()..sort();
    return (
      prefixes: List<String>.unmodifiable(sortedPrefixes),
      suffixes: List<String>.unmodifiable(sortedSuffixes),
    );
  }

  /// Indique si [kind] désigne un libellé/titre métier humain (`contentLanguage`,
  /// ex. « Exercice fiscal », « Centre de coûts ») et non un identifiant technique
  /// de code/contrat (`attributeLanguage`, ex. `FiscalYear`, `CostCenter`).
  static bool isBusinessLabelTarget(GlossaryTargetKind kind) => switch (kind) {
    GlossaryTargetKind.specBusinessObjectName ||
    GlossaryTargetKind.designContractEntryTitle ||
    GlossaryTargetKind.designValueObjectName => true,
    _ => false,
  };

  /// Indique si le Dictionnaire technique sépare la langue du code
  /// (`attributeLanguage`, ex. `en`) de celle des libellés métier (`contentLanguage`, ex. `fr`).
  static bool hasDistinctCodeAndLabelLanguages(
    BusinessObjectModelPreferences? prefs,
  ) {
    if (prefs == null) return false;
    final codeLang = prefs.attributeLanguage.trim().toLowerCase();
    final labelLang = prefs.contentLanguage.trim().toLowerCase();
    return codeLang.isNotEmpty &&
        labelLang.isNotEmpty &&
        codeLang != labelLang;
  }

  /// Construit un identifiant déterministe et stable entre redémarrages pour une violation.
  static String stableViolationId({
    required GlossaryModelingScope scope,
    required GlossaryTargetKind targetKind,
    required String ruleId,
    required String identifier,
    required String locationLabel,
  }) =>
      '${scope.name}|${targetKind.name}|${ruleId.trim()}|${identifier.trim()}|${locationLabel.trim()}';

  /// Contrôle un identifiant unique contre [catalog] (et optionnellement les
  /// règles de « Dictionnaire technique & Modèle » via [modelPreferences]).
  static GlossaryIdentifierCheckResult checkIdentifier({
    required GlossaryGovernanceCatalog catalog,
    required String identifier,
    required GlossaryModelingScope scope,
    required GlossaryTargetKind targetKind,
    BusinessObjectModelPreferences? modelPreferences,
    BusinessAttributeType? attributeType,
    String locationLabel = '',
    String? domainId,
    String? domainName,
    String? boundedContextId,
    String? boundedContextName,
    String? projectId,
    String? projectName,
    String? featureId,
    String? objectId,
    List<String> attributePath = const <String>[],
    String? relationId,
    String? contractEntryId,
    String? valueObjectId,
    bool isSharedValueObject = false,
    bool ignoreScopePolicy = false,
  }) {
    final trimmed = identifier.trim();
    final useDictionary =
        catalog.policy.syncWithModelDictionary && modelPreferences != null;
    if (trimmed.isEmpty || (catalog.rules.isEmpty && !useDictionary)) {
      return GlossaryIdentifierCheckResult(identifier: trimmed);
    }
    if (!ignoreScopePolicy && !catalog.policy.coversScope(scope)) {
      return GlossaryIdentifierCheckResult(identifier: trimmed);
    }
    // Ne jamais appliquer les règles de vocabulaire technique (`attributeLanguage`,
    // ex. `en` → `amount`) sur un libellé/titre métier humain (`contentLanguage`,
    // ex. `fr` → « Centre de coûts », « Exercice fiscal ») : ces libellés relèvent
    // du Glossaire métier d'entreprise.
    if (isBusinessLabelTarget(targetKind) &&
        hasDistinctCodeAndLabelLanguages(modelPreferences)) {
      return GlossaryIdentifierCheckResult(identifier: trimmed);
    }

    final morph = catalog.policy.morphology;
    final dictAffixes = useDictionary
        ? extractDictionaryAffixes(modelPreferences)
        : (prefixes: const <String>[], suffixes: const <String>[]);
    final tokens = tokenizeIdentifier(
      trimmed,
      splitIdentifiers: morph.splitIdentifiers,
      ignoreAccentsAndCase: morph.ignoreAccentsAndCase,
    );
    final normalizedWhole = normalizeText(
      trimmed,
      ignoreAccentsAndCase: morph.ignoreAccentsAndCase,
    );

    final activeViolations = <GlossaryViolation>[];
    final exemptedViolations = <GlossaryViolation>[];
    final dismissedViolations = <GlossaryViolation>[];
    final effectiveLocation = locationLabel.isEmpty ? trimmed : locationLabel;

    for (final rule in catalog.rules) {
      if (!rule.enabled) continue;
      if (rule.toxicSynonyms.isEmpty && rule.toxicStems.isEmpty) continue;

      // 1. Composés explicitement autorisés sur cette règle.
      if (_matchesAllowedCompound(
        normalizedWhole,
        tokens,
        rule.allowedCompounds,
        ignoreAccentsAndCase: morph.ignoreAccentsAndCase,
      )) {
        continue;
      }

      // 2. Exécute la détection selon la stratégie de la règle.
      final hit = _matchRule(
        original: trimmed,
        normalizedWhole: normalizedWhole,
        tokens: tokens,
        rule: rule,
        morphology: morph,
        extraPrefixes: dictAffixes.prefixes,
        extraSuffixes: dictAffixes.suffixes,
      );
      if (hit == null) continue;

      // 3. Vérifie les exceptions par Domaine / Bounded Context.
      final exemption = _findMatchingException(
        catalog.exceptions,
        ruleId: rule.id,
        identifier: trimmed,
        matchedSynonym: hit.matchedSynonym,
        matchedSegment: hit.matchedSegment,
        domainId: domainId,
        domainName: domainName,
        boundedContextId: boundedContextId,
        boundedContextName: boundedContextName,
        ignoreAccentsAndCase: morph.ignoreAccentsAndCase,
      );

      final formattedSuggestion = _formatSuggestionForModelPreferences(
        suggestion: hit.suggestedReplacement,
        original: trimmed,
        targetKind: targetKind,
        modelPreferences: useDictionary ? modelPreferences : null,
      );

      final violationId = stableViolationId(
        scope: scope,
        targetKind: targetKind,
        ruleId: rule.id,
        identifier: trimmed,
        locationLabel: effectiveLocation,
      );
      final isDismissed =
          exemption == null && catalog.isViolationDismissed(violationId);
      final isBlocking =
          exemption == null &&
          !isDismissed &&
          rule.severity.isBlockingFor(catalog.policy.enforcementMode);
      final violation = GlossaryViolation(
        id: violationId,
        scope: scope,
        targetKind: targetKind,
        ruleId: rule.id,
        canonicalTerm: rule.canonicalTerm,
        matchedSynonym: hit.matchedSynonym,
        matchedSegment: hit.matchedSegment,
        matchKind: hit.kind,
        identifier: trimmed,
        suggestedReplacement: formattedSuggestion,
        explanation: hit.explanation,
        isBlocking: isBlocking,
        locationLabel: effectiveLocation,
        isExempted: exemption != null,
        isDismissed: isDismissed,
        exemptionId: exemption?.id,
        exemptionJustification: exemption?.justification,
        projectId: projectId,
        projectName: projectName,
        featureId: featureId,
        domainId: domainId,
        domainName: domainName,
        boundedContextId: boundedContextId,
        boundedContextName: boundedContextName,
        objectId: objectId,
        attributePath: attributePath,
        relationId: relationId,
        contractEntryId: contractEntryId,
        valueObjectId: valueObjectId,
        isSharedValueObject: isSharedValueObject,
      );

      if (exemption != null) {
        exemptedViolations.add(violation);
      } else if (isDismissed) {
        dismissedViolations.add(violation);
      } else {
        activeViolations.add(violation);
      }
    }

    // 4. Contrôles unifiés issus de « Dictionnaire technique & Modèle ».
    if (useDictionary && _isAttributeOrFieldTarget(targetKind)) {
      final techHits = _evaluateTechnicalDictionaryRules(
        original: trimmed,
        normalizedWhole: normalizedWhole,
        attributeType: attributeType,
        prefs: modelPreferences,
      );
      for (final hit in techHits) {
        final exemption = _findMatchingException(
          catalog.exceptions,
          ruleId: hit.ruleId,
          identifier: trimmed,
          matchedSynonym: hit.matchedSynonym,
          matchedSegment: hit.matchedSegment,
          domainId: domainId,
          domainName: domainName,
          boundedContextId: boundedContextId,
          boundedContextName: boundedContextName,
          ignoreAccentsAndCase: morph.ignoreAccentsAndCase,
        );
        final violationId = stableViolationId(
          scope: scope,
          targetKind: targetKind,
          ruleId: hit.ruleId,
          identifier: trimmed,
          locationLabel: effectiveLocation,
        );
        final isDismissed =
            exemption == null && catalog.isViolationDismissed(violationId);
        final isBlocking =
            exemption == null &&
            !isDismissed &&
            catalog.policy.enforcementMode == GlossaryEnforcementMode.block;
        final violation = GlossaryViolation(
          id: violationId,
          scope: scope,
          targetKind: targetKind,
          ruleId: hit.ruleId,
          canonicalTerm: hit.canonicalLabel,
          matchedSynonym: hit.matchedSynonym,
          matchedSegment: hit.matchedSegment,
          matchKind: GlossaryMatchKind.technicalDictionaryRule,
          identifier: trimmed,
          suggestedReplacement: hit.suggestedReplacement,
          explanation: hit.explanation,
          isBlocking: isBlocking,
          locationLabel: effectiveLocation,
          isExempted: exemption != null,
          isDismissed: isDismissed,
          exemptionId: exemption?.id,
          exemptionJustification: exemption?.justification,
          projectId: projectId,
          projectName: projectName,
          featureId: featureId,
          domainId: domainId,
          domainName: domainName,
          boundedContextId: boundedContextId,
          boundedContextName: boundedContextName,
          objectId: objectId,
          attributePath: attributePath,
          relationId: relationId,
          contractEntryId: contractEntryId,
          valueObjectId: valueObjectId,
          isSharedValueObject: isSharedValueObject,
        );
        if (exemption != null) {
          exemptedViolations.add(violation);
        } else if (isDismissed) {
          dismissedViolations.add(violation);
        } else {
          activeViolations.add(violation);
        }
      }
    }

    return GlossaryIdentifierCheckResult(
      identifier: trimmed,
      violations: activeViolations,
      exemptedViolations: exemptedViolations,
      dismissedViolations: dismissedViolations,
    );
  }

  /// Scanne tous les périmètres activés (projets Spec + domaines Design + Value Objects)
  /// et retourne un [GlossaryGovernanceReport] consolidé.
  static GlossaryGovernanceReport scanWorkspace({
    required GlossaryGovernanceCatalog catalog,
    List<SpecForgeProject> projects = const <SpecForgeProject>[],
    DomainCatalog? domainCatalog,
    BusinessObjectModelPreferences? modelPreferences,
  }) {
    final violations = <GlossaryViolation>[];
    final exempted = <GlossaryViolation>[];
    final dismissed = <GlossaryViolation>[];
    final scannedByScope = <GlossaryModelingScope, int>{
      for (final s in GlossaryModelingScope.values) s: 0,
    };
    final violationsByScope = <GlossaryModelingScope, int>{
      for (final s in GlossaryModelingScope.values) s: 0,
    };
    final violationsByRuleId = <String, int>{};

    void recordCheck(GlossaryIdentifierCheckResult res, GlossaryModelingScope scope) {
      scannedByScope[scope] = (scannedByScope[scope] ?? 0) + 1;
      for (final v in res.violations) {
        violations.add(v);
        violationsByScope[scope] = (violationsByScope[scope] ?? 0) + 1;
        violationsByRuleId[v.ruleId] = (violationsByRuleId[v.ruleId] ?? 0) + 1;
      }
      exempted.addAll(res.exemptedViolations);
      dismissed.addAll(res.dismissedViolations);
    }

    // Dédoublonnage des projets par ID.
    final uniqueProjects = <String, SpecForgeProject>{};
    for (final project in projects) {
      uniqueProjects.putIfAbsent(project.id, () => project);
    }

    final policy = catalog.policy;

    // Index des Bounded Contexts par nom/domaine pour enrichir les exceptions.
    final bcByDomainId = <String, List<({String id, String name})>>{};
    if (domainCatalog != null) {
      for (final bc in domainCatalog.boundedContexts) {
        if (bc.domainId.trim().isNotEmpty) {
          bcByDomainId
              .putIfAbsent(bc.domainId.trim(), () => <({String id, String name})>[])
              .add((id: bc.id, name: bc.name));
        }
      }
    }

    // 1 & 2. Projets Spec (Objets métiers, attributs, sous-attributs et relations).
    if (policy.coversScope(GlossaryModelingScope.specBusinessObjects) ||
        policy.coversScope(GlossaryModelingScope.specAttributes)) {
      for (final project in uniqueProjects.values) {
        for (final feature in project.allFeatures) {
          final featurePrefix =
              '${project.name} › ${feature.displayLabel}';
          for (final obj in feature.businessObjects) {
            final baselineDomainId =
                feature.objectSyncBaselines[obj.id]?.sourceDomainId;
            final linkedDomain = (baselineDomainId != null && domainCatalog != null)
                ? domainCatalog.domains
                    .where((d) => d.id == baselineDomainId)
                    .firstOrNull
                : null;
            final linkedBc = linkedDomain != null
                ? bcByDomainId[linkedDomain.id]?.firstOrNull
                : null;

            if (policy.coversScope(GlossaryModelingScope.specBusinessObjects)) {
              // La Gouvernance Glossaire Design contrôle le nom technique dans
              // le code (`technicalName`, ex. `FiscalYear`, `CostCenter`). Le
              // libellé métier humain (`obj.name`, ex. « Exercice fiscal »,
              // « Centre de coûts ») relève de `contentLanguage` / Glossaire
              // métier d'entreprise et n'est contrôlé qu'en dernier recours si
              // aucun `technicalName` n'existe et que code et libellés partagent
              // la même langue.
              if (obj.technicalName.trim().isNotEmpty) {
                recordCheck(
                  checkIdentifier(
                    catalog: catalog,
                    identifier: obj.technicalName,
                    scope: GlossaryModelingScope.specBusinessObjects,
                    targetKind:
                        GlossaryTargetKind.specBusinessObjectTechnicalName,
                    modelPreferences: modelPreferences,
                    locationLabel:
                        obj.name.trim().isNotEmpty &&
                            normalizeText(obj.name) !=
                                normalizeText(obj.technicalName)
                        ? '$featurePrefix › ${obj.name} (${obj.technicalName})'
                        : '$featurePrefix › ${obj.technicalName}',
                    projectId: project.id,
                    projectName: project.name,
                    featureId: feature.id,
                    objectId: obj.id,
                    domainId: linkedDomain?.id,
                    domainName: linkedDomain?.name,
                    boundedContextId: linkedBc?.id,
                    boundedContextName: linkedBc?.name,
                  ),
                  GlossaryModelingScope.specBusinessObjects,
                );
              } else if (obj.name.trim().isNotEmpty &&
                  !hasDistinctCodeAndLabelLanguages(modelPreferences)) {
                recordCheck(
                  checkIdentifier(
                    catalog: catalog,
                    identifier: obj.name,
                    scope: GlossaryModelingScope.specBusinessObjects,
                    targetKind: GlossaryTargetKind.specBusinessObjectName,
                    modelPreferences: modelPreferences,
                    locationLabel: '$featurePrefix › ${obj.name}',
                    projectId: project.id,
                    projectName: project.name,
                    featureId: feature.id,
                    objectId: obj.id,
                    domainId: linkedDomain?.id,
                    domainName: linkedDomain?.name,
                    boundedContextId: linkedBc?.id,
                    boundedContextName: linkedBc?.name,
                  ),
                  GlossaryModelingScope.specBusinessObjects,
                );
              }
            }

            if (policy.coversScope(GlossaryModelingScope.specAttributes)) {
              void walkAttrs(
                List<BusinessAttribute> attrs,
                List<String> idPath,
                List<String> namePath,
              ) {
                for (final attr in attrs) {
                  final nextIdPath = <String>[...idPath, attr.id];
                  final nextNamePath = <String>[...namePath, attr.name];
                  recordCheck(
                    checkIdentifier(
                      catalog: catalog,
                      identifier: attr.name,
                      scope: GlossaryModelingScope.specAttributes,
                      targetKind: GlossaryTargetKind.specAttributeName,
                      modelPreferences: modelPreferences,
                      attributeType: attr.type,
                      locationLabel:
                          '$featurePrefix › ${obj.name}.${nextNamePath.join('.')}',
                      projectId: project.id,
                      projectName: project.name,
                      featureId: feature.id,
                      objectId: obj.id,
                      attributePath: nextIdPath,
                      domainId: linkedDomain?.id,
                      domainName: linkedDomain?.name,
                      boundedContextId: linkedBc?.id,
                      boundedContextName: linkedBc?.name,
                    ),
                    GlossaryModelingScope.specAttributes,
                  );
                  if (attr.children.isNotEmpty) {
                    walkAttrs(attr.children, nextIdPath, nextNamePath);
                  }
                }
              }

              walkAttrs(obj.attributes, const <String>[], const <String>[]);

              for (final rel in obj.relations) {
                recordCheck(
                  checkIdentifier(
                    catalog: catalog,
                    identifier: rel.name,
                    scope: GlossaryModelingScope.specAttributes,
                    targetKind: GlossaryTargetKind.specRelationName,
                    modelPreferences: modelPreferences,
                    locationLabel:
                        '$featurePrefix › ${obj.name} → ${rel.name}',
                    projectId: project.id,
                    projectName: project.name,
                    featureId: feature.id,
                    objectId: obj.id,
                    relationId: rel.id,
                    domainId: linkedDomain?.id,
                    domainName: linkedDomain?.name,
                    boundedContextId: linkedBc?.id,
                    boundedContextName: linkedBc?.name,
                  ),
                  GlossaryModelingScope.specAttributes,
                );
              }
            }
          }
        }
      }
    }

    // 3. Modèles & contrats DSL Design (`DomainContracts`).
    if (domainCatalog != null &&
        policy.coversScope(GlossaryModelingScope.designContractsModels)) {
      for (final domain in domainCatalog.domains) {
        final contracts = domain.contracts;
        if (contracts == null) continue;
        final bc = bcByDomainId[domain.id]?.firstOrNull;
        for (final group in contracts.groups) {
          for (final entry in group.children) {
            final entryPrefix =
                'Domaine ${domain.name} › ${group.name}.${entry.name}';

            // On contrôle le nom technique DSL dans le code (`entry.name`),
            // pas le titre métier humain (`details.title`, en `contentLanguage`).
            recordCheck(
              checkIdentifier(
                catalog: catalog,
                identifier: entry.name,
                scope: GlossaryModelingScope.designContractsModels,
                targetKind: GlossaryTargetKind.designContractEntryName,
                modelPreferences: modelPreferences,
                locationLabel: entryPrefix,
                domainId: domain.id,
                domainName: domain.name,
                boundedContextId: bc?.id,
                boundedContextName: bc?.name,
                contractEntryId: entry.id,
              ),
              GlossaryModelingScope.designContractsModels,
            );

            final modelObj = contracts.objects[entry.id];
            if (modelObj != null) {
              void walkContractAttrs(
                List<BusinessAttribute> attrs,
                List<String> idPath,
                List<String> namePath,
              ) {
                for (final attr in attrs) {
                  final nextIdPath = <String>[...idPath, attr.id];
                  final nextNamePath = <String>[...namePath, attr.name];
                  recordCheck(
                    checkIdentifier(
                      catalog: catalog,
                      identifier: attr.name,
                      scope: GlossaryModelingScope.designContractsModels,
                      targetKind: GlossaryTargetKind.designContractAttributeName,
                      modelPreferences: modelPreferences,
                      attributeType: attr.type,
                      locationLabel:
                          '$entryPrefix.${nextNamePath.join('.')}',
                      domainId: domain.id,
                      domainName: domain.name,
                      boundedContextId: bc?.id,
                      boundedContextName: bc?.name,
                      contractEntryId: entry.id,
                      objectId: modelObj.id,
                      attributePath: nextIdPath,
                    ),
                    GlossaryModelingScope.designContractsModels,
                  );
                  if (attr.children.isNotEmpty) {
                    walkContractAttrs(attr.children, nextIdPath, nextNamePath);
                  }
                }
              }

              walkContractAttrs(
                modelObj.attributes,
                const <String>[],
                const <String>[],
              );

              for (final rel in modelObj.relations) {
                recordCheck(
                  checkIdentifier(
                    catalog: catalog,
                    identifier: rel.name,
                    scope: GlossaryModelingScope.designContractsModels,
                    targetKind: GlossaryTargetKind.designContractRelationName,
                    modelPreferences: modelPreferences,
                    locationLabel: '$entryPrefix → ${rel.name}',
                    domainId: domain.id,
                    domainName: domain.name,
                    boundedContextId: bc?.id,
                    boundedContextName: bc?.name,
                    contractEntryId: entry.id,
                    objectId: modelObj.id,
                    relationId: rel.id,
                  ),
                  GlossaryModelingScope.designContractsModels,
                );
              }
            }
          }
        }
      }
    }

    // 4. Value Objects (Shared Kernel + Domaines).
    if (domainCatalog != null &&
        policy.coversScope(GlossaryModelingScope.designValueObjects)) {
      void scanVo(
        ValueObjectSpec vo, {
        required bool isShared,
        FunctionalDomain? domain,
      }) {
        final bc = domain != null ? bcByDomainId[domain.id]?.firstOrNull : null;
        final voPrefix = isShared
            ? 'Shared Kernel › VO ${vo.technicalName}'
            : 'Domaine ${domain!.name} › VO ${vo.technicalName}';

        // On contrôle le nom technique du Value Object (`vo.technicalName`) et
        // ses champs techniques (`vo.fields`), pas le libellé métier humain
        // (`vo.name`, en `contentLanguage`).
        recordCheck(
          checkIdentifier(
            catalog: catalog,
            identifier: vo.technicalName,
            scope: GlossaryModelingScope.designValueObjects,
            targetKind: GlossaryTargetKind.designValueObjectTechnicalName,
            modelPreferences: modelPreferences,
            locationLabel: voPrefix,
            domainId: domain?.id,
            domainName: domain?.name,
            boundedContextId: bc?.id,
            boundedContextName: bc?.name,
            valueObjectId: vo.id,
            isSharedValueObject: isShared,
          ),
          GlossaryModelingScope.designValueObjects,
        );

        void walkVoFields(
          List<BusinessAttribute> fields,
          List<String> idPath,
          List<String> namePath,
        ) {
          for (final field in fields) {
            final nextIdPath = <String>[...idPath, field.id];
            final nextNamePath = <String>[...namePath, field.name];
            recordCheck(
              checkIdentifier(
                catalog: catalog,
                identifier: field.name,
                scope: GlossaryModelingScope.designValueObjects,
                targetKind: GlossaryTargetKind.designValueObjectFieldName,
                modelPreferences: modelPreferences,
                attributeType: field.type,
                locationLabel: '$voPrefix.${nextNamePath.join('.')}',
                domainId: domain?.id,
                domainName: domain?.name,
                boundedContextId: bc?.id,
                boundedContextName: bc?.name,
                valueObjectId: vo.id,
                isSharedValueObject: isShared,
                attributePath: nextIdPath,
              ),
              GlossaryModelingScope.designValueObjects,
            );
            if (field.children.isNotEmpty) {
              walkVoFields(field.children, nextIdPath, nextNamePath);
            }
          }
        }

        walkVoFields(vo.fields, const <String>[], const <String>[]);
      }

      for (final vo in domainCatalog.sharedValueObjects) {
        scanVo(vo, isShared: true);
      }
      for (final domain in domainCatalog.domains) {
        for (final vo in domain.valueObjects) {
          scanVo(vo, isShared: false, domain: domain);
        }
      }
    }

    // Tri : violations bloquantes en premier, puis par localisation.
    violations.sort((a, b) {
      if (a.isBlocking != b.isBlocking) return a.isBlocking ? -1 : 1;
      return a.locationLabel.toLowerCase().compareTo(
        b.locationLabel.toLowerCase(),
      );
    });

    final totalScanned = scannedByScope.values.fold<int>(0, (a, b) => a + b);
    return GlossaryGovernanceReport(
      violations: violations,
      exemptedViolations: exempted,
      dismissedViolations: dismissed,
      totalScannedIdentifiers: totalScanned,
      scannedByScope: scannedByScope,
      violationsByScope: violationsByScope,
      violationsByRuleId: violationsByRuleId,
    );
  }

  /// Collecte un échantillon structuré d'identifiants du workspace (objets, attributs,
  /// contrats, VO) pour l'audit sémantique par l'assistant IA.
  static Map<String, Object?> buildWorkspaceVocabularySample({
    List<SpecForgeProject> projects = const <SpecForgeProject>[],
    DomainCatalog? domainCatalog,
    int maxPerCategory = 80,
  }) {
    final specObjects = <String>{};
    final specAttributes = <String>{};
    final designContracts = <String>{};
    final designFields = <String>{};
    final valueObjects = <String>{};

    void collectAttrs(List<BusinessAttribute> attrs, Set<String> target) {
      for (final a in attrs) {
        if (target.length < maxPerCategory && a.name.trim().isNotEmpty) {
          target.add(a.name.trim());
        }
        if (a.children.isNotEmpty) collectAttrs(a.children, target);
      }
    }

    for (final project in projects) {
      for (final feat in project.allFeatures) {
        for (final obj in feat.businessObjects) {
          if (specObjects.length < maxPerCategory) {
            final codeName = obj.technicalName.trim().isNotEmpty
                ? obj.technicalName.trim()
                : obj.name.trim();
            if (codeName.isNotEmpty) {
              specObjects.add(codeName);
            }
          }
          collectAttrs(obj.attributes, specAttributes);
          for (final rel in obj.relations) {
            if (specAttributes.length < maxPerCategory) {
              specAttributes.add(rel.name);
            }
          }
        }
      }
    }

    if (domainCatalog != null) {
      for (final vo in domainCatalog.sharedValueObjects) {
        if (valueObjects.length < maxPerCategory) {
          valueObjects.add(vo.technicalName);
        }
        collectAttrs(vo.fields, designFields);
      }
      for (final domain in domainCatalog.domains) {
        for (final vo in domain.valueObjects) {
          if (valueObjects.length < maxPerCategory) {
            valueObjects.add('${domain.name}:${vo.technicalName}');
          }
          collectAttrs(vo.fields, designFields);
        }
        final contracts = domain.contracts;
        if (contracts != null) {
          for (final g in contracts.groups) {
            for (final entry in g.children) {
              if (designContracts.length < maxPerCategory) {
                designContracts.add('${domain.name}:${entry.name}');
              }
              final modelObj = contracts.objects[entry.id];
              if (modelObj != null) {
                collectAttrs(modelObj.attributes, designFields);
              }
            }
          }
        }
      }
    }

    return <String, Object?>{
      'specBusinessObjects': specObjects.toList()..sort(),
      'specAttributes': specAttributes.toList()..sort(),
      'designContracts': designContracts.toList()..sort(),
      'designFields': designFields.toList()..sort(),
      'valueObjects': valueObjects.toList()..sort(),
    };
  }

  // ---------------------------------------------------------------------------
  // Cœur de correspondance morphologique & substitution préservant la casse
  // ---------------------------------------------------------------------------

  static _RuleMatchHit? _matchRule({
    required String original,
    required String normalizedWhole,
    required List<IdentifierToken> tokens,
    required GlossaryToxicSynonymRule rule,
    required GlossaryMorphologyOptions morphology,
    List<String> extraPrefixes = const <String>[],
    List<String> extraSuffixes = const <String>[],
  }) {
    final ignoreCase = morphology.ignoreAccentsAndCase;
    final canonicalNorm = normalizeText(
      rule.canonicalTerm,
      ignoreAccentsAndCase: ignoreCase,
    );
    final canonicalTokens = tokenizeIdentifier(
      rule.canonicalTerm,
      splitIdentifiers: true,
      ignoreAccentsAndCase: ignoreCase,
    );
    final canonicalStems = <String>{
      canonicalNorm,
      for (final ct in canonicalTokens) ..._candidateRoots(ct.normalized),
    };

    // Si l'identifiant entier EST déjà le terme canonique (ou sa forme plurielle), on ne bloque jamais.
    if (normalizedWhole == canonicalNorm ||
        (tokens.length == 1 &&
            canonicalTokens.length == 1 &&
            _isPluralOf(tokens.first.normalized, canonicalTokens.first.normalized))) {
      return null;
    }

    final prefixes = <String>{
      if (morphology.detectPrefixes) ...defaultPrefixes,
      if (morphology.detectPrefixes) ...morphology.customPrefixes,
      if (morphology.detectPrefixes) ...extraPrefixes,
    };
    final suffixes = <String>{
      if (morphology.detectSuffixes) ...defaultSuffixes,
      if (morphology.detectSuffixes) ...morphology.customSuffixes,
      if (morphology.detectSuffixes) ...extraSuffixes,
    };

    // 1. Teste les synonymes toxiques déclarés (du plus long au plus court pour privilégier les expressions composées).
    final sortedSynonyms = List<String>.from(rule.toxicSynonyms)
      ..sort((a, b) => b.length.compareTo(a.length));

    for (final rawSyn in sortedSynonyms) {
      final synNorm = normalizeText(rawSyn, ignoreAccentsAndCase: ignoreCase);
      if (synNorm.isEmpty || synNorm == canonicalNorm) continue;

      // 1a. Correspondance exacte sur l'identifiant entier.
      if (normalizedWhole == synNorm) {
        final replacement = _applyTokenCasing(
          rule.canonicalTerm,
          original,
          pluralize: false,
        );
        return _RuleMatchHit(
          matchedSynonym: rawSyn,
          matchedSegment: original,
          kind: GlossaryMatchKind.exact,
          suggestedReplacement: replacement,
          explanation:
              '« $original » est un synonyme toxique exact de « ${rule.canonicalTerm} ».',
        );
      }

      if (rule.matchStrategy == GlossaryMatchStrategy.exact) {
        continue;
      }

      final synTokens = tokenizeIdentifier(
        rawSyn,
        splitIdentifiers: true,
        ignoreAccentsAndCase: ignoreCase,
      );
      if (synTokens.isEmpty) continue;

      // 1b. Séquence multi-tokens contiguë (ex. "unit price" dans `totalUnitPrice` ou `unit_prices`).
      if (synTokens.length > 1 && tokens.length >= synTokens.length) {
        for (var i = 0; i <= tokens.length - synTokens.length; i++) {
          var allMatch = true;
          var usedPlural = false;
          var usedConjugation = false;
          for (var j = 0; j < synTokens.length; j++) {
            final tok = tokens[i + j];
            final synTok = synTokens[j];
            if (tok.normalized == synTok.normalized) continue;
            if (rule.matchStrategy == GlossaryMatchStrategy.morphological &&
                morphology.detectPluralsAndConjugations) {
              if (_isPluralOf(tok.normalized, synTok.normalized)) {
                usedPlural = true;
                continue;
              }
              if (_isConjugationOrDerivationOf(
                tok.normalized,
                synTok.normalized,
              )) {
                usedConjugation = true;
                continue;
              }
            }
            allMatch = false;
            break;
          }
          if (allMatch) {
            final start = tokens[i].start;
            final end = tokens[i + synTokens.length - 1].end;
            final segment = original.substring(start, end);
            final replacement = _replaceRangePreservingStyle(
              original: original,
              start: start,
              end: end,
              canonicalTerm: rule.canonicalTerm,
              pluralize: usedPlural,
            );
            final kind = usedConjugation
                ? GlossaryMatchKind.conjugationOrDerivation
                : (usedPlural
                      ? GlossaryMatchKind.plural
                      : GlossaryMatchKind.compoundToken);
            return _RuleMatchHit(
              matchedSynonym: rawSyn,
              matchedSegment: segment,
              kind: kind,
              suggestedReplacement: replacement,
              explanation:
                  'Expression toxique « $segment » (${kind.label.toLowerCase()} de « $rawSyn ») → utiliser « ${rule.canonicalTerm} ».',
            );
          }
        }
        continue;
      }

      // 1c. Synonyme mono-token : inspection token par token.
      final synWord = synTokens.first.normalized;
      for (final tok in tokens) {
        // Ne pas signaler un token qui est lui-même le terme canonique.
        if (canonicalStems.contains(tok.normalized)) continue;

        final tokenHit = _matchSingleToken(
          token: tok,
          synonymNorm: synWord,
          rawSynonym: rawSyn,
          strategy: rule.matchStrategy,
          morphology: morphology,
          prefixes: prefixes,
          suffixes: suffixes,
        );
        if (tokenHit != null) {
          final replacement = _replaceRangePreservingStyle(
            original: original,
            start: tokenHit.replaceStart,
            end: tokenHit.replaceEnd,
            canonicalTerm: rule.canonicalTerm,
            pluralize: tokenHit.pluralize,
          );
          return _RuleMatchHit(
            matchedSynonym: rawSyn,
            matchedSegment: original.substring(
              tokenHit.replaceStart,
              tokenHit.replaceEnd,
            ),
            kind: tokenHit.kind,
            suggestedReplacement: replacement,
            explanation: tokenHit.explanationFor(rule.canonicalTerm, original),
          );
        }
      }
    }

    // 2. Teste les radicaux explicites (`toxicStems`, ex. `tarif`, `factur`, `achet`) si stratégie morphologique.
    if (rule.matchStrategy == GlossaryMatchStrategy.morphological &&
        rule.toxicStems.isNotEmpty) {
      final sortedStems = List<String>.from(rule.toxicStems)
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final rawStem in sortedStems) {
        final stem = normalizeText(rawStem, ignoreAccentsAndCase: ignoreCase);
        if (stem.length < 3) continue;
        if (canonicalNorm.startsWith(stem) || stem.startsWith(canonicalNorm)) {
          continue;
        }
        for (final tok in tokens) {
          if (canonicalStems.contains(tok.normalized)) continue;
          final stemHit = _matchStemInToken(
            token: tok,
            stem: stem,
            rawStem: rawStem,
            morphology: morphology,
            prefixes: prefixes,
            suffixes: suffixes,
          );
          if (stemHit != null) {
            final replacement = _replaceRangePreservingStyle(
              original: original,
              start: stemHit.replaceStart,
              end: stemHit.replaceEnd,
              canonicalTerm: rule.canonicalTerm,
              pluralize: stemHit.pluralize,
            );
            return _RuleMatchHit(
              matchedSynonym: rawStem,
              matchedSegment: original.substring(
                stemHit.replaceStart,
                stemHit.replaceEnd,
              ),
              kind: GlossaryMatchKind.stem,
              suggestedReplacement: replacement,
              explanation:
                  'Radical toxique « $rawStem* » détecté dans le segment « ${tok.raw} » de « $original » → utiliser « ${rule.canonicalTerm} ».',
            );
          }
        }
      }
    }

    return null;
  }

  static _TokenMatchHit? _matchSingleToken({
    required IdentifierToken token,
    required String synonymNorm,
    required String rawSynonym,
    required GlossaryMatchStrategy strategy,
    required GlossaryMorphologyOptions morphology,
    required Set<String> prefixes,
    required Set<String> suffixes,
  }) {
    final word = token.normalized;
    if (word.isEmpty || synonymNorm.isEmpty) return null;

    // 1. Segment exact (`price` dans `totalPrice` ou `unit_price`).
    if (word == synonymNorm) {
      return _TokenMatchHit(
        replaceStart: token.start,
        replaceEnd: token.end,
        kind: GlossaryMatchKind.compoundToken,
        pluralize: false,
        detail: 'Segment « ${token.raw} » identique à « $rawSynonym »',
      );
    }

    if (strategy != GlossaryMatchStrategy.morphological) return null;

    // 2. Pluriel direct (`prices`, `clients`, `journaux`, `categories`).
    if (morphology.detectPluralsAndConjugations &&
        _isPluralOf(word, synonymNorm)) {
      return _TokenMatchHit(
        replaceStart: token.start,
        replaceEnd: token.end,
        kind: GlossaryMatchKind.plural,
        pluralize: true,
        detail: 'Segment « ${token.raw} » (pluriel de « $rawSynonym »)',
      );
    }

    // 3. Conjugaison ou dérivation FR/EN (`priced`, `pricing`, `tarifé`, `tarification`, `acheteur`, `facturation`).
    if (morphology.detectPluralsAndConjugations &&
        _isConjugationOrDerivationOf(word, synonymNorm)) {
      return _TokenMatchHit(
        replaceStart: token.start,
        replaceEnd: token.end,
        kind: GlossaryMatchKind.conjugationOrDerivation,
        pluralize: false,
        detail:
            'Segment « ${token.raw} » (conjugaison/dérivation de « $rawSynonym »)',
      );
    }

    // 4. Préfixe et/ou suffixe collé sans séparateur (`reprice`, `unpriced`, `nbclients`, `prixht`, `idclient`, `clientid`).
    final affixHit = _matchWithGluedAffixes(
      token: token,
      synonymNorm: synonymNorm,
      rawSynonym: rawSynonym,
      morphology: morphology,
      prefixes: prefixes,
      suffixes: suffixes,
    );
    if (affixHit != null) return affixHit;

    return null;
  }

  static _TokenMatchHit? _matchWithGluedAffixes({
    required IdentifierToken token,
    required String synonymNorm,
    required String rawSynonym,
    required GlossaryMorphologyOptions morphology,
    required Set<String> prefixes,
    required Set<String> suffixes,
  }) {
    final word = token.normalized;
    // Évite les faux positifs sur des synonymes ultra courts (<= 2 lettres).
    if (synonymNorm.length < 3) return null;

    final sortedPrefixes = prefixes.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final sortedSuffixes = suffixes.toList()
      ..sort((a, b) => b.length.compareTo(a.length));

    // Essaie retrait de préfixe seul.
    if (morphology.detectPrefixes) {
      for (final prefix in sortedPrefixes) {
        if (prefix.isEmpty || !word.startsWith(prefix)) continue;
        final rest = word.substring(prefix.length);
        if (rest.length < 3) continue;
        final inner = _matchCoreWord(
          rest,
          synonymNorm,
          detectPluralsAndConjugations: morphology.detectPluralsAndConjugations,
        );
        if (inner != null) {
          return _TokenMatchHit(
            replaceStart: token.start + prefix.length,
            replaceEnd: token.end,
            kind: GlossaryMatchKind.prefixOrSuffix,
            pluralize: inner.isPlural,
            detail:
                'Préfixe « $prefix » + « ${token.raw.substring(prefix.length)} » (variante de « $rawSynonym »)',
          );
        }
      }
    }

    // Essaie retrait de suffixe seul.
    if (morphology.detectSuffixes) {
      for (final suffix in sortedSuffixes) {
        if (suffix.isEmpty || !word.endsWith(suffix)) continue;
        final rest = word.substring(0, word.length - suffix.length);
        if (rest.length < 3) continue;
        final inner = _matchCoreWord(
          rest,
          synonymNorm,
          detectPluralsAndConjugations: morphology.detectPluralsAndConjugations,
        );
        if (inner != null) {
          return _TokenMatchHit(
            replaceStart: token.start,
            replaceEnd: token.end - suffix.length,
            kind: GlossaryMatchKind.prefixOrSuffix,
            pluralize: inner.isPlural,
            detail:
                '« ${token.raw.substring(0, token.raw.length - suffix.length)} » + suffixe « $suffix » (variante de « $rawSynonym »)',
          );
        }
      }
    }

    // Essaie préfixe + suffixe combinés (ex. `nbclientid`, `getprixht`).
    if (morphology.detectPrefixes && morphology.detectSuffixes) {
      for (final prefix in sortedPrefixes) {
        if (prefix.isEmpty || !word.startsWith(prefix)) continue;
        final afterPrefix = word.substring(prefix.length);
        for (final suffix in sortedSuffixes) {
          if (suffix.isEmpty || !afterPrefix.endsWith(suffix)) continue;
          final core = afterPrefix.substring(
            0,
            afterPrefix.length - suffix.length,
          );
          if (core.length < 3) continue;
          final inner = _matchCoreWord(
            core,
            synonymNorm,
            detectPluralsAndConjugations:
                morphology.detectPluralsAndConjugations,
          );
          if (inner != null) {
            return _TokenMatchHit(
              replaceStart: token.start + prefix.length,
              replaceEnd: token.end - suffix.length,
              kind: GlossaryMatchKind.prefixOrSuffix,
              pluralize: inner.isPlural,
              detail:
                  'Préfixe « $prefix » + « $core » + suffixe « $suffix » (variante de « $rawSynonym »)',
            );
          }
        }
      }
    }

    return null;
  }

  static _TokenMatchHit? _matchStemInToken({
    required IdentifierToken token,
    required String stem,
    required String rawStem,
    required GlossaryMorphologyOptions morphology,
    required Set<String> prefixes,
    required Set<String> suffixes,
  }) {
    final word = token.normalized;
    if (word.startsWith(stem)) {
      final tail = word.substring(stem.length);
      if (tail.isEmpty ||
          _inflectionSuffixes.contains(tail) ||
          suffixes.contains(tail) ||
          tail.length <= 6) {
        return _TokenMatchHit(
          replaceStart: token.start,
          replaceEnd: token.end,
          kind: GlossaryMatchKind.stem,
          pluralize: tail == 's' || tail == 'es',
          detail: 'Radical « $rawStem* » dans « ${token.raw} »',
        );
      }
    }

    if (morphology.detectPrefixes) {
      final sortedPrefixes = prefixes.toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final prefix in sortedPrefixes) {
        if (prefix.isEmpty || !word.startsWith(prefix)) continue;
        final rest = word.substring(prefix.length);
        if (rest.startsWith(stem) && rest.length >= stem.length) {
          return _TokenMatchHit(
            replaceStart: token.start + prefix.length,
            replaceEnd: token.end,
            kind: GlossaryMatchKind.stem,
            pluralize: rest.endsWith('s'),
            detail: 'Préfixe « $prefix » + radical « $rawStem* »',
          );
        }
      }
    }

    return null;
  }

  static ({bool isPlural})? _matchCoreWord(
    String core,
    String synonymNorm, {
    required bool detectPluralsAndConjugations,
  }) {
    if (core == synonymNorm) return (isPlural: false);
    if (!detectPluralsAndConjugations) return null;
    if (_isPluralOf(core, synonymNorm)) return (isPlural: true);
    if (_isConjugationOrDerivationOf(core, synonymNorm)) {
      return (isPlural: false);
    }
    return null;
  }

  /// Indique si [candidate] est une forme plurielle de [base] (ou l'inverse).
  static bool _isPluralOf(String candidate, String base) {
    if (candidate == base || candidate.length < 3 || base.length < 2) {
      return false;
    }
    if (candidate == '${base}s' || candidate == '${base}x') return true;
    if (candidate == '${base}es') return true;
    // EN: category -> categories, company -> companies
    if (base.endsWith('y') &&
        base.length >= 3 &&
        candidate == '${base.substring(0, base.length - 1)}ies') {
      return true;
    }
    // EN: leaf -> leaves, knife -> knives
    if (base.endsWith('f') &&
        candidate == '${base.substring(0, base.length - 1)}ves') {
      return true;
    }
    if (base.endsWith('fe') &&
        candidate == '${base.substring(0, base.length - 2)}ves') {
      return true;
    }
    // FR: journal -> journaux, travail -> travaux
    if (base.endsWith('al') &&
        base.length >= 4 &&
        candidate == '${base.substring(0, base.length - 2)}aux') {
      return true;
    }
    if (base.endsWith('ail') &&
        base.length >= 5 &&
        candidate == '${base.substring(0, base.length - 3)}aux') {
      return true;
    }
    // Sens inverse (si le synonyme a été saisi au pluriel, ex. "clients" vs "client").
    if (base == '${candidate}s' || base == '${candidate}es') return true;
    return false;
  }

  /// Indique si [candidate] est une forme conjuguée ou dérivée FR/EN de [base].
  static bool _isConjugationOrDerivationOf(String candidate, String base) {
    if (candidate == base || candidate.length < 4 || base.length < 3) {
      return false;
    }
    final baseRoots = _candidateRoots(base);
    final candRoots = _candidateRoots(candidate);

    for (final bRoot in baseRoots) {
      if (bRoot.length < 4) continue;
      if (candRoots.contains(bRoot)) return true;
    }

    // Cas particulier : verbes courts / racines à 3+ lettres avec suffixe verbal clair
    // ex. `pay` -> `paying`, `paid`, `payer`, `paye`, `payes`, `paiement`
    if (base.length >= 3) {
      if (base == 'pay' &&
          (candidate == 'paid' ||
              candidate == 'paying' ||
              candidate == 'payer' ||
              candidate == 'paye' ||
              candidate == 'payes' ||
              candidate == 'payee' ||
              candidate == 'payees' ||
              candidate == 'paiement' ||
              candidate == 'paiements')) {
        return true;
      }
      if (base == 'buy' &&
          (candidate == 'bought' ||
              candidate == 'buying' ||
              candidate == 'buyer' ||
              candidate == 'buyers')) {
        return true;
      }
    }

    // Vérification directe : `candidate` = racine de `base` + terminaison verbale/dérivationnelle connue.
    for (final bRoot in baseRoots) {
      if (bRoot.length < 4) continue;
      if (candidate.startsWith(bRoot)) {
        final tail = candidate.substring(bRoot.length);
        if (tail.isEmpty) continue;
        if (_inflectionSuffixes.contains(tail)) return true;
        // Doublement de consonne EN (`ship` -> `shipped` / `shipping`).
        if (tail.length >= 3 &&
            tail[0] == bRoot[bRoot.length - 1] &&
            _inflectionSuffixes.contains(tail.substring(1))) {
          return true;
        }
      }
    }
    return false;
  }

  /// Extrait les radicaux candidats d'un mot normalisé (pour flexions/conjugaisons FR & EN).
  static Set<String> _candidateRoots(String word) {
    final roots = <String>{word};
    if (word.length <= 3) return roots;

    // Retrait du `-e` muet final (ex. `price` -> `pric`, `facture` -> `factur`, `achete` -> `achet`).
    if (word.endsWith('e') && word.length >= 5) {
      roots.add(word.substring(0, word.length - 1));
    }

    for (final suffix in _inflectionSuffixes) {
      if (word.endsWith(suffix)) {
        final stem = word.substring(0, word.length - suffix.length);
        if (stem.length >= 4) {
          roots.add(stem);
          // Restaure le `e` muet éventuel (`pricing` -> `pric` -> `price`).
          roots.add('${stem}e');
          // Dédouble une consonne doublée (`shipping` -> `shipp` -> `ship`).
          if (stem.length >= 5 &&
              stem[stem.length - 1] == stem[stem.length - 2]) {
            roots.add(stem.substring(0, stem.length - 1));
          }
        }
      }
    }
    return roots;
  }

  static bool _matchesAllowedCompound(
    String normalizedWhole,
    List<IdentifierToken> tokens,
    List<String> allowedCompounds, {
    required bool ignoreAccentsAndCase,
  }) {
    if (allowedCompounds.isEmpty) return false;
    final joined = tokens.map((t) => t.normalized).join('_');
    for (final rawAllowed in allowedCompounds) {
      final allowedNorm = normalizeText(
        rawAllowed,
        ignoreAccentsAndCase: ignoreAccentsAndCase,
      );
      if (allowedNorm.isEmpty) continue;
      if (normalizedWhole == allowedNorm) return true;
      final allowedTokens = tokenizeIdentifier(
        rawAllowed,
        splitIdentifiers: true,
        ignoreAccentsAndCase: ignoreAccentsAndCase,
      );
      if (allowedTokens.isNotEmpty &&
          allowedTokens.map((t) => t.normalized).join('_') == joined) {
        return true;
      }
    }
    return false;
  }

  static GlossaryContextException? _findMatchingException(
    List<GlossaryContextException> exceptions, {
    required String ruleId,
    required String identifier,
    required String matchedSynonym,
    required String matchedSegment,
    String? domainId,
    String? domainName,
    String? boundedContextId,
    String? boundedContextName,
    required bool ignoreAccentsAndCase,
  }) {
    if (exceptions.isEmpty) return null;
    final idNorm = normalizeText(
      identifier,
      ignoreAccentsAndCase: ignoreAccentsAndCase,
    );
    final synNorm = normalizeText(
      matchedSynonym,
      ignoreAccentsAndCase: ignoreAccentsAndCase,
    );
    final segNorm = normalizeText(
      matchedSegment,
      ignoreAccentsAndCase: ignoreAccentsAndCase,
    );
    final domId = domainId?.trim() ?? '';
    final domName = normalizeText(domainName ?? '');
    final bcId = boundedContextId?.trim() ?? '';
    final bcName = normalizeText(boundedContextName ?? '');

    for (final ex in exceptions) {
      if (ex.ruleId != '*' && ex.ruleId != ruleId) continue;

      final matchesContext =
          (ex.domainId.isNotEmpty && ex.domainId == domId) ||
          (ex.boundedContextId.isNotEmpty && ex.boundedContextId == bcId) ||
          (ex.contextLabel.isNotEmpty &&
              (normalizeText(ex.contextLabel) == domName ||
                  normalizeText(ex.contextLabel) == bcName));
      if (!matchesContext) continue;

      final pattern = normalizeText(
        ex.termPattern,
        ignoreAccentsAndCase: ignoreAccentsAndCase,
      );
      if (pattern == '*' ||
          pattern == idNorm ||
          pattern == synNorm ||
          pattern == segNorm ||
          _isPluralOf(segNorm, pattern)) {
        return ex;
      }
    }
    return null;
  }

  static String _replaceRangePreservingStyle({
    required String original,
    required int start,
    required int end,
    required String canonicalTerm,
    required bool pluralize,
  }) {
    final before = original.substring(0, start);
    final replaced = original.substring(start, end);
    final after = original.substring(end);

    final formattedCanonical = _applyTokenCasing(
      canonicalTerm,
      replaced,
      pluralize: pluralize,
      precedingChar: before.isEmpty ? null : before[before.length - 1],
    );
    return '$before$formattedCanonical$after';
  }

  static String _applyTokenCasing(
    String canonical,
    String originalSegment, {
    required bool pluralize,
    String? precedingChar,
  }) {
    final tokens = tokenizeIdentifier(
      canonical,
      splitIdentifiers: true,
      ignoreAccentsAndCase: false,
    );
    if (tokens.isEmpty) return canonical;

    final words = <String>[
      for (final t in tokens) t.raw.toLowerCase(),
    ];
    if (pluralize && words.isNotEmpty) {
      words[words.length - 1] = _simplePluralize(words.last);
    }

    final hasLetters = RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(originalSegment);
    final isAllUpper =
        hasLetters &&
        originalSegment == originalSegment.toUpperCase() &&
        originalSegment != originalSegment.toLowerCase();
    final isAllLower =
        hasLetters &&
        originalSegment == originalSegment.toLowerCase() &&
        originalSegment != originalSegment.toUpperCase();
    final startsUpper =
        originalSegment.isNotEmpty && _isUpper(originalSegment[0]);

    if (originalSegment.contains('_')) {
      final joined = words.join('_');
      return isAllUpper ? joined.toUpperCase() : joined;
    }
    if (originalSegment.contains('-')) {
      final joined = words.join('-');
      return isAllUpper ? joined.toUpperCase() : joined;
    }
    if (originalSegment.contains(' ')) {
      if (isAllUpper) return words.join(' ').toUpperCase();
      if (startsUpper) {
        return '${_capitalize(words.first)}${words.length > 1 ? ' ${words.skip(1).join(' ')}' : ''}';
      }
      return words.join(' ');
    }

    if (isAllUpper) {
      return words.join('_').toUpperCase();
    }
    if (isAllLower) {
      // Si précédé directement d'une lettre minuscule (ex. `nbclients`), reste en minuscule ou camelCase.
      if (precedingChar != null && _isLower(precedingChar)) {
        return words.join();
      }
      if (words.length == 1) return words.first;
      return '${words.first}${words.skip(1).map(_capitalize).join()}';
    }
    if (startsUpper) {
      return words.map(_capitalize).join();
    }
    return '${words.first}${words.skip(1).map(_capitalize).join()}';
  }

  static String _capitalize(String word) =>
      word.isEmpty ? '' : '${word[0].toUpperCase()}${word.substring(1)}';

  static String _simplePluralize(String word) {
    if (word.isEmpty) return word;
    if (word.endsWith('s') || word.endsWith('x') || word.endsWith('z')) {
      return word;
    }
    if (word.endsWith('y') && word.length >= 3) {
      const vowels = {'a', 'e', 'i', 'o', 'u'};
      if (!vowels.contains(word[word.length - 2])) {
        return '${word.substring(0, word.length - 1)}ies';
      }
    }
    return '${word}s';
  }

  static bool _isAttributeOrFieldTarget(GlossaryTargetKind kind) =>
      switch (kind) {
        GlossaryTargetKind.specAttributeName ||
        GlossaryTargetKind.specRelationName ||
        GlossaryTargetKind.designContractAttributeName ||
        GlossaryTargetKind.designContractRelationName ||
        GlossaryTargetKind.designValueObjectFieldName => true,
        _ => false,
      };

  static String _formatSuggestionForModelPreferences({
    required String suggestion,
    required String original,
    required GlossaryTargetKind targetKind,
    required BusinessObjectModelPreferences? modelPreferences,
  }) {
    if (modelPreferences == null || !_isAttributeOrFieldTarget(targetKind)) {
      return suggestion;
    }
    if (suggestion.trim().isEmpty) return suggestion;
    return modelPreferences.attributeCase.formatIdentifier(suggestion);
  }

  /// Évalue les règles techniques actives de [BusinessObjectModelPreferences]
  /// (« Dictionnaire technique & Modèle ») sur un attribut/champ/relation.
  static List<_TechnicalDictionaryHit> _evaluateTechnicalDictionaryRules({
    required String original,
    required String normalizedWhole,
    required BusinessAttributeType? attributeType,
    required BusinessObjectModelPreferences prefs,
  }) {
    final hits = <_TechnicalDictionaryHit>[];
    final namingCase = prefs.attributeCase;
    final isFrench = prefs.attributeLanguage.trim().toLowerCase().startsWith(
      'fr',
    );
    final tokens = tokenizeIdentifier(original);

    // 1. Préfixes booléens (is* / has* / can* / est* / a* / peut*).
    if (prefs.booleanPrefixPolicy == BooleanPrefixPolicy.strictIsHasCan &&
        attributeType == BusinessAttributeType.boolean) {
      final hasPrefix = RegExp(
        r'^(is|has|can|est|a|peut)([A-Z_-]|$)',
      ).hasMatch(original);
      if (!hasPrefix && tokens.isNotEmpty) {
        final preferredPrefix = isFrench ? 'est' : 'is';
        final suggested = namingCase.formatIdentifier(
          '${preferredPrefix}_$original',
        );
        hits.add(
          _TechnicalDictionaryHit(
            ruleId: 'tech_rule_boolean_prefix',
            canonicalLabel: isFrench ? 'est* / is*' : 'is* / has* / can*',
            matchedSynonym: original,
            matchedSegment: original,
            suggestedReplacement: suggested,
            explanation:
                'Dictionnaire technique : l’attribut booléen « $original » doit commencer par un préfixe actif (is*, has*, can*).',
          ),
        );
      }
    }

    // 2. Horodatage *At vs Date calendaire *Date.
    if (prefs.dateTimeSuffixPolicy == DateTimeSuffixPolicy.strictAtAndDate &&
        tokens.isNotEmpty) {
      final lastTok = tokens.last.normalized;
      if (attributeType == BusinessAttributeType.datetime &&
          lastTok == 'date' &&
          tokens.length >= 2) {
        final baseWords = tokens
            .sublist(0, tokens.length - 1)
            .map((t) => t.raw)
            .join('_');
        final suggested = namingCase.formatIdentifier('${baseWords}_at');
        hits.add(
          _TechnicalDictionaryHit(
            ruleId: 'tech_rule_datetime_at',
            canonicalLabel: '*At (datetime UTC)',
            matchedSynonym: 'Date',
            matchedSegment: tokens.last.raw,
            suggestedReplacement: suggested,
            explanation:
                'Dictionnaire technique : l’horodatage (datetime) « $original » utilise le suffixe « Date » au lieu de « At ».',
          ),
        );
      } else if (attributeType == BusinessAttributeType.date &&
          lastTok == 'at' &&
          tokens.length >= 2) {
        final baseWords = tokens
            .sublist(0, tokens.length - 1)
            .map((t) => t.raw)
            .join('_');
        final suggested = namingCase.formatIdentifier('${baseWords}_date');
        hits.add(
          _TechnicalDictionaryHit(
            ruleId: 'tech_rule_date_suffix',
            canonicalLabel: '*Date (date calendaire)',
            matchedSynonym: 'At',
            matchedSegment: tokens.last.raw,
            suggestedReplacement: suggested,
            explanation:
                'Dictionnaire technique : la date calendaire (date) « $original » utilise le suffixe « At » au lieu de « Date ».',
          ),
        );
      }
    }

    // 3. Distinction *Id vs *Number sur UUID / Reference.
    if (prefs.enforceIdRefCodeNumberDistinction &&
        (attributeType == BusinessAttributeType.uuid ||
            attributeType == BusinessAttributeType.reference) &&
        tokens.length >= 2 &&
        tokens.last.normalized == 'number') {
      final baseWords = tokens
          .sublist(0, tokens.length - 1)
          .map((t) => t.raw)
          .join('_');
      final suggested = namingCase.formatIdentifier('${baseWords}_id');
      hits.add(
        _TechnicalDictionaryHit(
          ruleId: 'tech_rule_id_vs_number',
          canonicalLabel: '*Id (identifiant technique)',
          matchedSynonym: 'Number',
          matchedSegment: tokens.last.raw,
          suggestedReplacement: suggested,
          explanation:
              'Dictionnaire technique : « $original » porte le suffixe *Number alors qu’il est typé ${attributeType!.label} (réserver *Number aux numéros séquentiels métier et utiliser *Id).',
        ),
      );
    }

    // 4. Convention de nommage des clés étrangères (suffixId vs prefixId).
    if (attributeType == BusinessAttributeType.reference &&
        tokens.length >= 2) {
      if (prefs.foreignKeyStyle == ForeignKeyNamingStyle.suffixId &&
          tokens.first.normalized == 'id' &&
          tokens.last.normalized != 'id') {
        final baseWords = tokens.skip(1).map((t) => t.raw).join('_');
        final suggested = namingCase.formatIdentifier('${baseWords}_id');
        hits.add(
          _TechnicalDictionaryHit(
            ruleId: 'tech_rule_fk_suffix_id',
            canonicalLabel: '*Id (clé étrangère)',
            matchedSynonym: 'id*',
            matchedSegment: tokens.first.raw,
            suggestedReplacement: suggested,
            explanation:
                'Dictionnaire technique : les clés étrangères utilisent le suffixe *Id (remplacer le préfixe « id* » dans « $original »).',
          ),
        );
      } else if (prefs.foreignKeyStyle == ForeignKeyNamingStyle.prefixId &&
          tokens.last.normalized == 'id' &&
          tokens.first.normalized != 'id') {
        final baseWords = tokens
            .sublist(0, tokens.length - 1)
            .map((t) => t.raw)
            .join('_');
        final suggested = namingCase.formatIdentifier('id_$baseWords');
        hits.add(
          _TechnicalDictionaryHit(
            ruleId: 'tech_rule_fk_prefix_id',
            canonicalLabel: 'id* (clé étrangère)',
            matchedSynonym: '*Id',
            matchedSegment: tokens.last.raw,
            suggestedReplacement: suggested,
            explanation:
                'Dictionnaire technique : les clés étrangères utilisent le préfixe id* (remplacer le suffixe « *Id » dans « $original »).',
          ),
        );
      }
    }

    // 5. Contre-exemples directs (`badExamples` sans parenthèse conditionnelle) des TechnicalModelingRule actives.
    for (final rule in prefs.technicalRules) {
      if (!rule.enabled || rule.badExamples.isEmpty) continue;
      for (final rawBad in rule.badExamples) {
        final trimmedBad = rawBad.trim();
        if (trimmedBad.isEmpty || trimmedBad.contains('(')) continue;
        final badNorm = normalizeText(trimmedBad);
        if (badNorm.isEmpty) continue;
        if (normalizedWhole == badNorm) {
          final rawSuggestion = rule.goodExamples.isNotEmpty
              ? rule.goodExamples.first.trim()
              : '';
          final suggestion = rawSuggestion.isEmpty
              ? ''
              : namingCase.formatIdentifier(rawSuggestion);
          hits.add(
            _TechnicalDictionaryHit(
              ruleId: 'tech_rule_${rule.id}',
              canonicalLabel: rule.suffixOrPattern,
              matchedSynonym: trimmedBad,
              matchedSegment: original,
              suggestedReplacement: suggestion,
              explanation:
                  'Dictionnaire technique (${rule.name}) : « $original » figure parmi les contre-exemples à éviter.${rule.whenNotToUse.isNotEmpty ? ' ${rule.whenNotToUse}' : ''}',
            ),
          );
          break;
        }
      }
    }

    return hits;
  }
}

class _TechnicalDictionaryHit {
  const _TechnicalDictionaryHit({
    required this.ruleId,
    required this.canonicalLabel,
    required this.matchedSynonym,
    required this.matchedSegment,
    required this.suggestedReplacement,
    required this.explanation,
  });

  final String ruleId;
  final String canonicalLabel;
  final String matchedSynonym;
  final String matchedSegment;
  final String suggestedReplacement;
  final String explanation;
}

class _RuleMatchHit {
  const _RuleMatchHit({
    required this.matchedSynonym,
    required this.matchedSegment,
    required this.kind,
    required this.suggestedReplacement,
    required this.explanation,
  });

  final String matchedSynonym;
  final String matchedSegment;
  final GlossaryMatchKind kind;
  final String suggestedReplacement;
  final String explanation;
}

class _TokenMatchHit {
  const _TokenMatchHit({
    required this.replaceStart,
    required this.replaceEnd,
    required this.kind,
    required this.pluralize,
    required this.detail,
  });

  final int replaceStart;
  final int replaceEnd;
  final GlossaryMatchKind kind;
  final bool pluralize;
  final String detail;

  String explanationFor(String canonicalTerm, String fullIdentifier) =>
      '$detail dans « $fullIdentifier » → utiliser « $canonicalTerm ».';
}
