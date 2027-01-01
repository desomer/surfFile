part of '../spec_forge_controller.dart';

/// Chats IA Portfolio / Brief, Audit de projet et Recherche de projet / évolution.
mixin _SpecForgePortfolioAuditMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin,
        _SpecForgeProjectMixin {
  /// Historique des échanges IA de la vue « Recherche de projet ».
  List<SpecChatMessage> get projectSearchChatMessages =>
      _projectSearchChatMessages;

  /// Vrai lorsqu'un tour IA de recherche de projet est en cours.
  bool get isSendingProjectSearch => _isSending && _sendingProjectSearch;

  /// Filtres actifs de la page « Recherche de projet » (synchronisés avec l'UI et l'IA).
  ProjectSearchFilterState get projectSearchFilters => _projectSearchFilters;

  /// Compteur incrémenté lorsqu'un outil IA (`apply_project_search_filters`) met à jour les filtres UI.
  int get projectSearchFilterRevision => _projectSearchFilterRevision;

  /// Compteur incrémenté lorsque l'IA charge ou modifie le portefeuille
  /// d'Initiatives & Features via un `specPatch`.
  int get portfolioAiUpdateRevision => _portfolioAiUpdateRevision;

  /// Dernière demande d'ouverture de projet émise par l'outil IA `open_workspace_project`.
  ({String projectId, String destination, int revision})?
  get projectSearchOpenRequest => _projectSearchOpenRequest;

  /// Envoie un message utilisateur à l'agent IA de découpage produit (Initiatives & Features).
  Future<void> sendPortfolioMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool includeBriefDocuments = false,
    SpecForgePrism? prism,
    String Function(String)? applyFocus,
  }) async {
    final current = _project;
    if (_isSending || current == null) return;
    final trimmed = text.trim();
    final effectiveAttachments = _mergeBriefDocumentsIfRequested(
      current,
      attachments,
      includeBriefDocuments,
    );
    if (trimmed.isEmpty &&
        !requestsMoreQuestions &&
        effectiveAttachments.isEmpty) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose des questions complémentaires pour affiner le découpage en initiatives et features.'
              : 'Analyse les pièces jointes et découpe le projet en initiatives et features.');
    await _runPortfolioTurn(
      userDisplayText: effectiveText,
      promptInput: applyFocus?.call(effectiveText) ?? effectiveText,
      attachments: effectiveAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
      prism: prism,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` dans le chat Initiatives & Features.
  Future<void> submitPortfolioAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.portfolioChatMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMessages = List<SpecChatMessage>.from(messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
      );
    _project = current.copyWith(portfolioChatMessages: updatedMessages);
    notifyListeners();

    final summary =
        'Arbitrage enregistré :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final prompt = _buildAskUserPromptInput(summary, answers);
    await _runPortfolioTurn(
      userDisplayText: summary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: true,
    );
  }

  /// Ignore un questionnaire dans le chat Initiatives & Features en appliquant les valeurs par défaut.
  Future<void> skipPortfolioAskUser(
    String messageId, {
    String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.portfolioChatMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = current.copyWith(portfolioChatMessages: updatedMessages);
    notifyListeners();

    final summary =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runPortfolioTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(summary) ?? summary,
      afterAskUserReply: true,
    );
  }

  /// Relance le dernier tour en erreur du chat Initiatives & Features.
  Future<void> retryLastPortfolioTurn() async {
    final current = _project;
    if (_isSending || current == null) return;
    var retryText =
        'Découpe le projet en initiatives et features structurées et renvoie un JSON valide.';
    var lastAttachments = const <VibeChatAttachment>[];
    for (var i = current.portfolioChatMessages.length - 1; i >= 0; i--) {
      final msg = current.portfolioChatMessages[i];
      if (msg.isUser) {
        retryText = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runPortfolioTurn(
      userDisplayText: 'Reprise du découpage IA suite à erreur…',
      promptInput:
          '$retryText\n\nNOTE DE REPRISE : renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA de découpage produit du projet actif.
  Future<void> clearPortfolioChat() async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (_isSending ||
        current == null ||
        current.portfolioChatMessages.isEmpty) {
      return;
    }
    final next = current.copyWith(
      portfolioChatMessages: const <SpecChatMessage>[],
    );
    _lastSentAiContexts.remove(_portfolioContextKey);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Ajoute des documents de brief à l'étape 1 du wizard Initiatives & Features.
  Future<void> addBriefDocuments(List<VibeChatAttachment> documents) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null || documents.isEmpty) return;
    final merged = List<VibeChatAttachment>.from(current.briefDocuments);
    for (final doc in documents) {
      final alreadyPresent = merged.any(
        (existing) =>
            existing.name == doc.name &&
            existing.mimeType == doc.mimeType &&
            existing.bytes.length == doc.bytes.length &&
            existing.textContent == doc.textContent,
      );
      if (!alreadyPresent) {
        merged.add(doc);
      }
    }
    if (merged.length == current.briefDocuments.length) return;
    final next = current.copyWith(briefDocuments: merged);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Supprime le document de brief situé à [index] dans le projet actif.
  Future<void> removeBriefDocumentAt(int index) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null ||
        index < 0 ||
        index >= current.briefDocuments.length) {
      return;
    }
    final nextDocs = List<VibeChatAttachment>.from(current.briefDocuments)
      ..removeAt(index);
    final activeFingerprints = <String>{
      for (final doc in nextDocs)
        BriefDocumentStructureExtractor.fingerprintOf(doc),
    };
    final next = current.copyWith(
      briefDocuments: nextDocs,
      briefIndex: current.briefIndex.retainFingerprints(activeFingerprints),
    );
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Résume de façon incrémentale les documents de brief non encore indexés par
  /// l'IA (texte + description visuelle des images) puis met à jour la synthèse
  /// globale du dossier et persiste [SpecForgeProject.briefIndex].
  Future<({int summarizedCount, bool updatedOverview, String? error})>
  summarizeBriefDocumentsWithAi({bool forceRegenerate = false}) async {
    if (_refusePageEdit()) {
      return (
        summarizedCount: 0,
        updatedOverview: false,
        error: 'Cette page est en lecture seule pour le rôle actif.',
      );
    }
    final initialProject = _project;
    if (initialProject == null || _isSending) {
      return (summarizedCount: 0, updatedOverview: false, error: null);
    }
    final docs = initialProject.briefDocuments;
    if (docs.isEmpty) {
      return (summarizedCount: 0, updatedOverview: false, error: null);
    }

    final batches = BriefSummarizerAi.planPendingBatches(
      docs,
      initialProject.briefIndex,
      forceRegenerate: forceRegenerate,
    );
    final collectionFp = BriefDocumentStructureExtractor.collectionFingerprint(
      docs,
    );
    final needsOverview =
        forceRegenerate ||
        initialProject.briefIndex.globalOverview.trim().isEmpty ||
        initialProject.briefIndex.globalOverviewFingerprint != collectionFp;

    if (batches.isEmpty && !needsOverview) {
      return (summarizedCount: 0, updatedOverview: false, error: null);
    }

    _isSending = true;
    _summarizingBrief = true;
    _stopRequested = false;
    _briefSummaryStatus = 'Préparation de l’indexation IA du brief…';
    notifyListeners();

    var workingIndex = initialProject.briefIndex;
    var summarizedCount = 0;
    var updatedOverview = false;
    String? failure;

    Future<String> runSingleJsonCall({
      required String prompt,
      required String systemInstruction,
      List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    }) async {
      final buffer = StringBuffer();
      var accumulated = '';
      await for (final event in _aiService.streamTurn(
        stage: SpecForgeStage.vision,
        prompt: prompt,
        attachments: attachments,
        speedMode: _speedMode,
        enforceJsonResponse: true,
        systemInstructionOverride: systemInstruction,
        staticGuideOverride: '',
      )) {
        if (_stopRequested) break;
        if (event.accumulatedText.isNotEmpty) {
          accumulated = event.accumulatedText;
        } else if (event.deltaText.isNotEmpty) {
          buffer.write(event.deltaText);
        }
      }
      return accumulated.isNotEmpty ? accumulated : buffer.toString();
    }

    try {
      for (var i = 0; i < batches.length; i++) {
        if (_stopRequested) break;
        final batch = batches[i];
        _briefSummaryStatus =
            'Résumé IA du brief — lot ${i + 1}/${batches.length} (${batch.items.length} ${batch.isImageBatch ? 'image(s)' : 'document(s)'})…';
        notifyListeners();

        final req = BriefSummarizerAi.buildBatchRequest(
          batch,
          projectName: initialProject.name,
        );
        final raw = await runSingleJsonCall(
          prompt: req.prompt,
          systemInstruction: BriefSummarizerAi.batchSystemInstruction,
          attachments: req.attachments,
        );
        if (_stopRequested) break;
        final parsed = BriefSummarizerAi.parseBatchResponse(raw, batch);
        if (parsed.isNotEmpty) {
          summarizedCount += parsed.length;
          workingIndex = workingIndex.mergeSummaries(parsed);
          final latest = _project;
          if (latest != null && latest.id == initialProject.id) {
            final updated = latest.copyWith(briefIndex: workingIndex);
            _project = updated;
            notifyListeners();
            await _persistProject(updated);
          }
        }
      }

      if (!_stopRequested && (needsOverview || summarizedCount > 0)) {
        final latest = _project;
        if (latest != null &&
            latest.id == initialProject.id &&
            latest.briefDocuments.isNotEmpty) {
          _briefSummaryStatus = 'Rédaction de la synthèse globale du brief…';
          notifyListeners();
          final overviewPrompt = BriefSummarizerAi.buildOverviewPrompt(
            latest,
            workingIndex,
          );
          final rawOverview = await runSingleJsonCall(
            prompt: overviewPrompt,
            systemInstruction: BriefSummarizerAi.overviewSystemInstruction,
          );
          if (!_stopRequested) {
            final overview = BriefSummarizerAi.parseOverviewResponse(
              rawOverview,
            );
            if (overview.isNotEmpty) {
              updatedOverview = true;
              workingIndex = workingIndex.copyWith(
                globalOverview: overview,
                globalOverviewFingerprint:
                    BriefDocumentStructureExtractor.collectionFingerprint(
                      latest.briefDocuments,
                    ),
              );
              final updated = latest.copyWith(briefIndex: workingIndex);
              _project = updated;
              notifyListeners();
              await _persistProject(updated);
            }
          }
        }
      }
    } catch (error) {
      failure = '$error';
    } finally {
      _isSending = false;
      _summarizingBrief = false;
      _briefSummaryStatus = '';
      notifyListeners();
    }

    return (
      summarizedCount: summarizedCount,
      updatedOverview: updatedOverview,
      error: failure,
    );
  }

  /// Met à jour le texte de brief ([SpecForgeProject.initialIdea]) du projet actif.
  Future<void> updateProjectBriefText(String briefText) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null) return;
    final normalized = briefText.trim();
    if (normalized == current.initialIdea) return;
    final next = current.copyWith(initialIdea: normalized);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  Future<void> _runPortfolioTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecForgePrism? prism,
  }) async {
    if (_refusePageEdit()) return;
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'pfmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
    );
    final withUserMsg = initialProject.copyWith(
      portfolioChatMessages: <SpecChatMessage>[
        ...initialProject.portfolioChatMessages,
        userMessage,
      ],
    );
    _project = withUserMsg;
    _isSending = true;
    _sendingPortfolio = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Découpage en initiatives et features…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    var currentPrompt = PortfolioSlicingAiAgent.buildTurnPrompt(
      project: withUserMsg,
      history: withUserMsg.portfolioChatMessages,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      prism: prism,
    );

    // Mode économique par défaut : les documents de brief sont consultés à la demande
    // via les outils (list/search/read_brief_document) sauf option directe (attachments).
    final effectiveAttachments = attachments;
    final turnToolTraces = <VibeToolTrace>[];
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
          readContextMapFocus: () => contextMapFocusSnapshot,
          readArchitecturePlanSnapshot: () => architecturePlanSnapshot,
          readWorkspaceProjects: () => _recentProjects,
          onLoadWorkspaceProject: (projectId) => _store.loadProject(projectId),
          onHybridSearchWorkspace: hybridSearchWorkspace,
          onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
          onRenameWorkspaceProject: ({projectId, required newName}) async {
            final targetId = projectId ?? _project?.id ?? '';
            final prevName = (_project?.id == targetId)
                ? (_project?.name ?? '')
                : (_recentProjects
                          .where((p) => p.id == targetId)
                          .firstOrNull
                          ?.name ??
                      '');
            final ok = await renameProject(
              projectId: targetId,
              name: newName,
            );
            return (
              renamed: ok,
              previousName: prevName,
              newName: newName.trim(),
              projectId: targetId,
            );
          },
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: PortfolioSlicingAiAgent.toolNames,
        );
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.vision,
            prompt: currentPrompt,
            attachments: effectiveAttachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Structuration des initiatives et features…',
            systemInstructionOverride:
                PortfolioSlicingAiAgent.systemInstruction,
            staticGuideOverride: PortfolioSlicingAiAgent.staticGuide,
            allowedToolNames: PortfolioSlicingAiAgent.toolNames,
            contextScopeKey: _portfolioContextKey,
            contextTitle: 'Découpage Produit IA',
          );

          final baseProject = _project;
          if (baseProject == null) return;
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);

          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            final stoppedMsg = SpecChatMessage(
              id: 'pfmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partial.isNotEmpty
                  ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: traces,
            );
            final stoppedProject = baseProject.copyWith(
              portfolioChatMessages: <SpecChatMessage>[
                ...baseProject.portfolioChatMessages,
                stoppedMsg,
              ],
            );
            _project = stoppedProject;
            await _persistProject(stoppedProject);
            return;
          }

          var workingProject = baseProject;
          var patchSummary = '';
          var portfolioTouchedByAi = false;
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = PortfolioSlicingAiAgent.applyPatch(
              baseProject,
              patch,
            );
            final hasInitiativesPayload =
                patch['initiatives'] is List &&
                (patch['initiatives'] as List).isNotEmpty;
            if (applied.project != baseProject) {
              _pushUndo(initialProject);
              if (applied.project.activeFeatureId !=
                  baseProject.activeFeatureId) {
                _clearProjectFocusState();
              }
              workingProject = applied.project;
              patchSummary = applied.summary;
              portfolioTouchedByAi = true;
            } else if (hasInitiativesPayload) {
              portfolioTouchedByAi = true;
            }
          }

          final assistantMsg = SpecChatMessage(
            id: 'pfmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            toolTraces: traces,
          );
          final finalProject = workingProject.copyWith(
            portfolioChatMessages: <SpecChatMessage>[
              ...workingProject.portfolioChatMessages,
              assistantMsg,
            ],
          );
          _project = finalProject;
          if (portfolioTouchedByAi) {
            _portfolioAiUpdateRevision++;
          }
          await _persistProject(finalProject);
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge Portfolio IA] Tentative ${attempt + 1} : $cause',
            stack,
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement un objet JSON valide.';
            continue;
          }
          final baseProject = _project;
          if (baseProject != null) {
            final errMsg = SpecChatMessage(
              id: 'pfmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: 'Erreur lors du découpage produit : $cause',
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            );
            final erroredProject = baseProject.copyWith(
              portfolioChatMessages: <SpecChatMessage>[
                ...baseProject.portfolioChatMessages,
                errMsg,
              ],
            );
            _project = erroredProject;
            await _persistProject(erroredProject);
          }
          _lastError = cause;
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
      _sendingPortfolio = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Calcule le rapport d'audit consolidé 360° du projet actif (ou `null` si aucun projet).
  ProjectAuditReport? computeProjectAuditReport() {
    final current = _project;
    if (current == null) return null;
    return ProjectAuditAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
      domainCatalog: _domainCatalog,
    );
  }

  /// Enregistre la décision de jalon Go / Go sous réserve / No-Go de la revue projet.
  Future<void> updateProjectAuditDecision({
    required ProjectAuditDecision decision,
    String? summary,
    String? reviewerName,
  }) async {
    final current = _project;
    if (current == null) return;
    final nextAudit = current.projectAudit.copyWith(
      decision: decision,
      decisionSummary: summary?.trim(),
      reviewerName: reviewerName?.trim(),
      reviewedAt: DateTime.now().toUtc(),
    );
    nextAudit.validate();
    await updateProject(current.copyWith(projectAudit: nextAudit));
  }

  /// Bascule l'état d'acquittement d'un constat d'audit projet (déterministe ou IA).
  Future<void> toggleProjectAuditFindingAcknowledged(String findingId) async {
    final current = _project;
    final id = findingId.trim();
    if (current == null || id.isEmpty) return;
    final nextAck = Set<String>.from(
      current.projectAudit.acknowledgedFindingIds,
    );
    if (!nextAck.remove(id)) {
      nextAck.add(id);
    }
    final nextAudit = current.projectAudit.copyWith(
      acknowledgedFindingIds: nextAck,
    );
    await updateProject(current.copyWith(projectAudit: nextAudit));
  }

  /// Acquitte plusieurs constats d'audit en une seule modification.
  Future<void> acknowledgeProjectAuditFindings(Iterable<String> ids) async {
    final current = _project;
    if (current == null) return;
    await updateProject(
      current.copyWith(
        projectAudit: current.projectAudit.copyWith(
          acknowledgedFindingIds: <String>{
            ...current.projectAudit.acknowledgedFindingIds,
            ...ids,
          },
        ),
      ),
    );
  }

  /// Déclare si le projet a des écrans à concevoir.
  Future<void> setProjectScreensScope(SpecScreensScope scope) async {
    final current = _project;
    if (current == null) return;
    await updateProject(
      current.copyWith(
        projectAudit: current.projectAudit.copyWith(screensScope: scope),
      ),
    );
  }

  /// Enregistre [answer] sur toutes les occurrences ouvertes de [question].
  Future<void> answerPendingQuestion(
    SpecPendingQuestion question,
    String answer,
  ) => _updateFeatures(
    question.featureIds,
    (feature) => feature.copyWith(
      exampleMappings: [
        for (final story in feature.exampleMappings)
          story.copyWith(
            questions: [
              for (final item in story.questions)
                if (!item.resolved &&
                    SpecPendingDecisions.questionKey(item.question) ==
                        question.key)
                  item.copyWith(resolved: true, answer: answer.trim())
                else
                  item,
            ],
          ),
      ],
    ),
  );

  /// Accepte ou écarte toutes les occurrences en attente de [impact].
  Future<void> decidePendingImpact(
    SpecPendingImpact impact, {
    required bool accepted,
  }) => _updateFeatures(
    impact.featureIds,
    (feature) => feature.copyWith(
      impactAnalysis: feature.impactAnalysis.copyWith(
        findings: [
          for (final item in feature.impactAnalysis.findings)
            if (SpecPendingDecisions.isPendingImpact(item) &&
                SpecPendingDecisions.impactKey(item) == impact.key)
              item.copyWith(
                status: accepted
                    ? ImpactDecisionStatus.accepted
                    : ImpactDecisionStatus.rejected,
              )
            else
              item,
        ],
      ),
    ),
  );

  /// Modifie plusieurs features en une seule étape d'annulation.
  Future<void> _updateFeatures(
    Iterable<String> featureIds,
    SpecFeatureSpec Function(SpecFeatureSpec feature) change,
  ) async {
    var next = _project;
    if (next == null) return;
    for (final id in featureIds) {
      final feature = next!.featureById(id);
      if (feature != null) next = next.updateFeature(change(feature));
    }
    await updateProject(next!);
  }

  /// Supprime un constat persisté par l'agent Auditeur Projet IA.
  Future<void> removeProjectAuditAiFinding(String findingId) async {
    final current = _project;
    final id = findingId.trim();
    if (current == null || id.isEmpty) return;
    final nextFindings = current.projectAudit.aiFindings
        .where((f) => f.id != id)
        .toList();
    if (nextFindings.length == current.projectAudit.aiFindings.length) return;
    final nextAck = Set<String>.from(
      current.projectAudit.acknowledgedFindingIds,
    )..remove(id);
    final nextAudit = current.projectAudit.copyWith(
      aiFindings: nextFindings,
      acknowledgedFindingIds: nextAck,
    );
    await updateProject(current.copyWith(projectAudit: nextAudit));
  }

  /// Envoie un message utilisateur à l'agent IA « Auditeur Projet ».
  Future<void> sendProjectAuditMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_isSending || _project == null) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose des questions ciblées pour lever les zones d’ombre et risques avant chiffrage.'
              : 'Analyse les pièces jointes et réalise un audit transversal complet du projet.');
    await _runProjectAuditTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` dans le chat Revue & Audit projet.
  Future<void> submitProjectAuditAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
  }) async {
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.projectAudit.chatMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMessages = List<SpecChatMessage>.from(messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
      );
    _project = current.copyWith(
      projectAudit: current.projectAudit.copyWith(
        chatMessages: updatedMessages,
      ),
    );
    notifyListeners();

    final summary =
        'Arbitrage enregistré :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runProjectAuditTurn(
      userDisplayText: summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: true,
    );
  }

  /// Ignore un questionnaire dans le chat Revue & Audit projet en appliquant les valeurs par défaut.
  Future<void> skipProjectAuditAskUser(String messageId) async {
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.projectAudit.chatMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = current.copyWith(
      projectAudit: current.projectAudit.copyWith(
        chatMessages: updatedMessages,
      ),
    );
    notifyListeners();

    final summary =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runProjectAuditTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: summary,
      afterAskUserReply: true,
    );
  }

  /// Relance le dernier tour en erreur du chat Revue & Audit projet.
  Future<void> retryLastProjectAuditTurn() async {
    final current = _project;
    if (_isSending || current == null) return;
    var retryText =
        'Réalise un audit transversal complet du projet et renvoie un JSON valide.';
    var lastAttachments = const <VibeChatAttachment>[];
    final messages = current.projectAudit.chatMessages;
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryText = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runProjectAuditTurn(
      userDisplayText: 'Reprise de l’audit IA suite à erreur…',
      promptInput:
          '$retryText\n\nNOTE DE REPRISE : renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Revue & Audit projet (conserve la décision et les constats).
  Future<void> clearProjectAuditChat() async {
    final current = _project;
    if (_isSending ||
        current == null ||
        current.projectAudit.chatMessages.isEmpty) {
      return;
    }
    final next = current.copyWith(
      projectAudit: current.projectAudit.copyWith(
        chatMessages: const <SpecChatMessage>[],
      ),
    );
    _lastSentAiContexts.remove(_projectAuditContextKey);
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  /// Outils de lecture communs aux revues transversales du projet.
  VibeAppToolRegistry _buildProjectReviewRegistry(Set<String> toolNames) =>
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
        readContextMapFocus: () => contextMapFocusSnapshot,
        readArchitecturePlanSnapshot: () => architecturePlanSnapshot,
        readWorkspaceProjects: () => _recentProjects,
        onHybridSearchWorkspace: hybridSearchWorkspace,
        onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
        onRenameWorkspaceProject: ({projectId, required newName}) async {
          final targetId = projectId ?? _project?.id ?? '';
          final prevName = (_project?.id == targetId)
              ? (_project?.name ?? '')
              : (_recentProjects
                        .where((p) => p.id == targetId)
                        .firstOrNull
                        ?.name ??
                    '');
          final ok = await renameProject(
            projectId: targetId,
            name: newName,
          );
          return (
            renamed: ok,
            previousName: prevName,
            newName: newName.trim(),
            projectId: targetId,
          );
        },
        onRunUxCoherenceAudit: UxCoherenceAnalyzer.analyze,
        onRunQaCoherenceAudit: QaCoherenceAnalyzer.analyze,
        onUpdateProject: (_) async {},
        onNavigateStage: (_) async {},
        toolNames: toolNames,
      );

  Future<void> _runProjectAuditTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'audmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
    );
    final withUserMsg = initialProject.copyWith(
      projectAudit: initialProject.projectAudit.copyWith(
        chatMessages: <SpecChatMessage>[
          ...initialProject.projectAudit.chatMessages,
          userMessage,
        ],
      ),
    );
    _project = withUserMsg;
    _isSending = true;
    _sendingProjectAudit = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Audit transversal 360° du projet…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final report = ProjectAuditAnalyzer.analyze(
      withUserMsg,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
      domainCatalog: _domainCatalog,
    );

    var currentPrompt = ProjectAuditAiAgent.buildTurnPrompt(
      project: withUserMsg,
      report: report,
      history: withUserMsg.projectAudit.chatMessages,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
    );

    final turnToolTraces = <VibeToolTrace>[];
    final registry = _buildProjectReviewRegistry(
      ProjectAuditAiAgent.toolNames,
    );

    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.reviewExport,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Consolidation des constats d’audit projet…',
            writingStatus: 'Rédaction du diagnostic…',
            systemInstructionOverride: ProjectAuditAiAgent.systemInstruction,
            staticGuideOverride: ProjectAuditAiAgent.staticGuide,
            allowedToolNames: ProjectAuditAiAgent.toolNames,
            contextScopeKey: _projectAuditContextKey,
            contextTitle: 'Auditeur Projet IA',
          );

          final baseProject = _project;
          if (baseProject == null) return;
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);

          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            final stoppedMsg = SpecChatMessage(
              id: 'audmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partial.isNotEmpty
                  ? '$partial\n\n[Audit IA interrompu par l’utilisateur.]'
                  : 'Audit IA interrompu par l’utilisateur.',
              toolTraces: traces,
            );
            final stoppedProject = baseProject.copyWith(
              projectAudit: baseProject.projectAudit.copyWith(
                chatMessages: <SpecChatMessage>[
                  ...baseProject.projectAudit.chatMessages,
                  stoppedMsg,
                ],
              ),
            );
            _project = stoppedProject;
            await _persistProject(stoppedProject);
            return;
          }

          var workingProject = baseProject;
          var patchSummary = '';
          if (response.specPatch != null && response.specPatch!.isNotEmpty) {
            final applied = ProjectAuditAiAgent.applyPatch(
              baseProject,
              response.specPatch!,
            );
            if (applied.project != baseProject) {
              _pushUndo(initialProject);
              workingProject = applied.project;
              patchSummary = applied.summary;
            }
          }

          final assistantMsg = SpecChatMessage(
            id: 'audmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            toolTraces: traces,
          );
          final finalProject = workingProject.copyWith(
            projectAudit: workingProject.projectAudit.copyWith(
              chatMessages: <SpecChatMessage>[
                ...workingProject.projectAudit.chatMessages,
                assistantMsg,
              ],
            ),
          );
          _project = finalProject;
          await _persistProject(finalProject);
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge ProjectAudit IA] Tentative ${attempt + 1} : $cause',
            stack,
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement un objet JSON valide.';
            continue;
          }
          final baseProject = _project;
          if (baseProject != null) {
            final errMsg = SpecChatMessage(
              id: 'audmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: 'Échec de l’audit IA : $cause',
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            );
            final erroredProject = baseProject.copyWith(
              projectAudit: baseProject.projectAudit.copyWith(
                chatMessages: <SpecChatMessage>[
                  ...baseProject.projectAudit.chatMessages,
                  errMsg,
                ],
              ),
            );
            _project = erroredProject;
            await _persistProject(erroredProject);
          }
          _lastError = cause;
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
      _sendingProjectAudit = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  // ===========================================================================
  // Chat IA de la page « Recherche de projet / évolution »
  // ===========================================================================

  /// Met à jour les filtres actifs de la page « Recherche de projet ».
  ///
  /// Lorsque [fromAiTool] vaut `true`, incrémente [projectSearchFilterRevision]
  /// pour que `ProjectSearchView` synchronise immédiatement ses champs de saisie.
  void updateProjectSearchFilters(
    ProjectSearchFilterState filters, {
    bool fromAiTool = false,
    bool notify = true,
  }) {
    final changed = _projectSearchFilters != filters;
    _projectSearchFilters = filters;
    if (fromAiTool) {
      _projectSearchFilterRevision++;
    }
    if (notify && (changed || fromAiTool)) {
      notifyListeners();
    }
  }

  /// Envoie un message à l'Assistant IA de recherche de projets.
  Future<void> sendProjectSearchMessage(
    String text, {
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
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
              ? 'Pose-moi des questions courtes pour affiner ma recherche de projet.'
              : 'Analyse les pièces jointes et trouve les projets correspondants.');
    await _runProjectSearchTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      activeFilters: activeFilters,
      nowProvider: nowProvider,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `askUser` du chat de recherche de projets.
  Future<void> submitProjectSearchAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = _projectSearchChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runProjectSearchTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      activeFilters: activeFilters,
      nowProvider: nowProvider,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire `askUser` du chat de recherche de projets avec les valeurs par défaut.
  Future<void> skipProjectSearchAskUser(
    String messageId, {
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
  }) async {
    if (_isSending) return;
    final target = _projectSearchChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runProjectSearchTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      activeFilters: activeFilters,
      nowProvider: nowProvider,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat de recherche de projets.
  Future<void> retryLastProjectSearchTurn({
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
  }) async {
    if (_isSending) return;
    final lastUser = _projectSearchChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et réponds à ma recherche.',
      ),
    );
    await _runProjectSearchTurn(
      userDisplayText: 'Reprise de la recherche suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      activeFilters: activeFilters,
      nowProvider: nowProvider,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA de recherche de projets.
  void clearProjectSearchChat() {
    if (_isSending) return;
    _lastSentAiContexts.remove(_projectSearchContextKey);
    _projectSearchChatMessages = const <SpecChatMessage>[];
    notifyListeners();
  }

  void _setProjectSearchChatMessages(List<SpecChatMessage> next) {
    _projectSearchChatMessages = List<SpecChatMessage>.unmodifiable(next);
    notifyListeners();
  }

  Future<void> _runProjectSearchTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (activeFilters != null) {
      updateProjectSearchFilters(activeFilters, notify: false);
    }
    final clock = nowProvider ?? DateTime.now;
    String buildPrompt({required bool afterReply}) =>
        ProjectSearchAiAgent.buildTurnPrompt(
          projects: _recentProjects,
          domainCatalog: _domainCatalog,
          activeFilters: _projectSearchFilters,
          history: _projectSearchChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          now: clock(),
          activeProject: _project,
          companyGlossary: _companyGlossary,
          forceFollowUpQuestions: forceFollowUpQuestions,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'psmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    void append(SpecChatMessage message) =>
        _setProjectSearchChatMessages([..._projectSearchChatMessages, message]);

    const effectiveTools = ProjectSearchAiAgent.toolNames;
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
          readWorkspaceProjects: () => _recentProjects,
          onLoadWorkspaceProject: (projectId) => _store.loadProject(projectId),
          onHybridSearchWorkspace: hybridSearchWorkspace,
          onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
          readProjectSearchFilters: () => _projectSearchFilters,
          onApplyProjectSearchFilters: (next) =>
              updateProjectSearchFilters(next, fromAiTool: true),
          onOpenWorkspaceProject:
              (projectId, {destination = 'activate'}) async {
                await openProject(projectId);
                if (_project?.id != projectId) return false;
                _projectSearchOpenRequest = (
                  projectId: projectId,
                  destination: destination,
                  revision: ++_projectSearchOpenRevision,
                );
                notifyListeners();
                return true;
              },
          onRenameWorkspaceProject: ({projectId, required newName}) async {
            final targetId = projectId ?? _project?.id ?? '';
            final prevName = (_project?.id == targetId)
                ? (_project?.name ?? '')
                : (_recentProjects
                          .where((p) => p.id == targetId)
                          .firstOrNull
                          ?.name ??
                      '');
            final ok = await renameProject(
              projectId: targetId,
              name: newName,
            );
            return (
              renamed: ok,
              previousName: prevName,
              newName: newName.trim(),
              projectId: targetId,
            );
          },
          readNow: clock,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: effectiveTools,
        );

    _isSending = true;
    _sendingProjectSearch = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Recherche dans les projets du workspace…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    _setProjectSearchChatMessages([
      for (final message in _projectSearchChatMessages)
        if (message.id == answered?.id) answered! else message,
      userMessage,
    ]);

    try {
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
            patchStatus: 'Application des filtres de recherche…',
            systemInstructionOverride: ProjectSearchAiAgent.systemInstruction,
            staticGuideOverride: ProjectSearchAiAgent.staticGuide,
            allowedToolNames: effectiveTools,
            contextScopeKey: _projectSearchContextKey,
            contextTitle: 'Assistant Recherche de Projets',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            append(
              SpecChatMessage(
                id: 'psmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Recherche IA interrompue par l’utilisateur.]'
                    : 'Recherche IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;
          append(
            SpecChatMessage(
              id: 'psmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: traces,
              askUser: response.askUser,
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge ProjectSearch IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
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
                  idea: 'Recherche de projets',
                  name: 'Recherche',
                  id: 'project_search_retry',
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
          append(
            SpecChatMessage(
              id: 'psmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Assistant Recherche de Projets '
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
      _sendingProjectSearch = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Assistant Recherche de Projets ».
  SpecAiContextInspection inspectProjectSearchAiContext({
    ProjectSearchFilterState? activeFilters,
    DateTime Function()? nowProvider,
  }) {
    final effectiveFilters = activeFilters ?? _projectSearchFilters;
    final prompt = ProjectSearchAiAgent.buildTurnPrompt(
      projects: _recentProjects,
      domainCatalog: _domainCatalog,
      activeFilters: effectiveFilters,
      history: _projectSearchChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      now: (nowProvider ?? DateTime.now)(),
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    const allowedTools = ProjectSearchAiAgent.toolNames;
    final tools = _previewToolDeclarations(
      toolNames: allowedTools,
      allowedToolNames: allowedTools,
    );
    return _buildInspection(
      scopeKey: _projectSearchContextKey,
      title: 'Assistant Recherche de Projets',
      systemInstruction: ProjectSearchAiAgent.systemInstruction,
      staticGuide: ProjectSearchAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }
}
