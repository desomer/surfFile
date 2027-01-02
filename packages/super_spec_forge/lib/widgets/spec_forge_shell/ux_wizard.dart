part of '../spec_forge_shell.dart';

/// Atelier UX.
extension _ShellUxWizard on _SpecForgeShellState {
  Widget _buildUxWizard(SpecForgeProject project, ColorScheme colors) {
    final effectiveUxProject = widget.controller.effectiveUxProject ?? project;
    final ux = effectiveUxProject.uxSpec;
    final stage = project.uxSpec.currentStage;
    final focusItems = switch (stage) {
      UxForgeStage.userJourneys => {
        for (final item in ux.journeys) item.id: '${item.code} · ${item.name}',
      },
      UxForgeStage.iaNavigation => {
        for (final item in ux.navigation.routes)
          item.id: '${item.path} · ${item.title}',
      },
      UxForgeStage.appShell => {
        for (final item in ux.navigation.shells) item.id: item.name,
      },
      UxForgeStage.screenBlueprints => {
        for (final item in ux.screens) item.id: '${item.code} · ${item.name}',
      },
      UxForgeStage.documentBlueprints => {
        for (final item in ux.documents) item.id: '${item.code} · ${item.name}',
      },
      UxForgeStage.uxReviewExport => const <String, String>{},
    };
    return Column(
      key: const ValueKey('spec-forge-ux-wizard-view'),
      children: [
        UxWizardStepper(
          project: effectiveUxProject,
          rawProject: project,
          scopeMode: widget.controller.uxScopeMode,
          onScopeModeChanged: widget.controller.setUxScopeMode,
          onSwitchToSpecWizard: () =>
              _update(() => _activeSpecLinkId = 'wizard'),
          onSwitchToQaWizard: () =>
              _update(() => _activeSpecLinkId = 'qa_wizard'),
          disabled: widget.controller.isSending,
          onSelectStage: (stage) => widget.controller.goToUxStage(
            stage,
            validateCurrent: stage.index > project.uxSpec.currentStage.index,
          ),
        ),
        Expanded(
          child: LayoutBuilder(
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
                key: _uxSplitRowKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCollapsed)
                    Container(
                      key: const ValueKey('ux-chat-collapsed-bar'),
                      width: collapsedRailWidth,
                      color: SpecForgeGlass.fill(colors),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey('ux-chat-expand-btn'),
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Afficher le chat IA UX (50 %)',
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
                      key: const ValueKey('ux-chat-pane'),
                      width: chatWidth,
                      child: UxStageAiChatPane(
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
                    key: const ValueKey('ux-chat-split-handle'),
                    onDoubleTap: () => _update(() => _chatPaneFraction = 0.50),
                    onHorizontalDragDown: (details) {
                      final box =
                          _uxSplitRowKey.currentContext?.findRenderObject()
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
                          _uxSplitRowKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (box == null || availableWidth <= 0) return;
                      final localX = box
                          .globalToLocal(details.globalPosition)
                          .dx;
                      final nextWidth = localX - _chatDragOffset;
                      final minFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? (minChatWidth / availableWidth)
                          : 0.20;
                      final maxFrac =
                          availableWidth > minChatWidth + minWorkspaceWidth
                          ? ((availableWidth - minWorkspaceWidth) /
                                availableWidth)
                          : 0.72;
                      _update(() {
                        if (isCollapsed) {
                          if (nextWidth > 60) {
                            _chatPaneFraction = (nextWidth / availableWidth)
                                .clamp(minFrac, maxFrac);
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
                scopeId: (
                  project.id,
                  project.activeFeatureId,
                  widget.controller.uxScopeMode,
                  stage,
                ),
                items: items,
                child: buildSplit(workspace),
              );
              return stage == UxForgeStage.uxReviewExport
                  ? _buildWorkspaceForUxStage(
                      stage,
                      buildFocusedWorkspace: buildFocused,
                    )
                  : buildFocused(_buildWorkspaceForUxStage(stage), focusItems);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceForUxStage(
    UxForgeStage stage, {
    SpecChatFocusWorkspaceBuilder? buildFocusedWorkspace,
  }) {
    final activeFeatKey =
        '${widget.controller.project?.activeFeatureId ?? 'default'}:${widget.controller.uxScopeMode.name}';
    return switch (stage) {
      UxForgeStage.userJourneys => UxJourneysEditorView(
        key: ValueKey('ux-ws-journeys-$activeFeatKey'),
        controller: widget.controller,
      ),
      UxForgeStage.iaNavigation => UxNavigationEditorView(
        key: ValueKey('ux-ws-nav-$activeFeatKey'),
        controller: widget.controller,
      ),
      UxForgeStage.appShell => UxShellEditorView(
        key: ValueKey('ux-ws-shell-$activeFeatKey'),
        controller: widget.controller,
      ),
      UxForgeStage.screenBlueprints => UxScreensEditorView(
        key: ValueKey('ux-ws-screens-$activeFeatKey'),
        controller: widget.controller,
        onJumpToSpecStage: (targetStage, {objectId}) =>
            _jumpToSpecStageWithReturn(
              targetStage,
              objectId: objectId,
              returnTooltip: 'Retour à UX · Écrans, Zones & Interactions',
            ),
        onBeforeIntraUxNavigation: () => _pushCurrentSpecBackTarget(
          tooltip: 'Retour à UX · Écrans, Zones & Interactions',
        ),
      ),
      UxForgeStage.documentBlueprints => UxDocumentsEditorView(
        key: ValueKey('ux-ws-docs-$activeFeatKey'),
        controller: widget.controller,
        onJumpToSpecStage: (targetStage, {objectId}) =>
            _jumpToSpecStageWithReturn(
              targetStage,
              objectId: objectId,
              returnTooltip: 'Retour à UX · Documents & Éditions A4',
            ),
      ),
      UxForgeStage.uxReviewExport => UxReviewExportView(
        key: ValueKey('ux-ws-review-$activeFeatKey'),
        controller: widget.controller,
        buildFocusedWorkspace: buildFocusedWorkspace,
      ),
    };
  }
}
