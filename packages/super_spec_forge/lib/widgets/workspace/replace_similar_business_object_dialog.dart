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
import '../wizard_dialog_widgets.dart';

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
  final Set<SimilarObjectSourceKind> _enabledSources =
      <SimilarObjectSourceKind>{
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
          final allProjects = await widget.controller
              .loadAllWorkspaceProjects();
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
    return _matches.where((m) => m.matchKey == _selectedMatchKey).firstOrNull;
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
    if (_project == null) return const SizedBox.shrink();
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
    final isMerge = _resolution == FeatureObjectSyncResolution.smartMerge;
    final target = widget.targetObject;

    return WizardDialog(
      key: const ValueKey('replace-similar-business-object-dialog'),
      icon: Icons.auto_fix_high_rounded,
      title: 'Par quoi le remplacer ?',
      subtitle:
          '${target.name} (${target.technicalName}) · '
          '${_count(target.totalAttributeCount, 'attribut', 'attributs')}',
      closeKey: const ValueKey('replace-similar-cancel-btn'),
      closeTooltip: 'Fermer sans remplacer',
      onClose: _submitting ? null : () => Navigator.of(context).pop(),
      bodyBuilder: (context, wide) {
        final colors = Theme.of(context).colorScheme;
        final detail = selected == null || preview == null
            ? WizardEmptyState(
                icon: Icons.touch_app_outlined,
                title: selected == null
                    ? 'Avant / après'
                    : 'Aperçu indisponible',
                message: selected == null
                    ? 'Choisissez un objet pour voir ce qui change.'
                    : 'Cet objet ne peut pas être évalué. Essayez-en un autre.',
              )
            : _buildDetail(context, selected, preview);
        final edge = BorderSide(color: colors.outlineVariant);
        final side = Material(
          color: colors.surfaceContainerLow,
          shape: wide ? Border(left: edge) : Border(top: edge),
          child: detail,
        );
        return Flex(
          direction: wide ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _buildMatches(context, selected)),
            Expanded(child: side),
          ],
        );
      },
      footer: WizardFooter(
        error: _errorMessage,
        message: _loadingAsyncEnrichment
            ? 'Recherche dans les autres projets…'
            : 'Les règles et relations qui utilisent cet objet restent liées.',
        actions: [
          FilledButton.icon(
            key: const ValueKey('replace-similar-apply-btn'),
            onPressed: _submitting || request == null || preview == null
                ? null
                : () => _submit(request),
            icon: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    isMerge ? Icons.merge_rounded : Icons.swap_horiz_rounded,
                    size: 18,
                  ),
            label: Text(isMerge ? 'Fusionner' : 'Remplacer'),
          ),
        ],
      ),
    );
  }

  static String _count(int count, String one, String many) =>
      '$count ${count <= 1 ? one : many}';

  // ---------------------------------------------------------------------------
  // Objets similaires
  // ---------------------------------------------------------------------------

  Widget _buildMatches(BuildContext context, SimilarObjectMatch? selected) {
    final matches = _filteredMatches;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              TextField(
                key: const ValueKey('replace-similar-search-field'),
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  hintText: 'Rechercher un objet ou un attribut',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _searchCtrl.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(_searchCtrl.clear),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final kind in SimilarObjectSourceKind.values)
                    FilterChip(
                      key: ValueKey('replace-similar-source-${kind.name}'),
                      visualDensity: VisualDensity.compact,
                      label: Text(switch (kind) {
                        SimilarObjectSourceKind.designDomain => 'Domaines',
                        SimilarObjectSourceKind.siblingFeature =>
                          'Autres features',
                        SimilarObjectSourceKind.otherProject =>
                          'Autres projets',
                      }),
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
                  if (_enabledSources.contains(
                    SimilarObjectSourceKind.designDomain,
                  ))
                    FilterChip(
                      key: const ValueKey('replace-similar-include-dtos'),
                      visualDensity: VisualDensity.compact,
                      label: const Text('Avec les DTO et messages'),
                      selected: _includeDtos,
                      onSelected: _submitting
                          ? null
                          : (value) {
                              _includeDtos = value;
                              _reloadForFilterChange();
                            },
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: matches.isEmpty
              ? WizardEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Aucun objet similaire',
                  message: _loadingAsyncEnrichment
                      ? 'La recherche continue dans les autres projets.'
                      : 'Essayez un autre mot ou élargissez les sources.',
                )
              : ListView.separated(
                  key: const ValueKey('replace-similar-matches-list'),
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
                  itemCount: matches.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) => _MatchCard(
                    key: ValueKey(
                      'replace-similar-candidate-${matches[index].matchKey}',
                    ),
                    match: matches[index],
                    isSelected: matches[index].matchKey == selected?.matchKey,
                    onTap: _submitting
                        ? null
                        : () => setState(() => _selectMatch(matches[index])),
                  ),
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Avant / après
  // ---------------------------------------------------------------------------

  Widget _sectionTitle(BuildContext context, String text) => Text(
    text,
    style: Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontWeight: FontWeight.w700),
  );

  Widget _buildDetail(
    BuildContext context,
    SimilarObjectMatch match,
    TargetObjectReplacePreview preview,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isMerge = _resolution == FeatureObjectSyncResolution.smartMerge;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              SegmentedButton<FeatureObjectSyncResolution>(
                key: const ValueKey('replace-similar-resolution-segmented'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: FeatureObjectSyncResolution.overwriteFromSource,
                    label: Text('Remplacer'),
                  ),
                  ButtonSegment(
                    value: FeatureObjectSyncResolution.smartMerge,
                    label: Text('Fusionner'),
                  ),
                ],
                selected: {_resolution},
                onSelectionChanged: _submitting
                    ? null
                    : (selection) =>
                          setState(() => _resolution = selection.single),
              ),
              Text(
                isMerge
                    ? 'Reprend la source et garde ce que vous avez ajouté.'
                    : 'Reprend la source telle quelle.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          _buildDiff(context, preview),
          SwitchListTile(
            key: const ValueKey('replace-similar-adopt-identity'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Reprendre aussi le nom de la source'),
            subtitle: Text(
              '${widget.targetObject.technicalName} → '
              '${match.candidateObject.technicalName}',
            ),
            value: _adoptSourceIdentity,
            onChanged: _submitting
                ? null
                : (value) => setState(() => _adoptSourceIdentity = value),
          ),
          if (preview.sharedFeatureTargets.isNotEmpty)
            _buildPropagation(context, preview.sharedFeatureTargets),
          _buildAdvanced(context, match, preview),
        ],
      ),
    );
  }

  Widget _buildDiff(BuildContext context, TargetObjectReplacePreview preview) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final groups = [
      (preview.addedAttributes, 'ajouté', 'ajoutés', colors.primary),
      (preview.updatedAttributes, 'modifié', 'modifiés', colors.tertiary),
      (preview.removedAttributes, 'retiré', 'retirés', colors.error),
    ];
    final warnings = preview.localImpactedWarnings;
    const maxNames = 10;
    const maxWarnings = 4;
    return Column(
      key: const ValueKey('replace-similar-diff-preview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        _sectionTitle(
          context,
          'Attributs : ${preview.beforeObject.attributes.length} avant, '
          '${preview.afterObject.attributes.length} après',
        ),
        Row(
          spacing: 10,
          children: [
            for (final (names, one, many, color) in groups)
              Expanded(
                child: WizardMetric(
                  value: names.length,
                  label: names.length <= 1 ? one : many,
                  color: names.isEmpty ? colors.outline : color,
                ),
              ),
          ],
        ),
        for (final (names, one, many, color) in groups)
          if (names.isNotEmpty)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${names.length == 1 ? one : many} : ',
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: names.take(maxNames).join(', ')),
                  if (names.length > maxNames)
                    TextSpan(text: ' et ${names.length - maxNames} de plus'),
                ],
              ),
              style: theme.textTheme.bodySmall,
            ),
        if (preview.unresolvedExternalRefCount > 0)
          Text(
            _count(
              preview.unresolvedExternalRefCount,
              'référence sera convertie en identifiant.',
              'références seront converties en identifiants.',
            ),
            style: theme.textTheme.bodySmall,
          ),
        if (warnings.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.errorContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  'À vérifier ensuite',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onErrorContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final warning in [
                  ...warnings.take(maxWarnings),
                  if (warnings.length > maxWarnings)
                    'Et ${warnings.length - maxWarnings} de plus.',
                ])
                  Text(
                    warning,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPropagation(
    BuildContext context,
    List<SharedFeatureObjectTarget> targets,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      _sectionTitle(context, 'Changer aussi dans ces features'),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final target in targets)
            FilterChip(
              key: ValueKey('replace-similar-propagate-${target.featureId}'),
              visualDensity: VisualDensity.compact,
              label: Text(target.featureLabel),
              selected: _selectedPropagateFeatureIds.contains(target.featureId),
              onSelected: _submitting
                  ? null
                  : (selected) => setState(() {
                      if (selected) {
                        _selectedPropagateFeatureIds.add(target.featureId);
                      } else {
                        _selectedPropagateFeatureIds.remove(target.featureId);
                      }
                    }),
            ),
        ],
      ),
    ],
  );

  /// Réglages rarement changés ; leur effet se lit sans les déplier.
  Widget _buildAdvanced(
    BuildContext context,
    SimilarObjectMatch match,
    TargetObjectReplacePreview preview,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final effects = [
      if (preview.designRulesToImportCount > 0)
        _count(
          preview.designRulesToImportCount,
          'règle importée',
          'règles importées',
        ),
      if (preview.subObjectsToImportCount > 0)
        _count(
          preview.subObjectsToImportCount,
          'sous-objet ajouté',
          'sous-objets ajoutés',
        ),
      if (preview.subObjectsToCascadeCount > 0)
        _count(
          preview.subObjectsToCascadeCount,
          'sous-objet remplacé',
          'sous-objets remplacés',
        ),
      if (preview.subObjectsToRewireCount > 0)
        _count(
          preview.subObjectsToRewireCount,
          'sous-objet conservé',
          'sous-objets conservés',
        ),
    ];
    return Material(
      color: colors.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ExpansionTile(
        key: const ValueKey('replace-similar-advanced'),
        shape: const Border(),
        title: _sectionTitle(context, 'Options avancées'),
        subtitle: effects.isEmpty ? null : Text(effects.join(', ')),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          SwitchListTile(
            key: const ValueKey('replace-similar-preserve-notes'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Garder les alias et invariants décrits'),
            value: _preserveSpecDescriptionNotes,
            onChanged: _submitting
                ? null
                : (value) =>
                      setState(() => _preserveSpecDescriptionNotes = value),
          ),
          if (match.designBusinessRulesCount > 0)
            SwitchListTile(
              key: const ValueKey('replace-similar-import-design-rules'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Importer les règles de gestion du domaine '
                '(${match.designBusinessRulesCount})',
              ),
              value: _importDesignRules,
              onChanged: _submitting
                  ? null
                  : (value) => setState(() => _importDesignRules = value),
            ),
          if (match.sourceKind == SimilarObjectSourceKind.designDomain &&
              match.designMissingSpecOrigin)
            SwitchListTile(
              key: const ValueKey('replace-similar-sync-spec-origin'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Suivre les écarts avec le domaine'),
              subtitle: const Text(
                'Relie l’objet du domaine à cette spécification.',
              ),
              value: _syncDesignSpecOrigin,
              onChanged: _submitting
                  ? null
                  : (value) => setState(() => _syncDesignSpecOrigin = value),
            ),
          for (final sub in match.relatedSubObjects)
            _buildSubObject(context, sub),
        ],
      ),
    );
  }

  Widget _buildSubObject(BuildContext context, RelatedSubObjectMatch sub) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${sub.sourceObject.name} (${sub.sourceObject.technicalName})',
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  sub.hasExistingMatch
                      ? 'Ressemble à ${sub.existingSimilarTargetObject!.technicalName} '
                            '(${sub.existingMatchScore.round()} %)'
                      : 'Absent de votre feature',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: DropdownButton<SubObjectResolutionAction>(
              key: ValueKey('replace-similar-sub-${sub.sourceCandidateKey}'),
              isDense: true,
              isExpanded: true,
              value:
                  _subObjectActions[sub.sourceCandidateKey] ??
                  sub.defaultAction,
              items: [
                if (sub.hasExistingMatch) ...const [
                  DropdownMenuItem(
                    value: SubObjectResolutionAction.cascadeReplaceExisting,
                    child: Text('Le remplacer aussi'),
                  ),
                  DropdownMenuItem(
                    value: SubObjectResolutionAction.rewireExisting,
                    child: Text('Garder l’existant'),
                  ),
                ],
                const DropdownMenuItem(
                  value: SubObjectResolutionAction.importNew,
                  child: Text('Ajouter'),
                ),
                const DropdownMenuItem(
                  value: SubObjectResolutionAction.ignore,
                  child: Text('Ignorer'),
                ),
              ],
              onChanged: _submitting
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(
                        () => _subObjectActions[sub.sourceCandidateKey] = value,
                      );
                    },
            ),
          ),
        ],
      ),
    );
  }
}

/// Objet proposé, avec sa ressemblance en jauge.
class _MatchCard extends StatelessWidget {
  const _MatchCard({
    required this.match,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final SimilarObjectMatch match;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final object = match.candidateObject;
    final score = match.similarityScore.round();
    final scoreColor = score >= 70
        ? (isDark ? Colors.green.shade300 : Colors.green.shade700)
        : score >= 40
        ? (isDark ? Colors.amber.shade300 : Colors.amber.shade900)
        : colors.outline;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Semantics(
      button: true,
      selected: isSelected,
      child: WizardCard(
        isSelected: isSelected,
        onTap: onTap,
        child: Row(
          spacing: 14,
          children: [
            Tooltip(
              message: [
                'Ressemblance : $score %',
                'Nom ${match.identityScore.round()} %',
                'Structure ${match.structureScore.round()} %',
                if (match.semanticScore > 0)
                  'Sens ${match.semanticScore.round()} %',
              ].join('\n'),
              child: SizedBox.square(
                dimension: 48,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: score.clamp(0, 100) / 100,
                      color: scoreColor,
                      backgroundColor: colors.surfaceContainerHighest,
                    ),
                    Center(
                      child: Text(
                        '$score',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scoreColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    object.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${object.technicalName} · '
                    '${match.sourceAttributeCount} '
                    '${match.sourceAttributeCount <= 1 ? 'attribut' : 'attributs'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                  Text(
                    match.sourceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                  if (match.matchReasons.isNotEmpty)
                    Text(
                      match.matchReasons.take(2).join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted?.copyWith(fontStyle: FontStyle.italic),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
