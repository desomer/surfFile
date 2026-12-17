/// Barre de filtres globale transverse de l'atelier « Urbanisme & Cartographie SI »
/// placée au-dessus du stepper 5 étapes afin de filtrer uniformément
/// Capability Map, Bounded Contexts, Context Map, Applicatifs et Modèle C4
/// ([ContextMapFilterState], [ContextMapFilterBar]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/c4_architecture_spec.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../../services/context_map_moderation_tracker.dart';
import '../../spec_forge_prism_scope.dart';

/// État immuable des filtres transverses de l'atelier Urbanisme & Cartographie SI.
@immutable
class ContextMapFilterState {
  /// Crée un état de filtres.
  const ContextMapFilterState({
    this.searchQuery = '',
    this.domainId,
    this.boundedContextId,
    this.strategicType,
    this.ownerTeam,
    this.maturity,
    this.relationType,
    this.dependencyMode,
    this.criticality,
    this.systemKind,
    this.c4ContainerKind,
    this.unlinkedOnly = false,
    this.onlyPendingModeration = false,
  });

  /// État sans aucun filtre actif.
  static const ContextMapFilterState empty = ContextMapFilterState();

  /// Requête de recherche libre (nom, code, équipe, technologie, description).
  final String searchQuery;

  /// Identifiant du domaine applicatif filtré.
  final String? domainId;

  /// Identifiant du Bounded Context filtré.
  final String? boundedContextId;

  /// Classification stratégique DDD (`Core`, `Supporting`, `Generic`).
  final CapabilityStrategicType? strategicType;

  /// Équipe responsable (`ownerTeam`).
  final String? ownerTeam;

  /// Maturité / cycle de vie (`Cible`, `Existante`, `En évolution`, `À décommissionner`).
  final CapabilityMaturity? maturity;

  /// Pattern stratégique DDD de relation (`OHS/PL`, `ACL`, `CS`, `SK`…).
  final DddRelationType? relationType;

  /// Mode d'échange technique (`API Synchrone`, `Événement Asynchrone`, `DB`…).
  final ContextDependencyMode? dependencyMode;

  /// Criticité opérationnelle d'une relation ou dépendance.
  final ContextDependencyCriticality? criticality;

  /// Catégorie d'urbanisme d'un applicatif (`Front Web`, `BFF`, `Service`…).
  final DomainSystemKind? systemKind;

  /// Catégorie technique d'un conteneur C4 (`Web`, `API`, `DB`, `Broker`…).
  final C4ContainerKind? c4ContainerKind;

  /// N'affiche que les éléments non rattachés / orphelins selon l'étape.
  final bool unlinkedOnly;

  /// N'affiche que les éléments ajoutés ou modifiés (IA / Reverse Spec /
  /// Reverse Design) en attente de validation (`pendingReview`).
  final bool onlyPendingModeration;

  /// Vrai si une recherche textuelle non vide est saisie.
  bool get hasSearch => searchQuery.trim().isNotEmpty;

  /// Vrai si au moins un filtre avancé (2e ligne) est actif.
  bool get hasAdvancedFilter => advancedActiveCount > 0;

  /// Nombre de filtres avancés actuellement actifs.
  int get advancedActiveCount =>
      (maturity != null ? 1 : 0) +
      (relationType != null ? 1 : 0) +
      (dependencyMode != null ? 1 : 0) +
      (criticality != null ? 1 : 0) +
      (systemKind != null ? 1 : 0) +
      (c4ContainerKind != null ? 1 : 0) +
      (unlinkedOnly ? 1 : 0);

  /// Nombre total de filtres actuellement actifs (principaux + avancés).
  int get activeCount =>
      (hasSearch ? 1 : 0) +
      (domainId != null && domainId!.isNotEmpty ? 1 : 0) +
      (boundedContextId != null && boundedContextId!.isNotEmpty ? 1 : 0) +
      (strategicType != null ? 1 : 0) +
      (ownerTeam != null && ownerTeam!.isNotEmpty ? 1 : 0) +
      (onlyPendingModeration ? 1 : 0) +
      advancedActiveCount;

  /// Vrai si au moins un filtre est actif.
  bool get hasAnyFilter => activeCount > 0;

  /// Vrai si un filtre structurel portant sur les Bounded Contexts est actif.
  bool get hasBoundedContextScopeFilter =>
      (domainId != null && domainId!.isNotEmpty) ||
      (boundedContextId != null && boundedContextId!.isNotEmpty) ||
      strategicType != null ||
      (ownerTeam != null && ownerTeam!.isNotEmpty);

  /// Extrait la liste triée des équipes (`ownerTeam`) distinctes du [catalog].
  static List<String> availableOwnerTeams(DomainCatalog catalog) {
    final byFold = <String, String>{};
    void collect(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      byFold.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
    }

    for (final cap in catalog.enterpriseCapabilities) {
      collect(cap.ownerTeam);
    }
    for (final bc in catalog.boundedContexts) {
      collect(bc.ownerTeam);
    }
    for (final fn in catalog.businessFunctions) {
      collect(fn.ownerTeam);
    }
    for (final vs in catalog.valueStreams) {
      collect(vs.ownerTeam);
    }
    for (final proc in catalog.businessProcesses) {
      collect(proc.ownerTeam);
    }
    final list = byFold.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Retourne une copie cohérente vis-à-vis des entités présentes dans [catalog].
  ContextMapFilterState sanitizedFor(DomainCatalog catalog) {
    final validDomainId =
        domainId != null && catalog.domains.any((d) => d.id == domainId)
        ? domainId
        : null;
    final validBcId =
        boundedContextId != null &&
            catalog.boundedContexts.any(
              (bc) =>
                  bc.id == boundedContextId &&
                  (validDomainId == null || bc.domainId == validDomainId),
            )
        ? boundedContextId
        : null;
    final teams = availableOwnerTeams(catalog);
    final validTeam =
        ownerTeam != null &&
            teams.any(
              (t) => t.toLowerCase() == ownerTeam!.trim().toLowerCase(),
            )
        ? teams.firstWhere(
            (t) => t.toLowerCase() == ownerTeam!.trim().toLowerCase(),
          )
        : null;
    if (validDomainId == domainId &&
        validBcId == boundedContextId &&
        validTeam == ownerTeam) {
      return this;
    }
    return copyWith(
      domainId: validDomainId,
      clearDomainId: validDomainId == null,
      boundedContextId: validBcId,
      clearBoundedContextId: validBcId == null,
      ownerTeam: validTeam,
      clearOwnerTeam: validTeam == null,
    );
  }

  /// Retourne une copie modifiée de l'état des filtres.
  ContextMapFilterState copyWith({
    String? searchQuery,
    String? domainId,
    bool clearDomainId = false,
    String? boundedContextId,
    bool clearBoundedContextId = false,
    CapabilityStrategicType? strategicType,
    bool clearStrategicType = false,
    String? ownerTeam,
    bool clearOwnerTeam = false,
    CapabilityMaturity? maturity,
    bool clearMaturity = false,
    DddRelationType? relationType,
    bool clearRelationType = false,
    ContextDependencyMode? dependencyMode,
    bool clearDependencyMode = false,
    ContextDependencyCriticality? criticality,
    bool clearCriticality = false,
    DomainSystemKind? systemKind,
    bool clearSystemKind = false,
    C4ContainerKind? c4ContainerKind,
    bool clearC4ContainerKind = false,
    bool? unlinkedOnly,
    bool? onlyPendingModeration,
  }) => ContextMapFilterState(
    searchQuery: searchQuery ?? this.searchQuery,
    domainId: clearDomainId ? null : (domainId ?? this.domainId),
    boundedContextId: clearBoundedContextId
        ? null
        : (boundedContextId ?? this.boundedContextId),
    strategicType: clearStrategicType
        ? null
        : (strategicType ?? this.strategicType),
    ownerTeam: clearOwnerTeam ? null : (ownerTeam ?? this.ownerTeam),
    maturity: clearMaturity ? null : (maturity ?? this.maturity),
    relationType: clearRelationType
        ? null
        : (relationType ?? this.relationType),
    dependencyMode: clearDependencyMode
        ? null
        : (dependencyMode ?? this.dependencyMode),
    criticality: clearCriticality ? null : (criticality ?? this.criticality),
    systemKind: clearSystemKind ? null : (systemKind ?? this.systemKind),
    c4ContainerKind: clearC4ContainerKind
        ? null
        : (c4ContainerKind ?? this.c4ContainerKind),
    unlinkedOnly: unlinkedOnly ?? this.unlinkedOnly,
    onlyPendingModeration:
        onlyPendingModeration ?? this.onlyPendingModeration,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContextMapFilterState &&
          other.searchQuery == searchQuery &&
          other.domainId == domainId &&
          other.boundedContextId == boundedContextId &&
          other.strategicType == strategicType &&
          other.ownerTeam == ownerTeam &&
          other.maturity == maturity &&
          other.relationType == relationType &&
          other.dependencyMode == dependencyMode &&
          other.criticality == criticality &&
          other.systemKind == systemKind &&
          other.c4ContainerKind == c4ContainerKind &&
          other.unlinkedOnly == unlinkedOnly &&
          other.onlyPendingModeration == onlyPendingModeration;

  @override
  int get hashCode => Object.hash(
    searchQuery,
    domainId,
    boundedContextId,
    strategicType,
    ownerTeam,
    maturity,
    relationType,
    dependencyMode,
    criticality,
    systemKind,
    c4ContainerKind,
    unlinkedOnly,
    onlyPendingModeration,
  );
}

/// Barre globale de filtres placée au-dessus du stepper 5 étapes.
class ContextMapFilterBar extends StatefulWidget {
  /// Crée la barre de filtres globale.
  const ContextMapFilterBar({
    required this.catalog,
    required this.filters,
    required this.searchController,
    required this.onFiltersChanged,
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
    final scopedBcs = f.domainId == null
        ? catalog.boundedContexts
        : catalog.boundedContextsForDomain(f.domainId!);
    final showSecondaryFilters = !isLight || f.strategicType != null;
    final showTeamFilter = !isLight || f.ownerTeam != null;
    final canShowAdvancedBtn = showAdvancedToggle || f.hasAdvancedFilter;
    final showAdvancedRow = _showAdvanced && canShowAdvancedBtn;

    return Container(
      key: const ValueKey('context-map-global-filter-bar'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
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

              // Domaine
              if (catalog.domains.isNotEmpty)
                SizedBox(
                  width: 195,
                  child: DropdownButtonFormField<String?>(
                    key: ValueKey('context-map-filter-domain-${f.domainId}'),
                    isExpanded: true,
                    initialValue: f.domainId,
                    isDense: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Domaine',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          'Tous les domaines',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final d in catalog.domains)
                        DropdownMenuItem<String?>(
                          value: d.id,
                          child: Text(
                            d.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      final keepBc =
                          f.boundedContextId != null &&
                          (v == null ||
                              catalog
                                      .boundedContextById(f.boundedContextId)
                                      ?.domainId ==
                                  v);
                      widget.onFiltersChanged(
                        f.copyWith(
                          domainId: v,
                          clearDomainId: v == null,
                          clearBoundedContextId: !keepBc,
                        ),
                      );
                    },
                  ),
                ),

              // Bounded Context
              if (scopedBcs.isNotEmpty)
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String?>(
                    key: ValueKey(
                      'context-map-filter-bc-${f.domainId}-${f.boundedContextId}',
                    ),
                    isExpanded: true,
                    initialValue: f.boundedContextId,
                    isDense: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Bounded Context',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          'Tous les contextes',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final bc in scopedBcs)
                        DropdownMenuItem<String?>(
                          value: bc.id,
                          child: Text(
                            bc.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => widget.onFiltersChanged(
                      f.copyWith(
                        boundedContextId: v,
                        clearBoundedContextId: v == null,
                      ),
                    ),
                  ),
                ),

              // Classification DDD
              if (showSecondaryFilters)
                SizedBox(
                  width: 160,
                  child: DropdownButtonFormField<CapabilityStrategicType?>(
                    key: ValueKey(
                      'context-map-filter-strategic-${f.strategicType?.name}',
                    ),
                    isExpanded: true,
                    initialValue: f.strategicType,
                    isDense: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Classification DDD',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<CapabilityStrategicType?>(
                        value: null,
                        child: Text('Toutes'),
                      ),
                      for (final t in CapabilityStrategicType.values)
                        DropdownMenuItem<CapabilityStrategicType?>(
                          value: t,
                          child: Text(t.label),
                        ),
                    ],
                    onChanged: (v) => widget.onFiltersChanged(
                      f.copyWith(
                        strategicType: v,
                        clearStrategicType: v == null,
                      ),
                    ),
                  ),
                ),

              // Équipe / Owner Team
              if (teams.isNotEmpty && showTeamFilter)
                SizedBox(
                  width: 175,
                  child: DropdownButtonFormField<String?>(
                    key: ValueKey('context-map-filter-team-${f.ownerTeam}'),
                    isExpanded: true,
                    initialValue: f.ownerTeam,
                    isDense: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Équipe',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          'Toutes les équipes',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final team in teams)
                        DropdownMenuItem<String?>(
                          value: team,
                          child: Text(
                            team,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => widget.onFiltersChanged(
                      f.copyWith(ownerTeam: v, clearOwnerTeam: v == null),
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
                  // Maturité (Capability Map & Applicatifs)
                  SizedBox(
                    width: 170,
                    child: DropdownButtonFormField<CapabilityMaturity?>(
                      key: ValueKey(
                        'context-map-filter-maturity-${f.maturity?.name}',
                      ),
                      isExpanded: true,
                      initialValue: f.maturity,
                      isDense: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Maturité',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<CapabilityMaturity?>(
                          value: null,
                          child: Text('Toutes'),
                        ),
                        for (final m in CapabilityMaturity.values)
                          DropdownMenuItem<CapabilityMaturity?>(
                            value: m,
                            child: Text(
                              m.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => widget.onFiltersChanged(
                        f.copyWith(maturity: v, clearMaturity: v == null),
                      ),
                    ),
                  ),

                  // Pattern DDD (Context Map)
                  SizedBox(
                    width: 205,
                    child: DropdownButtonFormField<DddRelationType?>(
                      key: ValueKey(
                        'context-map-filter-relation-type-${f.relationType?.name}',
                      ),
                      isExpanded: true,
                      initialValue: f.relationType,
                      isDense: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Pattern DDD',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<DddRelationType?>(
                          value: null,
                          child: Text('Tous les patterns'),
                        ),
                        for (final r in DddRelationType.values)
                          DropdownMenuItem<DddRelationType?>(
                            value: r,
                            child: Text(
                              '${r.shortCode} · ${r.label}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => widget.onFiltersChanged(
                        f.copyWith(
                          relationType: v,
                          clearRelationType: v == null,
                        ),
                      ),
                    ),
                  ),

                  // Mode d'échange (Context Map & Flux C4)
                  SizedBox(
                    width: 185,
                    child: DropdownButtonFormField<ContextDependencyMode?>(
                      key: ValueKey(
                        'context-map-filter-dep-mode-${f.dependencyMode?.name}',
                      ),
                      isExpanded: true,
                      initialValue: f.dependencyMode,
                      isDense: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Mode d’échange',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<ContextDependencyMode?>(
                          value: null,
                          child: Text('Tous les modes'),
                        ),
                        for (final m in ContextDependencyMode.values)
                          DropdownMenuItem<ContextDependencyMode?>(
                            value: m,
                            child: Text(
                              m.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => widget.onFiltersChanged(
                        f.copyWith(
                          dependencyMode: v,
                          clearDependencyMode: v == null,
                        ),
                      ),
                    ),
                  ),

                  // Criticité (Context Map)
                  SizedBox(
                    width: 145,
                    child:
                        DropdownButtonFormField<ContextDependencyCriticality?>(
                          key: ValueKey(
                            'context-map-filter-criticality-${f.criticality?.name}',
                          ),
                          isExpanded: true,
                          initialValue: f.criticality,
                          isDense: true,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Criticité',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem<
                              ContextDependencyCriticality?
                            >(
                              value: null,
                              child: Text('Toutes'),
                            ),
                            for (final c in ContextDependencyCriticality.values)
                              DropdownMenuItem<ContextDependencyCriticality?>(
                                value: c,
                                child: Text(c.label),
                              ),
                          ],
                          onChanged: (v) => widget.onFiltersChanged(
                            f.copyWith(
                              criticality: v,
                              clearCriticality: v == null,
                            ),
                          ),
                        ),
                  ),

                  // Type d'applicatif (Applicatifs & C4)
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<DomainSystemKind?>(
                      key: ValueKey(
                        'context-map-filter-system-kind-${f.systemKind?.name}',
                      ),
                      isExpanded: true,
                      initialValue: f.systemKind,
                      isDense: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Type d’applicatif',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<DomainSystemKind?>(
                          value: null,
                          child: Text('Tous les types'),
                        ),
                        for (final k in DomainSystemKind.values)
                          DropdownMenuItem<DomainSystemKind?>(
                            value: k,
                            child: Text(
                              k.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => widget.onFiltersChanged(
                        f.copyWith(
                          systemKind: v,
                          clearSystemKind: v == null,
                        ),
                      ),
                    ),
                  ),

                  // Type conteneur C4 (Modèle C4)
                  SizedBox(
                    width: 180,
                    child: DropdownButtonFormField<C4ContainerKind?>(
                      key: ValueKey(
                        'context-map-filter-c4-kind-${f.c4ContainerKind?.name}',
                      ),
                      isExpanded: true,
                      initialValue: f.c4ContainerKind,
                      isDense: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Type C4',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<C4ContainerKind?>(
                          value: null,
                          child: Text('Tous les conteneurs'),
                        ),
                        for (final k in C4ContainerKind.values)
                          DropdownMenuItem<C4ContainerKind?>(
                            value: k,
                            child: Text(
                              k.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => widget.onFiltersChanged(
                        f.copyWith(
                          c4ContainerKind: v,
                          clearC4ContainerKind: v == null,
                        ),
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
      if (f.maturity != null)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Maturité : ${f.maturity!.label}'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(clearMaturity: true)),
        ),
      if (f.relationType != null)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Pattern : ${f.relationType!.shortCode}'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(clearRelationType: true)),
        ),
      if (f.dependencyMode != null)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Mode : ${f.dependencyMode!.shortLabel}'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(clearDependencyMode: true)),
        ),
      if (f.criticality != null)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Criticité : ${f.criticality!.label}'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(clearCriticality: true)),
        ),
      if (f.systemKind != null)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('Applicatif : ${f.systemKind!.shortLabel}'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(clearSystemKind: true)),
        ),
      if (f.c4ContainerKind != null)
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('C4 : ${f.c4ContainerKind!.shortLabel}'),
          onDeleted: () =>
              widget.onFiltersChanged(f.copyWith(clearC4ContainerKind: true)),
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
