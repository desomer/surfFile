/// Page dédiée d'atelier collaboratif multi-agents « Three Amigos » pour
/// compléter collectivement le brief d'un ticket Build ou Run ([ThreeAmigosView]).
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show
        AiConversationCostBadge,
        AiLiveUsageBadge,
        AiMessageUsageBadge,
        AiUsageMetrics,
        DirectoryPickerCallback,
        VibeAskUserCard;

import '../../ai/spec_ai_service.dart';
import '../../ai/three_amigos_ai.dart';
import '../../models/domain_catalog.dart';
import '../../models/run/run_request.dart';
import '../../models/run/three_amigos_session.dart';
import '../../services/spec_forge_controller.dart';
import '../build/markdown_rules_preview.dart';
import '../spec_ai_context_dialog.dart';
import '../spec_ask_user_explain_dialog.dart';
import '../spec_split_handle.dart';
import 'codebase_folders_picker.dart';
import 'run_requests_view.dart';

/// Page pleine largeur permettant de choisir les intervenants d'un atelier
/// « Three Amigos » (2 à N, plus intervenants personnalisés), de lancer la
/// discussion tour par tour des agents IA puis de prévisualiser et appliquer
/// les enrichissements proposés au brief du ticket (ou son découpage en
/// plusieurs tickets autonomes).
class ThreeAmigosView extends StatefulWidget {
  /// Crée la page Three Amigos pour le ticket [requestId] du backlog [backlogScope].
  const ThreeAmigosView({
    required this.controller,
    required this.requestId,
    required this.backlogScope,
    required this.onBack,
    this.onOpenRequest,
    this.pickDirectory,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Identifiant du ticket (`RunRequest.id`) discuté.
  final String requestId;

  /// Périmètre de persistance (`run` ou `build`).
  final RequestsBacklogScope backlogScope;

  /// Callback de retour vers la fiche ticket du backlog.
  final VoidCallback onBack;

  /// Callback optionnel pour ouvrir directement un ticket créé par découpage.
  final ValueChanged<String>? onOpenRequest;

  /// Sélecteur natif de dossier local optionnel (injectable en tests).
  final DirectoryPickerCallback? pickDirectory;

  @override
  State<ThreeAmigosView> createState() => _ThreeAmigosViewState();
}

class _ThreeAmigosViewState extends State<ThreeAmigosView> {
  static const double _defaultLeftFraction = 0.54;
  static const double _minLeftWidth = 360.0;
  static const double _minRightWidth = 320.0;

  final GlobalKey _splitRowKey = GlobalKey();
  final ScrollController _turnsScroll = ScrollController();
  final TextEditingController _goalCtrl = TextEditingController();
  final TextEditingController _humanNoteCtrl = TextEditingController();

  late List<ThreeAmigosParticipant> _availableParticipants;
  late List<String> _selectedParticipantIds;
  int _roundsCount = 1;
  bool _allowInteractiveQuestions = true;
  String? _activeSessionId;
  bool _configuringNewSession = false;
  double _leftFraction = _defaultLeftFraction;
  double _splitDragOffset = SpecSplitHandle.width / 2;

  String? _sectionsSyncedForKey;
  Set<String> _selectedProposalSections = <String>{};
  Set<String> _selectedSplitTicketIds = <String>{};
  ThreeAmigosSplitParentAction _selectedSplitParentAction =
      ThreeAmigosSplitParentAction.keepAsUmbrella;
  int _lastObservedTurnCount = 0;

  @override
  void initState() {
    super.initState();
    _availableParticipants = <ThreeAmigosParticipant>[
      ...ThreeAmigosCatalog.defaultParticipants,
      ...widget.controller.workshopCollabCustomPresets.customParticipants,
    ];
    _selectedParticipantIds = ThreeAmigosCatalog.initialSelection
        .map((p) => p.id)
        .toList();
    final req = _currentRequest();
    if (req != null && req.threeAmigosSessions.isNotEmpty) {
      _activeSessionId = req.threeAmigosSessions.last.id;
      _configuringNewSession = false;
    } else {
      _configuringNewSession = true;
    }
  }

  @override
  void dispose() {
    _turnsScroll.dispose();
    _goalCtrl.dispose();
    _humanNoteCtrl.dispose();
    super.dispose();
  }

  RunRequest? _currentRequest() => widget.controller
      .requestsCatalogFor(widget.backlogScope)
      .requestById(widget.requestId);

  File? _resolveMarkdownImage(String href) => widget.controller
      .resolveBacklogAttachmentFile(scope: widget.backlogScope, href: href);

  void _openMarkdownLink(String href) {
    unawaited(
      widget.controller.openBacklogMarkdownLink(
        scope: widget.backlogScope,
        href: href,
      ),
    );
  }

  List<ThreeAmigosParticipant> get _orderedSelectedParticipants {
    final byId = <String, ThreeAmigosParticipant>{
      for (final p in _availableParticipants) p.id: p,
    };
    return <ThreeAmigosParticipant>[
      for (final id in _selectedParticipantIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  void _toggleParticipant(String id) {
    setState(() {
      if (_selectedParticipantIds.contains(id)) {
        _selectedParticipantIds.remove(id);
      } else {
        _selectedParticipantIds.add(id);
      }
    });
  }

  void _selectClassicTrio() {
    setState(() {
      _selectedParticipantIds = ThreeAmigosCatalog.initialSelection
          .map((p) => p.id)
          .toList();
    });
  }

  void _selectAllParticipants() {
    setState(() {
      _selectedParticipantIds = _availableParticipants
          .map((p) => p.id)
          .toList();
    });
  }

  Future<void> _addCustomParticipant() async {
    final created = await showDialog<ThreeAmigosParticipant>(
      context: context,
      builder: (_) => const _CustomParticipantDialog(),
    );
    if (created == null || !mounted) return;
    await widget.controller.addCustomCollabParticipant(created);
    if (!mounted) return;
    setState(() {
      if (_availableParticipants.every((p) => p.id != created.id)) {
        _availableParticipants.add(created);
      }
      if (!_selectedParticipantIds.contains(created.id)) {
        _selectedParticipantIds.add(created.id);
      }
    });
  }

  Future<void> _startDiscussion() async {
    final participants = _orderedSelectedParticipants;
    if (participants.length < 2 || widget.controller.isSending) return;
    setState(() {
      _configuringNewSession = false;
    });
    final future = widget.controller.runThreeAmigosDiscussion(
      requestId: widget.requestId,
      scope: widget.backlogScope,
      participants: participants,
      roundsCount: _roundsCount,
      goalNotes: _goalCtrl.text.trim(),
      allowInteractiveQuestions: _allowInteractiveQuestions,
    );
    // Synchronise immédiatement sur la nouvelle session dès qu'elle est créée.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final activeId = widget.controller.threeAmigosActiveSessionId;
      if (activeId != null && activeId != _activeSessionId) {
        setState(() => _activeSessionId = activeId);
      }
    });
    final session = await future;
    if (!mounted) return;
    if (session != null) {
      setState(() => _activeSessionId = session.id);
    }
  }

  Future<void> _continueDiscussion(
    ThreeAmigosSession session, {
    String? noteOverride,
  }) async {
    final note = (noteOverride ?? _humanNoteCtrl.text).trim();
    if (note.isEmpty || widget.controller.isSending) return;
    if (noteOverride == null) {
      _humanNoteCtrl.clear();
    }
    await widget.controller.continueThreeAmigosDiscussion(
      requestId: widget.requestId,
      sessionId: session.id,
      scope: widget.backlogScope,
      humanNote: note,
    );
  }

  Future<void> _submitAskUser(
    ThreeAmigosSession session,
    ThreeAmigosTurn turn,
    Map<String, Object?> answers, {
    bool askMore = false,
  }) async {
    if (widget.controller.isSending) return;
    await widget.controller.submitThreeAmigosAskUserAnswers(
      requestId: widget.requestId,
      sessionId: session.id,
      turnId: turn.id,
      scope: widget.backlogScope,
      answers: answers,
      askMore: askMore,
    );
  }

  Future<void> _skipAskUser(
    ThreeAmigosSession session,
    ThreeAmigosTurn turn,
  ) async {
    if (widget.controller.isSending) return;
    await widget.controller.skipThreeAmigosAskUser(
      requestId: widget.requestId,
      sessionId: session.id,
      turnId: turn.id,
      scope: widget.backlogScope,
    );
  }

  Future<void> _requestInteractiveQuestions(
    ThreeAmigosSession session,
  ) async {
    if (widget.controller.isSending) return;
    await widget.controller.requestThreeAmigosInteractiveQuestions(
      requestId: widget.requestId,
      sessionId: session.id,
      scope: widget.backlogScope,
    );
  }

  List<_QuickFollowUpAction> _quickFollowUpActions(
    ThreeAmigosSession session,
  ) {
    final hasOpenQuestions =
        (session.proposal?.openQuestions.isNotEmpty ?? false) ||
        session.turns.any((t) => t.openQuestions.isNotEmpty);
    return <_QuickFollowUpAction>[
      if (session.proposal == null)
        const _QuickFollowUpAction(
          id: 'finalize_synthesis',
          label: 'Finaliser & synthétiser le brief',
          icon: Icons.auto_awesome_rounded,
          prompt:
              'Complétez les points manquants suite à l’interruption précédente et produisez une synthèse consolidée du brief prête à être appliquée.',
        ),
      if (hasOpenQuestions)
        const _QuickFollowUpAction(
          id: 'resolve_open_questions',
          label: 'Trancher les questions ouvertes',
          icon: Icons.help_outline_rounded,
          prompt:
              'Pour chaque question ouverte restée en suspens, proposez une recommandation argumentée par défaut et les compromis associés afin de pouvoir trancher rapidement.',
        ),
      const _QuickFollowUpAction(
        id: 'qa_edge_cases',
        label: 'Cas limites & scénarios QA',
        icon: Icons.fact_check_outlined,
        prompt:
            'Approfondissez les cas limites, cas d’erreur métier/technique, données de test et complétez les critères d’acceptation au format Given/When/Then.',
      ),
      const _QuickFollowUpAction(
        id: 'mvp_subtasks',
        label: 'Affiner MVP & sous-tâches',
        icon: Icons.checklist_rounded,
        prompt:
            'Distinguez clairement le périmètre MVP indispensable de ce qui peut être reporté, et affinez la checklist de sous-tâches concrètes par rôle.',
      ),
      const _QuickFollowUpAction(
        id: 'security_risks',
        label: 'Risques, sécurité & repli',
        icon: Icons.shield_outlined,
        prompt:
            'Challengez les risques de régression, sécurité, habilitations, données sensibles (PII/RGPD), observabilité et plan de rollback.',
      ),
      const _QuickFollowUpAction(
        id: 'architecture_contracts',
        label: 'Contrats API & ADR',
        icon: Icons.account_tree_outlined,
        prompt:
            'Précisez les contrats API/événements impactés, le découpage entre domaines/services du SI et indiquez si un ADR d’architecture doit être créé.',
      ),
      const _QuickFollowUpAction(
        id: 'evaluate_split',
        label: 'Évaluer un découpage multi-tickets',
        icon: Icons.call_split_rounded,
        prompt:
            'Évaluez si ce ticket est trop complexe ou impacte trop de domaines/services pour rester un seul ticket. Si oui, proposez un découpage concret en plusieurs tickets autonomes dans splitProposal (avec domaine/service ciblé, critères d’acceptation et dépendances entre tickets).',
      ),
    ];
  }

  Future<void> _applyProposal(ThreeAmigosSession session) async {
    if (_selectedProposalSections.isEmpty) return;
    final updated = await widget.controller.applyThreeAmigosProposal(
      requestId: widget.requestId,
      sessionId: session.id,
      scope: widget.backlogScope,
      selectedSections: _selectedProposalSections,
    );
    if (!mounted) return;
    if (updated != null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Brief de ${updated.code} enrichi (${_selectedProposalSections.length} section(s) appliquée(s)).',
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  Future<void> _applySplitProposal(ThreeAmigosSession session) async {
    if (_selectedSplitTicketIds.isEmpty) return;
    final result = await widget.controller.applyThreeAmigosSplitProposal(
      requestId: widget.requestId,
      sessionId: session.id,
      scope: widget.backlogScope,
      selectedTempIds: _selectedSplitTicketIds,
      parentAction: _selectedSplitParentAction,
    );
    if (!mounted || result == null) return;
    final codes = result.created.map((r) => r.code).join(', ');
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${result.created.length} ticket(s) créé(s) depuis ${result.parent.code} : $codes.',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _deleteSession(ThreeAmigosSession session) async {
    await widget.controller.deleteThreeAmigosSession(
      requestId: widget.requestId,
      sessionId: session.id,
      scope: widget.backlogScope,
    );
    if (!mounted) return;
    final req = _currentRequest();
    setState(() {
      if (req != null && req.threeAmigosSessions.isNotEmpty) {
        _activeSessionId = req.threeAmigosSessions.last.id;
        _configuringNewSession = false;
      } else {
        _activeSessionId = null;
        _configuringNewSession = true;
      }
    });
  }

  void _scrollTurnsToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_turnsScroll.hasClients) return;
      _turnsScroll.animateTo(
        _turnsScroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _syncProposalSectionsIfNeeded(ThreeAmigosSession? session) {
    final proposal = session?.proposal;
    final syncKey = session == null || proposal == null
        ? null
        : '${session.id}:${session.updatedAt.millisecondsSinceEpoch}';
    if (syncKey == _sectionsSyncedForKey) return;
    _sectionsSyncedForKey = syncKey;
    _selectedProposalSections = proposal == null
        ? <String>{}
        : Set<String>.from(proposal.availableSections);
    final split = proposal?.splitProposal;
    _selectedSplitTicketIds = (split != null && split.isActionable)
        ? <String>{for (final t in split.tickets) t.tempId}
        : <String>{};
    _selectedSplitParentAction =
        split?.suggestedParentAction ??
        ThreeAmigosSplitParentAction.keepAsUmbrella;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final req = _currentRequest();
        if (req == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                const Text('Ticket introuvable dans le backlog.'),
                FilledButton.icon(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Retour au backlog'),
                ),
              ],
            ),
          );
        }

        final isRunningForThisTicket =
            widget.controller.isRunningThreeAmigos &&
            widget.controller.threeAmigosActiveRequestId == req.id &&
            widget.controller.threeAmigosActiveScope == widget.backlogScope;
        if (isRunningForThisTicket &&
            widget.controller.threeAmigosActiveSessionId != null &&
            _activeSessionId != widget.controller.threeAmigosActiveSessionId) {
          _activeSessionId = widget.controller.threeAmigosActiveSessionId;
          _configuringNewSession = false;
        }

        final sessions = req.threeAmigosSessions;
        ThreeAmigosSession? activeSession;
        if (!_configuringNewSession && sessions.isNotEmpty) {
          activeSession =
              req.threeAmigosSessionById(_activeSessionId) ?? sessions.last;
          _activeSessionId = activeSession.id;
        }

        _syncProposalSectionsIfNeeded(activeSession);
        final turnCount = activeSession?.turns.length ?? 0;
        if (turnCount != _lastObservedTurnCount) {
          _lastObservedTurnCount = turnCount;
          if (turnCount > 0) _scrollTurnsToBottom();
        }

        return Column(
          key: const ValueKey('three-amigos-page'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopBar(
              context,
              request: req,
              sessions: sessions,
              activeSession: activeSession,
              isRunning: isRunningForThisTicket,
            ),
            const Divider(height: 1, thickness: 1),
            Expanded(
              child: (_configuringNewSession || activeSession == null)
                  ? _buildSetupBody(
                      context,
                      request: req,
                      hasPreviousSessions: sessions.isNotEmpty,
                    )
                  : _buildSessionBody(
                      context,
                      request: req,
                      session: activeSession,
                      isRunning: isRunningForThisTicket,
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openCodebaseFoldersDialog(RunRequest request) async {
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Row(
          spacing: 8,
          children: [
            Icon(
              Icons.code_rounded,
              color: Theme.of(dialogCtx).colorScheme.primary,
            ),
            const Expanded(
              child: Text('Dossiers de code source (lecture seule)'),
            ),
          ],
        ),
        content: SizedBox(
          width: 580,
          child: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) => CodebaseFoldersPicker(
                request: request,
                domainCatalog: widget.controller.domainCatalog,
                localLinks: widget.controller.localCodebaseLinks,
                pickDirectory: widget.pickDirectory,
                enabled: !widget.controller.isSending,
                footerHint:
                    'Les nouveaux dossiers attachés seront pris en compte dès le prochain tour (« Poursuivre la discussion ») par les profils techniques.',
                onUpdateRequestDirectories: (paths) => widget.controller
                    .setRequestCodeDirectories(request.id, paths),
                onUpdateServiceDirectory: (serviceId, path) => widget.controller
                    .setServiceCodeDirectory(serviceId, path),
              ),
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context, {
    required RunRequest request,
    required List<ThreeAmigosSession> sessions,
    required ThreeAmigosSession? activeSession,
    required bool isRunning,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeRoots = widget.controller.resolveCodebaseRootsForRequest(
      request,
    );
    final validRootCount = activeRoots.where((r) => r.existsOnDisk).length;
    return Container(
      color: colors.surfaceContainerLowest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('three-amigos-back-button'),
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 16),
                label: const Text('Retour au ticket'),
              ),
              Icon(Icons.groups_rounded, color: colors.primary, size: 22),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Three Amigos · ${request.code}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      request.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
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
              if (activeSession != null && !_configuringNewSession)
                AiConversationCostBadge(
                  key: const ValueKey('three-amigos-session-cost'),
                  usages: activeSession.turns.map((t) => t.usage),
                ),
              SpecChatContextButton(
                keyPrefix: 'three-amigos',
                onPressed: () {
                  final inspection = widget.controller
                      .inspectThreeAmigosAiContext(
                        requestId: request.id,
                        scope: widget.backlogScope,
                        session: activeSession,
                      );
                  if (inspection != null) {
                    showSpecAiContextDialog(context, inspection: inspection);
                  }
                },
              ),
              if (!_configuringNewSession)
                OutlinedButton.icon(
                  key: const ValueKey('three-amigos-codebase-button'),
                  onPressed: isRunning
                      ? null
                      : () => _openCodebaseFoldersDialog(request),
                  icon: Icon(
                    Icons.code_rounded,
                    size: 16,
                    color: validRootCount > 0
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                  label: Text(
                    validRootCount > 0
                        ? 'Code source ($validRootCount)'
                        : 'Code source',
                  ),
                ),
              if (sessions.isNotEmpty)
                DropdownButton<String>(
                  key: const ValueKey('three-amigos-session-selector'),
                  value: _configuringNewSession ? null : activeSession?.id,
                  hint: const Text('Sessions précédentes'),
                  underline: const SizedBox.shrink(),
                  items: [
                    for (var i = 0; i < sessions.length; i++)
                      DropdownMenuItem<String>(
                        value: sessions[i].id,
                        child: Text(
                          'Session #${i + 1} · ${sessions[i].participants.length} interv.'
                          '${sessions[i].isApplied ? ' · Appliquée' : ''}'
                          '${sessions[i].isSplitApplied ? ' · Découpé' : ''}',
                        ),
                      ),
                  ],
                  onChanged: isRunning
                      ? null
                      : (id) {
                          if (id == null) return;
                          setState(() {
                            _activeSessionId = id;
                            _configuringNewSession = false;
                          });
                        },
                ),
              if (!_configuringNewSession)
                FilledButton.tonalIcon(
                  key: const ValueKey('three-amigos-new-session-button'),
                  onPressed: isRunning
                      ? null
                      : () => setState(() => _configuringNewSession = true),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Nouvelle session'),
                ),
              if (activeSession != null && !_configuringNewSession && !isRunning)
                IconButton(
                  key: const ValueKey('three-amigos-delete-session-button'),
                  tooltip: 'Supprimer cette session',
                  icon: Icon(Icons.delete_outline, color: colors.error),
                  onPressed: () => _deleteSession(activeSession),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSetupBody(
    BuildContext context, {
    required RunRequest request,
    required bool hasPreviousSessions,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = _orderedSelectedParticipants;
    final busy = widget.controller.isSending;

    return SingleChildScrollView(
      key: const ValueKey('three-amigos-setup-view'),
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 18,
            children: [
              // Rappel du brief initial du ticket
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Row(
                        spacing: 8,
                        children: [
                          Icon(
                            runRequestTypeIcon(request.type),
                            size: 18,
                            color: runRequestTypeColor(request.type, colors),
                          ),
                          Expanded(
                            child: Text(
                              'Brief initial : ${request.displayLabel}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        request.description.trim().isNotEmpty
                            ? request.description.trim()
                            : 'Aucune description détaillée pour l’instant — la discussion Three Amigos va aider à structurer le brief complet.',
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (ThreeAmigosAiAgent.detectSplitSignals(
                        request,
                      ).isNotEmpty)
                        Container(
                          key: const ValueKey('three-amigos-split-signal-hint'),
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: colors.tertiaryContainer.withValues(
                              alpha: 0.45,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: colors.tertiary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            spacing: 8,
                            children: [
                              Icon(
                                Icons.call_split_rounded,
                                size: 16,
                                color: colors.tertiary,
                              ),
                              Expanded(
                                child: Text(
                                  'Signal de découpage détecté (${ThreeAmigosAiAgent.detectSplitSignals(request).join(', ')}) : les Three Amigos évalueront automatiquement s’il faut scinder ce ticket en plusieurs tickets.',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onTertiaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // En-tête sélection des intervenants
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        '1. Choisissez les intervenants (${selected.length} sélectionné(s))',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Vous pouvez choisir 2, 3 ou davantage d’intervenants. Ils interviendront dans l’ordre de sélection puis un Facilitateur consolidera la proposition de brief.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton(
                        key: const ValueKey('three-amigos-preset-trio'),
                        onPressed: busy ? null : _selectClassicTrio,
                        child: const Text('Trio classique (3)'),
                      ),
                      OutlinedButton(
                        key: const ValueKey('three-amigos-preset-all'),
                        onPressed: busy ? null : _selectAllParticipants,
                        child: Text(
                          'Tout sélectionner (${_availableParticipants.length})',
                        ),
                      ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('three-amigos-add-custom-button'),
                        onPressed: busy ? null : _addCustomParticipant,
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                        label: const Text('Intervenant personnalisé'),
                      ),
                    ],
                  ),
                ],
              ),

              // Grille de sélection des intervenants
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final participant in _availableParticipants)
                    _ParticipantSelectionCard(
                      participant: participant,
                      orderIndex: _selectedParticipantIds.indexOf(
                        participant.id,
                      ),
                      onToggle: busy
                          ? null
                          : () => _toggleParticipant(participant.id),
                    ),
                ],
              ),

              // Options de session (nombre de tours + objectif libre)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Wrap(
                        spacing: 16,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '2. Paramètres de la table ronde',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SegmentedButton<int>(
                            key: const ValueKey('three-amigos-rounds-selector'),
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment<int>(
                                value: 1,
                                label: Text('1 tour + Synthèse'),
                              ),
                              ButtonSegment<int>(
                                value: 2,
                                label: Text('2 tours (débat croisé) + Synthèse'),
                              ),
                            ],
                            selected: <int>{_roundsCount},
                            onSelectionChanged: busy
                                ? null
                                : (sel) =>
                                      setState(() => _roundsCount = sel.first),
                          ),
                        ],
                      ),
                      TextField(
                        key: const ValueKey('three-amigos-goal-input'),
                        controller: _goalCtrl,
                        enabled: !busy,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText:
                              'Focus / questions à éclaircir pendant la discussion (optionnel)',
                          hintText:
                              'Ex. Clarifier les cas d’erreur, les impacts contrats API et le découpage MVP…',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      SwitchListTile(
                        key: const ValueKey(
                          'three-amigos-interactive-questions-toggle',
                        ),
                        value: _allowInteractiveQuestions,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Questions interactives (intervenants & Facilitateur)',
                        ),
                        subtitle: const Text(
                          'Autorise les agents à poser un questionnaire interactif (rejet, explication, valeurs par défaut) sur un point bloquant.',
                        ),
                        onChanged: busy
                            ? null
                            : (v) =>
                                  setState(() => _allowInteractiveQuestions = v),
                      ),
                    ],
                  ),
                ),
              ),

              // 3. Dossiers de code source locaux (lecture seule IA)
              Card(
                key: const ValueKey('three-amigos-codebase-setup-card'),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      Row(
                        spacing: 8,
                        children: [
                          Icon(
                            Icons.code_rounded,
                            size: 18,
                            color: colors.primary,
                          ),
                          Expanded(
                            child: Text(
                              '3. Dossiers de code source locaux (optionnel, lecture seule)',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      CodebaseFoldersPicker(
                        request: request,
                        domainCatalog: widget.controller.domainCatalog,
                        localLinks: widget.controller.localCodebaseLinks,
                        pickDirectory: widget.pickDirectory,
                        enabled: !busy,
                        footerHint: () {
                          final techNames = selected
                              .where(
                                ThreeAmigosAiAgent
                                    .participantHasCodebaseAccess,
                              )
                              .map((p) => p.name)
                              .toList();
                          if (techNames.isEmpty) {
                            return 'Aucun intervenant technique sélectionné : ajoute Dev, QA, Architecte, Sécurité, SRE ou Data/IA pour exploiter le code source.';
                          }
                          return 'Intervenants dotés de l’accès code (fichiers + Git si présent) : ${techNames.join(', ')}.';
                        }(),
                        onUpdateRequestDirectories: (paths) => widget.controller
                            .setRequestCodeDirectories(request.id, paths),
                        onUpdateServiceDirectory: (serviceId, path) => widget
                            .controller
                            .setServiceCodeDirectory(serviceId, path),
                      ),
                    ],
                  ),
                ),
              ),

              // Barre de lancement
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: 10,
                children: [
                  if (hasPreviousSessions)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() => _configuringNewSession = false),
                      child: const Text('Voir la dernière session'),
                    ),
                  if (selected.length < 2)
                    Text(
                      'Sélectionnez au moins 2 intervenants.',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.error,
                      ),
                    ),
                  FilledButton.icon(
                    key: const ValueKey('three-amigos-start-button'),
                    onPressed: (selected.length < 2 || busy)
                        ? null
                        : _startDiscussion,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: Text(
                      'Lancer la discussion (${selected.length} intervenants)',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSessionBody(
    BuildContext context, {
    required RunRequest request,
    required ThreeAmigosSession session,
    required bool isRunning,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = (constraints.maxWidth - SpecSplitHandle.width).clamp(
          0.0,
          double.infinity,
        );
        final roomy = available > _minLeftWidth + _minRightWidth;
        final minFrac = roomy ? (_minLeftWidth / available) : 0.30;
        final maxFrac = roomy
            ? ((available - _minRightWidth) / available)
            : 0.72;
        final leftWidth = available * _leftFraction.clamp(minFrac, maxFrac);

        return Row(
          key: _splitRowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: leftWidth,
              child: _buildDiscussionPane(
                context,
                session: session,
                isRunning: isRunning,
              ),
            ),
            SpecSplitHandle(
              key: const ValueKey('three-amigos-split-handle'),
              onDoubleTap: () =>
                  setState(() => _leftFraction = _defaultLeftFraction),
              onHorizontalDragDown: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                _splitDragOffset = (localX - leftWidth).clamp(
                  0.0,
                  SpecSplitHandle.width,
                );
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || available <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                setState(() {
                  _leftFraction = ((localX - _splitDragOffset) / available)
                      .clamp(minFrac, maxFrac);
                });
              },
            ),
            Expanded(
              child: _buildProposalPane(
                context,
                request: request,
                session: session,
                isRunning: isRunning,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDiscussionPane(
    BuildContext context, {
    required ThreeAmigosSession session,
    required bool isRunning,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ctrl = widget.controller;

    return Column(
      key: const ValueKey('three-amigos-discussion-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Bandeau participants + progression live
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Intervenants :',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final p in session.participants)
                    Chip(
                      avatar: Icon(
                        _participantIcon(p.iconId),
                        size: 14,
                        color: _participantColor(p.iconId, colors),
                      ),
                      label: Text(p.name),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (isRunning) ...[
                Row(
                  spacing: 10,
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    Expanded(
                      child: Text(
                        ctrl.streamingStatus.isNotEmpty
                            ? ctrl.streamingStatus
                            : '${ctrl.threeAmigosActiveParticipantName} (${ctrl.threeAmigosCurrentStep}/${ctrl.threeAmigosTotalSteps})…',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('three-amigos-stop-button'),
                      onPressed: ctrl.stopAiGeneration,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.stop_rounded, size: 15),
                      label: const Text('Arrêter'),
                    ),
                  ],
                ),
                if (ctrl.threeAmigosTotalSteps > 0)
                  LinearProgressIndicator(
                    value:
                        (ctrl.threeAmigosCurrentStep /
                                ctrl.threeAmigosTotalSteps)
                            .clamp(0.0, 1.0),
                    minHeight: 3,
                  ),
              ],
              if (!isRunning && session.hasPendingAskUser)
                Container(
                  key: const ValueKey('three-amigos-ask-user-banner'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    spacing: 8,
                    children: [
                      Icon(
                        Icons.quiz_outlined,
                        size: 16,
                        color: colors.primary,
                      ),
                      Expanded(
                        child: Text(
                          session.isPausedMidRound
                              ? 'Table ronde en pause : répondez aux questions de ${session.pendingAskUserTurn!.participantName} ci-dessous pour poursuivre avec les autres intervenants.'
                              : 'En attente de vos réponses aux questions de ${session.pendingAskUserTurn!.participantName} pour finaliser le brief.',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),

        // Fil des tours
        Expanded(
          child: ListView.separated(
            controller: _turnsScroll,
            padding: const EdgeInsets.all(14),
            itemCount: session.turns.length + (isRunning ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              if (index == session.turns.length) {
                return _LiveTurnStreamingCard(
                  participantName: ctrl.threeAmigosActiveParticipantName,
                  participantRole: ctrl.threeAmigosActiveParticipantRole,
                  status: ctrl.streamingStatus,
                  partialMessage: ctrl.streamingMessage,
                  startedAt: ctrl.streamingStartedAt,
                  liveUsage: ctrl.streamingLiveUsage,
                  streamedCharCount: ctrl.streamingCharCount,
                );
              }
              final turn = session.turns[index];
              return _ThreeAmigosTurnCard(
                turn: turn,
                sending: isRunning || ctrl.isSending,
                aiService: ctrl.aiService,
                imageFileResolver: _resolveMarkdownImage,
                onTapLink: _openMarkdownLink,
                onSubmitAskUser: (answers) =>
                    _submitAskUser(session, turn, answers),
                onAskMoreAskUser: (answers) =>
                    _submitAskUser(session, turn, answers, askMore: true),
                onSkipAskUser: () => _skipAskUser(session, turn),
              );
            },
          ),
        ),

        // Zone actions rapides de fin de tour + relance / précision humaine
        const Divider(height: 1, thickness: 1),
        Container(
          color: colors.surfaceContainerLowest,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (!isRunning &&
                  session.turns.isNotEmpty &&
                  !session.hasPendingAskUser)
                Wrap(
                  key: const ValueKey('three-amigos-quick-actions'),
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      key: const ValueKey(
                        'three-amigos-quick-ask_interactive_questions',
                      ),
                      avatar: const Icon(Icons.quiz_outlined, size: 15),
                      label: const Text('Poser des questions interactives'),
                      tooltip:
                          'Demande au Facilitateur un questionnaire interactif pour arbitrer les points encore ouverts.',
                      visualDensity: VisualDensity.compact,
                      onPressed: ctrl.isSending
                          ? null
                          : () => _requestInteractiveQuestions(session),
                    ),
                    for (final action in _quickFollowUpActions(session))
                      ActionChip(
                        key: ValueKey('three-amigos-quick-${action.id}'),
                        avatar: Icon(action.icon, size: 15),
                        label: Text(action.label),
                        tooltip: action.prompt,
                        visualDensity: VisualDensity.compact,
                        onPressed: ctrl.isSending
                            ? null
                            : () => _continueDiscussion(
                                session,
                                noteOverride: action.prompt,
                              ),
                      ),
                  ],
                ),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('three-amigos-human-note-input'),
                      controller: _humanNoteCtrl,
                      enabled: !isRunning && !ctrl.isSending,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText:
                            'Ajouter une précision ou répondre à une question ouverte pour relancer un tour…',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('three-amigos-continue-button'),
                    onPressed: (isRunning || ctrl.isSending)
                        ? null
                        : () => _continueDiscussion(session),
                    icon: const Icon(Icons.send_rounded, size: 16),
                    label: const Text('Relancer un tour'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProposalPane(
    BuildContext context, {
    required RunRequest request,
    required ThreeAmigosSession session,
    required bool isRunning,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final proposal = session.proposal;
    final domainCatalog = widget.controller.domainCatalog;

    if (proposal == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Icon(
                isRunning
                    ? Icons.auto_awesome_rounded
                    : Icons.assignment_outlined,
                size: 40,
                color: colors.primary.withValues(alpha: 0.7),
              ),
              Text(
                isRunning
                    ? 'Discussion en cours…'
                    : 'Aucune synthèse générée pour cette session',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                isRunning
                    ? 'À l’issue du tour de table, le Facilitateur consolidera ici la proposition d’enrichissement du brief prête à être appliquée.'
                    : 'La session a été interrompue avant la synthèse finale. Vous pouvez ajouter une note et relancer un tour.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final available = proposal.availableSections;
    return Column(
      key: const ValueKey('three-amigos-proposal-pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(
                        Icons.auto_fix_high_rounded,
                        size: 18,
                        color: colors.primary,
                      ),
                      Text(
                        'Brief proposé pour ${request.code}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (session.isApplied)
                        Container(
                          key: const ValueKey('three-amigos-applied-badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade700.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Appliqué',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.green.shade700,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Text(
                    'Cochez les sections à appliquer au ticket avant validation.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      _selectedProposalSections = Set<String>.from(available);
                    }),
                    child: const Text('Tout'),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _selectedProposalSections = <String>{};
                    }),
                    child: const Text('Aucun'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('three-amigos-apply-button'),
                    onPressed: (isRunning || _selectedProposalSections.isEmpty)
                        ? null
                        : () => _applyProposal(session),
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: Text(
                      session.isApplied
                          ? 'Ré-appliquer (${_selectedProposalSections.length})'
                          : 'Appliquer au ticket (${_selectedProposalSections.length})',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (proposal.summary.isNotEmpty)
                  Card(
                    elevation: 0,
                    color: colors.primaryContainer.withValues(alpha: 0.25),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: colors.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: MarkdownInlineContent(
                        markdown: proposal.summary,
                        imageFileResolver: _resolveMarkdownImage,
                        onTapLink: _openMarkdownLink,
                      ),
                    ),
                  ),
                if (proposal.hasSplitRecommendation ||
                    session.createdSplitRequestIds.isNotEmpty)
                  _buildSplitProposalCard(
                    context,
                    request: request,
                    session: session,
                    splitProposal: proposal.splitProposal,
                    domainCatalog: domainCatalog,
                    isRunning: isRunning,
                  ),
                for (final sectionKey in ThreeAmigosProposalSection.allOrdered)
                  if (available.contains(sectionKey))
                    _buildProposalSectionCard(
                      context,
                      sectionKey: sectionKey,
                      proposal: proposal,
                      domainCatalog: domainCatalog,
                    ),
                if (proposal.openQuestions.isNotEmpty)
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [
                          Text(
                            'Questions restant à arbitrer (${proposal.openQuestions.length})',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          for (final q in proposal.openQuestions)
                            Text('• $q', style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProposalSectionCard(
    BuildContext context, {
    required String sectionKey,
    required ThreeAmigosBriefProposal proposal,
    required DomainCatalog domainCatalog,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final checked = _selectedProposalSections.contains(sectionKey);

    final (title, body) = switch (sectionKey) {
      ThreeAmigosProposalSection.title => (
        'Titre affiné',
        SelectableText(proposal.title ?? ''),
      ),
      ThreeAmigosProposalSection.description => (
        'Description enrichie du brief',
        MarkdownInlineContent(
          markdown: proposal.description ?? '',
          imageFileResolver: _resolveMarkdownImage,
          onTapLink: _openMarkdownLink,
        ),
      ),
      ThreeAmigosProposalSection.acceptanceCriteria => (
        'Critères d’acceptation & scénarios',
        MarkdownInlineContent(
          markdown: proposal.acceptanceCriteria ?? '',
          imageFileResolver: _resolveMarkdownImage,
          onTapLink: _openMarkdownLink,
        ),
      ),
      ThreeAmigosProposalSection.triageNotes => (
        'Notes de triage, risques & arbitrages',
        MarkdownInlineContent(
          markdown: proposal.triageNotes ?? '',
          imageFileResolver: _resolveMarkdownImage,
          onTapLink: _openMarkdownLink,
        ),
      ),
      ThreeAmigosProposalSection.qualification => (
        'Qualification croisée',
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (proposal.typeName != null)
              Chip(label: Text('Type : ${proposal.typeName}')),
            if (proposal.businessImpact != null)
              Chip(label: Text('Impact Business : ${proposal.businessImpact}')),
            if (proposal.technicalImpact != null)
              Chip(
                label: Text('Impact Technique : ${proposal.technicalImpact}'),
              ),
            if (proposal.complexity != null)
              Chip(label: Text('Complexité : ${proposal.complexity}')),
            if (proposal.risk != null)
              Chip(label: Text('Risque : ${proposal.risk}')),
            if (proposal.slaTargetHours != null)
              Chip(label: Text('SLA : ${proposal.slaTargetHours}h')),
          ],
        ),
      ),
      ThreeAmigosProposalSection.subtasks => (
        'Sous-tâches proposées (${proposal.subtasks.length})',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            for (final s in proposal.subtasks)
              Text(
                '• ${s.title}${s.owner.isNotEmpty ? ' (${s.owner})' : ''}',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
      ThreeAmigosProposalSection.tags => (
        'Étiquettes à ajouter',
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final tag in proposal.tags)
              Chip(label: Text('#$tag'), visualDensity: VisualDensity.compact),
          ],
        ),
      ),
      ThreeAmigosProposalSection.scope => (
        'Périmètre SI proposé',
        Text(
          _formatScopePreview(proposal.scopeJson ?? const {}, domainCatalog),
          style: theme.textTheme.bodySmall,
        ),
      ),
      ThreeAmigosProposalSection.typeDetails => (
        'Détails contextuels typés',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            for (final e
                in (proposal.typeDetailsJson ?? const <String, Object?>{})
                    .entries)
              if (e.value != null && e.value.toString().trim().isNotEmpty)
                Text(
                  '• ${e.key} : ${e.value}',
                  style: theme.textTheme.bodySmall,
                ),
          ],
        ),
      ),
      _ => (sectionKey, const SizedBox.shrink()),
    };

    return Card(
      key: ValueKey('three-amigos-proposal-section-$sectionKey'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: checked ? colors.primary : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            CheckboxListTile(
              key: ValueKey('three-amigos-proposal-checkbox-$sectionKey'),
              value: checked,
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              onChanged: (v) {
                setState(() {
                  if (v == true) {
                    _selectedProposalSections.add(sectionKey);
                  } else {
                    _selectedProposalSections.remove(sectionKey);
                  }
                });
              },
            ),
            Padding(padding: const EdgeInsets.only(left: 12), child: body),
          ],
        ),
      ),
    );
  }

  Widget _buildSplitProposalCard(
    BuildContext context, {
    required RunRequest request,
    required ThreeAmigosSession session,
    required ThreeAmigosSplitProposal? splitProposal,
    required DomainCatalog domainCatalog,
    required bool isRunning,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final catalog = widget.controller.requestsCatalogFor(widget.backlogScope);
    final createdRequests = <RunRequest>[
      for (final id in session.createdSplitRequestIds)
        if (catalog.requestById(id) != null) catalog.requestById(id)!,
    ];
    final hasActionable = splitProposal != null && splitProposal.isActionable;
    final tickets = hasActionable
        ? splitProposal.tickets
        : const <ThreeAmigosSplitTicketDraft>[];
    final titleByTempId = <String, String>{
      for (var i = 0; i < tickets.length; i++)
        tickets[i].tempId: '#${i + 1} ${tickets[i].title}',
    };

    return Card(
      key: const ValueKey('three-amigos-split-proposal-card'),
      elevation: 0,
      color: colors.tertiaryContainer.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colors.tertiary.withValues(alpha: 0.55),
          width: 1.25,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.call_split_rounded,
                      size: 18,
                      color: colors.tertiary,
                    ),
                    Text(
                      hasActionable
                          ? 'Découpage recommandé (${tickets.length} tickets)'
                          : 'Tickets issus du découpage (${createdRequests.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.tertiary,
                      ),
                    ),
                    if (session.isSplitApplied)
                      Container(
                        key: const ValueKey('three-amigos-split-applied-badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade700.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Découpé',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.green.shade700,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                if (hasActionable)
                  Wrap(
                    spacing: 4,
                    children: [
                      TextButton(
                        onPressed: () => setState(() {
                          _selectedSplitTicketIds = <String>{
                            for (final t in tickets) t.tempId,
                          };
                        }),
                        child: const Text('Tout'),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _selectedSplitTicketIds = <String>{};
                        }),
                        child: const Text('Aucun'),
                      ),
                    ],
                  ),
              ],
            ),
            if (hasActionable && splitProposal.triggers.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final trigger in splitProposal.triggers)
                    Chip(
                      label: Text(_formatSplitTriggerLabel(trigger)),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            if (hasActionable && splitProposal.rationale.isNotEmpty)
              MarkdownInlineContent(markdown: splitProposal.rationale),
            if (hasActionable) ...[
              for (var i = 0; i < tickets.length; i++)
                _buildSplitTicketDraftTile(
                  context,
                  index: i,
                  draft: tickets[i],
                  titleByTempId: titleByTempId,
                  domainCatalog: domainCatalog,
                ),
              const Divider(height: 1, thickness: 1),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    'Action sur le ticket d’origine (${request.code}) :',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SegmentedButton<ThreeAmigosSplitParentAction>(
                    key: const ValueKey('three-amigos-split-parent-action'),
                    showSelectedIcon: false,
                    segments: [
                      for (final action in ThreeAmigosSplitParentAction.values)
                        ButtonSegment<ThreeAmigosSplitParentAction>(
                          value: action,
                          label: Text(action.label),
                        ),
                    ],
                    selected: <ThreeAmigosSplitParentAction>{
                      _selectedSplitParentAction,
                    },
                    onSelectionChanged: isRunning
                        ? null
                        : (sel) => setState(
                            () => _selectedSplitParentAction = sel.first,
                          ),
                  ),
                  Text(
                    _selectedSplitParentAction.description,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('three-amigos-apply-split-button'),
                    onPressed:
                        (isRunning || _selectedSplitTicketIds.isEmpty)
                        ? null
                        : () => _applySplitProposal(session),
                    icon: const Icon(Icons.call_split_rounded, size: 16),
                    label: Text(
                      session.isSplitApplied
                          ? 'Recréer ${_selectedSplitTicketIds.length} ticket(s)'
                          : 'Créer les ${_selectedSplitTicketIds.length} tickets découpés',
                    ),
                  ),
                ],
              ),
            ],
            if (createdRequests.isNotEmpty)
              Container(
                key: const ValueKey('three-amigos-created-split-list'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(
                      'Tickets créés depuis cette session (${createdRequests.length}) :',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final created in createdRequests)
                          ActionChip(
                            key: ValueKey(
                              'three-amigos-created-split-${created.id}',
                            ),
                            avatar: Icon(
                              runRequestTypeIcon(created.type),
                              size: 14,
                              color: runRequestTypeColor(created.type, colors),
                            ),
                            label: Text('${created.code} · ${created.title}'),
                            visualDensity: VisualDensity.compact,
                            onPressed: widget.onOpenRequest == null
                                ? null
                                : () => widget.onOpenRequest!(created.id),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSplitTicketDraftTile(
    BuildContext context, {
    required int index,
    required ThreeAmigosSplitTicketDraft draft,
    required Map<String, String> titleByTempId,
    required DomainCatalog domainCatalog,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final checked = _selectedSplitTicketIds.contains(draft.tempId);
    final scopeSummary =
        (draft.scopeJson != null && draft.scopeJson!.isNotEmpty)
        ? _formatScopePreview(draft.scopeJson!, domainCatalog)
        : '';

    return Card(
      key: ValueKey('three-amigos-split-ticket-${draft.tempId}'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: checked ? colors.tertiary : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 10),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          CheckboxListTile(
            key: ValueKey('three-amigos-split-checkbox-${draft.tempId}'),
            value: checked,
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              '#${index + 1} · ${draft.title}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: draft.rationale.isNotEmpty
                ? Text(
                    draft.rationale,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                : null,
            onChanged: (v) {
              setState(() {
                if (v == true) {
                  _selectedSplitTicketIds.add(draft.tempId);
                } else {
                  _selectedSplitTicketIds.remove(draft.tempId);
                }
              });
            },
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (draft.typeName != null)
                      Chip(
                        label: Text(
                          RunRequestType.fromJson(draft.typeName).label,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (draft.complexity != null)
                      Chip(
                        label: Text('Complexité : ${draft.complexity}'),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (draft.businessImpact != null ||
                        draft.technicalImpact != null)
                      Chip(
                        label: Text(
                          'Impact B:${draft.businessImpact ?? '-'} / T:${draft.technicalImpact ?? '-'}',
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (draft.ownerRole.isNotEmpty)
                      Chip(
                        label: Text(draft.ownerRole),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (draft.subtasks.isNotEmpty)
                      Chip(
                        label: Text('${draft.subtasks.length} sous-tâche(s)'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                if (scopeSummary.isNotEmpty)
                  Text(
                    scopeSummary,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (draft.dependsOn.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.link_rounded,
                        size: 14,
                        color: colors.onSurfaceVariant,
                      ),
                      Text(
                        'Dépend de : ${draft.dependsOn.map((id) => titleByTempId[id] ?? id).join(', ')}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                if (draft.description.isNotEmpty)
                  Text(
                    draft.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  String _formatSplitTriggerLabel(String raw) {
    final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
    return switch (norm) {
      'multi_domains' || 'multidomains' => 'Multi-domaines',
      'high_complexity' || 'highcomplexity' => 'Complexité élevée',
      'independent_deliverables' ||
      'independentdeliverables' => 'Livrables indépendants',
      'multi_services' || 'multiservices' => 'Multi-services',
      'prerequisite_architecture' ||
      'architecture_prerequisite' => 'Prérequis architecture',
      _ => raw.trim(),
    };
  }

  String _formatScopePreview(
    Map<String, Object?> scope,
    DomainCatalog catalog,
  ) {
    String resolveDomain(Object? token) {
      final raw = token?.toString().trim() ?? '';
      final low = raw.toLowerCase();
      for (final d in catalog.domains) {
        if (d.id.toLowerCase() == low ||
            d.domainCode.toLowerCase() == low ||
            d.name.toLowerCase() == low) {
          return d.name;
        }
      }
      return raw;
    }

    String resolveService(Object? token) {
      final raw = token?.toString().trim() ?? '';
      final low = raw.toLowerCase();
      for (final s in catalog.microservices) {
        if (s.id.toLowerCase() == low ||
            s.serviceCode.toLowerCase() == low ||
            s.name.toLowerCase() == low) {
          return s.name;
        }
      }
      return raw;
    }

    final parts = <String>[];
    if (scope['level'] != null) parts.add('Niveau : ${scope['level']}');
    if (scope['domainIds'] is List && (scope['domainIds'] as List).isNotEmpty) {
      parts.add(
        'Domaines : ${(scope['domainIds'] as List).map(resolveDomain).join(', ')}',
      );
    }
    if (scope['serviceIds'] is List &&
        (scope['serviceIds'] as List).isNotEmpty) {
      parts.add(
        'Services : ${(scope['serviceIds'] as List).map(resolveService).join(', ')}',
      );
    }
    if (scope['itLayers'] is List && (scope['itLayers'] as List).isNotEmpty) {
      parts.add('Couches IT : ${(scope['itLayers'] as List).join(', ')}');
    }
    if (scope['scopeNotes'] is String &&
        (scope['scopeNotes'] as String).trim().isNotEmpty) {
      parts.add('Notes : ${(scope['scopeNotes'] as String).trim()}');
    }
    return parts.isEmpty ? 'Périmètre SI mis à jour' : parts.join('\n');
  }
}

class _QuickFollowUpAction {
  const _QuickFollowUpAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.prompt,
  });

  final String id;
  final String label;
  final IconData icon;
  final String prompt;
}

class _ParticipantSelectionCard extends StatelessWidget {
  const _ParticipantSelectionCard({
    required this.participant,
    required this.orderIndex,
    required this.onToggle,
  });

  final ThreeAmigosParticipant participant;
  final int orderIndex;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = orderIndex >= 0;
    final accent = _participantColor(participant.iconId, colors);

    return SizedBox(
      width: 336,
      child: InkWell(
        key: ValueKey('three-amigos-participant-${participant.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: onToggle,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.10)
                : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? accent : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Row(
                spacing: 8,
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: accent.withValues(alpha: 0.16),
                    child: Icon(
                      _participantIcon(participant.iconId),
                      size: 16,
                      color: accent,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          participant.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          participant.role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '#${orderIndex + 1}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  else
                    Icon(
                      Icons.add_circle_outline_rounded,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                ],
              ),
              Text(
                participant.focusPrompt,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThreeAmigosTurnCard extends StatelessWidget {
  const _ThreeAmigosTurnCard({
    required this.turn,
    this.sending = false,
    this.aiService,
    this.imageFileResolver,
    this.onTapLink,
    this.onSubmitAskUser,
    this.onAskMoreAskUser,
    this.onSkipAskUser,
  });

  final ThreeAmigosTurn turn;
  final bool sending;
  final SpecAiService? aiService;
  final MarkdownImageFileResolver? imageFileResolver;
  final ValueChanged<String>? onTapLink;
  final ValueChanged<Map<String, Object?>>? onSubmitAskUser;
  final ValueChanged<Map<String, Object?>>? onAskMoreAskUser;
  final VoidCallback? onSkipAskUser;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = turn.isHumanNote
        ? colors.secondary
        : (turn.isSynthesis
              ? colors.primary
              : _participantColor(turn.iconId, colors));

    final card = Card(
      key: ValueKey('three-amigos-turn-${turn.id}'),
      elevation: 0,
      color: turn.isSynthesis
          ? colors.primaryContainer.withValues(alpha: 0.22)
          : (turn.isHumanNote
                ? colors.secondaryContainer.withValues(alpha: 0.25)
                : colors.surfaceContainerLow),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: turn.isSynthesis || turn.isHumanNote
              ? accent.withValues(alpha: 0.5)
              : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: accent.withValues(alpha: 0.16),
                  child: Icon(
                    _participantIcon(turn.iconId),
                    size: 15,
                    color: accent,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        turn.participantName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Tour ${turn.roundNumber} · ${turn.participantRole}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (turn.askUser != null && !turn.hasPendingAskUser)
                  Chip(
                    key: ValueKey('three-amigos-ask-user-done-${turn.id}'),
                    avatar: Icon(
                      turn.askUserDismissed
                          ? Icons.fast_forward_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 14,
                    ),
                    label: Text(
                      turn.askUserDismissed
                          ? 'Valeurs par défaut'
                          : 'Répondu',
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            MarkdownInlineContent(
              markdown: turn.message,
              imageFileResolver: imageFileResolver,
              onTapLink: onTapLink,
            ),
            if (turn.keyPoints.isNotEmpty)
              _TurnBulletsBlock(
                title: 'Points clés',
                items: turn.keyPoints,
                icon: Icons.check_circle_outline_rounded,
                color: colors.primary,
              ),
            if (turn.risksIdentified.isNotEmpty)
              _TurnBulletsBlock(
                title: 'Risques & vigilance',
                items: turn.risksIdentified,
                icon: Icons.warning_amber_rounded,
                color: Colors.amber.shade800,
              ),
            if (turn.openQuestions.isNotEmpty)
              _TurnBulletsBlock(
                title: 'Questions ouvertes',
                items: turn.openQuestions,
                icon: Icons.help_outline_rounded,
                color: colors.tertiary,
              ),
          ],
        ),
      ),
    );

    final showUsage = !turn.isHumanNote && turn.usage != null;
    if (!turn.hasPendingAskUser && !showUsage) return card;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        card,
        if (showUsage)
          Align(
            alignment: Alignment.centerLeft,
            child: AiMessageUsageBadge(
              key: ValueKey('three-amigos-usage-${turn.id}'),
              usage: turn.usage,
            ),
          ),
        if (turn.hasPendingAskUser)
          VibeAskUserCard(
            key: ValueKey('three-amigos-ask-user-${turn.id}'),
            request: turn.askUser!,
            sending: sending,
            allowRejectQuestion: true,
            onExplainQuestion: (question) => showSpecAskUserExplainDialog(
              context,
              question: question,
              assistantMessage: turn.message,
              aiService: aiService,
            ),
            onSubmit: (answers) => onSubmitAskUser?.call(answers),
            onAskMore: (answers) => onAskMoreAskUser?.call(answers),
            onSkip: () => onSkipAskUser?.call(),
          ),
      ],
    );
  }
}

class _TurnBulletsBlock extends StatelessWidget {
  const _TurnBulletsBlock({
    required this.title,
    required this.items,
    required this.icon,
    required this.color,
  });

  final String title;
  final List<String> items;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 6,
            children: [
              Icon(icon, size: 14, color: color),
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          for (final item in items)
            Text('• $item', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _LiveTurnStreamingCard extends StatelessWidget {
  const _LiveTurnStreamingCard({
    required this.participantName,
    required this.participantRole,
    required this.status,
    required this.partialMessage,
    this.startedAt,
    this.liveUsage,
    this.streamedCharCount = 0,
  });

  final String participantName;
  final String participantRole;
  final String status;
  final String? partialMessage;
  final DateTime? startedAt;
  final AiUsageMetrics? liveUsage;
  final int streamedCharCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Card(
          key: const ValueKey('three-amigos-streaming-card'),
          elevation: 0,
          color: colors.primaryContainer.withValues(alpha: 0.16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.primary.withValues(alpha: 0.4)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (participantName.isNotEmpty)
                  Text(
                    '$participantName · $participantRole',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                if (partialMessage != null && partialMessage!.trim().isNotEmpty)
                  Text(partialMessage!, style: theme.textTheme.bodyMedium),
                Row(
                  spacing: 8,
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    Expanded(
                      child: Text(
                        status.isNotEmpty ? status : 'Réflexion en cours…',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        AiLiveUsageBadge(
          key: const ValueKey('three-amigos-live-usage'),
          startedAt: startedAt,
          usage: liveUsage,
          streamedCharCount: streamedCharCount > 0
              ? streamedCharCount
              : (partialMessage?.length ?? 0),
        ),
      ],
    );
  }
}

class _CustomParticipantDialog extends StatefulWidget {
  const _CustomParticipantDialog();

  @override
  State<_CustomParticipantDialog> createState() =>
      _CustomParticipantDialogState();
}

class _CustomParticipantDialogState extends State<_CustomParticipantDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _roleCtrl = TextEditingController();
  final TextEditingController _focusCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _focusCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final role = _roleCtrl.text.trim().isEmpty
        ? 'Expert invité'
        : _roleCtrl.text.trim();
    final focus = _focusCtrl.text.trim().isEmpty
        ? 'Analyse le ticket depuis le prisme $name ($role) et propose des précisions concrètes pour le brief.'
        : _focusCtrl.text.trim();
    Navigator.of(context).pop(
      ThreeAmigosParticipant(
        id: 'custom_${shortid.generate()}',
        name: name,
        role: role,
        focusPrompt: focus,
        iconId: 'custom',
        isCustom: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ajouter un intervenant personnalisé'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            TextField(
              key: const ValueKey('three-amigos-custom-name'),
              controller: _nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nom de l’intervenant *',
                hintText: 'Ex. DBA PostgreSQL, DPO, Lead Mobile…',
                border: OutlineInputBorder(),
              ),
            ),
            TextField(
              key: const ValueKey('three-amigos-custom-role'),
              controller: _roleCtrl,
              decoration: const InputDecoration(
                labelText: 'Discipline / rôle court',
                hintText: 'Ex. Performance SQL & migrations',
                border: OutlineInputBorder(),
              ),
            ),
            TextField(
              key: const ValueKey('three-amigos-custom-focus'),
              controller: _focusCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Angle d’analyse attendu',
                hintText:
                    'Précise ce que cet agent doit challenger ou compléter dans le brief…',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('three-amigos-custom-submit'),
          onPressed: _submit,
          child: const Text('Ajouter'),
        ),
      ],
    );
  }
}

IconData _participantIcon(String iconId) => switch (iconId) {
  'product' => Icons.lightbulb_outline_rounded,
  'dev' => Icons.code_rounded,
  'qa' => Icons.fact_check_outlined,
  'architect' => Icons.account_tree_outlined,
  'ux' => Icons.design_services_outlined,
  'security' => Icons.shield_outlined,
  'sre' => Icons.monitor_heart_outlined,
  'ai' => Icons.psychology_outlined,
  'business' => Icons.business_center_outlined,
  'facilitator' => Icons.auto_awesome_rounded,
  'human' => Icons.record_voice_over_outlined,
  _ => Icons.person_outline_rounded,
};

Color _participantColor(String iconId, ColorScheme colors) => switch (iconId) {
  'product' => colors.primary,
  'dev' => Colors.teal.shade700,
  'qa' => Colors.deepOrange.shade700,
  'architect' => Colors.indigo.shade600,
  'ux' => Colors.pink.shade600,
  'security' => colors.error,
  'sre' => Colors.amber.shade800,
  'ai' => Colors.purple.shade700,
  'business' => Colors.blueGrey.shade600,
  'facilitator' => colors.primary,
  'human' => colors.secondary,
  _ => colors.tertiary,
};
