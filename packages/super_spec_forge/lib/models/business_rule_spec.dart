/// Modèles immuables des règles de gestion ([BusinessRuleSpec], [BusinessRuleCategory], [BusinessRulePriority]).
///
/// Une règle porte aussi sa « règle détaillée » : spécification Markdown
/// complète, pièces jointes (Excel, Word, images…) et historique du chat IA
/// de rédaction.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart';

import 'spec_stage_chat.dart';

/// Catégorie fonctionnelle d'une règle de gestion.
enum BusinessRuleCategory {
  validation('Validation', 'Contrôle d’intégrité et de cohérence des données'),
  calculation('Calcul', 'Formule, agrégation ou valeur dérivée'),
  stateTransition(
    'Transition d’état',
    'Condition de passage d’un état de cycle de vie à un autre',
  ),
  permission('Habilitation', 'Droits d’accès ou d’action selon le rôle'),
  trigger('Déclencheur', 'Effet automatique suite à un événement métier');

  /// Construit une catégorie de règle de gestion.
  const BusinessRuleCategory(this.label, this.description);

  /// Libellé court affiché.
  final String label;

  /// Description explicative.
  final String description;

  /// Résout une catégorie depuis JSON.
  static BusinessRuleCategory fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      switch (norm) {
        case 'validation':
        case 'constraint':
        case 'contrainte':
          return BusinessRuleCategory.validation;
        case 'calculation':
        case 'calcul':
        case 'formula':
        case 'derived':
          return BusinessRuleCategory.calculation;
        case 'statetransition':
        case 'state_transition':
        case 'transition':
        case 'workflow':
          return BusinessRuleCategory.stateTransition;
        case 'permission':
        case 'authorization':
        case 'habilitation':
        case 'access':
          return BusinessRuleCategory.permission;
        case 'trigger':
        case 'event':
        case 'declencheur':
          return BusinessRuleCategory.trigger;
      }
    }
    return BusinessRuleCategory.validation;
  }
}

/// Criticité d'une règle de gestion.
enum BusinessRulePriority {
  critical('Critique'),
  high('Élevée'),
  medium('Moyenne'),
  low('Faible');

  /// Construit une priorité.
  const BusinessRulePriority(this.label);

  /// Libellé français.
  final String label;

  /// Résout une priorité depuis JSON.
  static BusinessRulePriority fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in BusinessRulePriority.values) {
        if (value.name.toLowerCase() == norm ||
            value.label.toLowerCase() == norm) {
          return value;
        }
      }
    }
    return BusinessRulePriority.high;
  }
}

/// Règle de gestion métier structurée (`Quand / Si / Alors`) rattachée aux objets métiers.
@immutable
class BusinessRuleSpec {
  /// Construit une règle de gestion immuable.
  BusinessRuleSpec({
    required this.id,
    required this.code,
    required this.title,
    this.category = BusinessRuleCategory.validation,
    this.priority = BusinessRulePriority.high,
    this.parentRuleCode = '',
    this.description = '',
    List<String> targetObjectIds = const <String>[],
    List<String> targetAttributes = const <String>[],
    this.trigger = '',
    this.condition = '',
    this.effect = '',
    this.errorMessage = '',
    List<String> examples = const <String>[],
    this.active = true,
    this.detailedSpec = '',
    List<VibeChatAttachment> detailAttachments = const <VibeChatAttachment>[],
    List<SpecChatMessage> detailChatMessages = const <SpecChatMessage>[],
  }) : targetObjectIds = List<String>.unmodifiable(targetObjectIds),
       targetAttributes = List<String>.unmodifiable(targetAttributes),
       examples = List<String>.unmodifiable(examples),
       detailAttachments = List<VibeChatAttachment>.unmodifiable(
         detailAttachments,
       ),
       detailChatMessages = List<SpecChatMessage>.unmodifiable(
         detailChatMessages,
       );

  /// Identifiant technique unique.
  final String id;

  /// Code métier unique (ex. `RG-001`).
  final String code;

  /// Intitulé synthétique de la règle.
  final String title;

  /// Catégorie métier.
  final BusinessRuleCategory category;

  /// Criticité de la règle.
  final BusinessRulePriority priority;

  /// Code de la règle macro parente éventuelle (ex. `RG-001` pour une RG micro rattachée).
  final String parentRuleCode;

  /// Explication métier complète.
  final String description;

  /// Identifiants des [BusinessObjectSpec] concernés.
  final List<String> targetObjectIds;

  /// Noms ou chemins d'attributs concernés (ex. `Commande.montantTotal`).
  final List<String> targetAttributes;

  /// Événement déclencheur (`Quand ...`).
  final String trigger;

  /// Condition d'application (`Si ...`).
  final String condition;

  /// Action, calcul ou blocage appliqué (`Alors ...`).
  final String effect;

  /// Message affiché à l'utilisateur en cas de non-respect (pour une validation/permission).
  final String errorMessage;

  /// Exemples concrets / cas limites illustrant la règle.
  final List<String> examples;

  /// Indique si la règle est active dans le périmètre courant.
  final bool active;

  /// Spécification détaillée de la règle au format Markdown (tableaux,
  /// images `attachment:<nom>`, blocs Mermaid…).
  final String detailedSpec;

  /// Pièces jointes de la règle détaillée (classeurs Excel, documents Word,
  /// images, fichiers texte…), envoyées à l'IA à chaque tour.
  final List<VibeChatAttachment> detailAttachments;

  /// Historique du chat IA de rédaction de la règle détaillée.
  final List<SpecChatMessage> detailChatMessages;

  /// Indique si une règle détaillée (texte ou pièces jointes) est renseignée.
  bool get hasDetail =>
      detailedSpec.trim().isNotEmpty || detailAttachments.isNotEmpty;

  /// Taille maximale d'une pièce jointe binaire conservée dans le JSON.
  static const int maxPersistedAttachmentBytes =
      VibeChatAttachment.maxFileSizeBytes;

  /// Vérifie les invariants de la règle.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('BusinessRuleSpec.id ne peut pas être vide.');
    }
    if (title.trim().isEmpty) {
      throw const FormatException(
        'BusinessRuleSpec.title ne peut pas être vide.',
      );
    }
  }

  /// Copie modifiée.
  BusinessRuleSpec copyWith({
    String? id,
    String? code,
    String? title,
    BusinessRuleCategory? category,
    BusinessRulePriority? priority,
    String? parentRuleCode,
    String? description,
    List<String>? targetObjectIds,
    List<String>? targetAttributes,
    String? trigger,
    String? condition,
    String? effect,
    String? errorMessage,
    List<String>? examples,
    bool? active,
    String? detailedSpec,
    List<VibeChatAttachment>? detailAttachments,
    List<SpecChatMessage>? detailChatMessages,
  }) => BusinessRuleSpec(
    id: id ?? this.id,
    code: code ?? this.code,
    title: title ?? this.title,
    category: category ?? this.category,
    priority: priority ?? this.priority,
    parentRuleCode: parentRuleCode ?? this.parentRuleCode,
    description: description ?? this.description,
    targetObjectIds: targetObjectIds ?? this.targetObjectIds,
    targetAttributes: targetAttributes ?? this.targetAttributes,
    trigger: trigger ?? this.trigger,
    condition: condition ?? this.condition,
    effect: effect ?? this.effect,
    errorMessage: errorMessage ?? this.errorMessage,
    examples: examples ?? this.examples,
    active: active ?? this.active,
    detailedSpec: detailedSpec ?? this.detailedSpec,
    detailAttachments: detailAttachments ?? this.detailAttachments,
    detailChatMessages: detailChatMessages ?? this.detailChatMessages,
  );

  /// Retourne cette règle enrichie des champs de règle détaillée de [source]
  /// (texte détaillé conservé si celui de la règle courante est vide).
  BusinessRuleSpec withDetailFrom(BusinessRuleSpec source) => copyWith(
    detailedSpec: detailedSpec.trim().isEmpty
        ? source.detailedSpec
        : detailedSpec,
    detailAttachments: detailAttachments.isEmpty
        ? source.detailAttachments
        : detailAttachments,
    detailChatMessages: detailChatMessages.isEmpty
        ? source.detailChatMessages
        : detailChatMessages,
  );

  /// Sérialise la règle en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'code': code,
    'title': title,
    'category': category.name,
    'priority': priority.name,
    if (parentRuleCode.isNotEmpty) 'parentRuleCode': parentRuleCode,
    'description': description,
    'targetObjectIds': targetObjectIds,
    'targetAttributes': targetAttributes,
    'trigger': trigger,
    'condition': condition,
    'effect': effect,
    'errorMessage': errorMessage,
    'examples': examples,
    'active': active,
    if (detailedSpec.isNotEmpty) 'detailedSpec': detailedSpec,
    if (detailAttachments.isNotEmpty)
      'detailAttachments': [
        for (final a in detailAttachments) _attachmentToJson(a),
      ],
    if (detailChatMessages.isNotEmpty)
      'detailChatMessages': [for (final m in detailChatMessages) m.toJson()],
  };

  /// Vue compacte destinée aux prompts et outils IA : sans historique de chat
  /// ni contenu binaire, règle détaillée tronquée à [maxDetailChars].
  Map<String, Object?> toAiJson({int maxDetailChars = 4000}) {
    final json = toJson()
      ..remove('detailAttachments')
      ..remove('detailChatMessages')
      ..remove('detailedSpec');
    final detail = detailedSpec.trim();
    if (detail.isNotEmpty) {
      json['detailedSpec'] = detail.length <= maxDetailChars
          ? detail
          : '${detail.substring(0, maxDetailChars)}\n…(règle détaillée tronquée)';
    }
    if (detailAttachments.isNotEmpty) {
      json['detailAttachments'] = [for (final a in detailAttachments) a.name];
    }
    return json;
  }

  /// Désérialise une règle depuis JSON.
  factory BusinessRuleSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('BusinessRuleSpec doit être un objet JSON.');
    }
    final title = (raw['title'] as String?)?.trim() ?? '';
    final id = (raw['id'] as String?)?.trim() ?? '';
    final code = (raw['code'] as String?)?.trim() ?? '';
    final rule = BusinessRuleSpec(
      id: id.isEmpty ? 'rule_${title.hashCode.abs()}' : id,
      code: code.isEmpty ? 'RG' : code,
      title: title.isEmpty ? 'Règle de gestion' : title,
      category: BusinessRuleCategory.fromJson(raw['category']),
      priority: BusinessRulePriority.fromJson(raw['priority']),
      parentRuleCode: (raw['parentRuleCode'] as String?)?.trim() ?? '',
      description: (raw['description'] as String?)?.trim() ?? '',
      targetObjectIds: _stringList(raw['targetObjectIds']),
      targetAttributes: _stringList(raw['targetAttributes']),
      trigger: (raw['trigger'] as String?)?.trim() ?? '',
      condition: (raw['condition'] as String?)?.trim() ?? '',
      effect: (raw['effect'] as String?)?.trim() ?? '',
      errorMessage: (raw['errorMessage'] as String?)?.trim() ?? '',
      examples: _stringList(raw['examples']),
      active: raw['active'] is bool ? raw['active'] as bool : true,
      detailedSpec: raw['detailedSpec'] is String
          ? raw['detailedSpec'] as String
          : '',
      detailAttachments: [
        if (raw['detailAttachments'] case final List items)
          for (final item in items)
            if (SpecChatMessage.attachmentFromJson(item)
                case final VibeChatAttachment parsed)
              _restoreAttachmentBytes(parsed, item),
      ],
      detailChatMessages: [
        if (raw['detailChatMessages'] case final List items)
          for (final item in items)
            if (item is Map) SpecChatMessage.fromJson(item),
      ],
    );
    rule.validate();
    return rule;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BusinessRuleSpec &&
          other.id == id &&
          other.code == code &&
          other.title == title &&
          other.category == category &&
          other.priority == priority &&
          other.parentRuleCode == parentRuleCode &&
          other.description == description &&
          listEquals(other.targetObjectIds, targetObjectIds) &&
          listEquals(other.targetAttributes, targetAttributes) &&
          other.trigger == trigger &&
          other.condition == condition &&
          other.effect == effect &&
          other.errorMessage == errorMessage &&
          listEquals(other.examples, examples) &&
          other.active == active &&
          other.detailedSpec == detailedSpec &&
          _attachmentsEqual(other.detailAttachments, detailAttachments) &&
          listEquals(other.detailChatMessages, detailChatMessages);

  @override
  int get hashCode => Object.hash(
    id,
    code,
    title,
    category,
    priority,
    parentRuleCode,
    description,
    Object.hashAll(targetObjectIds),
    Object.hashAll(targetAttributes),
    trigger,
    condition,
    effect,
    errorMessage,
    Object.hashAll(examples),
    active,
    detailedSpec,
    detailAttachments.length,
    Object.hashAll(detailChatMessages),
  );

  /// Sérialise une pièce jointe en conservant les octets d'origine (jusqu'à
  /// [maxPersistedAttachmentBytes]) : les classeurs Excel et documents Word
  /// gardent ainsi leur fichier source en plus du texte extrait.
  static Map<String, Object?> _attachmentToJson(VibeChatAttachment a) {
    final json = SpecChatMessage.attachmentToJson(a);
    final isConvertedBinary =
        a.textContent != null && !_isTextualMime(a.mimeType);
    if ((a.textContent == null || isConvertedBinary) &&
        a.bytes.isNotEmpty &&
        a.bytes.length <= maxPersistedAttachmentBytes) {
      json['bytesBase64'] = base64Encode(a.bytes);
    }
    return json;
  }

  static VibeChatAttachment _restoreAttachmentBytes(
    VibeChatAttachment parsed,
    Object? raw,
  ) {
    if (raw is! Map || parsed.textContent == null) return parsed;
    final encoded = raw['bytesBase64'];
    if (encoded is! String || encoded.isEmpty) return parsed;
    try {
      return VibeChatAttachment(
        name: parsed.name,
        mimeType: parsed.mimeType,
        bytes: Uint8List.fromList(base64Decode(encoded)),
        textContent: parsed.textContent,
        path: parsed.path,
      );
    } on FormatException {
      return parsed;
    }
  }

  static bool _isTextualMime(String mime) =>
      mime.startsWith('text/') ||
      mime == 'application/json' ||
      mime == 'application/xml' ||
      mime == 'image/svg+xml';

  static bool _attachmentsEqual(
    List<VibeChatAttachment> a,
    List<VibeChatAttachment> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].name != b[i].name ||
          a[i].mimeType != b[i].mimeType ||
          a[i].textContent != b[i].textContent ||
          a[i].bytes.length != b[i].bytes.length) {
        return false;
      }
    }
    return true;
  }
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return [
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}
