/// Volet de chat IA dédié à la gouvernance des Architecture Decision Records
/// ([AdrChatPane]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/architecture_decision_record.dart';
import '../../models/collab/workshop_collab_target.dart';
import '../../models/domain_catalog.dart';
import '../../services/spec_forge_controller.dart';
import '../collab/workshop_collab_target_factory.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_chat_focus.dart';
import '../spec_chat_widgets.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_stage_quick_actions.dart';

/// Construit les actions rapides contextuelles du chat IA de l'atelier ADR
/// ([AdrChatPane]) selon le scope actif, le catalogue ADR et la fiche
/// sélectionnée [selectedAdr].
List<SpecChatQuickAction> buildAdrQuickActions({
  required AdrCatalog adrCatalog,
  required DomainCatalog domainCatalog,
  required ValueChanged<String> onSendPrompt,
  FunctionalDomain? focusedDomain,
  ArchitectureDecisionRecord? selectedAdr,
  AdrScope? activeScopeFilter,
  AdrKind? activeKindFilter,
  DateTime? now,
}) {
  final referenceNow = (now ?? DateTime.now()).toUtc();
  final reviewHorizon = referenceNow.add(const Duration(days: 30));

  final adrDomain =
      selectedAdr?.scope == AdrScope.domain && selectedAdr?.domainId != null
      ? domainCatalog.domains
            .where((d) => d.id == selectedAdr!.domainId)
            .firstOrNull
      : null;
  final effectiveDomain = focusedDomain ?? adrDomain;
  final scopeTarget = effectiveDomain != null
      ? 'le domaine applicatif « ${effectiveDomain.name} » (${effectiveDomain.domainCode})'
      : 'le workspace (portée transverse)';

  final proposedRecords = adrCatalog.records
      .where((r) => r.status == AdrStatus.proposed)
      .toList();
  final dueReviewRecords = adrCatalog.records
      .where(
        (r) =>
            r.status == AdrStatus.accepted &&
            r.reviewDate != null &&
            !r.reviewDate!.isAfter(reviewHorizon),
      )
      .toList();
  final governanceCount = <String>{
    for (final r in proposedRecords) r.id,
    for (final r in dueReviewRecords) r.id,
  }.length;

  final missingImpactsOrLinks =
      selectedAdr != null &&
      (selectedAdr.systemImpacts.isEmpty ||
          (selectedAdr.linkedServiceIds.isEmpty &&
              selectedAdr.linkedBoundedContextIds.isEmpty &&
              selectedAdr.linkedCapabilityIds.isEmpty));

  final missingRulesOrFinOps =
      selectedAdr != null &&
      (selectedAdr.enforcementRules.isEmpty ||
          selectedAdr.verificationCriteria.isEmpty ||
          selectedAdr.implementationSteps.isEmpty ||
          selectedAdr.costImpact == null);

  final stackHint = domainCatalog.techStacks.isEmpty
      ? ''
      : ' (stacks disponibles : ${domainCatalog.techStacks.take(5).map((s) => s.name).join(', ')})';

  return <SpecChatQuickAction>[
    SpecChatQuickAction(
      id: 'adr-qa-discover',
      label: effectiveDomain != null
          ? 'Proposer ADR (${effectiveDomain.domainCode})'
          : 'Proposer ADR manquants',
      tooltip:
          'Identifier les décisions structurantes manquantes à partir des applicatifs, Bounded Contexts, Context Map, contrats et NFR',
      icon: Icons.gavel_rounded,
      isPrimary: true,
      onPressed: () => onSendPrompt(
        effectiveDomain != null
            ? 'Analyse $scopeTarget (applicatifs, Bounded Contexts, Context Map, contrats, Sagas et exigences NFR) et propose les ADR MADR structurants manquants sans dupliquer les ADR existants.'
            : 'Analyse $scopeTarget (applicatifs, Bounded Contexts, relations Context Map, sécurité, messaging, observabilité, persistance, CI/CD) et propose les ADR transverses manquants sans dupliquer les ADR existants.',
      ),
    ),
    SpecChatQuickAction(
      id: 'adr-qa-build',
      label: 'Proposer ADR Build',
      tooltip:
          'Formaliser des ADR de nature Build (`kind: "build"`) ciblant une stack technique et ses couches avec des `enforcementRules`',
      icon: Icons.construction_outlined,
      onPressed: () => onSendPrompt(
        'Propose des ADR de nature Build (`kind: "build"`) pertinents pour $scopeTarget$stackHint, en renseignant `techStackId`, les couches ciblées (`buildLayers`) et des `enforcementRules` directement exploitables lors de la génération de code.',
      ),
    ),
    if (adrCatalog.records.length >= 2)
      SpecChatQuickAction(
        id: 'adr-qa-audit-coherence',
        label: 'Auditer cohérence & doublons',
        tooltip:
            'Détecter contradictions entre ADR acceptés, doublons potentiels à fusionner/remplacer (`supersedesIds`) et trous de gouvernance',
        icon: Icons.fact_check_outlined,
        onPressed: () => onSendPrompt(
          'Audite l’ensemble des ADR du catalogue (utilise `inspect_adr` si besoin) : détecte les contradictions entre décisions `accepted`, les ADR redondants ou chevauchants (à consolider ou remplacer via `supersedesIds`) et les angles morts de gouvernance.',
        ),
      ),
    if (selectedAdr != null)
      SpecChatQuickAction(
        id: 'adr-qa-challenge-selected',
        label: 'Challenger ${selectedAdr.code}',
        tooltip:
            'Challenger les drivers, comparer au moins 2 options pour/contre, expliciter compromis négatifs, risques et clause de révision',
        icon: Icons.psychology_outlined,
        onPressed: () => onSendPrompt(
          'Challenge ${selectedAdr.code} (« ${selectedAdr.title} ») en conservant son `id` et son `number` : renforce les `decisionDrivers`, complète les `optionsConsidered` (pour/contre), explicite les compromis négatifs (`negativeConsequences`), les `risks` avec mitigations et la clause de révision (`reviewDate` / `reviewTrigger`).',
        ),
      ),
    if (selectedAdr != null)
      SpecChatQuickAction(
        id: 'adr-qa-impacts-selected',
        label: missingImpactsOrLinks
            ? 'Impacts & liens (à compléter)'
            : 'Impacts & traçabilité',
        tooltip:
            'Analyser les `systemImpacts` sur tous les applicatifs du workspace et relier BC, Capabilities, services et références Spec',
        icon: Icons.hub_outlined,
        onPressed: () => onSendPrompt(
          'Analyse en détail les impacts de ${selectedAdr.code} (« ${selectedAdr.title} ») sur tous les applicatifs du workspace (`systemImpacts` : `impactType`, `severity`, `breakingChange`, `summary`, `requiredActions`) et complète sa traçabilité (`linkedServiceIds`, `linkedBoundedContextIds`, `linkedCapabilityIds`, `linkedSpecRefs`). Conserve son `id` et son `number`.',
        ),
      ),
    if (selectedAdr != null && missingRulesOrFinOps)
      SpecChatQuickAction(
        id: 'adr-qa-rules-finops-selected',
        label: 'Règles, vérif. & FinOps',
        tooltip:
            'Compléter `enforcementRules`, `verificationCriteria`, `implementationSteps`, `costImpact` et `qualityImpacts` sur cet ADR',
        icon: Icons.checklist_rtl_rounded,
        onPressed: () => onSendPrompt(
          'Complète la gouvernance opérationnelle de ${selectedAdr.code} (« ${selectedAdr.title} ») en conservant son `id` et son `number` : ajoute des `enforcementRules` actionnables, les `verificationCriteria`, un plan `implementationSteps`, l’impact FinOps (`costImpact`) et les axes qualité (`qualityImpacts`).',
        ),
      ),
    if (selectedAdr != null && selectedAdr.mermaidDiagram.isEmpty)
      SpecChatQuickAction(
        id: 'adr-qa-mermaid-selected',
        label: 'Schéma Mermaid',
        tooltip:
            'Générer un diagramme Mermaid illustrant clairement l’architecture retenue dans cet ADR',
        icon: Icons.schema_outlined,
        onPressed: () => onSendPrompt(
          'Ajoute un diagramme Mermaid clair et synthétique (`mermaidDiagram`) sur ${selectedAdr.code} (« ${selectedAdr.title} ») illustrant l’architecture et les flux retenus, en conservant son `id`, son `number` et son contenu existant.',
        ),
      ),
    if (selectedAdr != null && selectedAdr.status == AdrStatus.accepted)
      SpecChatQuickAction(
        id: 'adr-qa-supersede-selected',
        label: 'Remplacer ${selectedAdr.code}',
        tooltip:
            'Créer un nouvel ADR qui remplace ${selectedAdr.code} via `supersedesIds` sans écraser l’historique',
        icon: Icons.swap_horiz_rounded,
        onPressed: () => onSendPrompt(
          'Propose un nouvel ADR qui remplace ${selectedAdr.code} (« ${selectedAdr.title} ») via `supersedesIds` (sans écraser l’historique), en détaillant le nouveau contexte, les options et le plan de transition.',
        ),
      ),
    if (selectedAdr != null && selectedAdr.status == AdrStatus.proposed)
      SpecChatQuickAction(
        id: 'adr-qa-accept-selected',
        label: 'Valider ${selectedAdr.code}',
        tooltip:
            'Vérifier la complétude MADR de ${selectedAdr.code} et le passer au statut `accepted` si tout est prêt',
        icon: Icons.verified_outlined,
        onPressed: () => onSendPrompt(
          'Effectue une revue finale de complétude MADR sur ${selectedAdr.code} (« ${selectedAdr.title} ») : complète tout point mineur manquant et passe son statut à `accepted` (ou pose tes dernières questions bloquantes via `askUser`).',
        ),
      ),
    if (governanceCount > 0)
      SpecChatQuickAction(
        id: 'adr-qa-governance-pending',
        label: () {
          if (proposedRecords.isNotEmpty && dueReviewRecords.isNotEmpty) {
            return 'Arbitrer (${proposedRecords.length} prop. · ${dueReviewRecords.length} rév.)';
          }
          if (proposedRecords.isNotEmpty) {
            return 'Arbitrer ${proposedRecords.length} proposé${proposedRecords.length > 1 ? 's' : ''}';
          }
          return 'Réviser ${dueReviewRecords.length} ADR';
        }(),
        tooltip:
            'Synthétiser les ADR en statut Proposé ou proches de leur date de révision pour les arbitrer',
        icon: Icons.event_repeat_rounded,
        onPressed: () => onSendPrompt(
          'Fais le point de gouvernance sur les ADR en attente d’arbitrage ou de révision : '
          '${proposedRecords.isNotEmpty ? 'Proposés : ${proposedRecords.map((r) => '${r.code} (« ${r.title} »)').join(', ')}. ' : ''}'
          '${dueReviewRecords.isNotEmpty ? 'À réviser : ${dueReviewRecords.map((r) => '${r.code} (« ${r.title} »)').join(', ')}. ' : ''}'
          'Recommande pour chacun la décision à prendre (accepter, rejeter, prolonger ou remplacer via `supersedesIds`).',
        ),
      ),
  ];
}

/// Conversation avec l'Architecte Solution IA pour identifier, arbitrer,
/// rédiger et faire évoluer les ADR du workspace et des domaines.
class AdrChatPane extends StatefulWidget {
  /// Crée le volet de chat IA ADR connecté à [controller].
  const AdrChatPane({
    required this.controller,
    required this.focusedDomain,
    required this.selectedAdr,
    required this.onCollapse,
    this.activeScopeFilter,
    this.hasExplicitScopeFilter = false,
    this.activeKindFilter,
    this.hasExplicitKindFilter = false,
    this.activeStatusFilter,
    this.hasExplicitStatusFilter = false,
    this.activeCategoryFilter,
    this.hasExplicitCategoryFilter = false,
    this.activeSearchQuery = '',
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine actuellement ciblé par le filtre, ou `null` pour le workspace global.
  final FunctionalDomain? focusedDomain;

  /// Fiche ADR actuellement sélectionnée dans l'atelier, le cas échéant.
  final ArchitectureDecisionRecord? selectedAdr;

  /// Filtre de portée actif dans l'atelier (`null` = tous les scopes).
  final AdrScope? activeScopeFilter;

  /// Indique si [activeScopeFilter] provient explicitement de la vue parente.
  final bool hasExplicitScopeFilter;

  /// Filtre de nature actif (`null` = toutes natures).
  final AdrKind? activeKindFilter;

  /// Indique si [activeKindFilter] provient explicitement de la vue parente.
  final bool hasExplicitKindFilter;

  /// Filtre de statut actif (`null` = tous statuts).
  final AdrStatus? activeStatusFilter;

  /// Indique si [activeStatusFilter] provient explicitement de la vue parente.
  final bool hasExplicitStatusFilter;

  /// Filtre de catégorie actif (`null` = toutes catégories).
  final AdrCategory? activeCategoryFilter;

  /// Indique si [activeCategoryFilter] provient explicitement de la vue parente.
  final bool hasExplicitCategoryFilter;

  /// Recherche plein texte active dans l'atelier ADR.
  final String activeSearchQuery;

  /// Callback repliant le volet de chat sur son rail latéral.
  final VoidCallback onCollapse;

  /// Sélecteurs injectables de pièces jointes et presse-papiers (tests).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<AdrChatPane> createState() => _AdrChatPaneState();
}

class _AdrChatPaneState extends State<AdrChatPane> {
  static const String _keyPrefix = 'adr-chat';

  static const _focusAuditPrompt =
      'Audite les ADR cochés : relève les contradictions, les doublons et les '
      'arbitrages nécessaires.';
  static const _focusChallengePrompt =
      'Challenge les ADR cochés : complète les options, les compromis négatifs '
      'et les risques, en conservant leurs identifiants et numéros.';

  final ScrollController _scroll = ScrollController();
  int _lastCount = 0;

  SpecForgeController get _controller => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _selectedAdrScopeBadge(ArchitectureDecisionRecord adr) {
    final catalog = _controller.domainCatalog;
    final scopePart = adr.scope == AdrScope.workspace
        ? 'Transverse'
        : () {
            final dom = adr.domainId == null
                ? null
                : catalog.domains
                      .where((d) => d.id == adr.domainId)
                      .firstOrNull;
            return 'Domaine applicatif ${dom?.name ?? adr.domainId ?? ''}';
          }();
    if (adr.kind == AdrKind.build) {
      final stack = adr.techStackId == null
          ? null
          : catalog.techStacks
                .where((s) => s.id == adr.techStackId)
                .firstOrNull;
      return '$scopePart · Build${stack == null ? '' : ' ${stack.name}'}';
    }
    return scopePart;
  }

  List<String> _quickPrompts() {
    final domain = widget.focusedDomain;
    final adr = widget.selectedAdr;
    final adrDomain = adr?.scope == AdrScope.domain && adr?.domainId != null
        ? _controller.domainCatalog.domains
              .where((d) => d.id == adr!.domainId)
              .firstOrNull
        : null;
    final effectiveDomain = domain ?? adrDomain;
    return <String>[
      if (effectiveDomain == null)
        'Analyse le workspace et propose les ADR transverses essentiels (messaging, auth/SSO, observabilité, persistance, CI/CD).'
      else
        'Analyse le domaine applicatif « ${effectiveDomain.name} » (${effectiveDomain.domainCode}) et propose les ADR structurants adaptés à ses applicatifs, contrats et Sagas.',
      if (adr != null)
        'Challenge ${adr.code} (« ${adr.title} ») : complète les options pour/contre, les compromis négatifs et les risques.',
      if (adr != null && adr.status == AdrStatus.accepted)
        'Propose un nouvel ADR qui remplace ${adr.code} (supersedes) en expliquant l’évolution architecturale.',
      if (adr == null)
        'Rédige un ADR MADR comparant plusieurs options pour notre prochain choix d’architecture.',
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
    final request = SpecChatFocus.read(context).request(
      text,
      requestsMoreQuestions: requestsMoreQuestions,
    );
    unawaited(
      _controller.sendAdrMessage(
        request,
        focusedDomainId: widget.focusedDomain?.id,
        focusedAdrId: widget.selectedAdr?.id,
        activeScopeFilter: widget.activeScopeFilter,
        hasExplicitScopeFilter: widget.hasExplicitScopeFilter,
        activeKindFilter: widget.activeKindFilter,
        hasExplicitKindFilter: widget.hasExplicitKindFilter,
        activeStatusFilter: widget.activeStatusFilter,
        hasExplicitStatusFilter: widget.hasExplicitStatusFilter,
        activeCategoryFilter: widget.activeCategoryFilter,
        hasExplicitCategoryFilter: widget.hasExplicitCategoryFilter,
        activeSearchQuery: widget.activeSearchQuery,
        attachments: attachments,
        requestsMoreQuestions: requestsMoreQuestions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _controller.adrChatMessages;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _controller.isSending || !SpecForgePrismScope.of(context).canEdit;
    final sendingThis = _controller.isSendingAdr;
    final hasFocus = SpecChatFocus.watch(context).items.isNotEmpty;
    final prompts = hasFocus
        ? const [_focusAuditPrompt, _focusChallengePrompt]
        : _quickPrompts();
    final filterLabel = widget.focusedDomain != null
        ? 'Domaine applicatif : ${widget.focusedDomain!.name}'
        : switch (widget.activeScopeFilter) {
            AdrScope.workspace => 'Transverse (Workspace)',
            AdrScope.domain => 'Domaine applicatif',
            null =>
              widget.hasExplicitScopeFilter
                  ? 'Tous les scopes'
                  : 'Transverse (Workspace)',
          };
    final selectedAdr = widget.selectedAdr;
    final scopeSubtitle = !hasFocus && selectedAdr != null
        ? '${selectedAdr.code} (${_selectedAdrScopeBadge(selectedAdr)})'
        : filterLabel;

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
                  Icon(Icons.gavel_rounded, size: 18, color: colors.primary),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Architecte ADR',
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
                      onPressed: busy ? null : _controller.clearAdrChat,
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
                      final inspection = _controller.inspectAdrAiContext(
                        focusedDomainId: widget.focusedDomain?.id,
                        focusedAdrId: widget.selectedAdr?.id,
                        activeScopeFilter: widget.activeScopeFilter,
                        hasExplicitScopeFilter: widget.hasExplicitScopeFilter,
                        activeKindFilter: widget.activeKindFilter,
                        hasExplicitKindFilter: widget.hasExplicitKindFilter,
                        activeStatusFilter: widget.activeStatusFilter,
                        hasExplicitStatusFilter: widget.hasExplicitStatusFilter,
                        activeCategoryFilter: widget.activeCategoryFilter,
                        hasExplicitCategoryFilter:
                            widget.hasExplicitCategoryFilter,
                        activeSearchQuery: widget.activeSearchQuery,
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
                        'Co-concevez vos Architecture Decision Records (MADR) avec l’Architecte IA : '
                        'comparez plusieurs options, explicitez les compromis et gardez les décisions « Accepté » '
                        'actives comme garde-fous pour les agents Design et les prompts Build.',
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
                        agentTitle: 'Architecte ADR',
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
                          _controller.submitAdrAskUserAnswers(
                            message.id,
                            answers,
                            focusedDomainId: widget.focusedDomain?.id,
                            focusedAdrId: widget.selectedAdr?.id,
                            activeScopeFilter: widget.activeScopeFilter,
                            hasExplicitScopeFilter:
                                widget.hasExplicitScopeFilter,
                            activeKindFilter: widget.activeKindFilter,
                            hasExplicitKindFilter: widget.hasExplicitKindFilter,
                            activeStatusFilter: widget.activeStatusFilter,
                            hasExplicitStatusFilter:
                                widget.hasExplicitStatusFilter,
                            activeCategoryFilter: widget.activeCategoryFilter,
                            hasExplicitCategoryFilter:
                                widget.hasExplicitCategoryFilter,
                            activeSearchQuery: widget.activeSearchQuery,
                          ),
                      onAskMore: (answers) =>
                          _controller.submitAdrAskUserAnswers(
                            message.id,
                            answers,
                            focusedDomainId: widget.focusedDomain?.id,
                            focusedAdrId: widget.selectedAdr?.id,
                            activeScopeFilter: widget.activeScopeFilter,
                            hasExplicitScopeFilter:
                                widget.hasExplicitScopeFilter,
                            activeKindFilter: widget.activeKindFilter,
                            hasExplicitKindFilter: widget.hasExplicitKindFilter,
                            activeStatusFilter: widget.activeStatusFilter,
                            hasExplicitStatusFilter:
                                widget.hasExplicitStatusFilter,
                            activeCategoryFilter: widget.activeCategoryFilter,
                            hasExplicitCategoryFilter:
                                widget.hasExplicitCategoryFilter,
                            activeSearchQuery: widget.activeSearchQuery,
                            askMore: true,
                          ),
                      onSkipAskUser: () => _controller.skipAdrAskUser(
                        message.id,
                        focusedDomainId: widget.focusedDomain?.id,
                        focusedAdrId: widget.selectedAdr?.id,
                        activeScopeFilter: widget.activeScopeFilter,
                        hasExplicitScopeFilter: widget.hasExplicitScopeFilter,
                        activeKindFilter: widget.activeKindFilter,
                        hasExplicitKindFilter: widget.hasExplicitKindFilter,
                        activeStatusFilter: widget.activeStatusFilter,
                        hasExplicitStatusFilter: widget.hasExplicitStatusFilter,
                        activeCategoryFilter: widget.activeCategoryFilter,
                        hasExplicitCategoryFilter:
                            widget.hasExplicitCategoryFilter,
                        activeSearchQuery: widget.activeSearchQuery,
                      ),
                      onRetry: () => _controller.retryLastAdrTurn(
                        focusedDomainId: widget.focusedDomain?.id,
                        focusedAdrId: widget.selectedAdr?.id,
                        activeScopeFilter: widget.activeScopeFilter,
                        hasExplicitScopeFilter: widget.hasExplicitScopeFilter,
                        activeKindFilter: widget.activeKindFilter,
                        hasExplicitKindFilter: widget.hasExplicitKindFilter,
                        activeStatusFilter: widget.activeStatusFilter,
                        hasExplicitStatusFilter: widget.hasExplicitStatusFilter,
                        activeCategoryFilter: widget.activeCategoryFilter,
                        hasExplicitCategoryFilter:
                            widget.hasExplicitCategoryFilter,
                        activeSearchQuery: widget.activeSearchQuery,
                      ),
                    );
                  },
                ),
        ),
        SpecChatComposer(
          quickActions: SpecChatQuickActionsBar(
            barKey: const ValueKey('$_keyPrefix-quick-actions'),
            sending: busy,
            actions: hasFocus
                ? [
                    SpecChatQuickAction(
                      id: 'adr-qa-audit-focus',
                      label: 'Auditer le focus',
                      tooltip: _focusAuditPrompt,
                      icon: Icons.fact_check_outlined,
                      onPressed: () => _send(_focusAuditPrompt),
                    ),
                    SpecChatQuickAction(
                      id: 'adr-qa-challenge-focus',
                      label: 'Challenger le focus',
                      tooltip: _focusChallengePrompt,
                      icon: Icons.psychology_outlined,
                      onPressed: () => _send(_focusChallengePrompt),
                    ),
                  ]
                : buildAdrQuickActions(
                    adrCatalog: _controller.adrCatalog,
                    domainCatalog: _controller.domainCatalog,
                    focusedDomain: widget.focusedDomain,
                    selectedAdr: selectedAdr,
                    activeScopeFilter: widget.activeScopeFilter,
                    activeKindFilter: widget.activeKindFilter,
                    onSendPrompt: _send,
                  ),
          ),
          conversationUsages: messages.map((m) => m.usage),
          workshopCollab: WorkshopCollabTargetFactory.build(
            controller: _controller,
            scopeKey: hasFocus
                ? 'adr:catalog:${widget.activeScopeFilter?.name ?? 'all'}:${widget.focusedDomain?.id ?? ''}'
                : 'adr:${selectedAdr?.id ?? widget.focusedDomain?.id ?? 'workspace'}',
            workshopKind: SpecWorkshopKind.adr,
            title: !hasFocus && selectedAdr != null
                ? '${selectedAdr.code} — ${selectedAdr.title}'
                : 'Décisions d’architecture (ADR)',
            subtitle: scopeSubtitle,
            contextInspectionBuilder: () => _controller.inspectAdrAiContext(
              focusedDomainId: widget.focusedDomain?.id,
              focusedAdrId: widget.selectedAdr?.id,
              activeScopeFilter: widget.activeScopeFilter,
              hasExplicitScopeFilter: widget.hasExplicitScopeFilter,
              activeKindFilter: widget.activeKindFilter,
              hasExplicitKindFilter: widget.hasExplicitKindFilter,
              activeStatusFilter: widget.activeStatusFilter,
              hasExplicitStatusFilter: widget.hasExplicitStatusFilter,
              activeCategoryFilter: widget.activeCategoryFilter,
              hasExplicitCategoryFilter: widget.hasExplicitCategoryFilter,
              activeSearchQuery: widget.activeSearchQuery,
            ),
            onApplyToNativeAgent: (prompt) async => _send(prompt),
          ),
          keyPrefix: _keyPrefix,
          sending: busy,
          hintText: 'Arbitrer ou rédiger un ADR ($scopeSubtitle)…',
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
