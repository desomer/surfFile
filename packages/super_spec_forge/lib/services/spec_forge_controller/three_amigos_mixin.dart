part of '../spec_forge_controller.dart';

/// Atelier multi-agents « Three Amigos » pour les demandes Run & Build.
mixin _SpecForgeThreeAmigosMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin,
        _SpecForgeRunRequestsMixin {
  /// Vrai lorsqu'une discussion multi-agents « Three Amigos » est en cours.
  bool get isRunningThreeAmigos => _isSending && _sendingThreeAmigos;

  /// Identifiant du ticket en cours de session Three Amigos.
  String? get threeAmigosActiveRequestId => _threeAmigosActiveRequestId;

  /// Identifiant de la session Three Amigos en cours d'exécution.
  String? get threeAmigosActiveSessionId => _threeAmigosActiveSessionId;

  /// Périmètre (`run` ou `build`) de la session Three Amigos en cours.
  RequestsBacklogScope? get threeAmigosActiveScope => _threeAmigosActiveScope;

  /// Nom de l'intervenant IA actuellement en train de parler.
  String get threeAmigosActiveParticipantName =>
      _threeAmigosActiveParticipantName;

  /// Rôle de l'intervenant IA actuellement en train de parler.
  String get threeAmigosActiveParticipantRole =>
      _threeAmigosActiveParticipantRole;

  /// Numéro d'étape courante (1-indexé, incluant la synthèse finale).
  int get threeAmigosCurrentStep => _threeAmigosCurrentStep;

  /// Nombre total d'étapes prévues pour la passe en cours.
  int get threeAmigosTotalSteps => _threeAmigosTotalSteps;

  // ===========================================================================
  // Atelier multi-agents « Three Amigos » (Run & Build)
  // ===========================================================================

  Future<ThreeAmigosSession?> _saveThreeAmigosSession({
    required String requestId,
    required RequestsBacklogScope scope,
    required ThreeAmigosSession session,
  }) async {
    final catalog = requestsCatalogFor(scope);
    final req = catalog.requestById(requestId);
    if (req == null) return null;
    final nextSessions = <ThreeAmigosSession>[
      for (final item in req.threeAmigosSessions)
        if (item.id == session.id) session else item,
      if (req.threeAmigosSessionById(session.id) == null) session,
    ];
    final updatedReq = req.copyWith(
      threeAmigosSessions: nextSessions,
      updatedAt: DateTime.now().toUtc(),
    );
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(updatedReq));
    return session;
  }

  /// Lance une nouvelle discussion « Three Amigos » sur le ticket [requestId]
  /// du backlog [scope] en faisant intervenir successivement chaque
  /// [ThreeAmigosParticipant] sélectionné sur [roundsCount] tour(s), puis un
  /// Facilitateur qui produit la proposition de brief [ThreeAmigosBriefProposal].
  Future<ThreeAmigosSession?> runThreeAmigosDiscussion({
    required String requestId,
    required List<ThreeAmigosParticipant> participants,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    int roundsCount = 1,
    String goalNotes = '',
    bool allowInteractiveQuestions = true,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    if (_isSending || participants.isEmpty) return null;
    final req = requestsCatalogFor(scope).requestById(requestId);
    if (req == null) return null;

    final effectiveRoots = codebaseRoots ?? resolveCodebaseRootsForRequest(req);
    final validRootLabels = <String>[
      for (final root in effectiveRoots)
        if (root.existsOnDisk) root.label,
    ];

    final clampedRounds = roundsCount.clamp(1, 3);
    final now = DateTime.now().toUtc();
    final initialSession = ThreeAmigosSession(
      id: 'amigos_${shortid.generate()}',
      participants: participants,
      roundsCount: clampedRounds,
      goalNotes: goalNotes.trim(),
      allowInteractiveQuestions: allowInteractiveQuestions,
      codebaseLabels: validRootLabels,
      createdAt: now,
      updatedAt: now,
    );
    await _saveThreeAmigosSession(
      requestId: requestId,
      scope: scope,
      session: initialSession,
    );

    return _executeThreeAmigosRounds(
      requestId: requestId,
      scope: scope,
      session: initialSession,
      participantsForRound: participants,
      startRound: 1,
      endRound: clampedRounds,
      codebaseRoots: effectiveRoots,
    );
  }

  /// Injecte une précision / réponse humaine dans la session [sessionId] puis
  /// relance un tour de table des intervenants suivi d'une nouvelle synthèse.
  Future<ThreeAmigosSession?> continueThreeAmigosDiscussion({
    required String requestId,
    required String sessionId,
    required String humanNote,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    List<ThreeAmigosParticipant>? participants,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    if (_isSending) return null;
    final trimmed = humanNote.trim();
    if (trimmed.isEmpty) return null;
    final req = requestsCatalogFor(scope).requestById(requestId);
    final existing = req?.threeAmigosSessionById(sessionId);
    if (req == null || existing == null) return null;

    final effectiveRoots = codebaseRoots ?? resolveCodebaseRootsForRequest(req);
    final validRootLabels = <String>[
      for (final root in effectiveRoots)
        if (root.existsOnDisk) root.label,
    ];
    final mergedLabels = <String>[
      ...existing.codebaseLabels,
      for (final label in validRootLabels)
        if (!existing.codebaseLabels.contains(label)) label,
    ];

    final effectiveParticipants =
        (participants != null && participants.isNotEmpty)
        ? participants
        : existing.participants;
    final nextRound = existing.latestRoundNumber + 1;
    final now = DateTime.now().toUtc();
    final humanTurn = ThreeAmigosTurn(
      id: 'amigosturn_${shortid.generate()}',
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
    final updatedSession = existing.copyWith(
      participants: effectiveParticipants,
      roundsCount: nextRound,
      clearPause: true,
      turns: <ThreeAmigosTurn>[...dismissedTurns, humanTurn],
      codebaseLabels: mergedLabels,
      updatedAt: now,
    );
    await _saveThreeAmigosSession(
      requestId: requestId,
      scope: scope,
      session: updatedSession,
    );

    return _executeThreeAmigosRounds(
      requestId: requestId,
      scope: scope,
      session: updatedSession,
      participantsForRound: effectiveParticipants,
      startRound: nextRound,
      endRound: nextRound,
      codebaseRoots: effectiveRoots,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` posé par un
  /// intervenant ou le Facilitateur dans la session Three Amigos [sessionId],
  /// puis reprend la table ronde (ou demande des questions complémentaires si
  /// [askMore] vaut `true`).
  Future<ThreeAmigosSession?> submitThreeAmigosAskUserAnswers({
    required String requestId,
    required String sessionId,
    required String turnId,
    required Map<String, Object?> answers,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    bool usedDefaults = false,
    bool askMore = false,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    return _resolveThreeAmigosAskUser(
      requestId: requestId,
      sessionId: sessionId,
      turnId: turnId,
      scope: scope,
      answers: answers,
      dismissed: false,
      usedDefaults: usedDefaults,
      askMore: askMore,
      codebaseRoots: codebaseRoots,
    );
  }

  /// Ignore un questionnaire `VibeAskUserCard` de la session Three Amigos
  /// [sessionId] en appliquant les valeurs par défaut, puis reprend la table
  /// ronde ou la synthèse.
  Future<ThreeAmigosSession?> skipThreeAmigosAskUser({
    required String requestId,
    required String sessionId,
    required String turnId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    final req = requestsCatalogFor(scope).requestById(requestId);
    final existing = req?.threeAmigosSessionById(sessionId);
    final targetTurn = existing?.turns.where((t) => t.id == turnId).firstOrNull;
    final askUser = targetTurn?.askUser;
    if (req == null ||
        existing == null ||
        targetTurn == null ||
        askUser == null) {
      return null;
    }
    return _resolveThreeAmigosAskUser(
      requestId: requestId,
      sessionId: sessionId,
      turnId: turnId,
      scope: scope,
      answers: askUser.defaultAnswers(),
      dismissed: true,
      usedDefaults: true,
      askMore: false,
      codebaseRoots: codebaseRoots,
    );
  }

  /// Demande explicitement au Facilitateur Three Amigos de consolider les zones
  /// d'ombre restantes sous forme de questionnaire interactif `VibeAskUserCard`.
  Future<ThreeAmigosSession?> requestThreeAmigosInteractiveQuestions({
    required String requestId,
    required String sessionId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    if (_isSending) return null;
    final req = requestsCatalogFor(scope).requestById(requestId);
    final existing = req?.threeAmigosSessionById(sessionId);
    if (req == null || existing == null) return null;
    final effectiveRoots = codebaseRoots ?? resolveCodebaseRootsForRequest(req);
    final round = existing.latestRoundNumber > 0
        ? existing.latestRoundNumber
        : 1;
    return _executeThreeAmigosRounds(
      requestId: requestId,
      scope: scope,
      session: existing,
      participantsForRound: existing.participants,
      startRound: round,
      endRound: round,
      skipParticipants: true,
      forceFollowUpQuestions: true,
      codebaseRoots: effectiveRoots,
    );
  }

  Future<ThreeAmigosSession?> _resolveThreeAmigosAskUser({
    required String requestId,
    required String sessionId,
    required String turnId,
    required RequestsBacklogScope scope,
    required Map<String, Object?> answers,
    required bool dismissed,
    required bool usedDefaults,
    required bool askMore,
    List<CodebaseSourceRoot>? codebaseRoots,
  }) async {
    if (_isSending) return null;
    final req = requestsCatalogFor(scope).requestById(requestId);
    final existing = req?.threeAmigosSessionById(sessionId);
    if (req == null || existing == null) return null;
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
          id: 'amigosturn_${shortid.generate()}',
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

    final updatedSession = existing.copyWith(
      turns: updatedTurns,
      clearPause: true,
      updatedAt: now,
    );
    await _saveThreeAmigosSession(
      requestId: requestId,
      scope: scope,
      session: updatedSession,
    );

    final effectiveRoots = codebaseRoots ?? resolveCodebaseRootsForRequest(req);

    if (targetTurn.isSynthesis) {
      return _executeThreeAmigosRounds(
        requestId: requestId,
        scope: scope,
        session: updatedSession,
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
      return _executeThreeAmigosRounds(
        requestId: requestId,
        scope: scope,
        session: updatedSession,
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
      return _executeThreeAmigosRounds(
        requestId: requestId,
        scope: scope,
        session: updatedSession,
        participantsForRound: existing.participants,
        startRound: pausedRound,
        endRound: endRound,
        startParticipantIndex: pausedIdx + 1,
        codebaseRoots: effectiveRoots,
      );
    }
    if (pausedRound < endRound) {
      return _executeThreeAmigosRounds(
        requestId: requestId,
        scope: scope,
        session: updatedSession,
        participantsForRound: existing.participants,
        startRound: pausedRound + 1,
        endRound: endRound,
        startParticipantIndex: 0,
        codebaseRoots: effectiveRoots,
      );
    }
    return _executeThreeAmigosRounds(
      requestId: requestId,
      scope: scope,
      session: updatedSession,
      participantsForRound: existing.participants,
      startRound: pausedRound,
      endRound: endRound,
      skipParticipants: true,
      codebaseRoots: effectiveRoots,
    );
  }

  Future<ThreeAmigosSession?> _executeThreeAmigosRounds({
    required String requestId,
    required RequestsBacklogScope scope,
    required ThreeAmigosSession session,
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
              1); // +1 synthèse Facilitateur

    final validCodebaseRoots = codebaseRoots
        .where((r) => r.existsOnDisk)
        .toList(growable: false);
    final hasValidCodebase = validCodebaseRoots.isNotEmpty;
    final hasGitRoot = validCodebaseRoots.any((r) => r.isGitRepo);
    final baseAllowedTools = _project != null
        ? ThreeAmigosAiAgent.toolNames
        : ThreeAmigosAiAgent.workspaceReadToolNames;
    final registryToolNames = <String>{
      ...baseAllowedTools,
      if (hasValidCodebase) ...SpecForgeToolRegistry.codebaseFileToolNames,
      if (hasValidCodebase && hasGitRoot)
        ...SpecForgeToolRegistry.codebaseGitToolNames,
    };
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readGlossaryGovernance: () => _glossaryGovernance,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readRunCatalog: () => requestsCatalogFor(scope),
          readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
          readWorkshopCollabIndex: () => _workshopCollabIndex,
          readWorkshopCollabCache: () => _workshopCollabSessionsCache,
          codebaseRoots: validCodebaseRoots,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: registryToolNames,
        );

    var workingSession = session;
    var currentStep = 0;

    _isSending = true;
    _sendingThreeAmigos = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _threeAmigosActiveRequestId = requestId;
    _threeAmigosActiveSessionId = session.id;
    _threeAmigosActiveScope = scope;
    _threeAmigosCurrentStep = 0;
    _threeAmigosTotalSteps = totalSteps;
    _streamingMessage = null;
    _streamingStatus = 'Démarrage de la table ronde Three Amigos…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      if (!skipParticipants) {
        for (var round = startRound; round <= endRound; round++) {
          final firstIdx = (round == startRound) ? startParticipantIndex : 0;
          for (var i = firstIdx; i < participantsForRound.length; i++) {
            if (_stopRequested) return workingSession;
            final participant = participantsForRound[i];
            final isFirstStep = round == startRound && i == firstIdx;
            final isForceForStep = forceFollowUpQuestions && isFirstStep;
            final isAfterReplyForStep = afterAskUserReply && isFirstStep;

            currentStep++;
            _threeAmigosCurrentStep = currentStep;
            _threeAmigosActiveParticipantName = participant.name;
            _threeAmigosActiveParticipantRole = participant.role;
            _streamingMessage = null;
            _streamingStatus =
                'Tour $round/$endRound · ${participant.name} ($currentStep/$totalSteps)…';
            _streamingToolTraces = const <VibeToolTrace>[];
            _activeTurnUsage = null;
            notifyListeners();

            final liveReq = requestsCatalogFor(scope).requestById(requestId);
            if (liveReq == null) return workingSession;

            final participantTools = ThreeAmigosAiAgent.toolNamesForParticipant(
              participant: participant,
              hasActiveProject: _project != null,
              codebaseRoots: validCodebaseRoots,
            );
            final hasCodebaseForTurn =
                hasValidCodebase &&
                ThreeAmigosAiAgent.participantHasCodebaseAccess(participant);

            final prompt = ThreeAmigosAiAgent.buildParticipantTurnPrompt(
              request: liveReq,
              scope: scope,
              participant: participant,
              allParticipants: participantsForRound,
              roundNumber: round,
              totalRounds: endRound,
              participantPosition: i + 1,
              previousTurns: workingSession.turns,
              goalNotes: workingSession.goalNotes,
              domainCatalog: _domainCatalog,
              adrCatalog: _adrCatalog,
              activeProject: _project,
              recentProjects: _recentProjects,
              companyGlossary: _companyGlossary,
              codebaseRoots: validCodebaseRoots,
              allowInteractiveQuestions:
                  workingSession.allowInteractiveQuestions,
              afterAskUserReply: isAfterReplyForStep,
              forceFollowUpQuestions: isForceForStep,
            );
            final systemInstruction =
                ThreeAmigosAiAgent.buildParticipantSystemInstruction(
                  participant,
                  scope: scope,
                  codebaseRoots: validCodebaseRoots,
                );

            final response = await _runSingleThreeAmigosAgentStep(
              prompt: prompt,
              systemInstruction: systemInstruction,
              staticGuide: ThreeAmigosAiAgent.participantStaticGuideFor(
                participantTools,
              ),
              registry: registry,
              allowedTools: participantTools,
              contextScopeKey: 'three_amigos:${scope.id}:${participant.id}',
              contextTitle: 'Three Amigos · ${participant.name}',
              patchStatus: 'Structuration des points de ${participant.name}…',
              errorLabel: participant.name,
              maxToolRounds: hasCodebaseForTurn
                  ? SpecForgeController.maxCodebaseToolRounds
                  : SpecForgeController.maxToolRounds,
            );

            if (_stopRequested || response == null) {
              return workingSession;
            }

            final draft = ThreeAmigosAiAgent.parseParticipantResponse(response);
            final effectiveAskUser =
                (draft.askUser != null &&
                    draft.askUser!.questions.isNotEmpty &&
                    (workingSession.allowInteractiveQuestions ||
                        isForceForStep))
                ? draft.askUser
                : null;
            final turn = ThreeAmigosTurn(
              id: 'amigosturn_${shortid.generate()}',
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
            workingSession = workingSession.copyWith(
              turns: <ThreeAmigosTurn>[...workingSession.turns, turn],
              pausedAtRound: effectiveAskUser != null ? round : null,
              pausedAtParticipantIndex: effectiveAskUser != null ? i : null,
              clearPause: effectiveAskUser == null,
              updatedAt: DateTime.now().toUtc(),
            );
            await _saveThreeAmigosSession(
              requestId: requestId,
              scope: scope,
              session: workingSession,
            );

            if (effectiveAskUser != null) {
              return workingSession;
            }
          }
        }
      }

      if (_stopRequested) return workingSession;

      // Étape finale : Facilitateur / Synthèse du brief (s'appuie sur le
      // transcript enrichi des citations fichier:ligne sans ré-explorer le code).
      currentStep++;
      _threeAmigosCurrentStep = currentStep;
      _threeAmigosActiveParticipantName = 'Facilitateur Three Amigos';
      _threeAmigosActiveParticipantRole = 'Synthèse & Proposition de brief';
      _streamingMessage = null;
      _streamingStatus = 'Synthèse finale du brief ($currentStep/$totalSteps)…';
      _streamingToolTraces = const <VibeToolTrace>[];
      _activeTurnUsage = null;
      notifyListeners();

      final liveReq = requestsCatalogFor(scope).requestById(requestId);
      if (liveReq == null) return workingSession;

      final isForceForSynth = skipParticipants && forceFollowUpQuestions;
      final isAfterReplyForSynth =
          skipParticipants && afterAskUserReply && !forceFollowUpQuestions;

      final synthesisPrompt = ThreeAmigosAiAgent.buildSynthesisTurnPrompt(
        request: liveReq,
        scope: scope,
        allParticipants: workingSession.participants,
        allTurns: workingSession.turns,
        goalNotes: workingSession.goalNotes,
        domainCatalog: _domainCatalog,
        adrCatalog: _adrCatalog,
        activeProject: _project,
        recentProjects: _recentProjects,
        companyGlossary: _companyGlossary,
        allowInteractiveQuestions: workingSession.allowInteractiveQuestions,
        afterAskUserReply: isAfterReplyForSynth,
        forceFollowUpQuestions: isForceForSynth,
      );
      final synthesisSystem =
          ThreeAmigosAiAgent.buildSynthesisSystemInstruction(scope: scope);

      final synthesisResponse = await _runSingleThreeAmigosAgentStep(
        prompt: synthesisPrompt,
        systemInstruction: synthesisSystem,
        staticGuide: ThreeAmigosAiAgent.synthesisStaticGuideFor(
          baseAllowedTools,
        ),
        registry: registry,
        allowedTools: baseAllowedTools,
        contextScopeKey: 'three_amigos:${scope.id}:facilitator',
        contextTitle: 'Three Amigos · Facilitateur (Synthèse)',
        patchStatus: 'Consolidation de la proposition de brief…',
        errorLabel: 'Facilitateur',
      );

      if (_stopRequested || synthesisResponse == null) {
        return workingSession;
      }

      final parsed = ThreeAmigosAiAgent.parseSynthesisResponse(
        synthesisResponse,
      );
      final effectiveSynthAskUser =
          (parsed.askUser != null &&
              parsed.askUser!.questions.isNotEmpty &&
              (workingSession.allowInteractiveQuestions || isForceForSynth))
          ? parsed.askUser
          : null;
      final synthTurn = ThreeAmigosTurn(
        id: 'amigosturn_${shortid.generate()}',
        roundNumber: endRound,
        participantId: 'facilitator',
        participantName: 'Facilitateur Three Amigos',
        participantRole: effectiveSynthAskUser != null
            ? 'Questions d’arbitrage'
            : 'Synthèse consolidée',
        iconId: 'facilitator',
        isSynthesis: true,
        message: parsed.message,
        openQuestions: parsed.proposal.openQuestions,
        askUser: effectiveSynthAskUser,
        usage: _consumeActiveTurnUsage(),
        timestamp: DateTime.now().toUtc(),
      );
      final shouldUpdateProposal =
          effectiveSynthAskUser == null || parsed.proposal.hasChanges;
      workingSession = workingSession.copyWith(
        turns: <ThreeAmigosTurn>[...workingSession.turns, synthTurn],
        proposal: shouldUpdateProposal
            ? parsed.proposal
            : workingSession.proposal,
        clearPause: true,
        clearAppliedAt: shouldUpdateProposal,
        clearSplitAppliedAt: shouldUpdateProposal,
        updatedAt: DateTime.now().toUtc(),
      );
      await _saveThreeAmigosSession(
        requestId: requestId,
        scope: scope,
        session: workingSession,
      );
      return workingSession;
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingThreeAmigos = false;
      _threeAmigosActiveRequestId = null;
      _threeAmigosActiveSessionId = null;
      _threeAmigosActiveScope = null;
      _threeAmigosActiveParticipantName = '';
      _threeAmigosActiveParticipantRole = '';
      _threeAmigosCurrentStep = 0;
      _threeAmigosTotalSteps = 0;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<SpecAgentResponse?> _runSingleThreeAmigosAgentStep({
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
      SpecAgentResponse? parsedResponse;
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
        if (response == null) return null;
        parsedResponse = response;
        return response;
      } catch (error, stack) {
        final cause = _describeErrorCause(error);
        priorCauses.add(
          'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
        );
        saveError(
          '[SpecForge Three Amigos IA · $errorLabel] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
          stack,
        );
        final isValidationError =
            error is FormatException ||
            error is ArgumentError ||
            error is StateError;
        if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
            isValidationError) {
          final retryProject =
              _project ??
              SpecForgeProject.fromIdea(
                idea: 'Three Amigos',
                name: 'Three Amigos',
                id: 'three_amigos_retry',
              );
          currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
            refreshedTurnPrompt: prompt,
            priorCauses: priorCauses,
            salvage: SpecSalvageOutcome.none(
              retryProject,
              wasTruncated: parsedResponse == null,
            ),
            rawFailedResponse: parser.rawText,
          );
          continue;
        }
        _lastError = cause;
        return null;
      } finally {
        _activeStreamSubscription = null;
        _activeStreamCompleter = null;
      }
    }
    return null;
  }

  /// Applique les sections [selectedSections] (ou toutes les sections
  /// disponibles par défaut) de la proposition Three Amigos [sessionId] sur
  /// le ticket [requestId] du backlog [scope], puis journalise l'opération.
  Future<RunRequest?> applyThreeAmigosProposal({
    required String requestId,
    required String sessionId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    Set<String>? selectedSections,
  }) async {
    final catalog = requestsCatalogFor(scope);
    final req = catalog.requestById(requestId);
    final session = req?.threeAmigosSessionById(sessionId);
    final proposal = session?.proposal;
    if (req == null || session == null || proposal == null) return null;

    final effectiveSections = selectedSections ?? proposal.availableSections;
    if (effectiveSections.isEmpty) return req;

    final now = DateTime.now().toUtc();
    final merged = ThreeAmigosAiAgent.applyProposalToRequest(
      req,
      proposal,
      selectedSections: effectiveSections,
      domainCatalog: _domainCatalog,
    );
    final appliedSession = session.copyWith(appliedAt: now, updatedAt: now);
    final nextSessions = <ThreeAmigosSession>[
      for (final item in merged.threeAmigosSessions)
        if (item.id == sessionId) appliedSession else item,
    ];
    final participantNames = session.participants.map((p) => p.name).join(', ');
    final summaryText = proposal.summary.trim().isNotEmpty
        ? ' — ${proposal.summary.trim()}'
        : '';
    final activity = RunRequestActivityEntry(
      id: 'act_${shortid.generate()}',
      kind: RunRequestActivityKind.threeAmigos,
      author: 'Three Amigos ($participantNames)',
      message:
          'Brief enrichi suite à l’atelier Three Amigos (${effectiveSections.length} section(s) appliquée(s))$summaryText',
      timestamp: now,
    );

    final finalReq = merged.copyWith(
      threeAmigosSessions: nextSessions,
      activities: <RunRequestActivityEntry>[...merged.activities, activity],
      updatedAt: now,
    );
    finalReq.validate();
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(finalReq));
    return finalReq;
  }

  /// Exécute la proposition de découpage multi-tickets de la session Three
  /// Amigos [sessionId] sur le ticket [requestId] du backlog [scope].
  ///
  /// Crée les nouveaux tickets sélectionnés ([selectedTempIds], ou tous les
  /// tickets de la proposition par défaut), câble leurs relations vers le
  /// ticket parent et entre eux (`dependsOn` → `isBlockedBy`), applique
  /// [parentAction] sur le ticket d'origine et enregistre les identifiants créés
  /// sur la session.
  Future<({RunRequest parent, List<RunRequest> created})?>
  applyThreeAmigosSplitProposal({
    required String requestId,
    required String sessionId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    Set<String>? selectedTempIds,
    ThreeAmigosSplitParentAction? parentAction,
  }) async {
    final catalog = requestsCatalogFor(scope);
    final req = catalog.requestById(requestId);
    final session = req?.threeAmigosSessionById(sessionId);
    final splitProposal = session?.proposal?.splitProposal;
    if (req == null ||
        session == null ||
        splitProposal == null ||
        splitProposal.tickets.isEmpty) {
      return null;
    }

    final effectiveTempIds =
        selectedTempIds ??
        <String>{for (final t in splitProposal.tickets) t.tempId};
    if (effectiveTempIds.isEmpty) return null;

    final effectiveAction = parentAction ?? splitProposal.suggestedParentAction;
    final now = DateTime.now().toUtc();
    final participantNames = session.participants.map((p) => p.name).join(', ');
    final author = 'Three Amigos ($participantNames)';

    final built = ThreeAmigosAiAgent.buildSplitRequests(
      catalog: catalog,
      parentRequest: req,
      splitProposal: splitProposal,
      selectedTempIds: effectiveTempIds,
      domainCatalog: _domainCatalog,
      parentAction: effectiveAction,
      author: author,
      now: now,
    );
    if (built.created.isEmpty) return null;

    final createdIds = <String>[
      ...session.createdSplitRequestIds,
      for (final createdReq in built.created)
        if (!session.createdSplitRequestIds.contains(createdReq.id))
          createdReq.id,
    ];
    final updatedSession = session.copyWith(
      splitAppliedAt: now,
      createdSplitRequestIds: createdIds,
      updatedAt: now,
    );
    final nextSessions = <ThreeAmigosSession>[
      for (final item in built.parent.threeAmigosSessions)
        if (item.id == sessionId) updatedSession else item,
    ];
    final finalParent = built.parent.copyWith(
      threeAmigosSessions: nextSessions,
      updatedAt: now,
    );
    finalParent.validate();
    final finalCatalog = built.catalog.upsertRequest(finalParent);
    await _updateRequestsCatalogFor(scope, finalCatalog);
    return (parent: finalParent, created: built.created);
  }

  /// Supprime une session Three Amigos [sessionId] du ticket [requestId].
  Future<void> deleteThreeAmigosSession({
    required String requestId,
    required String sessionId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    final catalog = requestsCatalogFor(scope);
    final req = catalog.requestById(requestId);
    if (req == null || req.threeAmigosSessionById(sessionId) == null) return;
    final updatedReq = req.copyWith(
      threeAmigosSessions: req.threeAmigosSessions
          .where((s) => s.id != sessionId)
          .toList(),
      updatedAt: DateTime.now().toUtc(),
    );
    await _updateRequestsCatalogFor(scope, catalog.upsertRequest(updatedReq));
  }
}
