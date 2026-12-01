import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';

class _RecordedClaudeCall {
  const _RecordedClaudeCall({
    required this.uri,
    required this.headers,
    required this.body,
  });

  final Uri uri;
  final Map<String, String> headers;
  final Map<String, Object?> body;
}

class _FakeClaudeHttpTransport extends GeminiHttpTransport {
  _FakeClaudeHttpTransport({required this.onPostSseStream});

  final Future<GeminiHttpStreamResponse> Function(_RecordedClaudeCall call)
  onPostSseStream;

  final List<_RecordedClaudeCall> sseCalls = <_RecordedClaudeCall>[];
  final List<Uri> warmUpCalls = <Uri>[];

  @override
  Future<GeminiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) {
    throw StateError('Unexpected postJson call to $uri');
  }

  @override
  Future<GeminiHttpStreamResponse> postSseStream(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) {
    final recorded = _RecordedClaudeCall(
      uri: uri,
      headers: Map<String, String>.unmodifiable(headers),
      body: jsonDecode(jsonEncode(body)) as Map<String, Object?>,
    );
    sseCalls.add(recorded);
    return onPostSseStream(recorded);
  }

  @override
  Future<void> warmUp(Uri uri) async {
    warmUpCalls.add(uri);
  }
}

GeminiHttpStreamResponse _anthropicSseLines(List<Map<String, Object?>> events) {
  final lines = <String>[];
  for (final ev in events) {
    lines.add('event: ${ev['type']}');
    lines.add('data: ${jsonEncode(ev)}');
    lines.add('');
  }
  return GeminiHttpStreamResponse.fromLines(lines);
}

void main() {
  tearDown(() {
    resetClaudeApiKeyCache();
    resetClaudeFallbackApiKey();
    dotenv.clean();
  });

  group('ClaudeRestClient', () {
    test(
      'streame les deltas texte Anthropic, active cache_control et signale usedContextCache sur cache_read_input_tokens',
      () async {
        final largeGuide = 'G' * 5000;
        final transport = _FakeClaudeHttpTransport(
          onPostSseStream: (call) async {
            expect(
              call.uri.toString(),
              'https://api.anthropic.com/v1/messages',
            );
            expect(call.headers['x-api-key'], 'sk-ant-test-key');
            expect(
              call.headers['anthropic-version'],
              ClaudeRestClient.anthropicApiVersion,
            );
            expect(call.body['model'], 'claude-sonnet-4-6');
            expect(call.body['stream'], isTrue);
            final system = call.body['system'] as List;
            expect(system.length, greaterThanOrEqualTo(2));
            expect(
              (system[1] as Map)['cache_control'],
              {'type': 'ephemeral'},
            );

            return _anthropicSseLines([
              {
                'type': 'message_start',
                'message': {
                  'usage': {
                    'input_tokens': 100,
                    'cache_read_input_tokens': 1200,
                  },
                },
              },
              {
                'type': 'content_block_start',
                'index': 0,
                'content_block': {'type': 'text', 'text': ''},
              },
              {
                'type': 'content_block_delta',
                'index': 0,
                'delta': {'type': 'text_delta', 'text': '{"message":"Bon'},
              },
              {
                'type': 'content_block_delta',
                'index': 0,
                'delta': {'type': 'text_delta', 'text': 'jour"}'},
              },
              {'type': 'content_block_stop', 'index': 0},
              {'type': 'message_stop'},
            ]);
          },
        );

        final client = ClaudeRestClient(
          transport: transport,
          apiKeyResolver: () async => 'sk-ant-test-key',
        );

        final events = await client
            .streamGenerate(
              'Salut',
              systemInstruction: 'Règles',
              staticGuide: largeGuide,
            )
            .toList();

        expect(events, hasLength(3));
        expect(events[0].deltaText, '{"message":"Bon');
        expect(events[1].deltaText, 'jour"}');
        expect(events.last.isDone, isTrue);
        expect(events.last.usedContextCache, isTrue);
        expect(events.last.accumulatedText, '{"message":"Bonjour"}');
      },
    );

    test(
      'reconstruit tool_use en VibeToolCall et convertit conversationContents Gemini vers tool_result Anthropic',
      () async {
        const toolDecl = VibeToolDeclaration(
          name: 'get_spec_summary',
          description: 'Lit le résumé du projet',
          parametersSchema: <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{},
          },
        );

        var round = 0;
        final transport = _FakeClaudeHttpTransport(
          onPostSseStream: (call) async {
            round++;
            if (round == 1) {
              expect(call.body['tools'], isNotEmpty);
              return _anthropicSseLines([
                {'type': 'message_start', 'message': {'usage': {}}},
                {
                  'type': 'content_block_start',
                  'index': 0,
                  'content_block': {
                    'type': 'tool_use',
                    'id': 'toolu_01ABC',
                    'name': 'get_spec_summary',
                    'input': <String, Object?>{},
                  },
                },
                {
                  'type': 'content_block_delta',
                  'index': 0,
                  'delta': {
                    'type': 'input_json_delta',
                    'partial_json': '{"scope":',
                  },
                },
                {
                  'type': 'content_block_delta',
                  'index': 0,
                  'delta': {
                    'type': 'input_json_delta',
                    'partial_json': '"vision"}',
                  },
                },
                {'type': 'content_block_stop', 'index': 0},
                {'type': 'message_stop'},
              ]);
            }

            final messages = call.body['messages'] as List;
            expect(messages, hasLength(3));
            final assistantContent = (messages[1] as Map)['content'] as List;
            expect((assistantContent.first as Map)['type'], 'tool_use');
            expect((assistantContent.first as Map)['id'], 'toolu_01ABC');
            final toolResultContent = (messages[2] as Map)['content'] as List;
            expect((toolResultContent.first as Map)['type'], 'tool_result');
            expect(
              (toolResultContent.first as Map)['tool_use_id'],
              'toolu_01ABC',
            );

            return _anthropicSseLines([
              {'type': 'message_start', 'message': {'usage': {}}},
              {
                'type': 'content_block_start',
                'index': 0,
                'content_block': {'type': 'text', 'text': ''},
              },
              {
                'type': 'content_block_delta',
                'index': 0,
                'delta': {'type': 'text_delta', 'text': '{"message":"Fait"}'},
              },
              {'type': 'content_block_stop', 'index': 0},
              {'type': 'message_stop'},
            ]);
          },
        );

        final client = ClaudeRestClient(
          transport: transport,
          apiKeyResolver: () async => 'sk-ant-test-key',
        );

        final firstEvents = await client
            .streamGenerate('Analyse', tools: const [toolDecl])
            .toList();
        final calls = firstEvents.last.functionCalls;
        expect(calls, hasLength(1));
        expect(calls.first.id, 'toolu_01ABC');
        expect(calls.first.name, 'get_spec_summary');
        expect(calls.first.arguments, {'scope': 'vision'});

        final conversationContents = <Map<String, Object?>>[
          {
            'role': 'user',
            'parts': [
              {'text': 'Analyse'},
            ],
          },
          {
            'role': 'model',
            'parts': firstEvents.last.rawModelParts,
          },
          {
            'role': 'user',
            'parts': [
              {
                'functionResponse': {
                  'name': 'get_spec_summary',
                  'response': {'ok': true, 'title': 'SurfFile'},
                },
              },
            ],
          },
        ];

        final secondEvents = await client
            .streamGenerate(
              'Suite',
              conversationContents: conversationContents,
              tools: const [toolDecl],
            )
            .toList();
        expect(secondEvents.last.accumulatedText, '{"message":"Fait"}');
      },
    );

    test(
      'bascule automatiquement sur la clé de repli Anthropic en cas d\'erreur 401/429',
      () async {
        final transport = _FakeClaudeHttpTransport(
          onPostSseStream: (call) async {
            if (call.headers['x-api-key'] == 'sk-ant-bad-env') {
              return GeminiHttpStreamResponse.fromString(
                '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}',
                statusCode: 401,
              );
            }
            expect(call.headers['x-api-key'], 'sk-ant-fallback-ok');
            return _anthropicSseLines([
              {'type': 'message_start', 'message': {'usage': {}}},
              {
                'type': 'content_block_start',
                'index': 0,
                'content_block': {'type': 'text', 'text': ''},
              },
              {
                'type': 'content_block_delta',
                'index': 0,
                'delta': {'type': 'text_delta', 'text': '{"message":"OK"}'},
              },
              {'type': 'content_block_stop', 'index': 0},
              {'type': 'message_stop'},
            ]);
          },
        );

        final client = ClaudeRestClient(
          transport: transport,
          apiKeyResolver: () async => 'sk-ant-bad-env',
          fallbackApiKeyResolver: () async => 'sk-ant-fallback-ok',
        );

        final text = await client.generate('Test fallback');
        expect(text, '{"message":"OK"}');
        expect(transport.sseCalls, hasLength(2));
        expect(client.isApiKeyMarkedFailed('sk-ant-bad-env'), isTrue);
      },
    );
  });
}
