/// Modèles immuables de configuration du pont **Construire › Application no code** vers
/// `super_designer` ([FrontNoCodeBridgeConfig], [FrontNoCodePageLink]).
///
/// Persistés sur [FunctionalDomain] afin de conserver, par domaine et par
/// applicatif Front, le dossier de specs cible ainsi que les liens explicites
/// entre chaque écran Frontend (`FrontendScreenDesignSpec`) et les objets métier
/// / contrats (`DomainContracts`) traduits en repositories JSON et JSON Schemas.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;

/// Lien configurable d'une page/écran Frontend vers un ou plusieurs objets métier
/// du domaine destinés à être générés en repositories JSON et JSON Schemas.
@immutable
class FrontNoCodePageLink {
  /// Crée une configuration de lien pour l'écran [screenId].
  FrontNoCodePageLink({
    required String screenId,
    this.includeInExport = true,
    String? pageSlugOverride,
    String? routePathOverride,
    String? primaryContractId,
    List<String> linkedContractIds = const <String>[],
    Map<String, String> repoAliasOverrides = const <String, String>{},
    this.notesForDesigner = '',
  }) : screenId = screenId.trim(),
       pageSlugOverride = _cleanOptional(pageSlugOverride),
       routePathOverride = _cleanOptional(routePathOverride),
       primaryContractId = _cleanOptional(primaryContractId),
       linkedContractIds = List<String>.unmodifiable(
         _dedupeNonEmpty(linkedContractIds),
       ),
       repoAliasOverrides = Map<String, String>.unmodifiable(<String, String>{
         for (final entry in repoAliasOverrides.entries)
           if (entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty)
             entry.key.trim(): entry.value.trim(),
       });

  /// Identifiant de l'écran Frontend (`FrontendScreenDesignSpec.id`).
  final String screenId;

  /// Indique si cette page doit être exportée dans son sous-dossier `pages/<slug>/`.
  final bool includeInExport;

  /// Nom personnalisé optionnel du sous-dossier `pages/<slug>`.
  final String? pageSlugOverride;

  /// Chemin de route surchargé optionnel (sinon issu de la route ou de l'écran).
  final String? routePathOverride;

  /// Identifiant de l'entrée `DomainContracts` utilisée comme repository principal.
  final String? primaryContractId;

  /// Identifiants ordonnés de toutes les entrées `DomainContracts` liées à cette page.
  final List<String> linkedContractIds;

  /// Surcharges d'alias snake_case (`<contractEntryId> -> <repoAlias>`).
  final Map<String, String> repoAliasOverrides;

  /// Consignes complémentaires affichées dans SuperDesigner / Vibe IA pour cette page.
  final String notesForDesigner;

  /// Liste effective des contrats liés (incluant [primaryContractId] en tête si présent).
  List<String> get effectiveContractIds {
    final ordered = <String>[];
    final seen = <String>{};
    if (primaryContractId != null && seen.add(primaryContractId!)) {
      ordered.add(primaryContractId!);
    }
    for (final id in linkedContractIds) {
      if (seen.add(id)) ordered.add(id);
    }
    return List<String>.unmodifiable(ordered);
  }

  /// Valide les invariants du lien de page.
  void validate() {
    if (screenId.isEmpty) {
      throw const FormatException('FrontNoCodePageLink.screenId requis.');
    }
    if (routePathOverride != null && !routePathOverride!.startsWith('/')) {
      throw FormatException(
        'FrontNoCodePageLink.routePathOverride doit commencer par "/" : $routePathOverride',
      );
    }
  }

  /// Retourne une copie modifiée.
  FrontNoCodePageLink copyWith({
    String? screenId,
    bool? includeInExport,
    String? pageSlugOverride,
    bool clearPageSlugOverride = false,
    String? routePathOverride,
    bool clearRoutePathOverride = false,
    String? primaryContractId,
    bool clearPrimaryContractId = false,
    List<String>? linkedContractIds,
    Map<String, String>? repoAliasOverrides,
    String? notesForDesigner,
  }) => FrontNoCodePageLink(
    screenId: screenId ?? this.screenId,
    includeInExport: includeInExport ?? this.includeInExport,
    pageSlugOverride: clearPageSlugOverride
        ? null
        : (pageSlugOverride ?? this.pageSlugOverride),
    routePathOverride: clearRoutePathOverride
        ? null
        : (routePathOverride ?? this.routePathOverride),
    primaryContractId: clearPrimaryContractId
        ? null
        : (primaryContractId ?? this.primaryContractId),
    linkedContractIds: linkedContractIds ?? this.linkedContractIds,
    repoAliasOverrides: repoAliasOverrides ?? this.repoAliasOverrides,
    notesForDesigner: notesForDesigner ?? this.notesForDesigner,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'screenId': screenId,
    'includeInExport': includeInExport,
    if (pageSlugOverride != null) 'pageSlugOverride': pageSlugOverride,
    if (routePathOverride != null) 'routePathOverride': routePathOverride,
    if (primaryContractId != null) 'primaryContractId': primaryContractId,
    if (linkedContractIds.isNotEmpty) 'linkedContractIds': linkedContractIds,
    if (repoAliasOverrides.isNotEmpty) 'repoAliasOverrides': repoAliasOverrides,
    if (notesForDesigner.trim().isNotEmpty)
      'notesForDesigner': notesForDesigner.trim(),
  };

  /// Désérialise depuis JSON.
  factory FrontNoCodePageLink.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('FrontNoCodePageLink doit être un objet.');
    }
    final rawAliases = raw['repoAliasOverrides'];
    final aliases = <String, String>{};
    if (rawAliases is Map) {
      for (final entry in rawAliases.entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value?.toString().trim() ?? '';
        if (k.isNotEmpty && v.isNotEmpty) aliases[k] = v;
      }
    }
    final rawLinked = raw['linkedContractIds'];
    final linked = <String>[
      if (rawLinked is List)
        for (final item in rawLinked)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final link = FrontNoCodePageLink(
      screenId: (raw['screenId'] as String?) ?? '',
      includeInExport: raw['includeInExport'] != false,
      pageSlugOverride: raw['pageSlugOverride'] as String?,
      routePathOverride: raw['routePathOverride'] as String?,
      primaryContractId: raw['primaryContractId'] as String?,
      linkedContractIds: linked,
      repoAliasOverrides: aliases,
      notesForDesigner: (raw['notesForDesigner'] as String?)?.trim() ?? '',
    );
    link.validate();
    return link;
  }

  static String? _cleanOptional(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static List<String> _dedupeNonEmpty(List<String> source) {
    final result = <String>[];
    final seen = <String>{};
    for (final raw in source) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontNoCodePageLink &&
          other.screenId == screenId &&
          other.includeInExport == includeInExport &&
          other.pageSlugOverride == pageSlugOverride &&
          other.routePathOverride == routePathOverride &&
          other.primaryContractId == primaryContractId &&
          listEquals(other.linkedContractIds, linkedContractIds) &&
          mapEquals(other.repoAliasOverrides, repoAliasOverrides) &&
          other.notesForDesigner == notesForDesigner;

  @override
  int get hashCode => Object.hash(
    screenId,
    includeInExport,
    pageSlugOverride,
    routePathOverride,
    primaryContractId,
    Object.hashAll(linkedContractIds),
    Object.hashAllUnordered(<int>[
      for (final e in repoAliasOverrides.entries) Object.hash(e.key, e.value),
    ]),
    notesForDesigner,
  );
}

/// Configuration persistée du pont **Construire › Application no code** sur un [FunctionalDomain].
@immutable
class FrontNoCodeBridgeConfig {
  /// Crée une configuration de pont Front NoCode.
  FrontNoCodeBridgeConfig({
    Map<String, String> exportDirectoryByAppId = const <String, String>{},
    Map<String, FrontNoCodePageLink> pageLinks =
        const <String, FrontNoCodePageLink>{},
    List<String> extraRepositoryContractIds = const <String>[],
    Map<String, String> globalRepoAliasOverrides = const <String, String>{},
    this.lastExportedAt,
  }) : exportDirectoryByAppId = Map<String, String>.unmodifiable(
         <String, String>{
           for (final entry in exportDirectoryByAppId.entries)
             if (entry.value.trim().isNotEmpty)
               entry.key.trim(): entry.value.trim(),
         },
       ),
       pageLinks = Map<String, FrontNoCodePageLink>.unmodifiable(pageLinks),
       extraRepositoryContractIds = List<String>.unmodifiable(
         FrontNoCodePageLink._dedupeNonEmpty(extraRepositoryContractIds),
       ),
       globalRepoAliasOverrides = Map<String, String>.unmodifiable(
         <String, String>{
           for (final entry in globalRepoAliasOverrides.entries)
             if (entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty)
               entry.key.trim(): entry.value.trim(),
         },
       );

  /// Configuration vide par défaut.
  static final FrontNoCodeBridgeConfig empty = FrontNoCodeBridgeConfig();

  /// Clé utilisée dans [exportDirectoryByAppId] pour le périmètre « Domaine global ».
  static const String globalScopeKey = '';

  /// Dossier cible par applicatif Front (`''` pour le domaine global).
  final Map<String, String> exportDirectoryByAppId;

  /// Liens configurés par identifiant d'écran (`FrontendScreenDesignSpec.id`).
  final Map<String, FrontNoCodePageLink> pageLinks;

  /// Identifiants d'objets métier supplémentaires exportés en repos globaux
  /// même s'ils ne sont rattachés à aucune page spécifique.
  final List<String> extraRepositoryContractIds;

  /// Surcharges globales d'alias snake_case (`<contractEntryId> -> <repoAlias>`).
  final Map<String, String> globalRepoAliasOverrides;

  /// Horodatage UTC de la dernière initialisation/synchronisation sur disque.
  final DateTime? lastExportedAt;

  /// Indique si cette configuration contient au moins une information personnalisée.
  bool get hasContent =>
      exportDirectoryByAppId.isNotEmpty ||
      pageLinks.isNotEmpty ||
      extraRepositoryContractIds.isNotEmpty ||
      globalRepoAliasOverrides.isNotEmpty ||
      lastExportedAt != null;

  /// Retourne le dossier d'export mémorisé pour [applicationId] (ou le global si absent).
  String? exportDirectoryFor(String? applicationId) {
    final key = applicationId?.trim() ?? globalScopeKey;
    return exportDirectoryByAppId[key] ??
        (key.isNotEmpty ? exportDirectoryByAppId[globalScopeKey] : null);
  }

  /// Retourne une copie mémorisant [directoryPath] pour [applicationId].
  FrontNoCodeBridgeConfig withExportDirectory(
    String? applicationId,
    String? directoryPath,
  ) {
    final key = applicationId?.trim() ?? globalScopeKey;
    final next = Map<String, String>.from(exportDirectoryByAppId);
    final cleaned = directoryPath?.trim();
    if (cleaned == null || cleaned.isEmpty) {
      next.remove(key);
    } else {
      next[key] = cleaned;
    }
    return copyWith(exportDirectoryByAppId: next);
  }

  /// Retourne une copie mettant à jour [link] pour son [FrontNoCodePageLink.screenId].
  FrontNoCodeBridgeConfig withPageLink(FrontNoCodePageLink link) => copyWith(
    pageLinks: <String, FrontNoCodePageLink>{
      ...pageLinks,
      link.screenId: link,
    },
  );

  /// Vérifie les invariants de la configuration.
  void validate() {
    for (final entry in exportDirectoryByAppId.entries) {
      if (entry.value.length > 1024) {
        throw const FormatException(
          'Un dossier d’export Front NoCode dépasse 1024 caractères.',
        );
      }
    }
    for (final link in pageLinks.values) {
      link.validate();
    }
  }

  /// Retourne une copie modifiée.
  FrontNoCodeBridgeConfig copyWith({
    Map<String, String>? exportDirectoryByAppId,
    Map<String, FrontNoCodePageLink>? pageLinks,
    List<String>? extraRepositoryContractIds,
    Map<String, String>? globalRepoAliasOverrides,
    DateTime? lastExportedAt,
    bool clearLastExportedAt = false,
  }) => FrontNoCodeBridgeConfig(
    exportDirectoryByAppId:
        exportDirectoryByAppId ?? this.exportDirectoryByAppId,
    pageLinks: pageLinks ?? this.pageLinks,
    extraRepositoryContractIds:
        extraRepositoryContractIds ?? this.extraRepositoryContractIds,
    globalRepoAliasOverrides:
        globalRepoAliasOverrides ?? this.globalRepoAliasOverrides,
    lastExportedAt: clearLastExportedAt
        ? null
        : (lastExportedAt ?? this.lastExportedAt),
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (exportDirectoryByAppId.isNotEmpty)
      'exportDirectoryByAppId': exportDirectoryByAppId,
    if (pageLinks.isNotEmpty)
      'pageLinks': <String, Object?>{
        for (final entry in pageLinks.entries) entry.key: entry.value.toJson(),
      },
    if (extraRepositoryContractIds.isNotEmpty)
      'extraRepositoryContractIds': extraRepositoryContractIds,
    if (globalRepoAliasOverrides.isNotEmpty)
      'globalRepoAliasOverrides': globalRepoAliasOverrides,
    if (lastExportedAt != null)
      'lastExportedAt': lastExportedAt!.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory FrontNoCodeBridgeConfig.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontNoCodeBridgeConfig doit être un objet.',
      );
    }
    final dirs = <String, String>{};
    if (raw['exportDirectoryByAppId'] is Map) {
      for (final entry in (raw['exportDirectoryByAppId'] as Map).entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value?.toString().trim() ?? '';
        if (v.isNotEmpty) dirs[k] = v;
      }
    }
    final links = <String, FrontNoCodePageLink>{};
    if (raw['pageLinks'] is Map) {
      for (final entry in (raw['pageLinks'] as Map).entries) {
        final link = FrontNoCodePageLink.fromJson(entry.value);
        links[link.screenId] = link;
      }
    }
    final extras = <String>[
      if (raw['extraRepositoryContractIds'] is List)
        for (final item in raw['extraRepositoryContractIds'] as List)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final globalAliases = <String, String>{};
    if (raw['globalRepoAliasOverrides'] is Map) {
      for (final entry in (raw['globalRepoAliasOverrides'] as Map).entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value?.toString().trim() ?? '';
        if (k.isNotEmpty && v.isNotEmpty) globalAliases[k] = v;
      }
    }
    final lastExport = raw['lastExportedAt'] is String
        ? DateTime.tryParse(raw['lastExportedAt'] as String)?.toUtc()
        : null;
    final config = FrontNoCodeBridgeConfig(
      exportDirectoryByAppId: dirs,
      pageLinks: links,
      extraRepositoryContractIds: extras,
      globalRepoAliasOverrides: globalAliases,
      lastExportedAt: lastExport,
    );
    config.validate();
    return config;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontNoCodeBridgeConfig &&
          mapEquals(other.exportDirectoryByAppId, exportDirectoryByAppId) &&
          mapEquals(other.pageLinks, pageLinks) &&
          listEquals(
            other.extraRepositoryContractIds,
            extraRepositoryContractIds,
          ) &&
          mapEquals(other.globalRepoAliasOverrides, globalRepoAliasOverrides) &&
          other.lastExportedAt == lastExportedAt;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(<int>[
      for (final e in exportDirectoryByAppId.entries)
        Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered(<int>[
      for (final e in pageLinks.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAll(extraRepositoryContractIds),
    Object.hashAllUnordered(<int>[
      for (final e in globalRepoAliasOverrides.entries)
        Object.hash(e.key, e.value),
    ]),
    lastExportedAt,
  );
}
