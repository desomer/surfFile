import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_backend_editor/ai/backend_ai_tools.dart';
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
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    bool enforceJsonResponse = true,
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
    expect(find.textContaining('80 tok/s · 4,0 s'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('backend-ai-conversation-cost')),
      findsOneWidget,
    );
    expect(find.textContaining('Conv. ~'), findsOneWidget);
  });

  testWidgets(
    'BackendAiChatPane affiche les métriques en temps réel pendant le streaming',
    (tester) async {
      final controller = StreamController<GeminiStreamEvent>();
      addTearDown(controller.close);
      final service = _ControlledBackendAiService(controller.stream);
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
                  aiService: service,
                  messages: messages,
                  onMessagesChanged: (next) =>
                      outerSetState(() => messages = next),
                );
              },
            ),
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('ai-composer-field')),
        'Génère une entité',
      );
      await tester.tap(find.byKey(const ValueKey('ai-send-btn')));
      await tester.pump();

      controller.add(
        const GeminiStreamEvent(
          deltaText: '{"reply":"Analyse en cours',
          accumulatedText: '{"reply":"Analyse en cours',
          isDone: false,
          usedContextCache: false,
          liveUsage: AiUsageMetrics(
            model: 'gemini-2.5-flash',
            inputTokens: 10000,
            outputTokens: 200,
            durationMs: 2500,
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('backend-ai-live-usage')),
        findsOneWidget,
      );
      expect(find.textContaining('80 tok/s · 2,5 s · ~'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Génération en cours…')).dy,
        greaterThan(tester.getTopLeft(find.text('Analyse en cours')).dy),
      );

      controller.add(
        const GeminiStreamEvent(
          deltaText: '","suggestions":[]}',
          accumulatedText: '{"reply":"Analyse en cours","suggestions":[]}',
          isDone: true,
          usedContextCache: false,
          usage: AiUsageMetrics(
            model: 'gemini-2.5-flash',
            inputTokens: 10000,
            outputTokens: 320,
            durationMs: 4000,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('backend-ai-live-usage')),
        findsNothing,
      );
      expect(find.textContaining('80 tok/s · 4,0 s'), findsOneWidget);
    },
  );

  testWidgets(
    'BackendAiChatPane exécute une boucle multi-tours de tools (Use Cases/Sagas, secrets masqués) et affiche la trace en bas de bulle',
    (tester) async {
      final project = BackendDomainProject.bootstrap(
        DomainDesignSpec(
          domain: const ImportedDomainIdentity(
            id: 'd1',
            domainCode: 'billing',
            name: 'Billing',
            description: 'Domaine facturation',
          ),
          configurations: [
            ImportedConfigurationSpec(
              id: 'cfg_secret',
              environmentId: 'env_dev',
              configKey: 'STRIPE_API_KEY',
              isSecret: true,
            ),
          ],
          useCases: [
            ImportedUseCaseSpec(
              id: 'uc_1',
              code: 'UC-001',
              name: 'IssueInvoice',
              title: 'Émettre une facture',
            ),
          ],
          sagas: [
            ImportedSagaSpec(
              id: 'saga_1',
              code: 'SAGA-001',
              name: 'BillingSettlementSaga',
              title: 'Règlement facture',
            ),
          ],
        ),
      );

      // Vérifie le masquage strict des secrets dans BackendAiToolRegistry.
      final reg = BackendAiToolRegistry.build(readProject: () => project);
      final envRes = await reg.execute(
        VibeToolCall(
          id: 't_env',
          name: 'list_backend_environments_and_configs',
          arguments: const {},
        ),
      );
      expect(envRes.isError, isFalse);
      final cfgEntry = (envRes.data['configurations'] as List).single as Map;
      expect(cfgEntry['isSecret'], isTrue);
      expect(cfgEntry.containsKey('plainValue'), isFalse);

      final toolService = _ToolLoopBackendAiService();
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
                  aiService: toolService,
                  messages: messages,
                  onMessagesChanged: (next) =>
                      outerSetState(() => messages = next),
                );
              },
            ),
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('ai-composer-field')),
        'Liste les sagas du domaine',
      );
      await tester.tap(find.byKey(const ValueKey('ai-send-btn')));
      await tester.pumpAndSettle();

      expect(toolService.rounds, 2);
      expect(messages.last.toolTraces, hasLength(1));
      expect(
        messages.last.toolTraces.single.name,
        'list_backend_use_cases_and_sagas',
      );
      final textY = tester
          .getTopLeft(find.text('Saga SAGA-001 inspectée.'))
          .dy;
      final toolsY = tester
          .getTopLeft(find.byKey(const ValueKey('vibe-message-tools-section')))
          .dy;
      expect(toolsY, greaterThan(textY));
    },
  );
}

class _ToolLoopBackendAiService implements BackendEditorAiService {
  int rounds = 0;

  @override
  Stream<GeminiStreamEvent> streamAssistantTurn({
    required BackendDomainProject project,
    required String userMessage,
    BackendAiTaskKind taskKind = BackendAiTaskKind.generalAssistant,
    String? focusedTargetId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<Map<String, Object?>>? conversationContents,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    bool enforceJsonResponse = true,
  }) async* {
    rounds++;
    if (rounds == 1) {
      expect(tools, isNotEmpty);
      yield GeminiStreamEvent(
        deltaText: '',
        accumulatedText: '',
        isDone: true,
        usedContextCache: false,
        functionCalls: [
          VibeToolCall(
            id: 'call_1',
            name: 'list_backend_use_cases_and_sagas',
            arguments: const {'kind': 'saga'},
          ),
        ],
      );
      return;
    }
    const raw = '{"reply":"Saga SAGA-001 inspectée.","suggestions":[]}';
    yield const GeminiStreamEvent(
      deltaText: raw,
      accumulatedText: raw,
      isDone: true,
      usedContextCache: false,
    );
  }

  @override
  Future<void> warmUp({VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast}) async {}
}

class _ControlledBackendAiService implements BackendEditorAiService {
  _ControlledBackendAiService(this._stream);

  final Stream<GeminiStreamEvent> _stream;

  @override
  Stream<GeminiStreamEvent> streamAssistantTurn({
    required BackendDomainProject project,
    required String userMessage,
    BackendAiTaskKind taskKind = BackendAiTaskKind.generalAssistant,
    String? focusedTargetId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<Map<String, Object?>>? conversationContents,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    bool enforceJsonResponse = true,
  }) => _stream;

  @override
  Future<void> warmUp({VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast}) async {}
}
