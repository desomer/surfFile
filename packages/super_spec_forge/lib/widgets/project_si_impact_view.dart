/// Vue transversale **Impact sur le SI** ([ProjectSiImpactView]) consolidant
/// l'ensemble des impacts SI, actifs impactés, similitudes d'architecture et
/// risques identifiés dans les Features (`FEAT`) du projet actif.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/impact_analysis_spec.dart';
import '../models/spec_forge_prism.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../services/project_si_impact_aggregator.dart';
import '../services/spec_forge_controller.dart';
import 'spec_forge_prism_scope.dart';

/// Callback permettant d'ouvrir directement l'étape 5 (Recherche d'impact) d'une FEAT donnée.
typedef OpenFeatureImpactStageCallback = Future<void> Function(String featureId);

/// Vue consolidée « Impact sur le SI » affichant la liste de tous les impacts
/// identifiés dans les FEAT du projet actif, avec filtres, regroupement par
/// actif SI, arbitrage rapide (Valider / Écarter) et saut direct vers la FEAT.
class ProjectSiImpactView extends StatefulWidget {
  /// Crée la vue Impact sur le SI connectée au [controller].
  const ProjectSiImpactView({
    required this.controller,
    this.onOpenFeatureImpactStage,
    this.onContinueToCostWizard,
    super.key,
  });

  /// Contrôleur principal portant le projet actif.
  final SpecForgeController controller;

  /// Callback ouvrant l'étape 5 (`Recherche d'impact`) de la FEAT ciblée.
  final OpenFeatureImpactStageCallback? onOpenFeatureImpactStage;

  /// Callback optionnel d'enchaînement vers l'Estimation de coût IT.
  final VoidCallback? onContinueToCostWizard;

  @override
  State<ProjectSiImpactView> createState() => _ProjectSiImpactViewState();
}

class _ProjectSiImpactViewState extends State<ProjectSiImpactView> {
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  String? _selectedFeatureId;
  ImpactTargetKind? _selectedKind;
  ImpactLevel? _selectedLevel;
  ImpactDecisionStatus? _selectedStatus;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _setFindingStatus(
    SpecForgeProject project,
    FeatureImpactFindingEntry entry,
    ImpactDecisionStatus nextStatus,
  ) async {
    final feature = project.featureById(entry.feature.id);
    if (feature == null) return;
    final nextFindings = <ImpactFindingSpec>[
      for (final f in feature.impactAnalysis.findings)
        if (f.id == entry.finding.id) f.copyWith(status: nextStatus) else f,
    ];
    final updatedFeature = feature.copyWith(
      impactAnalysis: feature.impactAnalysis.copyWith(findings: nextFindings),
    );
    await widget.controller.updateProject(
      project.updateFeature(updatedFeature),
    );
  }

  Future<void> _setSimilarityStatus(
    SpecForgeProject project,
    FeatureSimilarityEntry entry,
    ImpactDecisionStatus nextStatus,
  ) async {
    final feature = project.featureById(entry.feature.id);
    if (feature == null) return;
    final nextSimilarities = <ArchitectureSimilaritySpec>[
      for (final s in feature.impactAnalysis.similarities)
        if (s.id == entry.similarity.id) s.copyWith(status: nextStatus) else s,
    ];
    final updatedFeature = feature.copyWith(
      impactAnalysis: feature.impactAnalysis.copyWith(
        similarities: nextSimilarities,
      ),
    );
    await widget.controller.updateProject(
      project.updateFeature(updatedFeature),
    );
  }

  Future<void> _copyMarkdown(
    BuildContext context,
    ProjectSiImpactReport report,
  ) async {
    final markdown = ProjectSiImpactAggregator.toMarkdown(report);
    await Clipboard.setData(ClipboardData(text: markdown));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Synthèse Markdown des impacts SI copiée.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
  }

  bool _matchesFinding(FeatureImpactFindingEntry entry) {
    if (_selectedFeatureId != null && entry.feature.id != _selectedFeatureId) {
      return false;
    }
    if (_selectedKind != null && entry.finding.targetKind != _selectedKind) {
      return false;
    }
    if (_selectedLevel != null && entry.finding.impactLevel != _selectedLevel) {
      return false;
    }
    if (_selectedStatus != null && entry.finding.status != _selectedStatus) {
      return false;
    }
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    final f = entry.finding;
    return f.targetName.toLowerCase().contains(q) ||
        f.targetCode.toLowerCase().contains(q) ||
        f.targetDomainName.toLowerCase().contains(q) ||
        f.code.toLowerCase().contains(q) ||
        f.rationale.toLowerCase().contains(q) ||
        f.proposedChanges.toLowerCase().contains(q) ||
        f.matchedTerms.any((t) => t.toLowerCase().contains(q)) ||
        f.linkedRequirementIds.any((r) => r.toLowerCase().contains(q)) ||
        entry.feature.displayLabel.toLowerCase().contains(q) ||
        entry.initiative.displayLabel.toLowerCase().contains(q);
  }

  List<FeatureImpactFindingEntry> _filterFindings(
    ProjectSiImpactReport report,
  ) => <FeatureImpactFindingEntry>[
    for (final entry in report.findings)
      if (_matchesFinding(entry)) entry,
  ];

  List<SiImpactedAssetSummary> _filterAssets(ProjectSiImpactReport report) {
    final result = <SiImpactedAssetSummary>[];
    for (final asset in report.groupedAssets) {
      final matched = <FeatureImpactFindingEntry>[
        for (final entry in asset.entries)
          if (_matchesFinding(entry)) entry,
      ];
      if (matched.isNotEmpty) {
        result.add(
          SiImpactedAssetSummary(
            assetKey: asset.assetKey,
            targetKind: asset.targetKind,
            targetId: asset.targetId,
            targetCode: asset.targetCode,
            targetName: asset.targetName,
            targetDomainId: asset.targetDomainId,
            targetDomainName: asset.targetDomainName,
            sourceScope: asset.sourceScope,
            entries: matched,
          ),
        );
      }
    }
    return result;
  }

  List<FeatureSimilarityEntry> _filterSimilarities(
    ProjectSiImpactReport report,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    return <FeatureSimilarityEntry>[
      for (final entry in report.similarities)
        if ((_selectedFeatureId == null ||
                entry.feature.id == _selectedFeatureId) &&
            (_selectedStatus == null ||
                entry.similarity.status == _selectedStatus) &&
            (q.isEmpty ||
                entry.similarity.title.toLowerCase().contains(q) ||
                entry.similarity.sourceLabel.toLowerCase().contains(q) ||
                entry.similarity.similarityDescription
                    .toLowerCase()
                    .contains(q) ||
                entry.similarity.designRecommendation
                    .toLowerCase()
                    .contains(q) ||
                entry.feature.displayLabel.toLowerCase().contains(q)))
          entry,
    ];
  }

  List<FeatureImpactRiskEntry> _filterRisks(ProjectSiImpactReport report) {
    final q = _searchQuery.trim().toLowerCase();
    return <FeatureImpactRiskEntry>[
      for (final entry in report.risks)
        if ((_selectedFeatureId == null ||
                entry.feature.id == _selectedFeatureId) &&
            (q.isEmpty ||
                entry.risk.toLowerCase().contains(q) ||
                entry.feature.displayLabel.toLowerCase().contains(q)))
          entry,
    ];
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _selectedFeatureId != null ||
      _selectedKind != null ||
      _selectedLevel != null ||
      _selectedStatus != null;

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedFeatureId = null;
      _selectedKind = null;
      _selectedLevel = null;
      _selectedStatus = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) {
      return const Center(
        child: Text('Aucun projet / évolution actif.'),
      );
    }

    // Réinitialise le filtre FEAT si la FEAT n'existe plus dans le projet courant.
    if (_selectedFeatureId != null &&
        project.featureById(_selectedFeatureId!) == null) {
      _selectedFeatureId = null;
    }

    final report = ProjectSiImpactAggregator.build(project);
    final filteredFindings = _filterFindings(report);
    final filteredAssets = _filterAssets(report);
    final filteredSimilarities = _filterSimilarities(report);
    final filteredRisks = _filterRisks(report);
    final prism = SpecForgePrismScope.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final showCostHandoff =
        widget.onContinueToCostWizard != null &&
        !(prism.role == SpecForgeRole.product &&
            prism.roleLevel.isIntermediate);

    return DefaultTabController(
      length: 3,
      child: Column(
        key: const ValueKey('project-si-impact-view'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const ValueKey('si-impact-header-bar'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.radar_rounded, color: colors.primary, size: 22),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Impact sur le SI — ${project.name}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${report.activeFindingsCount} impact(s) actif(s) · '
                            '${report.activeImpactedAssetsCount} actif(s) SI · '
                            '${report.featuresWithFindingsCount}/${report.totalFeaturesCount} FEAT concernée(s)'
                            '${report.activeHighImpactCount > 0 ? ' · ${report.activeHighImpactCount} fort(s)' : ''}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('si-impact-copy-markdown-btn'),
                      onPressed: () => _copyMarkdown(context, report),
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copier Markdown'),
                    ),
                    if (showCostHandoff)
                      FilledButton.icon(
                        key: const ValueKey('si-impact-continue-to-cost-btn'),
                        onPressed: widget.controller.isSending
                            ? null
                            : widget.onContinueToCostWizard,
                        icon: const Icon(Icons.calculate_rounded, size: 16),
                        label: const Text('Estimation de coût IT'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          _buildKpiStrip(context, report),
          Material(
            color: colors.surface,
            child: TabBar(
              tabs: [
                Tab(
                  key: const ValueKey('si-impact-tab-findings'),
                  text: 'Impacts des FEAT (${filteredFindings.length})',
                ),
                Tab(
                  key: const ValueKey('si-impact-tab-assets'),
                  text: 'Par actif SI (${filteredAssets.length})',
                ),
                Tab(
                  key: const ValueKey('si-impact-tab-similarities-risks'),
                  text:
                      'Similitudes & Risques (${filteredSimilarities.length + filteredRisks.length})',
                ),
              ],
            ),
          ),
          _buildFilterBar(context, project, report),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              children: [
                _buildFindingsListTab(
                  context,
                  project: project,
                  report: report,
                  filteredFindings: filteredFindings,
                  canEdit: prism.canEdit,
                ),
                _buildGroupedAssetsTab(
                  context,
                  project: project,
                  report: report,
                  filteredAssets: filteredAssets,
                  canEdit: prism.canEdit,
                ),
                _buildSimilaritiesAndRisksTab(
                  context,
                  project: project,
                  report: report,
                  filteredSimilarities: filteredSimilarities,
                  filteredRisks: filteredRisks,
                  canEdit: prism.canEdit,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiStrip(BuildContext context, ProjectSiImpactReport report) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('si-impact-kpi-strip'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          _KpiBadge(
            icon: Icons.check_circle_outline_rounded,
            label: 'Validés',
            value: '${report.acceptedFindingsCount}',
            accentColor: Colors.green.shade700,
          ),
          _KpiBadge(
            icon: Icons.pending_outlined,
            label: 'Proposés',
            value: '${report.proposedFindingsCount}',
            accentColor: colors.primary,
          ),
          if (report.rejectedFindingsCount > 0)
            _KpiBadge(
              icon: Icons.cancel_outlined,
              label: 'Écartés',
              value: '${report.rejectedFindingsCount}',
              accentColor: colors.outline,
            ),
          _KpiBadge(
            icon: Icons.priority_high_rounded,
            label: 'Impacts forts',
            value: '${report.activeHighImpactCount}',
            accentColor: report.activeHighImpactCount > 0
                ? colors.error
                : colors.onSurfaceVariant,
          ),
          for (final kind in ImpactTargetKind.values)
            _KpiBadge(
              icon: _iconForKind(kind),
              label: kind.pluralLabel,
              value: '${report.countAssetsByKind(kind)}',
              accentColor: colors.secondary,
            ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(
    BuildContext context,
    SpecForgeProject project,
    ProjectSiImpactReport report,
  ) {
    final features = project.allFeatures;
    final countsByFeatureId = <String, int>{};
    for (final entry in report.findings) {
      countsByFeatureId.update(
        entry.feature.id,
        (c) => c + 1,
        ifAbsent: () => 1,
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 340,
                child: TextField(
                  key: const ValueKey('si-impact-search-field'),
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    hintText:
                        'Rechercher un actif SI, domaine, FEAT, mot-clé…',
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              DropdownButton<String?>(
                key: const ValueKey('si-impact-feature-filter'),
                value: _selectedFeatureId,
                underline: const SizedBox.shrink(),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Toutes les FEAT (${features.length})'),
                  ),
                  for (final feature in features)
                    DropdownMenuItem<String?>(
                      value: feature.id,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: Text(
                          '${feature.displayLabel} (${countsByFeatureId[feature.id] ?? 0})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
                onChanged: (val) => setState(() => _selectedFeatureId = val),
              ),
              DropdownButton<ImpactLevel?>(
                key: const ValueKey('si-impact-level-filter'),
                value: _selectedLevel,
                underline: const SizedBox.shrink(),
                items: [
                  const DropdownMenuItem<ImpactLevel?>(
                    value: null,
                    child: Text('Tous niveaux'),
                  ),
                  for (final level in ImpactLevel.values)
                    DropdownMenuItem<ImpactLevel?>(
                      value: level,
                      child: Text('Impact ${level.label}'),
                    ),
                ],
                onChanged: (val) => setState(() => _selectedLevel = val),
              ),
              DropdownButton<ImpactDecisionStatus?>(
                key: const ValueKey('si-impact-status-filter'),
                value: _selectedStatus,
                underline: const SizedBox.shrink(),
                items: [
                  const DropdownMenuItem<ImpactDecisionStatus?>(
                    value: null,
                    child: Text('Tous statuts'),
                  ),
                  for (final st in ImpactDecisionStatus.values)
                    DropdownMenuItem<ImpactDecisionStatus?>(
                      value: st,
                      child: Text(st.label),
                    ),
                ],
                onChanged: (val) => setState(() => _selectedStatus = val),
              ),
              if (_hasActiveFilters)
                TextButton.icon(
                  key: const ValueKey('si-impact-reset-filters-btn'),
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                  label: const Text('Réinitialiser'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                key: const ValueKey('si-impact-kind-all'),
                selected: _selectedKind == null,
                label: Text('Tous (${report.totalFindingsCount})'),
                onSelected: (_) => setState(() => _selectedKind = null),
              ),
              for (final kind in ImpactTargetKind.values)
                FilterChip(
                  key: ValueKey('si-impact-kind-${kind.name}'),
                  selected: _selectedKind == kind,
                  avatar: Icon(_iconForKind(kind), size: 16),
                  label: Text(
                    '${kind.pluralLabel} (${report.countFindingsByKind(kind)})',
                  ),
                  onSelected: (selected) => setState(
                    () => _selectedKind = selected ? kind : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFindingsListTab(
    BuildContext context, {
    required SpecForgeProject project,
    required ProjectSiImpactReport report,
    required List<FeatureImpactFindingEntry> filteredFindings,
    required bool canEdit,
  }) {
    if (report.findings.isEmpty) {
      return _buildEmptyState(
        context,
        project: project,
        icon: Icons.radar_rounded,
        title: 'Aucun impact sur le SI identifié dans les FEAT',
        subtitle:
            'Lancez l’étape 5 (Recherche d’impact) dans le Wizard de spécification de vos FEAT pour recenser les domaines applicatifs, applicatifs, capacités et objets métiers impactés.',
      );
    }
    if (filteredFindings.isEmpty) {
      return _buildFilteredEmptyState(context);
    }

    return ListView.separated(
      key: const ValueKey('si-impact-findings-list'),
      padding: const EdgeInsets.all(16),
      itemCount: filteredFindings.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final entry = filteredFindings[index];
        return _ProjectImpactFindingCard(
          entry: entry,
          canEdit: canEdit,
          onOpenFeature: widget.onOpenFeatureImpactStage == null
              ? null
              : () => widget.onOpenFeatureImpactStage!(entry.feature.id),
          onAccept: () => _setFindingStatus(
            project,
            entry,
            ImpactDecisionStatus.accepted,
          ),
          onReject: () => _setFindingStatus(
            project,
            entry,
            ImpactDecisionStatus.rejected,
          ),
          onReset: () => _setFindingStatus(
            project,
            entry,
            ImpactDecisionStatus.proposed,
          ),
        );
      },
    );
  }

  Widget _buildGroupedAssetsTab(
    BuildContext context, {
    required SpecForgeProject project,
    required ProjectSiImpactReport report,
    required List<SiImpactedAssetSummary> filteredAssets,
    required bool canEdit,
  }) {
    if (report.groupedAssets.isEmpty) {
      return _buildEmptyState(
        context,
        project: project,
        icon: Icons.hub_outlined,
        title: 'Aucun actif SI impacté recensé',
        subtitle:
            'Les actifs SI (domaines applicatifs, applicatifs, capacités et objets métiers) identifiés dans les FEAT seront automatiquement consolidés ici.',
      );
    }
    if (filteredAssets.isEmpty) {
      return _buildFilteredEmptyState(context);
    }

    return ListView.separated(
      key: const ValueKey('si-impact-assets-list'),
      padding: const EdgeInsets.all(16),
      itemCount: filteredAssets.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final asset = filteredAssets[index];
        return _GroupedSiAssetCard(
          asset: asset,
          canEdit: canEdit,
          onOpenFeature: widget.onOpenFeatureImpactStage,
          onSetStatus: (entry, status) =>
              _setFindingStatus(project, entry, status),
        );
      },
    );
  }

  Widget _buildSimilaritiesAndRisksTab(
    BuildContext context, {
    required SpecForgeProject project,
    required ProjectSiImpactReport report,
    required List<FeatureSimilarityEntry> filteredSimilarities,
    required List<FeatureImpactRiskEntry> filteredRisks,
    required bool canEdit,
  }) {
    final summaries = <({SpecFeatureSpec feature, String summary})>[
      for (final feature in project.allFeatures)
        if ((_selectedFeatureId == null || feature.id == _selectedFeatureId) &&
            feature.impactAnalysis.summary.trim().isNotEmpty &&
            (_searchQuery.trim().isEmpty ||
                feature.impactAnalysis.summary
                    .toLowerCase()
                    .contains(_searchQuery.trim().toLowerCase()) ||
                feature.displayLabel
                    .toLowerCase()
                    .contains(_searchQuery.trim().toLowerCase())))
          (feature: feature, summary: feature.impactAnalysis.summary.trim()),
    ];

    if (report.similarities.isEmpty &&
        report.risks.isEmpty &&
        summaries.isEmpty) {
      return _buildEmptyState(
        context,
        project: project,
        icon: Icons.architecture_rounded,
        title: 'Aucune similitude d’architecture ni risque recensé',
        subtitle:
            'Les similitudes d’architecture, risques transverses et synthèses renseignés dans l’étape 5 des FEAT apparaîtront ici.',
      );
    }

    if (filteredSimilarities.isEmpty &&
        filteredRisks.isEmpty &&
        summaries.isEmpty) {
      return _buildFilteredEmptyState(context);
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      key: const ValueKey('si-impact-similarities-risks-list'),
      padding: const EdgeInsets.all(16),
      children: [
        if (filteredRisks.isNotEmpty) ...[
          Text(
            'Risques & points de vigilance (${filteredRisks.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in filteredRisks)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: ListTile(
                dense: true,
                leading: Icon(
                  Icons.warning_amber_rounded,
                  color: colors.error,
                  size: 18,
                ),
                title: Text(item.risk),
                subtitle: Text(item.feature.displayLabel),
                trailing: widget.onOpenFeatureImpactStage == null
                    ? null
                    : IconButton(
                        tooltip: 'Ouvrir dans ${item.feature.displayLabel}',
                        icon: const Icon(Icons.open_in_new_rounded, size: 17),
                        onPressed: () =>
                            widget.onOpenFeatureImpactStage!(item.feature.id),
                      ),
              ),
            ),
          const SizedBox(height: 14),
        ],
        if (filteredSimilarities.isNotEmpty) ...[
          Text(
            'Similitudes d’architecture (${filteredSimilarities.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in filteredSimilarities)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ProjectSimilarityCard(
                entry: item,
                canEdit: canEdit,
                onOpenFeature: widget.onOpenFeatureImpactStage == null
                    ? null
                    : () => widget.onOpenFeatureImpactStage!(item.feature.id),
                onAccept: () => _setSimilarityStatus(
                  project,
                  item,
                  ImpactDecisionStatus.accepted,
                ),
                onReject: () => _setSimilarityStatus(
                  project,
                  item,
                  ImpactDecisionStatus.rejected,
                ),
                onReset: () => _setSimilarityStatus(
                  project,
                  item,
                  ImpactDecisionStatus.proposed,
                ),
              ),
            ),
        ],
        if (summaries.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Synthèses d’impact par FEAT (${summaries.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in summaries)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _FeatureOriginPill(feature: item.feature),
                        const Spacer(),
                        if (widget.onOpenFeatureImpactStage != null)
                          TextButton.icon(
                            onPressed: () => widget.onOpenFeatureImpactStage!(
                              item.feature.id,
                            ),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 15,
                            ),
                            label: const Text('Ouvrir FEAT'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(item.summary, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required SpecForgeProject project,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeFeature = project.activeFeature;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 44,
                color: colors.primary.withValues(alpha: 0.7),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (widget.onOpenFeatureImpactStage != null) ...[
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  key: const ValueKey('si-impact-empty-open-feature-btn'),
                  onPressed: () =>
                      widget.onOpenFeatureImpactStage!(activeFeature.id),
                  icon: const Icon(Icons.radar_rounded, size: 16),
                  label: Text(
                    'Ouvrir Recherche d’impact (${activeFeature.displayLabel})',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilteredEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Aucun élément ne correspond aux filtres actifs.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _clearFilters,
            icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
            label: const Text('Réinitialiser les filtres'),
          ),
        ],
      ),
    );
  }
}

IconData _iconForKind(ImpactTargetKind kind) => switch (kind) {
  ImpactTargetKind.domain => Icons.domain_rounded,
  ImpactTargetKind.service => Icons.dns_outlined,
  ImpactTargetKind.capability => Icons.extension_outlined,
  ImpactTargetKind.businessObject => Icons.hub_outlined,
};

Color _colorForLevel(ImpactLevel level, ColorScheme colors) => switch (level) {
  ImpactLevel.high => colors.error,
  ImpactLevel.medium => Colors.orange.shade700,
  ImpactLevel.low => colors.secondary,
};

Color _colorForDecision(ImpactDecisionStatus status, ColorScheme colors) =>
    switch (status) {
      ImpactDecisionStatus.accepted => Colors.green.shade700,
      ImpactDecisionStatus.rejected => colors.outline,
      ImpactDecisionStatus.proposed => colors.primary,
    };

class _KpiBadge extends StatelessWidget {
  const _KpiBadge({
    required this.icon,
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accentColor),
          const SizedBox(width: 6),
          Text(
            value,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: accentColor,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _FeatureOriginPill extends StatelessWidget {
  const _FeatureOriginPill({required this.feature});

  final SpecFeatureSpec feature;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome_rounded, size: 12, color: colors.primary),
          const SizedBox(width: 4),
          Text(
            feature.displayLabel,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectImpactFindingCard extends StatelessWidget {
  const _ProjectImpactFindingCard({
    required this.entry,
    required this.canEdit,
    required this.onAccept,
    required this.onReject,
    required this.onReset,
    this.onOpenFeature,
  });

  final FeatureImpactFindingEntry entry;
  final bool canEdit;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onReset;
  final VoidCallback? onOpenFeature;

  @override
  Widget build(BuildContext context) {
    final finding = entry.finding;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRejected = finding.status == ImpactDecisionStatus.rejected;
    final levelColor = _colorForLevel(finding.impactLevel, colors);
    final statusColor = _colorForDecision(finding.status, colors);

    return Opacity(
      opacity: isRejected ? 0.62 : 1.0,
      child: Card(
        key: ValueKey('si-impact-finding-${entry.feature.id}-${finding.id}'),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: finding.status == ImpactDecisionStatus.accepted
                ? Colors.green.shade600
                : colors.outlineVariant,
            width: finding.status == ImpactDecisionStatus.accepted ? 1.4 : 1.0,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: colors.primaryContainer,
                    child: Icon(
                      _iconForKind(finding.targetKind),
                      size: 16,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (finding.code.isNotEmpty)
                              Text(
                                finding.code,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.primary,
                                ),
                              ),
                            Text(
                              finding.targetName,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (finding.targetCode.isNotEmpty)
                              Text(
                                '(${finding.targetCode})',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            _FeatureOriginPill(feature: entry.feature),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _TagPill(
                              label: finding.targetKind.label,
                              color: colors.secondary,
                            ),
                            if (finding.targetDomainName.isNotEmpty)
                              _TagPill(
                                label: finding.targetDomainName,
                                color: colors.onSurfaceVariant,
                              ),
                            _TagPill(
                              label: 'Impact ${finding.impactLevel.label}',
                              color: levelColor,
                            ),
                            _TagPill(
                              label: finding.actionType.label,
                              color: colors.primary,
                            ),
                            _TagPill(
                              label: '${finding.similarityScore} %',
                              color: colors.tertiary,
                            ),
                            _TagPill(
                              label: finding.status.label,
                              color: statusColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (onOpenFeature != null)
                    Tooltip(
                      message:
                          'Ouvrir la Recherche d’impact de ${entry.feature.displayLabel}',
                      child: IconButton(
                        key: ValueKey(
                          'si-impact-open-feature-${entry.feature.id}-${finding.id}',
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        onPressed: onOpenFeature,
                      ),
                    ),
                ],
              ),
              if (finding.rationale.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(finding.rationale, style: theme.textTheme.bodyMedium),
              ],
              if (finding.proposedChanges.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Action recommandée : ${finding.proposedChanges}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              if (finding.matchedTerms.isNotEmpty ||
                  finding.linkedRequirementIds.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final term in finding.matchedTerms)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        label: Text(term, style: theme.textTheme.labelSmall),
                      ),
                    for (final ref in finding.linkedRequirementIds)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: colors.secondaryContainer,
                        label: Text(ref, style: theme.textTheme.labelSmall),
                      ),
                  ],
                ),
              ],
              if (canEdit) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (finding.status != ImpactDecisionStatus.accepted)
                      TextButton.icon(
                        key: ValueKey(
                          'si-impact-accept-${entry.feature.id}-${finding.id}',
                        ),
                        onPressed: onAccept,
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Valider'),
                      ),
                    if (finding.status != ImpactDecisionStatus.rejected)
                      TextButton.icon(
                        key: ValueKey(
                          'si-impact-reject-${entry.feature.id}-${finding.id}',
                        ),
                        onPressed: onReject,
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('Écarter'),
                      ),
                    if (finding.status != ImpactDecisionStatus.proposed)
                      TextButton(
                        onPressed: onReset,
                        child: const Text('Remettre proposé'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupedSiAssetCard extends StatelessWidget {
  const _GroupedSiAssetCard({
    required this.asset,
    required this.canEdit,
    required this.onSetStatus,
    this.onOpenFeature,
  });

  final SiImpactedAssetSummary asset;
  final bool canEdit;
  final Future<void> Function(
    FeatureImpactFindingEntry entry,
    ImpactDecisionStatus status,
  )
  onSetStatus;
  final OpenFeatureImpactStageCallback? onOpenFeature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final levelColor = _colorForLevel(asset.maxImpactLevel, colors);

    return Opacity(
      opacity: asset.hasActiveImpact ? 1.0 : 0.62,
      child: Card(
        key: ValueKey('si-impact-asset-${asset.assetKey}'),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: colors.primaryContainer,
                    child: Icon(
                      _iconForKind(asset.targetKind),
                      size: 17,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              asset.targetName,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (asset.targetCode.isNotEmpty)
                              Text(
                                '(${asset.targetCode})',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _TagPill(
                              label: asset.targetKind.label,
                              color: colors.secondary,
                            ),
                            if (asset.targetDomainName.isNotEmpty)
                              _TagPill(
                                label: asset.targetDomainName,
                                color: colors.onSurfaceVariant,
                              ),
                            _TagPill(
                              label: 'Impact max ${asset.maxImpactLevel.label}',
                              color: levelColor,
                            ),
                            _TagPill(
                              label: '${asset.distinctFeatureCount} FEAT',
                              color: colors.primary,
                            ),
                            for (final action in asset.actionTypes)
                              _TagPill(
                                label: action.label,
                                color: colors.tertiary,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              for (var i = 0; i < asset.entries.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _AssetFeatureContributionRow(
                  entry: asset.entries[i],
                  canEdit: canEdit,
                  onOpenFeature: onOpenFeature == null
                      ? null
                      : () => onOpenFeature!(asset.entries[i].feature.id),
                  onSetStatus: (status) =>
                      onSetStatus(asset.entries[i], status),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AssetFeatureContributionRow extends StatelessWidget {
  const _AssetFeatureContributionRow({
    required this.entry,
    required this.canEdit,
    required this.onSetStatus,
    this.onOpenFeature,
  });

  final FeatureImpactFindingEntry entry;
  final bool canEdit;
  final ValueChanged<ImpactDecisionStatus> onSetStatus;
  final VoidCallback? onOpenFeature;

  @override
  Widget build(BuildContext context) {
    final finding = entry.finding;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final levelColor = _colorForLevel(finding.impactLevel, colors);
    final statusColor = _colorForDecision(finding.status, colors);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _FeatureOriginPill(feature: entry.feature),
              _TagPill(
                label: 'Impact ${finding.impactLevel.label}',
                color: levelColor,
              ),
              _TagPill(
                label: finding.actionType.label,
                color: colors.primary,
              ),
              _TagPill(
                label: finding.status.label,
                color: statusColor,
              ),
              if (onOpenFeature != null)
                TextButton.icon(
                  onPressed: onOpenFeature,
                  icon: const Icon(Icons.open_in_new_rounded, size: 14),
                  label: const Text('Ouvrir FEAT'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              if (canEdit && finding.status != ImpactDecisionStatus.accepted)
                TextButton(
                  onPressed: () => onSetStatus(ImpactDecisionStatus.accepted),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Valider'),
                ),
              if (canEdit && finding.status != ImpactDecisionStatus.rejected)
                TextButton(
                  onPressed: () => onSetStatus(ImpactDecisionStatus.rejected),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Écarter'),
                ),
            ],
          ),
          if (finding.rationale.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(finding.rationale, style: theme.textTheme.bodySmall),
          ],
          if (finding.proposedChanges.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Action recommandée : ${finding.proposedChanges}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProjectSimilarityCard extends StatelessWidget {
  const _ProjectSimilarityCard({
    required this.entry,
    required this.canEdit,
    required this.onAccept,
    required this.onReject,
    required this.onReset,
    this.onOpenFeature,
  });

  final FeatureSimilarityEntry entry;
  final bool canEdit;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onReset;
  final VoidCallback? onOpenFeature;

  @override
  Widget build(BuildContext context) {
    final sim = entry.similarity;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRejected = sim.status == ImpactDecisionStatus.rejected;
    final statusColor = _colorForDecision(sim.status, colors);

    return Opacity(
      opacity: isRejected ? 0.62 : 1.0,
      child: Card(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (sim.code.isNotEmpty)
                              Text(
                                sim.code,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.primary,
                                ),
                              ),
                            Text(
                              sim.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            _FeatureOriginPill(feature: entry.feature),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _TagPill(
                              label: sim.category.label,
                              color: colors.secondary,
                            ),
                            if (sim.sourceLabel.isNotEmpty)
                              _TagPill(
                                label: sim.sourceLabel,
                                color: colors.onSurfaceVariant,
                              ),
                            _TagPill(
                              label: '${sim.similarityScore} %',
                              color: colors.tertiary,
                            ),
                            _TagPill(
                              label: sim.status.label,
                              color: statusColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (onOpenFeature != null)
                    IconButton(
                      tooltip: 'Ouvrir dans ${entry.feature.displayLabel}',
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      onPressed: onOpenFeature,
                    ),
                ],
              ),
              if (sim.similarityDescription.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  sim.similarityDescription,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              if (sim.designRecommendation.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Recommandation : ${sim.designRecommendation}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              if (canEdit) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (sim.status != ImpactDecisionStatus.accepted)
                      TextButton.icon(
                        onPressed: onAccept,
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Valider'),
                      ),
                    if (sim.status != ImpactDecisionStatus.rejected)
                      TextButton.icon(
                        onPressed: onReject,
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('Écarter'),
                      ),
                    if (sim.status != ImpactDecisionStatus.proposed)
                      TextButton(
                        onPressed: onReset,
                        child: const Text('Remettre proposé'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
