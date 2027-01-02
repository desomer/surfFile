/// Volet de chat IA dédié aux Capabilities et Sous-capabilities d'un système
/// ou service ([SystemCapabilitiesChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/collab/workshop_collab_target.dart';
import '../../models/domain_catalog.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_focus.dart';
import '../spec_chat_widgets.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';

/// Conversation dédiée avec l'Architecte Capacitaire pour cartographier,
/// structurer et faire évoluer les Capabilities et Sous-capabilities d'un
/// système ou service dans le domaine actif.
class SystemCapabilitiesChatPane extends StatefulWidget {
  /// Crée le volet de chat IA pour [service] dans [domain].
  const SystemCapabilitiesChatPane({
    required this.controller,
    required this.domain,
    required this.service,
    required this.onCollapse,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine fonctionnel propriétaire.
  final FunctionalDomain domain;

  /// Système ou service ciblé.
  final Microservice service;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<SystemCapabilitiesChatPane> createState() =>
      _SystemCapabilitiesChatPaneState();
}

class _SystemCapabilitiesChatPaneState
    extends State<SystemCapabilitiesChatPane> {
  static const String _keyPrefix = 'system-capabilities-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final serviceName = widget.service.name;
    return <String>[
      'Cartographie les fonctions applicatives principales et leurs sous-fonctions pour « $serviceName » (${widget.service.kind.label}).',
      'Classe chaque fonction applicative de « $serviceName » en Core, Supporting ou Generic avec son niveau de maturité et les applicatifs liés du domaine applicatif.',
      'Identifie les trous fonctionnels ou sous-fonctions manquantes de « $serviceName » au regard du domaine applicatif « ${widget.domain.name} ».',
      'Associe les règles de gestion (RG) et Use Cases Design pertinents aux sous-fonctions applicatives (L2) de « $serviceName » (ou L1 si pas de L2).',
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
    if (_controller.isSending || !SpecForgePrismScope.of(context).canEdit) {
      return;
    }
    final request = SpecChatFocus.read(context).request(
      text,
      requestsMoreQuestions: requestsMoreQuestions,
    );
    unawaited(
      _controller.sendSystemCapabilitiesMessage(
        widget.domain.id,
        widget.service.id,
        request,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.systemCapabilitiesChat(
      widget.domain.id,
      widget.service.id,
    );
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;
    final showContextInspector = !isLight;
    final showAskMore = messages.isNotEmpty && canEdit;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingSystemCapabilities(
      widget.domain.id,
      widget.service.id,
    );
    final prompts = _quickPrompts();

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
                  Icon(
                    Icons.account_tree_rounded,
                    size: 18,
                    color: colors.primary,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Architecte Applicatif · ${widget.service.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (!isLight)
                          Text(
                            '${widget.service.kind.shortLabel} · ${widget.service.serviceCode}',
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
                  if (messages.isNotEmpty && canEdit)
                    IconButton(
                      key: const ValueKey('$_keyPrefix-clear'),
                      tooltip: 'Effacer la conversation',
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      onPressed: busy
                          ? null
                          : () => _controller.clearSystemCapabilitiesChat(
                              widget.domain.id,
                              widget.service.id,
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
              if (showContextInspector || showAskMore) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (showContextInspector)
                      SpecChatContextButton(
                        keyPrefix: _keyPrefix,
                        onPressed: () {
                          final inspection = _controller
                              .inspectSystemCapabilitiesAiContext(
                                widget.domain.id,
                                widget.service.id,
                              );
                          if (inspection != null) {
                            showSpecAiContextDialog(
                              context,
                              inspection: inspection,
                            );
                          }
                        },
                      ),
                    if (showAskMore)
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
                        !canEdit
                            ? 'Aucun échange enregistré avec l’Architecte Applicatif pour « ${widget.service.name} ».'
                            : isLight
                            ? 'Dialoguez avec l’Architecte Applicatif pour structurer ou affiner '
                                  'les fonctions et sous-fonctions de « ${widget.service.name} ».'
                            : 'Dialoguez avec l’Architecte Applicatif pour créer, affiner ou restructurer '
                                  'les Fonctions applicatives (Application Functions L1) et Sous-fonctions (L2) '
                                  'de « ${widget.service.name} » (classification Core / Supporting / Generic, '
                                  'maturité, équipes responsables et applicatifs collaborateurs).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (canEdit)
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
                        agentTitle:
                            'Architecte Applicatif · ${widget.service.name}',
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
                          _controller.submitSystemCapabilitiesAskUserAnswers(
                            widget.domain.id,
                            widget.service.id,
                            message.id,
                            answers,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitSystemCapabilitiesAskUserAnswers(
                            widget.domain.id,
                            widget.service.id,
                            message.id,
                            answers,
                            askMore: true,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipSystemCapabilitiesAskUser(
                            widget.domain.id,
                            widget.service.id,
                            message.id,
                          ),
                      onRetry: () =>
                          _controller.retryLastSystemCapabilitiesTurn(
                            widget.domain.id,
                            widget.service.id,
                          ),
                    );
                  },
                ),
        ),
        if (canEdit)
          SpecChatComposer(
            conversationUsages: messages.map((m) => m.usage),
            workshopCollab: WorkshopCollabTargetFactory.build(
              controller: _controller,
              scopeKey:
                  'system_capabilities:${widget.domain.id}:${widget.service.id}',
              workshopKind: SpecWorkshopKind.systemCapabilities,
              title: 'Fonctions applicatives · ${widget.service.name}',
              subtitle: widget.domain.name,
              contextInspectionBuilder: () =>
                  _controller.inspectSystemCapabilitiesAiContext(
                    widget.domain.id,
                    widget.service.id,
                  ),
              onApplyToNativeAgent: (prompt) async => _send(prompt),
            ),
            keyPrefix: _keyPrefix,
            sending: busy,
            hintText:
                'Affiner les fonctions applicatives de ${widget.service.name}…',
            onSend: (text, attachments) => _send(text, attachments: attachments),
            onStop: _controller.stopAiGeneration,
            pickAttachments: widget.pickAttachments,
            pasteAttachments: widget.pasteAttachments,
            hasClipboardMedia: widget.hasClipboardMedia,
            pasteClipboardMedia: widget.pasteClipboardMedia,
          )
        else
          Container(
            key: const ValueKey('$_keyPrefix-readonly-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: SpecForgeGlass.fill(colors),
              border: Border(top: BorderSide(color: colors.outlineVariant)),
            ),
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
                Expanded(
                  child: Text(
                    'Mode Lecteur actif — passez en mode Éditeur dans le Prisme d’affichage pour solliciter l’architecte IA.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
