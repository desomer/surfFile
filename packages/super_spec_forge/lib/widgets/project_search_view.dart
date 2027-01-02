/// Page dédiée de recherche et de filtrage des projets du workspace
/// ([ProjectSearchView]) : assistant IA de recherche conversationnelle,
/// recherche plein texte, filtres par date, domaines impactés, étape du wizard,
/// livrables et tri multi-critères.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../models/domain_catalog.dart';
import '../models/hybrid_search_models.dart';
import '../models/project_search_filters.dart';
import '../models/spec_forge_stage.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_project_store.dart';
import 'project_search_chat_pane.dart';
import 'rename_project_dialog.dart';
import 'spec_forge_glass.dart';
import 'spec_split_handle.dart';

export '../models/project_search_filters.dart';

/// Vue complète « Recherche de projet » accessible depuis l'accueil Spec.
class ProjectSearchView extends StatefulWidget {
  /// Crée la page de recherche connectée au [controller].
  const ProjectSearchView({
    required this.controller,
    this.onProjectSelected,
    this.onOpenWizard,
    this.onOpenInitiatives,
    this.onCreateNewProject,
    this.nowProvider,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    super.key,
  });

  /// Contrôleur principal portant la liste des projets et le catalogue des domaines.
  final SpecForgeController controller;

  /// Appelé après l'activation d'un projet (ex. retour vers l'accueil Spec).
  final VoidCallback? onProjectSelected;

  /// Appelé après l'activation d'un projet pour ouvrir directement le Wizard Spec.
  final VoidCallback? onOpenWizard;

  /// Appelé après l'activation d'un projet pour ouvrir Initiatives & Features.
  final VoidCallback? onOpenInitiatives;

  /// Appelé lorsque l'utilisateur clique sur « Nouveau projet ».
  final VoidCallback? onCreateNewProject;

  /// Horloge injectable pour les tests de filtres par date (par défaut `DateTime.now`).
  final DateTime Function()? nowProvider;

  /// Sélecteurs optionnels de pièces jointes et presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;
  final bool Function()? hasClipboardMedia;
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  @override
  State<ProjectSearchView> createState() => _ProjectSearchViewState();
}

class _ProjectSearchViewState extends State<ProjectSearchView> {
  static const String _noDomainFilterId =
      ProjectSearchFilterState.noDomainFilterId;
  static const double _defaultChatFraction = 0.28;

  final GlobalKey _splitKey = GlobalKey();
  final TextEditingController _queryController = TextEditingController();

  double _chatFraction = _defaultChatFraction;
  double _dragOffset = SpecSplitHandle.width / 2;

  late ProjectSearchFilterState _filters;
  late int _lastHandledFilterRevision;
  late int _lastHandledOpenRevision;
  bool _hybridContentSearchEnabled = false;
  bool _hybridSearching = false;
  int _hybridSearchGen = 0;
  Timer? _hybridDebounce;
  HybridSearchResponse? _hybridResponse;

  @override
  void initState() {
    super.initState();
    _filters = widget.controller.projectSearchFilters;
    _queryController.text = _filters.query;
    _lastHandledFilterRevision = widget.controller.projectSearchFilterRevision;
    _lastHandledOpenRevision =
        widget.controller.projectSearchOpenRequest?.revision ?? 0;
  }

  @override
  void dispose() {
    _hybridDebounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _scheduleHybridSearch(String query) {
    _hybridDebounce?.cancel();
    final trimmed = query.trim();
    if (!_hybridContentSearchEnabled || trimmed.length < 2) {
      if (_hybridResponse != null || _hybridSearching) {
        setState(() {
          _hybridResponse = null;
          _hybridSearching = false;
        });
      }
      if (_filters.aiMatchedProjectIds.isNotEmpty &&
          _filters.aiShortlistLabel.startsWith('Recherche hybride')) {
        _updateFilters(
          _filters.copyWith(
            aiMatchedProjectIds: const <String>{},
            aiShortlistLabel: '',
          ),
        );
      }
      return;
    }
    setState(() => _hybridSearching = true);
    final gen = ++_hybridSearchGen;
    _hybridDebounce = Timer(const Duration(milliseconds: 280), () async {
      final response = await widget.controller.hybridSearchWorkspace(
        HybridSearchQuery(
          query: trimmed,
          mode: HybridSearchMode.hybrid,
          limit: 60,
          minScore: 18.0,
        ),
      );
      if (!mounted || gen != _hybridSearchGen) return;
      final projectIds = <String>{
        for (final hit in response.hits)
          if (hit.projectId.isNotEmpty) hit.projectId,
      };
      setState(() {
        _hybridResponse = response;
        _hybridSearching = false;
      });
      _updateFilters(
        _filters.copyWith(
          query: '',
          aiMatchedProjectIds: projectIds,
          aiShortlistLabel:
              'Recherche hybride (${response.usedVectors ? 'FTS5+Vecteurs' : 'FTS5'}) : « $trimmed »',
        ),
      );
    });
  }

  DateTime get _now => (widget.nowProvider ?? DateTime.now)();

  bool get _hasActiveFilters => _filters.hasActiveFilters;

  DateTimeRange? get _customDateRange {
    final start = _filters.customStartDate;
    final end = _filters.customEndDate;
    if (start == null || end == null) return null;
    return DateTimeRange(start: start, end: end);
  }

  void _updateFilters(ProjectSearchFilterState next) {
    setState(() => _filters = next);
    widget.controller.updateProjectSearchFilters(next, notify: false);
  }

  void _syncFromAiToolsIfNeeded() {
    final filterRev = widget.controller.projectSearchFilterRevision;
    if (filterRev != _lastHandledFilterRevision) {
      _lastHandledFilterRevision = filterRev;
      _filters = widget.controller.projectSearchFilters;
      if (_queryController.text != _filters.query) {
        _queryController.value = TextEditingValue(
          text: _filters.query,
          selection: TextSelection.collapsed(offset: _filters.query.length),
        );
      }
    }

    final openRequest = widget.controller.projectSearchOpenRequest;
    if (openRequest != null &&
        openRequest.revision != _lastHandledOpenRevision) {
      _lastHandledOpenRevision = openRequest.revision;
      final destination = openRequest.destination;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        switch (destination) {
          case 'wizard':
            (widget.onOpenWizard ?? widget.onProjectSelected)?.call();
          case 'initiatives':
            (widget.onOpenInitiatives ?? widget.onProjectSelected)?.call();
          default:
            widget.onProjectSelected?.call();
        }
      });
    }
  }

  void _resetFilters() {
    _hybridDebounce?.cancel();
    _hybridSearchGen++;
    _queryController.clear();
    setState(() {
      _hybridResponse = null;
      _hybridSearching = false;
    });
    _updateFilters(
      ProjectSearchFilterState.initial.copyWith(sortOrder: _filters.sortOrder),
    );
  }

  Future<void> _pickCustomDateRange() async {
    final nowLocal = _now.toLocal();
    final initialRange =
        _customDateRange ??
        DateTimeRange(
          start: nowLocal.subtract(const Duration(days: 30)),
          end: nowLocal,
        );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(nowLocal.year + 2, 12, 31),
      initialDateRange: initialRange,
      helpText: 'Sélectionner une période',
      saveText: 'Appliquer',
    );
    if (picked == null || !mounted) return;
    _updateFilters(
      _filters.copyWith(
        datePreset: ProjectSearchDatePreset.custom,
        customStartDate: picked.start,
        customEndDate: picked.end,
      ),
    );
  }

  Future<void> _activateProject(
    String projectId, {
    VoidCallback? afterOpen,
  }) async {
    await widget.controller.openProject(projectId);
    if (!mounted || widget.controller.project == null) return;
    afterOpen?.call();
  }

  Future<void> _confirmRenameProject(SpecProjectSummary summary) async {
    final nextName = await showRenameProjectDialog(
      context,
      currentName: summary.name,
      keyPrefix: 'project-search-rename',
    );
    if (nextName == null || !mounted) return;
    await widget.controller.renameProject(
      projectId: summary.id,
      name: nextName,
    );
  }

  Future<void> _confirmDeleteProject(SpecProjectSummary summary) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer le projet / évolution'),
        content: Text(
          'Supprimer définitivement le projet / évolution « ${summary.name} » du workspace ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('project-search-confirm-delete-btn'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteProject(summary.id);
  }

  static String _formatDate(DateTime date) {
    final local = date.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    return '$dd/$mm/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      key: const ValueKey('project-search-view'),
      listenable: widget.controller,
      builder: (context, _) {
        _syncFromAiToolsIfNeeded();
        final projects = widget.controller.recentProjects;
        final catalog = widget.controller.domainCatalog;
        final domainById = <String, FunctionalDomain>{
          for (final d in catalog.domains) d.id: d,
        };
        final impactedByProject =
            ProjectSearchEngine.resolveImpactedDomainsByProject(
              projects: projects,
              catalog: catalog,
              activeProject: widget.controller.project,
            );

        final domainProjectCounts = <String, int>{
          for (final d in catalog.domains) d.id: 0,
        };
        var unassignedDomainCount = 0;
        for (final p in projects) {
          final domIds = impactedByProject[p.id] ?? const <String>{};
          if (domIds.isEmpty) {
            unassignedDomainCount++;
          } else {
            for (final id in domIds) {
              domainProjectCounts[id] = (domainProjectCounts[id] ?? 0) + 1;
            }
          }
        }

        final filtered = ProjectSearchEngine.filterAndSort(
          projects: projects,
          filters: _filters,
          catalog: catalog,
          activeProject: widget.controller.project,
          precomputedImpactedByProject: impactedByProject,
          now: _now,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, filtered.length, projects.length),
            const Divider(height: 1),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final totalWidth = constraints.maxWidth;
                  final collapsed = _chatFraction <= 0;
                  final maxChat = math.min(
                    480.0,
                    math.max(240.0, totalWidth * 0.42),
                  );
                  final chatWidth = collapsed
                      ? 44.0
                      : (totalWidth * _chatFraction).clamp(240.0, maxChat);
                  return SpecChatSplitRow(
                    key: _splitKey,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: chatWidth,
                        child: collapsed
                            ? _buildCollapsedChatRail(context)
                            : ProjectSearchChatPane(
                                controller: widget.controller,
                                activeFilters: _filters,
                                visibleCount: filtered.length,
                                totalCount: projects.length,
                                onCollapse: () =>
                                    setState(() => _chatFraction = 0),
                                nowProvider: widget.nowProvider,
                                pickAttachments: widget.pickAttachments,
                                pasteAttachments: widget.pasteAttachments,
                                hasClipboardMedia: widget.hasClipboardMedia,
                                pasteClipboardMedia: widget.pasteClipboardMedia,
                              ),
                      ),
                      if (!collapsed)
                        SpecSplitHandle(
                          onHorizontalDragDown: (details) {
                            final box =
                                _splitKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (box == null) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            _dragOffset = (localX - chatWidth).clamp(
                              0.0,
                              SpecSplitHandle.width,
                            );
                          },
                          onHorizontalDragUpdate: (details) {
                            final box =
                                _splitKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (box == null || totalWidth <= 0) return;
                            final localX = box
                                .globalToLocal(details.globalPosition)
                                .dx;
                            final nextFraction =
                                (localX - _dragOffset) / totalWidth;
                            setState(() {
                              _chatFraction = nextFraction.clamp(0.18, 0.45);
                            });
                          },
                          onDoubleTap: () => setState(
                            () => _chatFraction = _defaultChatFraction,
                          ),
                        )
                      else
                        const VerticalDivider(width: 1),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, workspaceConstraints) {
                            final w = workspaceConstraints.maxWidth;
                            final sidebarWidth = w >= 880
                                ? 290.0
                                : (w >= 650 ? 240.0 : 205.0);
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  width: sidebarWidth,
                                  child: _buildFiltersSidebar(
                                    context,
                                    catalog: catalog,
                                    domainProjectCounts: domainProjectCounts,
                                    unassignedDomainCount:
                                        unassignedDomainCount,
                                  ),
                                ),
                                const VerticalDivider(width: 1),
                                Expanded(
                                  child: _buildResultsPane(
                                    context,
                                    allProjectsCount: projects.length,
                                    filtered: filtered,
                                    impactedByProject: impactedByProject,
                                    domainById: domainById,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCollapsedChatRail(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      color: SpecForgeGlass.fill(colors),
      child: Column(
        children: [
          const SizedBox(height: 8),
          IconButton(
            key: const ValueKey('project-search-chat-expand'),
            tooltip: 'Afficher l’Assistant Recherche IA',
            icon: Icon(
              Icons.manage_search_rounded,
              size: 20,
              color: colors.primary,
            ),
            onPressed: () =>
                setState(() => _chatFraction = _defaultChatFraction),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, int filteredCount, int totalCount) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      color: SpecForgeGlass.fill(colors),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_rounded, size: 22, color: colors.primary),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recherche de projet / évolution',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    totalCount == 0
                        ? 'Aucun projet / évolution dans ce workspace'
                        : '$filteredCount projet(s) / évolution(s) affiché(s) sur $totalCount',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (_hasActiveFilters)
                OutlinedButton.icon(
                  key: const ValueKey('project-search-reset-filters-btn'),
                  onPressed: _resetFilters,
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                  label: const Text('Réinitialiser les filtres'),
                ),
              if (widget.onCreateNewProject != null)
                FilledButton.icon(
                  key: const ValueKey('project-search-new-project-btn'),
                  onPressed: widget.onCreateNewProject,
                  icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                  label: const Text('Nouveau projet / évolution'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFiltersSidebar(
    BuildContext context, {
    required DomainCatalog catalog,
    required Map<String, int> domainProjectCounts,
    required int unassignedDomainCount,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      color: colors.surfaceContainerLow.withValues(alpha: 0.45),
      child: ListView(
        key: const ValueKey('project-search-filters-sidebar'),
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Filtre par date
          _FilterSectionTitle(
            icon: Icons.calendar_today_rounded,
            title: 'Date',
          ),
          const SizedBox(height: 8),
          SegmentedButton<ProjectSearchDateTarget>(
            key: const ValueKey('project-search-date-target'),
            showSelectedIcon: false,
            segments: [
              for (final target in ProjectSearchDateTarget.values)
                ButtonSegment<ProjectSearchDateTarget>(
                  value: target,
                  label: Text(
                    target.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
            ],
            selected: <ProjectSearchDateTarget>{_filters.dateTarget},
            onSelectionChanged: (next) {
              if (next.isNotEmpty) {
                _updateFilters(_filters.copyWith(dateTarget: next.first));
              }
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in ProjectSearchDatePreset.values)
                if (preset != ProjectSearchDatePreset.custom)
                  ChoiceChip(
                    key: ValueKey('project-search-date-${preset.name}'),
                    visualDensity: VisualDensity.compact,
                    label: Text(preset.label),
                    selected: _filters.datePreset == preset,
                    onSelected: (_) => _updateFilters(
                      _filters.copyWith(
                        datePreset: preset,
                        clearCustomDateRange: true,
                      ),
                    ),
                  ),
              ActionChip(
                key: const ValueKey('project-search-date-custom'),
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.date_range_rounded, size: 15),
                backgroundColor:
                    _filters.datePreset == ProjectSearchDatePreset.custom
                    ? colors.secondaryContainer
                    : null,
                label: Text(
                  _filters.datePreset == ProjectSearchDatePreset.custom &&
                          _customDateRange != null
                      ? '${_formatDate(_customDateRange!.start)} → ${_formatDate(_customDateRange!.end)}'
                      : 'Période…',
                ),
                onPressed: _pickCustomDateRange,
              ),
            ],
          ),
          const Divider(height: 28),

          // 2. Filtre par domaine applicatif impacté
          _FilterSectionTitle(
            icon: Icons.domain_rounded,
            title: 'Domaines applicatifs impactés',
          ),
          const SizedBox(height: 8),
          if (catalog.domains.isEmpty)
            Text(
              'Aucun domaine applicatif déclaré dans Architecture du SI › Domaines.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final domain in catalog.domains)
                  FilterChip(
                    key: ValueKey('project-search-domain-${domain.id}'),
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${domain.name} (${domainProjectCounts[domain.id] ?? 0})',
                    ),
                    selected: _filters.selectedDomainIds.contains(domain.id),
                    onSelected: (selected) {
                      final nextDomains = <String>{
                        ..._filters.selectedDomainIds,
                      };
                      if (selected) {
                        nextDomains.add(domain.id);
                      } else {
                        nextDomains.remove(domain.id);
                      }
                      _updateFilters(
                        _filters.copyWith(selectedDomainIds: nextDomains),
                      );
                    },
                  ),
                FilterChip(
                  key: const ValueKey('project-search-domain-unassigned'),
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'Sans domaine applicatif lié ($unassignedDomainCount)',
                  ),
                  selected: _filters.selectedDomainIds.contains(
                    _noDomainFilterId,
                  ),
                  onSelected: (selected) {
                    final nextDomains = <String>{
                      ..._filters.selectedDomainIds,
                    };
                    if (selected) {
                      nextDomains.add(_noDomainFilterId);
                    } else {
                      nextDomains.remove(_noDomainFilterId);
                    }
                    _updateFilters(
                      _filters.copyWith(selectedDomainIds: nextDomains),
                    );
                  },
                ),
              ],
            ),
          const Divider(height: 28),

          // 3. Filtre par étape du Wizard Spec
          _FilterSectionTitle(
            icon: Icons.linear_scale_rounded,
            title: 'Étape du Wizard',
          ),
          const SizedBox(height: 8),
          KeyedSubtree(
            key: const ValueKey('project-search-stage-filter'),
            child: DropdownButtonFormField<SpecForgeStage?>(
              key: ValueKey(_filters.selectedStage),
              initialValue: _filters.selectedStage,
              isExpanded: true,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
              ),
              items: [
                const DropdownMenuItem<SpecForgeStage?>(
                  value: null,
                  child: Text('Toutes les étapes'),
                ),
                for (final stage in SpecForgeStage.values)
                  DropdownMenuItem<SpecForgeStage?>(
                    value: stage,
                    child: Text(
                      stage.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => _updateFilters(
                value == null
                    ? _filters.copyWith(clearSelectedStage: true)
                    : _filters.copyWith(selectedStage: value),
              ),
            ),
          ),
          const Divider(height: 28),

          // 4. Filtre par livrables / maturité
          _FilterSectionTitle(
            icon: Icons.checklist_rounded,
            title: 'Livrables & maturité',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final deliverable in ProjectSearchDeliverableFilter.values)
                FilterChip(
                  key: ValueKey('project-search-deliverable-${deliverable.name}'),
                  visualDensity: VisualDensity.compact,
                  label: Text(deliverable.label),
                  selected: _filters.selectedDeliverables.contains(deliverable),
                  onSelected: (selected) {
                    final nextDeliverables = <ProjectSearchDeliverableFilter>{
                      ..._filters.selectedDeliverables,
                    };
                    if (selected) {
                      nextDeliverables.add(deliverable);
                    } else {
                      nextDeliverables.remove(deliverable);
                    }
                    _updateFilters(
                      _filters.copyWith(selectedDeliverables: nextDeliverables),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultsPane(
    BuildContext context, {
    required int allProjectsCount,
    required List<SpecProjectSummary> filtered,
    required Map<String, Set<String>> impactedByProject,
    required Map<String, FunctionalDomain> domainById,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barre de recherche + tri
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            color: SpecForgeGlass.fill(colors),
            border: Border(
              bottom: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('project-search-query-field'),
                      controller: _queryController,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(
                          _hybridContentSearchEnabled
                              ? Icons.hub_outlined
                              : Icons.search_rounded,
                          size: 19,
                        ),
                        hintText: _hybridContentSearchEnabled
                            ? 'Recherche conceptuelle & contenu (RG, objets, briefs, exigences, UX, QA)…'
                            : 'Rechercher par nom, idée, feature, domaine applicatif ou identifiant…',
                        border: const OutlineInputBorder(),
                        suffixIcon: _queryController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Effacer la recherche',
                                icon: const Icon(Icons.clear_rounded, size: 17),
                                onPressed: () {
                                  _queryController.clear();
                                  if (_hybridContentSearchEnabled) {
                                    _scheduleHybridSearch('');
                                  } else {
                                    _updateFilters(_filters.copyWith(query: ''));
                                  }
                                },
                              ),
                      ),
                      onChanged: (value) {
                        if (_hybridContentSearchEnabled) {
                          _scheduleHybridSearch(value);
                        } else {
                          _updateFilters(_filters.copyWith(query: value));
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    key: const ValueKey('project-search-hybrid-toggle'),
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      _hybridSearching
                          ? Icons.hourglass_top_rounded
                          : Icons.auto_awesome_rounded,
                      size: 15,
                    ),
                    label: const Text('Contenu & Sémantique'),
                    tooltip:
                        'Fouille dans le contenu complet des projets (FTS5 + vecteurs sémantiques)',
                    selected: _hybridContentSearchEnabled,
                    onSelected: (enabled) {
                      setState(() => _hybridContentSearchEnabled = enabled);
                      final text = _queryController.text;
                      if (enabled) {
                        _scheduleHybridSearch(text);
                      } else {
                        _hybridDebounce?.cancel();
                        setState(() {
                          _hybridResponse = null;
                          _hybridSearching = false;
                        });
                        _updateFilters(
                          _filters.copyWith(
                            query: text,
                            aiMatchedProjectIds: const <String>{},
                            aiShortlistLabel: '',
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 160,
                      maxWidth: 230,
                    ),
                    child: KeyedSubtree(
                      key: const ValueKey('project-search-sort-dropdown'),
                      child: DropdownButtonFormField<ProjectSearchSortOrder>(
                        key: ValueKey(_filters.sortOrder),
                        initialValue: _filters.sortOrder,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Trier par',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        items: [
                          for (final order in ProjectSearchSortOrder.values)
                            DropdownMenuItem(
                              value: order,
                              child: Text(
                                order.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            _updateFilters(_filters.copyWith(sortOrder: value));
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
              if (_hasActiveFilters)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_filters.aiMatchedProjectIds.isNotEmpty)
                      InputChip(
                        key: const ValueKey('project-search-ai-shortlist-chip'),
                        avatar: Icon(
                          Icons.auto_awesome_rounded,
                          size: 15,
                          color: colors.primary,
                        ),
                        backgroundColor: colors.primaryContainer.withValues(
                          alpha: 0.45,
                        ),
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '${_filters.aiShortlistLabel.isNotEmpty ? _filters.aiShortlistLabel : 'Sélection IA'} (${_filters.aiMatchedProjectIds.length})',
                        ),
                        onDeleted: () => _updateFilters(
                          _filters.copyWith(
                            aiMatchedProjectIds: const <String>{},
                            aiShortlistLabel: '',
                          ),
                        ),
                      ),
                    if (_filters.datePreset != ProjectSearchDatePreset.all)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          _filters.datePreset ==
                                      ProjectSearchDatePreset.custom &&
                                  _customDateRange != null
                              ? '${_filters.dateTarget.label} : ${_formatDate(_customDateRange!.start)} → ${_formatDate(_customDateRange!.end)}'
                              : '${_filters.dateTarget.label} : ${_filters.datePreset.label}',
                        ),
                        onDeleted: () => _updateFilters(
                          _filters.copyWith(
                            datePreset: ProjectSearchDatePreset.all,
                            clearCustomDateRange: true,
                          ),
                        ),
                      ),
                    for (final domId in _filters.selectedDomainIds)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          domId == _noDomainFilterId
                              ? 'Sans domaine applicatif lié'
                              : 'Domaine applicatif : ${domainById[domId]?.name ?? domId}',
                        ),
                        onDeleted: () {
                          final nextDomains = <String>{
                            ..._filters.selectedDomainIds,
                          }..remove(domId);
                          _updateFilters(
                            _filters.copyWith(selectedDomainIds: nextDomains),
                          );
                        },
                      ),
                    if (_filters.selectedStage != null)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          'Étape : ${_filters.selectedStage!.title}',
                        ),
                        onDeleted: () => _updateFilters(
                          _filters.copyWith(clearSelectedStage: true),
                        ),
                      ),
                    for (final d in _filters.selectedDeliverables)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(d.label),
                        onDeleted: () {
                          final nextDeliverables =
                              <ProjectSearchDeliverableFilter>{
                                ..._filters.selectedDeliverables,
                              }..remove(d);
                          _updateFilters(
                            _filters.copyWith(
                              selectedDeliverables: nextDeliverables,
                            ),
                          );
                        },
                      ),
                  ],
                ),
            ],
          ),
        ),

        // Liste des projets correspondants
        Expanded(
          child: allProjectsCount == 0
              ? _buildEmptyState(
                  context,
                  icon: Icons.folder_off_outlined,
                  title: 'Aucun projet / évolution dans ce workspace',
                  subtitle:
                      'Créez un premier projet / évolution depuis une idée pour commencer à spécifier.',
                  actionLabel: widget.onCreateNewProject != null
                      ? 'Nouveau projet / évolution'
                      : null,
                  onAction: widget.onCreateNewProject,
                )
              : filtered.isEmpty
              ? _buildEmptyState(
                  context,
                  icon: Icons.search_off_rounded,
                  title:
                      'Aucun projet / évolution ne correspond aux filtres actifs',
                  subtitle:
                      'Essayez d’élargir la période, de désélectionner un domaine applicatif ou de réinitialiser les filtres.',
                  actionLabel: 'Réinitialiser les filtres',
                  onAction: _resetFilters,
                )
              : ListView.builder(
                  key: const ValueKey('project-search-results-list'),
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final summary = filtered[index];
                    final domainIds =
                        impactedByProject[summary.id] ?? const <String>{};
                    final domains = [
                      for (final id in domainIds)
                        if (domainById[id] != null) domainById[id]!,
                    ]..sort((a, b) => a.name.compareTo(b.name));
                    return _buildProjectCard(context, summary, domains);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Icon(icon, size: 42, color: colors.outline),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 4),
                FilledButton.tonal(
                  onPressed: onAction,
                  child: Text(actionLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProjectCard(
    BuildContext context,
    SpecProjectSummary summary,
    List<FunctionalDomain> impactedDomains,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isActive = widget.controller.project?.id == summary.id;
    final modifiedLabel = _formatDate(summary.updatedAt);
    final createdDate = summary.createdAt;
    final showCreated =
        createdDate != null && _formatDate(createdDate) != modifiedLabel;

    return Card(
      key: ValueKey('project-search-card-${summary.id}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: isActive
          ? colors.primaryContainer.withValues(alpha: 0.28)
          : SpecForgeGlass.fill(colors),
      shape: RoundedRectangleBorder(
        borderRadius: SpecForgeGlass.borderRadius,
        side: BorderSide(
          color: isActive
              ? colors.primary.withValues(alpha: 0.55)
              : SpecForgeGlass.border(colors),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _activateProject(
          summary.id,
          afterOpen: widget.onProjectSelected,
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: (isActive ? colors.primary : colors.secondary)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isActive
                          ? Icons.folder_special_rounded
                          : Icons.folder_outlined,
                      size: 20,
                      color: isActive ? colors.primary : colors.secondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 5,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              summary.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (isActive)
                              _SearchPill(
                                icon: Icons.check_circle_rounded,
                                label: 'Actif',
                                foreground: colors.onPrimaryContainer,
                                background: colors.primaryContainer,
                              ),
                            _SearchPill(
                              icon: Icons.linear_scale_rounded,
                              label: summary.currentStage.title,
                              foreground: colors.onSecondaryContainer,
                              background: colors.secondaryContainer.withValues(
                                alpha: 0.65,
                              ),
                            ),
                          ],
                        ),
                        if (summary.initialIdea.trim().isNotEmpty)
                          Text(
                            summary.initialIdea.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Modifié le $modifiedLabel',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (showCreated)
                              Text(
                                'Créé le ${_formatDate(createdDate)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonalIcon(
                        key: ValueKey('project-search-open-wizard-${summary.id}'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _activateProject(
                          summary.id,
                          afterOpen: widget.onOpenWizard,
                        ),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                        label: const Text('Wizard'),
                      ),
                      if (widget.onOpenInitiatives != null)
                        IconButton(
                          key: ValueKey(
                            'project-search-open-initiatives-${summary.id}',
                          ),
                          tooltip: 'Ouvrir Initiatives & Features',
                          iconSize: 19,
                          onPressed: () => _activateProject(
                            summary.id,
                            afterOpen: widget.onOpenInitiatives,
                          ),
                          icon: const Icon(Icons.account_tree_rounded),
                        ),
                      IconButton(
                        key: ValueKey('project-search-rename-${summary.id}'),
                        tooltip: 'Renommer ${summary.name}',
                        iconSize: 19,
                        onPressed: () => _confirmRenameProject(summary),
                        icon: const Icon(
                          Icons.drive_file_rename_outline_rounded,
                        ),
                      ),
                      IconButton(
                        key: ValueKey('project-search-delete-${summary.id}'),
                        tooltip: 'Supprimer ${summary.name}',
                        iconSize: 19,
                        onPressed: () => _confirmDeleteProject(summary),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final domain in impactedDomains)
                    _SearchPill(
                      key: ValueKey(
                        'project-search-card-domain-${summary.id}-${domain.id}',
                      ),
                      icon: Icons.domain_rounded,
                      label: domain.name,
                      foreground: colors.primary,
                      background: colors.primaryContainer.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  if (impactedDomains.isEmpty)
                    _SearchPill(
                      icon: Icons.domain_disabled_outlined,
                      label: 'Aucun domaine applicatif lié',
                      foreground: colors.onSurfaceVariant,
                      background: colors.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  _SearchPill(
                    icon: Icons.account_tree_outlined,
                    label:
                        '${summary.initiativeCount} init. · ${summary.specFeatureCount} feat.',
                    foreground: colors.onSurfaceVariant,
                    background: colors.surfaceContainerHighest.withValues(
                      alpha: 0.65,
                    ),
                  ),
                  _SearchPill(
                    icon: Icons.data_object_rounded,
                    label:
                        '${summary.objectCount} obj. · ${summary.ruleCount} RG',
                    foreground: colors.onSurfaceVariant,
                    background: colors.surfaceContainerHighest.withValues(
                      alpha: 0.65,
                    ),
                  ),
                  if (summary.journeyCount > 0 || summary.screenCount > 0)
                    _SearchPill(
                      icon: Icons.design_services_rounded,
                      label:
                          'UX : ${summary.journeyCount} parcours · ${summary.screenCount} écran(s)',
                      foreground: colors.onSurfaceVariant,
                      background: colors.surfaceContainerHighest.withValues(
                        alpha: 0.65,
                      ),
                    ),
                  if (summary.featureCount > 0 || summary.tddCaseCount > 0)
                    _SearchPill(
                      icon: Icons.science_rounded,
                      label:
                          'QA : ${summary.featureCount} .feature · ${summary.tddCaseCount} TDD',
                      foreground: colors.onSurfaceVariant,
                      background: colors.surfaceContainerHighest.withValues(
                        alpha: 0.65,
                      ),
                    ),
                  if (summary.wbsItemCount > 0 || summary.runItemCount > 0)
                    _SearchPill(
                      icon: Icons.calculate_rounded,
                      label:
                          'Coûts : ${summary.wbsItemCount} WBS · ${summary.runItemCount} Run',
                      foreground: colors.onSurfaceVariant,
                      background: colors.surfaceContainerHighest.withValues(
                        alpha: 0.65,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterSectionTitle extends StatelessWidget {
  const _FilterSectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: colors.primary),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({
    required this.icon,
    required this.label,
    required this.foreground,
    required this.background,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
