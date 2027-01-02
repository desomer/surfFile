/// Boîte de dialogue dédiée pleine largeur pour le **Party Mode** (table ronde
/// multi-personas) et l'**Advanced Elicitation** (challenge par lentilles)
/// sur n'importe quel atelier SpecForge ([showWorkshopCollabDialog],
/// [WorkshopCollabDialog]).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show
        AiConversationCostBadge,
        AiLiveUsageBadge,
        AiMessageUsageBadge,
        VibeAskUserCard;

import '../../ai/workshop_collab_ai.dart';
import '../../models/collab/elicitation_lens.dart';
import '../../models/collab/workshop_collab_session.dart';
import '../../models/collab/workshop_collab_target.dart';
import '../../models/run/three_amigos_session.dart';
import '../../services/spec_forge_controller.dart';
import '../build/markdown_rules_preview.dart';
import '../form_dialog.dart';
import '../spec_ask_user_explain_dialog.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';

/// Ouvre le dialogue collaboratif dédié (**Party Mode** / **Advanced Elicitation**)
/// pour l'atelier [target].
Future<void> showWorkshopCollabDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required WorkshopCollabTarget target,
  WorkshopCollabMode initialMode = WorkshopCollabMode.partyMode,
  ElicitationLens? quickLaunchLens,
  bool? readOnlyOverride,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => WorkshopCollabDialog(
      controller: controller,
      target: target,
      initialMode: initialMode,
      quickLaunchLens: quickLaunchLens,
      readOnlyOverride: readOnlyOverride,
    ),
  );
}

/// Atelier collaboratif transverse en dialogue large split-pane :
/// - Configuration & lancement (**Party Mode** 2..N personas ou **Élicitation avancée** 1..3 lentilles)
/// - Fil chronologique temps réel à gauche (`VibeAskUserCard`, traces, notes humaines, enchaînement)
/// - Synthèse, constats sourcés par sévérité et actions cochables avec handoff vers l'agent natif à droite.
class WorkshopCollabDialog extends StatefulWidget {
  /// Crée le dialogue collaboratif connecté à [controller] pour [target].
  const WorkshopCollabDialog({
    required this.controller,
    required this.target,
    this.initialMode = WorkshopCollabMode.partyMode,
    this.quickLaunchLens,
    this.readOnlyOverride,
    super.key,
  });

  /// Contrôleur principal SpecForge.
  final SpecForgeController controller;

  /// Descripteur de l'atelier cible.
  final WorkshopCollabTarget target;

  /// Onglet / mode sélectionné à l'ouverture.
  final WorkshopCollabMode initialMode;

  /// Lentille à présélectionner et lancer immédiatement si non `null`.
  final ElicitationLens? quickLaunchLens;

  /// Surcharge éventuelle du mode lecture seule (sinon lu depuis `SpecForgePrismScope`).
  final bool? readOnlyOverride;

  @override
  State<WorkshopCollabDialog> createState() => _WorkshopCollabDialogState();
}

class _WorkshopCollabDialogState extends State<WorkshopCollabDialog> {
  static const double _defaultLeftFraction = 0.54;
  static const double _minPaneWidth = 320.0;

  final GlobalKey _splitRowKey = GlobalKey();
  final ScrollController _turnsScroll = ScrollController();
  final TextEditingController _goalCtrl = TextEditingController();
  final TextEditingController _humanNoteCtrl = TextEditingController();

  late WorkshopCollabMode _configMode;
  late List<String> _selectedParticipantIds;
  late List<String> _selectedLensIds;
  String? _partyOptionalLensId;
  int _roundsCount = 1;
  bool _allowInteractiveQuestions = true;
  bool _configuringNewSession = true;
  String? _activeSessionId;
  WorkshopCollabSession? _activeSession;
  double _leftFraction = _defaultLeftFraction;
  double _splitDragOffset = SpecSplitHandle.width / 2;

  String? _syncedSelectionKey;
  Set<String> _selectedActionIds = <String>{};
  int _lastTurnCount = 0;

  SpecForgeController get _controller => widget.controller;
  WorkshopCollabTarget get _target => widget.target;

  @override
  void initState() {
    super.initState();
    _configMode = widget.quickLaunchLens != null
        ? WorkshopCollabMode.elicitation
        : widget.initialMode;
    _selectedParticipantIds = List<String>.from(
      _target.recommendedParticipantIds,
    );
    if (_selectedParticipantIds.length < 2) {
      _selectedParticipantIds = ThreeAmigosCatalog.initialSelection
          .map((p) => p.id)
          .toList();
    }
    if (widget.quickLaunchLens != null) {
      _selectedLensIds = <String>[widget.quickLaunchLens!.id];
    } else {
      final rec = ElicitationCatalog.recommendedIdsFor(_target.workshopKind);
      _selectedLensIds = rec.isNotEmpty
          ? <String>[rec.first]
          : <String>[ElicitationCatalog.redTeamId];
    }

    final existing = _controller.workshopCollabSessionsForScope(
      _target.scopeKey,
    );
    if (widget.quickLaunchLens != null) {
      _configuringNewSession = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_controller.isSending) {
          unawaited(_startElicitation());
        }
      });
    } else if (existing.isNotEmpty) {
      _configuringNewSession = false;
      _activeSessionId = existing.first.id;
      unawaited(_loadSessionById(existing.first.id));
    }
  }

  @override
  void dispose() {
    _turnsScroll.dispose();
    _goalCtrl.dispose();
    _humanNoteCtrl.dispose();
    super.dispose();
  }

  List<ThreeAmigosParticipant> get _allParticipants => <ThreeAmigosParticipant>[
    ...ThreeAmigosCatalog.defaultParticipants,
    ..._controller.workshopCollabCustomPresets.customParticipants,
  ];

  List<ElicitationLens> get _allLenses => <ElicitationLens>[
    ...ElicitationCatalog.defaultLenses,
    ..._controller.workshopCollabCustomPresets.customLenses,
  ];

  List<ThreeAmigosParticipant> get _orderedSelectedParticipants {
    final byId = <String, ThreeAmigosParticipant>{
      for (final p in _allParticipants) p.id: p,
    };
    return <ThreeAmigosParticipant>[
      for (final id in _selectedParticipantIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  List<ElicitationLens> get _orderedSelectedLenses {
    final byId = <String, ElicitationLens>{
      for (final l in _allLenses) l.id: l,
    };
    return <ElicitationLens>[
      for (final id in _selectedLensIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Future<void> _loadSessionById(String sessionId) async {
    final loaded = await _controller.loadWorkshopCollabSession(sessionId);
    if (!mounted) return;
    setState(() {
      _activeSessionId = sessionId;
      _activeSession = loaded;
      _configuringNewSession = loaded == null;
      _syncedSelectionKey = null;
    });
  }

  void _syncSelectionDefaultsIfNeeded(WorkshopCollabSession? session) {
    if (session == null) return;
    final key = '${session.id}:${session.updatedAt.microsecondsSinceEpoch}';
    if (_syncedSelectionKey == key) return;
    _syncedSelectionKey = key;
    final items = session.synthesis?.actionItems ?? const <CollabActionItem>[];
    _selectedActionIds = <String>{
      for (final a in items)
        if (a.selectedByDefault && !session.appliedActionIds.contains(a.id))
          a.id,
    };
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

  Future<void> _startPartyMode() async {
    final participants = _orderedSelectedParticipants;
    if (participants.length < 2 || _controller.isSending) return;
    final optLens = _partyOptionalLensId == null
        ? const <ElicitationLens>[]
        : <ElicitationLens>[
            for (final l in _allLenses)
              if (l.id == _partyOptionalLensId) l,
          ];
    setState(() {
      _configuringNewSession = false;
      _activeSession = null;
      _activeSessionId = null;
    });
    final session = await _controller.runWorkshopPartyMode(
      target: _target,
      participants: participants,
      lenses: optLens,
      roundsCount: _roundsCount,
      goalNotes: _goalCtrl.text.trim(),
      allowInteractiveQuestions: _allowInteractiveQuestions,
    );
    if (!mounted || session == null) return;
    setState(() {
      _activeSessionId = session.id;
      _activeSession = session;
      _syncedSelectionKey = null;
    });
  }

  Future<void> _startElicitation({String? appendToSessionId}) async {
    final lenses = _orderedSelectedLenses;
    if (lenses.isEmpty || _controller.isSending) return;
    setState(() {
      _configuringNewSession = false;
      if (appendToSessionId == null) {
        _activeSession = null;
        _activeSessionId = null;
      }
    });
    final session = await _controller.runWorkshopElicitation(
      target: _target,
      lenses: lenses,
      focusNotes: _goalCtrl.text.trim(),
      allowInteractiveQuestions: _allowInteractiveQuestions,
      appendToSessionId: appendToSessionId,
    );
    if (!mounted || session == null) return;
    setState(() {
      _activeSessionId = session.id;
      _activeSession = session;
      _syncedSelectionKey = null;
    });
  }

  Future<void> _chainAnotherLens(WorkshopCollabSession session) async {
    if (_controller.isSending) return;
    final usedIds = session.lenses.map((l) => l.id).toSet();
    final available = _allLenses.where((l) => !usedIds.contains(l.id)).toList();
    if (available.isEmpty) return;
    final chosen = await showDialog<ElicitationLens>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Enchaîner une autre lentille'),
        children: [
          for (final lens in available)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(lens),
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(_lensIcon(lens.iconId), size: 18),
                title: Text(lens.name),
                subtitle: Text(
                  lens.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    final updated = await _controller.runWorkshopElicitation(
      target: _target,
      lenses: <ElicitationLens>[chosen],
      allowInteractiveQuestions: session.allowInteractiveQuestions,
      appendToSessionId: session.id,
    );
    if (!mounted || updated == null) return;
    setState(() {
      _activeSessionId = updated.id;
      _activeSession = updated;
      _syncedSelectionKey = null;
    });
  }

  Future<void> _sendHumanNote(WorkshopCollabSession session) async {
    final text = _humanNoteCtrl.text.trim();
    if (text.isEmpty || _controller.isSending) return;
    _humanNoteCtrl.clear();
    final updated = await _controller.continueWorkshopCollab(
      target: _target,
      sessionId: session.id,
      humanNote: text,
    );
    if (!mounted || updated == null) return;
    setState(() {
      _activeSession = updated;
      _syncedSelectionKey = null;
    });
  }

  Future<void> _escalateToPartyMode(WorkshopCollabSession elicitation) async {
    if (_controller.isSending) return;
    final participants = _orderedSelectedParticipants.length >= 2
        ? _orderedSelectedParticipants
        : ThreeAmigosCatalog.initialSelection;
    final created = await _controller.escalateElicitationToPartyMode(
      target: _target,
      elicitationSessionId: elicitation.id,
      participants: participants,
      roundsCount: 1,
      allowInteractiveQuestions: _allowInteractiveQuestions,
    );
    if (!mounted || created == null) return;
    setState(() {
      _activeSessionId = created.id;
      _activeSession = created;
      _configuringNewSession = false;
      _syncedSelectionKey = null;
    });
  }

  Future<void> _applySelectedToNativeAgent(
    WorkshopCollabSession session,
  ) async {
    final callback = _target.onApplyToNativeAgent;
    if (callback == null || _controller.isSending) return;
    final allItems =
        session.synthesis?.actionItems ?? const <CollabActionItem>[];
    final selected = <CollabActionItem>[
      for (final item in allItems)
        if (_selectedActionIds.contains(item.id)) item,
    ];
    if (selected.isEmpty) return;

    final handoffPrompt = WorkshopCollabAiEngine.buildNativeApplyPrompt(
      session: session,
      selectedActions: selected,
      dismissedReasons: session.dismissedActionReasons,
    );
    await _controller.markWorkshopCollabActionsApplied(
      sessionId: session.id,
      actionIds: selected.map((e) => e.id).toSet(),
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    unawaited(callback(handoffPrompt));
  }

  Future<void> _copyMarkdown(WorkshopCollabSession session) async {
    final md = WorkshopCollabAiEngine.exportSessionMarkdown(session);
    await Clipboard.setData(ClipboardData(text: md));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Rapport Markdown copié dans le presse-papiers.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _addCustomParticipant() async {
    final created = await showDialog<ThreeAmigosParticipant>(
      context: context,
      builder: (_) => const _CustomCollabParticipantDialog(),
    );
    if (created == null || !mounted) return;
    await _controller.addCustomCollabParticipant(created);
    if (!mounted) return;
    setState(() {
      if (!_selectedParticipantIds.contains(created.id)) {
        _selectedParticipantIds.add(created.id);
      }
    });
  }

  Future<void> _addCustomLens() async {
    final created = await showDialog<ElicitationLens>(
      context: context,
      builder: (_) => const _CustomElicitationLensDialog(),
    );
    if (created == null || !mounted) return;
    await _controller.addCustomElicitationLens(created);
    if (!mounted) return;
    setState(() {
      if (_selectedLensIds.length < 3 && !_selectedLensIds.contains(created.id)) {
        _selectedLensIds.add(created.id);
      }
    });
  }

  WorkshopCollabSession? _resolveLiveSession() {
    final activeId =
        _controller.workshopCollabActiveSessionId ?? _activeSessionId;
    if (activeId == null) return _activeSession;
    return _controller.cachedWorkshopCollabSession(activeId) ?? _activeSession;
  }

  @override
  Widget build(BuildContext context) {
    final prism = SpecForgePrismScope.of(context);
    final isReadOnly = widget.readOnlyOverride ?? prism.isReadOnly;
    final media = MediaQuery.sizeOf(context);
    final dialogWidth = (media.width * 0.94).clamp(720.0, 1440.0);
    final dialogHeight = (media.height * 0.90).clamp(520.0, 920.0);

    return Dialog(
      key: const ValueKey('workshop-collab-dialog'),
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final liveSession = _resolveLiveSession();
            if (!_configuringNewSession && liveSession != null) {
              _syncSelectionDefaultsIfNeeded(liveSession);
              if (liveSession.turns.length != _lastTurnCount) {
                _lastTurnCount = liveSession.turns.length;
                _scrollTurnsToBottom();
              }
            }
            final scopeSessions = _controller.workshopCollabSessionsForScope(
              _target.scopeKey,
            );
            final isRunning = _controller.isRunningWorkshopCollab;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(
                  context,
                  scopeSessions: scopeSessions,
                  liveSession: liveSession,
                  isRunning: isRunning,
                ),
                const Divider(height: 1),
                Expanded(
                  child: (_configuringNewSession || liveSession == null) && !isRunning
                      ? _buildConfigView(context, isReadOnly: isReadOnly)
                      : _buildSessionSplitView(
                          context,
                          session: liveSession,
                          isRunning: isRunning,
                          isReadOnly: isReadOnly,
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required List<WorkshopCollabSessionIndexEntry> scopeSessions,
    required WorkshopCollabSession? liveSession,
    required bool isRunning,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: SpecForgeGlass.fill(colors),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _target.workshopKind.domainTag,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _target.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (_target.subtitle.trim().isNotEmpty)
                  Text(
                    _target.subtitle.trim(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (scopeSessions.isNotEmpty) ...[
            const SizedBox(width: 8),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const ValueKey('workshop-collab-history-dropdown'),
                value:
                    !_configuringNewSession &&
                        liveSession != null &&
                        scopeSessions.any((e) => e.id == liveSession.id)
                    ? liveSession.id
                    : null,
                hint: Text('Historique (${scopeSessions.length})'),
                isDense: true,
                items: [
                  for (final entry in scopeSessions)
                    DropdownMenuItem<String>(
                      value: entry.id,
                      child: SizedBox(
                        width: 220,
                        child: Text(
                          '${entry.mode == WorkshopCollabMode.partyMode ? 'Party' : 'Élic.'} · ${entry.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                ],
                onChanged: isRunning
                    ? null
                    : (id) {
                        if (id != null) unawaited(_loadSessionById(id));
                      },
              ),
            ),
          ],
          const SizedBox(width: 8),
          if (!_configuringNewSession)
            OutlinedButton.icon(
              key: const ValueKey('workshop-collab-new-session-btn'),
              onPressed: isRunning
                  ? null
                  : () => setState(() => _configuringNewSession = true),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Nouvelle'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          if (liveSession != null && !_configuringNewSession) ...[
            const SizedBox(width: 8),
            AiConversationCostBadge(usages: liveSession.turnUsages),
            IconButton(
              key: const ValueKey('workshop-collab-copy-md-btn'),
              tooltip: 'Copier le rapport Markdown',
              onPressed: () => unawaited(_copyMarkdown(liveSession)),
              icon: const Icon(Icons.content_copy_rounded, size: 18),
            ),
            IconButton(
              key: const ValueKey('workshop-collab-delete-session-btn'),
              tooltip: 'Supprimer cette session locale',
              onPressed: isRunning
                  ? null
                  : () async {
                      await _controller.deleteWorkshopCollabSession(
                        liveSession.id,
                      );
                      if (!mounted) return;
                      setState(() {
                        _activeSession = null;
                        _activeSessionId = null;
                        _configuringNewSession = true;
                      });
                    },
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
            ),
          ],
          const SizedBox(width: 4),
          IconButton(
            key: const ValueKey('workshop-collab-close-btn'),
            tooltip: 'Fermer',
            onPressed: isRunning
                ? () {
                    _controller.stopAiGeneration();
                    Navigator.of(context).pop();
                  }
                : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigView(BuildContext context, {required bool isReadOnly}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final recommendedLensIds =
        (_target.recommendedLensIds ??
                ElicitationCatalog.recommendedIdsFor(_target.workshopKind))
            .toSet();
    final allLenses = _allLenses;
    final recommendedLenses = allLenses
        .where((l) => recommendedLensIds.contains(l.id))
        .toList();
    final otherLenses = allLenses
        .where((l) => !recommendedLensIds.contains(l.id))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<WorkshopCollabMode>(
                key: const ValueKey('workshop-collab-mode-segmented'),
                segments: const <ButtonSegment<WorkshopCollabMode>>[
                  ButtonSegment<WorkshopCollabMode>(
                    value: WorkshopCollabMode.partyMode,
                    icon: Icon(Icons.groups_rounded, size: 18),
                    label: Text('Party Mode (Table ronde)'),
                  ),
                  ButtonSegment<WorkshopCollabMode>(
                    value: WorkshopCollabMode.elicitation,
                    icon: Icon(Icons.psychology_alt_rounded, size: 18),
                    label: Text('Advanced Elicitation (Lentilles)'),
                  ),
                ],
                selected: <WorkshopCollabMode>{_configMode},
                onSelectionChanged: (sel) =>
                    setState(() => _configMode = sel.first),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: _allowInteractiveQuestions,
                    onChanged: (v) => setState(
                      () => _allowInteractiveQuestions = v ?? true,
                    ),
                  ),
                  const Text('Questions interactives'),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
            child: _configMode == WorkshopCollabMode.partyMode
                ? _buildPartyModeConfigBody(context, allLenses)
                : _buildElicitationConfigBody(
                    context,
                    recommendedLenses: recommendedLenses,
                    otherLenses: otherLenses,
                  ),
          ),
        ),
        const Divider(height: 1),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          color: SpecForgeGlass.fill(colors),
          child: Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 16, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Exécution strictement en lecture seule · Stockage local (.local/, hors Git) · '
                  'Application sélective via l’agent natif après validation.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (_configMode == WorkshopCollabMode.partyMode)
                FilledButton.icon(
                  key: const ValueKey('workshop-collab-launch-party-btn'),
                  onPressed:
                      isReadOnly ||
                          _controller.isSending ||
                          _orderedSelectedParticipants.length < 2
                      ? null
                      : () => unawaited(_startPartyMode()),
                  icon: const Icon(Icons.groups_rounded, size: 18),
                  label: Text(
                    'Lancer le Party Mode (${_orderedSelectedParticipants.length} intervenants)',
                  ),
                )
              else
                FilledButton.icon(
                  key: const ValueKey('workshop-collab-launch-elicitation-btn'),
                  onPressed:
                      isReadOnly ||
                          _controller.isSending ||
                          _orderedSelectedLenses.isEmpty
                      ? null
                      : () => unawaited(_startElicitation()),
                  icon: const Icon(Icons.psychology_alt_rounded, size: 18),
                  label: Text(
                    'Lancer l’Élicitation (${_orderedSelectedLenses.length} lentille${_orderedSelectedLenses.length > 1 ? 's' : ''})',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPartyModeConfigBody(
    BuildContext context,
    List<ElicitationLens> allLenses,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final participants = _allParticipants;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '1. Intervenants autour de la table (min. 2)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() {
                _selectedParticipantIds = List<String>.from(
                  _target.recommendedParticipantIds,
                );
              }),
              child: const Text('Recommandés'),
            ),
            TextButton(
              onPressed: () => setState(() {
                _selectedParticipantIds = ThreeAmigosCatalog.initialSelection
                    .map((p) => p.id)
                    .toList();
              }),
              child: const Text('Trio PO/Dev/QA'),
            ),
            TextButton.icon(
              key: const ValueKey('workshop-collab-add-persona-btn'),
              onPressed: () => unawaited(_addCustomParticipant()),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
              label: const Text('Persona perso'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final p in participants)
              _SelectablePersonaCard(
                participant: p,
                selected: _selectedParticipantIds.contains(p.id),
                recommended: _target.recommendedParticipantIds.contains(p.id),
                onTap: () => setState(() {
                  if (_selectedParticipantIds.contains(p.id)) {
                    _selectedParticipantIds.remove(p.id);
                  } else {
                    _selectedParticipantIds.add(p.id);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Text(
              '2. Nombre de tours de table :',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 12),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('1 tour')),
                ButtonSegment(value: 2, label: Text('2 tours')),
                ButtonSegment(value: 3, label: Text('3 tours')),
              ],
              selected: <int>{_roundsCount},
              onSelectionChanged: (s) => setState(() => _roundsCount = s.first),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          '3. Cadre d’élicitation optionnel (oriente tous les intervenants)',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Débat libre (sans lentille)'),
              selected: _partyOptionalLensId == null,
              onSelected: (_) => setState(() => _partyOptionalLensId = null),
            ),
            for (final lens in allLenses)
              ChoiceChip(
                avatar: Icon(_lensIcon(lens.iconId), size: 15),
                label: Text(lens.shortLabel),
                selected: _partyOptionalLensId == lens.id,
                onSelected: (_) => setState(
                  () => _partyOptionalLensId =
                      _partyOptionalLensId == lens.id ? null : lens.id,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('workshop-collab-goal-input'),
          controller: _goalCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Objectif / focus optionnel du débat',
            hintText:
                'Ex. Arbitrer le découpage MVP vs Lot 2, challenger la gestion des erreurs de paiement…',
            border: const OutlineInputBorder(),
            fillColor: colors.surface,
            filled: true,
          ),
        ),
      ],
    );
  }

  Widget _buildElicitationConfigBody(
    BuildContext context, {
    required List<ElicitationLens> recommendedLenses,
    required List<ElicitationLens> otherLenses,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Lentilles recommandées pour « ${_target.workshopKind.label} » (1 à 3)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              key: const ValueKey('workshop-collab-add-lens-btn'),
              onPressed: () => unawaited(_addCustomLens()),
              icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
              label: const Text('Lentille perso'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final lens in recommendedLenses)
              _SelectableLensCard(
                lens: lens,
                selected: _selectedLensIds.contains(lens.id),
                recommended: true,
                onTap: () => _toggleLensSelection(lens.id),
              ),
          ],
        ),
        if (otherLenses.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Autres lentilles disponibles',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final lens in otherLenses)
                _SelectableLensCard(
                  lens: lens,
                  selected: _selectedLensIds.contains(lens.id),
                  recommended: false,
                  onTap: () => _toggleLensSelection(lens.id),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('workshop-collab-focus-input'),
          controller: _goalCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Focus / angle spécifique (optionnel)',
            hintText:
                'Ex. Concentre-toi sur les règles de facturation et les cas de remboursement partiel…',
            border: const OutlineInputBorder(),
            fillColor: colors.surface,
            filled: true,
          ),
        ),
      ],
    );
  }

  void _toggleLensSelection(String id) {
    setState(() {
      if (_selectedLensIds.contains(id)) {
        _selectedLensIds.remove(id);
      } else {
        if (_selectedLensIds.length >= 3) {
          _selectedLensIds.removeAt(0);
        }
        _selectedLensIds.add(id);
      }
    });
  }

  Widget _buildSessionSplitView(
    BuildContext context, {
    required WorkshopCollabSession? session,
    required bool isRunning,
    required bool isReadOnly,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final leftWidth = (totalWidth * _leftFraction).clamp(
          _minPaneWidth,
          (totalWidth - _minPaneWidth - SpecSplitHandle.width).clamp(
            _minPaneWidth,
            totalWidth,
          ),
        );
        return Row(
          key: _splitRowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: leftWidth,
              child: _buildTurnsPane(
                context,
                session: session,
                isRunning: isRunning,
                isReadOnly: isReadOnly,
              ),
            ),
            SpecSplitHandle(
              onHorizontalDragDown: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box != null) {
                  final localDx = box.globalToLocal(details.globalPosition).dx;
                  _splitDragOffset = localDx - leftWidth;
                }
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || box.size.width <= 0) return;
                final localDx = box.globalToLocal(details.globalPosition).dx;
                final next = (localDx - _splitDragOffset) / box.size.width;
                setState(() => _leftFraction = next.clamp(0.32, 0.72));
              },
              onDoubleTap: () =>
                  setState(() => _leftFraction = _defaultLeftFraction),
            ),
            Expanded(
              child: _buildSynthesisPane(
                context,
                session: session,
                isRunning: isRunning,
                isReadOnly: isReadOnly,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTurnsPane(
    BuildContext context, {
    required WorkshopCollabSession? session,
    required bool isRunning,
    required bool isReadOnly,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final turns = session?.turns ?? const <ThreeAmigosTurn>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isRunning)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: colors.primaryContainer.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_controller.streamingMessage != null &&
                    _controller.streamingMessage!.isNotEmpty) ...[
                  Text(
                    _controller.streamingMessage!,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                ],
                Row(
                  children: [
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _controller.streamingStatus.isNotEmpty
                            ? _controller.streamingStatus
                            : 'Exécution en cours…',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _controller.stopAiGeneration,
                      icon: const Icon(Icons.stop_circle_outlined, size: 16),
                      label: const Text('Arrêter'),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.error,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                AiLiveUsageBadge(
                  startedAt: _controller.streamingStartedAt,
                  usage: _controller.streamingLiveUsage,
                  streamedCharCount: _controller.streamingCharCount,
                ),
              ],
            ),
          ),
        if (_controller.lastError != null && _controller.lastError!.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: colors.errorContainer,
            child: Text(
              _controller.lastError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onErrorContainer,
              ),
            ),
          ),
        Expanded(
          child: turns.isEmpty && !isRunning
              ? const Center(child: Text('Aucun tour enregistré.'))
              : ListView.builder(
                  controller: _turnsScroll,
                  padding: const EdgeInsets.all(14),
                  itemCount: turns.length,
                  itemBuilder: (context, idx) {
                    final turn = turns[idx];
                    return _CollabTurnCard(
                      turn: turn,
                      sending: isRunning,
                      aiService: _controller.aiService,
                      onSubmitAskUser: session == null
                          ? null
                          : (answers) => unawaited(
                              _controller.submitWorkshopCollabAskUserAnswers(
                                target: _target,
                                sessionId: session.id,
                                turnId: turn.id,
                                answers: answers,
                              ),
                            ),
                      onAskMoreAskUser: session == null
                          ? null
                          : (answers) => unawaited(
                              _controller.submitWorkshopCollabAskUserAnswers(
                                target: _target,
                                sessionId: session.id,
                                turnId: turn.id,
                                answers: answers,
                                askMore: true,
                              ),
                            ),
                      onSkipAskUser: session == null
                          ? null
                          : () => unawaited(
                              _controller.skipWorkshopCollabAskUser(
                                target: _target,
                                sessionId: session.id,
                                turnId: turn.id,
                              ),
                            ),
                    );
                  },
                ),
        ),
        if (session != null && !isReadOnly) ...[
          const Divider(height: 1),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            color: SpecForgeGlass.fill(colors),
            child: Row(
              children: [
                if (session.mode == WorkshopCollabMode.elicitation) ...[
                  OutlinedButton.icon(
                    key: const ValueKey('workshop-collab-chain-lens-btn'),
                    onPressed: isRunning
                        ? null
                        : () => unawaited(_chainAnotherLens(session)),
                    icon: const Icon(Icons.add_link_rounded, size: 16),
                    label: const Text('+ Lentille'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: TextField(
                    key: const ValueKey('workshop-collab-human-note-input'),
                    controller: _humanNoteCtrl,
                    enabled: !isRunning,
                    minLines: 1,
                    maxLines: 3,
                    onSubmitted: (_) => unawaited(_sendHumanNote(session)),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: session.mode == WorkshopCollabMode.partyMode
                          ? 'Injecter une précision et relancer un tour…'
                          : 'Approfondir un point ou poser une contre-question…',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  key: const ValueKey('workshop-collab-continue-btn'),
                  onPressed: isRunning
                      ? null
                      : () => unawaited(_sendHumanNote(session)),
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: const Text('Relancer'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSynthesisPane(
    BuildContext context, {
    required WorkshopCollabSession? session,
    required bool isRunning,
    required bool isReadOnly,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final synthesis = session?.synthesis;
    final actionItems = synthesis?.actionItems ?? const <CollabActionItem>[];
    final findings = synthesis?.findings ?? const <CollabFinding>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          color: SpecForgeGlass.fill(colors),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.fact_check_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Synthèse & Actions applicables',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (actionItems.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => setState(() {
                        _selectedActionIds = actionItems
                            .map((a) => a.id)
                            .toSet();
                      }),
                      child: const Text('Tout'),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () =>
                          setState(() => _selectedActionIds = <String>{}),
                      child: const Text('Aucun'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: synthesis == null || !synthesis.hasContent
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      isRunning
                          ? 'La synthèse et le plan d’actions apparaîtront ici dès la fin de la passe.'
                          : 'Aucune synthèse disponible pour cette session.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    if (synthesis.executiveSummary.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest.withValues(
                            alpha: 0.55,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: MarkdownInlineContent(
                          markdown: synthesis.executiveSummary,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (findings.isNotEmpty) ...[
                      Text(
                        'Constats sourcés (${findings.length})',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final finding in findings)
                        _FindingCard(finding: finding),
                      const SizedBox(height: 12),
                    ],
                    if (actionItems.isNotEmpty) ...[
                      Text(
                        'Plan d’actions cochables (${_selectedActionIds.length}/${actionItems.length})',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final item in actionItems)
                        _ActionItemTile(
                          item: item,
                          checked: _selectedActionIds.contains(item.id),
                          alreadyApplied:
                              session?.appliedActionIds.contains(item.id) ??
                              false,
                          enabled: !isReadOnly && _target.canApplyToNativeAgent,
                          onChanged: (checked) => setState(() {
                            if (checked) {
                              _selectedActionIds.add(item.id);
                            } else {
                              _selectedActionIds.remove(item.id);
                            }
                          }),
                        ),
                      const SizedBox(height: 12),
                    ],
                    if (synthesis.decisions.isNotEmpty)
                      _CompactBulletsSection(
                        title: 'Arbitrages & Consensus',
                        icon: Icons.gavel_rounded,
                        items: synthesis.decisions,
                      ),
                    if (synthesis.risks.isNotEmpty)
                      _CompactBulletsSection(
                        title: 'Risques & Angles morts',
                        icon: Icons.warning_amber_rounded,
                        items: synthesis.risks,
                      ),
                    if (synthesis.openQuestions.isNotEmpty)
                      _CompactBulletsSection(
                        title: 'Questions ouvertes',
                        icon: Icons.help_outline_rounded,
                        items: synthesis.openQuestions,
                      ),
                  ],
                ),
        ),
        const Divider(height: 1),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          color: SpecForgeGlass.fill(colors),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (session != null &&
                  session.mode == WorkshopCollabMode.elicitation &&
                  !isReadOnly)
                OutlinedButton.icon(
                  key: const ValueKey('workshop-collab-escalate-party-btn'),
                  onPressed: isRunning
                      ? null
                      : () => unawaited(_escalateToPartyMode(session)),
                  icon: const Icon(Icons.groups_rounded, size: 16),
                  label: const Text('Escalader en Party Mode'),
                ),
              if (!_target.canApplyToNativeAgent)
                Text(
                  'Atelier en consultation seule (copie Markdown disponible)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else if (session != null)
                FilledButton.icon(
                  key: const ValueKey('workshop-collab-apply-native-btn'),
                  onPressed:
                      isReadOnly ||
                          isRunning ||
                          _controller.isSending ||
                          _selectedActionIds.isEmpty
                      ? null
                      : () => unawaited(_applySelectedToNativeAgent(session)),
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: Text(
                    'Appliquer via l’agent (${_selectedActionIds.length})',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SelectablePersonaCard extends StatelessWidget {
  const _SelectablePersonaCard({
    required this.participant,
    required this.selected,
    required this.recommended,
    required this.onTap,
  });

  final ThreeAmigosParticipant participant;
  final bool selected;
  final bool recommended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: 260,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: selected
                ? colors.primaryContainer.withValues(alpha: 0.45)
                : SpecForgeGlass.fill(colors),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: selected,
                onChanged: (_) => onTap(),
                visualDensity: VisualDensity.compact,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            participant.name,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (recommended)
                          Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: colors.primary,
                          ),
                      ],
                    ),
                    Text(
                      participant.role,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectableLensCard extends StatelessWidget {
  const _SelectableLensCard({
    required this.lens,
    required this.selected,
    required this.recommended,
    required this.onTap,
  });

  final ElicitationLens lens;
  final bool selected;
  final bool recommended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: 310,
      child: InkWell(
        key: ValueKey('workshop-collab-lens-${lens.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected
                ? colors.secondaryContainer.withValues(alpha: 0.55)
                : SpecForgeGlass.fill(colors),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? colors.secondary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _lensIcon(lens.iconId),
                    size: 18,
                    color: selected ? colors.secondary : colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      lens.name,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (recommended)
                    Icon(Icons.star_rounded, size: 15, color: colors.primary),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                lens.description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CollabTurnCard extends StatelessWidget {
  const _CollabTurnCard({
    required this.turn,
    required this.sending,
    required this.aiService,
    this.onSubmitAskUser,
    this.onAskMoreAskUser,
    this.onSkipAskUser,
  });

  final ThreeAmigosTurn turn;
  final bool sending;
  final dynamic aiService;
  final ValueChanged<Map<String, Object?>>? onSubmitAskUser;
  final ValueChanged<Map<String, Object?>>? onAskMoreAskUser;
  final VoidCallback? onSkipAskUser;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bgColor = turn.isHumanNote
        ? colors.primaryContainer.withValues(alpha: 0.45)
        : turn.isSynthesis
        ? colors.secondaryContainer.withValues(alpha: 0.35)
        : colors.surfaceContainerLow;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_lensIcon(turn.iconId), size: 16, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${turn.participantName} · ${turn.participantRole}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Tour ${turn.roundNumber}',
                  style: theme.textTheme.labelSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MarkdownInlineContent(markdown: turn.message),
          if (turn.keyPoints.isNotEmpty) ...[
            const SizedBox(height: 8),
            _CompactBulletsSection(
              title: 'Points clés',
              icon: Icons.check_circle_outline_rounded,
              items: turn.keyPoints,
            ),
          ],
          if (turn.risksIdentified.isNotEmpty) ...[
            const SizedBox(height: 4),
            _CompactBulletsSection(
              title: 'Risques',
              icon: Icons.warning_amber_rounded,
              items: turn.risksIdentified,
            ),
          ],
          if (turn.openQuestions.isNotEmpty) ...[
            const SizedBox(height: 4),
            _CompactBulletsSection(
              title: 'Questions ouvertes',
              icon: Icons.help_outline_rounded,
              items: turn.openQuestions,
            ),
          ],
          if (turn.hasPendingAskUser && turn.askUser != null) ...[
            const SizedBox(height: 10),
            VibeAskUserCard(
              key: ValueKey('workshop-collab-ask-user-${turn.id}'),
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
          if (turn.usage != null) ...[
            const SizedBox(height: 6),
            AiMessageUsageBadge(usage: turn.usage!),
          ],
        ],
      ),
    );
  }
}

class _FindingCard extends StatelessWidget {
  const _FindingCard({required this.finding});

  final CollabFinding finding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sevColor = switch (finding.severity) {
      CollabFindingSeverity.critical => colors.error,
      CollabFindingSeverity.high => Colors.deepOrange,
      CollabFindingSeverity.medium => colors.primary,
      CollabFindingSeverity.info => colors.onSurfaceVariant,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: sevColor.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: sevColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  finding.severity.label.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: sevColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                finding.lensName,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (finding.targetRef.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    finding.targetRef,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            finding.title,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (finding.evidence.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(finding.evidence, style: theme.textTheme.bodySmall),
          ],
          if (finding.impact.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Impact : ${finding.impact}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (finding.recommendation.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Recommandation : ${finding.recommendation}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionItemTile extends StatelessWidget {
  const _ActionItemTile({
    required this.item,
    required this.checked,
    required this.alreadyApplied,
    required this.enabled,
    required this.onChanged,
  });

  final CollabActionItem item;
  final bool checked;
  final bool alreadyApplied;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: checked
            ? colors.primaryContainer.withValues(alpha: 0.28)
            : SpecForgeGlass.fill(colors),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: checked ? colors.primary : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: CheckboxListTile(
          key: ValueKey('workshop-collab-action-${item.id}'),
          value: checked,
          onChanged: enabled ? (v) => onChanged(v ?? false) : null,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                item.title,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              _MiniPill(label: item.priority.shortLabel),
              _MiniPill(label: item.category.label),
              if (item.targetRef.isNotEmpty) _MiniPill(label: item.targetRef),
              if (alreadyApplied)
                _MiniPill(label: 'Appliqué', color: colors.tertiary),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.concreteChange, style: theme.textTheme.bodySmall),
                if (item.rationale.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.rationale,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  const _MiniPill({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fg = color ?? colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CompactBulletsSection extends StatelessWidget {
  const _CompactBulletsSection({
    required this.title,
    required this.icon,
    required this.items,
  });

  final String title;
  final IconData icon;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: colors.primary),
              const SizedBox(width: 6),
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(left: 20, bottom: 2),
              child: Text('• $item', style: theme.textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}

class _CustomCollabParticipantDialog extends StatefulWidget {
  const _CustomCollabParticipantDialog();

  @override
  State<_CustomCollabParticipantDialog> createState() =>
      _CustomCollabParticipantDialogState();
}

class _CustomCollabParticipantDialogState
    extends State<_CustomCollabParticipantDialog> {
  final _nameCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();
  final _focusCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _focusCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      icon: Icons.person_outline_rounded,
      title: const Text('Nouveau persona personnalisé'),
      width: 488,
      required: {'Nom': _nameCtrl},
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nom (ex. DPO / Juriste RGPD)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _roleCtrl,
            decoration: const InputDecoration(
              labelText: 'Rôle / Discipline',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _focusCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Angle d’analyse injecté à l’agent',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) return;
            Navigator.of(context).pop(
              ThreeAmigosParticipant(
                id: 'custom_${shortid.generate()}',
                name: name,
                role: _roleCtrl.text.trim().isEmpty
                    ? 'Expert personnalisé'
                    : _roleCtrl.text.trim(),
                focusPrompt: _focusCtrl.text.trim().isEmpty
                    ? 'Apporte ton regard d’expert $name sur les risques, angles morts et améliorations.'
                    : _focusCtrl.text.trim(),
                isCustom: true,
              ),
            );
          },
          child: const Text('Ajouter'),
        ),
      ],
    );
  }
}

class _CustomElicitationLensDialog extends StatefulWidget {
  const _CustomElicitationLensDialog();

  @override
  State<_CustomElicitationLensDialog> createState() =>
      _CustomElicitationLensDialogState();
}

class _CustomElicitationLensDialogState
    extends State<_CustomElicitationLensDialog> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _promptCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      title: const Text('Nouvelle lentille d’élicitation'),
      width: 508,
      required: {
        'Nom': _nameCtrl,
        'Consigne méthodologique pour l’agent Challenger': _promptCtrl,
      },
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nom (ex. Audit Accessibilité RGAA)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descCtrl,
            decoration: const InputDecoration(
              labelText: 'Description courte',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _promptCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Consigne méthodologique pour l’agent Challenger',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            final directive = _promptCtrl.text.trim();
            if (name.isEmpty || directive.isEmpty) return;
            Navigator.of(context).pop(
              ElicitationLens(
                id: 'lens_custom_${shortid.generate()}',
                name: name,
                shortLabel: name.length > 22
                    ? '${name.substring(0, 22)}…'
                    : name,
                category: ElicitationLensCategory.adversarial,
                description: _descCtrl.text.trim().isEmpty
                    ? directive
                    : _descCtrl.text.trim(),
                promptDirective: directive,
                isCustom: true,
              ),
            );
          },
          child: const Text('Ajouter'),
        ),
      ],
    );
  }
}

IconData _lensIcon(String iconId) => switch (iconId) {
  'red_team' => Icons.shield_outlined,
  'pre_mortem' => Icons.crisis_alert_rounded,
  'edge_cases' => Icons.bug_report_outlined,
  'ambiguity' => Icons.search_off_rounded,
  'first_principles' => Icons.filter_center_focus_rounded,
  'devils_advocate' => Icons.balance_rounded,
  'security' => Icons.security_rounded,
  'resilience' || 'sre' => Icons.speed_rounded,
  'five_whys' => Icons.help_center_outlined,
  'stakeholders' || 'business' => Icons.groups_3_outlined,
  'product' => Icons.lightbulb_outline_rounded,
  'dev' => Icons.code_rounded,
  'qa' => Icons.fact_check_outlined,
  'architect' => Icons.architecture_rounded,
  'ux' => Icons.design_services_outlined,
  'ai' => Icons.auto_awesome_outlined,
  'facilitator' => Icons.record_voice_over_rounded,
  'human' => Icons.person_rounded,
  _ => Icons.psychology_alt_rounded,
};
