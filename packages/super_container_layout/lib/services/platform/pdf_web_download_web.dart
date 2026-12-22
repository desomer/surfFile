/// Implémentation Web/WASM du téléchargement direct d'un PDF via Blob et `<a download>`.
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Indique que l'export PDF déclenche un téléchargement navigateur sur Web.
const bool isWebPdfDownloadSupported = true;

/// Déclenche le téléchargement navigateur de [bytes] sous le nom [fileName].
void triggerWebPdfDownload(Uint8List bytes, String fileName) {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}
