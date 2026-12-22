/// Pont multi-plateforme pour l'ouverture contextuelle du chat Vibe IA.
///
/// Ouvre [VibeChatDialog.showScoped] sur VM/Desktop et reste sans effet sur Web/WASM
/// afin d'exclure totalement les services IA et `dart:ffi` du bundle navigateur.
library;

export 'vibe_chat_bridge_io.dart'
    if (dart.library.js_interop) 'vibe_chat_bridge_web.dart';
