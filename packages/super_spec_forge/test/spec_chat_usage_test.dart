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

  testWidgets(
    'SpecChatMessageTile et SpecChatComposer affichent tok/s, durée et coût € (réponse et questions)',
    (tester) async {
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
      const questionUsage = AiUsageMetrics(
        model: 'gemini-2.5-flash',
        inputTokens: 12000,
        outputTokens: 1500,
        durationMs: 75000,
      );
      final questionMsg = SpecChatMessage(
        id: 'm2',
        isUser: false,
        text: 'Quelques précisions avant de continuer :',
        askUser: VibeAskUserRequest(
          questions: [
            VibeAskUserQuestion(
              id: 'q1',
              title: 'Quel est le canal prioritaire ?',
              type: VibeAskUserFieldType.single,
              options: const ['Web', 'Mobile'],
            ),
          ],
        ),
        usage: questionUsage,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  SpecChatMessageTile(
                    message: msg,
                    sending: false,
                    onSubmitAskUser: (_) {},
                    onAskMore: (_) {},
                    onSkipAskUser: () {},
                    onRetry: () {},
                  ),
                  SpecChatMessageTile(
                    message: questionMsg,
                    sending: false,
                    onSubmitAskUser: (_) {},
                    onAskMore: (_) {},
                    onSkipAskUser: () {},
                    onRetry: () {},
                  ),
                  SpecChatComposer(
                    sending: false,
                    hintText: 'Écrire…',
                    conversationUsages: [msg.usage, questionMsg.usage],
                    onSend: (_, _) {},
                    onStop: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('spec-chat-usage-m1')), findsOneWidget);
      expect(find.textContaining('100 tok/s · 6,0 s'), findsOneWidget);
      expect(find.byKey(const ValueKey('spec-chat-usage-m2')), findsOneWidget);
      expect(find.textContaining('20 tok/s · 1m 15s'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('spec-chat-conversation-cost')),
        findsOneWidget,
      );
      expect(find.textContaining('Conv. ~'), findsOneWidget);
    },
  );

  testWidgets('SpecStreamingBubble affiche les métriques IA en temps réel', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpecStreamingBubble(
            agentTitle: 'Architecte',
            status: 'Rédaction en cours…',
            partialText: 'Analyse des entités…',
            toolTraces: const <VibeToolTrace>[],
            startedAt: DateTime.now().subtract(const Duration(seconds: 4)),
            liveUsage: const AiUsageMetrics(
              model: 'gemini-2.5-flash',
              inputTokens: 8000,
              outputTokens: 300,
              durationMs: 4000,
            ),
            streamedCharCount: 1200,
            onStop: () {},
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('spec-chat-live-usage')),
      findsOneWidget,
    );
    expect(find.textContaining('75 tok/s · 4,0 s · ~'), findsOneWidget);
  });

  testWidgets(
    'SpecChatMessageTile et SpecStreamingBubble placent les outils utilisés et le statut/Arrêter après le texte',
    (tester) async {
      final trace = VibeToolTrace(
        name: 'run_coherence_audit',
        summary: 'Audit terminé',
      );
      final msg = SpecChatMessage(
        id: 'm-order',
        isUser: false,
        text: 'Réponse finale de l’assistant.',
        toolTraces: <VibeToolTrace>[trace],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SpecChatMessageTile(
                    message: msg,
                    sending: false,
                    keyPrefix: 'done-chat',
                    onSubmitAskUser: (_) {},
                    onAskMore: (_) {},
                    onSkipAskUser: () {},
                    onRetry: () {},
                  ),
                  SpecStreamingBubble(
                    agentTitle: 'Example Mapper',
                    status: 'Préparation des questions…',
                    partialText: 'Analyse croisée en cours.',
                    toolTraces: <VibeToolTrace>[trace],
                    keyPrefix: 'stream-chat',
                    onStop: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final doneTextY = tester
          .getTopLeft(find.text('Réponse finale de l’assistant.'))
          .dy;
      final doneToolsY = tester
          .getTopLeft(find.byKey(const ValueKey('done-chat-tools-section')))
          .dy;
      expect(doneToolsY, greaterThan(doneTextY));

      final streamTextY = tester
          .getTopLeft(find.text('Analyse croisée en cours.'))
          .dy;
      final streamToolsY = tester
          .getTopLeft(find.byKey(const ValueKey('stream-chat-tools-section')))
          .dy;
      final streamStatusY = tester
          .getTopLeft(find.text('Préparation des questions…'))
          .dy;
      final streamStopY = tester
          .getTopLeft(find.byKey(const ValueKey('stream-chat-stop-streaming')))
          .dy;

      expect(streamToolsY, greaterThan(streamTextY));
      expect(streamStatusY, greaterThan(streamToolsY));
      expect(streamStopY, greaterThan(streamToolsY));
    },
  );
}
