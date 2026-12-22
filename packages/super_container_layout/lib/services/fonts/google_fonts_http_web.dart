/// Implémentation Web/WASM (`package:http`) du client HTTP Google Fonts.
library;

import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Exécute une requête GET binaire bornée par [maxBytes] et [timeout].
Future<({int statusCode, Uint8List bytes})> defaultFontHttpGet(
  Uri uri, {
  Map<String, String>? headers,
  required Duration timeout,
  required int maxBytes,
}) async {
  final response = await http.get(uri, headers: headers).timeout(timeout);
  if (response.bodyBytes.length > maxBytes) {
    throw const FormatException('Réponse HTTP trop volumineuse.');
  }
  return (statusCode: response.statusCode, bytes: response.bodyBytes);
}
