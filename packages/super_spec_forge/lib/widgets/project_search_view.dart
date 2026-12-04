/// Page dédiée de recherche et de filtrage des projets du workspace
/// ([ProjectSearchView]) : recherche plein texte, filtres par date, domaines
/// impactés, étape du wizard, livrables et tri multi-critères.
library;

import 'package:material_ui/material_ui.dart';

import '../models/domain_catalog.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/impact_analysis_spec.dart';
import '../models/spec_forge_stage.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_project_store.dart';

/// Champ de date utilisé par les filtres temporels de [ProjectSearchView].
enum ProjectSearchDateTarget {
  /// Filtre sur la date de dernière modification ([SpecProjectSummary.updatedAt]).
  updatedAt('Modifié le'),

  /// Filtre sur la date de création ([SpecProjectSummary.createdAt]).
  createdAt('Créé le');

  /// Construit une cible de date.
  const ProjectSearchDateTarget(this.label);

  /// Libellé affiché dans l'interface.
  final String label;
}

/// Préréglages de période de date dans [ProjectSearchView].
enum ProjectSearchDatePreset {
  /// Aucune restriction de date.
  all('Toutes les dates'),

  /// Projets du jour courant.
  today('Aujourd’hui'),

  /// Projets des 7 derniers jours.
  last7Days('7 derniers jours'),

  /// Projets des 30 derniers jours.
  last30Days('30 derniers jours'),

  /// Projets des 90 derniers jours.
  last90Days('90 derniers jours'),

  /// Projets de l'année civile courante.
  thisYear('Cette année'),

  /// Période libre sélectionnée via un sélecteur de plage de dates.
  custom('Période personnalisée');

  /// Construit un préréglage de date.
  const ProjectSearchDatePreset(this.label);

  /// Libellé affiché dans l'interface.
  final String label;
}

/// Critères de tri disponibles dans [ProjectSearchView].
enum ProjectSearchSortOrder {
  /// Dernière modification la plus récente en premier.
  updatedDesc('Modifié (récent → ancien)'),

  /// Dernière modification la plus ancienne en premier.
  updatedAsc('Modifié (ancien → récent)'),

  /// Date de création la plus récente en premier.
  createdDesc('Créé (récent → ancien)'),

  /// Ordre alphabétique croissant sur le nom.
  nameAsc('Nom (A → Z)'),

  /// Ordre alphabétique décroissant sur le nom.
  nameDesc('Nom (Z → A)'),

  /// Nombre d'objets métiers décroissant.
  objectsDesc('Plus d’objets métiers');

  /// Construit un critère de tri.
  const ProjectSearchSortOrder(this.label);

  /// Libellé affiché dans le menu de tri.
  final String label;
}

/// Filtres booléens sur les livrables produits par un projet.
enum ProjectSearchDeliverableFilter {
  /// Au moins un objet métier modélisé.
  hasObjects('Objets métiers'),

  /// Au moins une règle de gestion RG formalisée.
  hasRules('Règles RG'),

  /// Au moins un parcours ou écran UX conçu.
  hasUx('UX (parcours / écrans)'),

  /// Au moins une feature Gherkin ou un cas TDD.
  hasQa('QA (Gherkin / TDD)'),

  /// Au moins un lot WBS ou poste Run chiffré.
  hasCost('Chiffrage IT'),

  /// Projet découpé en plusieurs features.
  multiFeature('Multi-features');

  /// Construit un filtre de livrable.
  const ProjectSearchDeliverableFilter(this.label);

  /// Libellé affiché dans la puce de filtre.
  final String label;
}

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

  @override
  State<ProjectSearchView> createState() => _ProjectSearchViewState();
}

class _ProjectSearchViewState extends State<ProjectSearchView> {
  static const String _noDomainFilterId = '__no_domain__';

  final TextEditingController _queryController = TextEditingController();

  String _query = '';
  ProjectSearchDateTarget _dateTarget = ProjectSearchDateTarget.updatedAt;
  ProjectSearchDatePreset _datePreset = ProjectSearchDatePreset.all;
  DateTimeRange? _customDateRange;
  final Set<String> _selectedDomainIds = <String>{};
  SpecForgeStage? _selectedStage;
  final Set<ProjectSearchDeliverableFilter> _selectedDeliverables =
      <ProjectSearchDeliverableFilter>{};
  ProjectSearchSortOrder _sortOrder = ProjectSearchSortOrder.updatedDesc;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  DateTime get _now => (widget.nowProvider ?? DateTime.now)();

  bool get _hasActiveFilters =>
      _query.trim().isNotEmpty ||
      _datePreset != ProjectSearchDatePreset.all ||
      _selectedDomainIds.isNotEmpty ||
      _selectedStage != null ||
      _selectedDeliverables.isNotEmpty;

  void _resetFilters() {
    _queryController.clear();
    setState(() {
      _query = '';
      _dateTarget = ProjectSearchDateTarget.updatedAt;
      _datePreset = ProjectSearchDatePreset.all;
      _customDateRange = null;
      _selectedDomainIds.clear();
      _selectedStage = null;
      _selectedDeliverables.clear();
    });
  }

  /// Résout l'ensemble des identifiants de domaines fonctionnels impactés par
  /// chaque projet en croisant :
  /// 1. les empreintes de promotion (`ContractDetails.specOrigin.projectId`),
  /// 2. les synchronisations persistées dans `project.json` (`impactedDomainIds`),
  /// 3. les synchronisations temps réel du projet actif en mémoire.
  Map<String, Set<String>> _resolveImpactedDomainsByProject(
    List<SpecProjectSummary> projects,
    DomainCatalog catalog,
  ) {
    final result = <String, Set<String>>{
      for (final p in projects) p.id: <String>{...p.impactedDomainIds},
    };
    final validDomainIds = <String>{for (final d in catalog.domains) d.id};

    // 1. Promotions Design -> SpecOriginBaseline.projectId
    for (final domain in catalog.domains) {
      final contracts = domain.contracts;
      if (contracts == null) continue;
      for (final detail in contracts.details.values) {
        final originProjectId = detail.specOrigin?.projectId.trim();
        if (originProjectId != null &&
            originProjectId.isNotEmpty &&
            result.containsKey(originProjectId)) {
          result[originProjectId]!.add(domain.id);
        }
      }
    }

    // 2. Projet actif en mémoire (synchronisations Design & Event Storming)
    final activeProject = widget.controller.project;
    if (activeProject != null && result.containsKey(activeProject.id)) {
      final targetSet = result[activeProject.id]!;
      for (final feature in activeProject.allFeatures) {
        for (final baseline in feature.objectSyncBaselines.values) {
          if (baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
              baseline.sourceDomainId.trim().isNotEmpty) {
            targetSet.add(baseline.sourceDomainId.trim());
          }
        }
        for (final finding in feature.impactAnalysis.findings) {
          if (finding.status != ImpactDecisionStatus.rejected &&
              finding.targetDomainId.trim().isNotEmpty) {
            targetSet.add(finding.targetDomainId.trim());
          }
        }
        for (final doc in feature.eventStorming.documents) {
          final docDomain = doc.meta.domain.trim().toLowerCase();
          final docCtx = doc.meta.boundedContext.trim().toLowerCase();
          for (final domain in catalog.domains) {
            final nameNorm = domain.name.trim().toLowerCase();
            final codeNorm = domain.domainCode.trim().toLowerCase();
            if ((docDomain.isNotEmpty &&
                    (docDomain == nameNorm || docDomain == codeNorm)) ||
                (docCtx.isNotEmpty &&
                    (docCtx == nameNorm || docCtx == codeNorm))) {
              targetSet.add(domain.id);
            }
          }
        }
      }
    }

    // Conserve uniquement les domaines encore présents dans le catalogue.
    for (final entry in result.entries) {
      entry.value.removeWhere((id) => !validDomainIds.contains(id));
    }
    return result;
  }

  DateTime _effectiveDateOf(SpecProjectSummary summary) =>
      switch (_dateTarget) {
        ProjectSearchDateTarget.updatedAt => summary.updatedAt.toLocal(),
        ProjectSearchDateTarget.createdAt =>
          (summary.createdAt ?? summary.updatedAt).toLocal(),
      };

  bool _matchesDateFilter(SpecProjectSummary summary) {
    if (_datePreset == ProjectSearchDatePreset.all) return true;
    final date = _effectiveDateOf(summary);
    final nowLocal = _now.toLocal();
    final startOfToday = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);

    switch (_datePreset) {
      case ProjectSearchDatePreset.all:
        return true;
      case ProjectSearchDatePreset.today:
        return !date.isBefore(startOfToday);
      case ProjectSearchDatePreset.last7Days:
        return !date.isBefore(startOfToday.subtract(const Duration(days: 6)));
      case ProjectSearchDatePreset.last30Days:
        return !date.isBefore(startOfToday.subtract(const Duration(days: 29)));
      case ProjectSearchDatePreset.last90Days:
        return !date.isBefore(startOfToday.subtract(const Duration(days: 89)));
      case ProjectSearchDatePreset.thisYear:
        return date.year == nowLocal.year;
      case ProjectSearchDatePreset.custom:
        final range = _customDateRange;
        if (range == null) return true;
        final start = DateTime(
          range.start.year,
          range.start.month,
          range.start.day,
        );
        final endExclusive = DateTime(
          range.end.year,
          range.end.month,
          range.end.day,
        ).add(const Duration(days: 1));
        return !date.isBefore(start) && date.isBefore(endExclusive);
    }
  }

  bool _matchesDeliverables(SpecProjectSummary summary) {
    for (final filter in _selectedDeliverables) {
      final ok = switch (filter) {
        ProjectSearchDeliverableFilter.hasObjects => summary.objectCount > 0,
        ProjectSearchDeliverableFilter.hasRules => summary.ruleCount > 0,
        ProjectSearchDeliverableFilter.hasUx =>
          summary.journeyCount > 0 || summary.screenCount > 0,
        ProjectSearchDeliverableFilter.hasQa =>
          summary.featureCount > 0 || summary.tddCaseCount > 0,
        ProjectSearchDeliverableFilter.hasCost =>
          summary.wbsItemCount > 0 || summary.runItemCount > 0,
        ProjectSearchDeliverableFilter.multiFeature =>
          summary.specFeatureCount > 1,
      };
      if (!ok) return false;
    }
    return true;
  }

  bool _matchesQuery(
    SpecProjectSummary summary,
    Set<String> domainIds,
    Map<String, FunctionalDomain> domainById,
  ) {
    final needle = _query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    if (summary.name.toLowerCase().contains(needle) ||
        summary.initialIdea.toLowerCase().contains(needle) ||
        summary.activeFeatureName.toLowerCase().contains(needle) ||
        summary.currentStage.title.toLowerCase().contains(needle) ||
        summary.id.toLowerCase().contains(needle) ||
        (summary.folderName?.toLowerCase().contains(needle) ?? false)) {
      return true;
    }
    for (final domainId in domainIds) {
      final domain = domainById[domainId];
      if (domain != null &&
          (domain.name.toLowerCase().contains(needle) ||
              domain.domainCode.toLowerCase().contains(needle))) {
        return true;
      }
    }
    return false;
  }

  bool _matchesDomains(Set<String> projectDomainIds) {
    if (_selectedDomainIds.isEmpty) return true;
    final wantsUnassigned = _selectedDomainIds.contains(_noDomainFilterId);
    if (wantsUnassigned && projectDomainIds.isEmpty) return true;
    for (final selectedId in _selectedDomainIds) {
      if (selectedId == _noDomainFilterId) continue;
      if (projectDomainIds.contains(selectedId)) return true;
    }
    return false;
  }

  List<SpecProjectSummary> _sortProjects(List<SpecProjectSummary> items) {
    final sorted = List<SpecProjectSummary>.of(items);
    sorted.sort((a, b) => switch (_sortOrder) {
      ProjectSearchSortOrder.updatedDesc => b.updatedAt.compareTo(a.updatedAt),
      ProjectSearchSortOrder.updatedAsc => a.updatedAt.compareTo(b.updatedAt),
      ProjectSearchSortOrder.createdDesc => (b.createdAt ?? b.updatedAt)
          .compareTo(a.createdAt ?? a.updatedAt),
      ProjectSearchSortOrder.nameAsc => a.name.toLowerCase().compareTo(
        b.name.toLowerCase(),
      ),
      ProjectSearchSortOrder.nameDesc => b.name.toLowerCase().compareTo(
        a.name.toLowerCase(),
      ),
      ProjectSearchSortOrder.objectsDesc => b.objectCount.compareTo(
        a.objectCount,
      ),
    });
    return sorted;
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
    setState(() {
      _customDateRange = picked;
      _datePreset = ProjectSearchDatePreset.custom;
    });
  }

  Future<void> _activateProject(
    String projectId, {
    VoidCallback? afterOpen,
  }) async {
    await widget.controller.openProject(projectId);
    if (!mounted || widget.controller.project == null) return;
    afterOpen?.call();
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
        final projects = widget.controller.recentProjects;
        final catalog = widget.controller.domainCatalog;
        final domainById = <String, FunctionalDomain>{
          for (final d in catalog.domains) d.id: d,
        };
        final impactedByProject = _resolveImpactedDomainsByProject(
          projects,
          catalog,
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

        final filtered = _sortProjects(
          projects.where((summary) {
            final domIds = impactedByProject[summary.id] ?? const <String>{};
            if (!_matchesQuery(summary, domIds, domainById)) return false;
            if (!_matchesDateFilter(summary)) return false;
            if (!_matchesDomains(domIds)) return false;
            if (_selectedStage != null &&
                summary.currentStage != _selectedStage) {
              return false;
            }
            if (!_matchesDeliverables(summary)) return false;
            return true;
          }).toList(),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, filtered.length, projects.length),
            const Divider(height: 1),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 300,
                    child: _buildFiltersSidebar(
                      context,
                      catalog: catalog,
                      domainProjectCounts: domainProjectCounts,
                      unassignedDomainCount: unassignedDomainCount,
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
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, int filteredCount, int totalCount) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      color: colors.surfaceContainerLow,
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
            selected: <ProjectSearchDateTarget>{_dateTarget},
            onSelectionChanged: (next) {
              if (next.isNotEmpty) {
                setState(() => _dateTarget = next.first);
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
                    selected: _datePreset == preset,
                    onSelected: (_) => setState(() {
                      _datePreset = preset;
                    }),
                  ),
              ActionChip(
                key: const ValueKey('project-search-date-custom'),
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.date_range_rounded, size: 15),
                backgroundColor: _datePreset == ProjectSearchDatePreset.custom
                    ? colors.secondaryContainer
                    : null,
                label: Text(
                  _datePreset == ProjectSearchDatePreset.custom &&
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
              'Aucun domaine applicatif déclaré dans Design › Gestion des domaines applicatifs.',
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
                    selected: _selectedDomainIds.contains(domain.id),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _selectedDomainIds.add(domain.id);
                      } else {
                        _selectedDomainIds.remove(domain.id);
                      }
                    }),
                  ),
                FilterChip(
                  key: const ValueKey('project-search-domain-unassigned'),
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'Sans domaine applicatif lié ($unassignedDomainCount)',
                  ),
                  selected: _selectedDomainIds.contains(_noDomainFilterId),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _selectedDomainIds.add(_noDomainFilterId);
                    } else {
                      _selectedDomainIds.remove(_noDomainFilterId);
                    }
                  }),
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
          DropdownButtonFormField<SpecForgeStage?>(
            key: const ValueKey('project-search-stage-filter'),
            initialValue: _selectedStage,
            isExpanded: true,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
            onChanged: (value) => setState(() => _selectedStage = value),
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
                  selected: _selectedDeliverables.contains(deliverable),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _selectedDeliverables.add(deliverable);
                    } else {
                      _selectedDeliverables.remove(deliverable);
                    }
                  }),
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
            color: colors.surface,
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
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        hintText:
                            'Rechercher par nom, idée, feature, domaine applicatif ou identifiant…',
                        border: const OutlineInputBorder(),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Effacer la recherche',
                                icon: const Icon(Icons.clear_rounded, size: 17),
                                onPressed: () {
                                  _queryController.clear();
                                  setState(() => _query = '');
                                },
                              ),
                      ),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 240,
                    child: DropdownButtonFormField<ProjectSearchSortOrder>(
                      key: const ValueKey('project-search-sort-dropdown'),
                      initialValue: _sortOrder,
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
                          setState(() => _sortOrder = value);
                        }
                      },
                    ),
                  ),
                ],
              ),
              if (_hasActiveFilters)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_datePreset != ProjectSearchDatePreset.all)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          _datePreset == ProjectSearchDatePreset.custom &&
                                  _customDateRange != null
                              ? '${_dateTarget.label} : ${_formatDate(_customDateRange!.start)} → ${_formatDate(_customDateRange!.end)}'
                              : '${_dateTarget.label} : ${_datePreset.label}',
                        ),
                        onDeleted: () => setState(() {
                          _datePreset = ProjectSearchDatePreset.all;
                          _customDateRange = null;
                        }),
                      ),
                    for (final domId in _selectedDomainIds)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          domId == _noDomainFilterId
                              ? 'Sans domaine applicatif lié'
                              : 'Domaine applicatif : ${domainById[domId]?.name ?? domId}',
                        ),
                        onDeleted: () =>
                            setState(() => _selectedDomainIds.remove(domId)),
                      ),
                    if (_selectedStage != null)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('Étape : ${_selectedStage!.title}'),
                        onDeleted: () => setState(() => _selectedStage = null),
                      ),
                    for (final d in _selectedDeliverables)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(d.label),
                        onDeleted: () =>
                            setState(() => _selectedDeliverables.remove(d)),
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
          : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isActive
              ? colors.primary.withValues(alpha: 0.55)
              : colors.outlineVariant,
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
