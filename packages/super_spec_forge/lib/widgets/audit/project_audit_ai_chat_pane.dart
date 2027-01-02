/// Volet de conversation IA dédié à la Revue & Audit transversal du projet
/// ([ProjectAuditAiChatPane]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/collab/workshop_collab_target.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_widgets.dart';
import '../spec_forge_glass.dart';

/// Préfixe des clés de widgets du chat IA d'audit projet.
const String projectAuditChatKeyPrefix = 'project-audit-chat';

/// Volet latéral de l'agent IA « Auditeur Qualité & Architecte Spécification Projet ».
class ProjectAuditAiChatPane extends StatefulWidget {
  /// Crée le volet connecté au [controller].
  const ProjectAuditAiChatPane({
    required this.controller,
    required this.onCollapse,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal de `super_spec_forge`.
  final SpecForgeController controller;

  /// Callback de repli du panneau de chat.
  final VoidCallback onCollapse;

  /// Sélecteur optionnel de fichiers.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant la présence d'un média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images/fichiers du presse-papiers sur `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<ProjectAuditAiChatPane> createState() => _ProjectAuditAiChatPaneState();
}

class _ProjectAuditAiChatPaneState extends State<ProjectAuditAiChatPane> {
  final ScrollController _scrollController = ScrollController();
  int _lastRenderedMessageCount = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottomSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final messages = project.projectAudit.chatMessages;
    final sending = widget.controller.isSending;
    final sendingAudit = widget.controller.isSendingProjectAudit;

    if (messages.length != _lastRenderedMessageCount || sendingAudit) {
      _lastRenderedMessageCount = messages.length;
      _scrollToBottomSoon();
    }

    return Container(
      color: SpecForgeGlass.fill(colors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.fact_check_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Auditeur Projet / Évolution IA',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Cohérence 360°, risques & Go / No-Go',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message:
                          'Poser des questions de levée de doute avant chiffrage',
                      child: IconButton(
                        key: const ValueKey(
                          '$projectAuditChatKeyPrefix-ask-more',
                        ),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: sending
                            ? null
                            : () => widget.controller.sendProjectAuditMessage(
                                '',
                                requestsMoreQuestions: true,
                              ),
                        icon: const Icon(Icons.quiz_outlined),
                      ),
                    ),
                    if (messages.isNotEmpty)
                      Tooltip(
                        message: 'Effacer l’historique de ce chat',
                        child: IconButton(
                          key: const ValueKey(
                            '$projectAuditChatKeyPrefix-clear',
                          ),
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          onPressed: sending
                              ? null
                              : widget.controller.clearProjectAuditChat,
                          icon: const Icon(Icons.delete_sweep_outlined),
                        ),
                      ),
                    Tooltip(
                      message: 'Replier le chat IA',
                      child: IconButton(
                        key: const ValueKey(
                          '$projectAuditChatKeyPrefix-collapse',
                        ),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: widget.onCollapse,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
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
                      keyPrefix: projectAuditChatKeyPrefix,
                      onPressed: () {
                        final inspection = widget.controller
                            .inspectProjectAuditAiContext();
                        if (inspection != null) {
                          showSpecAiContextDialog(
                            context,
                            inspection: inspection,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: messages.isEmpty && !sendingAudit
                ? _buildEmptyState(context, theme, colors, sending)
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(14),
                    itemCount: messages.length + (sendingAudit ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= messages.length) {
                        return SpecStreamingBubble(
                          keyPrefix: projectAuditChatKeyPrefix,
                          agentTitle: 'Auditeur Projet / Évolution',
                          status: widget.controller.streamingStatus,
                          partialText: widget.controller.streamingMessage,
                          toolTraces: widget.controller.streamingToolTraces,
                          startedAt: widget.controller.streamingStartedAt,
                          liveUsage: widget.controller.streamingLiveUsage,
                          streamedCharCount:
                              widget.controller.streamingCharCount,
                          onStop: widget.controller.stopAiGeneration,
                        );
                      }
                      final msg = messages[index];
                      return SpecChatMessageTile(
                        keyPrefix: projectAuditChatKeyPrefix,
                        message: msg,
                        sending: sending,
                        aiService: widget.controller.aiService,
                        onSubmitAskUser: (answers) => widget.controller
                            .submitProjectAuditAskUserAnswers(msg.id, answers),
                        onAskMore: (answers) async {
                          await widget.controller
                              .submitProjectAuditAskUserAnswers(
                                msg.id,
                                answers,
                              );
                          if (!widget.controller.isSending) {
                            await widget.controller.sendProjectAuditMessage(
                              '',
                              requestsMoreQuestions: true,
                            );
                          }
                        },
                        onSkipAskUser: () =>
                            widget.controller.skipProjectAuditAskUser(msg.id),
                        onRetry: widget.controller.retryLastProjectAuditTurn,
                      );
                    },
                  ),
          ),
          SpecChatComposer(
            conversationUsages: messages.map((m) => m.usage),
            workshopCollab: WorkshopCollabTargetFactory.build(
              controller: widget.controller,
              scopeKey: 'audit:${project.id}',
              workshopKind: SpecWorkshopKind.projectAudit,
              title: 'Audit Projet 360° — ${project.name}',
              contextInspectionBuilder: () =>
                  widget.controller.inspectProjectAuditAiContext(),
              onApplyToNativeAgent: (prompt) =>
                  widget.controller.sendProjectAuditMessage(prompt),
            ),
            keyPrefix: projectAuditChatKeyPrefix,
            sending: sending,
            hintText:
                'Demandez un audit 360°, une revue des risques ou un avis Go/No-Go…',
            onSend: (text, attachments) => widget.controller
                .sendProjectAuditMessage(text, attachments: attachments),
            onStop: widget.controller.stopAiGeneration,
            pickAttachments: widget.pickAttachments,
            pasteAttachments: widget.pasteAttachments,
            hasClipboardMedia: widget.hasClipboardMedia,
            pasteClipboardMedia: widget.pasteClipboardMedia,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    bool sending,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: SpecForgeGlass.fill(colors),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Audit transversal 360° avant chiffrage',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'L’auditeur IA inspecte l’ensemble des initiatives, features, objets métiers, règles RG, parcours UX et tests BDD/TDD pour détecter les contradictions sémantiques, trous fonctionnels et risques de chiffrage.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const ValueKey('$projectAuditChatKeyPrefix-kickoff-btn'),
                  onPressed: sending
                      ? null
                      : () => widget.controller.sendProjectAuditMessage(
                          'Réalise un audit transversal 360° complet du projet avant estimation de coût IT : identifie les contradictions inter-features, les trous fonctionnels, les angles morts sécurité/RGPD/performance et enregistre tes constats structurés.',
                        ),
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('Lancer l’audit IA complet'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.compare_arrows_rounded, size: 15),
                label: const Text('Contradictions inter-features'),
                onPressed: sending
                    ? null
                    : () => widget.controller.sendProjectAuditMessage(
                        'Recherche les contradictions, doublons de responsabilité ou divergences de cycle de vie entre toutes les features du projet.',
                      ),
              ),
              ActionChip(
                avatar: const Icon(Icons.shield_outlined, size: 15),
                label: const Text('Angles morts sécurité / ENF'),
                onPressed: sending
                    ? null
                    : () => widget.controller.sendProjectAuditMessage(
                        'Audite les exigences non fonctionnelles (sécurité, habilitations, RGPD, résilience, performance, reprise sur erreur) manquantes ou sous-spécifiées.',
                      ),
              ),
              ActionChip(
                avatar: const Icon(Icons.gavel_rounded, size: 15),
                label: const Text('Avis Go / No-Go avant chiffrage'),
                onPressed: sending
                    ? null
                    : () => widget.controller.sendProjectAuditMessage(
                        'Évalue la maturité globale du projet et propose une décision argumentée Go / Go sous réserve / No-Go (avec la liste des réserves à lever) avant le passage au chiffrage IT.',
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
