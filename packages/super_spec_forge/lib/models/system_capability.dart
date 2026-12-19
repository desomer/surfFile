/// Modèles immuables des Capabilities et Sous-capabilities portées par un
/// système ou service ([SystemCapability], [SystemSubCapability]) ainsi que
/// les modèles de propositions de découverte IA ([CapabilityProposal]).
library;

import 'package:flutter/foundation.dart';

final RegExp _capabilityCodePattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

void _validateCapabilityCode(String code, String field) {
  if (code.length < 2 ||
      code.length > 64 ||
      !_capabilityCodePattern.hasMatch(code)) {
    throw FormatException(
      '$field doit être en kebab-case (2 à 64 caractères).',
    );
  }
}

List<String> _normalizeIdList(Iterable<String> ids) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in ids) {
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty && seen.add(trimmed)) {
      result.add(trimmed);
    }
  }
  return List<String>.unmodifiable(result);
}

List<String> _parseStringListField(Object? raw) {
  if (raw is! List) return const <String>[];
  return <String>[
    for (final entry in raw)
      if (entry is String && entry.trim().isNotEmpty) entry.trim(),
  ];
}

/// Classification stratégique DDD / Capability Mapping d'une capability.
enum CapabilityStrategicType {
  /// Capacité cœur métier différenciante.
  core('Core', 'Cœur métier différenciant'),

  /// Capacité de support métier spécifique à l'organisation.
  supporting('Supporting', 'Support métier spécifique'),

  /// Capacité générique / commodité pouvant être achetée ou mutualisée.
  generic('Generic', 'Générique / commodité');

  /// Construit une classification stratégique.
  const CapabilityStrategicType(this.label, this.description);

  /// Libellé court affiché dans les badges et filtres.
  final String label;

  /// Description fonctionnelle de la classification.
  final String description;

  /// Désérialise une classification stratégique ([defaultValue] si absente).
  static CapabilityStrategicType fromJson(
    Object? raw, {
    CapabilityStrategicType defaultValue = CapabilityStrategicType.core,
  }) {
    if (raw == null) return defaultValue;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return defaultValue;
      for (final value in values) {
        if (trimmed == value.name) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
      switch (norm) {
        case 'core':
        case 'coeur':
        case 'cœur':
        case 'core_domain':
        case 'coeur_metier':
          return CapabilityStrategicType.core;
        case 'supporting':
        case 'support':
        case 'supporting_domain':
          return CapabilityStrategicType.supporting;
        case 'generic':
        case 'generique':
        case 'générique':
        case 'commodity':
        case 'commodite':
          return CapabilityStrategicType.generic;
      }
    }
    throw FormatException('Type stratégique de capability inconnu : $raw');
  }
}

/// Niveau de maturité / cycle de vie d'une capability ou sous-capability.
enum CapabilityMaturity {
  /// Capacité cible à concevoir ou construire.
  target('Cible', 'Cible', 'À construire / cible'),

  /// Capacité existante en production.
  existing('Existante', 'Existante', 'En production / opérationnelle'),

  /// Capacité existante en cours de refonte ou d'enrichissement.
  evolving('En évolution', 'Évolution', 'En cours de refonte ou d’enrichissement'),

  /// Capacité en fin de vie dont le remplacement est prévu.
  decommissioning(
    'À décommissionner',
    'Décom.',
    'En fin de vie / remplacement prévu',
  );

  /// Construit un niveau de maturité.
  const CapabilityMaturity(this.label, this.shortLabel, this.description);

  /// Libellé complet affiché dans les formulaires et filtres.
  final String label;

  /// Libellé compact affiché dans les badges.
  final String shortLabel;

  /// Description détaillée du statut de maturité.
  final String description;

  /// Désérialise un niveau de maturité (`target` par défaut si absent).
  static CapabilityMaturity fromJson(Object? raw) {
    if (raw == null) return CapabilityMaturity.target;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return CapabilityMaturity.target;
      for (final value in values) {
        if (trimmed == value.name) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
      switch (norm) {
        case 'target':
        case 'cible':
        case 'planned':
        case 'to_build':
        case 'a_construire':
          return CapabilityMaturity.target;
        case 'existing':
        case 'existante':
        case 'live':
        case 'production':
        case 'active':
          return CapabilityMaturity.existing;
        case 'evolving':
        case 'en_evolution':
        case 'en_évolution':
        case 'evolution':
        case 'in_progress':
          return CapabilityMaturity.evolving;
        case 'decommissioning':
        case 'decommission':
        case 'deprecated':
        case 'retiring':
        case 'a_decommissionner':
        case 'à_décommissionner':
          return CapabilityMaturity.decommissioning;
      }
    }
    throw FormatException('Maturité de capability inconnue : $raw');
  }
}

/// Sous-capability métier ou technique rattachée à une [SystemCapability].
@immutable
class SystemSubCapability {
  /// Crée une sous-capability.
  SystemSubCapability({
    required this.id,
    required this.code,
    required this.name,
    this.description = '',
    this.strategicType = CapabilityStrategicType.supporting,
    this.maturity = CapabilityMaturity.target,
    this.owner = '',
    List<String> linkedSystemIds = const <String>[],
    List<String> linkedBusinessRuleIds = const <String>[],
    List<String> linkedUseCaseIds = const <String>[],
    this.isActive = true,
  }) : linkedSystemIds = _normalizeIdList(linkedSystemIds),
       linkedBusinessRuleIds = _normalizeIdList(linkedBusinessRuleIds),
       linkedUseCaseIds = _normalizeIdList(linkedUseCaseIds);

  /// Identifiant technique unique au sein de la capability parente.
  final String id;

  /// Code canonique en kebab-case, unique au sein de la capability parente.
  final String code;

  /// Nom affiché.
  final String name;

  /// Description détaillée de la responsabilité couverte.
  final String description;

  /// Classification stratégique DDD (`Core`, `Supporting`, `Generic`).
  final CapabilityStrategicType strategicType;

  /// Maturité / cycle de vie.
  final CapabilityMaturity maturity;

  /// Responsable ou équipe métier / produit propriétaire.
  final String owner;

  /// Identifiants des systèmes/services du domaine collaborant à cette sous-capability.
  final List<String> linkedSystemIds;

  /// Identifiants des règles de gestion ([BusinessRuleSpec.id]) liées à cette sous-capability.
  final List<String> linkedBusinessRuleIds;

  /// Identifiants des Use Cases Design ([ApplicationUseCaseSpec.id]) liés à cette sous-capability.
  final List<String> linkedUseCaseIds;

  /// Indique si cette sous-capability est active.
  final bool isActive;

  /// Vérifie les invariants de la sous-capability.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de sous-capability requis.');
    }
    _validateCapabilityCode(code, 'SystemSubCapability.code');
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom de la sous-capability doit contenir 2 à 255 caractères.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description de la sous-capability dépasse 2000 caractères.',
      );
    }
    if (owner.length > 255) {
      throw const FormatException(
        'Le responsable (owner) de la sous-capability dépasse 255 caractères.',
      );
    }
  }

  /// Copie modifiée.
  SystemSubCapability copyWith({
    String? id,
    String? code,
    String? name,
    String? description,
    CapabilityStrategicType? strategicType,
    CapabilityMaturity? maturity,
    String? owner,
    List<String>? linkedSystemIds,
    List<String>? linkedBusinessRuleIds,
    List<String>? linkedUseCaseIds,
    bool? isActive,
  }) => SystemSubCapability(
    id: id ?? this.id,
    code: code ?? this.code,
    name: name ?? this.name,
    description: description ?? this.description,
    strategicType: strategicType ?? this.strategicType,
    maturity: maturity ?? this.maturity,
    owner: owner ?? this.owner,
    linkedSystemIds: linkedSystemIds ?? this.linkedSystemIds,
    linkedBusinessRuleIds:
        linkedBusinessRuleIds ?? this.linkedBusinessRuleIds,
    linkedUseCaseIds: linkedUseCaseIds ?? this.linkedUseCaseIds,
    isActive: isActive ?? this.isActive,
  );

  /// Sérialise la sous-capability en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'code': code,
    'name': name,
    'description': description,
    'strategicType': strategicType.name,
    'maturity': maturity.name,
    if (owner.trim().isNotEmpty) 'owner': owner.trim(),
    if (linkedSystemIds.isNotEmpty) 'linkedSystemIds': linkedSystemIds,
    if (linkedBusinessRuleIds.isNotEmpty)
      'linkedBusinessRuleIds': linkedBusinessRuleIds,
    if (linkedUseCaseIds.isNotEmpty) 'linkedUseCaseIds': linkedUseCaseIds,
    'isActive': isActive,
  };

  /// Désérialise et valide une sous-capability.
  factory SystemSubCapability.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Sous-capability invalide.');
    }
    final item = SystemSubCapability(
      id: (raw['id'] as String? ?? '').trim(),
      code: (raw['code'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      strategicType: CapabilityStrategicType.fromJson(
        raw['strategicType'],
        defaultValue: CapabilityStrategicType.supporting,
      ),
      maturity: CapabilityMaturity.fromJson(raw['maturity']),
      owner: (raw['owner'] as String? ?? '').trim(),
      linkedSystemIds: _parseStringListField(raw['linkedSystemIds']),
      linkedBusinessRuleIds: _parseStringListField(
        raw['linkedBusinessRuleIds'],
      ),
      linkedUseCaseIds: _parseStringListField(raw['linkedUseCaseIds']),
      isActive: raw['isActive'] as bool? ?? true,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SystemSubCapability &&
          other.id == id &&
          other.code == code &&
          other.name == name &&
          other.description == description &&
          other.strategicType == strategicType &&
          other.maturity == maturity &&
          other.owner == owner &&
          listEquals(other.linkedSystemIds, linkedSystemIds) &&
          listEquals(other.linkedBusinessRuleIds, linkedBusinessRuleIds) &&
          listEquals(other.linkedUseCaseIds, linkedUseCaseIds) &&
          other.isActive == isActive;

  @override
  int get hashCode => Object.hash(
    id,
    code,
    name,
    description,
    strategicType,
    maturity,
    owner,
    Object.hashAll(linkedSystemIds),
    Object.hashAll(linkedBusinessRuleIds),
    Object.hashAll(linkedUseCaseIds),
    isActive,
  );
}

/// Capability métier ou technique portée par un système/service ([Microservice]).
@immutable
class SystemCapability {
  /// Crée une capability.
  SystemCapability({
    required this.id,
    required this.code,
    required this.name,
    this.description = '',
    this.strategicType = CapabilityStrategicType.core,
    this.maturity = CapabilityMaturity.target,
    this.owner = '',
    List<String> linkedSystemIds = const <String>[],
    List<String> linkedBusinessRuleIds = const <String>[],
    List<String> linkedUseCaseIds = const <String>[],
    List<SystemSubCapability> subCapabilities = const <SystemSubCapability>[],
    this.isActive = true,
  }) : linkedSystemIds = _normalizeIdList(linkedSystemIds),
       linkedBusinessRuleIds = _normalizeIdList(linkedBusinessRuleIds),
       linkedUseCaseIds = _normalizeIdList(linkedUseCaseIds),
       subCapabilities = List<SystemSubCapability>.unmodifiable(
         subCapabilities,
       );

  /// Identifiant technique unique au sein du système/service.
  final String id;

  /// Code canonique en kebab-case, unique au sein du système/service.
  final String code;

  /// Nom affiché de la capability.
  final String name;

  /// Description métier/technique de la capability.
  final String description;

  /// Classification stratégique DDD (`Core`, `Supporting`, `Generic`).
  final CapabilityStrategicType strategicType;

  /// Maturité / cycle de vie.
  final CapabilityMaturity maturity;

  /// Responsable ou équipe métier / produit propriétaire.
  final String owner;

  /// Identifiants des systèmes/services du domaine collaborant à cette capability.
  final List<String> linkedSystemIds;

  /// Identifiants des règles de gestion ([BusinessRuleSpec.id]) liées directement
  /// à cette capability (utilisé principalement lorsqu'elle n'a pas de sous-fonctions L2).
  final List<String> linkedBusinessRuleIds;

  /// Identifiants des Use Cases Design ([ApplicationUseCaseSpec.id]) liés directement
  /// à cette capability (utilisé principalement lorsqu'elle n'a pas de sous-fonctions L2).
  final List<String> linkedUseCaseIds;

  /// Sous-capabilities rattachées à cette capability.
  final List<SystemSubCapability> subCapabilities;

  /// Indique si cette capability est active.
  final bool isActive;

  /// Vrai si cette capability possède au moins une sous-fonction (L2).
  bool get hasSubCapabilities => subCapabilities.isNotEmpty;

  /// Identifiants de règles de gestion agrégés (liens directs + liens des sous-fonctions L2).
  List<String> get aggregatedBusinessRuleIds => _normalizeIdList(<String>[
    ...linkedBusinessRuleIds,
    for (final sub in subCapabilities) ...sub.linkedBusinessRuleIds,
  ]);

  /// Identifiants de Use Cases agrégés (liens directs + liens des sous-fonctions L2).
  List<String> get aggregatedUseCaseIds => _normalizeIdList(<String>[
    ...linkedUseCaseIds,
    for (final sub in subCapabilities) ...sub.linkedUseCaseIds,
  ]);

  /// Vérifie les invariants de la capability et de ses sous-capabilities.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de capability requis.');
    }
    _validateCapabilityCode(code, 'SystemCapability.code');
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom de la capability doit contenir 2 à 255 caractères.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description de la capability dépasse 2000 caractères.',
      );
    }
    if (owner.length > 255) {
      throw const FormatException(
        'Le responsable (owner) de la capability dépasse 255 caractères.',
      );
    }
    final subIds = <String>{};
    final subCodes = <String>{};
    for (final sub in subCapabilities) {
      sub.validate();
      if (!subIds.add(sub.id)) {
        throw FormatException(
          'Identifiant de sous-capability dupliqué dans $code : ${sub.id}',
        );
      }
      if (!subCodes.add(sub.code.toLowerCase())) {
        throw FormatException(
          'Code de sous-capability dupliqué dans $code : ${sub.code}',
        );
      }
    }
  }

  /// Copie modifiée.
  SystemCapability copyWith({
    String? id,
    String? code,
    String? name,
    String? description,
    CapabilityStrategicType? strategicType,
    CapabilityMaturity? maturity,
    String? owner,
    List<String>? linkedSystemIds,
    List<String>? linkedBusinessRuleIds,
    List<String>? linkedUseCaseIds,
    List<SystemSubCapability>? subCapabilities,
    bool? isActive,
  }) => SystemCapability(
    id: id ?? this.id,
    code: code ?? this.code,
    name: name ?? this.name,
    description: description ?? this.description,
    strategicType: strategicType ?? this.strategicType,
    maturity: maturity ?? this.maturity,
    owner: owner ?? this.owner,
    linkedSystemIds: linkedSystemIds ?? this.linkedSystemIds,
    linkedBusinessRuleIds:
        linkedBusinessRuleIds ?? this.linkedBusinessRuleIds,
    linkedUseCaseIds: linkedUseCaseIds ?? this.linkedUseCaseIds,
    subCapabilities: subCapabilities ?? this.subCapabilities,
    isActive: isActive ?? this.isActive,
  );

  /// Sérialise la capability en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'code': code,
    'name': name,
    'description': description,
    'strategicType': strategicType.name,
    'maturity': maturity.name,
    if (owner.trim().isNotEmpty) 'owner': owner.trim(),
    if (linkedSystemIds.isNotEmpty) 'linkedSystemIds': linkedSystemIds,
    if (linkedBusinessRuleIds.isNotEmpty)
      'linkedBusinessRuleIds': linkedBusinessRuleIds,
    if (linkedUseCaseIds.isNotEmpty) 'linkedUseCaseIds': linkedUseCaseIds,
    if (subCapabilities.isNotEmpty)
      'subCapabilities': [for (final sub in subCapabilities) sub.toJson()],
    'isActive': isActive,
  };

  /// Désérialise et valide une capability.
  factory SystemCapability.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Capability invalide.');
    }
    final rawSubs = raw['subCapabilities'];
    if (rawSubs != null && rawSubs is! List) {
      throw const FormatException('Liste de sous-capabilities invalide.');
    }
    final item = SystemCapability(
      id: (raw['id'] as String? ?? '').trim(),
      code: (raw['code'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      strategicType: CapabilityStrategicType.fromJson(
        raw['strategicType'],
        defaultValue: CapabilityStrategicType.core,
      ),
      maturity: CapabilityMaturity.fromJson(raw['maturity']),
      owner: (raw['owner'] as String? ?? '').trim(),
      linkedSystemIds: _parseStringListField(raw['linkedSystemIds']),
      linkedBusinessRuleIds: _parseStringListField(
        raw['linkedBusinessRuleIds'],
      ),
      linkedUseCaseIds: _parseStringListField(raw['linkedUseCaseIds']),
      subCapabilities: rawSubs is List
          ? <SystemSubCapability>[
              for (final sub in rawSubs) SystemSubCapability.fromJson(sub),
            ]
          : const <SystemSubCapability>[],
      isActive: raw['isActive'] as bool? ?? true,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SystemCapability &&
          other.id == id &&
          other.code == code &&
          other.name == name &&
          other.description == description &&
          other.strategicType == strategicType &&
          other.maturity == maturity &&
          other.owner == owner &&
          listEquals(other.linkedSystemIds, linkedSystemIds) &&
          listEquals(other.linkedBusinessRuleIds, linkedBusinessRuleIds) &&
          listEquals(other.linkedUseCaseIds, linkedUseCaseIds) &&
          listEquals(other.subCapabilities, subCapabilities) &&
          other.isActive == isActive;

  @override
  int get hashCode => Object.hash(
    id,
    code,
    name,
    description,
    strategicType,
    maturity,
    owner,
    Object.hashAll(linkedSystemIds),
    Object.hashAll(linkedBusinessRuleIds),
    Object.hashAll(linkedUseCaseIds),
    Object.hashAll(subCapabilities),
    isActive,
  );
}

/// Nature d'une proposition IA par rapport à l'existant du système/service.
enum CapabilityProposalAction {
  /// Nouvelle capability ou sous-capability à créer.
  create('Nouveau'),

  /// Capability ou sous-capability existante à enrichir / mettre à jour.
  update('Mise à jour');

  /// Construit un type d'action de proposition.
  const CapabilityProposalAction(this.label);

  /// Libellé affiché sur le badge de la modale de proposition IA.
  final String label;
}

/// Proposition IA pour une sous-capability avant validation utilisateur.
@immutable
class SubCapabilityProposal {
  /// Crée une proposition de sous-capability.
  const SubCapabilityProposal({
    required this.subCapability,
    required this.action,
    this.rationale = '',
  });

  /// Sous-capability normalisée prête à être insérée ou fusionnée.
  final SystemSubCapability subCapability;

  /// Indique s'il s'agit d'une création ou d'une mise à jour.
  final CapabilityProposalAction action;

  /// Justification métier/architecturale fournie par l'IA.
  final String rationale;
}

/// Proposition IA pour une capability (et ses sous-capabilities) avant validation.
@immutable
class CapabilityProposal {
  /// Crée une proposition de capability.
  CapabilityProposal({
    required this.capability,
    required this.action,
    this.rationale = '',
    List<SubCapabilityProposal> subCapabilityProposals =
        const <SubCapabilityProposal>[],
  }) : subCapabilityProposals = List<SubCapabilityProposal>.unmodifiable(
         subCapabilityProposals,
       );

  /// Capability normalisée prête à être insérée ou fusionnée.
  final SystemCapability capability;

  /// Indique s'il s'agit d'une création ou d'une mise à jour.
  final CapabilityProposalAction action;

  /// Justification métier/architecturale fournie par l'IA.
  final String rationale;

  /// Propositions de sous-capabilities rattachées.
  final List<SubCapabilityProposal> subCapabilityProposals;
}

/// Résultat complet d'une découverte IA de capabilities/sous-capabilities.
@immutable
class CapabilityDiscoveryResult {
  /// Crée un résultat de découverte IA.
  CapabilityDiscoveryResult({
    required this.message,
    List<CapabilityProposal> proposals = const <CapabilityProposal>[],
    this.parentCapabilityId,
  }) : proposals = List<CapabilityProposal>.unmodifiable(proposals);

  /// Synthèse explicative renvoyée par l'IA.
  final String message;

  /// Propositions sélectionnables à présenter à l'utilisateur.
  final List<CapabilityProposal> proposals;

  /// Identifiant de la capability parente si la découverte portait uniquement
  /// sur des sous-capabilities d'une capability existante.
  final String? parentCapabilityId;
}
