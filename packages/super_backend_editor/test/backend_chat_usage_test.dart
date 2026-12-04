import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_backend_editor/ai/backend_editor_ai_service.dart';
import 'package:super_backend_editor/models/backend_domain_project.dart';
import 'package:super_backend_editor/models/domain_design_spec.dart';
import 'package:super_backend_editor/widgets/ai/backend_ai_chat_pane.dart';
import 'package:super_container_layout/super_container_layout.dart';

class _UsageMockBackendAiService implements BackendEditorAiService {
  @override
  Stream<GeminiStreamEvent> streamAssistantTurn({
    required BackendDomainProject project,
    required String userMessage,
    BackendAiTaskKind taskKind = BackendAiTaskKind.generalAssistant,
    String? focusedTargetId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<Map<String, Object?>>? conversationContents,
  }) async* {
    const raw = '{"reply":"Analyse terminée.","suggestions":[]}';
    yield const GeminiStreamEvent(
      deltaText: raw,
      accumulatedText: raw,
      isDone: true,
      usedContextCache: true,
      usage: AiUsageMetrics(
        model: 'gemini-2.5-flash',
        inputTokens: 15000,
        outputTokens: 320,
        durationMs: 4000,
      ),
    );
  }

  @override
  Future<void> warmUp({VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast}) async {}
}

void main() {
  test('BackendChatMessageEntry sérialise et restaure AiUsageMetrics', () {
    const usage = AiUsageMetrics(
      model: 'claude-sonnet-4-6',
      inputTokens: 4000,
      outputTokens: 500,
      durationMs: 5000,
    );
    final entry = BackendChatMessageEntry(
      id: 'b1',
      role: 'assistant',
      content: 'Script généré.',
      usage: usage,
    );
    final restored = BackendChatMessageEntry.fromJson(entry.toJson());
    expect(restored.usage, usage);
  });

  testWidgets('BackendAiChatPane capture usage et affiche tok/s + coût €', (
    tester,
  ) async {
    final project = BackendDomainProject.bootstrap(
      DomainDesignSpec(
        domain: const ImportedDomainIdentity(
          id: 'd1',
          domainCode: 'billing',
          name: 'Billing',
          description: '',
        ),
      ),
    );

    var messages = const <BackendChatMessageEntry>[];
    late StateSetter outerSetState;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              outerSetState = setState;
              return BackendAiChatPane(
                project: project,
                aiService: _UsageMockBackendAiService(),
                messages: messages,
                onMessagesChanged: (next) => outerSetState(() => messages = next),
              );
            },
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('ai-composer-field')),
      'Vérifie le domaine',
    );
    await tester.tap(find.byKey(const ValueKey('ai-send-btn')));
    await tester.pumpAndSettle();

    expect(messages.length, 2);
    expect(messages.last.usage?.outputTokens, 320);
    expect(find.textContaining('80 tok/s'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('backend-ai-conversation-cost')),
      findsOneWidget,
    );
    expect(find.textContaining('Conv. ~'), findsOneWidget);
  });
}
