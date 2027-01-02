part of '../spec_forge_shell.dart';

/// Contenu de la rubrique Spécifier, hors ateliers.
extension _ShellSpecContent on _SpecForgeShellState {
  Widget _buildSpecContent(
    BuildContext context,
    SpecForgeProject? project,
    ColorScheme colors,
  ) {
    if (_activeSpecLinkId == 'remaining_work' && project != null) {
      return _buildRemainingWork(project);
    }
    if (_activeSpecLinkId == 'project_changes' && project != null) {
      return ProjectChangesView(
        key: ValueKey('project-changes-${project.id}'),
        project: project,
        onOpen: widget.controller.isSending ? null : _openProjectChange,
      );
    }
    if (_activeSpecLinkId == 'feature_closure' && project != null) {
      return FeatureClosureView(
        // La saisie est propre à une feature et survit dans `_closureDrafts`.
        key: ValueKey(
          'feature-closure-${project.id}-${project.activeFeatureId}',
        ),
        controller: widget.controller,
        draft: _closureDrafts.putIfAbsent((
          project.id,
          project.activeFeatureId,
        ), FeatureClosureDraft.new),
        canEdit: _effectivePrismController.value.canEdit,
        onFixAlert: _fixClosureAlert,
      );
    }
    if (_activeSpecLinkId == 'enterprise_rates') {
      return EnterpriseRateCardView(
        controller: widget.controller,
        pickAttachments: widget.pickAttachments,
      );
    }
    if (_activeSpecLinkId == 'company_glossary') {
      return CompanyGlossaryView(
        controller: widget.controller,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeSpecLinkId == 'projects') {
      return IdeaLauncherView(
        controller: widget.controller,
        onProjectActivated: () => _update(() {
          _activeSpecLinkId = 'wizard';
          _wizardOpenedFromInitiatives = false;
        }),
        onOpenInitiatives: () => _update(() {
          _activeSpecLinkId = 'initiatives';
          _wizardOpenedFromInitiatives = false;
        }),
        onSelectWorkspace: () => _openWorkspaceSelector(context),
      );
    }
    if (_activeSpecLinkId == 'project_search') {
      return ProjectSearchView(
        controller: widget.controller,
        onProjectSelected: () => _update(() {
          _activeSpecLinkId = null;
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        onOpenWizard: () => _update(() {
          _activeSpecLinkId = 'wizard';
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        onOpenInitiatives: () => _update(() {
          _activeSpecLinkId = 'initiatives';
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        onCreateNewProject: () => _update(() {
          _activeSpecLinkId = 'projects';
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeSpecLinkId == 'project_documentation' && project != null) {
      return ProjectDocumentationView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        onOpenProjects: () => _update(() {
          _activeSpecLinkId = 'projects';
          _wizardOpenedFromInitiatives = false;
          _lexiconReturnSpecLinkId = null;
        }),
        pickDirectory: widget.pickDirectory,
        markdownViewerSurfaceBuilder: widget.markdownViewerSurfaceBuilder,
        markdownBrowserLauncher: widget.markdownBrowserLauncher,
      );
    }
    if (_activeSpecLinkId == 'initiatives' && project != null) {
      return ProjectInitiativesView(
        controller: widget.controller,
        onOpenSharedLexicon: () =>
            _openProjectLexicon(returnToLinkId: 'initiatives'),
        onOpenProjectAudit: () => _update(() {
          _wizardOpenedFromInitiatives = true;
          _lexiconReturnSpecLinkId = null;
          _activeSpecLinkId = 'project_audit';
        }),
        onGenerateUserStories: (initiative, feature) {
          _requestsNavController.requestOpenUserStoryWizard(
            projectId: project.id,
            initiativeId: initiative.id,
            featureId: feature.id,
          );
          _openSolutionDestination(SpecForgeSolutionDestination.buildBacklog);
        },
        onOpenWizard: (target) {
          _update(() {
            _wizardOpenedFromInitiatives = true;
            _lexiconReturnSpecLinkId = null;
            _activeSpecLinkId = switch (target) {
              SpecPortfolioWizardTarget.spec => 'wizard',
              SpecPortfolioWizardTarget.ux => 'ux_wizard',
              SpecPortfolioWizardTarget.qa => 'qa_wizard',
              SpecPortfolioWizardTarget.cost => 'cost_wizard',
            };
          });
        },
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        pickDirectory: widget.pickDirectory,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
        markdownViewerSurfaceBuilder: widget.markdownViewerSurfaceBuilder,
        markdownBrowserLauncher: widget.markdownBrowserLauncher,
      );
    }
    if (_activeSpecLinkId == 'project_lexicon' && project != null) {
      return _buildProjectLexiconWorkspace(project, colors);
    }
    if (_activeSpecLinkId == 'wizard' && project != null) {
      return _buildSpecWizard(project, colors);
    }
    if (_activeSpecLinkId == 'ux_wizard' && project != null) {
      return _buildUxWizard(project, colors);
    }
    if (_activeSpecLinkId == 'qa_wizard' && project != null) {
      return _buildQaWizard(project, colors);
    }
    if (_activeSpecLinkId == 'project_audit' && project != null) {
      return ProjectAuditView(
        controller: widget.controller,
        onContinueToCostWizard: widget.controller.isSending
            ? null
            : () => _update(() {
                _wizardOpenedFromInitiatives = false;
                _lexiconReturnSpecLinkId = null;
                _activeSpecLinkId = 'cost_wizard';
              }),
        onJumpToTarget: _handleProjectAuditJump,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeSpecLinkId == 'si_impact' && project != null) {
      return ProjectSiImpactView(
        controller: widget.controller,
        onOpenFeatureImpactStage: (featureId) async {
          if (widget.controller.isSending) return;
          final current = widget.controller.project;
          if (current == null) return;
          _pushCurrentSpecBackTarget(
            tooltip: 'Retour à ${SpecLinksView.siImpactLabel}',
          );
          if (current.activeFeatureId != featureId &&
              current.featureById(featureId) != null) {
            await widget.controller.selectActiveFeature(featureId);
          }
          if (!mounted) return;
          final updated = widget.controller.project;
          if (updated != null &&
              !updated.isStageEnabled(SpecForgeStage.impactAnalysis)) {
            await widget.controller.setFeatureStageEnabled(
              featureId: updated.activeFeatureId,
              stage: SpecForgeStage.impactAnalysis,
              enabled: true,
            );
          }
          if (!mounted) return;
          await widget.controller.goToStage(SpecForgeStage.impactAnalysis);
          if (!mounted) return;
          _update(() => _activeSpecLinkId = 'wizard');
        },
        onContinueToCostWizard: widget.controller.isSending
            ? null
            : () => _update(() {
                _wizardOpenedFromInitiatives = false;
                _lexiconReturnSpecLinkId = null;
                _activeSpecLinkId = 'cost_wizard';
              }),
      );
    }
    if (_activeSpecLinkId == 'security_by_design' && project != null) {
      return SecurityByDesignView(
        controller: widget.controller,
        onOpenFeatureStage: (featureId, stage) async {
          if (widget.controller.isSending) return;
          _pushCurrentSpecBackTarget(
            tooltip: 'Retour à ${SpecLinksView.securityByDesignLabel}',
          );
          await _handleProjectAuditJump(
            featureId: featureId,
            targetWizard: 'spec',
            targetStageName: stage.name,
          );
        },
        onOpenEndpoints: (domainId) {
          widget.controller.setActiveDesignDomainId(domainId);
          _openSolutionDestination(
            SpecForgeSolutionDestination.designInboundEntryPoints,
          );
        },
        onOpenOutboundCalls: (domainId) {
          widget.controller.setActiveDesignDomainId(domainId);
          // Même espace et même remise à zéro que les points d'entrée.
          _openSolutionDestination(
            SpecForgeSolutionDestination.designInboundEntryPoints,
          );
          _update(() => _activeDesignLinkId = 'outbound_mapping');
        },
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeSpecLinkId == 'cost_wizard' && project != null) {
      return _buildCostWizard(project, colors);
    }
    if (_activeSpecLinkId == 'user_story_wizard') {
      return UserStoryWizardView(
        key: ValueKey(
          'spec-user-story-wizard-${project?.id ?? ''}-${project?.activeFeatureId ?? ''}',
        ),
        controller: widget.controller,
        backlogScope: RequestsBacklogScope.build,
        initialProjectId: project?.id,
        initialInitiativeId: project?.activeInitiative.id,
        initialFeatureId: project?.activeFeatureId,
        onOpenArtifact: _openArtifactNavigationTarget,
        pickDirectory: widget.pickDirectory,
        onCancel: () => _update(() => _activeSpecLinkId = null),
        onCreated: (created, {openEditorRequestId}) async {
          if (!mounted) return;
          _update(() => _activeSpecLinkId = null);
          if (created.isNotEmpty) {
            final currentUi = widget.controller.requestsUiStateFor(
              RequestsBacklogScope.build,
            );
            widget.controller.updateRunRequestsUiState(
              currentUi.copyWith(selectedRequestId: created.first.id),
              scope: RequestsBacklogScope.build,
            );
            _openSolutionDestination(SpecForgeSolutionDestination.buildBacklog);
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    '${created.length} User Story(ies) créée(s) dans le Backlog de build.',
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 3),
                ),
              );
          }
        },
      );
    }
    if (_activeSpecLinkId == 'promote_to_design' && project != null) {
      if (_unpromotedObjectsProjectId == project.id) {
        return UnpromotedBusinessObjectsView(
          project: project,
          catalog: widget.controller.domainCatalog,
          onOpenObject: widget.controller.isSending
              ? null
              : (featureId, objectId) {
                  _update(() {
                    _unpromotedObjectsProjectId = null;
                    _promotionObjectFocus = (
                      projectId: project.id,
                      featureId: featureId,
                      objectId: objectId,
                    );
                  });
                  unawaited(widget.controller.selectActiveFeature(featureId));
                },
        );
      }
      final focus = _promotionObjectFocus;
      return PromoteBusinessObjectsView(
        key: ValueKey(
          'spec-promote-business-objects-${project.id}-${project.activeFeatureId}',
        ),
        controller: widget.controller,
        initialFocusedObjectId:
            focus != null &&
                focus.projectId == project.id &&
                focus.featureId == project.activeFeatureId
            ? focus.objectId
            : null,
        onCancel: () => _update(() => _activeSpecLinkId = null),
        onSubmittingChanged: (isSubmitting) {
          if (!mounted) return;
          _update(() {
            _pendingBusinessObjectPromotions += isSubmitting ? 1 : -1;
          });
        },
        onPromoted: (result) {
          if (!mounted) return;
          _handlePromotionCompleted(context, result);
        },
      );
    }
    if (_activeSpecLinkId == 'reverse_spec') {
      return ReverseEngineeringView(
        key: const ValueKey('spec-reverse-spec-view'),
        controller: widget.controller,
        mcpController: _effectiveMcpServerController,
        onOpenMcpSettings: _openMcpSettings,
        pickDirectory: widget.pickDirectory,
        pickAttachments: widget.pickAttachments,
        onLaunchReverseDesignBackend:
            ({domainId, includedPaths, reverseSpecDirectory}) {
              if (!mounted) return;
              _update(() {
                _selectedRailIndex = _railDesign;
                _activeDesignLinkId = 'reverse_design_backend_api';
                _initialModelsDomainId = domainId;
                _initialServiceId = null;
                _initialReverseDesignIncludedPaths = includedPaths;
                _initialReverseDesignReverseSpecDir = reverseSpecDirectory;
              });
            },
        onProjectImported: (result, {required openInitiatives}) {
          if (!mounted) return;
          _update(() {
            _activeSpecLinkId = openInitiatives ? 'initiatives' : 'wizard';
            _wizardOpenedFromInitiatives = false;
          });
          final targetDomainId =
              widget.controller.activeDesignDomainId ??
              widget.controller.domainCatalog.domains.firstOrNull?.id;
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  'Projet « ${result.project.name} » initialisé : '
                  '${result.stats.initiativesCount} initiative(s), '
                  '${result.stats.featuresCount} feature(s), '
                  '${result.stats.businessObjectsCount} objet(s), '
                  '${result.stats.businessRulesCount} RG, '
                  '${result.stats.openQuestionsCount} question(s), '
                  '${result.stats.gherkinScenariosCount} scénario(s) BDD.',
                ),
                action: SnackBarAction(
                  label: 'Reverse Design →',
                  onPressed: () {
                    if (!mounted) return;
                    _update(() {
                      _selectedRailIndex = _railDesign;
                      _activeDesignLinkId = 'reverse_design_backend_api';
                      _initialModelsDomainId = targetDomainId;
                      _initialServiceId = null;
                      _initialReverseDesignIncludedPaths = null;
                      _initialReverseDesignReverseSpecDir = 'reverse-spec';
                    });
                  },
                ),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 7),
              ),
            );
        },
      );
    }
    // Sans page ouverte, la rubrique du menu est affichée à la place.
    return const SizedBox.shrink();
  }

  SpecLinksView _buildSpecLinksView(
    BuildContext context,
    SpecForgeProject? project,
  ) {
    return SpecLinksView(
      activeProject: project,
      companyGlossary: widget.controller.companyGlossary,
      modelPreferences: widget.controller.modelPreferences,
      domainCatalog: widget.controller.domainCatalog,
      recentProjectsCount: widget.controller.recentProjects.length,
      companyGlossaryTermsCount: widget.controller.companyGlossary.terms.length,
      enterpriseRateCardProfilesCount:
          widget.controller.enterpriseRateCard.profiles.length,
      webPreviewUri: _effectiveWebPreviewServer.previewUri,
      isWebPreviewLoading: _effectiveWebPreviewServer.isStarting,
      isWebPreviewLiveSyncEnabled: _effectiveWebPreviewServer.isLiveSyncEnabled,
      onToggleWebPreviewLiveSync: project == null
          ? null
          : () {
              unawaited(_effectiveWebPreviewServer.toggleLiveSync());
            },
      onFeatureSelected: widget.controller.isSending
          ? null
          : (feature) {
              unawaited(widget.controller.selectActiveFeature(feature.id));
            },
      onLinkTap: (item) {
        if (item.id == 'browser_preview') {
          if (project == null) return;
          unawaited(_openProjectInBrowser(project));
          return;
        }
        if (item.id == 'projects' ||
            item.id == 'project_search' ||
            item.id == 'company_glossary' ||
            item.id == 'enterprise_rates' ||
            item.id == 'reverse_spec') {
          _update(() {
            _activeSpecLinkId = item.id;
            _wizardOpenedFromInitiatives = false;
            _lexiconReturnSpecLinkId = null;
          });
          return;
        }
        if (item.id == 'project_documentation' ||
            item.id == 'feature_closure') {
          if (project == null) return;
          _update(() {
            _activeSpecLinkId = item.id;
            _wizardOpenedFromInitiatives = false;
            _lexiconReturnSpecLinkId = null;
          });
          return;
        }
        if (item.id == 'user_story_wizard') {
          if (project == null && widget.controller.recentProjects.isEmpty) {
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(
                    'Aucun projet / évolution actif — ouvrez ou créez un projet / évolution dans Accueil › Mes projets',
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 2),
                ),
              );
            return;
          }
          _update(() {
            _activeSpecLinkId = 'user_story_wizard';
            _wizardOpenedFromInitiatives = false;
            _lexiconReturnSpecLinkId = null;
          });
          return;
        }
        if (item.id == 'promote_to_design') {
          if (project == null) {
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(
                    'Aucun projet / évolution actif — ouvrez ou créez un projet / évolution dans Accueil › Mes projets',
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 2),
                ),
              );
            return;
          }
          if (!widget.controller.isSending) {
            _update(() {
              _activeSpecLinkId = 'promote_to_design';
              _wizardOpenedFromInitiatives = false;
              _lexiconReturnSpecLinkId = null;
            });
          }
          return;
        }
        if (item.id == 'initiatives' ||
            item.id == 'project_lexicon' ||
            item.id == 'wizard' ||
            item.id == 'ux_wizard' ||
            item.id == 'qa_wizard' ||
            item.id == 'project_audit' ||
            item.id == 'si_impact' ||
            item.id == 'project_changes' ||
            item.id == 'security_by_design' ||
            item.id == 'cost_wizard') {
          if (project != null) {
            _update(() {
              _wizardOpenedFromInitiatives = false;
              _lexiconReturnSpecLinkId = null;
              _specBackStack.clear();
              _activeSpecLinkId = item.id;
            });
            return;
          }
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  'Aucun projet / évolution actif — ouvrez ou créez un projet / évolution dans Accueil › Mes projets',
                ),
                behavior: SnackBarBehavior.floating,
                duration: Duration(seconds: 2),
              ),
            );
        }
      },
    );
  }

  /// Ouvre l'élément de [change] dans son atelier, avec retour à la page.
  Future<void> _openProjectChange(ProjectChange change) async {
    _pushCurrentSpecBackTarget(
      tooltip: 'Retour à « ${SpecLinksView.projectChangesLabel} »',
    );
    final isScreen = change.kind == ClosureArtifactKind.screen;
    await _handleProjectAuditJump(
      featureId: change.featureId,
      targetWizard: isScreen ? 'ux' : 'spec',
      targetStageName: switch (change.kind) {
        ClosureArtifactKind.screen => UxForgeStage.screenBlueprints.name,
        ClosureArtifactKind.businessObject =>
          SpecForgeStage.businessObjects.name,
        ClosureArtifactKind.businessRule => SpecForgeStage.businessRules.name,
        ClosureArtifactKind.requirement => SpecForgeStage.specifications.name,
      },
      focusObjectId: change.kind == ClosureArtifactKind.businessObject
          ? change.id
          : null,
    );
    if (!mounted) return;
    if (isScreen) widget.controller.focusUxItem(screenId: change.id);
    if (change.kind == ClosureArtifactKind.businessRule) {
      widget.controller.focusBusinessRule(change.id);
    }
  }

  Future<void> _handleProjectAuditJump({
    String? featureId,
    required String targetWizard,
    String? targetStageName,
    String? targetDomainId,
    String? focusObjectId,
  }) async {
    final project = widget.controller.project;
    if (project == null || widget.controller.isSending) return;

    if (targetWizard == 'design') {
      if (targetDomainId != null && targetDomainId.isNotEmpty) {
        widget.controller.setActiveDesignDomainId(targetDomainId);
      }
      _update(() {
        _selectedRailIndex = _railDesign;
        _activeDesignLinkId = 'models_contracts';
        _initialModelsDomainId = targetDomainId;
        _designDetail = null;
        _modelsNavController.reset();
      });
      return;
    }

    if (targetWizard == 'lexicon') {
      _openProjectLexicon(returnToLinkId: 'project_audit');
      return;
    }

    if (targetWizard == 'initiatives') {
      _update(() {
        _activeSpecLinkId = 'initiatives';
        _wizardOpenedFromInitiatives = false;
        _lexiconReturnSpecLinkId = null;
      });
      return;
    }

    if (featureId != null &&
        featureId.isNotEmpty &&
        project.activeFeatureId != featureId &&
        project.featureById(featureId) != null) {
      await widget.controller.selectActiveFeature(featureId);
    }
    if (!mounted) return;

    switch (targetWizard) {
      case 'spec':
        if (targetStageName != null && targetStageName.isNotEmpty) {
          final stage = SpecForgeStage.fromJson(targetStageName);
          if (widget.controller.project?.isStageEnabled(stage) ?? false) {
            await widget.controller.goToStage(stage);
          }
        }
        if (focusObjectId != null && focusObjectId.isNotEmpty) {
          widget.controller.focusBusinessObject(focusObjectId);
        }
        if (mounted) {
          _update(() => _activeSpecLinkId = 'wizard');
        }
      case 'ux':
        if (targetStageName != null && targetStageName.isNotEmpty) {
          final stage = UxForgeStage.fromJson(targetStageName);
          await widget.controller.goToUxStage(
            stage,
            navigationOnly: _isLifecyclePageReadOnlyForRole('ux_wizard'),
          );
        }
        if (mounted) {
          _update(() => _activeSpecLinkId = 'ux_wizard');
        }
      case 'qa':
        if (targetStageName != null && targetStageName.isNotEmpty) {
          final stage = QaForgeStage.fromJson(targetStageName);
          await widget.controller.goToQaStage(stage);
        }
        if (mounted) {
          _update(() => _activeSpecLinkId = 'qa_wizard');
        }
      case 'cost':
        _update(() => _activeSpecLinkId = 'cost_wizard');
    }
  }

  Widget _buildProjectLexiconWorkspace(
    SpecForgeProject project,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('spec-project-lexicon-view'),
      children: [
        Container(
          key: const ValueKey('spec-project-lexicon-banner'),
          decoration: BoxDecoration(
            color: SpecForgeGlass.fill(colors),
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  Icons.menu_book_rounded,
                  size: 18,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Référentiel transverse — Lexique du projet / évolution « ${project.name} »',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Partagé entre toutes les initiatives & features (synchronisé avec l’étape 2 du Wizard sans modifier l’étape active).',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Chip(
                avatar: const Icon(Icons.layers_outlined, size: 15),
                label: Text('${project.lexicon.terms.length} terme(s)'),
                visualDensity: VisualDensity.compact,
              ),
            ],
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

              final split = SpecChatSplitRow(
                key: _lexiconSplitRowKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCollapsed)
                    Container(
                      key: const ValueKey(
                        'spec-project-lexicon-chat-collapsed',
                      ),
                      width: collapsedRailWidth,
                      color: SpecForgeGlass.fill(colors),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          IconButton(
                            key: const ValueKey('spec-chat-cycle-size-btn'),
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
                      key: const ValueKey('spec-project-lexicon-chat-pane'),
                      width: chatWidth,
                      child: StageAiChatPane(
                        controller: widget.controller,
                        stageOverride: SpecForgeStage.lexicon,
                        isStandaloneProjectView: true,
                        chatWidthFraction: _chatPaneFraction,
                        onCycleChatSize: _cycleChatPaneSize,
                        pickAttachments: widget.pickAttachments,
                        pasteAttachments: widget.pasteAttachments,
                        hasClipboardMedia: widget.hasClipboardMedia,
                        pasteClipboardMedia: widget.pasteClipboardMedia,
                      ),
                    ),
                  SpecSplitHandle(
                    key: const ValueKey('spec-project-lexicon-split-handle'),
                    onDoubleTap: () => _update(() => _chatPaneFraction = 0.50),
                    onHorizontalDragDown: (details) {
                      final box =
                          _lexiconSplitRowKey.currentContext?.findRenderObject()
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
                          _lexiconSplitRowKey.currentContext?.findRenderObject()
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
                  Expanded(
                    child: LexiconEditorView(controller: widget.controller),
                  ),
                ],
              );
              return SpecChatFocusScope(
                scopeId: project.id,
                items: {
                  for (final term in project.lexicon.terms) term.id: term.term,
                },
                child: split,
              );
            },
          ),
        ),
      ],
    );
  }
}
