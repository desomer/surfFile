/// Barre de filtres dédiée au visualiseur « Plan » placée au-dessus du fil
/// d'Ariane : recherche textuelle, Domaine, Bounded Context, Classification
/// DDD, Équipe et panneau dépliable « Plus de filtres » (Maturité, Pattern DDD,
/// Mode d'échange, Criticité, Type d'applicatif, Type C4, Type d'élément,
/// Non rattachés) ([PlanFilterBar]).
///
/// Tous les filtres sélectifs prennent en charge la sélection multiple
/// (logique OU au sein d'un même filtre, logique ET entre filtres distincts).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../../models/c4_architecture_spec.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/system_capability.dart';

/// Barre globale de filtres du visualiseur « Plan », alignée visuellement sur
/// la barre transverse de l'atelier « Urbanisme & Cartographie SI ».
class PlanFilterBar extends StatefulWidget {
  /// Crée la barre de filtres du Plan.
  const PlanFilterBar({
    required this.catalog,
    required this.filters,
    required this.searchController,
    required this.onFiltersChanged,
    super.key,
  });

  /// Catalogue courant (alimente les listes Domaine, Bounded Context, Équipe).
  final DomainCatalog catalog;

  /// État courant des filtres.
  final ArchitecturePlanFilter filters;

  /// Contrôleur du champ de recherche textuelle.
  final TextEditingController searchController;

  /// Callback appelé à chaque modification d'un filtre.
  final ValueChanged<ArchitecturePlanFilter> onFiltersChanged;

  @override
  State<PlanFilterBar> createState() => _PlanFilterBarState();
}

class _PlanFilterBarState extends State<PlanFilterBar> {
  bool _showAdvanced = false;

  void _resetAll() {
    widget.searchController.clear();
    widget.onFiltersChanged(ArchitecturePlanFilter.empty);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final catalog = widget.catalog;
    final f = widget.filters.sanitizedFor(catalog);
    final teams = ArchitecturePlanFilter.availableOwnerTeams(catalog);
    final scopedBcs = f.domainIds.isEmpty
        ? catalog.boundedContexts
        : catalog.boundedContexts
              .where((bc) => f.domainIds.contains(bc.domainId))
              .toList();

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
                width: 230,
                child: TextField(
                  key: const ValueKey('plan-search-field'),
                  controller: widget.searchController,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 17),
                    hintText: 'Filtrer (nom, team, code, techno)…',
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

              // Domaine (multi-choix)
              if (catalog.domains.isNotEmpty)
                _PlanMultiSelectDropdown<String>(
                  key: const ValueKey('plan-domain-filter-widget'),
                  filterId: 'domain',
                  width: 195,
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
                  onChanged: (nextDomains) {
                    final nextBcs = nextDomains.isEmpty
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

              // Bounded Context (multi-choix)
              if (scopedBcs.isNotEmpty)
                _PlanMultiSelectDropdown<String>(
                  key: const ValueKey('plan-bc-filter-widget'),
                  filterId: 'bc',
                  width: 210,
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
                  onChanged: (nextBcs) => widget.onFiltersChanged(
                    f.copyWith(boundedContextIds: nextBcs),
                  ),
                ),

              // Classification DDD (multi-choix)
              _PlanMultiSelectDropdown<CapabilityStrategicType>(
                key: const ValueKey('plan-strategic-filter-widget'),
                filterId: 'strategic',
                width: 165,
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
                onChanged: (next) =>
                    widget.onFiltersChanged(f.copyWith(strategicTypes: next)),
              ),

              // Équipe / Owner Team (multi-choix)
              if (teams.isNotEmpty)
                _PlanMultiSelectDropdown<String>(
                  key: const ValueKey('plan-team-filter-widget'),
                  filterId: 'team',
                  width: 180,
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
                  onChanged: (next) =>
                      widget.onFiltersChanged(f.copyWith(ownerTeams: next)),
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
            ],
          ),

          // Rappel compact des filtres avancés actifs lorsqu'ils sont repliés
          if (!_showAdvanced && f.hasAdvancedFilter)
            _buildActiveAdvancedChips(f),

          // 2e ligne déroulante : filtres avancés / spécialisés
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
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Maturité (multi-choix)
                  _PlanMultiSelectDropdown<CapabilityMaturity>(
                    key: const ValueKey('plan-maturity-filter-widget'),
                    filterId: 'maturity',
                    width: 170,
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
                    onChanged: (next) =>
                        widget.onFiltersChanged(f.copyWith(maturities: next)),
                  ),

                  // Pattern DDD (multi-choix)
                  _PlanMultiSelectDropdown<DddRelationType>(
                    key: const ValueKey('plan-relation-type-filter-widget'),
                    filterId: 'relation-type',
                    width: 205,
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

                  // Mode d'échange (multi-choix)
                  _PlanMultiSelectDropdown<ContextDependencyMode>(
                    key: const ValueKey('plan-dep-mode-filter-widget'),
                    filterId: 'dep-mode',
                    width: 185,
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

                  // Criticité (multi-choix)
                  _PlanMultiSelectDropdown<ContextDependencyCriticality>(
                    key: const ValueKey('plan-criticality-filter-widget'),
                    filterId: 'criticality',
                    width: 150,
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

                  // Type d'applicatif (multi-choix)
                  _PlanMultiSelectDropdown<DomainSystemKind>(
                    key: const ValueKey('plan-system-kind-filter-widget'),
                    filterId: 'system-kind',
                    width: 190,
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
                    onChanged: (next) =>
                        widget.onFiltersChanged(f.copyWith(systemKinds: next)),
                  ),

                  // Type conteneur C4 (multi-choix)
                  _PlanMultiSelectDropdown<C4ContainerKind>(
                    key: const ValueKey('plan-c4-kind-filter-widget'),
                    filterId: 'c4-kind',
                    width: 180,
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
                    onChanged: (next) => widget.onFiltersChanged(
                      f.copyWith(c4ContainerKinds: next),
                    ),
                  ),

                  // Type d'élément du Plan (multi-choix)
                  _PlanMultiSelectDropdown<PlanNodeKind>(
                    key: const ValueKey('plan-node-kind-filter-widget'),
                    filterId: 'node-kind',
                    width: 185,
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
                    onChanged: (next) =>
                        widget.onFiltersChanged(f.copyWith(nodeKinds: next)),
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
            ),
        ],
      ),
    );
  }

  Widget _buildActiveAdvancedChips(ArchitecturePlanFilter f) => Wrap(
    key: const ValueKey('plan-active-advanced-chips'),
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final m in CapabilityMaturity.values)
        if (f.maturities.contains(m))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text('Maturité : ${m.label}'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(maturities: Set.of(f.maturities)..remove(m)),
            ),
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
            label: Text('Applicatif : ${k.shortLabel}'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(systemKinds: Set.of(f.systemKinds)..remove(k)),
            ),
          ),
      for (final k in C4ContainerKind.values)
        if (f.c4ContainerKinds.contains(k))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text('C4 : ${k.shortLabel}'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(
                c4ContainerKinds: Set.of(f.c4ContainerKinds)..remove(k),
              ),
            ),
          ),
      for (final k in PlanNodeKind.values)
        if (f.nodeKinds.contains(k))
          InputChip(
            visualDensity: VisualDensity.compact,
            label: Text('Élément : ${k.label}'),
            onDeleted: () => widget.onFiltersChanged(
              f.copyWith(nodeKinds: Set.of(f.nodeKinds)..remove(k)),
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
    super.key,
  });

  final String filterId;
  final double width;
  final String label;
  final String allLabel;
  final List<_PlanFilterOption<T>> options;
  final Set<T> selectedValues;
  final ValueChanged<Set<T>> onChanged;

  @override
  State<_PlanMultiSelectDropdown<T>> createState() =>
      _PlanMultiSelectDropdownState<T>();
}

class _PlanMultiSelectDropdownState<T>
    extends State<_PlanMultiSelectDropdown<T>> {
  final MenuController _menuController = MenuController();
  bool _noneSelected = false;

  @override
  void didUpdateWidget(covariant _PlanMultiSelectDropdown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedValues.isNotEmpty) {
      _noneSelected = false;
    } else if (!_menuController.isOpen) {
      _noneSelected = false;
    }
  }

  bool get _isAllChecked =>
      !_noneSelected &&
      (widget.selectedValues.isEmpty ||
          (widget.options.isNotEmpty &&
              widget.options.every(
                (opt) => widget.selectedValues.contains(opt.value),
              )));

  Set<T> get _effectiveSelectedValues {
    if (_noneSelected) return <T>{};
    if (widget.selectedValues.isEmpty) {
      return <T>{for (final opt in widget.options) opt.value};
    }
    return Set<T>.of(widget.selectedValues);
  }

  void _toggleOption(T value) {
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
    if (widget.selectedValues.isNotEmpty) {
      widget.onChanged(<T>{});
    }
    if (closeMenu) {
      _menuController.close();
    }
  }

  void _deselectAll() {
    setState(() => _noneSelected = true);
    if (widget.selectedValues.isNotEmpty) {
      widget.onChanged(<T>{});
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

    var idealWidth = math.max(widget.width, 290.0);
    idealWidth = math.max(idealWidth, measureText(widget.allLabel) + 120.0);
    for (final opt in widget.options) {
      idealWidth = math.max(idealWidth, measureText(opt.label) + 84.0);
    }

    final viewportWidth = MediaQuery.sizeOf(context).width;
    final maxWidth = math.min(math.max(viewportWidth - 32.0, 290.0), 520.0);
    final minWidth = math.min(math.max(widget.width, 290.0), maxWidth);
    return idealWidth.clamp(minWidth, maxWidth).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isAllChecked = _isAllChecked;
    final isNoneChecked = _noneSelected;
    final effectiveSelected = _effectiveSelectedValues;
    final selectedLabels = <String>[
      for (final opt in widget.options)
        if (effectiveSelected.contains(opt.value)) opt.label,
    ];
    final hasPartialSelection =
        !isAllChecked && !isNoneChecked && selectedLabels.isNotEmpty;
    final displayText = isNoneChecked
        ? 'Aucun sélectionné'
        : (isAllChecked ? widget.allLabel : selectedLabels.join(', '));
    final tooltipText = hasPartialSelection
        ? '${widget.label} : ${selectedLabels.join(', ')}'
        : widget.label;
    final menuWidth = _computeMenuWidth(context, theme.textTheme.bodyMedium);

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 4),
      onOpen: () => setState(() {}),
      onClose: () => setState(() {
        if (widget.selectedValues.isEmpty) {
          _noneSelected = false;
        }
      }),
      style: MenuStyle(
        maximumSize: WidgetStatePropertyAll<Size>(Size(menuWidth + 16, 440)),
        minimumSize: WidgetStatePropertyAll<Size>(Size(menuWidth, 0)),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(vertical: 4),
        ),
      ),
      menuChildren: [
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
                      '${selectedLabels.length}/${widget.options.length}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        // Raccourcis « Tout cocher » / « Tout décocher »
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
                        horizontal: 8,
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
                            size: 14,
                            color: isAllChecked
                                ? colors.onSurfaceVariant.withValues(
                                    alpha: 0.45,
                                  )
                                : colors.primary,
                          ),
                          const SizedBox(width: 4),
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
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    key: ValueKey('plan-${widget.filterId}-uncheck-all'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: isNoneChecked ? null : _deselectAll,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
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
                            size: 14,
                            color: isNoneChecked
                                ? colors.onSurfaceVariant.withValues(
                                    alpha: 0.45,
                                  )
                                : colors.onSurface,
                          ),
                          const SizedBox(width: 4),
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
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        // Options à cocher (le menu reste ouvert lors des clics successifs)
        for (final opt in widget.options)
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
                          color: colors.primary.withValues(alpha: 0.75),
                        ),
                      )
                    : null,
                filled: hasPartialSelection,
                fillColor: hasPartialSelection
                    ? colors.primaryContainer.withValues(alpha: 0.16)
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
                      ),
                    ),
                  ),
                  if (hasPartialSelection && selectedLabels.length > 1) ...[
                    const SizedBox(width: 4),
                    Container(
                      key: ValueKey('plan-${widget.filterId}-count-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${selectedLabels.length}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onPrimaryContainer,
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
                        ? colors.primary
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
