/// Panneau latéral gauche « Inventaire (Outliner) » du Plan interactif du SI :
/// permet de parcourir rapidement les Applications, Bounded Contexts, Acteurs
/// et Capabilities, de les cocher/décocher individuellement, de les épingler ou
/// de centrer le graphe autour d'un élément en 1 clic ([PlanOutlinerPanel]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../../models/domain_catalog.dart';
import '../../../services/architecture_plan_builder.dart';
import '../../spec_forge_glass.dart';

enum _OutlinerTab {
  applications('Apps'),
  boundedContexts('BC'),
  domains('Domaines');

  const _OutlinerTab(this.label);
  final String label;
}

/// Panneau latéral gauche de curation rapide du contenu du Plan.
class PlanOutlinerPanel extends StatefulWidget {
  /// Largeur par défaut du panneau d'inventaire en pixels logiques.
  static const double defaultWidth = 286.0;

  /// Crée le panneau d'inventaire.
  const PlanOutlinerPanel({
    required this.catalog,
    required this.filters,
    required this.selectedNode,
    required this.onFiltersChanged,
    required this.onCenterOnEntity,
    required this.onFocusEntityOnCanvas,
    required this.onClose,
    super.key,
  });

  /// Catalogue source complet.
  final DomainCatalog catalog;

  /// État courant des filtres (épinglés, masqués, pivots…).
  final ArchitecturePlanFilter filters;

  /// Nœud actuellement sélectionné sur le canevas.
  final PlanNode? selectedNode;

  /// Met à jour les filtres (masquage, épinglage, réinitialisation curation).
  final ValueChanged<ArchitecturePlanFilter> onFiltersChanged;

  /// Centre le graphe (Ego-Graph sans doublon) autour d'une clé canonique.
  final ValueChanged<String> onCenterOnEntity;

  /// Sélectionne/localise une clé canonique sur le canevas.
  final ValueChanged<String> onFocusEntityOnCanvas;

  /// Ferme le panneau latéral.
  final VoidCallback onClose;

  @override
  State<PlanOutlinerPanel> createState() => _PlanOutlinerPanelState();
}

class _PlanOutlinerPanelState extends State<PlanOutlinerPanel> {
  final TextEditingController _searchCtrl = TextEditingController();
  _OutlinerTab _activeTab = _OutlinerTab.applications;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleHidden(String canonicalKey) {
    final nextHidden = Set<String>.of(widget.filters.hiddenEntityKeys);
    final nextPinned = Set<String>.of(widget.filters.pinnedEntityKeys);
    if (!nextHidden.add(canonicalKey)) {
      nextHidden.remove(canonicalKey);
    } else {
      nextPinned.remove(canonicalKey);
    }
    widget.onFiltersChanged(
      widget.filters.copyWith(
        hiddenEntityKeys: nextHidden,
        pinnedEntityKeys: nextPinned,
      ),
    );
  }

  void _togglePinned(String canonicalKey) {
    final nextPinned = Set<String>.of(widget.filters.pinnedEntityKeys);
    final nextHidden = Set<String>.of(widget.filters.hiddenEntityKeys);
    if (!nextPinned.add(canonicalKey)) {
      nextPinned.remove(canonicalKey);
    } else {
      nextHidden.remove(canonicalKey);
    }
    widget.onFiltersChanged(
      widget.filters.copyWith(
        pinnedEntityKeys: nextPinned,
        hiddenEntityKeys: nextHidden,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final catalog = widget.catalog;
    final f = widget.filters;
    final queryLower = _query.trim().toLowerCase();

    final items = _buildItems(catalog, queryLower);
    final hiddenCount = f.hiddenEntityKeys.length;
    final pinnedCount = f.pinnedEntityKeys.length;

    return Container(
      key: const ValueKey('plan-outliner-panel'),
      width: PlanOutlinerPanel.defaultWidth,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: colors.outlineVariant)),
      ),
      child: Material(
        color: SpecForgeGlass.fill(colors),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // En-tête
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
              child: Row(
                children: [
                  Icon(Icons.checklist_rounded,
                      size: 16, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Inventaire du graphe',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fermer l’inventaire',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),

            // Champ recherche + onglets
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Column(
                spacing: 6,
                children: [
                  TextField(
                    key: const ValueKey('plan-outliner-search'),
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search_rounded, size: 16),
                      hintText: 'Chercher dans l’inventaire…',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              iconSize: 15,
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  SegmentedButton<_OutlinerTab>(
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    showSelectedIcon: false,
                    segments: [
                      for (final tab in _OutlinerTab.values)
                        ButtonSegment<_OutlinerTab>(
                          value: tab,
                          label: Text(
                            tab.label,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                    ],
                    selected: {_activeTab},
                    onSelectionChanged: (s) =>
                        setState(() => _activeTab = s.first),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Liste d'éléments
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'Aucun élément trouvé.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      primary: false,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final isHidden = f.hiddenEntityKeys.contains(item.key);
                        final isPinned = f.pinnedEntityKeys.contains(item.key);
                        final isPivot = f.pivotEntityKeys.contains(item.key);
                        final isSelected =
                            widget.selectedNode?.canonicalEntityKey == item.key;

                        return InkWell(
                          key: ValueKey('plan-outliner-item-${item.key}'),
                          onTap: () => widget.onFocusEntityOnCanvas(item.key),
                          child: Container(
                            color: isSelected
                                ? colors.primaryContainer.withValues(
                                    alpha: 0.4,
                                  )
                                : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: Checkbox(
                                    key: ValueKey(
                                      'plan-outliner-check-${item.key}',
                                    ),
                                    value: !isHidden,
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    onChanged: (_) => _toggleHidden(item.key),
                                  ),
                                ),
                                Icon(
                                  item.icon,
                                  size: 14,
                                  color: isHidden
                                      ? colors.outline
                                      : (isPivot
                                            ? colors.primary
                                            : colors.onSurfaceVariant),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: isPivot || isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              decoration: isHidden
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                              color: isHidden
                                                  ? colors.onSurfaceVariant
                                                  : colors.onSurface,
                                            ),
                                      ),
                                      if (item.subtitle.isNotEmpty)
                                        Text(
                                          item.subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                fontSize: 10,
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                                Tooltip(
                                  message: isPinned
                                      ? 'Désépingler'
                                      : 'Épingler (toujours visible)',
                                  child: IconButton(
                                    key: ValueKey(
                                      'plan-outliner-pin-${item.key}',
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 26,
                                      minHeight: 26,
                                    ),
                                    iconSize: 14,
                                    color: isPinned
                                        ? colors.tertiary
                                        : colors.onSurfaceVariant.withValues(
                                            alpha: 0.65,
                                          ),
                                    onPressed: () => _togglePinned(item.key),
                                    icon: Icon(
                                      isPinned
                                          ? Icons.push_pin_rounded
                                          : Icons.push_pin_outlined,
                                    ),
                                  ),
                                ),
                                Tooltip(
                                  message:
                                      'Centrer le graphe autour de ${item.title} (±1 saut, sans doublon)',
                                  child: IconButton(
                                    key: ValueKey(
                                      'plan-outliner-center-${item.key}',
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 26,
                                      minHeight: 26,
                                    ),
                                    iconSize: 14,
                                    color: isPivot
                                        ? colors.primary
                                        : colors.onSurfaceVariant.withValues(
                                            alpha: 0.75,
                                          ),
                                    onPressed: () =>
                                        widget.onCenterOnEntity(item.key),
                                    icon: const Icon(
                                      Icons.my_location_rounded,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),

            // Pied de panneau : statistiques de curation + rétablissement
            if (hiddenCount > 0 || pinnedCount > 0) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          if (hiddenCount > 0) '$hiddenCount masquée(s)',
                          if (pinnedCount > 0) '$pinnedCount épinglée(s)',
                        ].join(' · '),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('plan-outliner-reset-curation'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => widget.onFiltersChanged(
                        f.copyWith(
                          hiddenEntityKeys: const <String>{},
                          pinnedEntityKeys: const <String>{},
                          expandedNeighborKeys: const <String>{},
                        ),
                      ),
                      child: const Text('Tout rétablir'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<_OutlinerItem> _buildItems(DomainCatalog catalog, String queryLower) {
    final items = <_OutlinerItem>[];
    final domainNames = <String, String>{
      for (final d in catalog.domains) d.id: d.name,
    };

    switch (_activeTab) {
      case _OutlinerTab.applications:
        for (final svc in catalog.microservices) {
          final domName = domainNames[svc.domainId] ?? '';
          items.add(
            _OutlinerItem(
              key: ArchitecturePlanBuilder.serviceKey(svc.id),
              title: svc.name,
              subtitle: [
                svc.kind.shortLabel,
                if (domName.isNotEmpty) domName,
              ].join(' · '),
              icon: Icons.apps_rounded,
            ),
          );
        }
        final linkedC4Ids = <String>{
          for (final c4 in catalog.c4Architecture.containers)
            if (c4.linkedMicroserviceId != null &&
                catalog.serviceById(c4.linkedMicroserviceId!) != null)
              c4.id,
        };
        for (final c4 in catalog.c4Architecture.containers) {
          if (linkedC4Ids.contains(c4.id)) continue;
          items.add(
            _OutlinerItem(
              key: ArchitecturePlanBuilder.c4ContainerKey(c4.id),
              title: c4.name,
              subtitle: 'C4 · ${c4.kind.shortLabel}',
              icon: Icons.dns_outlined,
            ),
          );
        }
        for (final actor in catalog.c4Architecture.actors) {
          items.add(
            _OutlinerItem(
              key: ArchitecturePlanBuilder.actorKey(actor.id),
              title: actor.name,
              subtitle: actor.isExternal ? 'Acteur externe' : 'Acteur interne',
              icon: Icons.person_outline_rounded,
            ),
          );
        }
      case _OutlinerTab.boundedContexts:
        for (final bc in catalog.boundedContexts) {
          items.add(
            _OutlinerItem(
              key: ArchitecturePlanBuilder.boundedContextKey(bc.id),
              title: bc.name,
              subtitle: [
                bc.strategicType.label,
                if (bc.ownerTeam.isNotEmpty) bc.ownerTeam,
                '${bc.systemIds.length} app.',
              ].join(' · '),
              icon: Icons.account_tree_rounded,
            ),
          );
        }
      case _OutlinerTab.domains:
        for (final dom in catalog.domains) {
          items.add(
            _OutlinerItem(
              key: ArchitecturePlanBuilder.domainKey(dom.id),
              title: dom.name,
              subtitle: 'Domaine · ${dom.domainCode}',
              icon: Icons.domain_rounded,
            ),
          );
        }
        for (final prod in catalog.products) {
          items.add(
            _OutlinerItem(
              key: ArchitecturePlanBuilder.productKey(prod.id),
              title: prod.name,
              subtitle: 'Produit · ${prod.strategicType.label}',
              icon: Icons.inventory_2_outlined,
            ),
          );
        }
        for (final cap in catalog.enterpriseCapabilities) {
          items.add(
            _OutlinerItem(
              key: ArchitecturePlanBuilder.capabilityKey(cap.id),
              title: cap.name,
              subtitle: 'Capability · ${cap.strategicType.label}',
              icon: Icons.grid_view_rounded,
            ),
          );
        }
    }

    if (queryLower.isEmpty) return items;
    return items
        .where(
          (i) =>
              i.title.toLowerCase().contains(queryLower) ||
              i.subtitle.toLowerCase().contains(queryLower),
        )
        .toList();
  }
}

@immutable
class _OutlinerItem {
  const _OutlinerItem({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
}
