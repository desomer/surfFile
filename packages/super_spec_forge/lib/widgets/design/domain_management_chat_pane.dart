/// Volet de chat IA dédié à l'atelier « Gestion des domaines applicatifs »
/// ([DomainManagementChatPane]).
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

/// Conversation unifiée avec l'Architecte Domaines Applicatifs pour concevoir,
/// auditer, recadrer, scinder, fusionner et enrichir les domaines applicatifs
/// du workspace.
class DomainManagementChatPane extends StatefulWidget {
  /// Crée le volet de chat IA connecté à [controller].
  const DomainManagementChatPane({
    required this.controller,
    required this.onCollapse,
    this.selectedDomain,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine applicatif actuellement sélectionné dans le panneau de détail.
  final FunctionalDomain? selectedDomain;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<DomainManagementChatPane> createState() =>
      _DomainManagementChatPaneState();
}

class _DomainManagementChatPaneState extends State<DomainManagementChatPane> {
  static const String _keyPrefix = 'domain-management-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts(DomainCatalog catalog) {
    final selected = widget.selectedDomain;
    final hasProject = _controller.project != null;
    if (catalog.domains.isEmpty) {
      return <String>[
        hasProject
            ? 'Propose un découpage initial en domaines applicatifs cohérents à partir du projet « ${_controller.project!.name} ».'
            : 'Aide-moi à concevoir le découpage initial en domaines applicatifs en me posant des questions de cadrage.',
        'Crée les domaines applicatifs principaux avec leurs descriptions et leurs environnements standards (dev, recette, prod).',
      ];
    }

    final emptyDomainsCount = catalog.domains
        .where(
          (d) => catalog.microservices.every((s) => s.domainId != d.id),
        )
        .length;
    final domainsWithoutEnvs = catalog.domains
        .where(
          (d) => catalog.environments.every((e) => e.domainId != d.id),
        )
        .length;

    return <String>[
      'Audite le découpage actuel des ${catalog.domains.length} domaines applicatifs (cohésion métier, recoupements, fusions ou scissions possibles) et propose un plan de refonte.',
      if (selected != null)
        'Retravaille le domaine « ${selected.name} » : affine son périmètre, sa description et propose les applicatifs ou ajustements pertinents.',
      if (emptyDomainsCount > 0)
        'Complète les domaines applicatifs sans applicatif recensé en proposant un inventaire réaliste.',
      if (domainsWithoutEnvs > 0)
        'Ajoute les environnements standards (dev, recette, prod) sur les domaines applicatifs qui n’en ont pas encore.',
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

  // Le patch IA peut omettre le domaine d'un applicatif ou environnement.
  String? _implicitDomainId(SpecChatFocus focus) => switch (focus.items.length) {
    0 => widget.selectedDomain?.id,
    1 => focus.items.keys.single,
    _ => null,
  };

  void _send(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) {
    if (_controller.isSending) return;
    final focus = SpecChatFocus.read(context);
    unawaited(
      _controller.sendDomainManagementMessage(
        focus.request(text, requestsMoreQuestions: requestsMoreQuestions),
        selectedDomainId: _implicitDomainId(focus),
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _controller.domainCatalog;
    final messages = _controller.domainManagementChatMessages;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingDomainManagementChat;
    final focus = SpecChatFocus.watch(context);
    final hasFocus = focus.items.isNotEmpty;
    final implicitDomainId = _implicitDomainId(focus);
    final prompts = hasFocus
        ? const [
            'Audite les domaines cochés : vérifie leur cohésion métier et leurs recoupements.',
            'Affine le périmètre et la description des domaines cochés, puis propose les ajustements pertinents.',
          ]
        : _quickPrompts(catalog);
    final selected = widget.selectedDomain;
    final subtitle = !hasFocus && selected != null
        ? 'Focus : ${selected.name}'
        : '${catalog.domains.length} domaine(s) applicatif(s)';

    return Column(
      key: const ValueKey('$_keyPrefix-pane'),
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
                  Icon(Icons.domain_rounded, size: 18, color: colors.primary),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Architecte Domaines',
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
                          : _controller.clearDomainManagementChat,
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
                          .inspectDomainManagementAiContext(
                            selectedDomainId: implicitDomainId,
                          );
                      showSpecAiContextDialog(
                        context,
                        inspection: inspection,
                      );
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
                        'Retravaillez vos domaines applicatifs avec l’IA : '
                        'auditez le découpage, renommez ou recadrez des domaines, '
                        'scindez un domaine en déplaçant ses applicatifs et Bounded Contexts, '
                        'fusionnez des domaines redondants ou créez les environnements et applicatifs manquants.',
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
                        agentTitle: 'Architecte Domaines',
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
                          _controller.submitDomainManagementAskUserAnswers(
                            message.id,
                            answers,
                            selectedDomainId: selected?.id,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitDomainManagementAskUserAnswers(
                            message.id,
                            answers,
                            selectedDomainId: selected?.id,
                            askMore: true,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipDomainManagementAskUser(
                            message.id,
                            selectedDomainId: selected?.id,
                          ),
                      onRetry: () => _controller.retryLastDomainManagementTurn(
                        selectedDomainId: selected?.id,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: 'domain_management',
            workshopKind: SpecWorkshopKind.domainManagement,
            title: !hasFocus && selected != null
                ? 'Domaines applicatifs · ${selected.name}'
                : 'Domaines applicatifs',
            contextInspectionBuilder: () => _controller
                .inspectDomainManagementAiContext(
                  selectedDomainId: implicitDomainId,
                ),
            onApplyToNativeAgent: (prompt) async => _send(prompt),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText: !hasFocus && selected != null
              ? 'Retravailler les domaines ou « ${selected.name} »…'
              : 'Créer, fusionner, scinder ou auditer les domaines applicatifs…',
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
