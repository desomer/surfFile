/// Volet de chat IA dédié à la page Design « Mapping sortant »
/// ([OutboundMappingsChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/collab/workshop_collab_target.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_outbound_mappings.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_focus.dart';
import '../spec_chat_widgets.dart';
import '../spec_forge_glass.dart';

/// Conversation avec l'Architecte Outbound & Anti-Corruption Layer pour
/// proposer les appels d'API externes, les publications d'événements sortants
/// (`PUBLISH`/`SEND`) et leurs règles de mapping Modèle ↔ API.
class OutboundMappingsChatPane extends StatefulWidget {
  /// Crée le volet de chat IA pour [domain].
  const OutboundMappingsChatPane({
    required this.controller,
    required this.domain,
    required this.onCollapse,
    this.focusedCallId,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine fonctionnel actif.
  final FunctionalDomain domain;

  /// Identifiant optionnel de l'appel sortant ouvert sur la fiche détail.
  final String? focusedCallId;

  /// Repli du panneau de chat sur son rail latéral gauche.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<OutboundMappingsChatPane> createState() =>
      _OutboundMappingsChatPaneState();
}

class _OutboundMappingsChatPaneState extends State<OutboundMappingsChatPane> {
  static const String _keyPrefix = 'outbound-mappings-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  String? _focusedCallId(SpecChatFocus focus) => focus.items.isEmpty
      ? widget.focusedCallId
      : (focus.items.length == 1 ? focus.items.keys.first : null);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final doc = widget.domain.outboundMappings ?? DomainOutboundMappings.empty;
    final focused = doc.callById(widget.focusedCallId);
    final extServices = _controller.domainCatalog.microservices
        .where((s) => s.domainId == widget.domain.id && s.kind.isOffTheShelf)
        .toList();
    final orchestration = widget.domain.useCaseOrchestration;
    final outboundPortsCount =
        orchestration?.useCases
            .expand((u) => u.outboundPorts)
            .where((p) => !p.toLowerCase().contains('repository'))
            .toSet()
            .length ??
        0;

    if (focused != null) {
      final sig =
          '${DomainOutboundMappings.methodOf(focused)} '
          '${DomainOutboundMappings.openApiPathOf(focused)}';
      return <String>[
        'Complète le contrat externe (Request / Responses) et les règles de mapping Aller, Retour et Erreurs de $sig avec les modèles du domaine.',
        'Propose la politique de résilience (timeout, retry, circuit-breaker, idempotence, secret) adaptée à $sig.',
        'Vérifie que tous les champs obligatoires de $sig sont couverts par le mapping Modèle ↔ API.',
      ];
    }

    final contextHint = extServices.isNotEmpty || outboundPortsCount > 0
        ? '(${extServices.length} système(s) externe(s), $outboundPortsCount port(s) sortant(s))'
        : 'du domaine applicatif « ${widget.domain.name} »';

    return <String>[
      'Propose les appels d’API externes et les mappings Modèle ↔ API (Aller, Retour, Erreurs) à partir des Applicatifs, Modèles et Ports sortants $contextHint.',
      'Propose les publications d’événements sortants AsyncAPI 3.0.0 (PUBLISH / SEND) et leur mapping payload à partir des événements émis par les Use Cases.',
      'Audite l’Anti-Corruption Layer : traduction des erreurs HTTP/broker vers les erreurs métier, idempotence et timeouts.',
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
      _controller.sendOutboundMappingsMessage(
        widget.domain.id,
        focus.request(text, requestsMoreQuestions: requestsMoreQuestions),
        focusedCallId: _focusedCallId(focus),
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.outboundMappingsChat(widget.domain.id);
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingOutboundMappings(widget.domain.id);
    final extServicesCount = _controller.domainCatalog.microservices
        .where((s) => s.domainId == widget.domain.id && s.kind.isOffTheShelf)
        .length;
    final outboundPortsCount =
        widget.domain.useCaseOrchestration?.useCases
            .expand((u) => u.outboundPorts)
            .where((p) => !p.toLowerCase().contains('repository'))
            .toSet()
            .length ??
        0;
    final doc = widget.domain.outboundMappings ?? DomainOutboundMappings.empty;
    final focus = SpecChatFocus.watch(context);
    final focusedId = _focusedCallId(focus);
    final focused = doc.callById(focusedId);
    final subtitle = focused != null
        ? 'Focus : ${DomainOutboundMappings.methodOf(focused)} '
              '${DomainOutboundMappings.openApiPathOf(focused)}'
        : '$extServicesCount système(s) ext. · $outboundPortsCount port(s) sortant(s)';
    final prompts = focus.items.isEmpty
        ? _quickPrompts()
        : const [
            'Complète les contrats externes et les règles de mapping Aller, Retour et Erreurs des appels cochés.',
            'Vérifie les politiques de résilience et la couverture des champs obligatoires des appels cochés.',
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
                  Icon(Icons.map_outlined, size: 18, color: colors.primary),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Architecte Outbound · ${widget.domain.name}',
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
                          : () => _controller.clearOutboundMappingsChat(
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
                          .inspectOutboundMappingsAiContext(
                            widget.domain.id,
                            focusedCallId: focusedId,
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
                        'L’assistant IA exploite vos Applicatifs externes, Modèles et '
                        'Ports sortants du domaine applicatif « ${widget.domain.name} » (ou un '
                        'extrait cURL / JSON / OpenAPI collé ici) pour générer les '
                        'appels externes et les règles de mapping Modèle ↔ API.',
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
                        agentTitle: 'Architecte Outbound · ${widget.domain.name}',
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
                          _controller.submitOutboundMappingsAskUserAnswers(
                            widget.domain.id,
                            message.id,
                            answers,
                            focusedCallId: widget.focusedCallId,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitOutboundMappingsAskUserAnswers(
                            widget.domain.id,
                            message.id,
                            answers,
                            focusedCallId: widget.focusedCallId,
                            askMore: true,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipOutboundMappingsAskUser(
                            widget.domain.id,
                            message.id,
                            focusedCallId: widget.focusedCallId,
                          ),
                      onRetry: () => _controller.retryLastOutboundMappingsTurn(
                        widget.domain.id,
                        focusedCallId: widget.focusedCallId,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: 'outbound_mappings:${widget.domain.id}',
            workshopKind: SpecWorkshopKind.outboundMappings,
            title: 'Mapping sortant & ACL · ${widget.domain.name}',
            contextInspectionBuilder: () =>
                _controller.inspectOutboundMappingsAiContext(
                  widget.domain.id,
                  focusedCallId: focusedId,
                ),
            onApplyToNativeAgent: (prompt) async => _send(prompt),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText: focused != null
              ? 'Mapper ${DomainOutboundMappings.methodOf(focused)} '
                    '${DomainOutboundMappings.openApiPathOf(focused)}…'
              : 'Décrire une API externe, coller un cURL ou mapper un modèle…',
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
