/// Implémentation Web/WASM neutre du pont chat IA (aucun chat IA en lecture seule).
library;

import 'package:material_ui/material_ui.dart';

import '../slots/editor_context_menu.dart' show VibeChatScope;

/// Sans effet sur Web/WASM.
Future<void> showScopedVibeChat(
  BuildContext context,
  VibeChatScope scope, {
  bool ultraFastNoQuestions = false,
}) async {}
