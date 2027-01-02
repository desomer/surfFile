/// Panneau de chat IA spécialisé pour l'étape active du wizard QA BDD/TDD ([QaStageAiChatPane]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/collab/workshop_collab_target.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/spec_forge_page_visibility.dart';
import '../services/spec_forge_controller.dart';
import 'collab/workshop_collab_target_factory.dart';
import 'feature_closure_view.dart' show ClosedFeatureChatNotice;
import 'spec_ai_context_dialog.dart';
import 'spec_chat_widgets.dart';
import 'spec_chat_focus.dart';
import 'spec_forge_glass.dart';
import 'spec_forge_prism_scope.dart';
import 'spec_stage_quick_actions.dart';

/// Préfixe des clés de widgets du chat des étapes du wizard QA BDD/TDD.
const String qaChatKeyPrefix = 'qa-chat';

/// Affiche le dialogue spécialisé de l'étape QA active, les cartes `VibeAskUserCard`,
/// les pièces jointes / presse-papiers et les contrôles d'avancement du wizard QA.
class QaStageAiChatPane extends StatefulWidget {
  /// Crée le panneau de chat QA connecté au [controller].
  const QaStageAiChatPane({
    required this.controller,
    this.chatWidthFraction,
    this.onCycleChatSize,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Proportion courante de la zone de chat (utilisée pour l'icône de réduction).
  final double? chatWidthFraction;

  /// Callback appelé au clic sur l'icône cyclique de réduction (0 % / 30 % / 50 %).
  final VoidCallback? onCycleChatSize;

  /// Sélecteur optionnel de fichiers (remplace [VibeChatAttachment.pickFiles] en test).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers (remplace [VibeChatAttachment.fromClipboard] en test).
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant si le presse-papiers contient une image ou des fichiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images/fichiers du presse-papiers lors d'un `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<QaStageAiChatPane> createState() => _QaStageAiChatPaneState();
}

class _QaStageAiChatPaneState extends State<QaStageAiChatPane> {
  final _scrollController = ScrollController();
  QaForgeStage? _lastStage;
  int _lastMessageCount = 0;
  bool _attachBriefDirectly = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const [],
    bool includeBriefDocuments = false,
  }) => widget.controller.sendQaUserMessage(
    text,
    requestsMoreQuestions: requestsMoreQuestions,
    attachments: attachments,
    includeBriefDocuments: includeBriefDocuments,
    applyFocus: SpecChatFocus.read(context).addToPrompt,
  );

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) return const SizedBox.shrink();

    final stage = project.qaSpec.currentStage;
    final stageState = project.qaSpec.stageStateFor(stage);
    final messages = stageState.messages;
    if (_lastStage != stage || messages.length != _lastMessageCount) {
      _lastStage = stage;
      _lastMessageCount = messages.length;
      _scrollToBottom();
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isLocked = widget.controller.isActiveFeatureLocked;
    final isBusy = widget.controller.isSending || isLocked;
    final isSendingThisStage =
        widget.controller.isSendingQa &&
        widget.controller.sendingQaStage == stage;
    final visibleStages = QaForgeStage.values
        .where(
          (candidate) => SpecForgePageVisibilityScope.isNotionVisible(
            context,
            descriptor: SpecForgePageVisibilityCatalog.qaWizard,
            notionId: QaWizardNotions.forStage(candidate),
          ),
        )
        .toList();
    QaForgeStage? nextVisibleStage;
    for (final candidate in visibleStages) {
      if (candidate.index > stage.index) {
        nextVisibleStage = candidate;
        break;
      }
    }
    final stepNumber = visibleStages.contains(stage)
        ? visibleStages.indexOf(stage) + 1
        : stage.stepNumber;
    final totalSteps = visibleStages.isEmpty
        ? QaForgeStage.values.length
        : visibleStages.length;

    return Column(
      key: const ValueKey('qa-stage-ai-chat-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _QaAgentHeader(
          stage: stage,
          stepNumber: stepNumber,
          totalSteps: totalSteps,
          stageState: stageState,
          isSending: isBusy,
          briefDocuments: project.briefDocuments,
          attachBriefDirectly: _attachBriefDirectly,
          onToggleAttachBriefDirectly: (next) =>
              setState(() => _attachBriefDirectly = next),
          chatWidthFraction: widget.chatWidthFraction,
          onCycleChatSize: widget.onCycleChatSize,
          onClearChat: widget.controller.clearQaStageChat,
          onShowContext: () {
            final inspection = SpecChatFocus.read(context).inspection(
              widget.controller.inspectQaStageAiContext(stage),
            );
            if (inspection != null) {
              showSpecAiContextDialog(context, inspection: inspection);
            }
          },
          onAskMore: () => _send(
            '',
            requestsMoreQuestions: true,
          ),
          onAdvanceStage: nextVisibleStage == null
              ? null
              : () => widget.controller.goToQaStage(
                  nextVisibleStage!,
                  validateCurrent: true,
                ),
        ),
        Expanded(
          child: messages.isEmpty && !isSendingThisStage
              ? _EmptyQaStageChatPlaceholder(
                  stage: stage,
                  isSending: isBusy,
                  onStart: () => widget.controller.kickoffQaStageIfEmpty(stage),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(14),
                  itemCount: messages.length + (isSendingThisStage ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return SpecStreamingBubble(
                        keyPrefix: qaChatKeyPrefix,
                        agentTitle: stage.agentTitle,
                        status: widget.controller.streamingStatus,
                        partialText: widget.controller.streamingMessage,
                        toolTraces: widget.controller.streamingToolTraces,
                        startedAt: widget.controller.streamingStartedAt,
                        liveUsage: widget.controller.streamingLiveUsage,
                        streamedCharCount: widget.controller.streamingCharCount,
                        onStop: widget.controller.stopAiGeneration,
                      );
                    }
                    final msg = messages[index];
                    return SpecChatMessageTile(
                      keyPrefix: qaChatKeyPrefix,
                      message: msg,
                      sending: isBusy,
                      aiService: widget.controller.aiService,
                      onSubmitAskUser: (answers) => widget.controller
                          .submitQaAskUserAnswers(
                            msg.id,
                            answers,
                            applyFocus: SpecChatFocus.read(context).addToPrompt,
                          ),
                      onAskMore: (answers) =>
                          widget.controller.submitQaAskUserAnswers(
                            msg.id,
                            answers,
                            askMore: true,
                            applyFocus: SpecChatFocus.read(context).addToPrompt,
                          ),
                      onSkipAskUser: () => widget.controller.skipQaAskUser(
                        msg.id,
                        applyFocus: SpecChatFocus.read(context).addToPrompt,
                      ),
                      onRetry: () => widget.controller.retryLastFailedQaTurn(),
                    );
                  },
                ),
        ),
        if (stageState.readyToAdvance && nextVisibleStage != null)
          Container(
            color: colors.tertiaryContainer.withValues(alpha: 0.45),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 18,
                      color: colors.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${stage.agentTitle} indique que cette étape QA est prête pour la suivante.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onTertiaryContainer,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('qa-stage-ready-advance-btn'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: isBusy
                      ? null
                      : () => widget.controller.goToQaStage(
                          nextVisibleStage!,
                          validateCurrent: true,
                        ),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: Text(
                    'Passer à : ${nextVisibleStage.shortLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        if (isLocked)
          const ClosedFeatureChatNotice()
        else
          SpecChatComposer(
            quickActions: SpecChatQuickActionsBar(
              barKey: ValueKey('$qaChatKeyPrefix-${stage.name}-quick-actions'),
              sending: isBusy,
              actions: buildQaStageQuickActions(
                project: project,
                stage: stage,
                onSendPrompt: _send,
                onAnalyzeWithBriefDirect: () => _send(
                  'Consulte l’index des documents de brief puis utilise search_brief_documents et read_brief_document sur les sections pertinentes pour compléter l’étape QA « ${stage.title} ».',
                ),
              ),
            ),
            conversationUsages: messages.map((m) => m.usage),
            briefDocuments: project.briefDocuments,
            attachBriefDirectly: _attachBriefDirectly,
            onClearAttachBriefDirectly: () =>
                setState(() => _attachBriefDirectly = false),
            workshopCollab: WorkshopCollabTargetFactory.build(
              controller: widget.controller,
              scopeKey:
                  'qa:${project.id}:${project.activeFeatureId}:${stage.name}',
              workshopKind: SpecWorkshopKind.qa,
              title: 'QA · ${stage.title} — ${project.name}',
              subtitle: project.activeFeature.name,
              contextInspectionBuilder: () =>
                  widget.controller.inspectQaStageAiContext(stage),
              onApplyToNativeAgent: _send,
            ),
            keyPrefix: qaChatKeyPrefix,
            sending: isBusy,
            hintText:
                'Répondre, joindre ou coller (Ctrl+V) pour ${stage.agentTitle}…',
            onSend: (text, attachments) => _send(
              text,
              attachments: attachments,
            ),
            onSendWithBrief: (text, attachments, includeBrief) =>
                _send(
                  text,
                  attachments: attachments,
                  includeBriefDocuments: includeBrief,
                ),
            onStop: widget.controller.stopAiGeneration,
            pickAttachments: widget.pickAttachments,
            pasteAttachments: widget.pasteAttachments,
            hasClipboardMedia: widget.hasClipboardMedia,
            pasteClipboardMedia: widget.pasteClipboardMedia,
          ),
      ],
    );
  }
}

class _QaAgentHeader extends StatelessWidget {
  const _QaAgentHeader({
    required this.stage,
    required this.stepNumber,
    required this.totalSteps,
    required this.stageState,
    required this.isSending,
    required this.briefDocuments,
    required this.attachBriefDirectly,
    required this.onToggleAttachBriefDirectly,
    required this.chatWidthFraction,
    required this.onCycleChatSize,
    required this.onClearChat,
    required this.onShowContext,
    required this.onAskMore,
    required this.onAdvanceStage,
  });

  final QaForgeStage stage;
  final int stepNumber;
  final int totalSteps;
  final QaStageState stageState;
  final bool isSending;
  final List<VibeChatAttachment> briefDocuments;
  final bool attachBriefDirectly;
  final ValueChanged<bool> onToggleAttachBriefDirectly;
  final double? chatWidthFraction;
  final VoidCallback? onCycleChatSize;
  final VoidCallback onClearChat;
  final VoidCallback onShowContext;
  final VoidCallback onAskMore;
  final VoidCallback? onAdvanceStage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currentPct = ((chatWidthFraction ?? 0.5) * 100).round();
    final isCompactPreset = (chatWidthFraction ?? 0.5) <= 0.32;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  stage.icon,
                  size: 18,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${stage.agentTitle} · Étape QA $stepNumber/$totalSteps',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      stage.agentSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (stageState.messages.isNotEmpty)
                IconButton(
                  key: const ValueKey('qa-chat-clear-btn'),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Effacer la conversation',
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  onPressed: isSending ? null : onClearChat,
                ),
              if (onCycleChatSize != null)
                IconButton(
                  key: const ValueKey('qa-chat-cycle-size-btn'),
                  visualDensity: VisualDensity.compact,
                  tooltip: isCompactPreset
                      ? 'Masquer le chat IA ($currentPct % → 0 %)'
                      : 'Réduire le chat IA ($currentPct % → 30 %)',
                  onPressed: onCycleChatSize,
                  icon: Icon(
                    isCompactPreset
                        ? Icons.first_page_rounded
                        : Icons.chevron_left_rounded,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (briefDocuments.isNotEmpty)
                SpecBriefDirectToggleChip(
                  chipKey: const ValueKey(
                    '$qaChatKeyPrefix-brief-direct-toggle',
                  ),
                  briefDocuments: briefDocuments,
                  selected: attachBriefDirectly,
                  enabled: !isSending,
                  onChanged: onToggleAttachBriefDirectly,
                ),
              SpecChatContextButton(
                keyPrefix: qaChatKeyPrefix,
                onPressed: onShowContext,
              ),
              if (stageState.messages.isNotEmpty)
                OutlinedButton.icon(
                  key: const ValueKey('qa-stage-ask-more-btn'),
                  onPressed: isSending ? null : onAskMore,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.quiz_outlined, size: 15),
                  label: const Text(
                    '+ Questions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (onAdvanceStage != null)
                FilledButton.tonalIcon(
                  key: const ValueKey('qa-stage-validate-next-btn'),
                  onPressed: isSending ? null : onAdvanceStage,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.navigate_next_rounded, size: 17),
                  label: const Text(
                    'Valider & Suivant',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyQaStageChatPlaceholder extends StatelessWidget {
  const _EmptyQaStageChatPlaceholder({
    required this.stage,
    required this.isSending,
    required this.onStart,
  });

  final QaForgeStage stage;
  final bool isSending;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(stage.icon, size: 40, color: colors.primary),
            const SizedBox(height: 12),
            Text(
              'Agent ${stage.agentTitle}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              stage.agentSubtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Les échanges IA restent en attente jusqu’à votre clic sur « Commencer » ou l’envoi d’un premier message.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('qa-stage-kickoff-btn'),
              onPressed: isSending ? null : onStart,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Commencer'),
            ),
          ],
        ),
      ),
    );
  }
}
