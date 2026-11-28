/// Volet de chat IA dédié à la gouvernance des Architecture Decision Records
/// ([AdrChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/architecture_decision_record.dart';
import '../../models/domain_catalog.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_widgets.dart';

/// Conversation avec l'Architecte Solution IA pour identifier, arbitrer,
/// rédiger et faire évoluer les ADR du workspace et des domaines.
class AdrChatPane extends StatefulWidget {
  /// Crée le volet de chat IA ADR connecté à [controller].
  const AdrChatPane({
    required this.controller,
    required this.focusedDomain,
    required this.selectedAdr,
    required this.onCollapse,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine actuellement ciblé par le filtre, ou `null` pour le workspace global.
  final FunctionalDomain? focusedDomain;

  /// Fiche ADR actuellement sélectionnée dans l'atelier, le cas échéant.
  final ArchitectureDecisionRecord? selectedAdr;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<AdrChatPane> createState() => _AdrChatPaneState();
}

class _AdrChatPaneState extends State<AdrChatPane> {
  static const String _keyPrefix = 'adr-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final domain = widget.focusedDomain;
    final adr = widget.selectedAdr;
    return <String>[
      if (domain == null)
        'Analyse le workspace et propose les ADR transverses essentiels (messaging, auth/SSO, observabilité, persistance, CI/CD).'
      else
        'Analyse le domaine « ${domain.name} » (${domain.domainCode}) et propose les ADR structurants adaptés à ses services, contrats et Sagas.',
      if (adr != null)
        'Challenge ${adr.code} (« ${adr.title} ») : complète les options pour/contre, les compromis négatifs et les risques.',
      if (adr != null && adr.status == AdrStatus.accepted)
        'Propose un nouvel ADR qui remplace ${adr.code} (supersedes) en expliquant l’évolution architecturale.',
      if (adr == null)
        'Rédige un ADR MADR comparant plusieurs options pour notre prochain choix d’architecture.',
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
    unawaited(
      _controller.sendAdrMessage(
        text,
        focusedDomainId: widget.focusedDomain?.id,
        focusedAdrId: widget.selectedAdr?.id,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.adrChatMessages;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingAdr;
    final prompts = _quickPrompts();
    final focusLabel = widget.focusedDomain != null
        ? 'Domaine : ${widget.focusedDomain!.name}'
        : 'Transverse (Workspace)';
    final selectedLabel = widget.selectedAdr != null
        ? ' · ${widget.selectedAdr!.code}'
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                spacing: 8,
                children: [
                  Icon(Icons.gavel_rounded, size: 18, color: colors.primary),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Architecte ADR',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '$focusLabel$selectedLabel',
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
                      onPressed: busy ? null : _controller.clearAdrChat,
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
                      final inspection = _controller.inspectAdrAiContext(
                        focusedDomainId: widget.focusedDomain?.id,
                        focusedAdrId: widget.selectedAdr?.id,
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
                        'Co-concevez vos Architecture Decision Records (MADR) avec l’Architecte IA : '
                        'comparez plusieurs options, explicitez les compromis et gardez les décisions « Accepté » '
                        'actives comme garde-fous pour les agents Design et les prompts Build.',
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
                        agentTitle: 'Architecte ADR',
                        status: _controller.streamingStatus,
                        partialText: _controller.streamingMessage,
                        toolTraces: _controller.streamingToolTraces,
                        onStop: _controller.stopAiGeneration,
                      );
                    }
                    final message = messages[index];
                    return SpecChatMessageTile(
                      keyPrefix: _keyPrefix,
                      message: message,
                      sending: busy,
                      onSubmitAskUser: (answers) =>
                          _controller.submitAdrAskUserAnswers(
                            message.id,
                            answers,
                            focusedDomainId: widget.focusedDomain?.id,
                            focusedAdrId: widget.selectedAdr?.id,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitAdrAskUserAnswers(
                            message.id,
                            answers,
                            focusedDomainId: widget.focusedDomain?.id,
                            focusedAdrId: widget.selectedAdr?.id,
                            askMore: true,
                          ),
                      onSkipAskUser: () => _controller.skipAdrAskUser(
                        message.id,
                        focusedDomainId: widget.focusedDomain?.id,
                        focusedAdrId: widget.selectedAdr?.id,
                      ),
                      onRetry: () => _controller.retryLastAdrTurn(
                        focusedDomainId: widget.focusedDomain?.id,
                        focusedAdrId: widget.selectedAdr?.id,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText:
              'Arbitrer ou rédiger un ADR ($focusLabel$selectedLabel)…',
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
