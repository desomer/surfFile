import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _RecordingSpecAi implements SpecAiService {
  _RecordingSpecAi(this.tag);

  final String tag;
  int streamCount = 0;
  int warmUpCount = 0;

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
  }) async* {
    streamCount++;
    yield GeminiStreamEvent(
      deltaText: '{"message":"from-$tag"}',
      accumulatedText: '{"message":"from-$tag"}',
      isDone: true,
      usedContextCache: false,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {
    warmUpCount++;
  }
}

class _FakeClaudeHttpTransport extends GeminiHttpTransport {
  @override
  Future<GeminiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) => throw UnimplementedError();

  @override
  Future<GeminiHttpStreamResponse> postSseStream(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) async {
    final ev = [
      'event: message_start',
      'data: ${jsonEncode({'type': 'message_start', 'message': {'usage': {}}})}',
      '',
      'event: content_block_start',
      'data: ${jsonEncode({'type': 'content_block_start', 'index': 0, 'content_block': {'type': 'text', 'text': ''}})}',
      '',
      'event: content_block_delta',
      'data: ${jsonEncode({'type': 'content_block_delta', 'index': 0, 'delta': {'type': 'text_delta', 'text': '{"message":"Claude Vision OK","askUser":null,"specPatch":null}'}})}',
      '',
      'event: content_block_stop',
      'data: ${jsonEncode({'type': 'content_block_stop', 'index': 0})}',
      '',
      'event: message_stop',
      'data: ${jsonEncode({'type': 'message_stop'})}',
      '',
    ];
    return GeminiHttpStreamResponse.fromLines(ev);
  }
}

class _FakeOpenAiHttpTransport extends GeminiHttpTransport {
  @override
  Future<GeminiHttpResponse> getJson(
    Uri uri, {
    required Map<String, String> headers,
    Duration timeout = const Duration(seconds: 8),
  }) async => const GeminiHttpResponse(
    statusCode: 200,
    body: '{"data":[{"id":"qwen2.5-coder-local"}]}',
  );

  @override
  Future<GeminiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) => throw UnimplementedError();

  @override
  Future<GeminiHttpStreamResponse> postSseStream(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) async {
    final ev = [
      'data: ${jsonEncode({
        'model': 'qwen2.5-coder-local',
        'choices': [
          {
            'index': 0,
            'delta': {
              'content': '{"message":"Llama Vision OK","askUser":null,"specPatch":null}',
            },
          },
        ],
      })}',
      'data: [DONE]',
      '',
    ];
    return GeminiHttpStreamResponse.fromLines(ev);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetClaudeApiKeyCache();
    resetClaudeFallbackApiKey();
    resetOpenAiApiKeyCache();
    resetOpenAiFallbackApiKey();
  });

  tearDown(() {
    resetClaudeApiKeyCache();
    resetClaudeFallbackApiKey();
    resetOpenAiApiKeyCache();
    resetOpenAiFallbackApiKey();
    ClaudeCliClient.setConfiguredExecutablePath(null);
    OpenAiRestClient.setConfiguredBaseUrl(null);
    OpenAiRestClient.setConfiguredModel(null);
  });

  test(
    'RoutingSpecAiService route dynamiquement selon SpecAiProvider actif',
    () async {
      final gemini = _RecordingSpecAi('gemini');
      final claudeApi = _RecordingSpecAi('claudeApi');
      final claudeCli = _RecordingSpecAi('claudeCli');
      final openAi = _RecordingSpecAi('openAi');
      var active = SpecAiProvider.gemini;

      final router = RoutingSpecAiService(
        providerReader: () => active,
        geminiService: gemini,
        claudeApiService: claudeApi,
        claudeCliService: claudeCli,
        openAiService: openAi,
      );

      final r1 = await router
          .streamTurn(stage: SpecForgeStage.vision, prompt: 'p1')
          .toList();
      expect(r1.last.accumulatedText, '{"message":"from-gemini"}');
      expect(gemini.streamCount, 1);

      active = SpecAiProvider.claudeApi;
      final r2 = await router
          .streamTurn(stage: SpecForgeStage.vision, prompt: 'p2')
          .toList();
      expect(r2.last.accumulatedText, '{"message":"from-claudeApi"}');
      expect(claudeApi.streamCount, 1);

      active = SpecAiProvider.claudeCli;
      await router.warmUp(SpecForgeStage.vision);
      final r3 = await router
          .streamTurn(stage: SpecForgeStage.vision, prompt: 'p3')
          .toList();
      expect(r3.last.accumulatedText, '{"message":"from-claudeCli"}');
      expect(claudeCli.streamCount, 1);
      expect(claudeCli.warmUpCount, 1);

      active = SpecAiProvider.openAi;
      await router.warmUp(SpecForgeStage.vision);
      final r4 = await router
          .streamTurn(stage: SpecForgeStage.vision, prompt: 'p4')
          .toList();
      expect(r4.last.accumulatedText, '{"message":"from-openAi"}');
      expect(openAi.streamCount, 1);
      expect(openAi.warmUpCount, 1);
    },
  );

  test(
    'SpecAiProviderSettingsController persiste et recharge le fournisseur, le chemin CLI et la config OpenAI/llama.cpp',
    () async {
      final ctrl = SpecAiProviderSettingsController();
      await ctrl.load();
      expect(ctrl.value.provider, SpecAiProvider.gemini);

      ctrl.setProvider(SpecAiProvider.openAi);
      ctrl.setClaudeCliPath('C:\\tools\\claude.cmd');
      ctrl.setOpenAiConfig(
        baseUrl: 'http://127.0.0.1:8080/v1',
        model: 'qwen2.5-coder-32b',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      ctrl.dispose();

      ClaudeCliClient.setConfiguredExecutablePath(null);
      OpenAiRestClient.setConfiguredBaseUrl(null);
      OpenAiRestClient.setConfiguredModel(null);
      final reloaded = SpecAiProviderSettingsController();
      await reloaded.load();
      expect(reloaded.value.provider, SpecAiProvider.openAi);
      expect(reloaded.value.claudeCliPath, 'C:\\tools\\claude.cmd');
      expect(reloaded.value.openAiBaseUrl, 'http://127.0.0.1:8080/v1');
      expect(reloaded.value.openAiModel, 'qwen2.5-coder-32b');
      expect(
        ClaudeCliClient.configuredExecutablePath,
        'C:\\tools\\claude.cmd',
      );
      expect(OpenAiRestClient.configuredBaseUrl, 'http://127.0.0.1:8080/v1');
      expect(OpenAiRestClient.configuredModel, 'qwen2.5-coder-32b');
      reloaded.dispose();
    },
  );

  test(
    'SpecForgeController exécute un tour avec ClaudeRestSpecAiService via RoutingSpecAiService',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_claude_ctrl_');
      addTearDown(() => tempDir.delete(recursive: true));

      final claudeClient = ClaudeRestClient(
        transport: _FakeClaudeHttpTransport(),
        apiKeyResolver: () async => 'sk-ant-test',
      );
      final router = RoutingSpecAiService(
        providerReader: () => SpecAiProvider.claudeApi,
        claudeApiService: ClaudeRestSpecAiService(client: claudeClient),
      );
      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
        aiService: router,
        initialAiProvider: SpecAiProvider.claudeApi,
      );
      addTearDown(controller.dispose);

      await controller.initialize(restoreLastProject: false);
      await controller.createProjectFromIdea(
        idea: 'App de gestion de stock',
        autoKickoff: false,
      );
      await controller.sendUserMessage('Précise la vision');

      final msgs = controller.project!
          .stageStateFor(SpecForgeStage.vision)
          .messages;
      expect(msgs.any((m) => !m.isUser && m.text == 'Claude Vision OK'), isTrue);
    },
  );

  test(
    'SpecForgeController exécute un tour avec OpenAiRestSpecAiService vers llama.cpp local sans clé API',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_openai_ctrl_');
      addTearDown(() => tempDir.delete(recursive: true));

      final openAiClient = OpenAiRestClient(
        transport: _FakeOpenAiHttpTransport(),
        baseUrlOverride: OpenAiRestClient.defaultLlamaCppBaseUrl,
        apiKeyResolver: () async => '',
        fallbackApiKeyResolver: () async => '',
      );
      final router = RoutingSpecAiService(
        providerReader: () => SpecAiProvider.openAi,
        openAiService: OpenAiRestSpecAiService(client: openAiClient),
      );
      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
        aiService: router,
        initialAiProvider: SpecAiProvider.openAi,
      );
      addTearDown(controller.dispose);

      await controller.initialize(restoreLastProject: false);
      await controller.createProjectFromIdea(
        idea: 'App de gestion de stock locale',
        autoKickoff: false,
      );
      await controller.sendUserMessage('Précise la vision');

      final msgs = controller.project!
          .stageStateFor(SpecForgeStage.vision)
          .messages;
      expect(msgs.any((m) => !m.isUser && m.text == 'Llama Vision OK'), isTrue);
    },
  );
}
