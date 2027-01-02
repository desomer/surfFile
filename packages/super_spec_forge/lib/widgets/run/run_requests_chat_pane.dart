/// Volet de chat IA dédié à la capture, au triage et à la qualification des
/// demandes Run ([RunRequestsChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/collab/workshop_collab_target.dart';
import '../../models/run/run_request.dart';
import '../../models/run/run_requests_ui_state.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_focus.dart';
import '../spec_chat_widgets.dart';
import '../spec_forge_glass.dart';

/// Conversation avec l'Assistant Demandes / Backlog (Run ou Build) pour qualifier des
/// demandes (type, impact business/technique, complexité, risque, scope et liens).
class RunRequestsChatPane extends StatefulWidget {
  /// Crée le volet de chat IA Demandes connecté à [controller] pour [backlogScope].
  const RunRequestsChatPane({
    required this.controller,
    required this.selectedRequest,
    required this.onCollapse,
    this.backlogScope = RequestsBacklogScope.run,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Périmètre de persistance (`run` ou `build`).
  final RequestsBacklogScope backlogScope;

  /// Demande actuellement sélectionnée dans l'atelier, le cas échéant.
  final RunRequest? selectedRequest;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<RunRequestsChatPane> createState() => _RunRequestsChatPaneState();
}

class _RunRequestsChatPaneState extends State<RunRequestsChatPane> {
  static const String _keyPrefix = 'run-requests-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  String? _focusedRequestId(SpecChatFocus focus) => focus.items.isEmpty
      ? widget.selectedRequest?.id
      : (focus.items.length == 1 ? focus.items.keys.first : null);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final req = widget.selectedRequest;
    if (widget.backlogScope == RequestsBacklogScope.build) {
      return <String>[
        'Qualifie une demande Architecture pour découpler un module métier en architecture hexagonale et définir ses contrats.',
        'Crée une demande Product Enhancement pour permettre l’export multi-devises dans le tableau de bord client.',
        'Recense une Technical Debt pour migrer l’ancien client HTTP synchrone et évalue impact, complexité et risque.',
        'Ajoute une demande Technical Enhancement pour industrialiser les pipelines de build, lint et tests CI/CD.',
        if (req != null)
          'Revois et affine la qualification (impact business/technique, complexité, risque, critères et périmètre) de ${req.code} (« ${req.title} »).',
      ];
    }
    return <String>[
      'Qualifie un incident de production : les webhooks de paiement échouent aléatoirement en pic de charge.',
      'Crée une demande Product Enhancement pour permettre l’export multi-devises dans le tableau de bord client.',
      'Recense une Technical Debt pour migrer l’ancien client HTTP synchrone et évalue impact, complexité et risque.',
      'Propose une AI Initiative de pré-triage automatique des tickets support avec garde-fous de risque.',
      if (req != null)
        'Revois et affine la qualification (impact business/technique, complexité, risque, critères et périmètre) de ${req.code} (« ${req.title} »).',
    ];
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _send(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) {
    if (_controller.isSending) return;
    final focus = SpecChatFocus.read(context);
    unawaited(
      _controller.sendRunRequestsMessage(
        focus.request(text, requestsMoreQuestions: requestsMoreQuestions),
        focusedRequestId: _focusedRequestId(focus),
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
        scope: widget.backlogScope,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.backlogScope;
    final messages = _controller.requestsChatMessagesFor(scope);
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingRequestsFor(scope);
    final focus = SpecChatFocus.watch(context);
    final focusedId = _focusedRequestId(focus);
    final catalog = _controller.requestsCatalogFor(scope);
    final selected = focus.items.isEmpty
        ? widget.selectedRequest
        : catalog.requestById(focusedId);
    final prompts = focus.items.isEmpty
        ? _quickPrompts()
        : const [
            'Affine la qualification (impact, complexité et risque) des demandes cochées.',
            'Précise les critères d’acceptation et les prochaines actions des demandes cochées.',
          ];
    final scopeSubtitle = selected != null
        ? '${selected.code} · ${selected.title}'
        : '${scope.label} (${catalog.requests.length})';

    return Column(
      key: const ValueKey('run-requests-chat-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: SpecForgeGlass.fill(colors),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                spacing: 8,
                children: [
                  Icon(
                    Icons.inbox_rounded,
                    size: 18,
                    color: colors.primary,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          scope.assistantTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          scopeSubtitle,
                          key: const ValueKey('$_keyPrefix-scope-subtitle'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (messages.isNotEmpty)
                    IconButton(
                      key: const ValueKey('$_keyPrefix-clear'),
                      tooltip: 'Effacer la conversation',
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      onPressed: busy
                          ? null
                          : () => _controller.clearRunRequestsChat(scope: scope),
                    ),
                  IconButton(
                    key: const ValueKey('$_keyPrefix-collapse'),
                    tooltip: 'Masquer le chat IA',
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    onPressed: widget.onCollapse,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SpecChatContextButton(
                    keyPrefix: _keyPrefix,
                    onPressed: () {
                      final inspection = _controller
                          .inspectRunRequestsAiContext(
                            focusedRequestId: focusedId,
                            scope: scope,
                          );
                      showSpecAiContextDialog(context, inspection: inspection);
                    },
                  ),
                  if (messages.isNotEmpty)
                    OutlinedButton.icon(
                      key: const ValueKey('$_keyPrefix-ask-more'),
                      onPressed: busy
                          ? null
                          : () => _send('', requestsMoreQuestions: true),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.quiz_outlined, size: 15),
                      label: const Text('+ Questions'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: messages.isEmpty && !sendingThis
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Text(
                        scope == RequestsBacklogScope.build
                            ? 'Décrivez une évolution produit, un chantier d’architecture, une dette technique, un outillage CI/Build ou une initiative IA : '
                                  'l’assistant classifie la demande, évalue impact (business & technique), complexité et risque, puis la rattache à votre SI.'
                            : 'Décrivez un incident, un bug, un besoin métier, une dette technique, une évolution d’architecture ou une idée IA : '
                                  'l’assistant classifie la demande, évalue impact (business & technique), complexité et risque, puis la rattache à votre SI.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (i, prompt) in prompts.indexed)
                            ActionChip(
                              key: ValueKey('$_keyPrefix-quick-$i'),
                              label: Text(prompt),
                              onPressed: busy ? null : () => _send(prompt),
                            ),
                        ],
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: messages.length + (sendingThis ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return SpecStreamingBubble(
                        keyPrefix: _keyPrefix,
                        agentTitle: scope.assistantTitle,
                        status: _controller.streamingStatus,
                        partialText: _controller.streamingMessage,
                        toolTraces: _controller.streamingToolTraces,
                        startedAt: _controller.streamingStartedAt,
                        liveUsage: _controller.streamingLiveUsage,
                        streamedCharCount: _controller.streamingCharCount,
                        onStop: _controller.stopAiGeneration,
                      );
                    }
                    final message = messages[index];
                    return SpecChatMessageTile(
                      keyPrefix: _keyPrefix,
                      message: message,
                      sending: busy,
                      aiService: _controller.aiService,
                      onSubmitAskUser: (answers) =>
                          _controller.submitRunRequestsAskUserAnswers(
                            message.id,
                            answers,
                            focusedRequestId: widget.selectedRequest?.id,
                            scope: scope,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitRunRequestsAskUserAnswers(
                            message.id,
                            answers,
                            focusedRequestId: widget.selectedRequest?.id,
                            askMore: true,
                            scope: scope,
                          ),
                      onSkipAskUser: () => _controller.skipRunRequestsAskUser(
                        message.id,
                        focusedRequestId: widget.selectedRequest?.id,
                        scope: scope,
                      ),
                      onRetry: () => _controller.retryLastRunRequestsTurn(
                        focusedRequestId: widget.selectedRequest?.id,
                        scope: scope,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: focus.items.isEmpty
                ? 'run_requests:${scope.id}:${focusedId ?? 'backlog'}'
                : 'run_requests:${scope.id}:backlog:${_controller.activeBacklogFor(scope).id}',
            workshopKind: SpecWorkshopKind.runRequests,
            title: selected != null
                ? '${selected.code} — ${selected.title}'
                : 'Backlog ${scope.label}',
            contextInspectionBuilder: () =>
                _controller.inspectRunRequestsAiContext(
                  focusedRequestId: focusedId,
                  scope: scope,
                ),
            onApplyToNativeAgent: (prompt) async => _send(prompt),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText: selected != null
              ? 'Affiner ${selected.code} ou qualifier une nouvelle demande…'
              : 'Coller un ticket ou décrire une demande à qualifier…',
          onSend: (text, attachments) => _send(text, attachments: attachments),
          onStop: _controller.stopAiGeneration,
          pickAttachments: widget.pickAttachments,
          pasteAttachments: widget.pasteAttachments,
          hasClipboardMedia: widget.hasClipboardMedia,
          pasteClipboardMedia: widget.pasteClipboardMedia,
        ),
      ],
    );
  }
}
