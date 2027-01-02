/// Panneau inspecteur latéral du visualiseur « Plan » ([PlanInspectorPanel]) :
/// affiche les détails du nœud, de la liaison ou du parcours actif et propose
/// la navigation directe vers l'atelier Design correspondant.
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../spec_forge_glass.dart';
import '../context_map/context_map_canvas_tab.dart' show criticalityColor;
import 'plan_nested_canvas.dart' show planNodeAccentColor, planNodeIcon;

/// Inspecteur latéral droit du visualiseur en poupées russes.
class PlanInspectorPanel extends StatelessWidget {
  /// Largeur par défaut de l'inspecteur en pixels logiques.
  static const double defaultWidth = 330.0;

  /// Crée l'inspecteur du Plan.
  const PlanInspectorPanel({
    required this.graph,
    required this.focusNodeId,
    required this.selectedNode,
    required this.selectedEdge,
    required this.activeFlow,
    required this.onSelectNode,
    required this.onDrillDownNode,
    required this.onOpenDesignTarget,
    required this.onClose,
    this.filters = ArchitecturePlanFilter.empty,
    this.layoutPlan,
    this.onCenterOnNode,
    this.onTogglePinNode,
    this.onHideNode,
    this.onExpandNodeNeighbors,
    this.onSetPathSource,
    this.onSetPathTarget,
    this.onSetHubRailSide,
    this.width = defaultWidth,
    this.showLeftBorder = true,
    super.key,
  });

  /// Graphe projeté complet.
  final ArchitecturePlanGraph graph;

  /// Identifiant de la boîte racine actuellement zoomée.
  final String focusNodeId;

  /// Nœud sélectionné (prioritaire si non nul).
  final PlanNode? selectedNode;

  /// Liaison sélectionnée si aucun n'œud n'est sélectionné.
  final PlanEdge? selectedEdge;

  /// Calque de parcours transverse actif.
  final PlanFlowOverlay? activeFlow;

  /// État courant des filtres (pour afficher les statuts Pivot / Épinglé).
  final ArchitecturePlanFilter filters;

  /// Plan de mise en page courant (pour afficher/modifier le bord Rail Hub d'un bloc).
  final PlanLayoutPlan? layoutPlan;

  /// Sélectionne un nœud depuis une liste d'enfants ou de relations.
  final ValueChanged<PlanNode> onSelectNode;

  /// Zoome dans une boîte possédant des enfants.
  final ValueChanged<PlanNode> onDrillDownNode;

  /// Ouvre l'éditeur Design correspondant au nœud.
  final ValueChanged<PlanNode> onOpenDesignTarget;

  /// Ferme l'inspecteur.
  final VoidCallback onClose;

  /// Centre le graphe autour du nœud sélectionné.
  final ValueChanged<PlanNode>? onCenterOnNode;

  /// Épingle ou désépingle le nœud sélectionné.
  final ValueChanged<PlanNode>? onTogglePinNode;

  /// Masque le nœud sélectionné.
  final ValueChanged<PlanNode>? onHideNode;

  /// Déplie les voisins masqués du nœud sélectionné.
  final ValueChanged<PlanNode>? onExpandNodeNeighbors;

  /// Définit le nœud comme départ (A) de chemin.
  final ValueChanged<PlanNode>? onSetPathSource;

  /// Définit le nœud comme arrivée (B) de chemin.
  final ValueChanged<PlanNode>? onSetPathTarget;

  /// Épingle le nœud en Rail Transverse sur un des 4 bords (ou `null` pour le remettre dans les couloirs).
  final void Function(PlanNode node, PlanHubRailSide? side)? onSetHubRailSide;

  /// Largeur du panneau en pixels logiques.
  final double width;

  /// Affiche une bordure gauche fine (désactivée lorsqu'un `SpecSplitHandle` précède le panneau).
  final bool showLeftBorder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      key: const ValueKey('plan-inspector-panel'),
      width: width,
      decoration: showLeftBorder
          ? BoxDecoration(
              border: Border(left: BorderSide(color: colors.outlineVariant)),
            )
          : null,
      child: Material(
        color: SpecForgeGlass.fill(colors),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    selectedNode != null
                        ? 'Inspecteur · ${selectedNode!.kind.shortLabel}'
                        : (selectedEdge != null
                              ? 'Inspecteur · ${selectedEdge!.kind.label}'
                              : (activeFlow != null
                                    ? 'Parcours · ${activeFlow!.kindLabel}'
                                    : 'Inspecteur')),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Fermer l’inspecteur',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: selectedNode != null
                ? _buildNodeDetails(context, selectedNode!, theme, colors)
                : (selectedEdge != null
                      ? _buildEdgeDetails(context, selectedEdge!, theme, colors)
                      : (activeFlow != null
                            ? _buildFlowDetails(
                                context,
                                activeFlow!,
                                theme,
                                colors,
                              )
                            : _buildEmptyState(theme, colors))),
          ),
        ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Cliquez sur une boîte ou une liaison du Plan pour inspecter ses détails, ses enfants et ouvrir l’éditeur Design associé.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildNodeDetails(
    BuildContext context,
    PlanNode node,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final accent = planNodeAccentColor(node, colors);
    final relatedEdges = graph.edges
        .where((e) => e.sourceNodeId == node.id || e.targetNodeId == node.id)
        .toList();
    final cKey = node.canonicalEntityKey;
    final hasCanonical = cKey != null && cKey.isNotEmpty && !node.isVirtual;
    final isPivot = hasCanonical && filters.pivotEntityKeys.contains(cKey);
    final isPinned = hasCanonical && filters.pinnedEntityKeys.contains(cKey);
    final hiddenNb = hasCanonical
        ? graph.stats.hiddenNeighborCounts[cKey]
        : null;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(planNodeIcon(node.kind), size: 18, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    node.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    node.kind.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (node.code.isNotEmpty ||
            node.ownerTeam.isNotEmpty ||
            node.protocolOrTech.isNotEmpty ||
            node.badges.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (node.code.isNotEmpty)
                _InfoChip(label: node.code, mono: true, color: colors.primary),
              if (node.ownerTeam.isNotEmpty)
                _InfoChip(
                  label: 'Équipe : ${node.ownerTeam}',
                  color: colors.secondary,
                ),
              if (node.protocolOrTech.isNotEmpty)
                _InfoChip(
                  label: node.protocolOrTech,
                  color: colors.tertiary,
                ),
              for (final badge in node.badges)
                _InfoChip(label: badge, color: colors.outline),
            ],
          ),
        ],
        if (node.description.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            node.description,
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (node.children.isNotEmpty && node.id != focusNodeId)
              FilledButton.tonalIcon(
                key: const ValueKey('plan-inspector-drill-btn'),
                onPressed: () => onDrillDownNode(node),
                icon: const Icon(Icons.zoom_in_rounded, size: 16),
                label: const Text('Zoomer dedans'),
              ),
            if (node.designTarget != null && !node.isVirtual)
              FilledButton.icon(
                key: const ValueKey('plan-inspector-open-editor-btn'),
                onPressed: () => onOpenDesignTarget(node),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(node.designTarget!.label),
              ),
          ],
        ),
        if (hasCanonical &&
            (onCenterOnNode != null ||
                onTogglePinNode != null ||
                onHideNode != null ||
                onExpandNodeNeighbors != null)) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (onCenterOnNode != null)
                OutlinedButton.icon(
                  key: const ValueKey('plan-inspector-center-btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => onCenterOnNode!(node),
                  icon: Icon(
                    isPivot
                        ? Icons.location_disabled_rounded
                        : Icons.my_location_rounded,
                    size: 14,
                  ),
                  label: Text(
                    isPivot ? 'Quitter le centrage' : 'Centrer (±1)',
                  ),
                ),
              if (onExpandNodeNeighbors != null &&
                  hiddenNb != null &&
                  hiddenNb.total > 0)
                OutlinedButton.icon(
                  key: const ValueKey('plan-inspector-expand-neighbors-btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => onExpandNodeNeighbors!(node),
                  icon: const Icon(Icons.hub_outlined, size: 14),
                  label: Text('+${hiddenNb.total} voisin(s)'),
                ),
              if (onTogglePinNode != null)
                OutlinedButton.icon(
                  key: const ValueKey('plan-inspector-pin-btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => onTogglePinNode!(node),
                  icon: Icon(
                    isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    size: 14,
                  ),
                  label: Text(isPinned ? 'Désépingler' : 'Épingler'),
                ),
              if (onHideNode != null)
                OutlinedButton.icon(
                  key: const ValueKey('plan-inspector-hide-btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => onHideNode!(node),
                  icon: const Icon(Icons.visibility_off_outlined, size: 14),
                  label: const Text('Masquer'),
                ),
              if (onSetPathSource != null)
                OutlinedButton.icon(
                  key: const ValueKey('plan-inspector-path-src-btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => onSetPathSource!(node),
                  icon: const Icon(Icons.logout_rounded, size: 14),
                  label: const Text('Chemin A →'),
                ),
              if (onSetPathTarget != null)
                OutlinedButton.icon(
                  key: const ValueKey('plan-inspector-path-dst-btn'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => onSetPathTarget!(node),
                  icon: const Icon(Icons.login_rounded, size: 14),
                  label: const Text('→ Chemin B'),
                ),
            ],
          ),
        if (hasCanonical &&
            node.id != focusNodeId &&
            onSetHubRailSide != null) ...[
          const SizedBox(height: 12),
          Text(
            'Rail Hub Transverse (bord)',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          () {
            final currentSide = layoutPlan?.hubRailSideFor(cKey);
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  key: const ValueKey('plan-inspector-rail-none'),
                  label: const Text('Normal'),
                  selected: currentSide == null,
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    if (selected) onSetHubRailSide!(node, null);
                  },
                ),
                for (final side in PlanHubRailSide.values)
                  ChoiceChip(
                    key: ValueKey('plan-inspector-rail-${side.name}'),
                    label: Text(side.label),
                    selected: currentSide == side,
                    visualDensity: VisualDensity.compact,
                    onSelected: (selected) {
                      onSetHubRailSide!(node, selected ? side : null);
                    },
                  ),
              ],
            );
          }(),
        ],
        ],
        if (node.sharedInContexts.isNotEmpty) ...[
          const Divider(height: 22),
          Text(
            'Contextes associés (${node.sharedInContexts.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final ctx in node.sharedInContexts)
                _InfoChip(label: ctx, color: colors.secondary),
            ],
          ),
        ],
        if (node.attributes.isNotEmpty) ...[
          const Divider(height: 24),
          Text(
            'Détails & Attributs (${node.attributes.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final attr in node.attributes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• $attr',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                ),
              ),
            ),
        ],
        if (node.children.isNotEmpty) ...[
          const Divider(height: 24),
          Text(
            'Contenu imbriqué (${node.children.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final child in node.children)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: Icon(
                planNodeIcon(child.kind),
                size: 16,
                color: planNodeAccentColor(child, colors),
              ),
              title: Text(
                child.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: child.subtitle.isNotEmpty
                  ? Text(
                      child.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  : null,
              trailing: child.children.isNotEmpty
                  ? IconButton(
                      tooltip: 'Zoomer dans ${child.title}',
                      iconSize: 16,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onDrillDownNode(child),
                      icon: const Icon(Icons.chevron_right_rounded),
                    )
                  : null,
              onTap: () => onSelectNode(child),
            ),
        ],
        if (relatedEdges.isNotEmpty) ...[
          const Divider(height: 24),
          Text(
            'Relations directes (${relatedEdges.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final edge in relatedEdges)
            _buildEdgeTile(edge, node.id, theme, colors),
        ],
      ],
    );
  }

  Widget _buildEdgeTile(
    PlanEdge edge,
    String currentNodeId,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final isOutgoing = edge.sourceNodeId == currentNodeId;
    final otherId = isOutgoing ? edge.targetNodeId : edge.sourceNodeId;
    final other = graph.nodeById(otherId);
    final arrow = edge.isSymmetric ? '↔' : (isOutgoing ? '→' : '←');
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(
        edge.isAsync ? Icons.bolt_rounded : Icons.compare_arrows_rounded,
        size: 16,
        color: criticalityColor(edge.criticality, colors),
      ),
      title: Text(
        '$arrow ${other?.title ?? otherId}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        edge.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      onTap: other == null ? null : () => onSelectNode(other),
    );
  }

  Widget _buildEdgeDetails(
    BuildContext context,
    PlanEdge edge,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final src = graph.nodeById(edge.sourceNodeId);
    final dst = graph.nodeById(edge.targetNodeId);
    final critColor = criticalityColor(edge.criticality, colors);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _InfoChip(label: edge.kind.label, color: colors.primary),
            _InfoChip(
              label: 'Criticité : ${edge.criticality.label}',
              color: critColor,
            ),
            if (edge.isAsync)
              _InfoChip(label: 'Asynchrone', color: colors.tertiary),
            if (edge.protocol.isNotEmpty)
              _InfoChip(label: edge.protocol, color: colors.secondary),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          edge.label,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (edge.description.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            edge.description,
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
        ],
        const Divider(height: 24),
        if (src != null)
          ListTile(
            dense: true,
            leading: const Icon(Icons.logout_rounded, size: 16),
            title: Text(src.title),
            subtitle: const Text('Source'),
            onTap: () => onSelectNode(src),
          ),
        if (dst != null)
          ListTile(
            dense: true,
            leading: const Icon(Icons.login_rounded, size: 16),
            title: Text(dst.title),
            subtitle: const Text('Cible'),
            onTap: () => onSelectNode(dst),
          ),
      ],
    );
  }

  Widget _buildFlowDetails(
    BuildContext context,
    PlanFlowOverlay flow,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _InfoChip(label: flow.kindLabel, color: colors.tertiary),
        const SizedBox(height: 8),
        Text(
          flow.title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (flow.description.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            flow.description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        const Divider(height: 22),
        Text(
          'Étapes du parcours (${flow.steps.length})',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        for (final step in flow.steps)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: CircleAvatar(
              radius: 12,
              backgroundColor: colors.tertiary,
              child: Text(
                '${step.stepNumber}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colors.onTertiary,
                ),
              ),
            ),
            title: Text(
              step.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: step.detail.isNotEmpty
                ? Text(
                    step.detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                : null,
            onTap: () {
              final target = graph.nodeById(step.nodeId);
              if (target != null) onSelectNode(target);
            },
          ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.label,
    required this.color,
    this.mono = false,
  });

  final String label;
  final Color color;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          fontFamily: mono ? 'monospace' : null,
          color: color,
        ),
      ),
    );
  }
}
