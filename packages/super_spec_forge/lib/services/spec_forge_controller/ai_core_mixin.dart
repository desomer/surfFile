part of '../spec_forge_controller.dart';

String _buildAskUserPromptInput(String summary, Map<String, Object?> answers) {
  if (VibeAskUserRequest.extractRejectedIds(answers).isEmpty) {
    return summary;
  }
  return '$summary\n(Ne tiens pas compte des questions marquées '
      '« Question rejetée (ignorée) » et ne les repose pas.)';
}

String _describeErrorCause(Object error) {
  if (error is FormatException) {
    return SpecAgentResponse.formatDiagnostic(error);
  }
  if (error is ArgumentError) return error.message?.toString() ?? '$error';
  if (error is StateError) return error.message;
  return error.toString();
}

// ===========================================================================
// Inspection du contexte IA (aperçu en direct + dernier envoi réel)
// ===========================================================================

const String _previewPlaceholderUserInput =
    '<Votre prochain message utilisateur>';

const String _globalContextKey = 'global';

const String _portfolioContextKey = 'portfolio';

const String _projectAuditContextKey = 'project_audit';

const String _securityDesignContextKey = 'security_design';

const String _glossaryContextKey = 'glossary';

const String _glossaryGovernanceContextKey = 'glossary_governance';

const String _adrContextKey = 'adr';

const String _runContextKey = 'run';

const String _projectSearchContextKey = 'project_search';

String _ruleDetailContextKey(String ruleId) => 'ruleDetail:$ruleId';

String _domainContractsContextKey(String domainId) =>
    'domainContracts:$domainId';

String _domainModelContextKey(String domainId, String entryId) =>
    'domainModel:$domainId/$entryId';

String _domainLayerContextKey(String domainId, String entryId) =>
    'domainLayer:$domainId/$entryId';

String _useCaseContextKey(String domainId) => 'useCase:$domainId';

String _inboundContextKey(String domainId) => 'inbound:$domainId';

String _outboundContextKey(String domainId) => 'outbound:$domainId';

String _systemsServicesContextKey(String domainId) =>
    'systemsServices:$domainId';

String _frontendDesignContextKey(
  String domainId,
  FrontendDesignWorkspaceMode mode,
) => 'frontendDesign:${_frontendDesignScopeKey(domainId, mode)}';

// ---------------------------------------------------------------------------
// Chat IA de l'atelier Urbanisation & Context Map
// ---------------------------------------------------------------------------

const String _architectureContextKey = 'architecture_context_map';

const String _domainManagementContextKey = 'domain_management';

/// Moteur IA partagé : streaming des agents, registre d’outils, aperçus JS purs et enregistrement des contextes IA.
mixin _SpecForgeAiCoreMixin
    on _SpecForgeControllerBase, _SpecForgeWorkspaceMixin {
  /// Exécute un tour conversationnel LLM + Tools spécialisé pour composer
  /// intelligemment une vue du « Plan interactif du SI » ([ArchitecturePlanView]).
  Future<PlanAiLensTurnResult> askArchitecturePlanAi({
    required String prompt,
    required PlanGroupingMode currentGroupingMode,
    required PlanZoomDepth currentZoomDepth,
    required ArchitecturePlanFilter currentFilters,
    required bool showEdges,
    required bool hideEmptyContainers,
    String? activeFlowId,
    PlanLayoutPlan? currentLayoutPlan,
    VibeQuestioningLevel questioningLevel = VibeQuestioningLevel.none,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
    List<({String role, String text})> history = const [],
    void Function(String status, List<VibeToolTrace> traces)? onProgress,
  }) {
    return ArchitecturePlanAiAgent.runTurn(
      aiService: _aiService,
      catalog: _domainCatalog,
      currentGroupingMode: currentGroupingMode,
      currentZoomDepth: currentZoomDepth,
      currentFilters: currentFilters,
      showEdges: showEdges,
      hideEmptyContainers: hideEmptyContainers,
      activeFlowId: activeFlowId,
      currentLayoutPlan: currentLayoutPlan,
      liveSnapshot: _architecturePlanSnapshot,
      speedMode: _speedMode,
      questioningLevel: questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      userPrompt: prompt,
      history: history,
      onProgress: onProgress,
    );
  }

  /// Retourne le code JavaScript pur mis en cache pour la session courante, ou `null`.
  String? pureJsPreviewOf(String cacheKey) => _pureJsPreviewCache[cacheKey];

  /// Enregistre en mémoire (pour la session courante uniquement) le code JavaScript
  /// pur associé à [cacheKey].
  void setPureJsPreview(String cacheKey, String code) {
    if (code.trim().isEmpty) {
      _pureJsPreviewCache.remove(cacheKey);
      return;
    }
    _pureJsPreviewCache[cacheKey] = code;
  }

  /// Diffuse en flux le code JavaScript pur généré à la demande par l'IA pour
  /// un [ApplicationUseCaseSpec] et met à jour le cache mémoire de session.
  Stream<String> streamPureJsPreviewForUseCase({
    required FunctionalDomain domain,
    required ApplicationUseCaseSpec useCase,
  }) {
    final cacheKey = SpecForgeController.pureJsPreviewCacheKeyForUseCase(
      domain.id,
      useCase.id,
    );
    final prompt = UseCaseJsPreviewAi.buildUseCasePrompt(
      domain: domain,
      useCase: useCase,
    );
    return _streamPureJsPreview(
      cacheKey: cacheKey,
      prompt: prompt,
      systemInstruction: UseCaseJsPreviewAi.systemInstruction,
    );
  }

  /// Diffuse en flux le code JavaScript pur généré à la demande par l'IA pour
  /// une [OrchestrationSagaSpec] et met à jour le cache mémoire de session.
  Stream<String> streamPureJsPreviewForSaga({
    required FunctionalDomain domain,
    required OrchestrationSagaSpec saga,
  }) {
    final cacheKey = SpecForgeController.pureJsPreviewCacheKeyForSaga(
      domain.id,
      saga.id,
    );
    final prompt = UseCaseJsPreviewAi.buildSagaPrompt(
      domain: domain,
      saga: saga,
    );
    return _streamPureJsPreview(
      cacheKey: cacheKey,
      prompt: prompt,
      systemInstruction: UseCaseJsPreviewAi.systemInstruction,
    );
  }

  /// Diffuse en flux le code JavaScript pur généré à la demande par l'IA pour
  /// la Couche Domain complète ou une fiche unitaire de [entry] et met à jour
  /// le cache mémoire de session.
  Stream<String> streamPureJsPreviewForDomainLayer({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    String? itemScope,
    required String prompt,
  }) {
    final cacheKey = SpecForgeController.pureJsPreviewCacheKeyForDomainLayer(
      domain.id,
      entry.id,
      itemScope: itemScope,
    );
    return _streamPureJsPreview(
      cacheKey: cacheKey,
      prompt: prompt,
      systemInstruction: DomainLayerJsPreviewAi.systemInstruction,
    );
  }

  Stream<String> _streamPureJsPreview({
    required String cacheKey,
    required String prompt,
    required String systemInstruction,
  }) async* {
    final stream = _aiService.streamTurn(
      stage: SpecForgeStage.vision,
      prompt: prompt,
      speedMode: _speedMode,
      enforceJsonResponse: false,
      systemInstructionOverride: systemInstruction,
      staticGuideOverride: '',
    );

    var accumulated = '';
    await for (final event in stream) {
      if (event.accumulatedText.isNotEmpty) {
        accumulated = event.accumulatedText;
      } else if (event.deltaText.isNotEmpty) {
        accumulated += event.deltaText;
      }
      final cleaned = UseCaseJsPreviewAi.extractJavaScriptCode(accumulated);
      if (cleaned.isNotEmpty) {
        _pureJsPreviewCache[cacheKey] = cleaned;
        yield cleaned;
      }
    }

    final finalCode = UseCaseJsPreviewAi.extractJavaScriptCode(accumulated);
    if (finalCode.isNotEmpty) {
      _pureJsPreviewCache[cacheKey] = finalCode;
    }
  }

  /// Stoppe immédiatement la réflexion / génération IA en cours.
  void stopAiGeneration() {
    if (!_isSending) return;
    _stopRequested = true;
    debugPrint(
      '[SpecForge IA] Réflexion interrompue par l’utilisateur (${_sendingStage?.agentTitle ?? _sendingUxStage?.agentTitle ?? _sendingQaStage?.agentTitle ?? 'agent'}).',
    );
    final sub = _activeStreamSubscription;
    _activeStreamSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final completer = _activeStreamCompleter;
    _activeStreamCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  VibeAppToolRegistry _buildProjectToolRegistry({
    required SpecForgeProject Function() readWorkingProject,
    required void Function(SpecForgeProject next) writeWorkingProject,
    Set<String>? toolNames,
  }) {
    if (_customToolRegistry != null) return _customToolRegistry;
    return SpecForgeToolRegistry.build(
      readProject: readWorkingProject,
      readCompanyGlossary: () => _companyGlossary,
      readGlossaryGovernance: () => _glossaryGovernance,
      readDomainCatalog: () => _domainCatalog,
      readModelPreferences: () => _modelPreferences,
      readEnterpriseRateCard: () => _enterpriseRateCard,
      onHybridSearchWorkspace: hybridSearchWorkspace,
      onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
      onUpdateProject: (updated) async {
        ensureClosedFeaturesUntouched(updated);
        _pushUndo(readWorkingProject());
        writeWorkingProject(updated);
        _project = updated;
        notifyListeners();
        await _persistProject(updated);
      },
      onNavigateStage: (targetStage) async {
        final moved = readWorkingProject().moveToStage(targetStage);
        writeWorkingProject(moved);
        _project = moved;
        notifyListeners();
      },
      onFocusObject: focusBusinessObject,
      onFocusSelection: focusBusinessSelection,
      onFocusEventStormFlow: focusEventStormFlow,
      onFocusExampleStory: focusExampleStory,
      onFilterBusinessObjects: setBusinessObjectFilter,
      onRunUxCoherenceAudit: (p) =>
          UxCoherenceAnalyzer.analyze(p, companyGlossary: _companyGlossary),
      onFocusUxItem: ({stage, journeyId, routeId, screenId, documentId, zone}) {
        var stageChanged = false;
        final currentWorking = readWorkingProject();
        if (stage != null) {
          final movedUx = currentWorking.uxSpec.moveToStage(stage);
          if (movedUx != currentWorking.uxSpec) {
            final nextProject = currentWorking.copyWith(uxSpec: movedUx);
            writeWorkingProject(nextProject);
            _project = nextProject;
            stageChanged = true;
          }
        }
        final nextScreenId =
            screenId ?? (zone != null ? _focusedScreenId : null);
        final hadFocusChange =
            _focusedJourneyId != journeyId ||
            _focusedRouteId != routeId ||
            _focusedScreenId != nextScreenId ||
            _focusedDocumentId != documentId ||
            _focusedScreenZone != zone;
        if (hadFocusChange) {
          focusUxItem(
            journeyId: journeyId,
            routeId: routeId,
            screenId: nextScreenId,
            documentId: documentId,
            zone: zone,
          );
        } else if (stageChanged) {
          notifyListeners();
        }
      },
      onRunQaCoherenceAudit: (p) =>
          QaCoherenceAnalyzer.analyze(p, companyGlossary: _companyGlossary),
      onFocusQaItem: ({stage, fixtureId, featureId, scenarioId, tddSuiteId}) {
        var stageChanged = false;
        final currentWorking = readWorkingProject();
        if (stage != null) {
          final movedQa = currentWorking.qaSpec.moveToStage(stage);
          if (movedQa != currentWorking.qaSpec) {
            final nextProject = currentWorking.copyWith(qaSpec: movedQa);
            writeWorkingProject(nextProject);
            _project = nextProject;
            stageChanged = true;
          }
        }
        final nextFeatureId =
            featureId ?? (scenarioId != null ? _focusedFeatureId : null);
        final hadFocusChange =
            _focusedFixtureId != fixtureId ||
            _focusedFeatureId != nextFeatureId ||
            _focusedScenarioId != scenarioId ||
            _focusedTddSuiteId != tddSuiteId;
        if (hadFocusChange) {
          focusQaItem(
            fixtureId: fixtureId,
            featureId: nextFeatureId,
            scenarioId: scenarioId,
            tddSuiteId: tddSuiteId,
          );
        } else if (stageChanged) {
          notifyListeners();
        }
      },
      onRunCostCoherenceAudit: CostCoherenceAnalyzer.analyze,
      onFocusCostItem: ({stage, profileId, wbsItemId, runItemId, riskItemId}) {
        var stageChanged = false;
        final currentWorking = readWorkingProject();
        if (stage != null) {
          final movedCost = currentWorking.costSpec.moveToStage(stage);
          if (movedCost != currentWorking.costSpec) {
            final nextProject = currentWorking.copyWith(costSpec: movedCost);
            writeWorkingProject(nextProject);
            stageChanged = true;
          }
        }
        final hadFocusChange =
            _focusedCostProfileId != profileId ||
            _focusedWbsItemId != wbsItemId ||
            _focusedRunItemId != runItemId ||
            _focusedRiskItemId != riskItemId;
        if (hadFocusChange) {
          focusCostItem(
            profileId: profileId,
            wbsItemId: wbsItemId,
            runItemId: runItemId,
            riskItemId: riskItemId,
          );
        } else if (stageChanged) {
          notifyListeners();
        }
      },
      readAdrCatalog: () => _adrCatalog,
      readAdrFocus: () => adrFocusSnapshot,
      readWorkspaceProjects: () => _recentProjects,
      onRenameWorkspaceProject: ({projectId, required newName}) async {
        final trimmed = newName.trim();
        if (trimmed.isEmpty) {
          return (
            renamed: false,
            previousName: '',
            newName: '',
            projectId: projectId ?? '',
          );
        }
        final working = readWorkingProject();
        if (projectId == null || projectId == working.id) {
          final previousName = working.name;
          if (previousName == trimmed) {
            return (
              renamed: true,
              previousName: previousName,
              newName: trimmed,
              projectId: working.id,
            );
          }
          final next = working.copyWith(name: trimmed);
          _pushUndo(working);
          writeWorkingProject(next);
          _project = next;
          notifyListeners();
          await _persistProject(next);
          return (
            renamed: true,
            previousName: previousName,
            newName: trimmed,
            projectId: working.id,
          );
        }
        final prevSummary = _recentProjects
            .where((p) => p.id == projectId)
            .firstOrNull;
        final ok = await renameProject(projectId: projectId, name: trimmed);
        return (
          renamed: ok,
          previousName: prevSummary?.name ?? '',
          newName: trimmed,
          projectId: projectId,
        );
      },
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
      onUpdateDomainCatalog: updateDomainCatalog,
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
      readRunCatalog: () => _runCatalog,
      readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
      readWorkshopCollabIndex: () => _workshopCollabIndex,
      readWorkshopCollabCache: () => _workshopCollabSessionsCache,
      toolNames: toolNames,
    );
  }

  List<VibeToolDeclaration> _resolveEffectiveToolDeclarations(
    VibeAppToolRegistry registry,
    Set<String>? allowedToolNames,
  ) {
    if (allowedToolNames == null) return registry.declarations;
    return [
      for (final decl in registry.declarations)
        if (allowedToolNames.contains(decl.name) ||
            (!SpecForgeToolRegistry.specToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.uxToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.qaToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.costToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.adrToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.systemsCapabilitiesToolNames.contains(
                  decl.name,
                ) &&
                !SpecForgeToolRegistry.contextMapWorkshopToolNames.contains(
                  decl.name,
                ) &&
                !SpecForgeToolRegistry.designDeepReadToolNames.contains(
                  decl.name,
                ) &&
                !SpecForgeToolRegistry.workspaceGovernanceReadToolNames
                    .contains(decl.name) &&
                !SpecForgeToolRegistry.runToolNames.contains(decl.name) &&
                !SpecForgeToolRegistry.projectSearchToolNames.contains(
                  decl.name,
                ) &&
                !SpecForgeToolRegistry.codebaseReadToolNames.contains(
                  decl.name,
                )))
          decl,
    ];
  }

  /// Diffuse un tour IA avec function calling : exécute les appels d'outils de
  /// [registry] (tracés dans [toolTraces] et le flux) jusqu'à la réponse JSON
  /// finale, en au plus [maxToolRounds] rounds. Partagé par les agents de la
  /// spec, de l'atelier UX, de l'atelier QA et des modèles de domaine ; renvoie `null` si
  /// l'utilisateur a arrêté la génération, [parser] conservant le texte du
  /// dernier round.
  Future<SpecAgentResponse?> _streamAgentResponse({
    required SpecStreamParser parser,
    required SpecForgeStage stage,
    required String prompt,
    required List<VibeChatAttachment> attachments,
    required VibeAppToolRegistry registry,
    required List<VibeToolTrace> toolTraces,
    String patchStatus = 'Structuration des spécifications…',
    String writingStatus = 'Rédaction en cours…',
    String? systemInstructionOverride,
    String? staticGuideOverride,
    Set<String>? allowedToolNames,
    String? contextScopeKey,
    String? contextTitle,
    int maxToolRounds = SpecForgeController.maxToolRounds,
  }) async {
    var roundPrompt = prompt;
    final effectiveDeclarations = _resolveEffectiveToolDeclarations(
      registry,
      allowedToolNames,
    );
    final resolvedSystemInstruction =
        systemInstructionOverride ??
        GeminiSpecAiService.defaultSystemInstructionFor(stage);
    final resolvedStaticGuide =
        staticGuideOverride ?? GeminiSpecAiService.defaultStaticGuideFor(stage);
    final conversationContents = <Map<String, Object?>>[
      <String, Object?>{
        'role': 'user',
        'parts': GeminiRestClient.buildUserParts(prompt, attachments),
      },
    ];

    for (var round = 0; round <= maxToolRounds; round++) {
      if (_stopRequested) return null;
      final allowTools = round < maxToolRounds;
      final activeTools = allowTools
          ? effectiveDeclarations
          : const <VibeToolDeclaration>[];
      if (contextScopeKey != null) {
        _recordSentAiContext(
          scopeKey: contextScopeKey,
          title: contextTitle ?? stage.agentTitle,
          systemInstruction: resolvedSystemInstruction,
          staticGuide: resolvedStaticGuide,
          prompt: prompt,
          tools: activeTools,
          attachments: attachments,
          conversationContents: conversationContents,
          enforceJsonResponse: !allowTools,
        );
      }
      parser.reset();
      var nativeCalls = const <VibeToolCall>[];
      var rawModelParts = const <Map<String, Object?>>[];

      final completer = Completer<void>();
      _activeStreamCompleter = completer;
      _beginActiveStreamRound();
      _activeStreamSubscription = _aiService
          .streamTurn(
            stage: stage,
            prompt: roundPrompt,
            attachments: attachments,
            speedMode: _speedMode,
            tools: activeTools,
            conversationContents: conversationContents,
            enforceJsonResponse: !allowTools,
            systemInstructionOverride: systemInstructionOverride,
            staticGuideOverride: staticGuideOverride,
          )
          .listen(
            (event) {
              _recordActiveStreamEvent(event);
              if (_stopRequested) return;
              if (event.functionCalls.isNotEmpty) {
                nativeCalls = event.functionCalls;
              }
              if (event.rawModelParts.isNotEmpty) {
                rawModelParts = event.rawModelParts;
              }
              if (event.deltaText.isNotEmpty) {
                final snap = parser.addChunk(event.deltaText);
                _streamingMessage = snap.message;
                if (snap.hasAskUser) {
                  _streamingStatus = 'Préparation des questions…';
                } else if (snap.hasCostPatch) {
                  _streamingStatus = 'Mise à jour du chiffrage FinOps…';
                } else if (snap.hasQaPatch) {
                  _streamingStatus = 'Mise à jour des tests BDD / TDD…';
                } else if (snap.hasUxPatch || snap.hasSpecPatch) {
                  _streamingStatus = patchStatus;
                } else if (snap.message != null) {
                  _streamingStatus = writingStatus;
                }
                notifyListeners();
              }
            },
            onError: (Object error, StackTrace stack) {
              _activeStreamSubscription = null;
              if (!completer.isCompleted) {
                completer.completeError(error, stack);
              }
            },
            onDone: () {
              _activeStreamSubscription = null;
              if (!completer.isCompleted) {
                completer.complete();
              }
            },
            cancelOnError: true,
          );

      await completer.future;
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      if (_stopRequested) return null;

      List<VibeToolCall> callsToRun = nativeCalls;
      SpecAgentResponse? roundParsed;
      if (callsToRun.isEmpty && parser.rawText.trim().isNotEmpty) {
        roundParsed = SpecAgentResponse.parse(parser.rawText);
        if (roundParsed.uxPatch == null &&
            roundParsed.qaPatch == null &&
            roundParsed.costPatch == null &&
            roundParsed.specPatch == null &&
            roundParsed.toolCalls.isNotEmpty) {
          callsToRun = roundParsed.toolCalls;
        }
      }

      if (callsToRun.isEmpty || !allowTools) {
        return roundParsed ?? SpecAgentResponse.parse(parser.rawText);
      }

      _streamingMessage = null;
      _streamingStatus = 'Outil : ${callsToRun.map((c) => c.name).join(', ')}…';
      notifyListeners();

      final results = await registry.executeAll(callsToRun);
      for (var i = 0; i < callsToRun.length; i++) {
        final call = callsToRun[i];
        final res = results[i];
        final summary = SpecForgeToolRegistry.summarizeResult(call, res);
        toolTraces.add(
          VibeToolTrace(
            name: call.name,
            arguments: call.arguments,
            isError: res.isError,
            summary: summary,
          ),
        );
        debugPrint('[SpecForge IA Tool] ${call.name} -> $summary');
      }
      _streamingToolTraces = List<VibeToolTrace>.unmodifiable(toolTraces);
      notifyListeners();

      conversationContents.add(<String, Object?>{
        'role': 'model',
        'parts': rawModelParts.isNotEmpty
            ? rawModelParts
            : <Map<String, Object?>>[
                for (final c in callsToRun)
                  <String, Object?>{'functionCall': c.toGeminiFunctionCall()},
              ],
      });
      conversationContents.add(<String, Object?>{
        'role': 'user',
        'parts': <Map<String, Object?>>[
          for (final r in results)
            <String, Object?>{
              'functionResponse': <String, Object?>{
                'name': r.name,
                'response': r.toGeminiFunctionResponsePayload(),
              },
            },
          for (final r in results)
            for (final att in r.attachments)
              if (att.isImage && att.bytes.isNotEmpty) ...<Map<String, Object?>>[
                <String, Object?>{
                  'text':
                      'Image retournée par l’outil ${r.name} : "${att.name}" (${att.mimeType})',
                },
                <String, Object?>{
                  'inlineData': <String, Object?>{
                    'mimeType': att.mimeType,
                    'data': base64Encode(att.bytes),
                  },
                },
              ],
        ],
      });
      roundPrompt =
          '$roundPrompt\n\nRÉSULTATS DES OUTILS (round ${round + 1}) :\n'
          '${jsonEncode([for (final r in results) r.toJson()])}\n'
          'Poursuis ou conclus maintenant avec la réponse JSON finale.';
    }
    return null;
  }

  /// Fusionne [project.briefDocuments] avec [attachments] lorsque [includeBriefDocuments]
  /// est demandé (option directe), en dédupliquant sur nom + type MIME + taille.
  List<VibeChatAttachment> _mergeBriefDocumentsIfRequested(
    SpecForgeProject project,
    List<VibeChatAttachment> attachments,
    bool includeBriefDocuments,
  ) {
    if (!includeBriefDocuments || project.briefDocuments.isEmpty) {
      return attachments;
    }
    final merged = List<VibeChatAttachment>.from(project.briefDocuments);
    for (final att in attachments) {
      final duplicate = merged.any(
        (existing) =>
            existing.name == att.name &&
            existing.mimeType == att.mimeType &&
            existing.bytes.length == att.bytes.length &&
            existing.textContent == att.textContent,
      );
      if (!duplicate) {
        merged.add(att);
      }
    }
    return merged;
  }

  String _specStageContextKey(SpecForgeStage stage) =>
      'spec:${_project?.activeFeatureId ?? 'default'}:${stage.name}';
  String _uxStageContextKey(UxForgeStage stage) =>
      'ux:${_project?.activeFeatureId ?? 'default'}:${_uxScopeMode.name}:${stage.name}';
  String _qaStageContextKey(QaForgeStage stage) =>
      'qa:${_project?.activeFeatureId ?? 'default'}:${stage.name}';
  String _costStageContextKey(CostForgeStage stage) {
    final current = _project;
    final effMode = current == null
        ? _costScopeMode
        : CostProjectAggregator.effectiveScopeMode(current, _costScopeMode);
    if (effMode == CostWorkspaceScopeMode.wholeProject) {
      return 'cost:wholeProject:${stage.name}';
    }
    return 'cost:${current?.activeFeatureId ?? 'default'}:${stage.name}';
  }
  String _valueObjectsContextKey({
    required ValueObjectScope scope,
    String? domainId,
  }) => 'valueObjects:${_valueObjectsScopeKey(scope, domainId)}';

  void _recordSentAiContext({
    required String scopeKey,
    required String title,
    required String systemInstruction,
    required String staticGuide,
    required String prompt,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    List<Map<String, Object?>> conversationContents =
        const <Map<String, Object?>>[],
    required bool enforceJsonResponse,
  }) {
    _lastSentAiContexts[scopeKey] = SpecAiContextSnapshot(
      scopeKey: scopeKey,
      title: title,
      isLivePreview: false,
      capturedAt: DateTime.now().toUtc(),
      speedMode: _speedMode,
      questioningLevel: _questioningLevel,
      enforceJsonResponse: enforceJsonResponse,
      systemInstruction: systemInstruction,
      audienceDirective: SpecAiProviderSettings.buildAudienceDirective(
        role: _chatRole,
        level: _chatLevel,
        prism: _prism,
      ),
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
      attachments: [
        for (final a in attachments)
          SpecAiContextAttachmentSummary.fromAttachment(a),
      ],
      conversationContents: conversationContents,
    );
  }

  List<VibeToolDeclaration> _previewToolDeclarations({
    Set<String>? toolNames,
    Set<String>? allowedToolNames,
    bool requireActiveProject = false,
  }) {
    if (requireActiveProject &&
        _project == null &&
        _customToolRegistry == null) {
      return const <VibeToolDeclaration>[];
    }
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readGlossaryGovernance: () => _glossaryGovernance,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readEnterpriseRateCard: () => _enterpriseRateCard,
          readAdrCatalog: () => _adrCatalog,
          readAdrFocus: () => adrFocusSnapshot,
          readContextMapFocus: () => contextMapFocusSnapshot,
          readArchitecturePlanSnapshot: () => architecturePlanSnapshot,
          readRunCatalog: () => _runCatalog,
          readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
          readWorkshopCollabIndex: () => _workshopCollabIndex,
          readWorkshopCollabCache: () => _workshopCollabSessionsCache,
          readWorkspaceProjects: () => _recentProjects,
          onHybridSearchWorkspace: hybridSearchWorkspace,
          onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: toolNames,
        );
    return _resolveEffectiveToolDeclarations(registry, allowedToolNames);
  }

  SpecAiContextInspection _buildInspection({
    required String scopeKey,
    required String title,
    required String systemInstruction,
    required String staticGuide,
    required String prompt,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    bool? enforceJsonResponse,
  }) {
    final preview = SpecAiContextSnapshot(
      scopeKey: scopeKey,
      title: title,
      isLivePreview: true,
      capturedAt: DateTime.now().toUtc(),
      speedMode: _speedMode,
      questioningLevel: _questioningLevel,
      enforceJsonResponse: enforceJsonResponse ?? tools.isEmpty,
      systemInstruction: systemInstruction,
      audienceDirective: SpecAiProviderSettings.buildAudienceDirective(
        role: _chatRole,
        level: _chatLevel,
        prism: _prism,
      ),
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
    );
    return SpecAiContextInspection(
      preview: preview,
      lastSent: _lastSentAiContexts[scopeKey],
    );
  }
}
