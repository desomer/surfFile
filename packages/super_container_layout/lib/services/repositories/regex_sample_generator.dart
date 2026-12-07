/// Générateur déterministe de chaînes d'exemple satisfaisant une expression
/// régulière JSON Schema ([RegexSampleGenerator]).
///
/// Utilisé par [JsonSchemaFieldResolver] lors de la création de nouvelles lignes
/// dans `SuperListView`, `SuperTable` et `SuperTab` lorsque le schéma définit un
/// `pattern` (et éventuellement `minLength` / `maxLength`).
library;

import 'dart:math' as math;

/// Synthétise une chaîne de caractères conforme à une expression régulière
/// ECMAScript / Dart courante, en respectant optionnellement [minLength] et [maxLength].
abstract final class RegexSampleGenerator {
  static const int _maxRepeatExpansion = 128;
  static const int _maxOutputLength = 512;
  static const int _maxDepth = 32;

  /// Tente de générer une chaîne satisfaisant [pattern] (ainsi que [minLength]
  /// et [maxLength] s'ils sont fournis).
  ///
  /// Retourne `null` si [pattern] est invalide ou si aucune chaîne générée ne
  /// satisfait l'expression régulière et les bornes de longueur.
  static String? generate(
    String pattern, {
    int? minLength,
    int? maxLength,
    int index = 0,
  }) {
    if (pattern.isEmpty) return null;
    final RegExp? regex = _compileRegExp(pattern);
    if (regex == null) return null;

    final _RegexNode ast;
    try {
      ast = _RegexParser(pattern).parse();
    } on FormatException {
      return null;
    }

    final int effectiveMin = minLength != null && minLength > 0 ? minLength : 0;
    final int? effectiveMax = maxLength != null && maxLength >= 0
        ? maxLength
        : null;
    if (effectiveMax != null && effectiveMin > effectiveMax) {
      return null;
    }

    bool accepts(String value) {
      final len = value.runes.length;
      if (len < effectiveMin) return false;
      if (effectiveMax != null && len > effectiveMax) return false;
      return regex.hasMatch(value);
    }

    // 1. Passe minimale (quantificateurs au minimum requis).
    final base = _renderNode(ast, extraBudget: _Budget(0), maxLen: effectiveMax);
    if (accepts(base)) {
      return _maybeBumpDigits(base, index: index, accepts: accepts);
    }

    // 2. Si la chaîne est trop courte pour minLength, distribue le déficit sur
    //    les quantificateurs extensibles.
    final baseLen = base.runes.length;
    if (baseLen < effectiveMin) {
      final deficit = effectiveMin - baseLen;
      final expanded = _renderNode(
        ast,
        extraBudget: _Budget(deficit),
        maxLen: effectiveMax,
      );
      if (accepts(expanded)) {
        return _maybeBumpDigits(expanded, index: index, accepts: accepts);
      }
    }

    // 3. Essaie les autres branches d'alternance au niveau racine le cas échéant.
    if (ast is _AltNode && ast.branches.length > 1) {
      for (var i = 1; i < ast.branches.length; i++) {
        final branch = ast.branches[i];
        final candidate = _renderNode(
          branch,
          extraBudget: _Budget(0),
          maxLen: effectiveMax,
        );
        if (accepts(candidate)) {
          return _maybeBumpDigits(candidate, index: index, accepts: accepts);
        }
        final len = candidate.runes.length;
        if (len < effectiveMin) {
          final expanded = _renderNode(
            branch,
            extraBudget: _Budget(effectiveMin - len),
            maxLen: effectiveMax,
          );
          if (accepts(expanded)) {
            return _maybeBumpDigits(expanded, index: index, accepts: accepts);
          }
        }
      }
    }

    return null;
  }

  /// Incrémente la dernière séquence numérique de [value] de [step] tout en
  /// préservant le zéro-padding (ex. `"DE-2026-000142"` -> `"DE-2026-000143"`).
  ///
  /// Retourne `null` si [value] ne contient aucun chiffre.
  static String? incrementTrailingDigits(String value, {int step = 1}) {
    if (value.isEmpty || step == 0) return null;
    final matches = RegExp(r'[0-9]+').allMatches(value).toList();
    if (matches.isEmpty) return null;
    final last = matches.last;
    final rawDigits = value.substring(last.start, last.end);
    final parsed = BigInt.tryParse(rawDigits);
    if (parsed == null) return null;
    final next = parsed + BigInt.from(step);
    if (next < BigInt.zero) return null;
    final formatted = next.toString().padLeft(rawDigits.length, '0');
    return '${value.substring(0, last.start)}$formatted${value.substring(last.end)}';
  }

  static String _maybeBumpDigits(
    String value, {
    required int index,
    required bool Function(String) accepts,
  }) {
    final step = index >= 0 ? index + 1 : 1;
    final bumped = incrementTrailingDigits(value, step: step);
    if (bumped != null && accepts(bumped)) {
      return bumped;
    }
    return value;
  }

  static RegExp? _compileRegExp(String pattern) {
    try {
      return RegExp(pattern);
    } on FormatException {
      try {
        return RegExp(pattern, unicode: true);
      } on FormatException {
        return null;
      }
    }
  }

  static String _renderNode(
    _RegexNode node, {
    required _Budget extraBudget,
    int? maxLen,
    int depth = 0,
  }) {
    if (depth > _maxDepth) return '';
    switch (node) {
      case _EmptyNode():
        return '';
      case _LiteralNode(:final text):
        return text;
      case _CharClassNode():
        return node.pickRepresentative();
      case _SeqNode(:final items):
        final buffer = StringBuffer();
        for (final item in items) {
          if (buffer.length >= _maxOutputLength) break;
          buffer.write(
            _renderNode(
              item,
              extraBudget: extraBudget,
              maxLen: maxLen,
              depth: depth + 1,
            ),
          );
        }
        return buffer.toString();
      case _AltNode(:final branches):
        if (branches.isEmpty) return '';
        if (maxLen != null) {
          for (final branch in branches) {
            final probe = _renderNode(
              branch,
              extraBudget: _Budget(0),
              maxLen: maxLen,
              depth: depth + 1,
            );
            if (probe.runes.length <= maxLen) {
              if (extraBudget.remaining > 0) {
                return _renderNode(
                  branch,
                  extraBudget: extraBudget,
                  maxLen: maxLen,
                  depth: depth + 1,
                );
              }
              return probe;
            }
          }
        }
        return _renderNode(
          branches.first,
          extraBudget: extraBudget,
          maxLen: maxLen,
          depth: depth + 1,
        );
      case _RepeatNode(:final child, :final min, :final max):
        final clampedMin = math.min(min, _maxRepeatExpansion);
        final sampleUnit = _renderNode(
          child,
          extraBudget: _Budget(0),
          maxLen: maxLen,
          depth: depth + 1,
        );
        final unitLen = sampleUnit.runes.length;
        var count = clampedMin;
        if (extraBudget.remaining > 0 && unitLen > 0) {
          final maxCap = max == null
              ? _maxRepeatExpansion
              : math.min(max, _maxRepeatExpansion);
          final room = math.max(0, maxCap - clampedMin);
          if (room > 0) {
            final neededRepeats = (extraBudget.remaining + unitLen - 1) ~/ unitLen;
            final add = math.min(room, neededRepeats);
            count += add;
            extraBudget.consume(add * unitLen);
          }
        }
        if (count <= 0) return '';
        final buffer = StringBuffer();
        for (var i = 0; i < count; i++) {
          if (buffer.length + sampleUnit.length > _maxOutputLength) break;
          buffer.write(sampleUnit);
        }
        return buffer.toString();
    }
  }
}

final class _Budget {
  _Budget(this.remaining);
  int remaining;

  void consume(int amount) {
    remaining = math.max(0, remaining - amount);
  }
}

sealed class _RegexNode {
  const _RegexNode();
}

final class _EmptyNode extends _RegexNode {
  const _EmptyNode();
}

final class _LiteralNode extends _RegexNode {
  const _LiteralNode(this.text);
  final String text;
}

final class _SeqNode extends _RegexNode {
  const _SeqNode(this.items);
  final List<_RegexNode> items;
}

final class _AltNode extends _RegexNode {
  const _AltNode(this.branches);
  final List<_RegexNode> branches;
}

final class _RepeatNode extends _RegexNode {
  const _RepeatNode(this.child, this.min, this.max);
  final _RegexNode child;
  final int min;
  final int? max;
}

final class _CharRange {
  const _CharRange(this.start, this.end);
  final int start;
  final int end;

  bool contains(int codeUnit) => codeUnit >= start && codeUnit <= end;
}

final class _CharClassNode extends _RegexNode {
  const _CharClassNode({required this.negated, required this.ranges});

  final bool negated;
  final List<_CharRange> ranges;

  bool _matchesCode(int code) {
    final inRanges = ranges.any((r) => r.contains(code));
    return negated ? !inRanges : inRanges;
  }

  /// Choisit un caractère lisible et déterministe satisfaisant la classe.
  String pickRepresentative() {
    // Préfère d'abord les lettres lisibles (ex. pour [a-z0-9] / email), puis les
    // chiffres (ex. pour [0-9] / \d), puis quelques caractères courants.
    const preferredCodes = <int>[
      0x61, // 'a'
      0x41, // 'A'
      0x30, // '0'
      0x31, // '1'
      0x62, // 'b'
      0x42, // 'B'
      0x32, // '2'
      0x78, // 'x'
      0x58, // 'X'
      0x5F, // '_'
      0x2D, // '-'
      0x20, // ' '
    ];
    for (final code in preferredCodes) {
      if (_matchesCode(code)) return String.fromCharCode(code);
    }
    if (!negated) {
      for (final range in ranges) {
        final printableStart = math.max(range.start, 0x21);
        final printableEnd = math.min(range.end, 0x7E);
        if (printableStart <= printableEnd) {
          return String.fromCharCode(printableStart);
        }
      }
      if (ranges.isNotEmpty) {
        return String.fromCharCode(ranges.first.start);
      }
      return 'a';
    }
    for (var code = 0x61; code <= 0x7A; code++) {
      if (_matchesCode(code)) return String.fromCharCode(code);
    }
    for (var code = 0x41; code <= 0x5A; code++) {
      if (_matchesCode(code)) return String.fromCharCode(code);
    }
    for (var code = 0x30; code <= 0x39; code++) {
      if (_matchesCode(code)) return String.fromCharCode(code);
    }
    for (var code = 0x21; code <= 0x7E; code++) {
      if (_matchesCode(code)) return String.fromCharCode(code);
    }
    return 'a';
  }
}

final class _RegexParser {
  _RegexParser(this.source);

  final String source;
  int _pos = 0;

  bool get _atEnd => _pos >= source.length;
  String get _peek => source[_pos];

  _RegexNode parse() => _parseAlternation(stopAtCloseParen: false);

  _RegexNode _parseAlternation({required bool stopAtCloseParen}) {
    final branches = <_RegexNode>[
      _parseSequence(stopAtCloseParen: stopAtCloseParen),
    ];
    while (!_atEnd && _peek == '|') {
      _pos++;
      branches.add(_parseSequence(stopAtCloseParen: stopAtCloseParen));
    }
    if (branches.length == 1) return branches.first;
    return _AltNode(branches);
  }

  _RegexNode _parseSequence({required bool stopAtCloseParen}) {
    final items = <_RegexNode>[];
    while (!_atEnd) {
      final ch = _peek;
      if (ch == '|') break;
      if (ch == ')' && stopAtCloseParen) break;
      final atom = _parseAtom();
      final quantified = _parseQuantifier(atom);
      if (quantified is! _EmptyNode) {
        items.add(quantified);
      }
    }
    if (items.isEmpty) return const _EmptyNode();
    if (items.length == 1) return items.first;
    return _SeqNode(items);
  }

  _RegexNode _parseAtom() {
    final ch = _peek;
    switch (ch) {
      case '^':
      case r'$':
        _pos++;
        return const _EmptyNode();
      case '.':
        _pos++;
        return const _CharClassNode(
          negated: true,
          ranges: [_CharRange(0x0A, 0x0A), _CharRange(0x0D, 0x0D)],
        );
      case '(':
        return _parseGroup();
      case '[':
        return _parseCharClass();
      case r'\':
        return _parseEscape();
      default:
        _pos++;
        return _LiteralNode(ch);
    }
  }

  _RegexNode _parseGroup() {
    _pos++; // '('
    if (_atEnd) return const _EmptyNode();

    var isLookaround = false;
    if (_peek == '?') {
      _pos++;
      if (_atEnd) return const _EmptyNode();
      final next = _peek;
      if (next == ':') {
        _pos++;
      } else if (next == '=' || next == '!') {
        _pos++;
        isLookaround = true;
      } else if (next == '<') {
        _pos++;
        if (!_atEnd && (_peek == '=' || _peek == '!')) {
          _pos++;
          isLookaround = true;
        } else {
          // Groupe nommé (?<name>...)
          while (!_atEnd && _peek != '>') {
            _pos++;
          }
          if (!_atEnd && _peek == '>') _pos++;
        }
      } else {
        // Drapeaux inline (?i), (?i:...), (?-m:...)
        while (!_atEnd && _peek != ':' && _peek != ')') {
          _pos++;
        }
        if (!_atEnd && _peek == ':') {
          _pos++;
        } else if (!_atEnd && _peek == ')') {
          _pos++;
          return const _EmptyNode();
        }
      }
    }

    final inner = _parseAlternation(stopAtCloseParen: true);
    if (!_atEnd && _peek == ')') {
      _pos++;
    }
    return isLookaround ? const _EmptyNode() : inner;
  }

  _RegexNode _parseCharClass() {
    _pos++; // '['
    var negated = false;
    if (!_atEnd && _peek == '^') {
      negated = true;
      _pos++;
    }
    final ranges = <_CharRange>[];
    var isFirst = true;
    while (!_atEnd) {
      if (_peek == ']' && !isFirst) {
        _pos++;
        break;
      }
      isFirst = false;

      final startToken = _readClassToken();
      if (startToken.ranges != null) {
        ranges.addAll(startToken.ranges!);
        continue;
      }
      final startCode = startToken.codeUnit!;
      if (!_atEnd && _peek == '-' && _pos + 1 < source.length && source[_pos + 1] != ']') {
        _pos++; // '-'
        final endToken = _readClassToken();
        if (endToken.codeUnit != null && endToken.codeUnit! >= startCode) {
          ranges.add(_CharRange(startCode, endToken.codeUnit!));
        } else {
          ranges.add(_CharRange(startCode, startCode));
          ranges.add(const _CharRange(0x2D, 0x2D));
          if (endToken.ranges != null) {
            ranges.addAll(endToken.ranges!);
          } else if (endToken.codeUnit != null) {
            ranges.add(_CharRange(endToken.codeUnit!, endToken.codeUnit!));
          }
        }
      } else {
        ranges.add(_CharRange(startCode, startCode));
      }
    }
    return _CharClassNode(negated: negated, ranges: ranges);
  }

  ({int? codeUnit, List<_CharRange>? ranges}) _readClassToken() {
    if (_peek != r'\') {
      final code = source.codeUnitAt(_pos);
      _pos++;
      return (codeUnit: code, ranges: null);
    }
    _pos++; // '\'
    if (_atEnd) return (codeUnit: 0x5C, ranges: null);
    final ch = _peek;
    _pos++;
    switch (ch) {
      case 'd':
        return (codeUnit: null, ranges: const [_CharRange(0x30, 0x39)]);
      case 'D':
        return (
          codeUnit: null,
          ranges: const [_CharRange(0x41, 0x5A), _CharRange(0x61, 0x7A)],
        );
      case 'w':
        return (
          codeUnit: null,
          ranges: const [
            _CharRange(0x30, 0x39),
            _CharRange(0x41, 0x5A),
            _CharRange(0x5F, 0x5F),
            _CharRange(0x61, 0x7A),
          ],
        );
      case 'W':
        return (codeUnit: null, ranges: const [_CharRange(0x2D, 0x2D)]);
      case 's':
        return (codeUnit: null, ranges: const [_CharRange(0x20, 0x20)]);
      case 'S':
        return (
          codeUnit: null,
          ranges: const [_CharRange(0x21, 0x7E)],
        );
      case 't':
        return (codeUnit: 0x09, ranges: null);
      case 'n':
        return (codeUnit: 0x0A, ranges: null);
      case 'r':
        return (codeUnit: 0x0D, ranges: null);
      case 'x':
        final hex = _readHex(2);
        return (codeUnit: hex ?? 0x78, ranges: null);
      case 'u':
        final hex = _readUnicodeEscape();
        return (codeUnit: hex ?? 0x75, ranges: null);
      case 'p':
      case 'P':
        final prop = _readUnicodeProperty();
        return (codeUnit: null, ranges: _rangesForUnicodeProperty(prop, ch == 'P'));
      default:
        return (codeUnit: ch.codeUnitAt(0), ranges: null);
    }
  }

  _RegexNode _parseEscape() {
    _pos++; // '\'
    if (_atEnd) return const _LiteralNode(r'\');
    final ch = _peek;
    _pos++;
    switch (ch) {
      case 'b':
      case 'B':
        return const _EmptyNode();
      case 'd':
        return const _CharClassNode(
          negated: false,
          ranges: [_CharRange(0x30, 0x39)],
        );
      case 'D':
        return const _CharClassNode(
          negated: true,
          ranges: [_CharRange(0x30, 0x39)],
        );
      case 'w':
        return const _CharClassNode(
          negated: false,
          ranges: [
            _CharRange(0x30, 0x39),
            _CharRange(0x41, 0x5A),
            _CharRange(0x5F, 0x5F),
            _CharRange(0x61, 0x7A),
          ],
        );
      case 'W':
        return const _CharClassNode(
          negated: true,
          ranges: [
            _CharRange(0x30, 0x39),
            _CharRange(0x41, 0x5A),
            _CharRange(0x5F, 0x5F),
            _CharRange(0x61, 0x7A),
          ],
        );
      case 's':
        return const _LiteralNode(' ');
      case 'S':
        return const _CharClassNode(
          negated: true,
          ranges: [
            _CharRange(0x09, 0x0D),
            _CharRange(0x20, 0x20),
          ],
        );
      case 't':
        return const _LiteralNode('\t');
      case 'n':
        return const _LiteralNode('\n');
      case 'r':
        return const _LiteralNode('\r');
      case 'x':
        final hex = _readHex(2);
        return _LiteralNode(hex != null ? String.fromCharCode(hex) : 'x');
      case 'u':
        final hex = _readUnicodeEscape();
        return _LiteralNode(hex != null ? String.fromCharCode(hex) : 'u');
      case 'p':
      case 'P':
        final prop = _readUnicodeProperty();
        return _CharClassNode(
          negated: false,
          ranges: _rangesForUnicodeProperty(prop, ch == 'P'),
        );
      default:
        return _LiteralNode(ch);
    }
  }

  int? _readHex(int digits) {
    if (_pos + digits > source.length) return null;
    final slice = source.substring(_pos, _pos + digits);
    final parsed = int.tryParse(slice, radix: 16);
    if (parsed == null) return null;
    _pos += digits;
    return parsed;
  }

  int? _readUnicodeEscape() {
    if (!_atEnd && _peek == '{') {
      final end = source.indexOf('}', _pos + 1);
      if (end > _pos + 1) {
        final slice = source.substring(_pos + 1, end);
        final parsed = int.tryParse(slice, radix: 16);
        if (parsed != null) {
          _pos = end + 1;
          return parsed;
        }
      }
      return null;
    }
    return _readHex(4);
  }

  String _readUnicodeProperty() {
    if (!_atEnd && _peek == '{') {
      final end = source.indexOf('}', _pos + 1);
      if (end > _pos + 1) {
        final name = source.substring(_pos + 1, end);
        _pos = end + 1;
        return name;
      }
    }
    return '';
  }

  List<_CharRange> _rangesForUnicodeProperty(String prop, bool negated) {
    if (negated) return const [_CharRange(0x2D, 0x2D)];
    return switch (prop) {
      'N' || 'Nd' => const [_CharRange(0x30, 0x39)],
      'Lu' => const [_CharRange(0x41, 0x5A)],
      'Ll' => const [_CharRange(0x61, 0x7A)],
      _ => const [_CharRange(0x61, 0x7A), _CharRange(0x41, 0x5A)],
    };
  }

  _RegexNode _parseQuantifier(_RegexNode atom) {
    if (_atEnd) return atom;
    final ch = _peek;
    int? min;
    int? max;
    var hasQuantifier = false;

    if (ch == '?') {
      _pos++;
      min = 0;
      max = 1;
      hasQuantifier = true;
    } else if (ch == '*') {
      _pos++;
      min = 0;
      max = null;
      hasQuantifier = true;
    } else if (ch == '+') {
      _pos++;
      min = 1;
      max = null;
      hasQuantifier = true;
    } else if (ch == '{') {
      final saved = _pos;
      final parsed = _tryParseBraceQuantifier();
      if (parsed != null) {
        min = parsed.min;
        max = parsed.max;
        hasQuantifier = true;
      } else {
        _pos = saved;
      }
    }

    if (!hasQuantifier) return atom;

    // Consomme un éventuel modificateur lazy (`?`) ou possessif (`+`).
    if (!_atEnd && (_peek == '?' || _peek == '+')) {
      _pos++;
    }
    if (atom is _EmptyNode) return atom;
    return _RepeatNode(atom, min!, max);
  }

  ({int min, int? max})? _tryParseBraceQuantifier() {
    _pos++; // '{'
    final minStart = _pos;
    while (!_atEnd && _isAsciiDigit(_peek)) {
      _pos++;
    }
    if (_pos == minStart || _atEnd) return null;
    final minVal = int.tryParse(source.substring(minStart, _pos));
    if (minVal == null) return null;

    if (_peek == '}') {
      _pos++;
      return (min: minVal, max: minVal);
    }
    if (_peek != ',') return null;
    _pos++; // ','
    if (!_atEnd && _peek == '}') {
      _pos++;
      return (min: minVal, max: null);
    }
    final maxStart = _pos;
    while (!_atEnd && _isAsciiDigit(_peek)) {
      _pos++;
    }
    if (_pos == maxStart || _atEnd || _peek != '}') return null;
    final maxVal = int.tryParse(source.substring(maxStart, _pos));
    if (maxVal == null || maxVal < minVal) return null;
    _pos++; // '}'
    return (min: minVal, max: maxVal);
  }

  static bool _isAsciiDigit(String ch) {
    final c = ch.codeUnitAt(0);
    return c >= 0x30 && c <= 0x39;
  }
}
