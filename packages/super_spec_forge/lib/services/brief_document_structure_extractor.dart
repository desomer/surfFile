/// Extraction structurelle déterministe des documents de brief
/// ([BriefDocumentStructureExtractor]).
///
/// Calcule instantanément et sans appel IA :
/// - une empreinte stable du contenu (`contentFingerprint`) pour le résumé IA incrémental ;
/// - le titre / première ligne significative ;
/// - le plan des sections (titres Markdown, feuilles Excel, tables TOML, H1/H2 HTML) avec numéros de ligne ;
/// - les clés racine (JSON / YAML / TOML) et symboles code principaux ;
/// - les identifiants métier détectés (`E01`…, `INIT-`, `FEAT-`, `EXF-`, `RG-`, `ADR-`, `US-`…).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/spec_brief_index.dart';

/// Extracteur déterministe de métadonnées structurelles sur les documents de brief.
abstract final class BriefDocumentStructureExtractor {
  /// Nombre maximal de sections retenues par document.
  static const int maxSections = 12;

  /// Nombre maximal de clés racine retenues pour un document structuré (JSON/YAML/TOML).
  static const int maxRootKeys = 12;

  /// Nombre maximal de symboles de code retenus par fichier source.
  static const int maxSymbols = 10;

  /// Nombre maximal de codes métier uniques retenus par document.
  static const int maxDetectedCodes = 15;

  /// Longueur maximale du titre / aperçu extrait.
  static const int maxTitleChars = 120;

  static final Map<String, SpecBriefDocumentStructure> _cache =
      <String, SpecBriefDocumentStructure>{};
  static const int _maxCacheEntries = 512;

  static final RegExp _mdHeadingRegex = RegExp(r'^(#{1,3})\s+(.+?)\s*#*$');
  static final RegExp _tomlTableRegex = RegExp(
    r'^\s*\[{1,2}\s*([^\[\]#]+?)\s*\]{1,2}\s*$',
  );
  static final RegExp _tomlKeyRegex = RegExp(r'^([A-Za-z0-9_.-]+)\s*=');
  static final RegExp _yamlKeyRegex = RegExp(r'^([A-Za-z0-9_.-]+)\s*:');
  static final RegExp _htmlTitleRegex = RegExp(
    r'<title[^>]*>(.*?)</title>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _htmlHeadingRegex = RegExp(
    r'<h([1-3])[^>]*>(.*?)</h\1>',
    caseSensitive: false,
  );
  static final RegExp _htmlTagStripRegex = RegExp(r'<[^>]+>');
  static final RegExp _codeSymbolRegex = RegExp(
    r'^\s*(?:export\s+)?(?:default\s+)?(?:abstract\s+|final\s+|sealed\s+|async\s+|public\s+|private\s+|protected\s+|static\s+)*'
    r'(class|enum|interface|mixin|extension|def|function|struct|trait)\s+([A-Za-z_][A-Za-z0-9_]*)',
  );
  static final RegExp _domainCodeRegex = RegExp(
    r'\b(?:INIT-\d{1,4}|FEAT-\d{1,4}|EXF-\d{1,4}|ENF-\d{1,4}|RG-(?:[A-Z0-9]+-)?\d{1,4}|US-\d{1,4}|ADR-\d{1,4}|BC-\d{1,4}|SCR-\d{1,4}|JRN-\d{1,4}|BDD-\d{1,4}|SCN-\d{1,4}|FIX-\d{1,4}|EM-\d{1,4}|E\d{2})\b',
  );

  static const Set<String> _codeExtensions = <String>{
    '.dart',
    '.py',
    '.js',
    '.mjs',
    '.jsx',
    '.ts',
    '.tsx',
    '.java',
    '.kt',
    '.kts',
    '.cs',
    '.go',
    '.rs',
    '.rb',
    '.php',
    '.swift',
    '.c',
    '.cc',
    '.cpp',
    '.h',
    '.hpp',
  };

  /// Calcule une empreinte hexadécimale déterministe pour [attachment]
  /// (`mimeType` + contenu binaire/texte).
  static String fingerprintOf(VibeChatAttachment attachment) {
    final mimeBytes = utf8.encode(attachment.mimeType);
    final payload = attachment.bytes.isNotEmpty
        ? attachment.bytes
        : (attachment.textContent != null
              ? Uint8List.fromList(utf8.encode(attachment.textContent!))
              : Uint8List(0));
    return _hashBytes(mimeBytes, payload);
  }

  /// Calcule une empreinte combinée pour une collection ordonnée de documents
  /// (permet de savoir si la synthèse globale IA est toujours à jour).
  static String collectionFingerprint(List<VibeChatAttachment> documents) {
    if (documents.isEmpty) return '';
    final buffer = StringBuffer();
    for (final doc in documents) {
      buffer
        ..write(doc.name)
        ..write(':')
        ..write(fingerprintOf(doc))
        ..writeln();
    }
    final bytes = Uint8List.fromList(utf8.encode(buffer.toString()));
    return _hashBytes(const <int>[0x42, 0x52, 0x49, 0x45, 0x46], bytes);
  }

  /// Extrait (avec cache mémoire) la structure déterministe de [attachment].
  static SpecBriefDocumentStructure extract(VibeChatAttachment attachment) {
    final fp = fingerprintOf(attachment);
    final cacheKey = '${attachment.name}|$fp';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final structure = _computeStructure(attachment, fp);
    if (_cache.length >= _maxCacheEntries) {
      _cache.clear();
    }
    _cache[cacheKey] = structure;
    return structure;
  }

  static SpecBriefDocumentStructure _computeStructure(
    VibeChatAttachment attachment,
    String fingerprint,
  ) {
    final byteLength = attachment.bytes.isNotEmpty
        ? attachment.bytes.length
        : (attachment.textContent?.length ?? 0);

    if (attachment.isImage || attachment.textContent == null) {
      return SpecBriefDocumentStructure(
        contentFingerprint: fingerprint,
        byteLength: byteLength,
      );
    }

    final text = attachment.textContent!;
    final lines = text.split(RegExp(r'\r?\n'));
    final ext = _extensionOf(attachment.name);

    final sections = <SpecBriefSectionRef>[];
    final rootKeys = <String>[];
    final symbols = <String>[];
    var title = '';

    if (ext == '.json' || ext == '.jsonc' || attachment.mimeType == 'application/json') {
      title = _extractJsonStructure(text, rootKeys);
    } else if (ext == '.yaml' || ext == '.yml') {
      title = _extractYamlStructure(lines, rootKeys);
    } else if (ext == '.toml') {
      title = _extractTomlStructure(lines, sections, rootKeys);
    } else if (ext == '.html' || ext == '.htm') {
      title = _extractHtmlStructure(text, lines, sections);
    } else if (_codeExtensions.contains(ext)) {
      _extractCodeSymbols(lines, symbols);
    } else {
      // Markdown, Office converti (.docx/.xlsx), texte libre, CSV, etc.
      title = _extractMarkdownSections(lines, sections);
    }

    if (title.isEmpty) {
      title = _firstMeaningfulLine(lines);
    }

    final detectedCodes = _extractDomainCodes(text);

    return SpecBriefDocumentStructure(
      contentFingerprint: fingerprint,
      byteLength: byteLength,
      lineCount: lines.length,
      title: _truncate(title, maxTitleChars),
      sections: sections,
      rootKeys: rootKeys,
      symbols: symbols,
      detectedCodes: detectedCodes,
    );
  }

  static String _extractMarkdownSections(
    List<String> lines,
    List<SpecBriefSectionRef> sections,
  ) {
    final h12 = <SpecBriefSectionRef>[];
    final h3 = <SpecBriefSectionRef>[];
    var title = '';
    var inCodeFence = false;

    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.startsWith('```')) {
        inCodeFence = !inCodeFence;
        continue;
      }
      if (inCodeFence) continue;
      final match = _mdHeadingRegex.firstMatch(trimmed);
      if (match == null) continue;
      final level = match.group(1)!.length;
      final heading = _cleanWhitespace(match.group(2)!);
      if (heading.isEmpty) continue;
      if (title.isEmpty && level == 1) {
        title = heading;
      }
      final ref = SpecBriefSectionRef(
        heading: _truncate(heading, 90),
        line: i + 1,
        level: level,
      );
      if (level <= 2) {
        h12.add(ref);
      } else {
        h3.add(ref);
      }
    }

    if (h12.length >= maxSections) {
      sections.addAll(h12.take(maxSections));
    } else {
      final combined = <SpecBriefSectionRef>[
        ...h12,
        ...h3.take(maxSections - h12.length),
      ]..sort((a, b) => a.line.compareTo(b.line));
      sections.addAll(combined);
    }
    if (title.isEmpty && sections.isNotEmpty) {
      title = sections.first.heading;
    }
    return title;
  }

  static String _extractJsonStructure(String text, List<String> rootKeys) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        for (final key in decoded.keys) {
          if (rootKeys.length >= maxRootKeys) break;
          if (key is String && key.trim().isNotEmpty) {
            rootKeys.add(key.trim());
          }
        }
        for (final candidate in const ['title', 'name', 'projectName', 'id']) {
          final val = decoded[candidate];
          if (val is String && val.trim().isNotEmpty) {
            return val.trim();
          }
        }
      } else if (decoded is List) {
        rootKeys.add('[${decoded.length} items]');
      }
    } catch (_) {
      // JSONC ou JSON partiel : repli silencieux sur la première ligne utile.
    }
    return '';
  }

  static String _extractYamlStructure(
    List<String> lines,
    List<String> rootKeys,
  ) {
    var title = '';
    var name = '';
    var id = '';
    for (final line in lines) {
      if (line.isEmpty || line.startsWith(' ') || line.startsWith('\t')) {
        continue;
      }
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#') || trimmed == '---') {
        continue;
      }
      final match = _yamlKeyRegex.firstMatch(line);
      if (match == null) continue;
      final key = match.group(1)!;
      if (rootKeys.length < maxRootKeys && !rootKeys.contains(key)) {
        rootKeys.add(key);
      }
      if (key == 'title' || key == 'name' || key == 'id') {
        final rest = line.substring(match.end).trim();
        final unquoted = _unquoteScalar(rest);
        if (unquoted.isEmpty) continue;
        if (key == 'title' && title.isEmpty) {
          title = unquoted;
        } else if (key == 'name' && name.isEmpty) {
          name = unquoted;
        } else if (key == 'id' && id.isEmpty) {
          id = unquoted;
        }
      }
    }
    if (title.isNotEmpty) return title;
    if (name.isNotEmpty) return name;
    return id;
  }

  static String _extractTomlStructure(
    List<String> lines,
    List<SpecBriefSectionRef> sections,
    List<String> rootKeys,
  ) {
    var title = '';
    var name = '';
    var id = '';
    var inTable = false;
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final tableMatch = _tomlTableRegex.firstMatch(trimmed);
      if (tableMatch != null) {
        inTable = true;
        if (sections.length < maxSections) {
          sections.add(
            SpecBriefSectionRef(
              heading: _truncate(tableMatch.group(1)!.trim(), 90),
              line: i + 1,
              level: trimmed.startsWith('[[') ? 2 : 1,
            ),
          );
        }
        continue;
      }
      final keyMatch = _tomlKeyRegex.firstMatch(trimmed);
      if (keyMatch != null) {
        final key = keyMatch.group(1)!;
        if (!inTable &&
            rootKeys.length < maxRootKeys &&
            !rootKeys.contains(key)) {
          rootKeys.add(key);
        }
        if (key == 'title' || key == 'name' || key == 'id') {
          final rest = trimmed.substring(keyMatch.end).trim();
          final unquoted = _unquoteScalar(rest);
          if (unquoted.isEmpty) continue;
          if (key == 'title' && title.isEmpty) {
            title = unquoted;
          } else if (key == 'name' && name.isEmpty) {
            name = unquoted;
          } else if (key == 'id' && id.isEmpty) {
            id = unquoted;
          }
        }
      }
    }
    if (title.isNotEmpty) return title;
    if (name.isNotEmpty) return name;
    return id;
  }

  static String _extractHtmlStructure(
    String text,
    List<String> lines,
    List<SpecBriefSectionRef> sections,
  ) {
    var title = '';
    final titleMatch = _htmlTitleRegex.firstMatch(text);
    if (titleMatch != null) {
      title = _cleanWhitespace(
        titleMatch.group(1)!.replaceAll(_htmlTagStripRegex, ' '),
      );
    }
    for (var i = 0; i < lines.length; i++) {
      if (sections.length >= maxSections) break;
      final match = _htmlHeadingRegex.firstMatch(lines[i]);
      if (match == null) continue;
      final level = int.tryParse(match.group(1)!) ?? 1;
      final heading = _cleanWhitespace(
        match.group(2)!.replaceAll(_htmlTagStripRegex, ' '),
      );
      if (heading.isEmpty) continue;
      if (title.isEmpty && level == 1) title = heading;
      sections.add(
        SpecBriefSectionRef(
          heading: _truncate(heading, 90),
          line: i + 1,
          level: level,
        ),
      );
    }
    return title;
  }

  static void _extractCodeSymbols(List<String> lines, List<String> symbols) {
    for (var i = 0; i < lines.length; i++) {
      if (symbols.length >= maxSymbols) break;
      final match = _codeSymbolRegex.firstMatch(lines[i]);
      if (match == null) continue;
      final kind = match.group(1)!;
      final name = match.group(2)!;
      symbols.add('$kind $name (L${i + 1})');
    }
  }

  static List<String> _extractDomainCodes(String text) {
    final seen = <String>{};
    final codes = <String>[];
    for (final match in _domainCodeRegex.allMatches(text)) {
      final code = match.group(0)!;
      if (seen.add(code)) {
        codes.add(code);
        if (codes.length >= maxDetectedCodes) break;
      }
    }
    return codes;
  }

  static String _firstMeaningfulLine(List<String> lines) {
    for (final raw in lines) {
      final cleaned = _cleanWhitespace(raw);
      if (cleaned.isEmpty) continue;
      if (cleaned == '---' ||
          cleaned == '{' ||
          cleaned == '[' ||
          cleaned.startsWith('<!DOCTYPE')) {
        continue;
      }
      return cleaned;
    }
    return '';
  }

  static String _extensionOf(String name) {
    final normalized = name.replaceAll('\\', '/');
    final base = normalized.split('/').last;
    final dot = base.lastIndexOf('.');
    return dot < 0 ? '' : base.substring(dot).toLowerCase();
  }

  static String _unquoteScalar(String value) {
    var trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    // Retire un commentaire de fin de ligne hors guillemets.
    if (!trimmed.startsWith('"') && !trimmed.startsWith("'")) {
      final hashIdx = trimmed.indexOf(' #');
      if (hashIdx > 0) trimmed = trimmed.substring(0, hashIdx).trim();
    }
    if ((trimmed.startsWith('"') && trimmed.endsWith('"') && trimmed.length >= 2) ||
        (trimmed.startsWith("'") && trimmed.endsWith("'") && trimmed.length >= 2)) {
      return trimmed.substring(1, trimmed.length - 1).trim();
    }
    return trimmed;
  }

  static String _cleanWhitespace(String input) =>
      input.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _truncate(String input, int maxChars) {
    final trimmed = input.trim();
    if (trimmed.length <= maxChars) return trimmed;
    return '${trimmed.substring(0, maxChars - 1)}…';
  }

  static String _hashBytes(List<int> prefix, Uint8List bytes) {
    var h0 = 0x811c9dc5;
    var h1 = 0x9e3779b9;
    var h2 = 0x85ebca6b;
    var h3 = 0xc2b2ae35;
    void mix(int b, int idx) {
      h0 = ((h0 ^ b) * 0x01000193) & 0xffffffff;
      h1 = ((h1 + b + ((h0 >> 16) & 0xffff)) * 0x85ebca6b) & 0xffffffff;
      h2 = ((h2 ^ ((b << (idx % 8)) ^ idx)) * 0xc2b2ae35) & 0xffffffff;
      h3 = ((h3 + (h1 ^ h2 ^ b)) * 0x27d4eb2f) & 0xffffffff;
    }

    for (var i = 0; i < prefix.length; i++) {
      mix(prefix[i], i);
    }
    mix(0xFF, prefix.length);
    for (var i = 0; i < bytes.length; i++) {
      mix(bytes[i], i);
    }
    String hex32(int v) => v.toRadixString(16).padLeft(8, '0');
    return '${bytes.length}_${hex32(h0)}${hex32(h1)}${hex32(h2)}${hex32(h3)}';
  }
}
