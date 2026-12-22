/// Implémentation VM/Desktop du pont d'ouverture contextuelle de [VibeChatDialog].
library;

import 'package:material_ui/material_ui.dart';

import 'vibe_chat_dialog.dart';

/// Ouvre le chat Vibe IA ciblé sur [scope].
Future<void> showScopedVibeChat(
  BuildContext context,
  VibeChatScope scope, {
  bool ultraFastNoQuestions = false,
}) => ultraFastNoQuestions
    ? VibeChatDialog.showScoped(
        context,
        scope,
        speedMode: VibeAiSpeedMode.ultraFast,
        questioningLevel: VibeQuestioningLevel.none,
      )
    : VibeChatDialog.showScoped(context, scope);
