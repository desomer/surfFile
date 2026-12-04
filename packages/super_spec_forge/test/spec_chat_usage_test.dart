import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/widgets/spec_chat_widgets.dart';

void main() {
  test('SpecChatMessage sérialise et restaure AiUsageMetrics', () {
    const usage = AiUsageMetrics(
      model: 'gemini-2.5-flash',
      inputTokens: 8000,
      cachedInputTokens: 2000,
      outputTokens: 400,
      durationMs: 5000,
    );
    final original = SpecChatMessage(
      id: 'm1',
      isUser: false,
      text: 'Réponse architecte',
      usage: usage,
    );

    final restored = SpecChatMessage.fromJson(original.toJson());
    expect(restored.usage, usage);
  });

  testWidgets('SpecChatMessageTile et SpecChatComposer affichent tok/s et coût €', (
    tester,
  ) async {
    const usage = AiUsageMetrics(
      model: 'gemini-2.5-flash',
      inputTokens: 20000,
      outputTokens: 600,
      durationMs: 6000,
    );
    final msg = SpecChatMessage(
      id: 'm1',
      isUser: false,
      text: 'Proposition prête.',
      usage: usage,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SpecChatMessageTile(
                message: msg,
                sending: false,
                onSubmitAskUser: (_) {},
                onAskMore: (_) {},
                onSkipAskUser: () {},
                onRetry: () {},
              ),
              SpecChatComposer(
                sending: false,
                hintText: 'Écrire…',
                conversationUsages: [msg.usage],
                onSend: (_, _) {},
                onStop: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('spec-chat-usage-m1')), findsOneWidget);
    expect(find.textContaining('100 tok/s'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('spec-chat-conversation-cost')),
      findsOneWidget,
    );
    expect(find.textContaining('Conv. ~'), findsOneWidget);
  });
}
