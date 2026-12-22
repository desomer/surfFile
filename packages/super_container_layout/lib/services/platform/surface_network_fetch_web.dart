/// Implémentation Web/WASM (`package:http`) du téléchargement d'image réseau.
library;

import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

/// Résultat binaire et type MIME d'une image téléchargée.
typedef SurfaceImageFetchResult = ({Uint8List bytes, String? mimeType});

/// Télécharge les octets et le type MIME de l'image à l'adresse [resolved].
Future<SurfaceImageFetchResult> fetchSurfaceNetworkImage(
  Uri resolved, {
  Map<String, String>? headers,
  void Function(int cumulative, int? total)? onBytesReceived,
}) async {
  final response = await http.get(resolved, headers: headers);
  if (response.statusCode != 200) {
    throw NetworkImageLoadException(
      statusCode: response.statusCode,
      uri: resolved,
    );
  }
  final Uint8List bytes = response.bodyBytes;
  if (bytes.lengthInBytes == 0) {
    throw Exception('NetworkImage is an empty file: $resolved');
  }
  onBytesReceived?.call(bytes.lengthInBytes, bytes.lengthInBytes);
  final rawContentType = response.headers['content-type'];
  final mimeType = rawContentType?.split(';').first.trim().toLowerCase();
  return (bytes: bytes, mimeType: mimeType);
}
