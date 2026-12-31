/// Modèles immuables de conception Frontend d'un domaine fonctionnel :
/// tokens du Design System, références Figma MCP, captures de maquettes,
/// composants UI atomiques et écrans/formulaires ([FrontendDesignSpec]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:yaml/yaml.dart';

import 'contract_stage.dart';
import 'frontend_navigation_spec.dart';
import 'frontend_screen_api_call_spec.dart';
import 'spec_stage_chat.dart';
import 'ux/ux_navigation_spec.dart';
import 'ux/ux_screen_spec.dart';

export 'frontend_navigation_spec.dart';

final RegExp _asciiIdentifierPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
final RegExp _semVerPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
);
final RegExp _hexColorPattern = RegExp(r'^#[0-9A-F]{6}$');

Map<String, String> _cleanStringMap(Object? raw) {
  if (raw is! Map) return const <String, String>{};
  final result = <String, String>{};
  for (final entry in raw.entries) {
    final key = entry.key?.toString().trim() ?? '';
    if (key.isEmpty) continue;
    final val = _extractTokenScalar(entry.value);
    if (val != null && val.isNotEmpty) {
      result[key] = val;
    }
  }
  return Map<String, String>.unmodifiable(result);
}

String? _extractTokenScalar(Object? raw) {
  if (raw == null) return null;
  if (raw is Map) {
    if (raw.containsKey(r'$value')) {
      return _extractTokenScalar(raw[r'$value']);
    }
    if (raw.containsKey('value')) {
      return _extractTokenScalar(raw['value']);
    }
    return null;
  }
  final text = '$raw'.trim();
  return text.isEmpty ? null : text;
}

int _stringMapHash(Map<String, String> map) => Object.hashAllUnordered(<int>[
  for (final entry in map.entries) Object.hash(entry.key, entry.value),
]);

List<String> _cleanStringList(Object? raw) {
  if (raw is String) {
    final trimmed = raw.trim();
    return trimmed.isEmpty ? const <String>[] : <String>[trimmed];
  }
  if (raw is! List) return const <String>[];
  return <String>[
    for (final item in raw)
      if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
  ];
}

int _contractStatesHash(Map<ContractStage, ContractStatus> states) =>
    Object.hashAllUnordered(<int>[
      for (final entry in states.entries) Object.hash(entry.key, entry.value),
    ]);

/// Statut de synchronisation d'une référence de maquette Figma avec le développement.
enum FigmaSyncStatus {
  /// Maquette en cours de conception côté design.
  draft('Brouillon'),

  /// Maquette validée et prête pour l'implémentation.
  readyForDev('Prêt pour dev'),

  /// Maquette désynchronisée à réaligner avec les spécifications.
  outdated('À mettre à jour');

  /// Construit un statut de synchronisation Figma.
  const FigmaSyncStatus(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Résout un statut de synchronisation depuis JSON ou un alias courant, avec repli sur [draft].
  static FigmaSyncStatus fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final status in FigmaSyncStatus.values) {
        if (status.name.toLowerCase() == norm ||
            status.label.toLowerCase() == norm) {
          return status;
        }
      }
      switch (norm) {
        case 'ready_for_dev':
        case 'ready-for-dev':
        case 'ready':
        case 'dev_ready':
        case 'pret_pour_dev':
          return FigmaSyncStatus.readyForDev;
        case 'stale':
        case 'obsolete':
        case 'needs_update':
        case 'a_mettre_a_jour':
          return FigmaSyncStatus.outdated;
        case 'wip':
        case 'brouillon':
          return FigmaSyncStatus.draft;
      }
    }
    return FigmaSyncStatus.draft;
  }
}

/// Référence immuable vers un fichier, composant ou frame Figma exploitable par MCP.
@immutable
class FigmaNodeReference {
  /// Construit une référence de nœud Figma immuable.
  const FigmaNodeReference({
    required this.url,
    this.fileKey = '',
    this.nodeId = '',
    this.frameName = '',
    this.status = FigmaSyncStatus.draft,
    this.notes = '',
  });

  /// Construit une référence en extrayant automatiquement [fileKey] et [nodeId] depuis [rawUrl].
  factory FigmaNodeReference.fromUrl(
    String rawUrl, {
    String frameName = '',
    FigmaSyncStatus status = FigmaSyncStatus.draft,
    String notes = '',
  }) {
    final cleanedUrl = rawUrl.trim();
    final parsed = parseFigmaUrl(cleanedUrl);
    return FigmaNodeReference(
      url: cleanedUrl,
      fileKey: parsed.fileKey,
      nodeId: parsed.nodeId,
      frameName: frameName.trim(),
      status: status,
      notes: notes.trim(),
    );
  }

  /// URL complète vers le fichier ou la frame Figma (`http://` ou `https://`).
  final String url;

  /// Clé de fichier Figma extraite de l'URL (ex. `AbCdEf12345`).
  final String fileKey;

  /// Identifiant de nœud Figma normalisé avec deux-points (ex. `12:34`).
  final String nodeId;

  /// Nom lisible de la frame ou du composant dans Figma.
  final String frameName;

  /// Statut de maturité et d'alignement de la maquette.
  final FigmaSyncStatus status;

  /// Notes complémentaires à destination des développeurs ou de l'agent Build.
  final String notes;

  /// Indique si aucun champ significatif de la référence n'est renseigné.
  bool get isEmpty =>
      url.trim().isEmpty &&
      fileKey.trim().isEmpty &&
      nodeId.trim().isEmpty &&
      frameName.trim().isEmpty &&
      notes.trim().isEmpty;

  /// Indique si au moins une information de référence Figma est présente.
  bool get isNotEmpty => !isEmpty;

  /// Analyse une URL Figma (`/design/`, `/file/`, `/proto/`, `/board/`) et extrait `(fileKey, nodeId)`.
  ///
  /// Retourne `('', '')` lorsque [rawUrl] n'est pas une URL Figma valide, et
  /// normalise `node-id` (`12-34` ou `12%3A34` vers `12:34`, ou `''` si absent).
  static ({String fileKey, String nodeId}) parseFigmaUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return (fileKey: '', nodeId: '');
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return (fileKey: '', nodeId: '');
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return (fileKey: '', nodeId: '');
    }
    final host = uri.host.toLowerCase();
    if (host != 'figma.com' && !host.endsWith('.figma.com')) {
      return (fileKey: '', nodeId: '');
    }
    final segments = uri.pathSegments;
    if (segments.length < 2) return (fileKey: '', nodeId: '');
    final section = segments[0].toLowerCase();
    if (section != 'design' &&
        section != 'file' &&
        section != 'proto' &&
        section != 'board') {
      return (fileKey: '', nodeId: '');
    }
    final key =
        segments.length >= 4 &&
            segments[2].toLowerCase() == 'branch' &&
            segments[3].trim().isNotEmpty
        ? segments[3].trim()
        : segments[1].trim();
    if (key.isEmpty) return (fileKey: '', nodeId: '');
    final rawNodeId =
        uri.queryParameters['node-id'] ?? uri.queryParameters['node_id'] ?? '';
    final normalizedNodeId = _normalizeNodeId(rawNodeId);
    return (fileKey: key, nodeId: normalizedNodeId);
  }

  static String _normalizeNodeId(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return '';
    if (cleaned.contains('%')) {
      try {
        cleaned = Uri.decodeComponent(cleaned).trim();
      } catch (_) {
        // Conserve la chaîne brute si l'encodage pourcentage est malformé.
      }
    }
    return cleaned.replaceAll('-', ':');
  }

  /// Vérifie les invariants de la référence Figma.
  void validate() {
    final trimmedUrl = url.trim();
    if (trimmedUrl.isNotEmpty &&
        !trimmedUrl.startsWith('http://') &&
        !trimmedUrl.startsWith('https://')) {
      throw FormatException(
        'FigmaNodeReference.url doit commencer par http:// ou https:// : $url',
      );
    }
  }

  /// Retourne une copie modifiée de cette référence Figma.
  FigmaNodeReference copyWith({
    String? url,
    String? fileKey,
    String? nodeId,
    String? frameName,
    FigmaSyncStatus? status,
    String? notes,
  }) => FigmaNodeReference(
    url: url ?? this.url,
    fileKey: fileKey ?? this.fileKey,
    nodeId: nodeId ?? this.nodeId,
    frameName: frameName ?? this.frameName,
    status: status ?? this.status,
    notes: notes ?? this.notes,
  );

  /// Sérialise la référence Figma en objet JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'url': url,
    'fileKey': fileKey,
    'nodeId': nodeId,
    'frameName': frameName,
    'status': status.name,
    'notes': notes,
  };

  /// Désérialise une référence Figma depuis un objet JSON.
  factory FigmaNodeReference.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FigmaNodeReference doit être un objet JSON.',
      );
    }
    final url = (raw['url'] as String?)?.trim() ?? '';
    final parsed = parseFigmaUrl(url);
    final explicitKey = (raw['fileKey'] as String?)?.trim() ?? '';
    final explicitNodeId = _normalizeNodeId((raw['nodeId'] as String?) ?? '');
    final reference = FigmaNodeReference(
      url: url,
      fileKey: explicitKey.isNotEmpty ? explicitKey : parsed.fileKey,
      nodeId: explicitNodeId.isNotEmpty ? explicitNodeId : parsed.nodeId,
      frameName: (raw['frameName'] as String?)?.trim() ?? '',
      status: FigmaSyncStatus.fromJson(raw['status']),
      notes: (raw['notes'] as String?)?.trim() ?? '',
    );
    reference.validate();
    return reference;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FigmaNodeReference &&
          other.url == url &&
          other.fileKey == fileKey &&
          other.nodeId == nodeId &&
          other.frameName == frameName &&
          other.status == status &&
          other.notes == notes;

  @override
  int get hashCode =>
      Object.hash(url, fileKey, nodeId, frameName, status, notes);
}

/// Capture d'écran ou maquette visuelle stockée localement dans le workspace.
@immutable
class FrontendMockupSnapshot {
  /// Construit une capture de maquette immuable.
  const FrontendMockupSnapshot({
    required this.id,
    required this.label,
    required this.relativePath,
    this.mimeType = 'image/png',
    this.addedAt,
  });

  /// Identifiant unique de la capture.
  final String id;

  /// Légende descriptive de la maquette.
  final String label;

  /// Chemin relatif au dossier du workspace (sans traversée `..`).
  final String relativePath;

  /// Type MIME de l'image stockée (par défaut `'image/png'`).
  final String mimeType;

  /// Date d'ajout optionnelle en UTC.
  final DateTime? addedAt;

  /// Vérifie la présence des identifiants et l'absence de traversée de chemin `..`.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FrontendMockupSnapshot.id ne peut pas être vide.',
      );
    }
    final cleanPath = relativePath.trim();
    if (cleanPath.isEmpty) {
      throw const FormatException(
        'FrontendMockupSnapshot.relativePath ne peut pas être vide.',
      );
    }
    if (cleanPath.contains('..')) {
      throw FormatException(
        'FrontendMockupSnapshot.relativePath interdit toute traversée ".." : $relativePath',
      );
    }
  }

  /// Retourne une copie modifiée de la capture de maquette.
  FrontendMockupSnapshot copyWith({
    String? id,
    String? label,
    String? relativePath,
    String? mimeType,
    DateTime? addedAt,
    bool clearAddedAt = false,
  }) => FrontendMockupSnapshot(
    id: id ?? this.id,
    label: label ?? this.label,
    relativePath: relativePath ?? this.relativePath,
    mimeType: mimeType ?? this.mimeType,
    addedAt: clearAddedAt ? null : (addedAt ?? this.addedAt),
  );

  /// Sérialise la capture de maquette en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'relativePath': relativePath,
    'mimeType': mimeType,
    if (addedAt != null) 'addedAt': addedAt!.toUtc().toIso8601String(),
  };

  /// Désérialise une capture de maquette depuis JSON.
  factory FrontendMockupSnapshot.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendMockupSnapshot doit être un objet JSON.',
      );
    }
    final rawMime = (raw['mimeType'] as String?)?.trim() ?? '';
    final rawAddedAt = raw['addedAt'];
    final parsedAddedAt = rawAddedAt is String && rawAddedAt.trim().isNotEmpty
        ? DateTime.tryParse(rawAddedAt.trim())?.toUtc()
        : null;
    final item = FrontendMockupSnapshot(
      id: (raw['id'] as String?)?.trim() ?? '',
      label: (raw['label'] as String?)?.trim() ?? '',
      relativePath: (raw['relativePath'] as String?)?.trim() ?? '',
      mimeType: rawMime.isEmpty ? 'image/png' : rawMime,
      addedAt: parsedAddedAt,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendMockupSnapshot &&
          other.id == id &&
          other.label == label &&
          other.relativePath == relativePath &&
          other.mimeType == mimeType &&
          other.addedAt == addedAt;

  @override
  int get hashCode =>
      Object.hash(id, label, relativePath, mimeType, addedAt);
}

/// Niveau granulaire d'un composant UI selon l'Atomic Design.
enum FrontendAtomicLevel {
  /// Composant élémentaire indivisible (bouton, badge, champ simple, icône).
  atom('Atome'),

  /// Assemblage fonctionnel léger de plusieurs atomes (barre de recherche, carte KPI).
  molecule('Molécule'),

  /// Bloc métier structuré et autonome (en-tête, tableau filtrable, panneau détail).
  organism('Organisme'),

  /// Squelette de mise en page réutilisable entre plusieurs écrans.
  template('Template');

  /// Construit un niveau d'Atomic Design.
  const FrontendAtomicLevel(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Résout un niveau atomique depuis JSON ou un alias courant, avec repli sur [molecule].
  static FrontendAtomicLevel fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final level in FrontendAtomicLevel.values) {
        if (level.name.toLowerCase() == norm ||
            level.label.toLowerCase() == norm) {
          return level;
        }
      }
      switch (norm) {
        case 'atoms':
        case 'atome':
        case 'atomes':
          return FrontendAtomicLevel.atom;
        case 'molecules':
        case 'molécules':
          return FrontendAtomicLevel.molecule;
        case 'organisms':
        case 'organisme':
        case 'organismes':
          return FrontendAtomicLevel.organism;
        case 'templates':
        case 'layout':
        case 'page_template':
          return FrontendAtomicLevel.template;
      }
    }
    return FrontendAtomicLevel.molecule;
  }
}

/// Sections rédactionnelles extraites d'un document `DESIGN.md`.
@immutable
class DesignMarkdownSections {
  /// Construit un ensemble immuable de sections `DESIGN.md`.
  const DesignMarkdownSections({
    this.visualThemeOverview = '',
    this.uxRules = '',
    this.accessibilityRules = '',
    this.responsiveConventions = '',
    this.layoutPrinciples = '',
    this.depthAndElevation = '',
    this.interactionStatesAndMotion = '',
    this.dosAndDonts = '',
    this.voiceAndMicrocopy = '',
    this.knownGaps = '',
  });

  /// Identité visuelle, atmosphère, langage de formes et caractéristiques clés.
  final String visualThemeOverview;

  /// Règles UX (hiérarchie d'actions, parcours, confirmations, feedback).
  final String uxRules;

  /// Règles d'accessibilité (WCAG, contraste, clavier, focus, ARIA/Semantics).
  final String accessibilityRules;

  /// Conventions responsive (breakpoints, stratégie de repli, cibles tactiles).
  final String responsiveConventions;

  /// Principes de mise en page, grille, largeurs max et espaces blancs.
  final String layoutPrinciples;

  /// Profondeur, élévation, ombres portées, filets et surfaces/overlays.
  final String depthAndElevation;

  /// États d'interaction (hover/active/focus/disabled, 4 états UI) et motion.
  final String interactionStatesAndMotion;

  /// Garde-fous explicites Do's & Don'ts.
  final String dosAndDonts;

  /// Ton éditorial, micro-copie et conventions de formatage.
  final String voiceAndMicrocopy;

  /// Limites connues et éléments volontairement hors périmètre.
  final String knownGaps;

  /// Nombre de sections non vides extraites.
  int get populatedCount => <String>[
    visualThemeOverview,
    uxRules,
    accessibilityRules,
    responsiveConventions,
    layoutPrinciples,
    depthAndElevation,
    interactionStatesAndMotion,
    dosAndDonts,
    voiceAndMicrocopy,
    knownGaps,
  ].where((s) => s.trim().isNotEmpty).length;
}

/// Résultat immuable d'un import unifié de `DESIGN.md` (compatible `getdesign.md`
/// et `super_container_layout`) alimentant à la fois `DESIGN.md` et `TOKENS.json`.
@immutable
class DesignMarkdownImportResult {
  /// Construit le résultat d'import unifié.
  const DesignMarkdownImportResult({
    required this.tokens,
    required this.importedSectionsCount,
    required this.importedTokensCount,
  });

  /// Spécification fusionnée et validée.
  final FrontendDesignTokensSpec tokens;

  /// Nombre de sections rédactionnelles `DESIGN.md` extraites et appliquées.
  final int importedSectionsCount;

  /// Nombre de tokens (`colors`, `spacing`, `rounded`, `typography`) extraits du frontmatter.
  final int importedTokensCount;
}

/// Tokens et règles du Design System Frontend d'un domaine fonctionnel :
/// charte `DESIGN.md` (10 sections structurées), `TOKENS.json` (couleurs,
/// espacements, rayons, typographie) et source visuelle officielle Figma.
@immutable
class FrontendDesignTokensSpec {
  /// Construit les tokens du Design System en normalisant les couleurs `#RRGGBB` en majuscules.
  FrontendDesignTokensSpec({
    String primaryHex = '#3F51B5',
    String secondaryHex = '#0F766E',
    String neutralHex = '#64748B',
    this.themeMode = 'system',
    this.surfaceStyle = 'material',
    this.fontFamily = 'Inter',
    this.monoFontFamily = 'JetBrains Mono',
    this.spacingUnitPx = 8,
    this.borderRadiusPx = 12.0,
    this.density = UxDensityProfile.compact,
    this.wcagLevel = 'AA',
    this.figmaLibrary,
    List<String> conventions = const <String>[],
    String visualThemeOverview = '',
    String uxRules = '',
    String accessibilityRules = '',
    String responsiveConventions = '',
    String layoutPrinciples = '',
    String depthAndElevation = '',
    String interactionStatesAndMotion = '',
    String dosAndDonts = '',
    String voiceAndMicrocopy = '',
    String knownGaps = '',
    Map<String, String> colorTokens = const <String, String>{},
    Map<String, String> spacingTokens = const <String, String>{},
    Map<String, String> radiusTokens = const <String, String>{},
    Map<String, String> typographyTokens = const <String, String>{},
  }) : primaryHex = normalizeHexColor(primaryHex, fallback: primaryHex.trim()),
       secondaryHex = normalizeHexColor(
         secondaryHex,
         fallback: secondaryHex.trim(),
       ),
       neutralHex = normalizeHexColor(neutralHex, fallback: neutralHex.trim()),
       conventions = List<String>.unmodifiable(conventions),
       visualThemeOverview = visualThemeOverview.trim(),
       uxRules = uxRules.trim(),
       accessibilityRules = accessibilityRules.trim(),
       responsiveConventions = responsiveConventions.trim(),
       layoutPrinciples = layoutPrinciples.trim(),
       depthAndElevation = depthAndElevation.trim(),
       interactionStatesAndMotion = interactionStatesAndMotion.trim(),
       dosAndDonts = dosAndDonts.trim(),
       voiceAndMicrocopy = voiceAndMicrocopy.trim(),
       knownGaps = knownGaps.trim(),
       colorTokens = Map<String, String>.unmodifiable(
         _sanitizeExtraTokenMap(
           colorTokens,
           reservedKeys: const <String>{'primary', 'secondary', 'neutral'},
         ),
       ),
       spacingTokens = Map<String, String>.unmodifiable(
         _sanitizeExtraTokenMap(
           spacingTokens,
           reservedKeys: const <String>{'unit', 'borderRadius'},
         ),
       ),
       radiusTokens = Map<String, String>.unmodifiable(
         _sanitizeExtraTokenMap(radiusTokens, reservedKeys: const <String>{}),
       ),
       typographyTokens = Map<String, String>.unmodifiable(
         _sanitizeExtraTokenMap(
           typographyTokens,
           reservedKeys: const <String>{'fontFamily', 'monoFontFamily'},
         ),
       );

  const FrontendDesignTokensSpec._empty()
    : primaryHex = '#3F51B5',
      secondaryHex = '#0F766E',
      neutralHex = '#64748B',
      themeMode = 'system',
      surfaceStyle = 'material',
      fontFamily = 'Inter',
      monoFontFamily = 'JetBrains Mono',
      spacingUnitPx = 8,
      borderRadiusPx = 12.0,
      density = UxDensityProfile.compact,
      wcagLevel = 'AA',
      figmaLibrary = null,
      conventions = const <String>[],
      visualThemeOverview = '',
      uxRules = '',
      accessibilityRules = '',
      responsiveConventions = '',
      layoutPrinciples = '',
      depthAndElevation = '',
      interactionStatesAndMotion = '',
      dosAndDonts = '',
      voiceAndMicrocopy = '',
      knownGaps = '',
      colorTokens = const <String, String>{},
      spacingTokens = const <String, String>{},
      radiusTokens = const <String, String>{},
      typographyTokens = const <String, String>{};

  static Map<String, String> _sanitizeExtraTokenMap(
    Map<String, String> source, {
    required Set<String> reservedKeys,
  }) {
    final out = <String, String>{};
    for (final entry in source.entries) {
      final k = entry.key.trim();
      final v = entry.value.trim();
      if (k.isEmpty || v.isEmpty || reservedKeys.contains(k)) continue;
      out[k] = v;
    }
    return out;
  }

  /// Configuration de tokens par défaut considérée comme vierge.
  static const FrontendDesignTokensSpec empty =
      FrontendDesignTokensSpec._empty();

  /// Couleur primaire de marque au format `#RRGGBB` majuscule.
  final String primaryHex;

  /// Couleur secondaire / d'accent complémentaire au format `#RRGGBB` majuscule.
  final String secondaryHex;

  /// Couleur neutre structurelle (surfaces / bordures / texte secondaire) `#RRGGBB`.
  final String neutralHex;

  /// Mode de luminosité supporté (`'system'`, `'light'` ou `'dark'`).
  final String themeMode;

  /// Style visuel des surfaces (`'material'`, `'liquidGlass'` ou `'neumorphism'`).
  final String surfaceStyle;

  /// Police typographique principale de l'interface.
  final String fontFamily;

  /// Police à chasse fixe pour codes, identifiants et montants tabulaires.
  final String monoFontFamily;

  /// Unité de base de la grille d'espacement en pixels (`2..16`).
  final int spacingUnitPx;

  /// Rayon d'arrondi nominal des conteneurs et cartes en pixels (`0..32`).
  final double borderRadiusPx;

  /// Profil de densité spatiale appliqué aux vues et collections.
  final UxDensityProfile density;

  /// Niveau cible de conformité d'accessibilité WCAG (`'AA'` ou `'AAA'`).
  final String wcagLevel;

  /// Référence optionnelle vers la source visuelle officielle Figma du Design System.
  final FigmaNodeReference? figmaLibrary;

  /// Conventions transverses de nommage, tokens sémantiques, theming et accessibilité.
  final List<String> conventions;

  /// Identité visuelle & atmosphère consignées dans `DESIGN.md`.
  final String visualThemeOverview;

  /// Règles UX consignées dans `DESIGN.md`.
  final String uxRules;

  /// Règles d'accessibilité consignées dans `DESIGN.md`.
  final String accessibilityRules;

  /// Conventions responsive (breakpoints, repli, cibles tactiles) consignées dans `DESIGN.md`.
  final String responsiveConventions;

  /// Principes de mise en page, grille et espaces blancs consignés dans `DESIGN.md`.
  final String layoutPrinciples;

  /// Profondeur, élévation, ombres et surfaces consignées dans `DESIGN.md`.
  final String depthAndElevation;

  /// États d'interaction (hover/focus/active/disabled, 4 états UI) et motion consignés dans `DESIGN.md`.
  final String interactionStatesAndMotion;

  /// Garde-fous Do's & Don'ts consignés dans `DESIGN.md`.
  final String dosAndDonts;

  /// Ton éditorial & micro-copie consignés dans `DESIGN.md`.
  final String voiceAndMicrocopy;

  /// Limites connues & hors périmètre consignés dans `DESIGN.md`.
  final String knownGaps;

  /// Tokens de couleurs additionnels de `TOKENS.json` (en complément de primary/secondary/neutral).
  final Map<String, String> colorTokens;

  /// Tokens d'espacements additionnels de `TOKENS.json` (en complément de unit/borderRadius).
  final Map<String, String> spacingTokens;

  /// Tokens de rayons d'arrondi (`rounded`) de `TOKENS.json` (ex. `xs: 4px`, `md: 14px`, `full: 9999px`).
  final Map<String, String> radiusTokens;

  /// Tokens typographiques additionnels de `TOKENS.json` (en complément de fontFamily/monoFontFamily).
  final Map<String, String> typographyTokens;

  /// Vrai dès qu'au moins un token, une règle `DESIGN.md` ou une convention diffère de [empty].
  bool get hasContent => this != empty;

  /// Vrai si au moins une section `DESIGN.md` est renseignée.
  bool get hasDesignMd =>
      visualThemeOverview.isNotEmpty ||
      uxRules.isNotEmpty ||
      accessibilityRules.isNotEmpty ||
      responsiveConventions.isNotEmpty ||
      layoutPrinciples.isNotEmpty ||
      depthAndElevation.isNotEmpty ||
      interactionStatesAndMotion.isNotEmpty ||
      dosAndDonts.isNotEmpty ||
      voiceAndMicrocopy.isNotEmpty ||
      knownGaps.isNotEmpty;

  /// Carte complète des tokens de couleurs exposés dans `TOKENS.json`.
  Map<String, String> get resolvedColorTokens => Map<String, String>.unmodifiable(
    <String, String>{
      'primary': primaryHex,
      'secondary': secondaryHex,
      'neutral': neutralHex,
      ...colorTokens,
    },
  );

  /// Carte complète des tokens d'espacements exposés dans `TOKENS.json`.
  Map<String, String> get resolvedSpacingTokens {
    final radiusLabel = borderRadiusPx == borderRadiusPx.roundToDouble()
        ? '${borderRadiusPx.round()}px'
        : '${borderRadiusPx}px';
    return Map<String, String>.unmodifiable(<String, String>{
      'unit': '${spacingUnitPx}px',
      'borderRadius': radiusLabel,
      ...spacingTokens,
    });
  }

  /// Carte complète des tokens typographiques exposés dans `TOKENS.json`.
  Map<String, String> get resolvedTypographyTokens =>
      Map<String, String>.unmodifiable(<String, String>{
        'fontFamily': fontFamily,
        'monoFontFamily': monoFontFamily,
        ...typographyTokens,
      });

  /// Sérialise les tokens (`colors`, `spacing`, `rounded` si présent, `typography`) au format `TOKENS.json`.
  Map<String, Map<String, String>> toTokensJsonMap() =>
      <String, Map<String, String>>{
        'colors': resolvedColorTokens,
        'spacing': resolvedSpacingTokens,
        if (radiusTokens.isNotEmpty) 'rounded': radiusTokens,
        'typography': resolvedTypographyTokens,
      };

  /// Formate les tokens (`colors`, `spacing`, `rounded`, `typography`) en chaîne JSON indentée `TOKENS.json`.
  String toTokensJsonString() =>
      const JsonEncoder.withIndent('  ').convert(toTokensJsonMap());

  /// Génère le document Markdown `DESIGN.md` complet regroupant les 10 sections
  /// (les 3 sections cœur sont toujours incluses ; les sections complémentaires
  /// sont incluses dès qu'elles sont renseignées ou si [includeEmptyOptionalSections] vaut `true`).
  String toDesignMarkdown({
    String title = 'Design System',
    bool includeEmptyOptionalSections = false,
  }) {
    final cleanTitle = title.trim().isEmpty ? 'Design System' : title.trim();
    final effectiveUx = uxRules.isNotEmpty
        ? uxRules
        : (conventions.isNotEmpty
              ? conventions.map((c) => '- $c').join('\n')
              : '_Aucune règle UX renseignée._');
    final effectiveA11y = accessibilityRules.isNotEmpty
        ? accessibilityRules
        : '_Aucune règle d’accessibilité renseignée._';
    final effectiveResponsive = responsiveConventions.isNotEmpty
        ? responsiveConventions
        : '_Aucune convention responsive renseignée._';

    final buf = StringBuffer()..writeln('# $cleanTitle — DESIGN.md');

    void writeOptional(String heading, String content, String placeholder) {
      if (content.isEmpty && !includeEmptyOptionalSections) return;
      buf
        ..writeln()
        ..writeln('## $heading')
        ..writeln(content.isEmpty ? placeholder : content);
    }

    writeOptional(
      'Identité visuelle & Atmosphère',
      visualThemeOverview,
      '_Aucune identité visuelle renseignée._',
    );
    buf
      ..writeln()
      ..writeln('## Règles UX')
      ..writeln(effectiveUx)
      ..writeln()
      ..writeln('## Règles d’accessibilité')
      ..writeln(effectiveA11y)
      ..writeln()
      ..writeln('## Conventions responsive')
      ..writeln(effectiveResponsive);

    writeOptional(
      'Principes de mise en page & Grille',
      layoutPrinciples,
      '_Aucun principe de mise en page renseigné._',
    );
    writeOptional(
      'Profondeur, Élévation & Surfaces',
      depthAndElevation,
      '_Aucune règle d’élévation renseignée._',
    );
    writeOptional(
      'États d’interaction & Motion',
      interactionStatesAndMotion,
      '_Aucune règle d’interaction ou de motion renseignée._',
    );
    writeOptional(
      'Do’s & Don’ts',
      dosAndDonts,
      '_Aucun garde-fou Do’s & Don’ts renseigné._',
    );
    writeOptional(
      'Ton éditorial & Micro-copie',
      voiceAndMicrocopy,
      '_Aucune consigne éditoriale renseignée._',
    );
    writeOptional(
      'Limites connues / Hors périmètre',
      knownGaps,
      '_Aucune limite connue renseignée._',
    );

    return buf.toString();
  }

  /// Sépare un éventuel frontmatter YAML en tête de [rawMarkdown] du corps Markdown.
  static ({String? frontmatterYaml, String body}) _splitFrontmatter(
    String rawMarkdown,
  ) {
    final normalized = rawMarkdown.replaceAll('\r\n', '\n').trim();
    if (!normalized.startsWith('---')) {
      return (frontmatterYaml: null, body: normalized);
    }
    final firstNewline = normalized.indexOf('\n');
    if (firstNewline == -1) {
      return (frontmatterYaml: null, body: normalized);
    }
    final closingMatch = RegExp(
      r'\n---[ \t]*(?:\n|$)',
    ).firstMatch(normalized.substring(firstNewline));
    if (closingMatch == null) {
      return (frontmatterYaml: null, body: normalized);
    }
    final yamlStart = firstNewline + 1;
    final yamlEnd = firstNewline + closingMatch.start;
    final bodyStart = firstNewline + closingMatch.end;
    return (
      frontmatterYaml: normalized.substring(yamlStart, yamlEnd),
      body: normalized.substring(bodyStart).trim(),
    );
  }

  static String? _classifyDesignMdHeading(String rawHeading) {
    final cleaned = rawHeading
        .trim()
        .replaceFirst(RegExp(r'^\d+[\.\)\-:\s]+'), '')
        .toLowerCase();
    if (cleaned.endsWith('design.md')) return null;

    if (cleaned.contains('known gap') ||
        cleaned.contains('limites connues') ||
        cleaned.contains('hors périmètre') ||
        cleaned.contains('hors perimetre') ||
        cleaned.contains('out of scope') ||
        cleaned.contains('limitations')) {
      return 'knownGaps';
    }
    if (cleaned.contains("do's") ||
        cleaned.contains('do’s') ||
        cleaned.contains("don't") ||
        cleaned.contains('don’t') ||
        cleaned.contains('garde-fou') ||
        cleaned.contains('bonnes pratiques')) {
      return 'dosAndDonts';
    }
    if (cleaned.contains('accessibilit') ||
        cleaned.contains('a11y') ||
        cleaned.contains('wcag')) {
      return 'accessibilityRules';
    }
    if (cleaned.contains('responsive') ||
        cleaned.contains('breakpoint') ||
        cleaned.contains('rupture')) {
      return 'responsiveConventions';
    }
    if (cleaned.contains('interaction') ||
        cleaned.contains('motion') ||
        cleaned.contains('animation') ||
        cleaned.contains('états') ||
        cleaned.contains('etats')) {
      return 'interactionStatesAndMotion';
    }
    if (cleaned.contains('ton éditorial') ||
        cleaned.contains('ton editorial') ||
        cleaned.contains('micro-copie') ||
        cleaned.contains('microcopy') ||
        cleaned.contains('voice') ||
        cleaned.contains('tone')) {
      return 'voiceAndMicrocopy';
    }
    if (cleaned.contains('elevation') ||
        cleaned.contains('élévation') ||
        cleaned.contains('depth') ||
        cleaned.contains('profondeur') ||
        cleaned.contains('ombres') ||
        cleaned.contains('shadow')) {
      return 'depthAndElevation';
    }
    if (cleaned.contains('layout') ||
        cleaned.contains('mise en page') ||
        cleaned.contains('grille') ||
        cleaned.contains('grid')) {
      return 'layoutPrinciples';
    }
    if (cleaned.contains('overview') ||
        cleaned.contains('visual theme') ||
        cleaned.contains('atmosphere') ||
        cleaned.contains('atmosphère') ||
        cleaned.contains('identité visuelle') ||
        cleaned.contains('identite visuelle')) {
      return 'visualThemeOverview';
    }
    if (cleaned.contains('ux') || cleaned.contains('ergonomie')) {
      return 'uxRules';
    }
    // Sections déjà couvertes par TOKENS.json ou l'onglet Composants UI
    // (ex. ## Colors, ## Typography, ## Components, ## Agent Prompt Guide).
    return 'ignored';
  }

  /// Extrait toutes les sections structurées d'un document `DESIGN.md` brut
  /// (compatible `getdesign.md`, `super_container_layout` et format natif).
  static DesignMarkdownSections parseDesignMarkdown(String rawMarkdown) {
    final split = _splitFrontmatter(rawMarkdown);
    final body = split.body;
    if (body.isEmpty) {
      return const DesignMarkdownSections();
    }

    final buffers = <String, StringBuffer>{
      'visualThemeOverview': StringBuffer(),
      'uxRules': StringBuffer(),
      'accessibilityRules': StringBuffer(),
      'responsiveConventions': StringBuffer(),
      'layoutPrinciples': StringBuffer(),
      'depthAndElevation': StringBuffer(),
      'interactionStatesAndMotion': StringBuffer(),
      'dosAndDonts': StringBuffer(),
      'voiceAndMicrocopy': StringBuffer(),
      'knownGaps': StringBuffer(),
    };

    String? activeSection;
    var matchedKnownSection = false;
    final fallbackLines = <String>[];

    for (final line in body.split('\n')) {
      final headingMatch = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(line.trim());
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final headingText = headingMatch.group(2)!.trim();
        if (level == 1 && headingText.toLowerCase().endsWith('design.md')) {
          continue;
        }
        // Les sous-titres ###..###### restent rattachés à la section ## parente
        // (ex. ### Touch Targets et ### Collapsing Strategy sous ## Responsive Behavior).
        if (level >= 3 && activeSection != null) {
          if (activeSection != 'ignored') {
            buffers[activeSection]!.writeln(line);
          }
          continue;
        }
        final classified = _classifyDesignMdHeading(headingText);
        if (classified == null) {
          continue;
        }
        activeSection = classified;
        if (classified != 'ignored') {
          matchedKnownSection = true;
        } else {
          fallbackLines.add(line);
        }
        continue;
      }

      if (activeSection != null && activeSection != 'ignored') {
        buffers[activeSection]!.writeln(line);
      } else if (activeSection == null) {
        fallbackLines.add(line);
      }
    }

    String cleanBlock(String key) {
      final trimmed = buffers[key]!.toString().trim();
      if (trimmed.startsWith('_Aucune ') || trimmed.startsWith('_Aucun ')) {
        return '';
      }
      return trimmed;
    }

    var ux = cleanBlock('uxRules');
    if (!matchedKnownSection && fallbackLines.isNotEmpty) {
      ux = fallbackLines.join('\n').trim();
    }

    return DesignMarkdownSections(
      visualThemeOverview: cleanBlock('visualThemeOverview'),
      uxRules: ux,
      accessibilityRules: cleanBlock('accessibilityRules'),
      responsiveConventions: cleanBlock('responsiveConventions'),
      layoutPrinciples: cleanBlock('layoutPrinciples'),
      depthAndElevation: cleanBlock('depthAndElevation'),
      interactionStatesAndMotion: cleanBlock('interactionStatesAndMotion'),
      dosAndDonts: cleanBlock('dosAndDonts'),
      voiceAndMicrocopy: cleanBlock('voiceAndMicrocopy'),
      knownGaps: cleanBlock('knownGaps'),
    );
  }

  /// Importe un fichier `DESIGN.md` complet (format natif, `getdesign.md` ou
  /// `super_container_layout`) : alimente **à la fois** les sections `DESIGN.md`
  /// et les tokens `TOKENS.json` extraits du frontmatter YAML lorsqu'il est présent.
  DesignMarkdownImportResult importDesignMarkdown(String rawMarkdown) {
    final split = _splitFrontmatter(rawMarkdown);
    final sections = parseDesignMarkdown(rawMarkdown);

    var nextPrimary = primaryHex;
    var nextSecondary = secondaryHex;
    var nextNeutral = neutralHex;
    var nextThemeMode = themeMode;
    var nextSurfaceStyle = surfaceStyle;
    var nextFont = fontFamily;
    var nextMono = monoFontFamily;
    var nextSpacingUnit = spacingUnitPx;
    var nextBorderRadius = borderRadiusPx;
    final nextColorTokens = <String, String>{...colorTokens};
    final nextSpacingTokens = <String, String>{...spacingTokens};
    final nextRadiusTokens = <String, String>{...radiusTokens};
    final nextTypographyTokens = <String, String>{...typographyTokens};
    var importedTokensCount = 0;
    var frontmatterDescription = '';

    final yamlText = split.frontmatterYaml;
    if (yamlText != null && yamlText.trim().isNotEmpty) {
      try {
        final dynamic parsedYaml = loadYaml(yamlText);
        if (parsedYaml is Map) {
          final desc = parsedYaml['description']?.toString().trim() ?? '';
          if (desc.isNotEmpty) {
            frontmatterDescription = desc;
          }

          // 1. Format super_container_layout (accent, canvasColor, cardRadius, fontFamily, mode, surfaceSystem).
          final accent = parsedYaml['accent']?.toString().trim() ?? '';
          if (accent.isNotEmpty) {
            final normalized = normalizeHexColor(accent, fallback: '');
            if (normalized.isNotEmpty) {
              nextPrimary = normalized;
              importedTokensCount++;
            }
          }
          final rawMode = parsedYaml['mode']?.toString().trim() ?? '';
          if (rawMode.isNotEmpty) {
            nextThemeMode = _normalizeThemeMode(rawMode);
          }
          final rawSurface =
              parsedYaml['surfaceSystem']?.toString().trim() ?? '';
          if (rawSurface.isNotEmpty) {
            nextSurfaceStyle = _normalizeSurfaceStyle(rawSurface);
          }
          final rawFrontFont =
              parsedYaml['fontFamily']?.toString().trim() ?? '';
          if (rawFrontFont.isNotEmpty) {
            nextFont = _extractPrimaryFontName(rawFrontFont);
            importedTokensCount++;
          }
          final rawCardRadius = parsedYaml['cardRadius'];
          if (rawCardRadius != null) {
            final parsedR = _parsePxDouble('$rawCardRadius');
            if (parsedR != null && parsedR.isFinite) {
              nextBorderRadius = parsedR.clamp(0.0, 32.0);
              importedTokensCount++;
            }
          }
          const flatColorKeys = <String, String>{
            'canvasColor': 'canvas',
            'surfaceColor': 'surface',
            'textColor': 'text',
            'mutedTextColor': 'muted',
            'borderColor': 'border',
          };
          for (final mapping in flatColorKeys.entries) {
            final rawVal = parsedYaml[mapping.key]?.toString().trim() ?? '';
            if (rawVal.isEmpty) continue;
            final normalized = normalizeHexColor(rawVal, fallback: rawVal);
            if (mapping.value == 'muted' &&
                !parsedYaml.containsKey('colors')) {
              if (_hexColorPattern.hasMatch(normalized)) {
                nextNeutral = normalized;
              }
            }
            nextColorTokens[mapping.value] = normalized;
            importedTokensCount++;
          }

          // 2. Format getdesign.md : colors, spacing, rounded/radii, typography.
          final rawColors = parsedYaml['colors'] ?? parsedYaml['couleurs'];
          if (rawColors is Map) {
            nextColorTokens.clear();
            var hasExplicitNeutral = false;
            String? mutedHexCandidate;
            for (final entry in rawColors.entries) {
              final key = entry.key?.toString().trim() ?? '';
              final scalar = _extractTokenScalar(entry.value);
              if (key.isEmpty || scalar == null) continue;
              final lower = key.toLowerCase();
              final normalized = normalizeHexColor(scalar, fallback: scalar);
              importedTokensCount++;
              if (lower == 'primary' || lower == 'primaryhex') {
                if (_hexColorPattern.hasMatch(normalized)) {
                  nextPrimary = normalized;
                }
              } else if (lower == 'secondary' || lower == 'secondaryhex') {
                if (_hexColorPattern.hasMatch(normalized)) {
                  nextSecondary = normalized;
                }
              } else if (lower == 'neutral' || lower == 'neutralhex') {
                if (_hexColorPattern.hasMatch(normalized)) {
                  nextNeutral = normalized;
                  hasExplicitNeutral = true;
                }
              } else {
                if (lower == 'muted' && _hexColorPattern.hasMatch(normalized)) {
                  mutedHexCandidate = normalized;
                }
                nextColorTokens[key] = normalized;
              }
            }
            if (!hasExplicitNeutral && mutedHexCandidate != null) {
              nextNeutral = mutedHexCandidate;
            }
          }

          final rawSpacing = parsedYaml['spacing'] ?? parsedYaml['espacements'];
          if (rawSpacing is Map) {
            nextSpacingTokens.clear();
            int? unitCandidate;
            int? smCandidate;
            int? xsCandidate;
            for (final entry in rawSpacing.entries) {
              final key = entry.key?.toString().trim() ?? '';
              final scalar = _extractTokenScalar(entry.value);
              if (key.isEmpty || scalar == null) continue;
              final lower = key.toLowerCase();
              importedTokensCount++;
              if (lower == 'unit' || lower == 'spacingunitpx') {
                unitCandidate = _parsePxInt(scalar);
              } else if (lower == 'borderradius' || lower == 'borderradiuspx') {
                final parsedR = _parsePxDouble(scalar);
                if (parsedR != null && parsedR.isFinite) {
                  nextBorderRadius = parsedR.clamp(0.0, 32.0);
                }
              } else {
                if (lower == 'sm') smCandidate = _parsePxInt(scalar);
                if (lower == 'xs') xsCandidate = _parsePxInt(scalar);
                nextSpacingTokens[key] = scalar;
              }
            }
            final chosenUnit = unitCandidate ?? xsCandidate ?? smCandidate;
            if (chosenUnit != null) {
              nextSpacingUnit = chosenUnit.clamp(2, 16);
            }
          }

          final rawRounded =
              parsedYaml['rounded'] ??
              parsedYaml['radii'] ??
              parsedYaml['borderRadius'];
          if (rawRounded is Map) {
            nextRadiusTokens.clear();
            double? mdCandidate;
            double? smCandidate;
            for (final entry in rawRounded.entries) {
              final key = entry.key?.toString().trim() ?? '';
              final scalar = _extractTokenScalar(entry.value);
              if (key.isEmpty || scalar == null) continue;
              final lower = key.toLowerCase();
              importedTokensCount++;
              if (lower == 'md' || lower == 'base') {
                mdCandidate = _parsePxDouble(scalar);
              } else if (lower == 'sm') {
                smCandidate = _parsePxDouble(scalar);
              }
              nextRadiusTokens[key] = scalar;
            }
            final chosenRadius = mdCandidate ?? smCandidate;
            if (chosenRadius != null && chosenRadius.isFinite) {
              nextBorderRadius = chosenRadius.clamp(0.0, 32.0);
            }
          }

          final rawTypography =
              parsedYaml['typography'] ?? parsedYaml['typographie'];
          if (rawTypography is Map) {
            nextTypographyTokens.clear();
            String? detectedPrimaryFont;
            String? detectedMonoFont;
            for (final entry in rawTypography.entries) {
              final key = entry.key?.toString().trim() ?? '';
              if (key.isEmpty) continue;
              final lower = key.toLowerCase();
              final val = entry.value;
              if (val is Map) {
                final formatted = _formatTypographyEntry(val);
                if (formatted.isNotEmpty) {
                  nextTypographyTokens[key] = formatted;
                  importedTokensCount++;
                }
                final entryFont = val['fontFamily']?.toString().trim() ?? '';
                if (entryFont.isNotEmpty) {
                  final primaryName = _extractPrimaryFontName(entryFont);
                  if (lower.contains('mono') || lower.contains('code')) {
                    detectedMonoFont ??= primaryName;
                  } else {
                    detectedPrimaryFont ??= primaryName;
                  }
                }
              } else {
                final scalar = _extractTokenScalar(val);
                if (scalar == null) continue;
                importedTokensCount++;
                if (lower == 'fontfamily' || lower == 'sans') {
                  detectedPrimaryFont = _extractPrimaryFontName(scalar);
                } else if (lower == 'monofontfamily' || lower == 'mono') {
                  detectedMonoFont = _extractPrimaryFontName(scalar);
                } else {
                  nextTypographyTokens[key] = scalar;
                }
              }
            }
            if (detectedPrimaryFont != null &&
                detectedPrimaryFont.isNotEmpty) {
              nextFont = detectedPrimaryFont;
            }
            if (detectedMonoFont != null && detectedMonoFont.isNotEmpty) {
              nextMono = detectedMonoFont;
            }
          }
        }
      } on Object {
        // Ignore un frontmatter YAML non conforme pour ne pas bloquer l'import Markdown.
      }
    }

    final resolvedOverview = sections.visualThemeOverview.isNotEmpty
        ? sections.visualThemeOverview
        : (frontmatterDescription.isNotEmpty
              ? frontmatterDescription
              : visualThemeOverview);

    final merged = copyWith(
      primaryHex: nextPrimary,
      secondaryHex: nextSecondary,
      neutralHex: nextNeutral,
      themeMode: nextThemeMode,
      surfaceStyle: nextSurfaceStyle,
      fontFamily: nextFont,
      monoFontFamily: nextMono,
      spacingUnitPx: nextSpacingUnit,
      borderRadiusPx: nextBorderRadius,
      visualThemeOverview: resolvedOverview,
      uxRules: sections.uxRules.isNotEmpty ? sections.uxRules : uxRules,
      accessibilityRules: sections.accessibilityRules.isNotEmpty
          ? sections.accessibilityRules
          : accessibilityRules,
      responsiveConventions: sections.responsiveConventions.isNotEmpty
          ? sections.responsiveConventions
          : responsiveConventions,
      layoutPrinciples: sections.layoutPrinciples.isNotEmpty
          ? sections.layoutPrinciples
          : layoutPrinciples,
      depthAndElevation: sections.depthAndElevation.isNotEmpty
          ? sections.depthAndElevation
          : depthAndElevation,
      interactionStatesAndMotion:
          sections.interactionStatesAndMotion.isNotEmpty
          ? sections.interactionStatesAndMotion
          : interactionStatesAndMotion,
      dosAndDonts: sections.dosAndDonts.isNotEmpty
          ? sections.dosAndDonts
          : dosAndDonts,
      voiceAndMicrocopy: sections.voiceAndMicrocopy.isNotEmpty
          ? sections.voiceAndMicrocopy
          : voiceAndMicrocopy,
      knownGaps: sections.knownGaps.isNotEmpty ? sections.knownGaps : knownGaps,
      colorTokens: nextColorTokens,
      spacingTokens: nextSpacingTokens,
      radiusTokens: nextRadiusTokens,
      typographyTokens: nextTypographyTokens,
    );
    merged.validate();

    final extraOverviewCount =
        sections.visualThemeOverview.isEmpty &&
            frontmatterDescription.isNotEmpty
        ? 1
        : 0;
    return DesignMarkdownImportResult(
      tokens: merged,
      importedSectionsCount: sections.populatedCount + extraOverviewCount,
      importedTokensCount: importedTokensCount,
    );
  }

  static String _extractPrimaryFontName(String rawFontFamily) {
    final first = rawFontFamily.split(',').first.trim();
    return first.replaceAll(RegExp(r'''^['"]+|['"]+$'''), '').trim();
  }

  static String _formatTypographyEntry(Map<dynamic, dynamic> map) {
    final parts = <String>[];
    final size = map['fontSize']?.toString().trim() ?? '';
    final weight = map['fontWeight']?.toString().trim() ?? '';
    if (size.isNotEmpty && weight.isNotEmpty) {
      parts.add('$size / $weight');
    } else if (size.isNotEmpty) {
      parts.add(size);
    } else if (weight.isNotEmpty) {
      parts.add('w$weight');
    }
    final lh = map['lineHeight']?.toString().trim() ?? '';
    if (lh.isNotEmpty) {
      parts.add('lh $lh');
    }
    final ls = map['letterSpacing']?.toString().trim() ?? '';
    if (ls.isNotEmpty && ls != '0' && ls != '0px') {
      parts.add('ls $ls');
    }
    final tt = map['textTransform']?.toString().trim() ?? '';
    if (tt.isNotEmpty && tt != 'none') {
      parts.add(tt);
    }
    return parts.join(' · ');
  }

  /// Fusionne un document `TOKENS.json` (`colors`, `spacing`, `rounded`, `typography`)
  /// dans une copie validée de l'instance courante.
  FrontendDesignTokensSpec mergeTokensJsonString(String rawJson) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (error) {
      throw FormatException('TOKENS.json invalide : ${error.message}');
    }
    if (decoded is! Map) {
      throw const FormatException(
        'TOKENS.json doit être un objet JSON contenant colors, spacing, rounded et/ou typography.',
      );
    }

    var nextPrimary = primaryHex;
    var nextSecondary = secondaryHex;
    var nextNeutral = neutralHex;
    final nextColorTokens = <String, String>{...colorTokens};

    final rawColors =
        decoded['colors'] ?? decoded['couleurs'] ?? decoded['color'];
    if (rawColors is Map) {
      nextColorTokens.clear();
      for (final entry in rawColors.entries) {
        final key = entry.key?.toString().trim() ?? '';
        final scalar = _extractTokenScalar(entry.value);
        if (key.isEmpty || scalar == null) continue;
        final lower = key.toLowerCase();
        if (lower == 'primary' || lower == 'primaryhex') {
          nextPrimary = normalizeHexColor(scalar, fallback: scalar);
        } else if (lower == 'secondary' || lower == 'secondaryhex') {
          nextSecondary = normalizeHexColor(scalar, fallback: scalar);
        } else if (lower == 'neutral' || lower == 'neutralhex') {
          nextNeutral = normalizeHexColor(scalar, fallback: scalar);
        } else {
          nextColorTokens[key] = scalar;
        }
      }
    }

    var nextSpacingUnit = spacingUnitPx;
    var nextBorderRadius = borderRadiusPx;
    final nextSpacingTokens = <String, String>{...spacingTokens};
    final rawSpacing =
        decoded['spacing'] ?? decoded['espacements'] ?? decoded['spacings'];
    if (rawSpacing is Map) {
      nextSpacingTokens.clear();
      for (final entry in rawSpacing.entries) {
        final key = entry.key?.toString().trim() ?? '';
        final scalar = _extractTokenScalar(entry.value);
        if (key.isEmpty || scalar == null) continue;
        final lower = key.toLowerCase();
        if (lower == 'unit' || lower == 'spacingunitpx') {
          final parsed = _parsePxInt(scalar);
          if (parsed == null) {
            throw FormatException(
              'TOKENS.json spacing.$key invalide : $scalar',
            );
          }
          nextSpacingUnit = parsed;
        } else if (lower == 'borderradius' || lower == 'borderradiuspx') {
          final parsed = _parsePxDouble(scalar);
          if (parsed == null) {
            throw FormatException(
              'TOKENS.json spacing.$key invalide : $scalar',
            );
          }
          nextBorderRadius = parsed;
        } else {
          nextSpacingTokens[key] = scalar;
        }
      }
    }

    final nextRadiusTokens = <String, String>{...radiusTokens};
    final rawRounded =
        decoded['rounded'] ?? decoded['radii'] ?? decoded['rayons'];
    if (rawRounded is Map) {
      nextRadiusTokens.clear();
      for (final entry in rawRounded.entries) {
        final key = entry.key?.toString().trim() ?? '';
        final scalar = _extractTokenScalar(entry.value);
        if (key.isEmpty || scalar == null) continue;
        nextRadiusTokens[key] = scalar;
      }
    }

    var nextFont = fontFamily;
    var nextMono = monoFontFamily;
    final nextTypographyTokens = <String, String>{...typographyTokens};
    final rawTypography =
        decoded['typography'] ?? decoded['typographie'];
    if (rawTypography is Map) {
      nextTypographyTokens.clear();
      for (final entry in rawTypography.entries) {
        final key = entry.key?.toString().trim() ?? '';
        if (key.isEmpty) continue;
        final lower = key.toLowerCase();
        final rawVal = entry.value;
        if (rawVal is Map &&
            !rawVal.containsKey(r'$value') &&
            !rawVal.containsKey('value')) {
          final formatted = _formatTypographyEntry(rawVal);
          if (formatted.isNotEmpty) {
            nextTypographyTokens[key] = formatted;
          }
          continue;
        }
        final scalar = _extractTokenScalar(rawVal);
        if (scalar == null) continue;
        if (lower == 'fontfamily' || lower == 'sans') {
          nextFont = scalar;
        } else if (lower == 'monofontfamily' || lower == 'mono') {
          nextMono = scalar;
        } else {
          nextTypographyTokens[key] = scalar;
        }
      }
    }

    final merged = copyWith(
      primaryHex: nextPrimary,
      secondaryHex: nextSecondary,
      neutralHex: nextNeutral,
      spacingUnitPx: nextSpacingUnit,
      borderRadiusPx: nextBorderRadius,
      fontFamily: nextFont,
      monoFontFamily: nextMono,
      colorTokens: nextColorTokens,
      spacingTokens: nextSpacingTokens,
      radiusTokens: nextRadiusTokens,
      typographyTokens: nextTypographyTokens,
    );
    merged.validate();
    return merged;
  }

  static int? _parsePxInt(String raw) {
    final cleaned = raw.trim().toLowerCase().replaceAll('px', '').trim();
    return int.tryParse(cleaned) ?? double.tryParse(cleaned)?.round();
  }

  static double? _parsePxDouble(String raw) {
    final cleaned = raw.trim().toLowerCase().replaceAll('px', '').trim();
    return double.tryParse(cleaned);
  }

  /// Normalise une couleur hexadécimale en `#RRGGBB` majuscule, avec repli sur [fallback].
  static String normalizeHexColor(
    String raw, {
    String fallback = '#3F51B5',
  }) {
    final trimmed = raw.trim();
    final stripped = trimmed.startsWith('#') ? trimmed.substring(1) : trimmed;
    if (RegExp(r'^[0-9A-Fa-f]{3}$').hasMatch(stripped)) {
      final r = stripped[0];
      final g = stripped[1];
      final b = stripped[2];
      return '#$r$r$g$g$b$b'.toUpperCase();
    }
    if (RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(stripped)) {
      return '#${stripped.toUpperCase()}';
    }
    if (RegExp(r'^[0-9A-Fa-f]{8}$').hasMatch(stripped)) {
      return '#${stripped.substring(2).toUpperCase()}';
    }
    return fallback;
  }

  static String _normalizeThemeMode(String raw) =>
      switch (raw.trim().toLowerCase()) {
        'light' || 'clair' => 'light',
        'dark' || 'sombre' => 'dark',
        _ => 'system',
      };

  static String _normalizeSurfaceStyle(String raw) =>
      switch (raw.trim().toLowerCase()) {
        'liquidglass' ||
        'liquid_glass' ||
        'liquid-glass' ||
        'glass' ||
        'glassmorphism' => 'liquidGlass',
        'neumorphism' || 'neumorphic' => 'neumorphism',
        _ => 'material',
      };

  static String _normalizeWcagLevel(String raw) =>
      raw.trim().toUpperCase() == 'AAA' ? 'AAA' : 'AA';

  /// Vérifie les invariants des tokens du Design System.
  void validate() {
    if (!_hexColorPattern.hasMatch(primaryHex)) {
      throw FormatException(
        'FrontendDesignTokensSpec.primaryHex doit être au format #RRGGBB : $primaryHex',
      );
    }
    if (!_hexColorPattern.hasMatch(secondaryHex)) {
      throw FormatException(
        'FrontendDesignTokensSpec.secondaryHex doit être au format #RRGGBB : $secondaryHex',
      );
    }
    if (!_hexColorPattern.hasMatch(neutralHex)) {
      throw FormatException(
        'FrontendDesignTokensSpec.neutralHex doit être au format #RRGGBB : $neutralHex',
      );
    }
    if (themeMode != 'system' && themeMode != 'light' && themeMode != 'dark') {
      throw FormatException(
        'FrontendDesignTokensSpec.themeMode invalide : $themeMode',
      );
    }
    if (surfaceStyle != 'material' &&
        surfaceStyle != 'liquidGlass' &&
        surfaceStyle != 'neumorphism') {
      throw FormatException(
        'FrontendDesignTokensSpec.surfaceStyle invalide : $surfaceStyle',
      );
    }
    if (fontFamily.trim().isEmpty) {
      throw const FormatException(
        'FrontendDesignTokensSpec.fontFamily ne peut pas être vide.',
      );
    }
    if (monoFontFamily.trim().isEmpty) {
      throw const FormatException(
        'FrontendDesignTokensSpec.monoFontFamily ne peut pas être vide.',
      );
    }
    if (spacingUnitPx < 2 || spacingUnitPx > 16) {
      throw FormatException(
        'FrontendDesignTokensSpec.spacingUnitPx doit être compris entre 2 et 16 : $spacingUnitPx',
      );
    }
    if (!borderRadiusPx.isFinite || borderRadiusPx < 0 || borderRadiusPx > 32) {
      throw FormatException(
        'FrontendDesignTokensSpec.borderRadiusPx doit être compris entre 0 et 32 : $borderRadiusPx',
      );
    }
    if (wcagLevel != 'AA' && wcagLevel != 'AAA') {
      throw FormatException(
        'FrontendDesignTokensSpec.wcagLevel doit valoir AA ou AAA : $wcagLevel',
      );
    }
    figmaLibrary?.validate();
  }

  /// Retourne une copie modifiée des tokens du Design System.
  FrontendDesignTokensSpec copyWith({
    String? primaryHex,
    String? secondaryHex,
    String? neutralHex,
    String? themeMode,
    String? surfaceStyle,
    String? fontFamily,
    String? monoFontFamily,
    int? spacingUnitPx,
    double? borderRadiusPx,
    UxDensityProfile? density,
    String? wcagLevel,
    FigmaNodeReference? figmaLibrary,
    bool clearFigmaLibrary = false,
    List<String>? conventions,
    String? visualThemeOverview,
    String? uxRules,
    String? accessibilityRules,
    String? responsiveConventions,
    String? layoutPrinciples,
    String? depthAndElevation,
    String? interactionStatesAndMotion,
    String? dosAndDonts,
    String? voiceAndMicrocopy,
    String? knownGaps,
    Map<String, String>? colorTokens,
    Map<String, String>? spacingTokens,
    Map<String, String>? radiusTokens,
    Map<String, String>? typographyTokens,
  }) => FrontendDesignTokensSpec(
    primaryHex: primaryHex ?? this.primaryHex,
    secondaryHex: secondaryHex ?? this.secondaryHex,
    neutralHex: neutralHex ?? this.neutralHex,
    themeMode: themeMode ?? this.themeMode,
    surfaceStyle: surfaceStyle ?? this.surfaceStyle,
    fontFamily: fontFamily ?? this.fontFamily,
    monoFontFamily: monoFontFamily ?? this.monoFontFamily,
    spacingUnitPx: spacingUnitPx ?? this.spacingUnitPx,
    borderRadiusPx: borderRadiusPx ?? this.borderRadiusPx,
    density: density ?? this.density,
    wcagLevel: wcagLevel ?? this.wcagLevel,
    figmaLibrary: clearFigmaLibrary
        ? null
        : (figmaLibrary ?? this.figmaLibrary),
    conventions: conventions ?? this.conventions,
    visualThemeOverview: visualThemeOverview ?? this.visualThemeOverview,
    uxRules: uxRules ?? this.uxRules,
    accessibilityRules: accessibilityRules ?? this.accessibilityRules,
    responsiveConventions:
        responsiveConventions ?? this.responsiveConventions,
    layoutPrinciples: layoutPrinciples ?? this.layoutPrinciples,
    depthAndElevation: depthAndElevation ?? this.depthAndElevation,
    interactionStatesAndMotion:
        interactionStatesAndMotion ?? this.interactionStatesAndMotion,
    dosAndDonts: dosAndDonts ?? this.dosAndDonts,
    voiceAndMicrocopy: voiceAndMicrocopy ?? this.voiceAndMicrocopy,
    knownGaps: knownGaps ?? this.knownGaps,
    colorTokens: colorTokens ?? this.colorTokens,
    spacingTokens: spacingTokens ?? this.spacingTokens,
    radiusTokens: radiusTokens ?? this.radiusTokens,
    typographyTokens: typographyTokens ?? this.typographyTokens,
  );

  /// Sérialise les tokens du Design System en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'primaryHex': primaryHex,
    'secondaryHex': secondaryHex,
    'neutralHex': neutralHex,
    'themeMode': themeMode,
    'surfaceStyle': surfaceStyle,
    'fontFamily': fontFamily,
    'monoFontFamily': monoFontFamily,
    'spacingUnitPx': spacingUnitPx,
    'borderRadiusPx': borderRadiusPx,
    'density': density.name,
    'wcagLevel': wcagLevel,
    if (figmaLibrary != null) 'figmaLibrary': figmaLibrary!.toJson(),
    if (conventions.isNotEmpty) 'conventions': conventions,
    if (visualThemeOverview.isNotEmpty)
      'visualThemeOverview': visualThemeOverview,
    if (uxRules.isNotEmpty) 'uxRules': uxRules,
    if (accessibilityRules.isNotEmpty)
      'accessibilityRules': accessibilityRules,
    if (responsiveConventions.isNotEmpty)
      'responsiveConventions': responsiveConventions,
    if (layoutPrinciples.isNotEmpty) 'layoutPrinciples': layoutPrinciples,
    if (depthAndElevation.isNotEmpty) 'depthAndElevation': depthAndElevation,
    if (interactionStatesAndMotion.isNotEmpty)
      'interactionStatesAndMotion': interactionStatesAndMotion,
    if (dosAndDonts.isNotEmpty) 'dosAndDonts': dosAndDonts,
    if (voiceAndMicrocopy.isNotEmpty) 'voiceAndMicrocopy': voiceAndMicrocopy,
    if (knownGaps.isNotEmpty) 'knownGaps': knownGaps,
    if (colorTokens.isNotEmpty) 'colorTokens': colorTokens,
    if (spacingTokens.isNotEmpty) 'spacingTokens': spacingTokens,
    if (radiusTokens.isNotEmpty) 'radiusTokens': radiusTokens,
    if (typographyTokens.isNotEmpty) 'typographyTokens': typographyTokens,
  };

  /// Désérialise les tokens du Design System depuis JSON.
  factory FrontendDesignTokensSpec.fromJson(Object? raw) {
    if (raw == null) return FrontendDesignTokensSpec.empty;
    if (raw is! Map) {
      throw const FormatException(
        'FrontendDesignTokensSpec doit être un objet JSON.',
      );
    }
    final rawFont = (raw['fontFamily'] as String?)?.trim() ?? '';
    final rawMonoFont = (raw['monoFontFamily'] as String?)?.trim() ?? '';
    final rawSpacing = raw['spacingUnitPx'];
    final parsedSpacing = switch (rawSpacing) {
      final int v => v.clamp(2, 16),
      final num v when v.isFinite => v.round().clamp(2, 16),
      final String s => (int.tryParse(s.trim()) ?? 8).clamp(2, 16),
      _ => 8,
    };
    final rawRadius = raw['borderRadiusPx'];
    final parsedRadius = switch (rawRadius) {
      final num v when v.isFinite => v.toDouble().clamp(0.0, 32.0),
      final String s => (double.tryParse(s.trim()) ?? 12.0).clamp(0.0, 32.0),
      _ => 12.0,
    };
    final tokens = FrontendDesignTokensSpec(
      primaryHex: normalizeHexColor(
        (raw['primaryHex'] as String?) ?? '',
        fallback: '#3F51B5',
      ),
      secondaryHex: normalizeHexColor(
        (raw['secondaryHex'] as String?) ?? '',
        fallback: '#0F766E',
      ),
      neutralHex: normalizeHexColor(
        (raw['neutralHex'] as String?) ?? '',
        fallback: '#64748B',
      ),
      themeMode: _normalizeThemeMode(
        (raw['themeMode'] as String?) ?? 'system',
      ),
      surfaceStyle: _normalizeSurfaceStyle(
        (raw['surfaceStyle'] as String?) ?? 'material',
      ),
      fontFamily: rawFont.isEmpty ? 'Inter' : rawFont,
      monoFontFamily: rawMonoFont.isEmpty ? 'JetBrains Mono' : rawMonoFont,
      spacingUnitPx: parsedSpacing,
      borderRadiusPx: parsedRadius,
      density: UxDensityProfile.fromJson(raw['density']),
      wcagLevel: _normalizeWcagLevel((raw['wcagLevel'] as String?) ?? 'AA'),
      figmaLibrary: raw['figmaLibrary'] == null
          ? null
          : FigmaNodeReference.fromJson(raw['figmaLibrary']),
      conventions: _cleanStringList(raw['conventions']),
      visualThemeOverview:
          (raw['visualThemeOverview'] as String?)?.trim() ?? '',
      uxRules: (raw['uxRules'] as String?)?.trim() ?? '',
      accessibilityRules:
          (raw['accessibilityRules'] as String?)?.trim() ?? '',
      responsiveConventions:
          (raw['responsiveConventions'] as String?)?.trim() ?? '',
      layoutPrinciples: (raw['layoutPrinciples'] as String?)?.trim() ?? '',
      depthAndElevation: (raw['depthAndElevation'] as String?)?.trim() ?? '',
      interactionStatesAndMotion:
          (raw['interactionStatesAndMotion'] as String?)?.trim() ?? '',
      dosAndDonts: (raw['dosAndDonts'] as String?)?.trim() ?? '',
      voiceAndMicrocopy: (raw['voiceAndMicrocopy'] as String?)?.trim() ?? '',
      knownGaps: (raw['knownGaps'] as String?)?.trim() ?? '',
      colorTokens: _cleanStringMap(raw['colorTokens'] ?? raw['colors']),
      spacingTokens: _cleanStringMap(raw['spacingTokens'] ?? raw['spacing']),
      radiusTokens: _cleanStringMap(
        raw['radiusTokens'] ?? raw['rounded'] ?? raw['radii'],
      ),
      typographyTokens: _cleanStringMap(
        raw['typographyTokens'] ?? raw['typography'],
      ),
    );
    tokens.validate();
    return tokens;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendDesignTokensSpec &&
          other.primaryHex == primaryHex &&
          other.secondaryHex == secondaryHex &&
          other.neutralHex == neutralHex &&
          other.themeMode == themeMode &&
          other.surfaceStyle == surfaceStyle &&
          other.fontFamily == fontFamily &&
          other.monoFontFamily == monoFontFamily &&
          other.spacingUnitPx == spacingUnitPx &&
          other.borderRadiusPx == borderRadiusPx &&
          other.density == density &&
          other.wcagLevel == wcagLevel &&
          other.figmaLibrary == figmaLibrary &&
          listEquals(other.conventions, conventions) &&
          other.visualThemeOverview == visualThemeOverview &&
          other.uxRules == uxRules &&
          other.accessibilityRules == accessibilityRules &&
          other.responsiveConventions == responsiveConventions &&
          other.layoutPrinciples == layoutPrinciples &&
          other.depthAndElevation == depthAndElevation &&
          other.interactionStatesAndMotion == interactionStatesAndMotion &&
          other.dosAndDonts == dosAndDonts &&
          other.voiceAndMicrocopy == voiceAndMicrocopy &&
          other.knownGaps == knownGaps &&
          mapEquals(other.colorTokens, colorTokens) &&
          mapEquals(other.spacingTokens, spacingTokens) &&
          mapEquals(other.radiusTokens, radiusTokens) &&
          mapEquals(other.typographyTokens, typographyTokens);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    primaryHex,
    secondaryHex,
    neutralHex,
    themeMode,
    surfaceStyle,
    fontFamily,
    monoFontFamily,
    spacingUnitPx,
    borderRadiusPx,
    density,
    wcagLevel,
    figmaLibrary,
    Object.hashAll(conventions),
    visualThemeOverview,
    uxRules,
    accessibilityRules,
    responsiveConventions,
    layoutPrinciples,
    depthAndElevation,
    interactionStatesAndMotion,
    dosAndDonts,
    voiceAndMicrocopy,
    knownGaps,
    _stringMapHash(colorTokens),
    _stringMapHash(spacingTokens),
    _stringMapHash(radiusTokens),
    _stringMapHash(typographyTokens),
  ]);
}

/// Propriété typée (prop / paramètre d'entrée) d'un composant UI réutilisable.
@immutable
class FrontendComponentProp {
  /// Construit une propriété de composant UI immuable.
  const FrontendComponentProp({
    required this.name,
    this.type = 'String',
    this.required = false,
    this.defaultValue = '',
    this.description = '',
  });

  /// Nom technique de la propriété (ex. `label`, `isLoading`, `amount`).
  final String name;

  /// Type attendu (ex. `'String'`, `'bool'`, `'Money'`, `'VoidCallback'`).
  final String type;

  /// Indique si la propriété est obligatoire à l'instanciation.
  final bool required;

  /// Expression ou valeur par défaut lorsque [required] vaut `false`.
  final String defaultValue;

  /// Rôle fonctionnel et comportement attendu de la propriété.
  final String description;

  /// Vérifie les invariants de la propriété.
  void validate() {
    if (name.trim().isEmpty) {
      throw const FormatException(
        'FrontendComponentProp.name ne peut pas être vide.',
      );
    }
    if (type.trim().isEmpty) {
      throw const FormatException(
        'FrontendComponentProp.type ne peut pas être vide.',
      );
    }
  }

  /// Retourne une copie modifiée de la propriété.
  FrontendComponentProp copyWith({
    String? name,
    String? type,
    bool? required,
    String? defaultValue,
    String? description,
  }) => FrontendComponentProp(
    name: name ?? this.name,
    type: type ?? this.type,
    required: required ?? this.required,
    defaultValue: defaultValue ?? this.defaultValue,
    description: description ?? this.description,
  );

  /// Sérialise la propriété en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'type': type,
    'required': required,
    if (defaultValue.isNotEmpty) 'defaultValue': defaultValue,
    if (description.isNotEmpty) 'description': description,
  };

  /// Désérialise une propriété de composant depuis JSON.
  factory FrontendComponentProp.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendComponentProp doit être un objet JSON.',
      );
    }
    final rawType = (raw['type'] as String?)?.trim() ?? '';
    final prop = FrontendComponentProp(
      name: (raw['name'] as String?)?.trim() ?? '',
      type: rawType.isEmpty ? 'String' : rawType,
      required: raw['required'] == true,
      defaultValue: raw['defaultValue'] == null ? '' : '${raw['defaultValue']}',
      description: (raw['description'] as String?)?.trim() ?? '',
    );
    prop.validate();
    return prop;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendComponentProp &&
          other.name == name &&
          other.type == type &&
          other.required == required &&
          other.defaultValue == defaultValue &&
          other.description == description;

  @override
  int get hashCode =>
      Object.hash(name, type, required, defaultValue, description);
}

/// Spécification immuable d'un composant UI réutilisable du Design System du domaine.
@immutable
class FrontendUiComponentSpec {
  /// Construit une spécification de composant UI immuable.
  FrontendUiComponentSpec({
    required this.id,
    required this.technicalName,
    required this.name,
    this.description = '',
    this.atomicLevel = FrontendAtomicLevel.molecule,
    this.applicationId,
    this.version = '0.1.0',
    Map<ContractStage, ContractStatus> states =
        const <ContractStage, ContractStatus>{},
    List<FrontendComponentProp> props = const <FrontendComponentProp>[],
    List<String> variants = const <String>[],
    List<String> emittedEvents = const <String>[],
    this.testKeyPattern = '',
    this.accessibilityNotes = '',
    this.figmaRef,
    List<FrontendMockupSnapshot> mockups = const <FrontendMockupSnapshot>[],
  }) : states = Map<ContractStage, ContractStatus>.unmodifiable(states),
       props = List<FrontendComponentProp>.unmodifiable(props),
       variants = List<String>.unmodifiable(variants),
       emittedEvents = List<String>.unmodifiable(emittedEvents),
       mockups = List<FrontendMockupSnapshot>.unmodifiable(mockups);

  /// Identifiant technique unique du composant.
  final String id;

  /// Identifiant technique ASCII (`PascalCase`, ex. `OrderStatusBadge`).
  final String technicalName;

  /// Libellé fonctionnel lisible en français.
  final String name;

  /// Description du rôle visuel et comportemental du composant.
  final String description;

  /// Niveau granulaire dans l'Atomic Design.
  final FrontendAtomicLevel atomicLevel;

  /// Identifiant de l'application Front cible (`null` si partagé entre tous les fronts du domaine).
  final String? applicationId;

  /// Version sémantique (`x.y.z`).
  final String version;

  /// États d'avancement par étape ([ContractStage]).
  final Map<ContractStage, ContractStatus> states;

  /// Propriétés d'entrée exposées par le composant.
  final List<FrontendComponentProp> props;

  /// Variantes visuelles ou d'état supportées (ex. `primary`, `compact`, `disabled`).
  final List<String> variants;

  /// Événements ou callbacks d'interaction émis (ex. `onSubmitted`, `onRowSelected`).
  final List<String> emittedEvents;

  /// Motif de clé de test automatisé (ex. `order_card_{id}`).
  final String testKeyPattern;

  /// Exigences d'accessibilité clavier, focus, ARIA / Semantics et contraste.
  final String accessibilityNotes;

  /// Référence optionnelle vers le composant maître dans Figma.
  final FigmaNodeReference? figmaRef;

  /// Captures de maquettes illustrant le composant.
  final List<FrontendMockupSnapshot> mockups;

  /// Indique si ce composant s'applique au filtre d'application [targetApplicationId].
  ///
  /// Retourne `true` lorsque [targetApplicationId] est `null` (vue globale),
  /// lorsque [applicationId] est `null` (composant partagé), ou lorsqu'ils sont égaux.
  bool matchesApplication(String? targetApplicationId) =>
      targetApplicationId == null ||
      applicationId == null ||
      applicationId == targetApplicationId;

  /// Retourne le statut de l'étape [stage] ([ContractStatus.pending] par défaut).
  ContractStatus statusOf(ContractStage stage) =>
      states[stage] ?? ContractStatus.pending;

  /// Vérifie les invariants du composant UI.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FrontendUiComponentSpec.id ne peut pas être vide.',
      );
    }
    if (!_asciiIdentifierPattern.hasMatch(technicalName)) {
      throw FormatException(
        'FrontendUiComponentSpec.technicalName invalide : $technicalName',
      );
    }
    if (name.trim().isEmpty) {
      throw const FormatException(
        'FrontendUiComponentSpec.name ne peut pas être vide.',
      );
    }
    if (applicationId != null && applicationId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendUiComponentSpec.applicationId ne peut pas être une chaîne vide.',
      );
    }
    if (!_semVerPattern.hasMatch(version)) {
      throw FormatException(
        'FrontendUiComponentSpec.version doit être au format x.y.z : $version',
      );
    }
    for (final prop in props) {
      prop.validate();
    }
    figmaRef?.validate();
    final mockupIds = <String>{};
    for (final mockup in mockups) {
      mockup.validate();
      if (!mockupIds.add(mockup.id)) {
        throw FormatException(
          'Identifiant de mockup dupliqué sur le composant $technicalName : ${mockup.id}',
        );
      }
    }
  }

  /// Retourne une copie modifiée du composant UI.
  FrontendUiComponentSpec copyWith({
    String? id,
    String? technicalName,
    String? name,
    String? description,
    FrontendAtomicLevel? atomicLevel,
    String? applicationId,
    bool clearApplicationId = false,
    String? version,
    Map<ContractStage, ContractStatus>? states,
    List<FrontendComponentProp>? props,
    List<String>? variants,
    List<String>? emittedEvents,
    String? testKeyPattern,
    String? accessibilityNotes,
    FigmaNodeReference? figmaRef,
    bool clearFigmaRef = false,
    List<FrontendMockupSnapshot>? mockups,
  }) => FrontendUiComponentSpec(
    id: id ?? this.id,
    technicalName: technicalName ?? this.technicalName,
    name: name ?? this.name,
    description: description ?? this.description,
    atomicLevel: atomicLevel ?? this.atomicLevel,
    applicationId: clearApplicationId
        ? null
        : (applicationId ?? this.applicationId),
    version: version ?? this.version,
    states: states ?? this.states,
    props: props ?? this.props,
    variants: variants ?? this.variants,
    emittedEvents: emittedEvents ?? this.emittedEvents,
    testKeyPattern: testKeyPattern ?? this.testKeyPattern,
    accessibilityNotes: accessibilityNotes ?? this.accessibilityNotes,
    figmaRef: clearFigmaRef ? null : (figmaRef ?? this.figmaRef),
    mockups: mockups ?? this.mockups,
  );

  /// Sérialise le composant UI en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'technicalName': technicalName,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    'atomicLevel': atomicLevel.name,
    if (applicationId != null) 'applicationId': applicationId,
    'version': version,
    if (states.isNotEmpty) 'states': contractStatesToJson(states),
    if (props.isNotEmpty) 'props': [for (final p in props) p.toJson()],
    if (variants.isNotEmpty) 'variants': variants,
    if (emittedEvents.isNotEmpty) 'emittedEvents': emittedEvents,
    if (testKeyPattern.isNotEmpty) 'testKeyPattern': testKeyPattern,
    if (accessibilityNotes.isNotEmpty) 'accessibilityNotes': accessibilityNotes,
    if (figmaRef != null) 'figmaRef': figmaRef!.toJson(),
    if (mockups.isNotEmpty) 'mockups': [for (final m in mockups) m.toJson()],
  };

  /// Désérialise un composant UI depuis JSON.
  factory FrontendUiComponentSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendUiComponentSpec doit être un objet JSON.',
      );
    }
    final rawAppId = (raw['applicationId'] as String?)?.trim();
    final rawVersion = (raw['version'] as String?)?.trim() ?? '';
    final component = FrontendUiComponentSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      technicalName: (raw['technicalName'] as String?)?.trim() ?? '',
      name: (raw['name'] as String?)?.trim() ?? '',
      description: (raw['description'] as String?)?.trim() ?? '',
      atomicLevel: FrontendAtomicLevel.fromJson(raw['atomicLevel']),
      applicationId: (rawAppId == null || rawAppId.isEmpty) ? null : rawAppId,
      version: rawVersion.isEmpty ? '0.1.0' : rawVersion,
      states: parseContractStatesJson(raw['states']),
      props: <FrontendComponentProp>[
        if (raw['props'] is List)
          for (final item in raw['props'] as List)
            FrontendComponentProp.fromJson(item),
      ],
      variants: _cleanStringList(raw['variants']),
      emittedEvents: _cleanStringList(raw['emittedEvents']),
      testKeyPattern: (raw['testKeyPattern'] as String?)?.trim() ?? '',
      accessibilityNotes: (raw['accessibilityNotes'] as String?)?.trim() ?? '',
      figmaRef: raw['figmaRef'] == null
          ? null
          : FigmaNodeReference.fromJson(raw['figmaRef']),
      mockups: <FrontendMockupSnapshot>[
        if (raw['mockups'] is List)
          for (final item in raw['mockups'] as List)
            FrontendMockupSnapshot.fromJson(item),
      ],
    );
    component.validate();
    return component;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendUiComponentSpec &&
          other.id == id &&
          other.technicalName == technicalName &&
          other.name == name &&
          other.description == description &&
          other.atomicLevel == atomicLevel &&
          other.applicationId == applicationId &&
          other.version == version &&
          mapEquals(other.states, states) &&
          listEquals(other.props, props) &&
          listEquals(other.variants, variants) &&
          listEquals(other.emittedEvents, emittedEvents) &&
          other.testKeyPattern == testKeyPattern &&
          other.accessibilityNotes == accessibilityNotes &&
          other.figmaRef == figmaRef &&
          listEquals(other.mockups, mockups);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    technicalName,
    name,
    description,
    atomicLevel,
    applicationId,
    version,
    _contractStatesHash(states),
    Object.hashAll(props),
    Object.hashAll(variants),
    Object.hashAll(emittedEvents),
    testKeyPattern,
    accessibilityNotes,
    figmaRef,
    Object.hashAll(mockups),
  ]);
}

/// Emplacement spatial d'un écran Frontend reliant une zone de layout à un composant UI et un contrat.
@immutable
class FrontendScreenSlotSpec {
  /// Construit un emplacement d'écran Frontend immuable.
  const FrontendScreenSlotSpec({
    required this.id,
    this.zone = UxLayoutZoneName.center,
    required this.title,
    this.componentId,
    this.boundContractName = '',
    this.testKey = '',
    this.notes = '',
  });

  /// Identifiant unique du slot au sein de l'écran.
  final String id;

  /// Zone cardinale occupée dans la mise en page (`north`, `west`, `center`, `east`, `south`).
  final UxLayoutZoneName zone;

  /// Intitulé fonctionnel de la section d'interface.
  final String title;

  /// Identifiant optionnel d'un [FrontendUiComponentSpec] instancié dans ce slot.
  final String? componentId;

  /// Nom du DTO, ReadModel ou contrat BFF alimentant ce slot.
  final String boundContractName;

  /// Clé de test ciblant spécifiquement cet emplacement sur l'écran.
  final String testKey;

  /// Précisions d'agencement, interactions ou comportement adaptatif.
  final String notes;

  /// Vérifie les invariants de l'emplacement d'écran.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FrontendScreenSlotSpec.id ne peut pas être vide.',
      );
    }
    if (title.trim().isEmpty) {
      throw const FormatException(
        'FrontendScreenSlotSpec.title ne peut pas être vide.',
      );
    }
    if (componentId != null && componentId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendScreenSlotSpec.componentId ne peut pas être une chaîne vide.',
      );
    }
  }

  /// Retourne une copie modifiée du slot d'écran.
  FrontendScreenSlotSpec copyWith({
    String? id,
    UxLayoutZoneName? zone,
    String? title,
    String? componentId,
    bool clearComponentId = false,
    String? boundContractName,
    String? testKey,
    String? notes,
  }) => FrontendScreenSlotSpec(
    id: id ?? this.id,
    zone: zone ?? this.zone,
    title: title ?? this.title,
    componentId: clearComponentId ? null : (componentId ?? this.componentId),
    boundContractName: boundContractName ?? this.boundContractName,
    testKey: testKey ?? this.testKey,
    notes: notes ?? this.notes,
  );

  /// Sérialise le slot d'écran en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'zone': zone.name,
    'title': title,
    if (componentId != null) 'componentId': componentId,
    if (boundContractName.isNotEmpty) 'boundContractName': boundContractName,
    if (testKey.isNotEmpty) 'testKey': testKey,
    if (notes.isNotEmpty) 'notes': notes,
  };

  /// Désérialise un slot d'écran depuis JSON.
  factory FrontendScreenSlotSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendScreenSlotSpec doit être un objet JSON.',
      );
    }
    final rawCompId = (raw['componentId'] as String?)?.trim();
    final slot = FrontendScreenSlotSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      zone: UxLayoutZoneName.fromJson(raw['zone']),
      title: (raw['title'] as String?)?.trim() ?? '',
      componentId: (rawCompId == null || rawCompId.isEmpty) ? null : rawCompId,
      boundContractName: (raw['boundContractName'] as String?)?.trim() ?? '',
      testKey: (raw['testKey'] as String?)?.trim() ?? '',
      notes: (raw['notes'] as String?)?.trim() ?? '',
    );
    slot.validate();
    return slot;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendScreenSlotSpec &&
          other.id == id &&
          other.zone == zone &&
          other.title == title &&
          other.componentId == componentId &&
          other.boundContractName == boundContractName &&
          other.testKey == testKey &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(
    id,
    zone,
    title,
    componentId,
    boundContractName,
    testKey,
    notes,
  );
}

/// Spécification immuable d'un champ de formulaire Frontend et de ses règles de validation.
@immutable
class FrontendFormFieldSpec {
  /// Construit une spécification de champ de formulaire immuable.
  const FrontendFormFieldSpec({
    required this.name,
    required this.label,
    this.controlType = 'text',
    this.required = false,
    this.validationRule = '',
    this.linkedRuleCode = '',
    this.linkedValueObjectName = '',
  });

  /// Nom technique du champ dans le payload ou modèle de formulaire.
  final String name;

  /// Libellé affiché à l'utilisateur.
  final String label;

  /// Type de contrôle de saisie (ex. `'text'`, `'number'`, `'select'`, `'date'`, `'checkbox'`).
  final String controlType;

  /// Indique si la saisie du champ est obligatoire.
  final bool required;

  /// Règle de validation côté client (format, bornes, message d'erreur attendu).
  final String validationRule;

  /// Code optionnel de la règle de gestion métier liée (ex. `RG-004`).
  final String linkedRuleCode;

  /// Nom technique optionnel du Value Object garantissant l'invariant métier.
  final String linkedValueObjectName;

  /// Vérifie les invariants du champ de formulaire.
  void validate() {
    if (name.trim().isEmpty) {
      throw const FormatException(
        'FrontendFormFieldSpec.name ne peut pas être vide.',
      );
    }
    if (label.trim().isEmpty) {
      throw const FormatException(
        'FrontendFormFieldSpec.label ne peut pas être vide.',
      );
    }
    if (controlType.trim().isEmpty) {
      throw const FormatException(
        'FrontendFormFieldSpec.controlType ne peut pas être vide.',
      );
    }
  }

  /// Retourne une copie modifiée du champ de formulaire.
  FrontendFormFieldSpec copyWith({
    String? name,
    String? label,
    String? controlType,
    bool? required,
    String? validationRule,
    String? linkedRuleCode,
    String? linkedValueObjectName,
  }) => FrontendFormFieldSpec(
    name: name ?? this.name,
    label: label ?? this.label,
    controlType: controlType ?? this.controlType,
    required: required ?? this.required,
    validationRule: validationRule ?? this.validationRule,
    linkedRuleCode: linkedRuleCode ?? this.linkedRuleCode,
    linkedValueObjectName: linkedValueObjectName ?? this.linkedValueObjectName,
  );

  /// Sérialise le champ de formulaire en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'label': label,
    'controlType': controlType,
    'required': required,
    if (validationRule.isNotEmpty) 'validationRule': validationRule,
    if (linkedRuleCode.isNotEmpty) 'linkedRuleCode': linkedRuleCode,
    if (linkedValueObjectName.isNotEmpty)
      'linkedValueObjectName': linkedValueObjectName,
  };

  /// Désérialise un champ de formulaire depuis JSON.
  factory FrontendFormFieldSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendFormFieldSpec doit être un objet JSON.',
      );
    }
    final rawControl = (raw['controlType'] as String?)?.trim() ?? '';
    final field = FrontendFormFieldSpec(
      name: (raw['name'] as String?)?.trim() ?? '',
      label: (raw['label'] as String?)?.trim() ?? '',
      controlType: rawControl.isEmpty ? 'text' : rawControl,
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
      other is FrontendFormFieldSpec &&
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

/// Spécification détaillée de conception Frontend d'un écran ou d'une vue applicative.
@immutable
class FrontendScreenDesignSpec {
  /// Construit une spécification d'écran Frontend immuable en normalisant [routePath].
  FrontendScreenDesignSpec({
    required this.id,
    this.code = '',
    required this.technicalName,
    required this.name,
    String routePath = '/',
    this.applicationId,
    this.sourceUxScreenId = '',
    this.pattern = UxScreenPattern.masterDetail,
    this.version = '0.1.0',
    Map<ContractStage, ContractStatus> states =
        const <ContractStage, ContractStatus>{},
    List<FrontendScreenSlotSpec> slots = const <FrontendScreenSlotSpec>[],
    List<FrontendFormFieldSpec> formFields = const <FrontendFormFieldSpec>[],
    List<FrontendScreenApiCallSpec> apiCalls =
        const <FrontendScreenApiCallSpec>[],
    this.loadingState = '',
    this.emptyState = '',
    this.errorState = '',
    this.responsiveNotes = '',
    this.figmaRef,
    List<FrontendMockupSnapshot> mockups = const <FrontendMockupSnapshot>[],
  }) : routePath = normalizeRoutePath(routePath),
       states = Map<ContractStage, ContractStatus>.unmodifiable(states),
       slots = List<FrontendScreenSlotSpec>.unmodifiable(slots),
       formFields = List<FrontendFormFieldSpec>.unmodifiable(formFields),
       apiCalls = List<FrontendScreenApiCallSpec>.unmodifiable(apiCalls),
       mockups = List<FrontendMockupSnapshot>.unmodifiable(mockups);

  /// Identifiant technique unique de l'écran Frontend.
  final String id;

  /// Code court optionnel hérité ou aligné avec Spec UX (ex. `SCR-001`).
  final String code;

  /// Nom technique ASCII (`PascalCase`, ex. `OrdersExplorerScreen`).
  final String technicalName;

  /// Intitulé métier lisible de l'écran.
  final String name;

  /// Chemin de route applicative normalisé (commençant par `'/'` lorsqu'il est non vide).
  final String routePath;

  /// Identifiant de l'application Front porteuse (`null` si partagé).
  final String? applicationId;

  /// Identifiant de l'écran UX d'origine (`UxScreenSpec.id`) en cas de promotion.
  final String sourceUxScreenId;

  /// Pattern d'architecture spatiale retenu pour l'écran.
  final UxScreenPattern pattern;

  /// Version sémantique (`x.y.z`).
  final String version;

  /// États d'avancement par étape ([ContractStage]).
  final Map<ContractStage, ContractStatus> states;

  /// Emplacements spatiaux et liaisons composants / contrats de l'écran.
  final List<FrontendScreenSlotSpec> slots;

  /// Champs de saisie et validations associées si l'écran comporte un formulaire.
  final List<FrontendFormFieldSpec> formFields;

  /// Appels API déclenchés par l'écran.
  final List<FrontendScreenApiCallSpec> apiCalls;

  /// Comportement visuel pendant le chargement des données (ex. `skeleton`).
  final String loadingState;

  /// Message et action affichés lorsque les données sont vides.
  final String emptyState;

  /// Stratégie d'affichage et de reprise sur erreur technique ou métier.
  final String errorState;

  /// Consignes d'adaptation responsive par points de rupture (Desktop / Tablette / Mobile).
  final String responsiveNotes;

  /// Référence optionnelle vers la frame correspondante dans Figma.
  final FigmaNodeReference? figmaRef;

  /// Captures de maquettes illustrant l'écran.
  final List<FrontendMockupSnapshot> mockups;

  /// Indique si l'écran est prêt pour le développement : étapes de conception
  /// ([ContractStage.design]) et de validation ([ContractStage.validation])
  /// toutes deux terminées.
  bool get isReadyForDev =>
      states[ContractStage.design] == ContractStatus.done &&
      states[ContractStage.validation] == ContractStatus.done;

  /// Normalise un chemin de route non vide pour débuter par `'/'`.
  static String normalizeRoutePath(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final withSlash = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    final collapsed = withSlash.replaceAll(RegExp(r'/+'), '/');
    if (collapsed.length > 1 && collapsed.endsWith('/')) {
      return collapsed.substring(0, collapsed.length - 1);
    }
    return collapsed;
  }

  /// Indique si cet écran correspond au filtre d'application [targetApplicationId].
  ///
  /// Retourne `true` lorsque [targetApplicationId] est `null`, lorsque
  /// [applicationId] est `null`, ou lorsqu'ils sont identiques.
  bool matchesApplication(String? targetApplicationId) =>
      targetApplicationId == null ||
      applicationId == null ||
      applicationId == targetApplicationId;

  /// Retourne le statut de l'étape [stage] ([ContractStatus.pending] par défaut).
  ContractStatus statusOf(ContractStage stage) =>
      states[stage] ?? ContractStatus.pending;

  /// Vérifie les invariants de la spécification d'écran Frontend.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FrontendScreenDesignSpec.id ne peut pas être vide.',
      );
    }
    if (!_asciiIdentifierPattern.hasMatch(technicalName)) {
      throw FormatException(
        'FrontendScreenDesignSpec.technicalName invalide : $technicalName',
      );
    }
    if (name.trim().isEmpty) {
      throw const FormatException(
        'FrontendScreenDesignSpec.name ne peut pas être vide.',
      );
    }
    if (routePath.isNotEmpty && !routePath.startsWith('/')) {
      throw FormatException(
        'FrontendScreenDesignSpec.routePath doit commencer par "/" : $routePath',
      );
    }
    if (applicationId != null && applicationId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendScreenDesignSpec.applicationId ne peut pas être une chaîne vide.',
      );
    }
    if (!_semVerPattern.hasMatch(version)) {
      throw FormatException(
        'FrontendScreenDesignSpec.version doit être au format x.y.z : $version',
      );
    }
    final slotIds = <String>{};
    for (final slot in slots) {
      slot.validate();
      if (!slotIds.add(slot.id)) {
        throw FormatException(
          'Identifiant de slot dupliqué sur l’écran $technicalName : ${slot.id}',
        );
      }
    }
    for (final field in formFields) {
      field.validate();
    }
    for (final call in apiCalls) {
      call.validate();
    }
    figmaRef?.validate();
    final mockupIds = <String>{};
    for (final mockup in mockups) {
      mockup.validate();
      if (!mockupIds.add(mockup.id)) {
        throw FormatException(
          'Identifiant de mockup dupliqué sur l’écran $technicalName : ${mockup.id}',
        );
      }
    }
  }

  /// Retourne une copie modifiée de l'écran Frontend.
  FrontendScreenDesignSpec copyWith({
    String? id,
    String? code,
    String? technicalName,
    String? name,
    String? routePath,
    String? applicationId,
    bool clearApplicationId = false,
    String? sourceUxScreenId,
    UxScreenPattern? pattern,
    String? version,
    Map<ContractStage, ContractStatus>? states,
    List<FrontendScreenSlotSpec>? slots,
    List<FrontendFormFieldSpec>? formFields,
    List<FrontendScreenApiCallSpec>? apiCalls,
    String? loadingState,
    String? emptyState,
    String? errorState,
    String? responsiveNotes,
    FigmaNodeReference? figmaRef,
    bool clearFigmaRef = false,
    List<FrontendMockupSnapshot>? mockups,
  }) => FrontendScreenDesignSpec(
    id: id ?? this.id,
    code: code ?? this.code,
    technicalName: technicalName ?? this.technicalName,
    name: name ?? this.name,
    routePath: routePath ?? this.routePath,
    applicationId: clearApplicationId
        ? null
        : (applicationId ?? this.applicationId),
    sourceUxScreenId: sourceUxScreenId ?? this.sourceUxScreenId,
    pattern: pattern ?? this.pattern,
    version: version ?? this.version,
    states: states ?? this.states,
    slots: slots ?? this.slots,
    formFields: formFields ?? this.formFields,
    apiCalls: apiCalls ?? this.apiCalls,
    loadingState: loadingState ?? this.loadingState,
    emptyState: emptyState ?? this.emptyState,
    errorState: errorState ?? this.errorState,
    responsiveNotes: responsiveNotes ?? this.responsiveNotes,
    figmaRef: clearFigmaRef ? null : (figmaRef ?? this.figmaRef),
    mockups: mockups ?? this.mockups,
  );

  /// Sérialise l'écran Frontend en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (code.isNotEmpty) 'code': code,
    'technicalName': technicalName,
    'name': name,
    'routePath': routePath,
    if (applicationId != null) 'applicationId': applicationId,
    if (sourceUxScreenId.isNotEmpty) 'sourceUxScreenId': sourceUxScreenId,
    'pattern': pattern.name,
    'version': version,
    if (states.isNotEmpty) 'states': contractStatesToJson(states),
    if (slots.isNotEmpty) 'slots': [for (final s in slots) s.toJson()],
    if (formFields.isNotEmpty)
      'formFields': [for (final f in formFields) f.toJson()],
    if (apiCalls.isNotEmpty) 'apiCalls': [for (final a in apiCalls) a.toJson()],
    if (loadingState.isNotEmpty) 'loadingState': loadingState,
    if (emptyState.isNotEmpty) 'emptyState': emptyState,
    if (errorState.isNotEmpty) 'errorState': errorState,
    if (responsiveNotes.isNotEmpty) 'responsiveNotes': responsiveNotes,
    if (figmaRef != null) 'figmaRef': figmaRef!.toJson(),
    if (mockups.isNotEmpty) 'mockups': [for (final m in mockups) m.toJson()],
  };

  /// Désérialise un écran Frontend depuis JSON.
  factory FrontendScreenDesignSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendScreenDesignSpec doit être un objet JSON.',
      );
    }
    final rawAppId = (raw['applicationId'] as String?)?.trim();
    final rawVersion = (raw['version'] as String?)?.trim() ?? '';
    final hasRouteKey = raw.containsKey('routePath');
    final rawRoute = hasRouteKey ? ((raw['routePath'] as String?) ?? '') : '/';
    final screen = FrontendScreenDesignSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      code: (raw['code'] as String?)?.trim() ?? '',
      technicalName: (raw['technicalName'] as String?)?.trim() ?? '',
      name: (raw['name'] as String?)?.trim() ?? '',
      routePath: rawRoute,
      applicationId: (rawAppId == null || rawAppId.isEmpty) ? null : rawAppId,
      sourceUxScreenId: (raw['sourceUxScreenId'] as String?)?.trim() ?? '',
      pattern: UxScreenPattern.fromJson(raw['pattern']),
      version: rawVersion.isEmpty ? '0.1.0' : rawVersion,
      states: parseContractStatesJson(raw['states']),
      slots: <FrontendScreenSlotSpec>[
        if (raw['slots'] is List)
          for (final item in raw['slots'] as List)
            FrontendScreenSlotSpec.fromJson(item),
      ],
      formFields: <FrontendFormFieldSpec>[
        if (raw['formFields'] is List)
          for (final item in raw['formFields'] as List)
            FrontendFormFieldSpec.fromJson(item),
      ],
      apiCalls: <FrontendScreenApiCallSpec>[
        if (raw['apiCalls'] is List)
          for (final item in raw['apiCalls'] as List)
            FrontendScreenApiCallSpec.fromJson(item),
      ],
      loadingState: (raw['loadingState'] as String?)?.trim() ?? '',
      emptyState: (raw['emptyState'] as String?)?.trim() ?? '',
      errorState: (raw['errorState'] as String?)?.trim() ?? '',
      responsiveNotes: (raw['responsiveNotes'] as String?)?.trim() ?? '',
      figmaRef: raw['figmaRef'] == null
          ? null
          : FigmaNodeReference.fromJson(raw['figmaRef']),
      mockups: <FrontendMockupSnapshot>[
        if (raw['mockups'] is List)
          for (final item in raw['mockups'] as List)
            FrontendMockupSnapshot.fromJson(item),
      ],
    );
    screen.validate();
    return screen;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendScreenDesignSpec &&
          other.id == id &&
          other.code == code &&
          other.technicalName == technicalName &&
          other.name == name &&
          other.routePath == routePath &&
          other.applicationId == applicationId &&
          other.sourceUxScreenId == sourceUxScreenId &&
          other.pattern == pattern &&
          other.version == version &&
          mapEquals(other.states, states) &&
          listEquals(other.slots, slots) &&
          listEquals(other.formFields, formFields) &&
          listEquals(other.apiCalls, apiCalls) &&
          other.loadingState == loadingState &&
          other.emptyState == emptyState &&
          other.errorState == errorState &&
          other.responsiveNotes == responsiveNotes &&
          other.figmaRef == figmaRef &&
          listEquals(other.mockups, mockups);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    code,
    technicalName,
    name,
    routePath,
    applicationId,
    sourceUxScreenId,
    pattern,
    version,
    _contractStatesHash(states),
    Object.hashAll(slots),
    Object.hashAll(formFields),
    Object.hashAll(apiCalls),
    loadingState,
    emptyState,
    errorState,
    responsiveNotes,
    figmaRef,
    Object.hashAll(mockups),
  ]);
}

/// Agrégat immuable de conception Frontend d'un domaine fonctionnel :
/// tokens du Design System, catalogue de composants UI, écrans/formulaires,
/// architecture de navigation/guards et historiques IA.
@immutable
class FrontendDesignSpec {
  /// Construit une spécification Frontend de domaine immuable.
  FrontendDesignSpec({
    this.tokens = FrontendDesignTokensSpec.empty,
    List<FrontendUiComponentSpec> components =
        const <FrontendUiComponentSpec>[],
    List<FrontendScreenDesignSpec> screens = const <FrontendScreenDesignSpec>[],
    FrontendNavigationSpec? navigation,
    List<SpecChatMessage> designSystemChat = const <SpecChatMessage>[],
    List<SpecChatMessage> screensChat = const <SpecChatMessage>[],
    List<SpecChatMessage> navigationChat = const <SpecChatMessage>[],
  }) : components = List<FrontendUiComponentSpec>.unmodifiable(components),
       screens = List<FrontendScreenDesignSpec>.unmodifiable(screens),
       navigation = navigation ?? FrontendNavigationSpec.empty,
       designSystemChat = List<SpecChatMessage>.unmodifiable(designSystemChat),
       screensChat = List<SpecChatMessage>.unmodifiable(screensChat),
       navigationChat = List<SpecChatMessage>.unmodifiable(navigationChat);

  /// Spécification Frontend vide par défaut.
  static final FrontendDesignSpec empty = FrontendDesignSpec();

  /// Tokens fondateurs du Design System du domaine.
  final FrontendDesignTokensSpec tokens;

  /// Catalogue des composants UI réutilisables (atomes, molécules, organismes, templates).
  final List<FrontendUiComponentSpec> components;

  /// Spécifications détaillées des écrans, vues et formulaires Frontend.
  final List<FrontendScreenDesignSpec> screens;

  /// Spécification de navigation, shells, routes typées, guards et deep links.
  final FrontendNavigationSpec navigation;

  /// Historique de conversation IA dédié à l'atelier « Design System & Composants ».
  final List<SpecChatMessage> designSystemChat;

  /// Historique de conversation IA dédié à l'atelier « Écrans, Vues & Formulaires ».
  final List<SpecChatMessage> screensChat;

  /// Historique de conversation IA dédié à l'atelier « Navigation, Shell & Guards ».
  final List<SpecChatMessage> navigationChat;

  /// Indique si au moins un token personnalisé, un composant, un écran, une navigation ou un échange IA est présent.
  bool get hasContent =>
      tokens.hasContent ||
      components.isNotEmpty ||
      screens.isNotEmpty ||
      navigation.hasContent ||
      designSystemChat.isNotEmpty ||
      screensChat.isNotEmpty ||
      navigationChat.isNotEmpty;

  /// Recherche un composant UI par son identifiant [id], ou retourne `null`.
  FrontendUiComponentSpec? componentById(String? id) {
    final target = id?.trim();
    if (target == null || target.isEmpty) return null;
    for (final component in components) {
      if (component.id == target) return component;
    }
    return null;
  }

  /// Recherche un écran Frontend par son identifiant [id], ou retourne `null`.
  FrontendScreenDesignSpec? screenById(String? id) {
    final target = id?.trim();
    if (target == null || target.isEmpty) return null;
    for (final screen in screens) {
      if (screen.id == target) return screen;
    }
    return null;
  }

  /// Retourne les composants UI applicables à [applicationId] (incluant les composants partagés).
  List<FrontendUiComponentSpec> componentsForApplication(
    String? applicationId,
  ) => List<FrontendUiComponentSpec>.unmodifiable(
    components.where((c) => c.matchesApplication(applicationId)),
  );

  /// Retourne les écrans Frontend applicables à [applicationId] (incluant les écrans partagés).
  List<FrontendScreenDesignSpec> screensForApplication(String? applicationId) =>
      List<FrontendScreenDesignSpec>.unmodifiable(
        screens.where((s) => s.matchesApplication(applicationId)),
      );

  /// Vérifie l'intégrité des tokens, composants et écrans ainsi que l'unicité des identifiants et noms techniques.
  void validate() {
    tokens.validate();
    final componentIds = <String>{};
    final componentTechByScope = <String>{};
    for (final component in components) {
      component.validate();
      if (!componentIds.add(component.id)) {
        throw FormatException(
          'Identifiant de composant UI dupliqué : ${component.id}',
        );
      }
      final scopeKey =
          '${component.applicationId ?? '*'}::${component.technicalName.toLowerCase()}';
      if (!componentTechByScope.add(scopeKey)) {
        throw FormatException(
          'Nom technique de composant UI dupliqué pour la portée '
          '${component.applicationId ?? '*'} : ${component.technicalName}',
        );
      }
    }

    final screenIds = <String>{};
    final screenTechByScope = <String>{};
    for (final screen in screens) {
      screen.validate();
      if (!screenIds.add(screen.id)) {
        throw FormatException(
          'Identifiant d’écran Frontend dupliqué : ${screen.id}',
        );
      }
      final scopeKey =
          '${screen.applicationId ?? '*'}::${screen.technicalName.toLowerCase()}';
      if (!screenTechByScope.add(scopeKey)) {
        throw FormatException(
          'Nom technique d’écran Frontend dupliqué pour la portée '
          '${screen.applicationId ?? '*'} : ${screen.technicalName}',
        );
      }
    }

    navigation.validate();
  }

  /// Retourne une copie modifiée de la spécification Frontend.
  FrontendDesignSpec copyWith({
    FrontendDesignTokensSpec? tokens,
    List<FrontendUiComponentSpec>? components,
    List<FrontendScreenDesignSpec>? screens,
    FrontendNavigationSpec? navigation,
    List<SpecChatMessage>? designSystemChat,
    List<SpecChatMessage>? screensChat,
    List<SpecChatMessage>? navigationChat,
  }) => FrontendDesignSpec(
    tokens: tokens ?? this.tokens,
    components: components ?? this.components,
    screens: screens ?? this.screens,
    navigation: navigation ?? this.navigation,
    designSystemChat: designSystemChat ?? this.designSystemChat,
    screensChat: screensChat ?? this.screensChat,
    navigationChat: navigationChat ?? this.navigationChat,
  );

  /// Sérialise la spécification Frontend en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (tokens.hasContent) 'tokens': tokens.toJson(),
    if (components.isNotEmpty)
      'components': [for (final c in components) c.toJson()],
    if (screens.isNotEmpty) 'screens': [for (final s in screens) s.toJson()],
    if (navigation.hasContent) 'navigation': navigation.toJson(),
    if (designSystemChat.isNotEmpty)
      'designSystemChat': [for (final m in designSystemChat) m.toJson()],
    if (screensChat.isNotEmpty)
      'screensChat': [for (final m in screensChat) m.toJson()],
    if (navigationChat.isNotEmpty)
      'navigationChat': [for (final m in navigationChat) m.toJson()],
  };

  /// Désérialise une spécification Frontend depuis JSON.
  factory FrontendDesignSpec.fromJson(Object? raw) {
    if (raw == null) return FrontendDesignSpec.empty;
    if (raw is! Map) {
      throw const FormatException(
        'FrontendDesignSpec doit être un objet JSON.',
      );
    }
    final spec = FrontendDesignSpec(
      tokens: raw['tokens'] == null
          ? FrontendDesignTokensSpec.empty
          : FrontendDesignTokensSpec.fromJson(raw['tokens']),
      components: <FrontendUiComponentSpec>[
        if (raw['components'] is List)
          for (final item in raw['components'] as List)
            FrontendUiComponentSpec.fromJson(item),
      ],
      screens: <FrontendScreenDesignSpec>[
        if (raw['screens'] is List)
          for (final item in raw['screens'] as List)
            FrontendScreenDesignSpec.fromJson(item),
      ],
      navigation: raw['navigation'] == null
          ? FrontendNavigationSpec.empty
          : FrontendNavigationSpec.fromJson(raw['navigation']),
      designSystemChat: <SpecChatMessage>[
        if (raw['designSystemChat'] is List)
          for (final msg in raw['designSystemChat'] as List)
            if (msg is Map) SpecChatMessage.fromJson(msg),
      ],
      screensChat: <SpecChatMessage>[
        if (raw['screensChat'] is List)
          for (final msg in raw['screensChat'] as List)
            if (msg is Map) SpecChatMessage.fromJson(msg),
      ],
      navigationChat: <SpecChatMessage>[
        if (raw['navigationChat'] is List)
          for (final msg in raw['navigationChat'] as List)
            if (msg is Map) SpecChatMessage.fromJson(msg),
      ],
    );
    spec.validate();
    return spec;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendDesignSpec &&
          other.tokens == tokens &&
          listEquals(other.components, components) &&
          listEquals(other.screens, screens) &&
          other.navigation == navigation &&
          listEquals(other.designSystemChat, designSystemChat) &&
          listEquals(other.screensChat, screensChat) &&
          listEquals(other.navigationChat, navigationChat);

  @override
  int get hashCode => Object.hash(
    tokens,
    Object.hashAll(components),
    Object.hashAll(screens),
    navigation,
    Object.hashAll(designSystemChat),
    Object.hashAll(screensChat),
    Object.hashAll(navigationChat),
  );
}
