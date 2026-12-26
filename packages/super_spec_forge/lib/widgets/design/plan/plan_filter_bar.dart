/// Barre de filtres et de ciblage dédiée au visualiseur « Plan interactif du SI » :
/// recherche textuelle, centrage Ego-Graph / chemin A→B, Domaine, Bounded Context,
/// Application, Classification DDD, Équipe, déduplication « Sans doublon »,
/// statistiques temps réel et panneau dépliable « Plus de filtres » organisé par
/// thématiques (Périmètre & Métier, Flux & Liaisons, Topologie & Affichage)
/// ([PlanFilterBar]).
///
/// Tous les filtres sélectifs prennent en charge la sélection multiple, la
/// recherche interne et le mode d'exclusion (« Sauf… »).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../../models/c4_architecture_spec.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/system_capability.dart';
import '../../../services/architecture_plan_builder.dart';

/// Barre globale de filtres et de sélection du contenu du visualiseur
/// « Plan interactif du SI ».
class PlanFilterBar extends StatefulWidget {
  /// Crée la barre de filtres du Plan.
  const PlanFilterBar({
    required this.catalog,
    required this.filters,
    required this.searchController,
    required this.onFiltersChanged,
    this.searchFocusNode,
    this.stats,
    this.activeProjectName,
    this.onSwitchToApplicationView,
    super.key,
  });

  /// Catalogue courant (alimente les listes Domaine, BC, App, Équipe, Techno…).
  final DomainCatalog catalog;

  /// État courant des filtres.
  final ArchitecturePlanFilter filters;

  /// Contrôleur du champ de recherche textuelle.
  final TextEditingController searchController;

  /// FocusNode optionnel du champ de recherche (raccourci clavier `Ctrl+F`).
  final FocusNode? searchFocusNode;

  /// Callback appelé à chaque modification d'un filtre.
  final ValueChanged<ArchitecturePlanFilter> onFiltersChanged;

  /// Statistiques en direct du graphe projeté (optionnelles).
  final PlanGraphStats? stats;

  /// Nom du projet actif, le cas échéant (affiche le calque « Impact Projet »).
  final String? activeProjectName;

  /// Callback optionnel pour basculer sur le mode plat « Par Application » lors
  /// d'un centrage sur une application.
  final VoidCallback? onSwitchToApplicationView;

  @override
  State<PlanFilterBar> createState() => _PlanFilterBarState();
}

class _PlanFilterBarState extends State<PlanFilterBar> {
  bool _showAdvanced = false;

  void _resetAll() {
    widget.searchController.clear();
    widget.onFiltersChanged(ArchitecturePlanFilter.empty);
  }

  String _labelForCanonicalKey(DomainCatalog catalog, String key) {
    if (key.startsWith('app:')) {
      return catalog.serviceById(key.substring(4))?.name ?? key;
    }
    if (key.startsWith('bc:')) {
      return catalog.boundedContextById(key.substring(3))?.name ?? key;
    }
    if (key.startsWith('dom:')) {
      final id = key.substring(4);
      return catalog.domains.where((d) => d.id == id).firstOrNull?.name ?? key;
    }
    if (key.startsWith('cap:')) {
      final id = key.substring(4);
      return catalog.enterpriseCapabilities
              .where((c) => c.id == id)
              .firstOrNull
              ?.name ??
          key;
    }
    if (key.startsWith('prod:')) {
      final id = key.substring(5);
      return catalog.products.where((p) => p.id == id).firstOrNull?.name ?? key;
    }
    if (key.startsWith('fn:')) {
      final id = key.substring(3);
      return catalog.businessFunctions
              .where((f) => f.id == id)
              .firstOrNull
              ?.name ??
          key;
    }
    if (key.startsWith('c4:')) {
      final id = key.substring(3);
      return catalog.c4Architecture.containers
              .where((c) => c.id == id)
              .firstOrNull
              ?.name ??
          key;
    }
    if (key.startsWith('actor:')) {
      final id = key.substring(6);
      return catalog.c4Architecture.actors
              .where((a) => a.id == id)
              .firstOrNull
              ?.name ??
          key;
    }
    return key;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final catalog = widget.catalog;
    final f = widget.filters.sanitizedFor(catalog);
    final teams = ArchitecturePlanFilter.availableOwnerTeams(catalog);
    final techs = ArchitecturePlanFilter.availableTechnologies(catalog);
    final scopedBcs = (f.domainIds.isEmpty || f.excludeDomainIds)
        ? catalog.boundedContexts
        : catalog.boundedContexts
              .where((bc) => f.domainIds.contains(bc.domainId))
              .toList();
    final scopedServices = (f.domainIds.isEmpty || f.excludeDomainIds)
        ? catalog.microservices
        : catalog.microservices
              .where((s) => f.domainIds.contains(s.domainId))
              .toList();
    final stats = widget.stats;
    final hasFocusOrCurationStrip =
        f.hasPivotScope ||
        f.hasPathScope ||
        f.hasCuration ||
        f.displayMode == PlanFilterDisplayMode.highlight ||
        f.includeDirectNeighbors;

    return Container(
      key: const ValueKey('plan-filter-bar'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Recherche textuelle
              SizedBox(
                width: 215,
                child: TextField(
                  key: const ValueKey('plan-search-field'),
                  controller: widget.searchController,
                  focusNode: widget.searchFocusNode,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 17),
                    hintText: 'Filtrer (nom, team, techno)…',
                    border: const OutlineInputBorder(),
                    suffixIcon: f.searchQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Effacer la recherche',
                            icon: const Icon(Icons.close, size: 15),
                            onPressed: () {
                              widget.searchController.clear();
                              widget.onFiltersChanged(
                                f.copyWith(searchQuery: ''),
                              );
                            },
                          ),
                  ),
                  onChanged: (v) =>
                      widget.onFiltersChanged(f.copyWith(searchQuery: v)),
                ),
              ),

              // Popover Centrer (Ego-Graph) & Chemin A -> B
              _PlanFocusScopeButton(
                catalog: catalog,
                filters: f,
                onFiltersChanged: widget.onFiltersChanged,
                onSwitchToApplicationView: widget.onSwitchToApplicationView,
              ),

              // Domaine (multi-choix + exclure)
              if (catalog.domains.isNotEmpty)
                _PlanMultiSelectDropdown<String>(
                  key: const ValueKey('plan-domain-filter-widget'),
                  filterId: 'domain',
                  width: 175,
                  label: 'Domaine',
                  allLabel: 'Tous les domaines',
                  options: [
                    for (final d in catalog.domains)
                      _PlanFilterOption<String>(
                        value: d.id,
                        label: d.name,
                        optionKey: d.id,
                      ),
                  ],
                  selectedValues: f.domainIds,
                  excludeMode: f.excludeDomainIds,
                  onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                    f.copyWith(excludeDomainIds: ex),
                  ),
                  onChanged: (nextDomains) {
                    final nextBcs =
                        (nextDomains.isEmpty || f.excludeDomainIds)
                        ? f.boundedContextIds
                        : f.boundedContextIds
                              .where(
                                (bcId) => nextDomains.contains(
                                  catalog.boundedContextById(bcId)?.domainId,
                                ),
                              )
                              .toSet();
                    widget.onFiltersChanged(
                      f.copyWith(
                        domainIds: nextDomains,
                        boundedContextIds: nextBcs,
                      ),
                    );
                  },
                ),

              // Bounded Context (multi-choix + exclure)
              if (scopedBcs.isNotEmpty)
                _PlanMultiSelectDropdown<String>(
                  key: const ValueKey('plan-bc-filter-widget'),
                  filterId: 'bc',
                  width: 185,
                  label: 'Bounded Context',
                  allLabel: 'Tous les contextes',
                  options: [
                    for (final bc in scopedBcs)
                      _PlanFilterOption<String>(
                        value: bc.id,
                        label: bc.name,
                        optionKey: bc.id,
                      ),
                  ],
                  selectedValues: f.boundedContextIds,
                  excludeMode: f.excludeBoundedContextIds,
                  onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                    f.copyWith(excludeBoundedContextIds: ex),
                  ),
                  onChanged: (nextBcs) => widget.onFiltersChanged(
                    f.copyWith(boundedContextIds: nextBcs),
                  ),
                ),

              // Application / Service (multi-choix + exclure)
              if (scopedServices.isNotEmpty)
                _PlanMultiSelectDropdown<String>(
                  key: const ValueKey('plan-service-filter-widget'),
                  filterId: 'service',
                  width: 185,
                  label: 'Application',
                  allLabel: 'Toutes les apps',
                  options: [
                    for (final svc in scopedServices)
                      _PlanFilterOption<String>(
                        value: svc.id,
                        label: svc.name,
                        optionKey: svc.id,
                      ),
                  ],
                  selectedValues: f.serviceIds,
                  excludeMode: f.excludeServiceIds,
                  onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                    f.copyWith(excludeServiceIds: ex),
                  ),
                  onChanged: (nextSvcs) => widget.onFiltersChanged(
                    f.copyWith(serviceIds: nextSvcs),
                  ),
                ),

              // Classification DDD (multi-choix + exclure)
              _PlanMultiSelectDropdown<CapabilityStrategicType>(
                key: const ValueKey('plan-strategic-filter-widget'),
                filterId: 'strategic',
                width: 155,
                label: 'Classification DDD',
                allLabel: 'Toutes',
                options: [
                  for (final t in CapabilityStrategicType.values)
                    _PlanFilterOption<CapabilityStrategicType>(
                      value: t,
                      label: t.label,
                      optionKey: t.name,
                    ),
                ],
                selectedValues: f.strategicTypes,
                excludeMode: f.excludeStrategicTypes,
                onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                  f.copyWith(excludeStrategicTypes: ex),
                ),
                onChanged: (next) =>
                    widget.onFiltersChanged(f.copyWith(strategicTypes: next)),
              ),

              // Équipe / Owner Team (multi-choix + exclure)
              if (teams.isNotEmpty)
                _PlanMultiSelectDropdown<String>(
                  key: const ValueKey('plan-team-filter-widget'),
                  filterId: 'team',
                  width: 165,
                  label: 'Équipe',
                  allLabel: 'Toutes les équipes',
                  options: [
                    for (final team in teams)
                      _PlanFilterOption<String>(
                        value: team,
                        label: team,
                        optionKey: team,
                      ),
                  ],
                  selectedValues: f.ownerTeams,
                  excludeMode: f.excludeOwnerTeams,
                  onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                    f.copyWith(excludeOwnerTeams: ex),
                  ),
                  onChanged: (next) =>
                      widget.onFiltersChanged(f.copyWith(ownerTeams: next)),
                ),

              // Toggle rapide « Sans doublon »
              Tooltip(
                message:
                    'Garantit que chaque application et Bounded Context n’apparaît qu’une seule fois sur le graphe',
                child: FilterChip(
                  key: const ValueKey('plan-dedup-toggle'),
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.filter_1_rounded, size: 15),
                  label: const Text('Sans doublon'),
                  selected:
                      f.deduplicationMode ==
                      PlanDeduplicationMode.uniqueCanonical,
                  onSelected: (v) => widget.onFiltersChanged(
                    f.copyWith(
                      deduplicationMode: v
                          ? PlanDeduplicationMode.uniqueCanonical
                          : PlanDeduplicationMode.allowDuplicates,
                    ),
                  ),
                ),
              ),

              // Bouton filtres avancés
              if (_showAdvanced || f.hasAdvancedFilter)
                FilledButton.tonalIcon(
                  key: const ValueKey('plan-more-filters-btn'),
                  onPressed: () =>
                      setState(() => _showAdvanced = !_showAdvanced),
                  icon: Icon(
                    _showAdvanced
                        ? Icons.expand_less_rounded
                        : Icons.tune_rounded,
                    size: 16,
                  ),
                  label: Text(
                    f.hasAdvancedFilter
                        ? 'Plus de filtres (${f.advancedActiveCount})'
                        : 'Moins de filtres',
                  ),
                )
              else
                OutlinedButton.icon(
                  key: const ValueKey('plan-more-filters-btn'),
                  onPressed: () =>
                      setState(() => _showAdvanced = !_showAdvanced),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Plus de filtres'),
                ),

              // Bouton Réinitialiser
              if (f.hasAnyFilter)
                TextButton.icon(
                  key: const ValueKey('plan-reset-filters-btn'),
                  onPressed: _resetAll,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                  label: Text('Réinitialiser (${f.activeCount})'),
                ),

              // Compteur live avant/après
              if (stats != null &&
                  (stats.totalApplications > 0 || stats.totalEdges > 0))
                Container(
                  key: const ValueKey('plan-stats-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.65,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Text(
                    '${stats.visibleApplications}/${stats.totalApplications} app · '
                    '${stats.visibleEdges}/${stats.totalEdges} flux',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),

          // Bandeau contextuel actif (Pivots Ego-Graph, Chemin A->B, Curation, Surligner)
          if (hasFocusOrCurationStrip) _buildFocusAndCurationStrip(f, catalog),

          // Rappel compact des filtres avancés actifs lorsqu'ils sont repliés
          if (!_showAdvanced && f.hasAdvancedFilter)
            _buildActiveAdvancedChips(f, catalog),

          // Panneau avancé structuré par thématiques
          if (_showAdvanced)
            Container(
              key: const ValueKey('plan-advanced-filters-row'),
              padding: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  // Groupe 1 : Périmètre & Architecture
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _SectionTag(label: 'Métier & Types'),
                      if (catalog.enterpriseCapabilities.isNotEmpty)
                        _PlanMultiSelectDropdown<String>(
                          key: const ValueKey('plan-capability-filter-widget'),
                          filterId: 'capability',
                          width: 175,
                          label: 'Capability',
                          allLabel: 'Toutes les capabilities',
                          options: [
                            for (final c in catalog.enterpriseCapabilities)
                              _PlanFilterOption<String>(
                                value: c.id,
                                label: c.name,
                                optionKey: c.id,
                              ),
                          ],
                          selectedValues: f.capabilityIds,
                          excludeMode: f.excludeCapabilityIds,
                          onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                            f.copyWith(excludeCapabilityIds: ex),
                          ),
                          onChanged: (next) => widget.onFiltersChanged(
                            f.copyWith(capabilityIds: next),
                          ),
                        ),
                      if (catalog.businessFunctions.isNotEmpty)
                        _PlanMultiSelectDropdown<String>(
                          key: const ValueKey('plan-function-filter-widget'),
                          filterId: 'function',
                          width: 170,
                          label: 'Fonction métier',
                          allLabel: 'Toutes les fonctions',
                          options: [
                            for (final fn in catalog.businessFunctions)
                              _PlanFilterOption<String>(
                                value: fn.id,
                                label: fn.name,
                                optionKey: fn.id,
                              ),
                          ],
                          selectedValues: f.businessFunctionIds,
                          excludeMode: f.excludeBusinessFunctionIds,
                          onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                            f.copyWith(excludeBusinessFunctionIds: ex),
                          ),
                          onChanged: (next) => widget.onFiltersChanged(
                            f.copyWith(businessFunctionIds: next),
                          ),
                        ),
                      if (catalog.products.isNotEmpty)
                        _PlanMultiSelectDropdown<String>(
                          key: const ValueKey('plan-product-filter-widget'),
                          filterId: 'product',
                          width: 165,
                          label: 'Produit',
                          allLabel: 'Tous les produits',
                          options: [
                            for (final p in catalog.products)
                              _PlanFilterOption<String>(
                                value: p.id,
                                label: p.name,
                                optionKey: p.id,
                              ),
                          ],
                          selectedValues: f.productIds,
                          excludeMode: f.excludeProductIds,
                          onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                            f.copyWith(excludeProductIds: ex),
                          ),
                          onChanged: (next) => widget.onFiltersChanged(
                            f.copyWith(productIds: next),
                          ),
                        ),
                      _PlanMultiSelectDropdown<CapabilityMaturity>(
                        key: const ValueKey('plan-maturity-filter-widget'),
                        filterId: 'maturity',
                        width: 155,
                        label: 'Maturité',
                        allLabel: 'Toutes',
                        options: [
                          for (final m in CapabilityMaturity.values)
                            _PlanFilterOption<CapabilityMaturity>(
                              value: m,
                              label: m.label,
                              optionKey: m.name,
                            ),
                        ],
                        selectedValues: f.maturities,
                        excludeMode: f.excludeMaturities,
                        onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                          f.copyWith(excludeMaturities: ex),
                        ),
                        onChanged: (next) => widget.onFiltersChanged(
                          f.copyWith(maturities: next),
                        ),
                      ),
                      if (techs.isNotEmpty)
                        _PlanMultiSelectDropdown<String>(
                          key: const ValueKey('plan-tech-filter-widget'),
                          filterId: 'tech',
                          width: 165,
                          label: 'Technologie',
                          allLabel: 'Toutes les technos',
                          options: [
                            for (final t in techs)
                              _PlanFilterOption<String>(
                                value: t,
                                label: t,
                                optionKey: t,
                              ),
                          ],
                          selectedValues: f.technologies,
                          excludeMode: f.excludeTechnologies,
                          onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                            f.copyWith(excludeTechnologies: ex),
                          ),
                          onChanged: (next) => widget.onFiltersChanged(
                            f.copyWith(technologies: next),
                          ),
                        ),
                      _PlanMultiSelectDropdown<DomainSystemKind>(
                        key: const ValueKey('plan-system-kind-filter-widget'),
                        filterId: 'system-kind',
                        width: 175,
                        label: 'Type d’applicatif',
                        allLabel: 'Tous les types',
                        options: [
                          for (final k in DomainSystemKind.values)
                            _PlanFilterOption<DomainSystemKind>(
                              value: k,
                              label: k.label,
                              optionKey: k.name,
                            ),
                        ],
                        selectedValues: f.systemKinds,
                        excludeMode: f.excludeSystemKinds,
                        onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                          f.copyWith(excludeSystemKinds: ex),
                        ),
                        onChanged: (next) => widget.onFiltersChanged(
                          f.copyWith(systemKinds: next),
                        ),
                      ),
                      _PlanMultiSelectDropdown<C4ContainerKind>(
                        key: const ValueKey('plan-c4-kind-filter-widget'),
                        filterId: 'c4-kind',
                        width: 165,
                        label: 'Type C4',
                        allLabel: 'Tous les conteneurs',
                        options: [
                          for (final k in C4ContainerKind.values)
                            _PlanFilterOption<C4ContainerKind>(
                              value: k,
                              label: k.label,
                              optionKey: k.name,
                            ),
                        ],
                        selectedValues: f.c4ContainerKinds,
                        excludeMode: f.excludeC4ContainerKinds,
                        onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                          f.copyWith(excludeC4ContainerKinds: ex),
                        ),
                        onChanged: (next) => widget.onFiltersChanged(
                          f.copyWith(c4ContainerKinds: next),
                        ),
                      ),
                      _PlanMultiSelectDropdown<PlanNodeKind>(
                        key: const ValueKey('plan-node-kind-filter-widget'),
                        filterId: 'node-kind',
                        width: 170,
                        label: 'Type d’élément',
                        allLabel: 'Tous les éléments',
                        options: [
                          for (final k in PlanNodeKind.values)
                            if (k != PlanNodeKind.enterprise)
                              _PlanFilterOption<PlanNodeKind>(
                                value: k,
                                label: k.label,
                                optionKey: k.name,
                              ),
                        ],
                        selectedValues: f.nodeKinds,
                        excludeMode: f.excludeNodeKinds,
                        onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                          f.copyWith(excludeNodeKinds: ex),
                        ),
                        onChanged: (next) => widget.onFiltersChanged(
                          f.copyWith(nodeKinds: next),
                        ),
                      ),
                    ],
                  ),

                  // Groupe 2 : Flux & Liaisons
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _SectionTag(label: 'Flux & Liaisons'),
                      _PlanMultiSelectDropdown<PlanEdgeKind>(
                        key: const ValueKey('plan-edge-kind-filter-widget'),
                        filterId: 'edge-kind',
                        width: 165,
                        label: 'Nature du flux',
                        allLabel: 'Toutes natures',
                        options: [
                          for (final k in PlanEdgeKind.values)
                            _PlanFilterOption<PlanEdgeKind>(
                              value: k,
                              label: k.label,
                              optionKey: k.name,
                            ),
                        ],
                        selectedValues: f.edgeKinds,
                        excludeMode: f.excludeEdgeKinds,
                        onExcludeModeChanged: (ex) => widget.onFiltersChanged(
                          f.copyWith(excludeEdgeKinds: ex),
                        ),
                        onChanged: (next) => widget.onFiltersChanged(
                          f.copyWith(edgeKinds: next),
                        ),
                      ),
                      _PlanMultiSelectDropdown<DddRelationType>(
                        key: const ValueKey('plan-relation-type-filter-widget'),
                        filterId: 'relation-type',
                        width: 185,
                        label: 'Pattern DDD',
                        allLabel: 'Tous les patterns',
                        options: [
                          for (final r in DddRelationType.values)
                            _PlanFilterOption<DddRelationType>(
                              value: r,
                              label: '${r.shortCode} · ${r.label}',
                              optionKey: r.name,
                            ),
                        ],
                        selectedValues: f.relationTypes,
                        onChanged: (next) => widget.onFiltersChanged(
                          f.copyWith(relationTypes: next),
                        ),
                      ),
                      _PlanMultiSelectDropdown<ContextDependencyMode>(
                        key: const ValueKey('plan-dep-mode-filter-widget'),
                        filterId: 'dep-mode',
                        width: 170,
                        label: 'Mode d’échange',
                        allLabel: 'Tous les modes',
                        options: [
                          for (final m in ContextDependencyMode.values)
                            _PlanFilterOption<ContextDependencyMode>(
                              value: m,
                              label: m.label,
                              optionKey: m.name,
                            ),
                        ],
                        selectedValues: f.dependencyModes,
                        onChanged: (next) => widget.onFiltersChanged(
                          f.copyWith(dependencyModes: next),
                        ),
                      ),
                      _PlanMultiSelectDropdown<ContextDependencyCriticality>(
                        key: const ValueKey('plan-criticality-filter-widget'),
                        filterId: 'criticality',
                        width: 145,
                        label: 'Criticité',
                        allLabel: 'Toutes',
                        options: [
                          for (final c in ContextDependencyCriticality.values)
                            _PlanFilterOption<ContextDependencyCriticality>(
                              value: c,
                              label: c.label,
                              optionKey: c.name,
                            ),
                        ],
                        selectedValues: f.criticalities,
                        onChanged: (next) => widget.onFiltersChanged(
                          f.copyWith(criticalities: next),
                        ),
                      ),
                      // Niveau de remontée des flèches
                      DropdownButtonHideUnderline(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: f.edgeRollupLevel != PlanEdgeRollupLevel.auto
                                  ? colors.primary
                                  : colors.outlineVariant,
                            ),
                          ),
                          child: DropdownButton<PlanEdgeRollupLevel>(
                            key: const ValueKey('plan-edge-rollup-dropdown'),
                            value: f.edgeRollupLevel,
                            isDense: true,
                            items: [
                              for (final lvl in PlanEdgeRollupLevel.values)
                                DropdownMenuItem<PlanEdgeRollupLevel>(
                                  value: lvl,
                                  child: Text(
                                    'Flèches : ${lvl.label}',
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              widget.onFiltersChanged(
                                f.copyWith(edgeRollupLevel: v),
                              );
                            },
                          ),
                        ),
                      ),
                      FilterChip(
                        key: const ValueKey('plan-inter-container-edges-chip'),
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.call_split_rounded, size: 14),
                        label: const Text('Inter-conteneurs'),
                        tooltip:
                            'Masquer les liaisons internes à un même conteneur parent',
                        selected: f.interContainerEdgesOnly,
                        onSelected: (v) => widget.onFiltersChanged(
                          f.copyWith(interContainerEdgesOnly: v),
                        ),
                      ),
                    ],
                  ),

                  // Groupe 3 : Topologie & Affichage
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _SectionTag(label: 'Topologie'),
                      SegmentedButton<PlanFilterDisplayMode>(
                        key: const ValueKey('plan-display-mode-toggle'),
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        showSelectedIcon: false,
                        segments: [
                          for (final dm in PlanFilterDisplayMode.values)
                            ButtonSegment<PlanFilterDisplayMode>(
                              value: dm,
                              label: Text(
                                dm.label,
                                style: const TextStyle(fontSize: 12),
                              ),
                              tooltip: dm.description,
                            ),
                        ],
                        selected: {f.displayMode},
                        onSelectionChanged: (s) => widget.onFiltersChanged(
                          f.copyWith(displayMode: s.first),
                        ),
                      ),
                      FilterChip(
                        key: const ValueKey('plan-include-neighbors-chip'),
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.share_outlined, size: 14),
                        label: const Text('+ Voisins directs'),
                        tooltip:
                            'Afficher en contexte grisé les voisins directs externes au filtre',
                        selected: f.includeDirectNeighbors,
                        onSelected: (v) => widget.onFiltersChanged(
                          f.copyWith(includeDirectNeighbors: v),
                        ),
                      ),
                      FilterChip(
                        key: const ValueKey('plan-hide-isolated-chip'),
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.link_rounded, size: 14),
                        label: const Text('Sans isolées (0 flux)'),
                        tooltip:
                            'Masquer les boîtes sans aucune liaison dans la vue courante',
                        selected: f.hideIsolatedNodes,
                        onSelected: (v) => widget.onFiltersChanged(
                          f.copyWith(hideIsolatedNodes: v),
                        ),
                      ),
                      // Hubs >= N
                      DropdownButtonHideUnderline(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: f.minConnections > 0
                                  ? colors.primary
                                  : colors.outlineVariant,
                            ),
                          ),
                          child: DropdownButton<int>(
                            key: const ValueKey('plan-min-connections-dropdown'),
                            value: f.minConnections,
                            isDense: true,
                            items: const [
                              DropdownMenuItem<int>(
                                value: 0,
                                child: Text('Hubs : Tous'),
                              ),
                              DropdownMenuItem<int>(
                                value: 2,
                                child: Text('Hubs ≥ 2 flux'),
                              ),
                              DropdownMenuItem<int>(
                                value: 3,
                                child: Text('Hubs ≥ 3 flux'),
                              ),
                              DropdownMenuItem<int>(
                                value: 5,
                                child: Text('Hubs ≥ 5 flux'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              widget.onFiltersChanged(
                                f.copyWith(minConnections: v),
                              );
                            },
                          ),
                        ),
                      ),
                      // Couleur thématique / Heatmap
                      DropdownButtonHideUnderline(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: f.colorMode != PlanColorMode.strategicDdd
                                  ? colors.primary
                                  : colors.outlineVariant,
                            ),
                          ),
                          child: DropdownButton<PlanColorMode>(
                            key: const ValueKey('plan-color-mode-dropdown'),
                            value: f.colorMode,
                            isDense: true,
                            items: [
                              for (final cm in PlanColorMode.values)
                                DropdownMenuItem<PlanColorMode>(
                                  value: cm,
                                  child: Text(
                                    'Couleur : ${cm.label}',
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              widget.onFiltersChanged(
                                f.copyWith(colorMode: v),
                              );
                            },
                          ),
                        ),
                      ),
                      // Calque d'impact Projet actif
                      if (widget.activeProjectName != null &&
                          widget.activeProjectName!.trim().isNotEmpty)
                        Tooltip(
                          message:
                              'Isoler ou surligner les actifs SI impactés par le projet actif « ${widget.activeProjectName} »',
                          child: FilterChip(
                            key: const ValueKey('plan-project-impact-filter'),
                            visualDensity: VisualDensity.compact,
                            selected: f.projectImpactOnly,
                            avatar: const Icon(
                              Icons.rocket_launch_outlined,
                              size: 14,
                            ),
                            label: Text(
                              'Impact : ${widget.activeProjectName}',
                              overflow: TextOverflow.ellipsis,
                            ),
                            onSelected: (v) => widget.onFiltersChanged(
                              f.copyWith(projectImpactOnly: v),
                            ),
                          ),
                        ),
                      // Orphelins / Non rattachés
                      Tooltip(
                        message:
                            'Afficher uniquement les éléments non rattachés '
                            '(capabilities sans BC, BC sans applicatif, '
                            'applicatifs internes sans BC, conteneurs C4 sans BC)',
                        child: FilterChip(
                          key: const ValueKey('plan-unlinked-filter'),
                          visualDensity: VisualDensity.compact,
                          selected: f.unlinkedOnly,
                          avatar: const Icon(Icons.link_off_rounded, size: 15),
                          label: const Text('Non rattachés'),
                          onSelected: (v) => widget.onFiltersChanged(
                            f.copyWith(unlinkedOnly: v),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFocusAndCurationStrip(
    ArchitecturePlanFilter f,
    DomainCatalog catalog,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Wrap(
      key: const ValueKey('plan-focus-curation-strip'),
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (f.hasPivotScope) ...[
          for (final key in f.pivotEntityKeys)
            InputChip(
              key: ValueKey('plan-pivot-chip-$key'),
              visualDensity: VisualDensity.compact,
              avatar: Icon(Icons.my_location_rounded,
                  size: 14, color: colors.primary),
              backgroundColor: colors.primaryContainer.withValues(alpha: 0.45),
              label: Text(
                'Centré : ${_labelForCanonicalKey(catalog, key)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              onDeleted: () {
                final next = Set<String>.of(f.pivotEntityKeys)..remove(key);
                widget.onFiltersChanged(f.copyWith(pivotEntityKeys: next));
              },
            ),
          // Contrôle rapide du rayon en sauts
          DropdownButtonHideUnderline(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.primary.withValues(alpha: 0.5)),
              ),
              child: DropdownButton<int>(
                key: const ValueKey('plan-pivot-hops-dropdown'),
                value: f.neighborhoodHops,
                isDense: true,
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Pivot seul')),
                  DropdownMenuItem(value: 1, child: Text('±1 saut')),
                  DropdownMenuItem(value: 2, child: Text('±2 sauts')),
                  DropdownMenuItem(value: 3, child: Text('±3 sauts')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  widget.onFiltersChanged(f.copyWith(neighborhoodHops: v));
                },
              ),
            ),
          ),
          // Contrôle rapide de direction
          DropdownButtonHideUnderline(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.primary.withValues(alpha: 0.5)),
              ),
              child: DropdownButton<PlanNeighborhoodDirection>(
                key: const ValueKey('plan-pivot-direction-dropdown'),
                value: f.neighborhoodDirection,
                isDense: true,
                items: [
                  for (final dir in PlanNeighborhoodDirection.values)
                    DropdownMenuItem(
                      value: dir,
                      child: Text('${dir.shortSymbol} ${dir.label}'),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  widget.onFiltersChanged(f.copyWith(neighborhoodDirection: v));
                },
              ),
            ),
          ),
        ],
        if (f.hasPathScope)
          () {
            final notFound = widget.stats?.pathFound == false;
            return InputChip(
              key: const ValueKey('plan-path-chip'),
              visualDensity: VisualDensity.compact,
              avatar: Icon(
                notFound ? Icons.warning_amber_rounded : Icons.alt_route_rounded,
                size: 14,
                color: notFound ? colors.error : colors.tertiary,
              ),
              backgroundColor: notFound
                  ? colors.errorContainer.withValues(alpha: 0.45)
                  : colors.tertiaryContainer.withValues(alpha: 0.45),
              label: Text(
                notFound
                    ? 'Aucun chemin (≤ ${f.pathMaxHops} sauts) : '
                          '${_labelForCanonicalKey(catalog, f.pathSourceEntityKey!)} '
                          '↛ ${_labelForCanonicalKey(catalog, f.pathTargetEntityKey!)}'
                    : 'Chemin : ${_labelForCanonicalKey(catalog, f.pathSourceEntityKey!)} '
                          '→ ${_labelForCanonicalKey(catalog, f.pathTargetEntityKey!)}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: notFound ? colors.onErrorContainer : null,
                ),
              ),
              onDeleted: () => widget.onFiltersChanged(
                f.copyWith(
                  clearPathSourceEntityKey: true,
                  clearPathTargetEntityKey: true,
                ),
              ),
            );
          }(),
        if (f.displayMode == PlanFilterDisplayMode.highlight)
          InputChip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.highlight_rounded, size: 14),
            label: const Text('Mode : Surligner'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(displayMode: PlanFilterDisplayMode.isolate),
            ),
          ),
        if (f.includeDirectNeighbors)
          InputChip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.share_outlined, size: 14),
            label: const Text('+ Voisins directs'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(includeDirectNeighbors: false),
            ),
          ),
        if (f.pinnedEntityKeys.isNotEmpty)
          InputChip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.push_pin_rounded, size: 14),
            label: Text('${f.pinnedEntityKeys.length} épinglée(s)'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(pinnedEntityKeys: const <String>{}),
            ),
          ),
        if (f.hiddenEntityKeys.isNotEmpty)
          InputChip(
            key: const ValueKey('plan-hidden-nodes-chip'),
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.visibility_off_outlined, size: 14),
            label: Text('${f.hiddenEntityKeys.length} masquée(s)'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(hiddenEntityKeys: const <String>{}),
            ),
          ),
        if (f.expandedNeighborKeys.isNotEmpty)
          InputChip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.hub_outlined, size: 14),
            label: Text(
              '${f.expandedNeighborKeys.length} voisinage(s) déplié(s)',
            ),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(expandedNeighborKeys: const <String>{}),
            ),
          ),
      ],
    );
  }

  Widget _buildActiveAdvancedChips(
    ArchitecturePlanFilter f,
    DomainCatalog catalog,
  ) => Wrap(
    key: const ValueKey('plan-active-advanced-chips'),
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final capId in f.capabilityIds)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(
            '${f.excludeCapabilityIds ? 'Sauf cap.' : 'Capability'} : '
            '${catalog.enterpriseCapabilities.where((c) => c.id == capId).firstOrNull?.name ?? capId}',
          ),
          onDeleted: () {
            final next = Set<String>.of(f.capabilityIds)..remove(capId);
            widget.onFiltersChanged(
              f.copyWith(
                capabilityIds: next,
                excludeCapabilityIds: next.isEmpty
                    ? false
                    : f.excludeCapabilityIds,
              ),
            );
          },
        ),
      for (final fnId in f.businessFunctionIds)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(
            '${f.excludeBusinessFunctionIds ? 'Sauf fonction' : 'Fonction'} : '
            '${catalog.businessFunctions.where((fn) => fn.id == fnId).firstOrNull?.name ?? fnId}',
          ),
          onDeleted: () {
            final next = Set<String>.of(f.businessFunctionIds)..remove(fnId);
            widget.onFiltersChanged(
              f.copyWith(
                businessFunctionIds: next,
                excludeBusinessFunctionIds: next.isEmpty
                    ? false
                    : f.excludeBusinessFunctionIds,
              ),
            );
          },
        ),
      for (final prodId in f.productIds)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(
            '${f.excludeProductIds ? 'Sauf produit' : 'Produit'} : '
            '${catalog.products.where((p) => p.id == prodId).firstOrNull?.name ?? prodId}',
          ),
          onDeleted: () {
            final next = Set<String>.of(f.productIds)..remove(prodId);
            widget.onFiltersChanged(
              f.copyWith(
                productIds: next,
                excludeProductIds: next.isEmpty ? false : f.excludeProductIds,
              ),
            );
          },
        ),
      for (final m in CapabilityMaturity.values)
        if (f.maturities.contains(m))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              '${f.excludeMaturities ? 'Sauf maturité' : 'Maturité'} : ${m.label}',
            ),
            onDeleted: () {
              final next = Set.of(f.maturities)..remove(m);
              widget.onFiltersChanged(
                f.copyWith(
                  maturities: next,
                  excludeMaturities: next.isEmpty ? false : f.excludeMaturities,
                ),
              );
            },
          ),
      for (final t in f.technologies)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(
            '${f.excludeTechnologies ? 'Sauf techno' : 'Techno'} : $t',
          ),
          onDeleted: () {
            final next = Set.of(f.technologies)..remove(t);
            widget.onFiltersChanged(
              f.copyWith(
                technologies: next,
                excludeTechnologies: next.isEmpty
                    ? false
                    : f.excludeTechnologies,
              ),
            );
          },
        ),
      for (final k in PlanEdgeKind.values)
        if (f.edgeKinds.contains(k))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              '${f.excludeEdgeKinds ? 'Sauf flux' : 'Flux'} : ${k.label}',
            ),
            onDeleted: () {
              final next = Set.of(f.edgeKinds)..remove(k);
              widget.onFiltersChanged(
                f.copyWith(
                  edgeKinds: next,
                  excludeEdgeKinds: next.isEmpty ? false : f.excludeEdgeKinds,
                ),
              );
            },
          ),
      for (final r in DddRelationType.values)
        if (f.relationTypes.contains(r))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text('Pattern : ${r.shortCode}'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(relationTypes: Set.of(f.relationTypes)..remove(r)),
            ),
          ),
      for (final m in ContextDependencyMode.values)
        if (f.dependencyModes.contains(m))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text('Mode : ${m.shortLabel}'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(
                dependencyModes: Set.of(f.dependencyModes)..remove(m),
              ),
            ),
          ),
      for (final c in ContextDependencyCriticality.values)
        if (f.criticalities.contains(c))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text('Criticité : ${c.label}'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(criticalities: Set.of(f.criticalities)..remove(c)),
            ),
          ),
      for (final k in DomainSystemKind.values)
        if (f.systemKinds.contains(k))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              '${f.excludeSystemKinds ? 'Sauf app' : 'Applicatif'} : ${k.shortLabel}',
            ),
            onDeleted: () {
              final next = Set.of(f.systemKinds)..remove(k);
              widget.onFiltersChanged(
                f.copyWith(
                  systemKinds: next,
                  excludeSystemKinds: next.isEmpty
                      ? false
                      : f.excludeSystemKinds,
                ),
              );
            },
          ),
      for (final k in C4ContainerKind.values)
        if (f.c4ContainerKinds.contains(k))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              '${f.excludeC4ContainerKinds ? 'Sauf C4' : 'C4'} : ${k.shortLabel}',
            ),
            onDeleted: () {
              final next = Set.of(f.c4ContainerKinds)..remove(k);
              widget.onFiltersChanged(
                f.copyWith(
                  c4ContainerKinds: next,
                  excludeC4ContainerKinds: next.isEmpty
                      ? false
                      : f.excludeC4ContainerKinds,
                ),
              );
            },
          ),
      for (final k in PlanNodeKind.values)
        if (f.nodeKinds.contains(k))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              '${f.excludeNodeKinds ? 'Sauf' : 'Élément'} : ${k.label}',
            ),
            onDeleted: () {
              final next = Set.of(f.nodeKinds)..remove(k);
              widget.onFiltersChanged(
                f.copyWith(
                  nodeKinds: next,
                  excludeNodeKinds: next.isEmpty ? false : f.excludeNodeKinds,
                ),
              );
            },
          ),
      if (f.colorMode != PlanColorMode.strategicDdd)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Couleur : ${f.colorMode.label}'),
          onDeleted: () => widget.onFiltersChanged(
            f.copyWith(colorMode: PlanColorMode.strategicDdd),
          ),
        ),
      if (f.projectImpactOnly)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(
            'Impact : ${widget.activeProjectName ?? 'Projet actif'}',
          ),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(projectImpactOnly: false)),
        ),
      if (f.hideIsolatedNodes)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: const Text('Sans isolées'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(hideIsolatedNodes: false)),
        ),
      if (f.minConnections > 0)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Hubs ≥ ${f.minConnections}'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(minConnections: 0)),
        ),
      if (f.interContainerEdgesOnly)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: const Text('Inter-conteneurs'),
          onDeleted: () => widget.onFiltersChanged(
            f.copyWith(interContainerEdgesOnly: false),
          ),
        ),
      if (f.edgeRollupLevel != PlanEdgeRollupLevel.auto)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Flèches : ${f.edgeRollupLevel.label}'),
          onDeleted: () => widget.onFiltersChanged(
            f.copyWith(edgeRollupLevel: PlanEdgeRollupLevel.auto),
          ),
        ),
      if (f.edgeHoverVisibility != PlanEdgeHoverVisibility.always)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Liens : ${f.edgeHoverVisibility.shortLabel}'),
          onDeleted: () => widget.onFiltersChanged(
            f.copyWith(edgeHoverVisibility: PlanEdgeHoverVisibility.always),
          ),
        ),
      if (f.cardSizeMode != PlanCardSizeMode.comfortable)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Cartes : ${f.cardSizeMode.shortLabel}'),
          onDeleted: () => widget.onFiltersChanged(
            f.copyWith(cardSizeMode: PlanCardSizeMode.comfortable),
          ),
        ),
      if (f.unlinkedOnly)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: const Text('Non rattachés'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(unlinkedOnly: false)),
        ),
    ],
  );
}

class _SectionTag extends StatelessWidget {
  const _SectionTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: 96,
      child: Text(
        label.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _PlanFilterOption<T> {
  const _PlanFilterOption({
    required this.value,
    required this.label,
    required this.optionKey,
  });

  final T value;
  final String label;
  final String optionKey;
}

class _PlanMultiSelectDropdown<T> extends StatefulWidget {
  const _PlanMultiSelectDropdown({
    required this.filterId,
    required this.width,
    required this.label,
    required this.allLabel,
    required this.options,
    required this.selectedValues,
    required this.onChanged,
    this.excludeMode = false,
    this.onExcludeModeChanged,
    super.key,
  });

  final String filterId;
  final double width;
  final String label;
  final String allLabel;
  final List<_PlanFilterOption<T>> options;
  final Set<T> selectedValues;
  final ValueChanged<Set<T>> onChanged;
  final bool excludeMode;
  final ValueChanged<bool>? onExcludeModeChanged;

  @override
  State<_PlanMultiSelectDropdown<T>> createState() =>
      _PlanMultiSelectDropdownState<T>();
}

class _PlanMultiSelectDropdownState<T>
    extends State<_PlanMultiSelectDropdown<T>> {
  final MenuController _menuController = MenuController();
  final TextEditingController _searchCtrl = TextEditingController();
  bool _noneSelected = false;
  String _search = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _PlanMultiSelectDropdown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedValues.isNotEmpty) {
      _noneSelected = false;
    } else if (!_menuController.isOpen) {
      _noneSelected = false;
    }
  }

  bool get _isExclude => widget.excludeMode;

  bool get _isAllChecked =>
      !_isExclude &&
      !_noneSelected &&
      (widget.selectedValues.isEmpty ||
          (widget.options.isNotEmpty &&
              widget.options.every(
                (opt) => widget.selectedValues.contains(opt.value),
              )));

  Set<T> get _effectiveSelectedValues {
    if (_isExclude) {
      return Set<T>.of(widget.selectedValues);
    }
    if (_noneSelected) return <T>{};
    if (widget.selectedValues.isEmpty) {
      return <T>{for (final opt in widget.options) opt.value};
    }
    return Set<T>.of(widget.selectedValues);
  }

  void _toggleOption(T value) {
    if (_isExclude) {
      final next = Set<T>.of(widget.selectedValues);
      if (!next.add(value)) {
        next.remove(value);
      }
      widget.onChanged(next);
      if (next.isEmpty) {
        widget.onExcludeModeChanged?.call(false);
      }
      return;
    }
    final next = _effectiveSelectedValues;
    if (!next.add(value)) {
      next.remove(value);
    }
    if (next.isEmpty) {
      setState(() => _noneSelected = true);
      if (widget.selectedValues.isNotEmpty) {
        widget.onChanged(<T>{});
      }
      return;
    }
    setState(() => _noneSelected = false);
    if (next.length == widget.options.length) {
      if (widget.selectedValues.isNotEmpty) {
        widget.onChanged(<T>{});
      }
      return;
    }
    widget.onChanged(next);
  }

  void _selectAll({bool closeMenu = false}) {
    setState(() => _noneSelected = false);
    if (_isExclude) {
      widget.onExcludeModeChanged?.call(false);
    }
    if (widget.selectedValues.isNotEmpty) {
      widget.onChanged(<T>{});
    }
    if (closeMenu) {
      _menuController.close();
    }
  }

  void _deselectAll() {
    if (_isExclude) {
      if (widget.selectedValues.isNotEmpty) {
        widget.onChanged(<T>{});
      }
      return;
    }
    setState(() => _noneSelected = true);
    if (widget.selectedValues.isNotEmpty) {
      widget.onChanged(<T>{});
    }
  }

  void _invertSelection() {
    final current = _effectiveSelectedValues;
    final inverted = <T>{
      for (final opt in widget.options)
        if (!current.contains(opt.value)) opt.value,
    };
    if (_isExclude) {
      widget.onChanged(inverted);
      return;
    }
    if (inverted.isEmpty) {
      _deselectAll();
    } else if (inverted.length == widget.options.length) {
      _selectAll();
    } else {
      setState(() => _noneSelected = false);
      widget.onChanged(inverted);
    }
  }

  double _computeMenuWidth(BuildContext context, TextStyle? baseStyle) {
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final measureStyle = (baseStyle ?? const TextStyle(fontSize: 14)).copyWith(
      fontWeight: FontWeight.w600,
    );

    double measureText(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: measureStyle),
        maxLines: 1,
        textDirection: textDirection,
        textScaler: textScaler,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    var idealWidth = math.max(widget.width, 300.0);
    idealWidth = math.max(idealWidth, measureText(widget.allLabel) + 120.0);
    for (final opt in widget.options) {
      idealWidth = math.max(idealWidth, measureText(opt.label) + 84.0);
    }

    final viewportWidth = MediaQuery.sizeOf(context).width;
    final maxWidth = math.min(math.max(viewportWidth - 32.0, 300.0), 520.0);
    final minWidth = math.min(math.max(widget.width, 300.0), maxWidth);
    return idealWidth.clamp(minWidth, maxWidth).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isAllChecked = _isAllChecked;
    final isNoneChecked = !_isExclude && _noneSelected;
    final effectiveSelected = _effectiveSelectedValues;
    final selectedLabels = <String>[
      for (final opt in widget.options)
        if (effectiveSelected.contains(opt.value)) opt.label,
    ];
    final isExcludeActive = _isExclude && selectedLabels.isNotEmpty;
    final hasPartialSelection =
        isExcludeActive ||
        (!_isExclude &&
            !isAllChecked &&
            !isNoneChecked &&
            selectedLabels.isNotEmpty);

    final displayText = isExcludeActive
        ? 'Sauf : ${selectedLabels.join(', ')}'
        : (isNoneChecked
              ? 'Aucun sélectionné'
              : (isAllChecked || (_isExclude && selectedLabels.isEmpty)
                    ? widget.allLabel
                    : selectedLabels.join(', ')));
    final tooltipText = isExcludeActive
        ? '${widget.label} (exclu) : ${selectedLabels.join(', ')}'
        : (hasPartialSelection
              ? '${widget.label} : ${selectedLabels.join(', ')}'
              : widget.label);
    final menuWidth = _computeMenuWidth(context, theme.textTheme.bodyMedium);
    final searchLower = _search.trim().toLowerCase();
    final visibleOptions = searchLower.isEmpty
        ? widget.options
        : widget.options
              .where((o) => o.label.toLowerCase().contains(searchLower))
              .toList();
    final activeAccent = isExcludeActive ? colors.error : colors.primary;

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 4),
      onOpen: () => setState(() {}),
      onClose: () => setState(() {
        if (widget.selectedValues.isEmpty) {
          _noneSelected = false;
        }
        if (_search.isNotEmpty) {
          _search = '';
          _searchCtrl.clear();
        }
      }),
      style: MenuStyle(
        maximumSize: WidgetStatePropertyAll<Size>(Size(menuWidth + 16, 480)),
        minimumSize: WidgetStatePropertyAll<Size>(Size(menuWidth, 0)),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(vertical: 4),
        ),
      ),
      menuChildren: [
        // Switch Inclure / Exclure (Sauf…)
        if (widget.onExcludeModeChanged != null)
          SizedBox(
            width: menuWidth,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<bool>(
                      key: ValueKey('plan-${widget.filterId}-exclude-toggle'),
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment<bool>(
                          value: false,
                          label: Text(
                            'Inclure',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          label: Text(
                            'Exclure (Sauf)',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                      selected: {_isExclude},
                      onSelectionChanged: (s) {
                        final nextExclude = s.first;
                        if (nextExclude == _isExclude) return;
                        setState(() => _noneSelected = false);
                        widget.onExcludeModeChanged!(nextExclude);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        // En-tête « Tous … »
        SizedBox(
          width: menuWidth,
          child: InkWell(
            key: ValueKey('plan-${widget.filterId}-filter-all'),
            onTap: () => _selectAll(closeMenu: true),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  IgnorePointer(
                    child: Checkbox(
                      tristate: true,
                      value: isAllChecked
                          ? true
                          : (isNoneChecked ? false : null),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (_) {},
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.allLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: isAllChecked
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: isAllChecked
                            ? colors.primary
                            : colors.onSurface,
                      ),
                    ),
                  ),
                  if (hasPartialSelection) ...[
                    const SizedBox(width: 8),
                    Text(
                      isExcludeActive
                          ? '-${selectedLabels.length}'
                          : '${selectedLabels.length}/${widget.options.length}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isExcludeActive
                            ? colors.error
                            : colors.onSurfaceVariant,
                        fontWeight: isExcludeActive ? FontWeight.w700 : null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        // Raccourcis « Tout cocher » / « Tout décocher » / « Inverser »
        SizedBox(
          width: menuWidth,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: ValueKey('plan-${widget.filterId}-check-all'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: isAllChecked ? null : () => _selectAll(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isAllChecked
                            ? colors.surfaceContainerHighest.withValues(
                                alpha: 0.35,
                              )
                            : colors.primaryContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.done_all_rounded,
                            size: 13,
                            color: isAllChecked
                                ? colors.onSurfaceVariant.withValues(
                                    alpha: 0.45,
                                  )
                                : colors.primary,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              'Tout cocher',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isAllChecked
                                    ? colors.onSurfaceVariant.withValues(
                                        alpha: 0.45,
                                      )
                                    : colors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: InkWell(
                    key: ValueKey('plan-${widget.filterId}-uncheck-all'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: isNoneChecked ? null : _deselectAll,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isNoneChecked
                            ? colors.surfaceContainerHighest.withValues(
                                alpha: 0.35,
                              )
                            : colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.remove_done_rounded,
                            size: 13,
                            color: isNoneChecked
                                ? colors.onSurfaceVariant.withValues(
                                    alpha: 0.45,
                                  )
                                : colors.onSurface,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              'Tout décocher',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isNoneChecked
                                    ? colors.onSurfaceVariant.withValues(
                                        alpha: 0.45,
                                      )
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Tooltip(
                  message: 'Inverser la sélection',
                  child: InkWell(
                    key: ValueKey('plan-${widget.filterId}-invert'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: _invertSelection,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        Icons.swap_horiz_rounded,
                        size: 14,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Recherche interne dès qu'il y a 7+ options
        if (widget.options.length >= 7)
          SizedBox(
            width: menuWidth,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 15),
                  hintText: 'Filtrer la liste…',
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
          ),
        const Divider(height: 1),
        // Options à cocher (le menu reste ouvert lors des clics successifs)
        for (final opt in visibleOptions)
          SizedBox(
            width: menuWidth,
            child: InkWell(
              key: ValueKey(
                'plan-${widget.filterId}-option-${opt.optionKey}',
              ),
              onTap: () => _toggleOption(opt.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    IgnorePointer(
                      child: Checkbox(
                        value: effectiveSelected.contains(opt.value),
                        activeColor: _isExclude ? colors.error : null,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize:
                            MaterialTapTargetSize.shrinkWrap,
                        onChanged: (_) {},
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        opt.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: effectiveSelected.contains(opt.value)
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: _isExclude &&
                                  effectiveSelected.contains(opt.value)
                              ? colors.error
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      builder: (context, controller, child) => SizedBox(
        width: widget.width,
        child: Tooltip(
          message: tooltipText,
          child: InkWell(
            key: ValueKey('plan-${widget.filterId}-filter'),
            borderRadius: BorderRadius.circular(4),
            onTap: () {
              if (controller.isOpen) {
                controller.close();
              } else {
                controller.open();
              }
            },
            child: InputDecorator(
              isFocused: controller.isOpen,
              decoration: InputDecoration(
                isDense: true,
                labelText: widget.label,
                border: const OutlineInputBorder(),
                enabledBorder: hasPartialSelection
                    ? OutlineInputBorder(
                        borderSide: BorderSide(
                          color: activeAccent.withValues(alpha: 0.8),
                        ),
                      )
                    : null,
                filled: hasPartialSelection,
                fillColor: hasPartialSelection
                    ? (isExcludeActive
                          ? colors.errorContainer.withValues(alpha: 0.22)
                          : colors.primaryContainer.withValues(alpha: 0.16))
                    : null,
                contentPadding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      displayText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: hasPartialSelection ? FontWeight.w500 : null,
                        color: isExcludeActive ? colors.error : null,
                      ),
                    ),
                  ),
                  if (hasPartialSelection &&
                      (selectedLabels.length > 1 || isExcludeActive)) ...[
                    const SizedBox(width: 4),
                    Container(
                      key: ValueKey('plan-${widget.filterId}-count-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: isExcludeActive
                            ? colors.errorContainer
                            : colors.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        isExcludeActive
                            ? '-${selectedLabels.length}'
                            : '${selectedLabels.length}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isExcludeActive
                              ? colors.onErrorContainer
                              : colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  Icon(
                    controller.isOpen
                        ? Icons.arrow_drop_up_rounded
                        : Icons.arrow_drop_down_rounded,
                    size: 20,
                    color: hasPartialSelection
                        ? activeAccent
                        : colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bouton popover permettant de centrer le graphe sur 1 ou plusieurs éléments
/// pivots (Ego-Graph sans doublon à ±N sauts) ou d'afficher le chemin A → B.
class _PlanFocusScopeButton extends StatefulWidget {
  const _PlanFocusScopeButton({
    required this.catalog,
    required this.filters,
    required this.onFiltersChanged,
    this.onSwitchToApplicationView,
  });

  final DomainCatalog catalog;
  final ArchitecturePlanFilter filters;
  final ValueChanged<ArchitecturePlanFilter> onFiltersChanged;
  final VoidCallback? onSwitchToApplicationView;

  @override
  State<_PlanFocusScopeButton> createState() => _PlanFocusScopeButtonState();
}

class _PlanFocusScopeButtonState extends State<_PlanFocusScopeButton> {
  final MenuController _menuController = MenuController();
  final TextEditingController _searchCtrl = TextEditingController();
  int _tabIndex = 0; // 0 = Ego-Graph, 1 = Chemin A->B
  String _search = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<({String key, String label, String group, IconData icon})>
  _allFocusEntities(DomainCatalog catalog) {
    final list =
        <({String key, String label, String group, IconData icon})>[
          for (final svc in catalog.microservices)
            (
              key: ArchitecturePlanBuilder.serviceKey(svc.id),
              label: svc.name,
              group: 'Application · ${svc.kind.shortLabel}',
              icon: Icons.apps_rounded,
            ),
          for (final bc in catalog.boundedContexts)
            (
              key: ArchitecturePlanBuilder.boundedContextKey(bc.id),
              label: bc.name,
              group: 'Bounded Context · ${bc.strategicType.label}',
              icon: Icons.account_tree_rounded,
            ),
          for (final actor in catalog.c4Architecture.actors)
            (
              key: ArchitecturePlanBuilder.actorKey(actor.id),
              label: actor.name,
              group: actor.isExternal ? 'Acteur externe' : 'Acteur interne',
              icon: Icons.person_outline_rounded,
            ),
          for (final prod in catalog.products)
            (
              key: ArchitecturePlanBuilder.productKey(prod.id),
              label: prod.name,
              group: 'Produit',
              icon: Icons.inventory_2_outlined,
            ),
          for (final cap in catalog.enterpriseCapabilities)
            (
              key: ArchitecturePlanBuilder.capabilityKey(cap.id),
              label: cap.name,
              group: 'Capability',
              icon: Icons.grid_view_rounded,
            ),
        ];
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final f = widget.filters;
    final isActive = f.hasPivotScope || f.hasPathScope;
    final entities = _allFocusEntities(widget.catalog);
    final queryLower = _search.trim().toLowerCase();
    final filteredEntities = queryLower.isEmpty
        ? entities
        : entities
              .where(
                (e) =>
                    e.label.toLowerCase().contains(queryLower) ||
                    e.group.toLowerCase().contains(queryLower),
              )
              .toList();

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 4),
      style: MenuStyle(
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.all(10),
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              // Onglets Ego-Graph / Chemin A->B
              SegmentedButton<int>(
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment<int>(
                    value: 0,
                    icon: Icon(Icons.my_location_rounded, size: 14),
                    label: Text('Centrer (Ego-Graph)'),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    icon: Icon(Icons.alt_route_rounded, size: 14),
                    label: Text('Chemin A → B'),
                  ),
                ],
                selected: {_tabIndex},
                onSelectionChanged: (s) => setState(() => _tabIndex = s.first),
              ),

              if (_tabIndex == 0) ...[
                // Recherche d'élément pivot
                TextField(
                  key: const ValueKey('plan-focus-pivot-search'),
                  controller: _searchCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded, size: 16),
                    hintText: 'Choisir une application, BC, acteur…',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),

                // Liste scrollable des pivots (SingleChildScrollView + Column
                // pour rester compatible avec les dimensions intrinsèques de MenuAnchor)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: filteredEntities.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            'Aucun élément disponible.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          primary: false,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final item in filteredEntities)
                                () {
                                  final checked = f.pivotEntityKeys.contains(
                                    item.key,
                                  );
                                  return InkWell(
                                    key: ValueKey(
                                      'plan-pivot-option-${item.key}',
                                    ),
                                    onTap: () {
                                      final next = Set<String>.of(
                                        f.pivotEntityKeys,
                                      );
                                      if (!next.add(item.key)) {
                                        next.remove(item.key);
                                      }
                                      widget.onFiltersChanged(
                                        f.copyWith(
                                          pivotEntityKeys: next,
                                          deduplicationMode: next.isNotEmpty
                                              ? PlanDeduplicationMode
                                                    .uniqueCanonical
                                              : f.deduplicationMode,
                                        ),
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          IgnorePointer(
                                            child: Checkbox(
                                              value: checked,
                                              visualDensity:
                                                  VisualDensity.compact,
                                              materialTapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                              onChanged: (_) {},
                                            ),
                                          ),
                                          Icon(
                                            item.icon,
                                            size: 14,
                                            color: colors.primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        fontWeight: checked
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                      ),
                                                ),
                                                Text(
                                                  item.group,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        fontSize: 10,
                                                        color: colors
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }(),
                            ],
                          ),
                        ),
                ),

                // Rayon et sens
                Row(
                  children: [
                    Text(
                      'Rayon :',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SegmentedButton<int>(
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 0, label: Text('0')),
                          ButtonSegment(value: 1, label: Text('±1')),
                          ButtonSegment(value: 2, label: Text('±2')),
                          ButtonSegment(value: 3, label: Text('±3')),
                        ],
                        selected: {f.neighborhoodHops},
                        onSelectionChanged: (s) => widget.onFiltersChanged(
                          f.copyWith(neighborhoodHops: s.first),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(
                      'Sens :',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SegmentedButton<PlanNeighborhoodDirection>(
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        showSelectedIcon: false,
                        segments: [
                          for (final d in PlanNeighborhoodDirection.values)
                            ButtonSegment(
                              value: d,
                              label: Text(
                                d == PlanNeighborhoodDirection.both
                                    ? '↔ Tous'
                                    : (d == PlanNeighborhoodDirection.incoming
                                          ? '← Amont'
                                          : '→ Aval'),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                        ],
                        selected: {f.neighborhoodDirection},
                        onSelectionChanged: (s) => widget.onFiltersChanged(
                          f.copyWith(neighborhoodDirection: s.first),
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (widget.onSwitchToApplicationView != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () {
                          widget.onSwitchToApplicationView!();
                          _menuController.close();
                        },
                        icon: const Icon(Icons.apps_rounded, size: 14),
                        label: const Text('Vue à plat Apps'),
                      ),
                    if (f.hasPivotScope)
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => widget.onFiltersChanged(
                          f.copyWith(pivotEntityKeys: const <String>{}),
                        ),
                        child: const Text('Effacer'),
                      ),
                  ],
                ),
              ] else ...[
                // Onglet 2 : Chemin A -> B
                DropdownButtonFormField<String?>(
                  key: const ValueKey('plan-path-source-dropdown'),
                  initialValue: entities.any(
                    (e) => e.key == f.pathSourceEntityKey,
                  )
                      ? f.pathSourceEntityKey
                      : null,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Départ (A)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Sélectionner le départ…'),
                    ),
                    for (final e in entities)
                      DropdownMenuItem<String?>(
                        value: e.key,
                        child: Text(
                          '${e.label} (${e.group})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => widget.onFiltersChanged(
                    f.copyWith(
                      pathSourceEntityKey: v,
                      clearPathSourceEntityKey: v == null,
                      deduplicationMode: v != null
                          ? PlanDeduplicationMode.uniqueCanonical
                          : f.deduplicationMode,
                    ),
                  ),
                ),
                DropdownButtonFormField<String?>(
                  key: const ValueKey('plan-path-target-dropdown'),
                  initialValue: entities.any(
                    (e) => e.key == f.pathTargetEntityKey,
                  )
                      ? f.pathTargetEntityKey
                      : null,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Arrivée (B)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Sélectionner l’arrivée…'),
                    ),
                    for (final e in entities)
                      DropdownMenuItem<String?>(
                        value: e.key,
                        child: Text(
                          '${e.label} (${e.group})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => widget.onFiltersChanged(
                    f.copyWith(
                      pathTargetEntityKey: v,
                      clearPathTargetEntityKey: v == null,
                      deduplicationMode: v != null
                          ? PlanDeduplicationMode.uniqueCanonical
                          : f.deduplicationMode,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Text(
                      'Sauts max : ${f.pathMaxHops}',
                      style: theme.textTheme.labelSmall,
                    ),
                    Expanded(
                      child: Slider(
                        value: f.pathMaxHops.toDouble(),
                        min: 1,
                        max: 8,
                        divisions: 7,
                        label: '${f.pathMaxHops}',
                        onChanged: (v) => widget.onFiltersChanged(
                          f.copyWith(pathMaxHops: v.round()),
                        ),
                      ),
                    ),
                    if (f.hasPathScope)
                      IconButton(
                        tooltip: 'Inverser A ↔ B',
                        iconSize: 16,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => widget.onFiltersChanged(
                          f.copyWith(
                            pathSourceEntityKey: f.pathTargetEntityKey,
                            pathTargetEntityKey: f.pathSourceEntityKey,
                          ),
                        ),
                        icon: const Icon(Icons.swap_vert_rounded),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
      builder: (context, controller, _) {
        final label = f.hasPivotScope
            ? 'Centré (${f.pivotEntityKeys.length}) · ±${f.neighborhoodHops}'
            : (f.hasPathScope ? 'Chemin A → B' : 'Centrer / Chemin');
        return Tooltip(
          message:
              'Centrer le graphe autour d’une application / BC (±N sauts, sans doublon) ou tracer un chemin A → B',
          child: isActive
              ? FilledButton.tonalIcon(
                  key: const ValueKey('plan-focus-scope-btn'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () {
                    if (controller.isOpen) {
                      controller.close();
                    } else {
                      controller.open();
                    }
                  },
                  icon: Icon(
                    f.hasPathScope
                        ? Icons.alt_route_rounded
                        : Icons.my_location_rounded,
                    size: 15,
                  ),
                  label: Text(label),
                )
              : OutlinedButton.icon(
                  key: const ValueKey('plan-focus-scope-btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () {
                    if (controller.isOpen) {
                      controller.close();
                    } else {
                      controller.open();
                    }
                  },
                  icon: const Icon(Icons.my_location_rounded, size: 15),
                  label: Text(label),
                ),
        );
      },
    );
  }
}
