/// Volet de chat IA dédié à la création et l'évolution des tâches récurrentes
/// Run et de leur diagramme d'Ishikawa IT ([RunChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/collab/workshop_collab_target.dart';
import '../../models/run/run_recurring_task.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_focus.dart';
import '../spec_chat_widgets.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';

/// Conversation avec l'Assistant SRE & Run pour ajouter, structurer et
/// enrichir les tâches récurrentes, leur usage, leur scope et leurs actions
/// Ishikawa IT.
class RunChatPane extends StatefulWidget {
  /// Crée le volet de chat IA Run connecté à [controller].
  const RunChatPane({
    required this.controller,
    required this.selectedTask,
    required this.onCollapse,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Tâche récurrente actuellement sélectionnée dans l'atelier, le cas échéant.
  final RunRecurringTask? selectedTask;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<RunChatPane> createState() => _RunChatPaneState();
}

class _RunChatPaneState extends State<RunChatPane> {
  static const String _keyPrefix = 'run-chat';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  String? _focusedTaskId(SpecChatFocus focus) => focus.items.isEmpty
      ? widget.selectedTask?.id
      : (focus.items.length == 1 ? focus.items.keys.first : null);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final task = widget.selectedTask;
    return <String>[
      'Ajoute une tâche récurrente hebdomadaire de test de restauration des sauvegardes avec usage, scope et diagramme d’Ishikawa IT.',
      'Crée une tâche quotidienne de surveillance de la latence API, saturation pool SQL et erreurs 5xx.',
      'Propose une tâche mensuelle d’audit FinOps et nettoyage des ressources cloud orphelines.',
      if (task != null)
        'Enrichis le diagramme d’Ishikawa IT de ${task.code} (« ${task.title} ») avec des actions de diagnostic, remédiation et prévention.',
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
      _controller.sendRunMessage(
        focus.request(text, requestsMoreQuestions: requestsMoreQuestions),
        focusedTaskId: _focusedTaskId(focus),
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.runChatMessages;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending || !SpecForgePrismScope.of(context).canEdit;
    final sendingThis = _controller.isSendingRun;
    final focus = SpecChatFocus.watch(context);
    final focusedId = _focusedTaskId(focus);
    final catalog = _controller.runCatalog;
    final selectedTask = focus.items.isEmpty
        ? widget.selectedTask
        : catalog.taskById(focusedId);
    final prompts = focus.items.isEmpty
        ? _quickPrompts()
        : const [
            'Enrichis les diagrammes d’Ishikawa IT des tâches cochées avec des actions de diagnostic, remédiation et prévention.',
            'Vérifie la cadence, les prérequis et les critères de succès des tâches cochées.',
          ];
    final scopeSubtitle = selectedTask != null
        ? '${selectedTask.code} · ${selectedTask.title}'
        : 'Catalogue Run (${catalog.tasks.length} tâche(s))';

    return Column(
      key: const ValueKey('run-chat-pane'),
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
                    Icons.autorenew_rounded,
                    size: 18,
                    color: colors.primary,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assistant SRE & Run',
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
                      onPressed: busy ? null : _controller.clearRunChat,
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
                      final inspection = _controller.inspectRunAiContext(
                        focusedTaskId: focusedId,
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
                        'Décrivez une tâche récurrente d’exploitation ou un incident IT récurrent : '
                        'l’assistant génère la tâche complète (cadence, usage, scope technique) et son diagramme d’Ishikawa des actions possibles.',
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
                        agentTitle: 'Assistant SRE & Run',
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
                          _controller.submitRunAskUserAnswers(
                            message.id,
                            answers,
                            focusedTaskId: widget.selectedTask?.id,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitRunAskUserAnswers(
                            message.id,
                            answers,
                            focusedTaskId: widget.selectedTask?.id,
                            askMore: true,
                          ),
                      onSkipAskUser: () => _controller.skipRunAskUser(
                        message.id,
                        focusedTaskId: widget.selectedTask?.id,
                      ),
                      onRetry: () => _controller.retryLastRunTurn(
                        focusedTaskId: widget.selectedTask?.id,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: 'run_tasks:${focusedId ?? 'catalog'}',
            workshopKind: SpecWorkshopKind.runTasks,
            title: selectedTask != null
                ? 'Tâche Run ${selectedTask.code} — ${selectedTask.title}'
                : 'Tâches récurrentes Run & SRE',
            contextInspectionBuilder: () => _controller.inspectRunAiContext(
              focusedTaskId: focusedId,
            ),
            onApplyToNativeAgent: (prompt) async => _send(prompt),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText: selectedTask != null
              ? 'Ajouter une tâche ou enrichir ${selectedTask.code}…'
              : 'Ajouter une tâche récurrente Run par chat…',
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
