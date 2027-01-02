/// Volet de chat IA dédié à la recherche conversationnelle et au filtrage
/// intelligent des projets du workspace ([ProjectSearchChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/collab/workshop_collab_target.dart';
import '../models/project_search_filters.dart';
import '../services/spec_forge_controller.dart';
import 'collab/workshop_collab_target_factory.dart';
import 'spec_ai_context_dialog.dart';
import 'spec_chat_widgets.dart';
import 'spec_forge_glass.dart';

/// Panneau de conversation IA intégré à [ProjectSearchView] pour simplifier
/// la recherche, l'exploration multi-projets, la comparaison et le filtrage.
class ProjectSearchChatPane extends StatefulWidget {
  /// Crée le volet de chat IA Recherche connecté à [controller].
  const ProjectSearchChatPane({
    required this.controller,
    required this.activeFilters,
    required this.visibleCount,
    required this.totalCount,
    required this.onCollapse,
    this.nowProvider,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// État courant des filtres dans la page « Recherche de projet ».
  final ProjectSearchFilterState activeFilters;

  /// Nombre de projets actuellement visibles après filtrage.
  final int visibleCount;

  /// Nombre total de projets dans le workspace.
  final int totalCount;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Horloge injectable pour les recherches temporelles (tests).
  final DateTime Function()? nowProvider;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<ProjectSearchChatPane> createState() => _ProjectSearchChatPaneState();
}

class _ProjectSearchChatPaneState extends State<ProjectSearchChatPane> {
  static const String _keyPrefix = 'project-search-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final domains = _controller.domainCatalog.domains;
    return <String>[
      if (domains.isNotEmpty)
        'Quels projets impactent le domaine « ${domains.first.name} » et quels objets métiers portent-ils ?',
      'Montre les projets modifiés ces 30 derniers jours qui ont déjà des règles RG ou un chiffrage IT.',
      'Quels projets n’ont encore aucun livrable UX ou QA, ou aucun domaine applicatif lié ?',
      if (widget.totalCount >= 2)
        'Compare les projets les plus avancés du workspace (features, objets, règles, maturité).',
      if (widget.activeFilters.hasActiveFilters)
        'Réinitialise les filtres et montre tous les projets triés par nombre d’objets métiers.',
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
      _controller.sendProjectSearchMessage(
        text,
        activeFilters: widget.activeFilters,
        nowProvider: widget.nowProvider,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.projectSearchChatMessages;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingProjectSearch;
    final prompts = _quickPrompts();
    final scopeSubtitle = widget.totalCount == 0
        ? 'Aucun projet dans ce workspace'
        : '${widget.visibleCount} / ${widget.totalCount} projet(s) affiché(s)';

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
                  Icon(
                    Icons.manage_search_rounded,
                    size: 19,
                    color: colors.primary,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assistant Recherche IA',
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
                          : _controller.clearProjectSearchChat,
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
                          .inspectProjectSearchAiContext(
                            activeFilters: widget.activeFilters,
                            nowProvider: widget.nowProvider,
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
                        'Décrivez en langage naturel ce que vous cherchez : période, domaine applicatif, '
                        'objet métier, règle RG, écran UX, scénario QA, coût ou applicatif impacté. '
                        'L’assistant fouille tous les projets du workspace et ajuste les filtres pour vous.',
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
                        agentTitle: 'Assistant Recherche IA',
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
                          _controller.submitProjectSearchAskUserAnswers(
                            message.id,
                            answers,
                            activeFilters: widget.activeFilters,
                            nowProvider: widget.nowProvider,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitProjectSearchAskUserAnswers(
                            message.id,
                            answers,
                            activeFilters: widget.activeFilters,
                            nowProvider: widget.nowProvider,
                            askMore: true,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipProjectSearchAskUser(
                            message.id,
                            activeFilters: widget.activeFilters,
                            nowProvider: widget.nowProvider,
                          ),
                      onRetry: () => _controller.retryLastProjectSearchTurn(
                        activeFilters: widget.activeFilters,
                        nowProvider: widget.nowProvider,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: 'workspace:project_search',
            workshopKind: SpecWorkshopKind.projectSearch,
            title: 'Recherche multi-projets',
            supportsNativeApply: false,
            contextInspectionBuilder: () =>
                _controller.inspectProjectSearchAiContext(
                  activeFilters: widget.activeFilters,
                  nowProvider: widget.nowProvider,
                ),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText: 'Rechercher un projet, objet, règle RG, domaine…',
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
