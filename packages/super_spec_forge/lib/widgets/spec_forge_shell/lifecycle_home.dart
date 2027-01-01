part of '../spec_forge_shell.dart';

/// Pages dont le contenu appartient à la feature active.
const Set<String> _featureSpecLinks = <String>{
  'wizard',
  'ux_wizard',
  'qa_wizard',
  'cost_wizard',
  'user_story_wizard',
  'promote_to_design',
};

/// Accueil : projet livré, reste à faire, avancement et prochaine action.
extension _ShellLifecycleHome on _SpecForgeShellState {
  /// Signale au-dessus de [content] les fichiers illisibles du workspace et
  /// les sauvegardes échouées.
  Widget _withStorageFailureBanner(Widget content) {
    final controller = widget.controller;
    final failures = controller.storageLoadFailures;
    final saveFailures = controller.storageSaveFailures;
    return Column(
      children: [
        if (failures.isNotEmpty)
          StorageLoadFailureBanner(
            failures: failures,
            onReload: controller.isSending || controller.isSaving
                ? null
                : () => unawaited(controller.reloadWorkspace()),
          ),
        if (saveFailures.isNotEmpty)
          StorageSaveFailureBanner(
            failures: saveFailures,
            onRetry: controller.isSaving
                ? null
                : () => unawaited(controller.retryFailedSaves()),
          ),
        Expanded(key: const ValueKey('spec-forge-page'), child: content),
      ],
    );
  }

  /// Signale au-dessus de [content] que la feature active est close.
  Widget _withClosedFeatureBanner(
    BuildContext context,
    SpecForgeProject? project,
    SpecForgePrism prism,
    Widget content,
  ) {
    final feature = project?.activeFeature;
    if (feature == null ||
        !feature.status.isClosed ||
        !_featureSpecLinks.contains(_activeSpecLinkId)) {
      return content;
    }
    // Dispatcher un objet ou écrire des user stories ne modifie pas la feature.
    // Le lexique et les coûts de tout le projet ne lui appartiennent pas.
    final isLocked = switch (_activeSpecLinkId) {
      'wizard' => project!.currentStage != SpecForgeStage.lexicon,
      'ux_wizard' || 'qa_wizard' => true,
      'cost_wizard' =>
        widget.controller.effectiveCostScopeMode ==
            CostWorkspaceScopeMode.activeFeature,
      _ => false,
    };
    return Column(
      children: [
        ClosedFeatureBanner(
          feature: feature,
          isReadOnly: isLocked,
          onOpenRecord: () {
            _pushCurrentSpecBackTarget(tooltip: 'Retour à la page précédente');
            _update(() => _activeSpecLinkId = 'feature_closure');
          },
          onReopen: prism.canEdit && !widget.controller.isSending
              ? () => unawaited(
                  confirmReopenFeature(context, widget.controller, feature),
                )
              : null,
        ),
        Expanded(
          child: isLocked ? ReadOnlyPrismScope(child: content) : content,
        ),
      ],
    );
  }

  /// Ouvre la page [pageId] de la feature désignée par [origin], en changeant
  /// de projet si besoin. Le bouton Retour ramène au domaine [domainId].
  Future<void> _openDeliveredFeature(
    String domainId,
    SnapshotOrigin origin,
    String pageId,
  ) async {
    final controller = widget.controller;
    if (controller.isSending) return;
    if (controller.project?.id != origin.projectId) {
      await controller.openProject(origin.projectId);
    }
    if (!mounted) return;
    final project = controller.project;
    if (project?.id != origin.projectId ||
        project?.featureById(origin.featureId) == null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Cette feature n’existe plus dans son projet.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    if (project!.activeFeatureId != origin.featureId) {
      await controller.selectActiveFeature(origin.featureId);
    }
    if (!mounted) return;
    if (pageId == 'ux_wizard') {
      controller.setUxScopeMode(UxWorkspaceScopeMode.activeFeature);
    }
    _update(() {
      _resetLifecycleSubNavigation();
      _selectedRailIndex = _railSpec;
      _activeSpecLinkId = pageId;
      _specBackStack.add(
        _SpecBackNavigationEntry(
          specLinkId: pageId,
          tooltip: 'Retour au domaine',
          designDomainId: domainId,
        ),
      );
    });
  }

  /// Ouvre la page où corriger [alert] : l'objet à dispatcher, ou le domaine.
  void _fixClosureAlert(ClosureAcceptedAlert alert) {
    final project = widget.controller.project;
    if (project == null) return;
    switch (alert.kind) {
      case ClosureAlertKind.notPromoted || ClosureAlertKind.specDrift:
        _pushCurrentSpecBackTarget(tooltip: 'Retour à la clôture');
        _update(() {
          _unpromotedObjectsProjectId = null;
          _promotionObjectFocus = (
            projectId: project.id,
            featureId: project.activeFeatureId,
            objectId: alert.artifactId,
          );
          _activeSpecLinkId = 'promote_to_design';
        });
      case ClosureAlertKind.undeliveredInDomain ||
          ClosureAlertKind.sharedContract:
        unawaited(
          _handleProjectAuditJump(
            targetWizard: 'design',
            targetDomainId: alert.domainId,
          ),
        );
    }
  }

  /// Repart d'une page neuve, sauf au retour d'un constat ouvert depuis elle.
  void _prepareRemainingWork(String? featureId) {
    final draft = _remainingWorkDraft;
    if (featureId == null && draft.isFixing) {
      draft.isFixing = false;
      return;
    }
    _remainingWorkDraft = SpecRemainingWorkDraft(featureId: featureId);
  }

  void _openRemainingWork({String? featureId}) {
    if (widget.controller.project == null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Ouvrez ou créez d’abord un projet'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }
    _update(() {
      _resetLifecycleSubNavigation();
      _selectedRailIndex = _railSpec;
      _activeSpecLinkId = 'remaining_work';
      _prepareRemainingWork(featureId);
    });
    _effectiveRecentPagesController.record('remaining_work');
  }

  void _openHelp(String id) {
    switch (id) {
      case 'help_notions':
        unawaited(
          showSpecForgeNotionsHelpDialog(
            context,
            onOpenDestination: _openSolutionDestination,
          ),
        );
      case 'archimate_help':
        unawaited(showDesignArchiMateHelpDialog(context));
      case 'help_context_map':
        unawaited(showContextMapNotionsHelpDialog(context));
      case 'help_bdd_tdd':
        unawaited(showQaBddTddPhilosophyHelpDialog(context));
      case 'help_costs':
        unawaited(showCostCalculationHelpDialog(context));
      case 'one_pager':
        _openExecutiveOnePagerCallback(context)();
      case 'marketing_playbook':
        _openMarketingPlaybookCallback(context)();
    }
  }

  /// Décisions en attente de [project], relues seulement s'il change.
  SpecPendingDecisions _pendingDecisionsOf(SpecForgeProject project) {
    if (!identical(_decisionsProject, project)) {
      _decisionsProject = project;
      _decisions = SpecPendingDecisions.of(project);
    }
    return _decisions;
  }

  /// Reste à faire de [project]. L'audit complet étant coûteux, il n'est
  /// relancé que si l'une de ses entrées change.
  SpecRemainingWork _remainingWorkOf(SpecForgeProject project) {
    final controller = widget.controller;
    final inputs = (
      project,
      controller.companyGlossary as Object,
      controller.modelPreferences as Object,
      controller.domainCatalog as Object,
    );
    final previous = _remainingWorkInputs;
    final cached = _remainingWork;
    if (cached != null &&
        previous != null &&
        identical(previous.$1, inputs.$1) &&
        identical(previous.$2, inputs.$2) &&
        identical(previous.$3, inputs.$3) &&
        identical(previous.$4, inputs.$4)) {
      return cached;
    }
    _remainingWorkInputs = inputs;
    return _remainingWork = SpecRemainingWork.from(
      project,
      controller.computeProjectAuditReport()?.findings ?? const [],
      decisions: _pendingDecisionsOf(project),
    );
  }

  Widget _buildRemainingWork(SpecForgeProject project) {
    final controller = widget.controller;
    final canEdit =
        _effectivePrismController.value.canEdit && !controller.isSending;
    return SpecRemainingWorkView(
      key: ValueKey((project.id, _remainingWorkDraft)),
      project: project,
      work: _remainingWorkOf(project),
      draft: _remainingWorkDraft,
      onOpenFinding: (finding) {
        _remainingWorkDraft.isFixing = true;
        unawaited(
          _handleProjectAuditJump(
            featureId: finding.featureId,
            targetWizard: finding.targetWizard,
            targetStageName: finding.targetStageName,
            targetDomainId: finding.targetDomainId,
          ),
        );
      },
      onAnswer: canEdit
          ? (question, answer) =>
                unawaited(controller.answerPendingQuestion(question, answer))
          : null,
      onDecideImpact: canEdit
          ? (impact, {required accepted}) => unawaited(
              controller.decidePendingImpact(impact, accepted: accepted),
            )
          : null,
      onSetScreensScope: canEdit
          ? (scope) => unawaited(controller.setProjectScreensScope(scope))
          : null,
      onIgnore: canEdit
          ? (findings) => unawaited(
              controller.acknowledgeProjectAuditFindings([
                for (final finding in findings) finding.id,
              ]),
            )
          : null,
    );
  }

  /// Avancement de [project], relu seulement quand le projet change.
  SpecProgressMap _progressMapOf(SpecForgeProject project) {
    final cached = _progressMap;
    if (cached != null && identical(_progressProject, project)) return cached;
    _progressProject = project;
    return _progressMap = SpecProgressMap.of(project);
  }

  SpecForgeJourney _readJourney(SpecForgeProject project) {
    final controller = widget.controller;
    return SpecForgeJourney(
      project,
      pendingDecisions: _pendingDecisionsOf(project),
      promotedFeatureIds: <String>{
        for (final domain in controller.domainCatalog.domains)
          if (domain.contracts case final contracts?)
            for (final MapEntry(:key, :value) in contracts.details.entries)
              if (value.specOrigin case final origin?
                  when origin.projectId == project.id &&
                      // Les métadonnées d'un contrat supprimé sont conservées.
                      contracts.entryById(key) != null)
                origin.featureId,
      },
      hasBuildRequests: controller
          .backlogRegistryFor(RequestsBacklogScope.build)
          .activeBacklogs
          .any(
            (backlog) => controller
                .catalogForBacklog(RequestsBacklogScope.build, backlog.id)
                .requests
                .any((request) => request.links.projectId == project.id),
          ),
      builtFeatureIds: SpecForgeJourney.builtFeaturesOf(project.id, [
        // Un backlog terminé peut avoir été archivé : il compte aussi.
        for (final backlog in controller.backlogsFor(
          RequestsBacklogScope.build,
        ))
          ...controller
              .catalogForBacklog(RequestsBacklogScope.build, backlog.id)
              .requests,
      ]),
    );
  }

  /// Ouvre l'étape d'une feature depuis la carte d'avancement, ou ses décisions
  /// lorsqu'elle en attend.
  Future<void> _openProgressCell(
    SpecFeatureSpec feature,
    SpecProgressCell cell,
  ) async {
    if (cell.state == SpecProgressState.decision) {
      _openRemainingWork(featureId: feature.id);
      return;
    }
    final controller = widget.controller;
    await controller.selectActiveFeature(feature.id);
    if (!mounted || controller.project?.activeFeatureId != feature.id) return;
    // L'étape change aussitôt : la page n'attend pas son enregistrement.
    if (cell.step.stage case final stage?) {
      unawaited(controller.goToStage(stage));
    }
    _openLifecyclePage(SpecForgeNavSection.locate(cell.step.pageId)!.page);
  }

  Widget _buildProgressMap(SpecForgeProject project) {
    final controller = widget.controller;
    final isBusy = controller.isSending;
    return SpecProgressMapView(
      key: ValueKey('spec-progress-${project.id}'),
      map: _progressMapOf(project),
      activeFeatureId: project.activeFeatureId,
      pendingDecisionsCount: _pendingDecisionsOf(project).all.length,
      onSelectFeature: isBusy
          ? null
          : (feature) => unawaited(controller.selectActiveFeature(feature.id)),
      onOpenCell: isBusy
          ? null
          : (feature, cell) => unawaited(_openProgressCell(feature, cell)),
    );
  }

  Future<void> _openNextAction(SpecForgeNextAction action) async {
    if (action.featureId case final featureId?) {
      // L'accueil propose alors la prochaine action de cette feature.
      await widget.controller.selectActiveFeature(featureId);
      return;
    }
    final stage = action.stage;
    if (stage != null) {
      await widget.controller.goToStage(stage);
      if (!mounted) return;
    }
    _openLifecyclePage(SpecForgeNavSection.locate(action.pageId)!.page);
  }

  Widget _buildLifecycleHome(SpecForgeProject? project) => SpecForgeHomeView(
    journey: project == null ? null : _readJourney(project),
    featureSelector: project == null ? null : _buildFeatureSelector(project),
    recentProjects: widget.controller.recentProjects,
    recentPages: <SpecForgeNavPage>[
      for (final id in _effectiveRecentPagesController.value)
        ?SpecForgeNavSection.locate(id)?.page,
    ],
    onOpenPage: _openLifecyclePage,
    onOpenSection: _openLifecycleSection,
    onOpenNextAction: (action) => unawaited(_openNextAction(action)),
    onOpenProject: (summary) =>
        unawaited(widget.controller.openProject(summary.id)),
    onHandoff: project == null || widget.controller.isSending
        ? null
        : (step) => unawaited(
            widget.controller.updateFeatureMetadata(
              featureId: project.activeFeatureId,
              handoff: SpecFeatureHandoff(
                step: step,
                updatedAt: DateTime.now().toUtc(),
              ),
            ),
          ),
    onSelectRole: _effectivePrismController.setRole,
  );
}
