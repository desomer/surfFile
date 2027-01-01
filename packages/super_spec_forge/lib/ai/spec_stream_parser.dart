/// Parseur incrémental des réponses JSON SSE pour les agents `super_spec_forge` ([SpecStreamParser], [SpecAgentResponse]).
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/spec_stage_chat.dart';

/// Instantané temps réel produit pendant la réception d'un flux JSON Gemini.
@immutable
class SpecStreamSnapshot {
  /// Construit un instantané de progression.
  const SpecStreamSnapshot({
    this.message,
    this.isMessageComplete = false,
    this.hasAskUser = false,
    this.hasSpecPatch = false,
    this.hasUxPatch = false,
    this.hasQaPatch = false,
    this.hasCostPatch = false,
    this.hasMarkdownDocument = false,
    this.receivedChars = 0,
  });

  /// Instantané vide initial.
  static const SpecStreamSnapshot empty = SpecStreamSnapshot();

  /// Texte streaming du champ `"message"`, ou `null` tant qu'il n'est pas entamé.
  final String? message;

  /// Vrai lorsque le guillemet fermant de `"message"` a été atteint.
  final bool isMessageComplete;

  /// Vrai si une clé `"askUser": {` a été détectée dans le flux.
  final bool hasAskUser;

  /// Vrai si une clé `"specPatch": {` a été détectée dans le flux.
  final bool hasSpecPatch;

  /// Vrai si une clé `"uxPatch": {` a été détectée dans le flux.
  final bool hasUxPatch;

  /// Vrai si une clé `"qaPatch": {` a été détectée dans le flux.
  final bool hasQaPatch;

  /// Vrai si une clé `"costPatch": {` a été détectée dans le flux.
  final bool hasCostPatch;

  /// Vrai si une clé `"markdownDocument": {` a été détectée dans le flux.
  final bool hasMarkdownDocument;

  /// Nombre total de caractères reçus.
  final int receivedChars;
}

/// Réponse structurée complète décodée à la fin d'un tour d'agent IA.
@immutable
class SpecAgentResponse {
  /// Construit une réponse d'agent décodée.
  const SpecAgentResponse({
    required this.message,
    this.askUser,
    this.specPatch,
    this.uxPatch,
    this.qaPatch,
    this.costPatch,
    this.markdownDocument,
    this.toolCalls = const <VibeToolCall>[],
    this.stageSummary = '',
    this.stageReadyToAdvance = false,
    this.rawJson = '',
  });

  /// Texte principal destiné à l'utilisateur.
  final String message;

  /// Questionnaire interactif éventuel.
  final VibeAskUserRequest? askUser;

  /// Patch structuré à appliquer sur le [SpecForgeProject].
  final Map<String, Object?>? specPatch;

  /// Patch structuré à appliquer sur le volet UX du [SpecForgeProject].
  final Map<String, Object?>? uxPatch;

  /// Patch structuré à appliquer sur le volet QA du [SpecForgeProject].
  final Map<String, Object?>? qaPatch;

  /// Patch structuré à appliquer sur le volet Coûts / FinOps du [SpecForgeProject].
  final Map<String, Object?>? costPatch;

  /// Document Markdown optionnel (pouvant contenir du Mermaid) remonté par l'agent.
  final SpecMarkdownDocument? markdownDocument;

  /// Appels d'outils éventuels émis via le repli JSON `"toolCalls"`.
  final List<VibeToolCall> toolCalls;

  /// Synthèse optionnelle de l'étape.
  final String stageSummary;

  /// Indique si l'agent estime que l'étape est prête à être validée.
  final bool stageReadyToAdvance;

  /// JSON brut décodé pour diagnostic.
  final String rawJson;

  /// Clés reconnues à la racine d'une réponse [SpecAgentResponse].
  static const Set<String> _knownResponseKeys = <String>{
    'message',
    'askUser',
    'specPatch',
    'uxPatch',
    'qaPatch',
    'costPatch',
    'markdownDocument',
    'markdown_document',
    'markdown',
    'toolCalls',
    'stageSummary',
    'stageReadyToAdvance',
  };

  /// Parse une réponse brute (éventuellement entourée de fences ```json,
  /// de texte explicatif, ou contenant des caractères de contrôle bruts,
  /// séquences d'échappement invalides ou virgules finales).
  static SpecAgentResponse parse(String rawText) {
    final decoded = _decodeResponseObject(rawText);
    final map = decoded.map;
    final cleaned = decoded.rawJson;

    final rawMessage = map['message'];
    final message = rawMessage is String && rawMessage.trim().isNotEmpty
        ? rawMessage.trim()
        : 'Réponse reçue.';

    final rawAskUser = map['askUser'];
    final askUser = rawAskUser == null
        ? null
        : VibeAskUserRequest.tryFromJson(rawAskUser);

    final rawPatch = map['specPatch'];
    final Map<String, Object?>? specPatch = rawPatch is Map
        ? <String, Object?>{
            for (final entry in rawPatch.entries)
              if (entry.key is String) entry.key as String: entry.value,
          }
        : null;

    final rawUxPatch = map['uxPatch'];
    final Map<String, Object?>? uxPatch = rawUxPatch is Map
        ? <String, Object?>{
            for (final entry in rawUxPatch.entries)
              if (entry.key is String) entry.key as String: entry.value,
          }
        : null;

    final rawQaPatch = map['qaPatch'];
    final Map<String, Object?>? qaPatch = rawQaPatch is Map
        ? <String, Object?>{
            for (final entry in rawQaPatch.entries)
              if (entry.key is String) entry.key as String: entry.value,
          }
        : null;

    final rawCostPatch = map['costPatch'];
    final Map<String, Object?>? costPatch = rawCostPatch is Map
        ? <String, Object?>{
            for (final entry in rawCostPatch.entries)
              if (entry.key is String) entry.key as String: entry.value,
          }
        : null;

    final toolCalls = VibeToolCall.tryListFromJson(map['toolCalls']);

    final rawSummary = map['stageSummary'];
    final stageSummary = rawSummary is String ? rawSummary.trim() : '';

    var markdownDocument = SpecMarkdownDocument.tryFromJson(
      map['markdownDocument'] ?? map['markdown_document'],
    );
    if (markdownDocument == null && map['markdown'] is String) {
      markdownDocument = SpecMarkdownDocument.tryFromJson(<String, Object?>{
        'title': map['markdownTitle'] ?? map['title'],
        'markdown': map['markdown'],
      });
    }

    return SpecAgentResponse(
      message: message,
      askUser: askUser,
      specPatch: specPatch,
      uxPatch: uxPatch,
      qaPatch: qaPatch,
      costPatch: costPatch,
      markdownDocument: markdownDocument,
      toolCalls: toolCalls,
      stageSummary: stageSummary,
      stageReadyToAdvance: map['stageReadyToAdvance'] == true,
      rawJson: cleaned,
    );
  }

  /// Assainit un texte JSON potentiellement bruité émis par un LLM :
  /// - échappe les caractères de contrôle bruts (`0x00..0x1F`) dans les chaînes ;
  /// - corrige les échappements invalides (`\'`, chemins Windows, `\u` incomplet) ;
  /// - supprime BOM, caractères invisibles, commentaires `//` / `/* */` et
  ///   virgules finales hors chaînes ;
  /// - normalise les espaces insécables hors chaînes.
  static String sanitizeJson(String input) {
    final buf = StringBuffer();
    final len = input.length;
    var inString = false;
    var i = 0;

    while (i < len) {
      final unit = input.codeUnitAt(i);
      if (inString) {
        if (unit == 0x5C) {
          if (i + 1 >= len) {
            buf.write(r'\\');
            i++;
            break;
          }
          final next = input.codeUnitAt(i + 1);
          if (next == 0x22 ||
              next == 0x5C ||
              next == 0x2F ||
              next == 0x62 ||
              next == 0x66 ||
              next == 0x6E ||
              next == 0x72 ||
              next == 0x74) {
            buf.writeCharCode(0x5C);
            buf.writeCharCode(next);
            i += 2;
          } else if (next == 0x75) {
            if (i + 5 < len &&
                _isHexDigit(input.codeUnitAt(i + 2)) &&
                _isHexDigit(input.codeUnitAt(i + 3)) &&
                _isHexDigit(input.codeUnitAt(i + 4)) &&
                _isHexDigit(input.codeUnitAt(i + 5))) {
              buf.write(input.substring(i, i + 6));
              i += 6;
            } else {
              buf.write(r'\\u');
              i += 2;
            }
          } else if (next == 0x27) {
            buf.writeCharCode(0x27);
            i += 2;
          } else if (next < 0x20) {
            buf.write(r'\\');
            _writeEscapedControlChar(buf, next);
            i += 2;
          } else {
            buf.write(r'\\');
            buf.writeCharCode(next);
            i += 2;
          }
        } else if (unit == 0x22) {
          inString = false;
          buf.writeCharCode(0x22);
          i++;
        } else if (unit < 0x20) {
          _writeEscapedControlChar(buf, unit);
          i++;
        } else {
          buf.writeCharCode(unit);
          i++;
        }
        continue;
      }

      if (unit == 0x22) {
        inString = true;
        buf.writeCharCode(0x22);
        i++;
      } else if (unit == 0x2F && i + 1 < len) {
        final next = input.codeUnitAt(i + 1);
        final precededByColon = i > 0 && input.codeUnitAt(i - 1) == 0x3A;
        if (next == 0x2F && !precededByColon) {
          i += 2;
          while (i < len &&
              input.codeUnitAt(i) != 0x0A &&
              input.codeUnitAt(i) != 0x0D) {
            i++;
          }
        } else if (next == 0x2A) {
          i += 2;
          while (i + 1 < len &&
              !(input.codeUnitAt(i) == 0x2A &&
                  input.codeUnitAt(i + 1) == 0x2F)) {
            i++;
          }
          i = (i + 1 < len) ? i + 2 : len;
        } else {
          buf.writeCharCode(unit);
          i++;
        }
      } else if (unit == 0xFEFF ||
          unit == 0x200B ||
          unit == 0x200C ||
          unit == 0x200D) {
        i++;
      } else if (unit == 0x00A0 || unit == 0x202F) {
        buf.writeCharCode(0x20);
        i++;
      } else if (unit < 0x20 &&
          unit != 0x09 &&
          unit != 0x0A &&
          unit != 0x0D) {
        i++;
      } else {
        buf.writeCharCode(unit);
        i++;
      }
    }

    return _stripTrailingCommas(buf.toString());
  }

  /// Formate un diagnostic lisible pour un [FormatException] JSON incluant
  /// l'offset exact, la ligne/colonne, le caractère fautif (et son code),
  /// la clé JSON englobante probable et un extrait ±[contextRadius] caractères.
  static String formatDiagnostic(
    FormatException error, {
    String? fallbackSource,
    int contextRadius = 40,
  }) {
    if (error.message.contains('à offset ')) {
      return error.message;
    }
    final sourceText = error.source is String && (error.source as String).isNotEmpty
        ? error.source as String
        : (fallbackSource != null && fallbackSource.isNotEmpty
              ? fallbackSource
              : null);
    final offset = error.offset;
    if (sourceText == null || offset == null) {
      return error.message;
    }

    final safeOffset = offset.clamp(0, sourceText.length);
    var line = 1;
    var col = 1;
    for (var i = 0; i < safeOffset; i++) {
      if (sourceText.codeUnitAt(i) == 0x0A) {
        line++;
        col = 1;
      } else {
        col++;
      }
    }

    final charLabel = safeOffset < sourceText.length
        ? _describeCodeUnit(sourceText.codeUnitAt(safeOffset))
        : 'EOF';
    final start = math.max(0, safeOffset - contextRadius);
    final end = math.min(sourceText.length, safeOffset + contextRadius);
    final before = _escapeSnippetForLog(sourceText.substring(start, safeOffset));
    final after = _escapeSnippetForLog(sourceText.substring(safeOffset, end));
    final prefixEllipsis = start > 0 ? '…' : '';
    final suffixEllipsis = end < sourceText.length ? '…' : '';
    final snippet = '$prefixEllipsis$before▶$after$suffixEllipsis';
    final probableKey = _findNearestJsonKey(sourceText, safeOffset);
    final keyPart = probableKey != null ? ', clé probable : "$probableKey"' : '';

    return '${error.message} à offset $safeOffset '
        '(ligne $line, col $col, caractère $charLabel$keyPart) '
        '— extrait : "$snippet"';
  }

  static ({Map<String, Object?> map, String rawJson}) _decodeResponseObject(
    String rawText,
  ) {
    final cleaned = _stripCodeFences(rawText).trim();

    // 1. Chemin rapide strict sans coût supplémentaire sur JSON propre.
    Object? fastDecoded;
    FormatException? initialError;
    var fastSucceeded = false;
    try {
      fastDecoded = jsonDecode(cleaned);
      fastSucceeded = true;
    } on FormatException catch (error) {
      initialError = error;
    }
    if (fastSucceeded) {
      if (fastDecoded is! Map) {
        throw const FormatException(
          'La réponse de l’agent IA doit être un objet JSON.',
        );
      }
      return (map: _toStringKeyMap(fastDecoded), rawJson: cleaned);
    }

    // 2. Assainissement direct (caractères de contrôle, échappements, virgules, guillemets).
    final sanitizedDirect = sanitizeJson(cleaned).trim();
    FormatException? sanitizedError;
    if (sanitizedDirect.isNotEmpty) {
      try {
        final decoded = jsonDecode(sanitizedDirect);
        if (decoded is Map) {
          return (map: _toStringKeyMap(decoded), rawJson: sanitizedDirect);
        }
      } on FormatException catch (error) {
        sanitizedError = error;
      }
    }

    FormatException? quotesFixedError;
    final quotesFixedDirect = sanitizedDirect.isEmpty
        ? ''
        : _escapeUnescapedQuotesInStrings(sanitizedDirect);
    if (quotesFixedDirect.isNotEmpty && quotesFixedDirect != sanitizedDirect) {
      try {
        final decoded = jsonDecode(quotesFixedDirect);
        if (decoded is Map) {
          return (map: _toStringKeyMap(decoded), rawJson: quotesFixedDirect);
        }
      } on FormatException catch (error) {
        quotesFixedError = error;
      }
    }

    // 3. Extraction d'objets JSON équilibrés enfouis dans du texte / Markdown.
    final extracted = _extractBalancedJsonCandidates(rawText);
    for (var i = extracted.length - 1; i >= 0; i--) {
      if (_hasKnownResponseKey(extracted[i].map)) {
        return extracted[i];
      }
    }

    // 4. Fermeture prudente de délimiteurs finaux manquants (1 à 4 '}' ou ']')
    //    et récupération sur guillemet isolé non échappé au sein d'un flux bruité.
    if (sanitizedDirect.isNotEmpty) {
      final closedDirect = _tryCloseAndDecodeKnownMap(sanitizedDirect);
      if (closedDirect != null) return closedDirect;
    }

    if (quotesFixedDirect.isNotEmpty && quotesFixedDirect != sanitizedDirect) {
      final closedQuoted = _tryCloseAndDecodeKnownMap(quotesFixedDirect);
      if (closedQuoted != null) return closedQuoted;
    }

    final recoveredFromRaw = _tryRecoverFromJsonObjectStarts(rawText);
    if (recoveredFromRaw != null) return recoveredFromRaw;

    final bestError = _selectBestFormatException(
      cleaned: cleaned,
      initialError: initialError!,
      sanitizedError: sanitizedError,
      quotesFixedError: quotesFixedError,
    );
    final diagnostic = formatDiagnostic(bestError, fallbackSource: cleaned);
    debugPrint('[SpecStreamParser] Échec parsing JSON : $diagnostic');
    throw FormatException(
      diagnostic,
      bestError.source ?? cleaned,
      bestError.offset,
    );
  }

  static FormatException _selectBestFormatException({
    required String cleaned,
    required FormatException initialError,
    FormatException? sanitizedError,
    FormatException? quotesFixedError,
  }) {
    if (!cleaned.startsWith('{')) return initialError;
    var best = sanitizedError ?? initialError;
    if (quotesFixedError != null &&
        (quotesFixedError.offset ?? -1) > (best.offset ?? -1)) {
      best = quotesFixedError;
    }
    return best;
  }

  static ({Map<String, Object?> map, String rawJson})? _tryDecodeTolerantMap(
    String candidate,
  ) {
    final sanitized = sanitizeJson(candidate).trim();
    if (sanitized.isEmpty) return null;
    final decoded = _tryDecodeMap(sanitized);
    if (decoded != null) {
      return (map: decoded, rawJson: sanitized);
    }
    final quotesFixed = _escapeUnescapedQuotesInStrings(sanitized);
    if (quotesFixed != sanitized) {
      final decodedQuoted = _tryDecodeMap(quotesFixed);
      if (decodedQuoted != null) {
        return (map: decodedQuoted, rawJson: quotesFixed);
      }
    }
    return null;
  }

  static ({Map<String, Object?> map, String rawJson})?
  _tryCloseAndDecodeKnownMap(String sanitized) {
    final trimmed = _stripTrailingMarkdownFence(sanitized).trim();
    final repaired = _tryCloseTrailingJsonDelimiters(trimmed);
    if (repaired == null) return null;
    final decoded = _tryDecodeMap(repaired);
    if (decoded != null && _hasKnownResponseKey(decoded)) {
      return (map: decoded, rawJson: repaired);
    }
    return null;
  }

  static List<({Map<String, Object?> map, String rawJson})>
  _extractBalancedJsonCandidates(String text) {
    final results = <({Map<String, Object?> map, String rawJson})>[];
    final len = text.length;
    var i = 0;
    while (i < len) {
      if (text.codeUnitAt(i) != 0x7B) {
        i++;
        continue;
      }
      final end = _findMatchingBraceEnd(text, i);
      if (end != null) {
        final slice = text.substring(i, end + 1);
        final rawDecoded = _tryDecodeMap(slice);
        if (rawDecoded != null) {
          results.add((map: rawDecoded, rawJson: slice));
          i = end + 1;
          continue;
        }
        final tolerant = _tryDecodeTolerantMap(slice);
        if (tolerant != null) {
          results.add(tolerant);
          i = end + 1;
          continue;
        }
      }
      i++;
    }
    return results;
  }

  static ({Map<String, Object?> map, String rawJson})?
  _tryRecoverFromJsonObjectStarts(String rawText) {
    final len = rawText.length;
    var attempts = 0;
    for (var i = 0; i < len && attempts < 16; i++) {
      if (rawText.codeUnitAt(i) != 0x7B) continue;
      // Ne retient que les '{' suivis d'un guillemet ouvrant (clé JSON).
      var j = i + 1;
      while (j < len && _isJsonWhitespaceOrNoise(rawText.codeUnitAt(j))) {
        j++;
      }
      if (j >= len || rawText.codeUnitAt(j) != 0x22) continue;
      attempts++;

      final tail = rawText.substring(i);
      final sanitized = sanitizeJson(tail);
      final quotesFixed = _escapeUnescapedQuotesInStrings(sanitized);

      final balancedEnd = _findMatchingBraceEnd(quotesFixed, 0);
      if (balancedEnd != null) {
        final slice = quotesFixed.substring(0, balancedEnd + 1);
        final decoded = _tryDecodeMap(slice);
        if (decoded != null && _hasKnownResponseKey(decoded)) {
          return (map: decoded, rawJson: slice);
        }
      }

      final closed = _tryCloseAndDecodeKnownMap(sanitized);
      if (closed != null) return closed;
      if (quotesFixed != sanitized) {
        final closedQuoted = _tryCloseAndDecodeKnownMap(quotesFixed);
        if (closedQuoted != null) return closedQuoted;
      }
    }
    return null;
  }

  static int? _findMatchingBraceEnd(String text, int start) {
    final len = text.length;
    var depth = 0;
    var inString = false;
    var i = start;

    while (i < len) {
      final unit = text.codeUnitAt(i);
      if (inString) {
        if (unit == 0x5C) {
          i += (i + 1 < len) ? 2 : 1;
          continue;
        }
        if (unit == 0x22) {
          inString = false;
        }
        i++;
        continue;
      }
      if (unit == 0x22) {
        inString = true;
        i++;
      } else if (unit == 0x2F && i + 1 < len) {
        final next = text.codeUnitAt(i + 1);
        if (next == 0x2F) {
          i += 2;
          while (i < len &&
              text.codeUnitAt(i) != 0x0A &&
              text.codeUnitAt(i) != 0x0D) {
            i++;
          }
        } else if (next == 0x2A) {
          i += 2;
          while (i + 1 < len &&
              !(text.codeUnitAt(i) == 0x2A &&
                  text.codeUnitAt(i + 1) == 0x2F)) {
            i++;
          }
          i = (i + 1 < len) ? i + 2 : len;
        } else {
          i++;
        }
      } else if (unit == 0x7B) {
        depth++;
        i++;
      } else if (unit == 0x7D) {
        depth--;
        if (depth == 0) return i;
        if (depth < 0) return null;
        i++;
      } else {
        i++;
      }
    }
    return null;
  }

  static Map<String, Object?>? _tryDecodeMap(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is Map) return _toStringKeyMap(decoded);
    } on FormatException {
      return null;
    }
    return null;
  }

  static Map<String, Object?> _toStringKeyMap(Map<dynamic, dynamic> decoded) =>
      <String, Object?>{
        for (final entry in decoded.entries)
          if (entry.key is String) entry.key as String: entry.value,
      };

  static bool _hasKnownResponseKey(Map<String, Object?> map) {
    for (final key in map.keys) {
      if (_knownResponseKeys.contains(key)) return true;
    }
    return false;
  }

  static String _stripCodeFences(String text) {
    var trimmed = text.trim();
    while (trimmed.startsWith('\uFEFF')) {
      trimmed = trimmed.substring(1).trim();
    }
    if (!trimmed.startsWith('```')) return trimmed;
    final firstNewline = trimmed.indexOf('\n');
    if (firstNewline < 0) return trimmed;
    final withoutOpen = trimmed.substring(firstNewline + 1).trimRight();
    if (withoutOpen.endsWith('```')) {
      return withoutOpen.substring(0, withoutOpen.length - 3).trim();
    }
    return withoutOpen;
  }

  static String _stripTrailingMarkdownFence(String text) {
    final trimmed = text.trimRight();
    if (trimmed.endsWith('```')) {
      return trimmed.substring(0, trimmed.length - 3).trimRight();
    }
    return trimmed;
  }

  static String _stripTrailingCommas(String input) {
    final buf = StringBuffer();
    final len = input.length;
    var inString = false;
    var escaped = false;

    for (var i = 0; i < len; i++) {
      final unit = input.codeUnitAt(i);
      if (inString) {
        buf.writeCharCode(unit);
        if (escaped) {
          escaped = false;
        } else if (unit == 0x5C) {
          escaped = true;
        } else if (unit == 0x22) {
          inString = false;
        }
        continue;
      }
      if (unit == 0x22) {
        inString = true;
        buf.writeCharCode(unit);
        continue;
      }
      if (unit == 0x2C) {
        var j = i + 1;
        while (j < len && _isAsciiWhitespace(input.codeUnitAt(j))) {
          j++;
        }
        if (j < len &&
            (input.codeUnitAt(j) == 0x7D || input.codeUnitAt(j) == 0x5D)) {
          continue;
        }
      }
      buf.writeCharCode(unit);
    }
    return buf.toString();
  }

  /// Échappe en dernier recours les guillemets doubles manifestement non échappés
  /// à l'intérieur des chaînes JSON (dont la suite syntaxique ne peut clore une
  /// clé ou une valeur JSON valide).
  static String _escapeUnescapedQuotesInStrings(String input) {
    final buf = StringBuffer();
    final len = input.length;
    final containerStack = <int>[];
    var inString = false;
    var expectingKey = false;
    var currentStringIsKey = false;
    var i = 0;

    while (i < len) {
      final unit = input.codeUnitAt(i);
      if (inString) {
        if (unit == 0x5C) {
          buf.writeCharCode(0x5C);
          if (i + 1 < len) {
            buf.writeCharCode(input.codeUnitAt(i + 1));
            i += 2;
          } else {
            i++;
          }
          continue;
        }
        if (unit == 0x22) {
          if (_isValidClosingQuote(
            input,
            i,
            isKey: currentStringIsKey,
            containerStack: containerStack,
          )) {
            inString = false;
            buf.writeCharCode(0x22);
          } else {
            buf.write(r'\"');
          }
          i++;
          continue;
        }
        buf.writeCharCode(unit);
        i++;
        continue;
      }

      buf.writeCharCode(unit);
      if (unit == 0x22) {
        inString = true;
        currentStringIsKey = expectingKey;
      } else if (unit == 0x7B) {
        containerStack.add(0x7B);
        expectingKey = true;
      } else if (unit == 0x5B) {
        containerStack.add(0x5B);
        expectingKey = false;
      } else if (unit == 0x3A) {
        expectingKey = false;
      } else if (unit == 0x2C) {
        expectingKey = containerStack.isNotEmpty && containerStack.last == 0x7B;
      } else if (unit == 0x7D || unit == 0x5D) {
        if (containerStack.isNotEmpty) containerStack.removeLast();
        expectingKey = false;
      }
      i++;
    }
    return buf.toString();
  }

  static bool _isValidClosingQuote(
    String input,
    int quoteIndex, {
    required bool isKey,
    required List<int> containerStack,
  }) {
    final len = input.length;
    var j = quoteIndex + 1;
    while (j < len && _isAsciiWhitespace(input.codeUnitAt(j))) {
      j++;
    }
    if (isKey) {
      return j < len && input.codeUnitAt(j) == 0x3A;
    }
    if (j >= len) return true;
    final next = input.codeUnitAt(j);
    if (containerStack.isNotEmpty && containerStack.last == 0x7B) {
      if (next == 0x7D) {
        return _isValidAfterContainerClose(input, j + 1);
      }
      if (next == 0x2C) {
        var k = j + 1;
        while (k < len && _isAsciiWhitespace(input.codeUnitAt(k))) {
          k++;
        }
        if (k >= len) return false;
        if (input.codeUnitAt(k) == 0x7D) return true;
        return input.codeUnitAt(k) == 0x22 && _looksLikeObjectKey(input, k);
      }
      return false;
    }
    if (containerStack.isNotEmpty && containerStack.last == 0x5B) {
      if (next == 0x5D) {
        return _isValidAfterContainerClose(input, j + 1);
      }
      if (next == 0x2C) {
        var k = j + 1;
        while (k < len && _isAsciiWhitespace(input.codeUnitAt(k))) {
          k++;
        }
        if (k >= len) return false;
        final afterComma = input.codeUnitAt(k);
        return afterComma == 0x22 ||
            afterComma == 0x7B ||
            afterComma == 0x5B ||
            afterComma == 0x2D ||
            afterComma == 0x5D ||
            (afterComma >= 0x30 && afterComma <= 0x39) ||
            afterComma == 0x74 ||
            afterComma == 0x66 ||
            afterComma == 0x6E;
      }
      return false;
    }
    return next == 0x2C || next == 0x7D || next == 0x5D;
  }

  /// Vérifie que la suite immédiate d'un `}` ou `]` fermant est compatible
  /// avec la grammaire JSON (EOF, `,`, `}`, `]`), évitant de confondre
  /// `C{"Décision"} --> D` ou `A["Service"] --> B` (Mermaid) avec une fin
  /// d'objet ou de tableau JSON.
  static bool _isValidAfterContainerClose(String input, int start) {
    final len = input.length;
    var i = start;
    while (i < len && _isAsciiWhitespace(input.codeUnitAt(i))) {
      i++;
    }
    if (i >= len) return true;
    final next = input.codeUnitAt(i);
    return next == 0x2C || next == 0x7D || next == 0x5D;
  }

  /// Vérifie que le guillemet en [quoteStart] ouvre bien une clé JSON
  /// (`"clé" : ...`), et non une citation suivie de texte dans une phrase.
  static bool _looksLikeObjectKey(String input, int quoteStart) {
    final len = input.length;
    final limit = math.min(len, quoteStart + 128);
    var i = quoteStart + 1;
    while (i < limit) {
      final unit = input.codeUnitAt(i);
      if (unit == 0x5C) {
        i += 2;
        continue;
      }
      if (unit == 0x22) {
        var j = i + 1;
        while (j < len && _isAsciiWhitespace(input.codeUnitAt(j))) {
          j++;
        }
        return j < len && input.codeUnitAt(j) == 0x3A;
      }
      if (unit == 0x0A || unit == 0x0D) return false;
      i++;
    }
    return false;
  }

  static String _describeCodeUnit(int unit) {
    switch (unit) {
      case 0x08:
        return r"'\b' (0x08)";
      case 0x09:
        return r"'\t' (0x09)";
      case 0x0A:
        return r"'\n' (0x0A)";
      case 0x0C:
        return r"'\f' (0x0C)";
      case 0x0D:
        return r"'\r' (0x0D)";
      default:
        final hex = unit.toRadixString(16).toUpperCase().padLeft(4, '0');
        if (unit < 0x20 || unit == 0x7F) {
          return "'\\u$hex' (0x${unit.toRadixString(16).toUpperCase().padLeft(2, '0')})";
        }
        return "'${String.fromCharCode(unit)}' (U+$hex)";
    }
  }

  static String _escapeSnippetForLog(String text) {
    final buf = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final unit = text.codeUnitAt(i);
      switch (unit) {
        case 0x08:
          buf.write(r'\b');
        case 0x09:
          buf.write(r'\t');
        case 0x0A:
          buf.write(r'\n');
        case 0x0C:
          buf.write(r'\f');
        case 0x0D:
          buf.write(r'\r');
        default:
          if (unit < 0x20) {
            buf.write(
              '\\x${unit.toRadixString(16).toUpperCase().padLeft(2, '0')}',
            );
          } else {
            buf.writeCharCode(unit);
          }
      }
    }
    return buf.toString();
  }

  static String? _findNearestJsonKey(String source, int offset) {
    final start = math.max(0, offset - 2000);
    final window = source.substring(start, offset);
    final matches = RegExp(r'"([A-Za-z_][A-Za-z0-9_]{0,63})"\s*:')
        .allMatches(window);
    String? lastKey;
    for (final m in matches) {
      lastKey = m.group(1);
    }
    return lastKey;
  }

  static String? _tryCloseTrailingJsonDelimiters(String json) {
    final stack = <int>[];
    var inString = false;
    var escaped = false;
    int? lastNonWhitespace;

    for (var i = 0; i < json.length; i++) {
      final unit = json.codeUnitAt(i);
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (unit == 0x5C) {
          escaped = true;
        } else if (unit == 0x22) {
          inString = false;
          lastNonWhitespace = unit;
        }
        continue;
      }
      if (_isAsciiWhitespace(unit)) continue;
      lastNonWhitespace = unit;
      if (unit == 0x22) {
        inString = true;
      } else if (unit == 0x7B || unit == 0x5B) {
        stack.add(unit);
      } else if (unit == 0x7D) {
        if (stack.isEmpty || stack.last != 0x7B) return null;
        stack.removeLast();
      } else if (unit == 0x5D) {
        if (stack.isEmpty || stack.last != 0x5B) return null;
        stack.removeLast();
      }
    }

    if (inString ||
        escaped ||
        stack.isEmpty ||
        stack.length > 4 ||
        stack.first != 0x7B ||
        lastNonWhitespace == null) {
      return null;
    }

    final validValueEnd =
        lastNonWhitespace == 0x7D ||
        lastNonWhitespace == 0x5D ||
        lastNonWhitespace == 0x22 ||
        (lastNonWhitespace >= 0x30 && lastNonWhitespace <= 0x39) ||
        lastNonWhitespace == 0x65 ||
        lastNonWhitespace == 0x6C;
    if (!validValueEnd) return null;

    final closingBuffer = StringBuffer();
    for (var i = stack.length - 1; i >= 0; i--) {
      closingBuffer.writeCharCode(stack[i] == 0x7B ? 0x7D : 0x5D);
    }
    return '$json$closingBuffer';
  }

  static void _writeEscapedControlChar(StringBuffer buf, int unit) {
    switch (unit) {
      case 0x08:
        buf.write(r'\b');
      case 0x09:
        buf.write(r'\t');
      case 0x0A:
        buf.write(r'\n');
      case 0x0C:
        buf.write(r'\f');
      case 0x0D:
        buf.write(r'\r');
      default:
        buf.write(r'\u');
        buf.write(unit.toRadixString(16).padLeft(4, '0'));
    }
  }

  static bool _isHexDigit(int unit) =>
      (unit >= 0x30 && unit <= 0x39) ||
      (unit >= 0x41 && unit <= 0x46) ||
      (unit >= 0x61 && unit <= 0x66);

  static bool _isAsciiWhitespace(int unit) =>
      unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D;

  static bool _isJsonWhitespaceOrNoise(int unit) =>
      _isAsciiWhitespace(unit) ||
      unit == 0xFEFF ||
      unit == 0x00A0 ||
      unit == 0x202F ||
      unit == 0x200B ||
      unit == 0x200C ||
      unit == 0x200D;
}

/// Analyseur incrémental tolérant pour extraire en streaming le champ `"message"`.
class SpecStreamParser {
  /// Clés suivies et début de leur valeur, qui reste à lire.
  static final RegExp _keyPattern = RegExp(
    r'"(?:(askUser)"\s*:\s*(?=[\{\[])'
    r'|(specPatch|uxPatch|qaPatch|costPatch|markdownDocument)"\s*:\s*(?=\{)'
    r'|(message)"\s*:\s*(?="))',
  );

  /// Fin de fragment qui peut être le début d'une clé suivie.
  static final RegExp _partialKeyPattern = RegExp(
    r'"(?:[A-Za-z]{0,16}|(?:askUser|specPatch|uxPatch|qaPatch|costPatch'
    r'|markdownDocument|message)"\s*(?::\s*)?)$',
  );

  final StringBuffer _buffer = StringBuffer();
  String? _cachedText = '';

  /// Fin du texte déjà lu, gardée pour reconnaître une clé coupée en deux.
  String _keyTail = '';
  final Set<String> _foundKeys = <String>{};

  final StringBuffer _message = StringBuffer();
  String? _cachedMessage;
  bool _isMessageComplete = false;

  /// Séquence d'échappement coupée par la fin du dernier fragment.
  String _escapeTail = '';

  /// Ajoute un fragment de texte SSE et retourne l'[SpecStreamSnapshot] courant.
  ///
  /// Seul [delta] est lu : le coût ne dépend pas du texte déjà reçu.
  SpecStreamSnapshot addChunk(String delta) {
    if (delta.isNotEmpty) {
      _buffer.write(delta);
      _cachedText = null;
      if (_foundKeys.contains('message')) _readMessage(delta);
      _readKeys(delta);
    }
    return snapshot();
  }

  /// Réinitialise l'état du parseur.
  void reset() {
    _buffer.clear();
    _cachedText = '';
    _keyTail = '';
    _foundKeys.clear();
    _message.clear();
    _cachedMessage = null;
    _isMessageComplete = false;
    _escapeTail = '';
  }

  /// Texte brut complet accumulé jusqu'ici.
  String get rawText => _cachedText ??= _buffer.toString();

  /// Instantané actuel, sans exception sur un JSON incomplet.
  SpecStreamSnapshot snapshot() {
    if (_buffer.isEmpty) return SpecStreamSnapshot.empty;
    return SpecStreamSnapshot(
      message: _foundKeys.contains('message')
          ? _cachedMessage ??= _message.toString()
          : null,
      isMessageComplete: _isMessageComplete,
      hasAskUser: _foundKeys.contains('askUser'),
      hasSpecPatch: _foundKeys.contains('specPatch'),
      hasUxPatch: _foundKeys.contains('uxPatch'),
      hasQaPatch: _foundKeys.contains('qaPatch'),
      hasCostPatch: _foundKeys.contains('costPatch'),
      hasMarkdownDocument: _foundKeys.contains('markdownDocument'),
      receivedChars: _buffer.length,
    );
  }

  void _readKeys(String delta) {
    final window = '$_keyTail$delta';
    for (final match in _keyPattern.allMatches(window)) {
      final key = match[1] ?? match[2] ?? match[3]!;
      if (_foundKeys.add(key) && key == 'message') {
        // Le guillemet ouvrant suit la clé.
        _readMessage(window.substring(match.end + 1));
      }
    }
    final partial = _partialKeyPattern.firstMatch(window);
    _keyTail = partial == null ? '' : window.substring(partial.start);
  }

  /// Décode la suite du champ `"message"` contenue dans [delta].
  void _readMessage(String delta) {
    if (_isMessageComplete) return;
    final input = '$_escapeTail$delta';
    _escapeTail = '';
    _cachedMessage = null;
    var i = 0;
    while (i < input.length) {
      final start = i;
      while (i < input.length &&
          input.codeUnitAt(i) != 0x22 &&
          input.codeUnitAt(i) != 0x5C) {
        i++;
      }
      if (i > start) _message.write(input.substring(start, i));
      if (i == input.length) return;
      if (input.codeUnitAt(i) == 0x22) {
        _isMessageComplete = true;
        return;
      }
      if (i + 1 >= input.length ||
          (input[i + 1] == 'u' && i + 6 > input.length)) {
        _escapeTail = input.substring(i);
        return;
      }
      final next = input[i + 1];
      i += 2;
      switch (next) {
        case 'n':
          _message.write('\n');
        case 'r':
          _message.write('\r');
        case 't':
          _message.write('\t');
        case 'u':
          final code = int.tryParse(input.substring(i, i + 4), radix: 16);
          if (code != null) {
            _message.writeCharCode(code);
            i += 4;
          }
        default:
          _message.write(next);
      }
    }
  }
}
