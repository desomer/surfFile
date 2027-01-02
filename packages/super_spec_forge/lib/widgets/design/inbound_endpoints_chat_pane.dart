/// Volet de chat IA dédié à la page Design « Points d’entrée entrants »
/// ([InboundEndpointsChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/collab/workshop_collab_target.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_focus.dart';
import '../spec_chat_widgets.dart';
import '../spec_forge_glass.dart';

/// Conversation avec l'Architecte API REST / OpenAPI 3.0.3 pour exploiter
/// l'étape précédente (« Cas d’usage & orchestration »), les contrats et
/// Value Objects du domaine afin de proposer et affiner les routes API.
class InboundEndpointsChatPane extends StatefulWidget {
  /// Crée le volet de chat IA pour [domain].
  const InboundEndpointsChatPane({
    required this.controller,
    required this.domain,
    required this.onCollapse,
    this.focusedEndpointId,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine fonctionnel actuellement sélectionné.
  final FunctionalDomain domain;

  /// Identifiant optionnel de l'endpoint ouvert sur la fiche détail (niveau 1).
  final String? focusedEndpointId;

  /// Callback repliant le volet de chat sur son rail latéral gauche.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<InboundEndpointsChatPane> createState() =>
      _InboundEndpointsChatPaneState();
}

class _InboundEndpointsChatPaneState extends State<InboundEndpointsChatPane> {
  static const String _keyPrefix = 'inbound-endpoints-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  String? _focusedEndpointId(SpecChatFocus focus) => focus.items.isEmpty
      ? widget.focusedEndpointId
      : (focus.items.length == 1 ? focus.items.keys.first : null);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final orchestration = widget.domain.useCaseOrchestration;
    final ucCount = orchestration?.useCases.length ?? 0;
    final sagaCount = orchestration?.sagas.length ?? 0;
    final doc = widget.domain.inboundEndpoints ?? DomainInboundEndpoints.empty;
    final focused = doc.endpointById(widget.focusedEndpointId);

    if (focused != null) {
      final sig =
          '${DomainInboundEndpoints.methodOf(focused)} '
          '${DomainInboundEndpoints.openApiPathOf(focused)}';
      return <String>[
        'Complète les paramètres Request (path, query, header, body) et les réponses HTTP (200, 400, 404…) de la route $sig en t’appuyant sur les Cas d’usage et contrats du domaine applicatif.',
        'Enrichis la documentation, les descriptions et les exemples OpenAPI 3.0.3 des champs de $sig.',
        'Vérifie la sécurité, les codes d’erreur métier et l’idempotence de la route $sig.',
      ];
    }

    final ucSummary = ucCount > 0 || sagaCount > 0
        ? '($ucCount Use Case(s)${sagaCount > 0 ? ', $sagaCount Saga(s)' : ''})'
        : '(à partir des contrats et du projet actif)';

    return <String>[
      'Propose les routes API REST (OpenAPI 3.0.3) et les canaux événementiels AsyncAPI 3.0.0 à partir de l’étape « Cas d’usage & orchestration » $ucSummary du domaine applicatif « ${widget.domain.name} ».',
      'Propose uniquement les consommateurs AsyncAPI 3.0.0 entrants (SUBSCRIBE / RECEIVE Kafka/AMQP, headers, payload, DLQ) qui déclenchent les Use Cases et Sagas du domaine applicatif.',
      'Complète les payloads, codes HTTP / DLQ et la documentation des endpoints existants en réutilisant les contrats et Value Objects du domaine applicatif.',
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
      _controller.sendInboundEndpointsMessage(
        widget.domain.id,
        focus.request(text, requestsMoreQuestions: requestsMoreQuestions),
        focusedEndpointId: _focusedEndpointId(focus),
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.inboundEndpointsChat(widget.domain.id);
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingInboundEndpoints(widget.domain.id);
    final orchestration = widget.domain.useCaseOrchestration;
    final ucCount = orchestration?.useCases.length ?? 0;
    final sagaCount = orchestration?.sagas.length ?? 0;
    final doc = widget.domain.inboundEndpoints ?? DomainInboundEndpoints.empty;
    final focus = SpecChatFocus.watch(context);
    final focusedId = _focusedEndpointId(focus);
    final focused = doc.endpointById(focusedId);
    final subtitle = focused != null
        ? 'Focus : ${DomainInboundEndpoints.methodOf(focused)} '
              '${DomainInboundEndpoints.openApiPathOf(focused)}'
        : (ucCount > 0 || sagaCount > 0
              ? 'Source : $ucCount Use Case(s)${sagaCount > 0 ? ' · $sagaCount Saga(s)' : ''}'
              : 'OpenAPI 3.0.3 · Routes & schémas');
    final prompts = focus.items.isEmpty
        ? _quickPrompts()
        : const [
            'Complète les paramètres, payloads et réponses des endpoints cochés en réutilisant les contrats du domaine.',
            'Enrichis la documentation et les exemples des endpoints cochés.',
            'Vérifie la sécurité, les erreurs métier et l’idempotence des endpoints cochés.',
          ];

    return Column(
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
                  Icon(Icons.hub_outlined, size: 18, color: colors.primary),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Architecte API · ${widget.domain.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          subtitle,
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
                          : () => _controller.clearInboundEndpointsChat(
                              widget.domain.id,
                            ),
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
                          .inspectInboundEndpointsAiContext(
                            widget.domain.id,
                            focusedEndpointId: focusedId,
                          );
                      if (inspection != null) {
                        showSpecAiContextDialog(
                          context,
                          inspection: inspection,
                        );
                      }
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
                        ucCount > 0 || sagaCount > 0
                            ? 'L’assistant IA lit automatiquement vos $ucCount Use Case(s)'
                                  '${sagaCount > 0 ? ' et $sagaCount Saga(s)' : ''} '
                                  'de l’étape « Cas d’usage & orchestration » ainsi que les '
                                  'contrats du domaine « ${widget.domain.name} » pour proposer '
                                  'des routes API REST complètes.'
                            : 'Décrivez vos besoins ou lancez une action rapide pour '
                                  'concevoir les routes API OpenAPI 3.0.3 du domaine applicatif '
                                  '« ${widget.domain.name} ».',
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
                        agentTitle: 'Architecte API · ${widget.domain.name}',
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
                          _controller.submitInboundEndpointsAskUserAnswers(
                            widget.domain.id,
                            message.id,
                            answers,
                            focusedEndpointId: widget.focusedEndpointId,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitInboundEndpointsAskUserAnswers(
                            widget.domain.id,
                            message.id,
                            answers,
                            focusedEndpointId: widget.focusedEndpointId,
                            askMore: true,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipInboundEndpointsAskUser(
                            widget.domain.id,
                            message.id,
                            focusedEndpointId: widget.focusedEndpointId,
                          ),
                      onRetry: () => _controller.retryLastInboundEndpointsTurn(
                        widget.domain.id,
                        focusedEndpointId: widget.focusedEndpointId,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: 'inbound_endpoints:${widget.domain.id}',
            workshopKind: SpecWorkshopKind.inboundEndpoints,
            title: 'Points d’entrée entrants · ${widget.domain.name}',
            contextInspectionBuilder: () =>
                _controller.inspectInboundEndpointsAiContext(
                  widget.domain.id,
                  focusedEndpointId: focusedId,
                ),
            onApplyToNativeAgent: (prompt) async => _send(prompt),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText: focused != null
              ? 'Affiner ${DomainInboundEndpoints.methodOf(focused)} '
                    '${DomainInboundEndpoints.openApiPathOf(focused)}…'
              : 'Proposer des routes API pour ${widget.domain.name}…',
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
