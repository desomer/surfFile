/// Pont multi-plateforme de construction de la bannière d'édition [StyleEditBanner].
///
/// Exclut la bannière, les raccourcis Fx et le chat Vibe IA du bundle Web/WASM.
library;

export 'style_edit_banner_bridge_io.dart'
    if (dart.library.js_interop) 'style_edit_banner_bridge_web.dart';
