/// Atelier structuré de l'étape 5 : **Recherche d'impact & Similitudes d'architecture**
/// ([ImpactAnalysisEditorView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/impact_analysis_spec.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../services/impact_analysis_engine.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_chat_focus.dart';
import '../implementation_state_widgets.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_forge_prism_scope.dart';
import 'spec_forge_notions_help_dialog.dart';

/// Vue interactive de l'étape 5 (Recherche d'impact) connectée au [SpecForgeController].
class ImpactAnalysisEditorView extends StatefulWidget {
  /// Crée l'atelier de recherche d'impact pour [controller].
  const ImpactAnalysisEditorView({required this.controller, super.key});

  /// Contrôleur principal du wizard.
  final SpecForgeController controller;

  @override
  State<ImpactAnalysisEditorView> createState() =>
      _ImpactAnalysisEditorViewState();
}

class _ImpactAnalysisEditorViewState extends State<ImpactAnalysisEditorView> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();
  final TextEditingController _newRiskController = TextEditingController();

  ImpactTargetKind? _selectedKind;
  ImpactDecisionStatus? _selectedStatus;
  bool _onlyPendingModeration = false;
  String _searchQuery = '';
  String _lastSyncedSummary = '';
  bool _applyingObjects = false;
  bool _scanningImpact = false;

  @override
  void dispose() {
    _searchController.dispose();
    _summaryController.dispose();
    _newRiskController.dispose();
    super.dispose();
  }

  void _syncSummaryController(String summary) {
    if (_lastSyncedSummary != summary) {
      _lastSyncedSummary = summary;
      if (_summaryController.text != summary) {
        _summaryController.text = summary;
      }
    }
  }

  Future<void> _saveImpact(
    SpecForgeProject project,
    ImpactAnalysisSpec nextImpact,
  ) async {
    await widget.controller.updateProject(
      project.copyWith(impactAnalysis: nextImpact),
    );
  }

  Future<void> _runHybridImpactScan(BuildContext context) async {
    if (_scanningImpact) return;
    setState(() => _scanningImpact = true);
    try {
      final result = await widget.controller.runImpactAnalysisScan();
      if (!context.mounted || result == null) return;
      final idxStatus = widget.controller.searchIndexStatus.value;
      final modeLabel = idxStatus.vectorsActive
          ? 'Hybride FTS5+Vecteurs'
          : 'Déterministe + FTS5';
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Analyse ($modeLabel) : ${result.spec.findings.length} impact(s), '
              '${result.spec.similarities.length} similitude(s) / ADR.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _scanningImpact = false);
    }
  }

  Future<void> _applyAcceptedObjectsToStage6(BuildContext context) async {
    if (_applyingObjects) return;
    setState(() => _applyingObjects = true);
    try {
      final result = await widget.controller
          .applyAcceptedImpactObjectsToBusinessObjects();
      if (!context.mounted || result == null) return;
      final parts = <String>[
        if (result.importedObjectIds.isNotEmpty)
          '${result.importedObjectIds.length} importé(s)',
        if (result.mergedObjectIds.isNotEmpty)
          '${result.mergedObjectIds.length} fusionné(s)',
        if (result.createdStubObjectIds.isNotEmpty)
          '${result.createdStubObjectIds.length} créé(s)',
      ];
      final msg = parts.isEmpty
          ? 'Tous les objets métiers validés sont déjà synchronisés à l’étape 6.'
          : 'Étape 6 (Objets métiers) alimentée : ${parts.join(', ')}.';
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            action: SnackBarAction(
              label: 'Ouvrir Objets métiers',
              onPressed: () {
                widget.controller.goToStage(SpecForgeStage.businessObjects);
              },
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _applyingObjects = false);
      }
    }
  }

  Future<void> _setFindingStatus(
    SpecForgeProject project,
    ImpactFindingSpec finding,
    ImpactDecisionStatus nextStatus,
  ) async {
    final nextFindings = [
      for (final f in project.impactAnalysis.findings)
        if (f.id == finding.id) f.copyWith(status: nextStatus) else f,
    ];
    await _saveImpact(
      project,
      project.impactAnalysis.copyWith(findings: nextFindings),
    );
  }

  Future<void> _deleteFinding(
    SpecForgeProject project,
    ImpactFindingSpec finding,
  ) async {
    final nextFindings = [
      for (final f in project.impactAnalysis.findings)
        if (f.id != finding.id) f,
    ];
    await _saveImpact(
      project,
      project.impactAnalysis.copyWith(findings: nextFindings),
    );
  }

  Future<void> _setSimilarityStatus(
    SpecForgeProject project,
    ArchitectureSimilaritySpec similarity,
    ImpactDecisionStatus nextStatus,
  ) async {
    final nextSims = [
      for (final s in project.impactAnalysis.similarities)
        if (s.id == similarity.id) s.copyWith(status: nextStatus) else s,
    ];
    await _saveImpact(
      project,
      project.impactAnalysis.copyWith(similarities: nextSims),
    );
  }

  Future<void> _deleteSimilarity(
    SpecForgeProject project,
    ArchitectureSimilaritySpec similarity,
  ) async {
    final nextSims = [
      for (final s in project.impactAnalysis.similarities)
        if (s.id != similarity.id) s,
    ];
    await _saveImpact(
      project,
      project.impactAnalysis.copyWith(similarities: nextSims),
    );
  }

  Future<void> _openFindingDialog(
    BuildContext context,
    SpecForgeProject project, {
    ImpactFindingSpec? existing,
  }) async {
    final saved = await showDialog<ImpactFindingSpec>(
      context: context,
      builder: (_) => _ImpactFindingDialog(
        existing: existing,
        existingCount: project.impactAnalysis.findings.length,
      ),
    );
    if (saved == null) return;
    final list = List<ImpactFindingSpec>.from(project.impactAnalysis.findings);
    final idx = list.indexWhere((f) => f.id == saved.id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    await _saveImpact(project, project.impactAnalysis.copyWith(findings: list));
  }

  Future<void> _openSimilarityDialog(
    BuildContext context,
    SpecForgeProject project, {
    ArchitectureSimilaritySpec? existing,
  }) async {
    final saved = await showDialog<ArchitectureSimilaritySpec>(
      context: context,
      builder: (_) => _ArchitectureSimilarityDialog(
        existing: existing,
        existingCount: project.impactAnalysis.similarities.length,
      ),
    );
    if (saved == null) return;
    final list = List<ArchitectureSimilaritySpec>.from(
      project.impactAnalysis.similarities,
    );
    final idx = list.indexWhere((s) => s.id == saved.id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    await _saveImpact(
      project,
      project.impactAnalysis.copyWith(similarities: list),
    );
  }

  List<ImpactFindingSpec> _filterFindings(List<ImpactFindingSpec> findings) {
    final q = _searchQuery.trim().toLowerCase();
    final project = widget.controller.project;
    final moderation = project == null ? null : projectPrunedModeration(project);
    final effectiveOnlyPending =
        _onlyPendingModeration &&
        moderation != null &&
        moderation.pendingCountForKinds(const {
              ReverseSpecArtifactKind.impactFinding,
            }) >
            0;
    return [
      for (final f in findings)
        if ((!effectiveOnlyPending ||
                moderation.hasPendingFor(
                  ReverseSpecArtifactKind.impactFinding,
                  f.id,
                )) &&
            (_selectedKind == null || f.targetKind == _selectedKind) &&
            (_selectedStatus == null || f.status == _selectedStatus) &&
            (q.isEmpty ||
                f.targetName.toLowerCase().contains(q) ||
                f.targetCode.toLowerCase().contains(q) ||
                f.targetDomainName.toLowerCase().contains(q) ||
                f.rationale.toLowerCase().contains(q) ||
                f.proposedChanges.toLowerCase().contains(q) ||
                f.matchedTerms.any((t) => t.toLowerCase().contains(q))))
          f,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) return const SizedBox.shrink();

    final impact = project.impactAnalysis;
    final inventory = widget.controller.computeImpactWorkspaceInventory();
    _syncSummaryController(impact.summary);

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final filteredFindings = _filterFindings(impact.findings);
    final eligibleObjectsCount =
        ImpactAnalysisEngine.eligibleAcceptedBusinessObjectFindings(
          impact,
        ).length;

    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const ValueKey('impact-header-bar'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.radar_rounded, color: colors.primary, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Recherche d’impact & Similitudes d’architecture',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Patrimoine indexé : ${inventory.activeDomainsCount} domaine(s) applicatif(s) · '
                            '${inventory.activeServicesCount} applicatif(s) · '
                            '${inventory.activeCapabilitiesCount} capacité(s) · '
                            '${inventory.totalExistingObjectsCount} objet(s) métier',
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
                    const SpecForgeNotionsHelpButton(
                      stage: SpecForgeStage.impactAnalysis,
                    ),
                    Tooltip(
                      message:
                          'Lancer l’analyse d’impact hybride (déterministe + FTS5/vecteurs, incluant les ADR applicables)',
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('impact-hybrid-scan-btn'),
                        onPressed: _scanningImpact
                            ? null
                            : () => _runHybridImpactScan(context),
                        icon: _scanningImpact
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.radar_rounded, size: 16),
                        label: const Text('Scanner (Hybride)'),
                      ),
                    ),
                    Tooltip(
                      message: eligibleObjectsCount > 0
                          ? 'Importer / synchroniser les $eligibleObjectsCount objet(s) métier validé(s) dans l’étape 6 (Objets métiers)'
                          : 'Validez au moins un constat de type « Objet métier » pour alimenter l’étape 6',
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('impact-apply-objects-btn'),
                        onPressed:
                            (_applyingObjects || eligibleObjectsCount == 0)
                            ? null
                            : () => _applyAcceptedObjectsToStage6(context),
                        icon: _applyingObjects
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.hub_outlined, size: 16),
                        label: Text(
                          eligibleObjectsCount > 0
                              ? 'Alimenter Objets métiers ($eligibleObjectsCount)'
                              : 'Alimenter Objets métiers',
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('impact-add-finding-btn'),
                      onPressed: () => _openFindingDialog(context, project),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Impact'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('impact-add-similarity-btn'),
                      onPressed: () => _openSimilarityDialog(context, project),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                      label: const Text('Similitude'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ProjectModerationBanner(
            bannerKey: const ValueKey('impact-moderation-banner'),
            controller: widget.controller,
            kinds: ProjectWizardModerationTracker.impactAnalysisKinds,
            onlyPendingFilter: _onlyPendingModeration,
            onToggleOnlyPending: (v) =>
                setState(() => _onlyPendingModeration = v),
          ),
          Material(
            color: colors.surface,
            child: TabBar(
              tabs: [
                Tab(
                  key: const ValueKey('impact-tab-findings'),
                  text: 'Impacts (${impact.findings.length})',
                ),
                Tab(
                  key: const ValueKey('impact-tab-similarities'),
                  text:
                      'Similitudes d’architecture (${impact.similarities.length})',
                ),
                Tab(
                  key: const ValueKey('impact-tab-summary'),
                  text: 'Synthèse & Risques (${impact.risks.length})',
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildFindingsTab(
                  context,
                  project: project,
                  impact: impact,
                  filteredFindings: filteredFindings,
                  inventory: inventory,
                ),
                _buildSimilaritiesTab(
                  context,
                  project: project,
                  impact: impact,
                  inventory: inventory,
                ),
                _buildSummaryTab(
                  context,
                  project: project,
                  impact: impact,
                  inventory: inventory,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFindingsTab(
    BuildContext context, {
    required SpecForgeProject project,
    required ImpactAnalysisSpec impact,
    required List<ImpactFindingSpec> filteredFindings,
    required ImpactWorkspaceInventory inventory,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('impact-search-field'),
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        hintText:
                            'Filtrer par domaine applicatif, applicatif, capacité, objet ou mot-clé…',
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
                  const SizedBox(width: 8),
                  DropdownButton<ImpactDecisionStatus?>(
                    key: const ValueKey('impact-status-filter'),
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
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  FilterChip(
                    key: const ValueKey('impact-filter-all'),
                    selected: _selectedKind == null,
                    label: Text('Tous (${impact.findings.length})'),
                    onSelected: (_) => setState(() => _selectedKind = null),
                  ),
                  for (final kind in ImpactTargetKind.values)
                    FilterChip(
                      key: ValueKey('impact-filter-${kind.name}'),
                      selected: _selectedKind == kind,
                      avatar: Icon(_iconForKind(kind), size: 16),
                      label: Text(
                        '${kind.pluralLabel} (${impact.findingsByKind(kind).length})',
                      ),
                      onSelected: (selected) => setState(
                        () => _selectedKind = selected ? kind : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: impact.findings.isEmpty
              ? _buildEmptyState(
                  context,
                  icon: Icons.radar_rounded,
                  title: 'Aucun impact encore identifié',
                  subtitle: inventory.hasAnyAsset
                      ? 'Sollicitez l’agent Impact Architect dans le chat IA pour analyser les '
                            '${inventory.activeDomainsCount} domaine(s) applicatif(s), ${inventory.activeServicesCount} applicatif(s), '
                            '${inventory.activeCapabilitiesCount} capacité(s) et ${inventory.totalExistingObjectsCount} objet(s) métier existant(s), '
                            'ou ajoutez manuellement un constat d’impact.'
                      : 'Votre workspace ne contient encore aucun domaine applicatif, applicatif, capacité ou objet métier existant. '
                            'Vous pouvez solliciter l’agent Impact Architect dans le chat IA ou ajouter manuellement un constat d’impact.',
                )
              : filteredFindings.isEmpty
              ? Center(
                  child: Text(
                    'Aucun constat ne correspond aux filtres actifs.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: filteredFindings.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final f = filteredFindings[index];
                    final moderation = projectPrunedModeration(project);
                    return _ImpactFindingCard(
                      finding: f,
                      moderationEntry: moderation.entryFor(
                        ReverseSpecArtifactKind.impactFinding,
                        f.id,
                      ),
                      moderationBadge: ProjectModerationBadge(
                        controller: widget.controller,
                        kind: ReverseSpecArtifactKind.impactFinding,
                        artifactId: f.id,
                        registry: moderation,
                      ),
                      stateChip: ImplementationStateChip(
                        key: ValueKey('spec-state-${f.id}'),
                        controller: widget.controller,
                        artifactIds: [f.id],
                        state: project.implementationStateOf(f.id),
                      ),
                      onAccept: () => _setFindingStatus(
                        project,
                        f,
                        ImpactDecisionStatus.accepted,
                      ),
                      onReject: () => _setFindingStatus(
                        project,
                        f,
                        ImpactDecisionStatus.rejected,
                      ),
                      onReset: () => _setFindingStatus(
                        project,
                        f,
                        ImpactDecisionStatus.proposed,
                      ),
                      onEdit: () => _openFindingDialog(
                        context,
                        project,
                        existing: f,
                      ),
                      onDelete: () => _deleteFinding(project, f),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSimilaritiesTab(
    BuildContext context, {
    required SpecForgeProject project,
    required ImpactAnalysisSpec impact,
    required ImpactWorkspaceInventory inventory,
  }) {
    final moderation = projectPrunedModeration(project);
    final effectiveOnlyPending =
        _onlyPendingModeration &&
        moderation.pendingCountForKinds(const {
              ReverseSpecArtifactKind.impactSimilarity,
            }) >
            0;
    final visibleSimilarities = effectiveOnlyPending
        ? impact.similarities
              .where(
                (s) => moderation.hasPendingFor(
                  ReverseSpecArtifactKind.impactSimilarity,
                  s.id,
                ),
              )
              .toList()
        : impact.similarities;
    if (visibleSimilarities.isEmpty) {
      return _buildEmptyState(
        context,
        icon: Icons.architecture_rounded,
        title: impact.similarities.isEmpty
            ? 'Aucune similitude d’architecture proposée'
            : 'Aucune similitude en attente de modération',
        subtitle: inventory.hasAnyAsset
            ? 'Demandez à l’agent Impact Architect dans le chat IA de proposer '
                  'des similitudes dans le design d’architecture (frontières de domaine applicatif, topologie d’applicatifs, '
                  'mutualisation de capacités, modèles/Value Objects et patterns d’intégration).'
            : 'Aucun domaine applicatif Design existant n’est encore renseigné. Ajoutez manuellement une proposition ou interrogez l’agent IA.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: visibleSimilarities.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final sim = visibleSimilarities[index];
        return _ArchitectureSimilarityCard(
          similarity: sim,
          moderationEntry: moderation.entryFor(
            ReverseSpecArtifactKind.impactSimilarity,
            sim.id,
          ),
          moderationBadge: ProjectModerationBadge(
            controller: widget.controller,
            kind: ReverseSpecArtifactKind.impactSimilarity,
            artifactId: sim.id,
            registry: moderation,
          ),
          onAccept: () => _setSimilarityStatus(
            project,
            sim,
            ImpactDecisionStatus.accepted,
          ),
          onReject: () => _setSimilarityStatus(
            project,
            sim,
            ImpactDecisionStatus.rejected,
          ),
          onReset: () => _setSimilarityStatus(
            project,
            sim,
            ImpactDecisionStatus.proposed,
          ),
          onEdit: () =>
              _openSimilarityDialog(context, project, existing: sim),
          onDelete: () => _deleteSimilarity(project, sim),
        );
      },
    );
  }

  Widget _buildSummaryTab(
    BuildContext context, {
    required SpecForgeProject project,
    required ImpactAnalysisSpec impact,
    required ImpactWorkspaceInventory inventory,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text(
          'Patrimoine existant indexé dans le workspace',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MetricChip(
              icon: Icons.domain_rounded,
              label: 'Domaines applicatifs actifs',
              value: '${inventory.activeDomainsCount}',
            ),
            _MetricChip(
              icon: Icons.dns_outlined,
              label: 'Applicatifs',
              value: '${inventory.activeServicesCount}',
            ),
            _MetricChip(
              icon: Icons.extension_outlined,
              label: 'Capacités',
              value: '${inventory.activeCapabilitiesCount}',
            ),
            _MetricChip(
              icon: Icons.hub_outlined,
              label: 'Modèles Design',
              value: '${inventory.designObjectsCount}',
            ),
            _MetricChip(
              icon: Icons.layers_outlined,
              label: 'Objets features sœurs',
              value: '${inventory.siblingFeatureObjectsCount}',
            ),
            _MetricChip(
              icon: Icons.data_object_rounded,
              label: 'Value Objects',
              value: '${inventory.valueObjectsCount}',
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'Synthèse de la recherche d’impact',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('impact-summary-field'),
          controller: _summaryController,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText:
                'Résumez la stratégie de réutilisation, les frontières de domaine applicatif retenues et les impacts clés…',
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonalIcon(
            key: const ValueKey('impact-save-summary-btn'),
            onPressed: () {
              final nextSummary = _summaryController.text.trim();
              _lastSyncedSummary = nextSummary;
              _saveImpact(project, impact.copyWith(summary: nextSummary));
            },
            icon: const Icon(Icons.save_outlined, size: 16),
            label: const Text('Enregistrer la synthèse'),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Risques d’architecture & points de vigilance (${impact.risks.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('impact-new-risk-field'),
                controller: _newRiskController,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: 'Ajouter un risque ou point de vigilance…',
                ),
                onSubmitted: (_) => _addRisk(project, impact),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              key: const ValueKey('impact-add-risk-btn'),
              onPressed: () => _addRisk(project, impact),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Ajouter'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (impact.risks.isEmpty)
          Text(
            'Aucun risque particulier enregistré.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          )
        else
          for (var i = 0; i < impact.risks.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: Icon(
                  Icons.warning_amber_rounded,
                  color: colors.error,
                  size: 18,
                ),
                title: Text(impact.risks[i]),
                trailing: IconButton(
                  tooltip: 'Supprimer ce risque',
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  onPressed: () {
                    final nextRisks = List<String>.from(impact.risks)
                      ..removeAt(i);
                    _saveImpact(project, impact.copyWith(risks: nextRisks));
                  },
                ),
              ),
            ),
      ],
    );
  }

  Future<void> _addRisk(
    SpecForgeProject project,
    ImpactAnalysisSpec impact,
  ) async {
    final text = _newRiskController.text.trim();
    if (text.isEmpty) return;
    _newRiskController.clear();
    await _saveImpact(
      project,
      impact.copyWith(risks: <String>[...impact.risks, text]),
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 42, color: colors.primary.withValues(alpha: 0.7)),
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
            ],
          ),
        ),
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

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colors.primary),
          const SizedBox(width: 6),
          Text(
            value,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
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

class _ImpactFindingCard extends StatelessWidget {
  const _ImpactFindingCard({
    required this.finding,
    this.moderationEntry,
    this.moderationBadge,
    this.stateChip,
    required this.onAccept,
    required this.onReject,
    required this.onReset,
    required this.onEdit,
    required this.onDelete,
  });

  final ImpactFindingSpec finding;
  final ReverseSpecModerationEntry? moderationEntry;
  final Widget? moderationBadge;
  final Widget? stateChip;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onReset;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRejected = finding.status == ImpactDecisionStatus.rejected;
    final levelColor = _colorForLevel(finding.impactLevel, colors);
    final statusColor = _colorForDecision(finding.status, colors);
    final modStyle = moderationCardDecoration(moderationEntry, colors);

    return PrismCardExpertScope(
      toggleKey: ValueKey('prism-card-expert-impact-${finding.id}'),
      builder: (cardCtx, expertToggle, isLocalExpert) {
        final cardPrism = SpecForgePrismScope.of(cardCtx);
        final cardIsExpert = cardPrism.infoLevel.isExpert;
        return Opacity(
          opacity: isRejected ? 0.62 : 1.0,
          child: Card(
            key: ValueKey('impact-finding-card-${finding.id}'),
            elevation: 0,
            color: modStyle.cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color:
                    modStyle.cardBorder ??
                    (isLocalExpert
                        ? colors.primary
                        : (finding.status == ImpactDecisionStatus.accepted
                              ? Colors.green.shade600
                              : colors.outlineVariant)),
                width: modStyle.cardBorder != null
                    ? modStyle.borderWidth
                    : ((isLocalExpert ||
                              finding.status == ImpactDecisionStatus.accepted)
                          ? 1.5
                          : 1.0),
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
                                ?moderationBadge,
                                ?stateChip,
                                SpecChatFocusToggle(itemId: finding.id),
                                if (finding.code.isNotEmpty)
                                  Text(
                                    finding.code,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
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
                              ],
                            ),
                            if (cardIsExpert)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  'id=${finding.id} · kind=${finding.targetKind.name}'
                                  '${finding.targetId.isNotEmpty ? ' · targetId=${finding.targetId}' : ''}',
                                  key: ValueKey(
                                    'impact-finding-expert-meta-${finding.id}',
                                  ),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                        const SizedBox(height: 4),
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
                  IconButton(
                    tooltip: 'Modifier',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: onEdit,
                  ),
                  IconButton(
                    tooltip: 'Supprimer',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: onDelete,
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
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  expertToggle,
                  if (cardPrism.canEdit) ...[
                    if (finding.status != ImpactDecisionStatus.accepted)
                      TextButton.icon(
                        key: ValueKey('impact-accept-finding-${finding.id}'),
                        onPressed: onAccept,
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Valider'),
                      ),
                    if (finding.status != ImpactDecisionStatus.rejected)
                      TextButton.icon(
                        key: ValueKey('impact-reject-finding-${finding.id}'),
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
                ],
              ),
            ],
          ),
        ),
      ),
    );
      },
    );
  }
}

class _ArchitectureSimilarityCard extends StatelessWidget {
  const _ArchitectureSimilarityCard({
    required this.similarity,
    this.moderationEntry,
    this.moderationBadge,
    required this.onAccept,
    required this.onReject,
    required this.onReset,
    required this.onEdit,
    required this.onDelete,
  });

  final ArchitectureSimilaritySpec similarity;
  final ReverseSpecModerationEntry? moderationEntry;
  final Widget? moderationBadge;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onReset;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRejected = similarity.status == ImpactDecisionStatus.rejected;
    final statusColor = _colorForDecision(similarity.status, colors);
    final modStyle = moderationCardDecoration(moderationEntry, colors);

    return PrismCardExpertScope(
      toggleKey: ValueKey('prism-card-expert-sim-${similarity.id}'),
      builder: (cardCtx, expertToggle, isLocalExpert) {
        final cardPrism = SpecForgePrismScope.of(cardCtx);
        final cardIsExpert = cardPrism.infoLevel.isExpert;
        return Opacity(
          opacity: isRejected ? 0.62 : 1.0,
          child: Card(
            key: ValueKey('impact-similarity-card-${similarity.id}'),
            elevation: 0,
            color: modStyle.cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color:
                    modStyle.cardBorder ??
                    (isLocalExpert
                        ? colors.primary
                        : (similarity.status == ImpactDecisionStatus.accepted
                              ? Colors.green.shade600
                              : colors.outlineVariant)),
                width: modStyle.cardBorder != null
                    ? modStyle.borderWidth
                    : ((isLocalExpert ||
                              similarity.status ==
                                  ImpactDecisionStatus.accepted)
                          ? 1.5
                          : 1.0),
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
                        backgroundColor: colors.tertiaryContainer,
                        child: Icon(
                          Icons.architecture_rounded,
                          size: 16,
                          color: colors.onTertiaryContainer,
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
                                ?moderationBadge,
                                SpecChatFocusToggle(itemId: similarity.id),
                                if (similarity.code.isNotEmpty)
                                  Text(
                                    similarity.code,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: colors.tertiary,
                                        ),
                                  ),
                                Text(
                                  similarity.title,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            if (cardIsExpert)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  'id=${similarity.id} · category=${similarity.category.name} · score=${similarity.similarityScore}%',
                                  key: ValueKey(
                                    'impact-sim-expert-meta-${similarity.id}',
                                  ),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _TagPill(
                              label: similarity.category.label,
                              color: colors.primary,
                            ),
                            if (similarity.sourceLabel.isNotEmpty)
                              _TagPill(
                                label: similarity.sourceLabel,
                                color: colors.secondary,
                              ),
                            _TagPill(
                              label: '${similarity.similarityScore} %',
                              color: colors.tertiary,
                            ),
                            _TagPill(
                              label: similarity.status.label,
                              color: statusColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Modifier',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: onEdit,
                  ),
                  IconButton(
                    tooltip: 'Supprimer',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: onDelete,
                  ),
                ],
              ),
              if (similarity.similarityDescription.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  similarity.similarityDescription,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              if (similarity.designRecommendation.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Proposition de design : ${similarity.designRecommendation}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              if (similarity.reusableElements.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final el in similarity.reusableElements)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        label: Text(el, style: theme.textTheme.labelSmall),
                      ),
                  ],
                ),
              ],
              if (similarity.tradeoffs.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Vigilance : ${similarity.tradeoffs}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  expertToggle,
                  if (cardPrism.canEdit) ...[
                    if (similarity.status != ImpactDecisionStatus.accepted)
                      TextButton.icon(
                        key: ValueKey('impact-accept-sim-${similarity.id}'),
                        onPressed: onAccept,
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Retenir'),
                      ),
                    if (similarity.status != ImpactDecisionStatus.rejected)
                      TextButton.icon(
                        key: ValueKey('impact-reject-sim-${similarity.id}'),
                        onPressed: onReject,
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('Écarter'),
                      ),
                    if (similarity.status != ImpactDecisionStatus.proposed)
                      TextButton(
                        onPressed: onReset,
                        child: const Text('Remettre proposé'),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
      },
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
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

class _ImpactFindingDialog extends StatefulWidget {
  const _ImpactFindingDialog({
    required this.existingCount,
    this.existing,
  });

  final ImpactFindingSpec? existing;
  final int existingCount;

  @override
  State<_ImpactFindingDialog> createState() => _ImpactFindingDialogState();
}

class _ImpactFindingDialogState extends State<_ImpactFindingDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _domainController;
  late final TextEditingController _rationaleController;
  late final TextEditingController _changesController;
  late ImpactTargetKind _kind;
  late ImpactLevel _level;
  late ImpactActionType _action;
  late double _score;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.targetName ?? '');
    _codeController = TextEditingController(text: e?.targetCode ?? '');
    _domainController = TextEditingController(text: e?.targetDomainName ?? '');
    _rationaleController = TextEditingController(text: e?.rationale ?? '');
    _changesController = TextEditingController(text: e?.proposedChanges ?? '');
    _kind = e?.targetKind ?? ImpactTargetKind.domain;
    _level = e?.impactLevel ?? ImpactLevel.medium;
    _action = e?.actionType ?? ImpactActionType.extend;
    _score = (e?.similarityScore ?? 70).toDouble();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _domainController.dispose();
    _rationaleController.dispose();
    _changesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Modifier le constat d’impact' : 'Ajouter un constat d’impact'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ImpactTargetKind>(
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Catégorie'),
                items: [
                  for (final k in ImpactTargetKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _kind = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Nom de l’actif existant *',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _codeController,
                      decoration: const InputDecoration(
                        labelText: 'Code technique',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _domainController,
                      decoration: const InputDecoration(
                        labelText: 'Domaine applicatif / Source',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<ImpactLevel>(
                      initialValue: _level,
                      decoration: const InputDecoration(
                        labelText: 'Niveau d’impact',
                      ),
                      items: [
                        for (final l in ImpactLevel.values)
                          DropdownMenuItem(value: l, child: Text(l.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _level = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<ImpactActionType>(
                      initialValue: _action,
                      decoration: const InputDecoration(
                        labelText: 'Action recommandée',
                      ),
                      items: [
                        for (final a in ImpactActionType.values)
                          DropdownMenuItem(value: a, child: Text(a.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _action = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('Similitude : ${_score.round()} %'),
                  Expanded(
                    child: Slider(
                      value: _score,
                      min: 0,
                      max: 100,
                      divisions: 20,
                      onChanged: (v) => setState(() => _score = v),
                    ),
                  ),
                ],
              ),
              TextField(
                controller: _rationaleController,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Justification de l’impact',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _changesController,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Adaptations / réutilisation proposée',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) return;
            final e = widget.existing;
            final result = ImpactFindingSpec(
              id: e?.id ?? 'imp_${shortid.generate()}',
              code: e?.code.isNotEmpty == true
                  ? e!.code
                  : 'IMP-${(widget.existingCount + 1).toString().padLeft(3, '0')}',
              targetKind: _kind,
              targetId: e?.targetId ?? '',
              targetCode: _codeController.text.trim(),
              targetName: name,
              targetDomainId: e?.targetDomainId ?? '',
              targetDomainName: _domainController.text.trim(),
              sourceScope: e?.sourceScope ?? 'design',
              impactLevel: _level,
              actionType: _action,
              similarityScore: _score.round(),
              matchedTerms: e?.matchedTerms ?? const <String>[],
              rationale: _rationaleController.text.trim(),
              proposedChanges: _changesController.text.trim(),
              linkedRequirementIds: e?.linkedRequirementIds ?? const <String>[],
              status: e?.status ?? ImpactDecisionStatus.proposed,
              autoDetected: false,
            );
            Navigator.of(context).pop(result);
          },
          child: Text(isEdit ? 'Enregistrer' : 'Ajouter'),
        ),
      ],
    );
  }
}

class _ArchitectureSimilarityDialog extends StatefulWidget {
  const _ArchitectureSimilarityDialog({
    required this.existingCount,
    this.existing,
  });

  final ArchitectureSimilaritySpec? existing;
  final int existingCount;

  @override
  State<_ArchitectureSimilarityDialog> createState() =>
      _ArchitectureSimilarityDialogState();
}

class _ArchitectureSimilarityDialogState
    extends State<_ArchitectureSimilarityDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _sourceController;
  late final TextEditingController _descController;
  late final TextEditingController _recoController;
  late final TextEditingController _elementsController;
  late final TextEditingController _tradeoffsController;
  late ArchitectureSimilarityCategory _category;
  late double _score;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleController = TextEditingController(text: e?.title ?? '');
    _sourceController = TextEditingController(text: e?.sourceLabel ?? '');
    _descController = TextEditingController(
      text: e?.similarityDescription ?? '',
    );
    _recoController = TextEditingController(
      text: e?.designRecommendation ?? '',
    );
    _elementsController = TextEditingController(
      text: e?.reusableElements.join(', ') ?? '',
    );
    _tradeoffsController = TextEditingController(text: e?.tradeoffs ?? '');
    _category = e?.category ?? ArchitectureSimilarityCategory.dataModel;
    _score = (e?.similarityScore ?? 75).toDouble();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _sourceController.dispose();
    _descController.dispose();
    _recoController.dispose();
    _elementsController.dispose();
    _tradeoffsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(
        isEdit
            ? 'Modifier la similitude d’architecture'
            : 'Ajouter une similitude d’architecture',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ArchitectureSimilarityCategory>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Axe d’architecture'),
                items: [
                  for (final c in ArchitectureSimilarityCategory.values)
                    DropdownMenuItem(value: c, child: Text(c.label)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(labelText: 'Titre *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _sourceController,
                decoration: const InputDecoration(
                  labelText:
                      'Référence existante (domaine applicatif, applicatif, feature…)',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('Similitude : ${_score.round()} %'),
                  Expanded(
                    child: Slider(
                      value: _score,
                      min: 0,
                      max: 100,
                      divisions: 20,
                      onChanged: (v) => setState(() => _score = v),
                    ),
                  ),
                ],
              ),
              TextField(
                controller: _descController,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Similitude observée',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _recoController,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Proposition de design d’architecture',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _elementsController,
                decoration: const InputDecoration(
                  labelText: 'Éléments réutilisables (séparés par des virgules)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _tradeoffsController,
                decoration: const InputDecoration(
                  labelText: 'Points de vigilance / compromis',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final title = _titleController.text.trim();
            if (title.isEmpty) return;
            final e = widget.existing;
            final elements = _elementsController.text
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList();
            final result = ArchitectureSimilaritySpec(
              id: e?.id ?? 'sim_${shortid.generate()}',
              code: e?.code.isNotEmpty == true
                  ? e!.code
                  : 'SIM-${(widget.existingCount + 1).toString().padLeft(3, '0')}',
              title: title,
              category: _category,
              sourceLabel: _sourceController.text.trim(),
              sourceDomainId: e?.sourceDomainId ?? '',
              similarityScore: _score.round(),
              similarityDescription: _descController.text.trim(),
              designRecommendation: _recoController.text.trim(),
              reusableElements: elements,
              tradeoffs: _tradeoffsController.text.trim(),
              status: e?.status ?? ImpactDecisionStatus.proposed,
              autoDetected: false,
            );
            Navigator.of(context).pop(result);
          },
          child: Text(isEdit ? 'Enregistrer' : 'Ajouter'),
        ),
      ],
    );
  }
}
