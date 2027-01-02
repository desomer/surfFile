/// Briques de chat IA partagées par le chat des étapes de la spec
/// ([StageAiChatPane]) et celui de la fiche d'un modèle de domaine
/// ([ContractModelChatPane]) : bulles, traces d'outils, streaming et saisie.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../ai/spec_ai_service.dart';
import '../models/spec_stage_chat.dart';
import 'collab/workshop_collab_launcher_bar.dart';
import 'spec_ask_user_explain_dialog.dart';
import 'spec_chat_focus.dart';
import 'spec_forge_glass.dart';
import 'spec_forge_prism_scope.dart';

/// Préfixe des clés de widgets du chat des étapes de la spec.
const String specChatKeyPrefix = 'spec-chat';

/// Message du chat : pièces jointes, texte, résumé du patch, traces d'outils,
/// bouton de reprise et questionnaire `VibeAskUserCard` en attente.
class SpecChatMessageTile extends StatelessWidget {
  /// Crée la bulle de [message] ; [keyPrefix] préfixe les clés de test.
  const SpecChatMessageTile({
    required this.message,
    required this.sending,
    required this.onSubmitAskUser,
    required this.onAskMore,
    required this.onSkipAskUser,
    required this.onRetry,
    this.aiService,
    this.keyPrefix = specChatKeyPrefix,
    super.key,
  });

  /// Message affiché.
  final SpecChatMessage message;

  /// Désactive les actions pendant un tour IA.
  final bool sending;

  /// Soumission des réponses du questionnaire.
  final ValueChanged<Map<String, Object?>> onSubmitAskUser;

  /// Soumission des réponses avec demande de questions complémentaires.
  final ValueChanged<Map<String, Object?>> onAskMore;

  /// Questionnaire ignoré (valeurs par défaut).
  final VoidCallback onSkipAskUser;

  /// Relance du tour en erreur.
  final VoidCallback onRetry;

  /// Service IA optionnel utilisé par la boîte de dialogue d'explication des
  /// questions (`VibeAskUserCard`).
  final SpecAiService? aiService;

  /// Préfixe des clés de widgets.
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isUser = message.isUser;
    final canEdit = SpecForgePrismScope.of(context).canEdit;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: isUser
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 560),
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
                      for (final attachment in message.attachments)
                        if (attachment.isImage)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (attachment.bytes.isNotEmpty)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 200,
                                      maxHeight: 150,
                                    ),
                                    child: Image.memory(
                                      attachment.bytes,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 2),
                              Text(
                                attachment.name,
                                style: theme.textTheme.labelSmall,
                              ),
                            ],
                          )
                        else
                          Chip(
                            avatar: const Icon(
                              Icons.description_outlined,
                              size: 14,
                            ),
                            label: Text(attachment.name),
                            visualDensity: VisualDensity.compact,
                          ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                SelectableText(
                  message.text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isUser
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                  ),
                ),
                if (message.appliedPatchSummary.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_fix_high_rounded,
                          size: 14,
                          color: colors.onSecondaryContainer,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Mis à jour : ${message.appliedPatchSummary}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSecondaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!isUser && message.toolTraces.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SpecToolTracesSection(
                    traces: message.toolTraces,
                    keyPrefix: keyPrefix,
                  ),
                ],
                if (!isUser &&
                    (message.failedResponse != null ||
                        message.text.startsWith('Erreur lors de l’appel'))) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      key: ValueKey('$keyPrefix-retry-${message.id}'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: sending || !canEdit ? null : onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: const Text('Réessayer / Corriger'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!isUser)
            AiMessageUsageBadge(
              key: ValueKey('$keyPrefix-usage-${message.id}'),
              usage: message.usage,
            ),
          if (!isUser &&
              message.askUser != null &&
              message.askUserAnswers == null &&
              !message.askUserDismissed) ...[
            const SizedBox(height: 8),
            VibeAskUserCard(
              request: message.askUser!,
              sending: sending || !canEdit,
              allowRejectQuestion: true,
              onExplainQuestion: canEdit
                  ? (question) => showSpecAskUserExplainDialog(
                      context,
                      question: question,
                      assistantMessage: message.text,
                      aiService: aiService,
                    )
                  : null,
              onSubmit: onSubmitAskUser,
              onAskMore: onAskMore,
              onSkip: onSkipAskUser,
            ),
          ],
        ],
      ),
    );
  }
}

/// Section repliable listant les outils appelés par l'agent pendant un tour.
class SpecToolTracesSection extends StatefulWidget {
  /// Crée la section des [traces].
  const SpecToolTracesSection({
    required this.traces,
    this.keyPrefix = specChatKeyPrefix,
    super.key,
  });

  /// Traces des appels d'outils.
  final List<VibeToolTrace> traces;

  /// Préfixe des clés de widgets.
  final String keyPrefix;

  @override
  State<SpecToolTracesSection> createState() => _SpecToolTracesSectionState();
}

class _SpecToolTracesSectionState extends State<SpecToolTracesSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = widget.traces.length;
    final hasError = widget.traces.any((t) => t.isError);
    final names = <String>{for (final t in widget.traces) t.name}.toList();
    final preview = names.length <= 2
        ? names.join(', ')
        : '${names.take(2).join(', ')} (+${names.length - 2})';
    final header = count == 1
        ? '1 outil utilisé : $preview'
        : '$count outils utilisés : $preview';

    return Container(
      key: ValueKey('${widget.keyPrefix}-tools-section'),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasError
              ? colors.error.withValues(alpha: 0.45)
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: ValueKey('${widget.keyPrefix}-tools-toggle'),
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
                  Flexible(
                    child: Text(
                      header,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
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
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final trace in widget.traces)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Icon(
                            trace.isError
                                ? Icons.error_outline
                                : Icons.check_circle_outline,
                            size: 13,
                            color: trace.isError
                                ? colors.error
                                : colors.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              trace.summary.isEmpty
                                  ? trace.name
                                  : '${trace.name} — ${trace.summary}',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ],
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

/// Réponse en cours : texte partiel, outils déjà appelés, statut, arrêt et métriques temps réel.
class SpecStreamingBubble extends StatelessWidget {
  /// Crée la bulle de streaming de [agentTitle].
  const SpecStreamingBubble({
    required this.agentTitle,
    required this.status,
    required this.partialText,
    required this.toolTraces,
    required this.onStop,
    this.startedAt,
    this.liveUsage,
    this.streamedCharCount,
    this.keyPrefix = specChatKeyPrefix,
    super.key,
  });

  /// Nom de l'agent affiché tant qu'aucun statut n'est connu.
  final String agentTitle;

  /// Statut courant du tour.
  final String status;

  /// Message partiel déjà reçu.
  final String? partialText;

  /// Outils appelés depuis le début du tour.
  final List<VibeToolTrace> toolTraces;

  /// Arrêt de la génération.
  final VoidCallback onStop;

  /// Horodatage de démarrage du tour IA (permet de conserver la durée exacte).
  final DateTime? startedAt;

  /// Instantané des métriques IA en temps réel, si disponible.
  final AiUsageMetrics? liveUsage;

  /// Nombre de caractères bruts déjà reçus (repli sur `partialText?.length`).
  final int? streamedCharCount;

  /// Préfixe des clés de widgets.
  final String keyPrefix;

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
            constraints: const BoxConstraints(maxWidth: 560),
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
                  SpecToolTracesSection(
                    traces: toolTraces,
                    keyPrefix: keyPrefix,
                  ),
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
                        status.isEmpty ? '$agentTitle réfléchit…' : status,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      key: ValueKey('$keyPrefix-stop-streaming'),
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
            key: ValueKey('$keyPrefix-live-usage'),
            startedAt: startedAt,
            usage: liveUsage,
            streamedCharCount: streamedCharCount ?? partialText?.length ?? 0,
          ),
        ],
      ),
    );
  }
}

/// Zone de saisie du chat : erreurs d'import, pièces jointes en attente
/// (sélecteur, presse-papiers, `Ctrl+V` / `Maj+Inser`), champ et envoi/arrêt.
class SpecChatComposer extends StatefulWidget {
  /// Crée la zone de saisie ; [onSend] reçoit le texte et les pièces jointes.
  const SpecChatComposer({
    required this.sending,
    required this.hintText,
    required this.onSend,
    required this.onStop,
    this.keyPrefix = specChatKeyPrefix,
    this.conversationUsages,
    this.briefDocuments = const <VibeChatAttachment>[],
    this.attachBriefDirectly = false,
    this.onClearAttachBriefDirectly,
    this.onSendWithBrief,
    this.quickActions,
    this.workshopCollab,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.draftAttachment,
    this.onClearDraftAttachment,
    super.key,
  });

  /// Tour IA en cours : saisie désactivée et bouton « Arrêter ».
  final bool sending;

  /// Invite du champ de saisie.
  final String hintText;

  /// Envoi du message saisi et des pièces jointes en attente.
  final void Function(String text, List<VibeChatAttachment> attachments) onSend;

  /// Callback optionnel recevant le drapeau one-shot `includeBriefDocuments`
  /// lorsque le toggle « Brief direct » est activé dans l'en-tête du chat.
  final void Function(
    String text,
    List<VibeChatAttachment> attachments,
    bool includeBriefDocuments,
  )?
  onSendWithBrief;

  /// Arrêt de la génération en cours.
  final VoidCallback onStop;

  /// Préfixe des clés de widgets.
  final String keyPrefix;

  /// Métriques d'usage de la conversation pour afficher le coût cumulé en € dans le pied.
  final Iterable<AiUsageMetrics?>? conversationUsages;

  /// Documents de brief disponibles sur le projet pour l'envoi direct one-shot.
  final List<VibeChatAttachment> briefDocuments;

  /// Indique si le toggle « Brief direct » de l'en-tête est armé pour le prochain envoi.
  final bool attachBriefDirectly;

  /// Callback appelé juste après l'envoi pour réinitialiser le toggle one-shot de l'en-tête.
  final VoidCallback? onClearAttachBriefDirectly;

  /// Barre placée sous le focus IA, avant les déclencheurs collaboratifs.
  final Widget? quickActions;

  /// Configuration optionnelle activant les déclencheurs **Party Mode** et
  /// **Advanced Elicitation** dans la barre compacte au-dessus de la saisie.
  final WorkshopCollabLauncherConfig? workshopCollab;

  /// Sélecteur optionnel de fichiers (remplace [VibeChatAttachment.pickFiles] en test).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers (remplace [VibeChatAttachment.fromClipboard] en test).
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant si le presse-papiers contient une image ou des fichiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images/fichiers du presse-papiers lors d'un `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Pièce jointe supplémentaire liée à la portée courante de l'appelant.
  final VibeChatAttachment? draftAttachment;

  /// Oublie [draftAttachment] après retrait ou envoi.
  final VoidCallback? onClearDraftAttachment;

  @override
  State<SpecChatComposer> createState() => _SpecChatComposerState();
}

class _SpecChatComposerState extends State<SpecChatComposer> {
  final _inputController = TextEditingController();
  final List<VibeChatAttachment> _pendingAttachments = [];
  String? _attachmentError;

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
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

  /// Importe des pièces jointes depuis [source] ; [emptyMessage] est affiché
  /// si la source ne renvoie rien (silence sinon).
  Future<void> _attachFrom(
    Future<List<VibeChatAttachment>> Function() source, {
    required String failurePrefix,
    String? emptyMessage,
  }) async {
    if (widget.sending) return;
    setState(() => _attachmentError = null);
    try {
      final attachments = await source();
      if (!mounted) return;
      if (attachments.isEmpty) {
        if (emptyMessage != null) {
          setState(() => _attachmentError = emptyMessage);
        }
        return;
      }
      setState(() {
        _appendPendingAttachments(attachments);
        _attachmentError = null;
      });
    } on FormatException catch (error) {
      if (mounted) setState(() => _attachmentError = error.message);
    } on FileSystemException catch (error) {
      if (mounted) {
        setState(
          () => _attachmentError = 'Lecture impossible : ${error.message}',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _attachmentError = '$failurePrefix : $error');
      }
    }
  }

  Future<void> _attachFromPicker() => _attachFrom(
    widget.pickAttachments ?? VibeChatAttachment.pickFiles,
    failurePrefix: 'Impossible d’importer le fichier',
  );

  Future<void> _attachFromClipboard() => _attachFrom(
    widget.pasteAttachments ?? VibeChatAttachment.fromClipboard,
    failurePrefix: 'Impossible de coller depuis le presse-papiers',
    emptyMessage:
        'Aucune image, fichier ou texte trouvé dans le presse-papiers.',
  );

  Future<void> _attachMediaFromShortcut() => _attachFrom(
    widget.pasteClipboardMedia ??
        (widget.hasClipboardMedia != null ? widget.pasteAttachments : null) ??
        VibeChatAttachment.fromClipboardImagesOrFiles,
    failurePrefix: 'Impossible de coller depuis le presse-papiers',
  );

  void _removePendingAttachment(int index) {
    if (widget.sending || index < 0 || index >= _pendingAttachments.length) {
      return;
    }
    setState(() {
      _pendingAttachments.removeAt(index);
      _attachmentError = null;
    });
  }

  KeyEventResult _handleInputKeyEvent(FocusNode node, KeyEvent event) {
    if (widget.sending || event is! KeyDownEvent) {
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
    final isShiftInsert =
        event.logicalKey == LogicalKeyboardKey.insert &&
        keyboard.isShiftPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed;
    if (!isCtrlOrMetaV && !isShiftInsert) return KeyEventResult.ignored;

    final hasMedia =
        (widget.hasClipboardMedia ??
        VibeChatAttachment.hasClipboardImageOrFiles)();
    if (!hasMedia) return KeyEventResult.ignored;

    unawaited(_attachMediaFromShortcut());
    return KeyEventResult.handled;
  }

  void _send() {
    if (widget.sending || !SpecForgePrismScope.of(context).canEdit) return;
    final text = _inputController.text.trim();
    final includeBrief =
        widget.attachBriefDirectly && widget.briefDocuments.isNotEmpty;
    final draft = widget.draftAttachment;
    if (draft != null) _appendPendingAttachments([draft]);
    if (text.isEmpty && _pendingAttachments.isEmpty && !includeBrief) return;
    final attachments = List<VibeChatAttachment>.unmodifiable(
      _pendingAttachments,
    );
    _inputController.clear();
    setState(() {
      _pendingAttachments.clear();
      _attachmentError = null;
    });
    if (includeBrief) {
      widget.onClearAttachBriefDirectly?.call();
    }
    if (draft != null) widget.onClearDraftAttachment?.call();
    if (widget.onSendWithBrief != null) {
      widget.onSendWithBrief!(text, attachments, includeBrief);
    } else if (includeBrief) {
      widget.onSend(text, <VibeChatAttachment>[
        ...widget.briefDocuments,
        ...attachments,
      ]);
    } else {
      widget.onSend(text, attachments);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prefix = widget.keyPrefix;
    if (!SpecForgePrismScope.of(context).canEdit) {
      return const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_attachmentError != null)
          Container(
            key: ValueKey('$prefix-attachment-error'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: colors.errorContainer,
            child: Row(
              children: [
                Icon(
                  Icons.error_outline,
                  size: 16,
                  color: colors.onErrorContainer,
                ),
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
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 24,
                    height: 24,
                  ),
                  onPressed: () => setState(() => _attachmentError = null),
                  icon: Icon(
                    Icons.close,
                    size: 15,
                    color: colors.onErrorContainer,
                  ),
                ),
              ],
            ),
          ),
        SpecChatFocusSummary(keyPrefix: prefix),
        ?widget.quickActions,
        if (widget.workshopCollab != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            color: SpecForgeGlass.fill(colors),
            child: WorkshopCollabLauncherBar(
              config: widget.workshopCollab!,
              sending: widget.sending,
              keyPrefix: prefix,
            ),
          ),
        if (_pendingAttachments.isNotEmpty || widget.draftAttachment != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            color: SpecForgeGlass.fill(colors),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (index, attachment) in _pendingAttachments.indexed)
                  _PendingAttachmentChip(
                    keyPrefix: prefix,
                    index: index,
                    attachment: attachment,
                    onRemove: widget.sending
                        ? null
                        : () => _removePendingAttachment(index),
                  ),
                if (widget.draftAttachment case final draft?)
                  _PendingAttachmentChip(
                    keyPrefix: prefix,
                    index: _pendingAttachments.length,
                    attachment: draft,
                    onRemove: widget.sending
                        ? null
                        : widget.onClearDraftAttachment,
                  ),
              ],
            ),
          ),
        SpecChatInputBar(
          controller: _inputController,
          sending: widget.sending,
          hintText: widget.hintText,
          onSend: _send,
          onStop: widget.onStop,
          onAttachFromPicker: _attachFromPicker,
          onAttachFromClipboard: _attachFromClipboard,
          onInputKeyEvent: _handleInputKeyEvent,
          attachButtonKey: ValueKey('$prefix-attach'),
          pasteButtonKey: ValueKey('$prefix-paste-attachment'),
          inputKey: ValueKey('$prefix-input'),
          sendButtonKey: ValueKey('$prefix-send'),
          stopButtonKey: ValueKey('$prefix-stop'),
          stopIndicatorKey: ValueKey('$prefix-stop-indicator'),
        ),
        if (widget.conversationUsages case final usages?)
          Align(
            alignment: Alignment.centerRight,
            child: AiConversationCostBadge(
              key: ValueKey('$prefix-conversation-cost'),
              usages: usages,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 5),
            ),
          ),
      ],
    );
  }
}

/// Puce toggle one-shot « Brief direct (N · X Ko) » permettant d'envoyer
/// directement tous les documents de brief sur le prochain message libre saisi
/// (puis de revenir automatiquement au mode économique par outils).
class SpecBriefDirectToggleChip extends StatelessWidget {
  /// Crée une puce toggle pour [briefDocuments].
  const SpecBriefDirectToggleChip({
    required this.briefDocuments,
    required this.selected,
    required this.enabled,
    required this.onChanged,
    this.chipKey,
    super.key,
  });

  /// Seuil d'alerte volume cumulé (2 Mo) ou nombre de fichiers (25).
  static const int heavyVolumeBytesThreshold = 2 * 1024 * 1024;

  /// Seuil d'alerte nombre de fichiers.
  static const int heavyCountThreshold = 25;

  /// Documents de brief du projet.
  final List<VibeChatAttachment> briefDocuments;

  /// Indique si le mode d'envoi direct est armé pour le prochain message.
  final bool selected;

  /// Désactivé pendant un tour IA en cours.
  final bool enabled;

  /// Callback de bascule.
  final ValueChanged<bool> onChanged;

  /// Clé de test optionnelle.
  final Key? chipKey;

  /// Volume total estimé en octets de [docs].
  static int totalBytesOf(List<VibeChatAttachment> docs) {
    var total = 0;
    for (final doc in docs) {
      total += doc.bytes.isNotEmpty
          ? doc.bytes.length
          : (doc.textContent?.length ?? 0);
    }
    return total;
  }

  /// Formate un volume d'octets de façon concise en français.
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} Ko';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  @override
  Widget build(BuildContext context) {
    if (briefDocuments.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final count = briefDocuments.length;
    final totalBytes = totalBytesOf(briefDocuments);
    final isHeavy =
        count > heavyCountThreshold || totalBytes > heavyVolumeBytesThreshold;
    final sizeLabel = formatBytes(totalBytes);
    final tooltip = selected
        ? 'Actif pour le prochain envoi : les $count document(s) de brief ($sizeLabel) '
              'seront joints directement à votre message, puis le mode économique sera rétabli.'
              '${isHeavy ? ' Attention : volume élevé en tokens.' : ''}'
        : 'Mode économique actif par défaut (l’IA consulte l’index et lit à la demande). '
              'Activez cette option pour joindre directement les $count document(s) de brief ($sizeLabel) '
              'au prochain message.${isHeavy ? ' Attention : volume élevé en tokens.' : ''}';

    return Tooltip(
      message: tooltip,
      child: FilterChip(
        key: chipKey,
        selected: selected,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        avatar: Icon(
          isHeavy && selected
              ? Icons.warning_amber_rounded
              : Icons.folder_copy_outlined,
          size: 15,
          color: selected
              ? (isHeavy ? colors.error : colors.onSecondaryContainer)
              : colors.onSurfaceVariant,
        ),
        label: Text(
          'Brief direct ($count · $sizeLabel)',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        onSelected: enabled ? onChanged : null,
      ),
    );
  }
}

/// Barre de saisie commune aux chats IA : bascule automatiquement les icônes
/// « Joindre » et « Coller » en ligne (saisie 1 ligne) ou en colonne (saisie
/// multi-lignes) selon la hauteur réelle de la zone de saisie.
class SpecChatInputBar extends StatefulWidget {
  /// Crée une barre de saisie adaptative pour chat IA.
  const SpecChatInputBar({
    required this.controller,
    required this.sending,
    required this.hintText,
    required this.onSend,
    required this.onStop,
    required this.onAttachFromPicker,
    required this.onAttachFromClipboard,
    required this.onInputKeyEvent,
    this.attachTooltip = 'Joindre un fichier (image ou texte)',
    this.pasteTooltip =
        'Coller une image, un fichier ou du texte du presse-papiers',
    this.attachButtonKey,
    this.pasteButtonKey,
    this.inputKey,
    this.sendButtonKey,
    this.stopButtonKey,
    this.stopIndicatorKey,
    super.key,
  });

  /// Contrôleur du champ de saisie.
  final TextEditingController controller;

  /// Indique si une génération IA est en cours.
  final bool sending;

  /// Texte indicatif du champ de saisie.
  final String hintText;

  /// Callback déclenché lors de l'envoi.
  final VoidCallback onSend;

  /// Callback déclenché lors de l'arrêt de génération.
  final VoidCallback onStop;

  /// Callback du bouton « Joindre un fichier ».
  final VoidCallback onAttachFromPicker;

  /// Callback du bouton « Coller depuis le presse-papiers ».
  final VoidCallback onAttachFromClipboard;

  /// Gestionnaire clavier (Entrée, Ctrl+V média, etc.).
  final KeyEventResult Function(FocusNode node, KeyEvent event) onInputKeyEvent;

  /// Info-bulle du bouton « Joindre ».
  final String attachTooltip;

  /// Info-bulle du bouton « Coller ».
  final String pasteTooltip;

  /// Clé optionnelle du bouton « Joindre ».
  final Key? attachButtonKey;

  /// Clé optionnelle du bouton « Coller ».
  final Key? pasteButtonKey;

  /// Clé optionnelle du champ [TextField].
  final Key? inputKey;

  /// Clé optionnelle du bouton d'envoi.
  final Key? sendButtonKey;

  /// Clé optionnelle du bouton d'arrêt.
  final Key? stopButtonKey;

  /// Clé optionnelle de l'indicateur d'attente IA.
  final Key? stopIndicatorKey;

  @override
  State<SpecChatInputBar> createState() => _SpecChatInputBarState();
}

class _SpecChatInputBarState extends State<SpecChatInputBar> {
  static const double _enterColumnHeightThreshold = 56.0;
  static const double _exitColumnHeightThreshold = 52.0;

  final GlobalKey _inputBoxKey = GlobalKey();
  bool _stackActionsVertically = false;
  bool _heightCheckScheduled = false;
  String? _rowWrapText;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_scheduleHeightCheck);
    _scheduleHeightCheck();
  }

  @override
  void didUpdateWidget(covariant SpecChatInputBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_scheduleHeightCheck);
      widget.controller.addListener(_scheduleHeightCheck);
    }
    if (oldWidget.hintText != widget.hintText) {
      _rowWrapText = null;
    }
    _scheduleHeightCheck();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_scheduleHeightCheck);
    super.dispose();
  }

  void _scheduleHeightCheck() {
    if (_heightCheckScheduled) return;
    _heightCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _heightCheckScheduled = false;
      if (!mounted) return;
      _updateActionOrientationFromInputHeight();
    });
  }

  void _updateActionOrientationFromInputHeight() {
    final renderObject = _inputBoxKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;
    final inputHeight = renderObject.size.height;
    final text = widget.controller.text;

    if (!_stackActionsVertically) {
      if (inputHeight >= _enterColumnHeightThreshold) {
        setState(() {
          _stackActionsVertically = true;
          _rowWrapText = text;
        });
      }
      return;
    }

    if (inputHeight >= _enterColumnHeightThreshold) {
      _rowWrapText = null;
      return;
    }

    if (inputHeight < _exitColumnHeightThreshold) {
      final canExitColumn =
          _rowWrapText == null ||
          (text != _rowWrapText &&
              ((text.isEmpty && _rowWrapText!.isNotEmpty) ||
                  text.length <= _rowWrapText!.length - 10));
      if (canExitColumn) {
        setState(() {
          _stackActionsVertically = false;
          _rowWrapText = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final attachButton = SpecChatCompactIconButton(
      buttonKey: widget.attachButtonKey,
      tooltip: widget.attachTooltip,
      height: _stackActionsVertically ? 26 : 32,
      onPressed: widget.sending ? null : widget.onAttachFromPicker,
      icon: Icons.attach_file_rounded,
    );
    final pasteButton = SpecChatCompactIconButton(
      buttonKey: widget.pasteButtonKey,
      tooltip: widget.pasteTooltip,
      height: _stackActionsVertically ? 26 : 32,
      onPressed: widget.sending ? null : widget.onAttachFromClipboard,
      icon: Icons.content_paste_rounded,
    );

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (_stackActionsVertically)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                attachButton,
                const SizedBox(height: 2),
                pasteButton,
              ],
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [attachButton, pasteButton],
            ),
          const SizedBox(width: 4),
          Expanded(
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                _scheduleHeightCheck();
                return true;
              },
              child: SizeChangedLayoutNotifier(
                key: _inputBoxKey,
                child: Focus(
                  onKeyEvent: widget.onInputKeyEvent,
                  skipTraversal: true,
                  child: TextField(
                    key: widget.inputKey,
                    controller: widget.controller,
                    enabled: !widget.sending,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      hintMaxLines: 1,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (widget.sending)
            SpecStopAiButton(
              buttonKey: widget.stopButtonKey,
              indicatorKey: widget.stopIndicatorKey,
              onStop: widget.onStop,
            )
          else
            SpecSendAiButton(
              buttonKey: widget.sendButtonKey,
              onPressed: widget.onSend,
            ),
        ],
      ),
    );
  }
}

/// Bouton d'icône compact utilisé dans la barre de saisie des chats IA pour les
/// actions secondaires (joindre un fichier, coller depuis le presse-papiers)
/// afin de préserver la largeur du champ de saisie sur écrans étroits.
class SpecChatCompactIconButton extends StatelessWidget {
  /// Crée un bouton d'icône compact avec info-bulle.
  const SpecChatCompactIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.buttonKey,
    this.width = 28,
    this.height = 32,
    super.key,
  });

  /// Icône affichée.
  final IconData icon;

  /// Info-bulle affichée au survol.
  final String tooltip;

  /// Callback exécuté lors du clic (`null` pour désactiver le bouton).
  final VoidCallback? onPressed;

  /// Clé optionnelle appliquée au bouton.
  final Key? buttonKey;

  /// Largeur logique du bouton.
  final double width;

  /// Hauteur logique du bouton.
  final double height;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: buttonKey,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: width, height: height),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
        minimumSize: Size(width, height),
        fixedSize: Size(width, height),
      ),
      onPressed: onPressed,
      icon: Icon(icon),
    );
  }
}

/// Bouton d'envoi compact (icône uniquement) commun aux barres de saisie des
/// chats IA.
class SpecSendAiButton extends StatelessWidget {
  /// Crée le bouton d'envoi sans libellé texte.
  const SpecSendAiButton({
    required this.onPressed,
    this.buttonKey,
    this.tooltip = 'Envoyer',
    super.key,
  });

  /// Callback exécuté lors du clic sur le bouton d'envoi.
  final VoidCallback? onPressed;

  /// Clé optionnelle appliquée au bouton.
  final Key? buttonKey;

  /// Info-bulle affichée au survol.
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      key: buttonKey,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
        minimumSize: const Size(36, 36),
        fixedSize: const Size(36, 36),
      ),
      onPressed: onPressed,
      icon: const Icon(Icons.send_rounded),
    );
  }
}

/// Icône d'arrêt entourée d'un anneau animé indiquant que l'IA est en cours
/// de réflexion ou de génération.
class SpecAiStopIndicator extends StatelessWidget {
  /// Crée l'indicateur circulaire d'attente de l'IA autour de l'icône d'arrêt.
  const SpecAiStopIndicator({
    required this.color,
    this.size = 20,
    super.key,
  });

  /// Couleur appliquée à l'anneau animé et à l'icône d'arrêt.
  final Color color;

  /// Diamètre extérieur de l'indicateur en pixels logiques.
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            strokeWidth: 2,
            color: color,
            backgroundColor: color.withValues(alpha: 0.28),
          ),
          Icon(Icons.stop_rounded, size: size * 0.6, color: color),
        ],
      ),
    );
  }
}

/// Bouton « Arrêter » commun aux barres de saisie de chat IA, intégrant un
/// indicateur circulaire animé d'attente de l'IA ([SpecAiStopIndicator]).
class SpecStopAiButton extends StatelessWidget {
  /// Crée le bouton « Arrêter » avec son indicateur d'attente de l'IA.
  const SpecStopAiButton({
    required this.onStop,
    this.buttonKey,
    this.indicatorKey,
    this.tooltip = 'L’IA réfléchit… Cliquer pour arrêter la génération',
    super.key,
  });

  /// Callback exécuté lors du clic sur « Arrêter ».
  final VoidCallback onStop;

  /// Clé optionnelle appliquée au bouton.
  final Key? buttonKey;

  /// Clé optionnelle appliquée à l'indicateur d'attente.
  final Key? indicatorKey;

  /// Info-bulle affichée au survol.
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: FilledButton.icon(
        key: buttonKey,
        style: FilledButton.styleFrom(
          backgroundColor: colors.error,
          foregroundColor: colors.onError,
        ),
        onPressed: onStop,
        icon: SpecAiStopIndicator(
          key: indicatorKey,
          color: colors.onError,
        ),
        label: const Text('Arrêter'),
      ),
    );
  }
}

class _PendingAttachmentChip extends StatelessWidget {
  const _PendingAttachmentChip({
    required this.keyPrefix,
    required this.index,
    required this.attachment,
    required this.onRemove,
  });

  final String keyPrefix;
  final int index;
  final VibeChatAttachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: ValueKey('$keyPrefix-pending-attachment-$index'),
      color: scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 4, 2, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (attachment.isImage && attachment.bytes.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.memory(
                  attachment.bytes,
                  width: 26,
                  height: 26,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.image_outlined,
                    size: 18,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              )
            else
              Icon(
                attachment.isImage
                    ? Icons.image_outlined
                    : Icons.description_outlined,
                size: 18,
                color: scheme.onSecondaryContainer,
              ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(
                attachment.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSecondaryContainer,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            IconButton(
              key: ValueKey('$keyPrefix-remove-attachment-$index'),
              tooltip: 'Retirer ${attachment.name}',
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 24, height: 24),
              onPressed: onRemove,
              icon: Icon(
                Icons.close,
                size: 15,
                color: scheme.onSecondaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
