part of '../spec_forge_shell.dart';

bool _isWizardSpecLink(String? id) =>
    id == 'wizard' ||
    id == 'ux_wizard' ||
    id == 'qa_wizard' ||
    id == 'cost_wizard';

/// Pages Spec qui n'ont pas de contenu tant qu'aucun projet n'est ouvert.
const Set<String> _projectOnlySpecLinks = <String>{
  'remaining_work',
  'initiatives',
  'project_lexicon',
  'project_documentation',
  'feature_closure',
  'wizard',
  'ux_wizard',
  'qa_wizard',
  'project_audit',
  'si_impact',
  'project_changes',
  'security_by_design',
  'cost_wizard',
  'promote_to_design',
};

/// Navigation : pages du menu, retours et destinations.
extension _ShellNavigation on _SpecForgeShellState {
  void _openMcpSettings() =>
      _openLifecyclePage(SpecForgeNavSection.locate('mcp_server')!.page);

  String _designBackTooltipFor(
    String designLinkId, {
    ContextMapWizardStage? contextMapStage,
  }) {
    if (designLinkId == 'context_map' && contextMapStage != null) {
      return 'Retour à Urbanisation & Context Map (${contextMapStage.shortLabel})';
    }
    final label = DesignLinksView.defaultSections
        .expand((section) => section.items)
        .where((item) => item.id == designLinkId)
        .map((item) => item.label)
        .firstOrNull;
    return label == null ? 'Retour' : 'Retour à $label';
  }

  void _pushCurrentDesignBackTarget({bool showEntryUsages = false}) {
    final currentLinkId = _activeDesignLinkId;
    if (currentLinkId == null) return;
    if (_designBackStack.length >= 20) {
      _designBackStack.removeAt(0);
    }
    ContextMapWizardStage? contextMapStage;
    String? domainId = _designDetail?.domainId ?? _initialModelsDomainId;
    String? serviceId;
    if (currentLinkId == 'context_map') {
      final snap = widget.controller.contextMapFocusSnapshot;
      contextMapStage = ContextMapWizardStage.values
          .where((s) => s.name == snap.stageName)
          .firstOrNull;
      domainId = snap.focusedDomainId;
    } else if (currentLinkId == 'systems_services') {
      domainId =
          _designDetail?.domainId ??
          widget.controller.activeDesignDomainId ??
          _initialModelsDomainId;
      if (_systemsServicesNavController.level >= 1) {
        serviceId = _systemsServicesNavController.openServiceId;
      }
    }
    _designBackStack.add(
      _DesignBackNavigationEntry(
        designLinkId: currentLinkId,
        tooltip: _designBackTooltipFor(
          currentLinkId,
          contextMapStage: contextMapStage,
        ),
        domainId: domainId,
        adrId: currentLinkId == 'architecture_decisions' ? _initialAdrId : null,
        serviceId: serviceId,
        contextMapStage: contextMapStage,
        entryId: switch (currentLinkId) {
          'models_contracts' => _designDetail?.entryId,
          'inbound_entry_points' when _inboundNavController.level >= 1 =>
            _designDetail?.entryId,
          'outbound_mapping' when _outboundNavController.level >= 1 =>
            _designDetail?.entryId,
          _ => null,
        },
        showEntryUsages: showEntryUsages,
      ),
    );
  }

  void _popDesignBackTarget() {
    if (_designBackStack.isEmpty) {
      _selectDesignPage(null);
      return;
    }
    final entry = _designBackStack.removeLast();
    _update(() {
      _activeDesignLinkId = entry.designLinkId;
      _initialModelsDomainId = entry.domainId;
      _initialAdrId = entry.adrId;
      _initialPlanBoundedContextId = null;
      _initialServiceId = entry.serviceId;
      _initialFrontScreenId = null;
      _initialDesignSearchQuery = null;
      _initialDesignProtocolFilter = null;
      _initialContextMapStage = entry.contextMapStage;
      _initialModelsEntryId = entry.entryId;
      _initialModelsShowUsages = entry.showEntryUsages;
      _initialValueObject = null;
      final domainId = entry.domainId;
      _designDetail = entry.entryId == null || domainId == null
          ? null
          : (
              workspace: widget.controller.store,
              domainId: domainId,
              entryId: entry.entryId,
            );
      _modelsNavController.reset();
      _inboundNavController.reset();
      _outboundNavController.reset();
      _systemsServicesNavController.reset();
    });
  }

  void _selectDesignPage(
    String? id, {
    String? initialDomainId,
    String? initialAdrId,
    String? initialServiceId,
    String? initialFrontScreenId,
    String? initialBoundedContextId,
    String? initialSearchQuery,
    String? initialProtocolFilter,
    ContextMapWizardStage? initialContextMapStage,
    bool pushCurrentToBackStack = false,
    bool returnToEntryUsages = false,
    ResolvedValueObject? initialValueObject,
    String? initialEntryId,
  }) => _update(() {
    if (pushCurrentToBackStack && id != null && _activeDesignLinkId != null) {
      _pushCurrentDesignBackTarget(showEntryUsages: returnToEntryUsages);
    } else {
      _designBackStack.clear();
      _bffNavController.reset();
    }
    _activeDesignLinkId = id;
    _showDeliveredFeatures = false;
    _initialModelsDomainId = initialDomainId;
    _initialModelsEntryId = initialEntryId;
    _initialModelsShowUsages = false;
    _initialValueObject = initialValueObject;
    _initialAdrId = initialAdrId;
    _initialPlanBoundedContextId = initialBoundedContextId;
    _initialServiceId = initialServiceId;
    _initialFrontScreenId = initialFrontScreenId;
    _initialDesignSearchQuery = initialSearchQuery;
    _initialDesignProtocolFilter = initialProtocolFilter;
    _initialContextMapStage = initialContextMapStage;
    _designDetail = null;
    _modelsNavController.reset();
    _inboundNavController.reset();
    _outboundNavController.reset();
    _systemsServicesNavController.reset();
  });

  Future<void> _jumpToCapabilityBusinessRule(
    CapabilityBusinessRuleJumpTarget target,
  ) async {
    final projectId = target.projectId?.trim();
    if (projectId != null && projectId.isNotEmpty) {
      if (widget.controller.project?.id != projectId) {
        await widget.controller.openProject(projectId);
        if (!mounted) return;
      }
      final featureId = target.featureId?.trim();
      if (featureId != null &&
          featureId.isNotEmpty &&
          widget.controller.project?.activeFeatureId != featureId) {
        await widget.controller.selectActiveFeature(featureId);
        if (!mounted) return;
      }
      widget.controller.focusBusinessRule(target.ruleId);
      widget.controller.triggerFocusHighlight('rule:${target.ruleId}');
      _update(() {
        _selectedRailIndex = 0;
        _activeSpecLinkId = 'wizard';
        _activeDesignLinkId = null;
        _designDetail = null;
        _designBackStack.clear();
        _initialContextMapStage = null;
      });
      await widget.controller.goToStage(SpecForgeStage.businessRules);
      return;
    }

    final designDomainId = target.designDomainId?.trim();
    if (designDomainId != null && designDomainId.isNotEmpty) {
      _selectDesignPage(
        'models_contracts',
        initialDomainId: designDomainId,
        pushCurrentToBackStack: true,
      );
    }
  }

  /// Ouvre la fiche [entryId] d'une page Design (Entrées / Sorties) depuis un
  /// Use Case ou une Saga, en conservant la page courante dans la pile de retour.
  void _openDesignEntryFromOrchestration(
    String designLinkId,
    String domainId,
    String entryId,
  ) {
    _selectDesignPage(
      designLinkId,
      initialDomainId: domainId,
      initialEntryId: entryId,
      pushCurrentToBackStack: true,
    );
    _selectDesignDetail(domainId, entryId);
  }

  /// Ouvre l'onglet Sagas et met en évidence la Saga [sagaId].
  void _jumpToSaga(String domainId, String sagaId) {
    widget.controller.setUseCaseOrchestrationActiveTab(
      domainId,
      UseCaseOrchestrationTab.sagas,
    );
    widget.controller.triggerFocusHighlight('saga:$sagaId');
    _selectDesignPage(
      'usecase_orchestration',
      initialDomainId: domainId,
      pushCurrentToBackStack: true,
    );
  }

  void _selectDesignDetail(String? domainId, String? entryId) => _update(() {
    _designDetail = domainId == null
        ? null
        : (
            workspace: widget.controller.store,
            domainId: domainId,
            entryId: entryId,
          );
  });

  void _openProjectLexicon({String? returnToLinkId}) => _update(() {
    _lexiconReturnSpecLinkId = returnToLinkId;
    _activeSpecLinkId = 'project_lexicon';
  });

  void _pushCurrentSpecBackTarget({required String tooltip}) {
    final currentLinkId = _activeSpecLinkId;
    final project = widget.controller.project;
    if (currentLinkId == null || project == null) return;
    if (_specBackStack.length >= 20) {
      _specBackStack.removeAt(0);
    }
    _specBackStack.add(
      _SpecBackNavigationEntry(
        specLinkId: currentLinkId,
        tooltip: tooltip,
        uxStage: currentLinkId == 'ux_wizard'
            ? project.uxSpec.currentStage
            : null,
        qaStage: currentLinkId == 'qa_wizard'
            ? project.qaSpec.currentStage
            : null,
        focusedJourneyId: widget.controller.focusedJourneyId,
        focusedRouteId: widget.controller.focusedRouteId,
        focusedScreenId: widget.controller.focusedScreenId,
        focusedDocumentId: widget.controller.focusedDocumentId,
        focusedScreenZone: widget.controller.focusedScreenZone,
        focusedScreenTabIndex: widget.controller.focusedScreenTabIndex,
      ),
    );
  }

  void _popSpecBackTarget() {
    if (_specBackStack.isEmpty) return;
    final entry = _specBackStack.removeLast();
    if (entry.designDomainId case final domainId?) {
      _selectDesignPage('domain_management', initialDomainId: domainId);
      _update(() {
        _selectedRailIndex = _railDesign;
        _showDeliveredFeatures = true;
      });
      return;
    }
    if (entry.specLinkId == 'ux_wizard') {
      widget.controller.focusUxItem(
        journeyId: entry.focusedJourneyId,
        routeId: entry.focusedRouteId,
        screenId: entry.focusedScreenId,
        documentId: entry.focusedDocumentId,
        zone: entry.focusedScreenZone,
      );
      if (entry.focusedScreenTabIndex != null) {
        widget.controller.setFocusedScreenTabIndex(
          entry.focusedScreenTabIndex!,
          notify: true,
        );
      }
      if (entry.uxStage != null) {
        widget.controller.goToUxStage(
          entry.uxStage!,
          navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
        );
      }
    } else if (entry.specLinkId == 'qa_wizard' && entry.qaStage != null) {
      widget.controller.goToQaStage(entry.qaStage!);
    }
    _update(() {
      _activeSpecLinkId = entry.specLinkId;
      _lexiconReturnSpecLinkId = null;
    });
  }

  void _jumpToSpecStageWithReturn(
    SpecForgeStage targetStage, {
    String? objectId,
    required String returnTooltip,
  }) {
    _pushCurrentSpecBackTarget(tooltip: returnTooltip);
    if (objectId != null && objectId.isNotEmpty) {
      widget.controller.focusBusinessObject(objectId);
    }
    widget.controller.goToStage(targetStage);
    _update(() => _activeSpecLinkId = 'wizard');
  }

  String? get _activeLinkId => switch (_selectedRailIndex) {
    _railSpec => _activeSpecLinkId,
    _railDesign => _activeDesignLinkId,
    _railBuild => _activeBuildLinkId,
    _railRun => _activeRunLinkId,
    _railMcp => 'mcp_server',
    _railGit => 'git_workspace',
    _railQuestion => 'global_question',
    _ => null,
  };

  void _setActiveLinkId(int rail, String? id) {
    switch (rail) {
      case _railSpec:
        _activeSpecLinkId = id;
      case _railDesign:
        _activeDesignLinkId = id;
      case _railBuild:
        _activeBuildLinkId = id;
      case _railRun:
        _activeRunLinkId = id;
    }
  }

  /// Situe la page affichée dans le menu.
  _LifecycleLocation _resolveLifecycleLocation(SpecForgeProject? project) {
    final linkId = _showLandingPage ? 'landing' : _activeLinkId;
    final hasNoContent =
        linkId == null ||
        (project == null &&
            _selectedRailIndex == _railSpec &&
            _projectOnlySpecLinks.contains(linkId));
    final located = hasNoContent ? null : SpecForgeNavSection.locate(linkId);
    return (
      section:
          located?.section ??
          _lifecycleSection ??
          switch (_selectedRailIndex) {
            _railDesign => SpecForgeNavSection.design,
            _railBuild => SpecForgeNavSection.build,
            _railRun => SpecForgeNavSection.operations,
            _ => SpecForgeNavSection.home,
          },
      page: located?.page,
      showSection: hasNoContent,
    );
  }

  void _resetLifecycleSubNavigation() {
    _showLandingPage = false;
    _wizardOpenedFromInitiatives = false;
    _lexiconReturnSpecLinkId = null;
    _specBackStack.clear();
    _designBackStack.clear();
    _initialContextMapStage = null;
    _designDetail = null;
    _modelsNavController.reset();
    _inboundNavController.reset();
    _outboundNavController.reset();
    _bffNavController.reset();
    _systemsServicesNavController.reset();
    _buildNavController.reset();
    _requestsNavController.reset();
  }

  void _openLifecycleSection(
    SpecForgeNavSection section, {
    bool roadmap = false,
  }) => _update(() {
    _resetLifecycleSubNavigation();
    _lifecycleSection = section;
    _showLifecycleRoadmap = roadmap;
    _selectedRailIndex = switch (section) {
      SpecForgeNavSection.design ||
      SpecForgeNavSection.architecture => _railDesign,
      SpecForgeNavSection.build => _railBuild,
      SpecForgeNavSection.operations => _railRun,
      _ => _railSpec,
    };
    _setActiveLinkId(_selectedRailIndex, null);
  });

  void _openLifecyclePage(SpecForgeNavPage page) {
    void openRail(int rail) {
      _update(() {
        _resetLifecycleSubNavigation();
        _selectedRailIndex = rail;
      });
      _effectiveRecentPagesController.record(page.id);
    }

    switch (page.area) {
      case SpecForgeNavArea.mcp:
        openRail(_railMcp);
      case SpecForgeNavArea.git:
        openRail(_railGit);
      case SpecForgeNavArea.question:
        openRail(_railQuestion);
      case SpecForgeNavArea.landing:
        _update(() => _showLandingPage = true);
      case SpecForgeNavArea.help:
        _openHelp(page.id);
      case SpecForgeNavArea.remainingWork:
        _openRemainingWork();
      case SpecForgeNavArea.roadmap:
        _openLifecycleSection(SpecForgeNavSection.tools, roadmap: true);
      case SpecForgeNavArea.spec:
        final view = _buildSpecLinksView(context, widget.controller.project);
        _openLifecycleCard(
          _railSpec,
          page.id,
          view.buildSections(),
          view.onLinkTap,
        );
      case SpecForgeNavArea.design:
        final view = _buildDesignLinksView(context);
        _openLifecycleCard(_railDesign, page.id, view.sections, view.onLinkTap);
      case SpecForgeNavArea.build:
        final view = _buildBuildLinksView(context);
        _openLifecycleCard(
          _railBuild,
          page.id,
          view.buildSections(),
          view.onLinkTap,
        );
      case SpecForgeNavArea.run:
        final view = _buildRunLinksView(context);
        _openLifecycleCard(
          _railRun,
          page.id,
          view.buildSections(),
          view.onLinkTap,
        );
    }
  }

  /// Ouvre une carte par son callback, afin d'en
  /// conserver les contrôles (projet ouvert, objets métiers présents, etc.).
  void _openLifecycleCard(
    int rail,
    String id,
    List<DesignLinkSection> sections,
    ValueChanged<DesignLinkItem>? onLinkTap,
  ) {
    String? readLink() => switch (rail) {
      _railSpec => _activeSpecLinkId,
      _railDesign => _activeDesignLinkId,
      _railBuild => _activeBuildLinkId,
      _ => _activeRunLinkId,
    };
    final previous = readLink();
    if (!_showLandingPage && _selectedRailIndex == rail && previous == id) {
      return;
    }
    final item = sections
        .expand((section) => section.items)
        .where((item) => item.id == id)
        .firstOrNull;
    if (item == null || onLinkTap == null) return;
    _setActiveLinkId(rail, null);
    onLinkTap(item);
    final opened = readLink() == id;
    _update(() {
      if (opened) {
        _resetLifecycleSubNavigation();
        _selectedRailIndex = rail;
      } else {
        // Refusée ou action sans page : l'écran courant ne change pas.
        _setActiveLinkId(rail, previous);
      }
    });
    if (opened) _effectiveRecentPagesController.record(id);
  }

  void _openSolutionDestination(SpecForgeSolutionDestination destination) {
    final hasProject = widget.controller.project != null;
    _update(() {
      _showLandingPage = false;
      _wizardOpenedFromInitiatives = false;
      _lexiconReturnSpecLinkId = null;
      _specBackStack.clear();
      _designBackStack.clear();
      _initialContextMapStage = null;
      _designDetail = null;
      _modelsNavController.reset();
      _inboundNavController.reset();
      _outboundNavController.reset();
      _bffNavController.reset();
      _systemsServicesNavController.reset();
      _buildNavController.reset();
      _requestsNavController.reset();

      void goSpec(String? linkId, {bool requiresProject = false}) {
        _selectedRailIndex = _railSpec;
        _activeSpecLinkId = (requiresProject && !hasProject)
            ? 'projects'
            : linkId;
      }

      void goDesign(String? linkId) {
        _selectedRailIndex = _railDesign;
        _activeDesignLinkId = linkId;
      }

      void goBuild(String? linkId) {
        _selectedRailIndex = _railBuild;
        _activeBuildLinkId = linkId;
      }

      void goRun(String? linkId) {
        _selectedRailIndex = _railRun;
        _activeRunLinkId = linkId;
      }

      switch (destination) {
        case SpecForgeSolutionDestination.specProjects:
          goSpec('projects');
        case SpecForgeSolutionDestination.specInitiatives:
          goSpec('initiatives', requiresProject: true);
        case SpecForgeSolutionDestination.specWizard:
          goSpec('wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specReverseSpec:
          goSpec('reverse_spec');
        case SpecForgeSolutionDestination.specCompanyGlossary:
          goSpec('company_glossary');
        case SpecForgeSolutionDestination.specModelingDictionary:
          goDesign('modeling_dictionary');
        case SpecForgeSolutionDestination.specEnterpriseRates:
          goSpec('enterprise_rates');
        case SpecForgeSolutionDestination.specUxWizard:
          goSpec('ux_wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specQaWizard:
          goSpec('qa_wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specProjectAudit:
          goSpec('project_audit', requiresProject: true);
        case SpecForgeSolutionDestination.specCostWizard:
          goSpec('cost_wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specUserStoryWizard:
          goSpec('user_story_wizard', requiresProject: true);
        case SpecForgeSolutionDestination.specPromoteToDesign:
          goSpec('promote_to_design', requiresProject: true);
        case SpecForgeSolutionDestination.designModelsContracts:
          goDesign('models_contracts');
        case SpecForgeSolutionDestination.designGlossaryGovernance:
          goDesign('glossary_governance');
        case SpecForgeSolutionDestination.designUsecaseOrchestration:
          goDesign('usecase_orchestration');
        case SpecForgeSolutionDestination.designInboundEntryPoints:
          goDesign('inbound_entry_points');
        case SpecForgeSolutionDestination.designContextMap:
          goDesign('context_map');
        case SpecForgeSolutionDestination.designArchitecturePlan:
          goDesign('architecture_plan');
        case SpecForgeSolutionDestination.designFrontDesignSystem:
          goDesign('front_design_system');
        case SpecForgeSolutionDestination.designFrontPresentation:
          goDesign('front_presentation');
        case SpecForgeSolutionDestination.designAdr:
          goDesign('architecture_decisions');
        case SpecForgeSolutionDestination.designOpenSpec:
          goDesign('openspec');
        case SpecForgeSolutionDestination.buildBacklog:
          goBuild('build_backlog');
        case SpecForgeSolutionDestination.buildTechStacks:
          goBuild('tech_stacks');
        case SpecForgeSolutionDestination.buildAgenticPrompts:
          goBuild('agentic_prompts');
        case SpecForgeSolutionDestination.buildFrontNoCode:
          goBuild('front_nocode');
        case SpecForgeSolutionDestination.runRequests:
          goRun('run_requests');
        case SpecForgeSolutionDestination.runRecurringTasks:
          goRun('run_recurring_tasks');
        case SpecForgeSolutionDestination.specProjectSearch:
          goSpec('project_search');
        case SpecForgeSolutionDestination.specRemainingWork:
          _prepareRemainingWork(null);
          goSpec('remaining_work', requiresProject: true);
        case SpecForgeSolutionDestination.specSiImpact:
          goSpec('si_impact', requiresProject: true);
        case SpecForgeSolutionDestination.designReverseBackend:
          goDesign('reverse_design_backend_api');
        case SpecForgeSolutionDestination.mcpServer:
          _selectedRailIndex = _railMcp;
        case SpecForgeSolutionDestination.gitWorkspace:
          _selectedRailIndex = _railGit;
        case SpecForgeSolutionDestination.globalQuestion:
          _selectedRailIndex = _railQuestion;
      }
    });
  }

  Future<void> _openMarketingDocument(
    BuildContext context, {
    required String fileName,
    required String title,
    required String filenameStem,
  }) async {
    try {
      final markdown = await loadMarketingMarkdownDocument(fileName);
      if (!context.mounted) return;
      await showSpecMarkdownViewerDialog(
        context,
        markdown: markdown,
        title: title,
        filenameStem: filenameStem,
        openInBrowser: widget.markdownBrowserLauncher,
        surfaceBuilder: widget.markdownViewerSurfaceBuilder,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Impossible d’ouvrir $fileName : $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  VoidCallback _openExecutiveOnePagerCallback(BuildContext context) =>
      () => _openMarketingDocument(
        context,
        fileName: 'EXECUTIVE_ONE_PAGER.md',
        title: 'SpecForge · Plaquette Exécutive (One-Pager)',
        filenameStem: 'spec_forge_executive_one_pager',
      );

  VoidCallback _openMarketingPlaybookCallback(BuildContext context) =>
      () => _openMarketingDocument(
        context,
        fileName: 'MARKETING_PLAYBOOK.md',
        title: 'SpecForge · Dossier Marketing & Sales Playbook',
        filenameStem: 'spec_forge_marketing_playbook',
      );

  ({String tooltip, VoidCallback onBack})? _resolveBackAction() {
    if (_showLandingPage) {
      return (
        tooltip: 'Retour',
        onBack: () => _update(() => _showLandingPage = false),
      );
    }
    final sectionTooltip =
        'Retour à '
        '${_resolveLifecycleLocation(widget.controller.project).section.label}';
    switch (_selectedRailIndex) {
      case _railSpec:
        if (_activeSpecLinkId == null) return null;
        void goToSpecMenu() => _update(() {
          _activeSpecLinkId = null;
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
          _specBackStack.clear();
        });
        if (_activeSpecLinkId == 'project_lexicon' &&
            _lexiconReturnSpecLinkId != null &&
            widget.controller.project != null) {
          final target = _lexiconReturnSpecLinkId!;
          final backTooltip = switch (target) {
            'initiatives' => 'Retour aux Initiatives & Features',
            'wizard' => 'Retour au Wizard de spécification',
            'ux_wizard' => 'Retour au Wizard UX & Parcours',
            'qa_wizard' => 'Retour au Wizard BDD / Gherkin & TDD',
            'project_audit' => 'Retour à la Revue & Audit projet / évolution',
            'si_impact' => 'Retour à l’Impact sur le SI',
            'cost_wizard' => 'Retour à l’Estimation de coût IT',
            _ => 'Retour',
          };
          return (
            tooltip: backTooltip,
            onBack: () => _update(() {
              _activeSpecLinkId = target;
              _lexiconReturnSpecLinkId = null;
            }),
          );
        }
        if (_specBackStack.isNotEmpty && widget.controller.project != null) {
          final top = _specBackStack.last;
          return (tooltip: top.tooltip, onBack: _popSpecBackTarget);
        }
        if ((_isWizardSpecLink(_activeSpecLinkId) ||
                _activeSpecLinkId == 'project_audit') &&
            _wizardOpenedFromInitiatives &&
            widget.controller.project != null) {
          return (
            tooltip: 'Retour aux Initiatives & Features',
            onBack: () => _update(() {
              _activeSpecLinkId = 'initiatives';
              _wizardOpenedFromInitiatives = false;
              _lexiconReturnSpecLinkId = null;
            }),
          );
        }
        return (tooltip: sectionTooltip, onBack: goToSpecMenu);
      case _railDesign:
        if (_activeDesignLinkId == null) return null;
        void goToDesignMenu() => _selectDesignPage(null);
        final parentEntry = _designBackStack.isNotEmpty
            ? _designBackStack.last
            : null;
        final levelZeroTooltip = parentEntry?.tooltip ?? sectionTooltip;
        if (_activeDesignLinkId == 'models_contracts') {
          final tooltip = switch (_modelsNavController.level) {
            0 => levelZeroTooltip,
            1 => 'Retour à la liste des modèles et contrats',
            _ => 'Retour à la fiche du modèle',
          };
          return (tooltip: tooltip, onBack: _modelsNavController.goBack);
        }
        if (_activeDesignLinkId == 'inbound_entry_points') {
          final tooltip = _inboundNavController.level == 0
              ? levelZeroTooltip
              : 'Retour à la liste des points d’entrée entrants';
          return (tooltip: tooltip, onBack: _inboundNavController.goBack);
        }
        if (_activeDesignLinkId == 'outbound_mapping') {
          final tooltip = _outboundNavController.level == 0
              ? levelZeroTooltip
              : 'Retour à la liste des mappings sortants';
          return (tooltip: tooltip, onBack: _outboundNavController.goBack);
        }
        if (_activeDesignLinkId == 'bff_screens' &&
            _bffNavController.level > 0) {
          return (
            tooltip: 'Retour à la matrice des écrans',
            onBack: _bffNavController.closeScreen,
          );
        }
        if (_activeDesignLinkId == 'systems_services') {
          if (_systemsServicesNavController.level == 0 ||
              (_systemsServicesNavController.enteredDirectlyAtCapabilities &&
                  parentEntry != null)) {
            return (
              tooltip: levelZeroTooltip,
              onBack: parentEntry != null
                  ? _popDesignBackTarget
                  : _systemsServicesNavController.goBack,
            );
          }
          return (
            tooltip: 'Retour à la liste Applicatifs',
            onBack: _systemsServicesNavController.goBack,
          );
        }
        return (
          tooltip: levelZeroTooltip,
          onBack: parentEntry != null ? _popDesignBackTarget : goToDesignMenu,
        );
      case _railBuild:
        if (_activeBuildLinkId == null) return null;
        void goToBuildMenu() => _update(() {
          _activeBuildLinkId = null;
          _buildNavController.reset();
          _requestsNavController.reset();
        });
        if (_activeBuildLinkId == 'build_backlog' &&
            _requestsNavController.level > 0) {
          return (
            tooltip: 'Retour au Backlog de build',
            onBack: _requestsNavController.goBack,
          );
        }
        if (_activeBuildLinkId == 'agentic_prompts' &&
            _buildNavController.level > 0) {
          return (
            tooltip: 'Retour aux items de design',
            onBack: _buildNavController.goBack,
          );
        }
        return (tooltip: sectionTooltip, onBack: goToBuildMenu);
      case _railRun:
        if (_activeRunLinkId == null) return null;
        void goToRunMenu() => _update(() {
          _activeRunLinkId = null;
          _requestsNavController.reset();
        });
        if (_activeRunLinkId == 'run_requests' &&
            _requestsNavController.level > 0) {
          return (
            tooltip: 'Retour aux Demandes & Triage Run',
            onBack: _requestsNavController.goBack,
          );
        }
        return (tooltip: sectionTooltip, onBack: goToRunMenu);
      default:
        return null;
    }
  }
}
