part of '../spec_forge_controller.dart';

/// Inspection en direct et historique du dernier contexte IA envoyé pour tous les ateliers.
mixin _SpecForgeAiInspectionMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin,
        _SpecForgeDesignDomainsMixin,
        _SpecForgeDesignOrchestrationMixin,
        _SpecForgeDesignSystemsMixin,
        _SpecForgeDesignValueObjectsMixin,
        _SpecForgeDesignFrontendMixin {
  /// Inspecte le contexte IA complet de l'étape active (ou [stage]) du wizard Spec.
  SpecAiContextInspection? inspectSpecStageAiContext([SpecForgeStage? stage]) {
    final current = _project;
    if (current == null) return null;
    final targetStage = stage ?? current.currentStage;
    final prompt = SpecPromptBuilder.buildTurnPrompt(
      project: current,
      stage: targetStage,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      companyGlossary: _companyGlossary,
      glossaryGovernance: _glossaryGovernance,
      domainCatalog: _domainCatalog,
      adrCatalog: _adrCatalog,
      modelPreferencesOverride: _modelPreferences,
      focusedObjectId: _focusedObjectId,
      focusedAttributePath: _focusedAttributePath,
      businessObjectFilter: _businessObjectFilter,
      focusedEventStormFlowId: _focusedEventStormFlowId,
      focusedEventStormNodeId: _focusedEventStormNodeId,
      focusedExampleStoryId: _focusedExampleStoryId,
    );
    final tools = _previewToolDeclarations();
    return _buildInspection(
      scopeKey: _specStageContextKey(targetStage),
      title: '${targetStage.agentTitle} · Étape Spec',
      systemInstruction: GeminiSpecAiService.defaultSystemInstructionFor(
        targetStage,
      ),
      staticGuide: GeminiSpecAiService.defaultStaticGuideFor(targetStage),
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat global de questions transverses.
  SpecAiContextInspection? inspectGlobalQuestionAiContext() {
    final current = _project;
    if (current == null) return null;
    final prompt = SpecPromptBuilder.buildGlobalQuestionPrompt(
      project: current,
      userInput: _previewPlaceholderUserInput,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations();
    return _buildInspection(
      scopeKey: _globalContextKey,
      title: 'Architecte Transverse · Questions globales',
      systemInstruction: SpecStageAgent.globalQuestionSystemInstruction,
      staticGuide: SpecForgeToolRegistry.toolsGuide(),
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet de l'étape UX active (ou [stage]).
  SpecAiContextInspection? inspectUxStageAiContext([UxForgeStage? stage]) {
    final current = _project;
    if (current == null) return null;
    final targetStage = stage ?? current.uxSpec.currentStage;
    final uxAgent = UxStageAgent.forStage(targetStage);
    final staticGuide =
        '${uxAgent.patchSchemaGuide}\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: SpecForgeToolRegistry.uxStageToolNames)}';
    final prompt = UxPromptBuilder.buildTurnPrompt(
      project: current,
      stage: targetStage,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: _uxScopeMode,
      focusedJourneyId: _focusedJourneyId,
      focusedRouteId: _focusedRouteId,
      focusedScreenId: _focusedScreenId,
      focusedDocumentId: _focusedDocumentId,
      focusedZone: _focusedScreenZone,
      toolNames: SpecForgeToolRegistry.uxStageToolNames,
    );
    final tools = _previewToolDeclarations(
      toolNames: SpecForgeToolRegistry.uxStageToolNames,
      allowedToolNames: SpecForgeToolRegistry.uxStageToolNames,
    );
    return _buildInspection(
      scopeKey: _uxStageContextKey(targetStage),
      title: '${targetStage.agentTitle} · Étape UX',
      systemInstruction: uxAgent.systemInstruction,
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet de l'étape QA active (ou [stage]).
  SpecAiContextInspection? inspectQaStageAiContext([QaForgeStage? stage]) {
    final current = _project;
    if (current == null) return null;
    final targetStage = stage ?? current.qaSpec.currentStage;
    final qaAgent = QaStageAgent.forStage(targetStage);
    final staticGuide =
        '${qaAgent.patchSchemaGuide}\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: SpecForgeToolRegistry.qaStageToolNames)}';
    final prompt = QaPromptBuilder.buildTurnPrompt(
      project: current,
      stage: targetStage,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      focusedFixtureId: _focusedFixtureId,
      focusedFeatureId: _focusedFeatureId,
      focusedScenarioId: _focusedScenarioId,
      focusedTddSuiteId: _focusedTddSuiteId,
      toolNames: SpecForgeToolRegistry.qaStageToolNames,
    );
    final tools = _previewToolDeclarations(
      toolNames: SpecForgeToolRegistry.qaStageToolNames,
      allowedToolNames: SpecForgeToolRegistry.qaStageToolNames,
    );
    return _buildInspection(
      scopeKey: _qaStageContextKey(targetStage),
      title: '${targetStage.agentTitle} · Étape QA',
      systemInstruction: qaAgent.systemInstruction,
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet de l'étape Chiffrage FinOps active (ou [stage]).
  SpecAiContextInspection? inspectCostStageAiContext([CostForgeStage? stage]) {
    final current = _project;
    if (current == null) return null;
    final effMode = CostProjectAggregator.effectiveScopeMode(
      current,
      _costScopeMode,
    );
    final activeCost = CostProjectAggregator.resolveEffectiveCostSpec(
      current,
      effMode,
    );
    final targetStage = stage ?? activeCost.currentStage;
    final costAgent = CostStageAgent.forStage(targetStage);
    final staticGuide = CostPromptBuilder.buildStaticGuide(targetStage);
    final prompt = CostPromptBuilder.buildTurnPrompt(
      project: current,
      stage: targetStage,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      enterpriseRateCard: _enterpriseRateCard,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: effMode,
      focusedProfileId: _focusedCostProfileId,
      focusedWbsItemId: _focusedWbsItemId,
      focusedRunItemId: _focusedRunItemId,
      focusedRiskItemId: _focusedRiskItemId,
      toolNames: SpecForgeToolRegistry.costStageToolNames,
    );
    final tools = _previewToolDeclarations(
      toolNames: SpecForgeToolRegistry.costStageToolNames,
      allowedToolNames: SpecForgeToolRegistry.costStageToolNames,
    );
    return _buildInspection(
      scopeKey: _costStageContextKey(targetStage),
      title: effMode == CostWorkspaceScopeMode.wholeProject
          ? '${targetStage.agentTitle} · Chiffrage Projet'
          : '${targetStage.agentTitle} · Étape Chiffrage',
      systemInstruction: costAgent.systemInstruction,
      staticGuide: staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat de découpage Produit (Initiatives & Features).
  SpecAiContextInspection? inspectPortfolioAiContext({SpecForgePrism? prism}) {
    final current = _project;
    if (current == null) return null;
    final prompt = PortfolioSlicingAiAgent.buildTurnPrompt(
      project: current,
      history: current.portfolioChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      prism: prism,
    );
    final tools = _previewToolDeclarations(
      toolNames: PortfolioSlicingAiAgent.toolNames,
      allowedToolNames: PortfolioSlicingAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: _portfolioContextKey,
      title: 'Découpage Produit IA',
      systemInstruction: PortfolioSlicingAiAgent.systemInstruction,
      staticGuide: PortfolioSlicingAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Revue & Audit projet ».
  SpecAiContextInspection? inspectProjectAuditAiContext() {
    final current = _project;
    if (current == null) return null;
    final report = ProjectAuditAnalyzer.analyze(
      current,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
      domainCatalog: _domainCatalog,
    );
    final prompt = ProjectAuditAiAgent.buildTurnPrompt(
      project: current,
      report: report,
      history: current.projectAudit.chatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
    final tools = _previewToolDeclarations(
      toolNames: ProjectAuditAiAgent.toolNames,
      allowedToolNames: ProjectAuditAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: _projectAuditContextKey,
      title: 'Auditeur Projet IA',
      systemInstruction: ProjectAuditAiAgent.systemInstruction,
      staticGuide: ProjectAuditAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA du chat « Sécurité by design ».
  SpecAiContextInspection? inspectSecurityDesignAiContext() {
    final current = _project;
    if (current == null) return null;
    return _buildInspection(
      scopeKey: _securityDesignContextKey,
      title: 'Architecte sécurité IA',
      systemInstruction: SecurityDesignAiAgent.systemInstruction,
      staticGuide: SecurityDesignAiAgent.staticGuide,
      prompt: SecurityDesignAiAgent.buildTurnPrompt(
        project: current,
        catalog: _domainCatalog,
        history: current.projectAudit.securityChatMessages,
        userInput: _previewPlaceholderUserInput,
        questioningLevel: _questioningLevel,
        afterAskUserReply: false,
      ),
      tools: _previewToolDeclarations(
        toolNames: SecurityDesignAiAgent.toolNames,
        allowedToolNames: SecurityDesignAiAgent.toolNames,
      ),
    );
  }

  /// Inspecte le contexte IA complet d'une session Three Amigos pour [requestId].
  SpecAiContextInspection? inspectThreeAmigosAiContext({
    required String requestId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    ThreeAmigosSession? session,
  }) {
    final req = requestsCatalogFor(scope).requestById(requestId);
    if (req == null) return null;
    final effectiveSession =
        session ??
        (req.threeAmigosSessions.isNotEmpty
            ? req.threeAmigosSessions.last
            : null);
    final participants = effectiveSession?.participants.isNotEmpty == true
        ? effectiveSession!.participants
        : ThreeAmigosCatalog.initialSelection;
    final turns = effectiveSession?.turns ?? const <ThreeAmigosTurn>[];
    final baseAllowedTools = _project != null
        ? ThreeAmigosAiAgent.toolNames
        : ThreeAmigosAiAgent.workspaceReadToolNames;
    final prompt = ThreeAmigosAiAgent.buildSynthesisTurnPrompt(
      request: req,
      scope: scope,
      allParticipants: participants,
      allTurns: turns,
      goalNotes: effectiveSession?.goalNotes ?? '',
      domainCatalog: _domainCatalog,
      adrCatalog: _adrCatalog,
      activeProject: _project,
      recentProjects: _recentProjects,
      companyGlossary: _companyGlossary,
      allowInteractiveQuestions:
          effectiveSession?.allowInteractiveQuestions ?? true,
    );
    return _buildInspection(
      scopeKey: 'three_amigos:${scope.id}:facilitator',
      title: 'Three Amigos · ${req.code} (${req.title})',
      systemInstruction: ThreeAmigosAiAgent.buildSynthesisSystemInstruction(
        scope: scope,
      ),
      staticGuide: ThreeAmigosAiAgent.synthesisStaticGuideFor(baseAllowedTools),
      prompt: prompt,
      tools: _previewToolDeclarations(allowedToolNames: baseAllowedTools),
    );
  }

  /// Inspecte le contexte IA complet du chat Glossaire d'entreprise.
  SpecAiContextInspection inspectGlossaryAiContext() {
    final prompt = CompanyGlossaryAiAgent.buildTurnPrompt(
      glossary: _companyGlossary,
      history: _glossaryChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
    );
    final effectiveTools = _project != null
        ? CompanyGlossaryAiAgent.toolNames
        : CompanyGlossaryAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: effectiveTools,
      allowedToolNames: effectiveTools,
    );
    return _buildInspection(
      scopeKey: _glossaryContextKey,
      title: 'Assistant Glossaire IA',
      systemInstruction: CompanyGlossaryAiAgent.systemInstruction,
      staticGuide: CompanyGlossaryAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat Gouvernance Glossaire Design.
  SpecAiContextInspection inspectGlossaryGovernanceAiContext() {
    final projects = <SpecForgeProject>[?_project, ...cachedWorkspaceProjects];
    final report = GlossaryGovernanceAnalyzer.scanWorkspace(
      catalog: _glossaryGovernance,
      projects: projects,
      domainCatalog: _domainCatalog,
      modelPreferences: _modelPreferences,
    );
    final vocabSample =
        GlossaryGovernanceAnalyzer.buildWorkspaceVocabularySample(
          projects: projects,
          domainCatalog: _domainCatalog,
        );
    final prompt = GlossaryGovernanceAiAgent.buildTurnPrompt(
      catalog: _glossaryGovernance,
      report: report,
      vocabularySample: vocabSample,
      history: _glossaryGovernanceChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      companyGlossary: _companyGlossary,
      modelPreferences: _modelPreferences,
      domainCatalog: _domainCatalog,
    );
    final effectiveTools = _project != null
        ? GlossaryGovernanceAiAgent.toolNames
        : GlossaryGovernanceAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: effectiveTools,
      allowedToolNames: effectiveTools,
    );
    return _buildInspection(
      scopeKey: _glossaryGovernanceContextKey,
      title: 'Assistant Gouvernance Glossaire IA',
      systemInstruction: GlossaryGovernanceAiAgent.systemInstruction,
      staticGuide: GlossaryGovernanceAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet de la fiche d'un modèle/contrat de domaine.
  SpecAiContextInspection? inspectDomainModelAiContext(
    String domainId,
    String entryId,
  ) {
    final contracts = _domainContractsOf(domainId);
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return null;
    final domainName =
        _domainCatalog.domains
            .where((d) => d.id == domainId)
            .firstOrNull
            ?.name ??
        domainId;
    final prompt = DomainModelAiAgent.buildTurnPrompt(
      domainName: domainName,
      domainId: domainId,
      contracts: contracts,
      entry: entry,
      history: contracts.chats[entryId] ?? const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
      valueObjects: _domainCatalog.resolvedValueObjectsForDomain(domainId),
      focusedAttributePath: domainModelAttributePath(domainId, entryId),
      filter: domainModelFilter(domainId, entryId),
    );
    final tools = _previewToolDeclarations(
      toolNames: DomainModelAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: _domainModelContextKey(domainId, entryId),
      title: 'Assistant IA · ${entry.name}',
      systemInstruction: DomainModelAiAgent.systemInstruction,
      staticGuide: DomainModelAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Couche Domain » d'un modèle.
  SpecAiContextInspection? inspectDomainLayerAiContext(
    String domainId,
    String entryId,
  ) {
    final contracts = _domainContractsOf(domainId);
    final entry = contracts?.entryById(entryId);
    if (contracts == null || entry == null) return null;
    final domainName =
        _domainCatalog.domains
            .where((d) => d.id == domainId)
            .firstOrNull
            ?.name ??
        domainId;
    final prompt = DomainLayerAiAgent.buildTurnPrompt(
      domainName: domainName,
      contracts: contracts,
      entry: entry,
      activeTab: domainLayerActiveTab(domainId, entryId),
      history: contracts.domainLayerChats[entryId] ?? const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      domainId: domainId,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
      domainCatalog: _domainCatalog,
    );
    final tools = _previewToolDeclarations(
      toolNames: DomainLayerAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: _domainLayerContextKey(domainId, entryId),
      title: 'Architecte Domain · ${entry.name}',
      systemInstruction: DomainLayerAiAgent.systemInstruction,
      staticGuide: DomainLayerAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Cas d’usage & orchestration » d'un domaine.
  SpecAiContextInspection? inspectUseCaseOrchestrationAiContext(
    String domainId,
  ) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = UseCaseOrchestrationAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      activeTab: useCaseOrchestrationActiveTab(domainId),
      history:
          domain.useCaseOrchestration?.chatMessages ??
          const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? UseCaseOrchestrationAiAgent.toolNames
        : UseCaseOrchestrationAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _useCaseContextKey(domainId),
      title: 'Architecte Use Cases · ${domain.name}',
      systemInstruction: UseCaseOrchestrationAiAgent.systemInstruction,
      staticGuide: UseCaseOrchestrationAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Points d’entrée entrants » d'un domaine.
  SpecAiContextInspection? inspectInboundEndpointsAiContext(
    String domainId, {
    String? focusedEndpointId,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = InboundEndpointsAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      history:
          domain.inboundEndpoints?.chatMessages ?? const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedEndpointId: focusedEndpointId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? InboundEndpointsAiAgent.toolNames
        : InboundEndpointsAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _inboundContextKey(domainId),
      title: 'Architecte API · ${domain.name}',
      systemInstruction: InboundEndpointsAiAgent.systemInstruction,
      staticGuide: InboundEndpointsAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Mapping sortant » d'un domaine.
  SpecAiContextInspection? inspectOutboundMappingsAiContext(
    String domainId, {
    String? focusedCallId,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = OutboundMappingsAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      history:
          domain.outboundMappings?.chatMessages ?? const <SpecChatMessage>[],
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedCallId: focusedCallId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? OutboundMappingsAiAgent.toolNames
        : OutboundMappingsAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _outboundContextKey(domainId),
      title: 'Architecte Outbound & ACL · ${domain.name}',
      systemInstruction: OutboundMappingsAiAgent.systemInstruction,
      staticGuide: OutboundMappingsAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat catalogue « Modèles & Contrats » d'un domaine.
  SpecAiContextInspection? inspectDomainContractsAiContext(
    String domainId, {
    String? selectedServiceId,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final driftReport = _project == null
        ? null
        : SpecDesignDriftAnalyzer.analyzeDomain(
            project: _project!,
            domain: domain,
            catalog: _domainCatalog,
          );
    final prompt = DomainContractsAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      history: domainContractsChat(domainId),
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      selectedServiceId: selectedServiceId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      glossaryGovernance: _glossaryGovernance,
      adrCatalog: _adrCatalog,
      specDriftReport: driftReport,
    );
    final activeTools = _project != null
        ? DomainContractsAiAgent.toolNames
        : DomainContractsAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _domainContractsContextKey(domainId),
      title: 'Architecte Modèles & Contrats · ${domain.name}',
      systemInstruction: DomainContractsAiAgent.systemInstruction,
      staticGuide: DomainContractsAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Gestion des domaines applicatifs ».
  SpecAiContextInspection inspectDomainManagementAiContext({
    String? selectedDomainId,
  }) {
    final prompt = DomainManagementAiAgent.buildTurnPrompt(
      catalog: _domainCatalog,
      history: _domainCatalog.domainsChat,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      selectedDomainId: selectedDomainId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? DomainManagementAiAgent.toolNames
        : DomainManagementAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _domainManagementContextKey,
      title: 'Architecte Domaines Applicatifs',
      systemInstruction: DomainManagementAiAgent.systemInstruction,
      staticGuide: DomainManagementAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Systèmes & Services » d'un
  /// domaine (ou du mode « Tous les domaines » pour
  /// [SystemsServicesAiAgent.allDomainsScopeId]).
  SpecAiContextInspection? inspectSystemsServicesAiContext(
    String domainId, {
    List<String> focusedServiceIds = const <String>[],
  }) {
    final isAllDomains = domainId == SystemsServicesAiAgent.allDomainsScopeId;
    final FunctionalDomain? domain = isAllDomains
        ? null
        : _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull;
    if (!isAllDomains && domain == null) return null;
    final prompt = SystemsServicesAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      activeFilterKinds: systemsServicesActiveFilters(domainId),
      focusedServiceIds: focusedServiceIds,
      history: systemsServicesChat(domainId),
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final tools = _previewToolDeclarations(
      toolNames: _project != null
          ? SystemsServicesAiAgent.toolNames
          : SystemsServicesAiAgent.workspaceToolNames,
      allowedToolNames: _project != null
          ? SystemsServicesAiAgent.toolNames
          : SystemsServicesAiAgent.workspaceToolNames,
    );
    return _buildInspection(
      scopeKey: _systemsServicesContextKey(domainId),
      title:
          'Architecte Urbaniste · ${domain?.name ?? 'Tous les domaines'}',
      systemInstruction: SystemsServicesAiAgent.systemInstruction,
      staticGuide: SystemsServicesAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Capabilities » d'un système.
  SpecAiContextInspection? inspectSystemCapabilitiesAiContext(
    String domainId,
    String serviceId,
  ) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final service = _domainCatalog.microservices
        .where((s) => s.domainId == domainId && s.id == serviceId)
        .firstOrNull;
    if (domain == null || service == null) return null;
    final prompt = SystemCapabilitiesAiAgent.buildTurnPrompt(
      domain: domain,
      service: service,
      catalog: _domainCatalog,
      history: service.capabilitiesChat,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final tools = _previewToolDeclarations(
      toolNames: _project != null
          ? SystemCapabilitiesAiAgent.toolNames
          : SystemCapabilitiesAiAgent.workspaceToolNames,
      allowedToolNames: _project != null
          ? SystemCapabilitiesAiAgent.toolNames
          : SystemCapabilitiesAiAgent.workspaceToolNames,
    );
    return _buildInspection(
      scopeKey: _systemCapabilitiesContextKey(domainId, serviceId),
      title: 'Architecte Capacitaire · ${service.name}',
      systemInstruction: SystemCapabilitiesAiAgent.systemInstruction,
      staticGuide: SystemCapabilitiesAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Value Objects » (Shared Kernel ou Domaine).
  SpecAiContextInspection? inspectValueObjectsAiContext({
    required ValueObjectScope scope,
    String? domainId,
  }) {
    final domain = scope == ValueObjectScope.domain
        ? _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull
        : null;
    if (scope == ValueObjectScope.domain && domain == null) return null;
    final prompt = ValueObjectsAiAgent.buildTurnPrompt(
      catalog: _domainCatalog,
      scope: scope,
      domain: domain,
      history: valueObjectsChat(scope: scope, domainId: domainId),
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    final activeTools = _project != null
        ? ValueObjectsAiAgent.toolNames
        : ValueObjectsAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _valueObjectsContextKey(scope: scope, domainId: domainId),
      title: scope == ValueObjectScope.shared
          ? 'Architecte Value Objects · Shared Kernel'
          : 'Architecte Value Objects · ${domain!.name}',
      systemInstruction: ValueObjectsAiAgent.systemInstruction,
      staticGuide: ValueObjectsAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }

  /// Inspecte le contexte IA complet du chat « Conception Frontend » d'un domaine.
  SpecAiContextInspection? inspectFrontendDesignAiContext({
    required String domainId,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    String? focusedScreenId,
    Set<String>? scopedScreenIds,
  }) {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return null;
    final prompt = FrontendDesignAiAgent.buildTurnPrompt(
      catalog: _domainCatalog,
      domain: domain,
      mode: mode,
      targetApplicationId: targetApplicationId,
      focusedScreenId: focusedScreenId,
      scopedScreenIds: scopedScreenIds,
      history: frontendDesignChat(domainId: domainId, mode: mode),
      userInput: _previewPlaceholderUserInput,
      modelPreferences: _modelPreferences,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );
    final activeTools = _project != null
        ? FrontendDesignAiAgent.toolNames
        : FrontendDesignAiAgent.workspaceToolNames;
    final tools = _previewToolDeclarations(
      toolNames: activeTools,
      allowedToolNames: activeTools,
    );
    return _buildInspection(
      scopeKey: _frontendDesignContextKey(domainId, mode),
      title: 'Architecte Frontend (${mode.label}) · ${domain.name}',
      systemInstruction: FrontendDesignAiAgent.systemInstructionFor(mode),
      staticGuide: FrontendDesignAiAgent.staticGuideFor(mode),
      prompt: prompt,
      tools: tools,
    );
  }
}
