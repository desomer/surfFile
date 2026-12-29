/// Recherche et filtres du catalogue « Modèles et contrats » : critères purs
/// ([DomainContractsFilter]) et barre de saisie ([DomainContractsFilterBar]).
library;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_contracts.dart';
import '../../models/domain_layer_spec.dart';
import '../../services/spec_design_drift_analyzer.dart';
import 'contract_entry_view.dart';

/// Situation de la couche Domain d'une entrée éligible.
enum ContractDomainLayerFilter {
  /// Aucun élément n'est défini dans la couche Domain.
  missing('Manquante'),

  /// La couche existe mais la Spec a changé depuis la promotion.
  specModified('Modifiée par les Spec'),

  /// La couche existe et aucune dérive n'est signalée.
  aligned('Renseignée et alignée');

  /// Associe la situation à son libellé.
  const ContractDomainLayerFilter(this.label);

  /// Libellé affiché dans le menu.
  final String label;
}

/// Étape de réalisation associée à l'avancement recherché.
typedef ContractProgressFilter = ({ContractStage stage, ContractStatus status});

/// Critères de filtrage du catalogue de contrats.
///
/// Les critères se cumulent ; les valeurs d'un même critère sont alternatives.
@immutable
class DomainContractsFilter {
  /// Crée un filtre ; un critère vide n'écarte aucune entrée.
  DomainContractsFilter({
    this.query = '',
    Set<String> types = const {},
    Set<ContractDomainLayerFilter> domainLayers = const {},
    Set<ContractProgressFilter> progress = const {},
  }) : types = Set.unmodifiable(types),
       domainLayers = Set.unmodifiable(domainLayers),
       progress = Set.unmodifiable(progress);

  /// Filtre neutre.
  static final empty = DomainContractsFilter();

  /// Texte recherché dans le nom, le titre et la description.
  final String query;

  /// Types DSL retenus.
  final Set<String> types;

  /// Situations de couche Domain retenues.
  final Set<ContractDomainLayerFilter> domainLayers;

  /// Avancements retenus : alternatifs au sein d'une étape, cumulés entre étapes.
  final Set<ContractProgressFilter> progress;

  /// Vrai si au moins un critère est renseigné.
  bool get isActive =>
      query.trim().isNotEmpty ||
      types.isNotEmpty ||
      domainLayers.isNotEmpty ||
      progress.isNotEmpty;

  /// Copie le filtre en remplaçant les critères fournis.
  DomainContractsFilter copyWith({
    String? query,
    Set<String>? types,
    Set<ContractDomainLayerFilter>? domainLayers,
    Set<ContractProgressFilter>? progress,
  }) => DomainContractsFilter(
    query: query ?? this.query,
    types: types ?? this.types,
    domainLayers: domainLayers ?? this.domainLayers,
    progress: progress ?? this.progress,
  );

  /// Indique si l'entrée [node] de [document] satisfait tous les critères.
  bool matches(
    DomainContracts document,
    JsonNode node, {
    DomainSpecDriftReport? drift,
  }) {
    if (types.isNotEmpty && !types.contains(node.type)) return false;
    final detail = document.details[node.id] ?? ContractDetails.defaults;
    for (final stage in {for (final item in progress) item.stage}) {
      final status = detail.states[stage] ?? ContractStatus.pending;
      if (!progress.contains((stage: stage, status: status))) return false;
    }
    final terms = _fold(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    if (terms.isNotEmpty) {
      final text = _fold(
        '${node.name}\n${detail.title}\n'
        '${document.objects[node.id]?.description ?? ''}',
      );
      if (!terms.every(text.contains)) return false;
    }
    return domainLayers.isEmpty ||
        domainLayers.contains(_domainLayerOf(document, node, drift));
  }

  static ContractDomainLayerFilter? _domainLayerOf(
    DomainContracts document,
    JsonNode node,
    DomainSpecDriftReport? drift,
  ) {
    if (!HexagonalDomainLayerSpec.isEligibleType(node.type)) return null;
    if (document.domainLayerFor(node).totalItemsCount == 0) {
      return ContractDomainLayerFilter.missing;
    }
    return (drift?.driftForEntry(node.id)?.hasDrift ?? false)
        ? ContractDomainLayerFilter.specModified
        : ContractDomainLayerFilter.aligned;
  }

  static final _accents = <RegExp, String>{
    RegExp('[àâäáã]'): 'a',
    RegExp('[éèêë]'): 'e',
    RegExp('[îïí]'): 'i',
    RegExp('[ôöóõ]'): 'o',
    RegExp('[ùûüú]'): 'u',
    RegExp('ç'): 'c',
    RegExp('œ'): 'oe',
  };

  /// Ignore la casse et les accents.
  static String _fold(String raw) => _accents.entries.fold(
    raw.toLowerCase(),
    (text, accent) => text.replaceAll(accent.key, accent.value),
  );

  @override
  bool operator ==(Object other) =>
      other is DomainContractsFilter &&
      other.query == query &&
      setEquals(other.types, types) &&
      setEquals(other.domainLayers, domainLayers) &&
      setEquals(other.progress, progress);

  @override
  int get hashCode => Object.hash(
    query,
    Object.hashAllUnordered(types),
    Object.hashAllUnordered(domainLayers),
    Object.hashAllUnordered(progress),
  );
}

/// Barre de recherche et de filtres placée au-dessus de l'arbre des contrats.
class DomainContractsFilterBar extends StatelessWidget {
  /// Crée la barre pilotée par [filter].
  const DomainContractsFilterBar({
    required this.filter,
    required this.searchController,
    required this.availableTypes,
    required this.visibleCount,
    required this.totalCount,
    required this.onChanged,
    required this.onReset,
    super.key,
  });

  /// Critères courants.
  final DomainContractsFilter filter;

  /// Contrôleur du champ de recherche.
  final TextEditingController searchController;

  /// Types présents dans le catalogue, proposés dans le menu « Type ».
  final Set<String> availableTypes;

  /// Nombre d'entrées affichées.
  final int visibleCount;

  /// Nombre d'entrées avant filtrage.
  final int totalCount;

  /// Appelé à chaque changement de critère.
  final ValueChanged<DomainContractsFilter> onChanged;

  /// Efface tous les critères, champ de recherche compris.
  final VoidCallback onReset;

  static Set<T> _toggle<T>(Set<T> values, T value) => values.contains(value)
      ? values.difference({value})
      : {...values, value};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final types = [
      for (final type in DomainContracts.types)
        if (availableTypes.contains(type) || filter.types.contains(type)) type,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 260,
            child: TextField(
              key: const ValueKey('domain-contracts-search'),
              controller: searchController,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                hintText: 'Rechercher un modèle ou contrat…',
                prefixIcon: const Icon(Icons.search_rounded, size: 17),
                suffixIcon: filter.query.isEmpty
                    ? null
                    : IconButton(
                        key: const ValueKey('domain-contracts-search-clear'),
                        tooltip: 'Effacer la recherche',
                        icon: const Icon(Icons.close_rounded, size: 15),
                        onPressed: () {
                          searchController.clear();
                          onChanged(filter.copyWith(query: ''));
                        },
                      ),
              ),
              onChanged: (value) => onChanged(filter.copyWith(query: value)),
            ),
          ),
          _FilterMenu(
            key: const ValueKey('domain-contracts-filter-type'),
            label: 'Type',
            selectedCount: filter.types.length,
            children: [
              for (final type in types)
                _option(
                  id: 'type-$type',
                  label: type,
                  selected: filter.types.contains(type),
                  onToggle: () => onChanged(
                    filter.copyWith(types: _toggle(filter.types, type)),
                  ),
                ),
            ],
          ),
          _FilterMenu(
            key: const ValueKey('domain-contracts-filter-layer'),
            label: 'Couche Domain',
            selectedCount: filter.domainLayers.length,
            children: [
              for (final layer in ContractDomainLayerFilter.values)
                _option(
                  id: 'layer-${layer.name}',
                  label: layer.label,
                  selected: filter.domainLayers.contains(layer),
                  onToggle: () => onChanged(
                    filter.copyWith(
                      domainLayers: _toggle(filter.domainLayers, layer),
                    ),
                  ),
                ),
            ],
          ),
          _FilterMenu(
            key: const ValueKey('domain-contracts-filter-progress'),
            label: 'Avancement',
            selectedCount: filter.progress.length,
            children: [
              for (final stage in ContractStage.values)
                for (final status in ContractStatus.values)
                  _option(
                    id: 'progress-${stage.name}-${status.name}',
                    label:
                        '${contractStageLabels[stage]} : ${contractStatusLabels[status]}',
                    icon: contractStageIcons[stage],
                    selected: filter.progress.contains((
                      stage: stage,
                      status: status,
                    )),
                    onToggle: () => onChanged(
                      filter.copyWith(
                        progress: _toggle(filter.progress, (
                          stage: stage,
                          status: status,
                        )),
                      ),
                    ),
                  ),
            ],
          ),
          if (filter.isActive) ...[
            Text(
              '$visibleCount / $totalCount',
              key: const ValueKey('domain-contracts-filter-count'),
              style: theme.textTheme.labelMedium,
            ),
            TextButton.icon(
              key: const ValueKey('domain-contracts-filter-reset'),
              onPressed: onReset,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
              label: const Text('Réinitialiser'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _option({
    required String id,
    required String label,
    required bool selected,
    required VoidCallback onToggle,
    IconData? icon,
  }) => CheckboxMenuButton(
    key: ValueKey('domain-contracts-filter-$id'),
    value: selected,
    closeOnActivate: false,
    trailingIcon: icon == null ? null : Icon(icon, size: 15),
    onChanged: (_) => onToggle(),
    child: Text(label),
  );
}

/// Bouton ouvrant un menu à choix multiples, accentué s'il filtre la liste.
class _FilterMenu extends StatelessWidget {
  const _FilterMenu({
    required this.label,
    required this.selectedCount,
    required this.children,
    super.key,
  });

  final String label;
  final int selectedCount;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final active = selectedCount > 0;
    return MenuAnchor(
      menuChildren: children,
      builder: (context, menu, _) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          backgroundColor: active ? colors.secondaryContainer : null,
          foregroundColor: active ? colors.onSecondaryContainer : null,
        ),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        iconAlignment: IconAlignment.end,
        icon: const Icon(Icons.arrow_drop_down_rounded, size: 18),
        label: Text(active ? '$label ($selectedCount)' : label),
      ),
    );
  }
}
