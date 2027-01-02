part of '../spec_forge_shell.dart';

/// Atelier QA.
extension _ShellQaWizard on _SpecForgeShellState {
  Widget _buildQaWizard(SpecForgeProject project, ColorScheme colors) {
    final qa = project.qaSpec;
    final stage = qa.currentStage;
    final focusItems = switch (stage) {
      QaForgeStage.testFixtures => {
        for (final item in qa.fixtures) item.id: '${item.code} · ${item.name}',
      },
      QaForgeStage.gherkinFeatures => {
        for (final item in qa.features) item.id: '${item.code} · ${item.title}',
        for (final feature in qa.features)
          for (final scenario in feature.scenarios)
            SpecChatFocus.nestedItemId(feature.id, scenario.id):
                '${scenario.code} · ${scenario.title} (${feature.code})',
      },
      QaForgeStage.tddSuites => {
        for (final item in qa.tddSuites) item.id: '${item.code} · ${item.name}',
        for (final suite in qa.tddSuites)
          for (final testCase in suite.cases)
            SpecChatFocus.nestedItemId(suite.id, testCase.id):
                '${testCase.code} · ${testCase.title} (${suite.code})',
      },
      QaForgeStage.qaReviewExport => const <String, String>{},
    };
    final prism = _effectivePrismController.value;
    final showAiChat = _isQaWizardNotionVisible(
      QaWizardNotions.aiChatPane,
      prism,
    );
    final currentStageNotion = QaWizardNotions.forStage(
      project.qaSpec.currentStage,
    );
    final isCurrentStageHidden = !_isQaWizardNotionVisible(
      currentStageNotion,
      prism,
    );
    final visibleStages = QaForgeStage.values
        .where(
          (stage) =>
              _isQaWizardNotionVisible(QaWizardNotions.forStage(stage), prism),
        )
        .toList();

    return Column(
      key: const ValueKey('spec-forge-qa-wizard-view'),
      children: [
        QaWizardStepper(
          project: project,
          onSwitchToSpecWizard: () =>
              _update(() => _activeSpecLinkId = 'wizard'),
          onSwitchToUxWizard: () =>
              _update(() => _activeSpecLinkId = 'ux_wizard'),
          disabled: widget.controller.isSending,
          onSelectStage: (stage) => widget.controller.goToQaStage(
            stage,
            validateCurrent: stage.index > project.qaSpec.currentStage.index,
          ),
        ),
        if (isCurrentStageHidden)
          Container(
            key: const ValueKey('qa-wizard-hidden-stage-banner'),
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
                    'L’étape « ${project.qaSpec.currentStage.title} » est masquée dans la configuration du profil ${SpecForgeProfileKey.fromPrism(prism).label}.',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
                if (visibleStages.isNotEmpty)
                  TextButton(
                    key: const ValueKey('qa-wizard-jump-visible-stage-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: widget.controller.isSending
                        ? null
                        : () => widget.controller.goToQaStage(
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
              ? _buildWorkspaceForQaStage(project.qaSpec.currentStage)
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
                      key: _qaSplitRowKey,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isCollapsed)
                          Container(
                            key: const ValueKey('qa-chat-collapsed-bar'),
                            width: collapsedRailWidth,
                            color: SpecForgeGlass.fill(colors),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              children: [
                                IconButton(
                                  key: const ValueKey('qa-chat-expand-btn'),
                                  visualDensity: VisualDensity.compact,
                                  tooltip:
                                      'Afficher le chat IA BDD / TDD (50 %)',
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
                            key: const ValueKey('qa-chat-pane'),
                            width: chatWidth,
                            child: QaStageAiChatPane(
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
                          key: const ValueKey('qa-chat-split-handle'),
                          onDoubleTap: () =>
                              _update(() => _chatPaneFraction = 0.50),
                          onHorizontalDragDown: (details) {
                            final box =
                                _qaSplitRowKey.currentContext
                                        ?.findRenderObject()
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
                                _qaSplitRowKey.currentContext
                                        ?.findRenderObject()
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
                    return stage == QaForgeStage.qaReviewExport
                        ? _buildWorkspaceForQaStage(
                            stage,
                            buildFocusedWorkspace: buildFocused,
                          )
                        : buildFocused(
                            _buildWorkspaceForQaStage(stage),
                            focusItems,
                          );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceForQaStage(
    QaForgeStage stage, {
    SpecChatFocusWorkspaceBuilder? buildFocusedWorkspace,
  }) => switch (stage) {
    QaForgeStage.testFixtures => QaFixturesEditorView(
      controller: widget.controller,
    ),
    QaForgeStage.gherkinFeatures => QaGherkinEditorView(
      controller: widget.controller,
    ),
    QaForgeStage.tddSuites => QaTddEditorView(
      controller: widget.controller,
      onJumpToSpecStage: (targetStage, {objectId}) =>
          _jumpToSpecStageWithReturn(
            targetStage,
            objectId: objectId,
            returnTooltip: 'Retour à QA · Suites TDD',
          ),
    ),
    QaForgeStage.qaReviewExport => QaReviewExportView(
      controller: widget.controller,
      buildFocusedWorkspace: buildFocusedWorkspace,
      onContinueToProjectAudit: widget.controller.isSending
          ? null
          : () {
              final current = widget.controller.project;
              if (current != null) {
                final state = current.qaSpec.stageStateFor(
                  QaForgeStage.qaReviewExport,
                );
                if (state.status != SpecStageStatus.validated) {
                  widget.controller.updateQaSpec(
                    current.qaSpec.withStageState(
                      state.copyWith(status: SpecStageStatus.validated),
                    ),
                    recordUndo: false,
                  );
                }
              }
              _update(() => _activeSpecLinkId = 'project_audit');
            },
    ),
  };
}
