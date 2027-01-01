part of '../spec_forge_shell.dart';

/// Contenu de la rubrique Concevoir.
extension _ShellDesignContent on _SpecForgeShellState {
  Widget _buildDesignContent(BuildContext context) {
    if (_activeDesignLinkId == 'models_contracts') {
      return ModelsContractsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialEntryId: _initialModelsEntryId,
        initiallyShowUsages: _initialModelsShowUsages,
        onOpenValueObject: (domainId, valueObject) => _selectDesignPage(
          'value_objects',
          initialDomainId: domainId,
          initialValueObject: valueObject,
          pushCurrentToBackStack: true,
        ),
        onOpenUseCase: (domainId, useCaseId) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            domainId,
            UseCaseOrchestrationTab.useCases,
          );
          widget.controller.triggerFocusHighlight('usecase:$useCaseId');
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: domainId,
            pushCurrentToBackStack: true,
            returnToEntryUsages: true,
          );
        },
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenValueObjectsCatalog: (domainId) => _selectDesignPage(
          'value_objects',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenEntryChanged: _selectDesignDetail,
        navigationController: _modelsNavController,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'value_objects') {
      return ValueObjectsCatalogView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialScope: _initialValueObject?.scope,
        initialValueObjectId: _initialValueObject?.spec.id,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'usecase_orchestration') {
      return UseCaseOrchestrationView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenInboundEndpoint: (domainId, endpointId) =>
            _openDesignEntryFromOrchestration(
              'inbound_entry_points',
              domainId,
              endpointId,
            ),
        onOpenOutboundCall: (domainId, callId) =>
            _openDesignEntryFromOrchestration(
              'outbound_mapping',
              domainId,
              callId,
            ),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'inbound_entry_points') {
      return InboundEntryPointsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialEndpointId: _initialModelsEntryId,
        initialSearchQuery: _initialDesignSearchQuery,
        initialProtocolFilter: _initialDesignProtocolFilter,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenEndpointChanged: _selectDesignDetail,
        onJumpToBusinessRule: (target) =>
            unawaited(_jumpToCapabilityBusinessRule(target)),
        onJumpToUseCase: (target) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            target.domainId,
            UseCaseOrchestrationTab.useCases,
          );
          widget.controller.triggerFocusHighlight(
            'usecase:${target.useCaseId}',
          );
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: target.domainId,
            pushCurrentToBackStack: true,
          );
        },
        onJumpToSaga: _jumpToSaga,
        navigationController: _inboundNavController,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'outbound_mapping') {
      return OutboundMappingView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialCallId: _initialModelsEntryId,
        initialSearchQuery: _initialDesignSearchQuery,
        initialProtocolFilter: _initialDesignProtocolFilter,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenCallChanged: _selectDesignDetail,
        onJumpToBusinessRule: (target) =>
            unawaited(_jumpToCapabilityBusinessRule(target)),
        onJumpToUseCase: (target) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            target.domainId,
            UseCaseOrchestrationTab.useCases,
          );
          widget.controller.triggerFocusHighlight(
            'usecase:${target.useCaseId}',
          );
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: target.domainId,
            pushCurrentToBackStack: true,
          );
        },
        onJumpToSaga: _jumpToSaga,
        navigationController: _outboundNavController,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'openspec') {
      return OpenSpecSddView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickDirectory: widget.pickDirectory,
      );
    }
    if (_activeDesignLinkId == 'systems_services') {
      return SystemsServicesView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialServiceId: _initialServiceId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        onOpenEventStorming:
            (widget.controller.project == null ||
                !widget.controller.project!.isStageEnabled(
                  SpecForgeStage.eventStorming,
                ))
            ? null
            : () {
                _update(() {
                  _selectedRailIndex = 0;
                  _activeSpecLinkId = 'wizard';
                  _activeDesignLinkId = null;
                  _designDetail = null;
                  _designBackStack.clear();
                  _initialContextMapStage = null;
                });
                widget.controller.goToStage(SpecForgeStage.eventStorming);
              },
        onOpenAdr: (domainId, adrId) => _selectDesignPage(
          'architecture_decisions',
          initialDomainId: adrId != null ? null : domainId,
          initialAdrId: adrId,
          pushCurrentToBackStack: true,
        ),
        onJumpToBusinessRule: (target) =>
            unawaited(_jumpToCapabilityBusinessRule(target)),
        onJumpToUseCase: (target) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            target.domainId,
            UseCaseOrchestrationTab.useCases,
          );
          widget.controller.triggerFocusHighlight(
            'usecase:${target.useCaseId}',
          );
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: target.domainId,
            pushCurrentToBackStack: true,
          );
        },
        navigationController: _systemsServicesNavController,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'architecture_decisions') {
      return AdrManagementView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialSelectedAdrId: _initialAdrId,
        onBack: _popDesignBackTarget,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'context_map') {
      return ArchitectureContextMapView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialStage: _initialContextMapStage,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onOpenSystemsServices: (domainId) => _selectDesignPage(
          'systems_services',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenServiceCapabilities: (domainId, serviceId) => _selectDesignPage(
          'systems_services',
          initialDomainId: domainId,
          initialServiceId: serviceId,
          pushCurrentToBackStack: true,
        ),
        onOpenInboundEntryPoints:
            (domainId, serviceId, {searchQuery, protocolFilter}) {
              widget.controller.setActiveDesignDomainId(domainId);
              widget.controller.setActiveDesignBackendServiceId(
                domainId,
                serviceId,
              );
              _selectDesignPage(
                'inbound_entry_points',
                initialDomainId: domainId,
                initialServiceId: serviceId,
                initialSearchQuery: searchQuery,
                initialProtocolFilter: protocolFilter,
                pushCurrentToBackStack: true,
              );
            },
        onOpenOutboundMapping:
            (domainId, serviceId, {searchQuery, protocolFilter}) {
              widget.controller.setActiveDesignDomainId(domainId);
              widget.controller.setActiveDesignBackendServiceId(
                domainId,
                serviceId,
              );
              _selectDesignPage(
                'outbound_mapping',
                initialDomainId: domainId,
                initialServiceId: serviceId,
                initialSearchQuery: searchQuery,
                initialProtocolFilter: protocolFilter,
                pushCurrentToBackStack: true,
              );
            },
        onOpenAdr: (adrId) => _selectDesignPage(
          'architecture_decisions',
          initialAdrId: adrId,
          pushCurrentToBackStack: true,
        ),
        onOpenInPlan: ({domainId, boundedContextId, searchQuery}) =>
            _selectDesignPage(
              'architecture_plan',
              initialDomainId: domainId,
              initialBoundedContextId: boundedContextId,
              initialSearchQuery: searchQuery,
              pushCurrentToBackStack: true,
            ),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'architecture_plan') {
      return ArchitecturePlanView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialBoundedContextId: _initialPlanBoundedContextId,
        initialSearchQuery: _initialDesignSearchQuery,
        onBack: _popDesignBackTarget,
        historyController: _planHistoryController,
        onOpenDesignTarget: (target, domainId) {
          final pageId = switch (target) {
            PlanDesignTarget.domainManagement => 'domain_management',
            PlanDesignTarget.contextMap => 'context_map',
            PlanDesignTarget.systemsServices => 'systems_services',
            PlanDesignTarget.modelsContracts => 'models_contracts',
            PlanDesignTarget.valueObjects => 'value_objects',
            PlanDesignTarget.useCaseOrchestration => 'usecase_orchestration',
            PlanDesignTarget.inboundEntryPoints => 'inbound_entry_points',
            PlanDesignTarget.outboundMapping => 'outbound_mapping',
            PlanDesignTarget.frontDesignSystem => 'front_design_system',
          };
          _selectDesignPage(
            pageId,
            initialDomainId: domainId,
            pushCurrentToBackStack: true,
          );
        },
      );
    }
    if (_activeDesignLinkId == 'front_design_system') {
      return DesignSystemComponentsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'bff_screens') {
      void openWorkshop(
        String pageId,
        String domainId, {
        String? serviceId,
        String? searchQuery,
      }) {
        widget.controller.setActiveDesignDomainId(domainId);
        widget.controller.setActiveDesignBackendServiceId(domainId, serviceId);
        _selectDesignPage(
          pageId,
          initialDomainId: domainId,
          initialSearchQuery: searchQuery,
          pushCurrentToBackStack: true,
        );
      }

      return BffAggregationView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        navigationController: _bffNavController,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        onOpenScreen: (domainId, screenId) => _selectDesignPage(
          'front_presentation',
          initialDomainId: domainId,
          initialFrontScreenId: screenId,
          pushCurrentToBackStack: true,
        ),
        onOpenInbound: (domainId, {serviceId, searchQuery}) => openWorkshop(
          'inbound_entry_points',
          domainId,
          serviceId: serviceId,
          searchQuery: searchQuery,
        ),
        onOpenOutbound: (domainId, {serviceId, searchQuery}) => openWorkshop(
          'outbound_mapping',
          domainId,
          serviceId: serviceId,
          searchQuery: searchQuery,
        ),
        onOpenUseCase: (domainId, useCaseId) {
          widget.controller.setUseCaseOrchestrationActiveTab(
            domainId,
            UseCaseOrchestrationTab.useCases,
          );
          if (useCaseId != null) {
            widget.controller.triggerFocusHighlight('usecase:$useCaseId');
          }
          _selectDesignPage(
            'usecase_orchestration',
            initialDomainId: domainId,
            pushCurrentToBackStack: true,
          );
        },
        onOpenContracts: (domainId) => _selectDesignPage(
          'models_contracts',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenReverseFront: () => _selectDesignPage(
          'reverse_design_front',
          pushCurrentToBackStack: true,
        ),
      );
    }
    if (_activeDesignLinkId == 'front_presentation') {
      return FrontendScreensViewsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        initialScreenId: _initialFrontScreenId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'front_navigation') {
      return FrontendNavigationGuardsView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onBack: _popDesignBackTarget,
        onManageDomains: () => _selectDesignPage(
          'domain_management',
          pushCurrentToBackStack: true,
        ),
        onDomainChanged: (id) => _selectDesignDetail(id, null),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'domain_management') {
      return DomainManagementView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        initialDomainId: _initialModelsDomainId,
        onDomainSelected: (id) => _selectDesignDetail(id, null),
        onOpenAdrWorkspace: (domainId) => _selectDesignPage(
          'architecture_decisions',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenSystemsServices: (domainId) => _selectDesignPage(
          'systems_services',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onOpenServiceCapabilities: (domainId, serviceId) => _selectDesignPage(
          'systems_services',
          initialDomainId: domainId,
          initialServiceId: serviceId,
          pushCurrentToBackStack: true,
        ),
        onOpenContextMap: (domainId) => _selectDesignPage(
          'context_map',
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        showDeliveredFeatures: _showDeliveredFeatures,
        onOpenDeliveredFeature: (domainId, origin, pageId) =>
            unawaited(_openDeliveredFeature(domainId, origin, pageId)),
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'modeling_dictionary') {
      return ModelDictionaryView(
        controller: widget.controller,
        pickAttachments: widget.pickAttachments,
      );
    }
    if (_activeDesignLinkId == 'glossary_governance') {
      return GlossaryGovernanceView(
        key: ObjectKey(widget.controller.store),
        controller: widget.controller,
        onBack: _popDesignBackTarget,
        pickAttachments: widget.pickAttachments,
        pasteAttachments: widget.pasteAttachments,
        hasClipboardMedia: widget.hasClipboardMedia,
        pasteClipboardMedia: widget.pasteClipboardMedia,
      );
    }
    if (_activeDesignLinkId == 'reverse_design_backend_api') {
      return ReverseDesignBackendView(
        key: ValueKey(
          'design-reverse-backend-api-view-${_initialModelsDomainId ?? ''}-${_initialReverseDesignReverseSpecDir ?? ''}',
        ),
        controller: widget.controller,
        mcpController: _effectiveMcpServerController,
        onOpenMcpSettings: _openMcpSettings,
        pickDirectory: widget.pickDirectory,
        pickAttachments: widget.pickAttachments,
        initialDomainId: _initialModelsDomainId,
        initialServiceId: _initialServiceId,
        initialIncludedPaths: _initialReverseDesignIncludedPaths,
        initialReverseSpecDirectory: _initialReverseDesignReverseSpecDir,
        onOpenWizard: (wizardId, domainId) => _selectDesignPage(
          wizardId,
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
        onImported: (result, {required openWizardId}) {
          if (!mounted) return;
          if (openWizardId != null) {
            _selectDesignPage(
              openWizardId,
              initialDomainId: result.domainId,
              pushCurrentToBackStack: true,
            );
          }
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  'Domaine « ${result.domainName} » pré-rempli : '
                  '${result.stats.formatCompactSummary()}.',
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
        },
      );
    }
    if (_activeDesignLinkId == 'reverse_design_front') {
      return ReverseDesignFrontView(
        key: ValueKey(
          'design-reverse-front-view-${_initialModelsDomainId ?? ''}',
        ),
        controller: widget.controller,
        mcpController: _effectiveMcpServerController,
        onOpenMcpSettings: _openMcpSettings,
        pickDirectory: widget.pickDirectory,
        pickAttachments: widget.pickAttachments,
        initialDomainId: _initialModelsDomainId,
        onOpenWizard: (wizardId, domainId) => _selectDesignPage(
          wizardId,
          initialDomainId: domainId,
          pushCurrentToBackStack: true,
        ),
      );
    }
    // Sans page ouverte, la rubrique du menu est affichée à la place.
    return const SizedBox.shrink();
  }

  DesignLinksView _buildDesignLinksView(BuildContext context) {
    final activeProject = widget.controller.project;
    return DesignLinksView(
      key: const ValueKey('spec-forge-design-view'),
      sections: _resolveDesignLinkSections(activeProject),
      onLinkTap: (item) {
        if (item.id == 'domain_management' ||
            item.id == 'systems_services' ||
            item.id == 'architecture_decisions' ||
            item.id == 'context_map' ||
            item.id == 'architecture_plan' ||
            item.id == 'modeling_dictionary' ||
            item.id == 'glossary_governance' ||
            item.id == 'models_contracts' ||
            item.id == 'value_objects' ||
            item.id == 'outbound_mapping' ||
            item.id == 'usecase_orchestration' ||
            item.id == 'inbound_entry_points' ||
            item.id == 'openspec' ||
            item.id == 'front_design_system' ||
            item.id == 'front_presentation' ||
            item.id == 'front_navigation' ||
            item.id == 'bff_screens' ||
            item.id == 'reverse_design_backend_api' ||
            item.id == 'reverse_design_front') {
          _selectDesignPage(item.id);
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
