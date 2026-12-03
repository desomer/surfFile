/// Abstraction d'appel IA pour `super_spec_forge` ([SpecAiService]) et
/// implémentations Gemini SSE ([GeminiSpecAiService]), Claude REST
/// ([ClaudeRestSpecAiService]), Claude Code CLI ([ClaudeCliSpecAiService]) et
/// routeur multi-fournisseur ([RoutingSpecAiService]).
library;

import 'package:super_container_layout/super_container_layout.dart';

import '../models/spec_forge_stage.dart';
import '../services/ai_provider_settings_controller.dart';
import 'spec_app_tools.dart';
import 'spec_stage_agent.dart';

/// Service abstrait d'exécution d'un tour de conversation avec un agent spécialisé.
abstract interface class SpecAiService {
  /// Diffuse en flux SSE la réponse JSON pour l'agent de [stage] (ou une instruction transverse).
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
  });

  /// Préchauffe silencieusement la connexion et le cache pour [stage].
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  });
}

/// Implémentation par défaut appuyée sur `streamGemini` et `warmUpGemini` de `super_container_layout`.
class GeminiSpecAiService implements SpecAiService {
  /// Crée le connecteur Gemini pour `super_spec_forge`.
  const GeminiSpecAiService();

  /// Instruction système par défaut pour l'agent de l'étape [stage].
  static String defaultSystemInstructionFor(SpecForgeStage stage) =>
      SpecStageAgent.forStage(stage).systemInstruction;

  /// Guide statique par défaut (schéma de patch + guide outils) pour l'étape [stage].
  static String defaultStaticGuideFor(SpecForgeStage stage) =>
      '${SpecStageAgent.forStage(stage).patchSchemaGuide}\n\n---\n\n${SpecForgeToolRegistry.toolsGuide()}';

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
    return streamGemini(
      prompt,
      systemInstruction:
          systemInstructionOverride ?? defaultSystemInstructionFor(stage),
      staticGuide: staticGuideOverride ?? defaultStaticGuideFor(stage),
      attachments: attachments,
      speedMode: speedMode,
      tools: tools,
      conversationContents: conversationContents,
      enforceJsonResponse: enforceJsonResponse,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) {
    return warmUpGemini(
      systemInstruction: defaultSystemInstructionFor(stage),
      staticGuide: defaultStaticGuideFor(stage),
      speedMode: speedMode,
      tools: tools,
    );
  }
}

/// Implémentation appuyée sur l'API Messages REST Anthropic (`streamClaude` / `warmUpClaude`).
class ClaudeRestSpecAiService implements SpecAiService {
  /// Crée le connecteur Anthropic Claude REST pour `super_spec_forge`.
  const ClaudeRestSpecAiService({ClaudeRestClient? client})
    : _customClient = client;

  final ClaudeRestClient? _customClient;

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
    final client = _customClient ?? ClaudeRestClient.instance;
    return client.streamGenerate(
      prompt,
      systemInstruction:
          systemInstructionOverride ??
          GeminiSpecAiService.defaultSystemInstructionFor(stage),
      staticGuide:
          staticGuideOverride ??
          GeminiSpecAiService.defaultStaticGuideFor(stage),
      attachments: attachments,
      speedMode: speedMode,
      tools: tools,
      conversationContents: conversationContents,
      enforceJsonResponse: enforceJsonResponse,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) {
    final client = _customClient ?? ClaudeRestClient.instance;
    return client.warmUp(
      systemInstruction: GeminiSpecAiService.defaultSystemInstructionFor(stage),
      staticGuide: GeminiSpecAiService.defaultStaticGuideFor(stage),
      speedMode: speedMode,
      tools: tools,
    );
  }
}

/// Implémentation appuyée sur la CLI locale Claude Code (`claude -p --output-format stream-json`).
class ClaudeCliSpecAiService implements SpecAiService {
  /// Crée le connecteur CLI Claude Code pour `super_spec_forge`.
  const ClaudeCliSpecAiService({ClaudeCliClient? client})
    : _customClient = client;

  final ClaudeCliClient? _customClient;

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
    final client = _customClient ?? ClaudeCliClient.instance;
    return client.streamGenerate(
      prompt,
      systemInstruction:
          systemInstructionOverride ??
          GeminiSpecAiService.defaultSystemInstructionFor(stage),
      staticGuide:
          staticGuideOverride ??
          GeminiSpecAiService.defaultStaticGuideFor(stage),
      attachments: attachments,
      speedMode: speedMode,
      tools: tools,
      enforceJsonResponse: enforceJsonResponse,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

/// Route dynamiquement les appels IA de `super_spec_forge` selon le [SpecAiProvider] actif.
class RoutingSpecAiService implements SpecAiService {
  /// Crée le routeur multi-fournisseur.
  const RoutingSpecAiService({
    required this.providerReader,
    this.audienceDirectiveReader,
    this.geminiService = const GeminiSpecAiService(),
    this.claudeApiService = const ClaudeRestSpecAiService(),
    this.claudeCliService = const ClaudeCliSpecAiService(),
  });

  /// Lit le fournisseur IA actuellement sélectionné.
  final SpecAiProvider Function() providerReader;

  /// Lit optionnellement la directive métier/niveau à injecter dans les prompts
  /// pour calibrer les questions et réponses des chats IA.
  final String Function()? audienceDirectiveReader;

  /// Implémentation Google Gemini REST.
  final SpecAiService geminiService;

  /// Implémentation Anthropic Claude REST.
  final SpecAiService claudeApiService;

  /// Implémentation CLI locale Claude Code.
  final SpecAiService claudeCliService;

  /// Retourne l'implémentation [SpecAiService] associée au fournisseur courant.
  SpecAiService delegateFor(SpecAiProvider provider) => switch (provider) {
    SpecAiProvider.gemini => geminiService,
    SpecAiProvider.claudeApi => claudeApiService,
    SpecAiProvider.claudeCli => claudeCliService,
  };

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
    final audienceDirective = audienceDirectiveReader?.call().trim() ?? '';
    final effectivePrompt = audienceDirective.isEmpty
        ? prompt
        : '$prompt\n\n$audienceDirective';
    return delegateFor(providerReader()).streamTurn(
      stage: stage,
      prompt: effectivePrompt,
      attachments: attachments,
      speedMode: speedMode,
      tools: tools,
      conversationContents: conversationContents,
      enforceJsonResponse: enforceJsonResponse,
      systemInstructionOverride: systemInstructionOverride,
      staticGuideOverride: staticGuideOverride,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) => delegateFor(
    providerReader(),
  ).warmUp(stage, speedMode: speedMode, tools: tools);
}
