/// Client HTTP binaire multi-plateforme pour [GoogleFontsDownloader].
library;

export 'google_fonts_http_io.dart'
    if (dart.library.js_interop) 'google_fonts_http_web.dart';
