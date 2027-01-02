part of '../spec_forge_shell.dart';

/// Atelier Spec.
extension _ShellSpecWizard on _SpecForgeShellState {
  Widget _buildSpecWizard(SpecForgeProject project, ColorScheme colors) {
    final stage = project.currentStage;
    final focusItems = switch (stage) {
      SpecForgeStage.vision => {
        for (final item in project.vision.personas) item.id: item.name,
      },
      SpecForgeStage.lexicon => {
        for (final item in project.lexicon.terms) item.id: item.term,
      },
      SpecForgeStage.specifications => {
        for (final item in project.cahierDesCharges.functionalRequirements)
          item.id: '${item.code} · ${item.title}',
        for (final item in project.cahierDesCharges.nonFunctionalRequirements)
          item.id: '${item.code} · ${item.title}',
        for (final item in project.cahierDesCharges.useCases)
          item.id: item.title,
      },
      SpecForgeStage.eventStorming => {
        for (final item in project.eventStorming.documents)
          item.id: item.meta.boundedContext,
      },
      SpecForgeStage.impactAnalysis => {
        for (final item in project.impactAnalysis.findings)
          item.id: '${item.code} · ${item.targetName}',
        for (final item in project.impactAnalysis.similarities)
          item.id: '${item.code} · ${item.title}',
      },
      SpecForgeStage.businessObjects => {
        for (final item in project.businessObjects) item.id: item.name,
      },
      SpecForgeStage.exampleMapping => {
        for (final item in project.exampleMappings)
          item.id: '${item.code} · ${item.title}',
      },
      SpecForgeStage.businessRules => {
        for (final item in project.businessRules)
          item.id: '${item.code} · ${item.title}',
      },
      _ => const <String, String>{},
    };
    final prism = _effectivePrismController.value;
    final showAiChat = _isSpecWizardNotionVisible(
      SpecWizardNotions.aiChatPane,
      prism,
    );
    final currentStageNotion = SpecWizardNotions.forStage(project.currentStage);
    final isCurrentStageHidden =
        currentStageNotion != null &&
        !_isSpecWizardNotionVisible(currentStageNotion, prism);
    final visibleStages = project.enabledSpecStages.where((stage) {
      final notionId = SpecWizardNotions.forStage(stage);
      return notionId == null || _isSpecWizardNotionVisible(notionId, prism);
    }).toList();

    return Column(
      children: [
        SpecWizardStepper(
          project: project,
          onSwitchToUxWizard: () =>
              _update(() => _activeSpecLinkId = 'ux_wizard'),
          onSwitchToQaWizard: () =>
              _update(() => _activeSpecLinkId = 'qa_wizard'),
          disabled: widget.controller.isSending,
          onSelectStage: (stage) => widget.controller.goToStage(
            stage,
            validateCurrent: stage.index > project.currentStage.index,
          ),
        ),
        if (isCurrentStageHidden)
          Container(
            key: const ValueKey('spec-wizard-hidden-stage-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: colors.secondaryContainer.withValues(alpha: 0.75),
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_off_outlined,
                  size: 16,
                  color: colors.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'L’étape « ${project.currentStage.title} » est masquée dans la configuration du profil ${SpecForgeProfileKey.fromPrism(prism).label}.',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
                if (visibleStages.isNotEmpty)
                  TextButton(
                    key: const ValueKey('spec-wizard-jump-visible-stage-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: widget.controller.isSending
                        ? null
                        : () => widget.controller.goToStage(
                            visibleStages.first,
                            validateCurrent: false,
                          ),
                    child: Text('Aller à ${visibleStages.first.shortLabel}'),
                  ),
              ],
            ),
          ),
        Expanded(
          child: !showAiChat
              ? _buildWorkspaceForStage(project.currentStage)
              : LayoutBuilder(
                  builder: (context, constraints) {
                    const dividerWidth = SpecSplitHandle.width;
                    const collapsedRailWidth = 38.0;
                    const minChatWidth = 240.0;
                    const minWorkspaceWidth = 360.0;
                    final totalWidth = constraints.maxWidth;
                    final availableWidth = (totalWidth - dividerWidth).clamp(
                      0.0,
                      double.infinity,
                    );
                    final isCollapsed = _chatPaneFraction <= 0.0;
                    final chatWidth = isCollapsed
                        ? 0.0
                        : (availableWidth <= minChatWidth + minWorkspaceWidth
                              ? availableWidth * _chatPaneFraction
                              : (availableWidth * _chatPaneFraction).clamp(
                                  minChatWidth,
                                  availableWidth - minWorkspaceWidth,
                                ));

                    Widget buildSplit(Widget workspace) => SpecChatSplitRow(
                      key: _splitRowKey,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isCollapsed)
                          Container(
                            key: const ValueKey('spec-chat-collapsed-bar'),
                            width: collapsedRailWidth,
                            color: SpecForgeGlass.fill(colors),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              children: [
                                IconButton(
                                  key: const ValueKey(
                                    'spec-chat-cycle-size-btn',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Afficher le chat IA (50 %)',
                                  onPressed: _cycleChatPaneSize,
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                                const SizedBox(height: 8),
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 16,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                          )
                        else
                          SizedBox(
                            key: const ValueKey('spec-chat-pane'),
                            width: chatWidth,
                            child: StageAiChatPane(
                              controller: widget.controller,
                              chatWidthFraction: _chatPaneFraction,
                              onCycleChatSize: _cycleChatPaneSize,
                              pickAttachments: widget.pickAttachments,
                              pasteAttachments: widget.pasteAttachments,
                              hasClipboardMedia: widget.hasClipboardMedia,
                              pasteClipboardMedia: widget.pasteClipboardMedia,
                            ),
                          ),
                        SpecSplitHandle(
                          key: const ValueKey('spec-chat-split-handle'),
                          onDoubleTap: () =>
                              _update(() => _chatPaneFraction = 0.50),
                          onHorizontalDragDown: (details) {
                            final box =
                                _splitRowKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (box != null && !isCollapsed) {
                              final localX = box
                                  .globalToLocal(details.globalPosition)
                                  .dx;
                              _chatDragOffset = (localX - chatWidth).clamp(
                                0.0,
                                SpecSplitHandle.width,
                              );
                            } else {
                              _chatDragOffset = SpecSplitHandle.width / 2;
                            }
                          },
                          onHorizontalDragUpdate: (details) {
                            final box =
                                _splitRowKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (box == null || availableWidth <= 0) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            final nextWidth = localX - _chatDragOffset;
                            final minFrac =
                                availableWidth >
                                    minChatWidth + minWorkspaceWidth
                                ? (minChatWidth / availableWidth)
                                : 0.20;
                            final maxFrac =
                                availableWidth >
                                    minChatWidth + minWorkspaceWidth
                                ? ((availableWidth - minWorkspaceWidth) /
                                      availableWidth)
                                : 0.72;
                            _update(() {
                              if (isCollapsed) {
                                if (nextWidth > 60) {
                                  _chatPaneFraction =
                                      (nextWidth / availableWidth).clamp(
                                        minFrac,
                                        maxFrac,
                                      );
                                }
                                return;
                              }
                              if (nextWidth < 140) {
                                _chatPaneFraction = 0.0;
                              } else {
                                _chatPaneFraction = (nextWidth / availableWidth)
                                    .clamp(minFrac, maxFrac);
                              }
                            });
                          },
                        ),
                        Expanded(child: workspace),
                      ],
                    );
                    Widget buildFocused(
                      Widget workspace,
                      Map<String, String> items,
                    ) => SpecChatFocusScope(
                      scopeId: (project.id, project.activeFeatureId, stage),
                      items: items,
                      child: buildSplit(workspace),
                    );
                    return stage == SpecForgeStage.reviewExport
                        ? _buildWorkspaceForStage(
                            stage,
                            buildFocusedWorkspace: buildFocused,
                          )
                        : buildFocused(
                            _buildWorkspaceForStage(stage),
                            focusItems,
                          );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceForStage(
    SpecForgeStage stage, {
    SpecChatFocusWorkspaceBuilder? buildFocusedWorkspace,
  }) => switch (stage) {
    SpecForgeStage.lexicon => LexiconEditorView(
      controller: widget.controller,
      initialOnlyActiveFeature: true,
    ),
    SpecForgeStage.vision => VisionEditorView(controller: widget.controller),
    SpecForgeStage.specifications => SpecificationsEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.eventStorming => EventStormingEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.impactAnalysis => ImpactAnalysisEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.businessObjects => BusinessObjectsEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.exampleMapping => ExampleMappingEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.businessRules => BusinessRulesEditorView(
      controller: widget.controller,
    ),
    SpecForgeStage.reviewExport => ReviewExportView(
      controller: widget.controller,
      buildFocusedWorkspace: buildFocusedWorkspace,
    ),
  };

  void _handlePromotionCompleted(
    BuildContext context,
    PromotionExecutionResult result,
  ) {
    final details = <String>[
      if (result.createdCount > 0) '${result.createdCount} créé(s)',
      if (result.updatedCount > 0) '${result.updatedCount} mis à jour',
      if (result.skippedCount > 0) '${result.skippedCount} ignoré(s)',
    ];
    final summaryText = details.isEmpty
        ? 'Aucune modification appliquée.'
        : 'Promotion vers Design terminée (${details.join(', ')}).';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(summaryText),
          behavior: SnackBarBehavior.floating,
          showCloseIcon: true,
          action: result.firstPromotedDomainId != null
              ? SnackBarAction(
                  label: 'Ouvrir dans Design',
                  onPressed: () {
                    final domainId = result.firstPromotedDomainId!;
                    widget.controller.setActiveDesignDomainId(domainId);
                    _update(() {
                      _selectedRailIndex = _railDesign;
                      _activeDesignLinkId = 'models_contracts';
                      _initialModelsDomainId = domainId;
                      _designDetail = null;
                      _modelsNavController.reset();
                    });
                  },
                )
              : null,
        ),
      );
  }
}
