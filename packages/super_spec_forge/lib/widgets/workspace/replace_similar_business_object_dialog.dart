/// Boîte de dialogue de recherche d'objet métier similaire (Domaines Design,
/// Features sœurs, autres projets du workspace) et de remplacement ou fusion
/// 3-voies ciblé sur l'objet Spec courant ([ReplaceSimilarBusinessObjectDialog]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/business_object_spec.dart';
import '../../models/spec_forge_project.dart';
import '../../services/business_object_replace_engine.dart';
import '../../services/business_object_similarity_analyzer.dart';
import '../../services/feature_object_sync_engine.dart';
import '../../services/spec_forge_controller.dart';

/// Modale « Importer / Remplacer depuis un objet similaire » permettant de
/// trouver les meilleurs candidats Design / Features / Projets pour enrichir ou
/// remplacer un [targetObject] Spec existant sans casser son identifiant.
class ReplaceSimilarBusinessObjectDialog extends StatefulWidget {
  /// Crée la modale ciblant [targetObject] dans la Feature active du [controller].
  const ReplaceSimilarBusinessObjectDialog({
    required this.controller,
    required this.targetObject,
    super.key,
  });

  /// Contrôleur principal portant le projet actif, le catalogue Design et l'index hybride.
  final SpecForgeController controller;

  /// Objet métier Spec courant à enrichir ou remplacer.
  final BusinessObjectSpec targetObject;

  /// Affiche la modale et retourne le [TargetObjectReplaceResult] appliqué, ou `null`.
  static Future<TargetObjectReplaceResult?> show(
    BuildContext context, {
    required SpecForgeController controller,
    required BusinessObjectSpec targetObject,
  }) => showDialog<TargetObjectReplaceResult>(
    context: context,
    builder: (_) => ReplaceSimilarBusinessObjectDialog(
      controller: controller,
      targetObject: targetObject,
    ),
  );

  @override
  State<ReplaceSimilarBusinessObjectDialog> createState() =>
      _ReplaceSimilarBusinessObjectDialogState();
}

class _ReplaceSimilarBusinessObjectDialogState
    extends State<ReplaceSimilarBusinessObjectDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<SimilarObjectSourceKind> _enabledSources = <SimilarObjectSourceKind>{
    SimilarObjectSourceKind.designDomain,
    SimilarObjectSourceKind.siblingFeature,
    SimilarObjectSourceKind.otherProject,
  };

  bool _includeDtos = false;
  bool _loadingAsyncEnrichment = false;
  List<SpecForgeProject> _otherProjects = const <SpecForgeProject>[];
  List<SimilarObjectMatch> _matches = const <SimilarObjectMatch>[];
  String? _selectedMatchKey;

  // Options de remplacement sur le candidat sélectionné
  FeatureObjectSyncResolution _resolution =
      FeatureObjectSyncResolution.overwriteFromSource;
  bool _adoptSourceIdentity = false;
  bool _preserveSpecDescriptionNotes = true;
  bool _importDesignRules = true;
  bool _syncDesignSpecOrigin = true;
  final Map<String, SubObjectResolutionAction> _subObjectActions =
      <String, SubObjectResolutionAction>{};
  final Set<String> _selectedPropagateFeatureIds = <String>{};

  bool _submitting = false;
  String? _errorMessage;
  int _searchGeneration = 0;

  SpecForgeProject? get _project => widget.controller.project;

  @override
  void initState() {
    super.initState();
    final project = _project;
    if (project != null) {
      // Pré-cocher les Features sœurs partageant cet objet par commodité.
      final shared = BusinessObjectReplaceEngine.findSharedFeatureTargets(
        project: project,
        targetObject: widget.targetObject,
      );
      _selectedPropagateFeatureIds.addAll(shared.map((s) => s.featureId));
    }
    _computeDeterministicNow();
    unawaited(_enrichAsyncWithWorkspaceAndSemantic());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _computeDeterministicNow() {
    final project = _project;
    if (project == null) return;
    final list = BusinessObjectSimilarityAnalyzer.findSimilarDeterministic(
      targetObject: widget.targetObject,
      activeProject: project,
      domainCatalog: widget.controller.domainCatalog,
      otherWorkspaceProjects: _otherProjects,
      modelPreferences: widget.controller.modelPreferences,
      enabledSources: _enabledSources,
      includeDtosAndMessages: _includeDtos,
    );
    _applyMatches(list);
  }

  Future<void> _enrichAsyncWithWorkspaceAndSemantic() async {
    final project = _project;
    if (project == null) return;
    final gen = ++_searchGeneration;
    setState(() => _loadingAsyncEnrichment = true);
    try {
      List<SpecForgeProject> loadedProjects = _otherProjects;
      if (_enabledSources.contains(SimilarObjectSourceKind.otherProject)) {
        try {
          final allProjects = await widget.controller.loadAllWorkspaceProjects();
          loadedProjects = allProjects
              .where((p) => p.id != project.id)
              .toList(growable: false);
        } on Object {
          loadedProjects = widget.controller.cachedWorkspaceProjects
              .where((p) => p.id != project.id)
              .toList(growable: false);
        }
      }
      if (!mounted || gen != _searchGeneration) return;
      _otherProjects = loadedProjects;

      final searchIndex = widget.controller.enableAutoSearchIndex
          ? widget.controller.searchIndexService
          : null;
      final hybrid = await BusinessObjectSimilarityAnalyzer.findSimilarHybrid(
        targetObject: widget.targetObject,
        activeProject: project,
        domainCatalog: widget.controller.domainCatalog,
        otherWorkspaceProjects: _otherProjects,
        searchIndex: searchIndex,
        modelPreferences: widget.controller.modelPreferences,
        enabledSources: _enabledSources,
        includeDtosAndMessages: _includeDtos,
      );
      if (!mounted || gen != _searchGeneration) return;
      setState(() {
        _applyMatches(hybrid);
        _loadingAsyncEnrichment = false;
      });
    } on Object {
      if (!mounted || gen != _searchGeneration) return;
      setState(() => _loadingAsyncEnrichment = false);
    }
  }

  void _applyMatches(List<SimilarObjectMatch> next) {
    _matches = next;
    final currentStillExists =
        _selectedMatchKey != null &&
        next.any((m) => m.matchKey == _selectedMatchKey);
    if (!currentStillExists) {
      _selectMatch(next.firstOrNull);
    } else {
      final selected = next
          .where((m) => m.matchKey == _selectedMatchKey)
          .firstOrNull;
      if (selected != null) {
        _ensureSubObjectDefaults(selected);
      }
    }
  }

  void _selectMatch(SimilarObjectMatch? match) {
    _selectedMatchKey = match?.matchKey;
    _subObjectActions.clear();
    _errorMessage = null;
    if (match != null) {
      _ensureSubObjectDefaults(match);
    }
  }

  void _ensureSubObjectDefaults(SimilarObjectMatch match) {
    for (final sub in match.relatedSubObjects) {
      _subObjectActions.putIfAbsent(
        sub.sourceCandidateKey,
        () => sub.defaultAction,
      );
    }
  }

  List<SimilarObjectMatch> get _filteredMatches {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _matches;
    return _matches
        .where(
          (m) =>
              m.candidateObject.name.toLowerCase().contains(q) ||
              m.candidateObject.technicalName.toLowerCase().contains(q) ||
              m.sourceLabel.toLowerCase().contains(q) ||
              m.candidateObject.description.toLowerCase().contains(q) ||
              m.candidateObject.attributes.any(
                (a) => a.name.toLowerCase().contains(q),
              ),
        )
        .toList(growable: false);
  }

  SimilarObjectMatch? get _selectedMatch {
    if (_selectedMatchKey == null) return null;
    return _matches
        .where((m) => m.matchKey == _selectedMatchKey)
        .firstOrNull;
  }

  TargetObjectReplaceRequest? _buildRequest(SimilarObjectMatch? match) {
    if (match == null) return null;
    return TargetObjectReplaceRequest(
      targetObjectId: widget.targetObject.id,
      sourceMatch: match,
      resolution: _resolution,
      adoptSourceIdentity: _adoptSourceIdentity,
      preserveSpecDescriptionNotes: _preserveSpecDescriptionNotes,
      subObjectActions: _subObjectActions,
      importMissingDesignBusinessRules:
          _importDesignRules && match.designBusinessRulesCount > 0,
      syncDesignSpecOriginBaseline:
          _syncDesignSpecOrigin &&
          match.sourceKind == SimilarObjectSourceKind.designDomain,
      propagateToFeatureIds: _selectedPropagateFeatureIds,
    );
  }

  Future<void> _submit(TargetObjectReplaceRequest request) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.controller
          .replaceBusinessObjectInActiveFeature(request);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = error is FormatException ? error.message : '$error';
      });
    }
  }

  void _reloadForFilterChange() {
    setState(() {
      _computeDeterministicNow();
    });
    unawaited(_enrichAsyncWithWorkspaceAndSemantic());
  }

  @override
  Widget build(BuildContext context) {
    final project = _project;
    if (project == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screen = MediaQuery.sizeOf(context);
    final filtered = _filteredMatches;
    final selected = _selectedMatch;
    final request = _buildRequest(selected);

    TargetObjectReplacePreview? preview;
    if (request != null) {
      try {
        preview = widget.controller.previewReplaceBusinessObjectInActiveFeature(
          request,
        );
      } on Object {
        preview = null;
      }
    }

    return AlertDialog(
      key: const ValueKey('replace-similar-business-object-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      title: Row(
        children: [
          Icon(Icons.auto_fix_high_rounded, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Importer / Remplacer « ${widget.targetObject.name} »',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Cible : ${widget.targetObject.technicalName} '
                  '(${widget.targetObject.totalAttributeCount} attributs · ID Spec conservé)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (_loadingAsyncEnrichment)
            const Padding(
              padding: EdgeInsets.only(left: 8),
              child: Tooltip(
                message: 'Enrichissement sémantique et autres projets…',
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: (screen.width * 0.86).clamp(640.0, 1180.0),
        height: (screen.height * 0.78).clamp(420.0, 660.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildFilterBar(theme, colors, filtered.length),
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 5,
                    child: _buildMatchesList(theme, colors, filtered, selected),
                  ),
                  const SizedBox(width: 14),
                  const VerticalDivider(width: 1),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 6,
                    child: selected == null || preview == null
                        ? Center(
                            child: Text(
                              'Sélectionnez un objet similaire à gauche pour prévisualiser les changements.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          )
                        : _buildPreviewAndOptionsPane(
                            theme,
                            colors,
                            selected,
                            preview,
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('replace-similar-cancel-btn'),
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          key: const ValueKey('replace-similar-apply-btn'),
          onPressed: (_submitting || request == null)
              ? null
              : () => _submit(request),
          icon: _submitting
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_done_rounded, size: 17),
          label: Text(
            _resolution == FeatureObjectSyncResolution.smartMerge
                ? 'Fusionner en 3-voies'
                : 'Importer & remplacer',
          ),
        ),
      ],
    );
  }

  Widget _buildFilterBar(
    ThemeData theme,
    ColorScheme colors,
    int filteredCount,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 280,
          child: TextField(
            key: const ValueKey('replace-similar-search-field'),
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              hintText: 'Filtrer nom, technicalName, attribut…',
              border: const OutlineInputBorder(),
              suffixIcon: _searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 16),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                      },
                    ),
            ),
          ),
        ),
        for (final kind in SimilarObjectSourceKind.values)
          FilterChip(
            key: ValueKey('replace-similar-source-${kind.name}'),
            visualDensity: VisualDensity.compact,
            label: Text(kind.label),
            selected: _enabledSources.contains(kind),
            onSelected: _submitting
                ? null
                : (selected) {
                    if (selected) {
                      _enabledSources.add(kind);
                    } else if (_enabledSources.length > 1) {
                      _enabledSources.remove(kind);
                    }
                    _reloadForFilterChange();
                  },
          ),
        if (_enabledSources.contains(SimilarObjectSourceKind.designDomain))
          FilterChip(
            key: const ValueKey('replace-similar-include-dtos'),
            visualDensity: VisualDensity.compact,
            label: const Text('Inclure DTOs & messages'),
            selected: _includeDtos,
            onSelected: _submitting
                ? null
                : (v) {
                    _includeDtos = v;
                    _reloadForFilterChange();
                  },
          ),
        Text(
          '$filteredCount candidat(s)',
          style: theme.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildMatchesList(
    ThemeData theme,
    ColorScheme colors,
    List<SimilarObjectMatch> filtered,
    SimilarObjectMatch? selected,
  ) {
    if (filtered.isEmpty) {
      return Center(
        child: Text(
          'Aucun objet candidat trouvé dans les sources sélectionnées.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView.separated(
      key: const ValueKey('replace-similar-matches-list'),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final match = filtered[index];
        final isSelected = selected?.matchKey == match.matchKey;
        final score = match.similarityScore.round();
        final Color scoreBg;
        final Color scoreFg;
        if (score >= 70) {
          scoreBg = Colors.green.withValues(alpha: 0.16);
          scoreFg = Colors.green.shade700;
        } else if (score >= 40) {
          scoreBg = Colors.amber.withValues(alpha: 0.18);
          scoreFg = Colors.amber.shade900;
        } else {
          scoreBg = colors.surfaceContainerHighest;
          scoreFg = colors.onSurfaceVariant;
        }

        final delta = match.attributeRichnessDelta;
        return Material(
          key: ValueKey('replace-similar-candidate-${match.matchKey}'),
          color: isSelected
              ? colors.primaryContainer.withValues(alpha: 0.45)
              : colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: isSelected ? colors.primary : colors.outlineVariant,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _selectMatch(match)),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scoreBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$score%',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scoreFg,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${match.candidateObject.name} (${match.candidateObject.technicalName})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _SmallPill(
                        label: match.sourceLabel,
                        background: colors.secondaryContainer.withValues(
                          alpha: 0.7,
                        ),
                        foreground: colors.onSecondaryContainer,
                      ),
                      if (match.contractType.isNotEmpty)
                        _SmallPill(
                          label: match.contractType,
                          background: colors.surfaceContainerHighest,
                          foreground: colors.onSurfaceVariant,
                        ),
                      _SmallPill(
                        label:
                            '${match.targetAttributeCount} → ${match.sourceAttributeCount} attr.'
                            '${delta > 0 ? ' (+$delta)' : ''}',
                        background: delta > 0
                            ? Colors.teal.withValues(alpha: 0.14)
                            : colors.surfaceContainerHighest,
                        foreground: delta > 0
                            ? Colors.teal.shade700
                            : colors.onSurfaceVariant,
                      ),
                      for (final reason in match.matchReasons.take(3))
                        _SmallPill(
                          label: reason,
                          background: colors.surfaceContainerHighest,
                          foreground: colors.onSurfaceVariant,
                        ),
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

  Widget _buildPreviewAndOptionsPane(
    ThemeData theme,
    ColorScheme colors,
    SimilarObjectMatch match,
    TargetObjectReplacePreview preview,
  ) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          // En-tête source -> cible
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  '${match.candidateObject.name} (${match.candidateObject.technicalName})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Source : ${match.sourceLabel} · Score ${match.similarityScore.round()}% '
                  '(identité ${match.identityScore.round()}% · structure ${match.structureScore.round()}%'
                  '${match.semanticScore > 0 ? ' · sémantique ${match.semanticScore.round()}%' : ''})',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          // Stratégie Remplacer vs Fusion 3-voies
          SegmentedButton<FeatureObjectSyncResolution>(
            key: const ValueKey('replace-similar-resolution-segmented'),
            segments: const <ButtonSegment<FeatureObjectSyncResolution>>[
              ButtonSegment<FeatureObjectSyncResolution>(
                value: FeatureObjectSyncResolution.overwriteFromSource,
                icon: Icon(Icons.swap_horiz_rounded, size: 16),
                label: Text('Remplacer le contenu'),
              ),
              ButtonSegment<FeatureObjectSyncResolution>(
                value: FeatureObjectSyncResolution.smartMerge,
                icon: Icon(Icons.merge_rounded, size: 16),
                label: Text('Fusionner en 3-voies'),
              ),
            ],
            selected: <FeatureObjectSyncResolution>{_resolution},
            onSelectionChanged: _submitting
                ? null
                : (sel) => setState(() => _resolution = sel.first),
          ),

          // Options de fidélité & synchronisation
          Column(
            children: [
              CheckboxListTile(
                key: const ValueKey('replace-similar-adopt-identity'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'Adopter le nom technique et le libellé de la source '
                  '(${widget.targetObject.technicalName} → ${match.candidateObject.technicalName})',
                ),
                subtitle: const Text(
                  'L’identifiant interne Spec (id) reste inchangé : aucune RG ni relation entrante n’est cassée.',
                ),
                value: _adoptSourceIdentity,
                onChanged: _submitting
                    ? null
                    : (v) => setState(() => _adoptSourceIdentity = v ?? false),
              ),
              CheckboxListTile(
                key: const ValueKey('replace-similar-preserve-notes'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Conserver les alias et invariants de la description Spec',
                ),
                value: _preserveSpecDescriptionNotes,
                onChanged: _submitting
                    ? null
                    : (v) => setState(
                        () => _preserveSpecDescriptionNotes = v ?? true,
                      ),
              ),
              if (match.designBusinessRulesCount > 0)
                CheckboxListTile(
                  key: const ValueKey('replace-similar-import-design-rules'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Importer les ${match.designBusinessRulesCount} règle(s) de gestion (RG) du contrat Design',
                  ),
                  value: _importDesignRules,
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _importDesignRules = v ?? false),
                ),
              if (match.sourceKind == SimilarObjectSourceKind.designDomain &&
                  match.designMissingSpecOrigin)
                CheckboxListTile(
                  key: const ValueKey('replace-similar-sync-spec-origin'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Relier SpecOriginBaseline côté Design (suivi de dérive Spec ↔ Design)',
                  ),
                  value: _syncDesignSpecOrigin,
                  onChanged: _submitting
                      ? null
                      : (v) =>
                            setState(() => _syncDesignSpecOrigin = v ?? true),
                ),
            ],
          ),

          // Propagation aux autres Features partageant cet objet
          if (preview.sharedFeatureTargets.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    'Propager aussi aux autres Features partageant cet objet (${preview.sharedFeatureTargets.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final shared in preview.sharedFeatureTargets)
                        FilterChip(
                          key: ValueKey(
                            'replace-similar-propagate-${shared.featureId}',
                          ),
                          visualDensity: VisualDensity.compact,
                          label: Text(shared.featureLabel),
                          selected: _selectedPropagateFeatureIds.contains(
                            shared.featureId,
                          ),
                          onSelected: _submitting
                              ? null
                              : (sel) => setState(() {
                                  if (sel) {
                                    _selectedPropagateFeatureIds.add(
                                      shared.featureId,
                                    );
                                  } else {
                                    _selectedPropagateFeatureIds.remove(
                                      shared.featureId,
                                    );
                                  }
                                }),
                        ),
                    ],
                  ),
                ],
              ),
            ),

          // Sous-objets référencés (`ref` / `relations`) avec anti-doublon
          if (match.relatedSubObjects.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(
                    'Sous-objets référencés (${match.relatedSubObjects.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final sub in match.relatedSubObjects)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${sub.sourceObject.name} (${sub.sourceObject.technicalName})',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                sub.hasExistingMatch
                                    ? 'Similaire existant : ${sub.existingSimilarTargetObject!.technicalName} (${sub.existingMatchScore.round()}%)'
                                    : 'Absent de la Feature (${sub.sourceObject.totalAttributeCount} attr.)',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: sub.hasExistingMatch
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<SubObjectResolutionAction>(
                          key: ValueKey(
                            'replace-similar-sub-${sub.sourceCandidateKey}',
                          ),
                          isDense: true,
                          value:
                              _subObjectActions[sub.sourceCandidateKey] ??
                              sub.defaultAction,
                          items: <DropdownMenuItem<SubObjectResolutionAction>>[
                            if (sub.hasExistingMatch) ...const [
                              DropdownMenuItem(
                                value: SubObjectResolutionAction
                                    .cascadeReplaceExisting,
                                child: Text('Remplacer en cascade'),
                              ),
                              DropdownMenuItem(
                                value:
                                    SubObjectResolutionAction.rewireExisting,
                                child: Text('Recâbler sur l’existant'),
                              ),
                            ],
                            const DropdownMenuItem(
                              value: SubObjectResolutionAction.importNew,
                              child: Text('Importer (nouveau)'),
                            ),
                            const DropdownMenuItem(
                              value: SubObjectResolutionAction.ignore,
                              child: Text('Ignorer'),
                            ),
                          ],
                          onChanged: _submitting
                              ? null
                              : (v) {
                                  if (v == null) return;
                                  setState(
                                    () => _subObjectActions[
                                            sub.sourceCandidateKey] =
                                        v,
                                  );
                                },
                        ),
                      ],
                    ),
                ],
              ),
            ),

          // Aperçu diff des attributs (+ / ~ / -)
          Container(
            key: const ValueKey('replace-similar-diff-preview'),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  'Aperçu des attributs racine '
                  '(${preview.beforeObject.attributes.length} → ${preview.afterObject.attributes.length})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _SmallPill(
                      label: '+${preview.addedAttributes.length} ajouté(s)',
                      background: Colors.green.withValues(alpha: 0.14),
                      foreground: Colors.green.shade700,
                    ),
                    _SmallPill(
                      label: '~${preview.updatedAttributes.length} modifié(s)',
                      background: Colors.amber.withValues(alpha: 0.16),
                      foreground: Colors.amber.shade900,
                    ),
                    _SmallPill(
                      label: '-${preview.removedAttributes.length} supprimé(s)',
                      background: Colors.red.withValues(alpha: 0.13),
                      foreground: Colors.red.shade700,
                    ),
                    if (preview.unresolvedExternalRefCount > 0)
                      _SmallPill(
                        label:
                            '${preview.unresolvedExternalRefCount} réf. externe(s) convertie(s) en ID',
                        background: colors.surfaceContainerHighest,
                        foreground: colors.onSurfaceVariant,
                      ),
                  ],
                ),
                if (preview.addedAttributes.isNotEmpty)
                  Text(
                    '+ ${preview.addedAttributes.take(10).join(', ')}'
                    '${preview.addedAttributes.length > 10 ? '…' : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.green.shade700,
                      fontFamily: 'monospace',
                    ),
                  ),
                if (preview.updatedAttributes.isNotEmpty)
                  Text(
                    '~ ${preview.updatedAttributes.take(10).join(', ')}'
                    '${preview.updatedAttributes.length > 10 ? '…' : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.amber.shade900,
                      fontFamily: 'monospace',
                    ),
                  ),
                if (preview.removedAttributes.isNotEmpty)
                  Text(
                    '- ${preview.removedAttributes.take(10).join(', ')}'
                    '${preview.removedAttributes.length > 10 ? '…' : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.red.shade700,
                      fontFamily: 'monospace',
                    ),
                  ),
                if (preview.localImpactedWarnings.isNotEmpty) ...[
                  const Divider(height: 8),
                  for (final w in preview.localImpactedWarnings.take(4))
                    Text(
                      '⚠ $w',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallPill extends StatelessWidget {
  const _SmallPill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: foreground,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
