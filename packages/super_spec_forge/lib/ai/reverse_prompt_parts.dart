/// Découpage des consignes d'audit Reverse Spec et Reverse Design Backend en
/// parties Markdown numérotées, afin qu'aucun client MCP ne les tronque
/// ([splitReversePrompt], [ReversePromptPartStore]).
library;

/// Taille maximale d'une partie, en caractères : bien en deçà des limites de
/// réponse usuelles des clients MCP.
const int reversePromptPartMaxChars = 20000;

/// Découpe [prompt] en parties d'au plus [maxChars] caractères, de préférence
/// avant un titre Markdown ou un exemple, sinon en fin de ligne.
///
/// La concaténation des parties restitue exactement [prompt]. Seule une ligne
/// plus longue que [maxChars] peut dépasser la limite.
List<String> splitReversePrompt(
  String prompt, {
  int maxChars = reversePromptPartMaxChars,
}) {
  final boundary = RegExp(r'^(?:#{1,3} |Exemple de forme |<!-- EXAMPLE)');
  final parts = <String>[];
  var start = 0;
  while (prompt.length - start > maxChars) {
    var lineStart = start;
    var lastLine = start;
    var lastBoundary = start;
    while (true) {
      final newline = prompt.indexOf('\n', lineStart);
      if (newline < 0) break;
      lineStart = newline + 1;
      if (lineStart - start > maxChars) {
        // Ligne démesurée en tête de partie : la conserver entière.
        if (lastLine == start) lastLine = lineStart;
        break;
      }
      lastLine = lineStart;
      if (boundary.matchAsPrefix(prompt.substring(lineStart)) != null) {
        lastBoundary = lineStart;
      }
    }
    // Un titre trop proche du début donnerait une partie presque vide.
    final cut = lastBoundary - start >= maxChars ~/ 3 ? lastBoundary : lastLine;
    if (cut <= start || cut >= prompt.length) break;
    parts.add(prompt.substring(start, cut));
    start = cut;
  }
  parts.add(prompt.substring(start));
  return parts;
}

/// Conserve en mémoire les dernières consignes préparées, pour que toutes les
/// parties lues par un client proviennent du même texte.
abstract final class ReversePromptPartStore {
  static const int _maxEntries = 12;
  static final Map<String, ({Map<String, Object?> metadata, List<String> parts})>
  _entries = {};
  static int _sequence = 0;

  /// Enregistre [prompt] et retourne sa première partie, avec [metadata].
  static Map<String, Object?> open({
    required String toolName,
    required String prompt,
    required Map<String, Object?> metadata,
  }) {
    final id =
        'prompt_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}_${++_sequence}';
    _entries[id] = (metadata: metadata, parts: splitReversePrompt(prompt));
    if (_entries.length > _maxEntries) _entries.remove(_entries.keys.first);
    return read(toolName: toolName, promptId: id, part: 1);
  }

  /// Retourne la partie [part] (à partir de 1) des consignes [promptId].
  ///
  /// Lève une [FormatException] si les consignes ont expiré ou si [part] est
  /// hors limites.
  static Map<String, Object?> read({
    required String toolName,
    required String promptId,
    required int part,
  }) {
    final entry = _entries[promptId];
    if (entry == null) {
      throw FormatException(
        'Consignes "$promptId" expirées : rappelez `$toolName` sans `promptId`, puis relisez toutes les parties.',
      );
    }
    final count = entry.parts.length;
    if (part < 1 || part > count) {
      throw FormatException(
        'Partie $part inexistante : `part` doit être compris entre 1 et $count.',
      );
    }
    final isLast = part == count;
    return <String, Object?>{
      if (part == 1) ...entry.metadata,
      'promptId': promptId,
      'part': part,
      'partsCount': count,
      'nextStep': isLast
          ? 'Consignes complètes ($count/$count). Vérifie que tu as lu toutes les parties, puis commence l’audit.'
          : 'Consignes INCOMPLÈTES ($part/$count). Avant tout audit, appelle `$toolName` avec `promptId: "$promptId"` et `part: ${part + 1}`.',
      'prompt': entry.parts[part - 1],
    };
  }
}
