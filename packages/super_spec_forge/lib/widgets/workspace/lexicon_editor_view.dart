/// Atelier structuré de l'étape 2 (et référentiel transverse de niveau projet) : Lexique métier / Ubiquitous Language ([LexiconEditorView]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/company_glossary.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../models/spec_initiative.dart';
import '../../models/spec_lexicon.dart';
import '../../services/lexicon_usage_analyzer.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_chat_focus.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_forge_prism_scope.dart';
import '../spec_anomaly_dialog.dart';
import 'lexicon_usage_widgets.dart';
import 'spec_forge_notions_help_dialog.dart';

/// Vue structurée et éditable du lexique métier ([SpecLexicon]).
class LexiconEditorView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  ///
  /// Lorsque [initialOnlyActiveFeature] vaut `true` (cas de l'étape Lexique du
  /// wizard de spécification), le filtre limitant l'affichage aux termes utiles
  /// dans la feature active est activé par défaut tout en restant modifiable.
  const LexiconEditorView({
    required this.controller,
    this.initialOnlyActiveFeature = false,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Active par défaut le filtre sur les termes utilisés dans la feature active.
  final bool initialOnlyActiveFeature;

  @override
  State<LexiconEditorView> createState() => _LexiconEditorViewState();
}

enum _LexiconCompanyFilter { all, inCompany, absent }

class _LexiconEditorViewState extends State<LexiconEditorView> {
  String _search = '';
  _LexiconCompanyFilter _companyFilter = _LexiconCompanyFilter.all;
  bool _onlyAiTurnChanges = false;
  bool _onlyPendingModeration = false;
  late bool _onlyActiveFeature = widget.initialOnlyActiveFeature;
  List<SpecForgeProject> _workspaceProjects = const <SpecForgeProject>[];
  bool _loadingWorkspaceProjects = false;
  int _projectsLoadGeneration = 0;
  String _lastRecentProjectsSignature = '';

  // Caches hors build() pour éviter tout recalcul synchrone sur recherche/filtre/rebuild.
  SpecForgeProject? _cachedUsageProject;
  CompanyGlossary? _cachedUsageGlossary;
  List<SpecForgeProject> _cachedUsageWorkspaceProjects =
      const <SpecForgeProject>[];
  LexiconUsageSummary _usageSummary = LexiconUsageSummary.empty;
  bool _usageIsActiveFeatureOnly = false;
  bool _analyzingUsage = false;
  int _usageComputeGeneration = 0;

  SpecLexicon? _cachedMatchesLexicon;
  CompanyGlossary? _cachedMatchesGlossary;
  Map<LexiconTerm, CompanyGlossaryMatch?> _matchesByTerm =
      const <LexiconTerm, CompanyGlossaryMatch?>{};

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _initWorkspaceProjects();
  }

  @override
  void didUpdateWidget(LexiconEditorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialOnlyActiveFeature != widget.initialOnlyActiveFeature) {
      _onlyActiveFeature = widget.initialOnlyActiveFeature;
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _lastRecentProjectsSignature = '';
      _refreshWorkspaceProjects();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  String _computeRecentProjectsSignature() {
    final recents = widget.controller.recentProjects;
    if (recents.isEmpty) return '';
    final sb = StringBuffer();
    for (final s in recents) {
      sb
        ..write(s.id)
        ..write(':')
        ..write(s.updatedAt.microsecondsSinceEpoch)
        ..write(';');
    }
    return sb.toString();
  }

  void _initWorkspaceProjects() {
    final cached = widget.controller.cachedWorkspaceProjects;
    _workspaceProjects = cached;
    _lastRecentProjectsSignature = _computeRecentProjectsSignature();
    final needsLoad = widget.controller.recentProjects.length > cached.length;
    _loadingWorkspaceProjects = needsLoad;
    if (needsLoad) {
      unawaited(_fetchWorkspaceProjects());
    }
  }

  void _onControllerChanged() {
    _refreshWorkspaceProjects();
  }

  Future<void> _refreshWorkspaceProjects() async {
    final cached = widget.controller.cachedWorkspaceProjects;
    final signature = _computeRecentProjectsSignature();
    final needsLoad =
        widget.controller.recentProjects.length > cached.length ||
        signature != _lastRecentProjectsSignature;
    if (mounted &&
        (!listEquals(_workspaceProjects, cached) ||
            _loadingWorkspaceProjects != needsLoad)) {
      setState(() {
        _workspaceProjects = cached;
        _loadingWorkspaceProjects = needsLoad;
      });
    }
    if (!needsLoad) return;
    _lastRecentProjectsSignature = signature;
    await _fetchWorkspaceProjects();
  }

  Future<void> _fetchWorkspaceProjects() async {
    final gen = ++_projectsLoadGeneration;
    final loaded = await widget.controller.loadAllWorkspaceProjects();
    if (!mounted || gen != _projectsLoadGeneration) return;
    if (!listEquals(_workspaceProjects, loaded) || _loadingWorkspaceProjects) {
      setState(() {
        _workspaceProjects = loaded;
        _loadingWorkspaceProjects = false;
      });
    }
  }

  static List<SpecForgeProject> _dedupeWorkspaceProjects(
    SpecForgeProject activeProject,
    List<SpecForgeProject> primary,
    List<SpecForgeProject> secondary,
  ) {
    final byId = <String, SpecForgeProject>{activeProject.id: activeProject};
    for (final p in primary) {
      byId.putIfAbsent(p.id, () => p);
    }
    for (final p in secondary) {
      byId.putIfAbsent(p.id, () => p);
    }
    return byId.values.toList(growable: false);
  }

  static bool _sameInitiativeRefs(
    List<SpecInitiative> a,
    List<SpecInitiative> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  static bool _sameProjectRefs(
    List<SpecForgeProject> a,
    List<SpecForgeProject> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  Map<LexiconTerm, CompanyGlossaryMatch?> _resolveMatchesByTerm(
    SpecLexicon lexicon,
    CompanyGlossary glossary,
  ) {
    if (identical(_cachedMatchesLexicon, lexicon) &&
        identical(_cachedMatchesGlossary, glossary)) {
      return _matchesByTerm;
    }
    _cachedMatchesLexicon = lexicon;
    _cachedMatchesGlossary = glossary;
    _matchesByTerm = <LexiconTerm, CompanyGlossaryMatch?>{
      for (final t in lexicon.terms) t: glossary.matchLexiconTerm(t),
    };
    return _matchesByTerm;
  }

  LexiconUsageSummary _resolveUsageSummary(
    SpecForgeProject project,
    CompanyGlossary glossary,
  ) {
    final deduped = _dedupeWorkspaceProjects(
      project,
      _workspaceProjects,
      widget.controller.cachedWorkspaceProjects,
    );
    if (identical(_cachedUsageProject, project) &&
        identical(_cachedUsageGlossary, glossary) &&
        _sameProjectRefs(_cachedUsageWorkspaceProjects, deduped)) {
      return _usageSummary;
    }

    final previousProject = _cachedUsageProject;
    final previousGlossary = _cachedUsageGlossary;
    final previousWorkspaceProjects = _cachedUsageWorkspaceProjects;
    _cachedUsageProject = project;
    _cachedUsageGlossary = glossary;
    _cachedUsageWorkspaceProjects = deduped;

    // Si seul activeFeatureId a changé et qu'une synthèse complète est déjà en
    // cache pour le même contenu projet + workspace + glossaire, réutilisation O(1).
    final sameProjectContent =
        previousProject != null &&
        previousProject.id == project.id &&
        previousProject.name == project.name &&
        identical(previousProject.lexicon, project.lexicon) &&
        _sameInitiativeRefs(previousProject.initiatives, project.initiatives);
    final sameOtherWorkspaceProjects =
        previousWorkspaceProjects.length == deduped.length &&
        deduped.every(
          (p) =>
              p.id == project.id ||
              previousWorkspaceProjects.any((prev) => identical(prev, p)),
        );
    if (sameProjectContent &&
        sameOtherWorkspaceProjects &&
        identical(previousGlossary, glossary) &&
        !_usageIsActiveFeatureOnly &&
        !_analyzingUsage) {
      return _usageSummary;
    }

    final totalFeatures = deduped.fold<int>(
      0,
      (sum, p) => sum + p.totalFeatureCount,
    );
    final workload = project.lexicon.terms.length * totalFeatures;

    if (workload <= LexiconUsageAnalyzer.isolateWorkloadThreshold) {
      _usageComputeGeneration++;
      _analyzingUsage = false;
      _usageIsActiveFeatureOnly = false;
      _usageSummary = LexiconUsageAnalyzer.analyzeProjectLexicon(
        activeProject: project,
        workspaceProjects: deduped,
        companyGlossary: glossary,
      );
      return _usageSummary;
    }

    // Phase 1 instantanée : si on change de projet/feature/lexique, calcule
    // immédiatement la seule feature active (~quelques ms) pour débloquer
    // le filtre « Utiles dans FEAT-xx » dès la première frame.
    if (!sameProjectContent ||
        _usageIsActiveFeatureOnly ||
        _usageSummary.isEmpty) {
      _usageSummary = LexiconUsageAnalyzer.analyzeProjectLexiconForActiveFeature(
        activeProject: project,
        companyGlossary: glossary,
      );
      _usageIsActiveFeatureOnly = true;
    }

    // Phase 2 asynchrone en Isolate : analyse complète multi-features & workspace.
    final gen = ++_usageComputeGeneration;
    _analyzingUsage = true;
    unawaited(
      LexiconUsageAnalyzer.analyzeProjectLexiconAsync(
        activeProject: project,
        workspaceProjects: deduped,
        companyGlossary: glossary,
      ).then((fullSummary) {
        if (!mounted || gen != _usageComputeGeneration) return;
        setState(() {
          _usageSummary = fullSummary;
          _usageIsActiveFeatureOnly = false;
          _analyzingUsage = false;
        });
      }),
    );

    return _usageSummary;
  }

  /// Nombre maximal de termes au-delà duquel la liste bascule en rendu
  /// virtualisé (`CustomScrollView` + `SliverList.builder`).
  static const int _virtualizationThreshold = 20;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final project = widget.controller.project;
        if (project == null) return const SizedBox.shrink();
        final lexicon = project.lexicon;
        final glossary = widget.controller.companyGlossary;
        final aiTurnChanges = widget.controller.lexiconAiTurnChanges;
        final effectiveOnlyAiTurnChanges =
            _onlyAiTurnChanges && aiTurnChanges.touchedTermsCount > 0;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final prism = SpecForgePrismScope.of(context);
        final usageSummary = _resolveUsageSummary(project, glossary);
        final matchesByTerm = _resolveMatchesByTerm(lexicon, glossary);
        final activeFeature = project.activeFeature;
        final featureShortLabel = activeFeature.code.trim().isNotEmpty
            ? activeFeature.code.trim()
            : activeFeature.name;
        final activeFeatureTermIds = <String>{
          for (final t in lexicon.terms)
            if (usageSummary
                .usageForTerm(t.id, termLabel: t.term)
                .isUsedInFeature(
                  projectId: project.id,
                  featureId: activeFeature.id,
                ))
              t.id,
        };
        final scopedTerms = _onlyActiveFeature
            ? <LexiconTerm>[
                for (final t in lexicon.terms)
                  if (activeFeatureTermIds.contains(t.id)) t,
              ]
            : lexicon.terms;
        final inCompanyCount = scopedTerms
            .where((t) => matchesByTerm[t] != null)
            .length;
        final absentCount = scopedTerms.length - inCompanyCount;
        final hiddenAiTermsCount = _onlyActiveFeature
            ? aiTurnChanges.termChanges.keys
                  .where((id) => !activeFeatureTermIds.contains(id))
                  .length
            : 0;

        final query = _search.trim().toLowerCase();
        final hasPendingLexiconMod =
            project.reverseSpecModeration.pendingCountForKinds(const {
              ReverseSpecArtifactKind.lexiconTerm,
            }) >
            0;
        final effectiveOnlyPendingMod =
            _onlyPendingModeration && hasPendingLexiconMod;
        final filteredTerms = scopedTerms.where((t) {
          if (effectiveOnlyPendingMod &&
              !project.reverseSpecModeration.hasPendingFor(
                ReverseSpecArtifactKind.lexiconTerm,
                t.id,
              )) {
            return false;
          }
          if (effectiveOnlyAiTurnChanges &&
              aiTurnChanges.changeForTerm(t.id) == null) {
            return false;
          }
          final match = matchesByTerm[t];
          if (_companyFilter == _LexiconCompanyFilter.inCompany &&
              match == null) {
            return false;
          }
          if (_companyFilter == _LexiconCompanyFilter.absent && match != null) {
            return false;
          }
          if (query.isEmpty) return true;
          return t.term.toLowerCase().contains(query) ||
              t.codeTerm.toLowerCase().contains(query) ||
              t.kind.label.toLowerCase().contains(query) ||
              t.definition.toLowerCase().contains(query) ||
              t.domain.toLowerCase().contains(query) ||
              t.synonyms.any((s) => s.toLowerCase().contains(query)) ||
              (match?.term.term.toLowerCase().contains(query) ?? false);
        }).toList();

        final headerColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        if (project.reverseSpecModeration
            .entriesForKinds(const {ReverseSpecArtifactKind.lexiconTerm})
            .isNotEmpty) ...[
          ReverseSpecModerationBanner(
            registry: project.reverseSpecModeration,
            kinds: const {ReverseSpecArtifactKind.lexiconTerm},
            onlyPendingFilter: effectiveOnlyPendingMod,
            onToggleOnlyPending: (v) =>
                setState(() => _onlyPendingModeration = v),
            onApproveAll: () =>
                widget.controller.approveAllReverseSpecArtifacts(const {
                  ReverseSpecArtifactKind.lexiconTerm,
                }),
            onClearApproved: () =>
                widget.controller.clearApprovedReverseSpecArtifacts(const {
                  ReverseSpecArtifactKind.lexiconTerm,
                }),
            onOpenAuditReport: project.reverseSpecAuditReport == null
                ? null
                : () => showReverseSpecAuditReportDialog(
                    context,
                    project.reverseSpecAuditReport!,
                  ),
            onRestoreDeleted: (entry) =>
                restoreDeletedArtifact(context, widget.controller, entry),
            onConfirmDeleted: (entry) =>
                confirmDeletedArtifact(widget.controller, entry),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _onlyActiveFeature
                      ? 'Lexique métier (${scopedTerms.length} / ${lexicon.terms.length})'
                      : 'Lexique métier (${lexicon.terms.length})',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Vocabulaire canonique partagé entre cadrage, cahier d’exigence, objets et règles.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const SpecForgeNotionsHelpButton(
                  stage: SpecForgeStage.lexicon,
                ),
                if (SpecForgePrismScope.of(context).canEdit) ...[
                  OutlinedButton.icon(
                    key: const ValueKey('spec-lexicon-import-company-glossary'),
                    onPressed: () =>
                        _importFromCompanyGlossary(context, project),
                    icon: const Icon(Icons.language_rounded, size: 16),
                    label: const Text('Importer glossaire d’entreprise'),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('spec-lexicon-add-term'),
                    onPressed: () => _editTermDialog(context, project),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Nouveau terme'),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Filtrer un terme, synonyme ou domaine…',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _search = v),
        ),
        if (lexicon.terms.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilterChip(
                key: const ValueKey('spec-lexicon-filter-active-feature'),
                avatar: const Icon(Icons.extension_outlined, size: 15),
                label: Text(
                  'Utiles dans $featureShortLabel (${activeFeatureTermIds.length})',
                ),
                tooltip:
                    'Afficher uniquement les termes utilisés dans la feature en cours (${activeFeature.displayLabel})',
                selected: _onlyActiveFeature,
                onSelected: (selected) =>
                    setState(() => _onlyActiveFeature = selected),
              ),
              FilterChip(
                key: const ValueKey('spec-lexicon-filter-all'),
                label: Text('Tous (${scopedTerms.length})'),
                selected: _companyFilter == _LexiconCompanyFilter.all,
                onSelected: (_) =>
                    setState(() => _companyFilter = _LexiconCompanyFilter.all),
              ),
              FilterChip(
                key: const ValueKey('spec-lexicon-filter-in-company'),
                label: Text('Dans le lexique entreprise ($inCompanyCount)'),
                selected: _companyFilter == _LexiconCompanyFilter.inCompany,
                onSelected: (_) => setState(
                  () => _companyFilter =
                      _companyFilter == _LexiconCompanyFilter.inCompany
                      ? _LexiconCompanyFilter.all
                      : _LexiconCompanyFilter.inCompany,
                ),
              ),
              FilterChip(
                key: const ValueKey('spec-lexicon-filter-absent'),
                label: Text('Absents du lexique entreprise ($absentCount)'),
                selected: _companyFilter == _LexiconCompanyFilter.absent,
                onSelected: (_) => setState(
                  () => _companyFilter =
                      _companyFilter == _LexiconCompanyFilter.absent
                      ? _LexiconCompanyFilter.all
                      : _LexiconCompanyFilter.absent,
                ),
              ),
              if (aiTurnChanges.touchedTermsCount > 0)
                FilterChip(
                  key: const ValueKey('spec-lexicon-filter-ai-turn'),
                  avatar: const Icon(Icons.auto_awesome_rounded, size: 15),
                  label: Text(
                    'Modifiés / ajoutés par l’IA (${aiTurnChanges.touchedTermsCount})',
                  ),
                  selected: effectiveOnlyAiTurnChanges,
                  onSelected: (selected) => setState(
                    () => _onlyAiTurnChanges = selected,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        if (aiTurnChanges.hasChanges) ...[
          _AiTurnChangesBanner(
            changes: aiTurnChanges,
            hiddenByFeatureFilterCount: hiddenAiTermsCount,
            onShowAllTerms: hiddenAiTermsCount > 0
                ? () => setState(() => _onlyActiveFeature = false)
                : null,
            onDismiss: () {
              setState(() => _onlyAiTurnChanges = false);
              widget.controller.clearLexiconAiTurnChanges();
            },
          ),
          const SizedBox(height: 12),
        ],
        if (lexicon.hasContent || !usageSummary.isEmpty) ...[
          LexiconUsageSummaryCard(
            keyPrefix: 'spec-lexicon',
            summary: usageSummary,
            title: 'Projets / Évolutions, features et RG utilisant ce lexique',
            emptyMessage:
                'Aucune feature ni règle de gestion (RG) n’utilise encore les termes de ce lexique.',
            isLoading: _loadingWorkspaceProjects || _analyzingUsage,
            isExpert: prism.infoLevel.isExpert,
          ),
          const SizedBox(height: 14),
        ],
          ],
        );

        Widget buildTermCard(LexiconTerm term) => PrismCardExpertScope(
          toggleKey: ValueKey('prism-card-expert-term-${term.id}'),
          builder: (cardCtx, expertToggle, isLocalExpert) {
            final cardPrism = SpecForgePrismScope.of(cardCtx);
            final cardIsLight = cardPrism.infoLevel.isLight;
            final cardIsExpert = cardPrism.infoLevel.isExpert;
            final glossaryMatch = matchesByTerm[term];
            final aiChange = aiTurnChanges.changeForTerm(term.id);
            final aiPalette = aiChange == null
                ? null
                : _aiTurnPaletteFor(aiChange, colors);
            final modEntry = project.reverseSpecModeration.entryFor(
              ReverseSpecArtifactKind.lexiconTerm,
              term.id,
            );
            final modStyle = moderationCardDecoration(modEntry, colors);
            return Card(
              key: ValueKey('spec-lexicon-term-card-${term.id}'),
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              color: aiPalette?.cardBg ?? modStyle.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color:
                      aiPalette?.cardBorder ??
                      modStyle.cardBorder ??
                      (isLocalExpert
                          ? colors.primary.withValues(alpha: 0.65)
                          : colors.outlineVariant),
                  width: aiPalette != null
                      ? 1.6
                      : (modStyle.cardBorder != null
                            ? modStyle.borderWidth
                            : 1.0),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SpecChatFocusToggle(itemId: term.id),
                              Text(
                                term.term,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              ReverseSpecModerationBadge(
                                entry: modEntry,
                                showQuickApprove: cardPrism.canEdit,
                                onModerate: cardPrism.canEdit
                                    ? (status, {reviewerNote}) => widget
                                          .controller
                                          .moderateReverseSpecArtifact(
                                            kind: ReverseSpecArtifactKind
                                                .lexiconTerm,
                                            artifactId: term.id,
                                            status: status,
                                            reviewerNote: reviewerNote,
                                          )
                                    : null,
                                onDismiss: cardPrism.canEdit
                                    ? () => widget.controller
                                          .dismissReverseSpecArtifact(
                                            kind: ReverseSpecArtifactKind
                                                .lexiconTerm,
                                            artifactId: term.id,
                                          )
                                    : null,
                              ),
                              if (term.kind == LexiconTermKind.action)
                                Chip(
                                  key: ValueKey('spec-lexicon-kind-${term.id}'),
                                  avatar: const Icon(
                                    Icons.bolt_rounded,
                                    size: 14,
                                  ),
                                  label: Text(term.kind.label),
                                  visualDensity: VisualDensity.compact,
                                ),
                              if (term.codeTerm.isNotEmpty)
                                Chip(
                                  key: ValueKey(
                                    'spec-lexicon-code-term-${term.id}',
                                  ),
                                  label: Text(
                                    term.codeTerm,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              if (aiChange != null)
                                _AiTurnChangeBadge(
                                  badgeKey: ValueKey(
                                    'spec-lexicon-ai-change-${term.id}',
                                  ),
                                  kind: aiChange,
                                ),
                              _CompanyGlossaryStatusBadge(
                                term: term,
                                match: glossaryMatch,
                              ),
                              if (term.domain.isNotEmpty)
                                Chip(
                                  label: Text(term.domain),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                        ),
                        expertToggle,
                        IconButton(
                          key: ValueKey('spec-lexicon-promote-${term.id}'),
                          tooltip: glossaryMatch == null
                              ? 'Promouvoir vers le glossaire d’entreprise'
                              : 'Mettre à jour dans le glossaire d’entreprise',
                          icon: const Icon(Icons.publish_rounded, size: 18),
                          onPressed: () async {
                            final res = await widget.controller
                                .promoteLexiconTermToCompanyGlossary(term);
                            if (!context.mounted) return;
                            ScaffoldMessenger.maybeOf(context)
                              ?..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(
                                    res.created
                                        ? '« ${term.term} » ajouté au glossaire d’entreprise.'
                                        : '« ${term.term} » mis à jour dans le glossaire d’entreprise.',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                          },
                        ),
                        if (cardPrism.canEdit) ...[
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _editTermDialog(
                              context,
                              project,
                              existing: term,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                            ),
                            onPressed: () {
                              final next = lexicon.terms
                                  .where((t) => t.id != term.id)
                                  .toList();
                              widget.controller.updateProject(
                                project.copyWith(
                                  lexicon: lexicon.copyWith(terms: next),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                    if (term.definition.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(term.definition),
                    ],
                    if (!cardIsLight && term.synonyms.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Synonymes unifiés :',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          for (final s in term.synonyms)
                            Chip(
                              label: Text(s),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ],
                    if (!cardIsLight && term.examples.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      for (final ex in term.examples)
                        Text(
                          '• $ex',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                    if (cardIsExpert) ...[
                      const SizedBox(height: 10),
                      LexiconTermUsageSection(
                        usage: usageSummary.usageForTerm(
                          term.id,
                          termLabel: term.term,
                        ),
                        keyPrefix: 'spec-lexicon-term',
                        isLight: cardIsLight,
                        isExpert: true,
                      ),
                    ],
                    if (cardIsExpert) ...[
                      const SizedBox(height: 6),
                      Text(
                        'id=${term.id}'
                        '${term.domain.isNotEmpty ? ' · domain=${term.domain}' : ''}'
                        ' · syn=${term.synonyms.length} · ex=${term.examples.length}',
                        key: ValueKey('lexicon-term-expert-meta-${term.id}'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );

        final footerRow = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _StringListCard(
                title: 'Conventions & unités (${lexicon.conventions.length})',
                items: lexicon.conventions,
                highlightedItems: aiTurnChanges.addedConventions,
                highlightKeyPrefix: 'spec-lexicon-convention-ai',
                emptyText: 'Aucune convention.',
                onAdd: () => _addStringItem(
                  context,
                  title: 'Nouvelle convention',
                  onSave: (val) => widget.controller.updateProject(
                    project.copyWith(
                      lexicon: lexicon.copyWith(
                        conventions: [...lexicon.conventions, val],
                      ),
                    ),
                  ),
                ),
                onRemove: (idx) {
                  final next = List<String>.from(lexicon.conventions)
                    ..removeAt(idx);
                  widget.controller.updateProject(
                    project.copyWith(
                      lexicon: lexicon.copyWith(conventions: next),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _StringListCard(
                title: 'Ambiguïtés levées (${lexicon.ambiguousTerms.length})',
                items: lexicon.ambiguousTerms,
                highlightedItems: aiTurnChanges.addedAmbiguousTerms,
                highlightKeyPrefix: 'spec-lexicon-ambiguous-ai',
                emptyText: 'Aucune ambiguïté enregistrée.',
                onAdd: () => _addStringItem(
                  context,
                  title: 'Nouveau point d’ambiguïté',
                  onSave: (val) => widget.controller.updateProject(
                    project.copyWith(
                      lexicon: lexicon.copyWith(
                        ambiguousTerms: [...lexicon.ambiguousTerms, val],
                      ),
                    ),
                  ),
                ),
                onRemove: (idx) {
                  final next = List<String>.from(lexicon.ambiguousTerms)
                    ..removeAt(idx);
                  widget.controller.updateProject(
                    project.copyWith(
                      lexicon: lexicon.copyWith(ambiguousTerms: next),
                    ),
                  );
                },
              ),
            ),
          ],
        );

        if (filteredTerms.length > _virtualizationThreshold) {
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                sliver: SliverToBoxAdapter(child: headerColumn),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList.builder(
                  itemCount: filteredTerms.length,
                  itemBuilder: (context, index) =>
                      buildTermCard(filteredTerms[index]),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                sliver: SliverToBoxAdapter(child: footerRow),
              ),
            ],
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              headerColumn,
              if (filteredTerms.isEmpty)
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          lexicon.terms.isEmpty
                              ? 'Aucun terme défini pour le moment.\nDiscutez avec l’agent Ubiquitous Language Expert à gauche ou cliquez sur « Nouveau terme ».'
                              : _search.trim().isNotEmpty
                              ? 'Aucun terme ne correspond à « $_search ».'
                              : _onlyActiveFeature &&
                                    activeFeatureTermIds.isEmpty &&
                                    _companyFilter ==
                                        _LexiconCompanyFilter.all &&
                                    !effectiveOnlyAiTurnChanges
                              ? 'Aucun terme du lexique n’est encore utilisé dans « ${activeFeature.displayLabel} ».'
                              : 'Aucun terme ne correspond au filtre sélectionné.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (lexicon.terms.isNotEmpty &&
                            _onlyActiveFeature &&
                            activeFeatureTermIds.length <
                                lexicon.terms.length) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            key: const ValueKey('spec-lexicon-show-all-terms'),
                            onPressed: () =>
                                setState(() => _onlyActiveFeature = false),
                            icon: const Icon(
                              Icons.visibility_outlined,
                              size: 16,
                            ),
                            label: Text(
                              'Afficher tout le lexique (${lexicon.terms.length})',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              else
                for (final term in filteredTerms) buildTermCard(term),
              const SizedBox(height: 12),
              footerRow,
            ],
          ),
        );
      },
    );
  }

  Future<void> _importFromCompanyGlossary(
    BuildContext context,
    SpecForgeProject project,
  ) async {
    final glossary = widget.controller.companyGlossary;
    if (glossary.terms.isEmpty && glossary.conventions.isEmpty) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Le glossaire d’entreprise est vide. Ajoutez des termes depuis Langage et normes › Glossaire d’entreprise.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    final existingNames = {
      for (final t in project.lexicon.terms) t.term.trim().toLowerCase(),
    };
    final selectedIds = <String>{
      for (final t in glossary.terms)
        if (t.status != CompanyGlossaryStatus.deprecated &&
            !existingNames.contains(t.term.trim().toLowerCase()))
          t.id,
    };
    var overwriteExisting = false;
    var includeConventions = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Importer depuis le glossaire d’entreprise'),
          content: SizedBox(
            width: double.maxFinite,
            height: 380,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cochez les termes d’entreprise à intégrer dans le lexique de « ${project.name} » :',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: [
                      for (final t in glossary.terms)
                        CheckboxListTile(
                          dense: true,
                          value: selectedIds.contains(t.id),
                          title: Text(
                            '${t.term} (${t.status.label})'
                            '${existingNames.contains(t.term.trim().toLowerCase()) ? ' — déjà dans le projet / évolution' : ''}',
                          ),
                          subtitle: t.definition.isNotEmpty
                              ? Text(
                                  t.definition,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : null,
                          onChanged: (checked) {
                            setDialogState(() {
                              if (checked == true) {
                                selectedIds.add(t.id);
                              } else {
                                selectedIds.remove(t.id);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ),
                const Divider(height: 12),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: overwriteExisting,
                  title: const Text('Mettre à jour les termes déjà présents'),
                  onChanged: (v) =>
                      setDialogState(() => overwriteExisting = v ?? false),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: includeConventions,
                  title: const Text('Importer aussi les conventions d’entreprise'),
                  onChanged: (v) =>
                      setDialogState(() => includeConventions = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('spec-lexicon-confirm-company-import'),
              onPressed: selectedIds.isEmpty && !includeConventions
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text('Importer (${selectedIds.length})'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    final res = await widget.controller.importCompanyGlossaryToProject(
      termIds: selectedIds.toList(),
      overwriteExisting: overwriteExisting,
      includeConventions: includeConventions,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Lexique mis à jour : +${res.added} terme(s), ${res.updated} mis à jour.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _addStringItem(
    BuildContext context, {
    required String title,
    required ValueChanged<String> onSave,
  }) async {
    final textCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    if (ok == true && textCtrl.text.trim().isNotEmpty) {
      onSave(textCtrl.text.trim());
    }
    textCtrl.dispose();
  }

  Future<void> _editTermDialog(
    BuildContext context,
    SpecForgeProject project, {
    LexiconTerm? existing,
  }) async {
    final termCtrl = TextEditingController(text: existing?.term ?? '');
    var selectedKind = existing?.kind ?? LexiconTermKind.concept;
    final codeTermCtrl = TextEditingController(text: existing?.codeTerm ?? '');
    final domainCtrl = TextEditingController(text: existing?.domain ?? '');
    final defCtrl = TextEditingController(text: existing?.definition ?? '');
    final synCtrl = TextEditingController(
      text: existing?.synonyms.join(', ') ?? '',
    );
    final exCtrl = TextEditingController(
      text: existing?.examples.join('\n') ?? '',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? 'Nouveau terme métier'
                : 'Modifier ${existing.term}',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: termCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Terme canonique *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: termCtrl,
                    builder: (ctx, value, _) {
                      final raw = value.text.trim();
                      if (raw.isEmpty) return const SizedBox.shrink();
                      final probe = LexiconTerm(
                        id: existing?.id ?? 'probe',
                        term: raw,
                      );
                      final match = widget.controller.companyGlossary
                          .matchLexiconTerm(probe);
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _CompanyGlossaryStatusBadge(
                            badgeKey: const ValueKey(
                              'spec-lexicon-dialog-company-status',
                            ),
                            term: probe,
                            match: match,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<LexiconTermKind>(
                    key: const ValueKey('spec-lexicon-kind-selector'),
                    segments: const [
                      ButtonSegment<LexiconTermKind>(
                        value: LexiconTermKind.concept,
                        icon: Icon(Icons.category_outlined, size: 16),
                        label: Text('Concept (nom)'),
                      ),
                      ButtonSegment<LexiconTermKind>(
                        value: LexiconTermKind.action,
                        icon: Icon(Icons.bolt_rounded, size: 16),
                        label: Text('Action (verbe BDD)'),
                      ),
                    ],
                    selected: <LexiconTermKind>{selectedKind},
                    onSelectionChanged: (selection) {
                      setDialogState(() => selectedKind = selection.first);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('spec-lexicon-code-term-field'),
                    controller: codeTermCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Terme anglais du code (optionnel, ex. Invoice, Issue)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: domainCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Domaine (optionnel)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: defCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Définition métier',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: synCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Synonymes à unifier (séparés par virgule)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: exCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Exemples (un par ligne)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && termCtrl.text.trim().isNotEmpty) {
      final item = LexiconTerm(
        id: existing?.id ?? 'term_${shortid.generate()}',
        term: termCtrl.text.trim(),
        kind: selectedKind,
        codeTerm: codeTermCtrl.text.trim(),
        domain: domainCtrl.text.trim(),
        definition: defCtrl.text.trim(),
        synonyms: synCtrl.text
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
        examples: exCtrl.text
            .split(RegExp(r'[\r\n]+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
      );
      final list = List<LexiconTerm>.from(project.lexicon.terms);
      final idx = list.indexWhere((t) => t.id == item.id);
      if (idx >= 0) {
        list[idx] = item;
      } else {
        list.add(item);
      }
      final updatedProject = project.copyWith(
        lexicon: project.lexicon.copyWith(terms: list),
      );
      await widget.controller.updateProject(updatedProject);
      if (existing == null && _onlyActiveFeature && context.mounted) {
        final usedInActive = LexiconUsageAnalyzer.isTermUsedInActiveFeature(
          project: updatedProject,
          term: item,
          companyGlossary: widget.controller.companyGlossary,
        );
        if (!usedInActive) {
          final featCode = updatedProject.activeFeature.code.trim().isNotEmpty
              ? updatedProject.activeFeature.code.trim()
              : updatedProject.activeFeature.name;
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  '« ${item.term} » ajouté au lexique (masqué par le filtre $featCode).',
                ),
                behavior: SnackBarBehavior.floating,
                action: SnackBarAction(
                  label: 'Tout afficher',
                  onPressed: () {
                    if (mounted) {
                      setState(() => _onlyActiveFeature = false);
                    }
                  },
                ),
              ),
            );
        }
      }
    }

    termCtrl.dispose();
    codeTermCtrl.dispose();
    domainCtrl.dispose();
    defCtrl.dispose();
    synCtrl.dispose();
    exCtrl.dispose();
  }
}

class _CompanyGlossaryStatusBadge extends StatelessWidget {
  const _CompanyGlossaryStatusBadge({
    required this.term,
    required this.match,
    this.badgeKey,
  });

  final LexiconTerm term;
  final CompanyGlossaryMatch? match;
  final Key? badgeKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currentMatch = match;

    final (
      String label,
      String tooltip,
      IconData icon,
      Color bgColor,
      Color fgColor,
      Color? borderColor,
    ) = switch (currentMatch) {
      null => (
        'Absent du lexique entreprise',
        'Cette notion n’existe pas encore dans le lexique d’entreprise. Utilisez « Promouvoir » pour l’y ajouter.',
        Icons.public_off_outlined,
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
        colors.outlineVariant,
      ),
      CompanyGlossaryMatch(
        kind: CompanyGlossaryMatchKind.exact,
        term: final cgTerm,
      ) =>
        (
          'Dans le lexique entreprise · ${cgTerm.status.label}',
          'Notion déjà présente dans le lexique d’entreprise (« ${cgTerm.term} » — ${cgTerm.status.label})'
              '${cgTerm.domain.isNotEmpty ? ' · Domaine : ${cgTerm.domain}' : ''}.',
          cgTerm.status == CompanyGlossaryStatus.deprecated
              ? Icons.warning_amber_rounded
              : Icons.language_rounded,
          switch (cgTerm.status) {
            CompanyGlossaryStatus.approved => colors.primaryContainer,
            CompanyGlossaryStatus.draft => colors.secondaryContainer,
            CompanyGlossaryStatus.deprecated => colors.errorContainer,
          },
          switch (cgTerm.status) {
            CompanyGlossaryStatus.approved => colors.onPrimaryContainer,
            CompanyGlossaryStatus.draft => colors.onSecondaryContainer,
            CompanyGlossaryStatus.deprecated => colors.onErrorContainer,
          },
          null,
        ),
      CompanyGlossaryMatch(
        kind: CompanyGlossaryMatchKind.synonym,
        term: final cgTerm,
      ) =>
        (
          'Dans le lexique entreprise · Synonyme de « ${cgTerm.term} »',
          '« ${term.term} » existe déjà dans le lexique d’entreprise comme synonyme toléré de « ${cgTerm.term} » (${cgTerm.status.label}).',
          Icons.compare_arrows_rounded,
          colors.secondaryContainer,
          colors.onSecondaryContainer,
          null,
        ),
      CompanyGlossaryMatch(
        kind: CompanyGlossaryMatchKind.forbidden,
        term: final cgTerm,
      ) =>
        (
          'Proscrit dans le lexique entreprise → « ${cgTerm.term} »',
          '« ${term.term} » existe dans le lexique d’entreprise comme terme proscrit au profit de « ${cgTerm.term} ».',
          Icons.block_rounded,
          colors.errorContainer,
          colors.onErrorContainer,
          null,
        ),
    };

    final isForbidden =
        currentMatch?.kind == CompanyGlossaryMatchKind.forbidden;
    final isDeprecated =
        currentMatch?.kind == CompanyGlossaryMatchKind.exact &&
        currentMatch?.term.status == CompanyGlossaryStatus.deprecated;
    final isAnomaly = isForbidden || isDeprecated;

    final pill = Container(
      key: isAnomaly
          ? null
          : (badgeKey ?? ValueKey('spec-lexicon-company-status-${term.id}')),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: borderColor == null ? null : Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fgColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: fgColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (!isAnomaly || currentMatch == null) {
      return Tooltip(message: tooltip, child: pill);
    }

    final cgTerm = currentMatch.term;
    return Tooltip(
      message: '$tooltip\nCliquer pour voir la cause de l’anomalie.',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: badgeKey ?? ValueKey('spec-lexicon-company-status-${term.id}'),
          borderRadius: BorderRadius.circular(999),
          onTap: () => showSpecAnomalyDialog(
            context,
            title: isForbidden
                ? 'Terme proscrit par le glossaire d’entreprise'
                : 'Terme déprécié dans le glossaire d’entreprise',
            subtitle: 'Lexique projet / évolution : « ${term.term} »',
            items: <SpecAnomalyCauseItem>[
              if (isForbidden)
                SpecAnomalyCauseItem(
                  code: 'LEX-FORBIDDEN',
                  title:
                      '« ${term.term} » est interdit au profit de « ${cgTerm.term} »',
                  description:
                      'Le référentiel terminologique d’entreprise déclare « ${term.term} » parmi les termes proscrits '
                      'associés à la notion officielle « ${cgTerm.term} »'
                      '${cgTerm.domain.isNotEmpty ? ' (domaine : ${cgTerm.domain})' : ''}.\n'
                      '${cgTerm.definition.isNotEmpty ? 'Définition officielle : ${cgTerm.definition}' : ''}',
                  suggestion:
                      'Renommez cette entrée du lexique projet / évolution en « ${cgTerm.term} » et alignez vos exigences, objets métiers et écrans.',
                )
              else
                SpecAnomalyCauseItem(
                  code: 'LEX-DEPRECATED',
                  severity: CoherenceSeverity.warning,
                  title: 'La notion « ${cgTerm.term} » est marquée Dépréciée',
                  description:
                      'Ce terme correspond à l’entrée « ${cgTerm.term} » du glossaire d’entreprise dont le statut est « Déprécié »'
                      '${cgTerm.domain.isNotEmpty ? ' (domaine : ${cgTerm.domain})' : ''}.\n'
                      '${cgTerm.definition.isNotEmpty ? 'Définition enregistrée : ${cgTerm.definition}' : ''}',
                  suggestion:
                      'Vérifiez auprès du glossaire d’entreprise par quel terme approuvé cette notion a été remplacée.',
                ),
            ],
          ),
          child: pill,
        ),
      ),
    );
  }
}

class _StringListCard extends StatelessWidget {
  const _StringListCard({
    required this.title,
    required this.items,
    required this.emptyText,
    required this.onAdd,
    required this.onRemove,
    this.highlightedItems = const <String>{},
    this.highlightKeyPrefix,
  });

  final String title;
  final List<String> items;
  final String emptyText;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final Set<String> highlightedItems;
  final String? highlightKeyPrefix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasHighlights = items.any(highlightedItems.contains);
    final addedPalette = _aiTurnPaletteFor(LexiconAiChangeKind.added, colors);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: hasHighlights ? addedPalette.cardBorder : colors.outlineVariant,
          width: hasHighlights ? 1.4 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  onPressed: onAdd,
                ),
              ],
            ),
            if (items.isEmpty)
              Text(
                emptyText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              for (var i = 0; i < items.length; i++)
                Builder(
                  builder: (context) {
                    final isHighlighted = highlightedItems.contains(items[i]);
                    final row = Row(
                      children: [
                        const Text('• '),
                        Expanded(child: Text(items[i])),
                        if (isHighlighted) ...[
                          const SizedBox(width: 6),
                          _AiTurnChangeBadge(
                            badgeKey: highlightKeyPrefix == null
                                ? null
                                : ValueKey('$highlightKeyPrefix-$i'),
                            kind: LexiconAiChangeKind.added,
                            compact: true,
                          ),
                        ],
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () => onRemove(i),
                        ),
                      ],
                    );
                    if (!isHighlighted) return row;
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      padding: const EdgeInsets.only(left: 8, right: 2),
                      decoration: BoxDecoration(
                        color: addedPalette.cardBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: addedPalette.pillBorder),
                      ),
                      child: row,
                    );
                  },
                ),
          ],
        ),
      ),
    );
  }
}

typedef _AiTurnPalette = ({
  Color cardBg,
  Color cardBorder,
  Color pillBg,
  Color pillFg,
  Color pillBorder,
  IconData icon,
  String label,
  String tooltip,
});

_AiTurnPalette _aiTurnPaletteFor(
  LexiconAiChangeKind kind,
  ColorScheme colors,
) {
  final isDark = colors.brightness == Brightness.dark;
  return switch (kind) {
    LexiconAiChangeKind.added => (
      cardBg: Colors.green.withValues(alpha: isDark ? 0.14 : 0.07),
      cardBorder: Colors.green.withValues(alpha: isDark ? 0.68 : 0.56),
      pillBg: Colors.green.withValues(alpha: isDark ? 0.24 : 0.13),
      pillFg: isDark ? Colors.green.shade200 : Colors.green.shade800,
      pillBorder: Colors.green.withValues(alpha: isDark ? 0.55 : 0.42),
      icon: Icons.auto_awesome_rounded,
      label: 'Ajouté par l’IA',
      tooltip: 'Ajouté par l’IA lors de ce tour d’étape.',
    ),
    LexiconAiChangeKind.modified => (
      cardBg: Colors.orange.withValues(alpha: isDark ? 0.14 : 0.07),
      cardBorder: Colors.orange.withValues(alpha: isDark ? 0.68 : 0.56),
      pillBg: Colors.orange.withValues(alpha: isDark ? 0.24 : 0.14),
      pillFg: isDark ? Colors.amber.shade200 : Colors.orange.shade900,
      pillBorder: Colors.orange.withValues(alpha: isDark ? 0.55 : 0.42),
      icon: Icons.auto_fix_high_rounded,
      label: 'Modifié par l’IA',
      tooltip: 'Modifié par l’IA lors de ce tour d’étape.',
    ),
  };
}

class _AiTurnChangeBadge extends StatelessWidget {
  const _AiTurnChangeBadge({
    required this.kind,
    this.badgeKey,
    this.compact = false,
  });

  final LexiconAiChangeKind kind;
  final Key? badgeKey;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = _aiTurnPaletteFor(kind, theme.colorScheme);
    return Tooltip(
      message: palette.tooltip,
      child: Container(
        key: badgeKey,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 2 : 3,
        ),
        decoration: BoxDecoration(
          color: palette.pillBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: palette.pillBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(palette.icon, size: compact ? 11.5 : 13, color: palette.pillFg),
            const SizedBox(width: 4),
            Text(
              compact ? 'IA' : palette.label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: palette.pillFg,
                fontWeight: FontWeight.w700,
                fontSize: compact ? 10.5 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiTurnChangesBanner extends StatelessWidget {
  const _AiTurnChangesBanner({
    required this.changes,
    required this.onDismiss,
    this.hiddenByFeatureFilterCount = 0,
    this.onShowAllTerms,
  });

  final LexiconAiTurnChanges changes;
  final VoidCallback onDismiss;
  final int hiddenByFeatureFilterCount;
  final VoidCallback? onShowAllTerms;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final addedCount = changes.addedTermsCount;
    final modifiedCount = changes.modifiedTermsCount;
    final conventionsCount = changes.addedConventions.length;
    final ambiguousCount = changes.addedAmbiguousTerms.length;

    final parts = <String>[
      if (addedCount > 0)
        '$addedCount terme${addedCount > 1 ? 's' : ''} ajouté${addedCount > 1 ? 's' : ''}',
      if (modifiedCount > 0)
        '$modifiedCount terme${modifiedCount > 1 ? 's' : ''} modifié${modifiedCount > 1 ? 's' : ''}',
      if (conventionsCount > 0)
        '$conventionsCount convention${conventionsCount > 1 ? 's' : ''}',
      if (ambiguousCount > 0)
        '$ambiguousCount ambiguïté${ambiguousCount > 1 ? 's' : ''}',
    ];

    return Container(
      key: const ValueKey('spec-lexicon-ai-turn-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_rounded, size: 16, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Mis à jour par l’IA dans ce tour : ${parts.join(' · ')}'
              '${hiddenByFeatureFilterCount > 0 ? ' ($hiddenByFeatureFilterCount masqué${hiddenByFeatureFilterCount > 1 ? 's' : ''} par le filtre de la feature active)' : ''}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onShowAllTerms != null)
            TextButton(
              key: const ValueKey('spec-lexicon-ai-banner-show-all'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: onShowAllTerms,
              child: const Text('Tout afficher'),
            ),
          IconButton(
            key: const ValueKey('spec-lexicon-ai-turn-dismiss'),
            tooltip: 'Effacer la surbrillance de ce tour',
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}
