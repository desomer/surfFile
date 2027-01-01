/// Modèles immuables de la Gouvernance Glossaire Design
/// ([GlossaryGovernanceCatalog], [GlossaryToxicSynonymRule],
/// [GlossaryContextException], [GlossaryGovernancePolicy],
/// [GlossaryMorphologyOptions]).
///
/// Ce registre gouverne le vocabulaire bas niveau des contrats de service,
/// objets métiers, attributs, champs DSL et Value Objects afin d'empêcher les
/// synonymes toxiques (y compris préfixes, suffixes, pluriels et conjugaisons).
library;

import 'package:flutter/foundation.dart';

/// Mode d'application de la politique anti-synonymes toxiques lors de la modélisation.
enum GlossaryEnforcementMode {
  /// Affiche des alertes visuelles et propositions de renommage sans bloquer.
  warn('Avertissement', 'Alerte visuelle avec correction en 1 clic'),

  /// Empêche la création, le renommage ou la promotion tant qu'une violation bloquante persiste.
  block('Blocage strict', 'Bloque la sauvegarde/promotion en cas de synonyme toxique');

  /// Construit un mode d'application.
  const GlossaryEnforcementMode(this.label, this.description);

  /// Libellé court en français.
  final String label;

  /// Description explicative affichée dans la politique.
  final String description;

  /// Désérialise depuis JSON (repli sur [warn]).
  static GlossaryEnforcementMode fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final mode in values) {
        if (mode.name.toLowerCase() == norm ||
            mode.label.toLowerCase() == norm) {
          return mode;
        }
      }
      if (norm == 'strict' || norm == 'blocking' || norm == 'error') {
        return GlossaryEnforcementMode.block;
      }
    }
    return GlossaryEnforcementMode.warn;
  }
}

/// Stratégie de détection d'un synonyme toxique dans un identifiant technique ou métier.
enum GlossaryMatchStrategy {
  /// Découpage par tokens + préfixes, suffixes, pluriels, conjugaisons et radicaux.
  morphological(
    'Morphologique (tokens, préfixes, conjugaisons)',
    'Morphologique',
  ),

  /// Correspondance par segments camelCase / snake_case / PascalCase (sans conjugaisons).
  token('Par segment (camelCase / snake_case)', 'Segment'),

  /// Correspondance exacte de l'identifiant entier (insensible casse/accents selon politique).
  exact('Correspondance exacte uniquement', 'Exact');

  /// Construit une stratégie de détection.
  const GlossaryMatchStrategy(this.label, this.shortLabel);

  /// Libellé complet.
  final String label;

  /// Libellé compact pour les badges.
  final String shortLabel;

  /// Désérialise depuis JSON (repli sur [morphological]).
  static GlossaryMatchStrategy fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.name.toLowerCase() == norm ||
            value.shortLabel.toLowerCase() == norm) {
          return value;
        }
      }
    }
    return GlossaryMatchStrategy.morphological;
  }
}

/// Sévérité spécifique d'une règle de synonyme toxique.
enum GlossaryRuleSeverity {
  /// Suit la politique globale ([GlossaryGovernancePolicy.enforcementMode]).
  inherit('Selon politique globale', 'Politique'),

  /// Toujours signalée comme avertissement non bloquant.
  warn('Avertissement uniquement', 'Avertissement'),

  /// Toujours bloquante même si la politique globale est en mode avertissement.
  block('Toujours bloquant', 'Bloquant');

  /// Construit une sévérité de règle.
  const GlossaryRuleSeverity(this.label, this.shortLabel);

  /// Libellé complet.
  final String label;

  /// Libellé compact pour les badges.
  final String shortLabel;

  /// Résout si cette règle est bloquante au regard de [policyMode].
  bool isBlockingFor(GlossaryEnforcementMode policyMode) => switch (this) {
    GlossaryRuleSeverity.inherit => policyMode == GlossaryEnforcementMode.block,
    GlossaryRuleSeverity.warn => false,
    GlossaryRuleSeverity.block => true,
  };

  /// Désérialise depuis JSON (repli sur [inherit]).
  static GlossaryRuleSeverity fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.name.toLowerCase() == norm ||
            value.shortLabel.toLowerCase() == norm) {
          return value;
        }
      }
      if (norm == 'blocking' || norm == 'error' || norm == 'strict') {
        return GlossaryRuleSeverity.block;
      }
    }
    return GlossaryRuleSeverity.inherit;
  }
}

/// Périmètre de modélisation audité et protégé par la gouvernance glossaire.
enum GlossaryModelingScope {
  /// Noms d'entités / objets métiers dans les projets Spec (`BusinessObjectSpec`).
  specBusinessObjects('Objets métiers (Spec)', 'Objets Spec'),

  /// Noms d'attributs, sous-attributs et relations dans les projets Spec.
  specAttributes('Attributs & relations (Spec)', 'Attributs Spec'),

  /// Modèles, contrats et champs DSL dans Concevoir › Modèles et contrats.
  designContractsModels('Modèles & contrats DSL (Design)', 'Contrats Design'),

  /// Value Objects et leurs propriétés (Shared Kernel & domaines Design).
  designValueObjects('Value Objects (Design)', 'Value Objects');

  /// Construit un périmètre de modélisation.
  const GlossaryModelingScope(this.label, this.shortLabel);

  /// Libellé complet.
  final String label;

  /// Libellé compact.
  final String shortLabel;

  /// Ensemble complet des périmètres disponibles.
  static const Set<GlossaryModelingScope> all = <GlossaryModelingScope>{
    GlossaryModelingScope.specBusinessObjects,
    GlossaryModelingScope.specAttributes,
    GlossaryModelingScope.designContractsModels,
    GlossaryModelingScope.designValueObjects,
  };

  /// Désérialise un périmètre depuis JSON, ou retourne `null` si inconnu.
  static GlossaryModelingScope? tryFromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final scope in values) {
        if (scope.name.toLowerCase() == norm) return scope;
      }
      switch (norm) {
        case 'spec_business_objects':
          return GlossaryModelingScope.specBusinessObjects;
        case 'spec_attributes':
          return GlossaryModelingScope.specAttributes;
        case 'design_contracts_models':
          return GlossaryModelingScope.designContractsModels;
        case 'design_value_objects':
          return GlossaryModelingScope.designValueObjects;
      }
    }
    return null;
  }
}

/// Options du moteur d'analyse morphologique pour détecter les variantes techniques.
@immutable
class GlossaryMorphologyOptions {
  /// Construit les options morphologiques immuables.
  GlossaryMorphologyOptions({
    this.splitIdentifiers = true,
    this.ignoreAccentsAndCase = true,
    this.detectPrefixes = true,
    this.detectSuffixes = true,
    this.detectPluralsAndConjugations = true,
    List<String> customPrefixes = const <String>[],
    List<String> customSuffixes = const <String>[],
  }) : customPrefixes = List<String>.unmodifiable(
         _dedupeLowerTokens(customPrefixes),
       ),
       customSuffixes = List<String>.unmodifiable(
         _dedupeLowerTokens(customSuffixes),
       );

  /// Configuration morphologique par défaut (toutes détections activées).
  static final GlossaryMorphologyOptions defaults = GlossaryMorphologyOptions();

  /// Décompose `camelCase`, `PascalCase`, `snake_case`, `kebab-case` et espaces.
  final bool splitIdentifiers;

  /// Ignore la casse et les diacritiques (`coût` == `cout`, `Client` == `client`).
  final bool ignoreAccentsAndCase;

  /// Détecte les préfixes techniques/verbes collés ou en segment (`is`, `has`, `nb`, `fk`, `get`, `re`, `un`…).
  final bool detectPrefixes;

  /// Détecte les suffixes techniques courants (`Id`, `Ids`, `Code`, `Date`, `At`, `Dto`, `Vo`, `List`, `Count`…).
  final bool detectSuffixes;

  /// Détecte les pluriels et conjugaisons/dérivations FR & EN (`prices`, `priced`, `pricing`, `tarifé`, `tarification`…).
  final bool detectPluralsAndConjugations;

  /// Préfixes techniques supplémentaires propres à l'organisation (ex. `erp`, `sap`, `ext`, `legacy`).
  final List<String> customPrefixes;

  /// Suffixes techniques supplémentaires propres à l'organisation (ex. `ref`, `num`, `eur`, `ht`, `ttc`).
  final List<String> customSuffixes;

  /// Copie modifiée.
  GlossaryMorphologyOptions copyWith({
    bool? splitIdentifiers,
    bool? ignoreAccentsAndCase,
    bool? detectPrefixes,
    bool? detectSuffixes,
    bool? detectPluralsAndConjugations,
    List<String>? customPrefixes,
    List<String>? customSuffixes,
  }) => GlossaryMorphologyOptions(
    splitIdentifiers: splitIdentifiers ?? this.splitIdentifiers,
    ignoreAccentsAndCase: ignoreAccentsAndCase ?? this.ignoreAccentsAndCase,
    detectPrefixes: detectPrefixes ?? this.detectPrefixes,
    detectSuffixes: detectSuffixes ?? this.detectSuffixes,
    detectPluralsAndConjugations:
        detectPluralsAndConjugations ?? this.detectPluralsAndConjugations,
    customPrefixes: customPrefixes ?? this.customPrefixes,
    customSuffixes: customSuffixes ?? this.customSuffixes,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'splitIdentifiers': splitIdentifiers,
    'ignoreAccentsAndCase': ignoreAccentsAndCase,
    'detectPrefixes': detectPrefixes,
    'detectSuffixes': detectSuffixes,
    'detectPluralsAndConjugations': detectPluralsAndConjugations,
    'customPrefixes': customPrefixes,
    'customSuffixes': customSuffixes,
  };

  /// Désérialise depuis JSON.
  factory GlossaryMorphologyOptions.fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    return GlossaryMorphologyOptions(
      splitIdentifiers: raw['splitIdentifiers'] is bool
          ? raw['splitIdentifiers'] as bool
          : true,
      ignoreAccentsAndCase: raw['ignoreAccentsAndCase'] is bool
          ? raw['ignoreAccentsAndCase'] as bool
          : true,
      detectPrefixes: raw['detectPrefixes'] is bool
          ? raw['detectPrefixes'] as bool
          : true,
      detectSuffixes: raw['detectSuffixes'] is bool
          ? raw['detectSuffixes'] as bool
          : true,
      detectPluralsAndConjugations: raw['detectPluralsAndConjugations'] is bool
          ? raw['detectPluralsAndConjugations'] as bool
          : true,
      customPrefixes: _stringList(raw['customPrefixes']),
      customSuffixes: _stringList(raw['customSuffixes']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GlossaryMorphologyOptions &&
          other.splitIdentifiers == splitIdentifiers &&
          other.ignoreAccentsAndCase == ignoreAccentsAndCase &&
          other.detectPrefixes == detectPrefixes &&
          other.detectSuffixes == detectSuffixes &&
          other.detectPluralsAndConjugations == detectPluralsAndConjugations &&
          listEquals(other.customPrefixes, customPrefixes) &&
          listEquals(other.customSuffixes, customSuffixes);

  @override
  int get hashCode => Object.hash(
    splitIdentifiers,
    ignoreAccentsAndCase,
    detectPrefixes,
    detectSuffixes,
    detectPluralsAndConjugations,
    Object.hashAll(customPrefixes),
    Object.hashAll(customSuffixes),
  );
}

/// Politique globale de gouvernance anti-synonymes toxiques.
@immutable
class GlossaryGovernancePolicy {
  /// Construit une politique de gouvernance immuable.
  GlossaryGovernancePolicy({
    this.enforcementMode = GlossaryEnforcementMode.warn,
    this.enforceOnCreateAndRename = true,
    this.enforceOnPromotion = true,
    this.syncWithModelDictionary = true,
    Set<GlossaryModelingScope>? enabledScopes,
    GlossaryMorphologyOptions? morphology,
  }) : enabledScopes = Set<GlossaryModelingScope>.unmodifiable(
         enabledScopes ?? GlossaryModelingScope.all,
       ),
       morphology = morphology ?? GlossaryMorphologyOptions.defaults;

  /// Politique par défaut (mode avertissement, tous périmètres et morphologie activés).
  static final GlossaryGovernancePolicy defaults = GlossaryGovernancePolicy();

  /// Mode d'application global (`warn` ou `block`).
  final GlossaryEnforcementMode enforcementMode;

  /// Active le garde-fou en direct lors de la création et du renommage d'objets/attributs/contrats/VO.
  final bool enforceOnCreateAndRename;

  /// Active le garde-fou lors de la promotion d'objets métiers Spec → Design.
  final bool enforceOnPromotion;

  /// Synchronise automatiquement la gouvernance avec « Dictionnaire technique & Modèle »
  /// (héritage des préfixes/suffixes, contrôle des règles techniques, formatage de casse et contexte IA).
  final bool syncWithModelDictionary;

  /// Périmètres de modélisation surveillés par le scanner et les garde-fous.
  final Set<GlossaryModelingScope> enabledScopes;

  /// Options d'analyse morphologique (tokens, préfixes, suffixes, pluriels, conjugaisons).
  final GlossaryMorphologyOptions morphology;

  /// Indique si [scope] est couvert par cette politique.
  bool coversScope(GlossaryModelingScope scope) => enabledScopes.contains(scope);

  /// Copie modifiée.
  GlossaryGovernancePolicy copyWith({
    GlossaryEnforcementMode? enforcementMode,
    bool? enforceOnCreateAndRename,
    bool? enforceOnPromotion,
    bool? syncWithModelDictionary,
    Set<GlossaryModelingScope>? enabledScopes,
    GlossaryMorphologyOptions? morphology,
  }) => GlossaryGovernancePolicy(
    enforcementMode: enforcementMode ?? this.enforcementMode,
    enforceOnCreateAndRename:
        enforceOnCreateAndRename ?? this.enforceOnCreateAndRename,
    enforceOnPromotion: enforceOnPromotion ?? this.enforceOnPromotion,
    syncWithModelDictionary:
        syncWithModelDictionary ?? this.syncWithModelDictionary,
    enabledScopes: enabledScopes ?? this.enabledScopes,
    morphology: morphology ?? this.morphology,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'enforcementMode': enforcementMode.name,
    'enforceOnCreateAndRename': enforceOnCreateAndRename,
    'enforceOnPromotion': enforceOnPromotion,
    'syncWithModelDictionary': syncWithModelDictionary,
    'enabledScopes': <String>[
      for (final scope in GlossaryModelingScope.values)
        if (enabledScopes.contains(scope)) scope.name,
    ],
    'morphology': morphology.toJson(),
  };

  /// Désérialise depuis JSON.
  factory GlossaryGovernancePolicy.fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    Set<GlossaryModelingScope>? parsedScopes;
    if (raw['enabledScopes'] is List) {
      parsedScopes = <GlossaryModelingScope>{
        for (final item in raw['enabledScopes'] as List)
          ?GlossaryModelingScope.tryFromJson(item),
      };
    }
    return GlossaryGovernancePolicy(
      enforcementMode: GlossaryEnforcementMode.fromJson(raw['enforcementMode']),
      enforceOnCreateAndRename: raw['enforceOnCreateAndRename'] is bool
          ? raw['enforceOnCreateAndRename'] as bool
          : true,
      enforceOnPromotion: raw['enforceOnPromotion'] is bool
          ? raw['enforceOnPromotion'] as bool
          : true,
      syncWithModelDictionary: raw['syncWithModelDictionary'] is bool
          ? raw['syncWithModelDictionary'] as bool
          : true,
      enabledScopes: parsedScopes,
      morphology: GlossaryMorphologyOptions.fromJson(raw['morphology']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GlossaryGovernancePolicy &&
          other.enforcementMode == enforcementMode &&
          other.enforceOnCreateAndRename == enforceOnCreateAndRename &&
          other.enforceOnPromotion == enforceOnPromotion &&
          other.syncWithModelDictionary == syncWithModelDictionary &&
          setEquals(other.enabledScopes, enabledScopes) &&
          other.morphology == morphology;

  @override
  int get hashCode => Object.hash(
    enforcementMode,
    enforceOnCreateAndRename,
    enforceOnPromotion,
    syncWithModelDictionary,
    Object.hashAllUnordered(enabledScopes),
    morphology,
  );
}

/// Règle canonique de contrat/technique proscrivant une liste de synonymes toxiques.
@immutable
class GlossaryToxicSynonymRule {
  /// Construit une règle anti-synonyme toxique immuable.
  GlossaryToxicSynonymRule({
    required this.id,
    required this.canonicalTerm,
    List<String> toxicSynonyms = const <String>[],
    List<String> toxicStems = const <String>[],
    List<String> allowedCompounds = const <String>[],
    this.canonicalTypeHint = '',
    this.matchStrategy = GlossaryMatchStrategy.morphological,
    this.severity = GlossaryRuleSeverity.inherit,
    this.rationale = '',
    this.domainTag = '',
    this.owner = '',
    this.linkedCompanyGlossaryTermId = '',
    this.enabled = true,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : toxicSynonyms = List<String>.unmodifiable(_dedupeStrings(toxicSynonyms)),
       toxicStems = List<String>.unmodifiable(_dedupeStrings(toxicStems)),
       allowedCompounds = List<String>.unmodifiable(
         _dedupeStrings(allowedCompounds),
       ),
       createdAt = createdAt?.toUtc(),
       updatedAt = updatedAt?.toUtc();

  /// Identifiant stable de la règle (ex. `gg_amount`, `gg_customer`).
  final String id;

  /// Terme canonique officiel retenu pour les contrats de service et modèles (ex. `amount`, `customer`).
  final String canonicalTerm;

  /// Indice optionnel de type/contrat ou Value Object recommandé (ex. `Money VO`, `CustomerId`).
  final String canonicalTypeHint;

  /// Synonymes toxiques interdits à détecter et remplacer par [canonicalTerm].
  final List<String> toxicSynonyms;

  /// Radicaux morphologiques explicites pour capter les conjugaisons/dérivations irrégulières
  /// (ex. `tarif`, `factur`, `achet`, `paie`).
  final List<String> toxicStems;

  /// Identifiants composés explicitement autorisés malgré la présence d'un token toxique
  /// (ex. `clientIp`, `userAgent`).
  final List<String> allowedCompounds;

  /// Stratégie de détection appliquée pour cette règle.
  final GlossaryMatchStrategy matchStrategy;

  /// Sévérité spécifique de la règle (`inherit`, `warn` ou `block`).
  final GlossaryRuleSeverity severity;

  /// Justification architecturale expliquant pourquoi ces synonymes sont toxiques.
  final String rationale;

  /// Catégorie ou domaine technique/fonctionnel (ex. `Finance`, `Identité`, `Transverse`).
  final String domainTag;

  /// Architecte ou équipe propriétaire de la règle.
  final String owner;

  /// Identifiant optionnel du terme métier correspondant dans `CompanyGlossary`.
  final String linkedCompanyGlossaryTermId;

  /// Indique si la règle est active.
  final bool enabled;

  /// Horodatage UTC de création.
  final DateTime? createdAt;

  /// Horodatage UTC de dernière modification.
  final DateTime? updatedAt;

  /// Vérifie les invariants de la règle.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'GlossaryToxicSynonymRule.id ne peut pas être vide.',
      );
    }
    if (canonicalTerm.trim().isEmpty) {
      throw const FormatException(
        'GlossaryToxicSynonymRule.canonicalTerm ne peut pas être vide.',
      );
    }
  }

  /// Indique si [query] correspond au terme canonique, aux synonymes toxiques,
  /// aux radicaux, à la justification ou au domaine.
  bool matchesQuery(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    return canonicalTerm.toLowerCase().contains(needle) ||
        canonicalTypeHint.toLowerCase().contains(needle) ||
        rationale.toLowerCase().contains(needle) ||
        domainTag.toLowerCase().contains(needle) ||
        owner.toLowerCase().contains(needle) ||
        toxicSynonyms.any((s) => s.toLowerCase().contains(needle)) ||
        toxicStems.any((s) => s.toLowerCase().contains(needle)) ||
        allowedCompounds.any((s) => s.toLowerCase().contains(needle));
  }

  /// Copie modifiée.
  GlossaryToxicSynonymRule copyWith({
    String? id,
    String? canonicalTerm,
    String? canonicalTypeHint,
    List<String>? toxicSynonyms,
    List<String>? toxicStems,
    List<String>? allowedCompounds,
    GlossaryMatchStrategy? matchStrategy,
    GlossaryRuleSeverity? severity,
    String? rationale,
    String? domainTag,
    String? owner,
    String? linkedCompanyGlossaryTermId,
    bool? enabled,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => GlossaryToxicSynonymRule(
    id: id ?? this.id,
    canonicalTerm: canonicalTerm ?? this.canonicalTerm,
    canonicalTypeHint: canonicalTypeHint ?? this.canonicalTypeHint,
    toxicSynonyms: toxicSynonyms ?? this.toxicSynonyms,
    toxicStems: toxicStems ?? this.toxicStems,
    allowedCompounds: allowedCompounds ?? this.allowedCompounds,
    matchStrategy: matchStrategy ?? this.matchStrategy,
    severity: severity ?? this.severity,
    rationale: rationale ?? this.rationale,
    domainTag: domainTag ?? this.domainTag,
    owner: owner ?? this.owner,
    linkedCompanyGlossaryTermId:
        linkedCompanyGlossaryTermId ?? this.linkedCompanyGlossaryTermId,
    enabled: enabled ?? this.enabled,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'canonicalTerm': canonicalTerm,
    'canonicalTypeHint': canonicalTypeHint,
    'toxicSynonyms': toxicSynonyms,
    'toxicStems': toxicStems,
    'allowedCompounds': allowedCompounds,
    'matchStrategy': matchStrategy.name,
    'severity': severity.name,
    'rationale': rationale,
    'domainTag': domainTag,
    'owner': owner,
    'linkedCompanyGlossaryTermId': linkedCompanyGlossaryTermId,
    'enabled': enabled,
    if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory GlossaryToxicSynonymRule.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'GlossaryToxicSynonymRule doit être un objet JSON.',
      );
    }
    final canonical = (raw['canonicalTerm'] as String?)?.trim() ?? '';
    final id = (raw['id'] as String?)?.trim() ?? '';
    final rule = GlossaryToxicSynonymRule(
      id: id.isEmpty ? 'gg_${canonical.hashCode.abs()}' : id,
      canonicalTerm: canonical.isEmpty ? 'termeCanonique' : canonical,
      canonicalTypeHint: (raw['canonicalTypeHint'] as String?)?.trim() ?? '',
      toxicSynonyms: _stringList(raw['toxicSynonyms']),
      toxicStems: _stringList(raw['toxicStems']),
      allowedCompounds: _stringList(raw['allowedCompounds']),
      matchStrategy: GlossaryMatchStrategy.fromJson(raw['matchStrategy']),
      severity: GlossaryRuleSeverity.fromJson(raw['severity']),
      rationale: (raw['rationale'] as String?)?.trim() ?? '',
      domainTag: (raw['domainTag'] as String?)?.trim() ?? '',
      owner: (raw['owner'] as String?)?.trim() ?? '',
      linkedCompanyGlossaryTermId:
          (raw['linkedCompanyGlossaryTermId'] as String?)?.trim() ?? '',
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : true,
      createdAt: _parseDateTime(raw['createdAt'] ?? raw['created_at']),
      updatedAt: _parseDateTime(raw['updatedAt'] ?? raw['updated_at']),
    );
    rule.validate();
    return rule;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GlossaryToxicSynonymRule &&
          other.id == id &&
          other.canonicalTerm == canonicalTerm &&
          other.canonicalTypeHint == canonicalTypeHint &&
          listEquals(other.toxicSynonyms, toxicSynonyms) &&
          listEquals(other.toxicStems, toxicStems) &&
          listEquals(other.allowedCompounds, allowedCompounds) &&
          other.matchStrategy == matchStrategy &&
          other.severity == severity &&
          other.rationale == rationale &&
          other.domainTag == domainTag &&
          other.owner == owner &&
          other.linkedCompanyGlossaryTermId == linkedCompanyGlossaryTermId &&
          other.enabled == enabled &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    canonicalTerm,
    canonicalTypeHint,
    Object.hashAll(toxicSynonyms),
    Object.hashAll(toxicStems),
    Object.hashAll(allowedCompounds),
    matchStrategy,
    severity,
    rationale,
    domainTag,
    owner,
    linkedCompanyGlossaryTermId,
    enabled,
    createdAt,
    updatedAt,
  );
}

/// Exception légitime autorisant un terme ou homonyme dans un Domaine applicatif
/// ou un Bounded Context précis.
@immutable
class GlossaryContextException {
  /// Construit une exception de contexte immuable.
  GlossaryContextException({
    required this.id,
    required this.termPattern,
    this.ruleId = '*',
    this.domainId = '',
    this.boundedContextId = '',
    this.contextLabel = '',
    this.justification = '',
    this.approvedBy = '',
    DateTime? createdAt,
  }) : createdAt = createdAt?.toUtc();

  /// Identifiant stable de l'exception.
  final String id;

  /// Identifiant de la [GlossaryToxicSynonymRule] concernée, ou `*` pour toute règle.
  final String ruleId;

  /// Terme, synonyme ou identifiant autorisé dans ce contexte (ex. `client`, `unitPrice`).
  final String termPattern;

  /// Identifiant optionnel du `FunctionalDomain` concerné.
  final String domainId;

  /// Identifiant optionnel du `BoundedContextSpec` concerné.
  final String boundedContextId;

  /// Libellé lisible du domaine / Bounded Context (utilisé en affichage et correspondance fallback).
  final String contextLabel;

  /// Justification architecturale documentée de l'exception.
  final String justification;

  /// Architecte ou comité ayant validé l'exception.
  final String approvedBy;

  /// Horodatage UTC de création.
  final DateTime? createdAt;

  /// Vérifie les invariants de l'exception.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'GlossaryContextException.id ne peut pas être vide.',
      );
    }
    if (termPattern.trim().isEmpty) {
      throw const FormatException(
        'GlossaryContextException.termPattern ne peut pas être vide.',
      );
    }
    if (domainId.trim().isEmpty &&
        boundedContextId.trim().isEmpty &&
        contextLabel.trim().isEmpty) {
      throw const FormatException(
        'GlossaryContextException doit cibler un domaine ou un Bounded Context.',
      );
    }
  }

  /// Copie modifiée.
  GlossaryContextException copyWith({
    String? id,
    String? ruleId,
    String? termPattern,
    String? domainId,
    String? boundedContextId,
    String? contextLabel,
    String? justification,
    String? approvedBy,
    DateTime? createdAt,
  }) => GlossaryContextException(
    id: id ?? this.id,
    ruleId: ruleId ?? this.ruleId,
    termPattern: termPattern ?? this.termPattern,
    domainId: domainId ?? this.domainId,
    boundedContextId: boundedContextId ?? this.boundedContextId,
    contextLabel: contextLabel ?? this.contextLabel,
    justification: justification ?? this.justification,
    approvedBy: approvedBy ?? this.approvedBy,
    createdAt: createdAt ?? this.createdAt,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'ruleId': ruleId,
    'termPattern': termPattern,
    'domainId': domainId,
    'boundedContextId': boundedContextId,
    'contextLabel': contextLabel,
    'justification': justification,
    'approvedBy': approvedBy,
    if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory GlossaryContextException.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'GlossaryContextException doit être un objet JSON.',
      );
    }
    final pattern = (raw['termPattern'] as String?)?.trim() ?? '';
    final id = (raw['id'] as String?)?.trim() ?? '';
    final domainId = (raw['domainId'] as String?)?.trim() ?? '';
    final bcId = (raw['boundedContextId'] as String?)?.trim() ?? '';
    final label = (raw['contextLabel'] as String?)?.trim() ?? '';
    final exception = GlossaryContextException(
      id: id.isEmpty ? 'gex_${pattern.hashCode.abs()}' : id,
      ruleId: ((raw['ruleId'] as String?)?.trim().isNotEmpty ?? false)
          ? (raw['ruleId'] as String).trim()
          : '*',
      termPattern: pattern.isEmpty ? '*' : pattern,
      domainId: domainId,
      boundedContextId: bcId,
      contextLabel: label.isEmpty && domainId.isEmpty && bcId.isEmpty
          ? 'Global'
          : label,
      justification: (raw['justification'] as String?)?.trim() ?? '',
      approvedBy: (raw['approvedBy'] as String?)?.trim() ?? '',
      createdAt: _parseDateTime(raw['createdAt'] ?? raw['created_at']),
    );
    exception.validate();
    return exception;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GlossaryContextException &&
          other.id == id &&
          other.ruleId == ruleId &&
          other.termPattern == termPattern &&
          other.domainId == domainId &&
          other.boundedContextId == boundedContextId &&
          other.contextLabel == contextLabel &&
          other.justification == justification &&
          other.approvedBy == approvedBy &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    ruleId,
    termPattern,
    domainId,
    boundedContextId,
    contextLabel,
    justification,
    approvedBy,
    createdAt,
  );
}

/// Catalogue racine de gouvernance du glossaire technique & contrats de service.
@immutable
class GlossaryGovernanceCatalog {
  /// Construit un catalogue de gouvernance immuable.
  GlossaryGovernanceCatalog({
    GlossaryGovernancePolicy? policy,
    List<GlossaryToxicSynonymRule> rules = const <GlossaryToxicSynonymRule>[],
    List<GlossaryContextException> exceptions =
        const <GlossaryContextException>[],
    List<String> dismissedViolationIds = const <String>[],
    DateTime? updatedAt,
  }) : policy = policy ?? GlossaryGovernancePolicy.defaults,
       rules = List<GlossaryToxicSynonymRule>.unmodifiable(rules),
       exceptions = List<GlossaryContextException>.unmodifiable(exceptions),
       dismissedViolationIds = List<String>.unmodifiable(
         _dedupeExactStrings(dismissedViolationIds),
       ),
       updatedAt = updatedAt?.toUtc();

  /// Catalogue vide initial.
  static final GlossaryGovernanceCatalog empty = GlossaryGovernanceCatalog();

  /// Politique globale et options morphologiques.
  final GlossaryGovernancePolicy policy;

  /// Règles canoniques proscrivant les synonymes toxiques.
  final List<GlossaryToxicSynonymRule> rules;

  /// Exceptions légitimes par Domaine ou Bounded Context.
  final List<GlossaryContextException> exceptions;

  /// Identifiants stables des violations explicitement retirées (ignorées) par l'utilisateur.
  final List<String> dismissedViolationIds;

  /// Horodatage UTC de dernière mise à jour.
  final DateTime? updatedAt;

  /// Vrai si la violation [violationId] a été retirée/ignorée par l'utilisateur.
  bool isViolationDismissed(String violationId) =>
      dismissedViolationIds.contains(violationId.trim());

  /// Retourne une copie marquant [violationId] comme retirée/ignorée.
  GlossaryGovernanceCatalog dismissViolation(
    String violationId, {
    DateTime? now,
  }) {
    final trimmed = violationId.trim();
    if (trimmed.isEmpty || dismissedViolationIds.contains(trimmed)) return this;
    return copyWith(
      dismissedViolationIds: <String>[...dismissedViolationIds, trimmed],
      updatedAt: (now ?? DateTime.now()).toUtc(),
    );
  }

  /// Retourne une copie restaurant la violation précédemment retirée [violationId].
  GlossaryGovernanceCatalog restoreDismissedViolation(
    String violationId, {
    DateTime? now,
  }) {
    final trimmed = violationId.trim();
    final next = dismissedViolationIds.where((id) => id != trimmed).toList();
    if (next.length == dismissedViolationIds.length) return this;
    return copyWith(
      dismissedViolationIds: next,
      updatedAt: (now ?? DateTime.now()).toUtc(),
    );
  }

  /// Retourne une copie restaurant toutes les violations retirées.
  GlossaryGovernanceCatalog clearDismissedViolations({DateTime? now}) {
    if (dismissedViolationIds.isEmpty) return this;
    return copyWith(
      dismissedViolationIds: const <String>[],
      updatedAt: (now ?? DateTime.now()).toUtc(),
    );
  }

  /// Vrai si au moins une règle ou une exception est définie.
  bool get hasContent => rules.isNotEmpty || exceptions.isNotEmpty;

  /// Nombre de règles actuellement actives.
  int get activeRulesCount => rules.where((r) => r.enabled).length;

  /// Nombre total de synonymes toxiques et radicaux surveillés par les règles actives.
  int get totalToxicPatternsCount => rules
      .where((r) => r.enabled)
      .fold<int>(
        0,
        (sum, rule) => sum + rule.toxicSynonyms.length + rule.toxicStems.length,
      );

  /// Liste triée des tags/domaines distincts présents dans [rules].
  List<String> get domainTags {
    final set = <String>{
      for (final rule in rules)
        if (rule.domainTag.trim().isNotEmpty) rule.domainTag.trim(),
    };
    final list = set.toList()..sort((a, b) => a.compareTo(b));
    return List<String>.unmodifiable(list);
  }

  /// Recherche une règle par son identifiant.
  GlossaryToxicSynonymRule? findRuleById(String ruleId) {
    for (final rule in rules) {
      if (rule.id == ruleId) return rule;
    }
    return null;
  }

  /// Retourne une copie contenant [rule] insérée ou mise à jour par `id`.
  GlossaryGovernanceCatalog upsertRule(
    GlossaryToxicSynonymRule rule, {
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final list = List<GlossaryToxicSynonymRule>.from(rules);
    final idx = list.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      final prev = list[idx];
      list[idx] = rule.copyWith(
        createdAt: rule.createdAt ?? prev.createdAt ?? timestamp,
        updatedAt: rule.updatedAt ?? timestamp,
      );
    } else {
      list.add(
        rule.copyWith(
          createdAt: rule.createdAt ?? timestamp,
          updatedAt: rule.updatedAt ?? timestamp,
        ),
      );
    }
    return copyWith(rules: list, updatedAt: timestamp);
  }

  /// Retourne une copie sans la règle identifiée par [ruleId].
  GlossaryGovernanceCatalog removeRule(String ruleId, {DateTime? now}) {
    final next = rules.where((r) => r.id != ruleId).toList();
    if (next.length == rules.length) return this;
    final nextExceptions = exceptions
        .where((e) => e.ruleId != ruleId)
        .toList();
    return copyWith(
      rules: next,
      exceptions: nextExceptions,
      updatedAt: (now ?? DateTime.now()).toUtc(),
    );
  }

  /// Retourne une copie contenant [exception] insérée ou mise à jour par `id`.
  GlossaryGovernanceCatalog upsertException(
    GlossaryContextException exception, {
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final list = List<GlossaryContextException>.from(exceptions);
    final idx = list.indexWhere((e) => e.id == exception.id);
    if (idx >= 0) {
      final prev = list[idx];
      list[idx] = exception.copyWith(
        createdAt: exception.createdAt ?? prev.createdAt ?? timestamp,
      );
    } else {
      list.add(exception.copyWith(createdAt: exception.createdAt ?? timestamp));
    }
    return copyWith(exceptions: list, updatedAt: timestamp);
  }

  /// Retourne une copie sans l'exception identifiée par [exceptionId].
  GlossaryGovernanceCatalog removeException(
    String exceptionId, {
    DateTime? now,
  }) {
    final next = exceptions.where((e) => e.id != exceptionId).toList();
    if (next.length == exceptions.length) return this;
    return copyWith(
      exceptions: next,
      updatedAt: (now ?? DateTime.now()).toUtc(),
    );
  }

  /// Valide l'unicité des identifiants et les invariants des règles et exceptions.
  void validate() {
    final ruleIds = <String>{};
    for (final rule in rules) {
      rule.validate();
      if (!ruleIds.add(rule.id)) {
        throw FormatException(
          'Doublon d’identifiant dans GlossaryGovernanceCatalog.rules : ${rule.id}',
        );
      }
    }
    final exceptionIds = <String>{};
    for (final exception in exceptions) {
      exception.validate();
      if (!exceptionIds.add(exception.id)) {
        throw FormatException(
          'Doublon d’identifiant dans GlossaryGovernanceCatalog.exceptions : ${exception.id}',
        );
      }
    }
  }

  /// Copie modifiée.
  GlossaryGovernanceCatalog copyWith({
    GlossaryGovernancePolicy? policy,
    List<GlossaryToxicSynonymRule>? rules,
    List<GlossaryContextException>? exceptions,
    List<String>? dismissedViolationIds,
    DateTime? updatedAt,
  }) => GlossaryGovernanceCatalog(
    policy: policy ?? this.policy,
    rules: rules ?? this.rules,
    exceptions: exceptions ?? this.exceptions,
    dismissedViolationIds:
        dismissedViolationIds ?? this.dismissedViolationIds,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Sérialise le catalogue complet en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'policy': policy.toJson(),
    'rules': <Map<String, Object?>>[for (final rule in rules) rule.toJson()],
    'exceptions': <Map<String, Object?>>[
      for (final ex in exceptions) ex.toJson(),
    ],
    if (dismissedViolationIds.isNotEmpty)
      'dismissedViolationIds': dismissedViolationIds,
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };

  /// Représentation compacte optimisée pour les prompts IA de modélisation.
  Map<String, Object?> toPromptContextJson() => <String, Object?>{
    'enforcementMode': policy.enforcementMode.name,
    'rules': <Map<String, Object?>>[
      for (final rule in rules)
        if (rule.enabled)
          <String, Object?>{
            'canonical': rule.canonicalTerm,
            if (rule.canonicalTypeHint.isNotEmpty)
              'typeHint': rule.canonicalTypeHint,
            if (rule.toxicSynonyms.isNotEmpty)
              'forbiddenSynonyms': rule.toxicSynonyms,
            if (rule.toxicStems.isNotEmpty) 'forbiddenStems': rule.toxicStems,
            if (rule.allowedCompounds.isNotEmpty)
              'allowedCompounds': rule.allowedCompounds,
            if (rule.rationale.isNotEmpty) 'rationale': rule.rationale,
          },
    ],
    if (exceptions.isNotEmpty)
      'boundedContextExceptions': <Map<String, Object?>>[
        for (final ex in exceptions)
          <String, Object?>{
            'term': ex.termPattern,
            'context': ex.contextLabel.isNotEmpty
                ? ex.contextLabel
                : (ex.boundedContextId.isNotEmpty
                      ? ex.boundedContextId
                      : ex.domainId),
            if (ex.justification.isNotEmpty) 'justification': ex.justification,
          },
      ],
  };

  /// Désérialise depuis JSON.
  factory GlossaryGovernanceCatalog.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'GlossaryGovernanceCatalog doit être un objet JSON.',
      );
    }
    final parsedRules = <GlossaryToxicSynonymRule>[
      if (raw['rules'] is List)
        for (final item in raw['rules'] as List)
          GlossaryToxicSynonymRule.fromJson(item),
    ];
    final parsedExceptions = <GlossaryContextException>[
      if (raw['exceptions'] is List)
        for (final item in raw['exceptions'] as List)
          GlossaryContextException.fromJson(item),
    ];
    final catalog = GlossaryGovernanceCatalog(
      policy: GlossaryGovernancePolicy.fromJson(raw['policy']),
      rules: parsedRules,
      exceptions: parsedExceptions,
      dismissedViolationIds: _stringList(raw['dismissedViolationIds']),
      updatedAt: _parseDateTime(raw['updatedAt'] ?? raw['updated_at']),
    );
    catalog.validate();
    return catalog;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GlossaryGovernanceCatalog &&
          other.policy == policy &&
          listEquals(other.rules, rules) &&
          listEquals(other.exceptions, exceptions) &&
          listEquals(other.dismissedViolationIds, dismissedViolationIds) &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    policy,
    Object.hashAll(rules),
    Object.hashAll(exceptions),
    Object.hashAll(dismissedViolationIds),
    updatedAt,
  );
}

List<String> _dedupeExactStrings(List<String> values) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in values) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) continue;
    if (seen.add(trimmed)) {
      result.add(trimmed);
    }
  }
  return result;
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return <String>[
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}

List<String> _dedupeStrings(List<String> values) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in values) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) continue;
    if (seen.add(trimmed.toLowerCase())) {
      result.add(trimmed);
    }
  }
  return result;
}

List<String> _dedupeLowerTokens(List<String> values) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in values) {
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) continue;
    if (seen.add(normalized)) {
      result.add(normalized);
    }
  }
  return result;
}

DateTime? _parseDateTime(Object? raw) {
  if (raw is String && raw.trim().isNotEmpty) {
    return DateTime.tryParse(raw.trim())?.toUtc();
  }
  return null;
}
