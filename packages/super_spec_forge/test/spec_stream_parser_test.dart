/// Lecture au fil de l'eau des réponses de l'IA.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

typedef _Snap = ({String? message, bool complete, String flags, int chars});

_Snap _of(SpecStreamSnapshot s) => (
  message: s.message,
  complete: s.isMessageComplete,
  flags: [
    s.hasAskUser,
    s.hasSpecPatch,
    s.hasUxPatch,
    s.hasQaPatch,
    s.hasCostPatch,
    s.hasMarkdownDocument,
  ].join(','),
  chars: s.receivedChars,
);

/// Lecture de référence, qui reprend tout le texte.
_Snap _reference(String text) {
  bool has(String key, [String open = r'\{']) =>
      RegExp('"$key"\\s*:\\s*$open').hasMatch(text);
  final start = RegExp(r'"message"\s*:\s*"').firstMatch(text)?.end;
  final raw = start == null
      ? null
      : RegExp(r'(?:[^"\\]|\\u[0-9a-fA-F]{4}|\\[^u])*')
            .matchAsPrefix(text, start)!;
  return (
    message: raw == null
        ? null
        : jsonDecode('"${raw[0]!.replaceAll('\n', r'\n')}"') as String,
    complete: raw != null && raw.end < text.length && text[raw.end] == '"',
    flags: [
      has('askUser', r'[\{\[]'),
      has('specPatch'),
      has('uxPatch'),
      has('qaPatch'),
      has('costPatch'),
      has('markdownDocument'),
    ].join(','),
    chars: text.length,
  );
}

void main() {
  const texts = <String>[
    r'{"message":"Bonjour \"vous\"\n\tC:\\dev \u00e9t\u00e9 \ud83d\ude00 / \/","askUser" : [1],"specPatch":{"a":1}}',
    '{ "uxPatch" \n : \t{"message" : "ligne 1\nligne 2"}, "qaPatch":null,'
        '"costPatch":{}, "markdownDocument"  :  {"x":1}}',
    r'{"message":"cite \"askUser\": { sans ouvrir","specPatch":[],"message":"autre"}',
    '{"message":"","askUser":null,"markdownDocumentation":{},"""specPatch":{}}',
    'sans clé utile " "mess "messages":"x"',
  ];

  test('un découpage quelconque donne le même résultat qu’une relecture', () {
    final random = Random(7);
    for (final text in texts) {
      for (var run = 0; run < 60; run++) {
        final parser = SpecStreamParser();
        // Le premier passage découpe caractère par caractère.
        final maxSize = run == 0 ? 1 : 1 + random.nextInt(12);
        for (var i = 0; i < text.length;) {
          final end = min(text.length, i + 1 + random.nextInt(maxSize));
          final snap = parser.addChunk(text.substring(i, end));
          expect(_of(snap), _reference(text.substring(0, end)));
          i = end;
        }
        expect(parser.rawText, text);
      }
    }
  });

  test('reset repart d’un texte vide', () {
    final parser = SpecStreamParser()..addChunk(r'{"message":"a\');
    parser.reset();
    expect(parser.rawText, isEmpty);
    expect(parser.snapshot().message, isNull);
    expect(parser.addChunk('{"message":"b"').message, 'b');
  });

  test('un échappement unicode invalide est ignoré sans erreur', () {
    final parser = SpecStreamParser();
    expect(parser.addChunk(r'{"message":"a\uZZ').message, 'a');
    expect(parser.addChunk('ZZb"').message, 'aZZZZb');
  });

  test('une longue réponse se lit sans relire le texte déjà reçu', () {
    final body = jsonEncode({
      'message': 'Analyse terminée.',
      'specPatch': {'notes': 'x' * 400000},
    });
    final parser = SpecStreamParser();
    final watch = Stopwatch()..start();
    for (var i = 0; i < body.length; i += 20) {
      parser.addChunk(body.substring(i, min(body.length, i + 20)));
    }
    // La relecture complète demandait plusieurs dizaines de secondes.
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    expect(parser.rawText, body);
  });
}
