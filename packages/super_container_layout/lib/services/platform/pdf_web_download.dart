/// Téléchargement navigateur d'un fichier PDF généré (Web/WASM uniquement).
library;

export 'pdf_web_download_io.dart'
    if (dart.library.js_interop) 'pdf_web_download_web.dart';
