part of '../spec_forge_shell.dart';

/// Rubriques Design : rapport de gouvernance et sections mises en cache.
extension _ShellDesignSections on _SpecForgeShellState {
  ({GlossaryGovernanceReport? report, bool isScanning})
  _resolveDesignGovernanceReport({
    required GlossaryGovernanceCatalog glossaryGovernance,
    required SpecForgeProject? activeProject,
    required DomainCatalog domainCatalog,
    required BusinessObjectModelPreferences modelPreferences,
  }) {
    final needsScan =
        glossaryGovernance.rules.isNotEmpty ||
        glossaryGovernance.policy.syncWithModelDictionary;
    if (!needsScan) {
      return (report: null, isScanning: false);
    }

    if (identical(_cachedDesignGovCatalog, glossaryGovernance) &&
        identical(_cachedDesignGovProject, activeProject) &&
        identical(_cachedDesignGovDomains, domainCatalog) &&
        identical(_cachedDesignGovPrefs, modelPreferences)) {
      return (report: _designGovReport, isScanning: _scanningDesignGov);
    }

    _cachedDesignGovCatalog = glossaryGovernance;
    _cachedDesignGovProject = activeProject;
    _cachedDesignGovDomains = domainCatalog;
    _cachedDesignGovPrefs = modelPreferences;

    final featureCount = activeProject?.totalFeatureCount ?? 0;
    final contractsCount = domainCatalog.domains.fold<int>(
      0,
      (sum, d) =>
          sum +
          (d.contracts?.groups.fold<int>(0, (s, g) => s + g.children.length) ??
              0),
    );
    final isLarge =
        featureCount >= GlossaryGovernanceAnalyzer.isolateFeatureThreshold ||
        contractsCount >= 30;

    if (!isLarge) {
      _designGovGeneration++;
      _scanningDesignGov = false;
      _designGovReport = GlossaryGovernanceAnalyzer.scanWorkspace(
        catalog: glossaryGovernance,
        projects: <SpecForgeProject>[?activeProject],
        domainCatalog: domainCatalog,
        modelPreferences: modelPreferences,
      );
      return (report: _designGovReport, isScanning: false);
    }

    final gen = ++_designGovGeneration;
    _designGovReport = null;
    _scanningDesignGov = true;
    unawaited(
      GlossaryGovernanceAnalyzer.scanWorkspaceAsync(
        catalog: glossaryGovernance,
        projects: <SpecForgeProject>[?activeProject],
        domainCatalog: domainCatalog,
        modelPreferences: modelPreferences,
      ).then((report) {
        if (!mounted || gen != _designGovGeneration) return;
        _update(() {
          _designGovReport = report;
          _scanningDesignGov = false;
        });
      }),
    );
    return (report: null, isScanning: true);
  }

  List<DesignLinkSection> _resolveDesignLinkSections(
    SpecForgeProject? activeProject,
  ) {
    final domainCatalog = widget.controller.domainCatalog;
    final adrCatalog = widget.controller.adrCatalog;
    final glossaryGovernance = widget.controller.glossaryGovernance;
    final modelPreferences = widget.controller.modelPreferences;
    final activeDesignDomainId = widget.controller.activeDesignDomainId;
    final uxSpec = activeProject?.uxSpec;

    final govState = _resolveDesignGovernanceReport(
      glossaryGovernance: glossaryGovernance,
      activeProject: activeProject,
      domainCatalog: domainCatalog,
      modelPreferences: modelPreferences,
    );

    if (_cachedDesignSections != null &&
        identical(_cachedDesignSecDomains, domainCatalog) &&
        identical(_cachedDesignSecAdrs, adrCatalog) &&
        identical(_cachedDesignSecGov, glossaryGovernance) &&
        identical(_cachedDesignSecPrefs, modelPreferences) &&
        identical(_cachedDesignSecGovReport, govState.report) &&
        _cachedDesignSecGovScanning == govState.isScanning &&
        identical(_cachedDesignSecProject, activeProject) &&
        _cachedDesignSecDomainId == activeDesignDomainId &&
        identical(_cachedDesignSecUx, uxSpec)) {
      return _cachedDesignSections!;
    }

    _cachedDesignSecDomains = domainCatalog;
    _cachedDesignSecAdrs = adrCatalog;
    _cachedDesignSecGov = glossaryGovernance;
    _cachedDesignSecPrefs = modelPreferences;
    _cachedDesignSecGovReport = govState.report;
    _cachedDesignSecGovScanning = govState.isScanning;
    _cachedDesignSecProject = activeProject;
    _cachedDesignSecDomainId = activeDesignDomainId;
    _cachedDesignSecUx = uxSpec;
    _cachedDesignSections = DesignLinksView.buildDefaultSections(
      domainCatalog: domainCatalog,
      adrCatalog: adrCatalog,
      glossaryGovernance: glossaryGovernance,
      modelPreferences: modelPreferences,
      glossaryGovernanceReport: govState.report,
      isGlossaryGovernanceScanning: govState.isScanning,
      activeProject: activeProject,
      activeDesignDomainId: activeDesignDomainId,
      uxSpec: uxSpec,
      onDomainSelected: (domain) =>
          widget.controller.setActiveDesignDomainId(domain.id),
    );
    return _cachedDesignSections!;
  }
}
