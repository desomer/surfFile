/// Volet de chat IA dédié aux ateliers de conception Frontend d'un domaine
/// fonctionnel ([FrontendDesignChatPane]) : Design System & Composants UI ou
/// Écrans, Vues & Formulaires.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../../ai/frontend_design_ai.dart';
import '../../../models/collab/workshop_collab_target.dart';
import '../../../models/domain_catalog.dart';
import '../../../services/spec_forge_controller.dart';
import '../../collab/workshop_collab_launcher_bar.dart';
import '../../collab/workshop_collab_target_factory.dart';
import '../../spec_ai_context_dialog.dart';
import '../../spec_chat_focus.dart';
import '../../spec_chat_widgets.dart';
import '../../spec_forge_glass.dart';

/// Conversation IA avec l'Architecte Frontend Clean Architecture & Design System,
/// contextualisée par un [FunctionalDomain], un atelier [mode] et un applicatif
/// Front cible optionnel [targetApplicationId].
class FrontendDesignChatPane extends StatefulWidget {
  /// Crée le volet de chat IA pour [domain] et [mode].
  const FrontendDesignChatPane({
    required this.controller,
    required this.domain,
    required this.mode,
    this.targetApplicationId,
    this.focusedScreenId,
    required this.onCollapse,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.draftAttachment,
    this.onClearDraftAttachment,
    super.key,
  });

  /// Contrôleur principal portant les domaines, maquettes et services IA.
  final SpecForgeController controller;

  /// Domaine fonctionnel actif.
  final FunctionalDomain domain;

  /// Mode d'atelier Frontend actif (`designSystem` ou `screensAndForms`).
  final FrontendDesignWorkspaceMode mode;

  /// Identifiant optionnel de l'applicatif Front ciblé (`null` = partagé / tous les fronts).
  final String? targetApplicationId;

  /// Identifiant optionnel de l'écran Frontend sélectionné, transmis à l'IA comme focus.
  final String? focusedScreenId;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteur optionnel de fichiers injectable pour les tests.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers injectable pour les tests.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel de détection d'image/média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images du presse-papiers lors d'un `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Pièce jointe proposée au composeur par la vue de l'écran actif.
  final VibeChatAttachment? draftAttachment;

  /// Retire la pièce jointe proposée lorsque le composeur l'envoie ou la retire.
  final VoidCallback? onClearDraftAttachment;

  @override
  State<FrontendDesignChatPane> createState() => _FrontendDesignChatPaneState();
}

class _FrontendDesignChatPaneState extends State<FrontendDesignChatPane> {
  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;
  String get _keyPrefix => 'frontend-chat-${widget.mode.name}';
  bool get _usesScreenFocus =>
      widget.mode == FrontendDesignWorkspaceMode.screensAndForms;

  Set<String>? get _scopedScreenIds {
    if (!_usesScreenFocus) return null;
    final items = SpecChatFocus.read(context).items;
    return items.isEmpty ? null : items.keys.toSet();
  }

  String Function(String)? get _applyViewFocus =>
      _usesScreenFocus ? null : SpecChatFocus.read(context).addToPrompt;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> _quickPrompts() {
    final domainName = widget.domain.name;
    return switch (widget.mode) {
      FrontendDesignWorkspaceMode.designSystem => <String>[
        'Déduis et structure les composants Atomic Design (atomes, molécules, organismes, templates) à partir des écrans et de la navigation (shells, routes, guards) du domaine applicatif « $domainName ».',
        'Propose le DESIGN.md (règles UX, accessibilité, conventions responsive) et le TOKENS.json (couleurs, espacements, typographie) adaptés au domaine applicatif « $domainName ».',
        'Enrichis les composants UI existants avec leurs variantes, exigences d’accessibilité clavier/WCAG et motifs de clés de test.',
      ],
      FrontendDesignWorkspaceMode.screensAndForms => <String>[
        'Conçois l’architecture technique des écrans du domaine applicatif « $domainName » (routes, zones cardinales, composants liés et contrats DTO/BFF).',
        'Détaille les formulaires et règles de validation client reliés aux Value Objects et aux règles de gestion métier RG-xxx.',
        'Complète les 4 états visuels (loading, empty, error, data) et les consignes responsive Desktop/Tablette/Mobile de chaque écran.',
      ],
      FrontendDesignWorkspaceMode.navigationAndGuards => <String>[
        'Structure les shells responsives, l’arborescence des routes typées et leurs paramètres (path/query) pour le domaine applicatif « $domainName ».',
        'Propose les guards d’authentification, guestOnly, RBAC (liés aux RG-xxx) et unsavedChanges avec protection anti-open-redirect.',
        'Audite la navigation actuelle (écrans sans route, boucles de redirection, routes sans guard, deep links et pages 404/403).',
      ],
    };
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
      _controller.sendFrontendDesignMessage(
        domainId: widget.domain.id,
        mode: widget.mode,
        targetApplicationId: widget.targetApplicationId,
        focusedScreenId: widget.focusedScreenId,
        scopedScreenIds: _scopedScreenIds,
        text: text,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
        applyFocus: _applyViewFocus,
      ),
    );
  }

  WorkshopCollabLauncherConfig _workshopConfig(String subtitle) {
    final controller = _controller;
    final domain = widget.domain;
    final mode = widget.mode;
    final appId = widget.targetApplicationId;
    final focusedId = widget.focusedScreenId;
    final focus = SpecChatFocus.watch(context);
    final usesScreenFocus = _usesScreenFocus;
    final ids = <String>{
      if (usesScreenFocus) ...focus.items.keys,
      if (usesScreenFocus && focus.items.isEmpty && focusedId != null) focusedId,
    };
    final scopedScreenIds = ids.isEmpty ? null : ids;
    final scopeSuffix = ids.isEmpty
        ? ''
        : ':screens:${(ids.toList()..sort()).map(Uri.encodeComponent).join(',')}';
    return WorkshopCollabTargetFactory.build(
      controller: controller,
      scopeKey: 'frontend_design:${domain.id}:${mode.name}:'
          '${appId ?? 'all'}$scopeSuffix',
      workshopKind: SpecWorkshopKind.frontendDesign,
      title: 'Conception Frontend · ${domain.name}',
      subtitle: usesScreenFocus && focus.items.isNotEmpty
          ? '$subtitle · ${focus.items.values.join(', ')}'
          : subtitle,
      useViewFocus: !usesScreenFocus,
      contextInspectionBuilder: () => controller.inspectFrontendDesignAiContext(
        domainId: domain.id,
        mode: mode,
        targetApplicationId: appId,
        scopedScreenIds: scopedScreenIds,
      ),
      onApplyToNativeAgent: (prompt) => controller.sendFrontendDesignMessage(
        domainId: domain.id,
        mode: mode,
        targetApplicationId: appId,
        text: prompt,
        scopedScreenIds: scopedScreenIds,
        applyFocus: usesScreenFocus ? null : focus.addToPrompt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.frontendDesignChat(
      domainId: widget.domain.id,
      mode: widget.mode,
    );
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending;
    final sendingThis = _controller.isSendingFrontendDesign(
      domainId: widget.domain.id,
      mode: widget.mode,
    );
    final prefix = _keyPrefix;
    final prompts = _quickPrompts();
    final headerIcon = switch (widget.mode) {
      FrontendDesignWorkspaceMode.designSystem => Icons.palette_outlined,
      FrontendDesignWorkspaceMode.screensAndForms =>
        Icons.dashboard_customize_outlined,
      FrontendDesignWorkspaceMode.navigationAndGuards =>
        Icons.alt_route_rounded,
    };
    final agentTitle =
        'Architecte Frontend (${widget.mode.label}) · ${widget.domain.name}';

    final targetApp = widget.targetApplicationId == null
        ? null
        : _controller.domainCatalog.microservices
              .where((s) => s.id == widget.targetApplicationId)
              .firstOrNull;
    final scopeSubtitle = targetApp == null
        ? 'Domaine applicatif ${widget.domain.domainCode} · Tous les fronts (Partagé)'
        : 'Domaine applicatif ${widget.domain.domainCode} · ${targetApp.name} (${targetApp.kind.shortLabel})';
    final focusedScreen = widget.focusedScreenId == null
        ? null
        : (widget.domain.frontendDesign?.screens ?? const [])
              .where((s) => s.id == widget.focusedScreenId)
              .firstOrNull;
    final subtitle = focusedScreen == null
        ? scopeSubtitle
        : 'Focus : ${focusedScreen.code.isEmpty ? '' : '${focusedScreen.code} · '}${focusedScreen.name} · $scopeSubtitle';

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
                  Icon(headerIcon, size: 18, color: colors.primary),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          agentTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          subtitle,
                          key: ValueKey('$prefix-scope-subtitle'),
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
                      key: ValueKey('$prefix-clear'),
                      tooltip: 'Effacer la conversation',
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      onPressed: busy
                          ? null
                          : () => _controller.clearFrontendDesignChat(
                              domainId: widget.domain.id,
                              mode: widget.mode,
                            ),
                    ),
                  IconButton(
                    key: ValueKey('$prefix-collapse'),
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
                    keyPrefix: prefix,
                    onPressed: () {
                      final inspection = _controller
                          .inspectFrontendDesignAiContext(
                            domainId: widget.domain.id,
                            mode: widget.mode,
                            targetApplicationId: widget.targetApplicationId,
                            focusedScreenId: widget.focusedScreenId,
                            scopedScreenIds: _scopedScreenIds,
                          );
                      if (inspection != null) {
                        showSpecAiContextDialog(
                          context,
                          inspection: inspection,
                          useViewFocus: !_usesScreenFocus,
                        );
                      }
                    },
                  ),
                  if (messages.isNotEmpty)
                    OutlinedButton.icon(
                      key: ValueKey('$prefix-ask-more'),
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
                        widget.mode == FrontendDesignWorkspaceMode.designSystem
                            ? 'Décrivez la charte visuelle, importez une maquette ou lancez une suggestion pour structurer les tokens et composants UI de « ${widget.domain.name} ».'
                            : 'Décrivez les vues et formulaires attendus, joignez une capture d’écran ou lancez une suggestion pour concevoir les écrans de « ${widget.domain.name} ».',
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
                              key: ValueKey('$prefix-quick-$i'),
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
                        keyPrefix: prefix,
                        agentTitle: agentTitle,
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
                      keyPrefix: prefix,
                      message: message,
                      sending: busy,
                      aiService: _controller.aiService,
                      onSubmitAskUser: (answers) =>
                          _controller.submitFrontendDesignAskUserAnswers(
                            domainId: widget.domain.id,
                            mode: widget.mode,
                            targetApplicationId: widget.targetApplicationId,
                            focusedScreenId: widget.focusedScreenId,
                            scopedScreenIds: _scopedScreenIds,
                            messageId: message.id,
                            answers: answers,
                            applyFocus: _applyViewFocus,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitFrontendDesignAskUserAnswers(
                            domainId: widget.domain.id,
                            mode: widget.mode,
                            targetApplicationId: widget.targetApplicationId,
                            focusedScreenId: widget.focusedScreenId,
                            scopedScreenIds: _scopedScreenIds,
                            messageId: message.id,
                            answers: answers,
                            askMore: true,
                            applyFocus: _applyViewFocus,
                          ),
                      onSkipAskUser: () =>
                          _controller.skipFrontendDesignAskUser(
                            domainId: widget.domain.id,
                            mode: widget.mode,
                            targetApplicationId: widget.targetApplicationId,
                            focusedScreenId: widget.focusedScreenId,
                            scopedScreenIds: _scopedScreenIds,
                            messageId: message.id,
                            applyFocus: _applyViewFocus,
                          ),
                      onRetry: () => _controller.retryLastFrontendDesignTurn(
                        domainId: widget.domain.id,
                        mode: widget.mode,
                        targetApplicationId: widget.targetApplicationId,
                        focusedScreenId: widget.focusedScreenId,
                        scopedScreenIds: _scopedScreenIds,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: _workshopConfig(
            SpecChatFocus.read(context).items.isEmpty ? subtitle : scopeSubtitle,
          ),
          keyPrefix: prefix,
          sending: busy,
          hintText: widget.mode == FrontendDesignWorkspaceMode.designSystem
              ? 'Concevoir les tokens ou composants UI (${widget.domain.name})…'
              : 'Concevoir les écrans, slots et formulaires (${widget.domain.name})…',
          onSend: (text, attachments) => _send(text, attachments: attachments),
          onStop: _controller.stopAiGeneration,
          pickAttachments: widget.pickAttachments,
          pasteAttachments: widget.pasteAttachments,
          hasClipboardMedia: widget.hasClipboardMedia,
          pasteClipboardMedia: widget.pasteClipboardMedia,
          draftAttachment: widget.draftAttachment,
          onClearDraftAttachment: widget.onClearDraftAttachment,
        ),
      ],
    );
  }
}
