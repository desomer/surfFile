/// Modèles immuables du contrat d'échange Spec ↔ NoCode (`SpecBridge`)
/// entre `super_spec_forge` et `super_designer` / `super_container_layout`.
///
/// Définit le manifeste racine ([SpecBridgeManifest]), les contrats de
/// repositories et schémas JSON ([SpecBridgeRepositorySpec]), les fiches de
/// pages individuelles ([SpecBridgePageSpec]) ainsi que le bundle complet
/// chargé depuis un dossier dédié ([SpecBridgeBundle]).
library;

import 'dart:convert';
import 'package:super_container_layout/services/platform/platform_io.dart';

import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;

import '../../services/appearance/appearance_codec.dart';
import '../../services/pages/editor_page_graph.dart';
import '../../theme/default_appearance.dart';
import '../editor_page_config.dart';
import '../state_machines/state_machine_models.dart';

final RegExp _safeSlugPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,79}$');
final RegExp _windowsReservedName = RegExp(
  r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$',
  caseSensitive: false,
);
final RegExp _safeAliasPattern = RegExp(r'^[a-zA-Z_][a-zA-Z0-9_-]{0,63}$');

/// Vérifie qu'un identifiant de dossier/slug est sûr sur Windows et POSIX.
bool isValidSpecBridgeSlug(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || !_safeSlugPattern.hasMatch(trimmed)) return false;
  return !_windowsReservedName.hasMatch(trimmed);
}

/// Calcule une empreinte FNV-1a 64 bits hexadécimale déterministe pour [content].
String computeSpecBridgeFingerprint(String content) {
  final bytes = utf8.encode(content);
  var hash = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask = (BigInt.one << 64) - BigInt.one;
  for (final byte in bytes) {
    hash = ((hash ^ BigInt.from(byte)) * prime) & mask;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

/// Normalise un objet JSON arbitraire pour comparaison et empreinte stables.
Object? _canonicalizeJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return <String, Object?>{
      for (final key in keys) key: _canonicalizeJson(value[key]),
    };
  }
  if (value is List) {
    return <Object?>[for (final item in value) _canonicalizeJson(item)];
  }
  return value;
}

/// Calcule une empreinte déterministe pour une structure JSON.
String computeSpecBridgeJsonFingerprint(Object? jsonValue) =>
    computeSpecBridgeFingerprint(jsonEncode(_canonicalizeJson(jsonValue)));

Map<String, Object?> _freezeJsonMap(Map<String, Object?> source) =>
    Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final entry in source.entries)
        entry.key: _freezeJsonValue(entry.value),
    });

Object? _freezeJsonValue(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final entry in value.entries)
        entry.key.toString(): _freezeJsonValue(entry.value),
    });
  }
  if (value is List) {
    return List<Object?>.unmodifiable(<Object?>[
      for (final item in value) _freezeJsonValue(item),
    ]);
  }
  return value;
}

bool _deepJsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) ||
          !_deepJsonEquals(entry.value, b[entry.key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepJsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

int _deepJsonHash(Object? value) {
  if (value is Map) {
    return Object.hashAllUnordered(<int>[
      for (final entry in value.entries)
        Object.hash(entry.key, _deepJsonHash(entry.value)),
    ]);
  }
  if (value is List) {
    return Object.hashAll(<int>[for (final item in value) _deepJsonHash(item)]);
  }
  return value.hashCode;
}

List<String> _parseStringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return List<String>.unmodifiable(<String>[
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ]);
}

void _validateSafeRelativePath(String path, String field) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return;
  if (trimmed.startsWith('/') ||
      trimmed.startsWith(r'\') ||
      RegExp(r'^[A-Za-z]:').hasMatch(trimmed)) {
    throw FormatException('$field doit être un chemin relatif sûr : $path');
  }
  final segments = trimmed.split(RegExp(r'[/\\]+'));
  for (final seg in segments) {
    if (seg.isEmpty || seg == '.' || seg == '..') {
      throw FormatException(
        '$field contient un segment de chemin interdit : $path',
      );
    }
  }
}

/// Rôle d'un repository lié à une page dans le pont Spec ↔ NoCode.
enum SpecBridgeRepositoryRole {
  /// Repository principal affiché ou édité par la page.
  primary('Principal'),

  /// Repository secondaire (détail, sous-collection, bloc latéral).
  secondary('Secondaire'),

  /// Repository de référence / liste déroulante (lookup).
  lookup('Référentiel');

  /// Crée un rôle de liaison de repository.
  const SpecBridgeRepositoryRole(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Décode le rôle depuis JSON.
  static SpecBridgeRepositoryRole fromJson(Object? raw) {
    if (raw is String) {
      for (final value in values) {
        if (value.name == raw.trim()) return value;
      }
    }
    return SpecBridgeRepositoryRole.secondary;
  }
}

/// Définition d'un shell de navigation exporté dans le manifeste.
@immutable
class SpecBridgeShellEntry {
  /// Crée une entrée de shell.
  SpecBridgeShellEntry({
    required String id,
    required String name,
    this.pattern = '',
    this.isRootShell = false,
    this.description = '',
    this.hasAppBar,
    this.hasBreadcrumbs,
    this.hasGlobalSearch,
    this.hasSidebarStart,
    this.sidebarStartWidth,
    this.hasSidebarEnd,
    this.sidebarEndWidth,
    this.hasDrawer,
    this.hasEndDrawer,
    this.hasBottomNavigationBar,
    this.hasFloatingActionButton,
    this.hasBottomSheet,
    this.headerSpan = '',
    this.responsiveSidebarToDrawer,
    this.bodyMode = '',
  }) : id = id.trim(),
       name = name.trim();

  /// Identifiant stable du shell (`EditorShellConfig.id`).
  final String id;

  /// Nom lisible du shell.
  final String name;

  /// Pattern indicatif de navigation (ex. `navigationRail`, `sidebar`, `tabs`, `topBar`, `minimal`).
  final String pattern;

  /// Indique si ce shell enveloppe également la route racine `'/'`.
  final bool isRootShell;

  /// Description fonctionnelle optionnelle du cadre applicatif.
  final String description;

  /// Indique si la région `appBar` est activée sur le `SuperScaffold` du shell.
  final bool? hasAppBar;

  /// Indique si un fil d'Ariane contextuel est prévu dans le shell.
  final bool? hasBreadcrumbs;

  /// Indique si une recherche globale transversale est prévue dans le shell.
  final bool? hasGlobalSearch;

  /// Indique si la région `sidebarStart` est activée sur le `SuperScaffold` du shell.
  final bool? hasSidebarStart;

  /// Largeur optionnelle (px) de `sidebarStart` (`48..2000`).
  final double? sidebarStartWidth;

  /// Indique si la région `sidebarEnd` est activée sur le `SuperScaffold` du shell.
  final bool? hasSidebarEnd;

  /// Largeur optionnelle (px) de `sidebarEnd` (`48..2000`).
  final double? sidebarEndWidth;

  /// Indique si la région `drawer` est activée.
  final bool? hasDrawer;

  /// Indique si la région `endDrawer` est activée.
  final bool? hasEndDrawer;

  /// Indique si la région `bottomNavigationBar` est activée.
  final bool? hasBottomNavigationBar;

  /// Indique si la région `floatingActionButton` est activée.
  final bool? hasFloatingActionButton;

  /// Indique si la région `bottomSheet` est activée.
  final bool? hasBottomSheet;

  /// Portée horizontale optionnelle de l'en-tête (`fullWidth` ou `contentOnly`).
  final String headerSpan;

  /// Indique si `sidebarStart` se replie automatiquement en tiroir sur écran étroit.
  final bool? responsiveSidebarToDrawer;

  /// Mode du corps optionnel (`standard`, `singleChildScrollView`, `customScrollView`).
  final String bodyMode;

  /// Liste résumée des régions `SuperScaffold` explicitement activées.
  List<String> get enabledRegionNames => <String>[
    if (hasAppBar == true) 'appBar',
    if (hasSidebarStart == true) 'sidebarStart',
    'body (scaffold:outlet)',
    if (hasSidebarEnd == true) 'sidebarEnd',
    if (hasDrawer == true) 'drawer',
    if (hasEndDrawer == true) 'endDrawer',
    if (hasBottomNavigationBar == true) 'bottomNavigationBar',
    if (hasFloatingActionButton == true) 'floatingActionButton',
    if (hasBottomSheet == true) 'bottomSheet',
  ];

  /// Vérifie les invariants du shell.
  void validate() {
    if (id.isEmpty) {
      throw const FormatException('SpecBridgeShellEntry.id requis.');
    }
    if (name.isEmpty) {
      throw const FormatException('SpecBridgeShellEntry.name requis.');
    }
  }

  /// Retourne une copie modifiée.
  SpecBridgeShellEntry copyWith({
    String? id,
    String? name,
    String? pattern,
    bool? isRootShell,
    String? description,
    bool? hasAppBar,
    bool? hasBreadcrumbs,
    bool? hasGlobalSearch,
    bool? hasSidebarStart,
    double? sidebarStartWidth,
    bool? hasSidebarEnd,
    double? sidebarEndWidth,
    bool? hasDrawer,
    bool? hasEndDrawer,
    bool? hasBottomNavigationBar,
    bool? hasFloatingActionButton,
    bool? hasBottomSheet,
    String? headerSpan,
    bool? responsiveSidebarToDrawer,
    String? bodyMode,
  }) => SpecBridgeShellEntry(
    id: id ?? this.id,
    name: name ?? this.name,
    pattern: pattern ?? this.pattern,
    isRootShell: isRootShell ?? this.isRootShell,
    description: description ?? this.description,
    hasAppBar: hasAppBar ?? this.hasAppBar,
    hasBreadcrumbs: hasBreadcrumbs ?? this.hasBreadcrumbs,
    hasGlobalSearch: hasGlobalSearch ?? this.hasGlobalSearch,
    hasSidebarStart: hasSidebarStart ?? this.hasSidebarStart,
    sidebarStartWidth: sidebarStartWidth ?? this.sidebarStartWidth,
    hasSidebarEnd: hasSidebarEnd ?? this.hasSidebarEnd,
    sidebarEndWidth: sidebarEndWidth ?? this.sidebarEndWidth,
    hasDrawer: hasDrawer ?? this.hasDrawer,
    hasEndDrawer: hasEndDrawer ?? this.hasEndDrawer,
    hasBottomNavigationBar:
        hasBottomNavigationBar ?? this.hasBottomNavigationBar,
    hasFloatingActionButton:
        hasFloatingActionButton ?? this.hasFloatingActionButton,
    hasBottomSheet: hasBottomSheet ?? this.hasBottomSheet,
    headerSpan: headerSpan ?? this.headerSpan,
    responsiveSidebarToDrawer:
        responsiveSidebarToDrawer ?? this.responsiveSidebarToDrawer,
    bodyMode: bodyMode ?? this.bodyMode,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (pattern.trim().isNotEmpty) 'pattern': pattern.trim(),
    if (isRootShell) 'isRootShell': true,
    if (description.trim().isNotEmpty) 'description': description.trim(),
    if (hasAppBar != null) 'hasAppBar': hasAppBar,
    if (hasBreadcrumbs != null) 'hasBreadcrumbs': hasBreadcrumbs,
    if (hasGlobalSearch != null) 'hasGlobalSearch': hasGlobalSearch,
    if (hasSidebarStart != null) 'hasSidebarStart': hasSidebarStart,
    if (sidebarStartWidth != null) 'sidebarStartWidth': sidebarStartWidth,
    if (hasSidebarEnd != null) 'hasSidebarEnd': hasSidebarEnd,
    if (sidebarEndWidth != null) 'sidebarEndWidth': sidebarEndWidth,
    if (hasDrawer != null) 'hasDrawer': hasDrawer,
    if (hasEndDrawer != null) 'hasEndDrawer': hasEndDrawer,
    if (hasBottomNavigationBar != null)
      'hasBottomNavigationBar': hasBottomNavigationBar,
    if (hasFloatingActionButton != null)
      'hasFloatingActionButton': hasFloatingActionButton,
    if (hasBottomSheet != null) 'hasBottomSheet': hasBottomSheet,
    if (headerSpan.trim().isNotEmpty) 'headerSpan': headerSpan.trim(),
    if (responsiveSidebarToDrawer != null)
      'responsiveSidebarToDrawer': responsiveSidebarToDrawer,
    if (bodyMode.trim().isNotEmpty) 'bodyMode': bodyMode.trim(),
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis JSON.
  factory SpecBridgeShellEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('SpecBridgeShellEntry doit être un objet.');
    }
    double? parseDouble(Object? v) => switch (v) {
      final num n when n.isFinite => n.toDouble(),
      final String s => double.tryParse(s.trim()),
      _ => null,
    };
    final entry = SpecBridgeShellEntry(
      id: (raw['id'] as String?) ?? '',
      name: (raw['name'] as String?) ?? '',
      pattern: (raw['pattern'] as String?)?.trim() ?? '',
      isRootShell: raw['isRootShell'] == true,
      description: (raw['description'] as String?)?.trim() ?? '',
      hasAppBar: raw['hasAppBar'] is bool ? raw['hasAppBar'] as bool : null,
      hasBreadcrumbs: raw['hasBreadcrumbs'] is bool
          ? raw['hasBreadcrumbs'] as bool
          : null,
      hasGlobalSearch: raw['hasGlobalSearch'] is bool
          ? raw['hasGlobalSearch'] as bool
          : null,
      hasSidebarStart: raw['hasSidebarStart'] is bool
          ? raw['hasSidebarStart'] as bool
          : null,
      sidebarStartWidth: parseDouble(raw['sidebarStartWidth']),
      hasSidebarEnd: raw['hasSidebarEnd'] is bool
          ? raw['hasSidebarEnd'] as bool
          : null,
      sidebarEndWidth: parseDouble(raw['sidebarEndWidth']),
      hasDrawer: raw['hasDrawer'] is bool ? raw['hasDrawer'] as bool : null,
      hasEndDrawer: raw['hasEndDrawer'] is bool
          ? raw['hasEndDrawer'] as bool
          : null,
      hasBottomNavigationBar: raw['hasBottomNavigationBar'] is bool
          ? raw['hasBottomNavigationBar'] as bool
          : null,
      hasFloatingActionButton: raw['hasFloatingActionButton'] is bool
          ? raw['hasFloatingActionButton'] as bool
          : null,
      hasBottomSheet: raw['hasBottomSheet'] is bool
          ? raw['hasBottomSheet'] as bool
          : null,
      headerSpan: (raw['headerSpan'] as String?)?.trim() ?? '',
      responsiveSidebarToDrawer: raw['responsiveSidebarToDrawer'] is bool
          ? raw['responsiveSidebarToDrawer'] as bool
          : null,
      bodyMode: (raw['bodyMode'] as String?)?.trim() ?? '',
    );
    entry.validate();
    return entry;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgeShellEntry &&
          other.id == id &&
          other.name == name &&
          other.pattern == pattern &&
          other.isRootShell == isRootShell &&
          other.description == description &&
          other.hasAppBar == hasAppBar &&
          other.hasBreadcrumbs == hasBreadcrumbs &&
          other.hasGlobalSearch == hasGlobalSearch &&
          other.hasSidebarStart == hasSidebarStart &&
          other.sidebarStartWidth == sidebarStartWidth &&
          other.hasSidebarEnd == hasSidebarEnd &&
          other.sidebarEndWidth == sidebarEndWidth &&
          other.hasDrawer == hasDrawer &&
          other.hasEndDrawer == hasEndDrawer &&
          other.hasBottomNavigationBar == hasBottomNavigationBar &&
          other.hasFloatingActionButton == hasFloatingActionButton &&
          other.hasBottomSheet == hasBottomSheet &&
          other.headerSpan == headerSpan &&
          other.responsiveSidebarToDrawer == responsiveSidebarToDrawer &&
          other.bodyMode == bodyMode;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    name,
    pattern,
    isRootShell,
    description,
    hasAppBar,
    hasBreadcrumbs,
    hasGlobalSearch,
    hasSidebarStart,
    sidebarStartWidth,
    hasSidebarEnd,
    sidebarEndWidth,
    hasDrawer,
    hasEndDrawer,
    hasBottomNavigationBar,
    hasFloatingActionButton,
    hasBottomSheet,
    headerSpan,
    responsiveSidebarToDrawer,
    bodyMode,
  ]);
}

/// Règle métier résumée attachée à un repository ou une page.
@immutable
class SpecBridgePageRule {
  /// Crée une règle résumée.
  const SpecBridgePageRule({
    required this.code,
    required this.title,
    this.category = '',
    this.condition = '',
    this.effect = '',
    this.errorMessage = '',
  });

  /// Code de la règle (ex. `RG-001`).
  final String code;

  /// Titre concis de la règle.
  final String title;

  /// Catégorie fonctionnelle (validation, calcul, sécurité, workflow...).
  final String category;

  /// Condition d'application.
  final String condition;

  /// Effet métier attendu.
  final String effect;

  /// Message d'erreur utilisateur éventuel.
  final String errorMessage;

  /// Valide la règle.
  void validate() {
    if (code.trim().isEmpty && title.trim().isEmpty) {
      throw const FormatException(
        'SpecBridgePageRule doit définir un code ou un titre.',
      );
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'code': code,
    'title': title,
    if (category.isNotEmpty) 'category': category,
    if (condition.isNotEmpty) 'condition': condition,
    if (effect.isNotEmpty) 'effect': effect,
    if (errorMessage.isNotEmpty) 'errorMessage': errorMessage,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis JSON.
  factory SpecBridgePageRule.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('SpecBridgePageRule doit être un objet.');
    }
    final rule = SpecBridgePageRule(
      code: (raw['code'] as String?)?.trim() ?? '',
      title: (raw['title'] as String?)?.trim() ?? '',
      category: (raw['category'] as String?)?.trim() ?? '',
      condition: (raw['condition'] as String?)?.trim() ?? '',
      effect: (raw['effect'] as String?)?.trim() ?? '',
      errorMessage: (raw['errorMessage'] as String?)?.trim() ?? '',
    );
    rule.validate();
    return rule;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgePageRule &&
          other.code == code &&
          other.title == title &&
          other.category == category &&
          other.condition == condition &&
          other.effect == effect &&
          other.errorMessage == errorMessage;

  @override
  int get hashCode =>
      Object.hash(code, title, category, condition, effect, errorMessage);
}

/// Référence indexée d'un repository dans [SpecBridgeManifest].
@immutable
class SpecBridgeRepositoryRef {
  /// Crée une référence de repository.
  SpecBridgeRepositoryRef({
    required String alias,
    required String collectionKey,
    required String title,
    required String technicalName,
    this.contractEntryId = '',
    this.version = '0.0.1',
    required this.schemaPath,
    required this.seedPath,
    required this.metaPath,
    required this.schemaFingerprint,
  }) : alias = alias.trim(),
       collectionKey = collectionKey.trim(),
       title = title.trim(),
       technicalName = technicalName.trim();

  /// Alias stable utilisé comme identifiant de repository dans `JsonRepositoryStore`.
  final String alias;

  /// Clé de collection racine dans le document JSON (`{ "<collectionKey>": [...] }`).
  final String collectionKey;

  /// Libellé métier de l'objet.
  final String title;

  /// Nom technique PascalCase de l'objet métier source.
  final String technicalName;

  /// Identifiant d'origine dans `DomainContracts` (si applicable).
  final String contractEntryId;

  /// Version sémantique du contrat source.
  final String version;

  /// Chemin relatif vers `<alias>.schema.json`.
  final String schemaPath;

  /// Chemin relatif vers `<alias>.seed.json`.
  final String seedPath;

  /// Chemin relatif vers `<alias>.meta.json`.
  final String metaPath;

  /// Empreinte FNV-1a du JSON Schema pour détection rapide de changement.
  final String schemaFingerprint;

  /// Valide les invariants de la référence.
  void validate() {
    if (!_safeAliasPattern.hasMatch(alias)) {
      throw FormatException('SpecBridgeRepositoryRef.alias invalide : $alias');
    }
    if (collectionKey.isEmpty) {
      throw const FormatException(
        'SpecBridgeRepositoryRef.collectionKey requis.',
      );
    }
    if (title.isEmpty) {
      throw const FormatException('SpecBridgeRepositoryRef.title requis.');
    }
    _validateSafeRelativePath(schemaPath, 'schemaPath');
    _validateSafeRelativePath(seedPath, 'seedPath');
    _validateSafeRelativePath(metaPath, 'metaPath');
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'alias': alias,
    'collectionKey': collectionKey,
    'title': title,
    'technicalName': technicalName,
    if (contractEntryId.isNotEmpty) 'contractEntryId': contractEntryId,
    'version': version,
    'schemaPath': schemaPath,
    'seedPath': seedPath,
    'metaPath': metaPath,
    'schemaFingerprint': schemaFingerprint,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis JSON.
  factory SpecBridgeRepositoryRef.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'SpecBridgeRepositoryRef doit être un objet.',
      );
    }
    final ref = SpecBridgeRepositoryRef(
      alias: (raw['alias'] as String?) ?? '',
      collectionKey: (raw['collectionKey'] as String?) ?? '',
      title: (raw['title'] as String?) ?? '',
      technicalName: (raw['technicalName'] as String?) ?? '',
      contractEntryId: (raw['contractEntryId'] as String?)?.trim() ?? '',
      version: (raw['version'] as String?)?.trim() ?? '0.0.1',
      schemaPath: (raw['schemaPath'] as String?)?.trim() ?? '',
      seedPath: (raw['seedPath'] as String?)?.trim() ?? '',
      metaPath: (raw['metaPath'] as String?)?.trim() ?? '',
      schemaFingerprint: (raw['schemaFingerprint'] as String?)?.trim() ?? '',
    );
    ref.validate();
    return ref;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgeRepositoryRef &&
          other.alias == alias &&
          other.collectionKey == collectionKey &&
          other.title == title &&
          other.technicalName == technicalName &&
          other.contractEntryId == contractEntryId &&
          other.version == version &&
          other.schemaPath == schemaPath &&
          other.seedPath == seedPath &&
          other.metaPath == metaPath &&
          other.schemaFingerprint == schemaFingerprint;

  @override
  int get hashCode => Object.hash(
    alias,
    collectionKey,
    title,
    technicalName,
    contractEntryId,
    version,
    schemaPath,
    seedPath,
    metaPath,
    schemaFingerprint,
  );
}

/// Spécification complète d'un repository JSON (schéma, données seed et métadonnées).
@immutable
class SpecBridgeRepositorySpec {
  /// Crée une spécification complète de repository.
  SpecBridgeRepositorySpec({
    required String alias,
    required String collectionKey,
    required String title,
    required String technicalName,
    this.contractEntryId = '',
    this.version = '0.0.1',
    this.description = '',
    required Map<String, Object?> jsonSchema,
    required Map<String, Object?> seedData,
    List<String> fieldPaths = const <String>[],
    List<SpecBridgePageRule> businessRules = const <SpecBridgePageRule>[],
    String? schemaFingerprint,
  }) : alias = alias.trim(),
       collectionKey = collectionKey.trim(),
       title = title.trim(),
       technicalName = technicalName.trim(),
       jsonSchema = _freezeJsonMap(jsonSchema),
       seedData = _freezeJsonMap(seedData),
       fieldPaths = List<String>.unmodifiable(fieldPaths),
       businessRules = List<SpecBridgePageRule>.unmodifiable(businessRules),
       schemaFingerprint =
           (schemaFingerprint != null && schemaFingerprint.trim().isNotEmpty)
           ? schemaFingerprint.trim()
           : computeSpecBridgeJsonFingerprint(jsonSchema);

  /// Alias stable dans `JsonRepositoryStore`.
  final String alias;

  /// Clé de la collection tableau racine.
  final String collectionKey;

  /// Nom métier lisible.
  final String title;

  /// Nom technique PascalCase d'origine.
  final String technicalName;

  /// Identifiant d'origine dans `DomainContracts`.
  final String contractEntryId;

  /// Version sémantique.
  final String version;

  /// Description métier.
  final String description;

  /// JSON Schema Draft 2020-12 complet.
  final Map<String, Object?> jsonSchema;

  /// Document JSON initial (objet racine contenant [collectionKey]).
  final Map<String, Object?> seedData;

  /// Liste plate des chemins de champs disponibles dans la collection (ex. `nom`, `montant`).
  final List<String> fieldPaths;

  /// Règles de gestion attachées à cet objet métier.
  final List<SpecBridgePageRule> businessRules;

  /// Empreinte FNV-1a du [jsonSchema].
  final String schemaFingerprint;

  /// Chemin de liaison complet de la collection (`<alias>.<collectionKey>`).
  String get collectionBinding => '$alias.$collectionKey';

  /// Chemin de liaison d'un champ de ligne (`<alias>.<collectionKey>[?].<field>`).
  String itemFieldBinding(String field) => '$alias.$collectionKey[?].$field';

  /// Vérifie les invariants du repository.
  void validate() {
    if (!_safeAliasPattern.hasMatch(alias)) {
      throw FormatException('SpecBridgeRepositorySpec.alias invalide : $alias');
    }
    if (collectionKey.isEmpty) {
      throw const FormatException(
        'SpecBridgeRepositorySpec.collectionKey requis.',
      );
    }
    if (title.isEmpty) {
      throw const FormatException('SpecBridgeRepositorySpec.title requis.');
    }
    if (jsonSchema.isEmpty) {
      throw FormatException(
        'SpecBridgeRepositorySpec.jsonSchema vide pour $alias.',
      );
    }
    for (final rule in businessRules) {
      rule.validate();
    }
  }

  /// Convertit en référence d'index pour [SpecBridgeManifest].
  SpecBridgeRepositoryRef toRef() => SpecBridgeRepositoryRef(
    alias: alias,
    collectionKey: collectionKey,
    title: title,
    technicalName: technicalName,
    contractEntryId: contractEntryId,
    version: version,
    schemaPath: 'repositories/$alias.schema.json',
    seedPath: 'repositories/$alias.seed.json',
    metaPath: 'repositories/$alias.meta.json',
    schemaFingerprint: schemaFingerprint,
  );

  /// Sérialise les métadonnées (`<alias>.meta.json`).
  Map<String, Object?> toMetaJson() => <String, Object?>{
    'alias': alias,
    'collectionKey': collectionKey,
    'title': title,
    'technicalName': technicalName,
    if (contractEntryId.isNotEmpty) 'contractEntryId': contractEntryId,
    'version': version,
    if (description.isNotEmpty) 'description': description,
    if (fieldPaths.isNotEmpty) 'fieldPaths': fieldPaths,
    if (businessRules.isNotEmpty)
      'businessRules': [for (final r in businessRules) r.toJson()],
    'schemaFingerprint': schemaFingerprint,
  };

  /// Sérialise en JSON complet.
  Map<String, Object?> toJson() => <String, Object?>{
    ...toMetaJson(),
    'jsonSchema': jsonSchema,
    'seedData': seedData,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis les 3 objets JSON (meta + schema + seed).
  factory SpecBridgeRepositorySpec.fromParts({
    required Map<String, Object?> meta,
    required Map<String, Object?> jsonSchema,
    required Map<String, Object?> seedData,
  }) {
    final spec = SpecBridgeRepositorySpec(
      alias: (meta['alias'] as String?) ?? '',
      collectionKey: (meta['collectionKey'] as String?) ?? '',
      title: (meta['title'] as String?) ?? '',
      technicalName: (meta['technicalName'] as String?) ?? '',
      contractEntryId: (meta['contractEntryId'] as String?)?.trim() ?? '',
      version: (meta['version'] as String?)?.trim() ?? '0.0.1',
      description: (meta['description'] as String?)?.trim() ?? '',
      jsonSchema: jsonSchema,
      seedData: seedData,
      fieldPaths: _parseStringList(meta['fieldPaths']),
      businessRules: <SpecBridgePageRule>[
        if (meta['businessRules'] is List)
          for (final item in meta['businessRules'] as List)
            SpecBridgePageRule.fromJson(item),
      ],
      schemaFingerprint: (meta['schemaFingerprint'] as String?)?.trim(),
    );
    spec.validate();
    return spec;
  }

  /// Désérialise depuis un objet JSON complet.
  factory SpecBridgeRepositorySpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'SpecBridgeRepositorySpec doit être un objet.',
      );
    }
    final map = Map<String, Object?>.from(raw);
    final rawSchema = map['jsonSchema'];
    final rawSeed = map['seedData'];
    if (rawSchema is! Map || rawSeed is! Map) {
      throw const FormatException(
        'SpecBridgeRepositorySpec exige jsonSchema et seedData.',
      );
    }
    return SpecBridgeRepositorySpec.fromParts(
      meta: map,
      jsonSchema: Map<String, Object?>.from(rawSchema),
      seedData: Map<String, Object?>.from(rawSeed),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgeRepositorySpec &&
          other.alias == alias &&
          other.collectionKey == collectionKey &&
          other.title == title &&
          other.technicalName == technicalName &&
          other.contractEntryId == contractEntryId &&
          other.version == version &&
          other.description == description &&
          _deepJsonEquals(other.jsonSchema, jsonSchema) &&
          _deepJsonEquals(other.seedData, seedData) &&
          listEquals(other.fieldPaths, fieldPaths) &&
          listEquals(other.businessRules, businessRules) &&
          other.schemaFingerprint == schemaFingerprint;

  @override
  int get hashCode => Object.hash(
    alias,
    collectionKey,
    title,
    technicalName,
    contractEntryId,
    version,
    description,
    _deepJsonHash(jsonSchema),
    _deepJsonHash(seedData),
    Object.hashAll(fieldPaths),
    Object.hashAll(businessRules),
    schemaFingerprint,
  );
}

/// Lien entre une page et un repository JSON.
@immutable
class SpecBridgePageRepositoryLink {
  /// Crée un lien page ↔ repository.
  SpecBridgePageRepositoryLink({
    required String alias,
    required String collectionKey,
    this.role = SpecBridgeRepositoryRole.secondary,
    this.contractName = '',
    List<String> boundSlotIds = const <String>[],
  }) : alias = alias.trim(),
       collectionKey = collectionKey.trim(),
       boundSlotIds = List<String>.unmodifiable(boundSlotIds);

  /// Alias du repository cible.
  final String alias;

  /// Clé de collection du repository cible.
  final String collectionKey;

  /// Rôle fonctionnel sur la page.
  final SpecBridgeRepositoryRole role;

  /// Nom lisible du contrat métier associé.
  final String contractName;

  /// Identifiants des slots de la page alimentés par ce repository.
  final List<String> boundSlotIds;

  /// Valide le lien.
  void validate() {
    if (!_safeAliasPattern.hasMatch(alias)) {
      throw FormatException(
        'SpecBridgePageRepositoryLink.alias invalide : $alias',
      );
    }
    if (collectionKey.isEmpty) {
      throw const FormatException(
        'SpecBridgePageRepositoryLink.collectionKey requis.',
      );
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'alias': alias,
    'collectionKey': collectionKey,
    'role': role.name,
    if (contractName.isNotEmpty) 'contractName': contractName,
    if (boundSlotIds.isNotEmpty) 'boundSlotIds': boundSlotIds,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis JSON.
  factory SpecBridgePageRepositoryLink.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'SpecBridgePageRepositoryLink doit être un objet.',
      );
    }
    final link = SpecBridgePageRepositoryLink(
      alias: (raw['alias'] as String?) ?? '',
      collectionKey: (raw['collectionKey'] as String?) ?? '',
      role: SpecBridgeRepositoryRole.fromJson(raw['role']),
      contractName: (raw['contractName'] as String?)?.trim() ?? '',
      boundSlotIds: _parseStringList(raw['boundSlotIds']),
    );
    link.validate();
    return link;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgePageRepositoryLink &&
          other.alias == alias &&
          other.collectionKey == collectionKey &&
          other.role == role &&
          other.contractName == contractName &&
          listEquals(other.boundSlotIds, boundSlotIds);

  @override
  int get hashCode => Object.hash(
    alias,
    collectionKey,
    role,
    contractName,
    Object.hashAll(boundSlotIds),
  );
}

/// Emplacement spatial spécifié sur une page.
@immutable
class SpecBridgePageSlot {
  /// Crée un slot de page.
  const SpecBridgePageSlot({
    required this.id,
    required this.zone,
    required this.title,
    this.componentName = '',
    this.boundContractName = '',
    this.linkedRepoAlias = '',
    this.testKey = '',
    this.notes = '',
  });

  /// Identifiant du slot.
  final String id;

  /// Zone cardinale (`north`, `west`, `center`, `east`, `south`).
  final String zone;

  /// Intitulé du slot.
  final String title;

  /// Nom du composant UI associé éventuel.
  final String componentName;

  /// Nom du contrat / DTO d'origine.
  final String boundContractName;

  /// Alias de repository résolu pour ce slot.
  final String linkedRepoAlias;

  /// Clé de test recommandée.
  final String testKey;

  /// Notes d'agencement ou comportement.
  final String notes;

  /// Valide le slot.
  void validate() {
    if (id.trim().isEmpty || title.trim().isEmpty) {
      throw const FormatException(
        'SpecBridgePageSlot exige un id et un titre non vides.',
      );
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'zone': zone,
    'title': title,
    if (componentName.isNotEmpty) 'componentName': componentName,
    if (boundContractName.isNotEmpty) 'boundContractName': boundContractName,
    if (linkedRepoAlias.isNotEmpty) 'linkedRepoAlias': linkedRepoAlias,
    if (testKey.isNotEmpty) 'testKey': testKey,
    if (notes.isNotEmpty) 'notes': notes,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis JSON.
  factory SpecBridgePageSlot.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('SpecBridgePageSlot doit être un objet.');
    }
    final slot = SpecBridgePageSlot(
      id: (raw['id'] as String?)?.trim() ?? '',
      zone: (raw['zone'] as String?)?.trim() ?? 'center',
      title: (raw['title'] as String?)?.trim() ?? '',
      componentName: (raw['componentName'] as String?)?.trim() ?? '',
      boundContractName: (raw['boundContractName'] as String?)?.trim() ?? '',
      linkedRepoAlias: (raw['linkedRepoAlias'] as String?)?.trim() ?? '',
      testKey: (raw['testKey'] as String?)?.trim() ?? '',
      notes: (raw['notes'] as String?)?.trim() ?? '',
    );
    slot.validate();
    return slot;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgePageSlot &&
          other.id == id &&
          other.zone == zone &&
          other.title == title &&
          other.componentName == componentName &&
          other.boundContractName == boundContractName &&
          other.linkedRepoAlias == linkedRepoAlias &&
          other.testKey == testKey &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(
    id,
    zone,
    title,
    componentName,
    boundContractName,
    linkedRepoAlias,
    testKey,
    notes,
  );
}

/// Champ de formulaire spécifié sur une page.
@immutable
class SpecBridgePageFormField {
  /// Crée un champ de formulaire.
  const SpecBridgePageFormField({
    required this.name,
    required this.label,
    this.controlType = 'text',
    this.required = false,
    this.validationRule = '',
    this.linkedRuleCode = '',
    this.linkedValueObjectName = '',
  });

  /// Nom technique du champ.
  final String name;

  /// Libellé affiché.
  final String label;

  /// Type de contrôle (`text`, `number`, `select`, `date`, `checkbox`, ...).
  final String controlType;

  /// Champ obligatoire.
  final bool required;

  /// Règle de validation côté client.
  final String validationRule;

  /// Code de règle de gestion métier liée.
  final String linkedRuleCode;

  /// Nom du Value Object associé.
  final String linkedValueObjectName;

  /// Valide le champ.
  void validate() {
    if (name.trim().isEmpty || label.trim().isEmpty) {
      throw const FormatException(
        'SpecBridgePageFormField exige un nom et un libellé.',
      );
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'label': label,
    'controlType': controlType,
    if (required) 'required': true,
    if (validationRule.isNotEmpty) 'validationRule': validationRule,
    if (linkedRuleCode.isNotEmpty) 'linkedRuleCode': linkedRuleCode,
    if (linkedValueObjectName.isNotEmpty)
      'linkedValueObjectName': linkedValueObjectName,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis JSON.
  factory SpecBridgePageFormField.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'SpecBridgePageFormField doit être un objet.',
      );
    }
    final field = SpecBridgePageFormField(
      name: (raw['name'] as String?)?.trim() ?? '',
      label: (raw['label'] as String?)?.trim() ?? '',
      controlType: (raw['controlType'] as String?)?.trim() ?? 'text',
      required: raw['required'] == true,
      validationRule: (raw['validationRule'] as String?)?.trim() ?? '',
      linkedRuleCode: (raw['linkedRuleCode'] as String?)?.trim() ?? '',
      linkedValueObjectName:
          (raw['linkedValueObjectName'] as String?)?.trim() ?? '',
    );
    field.validate();
    return field;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgePageFormField &&
          other.name == name &&
          other.label == label &&
          other.controlType == controlType &&
          other.required == required &&
          other.validationRule == validationRule &&
          other.linkedRuleCode == linkedRuleCode &&
          other.linkedValueObjectName == linkedValueObjectName;

  @override
  int get hashCode => Object.hash(
    name,
    label,
    controlType,
    required,
    validationRule,
    linkedRuleCode,
    linkedValueObjectName,
  );
}

/// Référence indexée d'un sous-dossier de page dans [SpecBridgeManifest].
@immutable
class SpecBridgePageRef {
  /// Crée une référence de page.
  SpecBridgePageRef({
    required String pageId,
    required String slug,
    required String name,
    required String routePath,
    this.code = '',
    this.pageType = EditorPageType.standard,
    this.shellId,
    required this.folderPath,
    List<String> repositoryAliases = const <String>[],
    required this.contentFingerprint,
  }) : pageId = pageId.trim(),
       slug = slug.trim(),
       name = name.trim(),
       routePath = routePath.trim(),
       repositoryAliases = List<String>.unmodifiable(repositoryAliases);

  /// Identifiant stable de la page (`EditorPageConfig.id` ou `'root'` pour `'/'`).
  final String pageId;

  /// Nom du sous-dossier sous `pages/<slug>`.
  final String slug;

  /// Titre lisible de la page.
  final String name;

  /// Chemin de route applicative commençant par `'/'`.
  final String routePath;

  /// Code court optionnel (ex. `SCR-001`).
  final String code;

  /// Type de page éditeur (`standard`, `dialog`, `sideSheet`, `bottomSheet`, `a4Document`).
  final EditorPageType pageType;

  /// Identifiant optionnel du shell associé.
  final String? shellId;

  /// Chemin relatif du dossier de cette page (`pages/<slug>`).
  final String folderPath;

  /// Alias des repositories liés à cette page.
  final List<String> repositoryAliases;

  /// Empreinte FNV-1a de la spec de cette page.
  final String contentFingerprint;

  /// Vérifie les invariants de la référence de page.
  void validate() {
    if (pageId.isEmpty) {
      throw const FormatException('SpecBridgePageRef.pageId requis.');
    }
    if (!isValidSpecBridgeSlug(slug)) {
      throw FormatException('SpecBridgePageRef.slug invalide : $slug');
    }
    if (name.isEmpty) {
      throw const FormatException('SpecBridgePageRef.name requis.');
    }
    if (!routePath.startsWith('/')) {
      throw FormatException(
        'SpecBridgePageRef.routePath doit commencer par "/" : $routePath',
      );
    }
    _validateSafeRelativePath(folderPath, 'folderPath');
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'pageId': pageId,
    'slug': slug,
    'name': name,
    'routePath': routePath,
    if (code.isNotEmpty) 'code': code,
    'pageType': pageType.name,
    if (shellId != null && shellId!.trim().isNotEmpty) 'shellId': shellId,
    'folderPath': folderPath,
    if (repositoryAliases.isNotEmpty) 'repositoryAliases': repositoryAliases,
    'contentFingerprint': contentFingerprint,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis JSON.
  factory SpecBridgePageRef.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('SpecBridgePageRef doit être un objet.');
    }
    final rawShell = (raw['shellId'] as String?)?.trim();
    final ref = SpecBridgePageRef(
      pageId: (raw['pageId'] as String?) ?? '',
      slug: (raw['slug'] as String?) ?? '',
      name: (raw['name'] as String?) ?? '',
      routePath: (raw['routePath'] as String?) ?? '/',
      code: (raw['code'] as String?)?.trim() ?? '',
      pageType: EditorPageType.fromJson(raw['pageType']),
      shellId: (rawShell == null || rawShell.isEmpty) ? null : rawShell,
      folderPath: (raw['folderPath'] as String?)?.trim() ?? '',
      repositoryAliases: _parseStringList(raw['repositoryAliases']),
      contentFingerprint: (raw['contentFingerprint'] as String?)?.trim() ?? '',
    );
    ref.validate();
    return ref;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgePageRef &&
          other.pageId == pageId &&
          other.slug == slug &&
          other.name == name &&
          other.routePath == routePath &&
          other.code == code &&
          other.pageType == pageType &&
          other.shellId == shellId &&
          other.folderPath == folderPath &&
          listEquals(other.repositoryAliases, repositoryAliases) &&
          other.contentFingerprint == contentFingerprint;

  @override
  int get hashCode => Object.hash(
    pageId,
    slug,
    name,
    routePath,
    code,
    pageType,
    shellId,
    folderPath,
    Object.hashAll(repositoryAliases),
    contentFingerprint,
  );
}

/// Spécification complète d'une page stockée dans `pages/<slug>/`.
@immutable
class SpecBridgePageSpec {
  /// Crée une spécification complète de page.
  SpecBridgePageSpec({
    required String pageId,
    required String slug,
    required String name,
    required String technicalName,
    required String routePath,
    this.code = '',
    this.screenId = '',
    this.pageType = EditorPageType.standard,
    this.shellId,
    this.pattern = '',
    this.version = '0.1.0',
    List<SpecBridgePageRepositoryLink> linkedRepositories =
        const <SpecBridgePageRepositoryLink>[],
    List<SpecBridgePageSlot> slots = const <SpecBridgePageSlot>[],
    List<SpecBridgePageFormField> formFields =
        const <SpecBridgePageFormField>[],
    List<SpecBridgePageRule> businessRules = const <SpecBridgePageRule>[],
    List<String> guardSummaries = const <String>[],
    this.loadingState = '',
    this.emptyState = '',
    this.errorState = '',
    this.responsiveNotes = '',
    this.figmaUrl = '',
    this.notesForDesigner = '',
    List<String> mockupRelativePaths = const <String>[],
    this.specMarkdown = '',
    this.initialSlice,
    String? contentFingerprint,
  }) : pageId = pageId.trim(),
       slug = slug.trim(),
       name = name.trim(),
       technicalName = technicalName.trim(),
       routePath = routePath.trim(),
       linkedRepositories = List<SpecBridgePageRepositoryLink>.unmodifiable(
         linkedRepositories,
       ),
       slots = List<SpecBridgePageSlot>.unmodifiable(slots),
       formFields = List<SpecBridgePageFormField>.unmodifiable(formFields),
       businessRules = List<SpecBridgePageRule>.unmodifiable(businessRules),
       guardSummaries = List<String>.unmodifiable(guardSummaries),
       mockupRelativePaths = List<String>.unmodifiable(mockupRelativePaths),
       contentFingerprint =
           (contentFingerprint != null && contentFingerprint.trim().isNotEmpty)
           ? contentFingerprint.trim()
           : _computePageFingerprint(
               pageId: pageId.trim(),
               name: name.trim(),
               routePath: routePath.trim(),
               pattern: pattern,
               specMarkdown: specMarkdown,
               linkedRepositories: linkedRepositories,
               slots: slots,
               formFields: formFields,
             );

  static String _computePageFingerprint({
    required String pageId,
    required String name,
    required String routePath,
    required String pattern,
    required String specMarkdown,
    required List<SpecBridgePageRepositoryLink> linkedRepositories,
    required List<SpecBridgePageSlot> slots,
    required List<SpecBridgePageFormField> formFields,
  }) => computeSpecBridgeJsonFingerprint(<String, Object?>{
    'pageId': pageId,
    'name': name,
    'routePath': routePath,
    'pattern': pattern,
    'specMarkdown': specMarkdown,
    'linkedRepositories': [for (final r in linkedRepositories) r.toJson()],
    'slots': [for (final s in slots) s.toJson()],
    'formFields': [for (final f in formFields) f.toJson()],
  });

  /// Identifiant stable de la page dans `super_designer`.
  final String pageId;

  /// Nom du sous-dossier sous `pages/<slug>`.
  final String slug;

  /// Titre lisible de la page.
  final String name;

  /// Nom technique PascalCase de l'écran source.
  final String technicalName;

  /// Chemin de route normalisé commençant par `'/'`.
  final String routePath;

  /// Code court optionnel (ex. `SCR-001`).
  final String code;

  /// Identifiant d'origine `FrontendScreenDesignSpec.id`.
  final String screenId;

  /// Type de page éditeur.
  final EditorPageType pageType;

  /// Identifiant optionnel du shell associé.
  final String? shellId;

  /// Pattern spatial d'écran (ex. `masterDetail`, `crudTable`, `dashboard`).
  final String pattern;

  /// Version sémantique de l'écran.
  final String version;

  /// Repositories JSON liés à cette page (rôle + slots).
  final List<SpecBridgePageRepositoryLink> linkedRepositories;

  /// Emplacements spatiaux de la page.
  final List<SpecBridgePageSlot> slots;

  /// Champs de formulaire spécifiés.
  final List<SpecBridgePageFormField> formFields;

  /// Règles de gestion métier applicables sur cette page.
  final List<SpecBridgePageRule> businessRules;

  /// Résumés des guards de navigation rattachés à la route.
  final List<String> guardSummaries;

  /// Comportement de chargement.
  final String loadingState;

  /// Comportement d'état vide.
  final String emptyState;

  /// Comportement sur erreur.
  final String errorState;

  /// Consignes responsive.
  final String responsiveNotes;

  /// Lien Figma éventuel.
  final String figmaUrl;

  /// Consignes complémentaires pour SuperDesigner / Vibe IA.
  final String notesForDesigner;

  /// Chemins relatifs au dossier de la page (`mockups/<fichier>`).
  final List<String> mockupRelativePaths;

  /// Contenu Markdown prêt à afficher et injecter dans Vibe IA (`page_spec.md`).
  final String specMarkdown;

  /// Squelette visuel initial optionnel (`initial_layout.json`).
  final EditorPageAppearanceSlice? initialSlice;

  /// Empreinte FNV-1a du contenu de cette page.
  final String contentFingerprint;

  /// Indique si cette page correspond à la route racine `'/'`.
  bool get isRootRoute => routePath == '/';

  /// Retourne le repository principal lié (ou le premier lien si aucun n'est marqué principal).
  SpecBridgePageRepositoryLink? get primaryRepository {
    for (final link in linkedRepositories) {
      if (link.role == SpecBridgeRepositoryRole.primary) return link;
    }
    return linkedRepositories.isEmpty ? null : linkedRepositories.first;
  }

  /// Valide les invariants de la spécification de page.
  void validate() {
    if (pageId.isEmpty) {
      throw const FormatException('SpecBridgePageSpec.pageId requis.');
    }
    if (!isValidSpecBridgeSlug(slug)) {
      throw FormatException('SpecBridgePageSpec.slug invalide : $slug');
    }
    if (name.isEmpty) {
      throw const FormatException('SpecBridgePageSpec.name requis.');
    }
    if (!routePath.startsWith('/')) {
      throw FormatException(
        'SpecBridgePageSpec.routePath doit commencer par "/" : $routePath',
      );
    }
    for (final link in linkedRepositories) {
      link.validate();
    }
    for (final slot in slots) {
      slot.validate();
    }
    for (final field in formFields) {
      field.validate();
    }
    for (final rule in businessRules) {
      rule.validate();
    }
    for (final rel in mockupRelativePaths) {
      _validateSafeRelativePath(rel, 'mockupRelativePaths');
    }
  }

  /// Construit la référence d'index pour [SpecBridgeManifest].
  SpecBridgePageRef toRef() => SpecBridgePageRef(
    pageId: pageId,
    slug: slug,
    name: name,
    routePath: routePath,
    code: code,
    pageType: pageType,
    shellId: shellId,
    folderPath: 'pages/$slug',
    repositoryAliases: [for (final r in linkedRepositories) r.alias],
    contentFingerprint: contentFingerprint,
  );

  /// Sérialise les métadonnées structurées (`page_spec.json`, sans `initialSlice`).
  Map<String, Object?> toJson() => <String, Object?>{
    'pageId': pageId,
    'slug': slug,
    'name': name,
    'technicalName': technicalName,
    'routePath': routePath,
    if (code.isNotEmpty) 'code': code,
    if (screenId.isNotEmpty) 'screenId': screenId,
    'pageType': pageType.name,
    if (shellId != null && shellId!.trim().isNotEmpty) 'shellId': shellId,
    if (pattern.isNotEmpty) 'pattern': pattern,
    'version': version,
    if (linkedRepositories.isNotEmpty)
      'linkedRepositories': [for (final r in linkedRepositories) r.toJson()],
    if (slots.isNotEmpty) 'slots': [for (final s in slots) s.toJson()],
    if (formFields.isNotEmpty)
      'formFields': [for (final f in formFields) f.toJson()],
    if (businessRules.isNotEmpty)
      'businessRules': [for (final r in businessRules) r.toJson()],
    if (guardSummaries.isNotEmpty) 'guardSummaries': guardSummaries,
    if (loadingState.isNotEmpty) 'loadingState': loadingState,
    if (emptyState.isNotEmpty) 'emptyState': emptyState,
    if (errorState.isNotEmpty) 'errorState': errorState,
    if (responsiveNotes.isNotEmpty) 'responsiveNotes': responsiveNotes,
    if (figmaUrl.isNotEmpty) 'figmaUrl': figmaUrl,
    if (notesForDesigner.isNotEmpty) 'notesForDesigner': notesForDesigner,
    if (mockupRelativePaths.isNotEmpty)
      'mockupRelativePaths': mockupRelativePaths,
    'contentFingerprint': contentFingerprint,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Encode [initialSlice] au format JSON compatible [AppearanceCodec].
  static Map<String, Object?> encodeSlice(
    EditorPageAppearanceSlice slice, {
    AppearanceCodec codec = const AppearanceCodec(),
  }) {
    final full = codec.toJson(
      DefaultAppearance(
        styles: slice.styles,
        components: slice.components,
        behaviors: slice.behaviors,
        usages: slice.usages,
      ),
    );
    return <String, Object?>{
      'format': 'super_container_layout.spec_bridge_layout',
      'version': 1,
      'styles': full['styles'] ?? const <String, Object?>{},
      'components': full['components'] ?? const <String, Object?>{},
      'behaviors': full['behaviors'] ?? const <String, Object?>{},
      'usages': full['usages'] ?? const <String, Object?>{},
    };
  }

  /// Décode un [EditorPageAppearanceSlice] depuis JSON via [AppearanceCodec].
  static EditorPageAppearanceSlice decodeSlice(
    Object? raw, {
    AppearanceCodec codec = const AppearanceCodec(),
  }) {
    if (raw is! Map) {
      throw const FormatException('initial_layout.json invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final decoded = codec.fromJson(<String, Object?>{
      'version': codec.schemaVersion,
      'styles': map['styles'] ?? const <String, Object?>{},
      'components': map['components'] ?? const <String, Object?>{},
      'behaviors': map['behaviors'] ?? const <String, Object?>{},
      'usages': map['usages'] ?? const <String, Object?>{},
    });
    return EditorPageAppearanceSlice(
      styles: decoded.styles,
      components: decoded.components,
      behaviors: decoded.behaviors,
      usages: decoded.usages,
    );
  }

  /// Désérialise depuis JSON (`page_spec.json`), complété par [specMarkdown] et [initialSlice].
  factory SpecBridgePageSpec.fromJson(
    Object? raw, {
    String specMarkdown = '',
    EditorPageAppearanceSlice? initialSlice,
  }) {
    if (raw is! Map) {
      throw const FormatException('SpecBridgePageSpec doit être un objet.');
    }
    final rawShell = (raw['shellId'] as String?)?.trim();
    final spec = SpecBridgePageSpec(
      pageId: (raw['pageId'] as String?) ?? '',
      slug: (raw['slug'] as String?) ?? '',
      name: (raw['name'] as String?) ?? '',
      technicalName: (raw['technicalName'] as String?) ?? '',
      routePath: (raw['routePath'] as String?) ?? '/',
      code: (raw['code'] as String?)?.trim() ?? '',
      screenId: (raw['screenId'] as String?)?.trim() ?? '',
      pageType: EditorPageType.fromJson(raw['pageType']),
      shellId: (rawShell == null || rawShell.isEmpty) ? null : rawShell,
      pattern: (raw['pattern'] as String?)?.trim() ?? '',
      version: (raw['version'] as String?)?.trim() ?? '0.1.0',
      linkedRepositories: <SpecBridgePageRepositoryLink>[
        if (raw['linkedRepositories'] is List)
          for (final item in raw['linkedRepositories'] as List)
            SpecBridgePageRepositoryLink.fromJson(item),
      ],
      slots: <SpecBridgePageSlot>[
        if (raw['slots'] is List)
          for (final item in raw['slots'] as List)
            SpecBridgePageSlot.fromJson(item),
      ],
      formFields: <SpecBridgePageFormField>[
        if (raw['formFields'] is List)
          for (final item in raw['formFields'] as List)
            SpecBridgePageFormField.fromJson(item),
      ],
      businessRules: <SpecBridgePageRule>[
        if (raw['businessRules'] is List)
          for (final item in raw['businessRules'] as List)
            SpecBridgePageRule.fromJson(item),
      ],
      guardSummaries: _parseStringList(raw['guardSummaries']),
      loadingState: (raw['loadingState'] as String?)?.trim() ?? '',
      emptyState: (raw['emptyState'] as String?)?.trim() ?? '',
      errorState: (raw['errorState'] as String?)?.trim() ?? '',
      responsiveNotes: (raw['responsiveNotes'] as String?)?.trim() ?? '',
      figmaUrl: (raw['figmaUrl'] as String?)?.trim() ?? '',
      notesForDesigner: (raw['notesForDesigner'] as String?)?.trim() ?? '',
      mockupRelativePaths: _parseStringList(raw['mockupRelativePaths']),
      specMarkdown: specMarkdown,
      initialSlice: initialSlice,
      contentFingerprint: (raw['contentFingerprint'] as String?)?.trim(),
    );
    spec.validate();
    return spec;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgePageSpec &&
          other.pageId == pageId &&
          other.slug == slug &&
          other.name == name &&
          other.technicalName == technicalName &&
          other.routePath == routePath &&
          other.code == code &&
          other.screenId == screenId &&
          other.pageType == pageType &&
          other.shellId == shellId &&
          other.pattern == pattern &&
          other.version == version &&
          listEquals(other.linkedRepositories, linkedRepositories) &&
          listEquals(other.slots, slots) &&
          listEquals(other.formFields, formFields) &&
          listEquals(other.businessRules, businessRules) &&
          listEquals(other.guardSummaries, guardSummaries) &&
          other.loadingState == loadingState &&
          other.emptyState == emptyState &&
          other.errorState == errorState &&
          other.responsiveNotes == responsiveNotes &&
          other.figmaUrl == figmaUrl &&
          other.notesForDesigner == notesForDesigner &&
          listEquals(other.mockupRelativePaths, mockupRelativePaths) &&
          other.specMarkdown == specMarkdown &&
          other.initialSlice == initialSlice &&
          other.contentFingerprint == contentFingerprint;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    pageId,
    slug,
    name,
    technicalName,
    routePath,
    code,
    screenId,
    pageType,
    shellId,
    pattern,
    version,
    Object.hashAll(linkedRepositories),
    Object.hashAll(slots),
    Object.hashAll(formFields),
    Object.hashAll(businessRules),
    Object.hashAll(guardSummaries),
    loadingState,
    emptyState,
    errorState,
    responsiveNotes,
    figmaUrl,
    notesForDesigner,
    Object.hashAll(mockupRelativePaths),
    specMarkdown,
    initialSlice,
    contentFingerprint,
  ]);
}

/// Manifeste racine `spec_bridge.manifest.json` d'un dossier de specs par page.
@immutable
class SpecBridgeManifest {
  /// Crée un manifeste de pont Spec ↔ SuperDesigner.
  SpecBridgeManifest({
    required String domainId,
    required String domainCode,
    required String domainName,
    this.applicationId,
    this.applicationName,
    required this.generatedAt,
    List<SpecBridgeShellEntry> shells = const <SpecBridgeShellEntry>[],
    List<SpecBridgeRepositoryRef> repositories =
        const <SpecBridgeRepositoryRef>[],
    List<SpecBridgePageRef> pages = const <SpecBridgePageRef>[],
    this.designMarkdownPath,
    this.tokensJsonPath,
    this.stateMachinesPath,
    String? bundleFingerprint,
  }) : domainId = domainId.trim(),
       domainCode = domainCode.trim(),
       domainName = domainName.trim(),
       shells = List<SpecBridgeShellEntry>.unmodifiable(shells),
       repositories = List<SpecBridgeRepositoryRef>.unmodifiable(repositories),
       pages = List<SpecBridgePageRef>.unmodifiable(pages),
       bundleFingerprint =
           (bundleFingerprint != null && bundleFingerprint.trim().isNotEmpty)
           ? bundleFingerprint.trim()
           : computeSpecBridgeJsonFingerprint(<String, Object?>{
               'domainId': domainId.trim(),
               'applicationId': applicationId,
               'shells': [for (final s in shells) s.toJson()],
               'repositories': [
                 for (final r in repositories)
                   <String, Object?>{
                     'alias': r.alias,
                     'fp': r.schemaFingerprint,
                   },
               ],
               'pages': [
                 for (final p in pages)
                   <String, Object?>{
                     'pageId': p.pageId,
                     'slug': p.slug,
                     'routePath': p.routePath,
                     'fp': p.contentFingerprint,
                   },
               ],
             });

  /// Identifiant de format du manifeste.
  static const String formatId = 'super_spec_forge.super_designer_bridge';

  /// Version courante du format de manifeste.
  static const int currentVersion = 1;

  /// Nom du fichier manifeste à la racine du dossier.
  static const String fileName = 'spec_bridge.manifest.json';

  /// Identifiant du domaine fonctionnel source.
  final String domainId;

  /// Code kebab-case du domaine source.
  final String domainCode;

  /// Nom lisible du domaine source.
  final String domainName;

  /// Identifiant optionnel de l'applicatif Front ciblé (`null` = domaine global).
  final String? applicationId;

  /// Nom optionnel de l'applicatif Front ciblé.
  final String? applicationName;

  /// Horodatage UTC de la génération.
  final DateTime generatedAt;

  /// Shells partagés déclarés.
  final List<SpecBridgeShellEntry> shells;

  /// Index des repositories JSON exportés.
  final List<SpecBridgeRepositoryRef> repositories;

  /// Index des dossiers de pages exportés.
  final List<SpecBridgePageRef> pages;

  /// Chemin relatif optionnel vers `design/DESIGN.md`.
  final String? designMarkdownPath;

  /// Chemin relatif optionnel vers `design/tokens.json`.
  final String? tokensJsonPath;

  /// Chemin relatif optionnel vers `state_machines.json` (machines à états et gardes de route).
  final String? stateMachinesPath;

  /// Empreinte globale du bundle (permet la détection rapide d'une mise à jour disque).
  final String bundleFingerprint;

  /// Vérifie les invariants du manifeste.
  void validate() {
    if (domainId.isEmpty || domainCode.isEmpty || domainName.isEmpty) {
      throw const FormatException(
        'SpecBridgeManifest exige domainId, domainCode et domainName.',
      );
    }
    final shellIds = <String>{};
    for (final shell in shells) {
      shell.validate();
      if (!shellIds.add(shell.id)) {
        throw FormatException('Shell dupliqué dans le manifeste : ${shell.id}');
      }
    }
    final repoAliases = <String>{};
    for (final repo in repositories) {
      repo.validate();
      if (!repoAliases.add(repo.alias)) {
        throw FormatException(
          'Repository dupliqué dans le manifeste : ${repo.alias}',
        );
      }
    }
    final pageIds = <String>{};
    final pageSlugs = <String>{};
    for (final page in pages) {
      page.validate();
      if (!pageIds.add(page.pageId)) {
        throw FormatException(
          'Page dupliquée dans le manifeste : ${page.pageId}',
        );
      }
      if (!pageSlugs.add(page.slug.toLowerCase())) {
        throw FormatException(
          'Dossier de page dupliqué dans le manifeste : ${page.slug}',
        );
      }
    }
    if (designMarkdownPath != null) {
      _validateSafeRelativePath(designMarkdownPath!, 'designMarkdownPath');
    }
    if (tokensJsonPath != null) {
      _validateSafeRelativePath(tokensJsonPath!, 'tokensJsonPath');
    }
    if (stateMachinesPath != null) {
      _validateSafeRelativePath(stateMachinesPath!, 'stateMachinesPath');
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'format': formatId,
    'version': currentVersion,
    'domainId': domainId,
    'domainCode': domainCode,
    'domainName': domainName,
    if (applicationId != null && applicationId!.trim().isNotEmpty)
      'applicationId': applicationId,
    if (applicationName != null && applicationName!.trim().isNotEmpty)
      'applicationName': applicationName,
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    if (shells.isNotEmpty) 'shells': [for (final s in shells) s.toJson()],
    'repositories': [for (final r in repositories) r.toJson()],
    'pages': [for (final p in pages) p.toJson()],
    if (designMarkdownPath != null && designMarkdownPath!.trim().isNotEmpty)
      'designMarkdownPath': designMarkdownPath,
    if (tokensJsonPath != null && tokensJsonPath!.trim().isNotEmpty)
      'tokensJsonPath': tokensJsonPath,
    if (stateMachinesPath != null && stateMachinesPath!.trim().isNotEmpty)
      'stateMachinesPath': stateMachinesPath,
    'bundleFingerprint': bundleFingerprint,
  };

  /// Sérialise au format compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise et valide le manifeste depuis JSON.
  factory SpecBridgeManifest.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('spec_bridge.manifest.json invalide.');
    }
    final format = raw['format'];
    if (format != formatId) {
      throw FormatException(
        'Format de manifeste SpecBridge non reconnu : $format',
      );
    }
    final version = raw['version'];
    if (version != currentVersion) {
      throw FormatException(
        'Version de manifeste SpecBridge non prise en charge : $version',
      );
    }
    final rawAppId = (raw['applicationId'] as String?)?.trim();
    final rawAppName = (raw['applicationName'] as String?)?.trim();
    final rawDesignPath = (raw['designMarkdownPath'] as String?)?.trim();
    final rawTokensPath = (raw['tokensJsonPath'] as String?)?.trim();
    final rawStateMachinesPath = (raw['stateMachinesPath'] as String?)?.trim();
    final generatedAt =
        DateTime.tryParse((raw['generatedAt'] as String?) ?? '')?.toUtc() ??
        DateTime.now().toUtc();
    final manifest = SpecBridgeManifest(
      domainId: (raw['domainId'] as String?) ?? '',
      domainCode: (raw['domainCode'] as String?) ?? '',
      domainName: (raw['domainName'] as String?) ?? '',
      applicationId: (rawAppId == null || rawAppId.isEmpty) ? null : rawAppId,
      applicationName: (rawAppName == null || rawAppName.isEmpty)
          ? null
          : rawAppName,
      generatedAt: generatedAt,
      shells: <SpecBridgeShellEntry>[
        if (raw['shells'] is List)
          for (final item in raw['shells'] as List)
            SpecBridgeShellEntry.fromJson(item),
      ],
      repositories: <SpecBridgeRepositoryRef>[
        if (raw['repositories'] is List)
          for (final item in raw['repositories'] as List)
            SpecBridgeRepositoryRef.fromJson(item),
      ],
      pages: <SpecBridgePageRef>[
        if (raw['pages'] is List)
          for (final item in raw['pages'] as List)
            SpecBridgePageRef.fromJson(item),
      ],
      designMarkdownPath: (rawDesignPath == null || rawDesignPath.isEmpty)
          ? null
          : rawDesignPath,
      tokensJsonPath: (rawTokensPath == null || rawTokensPath.isEmpty)
          ? null
          : rawTokensPath,
      stateMachinesPath:
          (rawStateMachinesPath == null || rawStateMachinesPath.isEmpty)
          ? null
          : rawStateMachinesPath,
      bundleFingerprint: (raw['bundleFingerprint'] as String?)?.trim(),
    );
    manifest.validate();
    return manifest;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgeManifest &&
          other.domainId == domainId &&
          other.domainCode == domainCode &&
          other.domainName == domainName &&
          other.applicationId == applicationId &&
          other.applicationName == applicationName &&
          other.generatedAt == generatedAt &&
          listEquals(other.shells, shells) &&
          listEquals(other.repositories, repositories) &&
          listEquals(other.pages, pages) &&
          other.designMarkdownPath == designMarkdownPath &&
          other.tokensJsonPath == tokensJsonPath &&
          other.stateMachinesPath == stateMachinesPath &&
          other.bundleFingerprint == bundleFingerprint;

  @override
  int get hashCode => Object.hash(
    domainId,
    domainCode,
    domainName,
    applicationId,
    applicationName,
    generatedAt,
    Object.hashAll(shells),
    Object.hashAll(repositories),
    Object.hashAll(pages),
    designMarkdownPath,
    tokensJsonPath,
    stateMachinesPath,
    bundleFingerprint,
  );
}

/// Bundle complet chargé ou prêt à être écrit dans un dossier de specs par page.
@immutable
class SpecBridgeBundle {
  /// Crée un bundle SpecBridge complet.
  SpecBridgeBundle({
    required this.manifest,
    required Map<String, SpecBridgeRepositorySpec> repositories,
    required List<SpecBridgePageSpec> pages,
    this.designMarkdown,
    this.tokensJson,
    this.stateMachines,
    this.rootDirectory,
  }) : repositories = Map<String, SpecBridgeRepositorySpec>.unmodifiable(
         repositories,
       ),
       pages = List<SpecBridgePageSpec>.unmodifiable(pages);

  /// Manifeste racine.
  final SpecBridgeManifest manifest;

  /// Catalogue optionnel de machines à états et gardes de navigation issu de SuperSpecForge.
  final AppStateMachineCatalog? stateMachines;

  /// Carte `<repoAlias> -> SpecBridgeRepositorySpec`.
  final Map<String, SpecBridgeRepositorySpec> repositories;

  /// Liste ordonnée des spécifications de pages.
  final List<SpecBridgePageSpec> pages;

  /// Contenu optionnel de `design/DESIGN.md`.
  final String? designMarkdown;

  /// Contenu optionnel de `design/tokens.json`.
  final Map<String, Object?>? tokensJson;

  /// Dossier racine sur disque d'où ce bundle a été chargé (ou `null` en mémoire).
  final Directory? rootDirectory;

  /// Valide la cohérence globale du bundle.
  void validate() {
    manifest.validate();
    for (final repo in repositories.values) {
      repo.validate();
    }
    for (final page in pages) {
      page.validate();
    }
  }

  /// Recherche une page correspondant à [pageId] ou [routePath].
  SpecBridgePageSpec? findPage({String? pageId, String? routePath}) {
    final normalizedId = pageId?.trim();
    if (normalizedId != null && normalizedId.isNotEmpty) {
      for (final page in pages) {
        if (page.pageId == normalizedId) return page;
      }
    }
    final normalizedRoute = _normalizeRouteLookup(routePath);
    if (normalizedRoute != null) {
      for (final page in pages) {
        if (_normalizeRouteLookup(page.routePath) == normalizedRoute) {
          return page;
        }
      }
    }
    return null;
  }

  /// Résout le fichier disque d'une maquette de [page] lorsque [rootDirectory] est connu.
  File? resolveMockupFile(SpecBridgePageSpec page, String relativeMockupPath) {
    final root = rootDirectory;
    if (root == null) return null;
    _validateSafeRelativePath(relativeMockupPath, 'mockupRelativePath');
    final sep = Platform.pathSeparator;
    final cleanRel = relativeMockupPath
        .split(RegExp(r'[/\\]+'))
        .join(sep);
    return File('${root.path}${sep}pages$sep${page.slug}$sep$cleanRel');
  }

  static String? _normalizeRouteLookup(String? raw) {
    if (raw == null) return null;
    var value = raw.trim();
    if (value.isEmpty) return null;
    final queryIdx = value.indexOf('?');
    if (queryIdx >= 0) value = value.substring(0, queryIdx);
    final hashIdx = value.indexOf('#');
    if (hashIdx >= 0) value = value.substring(0, hashIdx);
    if (value.length > 1 && value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value.isEmpty ? '/' : value;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgeBundle &&
          other.manifest == manifest &&
          mapEquals(other.repositories, repositories) &&
          listEquals(other.pages, pages) &&
          other.designMarkdown == designMarkdown &&
          _deepJsonEquals(other.tokensJson, tokensJson) &&
          other.rootDirectory?.path == rootDirectory?.path;

  @override
  int get hashCode => Object.hash(
    manifest,
    Object.hashAllUnordered(<int>[
      for (final e in repositories.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAll(pages),
    designMarkdown,
    _deepJsonHash(tokensJson),
    rootDirectory?.path,
  );
}
