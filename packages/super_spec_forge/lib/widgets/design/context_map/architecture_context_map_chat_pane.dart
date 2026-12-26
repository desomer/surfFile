/// Volet de chat IA dédié à l'atelier « Urbanisation & Context Map »
/// (Capability Map, Bounded Contexts, Context Map & Modèle C4)
/// ([ArchitectureContextMapChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../../ai/context_map_ai.dart';
import '../../../models/collab/workshop_collab_target.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../services/spec_forge_controller.dart';
import '../../collab/workshop_collab_target_factory.dart';
import '../../spec_ai_context_dialog.dart';
import '../../spec_chat_widgets.dart';
import '../../spec_forge_prism_scope.dart';
import '../../spec_stage_quick_actions.dart';
import 'context_map_wizard_stepper.dart';

/// Panneau conversationnel avec l'Architecte Entreprise & DDD IA pour
/// construire, auditer et faire évoluer la Capability Map, les Bounded Contexts,
/// le Context Map (relations DDD & dépendances), les Applicatifs et le Modèle C4.
class ArchitectureContextMapChatPane extends StatefulWidget {
  /// Crée le volet de chat connecté à [controller].
  const ArchitectureContextMapChatPane({
    required this.controller,
    required this.stage,
    required this.onCollapse,
    this.stepNumber,
    this.totalSteps,
    this.onAdvanceStage,
    this.focusedDomain,
    this.selectedBoundedContext,
    this.focusedItems = const <ContextMapFocusItem>[],
    this.onRemoveFocusKey,
    this.onClearFocus,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Étape courante du wizard Context Map (pilote le titre et les actions rapides).
  final ContextMapWizardStage stage;

  /// Numéro d'étape affiché (prend en compte les étapes masquées par le prisme).
  final int? stepNumber;

  /// Nombre total d'étapes visibles dans le stepper.
  final int? totalSteps;

  /// Callback optionnel passant à l'étape suivante du stepper.
  final VoidCallback? onAdvanceStage;

  /// Domaine filtré le cas échéant.
  final FunctionalDomain? focusedDomain;

  /// Bounded Context actuellement sélectionné, le cas échéant.
  final BoundedContext? selectedBoundedContext;

  /// Éléments explicitement ciblés pour le focus prioritaire IA.
  final List<ContextMapFocusItem> focusedItems;

  /// Retire un élément du focus prioritaire IA par sa `focusKey`.
  final ValueChanged<String>? onRemoveFocusKey;

  /// Vide complètement le focus prioritaire IA.
  final VoidCallback? onClearFocus;

  /// Callback repliant le volet sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<ArchitectureContextMapChatPane> createState() =>
      _ArchitectureContextMapChatPaneState();
}

class _ArchitectureContextMapChatPaneState
    extends State<ArchitectureContextMapChatPane> {
  static const String _keyPrefix = 'context-map-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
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
      _controller.sendArchitectureChatMessage(
        text,
        activeTabLabel: widget.stage.shortLabel,
        focusedDomainId: widget.focusedDomain?.id,
        focusedBoundedContextId: widget.selectedBoundedContext?.id,
        focusedItems: widget.focusedItems,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.architectureChatMessages;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;
    final showContextInspector =
        !isLight &&
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
          notionId: ContextMapWizardNotions.aiContextInspector,
        );
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingArchitectureChat;
    final stage = widget.stage;
    final effectiveStepNumber = widget.stepNumber ?? stage.stepNumber;
    final effectiveTotalSteps =
        widget.totalSteps ?? ContextMapWizardStage.values.length;
    final quickActions = buildContextMapStageQuickActions(
      stage: stage,
      catalog: _controller.domainCatalog,
      focusedDomain: widget.focusedDomain,
      selectedBoundedContext: widget.selectedBoundedContext,
      onSendPrompt: _send,
    );
    final scopeSuffix = widget.selectedBoundedContext != null
        ? ' · ${widget.selectedBoundedContext!.name}'
        : (widget.focusedDomain != null
              ? ' · ${widget.focusedDomain!.name}'
              : '');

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
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: colors.primaryContainer,
                    child: Icon(
                      stage.icon,
                      size: 16,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${stage.agentTitle} · Étape $effectiveStepNumber/$effectiveTotalSteps',
                          key: const ValueKey('$_keyPrefix-stage-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (!isLight)
                          Text(
                            '${stage.subtitle}$scopeSuffix',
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
                      onPressed: busy ? null : _controller.clearArchitectureChat,
                    ),
                  IconButton(
                    key: const ValueKey('$_keyPrefix-collapse'),
                    tooltip: 'Masquer le chat IA',
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    onPressed: widget.onCollapse,
                  ),
                ],
              ),
              if (showContextInspector ||
                  canEdit ||
                  widget.onAdvanceStage != null) ...[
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
                              .inspectArchitectureAiContext(
                                activeTabLabel: stage.shortLabel,
                                focusedDomainId: widget.focusedDomain?.id,
                                focusedBoundedContextId:
                                    widget.selectedBoundedContext?.id,
                                focusedItems: widget.focusedItems,
                              );
                          showSpecAiContextDialog(
                            context,
                            inspection: inspection,
                          );
                        },
                      ),
                    if (canEdit)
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
                    if (widget.onAdvanceStage != null)
                      FilledButton.tonalIcon(
                        key: const ValueKey('$_keyPrefix-next-stage'),
                        onPressed: busy ? null : widget.onAdvanceStage,
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.navigate_next_rounded, size: 17),
                        label: const Text('Étape suivante'),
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
                        'Co-concevez l’étape « ${stage.shortLabel} » avec ${stage.agentTitle} : '
                        '${stage.subtitle}. Utilisez une action rapide ci-dessous ou décrivez votre besoin.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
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
                        agentTitle: stage.agentTitle,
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
                          _controller.submitArchitectureAskUserAnswers(
                            message.id,
                            answers,
                            activeTabLabel: stage.shortLabel,
                            focusedDomainId: widget.focusedDomain?.id,
                            focusedBoundedContextId:
                                widget.selectedBoundedContext?.id,
                            focusedItems: widget.focusedItems,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitArchitectureAskUserAnswers(
                            message.id,
                            answers,
                            activeTabLabel: stage.shortLabel,
                            focusedDomainId: widget.focusedDomain?.id,
                            focusedBoundedContextId:
                                widget.selectedBoundedContext?.id,
                            focusedItems: widget.focusedItems,
                            askMore: true,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipArchitectureAskUser(
                            message.id,
                            activeTabLabel: stage.shortLabel,
                            focusedDomainId: widget.focusedDomain?.id,
                            focusedBoundedContextId:
                                widget.selectedBoundedContext?.id,
                            focusedItems: widget.focusedItems,
                          ),
                      onRetry: () => _controller.retryLastArchitectureTurn(
                        activeTabLabel: stage.shortLabel,
                        focusedDomainId: widget.focusedDomain?.id,
                        focusedBoundedContextId:
                            widget.selectedBoundedContext?.id,
                        focusedItems: widget.focusedItems,
                      ),
                    );
                  },
                ),
        ),
        if (widget.focusedItems.isNotEmpty)
          Container(
            key: const ValueKey('$_keyPrefix-focus-bar'),
            padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.32),
              border: Border(
                top: BorderSide(color: colors.primary.withValues(alpha: 0.35)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.center_focus_strong_rounded,
                      size: 15,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Focus IA (${widget.focusedItems.length})',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (widget.onClearFocus != null)
                      TextButton(
                        key: const ValueKey('$_keyPrefix-focus-clear'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 24),
                        ),
                        onPressed: widget.onClearFocus,
                        child: const Text('Tout retirer'),
                      ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 84),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final item in widget.focusedItems)
                          InputChip(
                            key: ValueKey(
                              '$_keyPrefix-focus-chip-${item.focusKey}',
                            ),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            avatar: Icon(
                              iconForContextMapFocusKind(item.kind),
                              size: 14,
                              color: colors.primary,
                            ),
                            tooltip:
                                '${item.kind.label} : ${item.label}'
                                '${item.subtitle.isEmpty ? '' : ' (${item.subtitle})'}',
                            label: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 230),
                              child: Text(
                                '${item.kind.shortLabel} · ${item.label}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            onDeleted: widget.onRemoveFocusKey == null
                                ? null
                                : () =>
                                      widget.onRemoveFocusKey!(item.focusKey),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (canEdit)
          SpecChatQuickActionsBar(
            barKey: ValueKey('$_keyPrefix-${stage.name}-quick-actions'),
            sending: busy,
            actions: quickActions,
          ),
        if (canEdit)
          SpecChatComposer(
            conversationUsages: messages.map((m) => m.usage),
            workshopCollab: WorkshopCollabTargetFactory.build(
              controller: _controller,
              scopeKey:
                  'context_map:${widget.focusedDomain?.id ?? 'workspace'}:${stage.name}',
              workshopKind: SpecWorkshopKind.contextMap,
              title: 'Urbanisme SI · ${stage.shortLabel}',
              subtitle: widget.focusedDomain?.name ?? 'Workspace complet',
              contextInspectionBuilder: () =>
                  _controller.inspectArchitectureAiContext(
                    activeTabLabel: stage.shortLabel,
                    focusedDomainId: widget.focusedDomain?.id,
                    focusedBoundedContextId: widget.selectedBoundedContext?.id,
                    focusedItems: widget.focusedItems,
                  ),
              onApplyToNativeAgent: (prompt) async => _send(prompt),
            ),
            keyPrefix: _keyPrefix,
            sending: busy,
            hintText: widget.focusedItems.isNotEmpty
                ? 'Agir sur ${widget.focusedItems.take(2).map((i) => i.label).join(', ')}${widget.focusedItems.length > 2 ? '…' : ''}…'
                : 'Échanger avec ${stage.agentTitle} (${stage.shortLabel})…',
            onSend: (text, attachments) =>
                _send(text, attachments: attachments),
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
              color: colors.surfaceContainerLow,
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
