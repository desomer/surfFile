import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_container_layout/widgets/editing/ai/vibe_chat_widgets.dart';

class _FakeTransport extends GeminiHttpTransport {
  _FakeTransport({required this.onPostSse});

  final Future<GeminiHttpStreamResponse> Function(Uri uri) onPostSse;

  @override
  Future<GeminiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) async => const GeminiHttpResponse(statusCode: 400, body: '{}');

  @override
  Future<GeminiHttpStreamResponse> postSseStream(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) => onPostSse(uri);

  @override
  Future<void> warmUp(Uri uri) async {}

  @override
  void close({bool force = false}) {}
}

class _FakeClaudeCliSession implements ClaudeCliProcessSession {
  _FakeClaudeCliSession(this.stdout);

  @override
  final Stream<List<int>> stdout;

  @override
  Stream<List<int>> get stderr => const Stream<List<int>>.empty();

  @override
  Future<int> get exitCode => Future<int>.value(0);

  @override
  Future<void> kill() async {}
}

class _FakeClaudeCliRunner implements ClaudeCliProcessRunner {
  _FakeClaudeCliRunner(this.lines);

  final List<String> lines;

  @override
  Future<ClaudeCliCommandResult> run(
    String executable,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 5),
  }) async =>
      const ClaudeCliCommandResult(exitCode: 0, stdout: '1.0.0', stderr: '');

  @override
  Future<ClaudeCliProcessSession> start(
    String executable,
    List<String> arguments, {
    required String stdinText,
  }) async {
    final stdoutBytes = Stream<List<int>>.fromIterable(
      lines.map((l) => utf8.encode('$l\n')),
    );
    return _FakeClaudeCliSession(stdoutBytes);
  }
}

void main() {
  group('AiUsageMetrics & AiModelPricing', () {
    test('calcule tokens/sec, coûts Gemini/Claude et sérialisation JSON', () {
      const gemini = AiUsageMetrics(
        model: 'gemini-2.5-flash',
        inputTokens: 100000,
        cachedInputTokens: 400000,
        outputTokens: 1000,
        thinkingTokens: 500,
        durationMs: 2000,
        ttftMs: 420,
      );

      expect(gemini.totalInputTokens, 500000);
      expect(gemini.totalGeneratedTokens, 1500);
      expect(gemini.tokensPerSecond, closeTo(750.0, 0.01));
      // 100k * 0.30 + 400k * 0.075 + 1500 * 2.50 = (30000 + 30000 + 3750) / 1e6 = 0.06375 USD
      expect(gemini.estimatedCostUsd, closeTo(0.06375, 1e-6));
      expect(
        gemini.estimatedCostEur,
        closeTo(0.06375 * AiModelPricing.usdToEurRate, 1e-6),
      );

      final roundTrip = AiUsageMetrics.fromJson(gemini.toJson());
      expect(roundTrip, gemini);
    });

    test('merge cumule exactement les coûts entre modèles différents', () {
      const first = AiUsageMetrics(
        model: 'gemini-flash-lite-latest',
        inputTokens: 100000,
        outputTokens: 500,
        durationMs: 1000,
      );
      const second = AiUsageMetrics(
        model: 'claude-sonnet-4-6',
        inputTokens: 10000,
        cacheWriteTokens: 2000,
        outputTokens: 1000,
        durationMs: 2000,
      );

      final merged = AiUsageMetrics.sum([first, null, second])!;
      expect(merged.callCount, 2);
      expect(merged.outputTokens, 1500);
      expect(merged.durationMs, 3000);
      expect(merged.tokensPerSecond, closeTo(500.0, 0.01));
      expect(
        merged.estimatedCostUsd,
        closeTo(first.estimatedCostUsd! + second.estimatedCostUsd!, 1e-9),
      );
    });

    test('formate proprement tok/s, durées et montants en €', () {
      expect(AiModelPricing.formatTokensPerSecond(74.4), '74 tok/s');
      expect(AiModelPricing.formatTokensPerSecond(8.46), '8,5 tok/s');
      expect(AiModelPricing.formatResponseDuration(0), '0 s');
      expect(AiModelPricing.formatResponseDuration(42), '<0,1 s');
      expect(AiModelPricing.formatResponseDuration(840), '0,8 s');
      expect(AiModelPricing.formatResponseDuration(4000), '4,0 s');
      expect(AiModelPricing.formatResponseDuration(12340), '12,3 s');
      expect(AiModelPricing.formatResponseDuration(59949), '59,9 s');
      expect(AiModelPricing.formatResponseDuration(59950), '1m 00s');
      expect(AiModelPricing.formatResponseDuration(75000), '1m 15s');
      expect(AiModelPricing.formatResponseDuration(125600), '2m 06s');
      expect(AiModelPricing.formatDurationMs(420), '420 ms');
      expect(AiModelPricing.formatDurationMs(4000), '4,0 s');
      expect(AiModelPricing.formatDurationMs(75000), '1m 15s');
      expect(AiModelPricing.formatCostEur(0.00005), '<0,0001 €');
      expect(AiModelPricing.formatCostEur(0.0018), '~0,0018 €');
      expect(AiModelPricing.formatCostEur(0.0244), '~0,024 €');
      expect(AiModelPricing.formatCostEur(0.426), '~0,43 €');
    });
  });

  group('Émission de usage sur GeminiStreamEvent', () {
    test('GeminiRestClient émet AiUsageMetrics sur isDone', () async {
      final sseBody = [
        'data: ${jsonEncode({
          'modelVersion': 'gemini-2.5-flash',
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '{"message":"ok"}'},
                ],
              },
              'finishReason': 'STOP',
            },
          ],
          'usageMetadata': {
            'promptTokenCount': 1200,
            'cachedContentTokenCount': 800,
            'candidatesTokenCount': 150,
            'thoughtsTokenCount': 50,
            'totalTokenCount': 1400,
          },
        })}\n\n',
      ].join();

      final client = GeminiRestClient(
        transport: _FakeTransport(
          onPostSse: (_) async => GeminiHttpStreamResponse(
            statusCode: 200,
            byteStream: Stream<List<int>>.value(utf8.encode(sseBody)),
          ),
        ),
        apiKeyResolver: () async => 'test-key',
      );

      final events = await client
          .streamGenerate('Bonjour', apiKey: 'test-key')
          .toList();
      final delta = events.first;
      expect(delta.isDone, isFalse);
      expect(delta.liveUsage, isNotNull);
      expect(delta.liveUsage!.outputTokens, 150);
      expect(delta.liveUsage!.thinkingTokens, 50);
      final done = events.last;
      expect(done.isDone, isTrue);
      expect(done.usage, isNotNull);
      expect(done.usage!.model, 'gemini-2.5-flash');
      expect(done.usage!.inputTokens, 400);
      expect(done.usage!.cachedInputTokens, 800);
      expect(done.usage!.outputTokens, 150);
      expect(done.usage!.thinkingTokens, 50);
    });

    test('ClaudeRestClient émet AiUsageMetrics sur isDone', () async {
      final sseBody = [
        'event: message_start\n',
        'data: ${jsonEncode({
          'type': 'message_start',
          'message': {
            'model': 'claude-sonnet-4-6',
            'usage': {
              'input_tokens': 500,
              'cache_read_input_tokens': 2000,
              'cache_creation_input_tokens': 300,
              'output_tokens': 1,
            },
          },
        })}\n\n',
        'event: content_block_start\n',
        'data: ${jsonEncode({
          'type': 'content_block_start',
          'index': 0,
          'content_block': {'type': 'text', 'text': 'Salut'},
        })}\n\n',
        'event: message_delta\n',
        'data: ${jsonEncode({
          'type': 'message_delta',
          'usage': {'output_tokens': 240},
        })}\n\n',
      ].join();

      final client = ClaudeRestClient(
        transport: _FakeTransport(
          onPostSse: (_) async => GeminiHttpStreamResponse(
            statusCode: 200,
            byteStream: Stream<List<int>>.value(utf8.encode(sseBody)),
          ),
        ),
        apiKeyResolver: () async => 'test-claude-key',
      );

      final events = await client
          .streamGenerate('Bonjour', apiKey: 'test-claude-key')
          .toList();
      final delta = events.first;
      expect(delta.isDone, isFalse);
      expect(delta.liveUsage, isNotNull);
      expect(delta.liveUsage!.inputTokens, 500);
      expect(delta.liveUsage!.cachedInputTokens, 2000);
      final done = events.last;
      expect(done.isDone, isTrue);
      expect(done.usage, isNotNull);
      expect(done.usage!.model, 'claude-sonnet-4-6');
      expect(done.usage!.inputTokens, 500);
      expect(done.usage!.cachedInputTokens, 2000);
      expect(done.usage!.cacheWriteTokens, 300);
      expect(done.usage!.outputTokens, 240);
    });

    test('ClaudeCliClient émet AiUsageMetrics avec total_cost_usd', () async {
      final runner = _FakeClaudeCliRunner([
        jsonEncode({
          'type': 'stream_event',
          'event': {
            'type': 'content_block_delta',
            'delta': {'type': 'text_delta', 'text': 'Bonjour'},
          },
        }),
        jsonEncode({
          'type': 'result',
          'is_error': false,
          'result': 'Bonjour',
          'total_cost_usd': 0.0125,
          'usage': {
            'input_tokens': 1000,
            'cache_read_input_tokens': 4000,
            'output_tokens': 200,
          },
        }),
      ]);

      final client = ClaudeCliClient(processRunner: runner);
      final events = await client.streamGenerate('Test').toList();
      final done = events.last;
      expect(done.isDone, isTrue);
      expect(done.usage, isNotNull);
      expect(done.usage!.inputTokens, 1000);
      expect(done.usage!.cachedInputTokens, 4000);
      expect(done.usage!.outputTokens, 200);
      expect(done.usage!.reportedCostUsd, closeTo(0.0125, 1e-6));
    });
  });

  group('Widgets AiMessageUsageBadge & AiConversationCostBadge', () {
    testWidgets(
      'affiche tok/s, durée (s et min/s) par message et cumul € de conversation',
      (tester) async {
        const m1 = AiUsageMetrics(
          model: 'gemini-2.5-flash',
          inputTokens: 10000,
          outputTokens: 300,
          durationMs: 4000,
        );
        const m2 = AiUsageMetrics(
          model: 'claude-sonnet-4-6',
          inputTokens: 5000,
          outputTokens: 3000,
          durationMs: 75000,
        );
        const durationOnly = AiUsageMetrics(
          model: 'local-llama',
          durationMs: 2600,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: const [
                  AiMessageUsageBadge(usage: m1),
                  AiMessageUsageBadge(usage: m2),
                  AiMessageUsageBadge(usage: durationOnly),
                  AiMessageUsageBadge(usage: null, fallbackDurationMs: 65000),
                  AiConversationCostBadge(usages: [m1, null, m2]),
                  AiConversationCostBadge(
                    key: ValueKey('duration-only-conv-cost'),
                    usages: [durationOnly],
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.textContaining('75 tok/s · 4,0 s'), findsOneWidget);
        expect(find.textContaining('40 tok/s · 1m 15s'), findsOneWidget);
        expect(find.text('2,6 s'), findsOneWidget);
        expect(find.text('1m 05s'), findsOneWidget);
        expect(find.textContaining('Conv. ~'), findsOneWidget);
        expect(find.textContaining('€'), findsNWidgets(3));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('duration-only-conv-cost')),
            matching: find.byType(Text),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'VibeMessageBubble affiche la durée pour une réponse et pour la rédaction de questions',
      (tester) async {
        final responseMsg = const VibeChatMessage(
          text: 'Écran généré.',
          isUser: false,
          usage: AiUsageMetrics(
            model: 'gemini-2.5-flash',
            inputTokens: 10000,
            outputTokens: 450,
            durationMs: 6000,
          ),
        );
        final questionMsg = VibeChatMessage(
          text: 'Quelques questions pour préciser le besoin :',
          isUser: false,
          askUser: VibeAskUserRequest(
            questions: [
              VibeAskUserQuestion(
                id: 'q1',
                title: 'Quel style visuel souhaitez-vous ?',
                type: VibeAskUserFieldType.single,
                options: const ['Clair', 'Sombre'],
              ),
            ],
          ),
          generationDurationMs: 75000,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    VibeMessageBubble(message: responseMsg),
                    VibeMessageBubble(message: questionMsg),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.textContaining('75 tok/s · 6,0 s'), findsOneWidget);
        expect(find.text('1m 15s'), findsOneWidget);
      },
    );

    testWidgets(
      'AiLiveUsageBadge fait évoluer en temps réel durée, tok/s (estimé puis exact) et coût €',
      (tester) async {
        final start = DateTime(2026, 12, 5, 10, 0, 0);
        var now = start;
        var streamedChars = 0;
        AiUsageMetrics? liveUsage;
        late StateSetter refresh;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  refresh = setState;
                  return AiLiveUsageBadge(
                    startedAt: start,
                    usage: liveUsage,
                    streamedCharCount: streamedChars,
                    enableLiveTicker: true,
                    tickInterval: const Duration(milliseconds: 200),
                    clock: () => now,
                  );
                },
              ),
            ),
          ),
        );

        expect(find.text('0 s'), findsOneWidget);

        // Avance l'horloge et les caractères reçus (estimation ~tok/s avant retour fournisseur).
        now = start.add(const Duration(seconds: 2));
        refresh(() => streamedChars = 400); // ~100 tokens sur 2 s => ~50 tok/s
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('~50 tok/s · 2,0 s'), findsOneWidget);

        // Le fournisseur envoie des métriques exactes (ex. Gemini) et on dépasse 1 minute.
        now = start.add(const Duration(seconds: 75));
        refresh(() {
          liveUsage = const AiUsageMetrics(
            model: 'gemini-2.5-flash',
            inputTokens: 10000,
            outputTokens: 3000,
            durationMs: 75000,
          );
        });
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.textContaining('40 tok/s · 1m 15s · ~'), findsOneWidget);
        expect(find.textContaining('€'), findsOneWidget);

        // Vérifie que VibeStreamingAssistantBubble intègre bien le badge temps réel.
        final snapshot = ValueNotifier<VibeStreamSnapshot?>(
          VibeStreamSnapshot(
            message: 'Construction en cours',
            receivedChars: 400,
            startedAt: start,
            liveUsage: liveUsage,
          ),
        );
        addTearDown(snapshot.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: VibeStreamingAssistantBubble(snapshot: snapshot),
            ),
          ),
        );
        expect(
          find.byKey(const ValueKey('vibe-chat-live-usage')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'VibeMessageBubble et VibeStreamingAssistantBubble placent les traces outils et le statut/Annuler après le texte',
      (tester) async {
        final trace = VibeToolTrace(
          name: 'get_component_geometry',
          summary: '2 composants inspectés',
        );
        final msg = VibeChatMessage(
          text: 'Mise en page mise à jour.',
          isUser: false,
          toolTraces: <VibeToolTrace>[trace],
        );
        final snapshot = ValueNotifier<VibeStreamSnapshot?>(
          VibeStreamSnapshot(
            message: 'Texte partiel de réponse.',
            isMessageComplete: true,
            hasAskUserObject: true,
            toolTraces: <VibeToolTrace>[trace],
          ),
        );
        addTearDown(snapshot.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VibeMessageBubble(message: msg),
                    VibeStreamingAssistantBubble(
                      snapshot: snapshot,
                      onCancel: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        final msgTextY = tester
            .getTopLeft(find.text('Mise en page mise à jour.'))
            .dy;
        final msgToolsY = tester
            .getTopLeft(find.byKey(const ValueKey('vibe-message-tools-section')))
            .dy;
        expect(msgToolsY, greaterThan(msgTextY));

        final streamTextY = tester
            .getTopLeft(find.text('Texte partiel de réponse.'))
            .dy;
        final streamToolY = tester
            .getTopLeft(find.text('get_component_geometry'))
            .dy;
        final streamStatusY = tester
            .getTopLeft(find.text('Préparation des questions…'))
            .dy;
        final streamCancelY = tester
            .getTopLeft(
              find.byKey(const ValueKey('vibe-chat-streaming-cancel')),
            )
            .dy;

        expect(streamToolY, greaterThan(streamTextY));
        expect(streamStatusY, greaterThan(streamToolY));
        expect(streamCancelY, greaterThan(streamStatusY));
      },
    );
  });
}
