/// Implémentation VM/Desktop (`dart:io` [HttpClient]) du téléchargement d'image réseau.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Résultat binaire et type MIME d'une image téléchargée.
typedef SurfaceImageFetchResult = ({Uint8List bytes, String? mimeType});

final HttpClient _sharedHttpClient = HttpClient()..autoUncompress = false;

HttpClient get _httpClient {
  HttpClient? client;
  assert(() {
    if (debugNetworkImageHttpClientProvider != null) {
      client = debugNetworkImageHttpClientProvider!();
    }
    return true;
  }());
  return client ?? _sharedHttpClient;
}

/// Télécharge les octets et le type MIME de l'image à l'adresse [resolved].
Future<SurfaceImageFetchResult> fetchSurfaceNetworkImage(
  Uri resolved, {
  Map<String, String>? headers,
  void Function(int cumulative, int? total)? onBytesReceived,
}) async {
  final HttpClientRequest request = await _httpClient.getUrl(resolved);
  headers?.forEach((String name, String value) {
    request.headers.add(name, value);
  });
  final HttpClientResponse response = await request.close();
  if (response.statusCode != HttpStatus.ok) {
    await response.drain<List<int>>(<int>[]);
    throw NetworkImageLoadException(
      statusCode: response.statusCode,
      uri: resolved,
    );
  }
  final Uint8List bytes = await consolidateHttpClientResponseBytes(
    response,
    onBytesReceived: onBytesReceived,
  );
  if (bytes.lengthInBytes == 0) {
    throw Exception('NetworkImage is an empty file: $resolved');
  }
  final String? mimeType = response.headers.contentType?.mimeType.toLowerCase();
  return (bytes: bytes, mimeType: mimeType);
}
