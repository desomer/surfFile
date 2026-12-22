/// Panneau de conversation et de suggestions actionnables de l'assistant IA
/// Backend ([BackendAiChatPane], [BackendChatMessageEntry]).
///
/// Gère l'historique sérialisable des tours (`BackendWorkspaceStore.saveAssistantChat`),
/// la sélection du mode de tâche ([BackendAiTaskKind]), le streaming temps réel
/// via [BackendEditorAiService.streamAssistantTurn] analysé par
/// [BackendAiResponseParser.parse], l'annulation coopérative du flux et
/// l'application en un clic des artefacts générés ([BackendAiSuggestion]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:uuid/uuid.dart';

import '../../ai/backend_ai_tools.dart';
import '../../ai/backend_editor_ai_service.dart';
import '../../models/backend_domain_project.dart';
import '../../models/json_value_utils.dart';

const Uuid _chatUuid = Uuid();

/// Entrée immuable d'un message de conversation persisté dans `chats/assistant.json`
/// via `BackendWorkspaceStore.saveAssistantChat`.
@immutable
class BackendChatMessageEntry {
  /// Crée une entrée de message de conversation IA immuable.
  BackendChatMessageEntry({
    required this.id,
    required this.role,
    required this.content,
    DateTime? createdAt,
    this.taskKind = BackendAiTaskKind.generalAssistant,
    List<BackendAiSuggestion> suggestions = const <BackendAiSuggestion>[],
    List<VibeToolTrace> toolTraces = const <VibeToolTrace>[],
    this.isError = false,
    this.usage,
  }) : createdAt = (createdAt ?? DateTime.now()).toUtc(),
       suggestions = List<BackendAiSuggestion>.unmodifiable(suggestions),
       toolTraces = List<VibeToolTrace>.unmodifiable(toolTraces);

  /// Rôles autorisés pour un message de conversation.
  static const Set<String> allowedRoles = <String>{'user', 'assistant'};

  /// Identifiant unique du message.
  final String id;

  /// Rôle de l'émetteur (`'user'` ou `'assistant'`).
  final String role;

  /// Contenu textuel ou Markdown du message.
  final String content;

  /// Date UTC de création du message.
  final DateTime createdAt;

  /// Catégorie de tâche active lors de ce tour.
  final BackendAiTaskKind taskKind;

  /// Suggestions actionnables rattachées à la réponse de l'assistant.
  final List<BackendAiSuggestion> suggestions;

  /// Traces des outils d'introspection exécutés durant ce tour.
  final List<VibeToolTrace> toolTraces;

  /// Indique si ce message représente une erreur d'appel IA.
  final bool isError;

  /// Métriques de consommation IA (tokens, débit `tok/s`, coût estimé) du tour.
  final AiUsageMetrics? usage;

  /// Vrai s'il s'agit d'un message envoyé par l'utilisateur.
  bool get isUser => role == 'user';

  /// Vrai s'il s'agit d'une réponse de l'assistant IA.
  bool get isAssistant => role == 'assistant';

  /// Vérifie les invariants du message.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('BackendChatMessageEntry.id requis.');
    }
    if (!allowedRoles.contains(role)) {
      throw FormatException(
        'BackendChatMessageEntry.role invalide : « $role » '
        '(attendu : user ou assistant).',
      );
    }
    for (final suggestion in suggestions) {
      suggestion.validate();
    }
  }

  /// Retourne une copie modifiée du message.
  BackendChatMessageEntry copyWith({
    String? id,
    String? role,
    String? content,
    DateTime? createdAt,
    BackendAiTaskKind? taskKind,
    List<BackendAiSuggestion>? suggestions,
    List<VibeToolTrace>? toolTraces,
    bool? isError,
    AiUsageMetrics? usage,
  }) => BackendChatMessageEntry(
    id: id ?? this.id,
    role: role ?? this.role,
    content: content ?? this.content,
    createdAt: createdAt ?? this.createdAt,
    taskKind: taskKind ?? this.taskKind,
    suggestions: suggestions ?? this.suggestions,
    toolTraces: toolTraces ?? this.toolTraces,
    isError: isError ?? this.isError,
    usage: usage ?? this.usage,
  );

  /// Sérialise le message en objet JSON compatible avec `BackendWorkspaceStore.saveAssistantChat`.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'role': role,
    'content': content,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'taskKind': taskKind.name,
    'suggestions': <Map<String, Object?>>[
      for (final item in suggestions) item.toJson(),
    ],
    if (toolTraces.isNotEmpty)
      'toolTraces': <Map<String, Object?>>[
        for (final trace in toolTraces)
          <String, Object?>{
            'name': trace.name,
            'summary': trace.summary,
            'isError': trace.isError,
          },
      ],
    'isError': isError,
    if (usage != null) 'usage': usage!.toJson(),
  };

  /// Désérialise un message depuis un objet JSON issu de `BackendWorkspaceStore.loadAssistantChat`.
  factory BackendChatMessageEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'BackendChatMessageEntry doit être un objet JSON.',
      );
    }
    final rawId = (raw['id'] as String?)?.trim() ?? '';
    final rawRole = (raw['role'] as String?)?.trim().toLowerCase() ?? 'user';
    final normalizedRole = (rawRole == 'assistant' || rawRole == 'model')
        ? 'assistant'
        : 'user';
    final parsedSuggestions = <BackendAiSuggestion>[];
    if (raw['suggestions'] case final List list) {
      for (final item in list) {
        try {
          parsedSuggestions.add(BackendAiSuggestion.fromJson(item));
        } on FormatException {
          // Ignore les suggestions corrompues afin de préserver l'historique.
        }
      }
    }

    final parsedTraces = <VibeToolTrace>[];
    if (raw['toolTraces'] case final List list) {
      for (final item in list) {
        if (item is Map) {
          final name = (item['name'] as String?)?.trim() ?? '';
          if (name.isEmpty) continue;
          parsedTraces.add(
            VibeToolTrace(
              name: name,
              summary: (item['summary'] as String?) ?? '',
              isError: item['isError'] as bool? ?? false,
            ),
          );
        }
      }
    }

    final entry = BackendChatMessageEntry(
      id: rawId.isNotEmpty ? rawId : _chatUuid.v4(),
      role: normalizedRole,
      content: (raw['content'] ?? raw['reply'] ?? '')?.toString() ?? '',
      createdAt: parseUtcDateTimeOrEpoch(raw['createdAt']),
      taskKind: BackendAiTaskKind.fromJson(raw['taskKind']),
      suggestions: parsedSuggestions,
      toolTraces: parsedTraces,
      isError: raw['isError'] as bool? ?? false,
      usage: AiUsageMetrics.tryFromJson(raw['usage']),
    );
    entry.validate();
    return entry;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BackendChatMessageEntry &&
          other.id == id &&
          other.role == role &&
          other.content == content &&
          other.createdAt == createdAt &&
          other.taskKind == taskKind &&
          listEquals(other.suggestions, suggestions) &&
          other.isError == isError &&
          other.usage == usage;

  @override
  int get hashCode => Object.hash(
    id,
    role,
    content,
    createdAt,
    taskKind,
    Object.hashAll(suggestions),
    isError,
    usage,
  );
}

/// Signature du callback appliquant une suggestion IA dans le studio Backend.
typedef ApplyBackendAiSuggestionCallback = Future<void> Function(
  BackendAiSuggestion suggestion,
);

/// Panneau latéral ou plein écran d'assistance IA orientée domaine Backend.
class BackendAiChatPane extends StatefulWidget {
  /// Crée le panneau d'assistant IA Backend.
  const BackendAiChatPane({
    required this.project,
    required this.aiService,
    required this.messages,
    required this.onMessagesChanged,
    this.focusedTargetId,
    this.onApplySuggestion,
    this.onCollapse,
    super.key,
  });

  /// Projet de domaine courant injecté dans le contexte de l'assistant.
  final BackendDomainProject project;

  /// Service d'assistance IA diffusant les réponses en streaming.
  final BackendEditorAiService aiService;

  /// Historique ordonné des messages de la conversation.
  final List<BackendChatMessageEntry> messages;

  /// Callback de mise à jour et de persistance de l'historique des messages.
  final ValueChanged<List<BackendChatMessageEntry>> onMessagesChanged;

  /// Identifiant optionnel de l'artefact focalisé (collection, endpoint, Use Case, script).
  final String? focusedTargetId;

  /// Callback asynchrone exécuté lors du clic sur **Appliquer** d'une suggestion.
  final ApplyBackendAiSuggestionCallback? onApplySuggestion;

  /// Callback optionnel permettant de replier le panneau latéral.
  final VoidCallback? onCollapse;

  @override
  State<BackendAiChatPane> createState() => _BackendAiChatPaneState();
}

class _BackendAiChatPaneState extends State<BackendAiChatPane> {
  late final TextEditingController _composerController;
  late final ScrollController _scrollController;

  static const int _maxToolRounds = 5;

  BackendAiTaskKind _taskKind = BackendAiTaskKind.generalAssistant;
  StreamSubscription<GeminiStreamEvent>? _streamSubscription;
  bool _isStreaming = false;
  bool _turnFinalized = false;
  String _streamingRawText = '';
  String? _streamingStatusOverride;
  List<VibeToolTrace> _streamingToolTraces = const <VibeToolTrace>[];
  DateTime? _streamingStartedAt;
  AiUsageMetrics? _streamingUsage;
  AiUsageMetrics? _streamingLiveUsage;

  AiUsageMetrics? get _effectiveStreamingLiveUsage {
    final acc = _streamingUsage;
    final live = _streamingLiveUsage;
    if (acc == null) return live;
    if (live == null) return acc;
    return acc.merge(live);
  }

  final Set<int> _applyingSuggestionIndices = <int>{};
  final Set<int> _appliedSuggestionIndices = <int>{};

  @override
  void initState() {
    super.initState();
    _composerController = TextEditingController();
    _scrollController = ScrollController();
  }

  @override
  void didUpdateWidget(covariant BackendAiChatPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.domainCode != widget.project.domainCode) {
      unawaited(_cancelStreaming(discardPartial: true));
      _applyingSuggestionIndices.clear();
      _appliedSuggestionIndices.clear();
    }
  }

  @override
  void dispose() {
    final sub = _streamSubscription;
    _streamSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    _composerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottomSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final maxScroll = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(maxScroll);
    });
  }

  List<Map<String, Object?>>? _buildConversationContents(
    List<BackendChatMessageEntry> priorMessages,
    String userPromptText,
    BackendAiTaskKind taskKind,
  ) {
    final cleanHistory = priorMessages
        .where((m) => !m.isError && m.content.trim().isNotEmpty)
        .toList(growable: false);
    if (cleanHistory.isEmpty) {
      return null;
    }
    final enrichedUserPrompt =
        GeminiBackendEditorAiService.buildDomainContextPrompt(
          project: widget.project,
          userMessage: userPromptText,
          taskKind: taskKind,
          focusedTargetId: widget.focusedTargetId,
        );
    return <Map<String, Object?>>[
      for (final entry in cleanHistory)
        <String, Object?>{
          'role': entry.isAssistant ? 'model' : 'user',
          'parts': <Map<String, Object?>>[
            <String, Object?>{'text': entry.content},
          ],
        },
      <String, Object?>{
        'role': 'user',
        'parts': <Map<String, Object?>>[
          <String, Object?>{'text': enrichedUserPrompt},
        ],
      },
    ];
  }

  void _sendPrompt(String rawPrompt, {BackendAiTaskKind? overrideKind}) {
    final text = rawPrompt.trim();
    if (text.isEmpty || _isStreaming) return;

    final effectiveKind = overrideKind ?? _taskKind;
    if (overrideKind != null && _taskKind != overrideKind) {
      _taskKind = overrideKind;
    }

    final priorMessages = List<BackendChatMessageEntry>.of(widget.messages);
    final userEntry = BackendChatMessageEntry(
      id: _chatUuid.v4(),
      role: 'user',
      content: text,
      createdAt: DateTime.now().toUtc(),
      taskKind: effectiveKind,
    );

    final updatedWithUser = <BackendChatMessageEntry>[
      ...priorMessages,
      userEntry,
    ];
    _composerController.clear();
    setState(() {
      _isStreaming = true;
      _turnFinalized = false;
      _streamingRawText = '';
      _streamingStatusOverride = null;
      _streamingToolTraces = const <VibeToolTrace>[];
      _streamingStartedAt = DateTime.now();
      _streamingUsage = null;
      _streamingLiveUsage = null;
    });
    widget.onMessagesChanged(updatedWithUser);
    _scrollToBottomSoon();

    final conversationContents = _buildConversationContents(
      priorMessages,
      text,
      effectiveKind,
    );
    final toolRegistry = BackendAiToolRegistry.build(
      readProject: () => widget.project,
    );

    _startStreamRound(
      baseMessages: updatedWithUser,
      userMessage: text,
      taskKind: effectiveKind,
      toolRegistry: toolRegistry,
      conversationContents: conversationContents,
      round: 0,
    );
  }

  void _startStreamRound({
    required List<BackendChatMessageEntry> baseMessages,
    required String userMessage,
    required BackendAiTaskKind taskKind,
    required VibeAppToolRegistry toolRegistry,
    required List<Map<String, Object?>>? conversationContents,
    required int round,
  }) {
    if (!mounted || _turnFinalized) return;
    final allowTools = round < _maxToolRounds;
    var roundNativeCalls = const <VibeToolCall>[];
    var roundModelParts = const <Map<String, Object?>>[];
    var roundCompleted = false;

    Stream<GeminiStreamEvent> stream;
    try {
      stream = widget.aiService.streamAssistantTurn(
        project: widget.project,
        userMessage: userMessage,
        taskKind: taskKind,
        focusedTargetId: widget.focusedTargetId,
        conversationContents: conversationContents,
        tools: allowTools
            ? toolRegistry.declarations
            : const <VibeToolDeclaration>[],
        enforceJsonResponse: !allowTools,
      );
    } on Object catch (error) {
      _finalizeWithError(baseMessages, taskKind, error);
      return;
    }

    void handleRoundEnd() {
      if (roundCompleted || !mounted || _turnFinalized) return;
      roundCompleted = true;
      final sub = _streamSubscription;
      _streamSubscription = null;
      if (sub != null) {
        unawaited(sub.cancel());
      }
      if (allowTools && roundNativeCalls.isNotEmpty) {
        unawaited(
          _executeToolCallsAndContinue(
            baseMessages: baseMessages,
            userMessage: userMessage,
            taskKind: taskKind,
            toolRegistry: toolRegistry,
            priorConversationContents: conversationContents,
            nativeCalls: roundNativeCalls,
            rawModelParts: roundModelParts,
            round: round,
          ),
        );
        return;
      }
      _finalizeAssistantTurn(baseMessages, taskKind);
    }

    _streamSubscription = stream.listen(
      (event) {
        if (!mounted || _turnFinalized) return;
        if (event.liveUsage case final live?) {
          _streamingLiveUsage = live;
        }
        if (event.usage case final usage?) {
          _streamingLiveUsage = null;
          _streamingUsage = _streamingUsage == null
              ? usage
              : _streamingUsage!.merge(usage);
        }
        if (event.functionCalls.isNotEmpty) {
          roundNativeCalls = event.functionCalls;
        }
        if (event.rawModelParts.isNotEmpty) {
          roundModelParts = event.rawModelParts;
        }
        final nextRaw = event.accumulatedText.isNotEmpty
            ? event.accumulatedText
            : '$_streamingRawText${event.deltaText}';
        setState(() {
          _streamingStatusOverride = null;
          _streamingRawText = nextRaw;
        });
        _scrollToBottomSoon();
        if (event.isDone) {
          handleRoundEnd();
        }
      },
      onError: (Object error, StackTrace _) {
        if (!mounted || _turnFinalized) return;
        _finalizeWithError(baseMessages, taskKind, error);
      },
      onDone: handleRoundEnd,
      cancelOnError: true,
    );
  }

  Future<void> _executeToolCallsAndContinue({
    required List<BackendChatMessageEntry> baseMessages,
    required String userMessage,
    required BackendAiTaskKind taskKind,
    required VibeAppToolRegistry toolRegistry,
    required List<Map<String, Object?>>? priorConversationContents,
    required List<VibeToolCall> nativeCalls,
    required List<Map<String, Object?>> rawModelParts,
    required int round,
  }) async {
    final nextContents = <Map<String, Object?>>[
      if (priorConversationContents != null)
        ...priorConversationContents
      else
        <String, Object?>{
          'role': 'user',
          'parts': <Map<String, Object?>>[
            <String, Object?>{
              'text': GeminiBackendEditorAiService.buildDomainContextPrompt(
                project: widget.project,
                userMessage: userMessage,
                taskKind: taskKind,
                focusedTargetId: widget.focusedTargetId,
              ),
            },
          ],
        },
      <String, Object?>{
        'role': 'model',
        'parts': rawModelParts.isNotEmpty
            ? rawModelParts
            : <Map<String, Object?>>[
                if (_streamingRawText.trim().isNotEmpty)
                  <String, Object?>{'text': _streamingRawText.trim()},
                for (final c in nativeCalls)
                  <String, Object?>{'functionCall': c.toGeminiFunctionCall()},
              ],
      },
    ];

    final responseParts = <Map<String, Object?>>[];
    final traces = List<VibeToolTrace>.of(_streamingToolTraces);
    for (final call in nativeCalls) {
      if (!mounted || _turnFinalized) return;
      setState(() => _streamingStatusOverride = 'Outil ${call.name}…');
      final res = await toolRegistry.execute(call);
      traces.add(
        VibeToolTrace(
          name: call.name,
          summary: BackendAiToolRegistry.summarizeResult(call, res),
          isError: res.isError,
        ),
      );
      if (!mounted || _turnFinalized) return;
      setState(() {
        _streamingToolTraces = List<VibeToolTrace>.unmodifiable(traces);
      });
      responseParts.add(<String, Object?>{
        'functionResponse': <String, Object?>{
          'name': res.name,
          'response': res.toGeminiFunctionResponsePayload(),
        },
      });
    }

    if (!mounted || _turnFinalized) return;
    nextContents.add(<String, Object?>{
      'role': 'user',
      'parts': responseParts,
    });
    setState(() {
      _streamingRawText = '';
      _streamingStatusOverride = null;
    });
    _startStreamRound(
      baseMessages: baseMessages,
      userMessage: userMessage,
      taskKind: taskKind,
      toolRegistry: toolRegistry,
      conversationContents: nextContents,
      round: round + 1,
    );
  }

  void _finalizeAssistantTurn(
    List<BackendChatMessageEntry> baseMessages,
    BackendAiTaskKind taskKind,
  ) {
    if (_turnFinalized) return;
    _turnFinalized = true;
    final sub = _streamSubscription;
    _streamSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }

    final parsed = BackendAiResponseParser.parse(_streamingRawText);
    final replyText = parsed.replyMarkdown.trim().isNotEmpty
        ? parsed.replyMarkdown.trim()
        : (parsed.suggestions.isNotEmpty
              ? 'Voici ${parsed.suggestions.length} suggestion(s) prête(s) à appliquer.'
              : '(Réponse vide)');

    final turnUsage = _streamingUsage;
    final turnTraces = _streamingToolTraces;
    _streamingUsage = null;
    _streamingLiveUsage = null;
    _streamingStartedAt = null;
    final assistantEntry = BackendChatMessageEntry(
      id: _chatUuid.v4(),
      role: 'assistant',
      content: replyText,
      createdAt: DateTime.now().toUtc(),
      taskKind: taskKind,
      suggestions: parsed.suggestions,
      toolTraces: turnTraces,
      usage: turnUsage,
    );

    final nextMessages = <BackendChatMessageEntry>[
      ...baseMessages,
      assistantEntry,
    ];
    if (mounted) {
      setState(() {
        _isStreaming = false;
        _streamingRawText = '';
        _streamingStatusOverride = null;
        _streamingToolTraces = const <VibeToolTrace>[];
      });
    }
    widget.onMessagesChanged(nextMessages);
    _scrollToBottomSoon();
  }

  void _finalizeWithError(
    List<BackendChatMessageEntry> baseMessages,
    BackendAiTaskKind taskKind,
    Object error,
  ) {
    if (_turnFinalized) return;
    _turnFinalized = true;
    final sub = _streamSubscription;
    _streamSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }

    if (error is VibeCancelledException) {
      if (mounted) {
        setState(() {
          _isStreaming = false;
          _streamingRawText = '';
        });
      }
      return;
    }

    final turnUsage = _streamingUsage;
    _streamingUsage = null;
    _streamingLiveUsage = null;
    _streamingStartedAt = null;
    final errorEntry = BackendChatMessageEntry(
      id: _chatUuid.v4(),
      role: 'assistant',
      content: 'Erreur lors de l’appel à l’assistant IA : $error',
      createdAt: DateTime.now().toUtc(),
      taskKind: taskKind,
      isError: true,
      usage: turnUsage,
    );
    final nextMessages = <BackendChatMessageEntry>[...baseMessages, errorEntry];
    if (mounted) {
      setState(() {
        _isStreaming = false;
        _streamingRawText = '';
      });
    }
    widget.onMessagesChanged(nextMessages);
    _scrollToBottomSoon();
  }

  Future<void> _cancelStreaming({bool discardPartial = false}) async {
    _turnFinalized = true;
    final sub = _streamSubscription;
    _streamSubscription = null;
    final partial = _streamingRawText;
    final partialUsage = _streamingUsage;
    _streamingUsage = null;
    _streamingLiveUsage = null;
    _streamingStartedAt = null;
    if (sub != null) {
      await sub.cancel();
    }
    if (!mounted) return;
    final hadPartial = !discardPartial && partial.trim().isNotEmpty;
    setState(() {
      _isStreaming = false;
      _streamingRawText = '';
    });
    if (hadPartial) {
      final parsed = BackendAiResponseParser.parse(partial);
      final previewText = _extractStreamingPreviewText(partial);
      final assistantEntry = BackendChatMessageEntry(
        id: _chatUuid.v4(),
        role: 'assistant',
        content: parsed.replyMarkdown.trim().isNotEmpty
            ? '${parsed.replyMarkdown.trim()}\n\n*(Génération interrompue)*'
            : '$previewText\n\n*(Génération interrompue)*',
        createdAt: DateTime.now().toUtc(),
        taskKind: _taskKind,
        suggestions: parsed.suggestions,
        usage: partialUsage,
      );
      widget.onMessagesChanged(<BackendChatMessageEntry>[
        ...widget.messages,
        assistantEntry,
      ]);
    }
  }

  void _clearConversation() {
    unawaited(_cancelStreaming(discardPartial: true));
    setState(() {
      _applyingSuggestionIndices.clear();
      _appliedSuggestionIndices.clear();
    });
    widget.onMessagesChanged(const <BackendChatMessageEntry>[]);
  }

  Future<void> _handleApplySuggestion(
    BackendAiSuggestion suggestion,
    int globalIndex,
  ) async {
    final callback = widget.onApplySuggestion;
    if (callback == null || _applyingSuggestionIndices.contains(globalIndex)) {
      return;
    }
    setState(() => _applyingSuggestionIndices.add(globalIndex));
    try {
      await callback(suggestion);
      if (!mounted) return;
      setState(() => _appliedSuggestionIndices.add(globalIndex));
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Suggestion « ${suggestion.title} » appliquée.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Échec de l’application : $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _applyingSuggestionIndices.remove(globalIndex));
      }
    }
  }

  static String _extractStreamingPreviewText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Analyse du domaine en cours…';
    if (!trimmed.startsWith('{')) {
      final parsed = BackendAiResponseParser.parse(trimmed);
      return parsed.replyMarkdown.isNotEmpty ? parsed.replyMarkdown : trimmed;
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final parsed = BackendAiTurnResponse.fromJson(decoded);
        if (parsed.replyMarkdown.trim().isNotEmpty) {
          return parsed.replyMarkdown.trim();
        }
      }
    } on FormatException {
      // Extrait progressivement la valeur partielle de `"reply"` pendant le flux SSE.
      final replyMatch = RegExp(r'"reply"\s*:\s*"').firstMatch(trimmed);
      if (replyMatch != null) {
        final buf = StringBuffer();
        var escaped = false;
        for (var i = replyMatch.end; i < trimmed.length; i++) {
          final ch = trimmed[i];
          if (escaped) {
            switch (ch) {
              case 'n':
                buf.write('\n');
              case 't':
                buf.write('\t');
              case 'r':
                break;
              default:
                buf.write(ch);
            }
            escaped = false;
          } else if (ch == r'\') {
            escaped = true;
          } else if (ch == '"') {
            break;
          } else {
            buf.write(ch);
          }
        }
        final partialReply = buf.toString().trim();
        if (partialReply.isNotEmpty) return partialReply;
      }
    }
    return 'Rédaction de la réponse et des artefacts…';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final indexedMessages =
        <({BackendChatMessageEntry entry, int suggestionStartIndex})>[];
    var runningSuggestionIndex = 0;
    for (final msg in widget.messages) {
      indexedMessages.add((
        entry: msg,
        suggestionStartIndex: runningSuggestionIndex,
      ));
      runningSuggestionIndex += msg.suggestions.length;
    }

    return ColoredBox(
      color: scheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeader(theme, scheme),
          const Divider(height: 1),
          if (_isStreaming) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: (widget.messages.isEmpty && !_isStreaming)
                ? _buildEmptyQuickPrompts(theme, scheme)
                : ListView.separated(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: indexedMessages.length + (_isStreaming ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index < indexedMessages.length) {
                        final item = indexedMessages[index];
                        return _ChatMessageBubble(
                          entry: item.entry,
                          suggestionStartIndex: item.suggestionStartIndex,
                          applyingIndices: _applyingSuggestionIndices,
                          appliedIndices: _appliedSuggestionIndices,
                          onApplySuggestion: widget.onApplySuggestion == null
                              ? null
                              : _handleApplySuggestion,
                        );
                      }
                      return _StreamingAssistantBubble(
                        previewText: _extractStreamingPreviewText(
                          _streamingRawText,
                        ),
                        statusLabel: _streamingStatusOverride,
                        toolTraces: _streamingToolTraces,
                        startedAt: _streamingStartedAt,
                        liveUsage: _effectiveStreamingLiveUsage,
                        streamedCharCount: _streamingRawText.length,
                      );
                    },
                  ),
          ),
          const Divider(height: 1),
          _buildComposer(theme, scheme),
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, ColorScheme scheme) {
    final focusTarget = widget.focusedTargetId?.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.auto_awesome_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        'Assistant IA Backend',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    AiConversationCostBadge(
                      key: const ValueKey('backend-ai-conversation-cost'),
                      usages: widget.messages.map((m) => m.usage),
                      padding: const EdgeInsets.only(left: 8),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                key: const ValueKey('ai-clear-btn'),
                onPressed: (widget.messages.isEmpty && !_isStreaming)
                    ? null
                    : _clearConversation,
                icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                label: const Text('Effacer'),
              ),
              if (widget.onCollapse != null)
                IconButton(
                  key: const ValueKey('ai-collapse-btn'),
                  tooltip: 'Replier l’assistant IA',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: widget.onCollapse,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: InputDecorator(
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    border: OutlineInputBorder(),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<BackendAiTaskKind>(
                      key: const ValueKey('ai-task-kind-dropdown'),
                      value: _taskKind,
                      isExpanded: true,
                      isDense: true,
                      items: <DropdownMenuItem<BackendAiTaskKind>>[
                        for (final kind in BackendAiTaskKind.values)
                          DropdownMenuItem<BackendAiTaskKind>(
                            value: kind,
                            child: Text(
                              kind.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                      ],
                      onChanged: _isStreaming
                          ? null
                          : (next) {
                              if (next != null) {
                                setState(() => _taskKind = next);
                              }
                            },
                    ),
                  ),
                ),
              ),
              if (focusTarget != null && focusTarget.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      focusTarget,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Consolas',
                        fontSize: 11,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyQuickPrompts(ThemeData theme, ColorScheme scheme) {
    final targetCol =
        widget.project.overlay.collections.firstOrNull?.collectionName;
    final targetUc = widget.project.designSpec.useCases.firstOrNull?.code;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Domaine : ${widget.project.domainName}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Posez une question métier ou lancez une action rapide '
                  'pour générer des scripts QuickJS, des seeds SQLite ou des '
                  'diagnostics de cohérence.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Suggestions rapides',
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ActionChip(
                key: const ValueKey('ai-quick-prompt-seeds'),
                avatar: const Icon(Icons.storage_rounded, size: 16),
                label: const Text('Génère 5 seeds réalistes'),
                onPressed: () => _sendPrompt(
                  targetCol != null
                      ? 'Génère 5 seeds réalistes et conformes au JSON Schema pour la collection `$targetCol`.'
                      : 'Génère 5 seeds réalistes conformes aux JSON Schemas du domaine.',
                  overrideKind: BackendAiTaskKind.generateSeedEntities,
                ),
              ),
              ActionChip(
                key: const ValueKey('ai-quick-prompt-quickjs'),
                avatar: const Icon(Icons.javascript_rounded, size: 18),
                label: const Text('Écris le handler QuickJS d’un Use Case'),
                onPressed: () => _sendPrompt(
                  targetUc != null
                      ? 'Écris le handler QuickJS complet du Use Case `$targetUc` en respectant ses règles métier et scénarios Given/When/Then.'
                      : 'Écris le handler QuickJS d’un Use Case CQRS du domaine.',
                  overrideKind: BackendAiTaskKind.generateQuickJsHandler,
                ),
              ),
              ActionChip(
                key: const ValueKey('ai-quick-prompt-invariants'),
                avatar: const Icon(Icons.verified_user_outlined, size: 16),
                label: const Text('Vérifie les invariants DDD'),
                onPressed: () => _sendPrompt(
                  'Vérifie les invariants DDD de la couche Domain hexagonale et propose les scripts QuickJS de validation ou correctifs nécessaires.',
                  overrideKind: BackendAiTaskKind.diagnoseCoherenceOrError,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(ThemeData theme, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: TextField(
              key: const ValueKey('ai-composer-field'),
              controller: _composerController,
              enabled: !_isStreaming,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Demandez un script QuickJS, des seeds ou un audit…',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (value) => _sendPrompt(value),
            ),
          ),
          const SizedBox(width: 8),
          if (_isStreaming)
            FilledButton.tonalIcon(
              key: const ValueKey('ai-stop-btn'),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.errorContainer,
                foregroundColor: scheme.onErrorContainer,
              ),
              onPressed: _cancelStreaming,
              icon: const Icon(Icons.stop_circle_outlined, size: 18),
              label: const Text('Stop'),
            )
          else
            FilledButton.icon(
              key: const ValueKey('ai-send-btn'),
              onPressed: () => _sendPrompt(_composerController.text),
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('Envoyer'),
            ),
        ],
      ),
    );
  }
}

class _ChatMessageBubble extends StatelessWidget {
  const _ChatMessageBubble({
    required this.entry,
    required this.suggestionStartIndex,
    required this.applyingIndices,
    required this.appliedIndices,
    required this.onApplySuggestion,
  });

  final BackendChatMessageEntry entry;
  final int suggestionStartIndex;
  final Set<int> applyingIndices;
  final Set<int> appliedIndices;
  final Future<void> Function(BackendAiSuggestion, int)? onApplySuggestion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (entry.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SelectableText(
            entry.content,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
      );
    }

    final bubbleBg = entry.isError
        ? scheme.errorContainer
        : scheme.surfaceContainerLow;
    final bubbleFg = entry.isError ? scheme.onErrorContainer : scheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bubbleBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: entry.isError ? scheme.error : scheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    entry.isError
                        ? Icons.error_outline_rounded
                        : Icons.smart_toy_outlined,
                    size: 15,
                    color: entry.isError ? scheme.error : scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      entry.taskKind.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: entry.isError
                            ? scheme.onErrorContainer
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SelectableText(
                entry.content,
                style: theme.textTheme.bodyMedium?.copyWith(color: bubbleFg),
              ),
              if (entry.toolTraces.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                VibeToolTracesSection(traces: entry.toolTraces),
              ],
            ],
          ),
        ),
        AiMessageUsageBadge(
          key: ValueKey('backend-ai-usage-${entry.id}'),
          usage: entry.usage,
        ),
        for (var i = 0; i < entry.suggestions.length; i++) ...<Widget>[
          const SizedBox(height: 8),
          _ActionableSuggestionCard(
            suggestion: entry.suggestions[i],
            globalIndex: suggestionStartIndex + i,
            isApplying: applyingIndices.contains(suggestionStartIndex + i),
            isApplied: appliedIndices.contains(suggestionStartIndex + i),
            onApply: onApplySuggestion == null
                ? null
                : () => onApplySuggestion!(
                    entry.suggestions[i],
                    suggestionStartIndex + i,
                  ),
          ),
        ],
      ],
    );
  }
}

class _StreamingAssistantBubble extends StatelessWidget {
  const _StreamingAssistantBubble({
    required this.previewText,
    this.statusLabel,
    this.toolTraces = const <VibeToolTrace>[],
    this.startedAt,
    this.liveUsage,
    this.streamedCharCount = 0,
  });

  final String previewText;
  final String? statusLabel;
  final List<VibeToolTrace> toolTraces;
  final DateTime? startedAt;
  final AiUsageMetrics? liveUsage;
  final int streamedCharCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(previewText, style: theme.textTheme.bodyMedium),
              if (toolTraces.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                VibeToolTracesSection(traces: toolTraces),
              ],
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      statusLabel ?? 'Génération en cours…',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AiLiveUsageBadge(
          key: const ValueKey('backend-ai-live-usage'),
          startedAt: startedAt,
          usage: liveUsage,
          streamedCharCount: streamedCharCount,
        ),
      ],
    );
  }
}

class _ActionableSuggestionCard extends StatefulWidget {
  const _ActionableSuggestionCard({
    required this.suggestion,
    required this.globalIndex,
    required this.isApplying,
    required this.isApplied,
    required this.onApply,
  });

  final BackendAiSuggestion suggestion;
  final int globalIndex;
  final bool isApplying;
  final bool isApplied;
  final VoidCallback? onApply;

  @override
  State<_ActionableSuggestionCard> createState() =>
      _ActionableSuggestionCardState();
}

class _ActionableSuggestionCardState extends State<_ActionableSuggestionCard> {
  bool _codeExpanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = widget.suggestion;

    final (:badgeLabel, :badgeIcon, :badgeBg, :badgeFg) = _badgeSpec(scheme, s);
    final previewSource = s.codeOrJson.trim();

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(badgeIcon, size: 14, color: badgeFg),
                      const SizedBox(width: 4),
                      Text(
                        badgeLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeFg,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  key: ValueKey('ai-apply-suggestion-${widget.globalIndex}'),
                  onPressed: (widget.onApply == null || widget.isApplying)
                      ? null
                      : widget.onApply,
                  icon: widget.isApplying
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          widget.isApplied
                              ? Icons.check_rounded
                              : Icons.play_for_work_rounded,
                          size: 16,
                        ),
                  label: Text(widget.isApplied ? 'Appliqué' : 'Appliquer'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              s.title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Cible : ${s.targetId}'
              '${s.isSeedEntities && s.entities.isNotEmpty ? ' (${s.entities.length} entité(s))' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Consolas',
                fontSize: 11.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (previewSource.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Flexible(
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () =>
                          setState(() => _codeExpanded = !_codeExpanded),
                      icon: Icon(
                        _codeExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 16,
                      ),
                      label: Text(
                        _codeExpanded ? 'Masquer l’aperçu' : 'Aperçu du code',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copier l’artefact',
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    onPressed: () {
                      unawaited(
                        Clipboard.setData(ClipboardData(text: previewSource)),
                      );
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        const SnackBar(
                          content: Text('Code copié dans le presse-papiers.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded),
                  ),
                ],
              ),
              if (_codeExpanded)
                Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      previewSource,
                      style: const TextStyle(
                        fontFamily: 'Consolas',
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  static ({String badgeLabel, IconData badgeIcon, Color badgeBg, Color badgeFg})
  _badgeSpec(ColorScheme scheme, BackendAiSuggestion s) {
    if (s.isQuickJsScript) {
      return (
        badgeLabel: 'Script QuickJS',
        badgeIcon: Icons.code_rounded,
        badgeBg: scheme.tertiaryContainer,
        badgeFg: scheme.onTertiaryContainer,
      );
    }
    if (s.isSeedEntities) {
      return (
        badgeLabel: 'Seeds SQLite',
        badgeIcon: Icons.storage_rounded,
        badgeBg: scheme.secondaryContainer,
        badgeFg: scheme.onSecondaryContainer,
      );
    }
    return (
      badgeLabel: 'Payload HTTP',
      badgeIcon: Icons.http_rounded,
      badgeBg: scheme.primaryContainer,
      badgeFg: scheme.onPrimaryContainer,
    );
  }
}
