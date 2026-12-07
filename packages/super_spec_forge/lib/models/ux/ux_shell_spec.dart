/// Modèle immuable d'un cadre applicatif partagé ([UxShellSpec]) compatible
/// avec les shells `SuperDesigner` ([EditorShellConfig] et [ScaffoldPageConfig]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart';

import 'ux_navigation_spec.dart';

/// Spécification immuable d'un cadre applicatif partagé (Shell) réutilisable par
/// plusieurs pages non modales dans `SuperDesigner` (`pageCatalog.shells`).
///
/// Correspond directement à une entrée [EditorShellConfig] associée à un
/// [ScaffoldPageConfig] (`components[id]`) portant le slot `scaffold:outlet`
/// dans sa région `body`.
@immutable
class UxShellSpec {
  /// Construit un cadre applicatif immuable.
  const UxShellSpec({
    required this.id,
    required this.name,
    this.description = '',
    this.pattern = UxShellPattern.navigationRail,
    this.hasAppBar = true,
    this.hasBreadcrumbs = true,
    this.hasGlobalSearch = false,
    this.hasSidebarStart = true,
    this.sidebarStartWidth = 80.0,
    this.hasSidebarEnd = false,
    this.sidebarEndWidth,
    this.hasDrawer = false,
    this.hasEndDrawer = false,
    this.hasBottomNavigationBar = false,
    this.hasFloatingActionButton = false,
    this.hasBottomSheet = false,
    this.headerSpan = ScaffoldHeaderSpan.fullWidth,
    this.responsiveSidebarToDrawer = true,
    this.bodyMode = ScaffoldBodyMode.standard,
    this.extendBody = false,
    this.extendBodyBehindAppBar = false,
  });

  /// Construit un cadre applicatif préconfiguré selon un [UxShellPattern]
  /// avec des dimensions et régions recommandées pour `SuperDesigner`.
  factory UxShellSpec.fromPattern({
    required String id,
    required String name,
    String description = '',
    UxShellPattern pattern = UxShellPattern.navigationRail,
    bool? hasAppBar,
    bool? hasBreadcrumbs,
    bool? hasGlobalSearch,
  }) => switch (pattern) {
    UxShellPattern.navigationRail => UxShellSpec(
      id: id,
      name: name,
      description: description,
      pattern: pattern,
      hasAppBar: hasAppBar ?? true,
      hasBreadcrumbs: hasBreadcrumbs ?? true,
      hasGlobalSearch: hasGlobalSearch ?? false,
      hasSidebarStart: true,
      sidebarStartWidth: 80.0,
      headerSpan: ScaffoldHeaderSpan.fullWidth,
      responsiveSidebarToDrawer: true,
    ),
    UxShellPattern.sidebar => UxShellSpec(
      id: id,
      name: name,
      description: description,
      pattern: pattern,
      hasAppBar: hasAppBar ?? true,
      hasBreadcrumbs: hasBreadcrumbs ?? true,
      hasGlobalSearch: hasGlobalSearch ?? false,
      hasSidebarStart: true,
      sidebarStartWidth: 240.0,
      headerSpan: ScaffoldHeaderSpan.contentOnly,
      responsiveSidebarToDrawer: true,
    ),
    UxShellPattern.topBar => UxShellSpec(
      id: id,
      name: name,
      description: description,
      pattern: pattern,
      hasAppBar: hasAppBar ?? true,
      hasBreadcrumbs: hasBreadcrumbs ?? true,
      hasGlobalSearch: hasGlobalSearch ?? false,
      hasSidebarStart: false,
      sidebarStartWidth: null,
      headerSpan: ScaffoldHeaderSpan.fullWidth,
      responsiveSidebarToDrawer: false,
    ),
    UxShellPattern.tabs => UxShellSpec(
      id: id,
      name: name,
      description: description,
      pattern: pattern,
      hasAppBar: hasAppBar ?? true,
      hasBreadcrumbs: hasBreadcrumbs ?? false,
      hasGlobalSearch: hasGlobalSearch ?? false,
      hasSidebarStart: false,
      sidebarStartWidth: null,
      hasBottomNavigationBar: true,
      headerSpan: ScaffoldHeaderSpan.fullWidth,
      responsiveSidebarToDrawer: false,
    ),
    UxShellPattern.minimal => UxShellSpec(
      id: id,
      name: name,
      description: description,
      pattern: pattern,
      hasAppBar: hasAppBar ?? false,
      hasBreadcrumbs: hasBreadcrumbs ?? false,
      hasGlobalSearch: hasGlobalSearch ?? false,
      hasSidebarStart: false,
      sidebarStartWidth: null,
      headerSpan: ScaffoldHeaderSpan.fullWidth,
      responsiveSidebarToDrawer: false,
    ),
  };

  /// Identifiant stable du cadre (`EditorShellConfig.id` et clé `components[id]`).
  final String id;

  /// Nom lisible du cadre affiché dans SuperSpecForge et SuperDesigner.
  final String name;

  /// Rôle fonctionnel et ergonomique du cadre (ex. espace authentifié, portail public).
  final String description;

  /// Pattern principal de navigation du cadre.
  final UxShellPattern pattern;

  /// Active la barre supérieure (`ScaffoldPageRegion.appBar`).
  final bool hasAppBar;

  /// Indique si un fil d'Ariane contextuel est prévu dans le cadre.
  final bool hasBreadcrumbs;

  /// Indique si une recherche globale transversale est intégrée au cadre.
  final bool hasGlobalSearch;

  /// Active le panneau latéral gauche fixe (`ScaffoldPageRegion.sidebarStart`).
  final bool hasSidebarStart;

  /// Largeur optionnelle (px) du panneau latéral gauche (`48..2000`).
  final double? sidebarStartWidth;

  /// Active le panneau latéral droit fixe (`ScaffoldPageRegion.sidebarEnd`).
  final bool hasSidebarEnd;

  /// Largeur optionnelle (px) du panneau latéral droit (`48..2000`).
  final double? sidebarEndWidth;

  /// Active le tiroir escamotable gauche (`ScaffoldPageRegion.drawer`).
  final bool hasDrawer;

  /// Active le tiroir escamotable droit (`ScaffoldPageRegion.endDrawer`).
  final bool hasEndDrawer;

  /// Active la barre de navigation inférieure (`ScaffoldPageRegion.bottomNavigationBar`).
  final bool hasBottomNavigationBar;

  /// Active le bouton d'action flottant (`ScaffoldPageRegion.floatingActionButton`).
  final bool hasFloatingActionButton;

  /// Active le panneau inférieur persistant (`ScaffoldPageRegion.bottomSheet`).
  final bool hasBottomSheet;

  /// Portée horizontale de la barre d'en-tête (`fullWidth` ou `contentOnly`).
  final ScaffoldHeaderSpan headerSpan;

  /// Replie automatiquement `sidebarStart` dans le `drawer` sur écran étroit.
  final bool responsiveSidebarToDrawer;

  /// Mode d'affichage et de défilement de la zone `body` du `Scaffold`.
  final ScaffoldBodyMode bodyMode;

  /// Étend le contenu `body` derrière la barre de navigation inférieure.
  final bool extendBody;

  /// Étend le contenu `body` derrière la barre supérieure (`appBar`).
  final bool extendBodyBehindAppBar;

  /// Liste ordonnée des régions `ScaffoldPageRegion` actives (incluant toujours `body`).
  List<ScaffoldPageRegion> get enabledRegions => <ScaffoldPageRegion>[
    if (hasAppBar) ScaffoldPageRegion.appBar,
    if (hasSidebarStart) ScaffoldPageRegion.sidebarStart,
    ScaffoldPageRegion.body,
    if (hasSidebarEnd) ScaffoldPageRegion.sidebarEnd,
    if (hasDrawer) ScaffoldPageRegion.drawer,
    if (hasEndDrawer) ScaffoldPageRegion.endDrawer,
    if (hasBottomNavigationBar) ScaffoldPageRegion.bottomNavigationBar,
    if (hasFloatingActionButton) ScaffoldPageRegion.floatingActionButton,
    if (hasBottomSheet) ScaffoldPageRegion.bottomSheet,
  ];

  /// Indique si au moins une région de navigation ou barre d'outils est active.
  bool get hasAnyNavigationRegion =>
      hasAppBar || hasSidebarStart || hasBottomNavigationBar || hasDrawer;

  /// Convertit ce cadre en [EditorShellConfig] pour `EditorPageCatalog.shells`.
  EditorShellConfig toEditorShellConfig() =>
      EditorShellConfig(id: id.trim(), name: name.trim());

  /// Construit le [ScaffoldPageConfig] de base compatible `SuperDesigner` avec
  /// le slot réservé `scaffold:outlet` dans la région `body`.
  ScaffoldPageConfig toBaseScaffoldPageConfig() => ScaffoldPageConfig(
    regions: <ScaffoldPageRegion, bool>{
      if (hasAppBar) ScaffoldPageRegion.appBar: true,
      ScaffoldPageRegion.body: true,
      if (hasSidebarStart) ScaffoldPageRegion.sidebarStart: true,
      if (hasSidebarEnd) ScaffoldPageRegion.sidebarEnd: true,
      if (hasDrawer) ScaffoldPageRegion.drawer: true,
      if (hasEndDrawer) ScaffoldPageRegion.endDrawer: true,
      if (hasBottomNavigationBar) ScaffoldPageRegion.bottomNavigationBar: true,
      if (hasFloatingActionButton)
        ScaffoldPageRegion.floatingActionButton: true,
      if (hasBottomSheet) ScaffoldPageRegion.bottomSheet: true,
    },
    placements: const <ScaffoldPageRegion, List<String>>{
      ScaffoldPageRegion.body: <String>[EditorPageGraph.outletSlotId],
    },
    slotTypes: const <String, String>{
      EditorPageGraph.outletSlotId: EditorPageGraph.outletSlotId,
    },
    headerSpan: headerSpan,
    sidebarStartWidth: hasSidebarStart ? sidebarStartWidth : null,
    sidebarEndWidth: hasSidebarEnd ? sidebarEndWidth : null,
    responsiveSidebarToDrawer: responsiveSidebarToDrawer,
    bodyMode: bodyMode,
    extendBody: extendBody ? true : null,
    extendBodyBehindAppBar: extendBodyBehindAppBar ? true : null,
  );

  /// Vérifie les invariants structurels compatibles avec `SuperDesigner`.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('UxShellSpec.id ne peut pas être vide.');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('UxShellSpec.name ne peut pas être vide.');
    }
    final startW = sidebarStartWidth;
    if (startW != null &&
        (!startW.isFinite ||
            startW < ScaffoldPageConfig.minSidebarWidth ||
            startW > ScaffoldPageConfig.maxSidebarWidth)) {
      throw FormatException(
        'UxShellSpec.sidebarStartWidth doit être compris entre '
        '${ScaffoldPageConfig.minSidebarWidth.toInt()} et '
        '${ScaffoldPageConfig.maxSidebarWidth.toInt()} : $startW',
      );
    }
    final endW = sidebarEndWidth;
    if (endW != null &&
        (!endW.isFinite ||
            endW < ScaffoldPageConfig.minSidebarWidth ||
            endW > ScaffoldPageConfig.maxSidebarWidth)) {
      throw FormatException(
        'UxShellSpec.sidebarEndWidth doit être compris entre '
        '${ScaffoldPageConfig.minSidebarWidth.toInt()} et '
        '${ScaffoldPageConfig.maxSidebarWidth.toInt()} : $endW',
      );
    }
  }

  /// Retourne une copie modifiée de ce cadre applicatif.
  UxShellSpec copyWith({
    String? id,
    String? name,
    String? description,
    UxShellPattern? pattern,
    bool? hasAppBar,
    bool? hasBreadcrumbs,
    bool? hasGlobalSearch,
    bool? hasSidebarStart,
    double? sidebarStartWidth,
    bool clearSidebarStartWidth = false,
    bool? hasSidebarEnd,
    double? sidebarEndWidth,
    bool clearSidebarEndWidth = false,
    bool? hasDrawer,
    bool? hasEndDrawer,
    bool? hasBottomNavigationBar,
    bool? hasFloatingActionButton,
    bool? hasBottomSheet,
    ScaffoldHeaderSpan? headerSpan,
    bool? responsiveSidebarToDrawer,
    ScaffoldBodyMode? bodyMode,
    bool? extendBody,
    bool? extendBodyBehindAppBar,
  }) => UxShellSpec(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    pattern: pattern ?? this.pattern,
    hasAppBar: hasAppBar ?? this.hasAppBar,
    hasBreadcrumbs: hasBreadcrumbs ?? this.hasBreadcrumbs,
    hasGlobalSearch: hasGlobalSearch ?? this.hasGlobalSearch,
    hasSidebarStart: hasSidebarStart ?? this.hasSidebarStart,
    sidebarStartWidth: clearSidebarStartWidth
        ? null
        : (sidebarStartWidth ?? this.sidebarStartWidth),
    hasSidebarEnd: hasSidebarEnd ?? this.hasSidebarEnd,
    sidebarEndWidth: clearSidebarEndWidth
        ? null
        : (sidebarEndWidth ?? this.sidebarEndWidth),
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
    extendBody: extendBody ?? this.extendBody,
    extendBodyBehindAppBar:
        extendBodyBehindAppBar ?? this.extendBodyBehindAppBar,
  );

  /// Sérialise le cadre applicatif en JSON complet.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (description.trim().isNotEmpty) 'description': description,
    'pattern': pattern.name,
    'hasAppBar': hasAppBar,
    'hasBreadcrumbs': hasBreadcrumbs,
    'hasGlobalSearch': hasGlobalSearch,
    'hasSidebarStart': hasSidebarStart,
    if (sidebarStartWidth != null) 'sidebarStartWidth': sidebarStartWidth,
    'hasSidebarEnd': hasSidebarEnd,
    if (sidebarEndWidth != null) 'sidebarEndWidth': sidebarEndWidth,
    'hasDrawer': hasDrawer,
    'hasEndDrawer': hasEndDrawer,
    'hasBottomNavigationBar': hasBottomNavigationBar,
    'hasFloatingActionButton': hasFloatingActionButton,
    'hasBottomSheet': hasBottomSheet,
    'headerSpan': headerSpan.name,
    'responsiveSidebarToDrawer': responsiveSidebarToDrawer,
    'bodyMode': bodyMode.name,
    'extendBody': extendBody,
    'extendBodyBehindAppBar': extendBodyBehindAppBar,
  };

  /// Sérialise le cadre applicatif au format compact en omettant les valeurs par défaut.
  Map<String, Object?> toCompactJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (description.trim().isNotEmpty) 'description': description,
    'pattern': pattern.name,
    if (!hasAppBar) 'hasAppBar': false,
    if (!hasBreadcrumbs) 'hasBreadcrumbs': false,
    if (hasGlobalSearch) 'hasGlobalSearch': true,
    if (!hasSidebarStart) 'hasSidebarStart': false,
    if (sidebarStartWidth != null) 'sidebarStartWidth': sidebarStartWidth,
    if (hasSidebarEnd) 'hasSidebarEnd': true,
    if (sidebarEndWidth != null) 'sidebarEndWidth': sidebarEndWidth,
    if (hasDrawer) 'hasDrawer': true,
    if (hasEndDrawer) 'hasEndDrawer': true,
    if (hasBottomNavigationBar) 'hasBottomNavigationBar': true,
    if (hasFloatingActionButton) 'hasFloatingActionButton': true,
    if (hasBottomSheet) 'hasBottomSheet': true,
    if (headerSpan != ScaffoldHeaderSpan.fullWidth)
      'headerSpan': headerSpan.name,
    if (!responsiveSidebarToDrawer) 'responsiveSidebarToDrawer': false,
    if (bodyMode != ScaffoldBodyMode.standard) 'bodyMode': bodyMode.name,
    if (extendBody) 'extendBody': true,
    if (extendBodyBehindAppBar) 'extendBodyBehindAppBar': true,
  };

  /// Désérialise un cadre applicatif depuis JSON avec normalisation tolérante.
  factory UxShellSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('UxShellSpec doit être un objet JSON.');
    }
    final rawName =
        (raw['name'] as String?)?.trim() ??
        (raw['title'] as String?)?.trim() ??
        '';
    final name = rawName.isEmpty ? 'Cadre principal' : rawName;
    final rawId = (raw['id'] as String?)?.trim() ?? '';
    final id = rawId.isEmpty ? 'shell_${_slugifyId(name)}' : rawId;
    final pattern = UxShellPattern.fromJson(
      raw['pattern'] ?? raw['shellPattern'],
    );
    final preset = UxShellSpec.fromPattern(
      id: id,
      name: name,
      pattern: pattern,
    );

    final rawRegions = raw['regions'];
    final regionsMap = rawRegions is Map ? rawRegions : null;

    bool readRegionBool(String field, String regionKey, bool fallback) {
      if (raw[field] is bool) return raw[field] as bool;
      if (regionsMap != null && regionsMap[regionKey] is bool) {
        return regionsMap[regionKey] as bool;
      }
      return fallback;
    }

    double? parseSidebarWidth(Object? value, double? fallback) {
      if (value == null) return fallback;
      final parsed = switch (value) {
        final num v when v.isFinite => v.toDouble(),
        final String s => double.tryParse(s.trim()),
        _ => null,
      };
      if (parsed == null || !parsed.isFinite) return fallback;
      return parsed.clamp(
        ScaffoldPageConfig.minSidebarWidth,
        ScaffoldPageConfig.maxSidebarWidth,
      );
    }

    final hasSidebarStart = readRegionBool(
      'hasSidebarStart',
      'sidebarStart',
      preset.hasSidebarStart,
    );
    final hasSidebarEnd = readRegionBool(
      'hasSidebarEnd',
      'sidebarEnd',
      preset.hasSidebarEnd,
    );

    final spec = UxShellSpec(
      id: id,
      name: name,
      description: (raw['description'] as String?)?.trim() ?? '',
      pattern: pattern,
      hasAppBar: readRegionBool('hasAppBar', 'appBar', preset.hasAppBar),
      hasBreadcrumbs: raw['hasBreadcrumbs'] is bool
          ? raw['hasBreadcrumbs'] as bool
          : preset.hasBreadcrumbs,
      hasGlobalSearch: raw['hasGlobalSearch'] is bool
          ? raw['hasGlobalSearch'] as bool
          : preset.hasGlobalSearch,
      hasSidebarStart: hasSidebarStart,
      sidebarStartWidth: hasSidebarStart
          ? parseSidebarWidth(
              raw['sidebarStartWidth'],
              preset.sidebarStartWidth,
            )
          : null,
      hasSidebarEnd: hasSidebarEnd,
      sidebarEndWidth: hasSidebarEnd
          ? parseSidebarWidth(raw['sidebarEndWidth'], preset.sidebarEndWidth)
          : null,
      hasDrawer: readRegionBool('hasDrawer', 'drawer', preset.hasDrawer),
      hasEndDrawer: readRegionBool(
        'hasEndDrawer',
        'endDrawer',
        preset.hasEndDrawer,
      ),
      hasBottomNavigationBar: readRegionBool(
        'hasBottomNavigationBar',
        'bottomNavigationBar',
        preset.hasBottomNavigationBar,
      ),
      hasFloatingActionButton: readRegionBool(
        'hasFloatingActionButton',
        'floatingActionButton',
        preset.hasFloatingActionButton,
      ),
      hasBottomSheet: readRegionBool(
        'hasBottomSheet',
        'bottomSheet',
        preset.hasBottomSheet,
      ),
      headerSpan: raw['headerSpan'] is String
          ? ScaffoldHeaderSpan.fromName(raw['headerSpan'] as String)
          : preset.headerSpan,
      responsiveSidebarToDrawer: raw['responsiveSidebarToDrawer'] is bool
          ? raw['responsiveSidebarToDrawer'] as bool
          : preset.responsiveSidebarToDrawer,
      bodyMode: raw['bodyMode'] is String
          ? ScaffoldBodyMode.fromName(raw['bodyMode'] as String)
          : preset.bodyMode,
      extendBody: raw['extendBody'] == true,
      extendBodyBehindAppBar: raw['extendBodyBehindAppBar'] == true,
    );
    spec.validate();
    return spec;
  }

  static String _slugifyId(String input) {
    final lower = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäå]'), 'a')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[òóôõö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return lower.isEmpty ? 'principal' : lower;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UxShellSpec &&
          other.id == id &&
          other.name == name &&
          other.description == description &&
          other.pattern == pattern &&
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
          other.bodyMode == bodyMode &&
          other.extendBody == extendBody &&
          other.extendBodyBehindAppBar == extendBodyBehindAppBar;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    name,
    description,
    pattern,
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
    extendBody,
    extendBodyBehindAppBar,
  ]);
}
