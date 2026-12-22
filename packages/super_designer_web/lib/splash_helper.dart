/// Utilitaire multi-plateforme de masquage de l'écran de chargement HTML
/// et de mise à jour du titre d'onglet navigateur.
library;

export 'splash_helper_io.dart'
    if (dart.library.js_interop) 'splash_helper_web.dart';
