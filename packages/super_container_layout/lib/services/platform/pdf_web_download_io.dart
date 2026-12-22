/// Implémentation VM/Desktop (sans effet ; l'export passe par le système de fichiers).
library;

import 'dart:typed_data';

/// Indique si l'export PDF utilise le téléchargement navigateur.
const bool isWebPdfDownloadSupported = false;

/// Déclenche le téléchargement PDF sur Web (non utilisé sur Desktop).
void triggerWebPdfDownload(Uint8List bytes, String fileName) {
  throw UnsupportedError('Téléchargement navigateur réservé au Web.');
}
