/// Panneau de chat global pour poser des questions transverses sur l'ensemble du projet ([GlobalQuestionChatPane]).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/collab/workshop_collab_target.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../services/spec_forge_controller.dart';
import 'collab/workshop_collab_launcher_bar.dart';
import 'collab/workshop_collab_target_factory.dart';
import 'spec_ai_context_dialog.dart';
import 'spec_chat_widgets.dart';
import 'spec_forge_glass.dart';
import 'spec_stage_quick_actions.dart';
import 'workspace/markdown_viewer_dialog.dart';

/// Chat IA dédié aux questions globales sur le projet (lexique, cadrage, cahier d'exigence, objets et règles).
class GlobalQuestionChatPane extends StatefulWidget {
  /// Crée le panneau connecté au [controller].
  const GlobalQuestionChatPane({
    required this.controller,
    this.onNavigateToSpec,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Callback optionnel pour revenir vers les projets si aucun projet n'est ouvert.
  final VoidCallback? onNavigateToSpec;

  /// Sélecteur optionnel de fichiers.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant la présence de média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images/fichiers du presse-papiers sur `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Substitut optionnel de la WebView dans le visualiseur Markdown/Mermaid (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour le visualiseur Markdown/Mermaid (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  @override
  State<GlobalQuestionChatPane> createState() => _GlobalQuestionChatPaneState();
}

class _GlobalQuestionChatPaneState extends State<GlobalQuestionChatPane> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final List<VibeChatAttachment> _pendingAttachments = [];
  String? _attachmentError;
  bool _attachBriefDirectly = false;
  int _lastCount = 0;

  static const List<String> _suggestedQuestions = [
    'Résume l’architecture métier, les acteurs et les règles critiques.',
    'Génère une synthèse Markdown avec diagramme Mermaid de l’architecture et des flux.',
    'Quelles incohérences ou zones d’ombre restent à traiter ?',
    'Quelles règles de gestion RG-xxx s’appliquent à chaque objet métier ?',
    'Le vocabulaire du lexique est-il bien respecté partout ?',
  ];

  @override
  void dispose() {
    _inputController.dispose();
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

  void _appendPendingAttachments(Iterable<VibeChatAttachment> incoming) {
    final usedNames = <String>{for (final a in _pendingAttachments) a.name};
    for (final attachment in incoming) {
      var candidateName = attachment.name;
      if (usedNames.contains(candidateName)) {
        final dot = candidateName.lastIndexOf('.');
        final stem = dot > 0 ? candidateName.substring(0, dot) : candidateName;
        final ext = dot > 0 ? candidateName.substring(dot) : '';
        var suffix = 2;
        while (usedNames.contains('$stem-$suffix$ext')) {
          suffix++;
        }
        candidateName = '$stem-$suffix$ext';
      }
      usedNames.add(candidateName);
      _pendingAttachments.add(
        candidateName == attachment.name
            ? attachment
            : attachment.withName(candidateName),
      );
    }
  }

  Future<void> _attachFromPicker() async {
    if (widget.controller.isSending) return;
    setState(() => _attachmentError = null);
    try {
      final picker = widget.pickAttachments ?? VibeChatAttachment.pickFiles;
      final picked = await picker();
      if (!mounted || picked.isEmpty) return;
      setState(() => _appendPendingAttachments(picked));
    } on FormatException catch (e) {
      if (mounted) setState(() => _attachmentError = e.message);
    } on FileSystemException catch (e) {
      if (mounted) {
        setState(() => _attachmentError = 'Lecture impossible : ${e.message}');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _attachmentError = 'Import impossible : $e');
      }
    }
  }

  Future<void> _attachFromClipboard() async {
    if (widget.controller.isSending) return;
    setState(() => _attachmentError = null);
    try {
      final paster = widget.pasteAttachments ?? VibeChatAttachment.fromClipboard;
      final pasted = await paster();
      if (!mounted) return;
      if (pasted.isEmpty) {
        setState(
          () => _attachmentError =
              'Aucune image, fichier ou texte trouvé dans le presse-papiers.',
        );
        return;
      }
      setState(() => _appendPendingAttachments(pasted));
    } catch (e) {
      if (mounted) {
        setState(
          () => _attachmentError = 'Collage presse-papiers impossible : $e',
        );
      }
    }
  }

  Future<void> _attachMediaFromShortcut() async {
    if (widget.controller.isSending) return;
    try {
      final paster =
          widget.pasteClipboardMedia ??
          (widget.hasClipboardMedia != null ? widget.pasteAttachments : null) ??
          VibeChatAttachment.fromClipboardImagesOrFiles;
      final pasted = await paster();
      if (!mounted || pasted.isEmpty) return;
      setState(() => _appendPendingAttachments(pasted));
    } catch (_) {}
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (widget.controller.isSending || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (event.logicalKey == LogicalKeyboardKey.enter &&
        !keyboard.isShiftPressed) {
      _send();
      return KeyEventResult.handled;
    }
    final isCtrlOrMetaV =
        event.logicalKey == LogicalKeyboardKey.keyV &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed;
    if (!isCtrlOrMetaV) return KeyEventResult.ignored;

    final hasMedia =
        (widget.hasClipboardMedia ??
            VibeChatAttachment.hasClipboardImageOrFiles)();
    if (!hasMedia) return KeyEventResult.ignored;
    unawaited(_attachMediaFromShortcut());
    return KeyEventResult.handled;
  }

  void _send([String? quickPrompt, bool forceIncludeBrief = false]) {
    if (widget.controller.isSending) return;
    final hasBrief =
        widget.controller.project?.briefDocuments.isNotEmpty ?? false;
    final includeBrief =
        hasBrief && (forceIncludeBrief || _attachBriefDirectly);
    final text = (quickPrompt ?? _inputController.text).trim();
    if (text.isEmpty && _pendingAttachments.isEmpty && !includeBrief) return;
    final attachments = List<VibeChatAttachment>.unmodifiable(
      _pendingAttachments,
    );
    if (quickPrompt == null) {
      _inputController.clear();
    }
    setState(() {
      _pendingAttachments.clear();
      _attachmentError = null;
      _attachBriefDirectly = false;
    });
    widget.controller.sendGlobalQuestion(
      text,
      attachments: attachments,
      includeBriefDocuments: includeBrief,
    );
  }

  void _openMarkdownPreview(BuildContext context, SpecMarkdownDocument doc) {
    final project = widget.controller.project;
    final safeProjectId = project == null
        ? 'global_question'
        : SpecMarkdownDocument.sanitizeFilenameStem(
            project.id,
            fallback: 'project',
          );
    final sep = Platform.pathSeparator;
    unawaited(
      showSpecMarkdownViewerDialog(
        context,
        markdown: doc.markdown,
        title: doc.title,
        filenameStem: doc.filenameStem,
        exportDirectory: Directory(
          '${widget.controller.store.rootDirectory.path}${sep}exports$sep$safeProjectId',
        ),
        openInBrowser: widget.markdownBrowserLauncher,
        surfaceBuilder: widget.markdownViewerSurfaceBuilder,
        initialShowToc: RegExp(
          r'^#{1,6}\s+\S',
          multiLine: true,
        ).hasMatch(doc.markdown),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (project == null) {
      return Center(
        key: const ValueKey('spec-global-chat-no-project'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.question_answer_outlined,
                size: 48,
                color: colors.primary,
              ),
              const SizedBox(height: 12),
              Text(
                'Aucun projet / évolution ouvert',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Créez ou reprenez un projet / évolution dans Accueil › Mes projets pour poser des questions globales dessus.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (widget.onNavigateToSpec != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: widget.onNavigateToSpec,
                  icon: const Icon(Icons.arrow_back_rounded, size: 16),
                  label: const Text('Aller vers Spec'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final messages = project.globalChatMessages;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final sendingThis = widget.controller.isSendingGlobalQuestion;

    return Column(
      key: const ValueKey('spec-global-chat-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GlobalChatHeader(
          project: project,
          hasMessages: messages.isNotEmpty,
          sending: widget.controller.isSending,
          attachBriefDirectly: _attachBriefDirectly,
          onToggleAttachBriefDirectly: (next) =>
              setState(() => _attachBriefDirectly = next),
          onShowContext: () {
            final inspection = widget.controller
                .inspectGlobalQuestionAiContext();
            if (inspection != null) {
              showSpecAiContextDialog(context, inspection: inspection);
            }
          },
          onClear: widget.controller.clearGlobalChat,
        ),
        Expanded(
          child: messages.isEmpty && !sendingThis
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.forum_outlined,
                            size: 42,
                            color: colors.primary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Posez une question sur la globalité du projet / évolution « ${project.name} »',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'L’Architecte Transverse a accès au lexique, au cadrage, au cahier d’exigence, aux objets métiers, aux règles RG-xxx et aux outils d’audit.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final q in _suggestedQuestions)
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.help_outline_rounded,
                                    size: 16,
                                  ),
                                  label: Text(q),
                                  onPressed: widget.controller.isSending
                                      ? null
                                      : () => _send(q),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length + (sendingThis ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return _GlobalStreamingBubble(
                        status: widget.controller.streamingStatus,
                        partialText: widget.controller.streamingMessage,
                        toolTraces: widget.controller.streamingToolTraces,
                        startedAt: widget.controller.streamingStartedAt,
                        liveUsage: widget.controller.streamingLiveUsage,
                        streamedCharCount: widget.controller.streamingCharCount,
                        onStop: widget.controller.stopAiGeneration,
                      );
                    }
                    return _GlobalMessageBubble(
                      message: messages[index],
                      sending: widget.controller.isSending,
                      onRetry: widget.controller.retryLastGlobalQuestion,
                      onOpenMarkdownPreview: (doc) =>
                          _openMarkdownPreview(context, doc),
                    );
                  },
                ),
        ),
        if (_attachmentError != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: colors.errorContainer,
            child: Row(
              children: [
                Icon(Icons.error_outline, size: 16, color: colors.onErrorContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _attachmentError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: () => setState(() => _attachmentError = null),
                  icon: Icon(Icons.close, color: colors.onErrorContainer),
                ),
              ],
            ),
          ),
        if (project.briefDocuments.isNotEmpty)
          SpecChatQuickActionsBar(
            barKey: const ValueKey('spec-global-chat-quick-actions'),
            sending: widget.controller.isSending,
            actions: [
              ?buildBriefDirectQuickAction(
                project: project,
                actionId: 'spec-global-chat-brief-direct-action',
                stageDescription: 'répondre en analysant tout le brief',
                onPressed: () => _send(
                  'Consulte l’index des documents de brief puis utilise search_brief_documents et read_brief_document sur les sections pertinentes pour compléter l’analyse du projet et signaler les écarts ou compléments utiles.',
                ),
              ),
            ],
          ),
        if (_pendingAttachments.isNotEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            color: SpecForgeGlass.fill(colors),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (i, att) in _pendingAttachments.indexed)
                  Chip(
                    label: Text(att.name),
                    onDeleted: widget.controller.isSending
                        ? null
                        : () => setState(() => _pendingAttachments.removeAt(i)),
                  ),
              ],
            ),
          ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
          color: SpecForgeGlass.fill(colors),
          child: WorkshopCollabLauncherBar(
            config: WorkshopCollabTargetFactory.build(
              controller: widget.controller,
              scopeKey: 'project:${project.id}:global_question',
              workshopKind: SpecWorkshopKind.globalQuestion,
              title: 'Questions transverses — ${project.name}',
              supportsNativeApply: false,
              contextInspectionBuilder: () =>
                  widget.controller.inspectGlobalQuestionAiContext(),
            ),
            sending: widget.controller.isSending,
            keyPrefix: 'spec-global-chat',
          ),
        ),
        SpecChatInputBar(
          controller: _inputController,
          sending: widget.controller.isSending,
          hintText:
              'Poser une question sur l’ensemble du projet / évolution… (Entrée pour envoyer)',
          onSend: () => _send(),
          onStop: widget.controller.stopAiGeneration,
          onAttachFromPicker: _attachFromPicker,
          onAttachFromClipboard: _attachFromClipboard,
          onInputKeyEvent: _handleKeyEvent,
          pasteTooltip: 'Coller depuis le presse-papiers',
          attachButtonKey: const ValueKey('spec-global-chat-attach'),
          pasteButtonKey: const ValueKey('spec-global-chat-paste'),
          inputKey: const ValueKey('spec-global-chat-input'),
          sendButtonKey: const ValueKey('spec-global-chat-send'),
          stopButtonKey: const ValueKey('spec-global-chat-stop'),
          stopIndicatorKey: const ValueKey('spec-global-chat-stop-indicator'),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: AiConversationCostBadge(
            key: const ValueKey('spec-global-chat-conversation-cost'),
            usages: messages.map((m) => m.usage),
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 5),
          ),
        ),
      ],
    );
  }
}

class _GlobalChatHeader extends StatelessWidget {
  const _GlobalChatHeader({
    required this.project,
    required this.hasMessages,
    required this.sending,
    required this.attachBriefDirectly,
    required this.onToggleAttachBriefDirectly,
    required this.onShowContext,
    required this.onClear,
  });

  final SpecForgeProject project;
  final bool hasMessages;
  final bool sending;
  final bool attachBriefDirectly;
  final ValueChanged<bool> onToggleAttachBriefDirectly;
  final VoidCallback onShowContext;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  Icons.question_answer_rounded,
                  size: 18,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Architecte Transverse · Questions globales',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${project.lexicon.terms.length} terme(s) · '
                      '${project.cahierDesCharges.functionalRequirements.length} EXF · '
                      '${project.businessObjects.length} objet(s) · '
                      '${project.businessRules.length} RG',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (project.briefDocuments.isNotEmpty)
                SpecBriefDirectToggleChip(
                  chipKey: const ValueKey(
                    'spec-global-chat-brief-direct-toggle',
                  ),
                  briefDocuments: project.briefDocuments,
                  selected: attachBriefDirectly,
                  enabled: !sending,
                  onChanged: onToggleAttachBriefDirectly,
                ),
              SpecChatContextButton(
                keyPrefix: 'spec-global-chat',
                onPressed: onShowContext,
              ),
              if (hasMessages)
                OutlinedButton.icon(
                  key: const ValueKey('spec-global-chat-clear'),
                  onPressed: sending ? null : onClear,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                  label: const Text('Effacer la discussion'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GlobalMessageBubble extends StatelessWidget {
  const _GlobalMessageBubble({
    required this.message,
    required this.sending,
    required this.onRetry,
    required this.onOpenMarkdownPreview,
  });

  final SpecChatMessage message;
  final bool sending;
  final VoidCallback onRetry;
  final ValueChanged<SpecMarkdownDocument> onOpenMarkdownPreview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isUser = message.isUser;
    final previewDoc = message.resolvePreviewMarkdown();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              constraints: const BoxConstraints(maxWidth: 760),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser
                    ? colors.primaryContainer
                    : (message.failedResponse != null
                          ? colors.errorContainer
                          : colors.surfaceContainerHighest),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.attachments.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final a in message.attachments)
                      Chip(
                        avatar: Icon(
                          a.isImage
                              ? Icons.image_outlined
                              : Icons.description_outlined,
                          size: 14,
                        ),
                        label: Text(a.name),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              SelectableText(
                message.text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isUser ? colors.onPrimaryContainer : colors.onSurface,
                ),
              ),
              if (previewDoc != null) ...[
                const SizedBox(height: 10),
                _GlobalMarkdownPreviewCard(
                  messageId: message.id,
                  document: previewDoc,
                  isExplicitDocument: message.markdownDocument != null,
                  onOpenPreview: () => onOpenMarkdownPreview(previewDoc),
                ),
              ],
              if (!isUser && message.toolTraces.isNotEmpty) ...[
                const SizedBox(height: 8),
                _GlobalToolTracesBar(traces: message.toolTraces),
              ],
              if (!isUser &&
                  (message.failedResponse != null ||
                      message.text.startsWith('Erreur lors de l’analyse'))) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    key: ValueKey('spec-global-chat-retry-${message.id}'),
                    onPressed: sending ? null : onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 15),
                    label: const Text('Réessayer'),
                  ),
                ),
              ],
            ],
          ),
            ),
            if (!isUser)
              AiMessageUsageBadge(
                key: ValueKey('spec-global-chat-usage-${message.id}'),
                usage: message.usage,
              ),
          ],
        ),
      ),
    );
  }
}

class _GlobalMarkdownPreviewCard extends StatelessWidget {
  const _GlobalMarkdownPreviewCard({
    required this.messageId,
    required this.document,
    required this.isExplicitDocument,
    required this.onOpenPreview,
  });

  final String messageId;
  final SpecMarkdownDocument document;
  final bool isExplicitDocument;
  final VoidCallback onOpenPreview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasMermaid = document.hasMermaid;

    return Container(
      key: ValueKey('spec-global-chat-md-card-$messageId'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasMermaid ? Icons.schema_outlined : Icons.article_outlined,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  document.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: hasMermaid
                      ? colors.primaryContainer
                      : colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  hasMermaid ? 'Markdown · Mermaid' : 'Markdown',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hasMermaid
                        ? colors.onPrimaryContainer
                        : colors.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${document.lineCount} ligne(s)'
                '${isExplicitDocument ? ' · Document structuré' : ''}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                key: ValueKey('spec-global-chat-preview-$messageId'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onOpenPreview,
                icon: const Icon(Icons.preview_rounded, size: 16),
                label: Text(
                  hasMermaid
                      ? 'Ouvrir dans le visualiseur Mermaid'
                      : 'Ouvrir dans le visualiseur',
                ),
              ),
              IconButton(
                key: ValueKey('spec-global-chat-copy-md-$messageId'),
                tooltip: 'Copier le Markdown',
                visualDensity: VisualDensity.compact,
                iconSize: 17,
                onPressed: () {
                  unawaited(
                    Clipboard.setData(ClipboardData(text: document.markdown)),
                  );
                  ScaffoldMessenger.maybeOf(context)
                    ?..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Markdown copié dans le presse-papiers.',
                        ),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                },
                icon: const Icon(Icons.copy_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GlobalStreamingBubble extends StatelessWidget {
  const _GlobalStreamingBubble({
    required this.status,
    required this.partialText,
    required this.toolTraces,
    required this.onStop,
    this.startedAt,
    this.liveUsage,
    this.streamedCharCount = 0,
  });

  final String status;
  final String? partialText;
  final List<VibeToolTrace> toolTraces;
  final VoidCallback onStop;
  final DateTime? startedAt;
  final AiUsageMetrics? liveUsage;
  final int streamedCharCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 760),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (partialText != null && partialText!.isNotEmpty) ...[
                  Text(partialText!, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 8),
                ],
                if (toolTraces.isNotEmpty) ...[
                  _GlobalToolTracesBar(traces: toolTraces),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status.isEmpty ? 'Analyse en cours…' : status,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      key: const ValueKey('spec-global-chat-stop-streaming'),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.error,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: onStop,
                      icon: const Icon(Icons.stop_circle_outlined, size: 16),
                      label: const Text('Arrêter'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AiLiveUsageBadge(
            key: const ValueKey('spec-global-chat-live-usage'),
            startedAt: startedAt,
            usage: liveUsage,
            streamedCharCount: streamedCharCount > 0
                ? streamedCharCount
                : (partialText?.length ?? 0),
          ),
        ],
      ),
    );
  }
}

class _GlobalToolTracesBar extends StatefulWidget {
  const _GlobalToolTracesBar({required this.traces});

  final List<VibeToolTrace> traces;

  @override
  State<_GlobalToolTracesBar> createState() => _GlobalToolTracesBarState();
}

class _GlobalToolTracesBarState extends State<_GlobalToolTracesBar> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = widget.traces.length;
    final hasError = widget.traces.any((t) => t.isError);
    final label = count == 1
        ? '1 outil consulté : ${widget.traces.single.name}'
        : '$count outils consultés';

    return Container(
      key: const ValueKey('spec-global-chat-tools'),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    hasError
                        ? Icons.warning_amber_rounded
                        : Icons.troubleshoot_outlined,
                    size: 14,
                    color: hasError ? colors.error : colors.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 15,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final t in widget.traces)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '• ${t.name}${t.summary.isEmpty ? '' : ' — ${t.summary}'}',
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
