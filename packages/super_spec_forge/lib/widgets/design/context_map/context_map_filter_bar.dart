/// Barre de filtres globale transverse de l'atelier « Urbanisation & Context Map »
/// placée au-dessus du stepper 5 étapes afin de filtrer uniformément
/// Capability Map, Bounded Contexts, Context Map, Applicatifs et Modèle C4
/// ([ContextMapFilterState], [ContextMapFilterBar]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../models/c4_architecture_spec.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/context_map_view_profile.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../../services/context_map_moderation_tracker.dart';
import '../../spec_forge_glass.dart';
import '../../spec_forge_prism_scope.dart';
import '../applicatif_card.dart' show iconForApplicatifKind;

export '../../../models/context_map_view_profile.dart'
    show ContextMapFilterState, ContextMapViewProfile;

/// Barre globale de filtres placée au-dessus du stepper 5 étapes.
class ContextMapFilterBar extends StatefulWidget {
  /// Crée la barre de filtres globale.
  const ContextMapFilterBar({
    required this.catalog,
    required this.filters,
    required this.searchController,
    required this.onFiltersChanged,
    this.profilesControl,
    super.key,
  });

  /// Catalogue courant (alimente les listes Domaine, Bounded Context, Équipe).
  final DomainCatalog catalog;

  /// État courant des filtres.
  final ContextMapFilterState filters;

  /// Contrôleur du champ de recherche textuelle.
  final TextEditingController searchController;

  /// Callback appelé à chaque modification d'un filtre.
  final ValueChanged<ContextMapFilterState> onFiltersChanged;

  /// Contrôle optionnel de gestion des profils de vue sauvegardés.
  final Widget? profilesControl;

  @override
  State<ContextMapFilterBar> createState() => _ContextMapFilterBarState();
}

class _ContextMapFilterBarState extends State<ContextMapFilterBar> {
  bool _showAdvanced = false;

  void _resetAll() {
    widget.searchController.clear();
    widget.onFiltersChanged(ContextMapFilterState.empty);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final showAdvancedToggle =
        !isLight &&
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
          notionId: ContextMapWizardNotions.filterBarAdvanced,
        );
    final catalog = widget.catalog;
    final f = widget.filters.sanitizedFor(catalog);
    final totalPendingModeration = ContextMapModerationTracker.pruneToExisting(
      catalog,
    ).pendingCountForKinds(ContextMapModerationTracker.allWizardKinds);
    final teams = ContextMapFilterState.availableOwnerTeams(catalog);
    final scopedBcs = f.domainIds.isEmpty
        ? catalog.boundedContexts
        : catalog.boundedContexts
              .where((bc) => f.domainIds.contains(bc.domainId))
              .toList();
    final showSecondaryFilters = !isLight || f.strategicTypes.isNotEmpty;
    final showTeamFilter = !isLight || f.ownerTeams.isNotEmpty;
    final canShowAdvancedBtn = showAdvancedToggle || f.hasAdvancedFilter;
    final showAdvancedRow = _showAdvanced && canShowAdvancedBtn;

    return Container(
      key: const ValueKey('context-map-global-filter-bar'),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                  key: const ValueKey('context-map-search-field'),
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

              // Domaine (multi-sélection)
              if (catalog.domains.isNotEmpty)
                _ContextMapMultiSelectDropdown<String>(
                  key: const ValueKey('context-map-filter-domain'),
                  filterId: 'domain',
                  width: 195,
                  label: 'Domaine',
                  pluralLabel: 'Domaines',
                  allLabel: 'Tous les domaines',
                  options: [
                    for (final d in catalog.domains)
                      _ContextMapFilterOption<String>(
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
                        clearDomainIds: nextDomains.isEmpty,
                        boundedContextIds: nextBcs,
                        clearBoundedContextIds: nextBcs.isEmpty,
                      ),
                    );
                  },
                ),

              // Bounded Context (multi-sélection)
              if (scopedBcs.isNotEmpty)
                _ContextMapMultiSelectDropdown<String>(
                  key: const ValueKey('context-map-filter-bc'),
                  filterId: 'bc',
                  width: 210,
                  label: 'Bounded Context',
                  pluralLabel: 'Bounded Contexts',
                  allLabel: 'Tous les contextes',
                  options: [
                    for (final bc in scopedBcs)
                      _ContextMapFilterOption<String>(
                        value: bc.id,
                        label: bc.name,
                        optionKey: bc.id,
                      ),
                  ],
                  selectedValues: f.boundedContextIds,
                  onChanged: (nextBcs) => widget.onFiltersChanged(
                    f.copyWith(
                      boundedContextIds: nextBcs,
                      clearBoundedContextIds: nextBcs.isEmpty,
                    ),
                  ),
                ),

              // Classification DDD (multi-sélection)
              if (showSecondaryFilters)
                _ContextMapMultiSelectDropdown<CapabilityStrategicType>(
                  key: const ValueKey('context-map-filter-strategic'),
                  filterId: 'strategic',
                  width: 165,
                  label: 'Classification DDD',
                  pluralLabel: 'Classifications DDD',
                  allLabel: 'Toutes',
                  options: [
                    for (final t in CapabilityStrategicType.values)
                      _ContextMapFilterOption<CapabilityStrategicType>(
                        value: t,
                        label: t.label,
                        optionKey: t.name,
                      ),
                  ],
                  selectedValues: f.strategicTypes,
                  onChanged: (next) => widget.onFiltersChanged(
                    f.copyWith(
                      strategicTypes: next,
                      clearStrategicTypes: next.isEmpty,
                    ),
                  ),
                ),

              // Équipe / Owner Team (multi-sélection)
              if (teams.isNotEmpty && showTeamFilter)
                _ContextMapMultiSelectDropdown<String>(
                  key: const ValueKey('context-map-filter-team'),
                  filterId: 'team',
                  width: 180,
                  label: 'Équipe',
                  pluralLabel: 'Équipes',
                  allLabel: 'Toutes les équipes',
                  options: [
                    for (final team in teams)
                      _ContextMapFilterOption<String>(
                        value: team,
                        label: team,
                        optionKey: team,
                      ),
                  ],
                  selectedValues: f.ownerTeams,
                  onChanged: (next) => widget.onFiltersChanged(
                    f.copyWith(
                      ownerTeams: next,
                      clearOwnerTeams: next.isEmpty,
                    ),
                  ),
                ),

              // Filtre rapide « À modérer » si des éléments IA / Reverse attendent une validation
              if (totalPendingModeration > 0 || f.onlyPendingModeration)
                FilterChip(
                  key: const ValueKey('context-map-filter-pending-moderation'),
                  avatar: const Icon(Icons.rate_review_outlined, size: 15),
                  label: Text('À modérer ($totalPendingModeration)'),
                  visualDensity: VisualDensity.compact,
                  selected: f.onlyPendingModeration,
                  onSelected: (v) => widget.onFiltersChanged(
                    f.copyWith(onlyPendingModeration: v),
                  ),
                ),

              // Bouton filtres avancés
              if (canShowAdvancedBtn)
                if (showAdvancedRow || f.hasAdvancedFilter)
                  FilledButton.tonalIcon(
                    key: const ValueKey('context-map-more-filters-btn'),
                    onPressed: () =>
                        setState(() => _showAdvanced = !_showAdvanced),
                    icon: Icon(
                      showAdvancedRow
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
                    key: const ValueKey('context-map-more-filters-btn'),
                    onPressed: () =>
                        setState(() => _showAdvanced = !_showAdvanced),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: const Text('Plus de filtres'),
                  ),

              // Bouton Réinitialiser
              if (f.hasAnyFilter)
                TextButton.icon(
                  key: const ValueKey('context-map-reset-filters-btn'),
                  onPressed: _resetAll,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                  label: Text('Réinitialiser (${f.activeCount})'),
                ),

              // Gestion des profils de vue sauvegardés
              if (widget.profilesControl != null) widget.profilesControl!,
            ],
          ),

          // Rappel compact des filtres avancés actifs lorsqu'ils sont repliés
          if (!showAdvancedRow && f.hasAdvancedFilter)
            _buildActiveAdvancedChips(f),

          // 2e ligne déroulante : filtres avancés / spécialisés
          if (showAdvancedRow)
            Container(
              key: const ValueKey('context-map-advanced-filters-row'),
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
                  // Maturité (multi-sélection — Capability Map & Applicatifs)
                  _ContextMapMultiSelectDropdown<CapabilityMaturity>(
                    key: const ValueKey('context-map-filter-maturity'),
                    filterId: 'maturity',
                    width: 170,
                    label: 'Maturité',
                    pluralLabel: 'Maturités',
                    allLabel: 'Toutes',
                    options: [
                      for (final m in CapabilityMaturity.values)
                        _ContextMapFilterOption<CapabilityMaturity>(
                          value: m,
                          label: m.label,
                          optionKey: m.name,
                        ),
                    ],
                    selectedValues: f.maturities,
                    onChanged: (next) => widget.onFiltersChanged(
                      f.copyWith(
                        maturities: next,
                        clearMaturities: next.isEmpty,
                      ),
                    ),
                  ),

                  // Pattern DDD (multi-sélection — Context Map)
                  _ContextMapMultiSelectDropdown<DddRelationType>(
                    key: const ValueKey('context-map-filter-relation-type'),
                    filterId: 'relation-type',
                    width: 205,
                    label: 'Pattern DDD',
                    pluralLabel: 'Patterns DDD',
                    allLabel: 'Tous les patterns',
                    options: [
                      for (final r in DddRelationType.values)
                        _ContextMapFilterOption<DddRelationType>(
                          value: r,
                          label: '${r.shortCode} · ${r.label}',
                          shortLabel: r.shortCode,
                          optionKey: r.name,
                        ),
                    ],
                    selectedValues: f.relationTypes,
                    onChanged: (next) => widget.onFiltersChanged(
                      f.copyWith(
                        relationTypes: next,
                        clearRelationTypes: next.isEmpty,
                      ),
                    ),
                  ),

                  // Mode d'échange (multi-sélection — Context Map & Flux C4)
                  _ContextMapMultiSelectDropdown<ContextDependencyMode>(
                    key: const ValueKey('context-map-filter-dep-mode'),
                    filterId: 'dep-mode',
                    width: 185,
                    label: 'Mode d’échange',
                    pluralLabel: 'Modes d’échange',
                    allLabel: 'Tous les modes',
                    options: [
                      for (final m in ContextDependencyMode.values)
                        _ContextMapFilterOption<ContextDependencyMode>(
                          value: m,
                          label: m.label,
                          shortLabel: m.shortLabel,
                          optionKey: m.name,
                        ),
                    ],
                    selectedValues: f.dependencyModes,
                    onChanged: (next) => widget.onFiltersChanged(
                      f.copyWith(
                        dependencyModes: next,
                        clearDependencyModes: next.isEmpty,
                      ),
                    ),
                  ),

                  // Criticité (multi-sélection — Context Map)
                  _ContextMapMultiSelectDropdown<ContextDependencyCriticality>(
                    key: const ValueKey('context-map-filter-criticality'),
                    filterId: 'criticality',
                    width: 150,
                    label: 'Criticité',
                    pluralLabel: 'Criticités',
                    allLabel: 'Toutes',
                    options: [
                      for (final c in ContextDependencyCriticality.values)
                        _ContextMapFilterOption<ContextDependencyCriticality>(
                          value: c,
                          label: c.label,
                          optionKey: c.name,
                        ),
                    ],
                    selectedValues: f.criticalities,
                    onChanged: (next) => widget.onFiltersChanged(
                      f.copyWith(
                        criticalities: next,
                        clearCriticalities: next.isEmpty,
                      ),
                    ),
                  ),

                  // Type d'applicatif (multi-sélection + familles — Applicatifs & C4)
                  _ContextMapSystemKindsDropdown(
                    key: const ValueKey('context-map-filter-system-kinds'),
                    width: 215,
                    selectedKinds: f.systemKinds,
                    onChanged: (next) => widget.onFiltersChanged(
                      f.copyWith(
                        systemKinds: next,
                        clearSystemKinds: next.isEmpty,
                      ),
                    ),
                  ),

                  // Type conteneur C4 (multi-sélection — Modèle C4)
                  _ContextMapMultiSelectDropdown<C4ContainerKind>(
                    key: const ValueKey('context-map-filter-c4-kind'),
                    filterId: 'c4-kind',
                    width: 180,
                    label: 'Type C4',
                    pluralLabel: 'Types C4',
                    allLabel: 'Tous les conteneurs',
                    options: [
                      for (final k in C4ContainerKind.values)
                        _ContextMapFilterOption<C4ContainerKind>(
                          value: k,
                          label: k.label,
                          shortLabel: k.shortLabel,
                          optionKey: k.name,
                        ),
                    ],
                    selectedValues: f.c4ContainerKinds,
                    onChanged: (next) => widget.onFiltersChanged(
                      f.copyWith(
                        c4ContainerKinds: next,
                        clearC4ContainerKinds: next.isEmpty,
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
                      key: const ValueKey('context-map-filter-unlinked'),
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

  Widget _buildActiveAdvancedChips(ContextMapFilterState f) => Wrap(
    key: const ValueKey('context-map-active-advanced-chips'),
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final m in CapabilityMaturity.values)
        if (f.maturities.contains(m))
          InputChip(
            key: ValueKey('context-map-active-maturity-chip-${m.name}'),
            visualDensity: VisualDensity.compact,
            label: Text('Maturité : ${m.label}'),
            onDeleted: () {
              final next = Set<CapabilityMaturity>.of(f.maturities)..remove(m);
              widget.onFiltersChanged(
                f.copyWith(maturities: next, clearMaturities: next.isEmpty),
              );
            },
          ),
      for (final r in DddRelationType.values)
        if (f.relationTypes.contains(r))
          InputChip(
            key: ValueKey('context-map-active-relation-chip-${r.name}'),
            visualDensity: VisualDensity.compact,
            label: Text('Pattern : ${r.shortCode}'),
            onDeleted: () {
              final next = Set<DddRelationType>.of(f.relationTypes)..remove(r);
              widget.onFiltersChanged(
                f.copyWith(
                  relationTypes: next,
                  clearRelationTypes: next.isEmpty,
                ),
              );
            },
          ),
      for (final m in ContextDependencyMode.values)
        if (f.dependencyModes.contains(m))
          InputChip(
            key: ValueKey('context-map-active-dep-mode-chip-${m.name}'),
            visualDensity: VisualDensity.compact,
            label: Text('Mode : ${m.shortLabel}'),
            onDeleted: () {
              final next = Set<ContextDependencyMode>.of(f.dependencyModes)
                ..remove(m);
              widget.onFiltersChanged(
                f.copyWith(
                  dependencyModes: next,
                  clearDependencyModes: next.isEmpty,
                ),
              );
            },
          ),
      for (final c in ContextDependencyCriticality.values)
        if (f.criticalities.contains(c))
          InputChip(
            key: ValueKey('context-map-active-criticality-chip-${c.name}'),
            visualDensity: VisualDensity.compact,
            label: Text('Criticité : ${c.label}'),
            onDeleted: () {
              final next = Set<ContextDependencyCriticality>.of(f.criticalities)
                ..remove(c);
              widget.onFiltersChanged(
                f.copyWith(
                  criticalities: next,
                  clearCriticalities: next.isEmpty,
                ),
              );
            },
          ),
      for (final k in DomainSystemKind.values)
        if (f.systemKinds.contains(k))
          InputChip(
            key: ValueKey('context-map-active-kind-chip-${k.name}'),
            visualDensity: VisualDensity.compact,
            avatar: Icon(iconForApplicatifKind(k), size: 14),
            label: Text('Applicatif : ${k.shortLabel}'),
            onDeleted: () {
              final next = Set<DomainSystemKind>.of(f.systemKinds)..remove(k);
              widget.onFiltersChanged(
                f.copyWith(
                  systemKinds: next,
                  clearSystemKinds: next.isEmpty,
                ),
              );
            },
          ),
      for (final k in C4ContainerKind.values)
        if (f.c4ContainerKinds.contains(k))
          InputChip(
            key: ValueKey('context-map-active-c4-kind-chip-${k.name}'),
            visualDensity: VisualDensity.compact,
            label: Text('C4 : ${k.shortLabel}'),
            onDeleted: () {
              final next = Set<C4ContainerKind>.of(f.c4ContainerKinds)
                ..remove(k);
              widget.onFiltersChanged(
                f.copyWith(
                  c4ContainerKinds: next,
                  clearC4ContainerKinds: next.isEmpty,
                ),
              );
            },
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

class _ContextMapFilterOption<T> {
  const _ContextMapFilterOption({
    required this.value,
    required this.label,
    required this.optionKey,
    this.shortLabel,
  });

  final T value;
  final String label;
  final String? shortLabel;
  final String optionKey;

  String get displayShortLabel => shortLabel ?? label;
}

/// Menu déroulant multi-sélection générique aligné sur [_ContextMapSystemKindsDropdown]
/// (cases à cocher, case tri-état « Tous… », bouton « Aucun » et menu persistant).
class _ContextMapMultiSelectDropdown<T> extends StatefulWidget {
  const _ContextMapMultiSelectDropdown({
    required this.filterId,
    required this.width,
    required this.label,
    required this.pluralLabel,
    required this.allLabel,
    required this.options,
    required this.selectedValues,
    required this.onChanged,
    super.key,
  });

  final String filterId;
  final double width;
  final String label;
  final String pluralLabel;
  final String allLabel;
  final List<_ContextMapFilterOption<T>> options;
  final Set<T> selectedValues;
  final ValueChanged<Set<T>> onChanged;

  @override
  State<_ContextMapMultiSelectDropdown<T>> createState() =>
      _ContextMapMultiSelectDropdownState<T>();
}

class _ContextMapMultiSelectDropdownState<T>
    extends State<_ContextMapMultiSelectDropdown<T>> {
  final MenuController _menuController = MenuController();
  bool _noneSelected = false;

  @override
  void didUpdateWidget(covariant _ContextMapMultiSelectDropdown<T> oldWidget) {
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

  Set<T> get _effectiveSelected {
    if (_noneSelected) return <T>{};
    if (widget.selectedValues.isEmpty) {
      return <T>{for (final opt in widget.options) opt.value};
    }
    return Set<T>.of(widget.selectedValues);
  }

  void _emit(Set<T> next) {
    if (next.isEmpty) {
      setState(() => _noneSelected = true);
      if (widget.selectedValues.isNotEmpty) {
        widget.onChanged(<T>{});
      }
      return;
    }
    setState(() => _noneSelected = false);
    if (next.length >= widget.options.length) {
      if (widget.selectedValues.isNotEmpty) {
        widget.onChanged(<T>{});
      }
      return;
    }
    widget.onChanged(next);
  }

  void _toggleOption(T value) {
    final next = _effectiveSelected;
    if (!next.add(value)) {
      next.remove(value);
    }
    _emit(next);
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
    final measureStyle = (baseStyle ?? const TextStyle(fontSize: 13)).copyWith(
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

    var idealWidth = math.max(widget.width, 280.0);
    idealWidth = math.max(idealWidth, measureText(widget.allLabel) + 140.0);
    for (final opt in widget.options) {
      idealWidth = math.max(idealWidth, measureText(opt.label) + 72.0);
    }

    final viewportWidth = MediaQuery.sizeOf(context).width;
    final maxWidth = math.min(math.max(viewportWidth - 32.0, 280.0), 520.0);
    final minWidth = math.min(math.max(widget.width, 280.0), maxWidth);
    return idealWidth.clamp(minWidth, maxWidth).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isAllChecked = _isAllChecked;
    final isNoneChecked = _noneSelected;
    final effectiveSelected = _effectiveSelected;
    final selectedShortLabels = <String>[
      for (final opt in widget.options)
        if (effectiveSelected.contains(opt.value)) opt.displayShortLabel,
    ];
    final selectedFullLabels = <String>[
      for (final opt in widget.options)
        if (effectiveSelected.contains(opt.value)) opt.label,
    ];
    final hasPartialSelection =
        !isAllChecked && !isNoneChecked && selectedShortLabels.isNotEmpty;
    final displayText = isNoneChecked
        ? 'Aucun sélectionné'
        : (isAllChecked ? widget.allLabel : selectedShortLabels.join(', '));
    final tooltipText = hasPartialSelection
        ? '${widget.pluralLabel} : ${selectedFullLabels.join(', ')}'
        : 'Filtrer par ${widget.label.toLowerCase()} (multi-sélection)';
    final menuWidth = _computeMenuWidth(context, theme.textTheme.bodySmall);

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
        // En-tête « Tous … » + Aucun
        SizedBox(
          width: menuWidth,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: ValueKey('context-map-filter-${widget.filterId}-all'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _selectAll(closeMenu: true),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          IgnorePointer(
                            child: Checkbox(
                              tristate: true,
                              value: isAllChecked
                                  ? true
                                  : (isNoneChecked ? false : null),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              onChanged: (_) {},
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              widget.allLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (hasPartialSelection) ...[
                            const SizedBox(width: 6),
                            Text(
                              '${selectedShortLabels.length}/${widget.options.length}',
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
                TextButton(
                  key: ValueKey('context-map-filter-${widget.filterId}-none'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: _deselectAll,
                  child: const Text('Aucun'),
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
                'context-map-filter-${widget.filterId}-opt-${opt.optionKey}',
              ),
              onTap: () => _toggleOption(opt.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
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
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: effectiveSelected.contains(opt.value)
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      builder: (context, controller, child) => Tooltip(
        message: tooltipText,
        child: SizedBox(
          width: widget.width,
          child: InkWell(
            key: ValueKey('context-map-filter-${widget.filterId}-trigger'),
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
                labelText: hasPartialSelection
                    ? '${widget.pluralLabel} (${selectedShortLabels.length})'
                    : widget.label,
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                suffixIcon: Icon(
                  controller.isOpen
                      ? Icons.arrow_drop_up_rounded
                      : Icons.arrow_drop_down_rounded,
                  size: 20,
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 28,
                  minHeight: 24,
                ),
              ),
              child: Text(
                displayText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: hasPartialSelection
                      ? colors.primary
                      : colors.onSurface,
                  fontWeight: hasPartialSelection
                      ? FontWeight.w600
                      : FontWeight.normal,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Menu déroulant multi-sélection de [DomainSystemKind] avec raccourcis rapides
/// par famille ([DomainSystemFamily]) pour la barre transverse Urbanisme.
class _ContextMapSystemKindsDropdown extends StatefulWidget {
  const _ContextMapSystemKindsDropdown({
    required this.width,
    required this.selectedKinds,
    required this.onChanged,
    super.key,
  });

  final double width;
  final Set<DomainSystemKind> selectedKinds;
  final ValueChanged<Set<DomainSystemKind>> onChanged;

  @override
  State<_ContextMapSystemKindsDropdown> createState() =>
      _ContextMapSystemKindsDropdownState();
}

class _ContextMapSystemKindsDropdownState
    extends State<_ContextMapSystemKindsDropdown> {
  final MenuController _menuController = MenuController();
  bool _noneSelected = false;

  @override
  void didUpdateWidget(covariant _ContextMapSystemKindsDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedKinds.isNotEmpty) {
      _noneSelected = false;
    } else if (!_menuController.isOpen) {
      _noneSelected = false;
    }
  }

  bool get _isAllChecked =>
      !_noneSelected &&
      (widget.selectedKinds.isEmpty ||
          widget.selectedKinds.length >= DomainSystemKind.values.length);

  Set<DomainSystemKind> get _effectiveSelected {
    if (_noneSelected) return <DomainSystemKind>{};
    if (widget.selectedKinds.isEmpty) {
      return Set<DomainSystemKind>.of(DomainSystemKind.values);
    }
    return Set<DomainSystemKind>.of(widget.selectedKinds);
  }

  void _emit(Set<DomainSystemKind> next) {
    if (next.isEmpty) {
      setState(() => _noneSelected = true);
      if (widget.selectedKinds.isNotEmpty) {
        widget.onChanged(const <DomainSystemKind>{});
      }
      return;
    }
    setState(() => _noneSelected = false);
    if (next.length >= DomainSystemKind.values.length) {
      if (widget.selectedKinds.isNotEmpty) {
        widget.onChanged(const <DomainSystemKind>{});
      }
      return;
    }
    widget.onChanged(next);
  }

  void _toggleKind(DomainSystemKind kind) {
    final next = _effectiveSelected;
    if (!next.add(kind)) {
      next.remove(kind);
    }
    _emit(next);
  }

  void _toggleFamily(DomainSystemFamily family) {
    final familyKinds = family.kinds;
    final current = _noneSelected
        ? <DomainSystemKind>{}
        : Set<DomainSystemKind>.of(widget.selectedKinds);
    final allSelected = familyKinds.every(current.contains);
    if (allSelected) {
      current.removeAll(familyKinds);
    } else {
      current.addAll(familyKinds);
    }
    _emit(current);
  }

  void _selectAll({bool closeMenu = false}) {
    setState(() => _noneSelected = false);
    if (widget.selectedKinds.isNotEmpty) {
      widget.onChanged(const <DomainSystemKind>{});
    }
    if (closeMenu) {
      _menuController.close();
    }
  }

  void _deselectAll() {
    setState(() => _noneSelected = true);
    if (widget.selectedKinds.isNotEmpty) {
      widget.onChanged(const <DomainSystemKind>{});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isAllChecked = _isAllChecked;
    final isNoneChecked = _noneSelected;
    final effectiveSelected = _effectiveSelected;
    final selectedLabels = <String>[
      for (final kind in DomainSystemKind.values)
        if (effectiveSelected.contains(kind)) kind.shortLabel,
    ];
    final hasPartialSelection =
        !isAllChecked && !isNoneChecked && selectedLabels.isNotEmpty;
    final displayText = isNoneChecked
        ? 'Aucun sélectionné'
        : (isAllChecked ? 'Tous les types' : selectedLabels.join(', '));
    final tooltipText = hasPartialSelection
        ? 'Types d’applicatifs : ${selectedLabels.join(', ')}'
        : 'Filtrer par type d’applicatif (multi-sélection)';
    final menuWidth = math.max(widget.width, 320.0);

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 4),
      onOpen: () => setState(() {}),
      onClose: () => setState(() {
        if (widget.selectedKinds.isEmpty) {
          _noneSelected = false;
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
        // En-tête « Tous les types » + Aucun
        SizedBox(
          width: menuWidth,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const ValueKey('context-map-system-kinds-all'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _selectAll(closeMenu: true),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          IgnorePointer(
                            child: Checkbox(
                              tristate: true,
                              value: isAllChecked
                                  ? true
                                  : (isNoneChecked ? false : null),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              onChanged: (_) {},
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Tous les types',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('context-map-system-kinds-none'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: _deselectAll,
                  child: const Text('Aucun'),
                ),
              ],
            ),
          ),
        ),
        // Raccourcis rapides par famille
        SizedBox(
          width: menuWidth,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final family in DomainSystemFamily.values)
                  FilterChip(
                    key: ValueKey('context-map-system-family-${family.name}'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text(
                      family.shortLabel,
                      style: theme.textTheme.labelSmall,
                    ),
                    selected:
                        widget.selectedKinds.isNotEmpty &&
                        family.kinds.every(widget.selectedKinds.contains),
                    onSelected: (_) => _toggleFamily(family),
                  ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        // Liste des 10 catégories avec cases à cocher
        for (final kind in DomainSystemKind.values)
          SizedBox(
            width: menuWidth,
            child: InkWell(
              key: ValueKey('context-map-system-kind-opt-${kind.name}'),
              onTap: () => _toggleKind(kind),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Row(
                  children: [
                    IgnorePointer(
                      child: Checkbox(
                        value: effectiveSelected.contains(kind),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (_) {},
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      iconForApplicatifKind(kind),
                      size: 15,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        kind.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      builder: (context, controller, child) => Tooltip(
        message: tooltipText,
        child: SizedBox(
          width: widget.width,
          child: InkWell(
            key: const ValueKey('context-map-filter-system-kinds-trigger'),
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
                labelText: hasPartialSelection
                    ? 'Types d’applicatifs (${selectedLabels.length})'
                    : 'Type d’applicatif',
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                suffixIcon: Icon(
                  controller.isOpen
                      ? Icons.arrow_drop_up_rounded
                      : Icons.arrow_drop_down_rounded,
                  size: 20,
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 28,
                  minHeight: 24,
                ),
              ),
              child: Text(
                displayText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: hasPartialSelection
                      ? colors.primary
                      : colors.onSurface,
                  fontWeight: hasPartialSelection
                      ? FontWeight.w600
                      : FontWeight.normal,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

