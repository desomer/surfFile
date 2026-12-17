/// Modèles immuables de l'index enrichi des documents de brief
/// ([SpecBriefSectionRef], [SpecBriefDocumentStructure],
/// [SpecBriefDocumentAiSummary], [SpecBriefIndex]).
///
/// Combine une extraction structurelle déterministe (titres, plan des sections
/// avec numéros de ligne, clés racine, symboles, codes métier) et un résumé
/// sémantique IA optionnel et incrémental indexé par empreinte de contenu.
library;

import 'package:flutter/foundation.dart';

/// Référence de section (titre ou table) extraite d'un document de brief avec
/// son numéro de ligne exact (base 1).
@immutable
class SpecBriefSectionRef {
  /// Crée une référence de section immuable.
  const SpecBriefSectionRef({
    required this.heading,
    required this.line,
    this.level = 1,
  });

  /// Libellé nettoyé de la section.
  final String heading;

  /// Numéro de ligne (base 1) dans le document texte.
  final int line;

  /// Niveau hiérarchique (`1` = H1/principal, `2` = H2/feuille, `3` = H3).
  final int level;

  /// Sérialise la référence en JSON compact.
  Map<String, Object?> toJson() => <String, Object?>{
    'heading': heading,
    'line': line,
    if (level != 1) 'level': level,
  };

  /// Désérialise une référence depuis JSON (ou `null` si invalide).
  static SpecBriefSectionRef? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final heading = (raw['heading'] as String?)?.trim() ?? '';
    final line = raw['line'];
    if (heading.isEmpty || line is! int || line < 1) return null;
    final levelRaw = raw['level'];
    final level = levelRaw is int && levelRaw >= 1 && levelRaw <= 6
        ? levelRaw
        : 1;
    return SpecBriefSectionRef(heading: heading, line: line, level: level);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBriefSectionRef &&
          other.heading == heading &&
          other.line == line &&
          other.level == level;

  @override
  int get hashCode => Object.hash(heading, line, level);
}

/// Structure déterministe extraite sans appel IA d'un document de brief.
@immutable
class SpecBriefDocumentStructure {
  /// Crée une fiche structurelle immuable pour un document de brief.
  SpecBriefDocumentStructure({
    required this.contentFingerprint,
    required this.byteLength,
    this.lineCount = 0,
    this.title = '',
    List<SpecBriefSectionRef> sections = const <SpecBriefSectionRef>[],
    List<String> rootKeys = const <String>[],
    List<String> symbols = const <String>[],
    List<String> detectedCodes = const <String>[],
  }) : sections = List<SpecBriefSectionRef>.unmodifiable(sections),
       rootKeys = List<String>.unmodifiable(rootKeys),
       symbols = List<String>.unmodifiable(symbols),
       detectedCodes = List<String>.unmodifiable(detectedCodes);

  /// Empreinte déterministe du contenu (`mimeType` + octets).
  final String contentFingerprint;

  /// Volume en octets du document.
  final int byteLength;

  /// Nombre de lignes pour un document textuel (`0` pour une image).
  final int lineCount;

  /// Titre principal ou première ligne significative extraite.
  final String title;

  /// Sections principales (titres Markdown, feuilles Excel, tables TOML, H1/H2 HTML).
  final List<SpecBriefSectionRef> sections;

  /// Clés racine (pour JSON / YAML / TOML).
  final List<String> rootKeys;

  /// Principaux symboles de code (classes, fonctions, méthodes) avec numéro de ligne.
  final List<String> symbols;

  /// Codes métier détectés (`INIT-xx`, `FEAT-xx`, `E01`…, `EXF-xxx`, `RG-xxx`, `ADR-xxx`…).
  final List<String> detectedCodes;

  /// Sérialise la structure en JSON compact.
  Map<String, Object?> toJson() => <String, Object?>{
    'contentFingerprint': contentFingerprint,
    'byteLength': byteLength,
    if (lineCount > 0) 'lineCount': lineCount,
    if (title.isNotEmpty) 'title': title,
    if (sections.isNotEmpty)
      'sections': [for (final s in sections) s.toJson()],
    if (rootKeys.isNotEmpty) 'rootKeys': rootKeys,
    if (symbols.isNotEmpty) 'symbols': symbols,
    if (detectedCodes.isNotEmpty) 'detectedCodes': detectedCodes,
  };

  /// Désérialise une structure depuis JSON (ou `null` si invalide).
  static SpecBriefDocumentStructure? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final fp = (raw['contentFingerprint'] as String?)?.trim() ?? '';
    if (fp.isEmpty) return null;
    final byteLength = raw['byteLength'] is int ? raw['byteLength'] as int : 0;
    final lineCount = raw['lineCount'] is int ? raw['lineCount'] as int : 0;
    final title = (raw['title'] as String?)?.trim() ?? '';
    final sections = <SpecBriefSectionRef>[
      if (raw['sections'] is List)
        for (final item in raw['sections'] as List)
          ?SpecBriefSectionRef.tryFromJson(item),
    ];
    List<String> readStrings(Object? listRaw) => <String>[
      if (listRaw is List)
        for (final item in listRaw)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    return SpecBriefDocumentStructure(
      contentFingerprint: fp,
      byteLength: byteLength,
      lineCount: lineCount,
      title: title,
      sections: sections,
      rootKeys: readStrings(raw['rootKeys']),
      symbols: readStrings(raw['symbols']),
      detectedCodes: readStrings(raw['detectedCodes']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBriefDocumentStructure &&
          other.contentFingerprint == contentFingerprint &&
          other.byteLength == byteLength &&
          other.lineCount == lineCount &&
          other.title == title &&
          listEquals(other.sections, sections) &&
          listEquals(other.rootKeys, rootKeys) &&
          listEquals(other.symbols, symbols) &&
          listEquals(other.detectedCodes, detectedCodes);

  @override
  int get hashCode => Object.hash(
    contentFingerprint,
    byteLength,
    lineCount,
    title,
    Object.hashAll(sections),
    Object.hashAll(rootKeys),
    Object.hashAll(symbols),
    Object.hashAll(detectedCodes),
  );
}

/// Résumé sémantique IA optionnel généré pour un document de brief (texte ou
/// description visuelle d'une image/capture) et persisté par empreinte.
@immutable
class SpecBriefDocumentAiSummary {
  /// Crée un résumé IA immuable.
  SpecBriefDocumentAiSummary({
    required this.contentFingerprint,
    required this.summary,
    List<String> topics = const <String>[],
    DateTime? summarizedAt,
  }) : topics = List<String>.unmodifiable(topics),
       summarizedAt = (summarizedAt ?? DateTime.now().toUtc()).toUtc();

  /// Empreinte du document au moment où ce résumé a été généré.
  final String contentFingerprint;

  /// Résumé métier concis (2 à 3 phrases en français) ou description visuelle d'image.
  final String summary;

  /// Mots-clés / thèmes métier clés couverts par le document.
  final List<String> topics;

  /// Date UTC de génération du résumé.
  final DateTime summarizedAt;

  /// Sérialise le résumé IA en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'contentFingerprint': contentFingerprint,
    'summary': summary,
    if (topics.isNotEmpty) 'topics': topics,
    'summarizedAt': summarizedAt.toUtc().toIso8601String(),
  };

  /// Désérialise un résumé IA depuis JSON (ou `null` si invalide).
  static SpecBriefDocumentAiSummary? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final fp = (raw['contentFingerprint'] as String?)?.trim() ?? '';
    final summary = (raw['summary'] as String?)?.trim() ?? '';
    if (fp.isEmpty || summary.isEmpty) return null;
    final topics = <String>[
      if (raw['topics'] is List)
        for (final item in raw['topics'] as List)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final tsRaw = raw['summarizedAt'];
    final ts = tsRaw is String ? DateTime.tryParse(tsRaw)?.toUtc() : null;
    return SpecBriefDocumentAiSummary(
      contentFingerprint: fp,
      summary: summary,
      topics: topics,
      summarizedAt: ts,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBriefDocumentAiSummary &&
          other.contentFingerprint == contentFingerprint &&
          other.summary == summary &&
          listEquals(other.topics, topics) &&
          other.summarizedAt == summarizedAt;

  @override
  int get hashCode => Object.hash(
    contentFingerprint,
    summary,
    Object.hashAll(topics),
    summarizedAt,
  );
}

/// Index sémantique IA persisté pour les documents de brief d'un projet.
@immutable
class SpecBriefIndex {
  /// Crée un index de brief immuable.
  SpecBriefIndex({
    this.globalOverview = '',
    this.globalOverviewFingerprint = '',
    Map<String, SpecBriefDocumentAiSummary> summariesByFingerprint =
        const <String, SpecBriefDocumentAiSummary>{},
  }) : summariesByFingerprint =
           Map<String, SpecBriefDocumentAiSummary>.unmodifiable(
             summariesByFingerprint,
           );

  /// Index vide par défaut.
  static final SpecBriefIndex empty = SpecBriefIndex();

  /// Synthèse globale IA (4 à 6 phrases) couvrant l'ensemble du dossier de brief.
  final String globalOverview;

  /// Empreinte combinée de la collection de documents lors de la génération de [globalOverview].
  final String globalOverviewFingerprint;

  /// Résumés IA individuels indexés par `contentFingerprint`.
  final Map<String, SpecBriefDocumentAiSummary> summariesByFingerprint;

  /// Vrai lorsqu'aucune synthèse ni aucun résumé individuel n'est enregistré.
  bool get isEmpty =>
      globalOverview.trim().isEmpty && summariesByFingerprint.isEmpty;

  /// Vrai lorsqu'au moins un résumé ou une synthèse globale est disponible.
  bool get isNotEmpty => !isEmpty;

  /// Retourne le résumé IA associé à [fingerprint], ou `null` si absent.
  SpecBriefDocumentAiSummary? summaryForFingerprint(String fingerprint) =>
      summariesByFingerprint[fingerprint];

  /// Retourne une copie enrichie des résumés [added] et d'une synthèse éventuelle.
  SpecBriefIndex mergeSummaries(
    Map<String, SpecBriefDocumentAiSummary> added, {
    String? globalOverview,
    String? globalOverviewFingerprint,
  }) => SpecBriefIndex(
    globalOverview: globalOverview ?? this.globalOverview,
    globalOverviewFingerprint:
        globalOverviewFingerprint ?? this.globalOverviewFingerprint,
    summariesByFingerprint: <String, SpecBriefDocumentAiSummary>{
      ...summariesByFingerprint,
      ...added,
    },
  );

  /// Ne conserve que les résumés correspondant à [activeFingerprints].
  ///
  /// Efface également [globalOverview] si aucun document ne subsiste.
  SpecBriefIndex retainFingerprints(Set<String> activeFingerprints) {
    if (activeFingerprints.isEmpty) return SpecBriefIndex.empty;
    final filtered = <String, SpecBriefDocumentAiSummary>{
      for (final entry in summariesByFingerprint.entries)
        if (activeFingerprints.contains(entry.key)) entry.key: entry.value,
    };
    return SpecBriefIndex(
      globalOverview: globalOverview,
      globalOverviewFingerprint: globalOverviewFingerprint,
      summariesByFingerprint: filtered,
    );
  }

  /// Crée une copie partiellement modifiée.
  SpecBriefIndex copyWith({
    String? globalOverview,
    String? globalOverviewFingerprint,
    Map<String, SpecBriefDocumentAiSummary>? summariesByFingerprint,
  }) => SpecBriefIndex(
    globalOverview: globalOverview ?? this.globalOverview,
    globalOverviewFingerprint:
        globalOverviewFingerprint ?? this.globalOverviewFingerprint,
    summariesByFingerprint:
        summariesByFingerprint ?? this.summariesByFingerprint,
  );

  /// Sérialise l'index IA en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (globalOverview.trim().isNotEmpty) 'globalOverview': globalOverview.trim(),
    if (globalOverviewFingerprint.trim().isNotEmpty)
      'globalOverviewFingerprint': globalOverviewFingerprint.trim(),
    if (summariesByFingerprint.isNotEmpty)
      'summaries': [
        for (final entry in summariesByFingerprint.values) entry.toJson(),
      ],
  };

  /// Désérialise l'index IA depuis JSON (retourne [SpecBriefIndex.empty] si absent/invalide).
  factory SpecBriefIndex.fromJson(Object? raw) {
    if (raw is! Map) return SpecBriefIndex.empty;
    final overview = (raw['globalOverview'] as String?)?.trim() ?? '';
    final overviewFp =
        (raw['globalOverviewFingerprint'] as String?)?.trim() ?? '';
    final map = <String, SpecBriefDocumentAiSummary>{};
    final rawSummaries = raw['summaries'];
    if (rawSummaries is List) {
      for (final item in rawSummaries) {
        final parsed = SpecBriefDocumentAiSummary.tryFromJson(item);
        if (parsed != null) {
          map[parsed.contentFingerprint] = parsed;
        }
      }
    } else if (rawSummaries is Map) {
      for (final entry in rawSummaries.entries) {
        final parsed = SpecBriefDocumentAiSummary.tryFromJson(entry.value);
        if (parsed != null) {
          map[parsed.contentFingerprint] = parsed;
        }
      }
    }
    if (overview.isEmpty && map.isEmpty) return SpecBriefIndex.empty;
    return SpecBriefIndex(
      globalOverview: overview,
      globalOverviewFingerprint: overviewFp,
      summariesByFingerprint: map,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBriefIndex &&
          other.globalOverview == globalOverview &&
          other.globalOverviewFingerprint == globalOverviewFingerprint &&
          mapEquals(other.summariesByFingerprint, summariesByFingerprint);

  @override
  int get hashCode => Object.hash(
    globalOverview,
    globalOverviewFingerprint,
    Object.hashAllUnordered(summariesByFingerprint.entries),
  );
}
