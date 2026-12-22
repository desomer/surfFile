/// Implémentation Web/WASM interagissant avec le DOM via `package:web`.
library;

import 'package:web/web.dart' as web;

/// Masque et supprime l'overlay `#loading-splash` de `web/index.html`.
void dismissHtmlLoadingSplash() {
  final splash = web.document.getElementById('loading-splash');
  if (splash != null) {
    splash.classList.add('hidden');
    splash.remove();
  }
}

/// Met à jour `document.title` dans l'onglet du navigateur.
void setBrowserDocumentTitle(String title) {
  final trimmed = title.trim();
  if (trimmed.isNotEmpty) {
    web.document.title = trimmed;
  }
}
