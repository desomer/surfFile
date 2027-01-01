part of '../spec_forge_shell.dart';

/// Contenu des rubriques Réaliser, Vérifier et Exploiter.
extension _ShellBuildRunContent on _SpecForgeShellState {
  TestLinksView _buildTestLinksView(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final qaSpec = widget.controller.project?.qaSpec;
    return TestLinksView(
      gherkinFeaturesCount: qaSpec?.features.length ?? 0,
      tddCasesCount: qaSpec?.totalTddCaseCount ?? 0,
      fixturesCount: qaSpec?.fixtures.length ?? 0,
      domainsCount: catalog.domains.length,
      environmentsCount: catalog.environments.length,
      onLinkTap: (item) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${item.label} — bientôt disponible'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      },
    );
  }

  Widget _buildRunRequestsView({
    RequestsBacklogScope scope = RequestsBacklogScope.run,
    String? title,
  }) => RunRequestsView(
    key: ValueKey(
      'requests-${scope.id}-${identityHashCode(widget.controller.store)}',
    ),
    controller: widget.controller,
    backlogScope: scope,
    title: title ?? scope.label,
    navigationController: _requestsNavController,
    pickDirectory: widget.pickDirectory,
    onOpenRunTask: (taskId) => _update(() {
      _selectedRailIndex = _railRun;
      _initialRunTaskId = taskId;
      _activeRunLinkId = 'run_recurring_tasks';
      _buildNavController.reset();
      _requestsNavController.reset();
    }),
    onOpenAdr: (adrId) => _update(() {
      _selectedRailIndex = _railDesign;
      _activeDesignLinkId = 'architecture_decisions';
      _initialAdrId = adrId;
      _designDetail = null;
      _modelsNavController.reset();
      _buildNavController.reset();
    }),
    onOpenSpecProject: (projectId, {String? initiativeId}) async {
      if (widget.controller.project?.id != projectId) {
        await widget.controller.openProject(projectId);
      }
      if (!mounted) return;
      _update(() {
        _selectedRailIndex = _railSpec;
        _activeSpecLinkId = 'initiatives';
        _wizardOpenedFromInitiatives = false;
        _buildNavController.reset();
        _requestsNavController.reset();
      });
    },
    onOpenWizardTarget: _openWizardTargetFromRequest,
    onOpenArtifact: _openArtifactNavigationTarget,
    pickAttachments: widget.pickAttachments,
    pasteAttachments: widget.pasteAttachments,
    hasClipboardMedia: widget.hasClipboardMedia,
    pasteClipboardMedia: widget.pasteClipboardMedia,
  );

  Future<void> _openArtifactNavigationTarget(
    SpecForgeArtifactNavigationTarget target,
  ) async {
    final targetProjectId = target.projectId?.trim();
    if (targetProjectId != null &&
        targetProjectId.isNotEmpty &&
        widget.controller.project?.id != targetProjectId) {
      await widget.controller.openProject(targetProjectId);
      if (!mounted) return;
    }

    final project = widget.controller.project;
    if (project == null) {
      _update(() {
        _showLandingPage = false;
        _selectedRailIndex = _railSpec;
        _activeSpecLinkId = 'projects';
      });
      return;
    }

    // Sélectionne la Feature source si renseignée (par id ou par code FEAT-xx)
    final desiredFeat = target.featureId?.trim();
    if (desiredFeat != null && desiredFeat.isNotEmpty) {
      final norm = desiredFeat.toLowerCase();
      final match = project.allFeatures
          .where(
            (f) =>
                f.id.toLowerCase() == norm ||
                f.code.trim().toLowerCase() == norm,
          )
          .firstOrNull;
      if (match != null && match.id != project.activeFeatureId) {
        await widget.controller.selectActiveFeature(match.id);
        if (!mounted) return;
      }
    }

    final nextSpecLinkId = switch (target.kind) {
      SpecForgeArtifactLinkKind.requirement ||
      SpecForgeArtifactLinkKind.businessRule ||
      SpecForgeArtifactLinkKind.feature => 'wizard',
      SpecForgeArtifactLinkKind.screen ||
      SpecForgeArtifactLinkKind.journey => 'ux_wizard',
      SpecForgeArtifactLinkKind.gherkin ||
      SpecForgeArtifactLinkKind.fixture => 'qa_wizard',
    };

    switch (target.kind) {
      case SpecForgeArtifactLinkKind.requirement:
        await widget.controller.goToStage(SpecForgeStage.specifications);
      case SpecForgeArtifactLinkKind.businessRule:
        await widget.controller.goToStage(SpecForgeStage.businessRules);
      case SpecForgeArtifactLinkKind.screen:
        await widget.controller.goToUxStage(
          UxForgeStage.screenBlueprints,
          navigationOnly: _isLifecyclePageReadOnlyForRole(nextSpecLinkId),
        );
      case SpecForgeArtifactLinkKind.journey:
        await widget.controller.goToUxStage(
          UxForgeStage.userJourneys,
          navigationOnly: _isLifecyclePageReadOnlyForRole(nextSpecLinkId),
        );
      case SpecForgeArtifactLinkKind.gherkin:
        await widget.controller.goToQaStage(QaForgeStage.gherkinFeatures);
      case SpecForgeArtifactLinkKind.fixture:
        await widget.controller.goToQaStage(QaForgeStage.testFixtures);
      case SpecForgeArtifactLinkKind.feature:
        break;
    }
    if (!mounted) return;

    _update(() {
      _showLandingPage = false;
      _wizardOpenedFromInitiatives = false;
      _lexiconReturnSpecLinkId = null;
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
      _selectedRailIndex = _railSpec;
      _activeSpecLinkId = nextSpecLinkId;
    });
  }

  Future<void> _openWizardTargetFromRequest(
    SpecForgeTaskTarget target,
    RunRequest request,
  ) async {
    final linkedProjectId = request.links.projectId?.trim();
    if (target.requiresProject &&
        widget.controller.project == null &&
        linkedProjectId != null &&
        linkedProjectId.isNotEmpty) {
      await widget.controller.openProject(linkedProjectId);
      if (!mounted) return;
    }

    final hasProject = widget.controller.project != null;
    final targetDomainId = request.scope.domainIds.firstOrNull;
    final targetAdrId = request.links.adrIds.firstOrNull;
    final targetRunTaskId = request.links.runTaskIds.firstOrNull;

    _update(() {
      _showLandingPage = false;
      _wizardOpenedFromInitiatives = false;
      _lexiconReturnSpecLinkId = null;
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

      void goSpec(String linkId, {bool requiresProject = false}) {
        _selectedRailIndex = _railSpec;
        _activeSpecLinkId = (requiresProject && !hasProject)
            ? 'projects'
            : linkId;
      }

      void goDesign(
        String linkId, {
        String? domainId,
        String? adrId,
        String? serviceId,
      }) {
        _selectedRailIndex = _railDesign;
        _activeDesignLinkId = linkId;
        _initialModelsDomainId = domainId;
        _initialAdrId = adrId;
        _initialServiceId = serviceId;
        _initialDesignSearchQuery = null;
        _initialDesignProtocolFilter = null;
      }

      void goBuild(String linkId) {
        _selectedRailIndex = _railBuild;
        _activeBuildLinkId = linkId;
      }

      switch (target) {
        case SpecForgeTaskTarget.specWizard:
          goSpec('wizard', requiresProject: true);
        case SpecForgeTaskTarget.specUxWizard:
          goSpec('ux_wizard', requiresProject: true);
        case SpecForgeTaskTarget.specQaWizard:
          goSpec('qa_wizard', requiresProject: true);
        case SpecForgeTaskTarget.specProjectAudit:
          goSpec('project_audit', requiresProject: true);
        case SpecForgeTaskTarget.specCostWizard:
          goSpec('cost_wizard', requiresProject: true);
        case SpecForgeTaskTarget.specInitiatives:
          goSpec('initiatives', requiresProject: true);
        case SpecForgeTaskTarget.specReverseSpec:
          goSpec('reverse_spec');
        case SpecForgeTaskTarget.specCompanyGlossary:
          goSpec('company_glossary');
        case SpecForgeTaskTarget.specModelingDictionary:
          goDesign('modeling_dictionary');
        case SpecForgeTaskTarget.designDomainManagement:
          goDesign('domain_management');
        case SpecForgeTaskTarget.designSystemsServices:
          goDesign('systems_services', domainId: targetDomainId);
        case SpecForgeTaskTarget.designContextMap:
          goDesign('context_map', domainId: targetDomainId);
        case SpecForgeTaskTarget.designArchitecturePlan:
          goDesign('architecture_plan', domainId: targetDomainId);
        case SpecForgeTaskTarget.designAdr:
          goDesign(
            'architecture_decisions',
            domainId: targetAdrId != null ? null : targetDomainId,
            adrId: targetAdrId,
          );
        case SpecForgeTaskTarget.designModelsContracts:
          goDesign('models_contracts', domainId: targetDomainId);
        case SpecForgeTaskTarget.designValueObjects:
          goDesign('value_objects', domainId: targetDomainId);
        case SpecForgeTaskTarget.designGlossaryGovernance:
          goDesign('glossary_governance');
        case SpecForgeTaskTarget.designUsecaseOrchestration:
          goDesign('usecase_orchestration', domainId: targetDomainId);
        case SpecForgeTaskTarget.designInboundEntryPoints:
          goDesign('inbound_entry_points', domainId: targetDomainId);
        case SpecForgeTaskTarget.designOutboundMapping:
          goDesign('outbound_mapping', domainId: targetDomainId);
        case SpecForgeTaskTarget.designFrontDesignSystem:
          goDesign('front_design_system', domainId: targetDomainId);
        case SpecForgeTaskTarget.designFrontPresentation:
          goDesign('front_presentation', domainId: targetDomainId);
        case SpecForgeTaskTarget.designFrontNavigation:
          goDesign('front_navigation', domainId: targetDomainId);
        case SpecForgeTaskTarget.designOpenSpec:
          goDesign('openspec', domainId: targetDomainId);
        case SpecForgeTaskTarget.buildTechStacks:
          goBuild('tech_stacks');
        case SpecForgeTaskTarget.buildAgenticPrompts:
          goBuild('agentic_prompts');
        case SpecForgeTaskTarget.buildFrontNoCode:
          goBuild('front_nocode');
        case SpecForgeTaskTarget.runRecurringTasks:
          _selectedRailIndex = _railRun;
          _activeRunLinkId = 'run_recurring_tasks';
          _initialRunTaskId = targetRunTaskId;
        case SpecForgeTaskTarget.globalQuestion:
          _selectedRailIndex = _railQuestion;
      }
    });

    if (target.requiresProject && !hasProject && mounted) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Ouvrez ou créez d’abord un projet Spec pour accéder à « ${target.label} ».',
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
    }
  }

  Widget _buildRunContent(BuildContext context) {
    if (_activeRunLinkId == 'run_requests') {
      return _buildRunRequestsView(scope: RequestsBacklogScope.run);
    }
    if (_activeRunLinkId == 'run_recurring_tasks') {
      return RunRecurringTasksView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialTaskId: _initialRunTaskId,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    // Sans page ouverte, la rubrique du menu est affichée à la place.
    return const SizedBox.shrink();
  }

  RunLinksView _buildRunLinksView(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final runCatalog = widget.controller.runCatalog;
    final runSummary = widget.controller.backlogsSummaryFor(
      RequestsBacklogScope.run,
    );
    return RunLinksView(
      environmentsCount: catalog.environments.length,
      servicesCount: catalog.microservices.length,
      recurringTasksCount: runCatalog.tasks.length,
      requestsCount: runSummary.totalRequests,
      openRequestsCount: runSummary.openRequests,
      backlogsCount: runSummary.activeBacklogsCount,
      onLinkTap: (item) {
        if (item.id == 'run_requests' || item.id == 'run_recurring_tasks') {
          _update(() {
            _initialRunTaskId = null;
            _activeRunLinkId = item.id;
          });
          return;
        }
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${item.label} — bientôt disponible'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      },
    );
  }

  Widget _buildBuildContent(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    if (_activeBuildLinkId == 'build_backlog') {
      return KeyedSubtree(
        key: const ValueKey('spec-forge-build-backlog-view'),
        child: _buildRunRequestsView(
          scope: RequestsBacklogScope.build,
          title: BuildLinksView.buildBacklogLabel,
        ),
      );
    }
    if (_activeBuildLinkId == 'tech_stacks') {
      final activeDomainId = widget.controller.activeDesignDomainId;
      final activeDomain = catalog.domains
          .where((d) => d.id == activeDomainId)
          .firstOrNull;
      return BuildTechStacksView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialStackId: activeDomain?.techStackId,
        pickDirectory: widget.pickDirectory,
      );
    }
    if (_activeBuildLinkId == 'agentic_prompts') {
      return KeyedSubtree(
        key: const ValueKey('spec-forge-build-view'),
        child: BuildDesignItemsView(
          key: ObjectKey(widget.controller.store),
          controller: widget.controller,
          navigationController: _buildNavController,
          pickDirectory: widget.pickDirectory,
          onManageDomains: () {
            _update(() {
              _selectedRailIndex = 1;
              _activeDesignLinkId = 'domain_management';
              _designDetail = null;
              _modelsNavController.reset();
              _buildNavController.reset();
            });
          },
        ),
      );
    }
    if (_activeBuildLinkId == 'front_nocode') {
      return KeyedSubtree(
        key: const ValueKey('spec-forge-build-front-nocode-view'),
        child: BuildFrontNoCodeView(
          key: ObjectKey(widget.controller.store),
          controller: widget.controller,
          pickDirectory: widget.pickDirectory,
          onManageDomains: () {
            _update(() {
              _selectedRailIndex = 1;
              _activeDesignLinkId = 'domain_management';
              _designDetail = null;
              _modelsNavController.reset();
              _buildNavController.reset();
            });
          },
          onOpenFrontendScreens: () {
            _update(() {
              _selectedRailIndex = 1;
              _activeDesignLinkId = 'front_presentation';
              _designDetail = null;
              _modelsNavController.reset();
              _buildNavController.reset();
            });
          },
        ),
      );
    }
    // Sans page ouverte, la rubrique du menu est affichée à la place.
    return const SizedBox.shrink();
  }

  BuildLinksView _buildBuildLinksView(BuildContext context) {
    final catalog = widget.controller.domainCatalog;
    final buildSummary = widget.controller.backlogsSummaryFor(
      RequestsBacklogScope.build,
    );
    return BuildLinksView(
      techStacksCount: catalog.techStacks.length,
      domainsCount: catalog.domains.length,
      requestsCount: buildSummary.totalRequests,
      openRequestsCount: buildSummary.openRequests,
      backlogsCount: buildSummary.activeBacklogsCount,
      onLinkTap: (item) {
        if (item.id == 'build_backlog' ||
            item.id == 'tech_stacks' ||
            item.id == 'agentic_prompts' ||
            item.id == 'front_nocode') {
          _update(() {
            _activeBuildLinkId = item.id;
            _buildNavController.reset();
          });
          return;
        }
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${item.label} — bientôt disponible'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      },
    );
  }
}
