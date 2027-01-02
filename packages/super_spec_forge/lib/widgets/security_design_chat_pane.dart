/// Volet de conversation de la page « Sécurité by design »
/// ([SecurityDesignChatPane]) et sa mise en page repliable
/// ([SecurityDesignChatLayout]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/collab/workshop_collab_target.dart';
import '../services/spec_forge_controller.dart';
import 'collab/workshop_collab_target_factory.dart';
import 'spec_ai_context_dialog.dart';
import 'spec_chat_focus.dart';
import 'spec_chat_widgets.dart';
import 'spec_forge_glass.dart';
import 'spec_split_handle.dart';

/// Préfixe des clés du chat sécurité.
const String securityDesignChatKeyPrefix = 'security-design-chat';

/// Demande d'analyse complète, partagée par le chat et l'onglet des failles.
const String securityDesignFullReviewPrompt =
    'Cherche les failles de conception du projet dans toutes les familles : '
    'surconsommation, partenaire sans réponse, détournement de fonctions, accès, exposition de données, '
    'intégrité, disponibilité, dépendances externes et détection. Commence par '
    'les appels critiques non idempotents, exécutables x fois, et les appels '
    'partenaires dont le timeout n’est pas traité. Consulte les '
    'points d’entrée, les appels sortants et les cas d’usage avant de conclure, '
    'puis enregistre les failles étayées.';

/// Analyses ciblées proposées dans une conversation vide.
const List<({IconData icon, String label, String prompt})> _suggestions = [
  (
    icon: Icons.replay_rounded,
    label: 'Appels critiques rejouables',
    prompt:
        'Cherche les appels d’API critiques et non idempotents qu’on peut '
        'répéter pour exécuter l’opération x fois : paiement, remboursement, '
        'commande, crédit, envoi… Pour chacun, dis ce que produit le deuxième '
        'appel et quelle protection manque.',
  ),
  (
    icon: Icons.timer_off_outlined,
    label: 'Timeout d’un partenaire',
    prompt:
        'Pour chaque appel à un partenaire externe qui produit un effet '
        '(stock, paiement, commande…), dis ce qui se passe après un timeout : '
        'l’appel a-t-il pu être exécuté, faut-il relancer, et comment le '
        'savoir ? Demande-moi ce que garantit le partenaire si la '
        'spécification ne le dit pas.',
  ),
  (
    icon: Icons.sync_problem_rounded,
    label: 'Détournement de fonctions',
    prompt:
        'Cherche comment un utilisateur légitime pourrait détourner les '
        'fonctions prévues : répétition, contournement d’étape, valeurs '
        'décidées par le client.',
  ),
  (
    icon: Icons.key_rounded,
    label: 'Accès aux données d’autrui',
    prompt:
        'Cherche les accès possibles aux données ou aux actions d’un autre '
        'utilisateur, et les droits qui ne sont pas vérifiés côté serveur.',
  ),
  (
    icon: Icons.speed_rounded,
    label: 'Volumes sans limite',
    prompt:
        'Cherche les listes et exports sans plafond, les traitements coûteux '
        'et les envois ou services payants sans quota.',
  ),
];

/// Conversation avec l'architecte sécurité IA.
class SecurityDesignChatPane extends StatefulWidget {
  /// Crée le volet connecté au [controller].
  const SecurityDesignChatPane({
    required this.controller,
    required this.onCollapse,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur du projet ouvert.
  final SpecForgeController controller;

  /// Replie le volet.
  final VoidCallback onCollapse;

  /// Sélecteur de fichiers.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecture du presse-papiers.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Vrai si le presse-papiers contient un média.
  final bool Function()? hasClipboardMedia;

  /// Lecture des médias du presse-papiers.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<SecurityDesignChatPane> createState() => _SecurityDesignChatPaneState();
}

class _SecurityDesignChatPaneState extends State<SecurityDesignChatPane> {
  final _scrollController = ScrollController();
  int _renderedCount = 0;

  SpecForgeController get _controller => widget.controller;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!_scrollController.hasClients) return;
    unawaited(
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final project = _controller.project;
    if (project == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final messages = project.projectAudit.securityChatMessages;
    final sending = _controller.isSending;
    final sendingHere = _controller.isSendingSecurityDesign;
    final focus = SpecChatFocus.watch(context);
    if (messages.length != _renderedCount || sendingHere) {
      _renderedCount = messages.length;
      _scrollToEnd();
    }
    return ColoredBox(
      color: SpecForgeGlass.fill(colors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(context, focus, hasMessages: messages.isNotEmpty),
          const Divider(height: 1),
          Expanded(
            child: messages.isEmpty && !sendingHere
                ? _buildEmptyState(context, focus)
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(14),
                    itemCount: messages.length + (sendingHere ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= messages.length) {
                        return SpecStreamingBubble(
                          keyPrefix: securityDesignChatKeyPrefix,
                          agentTitle: 'Architecte sécurité',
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
                        keyPrefix: securityDesignChatKeyPrefix,
                        message: message,
                        sending: sending,
                        aiService: _controller.aiService,
                        onSubmitAskUser: (answers) =>
                            _controller.submitSecurityDesignAskUserAnswers(
                              message.id,
                              answers,
                              applyFocus: focus.addToPrompt,
                            ),
                        onAskMore: (answers) async {
                          await _controller.submitSecurityDesignAskUserAnswers(
                            message.id,
                            answers,
                            applyFocus: focus.addToPrompt,
                          );
                          await _controller.sendSecurityDesignMessage(
                            '',
                            requestsMoreQuestions: true,
                            applyFocus: focus.addToPrompt,
                          );
                        },
                        onSkipAskUser: () =>
                            _controller.skipSecurityDesignAskUser(
                              message.id,
                              applyFocus: focus.addToPrompt,
                            ),
                        onRetry: _controller.retryLastSecurityDesignTurn,
                      );
                    },
                  ),
          ),
          SpecChatComposer(
            keyPrefix: securityDesignChatKeyPrefix,
            conversationUsages: messages.map((m) => m.usage),
            workshopCollab: WorkshopCollabTargetFactory.build(
              controller: _controller,
              scopeKey: 'security:${project.id}',
              workshopKind: SpecWorkshopKind.securityDesign,
              title: 'Sécurité by design — ${project.name}',
              contextInspectionBuilder:
                  _controller.inspectSecurityDesignAiContext,
              onApplyToNativeAgent: (text) =>
                  _controller.sendSecurityDesignMessage(
                    text,
                    applyFocus: focus.addToPrompt,
                  ),
            ),
            sending: sending,
            hintText: 'Ex. : peut-on rembourser deux fois la même commande ?',
            onSend: (text, attachments) => _controller.sendSecurityDesignMessage(
              text,
              attachments: attachments,
              applyFocus: focus.addToPrompt,
            ),
            onStop: _controller.stopAiGeneration,
            pickAttachments: widget.pickAttachments,
            pasteAttachments: widget.pasteAttachments,
            hasClipboardMedia: widget.hasClipboardMedia,
            pasteClipboardMedia: widget.pasteClipboardMedia,
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    SpecChatFocus focus, {
    required bool hasMessages,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sending = _controller.isSending;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.policy_outlined, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Architecte sécurité IA',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Failles de conception',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('$securityDesignChatKeyPrefix-ask-more'),
                tooltip: 'Me poser des questions sur les volumes et les abus',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                onPressed: sending
                    ? null
                    : () => unawaited(
                        _controller.sendSecurityDesignMessage(
                          '',
                          requestsMoreQuestions: true,
                          applyFocus: focus.addToPrompt,
                        ),
                      ),
                icon: const Icon(Icons.quiz_outlined),
              ),
              if (hasMessages)
                IconButton(
                  key: const ValueKey('$securityDesignChatKeyPrefix-clear'),
                  tooltip: 'Effacer la conversation (les failles restent)',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  onPressed: sending
                      ? null
                      : _controller.clearSecurityDesignChat,
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
              IconButton(
                key: const ValueKey('$securityDesignChatKeyPrefix-collapse'),
                tooltip: 'Replier le chat IA',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                onPressed: widget.onCollapse,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: SpecChatContextButton(
              keyPrefix: securityDesignChatKeyPrefix,
              onPressed: () {
                final inspection = _controller.inspectSecurityDesignAiContext();
                if (inspection == null) return;
                unawaited(
                  showSpecAiContextDialog(context, inspection: inspection),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, SpecChatFocus focus) {
    final theme = Theme.of(context);
    final sending = _controller.isSending;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Chercher des failles de conception',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'L’IA lit les exigences, les règles, les objets, les points '
            'd’entrée et les appels sortants. Elle décrit un scénario, cite son '
            'indice et propose une correction. Vous décidez de la suite dans '
            'l’onglet Failles de conception.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const ValueKey('$securityDesignChatKeyPrefix-kickoff-btn'),
            onPressed: sending
                ? null
                : () => unawaited(
                    _controller.sendSecurityDesignMessage(
                      securityDesignFullReviewPrompt,
                    ),
                  ),
            icon: const Icon(Icons.search_rounded, size: 18),
            label: const Text('Lancer l’analyse complète'),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (index, item) in _suggestions.indexed)
                ActionChip(
                  key: ValueKey('$securityDesignChatKeyPrefix-suggestion-$index'),
                  avatar: Icon(item.icon, size: 15),
                  label: Text(item.label),
                  onPressed: sending
                      ? null
                      : () => unawaited(
                          _controller.sendSecurityDesignMessage(
                            item.prompt,
                            applyFocus: focus.addToPrompt,
                          ),
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Place le [chat] à gauche du [child], redimensionnable et repliable.
class SecurityDesignChatLayout extends StatefulWidget {
  /// Crée la mise en page.
  const SecurityDesignChatLayout({
    required this.chatBuilder,
    required this.child,
    super.key,
  });

  /// Construit le volet ; reçoit l'action de repli.
  final Widget Function(VoidCallback onCollapse) chatBuilder;

  /// Contenu principal.
  final Widget child;

  @override
  State<SecurityDesignChatLayout> createState() =>
      _SecurityDesignChatLayoutState();
}

class _SecurityDesignChatLayoutState extends State<SecurityDesignChatLayout> {
  static const double _defaultWidth = 360;
  static const double _minChatWidth = 280;
  static const double _minContentWidth = 420;

  double _width = _defaultWidth;

  /// `null` tant que l'utilisateur n'a pas choisi : le volet s'ouvre alors seul
  /// si la place suffit.
  bool? _isOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final available = constraints.maxWidth - SpecSplitHandle.width;
      final hasRoom = available >= _minChatWidth + _minContentWidth;
      final isOpen = _isOpen ?? hasRoom;
      final maxWidth = hasRoom ? available - _minContentWidth : available * 0.6;
      final width = _width.clamp(
        hasRoom ? _minChatWidth : maxWidth,
        maxWidth,
      );
      final colors = Theme.of(context).colorScheme;
      return SpecChatSplitRow(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isOpen)
            SizedBox(
              key: const ValueKey('$securityDesignChatKeyPrefix-pane'),
              width: width,
              child: widget.chatBuilder(() => setState(() => _isOpen = false)),
            )
          else
            Container(
              width: 38,
              color: SpecForgeGlass.fill(colors),
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: IconButton(
                key: const ValueKey('$securityDesignChatKeyPrefix-expand'),
                tooltip: 'Ouvrir l’architecte sécurité IA',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.policy_outlined, size: 20),
                onPressed: () => setState(() => _isOpen = true),
              ),
            ),
          if (isOpen)
            SpecSplitHandle(
              key: const ValueKey('$securityDesignChatKeyPrefix-handle'),
              onDoubleTap: () => setState(() => _width = _defaultWidth),
              onHorizontalDragUpdate: (details) =>
                  setState(() => _width = width + details.delta.dx),
            ),
          Expanded(child: widget.child),
        ],
      );
    },
  );
}
