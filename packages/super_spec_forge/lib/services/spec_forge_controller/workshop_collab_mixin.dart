part of '../spec_forge_controller.dart';

/// Atelier collaboratif transverse **Party Mode** (table ronde multi-personas)
/// et **Advanced Elicitation** (challenge par lentilles) utilisable sur tous
/// les ateliers SpecForge, persisté localement sous `.local/workshop_collab/`.
mixin _SpecForgeWorkshopCollabMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin,
        _SpecForgeRunRequestsMixin {
  /// Vrai lorsqu'une session Party Mode ou Advanced Elicitation est en cours.
  bool get isRunningWorkshopCollab => _isSending && _sendingWorkshopCollab;

  /// Identifiant de la session collaborative en cours d'exécution.
  String? get workshopCollabActiveSessionId => _workshopCollabActiveSessionId;

  /// Nom de l'acteur IA en train d'intervenir (persona, lentille ou Facilitateur).
  String get workshopCollabActiveActorName => _workshopCollabActiveActorName;

  /// Rôle ou catégorie de l'acteur IA en train d'intervenir.
  String get workshopCollabActiveActorRole => _workshopCollabActiveActorRole;

  /// Étape en cours (1-indexée).
  int get workshopCollabCurrentStep => _workshopCollabCurrentStep;

  /// Nombre total d'étapes prévues pour la passe courante.
  int get workshopCollabTotalSteps => _workshopCollabTotalSteps;

  /// Index léger en mémoire de toutes les sessions locales `.local/`.
  List<WorkshopCollabSessionIndexEntry> get workshopCollabIndex =>
      _workshopCollabIndex;

  /// Cache en mémoire des sessions collaboratives déjà chargées.
  Map<String, WorkshopCollabSession> get workshopCollabSessionsCache =>
      Map<String, WorkshopCollabSession>.unmodifiable(
        _workshopCollabSessionsCache,
      );

  /// Personas et lentilles personnalisés locaux partagés sur la machine.
  WorkshopCollabCustomPresets get workshopCollabCustomPresets =>
      _workshopCollabCustomPresets;

  /// Entrées d'index filtrées pour un [scopeKey] donné (plus récentes d'abord).
  List<WorkshopCollabSessionIndexEntry> workshopCollabSessionsForScope(
    String scopeKey,
  ) => List<WorkshopCollabSessionIndexEntry>.unmodifiable(
    _workshopCollabIndex.where((e) => e.scopeKey == scopeKey),
  );

  /// Nombre de sessions locales enregistrées pour [scopeKey].
  int workshopCollabSessionCountForScope(String scopeKey) {
    var count = 0;
    for (final entry in _workshopCollabIndex) {
      if (entry.scopeKey == scopeKey) count++;
    }
    return count;
  }

  /// Charge une session complète depuis `.local/` (ou depuis le cache mémoire).
  Future<WorkshopCollabSession?> loadWorkshopCollabSession(
    String sessionId,
  ) async {
    final cached = _workshopCollabSessionsCache[sessionId];
    if (cached != null) return cached;
    final loaded = await _localWorkshopCollabStore.loadSession(sessionId);
    if (loaded != null) {
      _workshopCollabSessionsCache[sessionId] = loaded;
    }
    return loaded;
  }

  /// Retourne une session déjà en cache mémoire, le cas échéant.
  WorkshopCollabSession? cachedWorkshopCollabSession(String sessionId) =>
      _workshopCollabSessionsCache[sessionId];

  /// Enregistre les presets personnalisés locaux (personas & lentilles custom).
  Future<void> saveWorkshopCollabCustomPresets(
    WorkshopCollabCustomPresets presets,
  ) async {
    _workshopCollabCustomPresets = presets;
    notifyListeners();
    try {
      await _trackSave(
        'collab_presets',
        'Participants et lentilles personnalisés',
        () => _localWorkshopCollabStore.saveCustomPresets(
          _workshopCollabCustomPresets,
        ),
      );
    } catch (_) {
      // Signalé par [storageSaveFailures] ou [storageLoadFailures].
    }
  }

  /// Ajoute un persona personnalisé local partagé entre Party Mode et Three Amigos.
  Future<void> addCustomCollabParticipant(
    ThreeAmigosParticipant participant,
  ) async {
    final clean = participant.copyWith(isCustom: true);
    final next = _workshopCollabCustomPresets.copyWith(
      customParticipants: <ThreeAmigosParticipant>[
        for (final p in _workshopCollabCustomPresets.customParticipants)
          if (p.id != clean.id) p,
        clean,
      ],
    );
    await saveWorkshopCollabCustomPresets(next);
  }

  /// Ajoute une lentille d'élicitation personnalisée locale.
  Future<void> addCustomElicitationLens(ElicitationLens lens) async {
    final clean = lens.copyWith(isCustom: true);
    final next = _workshopCollabCustomPresets.copyWith(
      customLenses: <ElicitationLens>[
        for (final l in _workshopCollabCustomPresets.customLenses)
          if (l.id != clean.id) l,
        clean,
      ],
    );
    await saveWorkshopCollabCustomPresets(next);
  }

  /// Supprime une session locale par son identifiant [sessionId].
  Future<void> deleteWorkshopCollabSession(String sessionId) async {
    _workshopCollabSessionsCache.remove(sessionId);
    _saveFailures.remove('collab_session:$sessionId');
    try {
      _workshopCollabIndex = await _localWorkshopCollabStore.deleteSession(
        sessionId,
      );
    } catch (_) {
      _workshopCollabIndex = List<WorkshopCollabSessionIndexEntry>.unmodifiable(
        _workshopCollabIndex.where((e) => e.id != sessionId),
      );
    }
    notifyListeners();
  }

  /// Supprime toutes les sessions locales rattachées à [scopeKey].
  Future<void> clearWorkshopCollabScope(String scopeKey) async {
    for (final session in _workshopCollabSessionsCache.values) {
      if (session.scopeKey == scopeKey) {
        _saveFailures.remove('collab_session:${session.id}');
      }
    }
    _workshopCollabSessionsCache.removeWhere((_, s) => s.scopeKey == scopeKey);
    try {
      _workshopCollabIndex = await _localWorkshopCollabStore.clearScope(
        scopeKey,
      );
    } catch (_) {
      _workshopCollabIndex = List<WorkshopCollabSessionIndexEntry>.unmodifiable(
        _workshopCollabIndex.where((e) => e.scopeKey != scopeKey),
      );
    }
    notifyListeners();
  }

  Future<WorkshopCollabSession> _persistWorkshopCollabSession(
    WorkshopCollabSession session,
  ) async {
    _workshopCollabSessionsCache[session.id] = session;
    try {
      _workshopCollabIndex = await _trackSave(
        'collab_session:${session.id}',
        'Session d’atelier « ${session.workshopTitle} »',
        () => _localWorkshopCollabStore.saveSession(
          _workshopCollabSessionsCache[session.id] ?? session,
        ),
      );
    } catch (_) {
      final updatedEntry = session.toIndexEntry();
      _workshopCollabIndex = List<WorkshopCollabSessionIndexEntry>.unmodifiable(
        <WorkshopCollabSessionIndexEntry>[
          updatedEntry,
          for (final item in _workshopCollabIndex)
            if (item.id != session.id) item,
        ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
      );
    }
    notifyListeners();
    return session;
  }

  /// Marque les [actionIds] comme appliqués après handoff vers l'agent natif.
  Future<WorkshopCollabSession?> markWorkshopCollabActionsApplied({
    required String sessionId,
    required Set<String> actionIds,
  }) async {
    final existing = await loadWorkshopCollabSession(sessionId);
    if (existing == null) return null;
    final updated = existing.copyWith(
      appliedActionIds: <String>{...existing.appliedActionIds, ...actionIds},
      lastAppliedAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    return _persistWorkshopCollabSession(updated);
  }

  /// Enregistre ou efface une justification de rejet pour une action donnée.
  Future<WorkshopCollabSession?> setWorkshopCollabDismissedReason({
    required String sessionId,
    required String actionId,
    required String reason,
  }) async {
    final existing = await loadWorkshopCollabSession(sessionId);
    if (existing == null) return null;
    final nextMap = Map<String, String>.from(existing.dismissedActionReasons);
    final trimmed = reason.trim();
    if (trimmed.isEmpty) {
      nextMap.remove(actionId);
    } else {
      nextMap[actionId] = trimmed;
    }
    final updated = existing.copyWith(
      dismissedActionReasons: nextMap,
      updatedAt: DateTime.now().toUtc(),
    );
    return _persistWorkshopCollabSession(updated);
  }

  /// Lance une nouvelle session **Party Mode** (table ronde 2..N personas +
  /// Facilitateur) sur l'atelier [target], avec lentilles optionnelles.
  Future<WorkshopCollabSession?> runWorkshopPartyMode({
    required WorkshopCollabTarget target,
    required List<ThreeAmigosParticipant> participants,
    List<ElicitationLens> lenses = const <ElicitationLens>[],
    int roundsCount = 1,
    String goalNotes = '',
    bool allowInteractiveQuestions = true,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    if (_isSending || participants.isEmpty) return null;
    final effectiveRoots =
        codebaseRoots ??
        target.codebaseRootsResolver?.call() ??
        const <CodebaseSourceRoot>[];
    final validLabels = <String>[
      for (final root in effectiveRoots)
        if (root.existsOnDisk) root.label,
    ];
    final clampedRounds = roundsCount.clamp(1, 3);
    final now = DateTime.now().toUtc();
    final initial = WorkshopCollabSession(
      id: 'collab_${shortid.generate()}',
      scopeKey: target.scopeKey,
      workshopKind: target.workshopKind,
      workshopTitle: target.title,
      mode: WorkshopCollabMode.partyMode,
      participants: participants,
      lenses: lenses,
      roundsCount: clampedRounds,
      goalNotes: goalNotes.trim(),
      allowInteractiveQuestions: allowInteractiveQuestions,
      codebaseLabels: validLabels,
      createdAt: now,
      updatedAt: now,
    );
    await _persistWorkshopCollabSession(initial);

    return _executeWorkshopPartyRounds(
      target: target,
      session: initial,
      participantsForRound: participants,
      startRound: 1,
      endRound: clampedRounds,
      codebaseRoots: effectiveRoots,
    );
  }

  /// Lance une passe d'**Advanced Elicitation** par lentille(s) sur [target].
  ///
  /// Si [appendToSessionId] est renseigné, enchaîne la ou les nouvelles
  /// lentilles sur la session existante en cumulant les constats et actions.
  Future<WorkshopCollabSession?> runWorkshopElicitation({
    required WorkshopCollabTarget target,
    required List<ElicitationLens> lenses,
    String focusNotes = '',
    bool allowInteractiveQuestions = true,
    List<CodebaseSourceRoot>? codebaseRoots,
    String? appendToSessionId,
  }) async {
    if (_isSending || lenses.isEmpty) return null;
    final effectiveRoots =
        codebaseRoots ??
        target.codebaseRootsResolver?.call() ??
        const <CodebaseSourceRoot>[];
    final validLabels = <String>[
      for (final root in effectiveRoots)
        if (root.existsOnDisk) root.label,
    ];
    final now = DateTime.now().toUtc();

    WorkshopCollabSession session;
    if (appendToSessionId != null) {
      final existing = await loadWorkshopCollabSession(appendToSessionId);
      if (existing != null) {
        final mergedLenses = <ElicitationLens>[
          ...existing.lenses,
          for (final l in lenses)
            if (existing.lenses.every((e) => e.id != l.id)) l,
        ];
        final mergedLabels = <String>[
          ...existing.codebaseLabels,
          for (final lbl in validLabels)
            if (!existing.codebaseLabels.contains(lbl)) lbl,
        ];
        session = existing.copyWith(
          lenses: mergedLenses,
          codebaseLabels: mergedLabels,
          clearPause: true,
          updatedAt: now,
        );
      } else {
        session = WorkshopCollabSession(
          id: 'collab_${shortid.generate()}',
          scopeKey: target.scopeKey,
          workshopKind: target.workshopKind,
          workshopTitle: target.title,
          mode: WorkshopCollabMode.elicitation,
          lenses: lenses,
          goalNotes: focusNotes.trim(),
          allowInteractiveQuestions: allowInteractiveQuestions,
          codebaseLabels: validLabels,
          createdAt: now,
          updatedAt: now,
        );
      }
    } else {
      session = WorkshopCollabSession(
        id: 'collab_${shortid.generate()}',
        scopeKey: target.scopeKey,
        workshopKind: target.workshopKind,
        workshopTitle: target.title,
        mode: WorkshopCollabMode.elicitation,
        lenses: lenses,
        goalNotes: focusNotes.trim(),
        allowInteractiveQuestions: allowInteractiveQuestions,
        codebaseLabels: validLabels,
        createdAt: now,
        updatedAt: now,
      );
    }
    await _persistWorkshopCollabSession(session);

    return _executeWorkshopElicitationPass(
      target: target,
      session: session,
      lensesForPass: lenses,
      focusNotes: focusNotes.trim(),
      codebaseRoots: effectiveRoots,
    );
  }

  /// Injecte une précision humaine dans [sessionId] puis relance un tour de
  /// Party Mode (ou une passe d'approfondissement en Élicitation).
  Future<WorkshopCollabSession?> continueWorkshopCollab({
    required WorkshopCollabTarget target,
    required String sessionId,
    required String humanNote,
    List<ThreeAmigosParticipant>? participants,
    List<ElicitationLens>? lenses,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    if (_isSending) return null;
    final trimmed = humanNote.trim();
    if (trimmed.isEmpty) return null;
    final existing = await loadWorkshopCollabSession(sessionId);
    if (existing == null) return null;

    final effectiveRoots =
        codebaseRoots ??
        target.codebaseRootsResolver?.call() ??
        const <CodebaseSourceRoot>[];
    final nextRound = existing.latestRoundNumber + 1;
    final now = DateTime.now().toUtc();
    final humanTurn = ThreeAmigosTurn(
      id: 'collabturn_${shortid.generate()}',
      roundNumber: nextRound,
      participantId: 'human',
      participantName: 'Précision utilisateur',
      participantRole: 'Participant humain',
      iconId: 'human',
      isHumanNote: true,
      message: trimmed,
      timestamp: now,
    );
    final dismissedTurns = <ThreeAmigosTurn>[
      for (final t in existing.turns)
        if (t.hasPendingAskUser) t.copyWith(askUserDismissed: true) else t,
    ];

    if (existing.mode == WorkshopCollabMode.elicitation) {
      final passLenses = (lenses != null && lenses.isNotEmpty)
          ? lenses
          : (existing.lenses.isNotEmpty
                ? existing.lenses
                : <ElicitationLens>[ElicitationCatalog.defaultLenses.first]);
      final updated = existing.copyWith(
        turns: <ThreeAmigosTurn>[...dismissedTurns, humanTurn],
        clearPause: true,
        updatedAt: now,
      );
      await _persistWorkshopCollabSession(updated);
      return _executeWorkshopElicitationPass(
        target: target,
        session: updated,
        lensesForPass: passLenses,
        focusNotes: trimmed,
        codebaseRoots: effectiveRoots,
      );
    }

    final effectiveParticipants =
        (participants != null && participants.isNotEmpty)
        ? participants
        : existing.participants;
    final updated = existing.copyWith(
      participants: effectiveParticipants,
      roundsCount: nextRound,
      turns: <ThreeAmigosTurn>[...dismissedTurns, humanTurn],
      clearPause: true,
      updatedAt: now,
    );
    await _persistWorkshopCollabSession(updated);
    return _executeWorkshopPartyRounds(
      target: target,
      session: updated,
      participantsForRound: effectiveParticipants,
      startRound: nextRound,
      endRound: nextRound,
      codebaseRoots: effectiveRoots,
    );
  }

  /// Soumet les réponses d'un `VibeAskUserCard` dans [sessionId] et reprend
  /// exactement où la session était en pause.
  Future<WorkshopCollabSession?> submitWorkshopCollabAskUserAnswers({
    required WorkshopCollabTarget target,
    required String sessionId,
    required String turnId,
    required Map<String, Object?> answers,
    bool usedDefaults = false,
    bool askMore = false,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) => _resolveWorkshopCollabAskUser(
    target: target,
    sessionId: sessionId,
    turnId: turnId,
    answers: answers,
    dismissed: false,
    usedDefaults: usedDefaults,
    askMore: askMore,
    codebaseRoots: codebaseRoots,
  );

  /// Ignore un `VibeAskUserCard` en appliquant ses valeurs par défaut puis reprend.
  Future<WorkshopCollabSession?> skipWorkshopCollabAskUser({
    required WorkshopCollabTarget target,
    required String sessionId,
    required String turnId,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    final existing = await loadWorkshopCollabSession(sessionId);
    final turn = existing?.turns.where((t) => t.id == turnId).firstOrNull;
    final askUser = turn?.askUser;
    if (existing == null || turn == null || askUser == null) return null;
    return _resolveWorkshopCollabAskUser(
      target: target,
      sessionId: sessionId,
      turnId: turnId,
      answers: askUser.defaultAnswers(),
      dismissed: true,
      usedDefaults: true,
      askMore: false,
      codebaseRoots: codebaseRoots,
    );
  }

  /// Escalade une séance d'Advanced Elicitation en **Party Mode** pré-rempli
  /// avec les constats prioritaires.
  Future<WorkshopCollabSession?> escalateElicitationToPartyMode({
    required WorkshopCollabTarget target,
    required String elicitationSessionId,
    required List<ThreeAmigosParticipant> participants,
    int roundsCount = 1,
    bool allowInteractiveQuestions = true,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    final elicitation = await loadWorkshopCollabSession(elicitationSessionId);
    if (elicitation == null) return null;
    final escalationNotes = WorkshopCollabAiEngine.buildEscalationGoalNotes(
      elicitation,
    );
    return runWorkshopPartyMode(
      target: target,
      participants: participants,
      lenses: elicitation.lenses,
      roundsCount: roundsCount,
      goalNotes: escalationNotes,
      allowInteractiveQuestions: allowInteractiveQuestions,
      codebaseRoots: codebaseRoots,
    );
  }

  Future<WorkshopCollabSession?> _resolveWorkshopCollabAskUser({
    required WorkshopCollabTarget target,
    required String sessionId,
    required String turnId,
    required Map<String, Object?> answers,
    required bool dismissed,
    required bool usedDefaults,
    required bool askMore,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    if (_isSending) return null;
    final existing = await loadWorkshopCollabSession(sessionId);
    if (existing == null) return null;
    final turnIdx = existing.turns.indexWhere((t) => t.id == turnId);
    if (turnIdx < 0) return null;
    final targetTurn = existing.turns[turnIdx];
    final askUser = targetTurn.askUser;
    if (askUser == null) return null;

    final now = DateTime.now().toUtc();
    final formattedSummary = askUser.formatDisplaySummary(
      answers,
      usedDefaults: usedDefaults,
    );
    final header = dismissed
        ? 'Valeurs par défaut appliquées (${targetTurn.participantName}) :'
        : 'Réponses enregistrées (${targetTurn.participantName}) :';
    final rawSummary = '$header\n$formattedSummary';
    final promptSummary = _buildAskUserPromptInput(rawSummary, answers);
    final humanTurnMessage = askMore
        ? '$promptSummary\n(+ questions complémentaires demandées)'
        : promptSummary;

    final updatedTarget = targetTurn.copyWith(
      askUserAnswers: answers,
      askUserDismissed: dismissed,
      askUserUsedDefaults: usedDefaults,
      askUserRequestedMore: askMore,
    );
    final updatedTurns = List<ThreeAmigosTurn>.from(existing.turns)
      ..[turnIdx] = updatedTarget
      ..add(
        ThreeAmigosTurn(
          id: 'collabturn_${shortid.generate()}',
          roundNumber: targetTurn.roundNumber,
          participantId: 'human',
          participantName: dismissed
              ? 'Valeurs par défaut'
              : 'Réponses utilisateur',
          participantRole: 'Arbitrage humain',
          iconId: 'human',
          isHumanNote: true,
          message: humanTurnMessage,
          timestamp: now,
        ),
      );
    final updated = existing.copyWith(
      turns: updatedTurns,
      clearPause: true,
      updatedAt: now,
    );
    await _persistWorkshopCollabSession(updated);

    final effectiveRoots =
        codebaseRoots ??
        target.codebaseRootsResolver?.call() ??
        const <CodebaseSourceRoot>[];

    if (existing.mode == WorkshopCollabMode.elicitation) {
      final passLenses = existing.lenses.isNotEmpty
          ? existing.lenses
          : <ElicitationLens>[ElicitationCatalog.defaultLenses.first];
      return _executeWorkshopElicitationPass(
        target: target,
        session: updated,
        lensesForPass: passLenses,
        focusNotes: humanTurnMessage,
        codebaseRoots: effectiveRoots,
        afterAskUserReply: !askMore,
      );
    }

    if (targetTurn.isSynthesis) {
      return _executeWorkshopPartyRounds(
        target: target,
        session: updated,
        participantsForRound: existing.participants,
        startRound: targetTurn.roundNumber,
        endRound: targetTurn.roundNumber,
        skipParticipants: true,
        afterAskUserReply: !askMore,
        forceFollowUpQuestions: askMore,
        codebaseRoots: effectiveRoots,
      );
    }

    final pausedRound = existing.pausedAtRound ?? targetTurn.roundNumber;
    final rawIdx =
        existing.pausedAtParticipantIndex ??
        existing.participants.indexWhere(
          (p) => p.id == targetTurn.participantId,
        );
    final pausedIdx = rawIdx < 0 ? 0 : rawIdx;
    final endRound = existing.roundsCount < pausedRound
        ? pausedRound
        : existing.roundsCount;

    if (askMore) {
      return _executeWorkshopPartyRounds(
        target: target,
        session: updated,
        participantsForRound: existing.participants,
        startRound: pausedRound,
        endRound: endRound,
        startParticipantIndex: pausedIdx.clamp(
          0,
          existing.participants.length - 1,
        ),
        forceFollowUpQuestions: true,
        codebaseRoots: effectiveRoots,
      );
    }
    if (pausedIdx + 1 < existing.participants.length) {
      return _executeWorkshopPartyRounds(
        target: target,
        session: updated,
        participantsForRound: existing.participants,
        startRound: pausedRound,
        endRound: endRound,
        startParticipantIndex: pausedIdx + 1,
        codebaseRoots: effectiveRoots,
      );
    }
    if (pausedRound < endRound) {
      return _executeWorkshopPartyRounds(
        target: target,
        session: updated,
        participantsForRound: existing.participants,
        startRound: pausedRound + 1,
        endRound: endRound,
        startParticipantIndex: 0,
        codebaseRoots: effectiveRoots,
      );
    }
    return _executeWorkshopPartyRounds(
      target: target,
      session: updated,
      participantsForRound: existing.participants,
      startRound: pausedRound,
      endRound: endRound,
      skipParticipants: true,
      codebaseRoots: effectiveRoots,
    );
  }

  VibeAppToolRegistry _buildReadOnlyCollabRegistry({
    required Set<String> allowedReadTools,
    required List<CodebaseSourceRoot> validCodebaseRoots,
  }) {
    if (_customToolRegistry != null) return _customToolRegistry;
    return SpecForgeToolRegistry.build(
      readProject: () => _project,
      readCompanyGlossary: () => _companyGlossary,
      readGlossaryGovernance: () => _glossaryGovernance,
      readDomainCatalog: () => _domainCatalog,
      readModelPreferences: () => _modelPreferences,
      readAdrCatalog: () => _adrCatalog,
      readRunCatalog: () => _runCatalog,
      readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
      readWorkshopCollabIndex: () => _workshopCollabIndex,
      readWorkshopCollabCache: () => _workshopCollabSessionsCache,
      codebaseRoots: validCodebaseRoots,
      onUpdateProject: (_) async {},
      onNavigateStage: (_) async {},
      toolNames: allowedReadTools,
    );
  }

  Future<WorkshopCollabSession?> _executeWorkshopPartyRounds({
    required WorkshopCollabTarget target,
    required WorkshopCollabSession session,
    required List<ThreeAmigosParticipant> participantsForRound,
    required int startRound,
    required int endRound,
    int startParticipantIndex = 0,
    bool skipParticipants = false,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
  }) async {
    final totalSteps = skipParticipants
        ? 1
        : ((participantsForRound.length - startParticipantIndex).clamp(
                0,
                participantsForRound.length,
              ) +
              (endRound - startRound).clamp(0, 10) *
                  participantsForRound.length +
              1);

    final inspection = target.contextInspectionBuilder();
    final validCodebaseRoots = codebaseRoots
        .where((r) => r.existsOnDisk)
        .toList(growable: false);
    final allReadTools = WorkshopCollabAiEngine.readOnlyToolsFor(
      inspection: inspection,
      hasActiveProject: _project != null,
      allowCodebaseTools: validCodebaseRoots.isNotEmpty,
      codebaseRoots: validCodebaseRoots,
    );
    final registry = _buildReadOnlyCollabRegistry(
      allowedReadTools: allReadTools,
      validCodebaseRoots: validCodebaseRoots,
    );

    var working = session;
    var currentStep = 0;

    _beginWorkshopCollabRun(
      sessionId: session.id,
      totalSteps: totalSteps,
      initialStatus: 'Démarrage du Party Mode (${target.title})…',
    );

    try {
      if (!skipParticipants) {
        for (var round = startRound; round <= endRound; round++) {
          final firstIdx = round == startRound ? startParticipantIndex : 0;
          for (var i = firstIdx; i < participantsForRound.length; i++) {
            if (_stopRequested) return working;
            final participant = participantsForRound[i];
            final isFirstStep = round == startRound && i == firstIdx;
            final isForceForStep = forceFollowUpQuestions && isFirstStep;
            final isAfterReplyForStep = afterAskUserReply && isFirstStep;

            currentStep++;
            _updateWorkshopCollabProgress(
              step: currentStep,
              actorName: participant.name,
              actorRole: participant.role,
              status:
                  'Tour $round/$endRound · ${participant.name} ($currentStep/$totalSteps)…',
            );

            final hasCodebaseForTurn =
                validCodebaseRoots.isNotEmpty &&
                ThreeAmigosAiAgent.participantHasCodebaseAccess(participant);
            final participantTools = WorkshopCollabAiEngine.readOnlyToolsFor(
              inspection: inspection,
              hasActiveProject: _project != null,
              allowCodebaseTools: hasCodebaseForTurn,
              codebaseRoots: validCodebaseRoots,
            );

            final prompt = WorkshopCollabAiEngine.buildPartyParticipantTurnPrompt(
              target: target,
              inspection: inspection,
              participant: participant,
              allParticipants: participantsForRound,
              activeLenses: working.lenses,
              roundNumber: round,
              totalRounds: endRound,
              participantPosition: i + 1,
              previousTurns: working.turns,
              goalNotes: working.goalNotes,
              codebaseRoots: validCodebaseRoots,
              allowInteractiveQuestions: working.allowInteractiveQuestions,
              afterAskUserReply: isAfterReplyForStep,
              forceFollowUpQuestions: isForceForStep,
            );
            final systemInstruction =
                WorkshopCollabAiEngine.buildPartyParticipantSystemInstruction(
                  participant: participant,
                  target: target,
                  activeLenses: working.lenses,
                  prism: _prism,
                  codebaseRoots: validCodebaseRoots,
                );

            final response = await _runSingleCollabAgentStep(
              prompt: prompt,
              systemInstruction: systemInstruction,
              staticGuide: WorkshopCollabAiEngine.staticGuideForTools(
                participantTools,
              ),
              registry: registry,
              allowedTools: participantTools,
              contextScopeKey: 'collab:${target.scopeKey}:${participant.id}',
              contextTitle: 'Party Mode · ${participant.name}',
              patchStatus: 'Structuration des points de ${participant.name}…',
              errorLabel: participant.name,
              maxToolRounds: hasCodebaseForTurn
                  ? SpecForgeController.maxCodebaseToolRounds
                  : SpecForgeController.maxToolRounds,
            );
            if (_stopRequested || response == null) return working;

            final draft = WorkshopCollabAiEngine.parseParticipantResponse(
              response,
            );
            final effectiveAskUser =
                (draft.askUser != null &&
                    draft.askUser!.questions.isNotEmpty &&
                    (working.allowInteractiveQuestions || isForceForStep))
                ? draft.askUser
                : null;
            final turn = ThreeAmigosTurn(
              id: 'collabturn_${shortid.generate()}',
              roundNumber: round,
              participantId: participant.id,
              participantName: participant.name,
              participantRole: participant.role,
              iconId: participant.iconId,
              message: draft.message,
              keyPoints: draft.keyPoints,
              openQuestions: draft.openQuestions,
              risksIdentified: draft.risksIdentified,
              askUser: effectiveAskUser,
              usage: _consumeActiveTurnUsage(),
              timestamp: DateTime.now().toUtc(),
            );
            working = working.copyWith(
              turns: <ThreeAmigosTurn>[...working.turns, turn],
              pausedAtRound: effectiveAskUser != null ? round : null,
              pausedAtParticipantIndex: effectiveAskUser != null ? i : null,
              clearPause: effectiveAskUser == null,
              updatedAt: DateTime.now().toUtc(),
            );
            await _persistWorkshopCollabSession(working);
            if (effectiveAskUser != null) return working;
          }
        }
      }

      if (_stopRequested) return working;

      // Tour final : synthèse Facilitateur avec actions cochables.
      currentStep++;
      final isForceSynth = skipParticipants && forceFollowUpQuestions;
      final isAfterReplySynth = skipParticipants && afterAskUserReply;
      _updateWorkshopCollabProgress(
        step: currentStep,
        actorName: 'Facilitateur Party Mode',
        actorRole: 'Synthèse & Plan d’actions',
        status: 'Synthèse Facilitateur ($currentStep/$totalSteps)…',
      );

      final synthTools = WorkshopCollabAiEngine.readOnlyToolsFor(
        inspection: inspection,
        hasActiveProject: _project != null,
        allowCodebaseTools: false,
      );
      final synthPrompt = WorkshopCollabAiEngine.buildPartySynthesisTurnPrompt(
        target: target,
        inspection: inspection,
        allParticipants: participantsForRound,
        activeLenses: working.lenses,
        allTurns: working.turns,
        goalNotes: working.goalNotes,
        allowInteractiveQuestions: working.allowInteractiveQuestions,
        afterAskUserReply: isAfterReplySynth,
        forceFollowUpQuestions: isForceSynth,
      );
      final synthSystem =
          WorkshopCollabAiEngine.buildPartySynthesisSystemInstruction(
            target: target,
            activeLenses: working.lenses,
            prism: _prism,
          );

      final synthResponse = await _runSingleCollabAgentStep(
        prompt: synthPrompt,
        systemInstruction: synthSystem,
        staticGuide: WorkshopCollabAiEngine.staticGuideForTools(synthTools),
        registry: registry,
        allowedTools: synthTools,
        contextScopeKey: 'collab:${target.scopeKey}:facilitator',
        contextTitle: 'Party Mode · Facilitateur',
        patchStatus: 'Consolidation des actions applicables…',
        errorLabel: 'Facilitateur',
      );
      if (_stopRequested || synthResponse == null) return working;

      final parsed = WorkshopCollabAiEngine.parseSynthesisResponse(
        synthResponse,
      );
      final effectiveSynthAskUser =
          (parsed.askUser != null &&
              parsed.askUser!.questions.isNotEmpty &&
              (working.allowInteractiveQuestions || isForceSynth))
          ? parsed.askUser
          : null;
      final synthTurn = ThreeAmigosTurn(
        id: 'collabturn_${shortid.generate()}',
        roundNumber: endRound,
        participantId: 'facilitator',
        participantName: 'Facilitateur Party Mode',
        participantRole: effectiveSynthAskUser != null
            ? 'Questions d’arbitrage'
            : 'Synthèse consolidée',
        iconId: 'facilitator',
        isSynthesis: true,
        message: parsed.message,
        keyPoints: parsed.synthesis.decisions,
        risksIdentified: parsed.synthesis.risks,
        openQuestions: parsed.synthesis.openQuestions,
        askUser: effectiveSynthAskUser,
        usage: _consumeActiveTurnUsage(),
        timestamp: DateTime.now().toUtc(),
      );
      working = working.copyWith(
        turns: <ThreeAmigosTurn>[...working.turns, synthTurn],
        synthesis: parsed.synthesis.hasContent
            ? parsed.synthesis
            : working.synthesis,
        clearPause: true,
        updatedAt: DateTime.now().toUtc(),
      );
      return await _persistWorkshopCollabSession(working);
    } finally {
      _endWorkshopCollabRun();
    }
  }

  Future<WorkshopCollabSession?> _executeWorkshopElicitationPass({
    required WorkshopCollabTarget target,
    required WorkshopCollabSession session,
    required List<ElicitationLens> lensesForPass,
    required String focusNotes,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
    bool afterAskUserReply = false,
  }) async {
    final inspection = target.contextInspectionBuilder();
    final validCodebaseRoots = codebaseRoots
        .where((r) => r.existsOnDisk)
        .toList(growable: false);
    final allowedTools = WorkshopCollabAiEngine.readOnlyToolsFor(
      inspection: inspection,
      hasActiveProject: _project != null,
      allowCodebaseTools: validCodebaseRoots.isNotEmpty,
      codebaseRoots: validCodebaseRoots,
    );
    final registry = _buildReadOnlyCollabRegistry(
      allowedReadTools: allowedTools,
      validCodebaseRoots: validCodebaseRoots,
    );

    final lensNames = lensesForPass.map((l) => l.shortLabel).join(' + ');
    _beginWorkshopCollabRun(
      sessionId: session.id,
      totalSteps: 1,
      initialStatus: 'Élicitation avancée ($lensNames)…',
    );
    _updateWorkshopCollabProgress(
      step: 1,
      actorName: lensNames,
      actorRole: 'Advanced Elicitation',
      status: 'Analyse $lensNames sur « ${target.title} »…',
    );

    try {
      final prompt = WorkshopCollabAiEngine.buildElicitationTurnPrompt(
        target: target,
        inspection: inspection,
        lenses: lensesForPass,
        focusNotes: focusNotes,
        previousTurns: session.turns,
        previousSynthesis: session.synthesis,
        codebaseRoots: validCodebaseRoots,
        allowInteractiveQuestions: session.allowInteractiveQuestions,
        afterAskUserReply: afterAskUserReply,
      );
      final systemInstruction =
          WorkshopCollabAiEngine.buildElicitationSystemInstruction(
            target: target,
            lenses: lensesForPass,
            prism: _prism,
            codebaseRoots: validCodebaseRoots,
          );

      final response = await _runSingleCollabAgentStep(
        prompt: prompt,
        systemInstruction: systemInstruction,
        staticGuide: WorkshopCollabAiEngine.staticGuideForTools(allowedTools),
        registry: registry,
        allowedTools: allowedTools,
        contextScopeKey:
            'collab:${target.scopeKey}:elicitation:${lensesForPass.first.id}',
        contextTitle: 'Élicitation · $lensNames',
        patchStatus: 'Consolidation des constats et actions…',
        errorLabel: lensNames,
        maxToolRounds: validCodebaseRoots.isNotEmpty
            ? SpecForgeController.maxCodebaseToolRounds
            : SpecForgeController.maxToolRounds,
      );
      if (_stopRequested || response == null) return session;

      final draft = WorkshopCollabAiEngine.parseElicitationResponse(
        response,
        activeLenses: lensesForPass,
      );
      final effectiveAskUser =
          (draft.askUser != null &&
              draft.askUser!.questions.isNotEmpty &&
              session.allowInteractiveQuestions)
          ? draft.askUser
          : null;
      final nextRound = session.latestRoundNumber + 1;
      final turn = ThreeAmigosTurn(
        id: 'collabturn_${shortid.generate()}',
        roundNumber: nextRound,
        participantId: 'lens_${lensesForPass.first.id}',
        participantName: lensNames,
        participantRole: 'Advanced Elicitation',
        iconId: lensesForPass.first.iconId,
        isSynthesis: true,
        message: draft.message,
        keyPoints: draft.keyPoints,
        risksIdentified: draft.risksIdentified,
        openQuestions: draft.openQuestions,
        askUser: effectiveAskUser,
        usage: _consumeActiveTurnUsage(),
        timestamp: DateTime.now().toUtc(),
      );
      final mergedSynthesis = WorkshopCollabAiEngine.mergeSyntheses(
        session.synthesis,
        draft.synthesis,
      );
      final updated = session.copyWith(
        turns: <ThreeAmigosTurn>[...session.turns, turn],
        synthesis: mergedSynthesis,
        clearPause: true,
        updatedAt: DateTime.now().toUtc(),
      );
      return await _persistWorkshopCollabSession(updated);
    } finally {
      _endWorkshopCollabRun();
    }
  }

  void _beginWorkshopCollabRun({
    required String sessionId,
    required int totalSteps,
    required String initialStatus,
  }) {
    _isSending = true;
    _sendingWorkshopCollab = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _workshopCollabActiveSessionId = sessionId;
    _workshopCollabActiveActorName = '';
    _workshopCollabActiveActorRole = '';
    _workshopCollabCurrentStep = 0;
    _workshopCollabTotalSteps = totalSteps;
    _streamingMessage = null;
    _streamingStatus = initialStatus;
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();
  }

  void _updateWorkshopCollabProgress({
    required int step,
    required String actorName,
    required String actorRole,
    required String status,
  }) {
    _workshopCollabCurrentStep = step;
    _workshopCollabActiveActorName = actorName;
    _workshopCollabActiveActorRole = actorRole;
    _streamingMessage = null;
    _streamingStatus = status;
    _streamingToolTraces = const <VibeToolTrace>[];
    _activeTurnUsage = null;
    notifyListeners();
  }

  void _endWorkshopCollabRun() {
    _activeStreamSubscription = null;
    _activeStreamCompleter = null;
    _stopRequested = false;
    _activeTurnUsage = null;
    _isSending = false;
    _sendingWorkshopCollab = false;
    _workshopCollabActiveSessionId = null;
    _workshopCollabActiveActorName = '';
    _workshopCollabActiveActorRole = '';
    _workshopCollabCurrentStep = 0;
    _workshopCollabTotalSteps = 0;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = '';
    _streamingToolTraces = const <VibeToolTrace>[];
    notifyListeners();
  }

  Future<SpecAgentResponse?> _runSingleCollabAgentStep({
    required String prompt,
    required String systemInstruction,
    required String staticGuide,
    required VibeAppToolRegistry registry,
    required Set<String> allowedTools,
    required String contextScopeKey,
    required String contextTitle,
    required String patchStatus,
    required String errorLabel,
    int maxToolRounds = SpecForgeController.maxToolRounds,
  }) async {
    var currentPrompt = prompt;
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];

    for (
      var attempt = 0;
      attempt < SpecForgeController.maxRecoveryAttempts;
      attempt++
    ) {
      if (_stopRequested) return null;
      if (attempt > 0) {
        _streamingMessage = null;
        _streamingStatus =
            'Reprise automatique $errorLabel (${attempt + 1}/${SpecForgeController.maxRecoveryAttempts})…';
        notifyListeners();
      }
      final parser = SpecStreamParser();
      try {
        final response = await _streamAgentResponse(
          parser: parser,
          stage: SpecForgeStage.specifications,
          prompt: currentPrompt,
          attachments: const <VibeChatAttachment>[],
          registry: registry,
          toolTraces: turnToolTraces,
          patchStatus: patchStatus,
          systemInstructionOverride: systemInstruction,
          staticGuideOverride: staticGuide,
          allowedToolNames: allowedTools,
          contextScopeKey: contextScopeKey,
          contextTitle: contextTitle,
          maxToolRounds: maxToolRounds,
        );
        return response;
      } catch (error, stack) {
        final cause = _describeErrorCause(error);
        priorCauses.add(
          'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
        );
        saveError(
          '[SpecForge Workshop Collab IA · $errorLabel] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
          stack,
        );
        final isValidationError =
            error is FormatException ||
            error is ArgumentError ||
            error is StateError;
        if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
            isValidationError) {
          currentPrompt =
              '$prompt\n\nERREUR DE FORMAT PRÉCÉDENTE (${priorCauses.last}) : '
              'renvoie EXCLUSIVEMENT un objet JSON valide et complet.';
          continue;
        }
        _lastError = 'Erreur IA ($errorLabel) : $cause';
        return null;
      }
    }
    return null;
  }
}
