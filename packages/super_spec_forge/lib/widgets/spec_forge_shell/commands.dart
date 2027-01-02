part of '../spec_forge_shell.dart';

final _legacyPageRoles = <String, Set<SpecForgeRole>>{
  for (final section in <DesignLinkSection>[
    ...const SpecLinksView().buildSections(),
    ...DesignLinksView.buildDefaultSections(),
    ...const BuildLinksView().buildSections(),
    ...const TestLinksView().buildSections(),
    ...const RunLinksView().buildSections(),
  ])
    for (final item in section.items) item.id: section.rolesFor(item),
};

/// Palette de commandes, recherche et droits de lecture par rôle.
extension _ShellCommands on _SpecForgeShellState {
  void _openCommandPalette() => unawaited(
    showSpecForgeCommandPalette(
      context,
      commands: _buildCommands(),
      searchContent: (query) => widget.controller.hybridSearchWorkspace(
        HybridSearchQuery(query: query, limit: 12, minScore: 18),
      ),
      commandForHit: _commandForHit,
    ),
  );

  List<DesignLinkSection> _buildLegacySections(
    BuildContext context,
  ) => <DesignLinkSection>[
    ..._buildSpecLinksView(context, widget.controller.project).buildSections(),
    ..._buildDesignLinksView(context).sections,
    ..._buildBuildLinksView(context).buildSections(),
    ..._buildTestLinksView(context).buildSections(),
    ..._buildRunLinksView(context).buildSections(),
  ];

  bool _isPageReadOnlyForRole(String? pageId, SpecForgeRole role) {
    final roles = _legacyPageRoles[pageId];
    return roles != null && roles.isNotEmpty && !roles.contains(role);
  }

  Set<String> _readOnlyPages(SpecForgeNavSection section, SpecForgeRole role) =>
      {
        for (final page in section.pages)
          if (_isPageReadOnlyForRole(page.id, role)) page.id,
      };

  bool _isLifecyclePageReadOnlyForRole(String? pageId) =>
      _isPageReadOnlyForRole(pageId, _effectivePrismController.value.role);

  List<SpecForgeCommand> _buildCommands() {
    final project = widget.controller.project;
    final legacyLabels = <String, String>{
      for (final section in _buildLegacySections(context))
        for (final item in section.items) item.id: item.label,
    };
    SpecForgeCommand stage(
      String pageId,
      String name,
      String title,
      IconData icon,
      Future<void> Function() goToStage,
    ) {
      final located = SpecForgeNavSection.locate(pageId)!;
      return SpecForgeCommand(
        id: 'stage-$pageId-$name',
        label: title,
        detail: '${located.section.label} › ${located.page.label}',
        kind: 'Étape',
        icon: icon,
        onSelected: () async {
          await goToStage();
          if (mounted) _openLifecyclePage(located.page);
        },
      );
    }

    return <SpecForgeCommand>[
      for (final section in SpecForgeNavSection.values) ...[
        SpecForgeCommand(
          id: 'section-${section.name}',
          label: section.label,
          detail: section.question,
          kind: 'Rubrique',
          icon: section.icon,
          onSelected: () => _openLifecycleSection(section),
        ),
        for (final page in section.pages)
          SpecForgeCommand(
            id: 'page-${page.id}',
            label: page.label,
            detail: <String>[
              section.label,
              if (legacyLabels[page.id] case final legacy?
                  when legacy != page.label)
                'anciennement « $legacy »',
            ].join(' · '),
            keywords: '${page.expertTerm ?? ''} ${page.description ?? ''}',
            kind: 'Page',
            icon: section.icon,
            onSelected: () => _openLifecyclePage(page),
          ),
      ],
      if (project != null) ...[
        for (final item in SpecForgeStage.values)
          if (project.isStageEnabled(item))
            stage(
              'wizard',
              item.name,
              item.title,
              item.icon,
              () => widget.controller.goToStage(item),
            ),
        for (final item in UxForgeStage.values)
          stage(
            'ux_wizard',
            item.name,
            item.title,
            item.icon,
            () => widget.controller.goToUxStage(
              item,
              navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
            ),
          ),
        for (final item in QaForgeStage.values)
          stage(
            'qa_wizard',
            item.name,
            item.title,
            item.icon,
            () async => widget.controller.goToQaStage(item),
          ),
        for (final item in CostForgeStage.values)
          stage(
            'cost_wizard',
            item.name,
            item.title,
            item.icon,
            () => widget.controller.goToCostStage(
              item,
              navigationOnly: _isLifecyclePageReadOnlyForRole('cost_wizard'),
            ),
          ),
      ],
    ];
  }

  SpecForgeCommand? _commandForHit(HybridSearchHit hit) {
    final code = hit.code.trim();
    final title = hit.title.trim();
    if (title.isEmpty && code.isEmpty) return null;
    return SpecForgeCommand(
      id: 'hit-${hit.docId}',
      label: code.isEmpty || title.startsWith(code) ? title : '$code · $title',
      detail: <String>[
        hit.projectName,
        hit.featureName,
        hit.domainName,
      ].where((part) => part.trim().isNotEmpty).join(' › '),
      kind: hit.entityKind.label,
      icon: Icons.find_in_page_outlined,
      onSelected: () => unawaited(_openSearchHit(hit)),
    );
  }

  /// Ouvre un contenu trouvé, dans son projet et sa feature d'origine.
  Future<void> _openSearchHit(HybridSearchHit hit) async {
    final controller = widget.controller;
    if (hit.projectId.isNotEmpty && controller.project?.id != hit.projectId) {
      await controller.openProject(hit.projectId);
      if (!mounted || controller.project?.id != hit.projectId) return;
    }
    if (hit.projectId.isNotEmpty &&
        hit.featureId.isNotEmpty &&
        controller.project?.featureById(hit.featureId) != null) {
      await controller.selectActiveFeature(hit.featureId);
      if (!mounted) return;
      if (controller.project?.activeFeatureId != hit.featureId) {
        // Le changement de feature est suspendu pendant une réponse de l'IA.
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Une réponse de l’IA est en cours : réessayez une fois qu’elle est terminée.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        return;
      }
    }

    void open(String pageId) =>
        _openLifecyclePage(SpecForgeNavSection.locate(pageId)!.page);
    Future<void> openStage(SpecForgeStage stage) async {
      await controller.goToStage(stage);
      if (mounted) open('wizard');
    }

    void openDesign(
      String pageId, {
      String? adrId,
      String? serviceId,
      String? entryId,
      String? frontScreenId,
      ContextMapWizardStage? contextMapStage,
    }) {
      _update(() {
        _resetLifecycleSubNavigation();
        _selectedRailIndex = _railDesign;
      });
      _selectDesignPage(
        pageId,
        initialDomainId: hit.domainId.isEmpty ? null : hit.domainId,
        initialAdrId: adrId,
        initialServiceId: serviceId,
        initialEntryId: entryId,
        initialFrontScreenId: frontScreenId,
        initialContextMapStage: contextMapStage,
      );
    }

    void openDesignEntry(String pageId) {
      openDesign(pageId, entryId: hit.entityId);
      if (hit.domainId.isNotEmpty) {
        _selectDesignDetail(hit.domainId, hit.entityId);
      }
    }

    void openOrchestration(UseCaseOrchestrationTab tab, String focusKey) {
      if (hit.domainId.isNotEmpty) {
        controller.setUseCaseOrchestrationActiveTab(hit.domainId, tab);
      }
      controller.triggerFocusHighlight(focusKey);
      openDesign('usecase_orchestration');
    }

    switch (hit.entityKind) {
      case HybridEntityKind.projectMeta ||
          HybridEntityKind.initiative ||
          HybridEntityKind.briefChunk:
        open('initiatives');
      case HybridEntityKind.vision:
        await openStage(SpecForgeStage.vision);
      case HybridEntityKind.lexiconTerm:
        open('project_lexicon');
      case HybridEntityKind.requirement:
        await openStage(SpecForgeStage.specifications);
      case HybridEntityKind.eventStorming:
        await openStage(SpecForgeStage.eventStorming);
      case HybridEntityKind.impactFinding:
        await openStage(SpecForgeStage.impactAnalysis);
      case HybridEntityKind.businessObject:
        controller.focusBusinessObject(hit.entityId);
        await openStage(SpecForgeStage.businessObjects);
      case HybridEntityKind.exampleMapping:
        controller.focusExampleStory(hit.entityId);
        await openStage(SpecForgeStage.exampleMapping);
      case HybridEntityKind.businessRule:
        controller.focusBusinessRule(hit.entityId);
        controller.triggerFocusHighlight('rule:${hit.entityId}');
        await openStage(SpecForgeStage.businessRules);
      case HybridEntityKind.uxJourney:
        await controller.goToUxStage(
          UxForgeStage.userJourneys,
          navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
        );
        controller.focusUxItem(journeyId: hit.entityId);
        if (mounted) open('ux_wizard');
      case HybridEntityKind.uxScreen:
        await controller.goToUxStage(
          UxForgeStage.screenBlueprints,
          navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
        );
        controller.focusUxItem(screenId: hit.entityId);
        if (mounted) open('ux_wizard');
      case HybridEntityKind.uxDocument:
        await controller.goToUxStage(
          UxForgeStage.documentBlueprints,
          navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
        );
        controller.focusUxItem(documentId: hit.entityId);
        if (mounted) open('ux_wizard');
      case HybridEntityKind.uxRoute:
        await controller.goToUxStage(
          UxForgeStage.iaNavigation,
          navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
        );
        controller.focusUxItem(routeId: hit.entityId);
        if (mounted) open('ux_wizard');
      case HybridEntityKind.qaStep:
        await controller.goToQaStage(QaForgeStage.gherkinFeatures);
        if (mounted) open('qa_wizard');
      case HybridEntityKind.qaFixture:
        await controller.goToQaStage(QaForgeStage.testFixtures);
        controller.focusQaItem(fixtureId: hit.entityId);
        if (mounted) open('qa_wizard');
      case HybridEntityKind.qaFeature:
        await controller.goToQaStage(QaForgeStage.gherkinFeatures);
        controller.focusQaItem(featureId: hit.entityId);
        if (mounted) open('qa_wizard');
      case HybridEntityKind.qaTddSuite:
        await controller.goToQaStage(QaForgeStage.tddSuites);
        controller.focusQaItem(tddSuiteId: hit.entityId);
        if (mounted) open('qa_wizard');
      case HybridEntityKind.costItem:
        open('cost_wizard');
      case HybridEntityKind.featureClosure:
        open('feature_closure');
      case HybridEntityKind.domain:
        openDesign('domain_management');
      case HybridEntityKind.service:
        openDesign('systems_services', serviceId: hit.entityId);
      case HybridEntityKind.capability:
        openDesign('systems_services');
      case HybridEntityKind.designContract:
        openDesign('models_contracts');
      case HybridEntityKind.valueObject:
        openDesign('value_objects');
      case HybridEntityKind.inboundEndpoint:
        openDesignEntry('inbound_entry_points');
      case HybridEntityKind.outboundCall:
        openDesignEntry('outbound_mapping');
      case HybridEntityKind.useCase:
        openOrchestration(
          UseCaseOrchestrationTab.useCases,
          'usecase:${hit.entityId}',
        );
      case HybridEntityKind.saga:
        openOrchestration(
          UseCaseOrchestrationTab.sagas,
          'saga:${hit.entityId}',
        );
      case HybridEntityKind.frontComponent:
        openDesign('front_design_system');
      case HybridEntityKind.frontScreen:
        openDesign('front_presentation', frontScreenId: hit.entityId);
      case HybridEntityKind.frontNavigation:
        openDesign('front_navigation');
      case HybridEntityKind.boundedContext:
        openDesign(
          'context_map',
          contextMapStage: ContextMapWizardStage.boundedContexts,
        );
      case HybridEntityKind.contextMapRelation:
        openDesign(
          'context_map',
          contextMapStage: ContextMapWizardStage.contextMap,
        );
      case HybridEntityKind.enterpriseCapability ||
          HybridEntityKind.businessFunction ||
          HybridEntityKind.product ||
          HybridEntityKind.valueStream ||
          HybridEntityKind.businessProcess:
        openDesign(
          'context_map',
          contextMapStage: ContextMapWizardStage.capabilityMap,
        );
      case HybridEntityKind.c4Element:
        openDesign('context_map', contextMapStage: ContextMapWizardStage.c4Model);
      case HybridEntityKind.adr:
        openDesign('architecture_decisions', adrId: hit.entityId);
      case HybridEntityKind.glossaryTerm:
        open('company_glossary');
      case HybridEntityKind.runRequest:
        open('run_requests');
      case HybridEntityKind.runRecurringTask:
        open('run_recurring_tasks');
    }
  }
}
