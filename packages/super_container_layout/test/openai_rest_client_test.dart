import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';

class _RecordedOpenAiCall {
  const _RecordedOpenAiCall({
    required this.uri,
    required this.headers,
    required this.body,
  });

  final Uri uri;
  final Map<String, String> headers;
  final Map<String, Object?> body;
}

class _RecordedOpenAiGetCall {
  const _RecordedOpenAiGetCall({required this.uri, required this.headers});

  final Uri uri;
  final Map<String, String> headers;
}

class _FakeOpenAiHttpTransport extends GeminiHttpTransport {
  _FakeOpenAiHttpTransport({
    required this.onPostSseStream,
    this.onGetJson,
  });

  final Future<GeminiHttpStreamResponse> Function(_RecordedOpenAiCall call)
  onPostSseStream;
  final Future<GeminiHttpResponse> Function(_RecordedOpenAiGetCall call)?
  onGetJson;

  final List<_RecordedOpenAiCall> sseCalls = <_RecordedOpenAiCall>[];
  final List<_RecordedOpenAiGetCall> getCalls = <_RecordedOpenAiGetCall>[];
  final List<Uri> warmUpCalls = <Uri>[];

  @override
  Future<GeminiHttpResponse> getJson(
    Uri uri, {
    required Map<String, String> headers,
    Duration timeout = const Duration(seconds: 8),
  }) {
    final recorded = _RecordedOpenAiGetCall(
      uri: uri,
      headers: Map<String, String>.unmodifiable(headers),
    );
    getCalls.add(recorded);
    if (onGetJson == null) {
      return Future<GeminiHttpResponse>.value(
        const GeminiHttpResponse(statusCode: 200, body: '{"data":[]}'),
      );
    }
    return onGetJson!(recorded);
  }

  @override
  Future<GeminiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) => throw StateError('Unexpected postJson call to $uri');

  @override
  Future<GeminiHttpStreamResponse> postSseStream(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) {
    final recorded = _RecordedOpenAiCall(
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

GeminiHttpStreamResponse _openAiSseLines(List<Map<String, Object?>> chunks) {
  final lines = <String>[
    for (final chunk in chunks) 'data: ${jsonEncode(chunk)}',
    'data: [DONE]',
    '',
  ];
  return GeminiHttpStreamResponse.fromLines(lines);
}

void main() {
  tearDown(() {
    resetOpenAiApiKeyCache();
    resetOpenAiFallbackApiKey();
    OpenAiRestClient.setConfiguredBaseUrl(null);
    OpenAiRestClient.setConfiguredModel(null);
    dotenv.clean();
  });

  group('OpenAiRestClient', () {
    test('normalise correctement les URL OpenAI et dérivés locaux (llama.cpp, Ollama)', () {
      expect(
        OpenAiRestClient.normalizeBaseUrl(''),
        'https://api.openai.com/v1',
      );
      expect(
        OpenAiRestClient.normalizeBaseUrl('http://127.0.0.1:8080'),
        'http://127.0.0.1:8080/v1',
      );
      expect(
        OpenAiRestClient.normalizeBaseUrl('http://127.0.0.1:8080/v1/'),
        'http://127.0.0.1:8080/v1',
      );
      expect(
        OpenAiRestClient.normalizeBaseUrl(
          'http://127.0.0.1:8080/v1/chat/completions',
        ),
        'http://127.0.0.1:8080/v1',
      );
      expect(
        OpenAiRestClient.normalizeBaseUrl('localhost:11434'),
        'http://localhost:11434/v1',
      );
      expect(
        OpenAiRestClient.normalizeBaseUrl('https://openrouter.ai/api/v1'),
        'https://openrouter.ai/api/v1',
      );
      expect(
        OpenAiRestClient.isOfficialOpenAiEndpoint('https://api.openai.com/v1'),
        isTrue,
      );
      expect(
        OpenAiRestClient.isOfficialOpenAiEndpoint('http://127.0.0.1:8080/v1'),
        isFalse,
      );
    });

    test(
      'streame OpenAI officiel avec Bearer, response_format JSON et métriques + cache',
      () async {
        final transport = _FakeOpenAiHttpTransport(
          onPostSseStream: (call) async {
            expect(
              call.uri.toString(),
              'https://api.openai.com/v1/chat/completions',
            );
            expect(call.headers['authorization'], 'Bearer sk-openai-test');
            expect(call.body['model'], 'gpt-4.1');
            expect(call.body['stream'], isTrue);
            expect(call.body['stream_options'], {'include_usage': true});
            expect(call.body['response_format'], {'type': 'json_object'});

            return _openAiSseLines([
              {
                'model': 'gpt-4.1-2025-04-14',
                'choices': [
                  {
                    'index': 0,
                    'delta': {'content': '{"message":"Bon'},
                  },
                ],
              },
              {
                'model': 'gpt-4.1-2025-04-14',
                'choices': [
                  {
                    'index': 0,
                    'delta': {'content': 'jour"}'},
                  },
                ],
              },
              {
                'model': 'gpt-4.1-2025-04-14',
                'choices': <Object?>[],
                'usage': {
                  'prompt_tokens': 1000,
                  'completion_tokens': 200,
                  'prompt_tokens_details': {'cached_tokens': 600},
                },
              },
            ]);
          },
        );

        final client = OpenAiRestClient(
          transport: transport,
          apiKeyResolver: () async => 'sk-openai-test',
        );

        final events = await client
            .streamGenerate(
              'Salut',
              systemInstruction: 'Règles',
              staticGuide: 'Guide',
            )
            .toList();

        expect(events, hasLength(3));
        expect(events[0].deltaText, '{"message":"Bon');
        expect(events[1].deltaText, 'jour"}');
        expect(events.last.isDone, isTrue);
        expect(events.last.usedContextCache, isTrue);
        expect(events.last.accumulatedText, '{"message":"Bonjour"}');
        expect(events.last.usage?.model, 'gpt-4.1-2025-04-14');
        expect(events.last.usage?.inputTokens, 400);
        expect(events.last.usage?.cachedInputTokens, 600);
        expect(events.last.usage?.outputTokens, 200);
        expect(events.last.usage?.estimatedCostUsd, greaterThan(0));
      },
    );

    test(
      'fonctionne sans clé API avec llama.cpp, découvre /models, ignore reasoning_content et replie stream_options',
      () async {
        var attempt = 0;
        final transport = _FakeOpenAiHttpTransport(
          onGetJson: (call) async {
            expect(call.uri.toString(), 'http://127.0.0.1:8080/v1/models');
            expect(call.headers.containsKey('authorization'), isFalse);
            return const GeminiHttpResponse(
              statusCode: 200,
              body: '{"data":[{"id":"qwen3-32b-q4_k_m"}]}',
            );
          },
          onPostSseStream: (call) async {
            attempt++;
            expect(
              call.uri.toString(),
              'http://127.0.0.1:8080/v1/chat/completions',
            );
            expect(call.headers.containsKey('authorization'), isFalse);
            expect(call.body['model'], 'qwen3-32b-q4_k_m');

            if (attempt == 1) {
              expect(call.body.containsKey('stream_options'), isTrue);
              return GeminiHttpStreamResponse.fromString(
                '{"error":{"message":"Unsupported parameter: stream_options"}}',
                statusCode: 400,
              );
            }

            expect(call.body.containsKey('stream_options'), isFalse);
            return _openAiSseLines([
              {
                'model': 'qwen3-32b-q4_k_m',
                'choices': [
                  {
                    'index': 0,
                    'delta': {'reasoning_content': 'Je réfléchis...'},
                  },
                ],
              },
              {
                'model': 'qwen3-32b-q4_k_m',
                'choices': [
                  {
                    'index': 0,
                    'delta': {'content': '{"message":"Llama OK"}'},
                  },
                ],
                'timings': {
                  'prompt_n': 320,
                  'cache_n': 120,
                  'predicted_n': 48,
                },
              },
            ]);
          },
        );

        final client = OpenAiRestClient(
          transport: transport,
          baseUrlOverride: 'http://127.0.0.1:8080',
          apiKeyResolver: () async => 'sk-should-not-leak-to-local',
          fallbackApiKeyResolver: () async => '',
        );

        final events = await client.streamGenerate('Teste llama.cpp').toList();

        expect(attempt, 2);
        expect(events.last.isDone, isTrue);
        expect(events.last.accumulatedText, '{"message":"Llama OK"}');
        expect(events.last.usedContextCache, isTrue);
        expect(events.last.usage?.inputTokens, 320);
        expect(events.last.usage?.cachedInputTokens, 120);
        expect(events.last.usage?.outputTokens, 48);
        // Modèle local inconnu -> pas de coût € fictif.
        expect(events.last.usage?.estimatedCostUsd, isNull);
      },
    );

    test(
      'reconstruit tool_calls OpenAI en VibeToolCall et convertit conversationContents vers role: tool',
      () async {
        const toolDecl = VibeToolDeclaration(
          name: 'get_spec_summary',
          description: 'Lit le résumé du projet',
          parametersSchema: <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{
              'section': <String, Object?>{'type': 'string'},
            },
          },
        );

        var round = 0;
        final transport = _FakeOpenAiHttpTransport(
          onPostSseStream: (call) async {
            round++;
            if (round == 1) {
              final tools = call.body['tools'] as List;
              expect(tools, hasLength(1));
              expect((tools.first as Map)['type'], 'function');
              return _openAiSseLines([
                {
                  'model': 'gpt-4.1',
                  'choices': [
                    {
                      'index': 0,
                      'delta': {
                        'tool_calls': [
                          {
                            'index': 0,
                            'id': 'call_abc123',
                            'type': 'function',
                            'function': {
                              'name': 'get_spec_summary',
                              'arguments': '{"sec',
                            },
                          },
                        ],
                      },
                    },
                  ],
                },
                {
                  'model': 'gpt-4.1',
                  'choices': [
                    {
                      'index': 0,
                      'delta': {
                        'tool_calls': [
                          {
                            'index': 0,
                            'function': {'arguments': 'tion":"vision"}'},
                          },
                        ],
                      },
                    },
                  ],
                },
              ]);
            }

            // Second tour : vérifie la conversion assistant.tool_calls + role: tool.
            final messages = (call.body['messages'] as List)
                .cast<Map<String, dynamic>>();
            final assistantMsg = messages.firstWhere(
              (m) => m['role'] == 'assistant',
            );
            final toolCalls = (assistantMsg['tool_calls'] as List)
                .cast<Map<String, dynamic>>();
            expect(toolCalls.first['id'], 'call_abc123');
            expect(
              (toolCalls.first['function'] as Map)['name'],
              'get_spec_summary',
            );

            final toolMsg = messages.firstWhere((m) => m['role'] == 'tool');
            expect(toolMsg['tool_call_id'], 'call_abc123');
            expect(toolMsg['content'], contains('Projet Alpha'));

            return _openAiSseLines([
              {
                'model': 'gpt-4.1',
                'choices': [
                  {
                    'index': 0,
                    'delta': {'content': '{"message":"Synthèse OK"}'},
                  },
                ],
              },
            ]);
          },
        );

        final client = OpenAiRestClient(
          transport: transport,
          apiKeyResolver: () async => 'sk-openai-tools',
        );

        final firstEvents = await client
            .streamGenerate('Analyse', tools: const [toolDecl])
            .toList();
        expect(firstEvents.last.functionCalls, hasLength(1));
        expect(firstEvents.last.functionCalls.first.id, 'call_abc123');
        expect(firstEvents.last.functionCalls.first.name, 'get_spec_summary');
        expect(firstEvents.last.functionCalls.first.arguments, {
          'section': 'vision',
        });

        final secondEvents = await client
            .streamGenerate(
              'Analyse',
              conversationContents: <Map<String, Object?>>[
                <String, Object?>{
                  'role': 'user',
                  'parts': <Map<String, Object?>>[
                    <String, Object?>{'text': 'Analyse'},
                  ],
                },
                <String, Object?>{
                  'role': 'model',
                  'parts': firstEvents.last.rawModelParts,
                },
                <String, Object?>{
                  'role': 'user',
                  'parts': <Map<String, Object?>>[
                    <String, Object?>{
                      'functionResponse': <String, Object?>{
                        'name': 'get_spec_summary',
                        'response': <String, Object?>{
                          'ok': true,
                          'title': 'Projet Alpha',
                        },
                      },
                    },
                  ],
                },
              ],
            )
            .toList();

        expect(secondEvents.last.accumulatedText, '{"message":"Synthèse OK"}');
      },
    );

    test(
      'bascule automatiquement sur la clé de repli OpenAI en cas de HTTP 401',
      () async {
        final seenAuths = <String>[];
        final transport = _FakeOpenAiHttpTransport(
          onPostSseStream: (call) async {
            final auth = call.headers['authorization'] ?? '';
            seenAuths.add(auth);
            if (auth == 'Bearer sk-bad') {
              return GeminiHttpStreamResponse.fromString(
                '{"error":{"message":"Incorrect API key"}}',
                statusCode: 401,
              );
            }
            return _openAiSseLines([
              {
                'model': 'gpt-4.1',
                'choices': [
                  {
                    'index': 0,
                    'delta': {'content': '{"message":"Fallback OK"}'},
                  },
                ],
              },
            ]);
          },
        );

        final client = OpenAiRestClient(
          transport: transport,
          apiKeyResolver: () async => 'sk-bad',
          fallbackApiKeyResolver: () async => 'sk-good-fallback',
        );

        final events = await client.streamGenerate('Bonjour').toList();
        expect(seenAuths, ['Bearer sk-bad', 'Bearer sk-good-fallback']);
        expect(client.isApiKeyMarkedFailed('sk-bad'), isTrue);
        expect(events.last.accumulatedText, '{"message":"Fallback OK"}');
      },
    );

    test('testConnection liste les modèles exposés par un serveur compatible', () async {
      final transport = _FakeOpenAiHttpTransport(
        onPostSseStream: (_) => throw UnimplementedError(),
        onGetJson: (call) async {
          expect(call.uri.toString(), 'http://127.0.0.1:8080/v1/models');
          return const GeminiHttpResponse(
            statusCode: 200,
            body:
                '{"data":[{"id":"qwen2.5-coder-32b"},{"id":"gemma-3-27b-it"}]}',
          );
        },
      );

      final client = OpenAiRestClient(transport: transport);
      final status = await client.testConnection(
        baseUrlOverride: 'http://127.0.0.1:8080',
        apiKey: '',
      );

      expect(status.isAvailable, isTrue);
      expect(status.baseUrl, 'http://127.0.0.1:8080/v1');
      expect(status.models, ['qwen2.5-coder-32b', 'gemma-3-27b-it']);
    });
  });
}
