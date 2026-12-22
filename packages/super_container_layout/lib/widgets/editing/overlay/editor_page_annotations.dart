/// Façade multi-plateforme des annotations visuelles de page (`EditorPageAnnotations`).
///
/// Active le dessin et la capture PNG pour Vibe IA sur VM/Desktop, et expose
/// un substitut neutre sans `dart:ffi` sur Web/WASM.
library;

export 'editor_page_annotations_io.dart'
    if (dart.library.js_interop) 'editor_page_annotations_web.dart';
