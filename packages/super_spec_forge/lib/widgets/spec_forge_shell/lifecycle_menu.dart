part of '../spec_forge_shell.dart';

/// Menu, assistant, rubriques et fil d’Ariane.
extension _ShellLifecycleMenu on _SpecForgeShellState {
  GlobalQuestionChatPane _buildGlobalQuestionPane() => GlobalQuestionChatPane(
    controller: widget.controller,
    onNavigateToSpec: () => _update(() {
      _selectedRailIndex = _railSpec;
      _activeSpecLinkId = widget.controller.project != null ? 'wizard' : null;
    }),
    pickAttachments: widget.pickAttachments,
    pasteAttachments: widget.pasteAttachments,
    hasClipboardMedia: widget.hasClipboardMedia,
    pasteClipboardMedia: widget.pasteClipboardMedia,
    markdownViewerSurfaceBuilder: widget.markdownViewerSurfaceBuilder,
    markdownBrowserLauncher: widget.markdownBrowserLauncher,
  );

  /// Vrai si la page affichée a un chat propre, non masqué par sa visibilité.
  bool _hasPageChat(_LifecycleLocation location, SpecForgePrism prism) {
    final id = location.page?.id;
    if (!SpecForgeNavSection.pagesWithChat.contains(id)) return false;
    final descriptor = _resolveCurrentPageVisibilityDescriptor();
    final notionId = switch (id) {
      'wizard' => SpecWizardNotions.aiChatPane,
      'qa_wizard' => QaWizardNotions.aiChatPane,
      'initiatives' => InitiativesPageNotions.aiChatPane,
      'context_map' => ContextMapWizardNotions.aiChatPane,
      _ => null,
    };
    return descriptor == null ||
        notionId == null ||
        _effectivePageVisibilityController.isVisible(
          descriptor,
          notionId,
          prism,
        );
  }

  /// Bouton Assistant : chat de la page s'il existe, sinon questions
  /// transverses à droite. Les historiques restent distincts.
  Widget _buildAssistantButton(
    _LifecycleLocation location,
    SpecForgePrism prism,
  ) {
    final hasPageChat = _hasPageChat(location, prism);
    final isQuestionPage = location.page?.area == SpecForgeNavArea.question;
    final isOpen =
        isQuestionPage || (hasPageChat ? prism.showAiChat : _isAssistantOpen);
    final label = isQuestionPage
        ? 'Assistant'
        : isOpen
        ? 'Masquer l’assistant'
        : 'Afficher l’assistant';
    final onPressed = isQuestionPage
        ? null
        : () {
            if (hasPageChat) {
              _effectivePrismController.setShowAiChat(!prism.showAiChat);
            } else {
              _update(() => _isAssistantOpen = !_isAssistantOpen);
            }
          };
    return IconButton.filledTonal(
      key: const ValueKey('spec-forge-assistant-btn'),
      tooltip: label,
      isSelected: isOpen,
      visualDensity: VisualDensity.compact,
      iconSize: 20,
      icon: const Icon(Icons.forum_outlined),
      selectedIcon: const Icon(Icons.forum_rounded),
      onPressed: onPressed,
    );
  }

  void _openPageVisibility(SpecForgePageVisibilityDescriptor descriptor) =>
      unawaited(
        showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Visibilité de la page'),
            content: SizedBox(
              width: 640,
              height: 560,
              child: SingleChildScrollView(
                child: SpecForgePageVisibilityTab(
                  descriptor: descriptor,
                  visibilityController: _effectivePageVisibilityController,
                  prismController: _effectivePrismController,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
        ),
      );

  Widget _buildLifecycleMenu(
    _LifecycleLocation location,
    SpecForgeProject? project,
    SpecForgeRole role,
  ) => SpecForgeLifecycleMenu(
    activeSection: location.section,
    activePageId:
        location.page?.id ?? (_showLifecycleRoadmap ? 'roadmap' : null),
    onOpenSection: _openLifecycleSection,
    onOpenPage: _openLifecyclePage,
    readOnlyPageIds: _readOnlyPages(location.section, role),
    project: project,
    gitChangesCount: _gitChangesCount,
    gitAheadCount: _gitAheadCount,
    gitBehindCount: _gitBehindCount,
    gitStatusError: _gitStatusError,
    pendingDecisionsCount: project == null
        ? 0
        : _pendingDecisionsOf(project).all.length,
    journey: project == null ? null : _readJourney(project),
    progressMap: project == null ? null : _progressMapOf(project),
    isMcpRunning: _effectiveMcpServerController.isRunning,
  );

  /// Sélecteur de la feature active, partagé par l'accueil et « Spécifier ».
  Widget _buildFeatureSelector(SpecForgeProject project) => SizedBox(
    width: 380,
    child: SpecForgeFeatureSelector(
      project: project,
      onSelected: widget.controller.isSending
          ? null
          : (feature) =>
                unawaited(widget.controller.selectActiveFeature(feature.id)),
      onManage: () =>
          _openLifecyclePage(SpecForgeNavSection.locate('initiatives')!.page),
    ),
  );

  /// Feature active de « Spécifier », seule rubrique dont toutes les pages en
  /// dépendent, et métier qui a la main dessus.
  Widget _buildFeatureHeader(SpecForgeProject project) => Wrap(
    spacing: 8,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _buildFeatureSelector(project),
      TextButton(
        key: const ValueKey('nav-handoff'),
        onPressed: () => _openLifecycleSection(SpecForgeNavSection.home),
        child: Text(switch (project.activeFeature.handoff.step) {
          SpecFeatureHandoffStep.taken => 'Prise en charge par le Dev',
          final step => 'La main est ${step.recipient}',
        }),
      ),
    ],
  );

  Widget _buildLifecycleSection(
    BuildContext context,
    SpecForgeNavSection section,
    SpecForgeProject? project,
  ) => ListenableBuilder(
    listenable: _effectiveWebPreviewServer,
    builder: (context, _) => SpecForgeLifecycleSectionView(
      section: section,
      showRoadmap: _showLifecycleRoadmap,
      sources: _buildLegacySections(context),
      onOpenPage: _openLifecyclePage,
      readOnlyPageIds: _readOnlyPages(
        section,
        _effectivePrismController.value.role,
      ),
      headerTrailing: project != null && section == SpecForgeNavSection.specify
          ? _buildFeatureHeader(project)
          : null,
      progress: project != null && section == SpecForgeNavSection.specify
          ? _buildProgressMap(project)
          : null,
      remainingWorkSummary: project == null
          ? null
          : switch (_pendingDecisionsOf(project).all.length) {
              0 => 'Aucune décision en attente',
              1 => '1 décision à prendre',
              final count => '$count décisions à prendre',
            },
      quote: switch (section) {
        SpecForgeNavSection.frame => const DesignQuoteBanner(
          quoteText: SpecLinksView.quoteText,
          quoteAuthor: SpecLinksView.quoteAuthor,
          illustrationSvg: SpecLinksView.quoteIllustrationSvg,
        ),
        SpecForgeNavSection.design => const DesignQuoteBanner(
          quoteText: DesignLinksView.quoteText,
          quoteAuthor: DesignLinksView.quoteAuthor,
          illustrationSvg: DesignLinksView.quoteIllustrationSvg,
        ),
        SpecForgeNavSection.build => const DesignQuoteBanner(
          quoteText: BuildLinksView.quoteText,
          quoteAuthor: BuildLinksView.quoteAuthor,
          illustrationSvg: BuildLinksView.quoteIllustrationSvg,
        ),
        SpecForgeNavSection.evaluate => const DesignQuoteBanner(
          quoteText: TestLinksView.quoteText,
          quoteAuthor: TestLinksView.quoteAuthor,
          illustrationSvg: TestLinksView.quoteIllustrationSvg,
        ),
        SpecForgeNavSection.operations => const DesignQuoteBanner(
          quoteText: RunLinksView.quoteText,
          quoteAuthor: RunLinksView.quoteAuthor,
          illustrationSvg: RunLinksView.quoteIllustrationSvg,
        ),
        _ => null,
      },
    ),
  );

  bool _showsAppBarFeatureSwitcher(SpecForgePrism prism) =>
      !_showLandingPage &&
      _selectedRailIndex == _railSpec &&
      (_isWizardSpecLink(_activeSpecLinkId) ||
          _activeSpecLinkId == 'promote_to_design' ||
          _activeSpecLinkId == 'feature_closure') &&
      (_activeSpecLinkId != 'wizard' ||
          _isSpecWizardNotionVisible(
            SpecWizardNotions.appbarFeatureSwitcher,
            prism,
          )) &&
      (_activeSpecLinkId != 'qa_wizard' ||
          _isQaWizardNotionVisible(
            QaWizardNotions.appbarFeatureSwitcher,
            prism,
          ));

  /// Sélecteur de feature active des ateliers ; [maxLabelWidth] (fil d'Ariane)
  /// affiche le libellé complet de la feature si la place le permet.
  Widget _buildAppBarFeatureSwitcher(
    SpecForgeProject project, {
    double? maxLabelWidth,
  }) {
    final isCost = _activeSpecLinkId == 'cost_wizard';
    final isPromotion = _activeSpecLinkId == 'promote_to_design';
    final scopedCount = isCost
        ? CostProjectAggregator.scopedFeatures(project).length
        : 0;
    return _ActiveFeatureAppBarMenu(
      project: project,
      disabled:
          widget.controller.isSending ||
          (isPromotion && _pendingBusinessObjectPromotions > 0),
      maxLabelWidth: maxLabelWidth,
      isWholeProjectSelected: isPromotion
          ? _unpromotedObjectsProjectId == project.id
          : isCost &&
                widget.controller.effectiveCostScopeMode ==
                    CostWorkspaceScopeMode.wholeProject,
      wholeProjectOptionLabel: isPromotion
          ? UnpromotedBusinessObjectsView.label
          : isCost &&
                (project.totalFeatureCount > 1 || project.hasProjectCostContent)
          ? 'Tout le projet ($scopedCount FEAT — objets mutualisés)'
          : null,
      wholeProjectPillLabel: isPromotion
          ? 'Non dispatchés'
          : 'Projet ($scopedCount)',
      wholeProjectTooltipLabel: isPromotion
          ? UnpromotedBusinessObjectsView.label
          : null,
      onSelectWholeProject: switch (_activeSpecLinkId) {
        'promote_to_design' => () => _update(() {
          _unpromotedObjectsProjectId = project.id;
          _promotionObjectFocus = null;
        }),
        'cost_wizard' => () => widget.controller.setCostScopeMode(
          CostWorkspaceScopeMode.wholeProject,
        ),
        _ => null,
      },
      onManagePortfolio: () => _update(() {
        _activeSpecLinkId = 'initiatives';
        _wizardOpenedFromInitiatives = false;
        _lexiconReturnSpecLinkId = null;
      }),
      onSelectFeature: (featureId) async {
        if (isPromotion) {
          _update(() {
            _unpromotedObjectsProjectId = null;
            _promotionObjectFocus = null;
          });
        }
        if (_activeSpecLinkId == 'cost_wizard') {
          widget.controller.setCostScopeMode(
            CostWorkspaceScopeMode.activeFeature,
          );
        }
        await widget.controller.selectActiveFeature(featureId);
      },
    );
  }

  /// Élément Design ouvert (modèle, point d'entrée, domaine…), puis sa couche.
  List<String> _openDesignDetailLabels() {
    final detail = _designDetail;
    if (detail == null || detail.workspace != widget.controller.store) {
      return const <String>[];
    }
    final domain = widget.controller.domainCatalog.domains
        .where((domain) => domain.id == detail.domainId)
        .firstOrNull;
    final name = switch (_activeDesignLinkId) {
      'domain_management' ||
      'systems_services' ||
      'value_objects' ||
      'openspec' ||
      'front_design_system' ||
      'front_presentation' ||
      'front_navigation' ||
      'bff_screens' => domain?.name,
      'inbound_entry_points' =>
        domain?.inboundEndpoints?.endpointById(detail.entryId)?.name,
      'outbound_mapping' =>
        domain?.outboundMappings?.callById(detail.entryId)?.name,
      _ => domain?.contracts?.entryById(detail.entryId)?.name,
    };
    return <String>[
      ?name,
      if (name != null &&
          _activeDesignLinkId == 'models_contracts' &&
          _modelsNavController.level >= 2)
        'Couche Domain',
    ];
  }

  /// Ticket ouvert depuis un backlog, ou sélection de prompts en cours.
  List<String> _openRequestOrPromptsLabels() => <String>[
    if (_activeLinkId case 'build_backlog' || 'run_requests'
        when _requestsNavController.level > 0)
      '${_requestsNavController.activeRequestCode ?? 'Ticket'} · '
          '${_requestsNavController.activeSubPageLabel ?? 'Three Amigos'}',
    if (_activeLinkId == 'agentic_prompts' && _buildNavController.level > 0)
      'Sélection des Prompts IA',
  ];

  List<SpecForgeCrumb> _buildLifecycleCrumbs(
    _LifecycleLocation location,
    SpecForgeProject? project, {
    bool withFeature = true,
  }) {
    final section = location.section;
    final page = location.page;
    final isProjectScope = section.scope == SpecForgeNavScope.project;
    final detail = switch (page?.area) {
      SpecForgeNavArea.design => _openDesignDetailLabels(),
      SpecForgeNavArea.build ||
      SpecForgeNavArea.run => _openRequestOrPromptsLabels(),
      _ => switch (page?.id) {
        'wizard' => <String>[?project?.currentStage.title],
        'ux_wizard' => <String>[?project?.uxSpec.currentStage.title],
        'qa_wizard' => <String>[?project?.qaSpec.currentStage.title],
        'cost_wizard' => <String>[?project?.costSpec.currentStage.title],
        _ => const <String>[],
      },
    };
    return <SpecForgeCrumb>[
      if (!isProjectScope)
        (label: section.scope.label, onTap: null, section: null)
      else
        (
          label: project?.name ?? section.scope.label,
          onTap: () => _openLifecycleSection(SpecForgeNavSection.home),
          section: null,
        ),
      // « Reste à faire » couvre tout le projet, pas la feature active.
      if (withFeature &&
          section == SpecForgeNavSection.specify &&
          page?.area != SpecForgeNavArea.remainingWork &&
          project != null)
        (label: project.activeFeature.displayLabel, onTap: null, section: null),
      (
        label: section.label,
        onTap: page == null && !_showLifecycleRoadmap
            ? null
            : () => _openLifecycleSection(section),
        section: section,
      ),
      if (_showLifecycleRoadmap && page == null)
        (label: 'Feuille de route', onTap: null, section: null),
      if (page != null) (label: page.label, onTap: null, section: null),
      for (final label in detail) (label: label, onTap: null, section: null),
    ];
  }
}
