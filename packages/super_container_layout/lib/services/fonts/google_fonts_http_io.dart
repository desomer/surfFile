/// Implémentation VM/Desktop (`dart:io` [HttpClient]) du client HTTP Google Fonts.
library;

import 'dart:io';
import 'dart:typed_data';

/// Exécute une requête GET binaire bornée par [maxBytes] et [timeout].
Future<({int statusCode, Uint8List bytes})> defaultFontHttpGet(
  Uri uri, {
  Map<String, String>? headers,
  required Duration timeout,
  required int maxBytes,
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(uri).timeout(timeout);
    headers?.forEach(request.headers.set);
    final response = await request.close().timeout(timeout);
    final builder = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in response.timeout(timeout)) {
      total += chunk.length;
      if (total > maxBytes) {
        throw const FormatException('Réponse HTTP trop volumineuse.');
      }
      builder.add(chunk);
    }
    return (statusCode: response.statusCode, bytes: builder.takeBytes());
  } finally {
    client.close(force: true);
  }
}
