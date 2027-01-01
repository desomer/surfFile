part of '../spec_forge_controller.dart';

/// Gouvernance des Architecture Decision Records (ADR) et chat IA d’urbanisme / Context Map.
mixin _SpecForgeArchitectureAdrMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin {
  /// Historique des échanges IA Architecte ADR.
  List<SpecChatMessage> get adrChatMessages => _adrChatMessages;

  /// Vrai lorsqu'un tour IA Architecte ADR est en cours.
  bool get isSendingAdr => _isSending && _sendingAdr;

  /// Historique des échanges IA de l'atelier Cartographie (Capability Map, Context Map & C4).
  List<SpecChatMessage> get architectureChatMessages =>
      _domainCatalog.architectureChat;

  /// Vrai lorsqu'un tour IA Architecte Cartographie / Context Map est en cours.
  bool get isSendingArchitectureChat => _isSending && _sendingArchitectureChat;

  // ---------------------------------------------------------------------------
  // Gouvernance des Architecture Decision Records (ADR)
  // ---------------------------------------------------------------------------

  /// Valide, persiste et publie le catalogue ADR [updated].
  Future<void> updateAdrCatalog(AdrCatalog updated) async {
    _requireEditablePage();
    updated.validate();
    if (_adrCatalog == updated) return;
    await _trackSave(
      'adrs',
      'Décisions d’architecture',
      () => _adrStore.saveCatalog(updated),
      retry: () => updateAdrCatalog(updated),
      ioOnly: true,
    );
    _adrCatalog = updated;
    _scheduleSearchIndexAdrCatalogSync(updated);
    notifyListeners();
  }

  /// Crée ou met à jour [record] dans le catalogue ADR (en gérant le remplacement
  /// éventuel d'ADR antérieurs via `supersedesIds`).
  Future<ArchitectureDecisionRecord> upsertAdr(
    ArchitectureDecisionRecord record,
  ) async {
    final now = DateTime.now().toUtc();
    final existingIdx = _adrCatalog.records.indexWhere(
      (r) => r.id == record.id,
    );
    final effectiveNumber = existingIdx >= 0
        ? _adrCatalog.records[existingIdx].number
        : (record.number >= 1 &&
                  !_adrCatalog.records.any((r) => r.number == record.number)
              ? record.number
              : _adrCatalog.nextNumber);
    final normalized = record.copyWith(
      number: effectiveNumber,
      decidedAt: record.status == AdrStatus.accepted
          ? (record.decidedAt ?? now)
          : record.decidedAt,
      createdAt: existingIdx >= 0
          ? (_adrCatalog.records[existingIdx].createdAt ??
                record.createdAt ??
                now)
          : (record.createdAt ?? now),
      updatedAt: now,
    );
    normalized.validate();

    final working = List<ArchitectureDecisionRecord>.from(_adrCatalog.records);
    if (existingIdx >= 0) {
      working[existingIdx] = normalized;
    } else {
      working.add(normalized);
    }

    for (final targetId in normalized.supersedesIds) {
      if (targetId == normalized.id) continue;
      final idx = working.indexWhere((r) => r.id == targetId);
      if (idx >= 0 &&
          (working[idx].status != AdrStatus.superseded ||
              working[idx].supersededById != normalized.id)) {
        working[idx] = working[idx].copyWith(
          status: AdrStatus.superseded,
          supersededById: normalized.id,
          updatedAt: now,
        );
      }
    }

    await updateAdrCatalog(AdrCatalog(records: working, updatedAt: now));
    return normalized;
  }

  /// Supprime l'ADR [adrId] et nettoie les liens `supersededById`/`supersedesIds` orphelins.
  Future<void> deleteAdr(String adrId) async {
    final now = DateTime.now().toUtc();
    if (_focusedAdrId == adrId) {
      _focusedAdrId = null;
    }
    final nextRecords = <ArchitectureDecisionRecord>[
      for (final r in _adrCatalog.records)
        if (r.id != adrId)
          r.copyWith(
            clearSupersededById: r.supersededById == adrId,
            supersedesIds: [
              for (final s in r.supersedesIds)
                if (s != adrId) s,
            ],
          ),
    ];
    await updateAdrCatalog(AdrCatalog(records: nextRecords, updatedAt: now));
  }

  /// Marque [oldAdrId] comme remplacé par un nouvel ADR créé à partir de [replacement].
  Future<ArchitectureDecisionRecord> supersedeAdr(
    String oldAdrId,
    ArchitectureDecisionRecord replacement,
  ) async {
    final nextSupersedes = <String>{
      ...replacement.supersedesIds,
      oldAdrId,
    }.toList();
    return upsertAdr(replacement.copyWith(supersedesIds: nextSupersedes));
  }

  /// Exporte le registre ADR en Markdown MADR dans `<workspace>/docs/adr` (ou [outputDirectory]).
  Future<AdrMarkdownExportResult> exportAdrsMarkdown({
    Directory? outputDirectory,
  }) {
    final sep = Platform.pathSeparator;
    final targetDir =
        outputDirectory ??
        Directory('${workspaceDirectory.path}${sep}docs${sep}adr');
    return AdrMarkdownExporter.exportToDirectory(
      targetDir,
      _adrCatalog,
      domainCatalog: _domainCatalog,
    );
  }

  Future<void> _setAdrChatMessages(List<SpecChatMessage> next) async {
    _adrChatMessages = List<SpecChatMessage>.unmodifiable(next);
    await _trackSave(
      'adrs:chat',
      'Conversation des décisions d’architecture',
      () => _adrStore.saveChatMessages(_adrChatMessages),
    );
    notifyListeners();
  }

  /// Envoie un message à l'Architecte IA ADR.
  Future<void> sendAdrMessage(
    String text, {
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions d’arbitrage architectural complémentaires.'
              : 'Analyse les pièces jointes et propose ou mets à jour les ADR pertinents.');
    await _runAdrTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      focusedDomainId: focusedDomainId,
      focusedAdrId: focusedAdrId,
      activeScopeFilter: activeScopeFilter,
      hasExplicitScopeFilter: hasExplicitScopeFilter,
      activeKindFilter: activeKindFilter,
      hasExplicitKindFilter: hasExplicitKindFilter,
      activeStatusFilter: activeStatusFilter,
      hasExplicitStatusFilter: hasExplicitStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      hasExplicitCategoryFilter: hasExplicitCategoryFilter,
      activeSearchQuery: activeSearchQuery,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat ADR.
  Future<void> submitAdrAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = _adrChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runAdrTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      focusedDomainId: focusedDomainId,
      focusedAdrId: focusedAdrId,
      activeScopeFilter: activeScopeFilter,
      hasExplicitScopeFilter: hasExplicitScopeFilter,
      activeKindFilter: activeKindFilter,
      hasExplicitKindFilter: hasExplicitKindFilter,
      activeStatusFilter: activeStatusFilter,
      hasExplicitStatusFilter: hasExplicitStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      hasExplicitCategoryFilter: hasExplicitCategoryFilter,
      activeSearchQuery: activeSearchQuery,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat ADR avec les valeurs par défaut.
  Future<void> skipAdrAskUser(
    String messageId, {
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
  }) async {
    if (_isSending) return;
    final target = _adrChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runAdrTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      focusedDomainId: focusedDomainId,
      focusedAdrId: focusedAdrId,
      activeScopeFilter: activeScopeFilter,
      hasExplicitScopeFilter: hasExplicitScopeFilter,
      activeKindFilter: activeKindFilter,
      hasExplicitKindFilter: hasExplicitKindFilter,
      activeStatusFilter: activeStatusFilter,
      hasExplicitStatusFilter: hasExplicitStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      hasExplicitCategoryFilter: hasExplicitCategoryFilter,
      activeSearchQuery: activeSearchQuery,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat ADR.
  Future<void> retryLastAdrTurn({
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
  }) async {
    if (_isSending) return;
    final lastUser = _adrChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour les ADR.',
      ),
    );
    await _runAdrTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      focusedDomainId: focusedDomainId,
      focusedAdrId: focusedAdrId,
      activeScopeFilter: activeScopeFilter,
      hasExplicitScopeFilter: hasExplicitScopeFilter,
      activeKindFilter: activeKindFilter,
      hasExplicitKindFilter: hasExplicitKindFilter,
      activeStatusFilter: activeStatusFilter,
      hasExplicitStatusFilter: hasExplicitStatusFilter,
      activeCategoryFilter: activeCategoryFilter,
      hasExplicitCategoryFilter: hasExplicitCategoryFilter,
      activeSearchQuery: activeSearchQuery,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Architecte ADR.
  Future<void> clearAdrChat() async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_adrContextKey);
    await _setAdrChatMessages(const <SpecChatMessage>[]);
  }

  Future<void> _runAdrTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    if (focusedAdrId != null ||
        focusedDomainId != null ||
        hasExplicitScopeFilter ||
        hasExplicitKindFilter ||
        hasExplicitStatusFilter ||
        hasExplicitCategoryFilter ||
        activeSearchQuery != null) {
      focusAdr(
        adrId: focusedAdrId,
        updateAdrId: focusedAdrId != null,
        scope: activeScopeFilter,
        updateScope: hasExplicitScopeFilter,
        domainId: focusedDomainId,
        updateDomainId: focusedDomainId != null || hasExplicitScopeFilter,
        kind: activeKindFilter,
        updateKind: hasExplicitKindFilter,
        status: activeStatusFilter,
        updateStatus: hasExplicitStatusFilter,
        category: activeCategoryFilter,
        updateCategory: hasExplicitCategoryFilter,
        searchQuery: activeSearchQuery,
        updateSearchQuery: activeSearchQuery != null,
        notify: false,
      );
    }

    String buildPrompt({required bool afterReply}) =>
        AdrArchitectAiAgent.buildTurnPrompt(
          adrCatalog: _adrCatalog,
          domainCatalog: _domainCatalog,
          history: _adrChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedDomainId: _focusedAdrDomainId ?? focusedDomainId,
          focusedAdrId: _focusedAdrId ?? focusedAdrId,
          activeScopeFilter: hasExplicitScopeFilter
              ? _focusedAdrScope
              : (activeScopeFilter ?? _focusedAdrScope),
          activeKindFilter: hasExplicitKindFilter
              ? _focusedAdrKind
              : (activeKindFilter ?? _focusedAdrKind),
          activeStatusFilter: hasExplicitStatusFilter
              ? _focusedAdrStatus
              : (activeStatusFilter ?? _focusedAdrStatus),
          activeCategoryFilter: hasExplicitCategoryFilter
              ? _focusedAdrCategory
              : (activeCategoryFilter ?? _focusedAdrCategory),
          activeSearchQuery: activeSearchQuery ?? _focusedAdrSearchQuery,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'adrmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) =>
        _setAdrChatMessages([..._adrChatMessages, message]);

    final activeProject = _project;
    final effectiveAdrTools = activeProject != null
        ? AdrArchitectAiAgent.toolNames
        : AdrArchitectAiAgent.adrWorkspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readGlossaryGovernance: () => _glossaryGovernance,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readAdrFocus: () => adrFocusSnapshot,
          readRunCatalog: () => _runCatalog,
          readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
          readWorkshopCollabIndex: () => _workshopCollabIndex,
          readWorkshopCollabCache: () => _workshopCollabSessionsCache,
          onHybridSearchWorkspace: hybridSearchWorkspace,
          onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
          onFocusAdr:
              ({
                adrId,
                scope,
                updateScope = false,
                domainId,
                updateDomainId = false,
                kind,
                updateKind = false,
                status,
                updateStatus = false,
                category,
                updateCategory = false,
              }) {
                focusAdr(
                  adrId: adrId,
                  scope: scope,
                  updateScope: updateScope,
                  domainId: domainId,
                  updateDomainId: updateDomainId,
                  kind: kind,
                  updateKind: updateKind,
                  status: status,
                  updateStatus: updateStatus,
                  category: category,
                  updateCategory: updateCategory,
                  fromAiTool: true,
                );
              },
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveAdrTools,
        );

    _isSending = true;
    _sendingAdr = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Arbitrage & rédaction ADR…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _setAdrChatMessages([
        for (final message in _adrChatMessages)
          if (message.id == answered?.id) answered! else message,
        userMessage,
      ]);

      for (
        var attempt = 0;
        attempt < SpecForgeController.maxRecoveryAttempts;
        attempt++
      ) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/${SpecForgeController.maxRecoveryAttempts})…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour du registre ADR…',
            systemInstructionOverride: AdrArchitectAiAgent.systemInstruction,
            staticGuideOverride: AdrArchitectAiAgent.staticGuide,
            allowedToolNames: effectiveAdrTools,
            contextScopeKey: _adrContextKey,
            contextTitle: 'Architecte ADR',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'adrmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = AdrArchitectAiAgent.applyPatch(
              _adrCatalog,
              domainCatalog: _domainCatalog,
              patch: patch,
            );
            await updateAdrCatalog(applied.catalog);
            patchSummary = applied.summary;
          }
          await append(
            SpecChatMessage(
              id: 'adrmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: traces,
              askUser: response.askUser,
              appliedPatchSummary: patchSummary,
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge ADR IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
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
                  idea: 'ADR Architecture',
                  name: 'ADR',
                  id: 'adr_retry',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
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
          await append(
            SpecChatMessage(
              id: 'adrmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Architecte ADR '
                  '(${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingAdr = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Architecte ADR ».
  SpecAiContextInspection inspectAdrAiContext({
    String? focusedDomainId,
    String? focusedAdrId,
    AdrScope? activeScopeFilter,
    bool hasExplicitScopeFilter = false,
    AdrKind? activeKindFilter,
    bool hasExplicitKindFilter = false,
    AdrStatus? activeStatusFilter,
    bool hasExplicitStatusFilter = false,
    AdrCategory? activeCategoryFilter,
    bool hasExplicitCategoryFilter = false,
    String? activeSearchQuery,
  }) {
    final effectiveAdrTools = _project != null
        ? AdrArchitectAiAgent.toolNames
        : AdrArchitectAiAgent.adrWorkspaceToolNames;
    final prompt = AdrArchitectAiAgent.buildTurnPrompt(
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
      history: _adrChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedDomainId: focusedDomainId ?? _focusedAdrDomainId,
      focusedAdrId: focusedAdrId ?? _focusedAdrId,
      activeScopeFilter: hasExplicitScopeFilter
          ? activeScopeFilter
          : (activeScopeFilter ?? _focusedAdrScope),
      activeKindFilter: hasExplicitKindFilter
          ? activeKindFilter
          : (activeKindFilter ?? _focusedAdrKind),
      activeStatusFilter: hasExplicitStatusFilter
          ? activeStatusFilter
          : (activeStatusFilter ?? _focusedAdrStatus),
      activeCategoryFilter: hasExplicitCategoryFilter
          ? activeCategoryFilter
          : (activeCategoryFilter ?? _focusedAdrCategory),
      activeSearchQuery: activeSearchQuery ?? _focusedAdrSearchQuery,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations(
      toolNames: effectiveAdrTools,
      allowedToolNames: effectiveAdrTools,
    );
    return _buildInspection(
      scopeKey: _adrContextKey,
      title: 'Architecte ADR',
      systemInstruction: AdrArchitectAiAgent.systemInstruction,
      staticGuide: AdrArchitectAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  Future<void> _setArchitectureChatMessages(List<SpecChatMessage> next) async {
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        architectureChat: List<SpecChatMessage>.unmodifiable(next),
        updatedAt: DateTime.now().toUtc(),
      ),
      recordUndo: false,
    );
  }

  /// Envoie un message à l'Architecte IA Cartographie (Capability Map, Context Map & C4).
  Future<void> sendArchitectureChatMessage(
    String text, {
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
    List<ContextMapFocusItem> focusedItems = const <ContextMapFocusItem>[],
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions d’urbanisme et de découpage DDD complémentaires.'
              : 'Analyse les pièces jointes et enrichis la Capability Map, le Context Map et le Modèle C4.');
    await _runArchitectureTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      focusedItems: focusedItems,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Cartographie / Context Map.
  Future<void> submitArchitectureAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
    List<ContextMapFocusItem> focusedItems = const <ContextMapFocusItem>[],
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = architectureChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runArchitectureTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      focusedItems: focusedItems,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Cartographie avec les valeurs par défaut.
  Future<void> skipArchitectureAskUser(
    String messageId, {
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
    List<ContextMapFocusItem> focusedItems = const <ContextMapFocusItem>[],
  }) async {
    if (_isSending) return;
    final target = architectureChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runArchitectureTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      focusedItems: focusedItems,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Cartographie.
  Future<void> retryLastArchitectureTurn({
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
    List<ContextMapFocusItem> focusedItems = const <ContextMapFocusItem>[],
  }) async {
    if (_isSending) return;
    final lastUser = architectureChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour la cartographie.',
      ),
    );
    await _runArchitectureTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      focusedItems: focusedItems,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Cartographie.
  Future<void> clearArchitectureChat() async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_architectureContextKey);
    await _setArchitectureChatMessages(const <SpecChatMessage>[]);
  }

  Future<void> _runArchitectureTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required String activeTabLabel,
    String? focusedDomainId,
    String? focusedBoundedContextId,
    List<ContextMapFocusItem> focusedItems = const <ContextMapFocusItem>[],
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    String buildPrompt({required bool afterReply}) =>
        ContextMapAiAgent.buildTurnPrompt(
          domainCatalog: _domainCatalog,
          history: architectureChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          activeTabLabel: activeTabLabel,
          focusedDomainId: focusedDomainId,
          focusedBoundedContextId: focusedBoundedContextId,
          focusedItems: focusedItems,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final catalogBeforeTurn = _domainCatalog;
    final userMessage = SpecChatMessage(
      id: 'archmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) =>
        _setArchitectureChatMessages([...architectureChatMessages, message]);

    final effectiveTools = _project != null
        ? ContextMapAiAgent.toolNames
        : ContextMapAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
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
          onUpdateDomainCatalog: updateDomainCatalog,
          onHybridSearchWorkspace: hybridSearchWorkspace,
          onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
          readContextMapFocus: () => contextMapFocusSnapshot,
          readArchitecturePlanSnapshot: () => architecturePlanSnapshot,
          onFocusContextMap:
              ({
                stageName,
                domainId,
                updateDomainId = false,
                boundedContextId,
                updateBoundedContextId = false,
                strategicType,
                updateStrategicType = false,
                searchQuery,
                updateSearchQuery = false,
              }) {
                focusContextMap(
                  stageName: stageName,
                  domainId: domainId,
                  updateDomainId: updateDomainId,
                  boundedContextId: boundedContextId,
                  updateBoundedContextId: updateBoundedContextId,
                  strategicType: strategicType,
                  updateStrategicType: updateStrategicType,
                  searchQuery: searchQuery,
                  updateSearchQuery: updateSearchQuery,
                  fromAiTool: true,
                );
              },
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveTools,
        );

    _isSending = true;
    _sendingArchitectureChat = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Cartographie SI & Context Map…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
        await _setArchitectureChatMessages([
          for (final message in architectureChatMessages)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ]);

        for (
          var attempt = 0;
          attempt < SpecForgeController.maxRecoveryAttempts;
          attempt++
        ) {
          if (_stopRequested) break;
          if (attempt > 0) {
            _streamingMessage = null;
            _streamingStatus =
                'Reprise automatique (${attempt + 1}/${SpecForgeController.maxRecoveryAttempts})…';
            notifyListeners();
          }
          final parser = SpecStreamParser();
          SpecAgentResponse? parsedResponse;
          try {
            final response = await _streamAgentResponse(
              parser: parser,
              stage: SpecForgeStage.specifications,
              prompt: currentPrompt,
              attachments: attachments,
              registry: registry,
              toolTraces: turnToolTraces,
              patchStatus: 'Mise à jour Context Map & C4…',
              systemInstructionOverride: ContextMapAiAgent.systemInstruction,
              staticGuideOverride: ContextMapAiAgent.staticGuide,
              allowedToolNames: effectiveTools,
              contextScopeKey: _architectureContextKey,
              contextTitle: 'Architecte Context Map & C4',
            );
            final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
            if (response == null) {
              final partial = parser.snapshot().message?.trim() ?? '';
              await append(
                SpecChatMessage(
                  id: 'archmsg_${shortid.generate()}',
                  isUser: false,
                  usage: _consumeActiveTurnUsage(),
                  text: partial.isNotEmpty
                      ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                      : 'Réflexion IA interrompue par l’utilisateur.',
                  toolTraces: traces,
                ),
              );
              return;
            }
            parsedResponse = response;

            var patchSummary = '';
            final patch = response.specPatch;
            var nextCatalog = _domainCatalog;
            if (patch != null && patch.isNotEmpty) {
              final applied = ContextMapAiAgent.applyPatch(
                nextCatalog,
                patch: patch,
              );
              nextCatalog = applied.catalog;
              patchSummary = applied.summary;
            }
            final trackedCatalog =
                ContextMapModerationTracker.recordCatalogChanges(
                  before: catalogBeforeTurn,
                  after: nextCatalog,
                  origin: ReverseSpecModerationOrigin.ai,
                  sourceContext: 'IA · $activeTabLabel',
                  assessment: ReverseSpecAssessment.inferred,
                );
            if (trackedCatalog != _domainCatalog) {
              await updateDomainCatalog(trackedCatalog);
            }
            await append(
              SpecChatMessage(
                id: 'archmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: response.message,
                toolTraces: traces,
                askUser: response.askUser,
                appliedPatchSummary: patchSummary,
              ),
            );
            return;
          } catch (error, stack) {
            final cause = _describeErrorCause(error);
            priorCauses.add(
              'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
            );
            saveError(
              '[SpecForge Context Map IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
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
                    idea: 'Cartographie Context Map',
                    name: 'Context Map',
                    id: 'context_map_retry',
                  );
              currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
                refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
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
            await append(
              SpecChatMessage(
                id: 'archmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text:
                    'Erreur lors de l’appel à l’Architecte Context Map '
                    '(${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} tentative(s)) :\n'
                    '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
                toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
                failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
              ),
            );
            return;
          } finally {
            _activeStreamSubscription = null;
            _activeStreamCompleter = null;
          }
        }
      });
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingArchitectureChat = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Architecte Context Map & C4 ».
  SpecAiContextInspection inspectArchitectureAiContext({
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
    List<ContextMapFocusItem> focusedItems = const <ContextMapFocusItem>[],
  }) {
    final effectiveTools = _project != null
        ? ContextMapAiAgent.toolNames
        : ContextMapAiAgent.workspaceToolNames;
    final prompt = ContextMapAiAgent.buildTurnPrompt(
      domainCatalog: _domainCatalog,
      history: architectureChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      activeTabLabel: activeTabLabel,
      focusedDomainId: focusedDomainId,
      focusedBoundedContextId: focusedBoundedContextId,
      focusedItems: focusedItems,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations(
      toolNames: effectiveTools,
      allowedToolNames: effectiveTools,
    );
    return _buildInspection(
      scopeKey: _architectureContextKey,
      title: 'Architecte Context Map & C4',
      systemInstruction: ContextMapAiAgent.systemInstruction,
      staticGuide: ContextMapAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }
}
