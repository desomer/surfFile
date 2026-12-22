/// Téléchargement HTTP multi-plateforme d'octets d'image pour [SurfaceNetworkImage].
library;

export 'surface_network_fetch_io.dart'
    if (dart.library.js_interop) 'surface_network_fetch_web.dart';
