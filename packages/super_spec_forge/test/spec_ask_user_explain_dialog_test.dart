import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _FakeExplainAiService implements SpecAiService {
  int callCount = 0;
  String? lastPrompt;

  @override
  Stream<GeminiStreamEvent> streamTurn({
    required SpecForgeStage stage,
    required String prompt,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<Map<String, Object?>>? conversationContents,
    bool enforceJsonResponse = true,
    String? systemInstructionOverride,
    String? staticGuideOverride,
  }) {
    callCount++;
    lastPrompt = prompt;
    final currentCall = callCount;
    return Stream<GeminiStreamEvent>.fromIterable(<GeminiStreamEvent>[
      GeminiStreamEvent(
        deltaText: 'Explication #$currentCall : ',
        accumulatedText: 'Explication #$currentCall : ',
        isDone: false,
        usedContextCache: false,
      ),
      GeminiStreamEvent(
        deltaText: 'Impact des options sur la spec.',
        accumulatedText:
            'Explication #$currentCall : Impact des options sur la spec.',
        isDone: true,
        usedContextCache: false,
      ),
    ]);
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

void main() {
  testWidgets(
    'SpecChatMessageTile affiche l’icône d’aide sur chaque question et ouvre la dialog d’explication',
    (tester) async {
      final fakeAi = _FakeExplainAiService();
      final question = VibeAskUserQuestion(
        id: 'q_auth',
        title: 'Quel mode d’authentification privilégier ?',
        description: 'Détermine la gestion des sessions utilisateur.',
        type: VibeAskUserFieldType.single,
        options: const <String>['SSO OIDC', 'Email / Mot de passe'],
        defaultValue: 'SSO OIDC',
      );
      final message = SpecChatMessage(
        id: 'm1',
        isUser: false,
        text: 'Avant de rédiger la vision, précisons la sécurité.',
        askUser: VibeAskUserRequest(questions: <VibeAskUserQuestion>[question]),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SpecChatMessageTile(
                message: message,
                sending: false,
                aiService: fakeAi,
                onSubmitAskUser: (_) {},
                onAskMore: (_) {},
                onSkipAskUser: () {},
                onRetry: () {},
              ),
            ),
          ),
        ),
      );

      final explainButton = find.byKey(const ValueKey('vibe-ask-explain-q_auth'));
      expect(explainButton, findsOneWidget);

      await tester.tap(explainButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-ask-user-explain-dialog')),
        findsOneWidget,
      );
      expect(
        find.text('Comprendre la question & impacts'),
        findsOneWidget,
      );
      expect(find.text('Valeur par défaut : SSO OIDC'), findsOneWidget);
      expect(
        find.text('Explication #1 : Impact des options sur la spec.'),
        findsOneWidget,
      );
      expect(fakeAi.callCount, 1);
      expect(fakeAi.lastPrompt, contains('Quel mode d’authentification privilégier ?'));
      expect(fakeAi.lastPrompt, contains('SSO OIDC'));

      await tester.tap(
        find.byKey(const ValueKey('spec-ask-user-explain-refresh')),
      );
      await tester.pumpAndSettle();

      expect(fakeAi.callCount, 2);
      expect(
        find.text('Explication #2 : Impact des options sur la spec.'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('spec-ask-user-explain-close')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-ask-user-explain-dialog')),
        findsNothing,
      );
    },
  );
}
