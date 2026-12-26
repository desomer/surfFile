/// Menus persistants de la barre d'outils du Plan interactif du SI : bouton
/// popover générique ([PlanToolbarMenu]), réglages de disposition
/// ([PlanLayoutMenu]) et réglages d'affichage ([PlanDisplayMenu]).
///
/// Un menu reste ouvert pendant les réglages (comparaison en direct sur le
/// graphe) et signale par un point tout réglage différent de sa valeur par
/// défaut.
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';

/// Bouton de barre d'outils ouvrant un popover de réglages persistant.
class PlanToolbarMenu extends StatelessWidget {
  /// Crée un bouton popover.
  const PlanToolbarMenu({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.width,
    required this.child,
    this.isModified = false,
    this.compact = false,
    super.key,
  });

  /// Clé du bouton déclencheur.
  final Key buttonKey;

  /// Icône du bouton.
  final IconData icon;

  /// Libellé du bouton (repris dans l'infobulle en mode [compact]).
  final String label;

  /// Infobulle décrivant le contenu du menu.
  final String tooltip;

  /// Largeur souhaitée du popover (bornée à la largeur de la fenêtre).
  final double width;

  /// Contenu du popover.
  final Widget child;

  /// Affiche le point « réglage modifié ».
  final bool isModified;

  /// Réduit le bouton à son icône.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final viewportWidth = MediaQuery.sizeOf(context).width;

    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.zero,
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
          width: math.min(width, math.max(viewportWidth - 32, 240)),
          child: _IntrinsicHeightBarrier(
            child: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      ],
      builder: (context, controller, _) => Tooltip(
        message:
            '${compact ? '$label — ' : ''}$tooltip'
            '${isModified ? '\nRéglages modifiés' : ''}',
        child: OutlinedButton(
          key: buttonKey,
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            minimumSize: const Size(40, 36),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            backgroundColor: controller.isOpen
                ? colors.secondaryContainer
                : null,
          ),
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(icon, size: 16),
              if (!compact) Text(label),
              if (isModified)
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              if (!compact)
                Icon(
                  controller.isOpen
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 16,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Arrête les requêtes de hauteur intrinsèque de [MenuAnchor].
///
/// La largeur du popover est fixe : son contenu n'a donc pas à être mesuré, ce
/// que `SegmentedButton` ne supporte pas avant sa première mise en page.
class _IntrinsicHeightBarrier extends SingleChildRenderObjectWidget {
  const _IntrinsicHeightBarrier({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderIntrinsicHeightBarrier();
}

class _RenderIntrinsicHeightBarrier extends RenderProxyBox {
  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;
}

/// Menu « Disposition » : auto-disposition, algorithme, orientation, rails de
/// hubs et réinitialisation du layout.
class PlanLayoutMenu extends StatelessWidget {
  /// Crée le menu de disposition.
  const PlanLayoutMenu({
    required this.layoutPlan,
    required this.autoLayout,
    required this.onAutoLayoutChanged,
    required this.onLayoutPlanChanged,
    required this.onReset,
    this.compact = false,
    super.key,
  });

  /// Plan de mise en page courant.
  final PlanLayoutPlan layoutPlan;

  /// Vrai si l'auto-disposition est active.
  final bool autoLayout;

  /// Active ou désactive l'auto-disposition.
  final ValueChanged<bool> onAutoLayoutChanged;

  /// Applique un plan de mise en page modifié.
  final ValueChanged<PlanLayoutPlan> onLayoutPlanChanged;

  /// Réinitialise couloirs, tailles et positions manuelles.
  final VoidCallback onReset;

  /// Réduit le bouton à son icône.
  final bool compact;

  /// Vrai si la disposition diffère des valeurs par défaut (les réglages de
  /// style des liens relèvent du menu « Affichage »).
  bool get _isModified =>
      !autoLayout ||
      layoutPlan
          .copyWith(
            edgeLabelsOnHoverOnly: false,
            edgeCurveStyle: PlanEdgeCurveStyle.cubic,
            edgeCurvature: 1.0,
          )
          .isNotEmpty;

  @override
  Widget build(BuildContext context) => PlanToolbarMenu(
    buttonKey: const ValueKey('plan-layout-menu-btn'),
    icon: Icons.account_tree_outlined,
    label: 'Disposition',
    tooltip: 'Placement des boîtes (${layoutPlan.algorithm.shortLabel})',
    width: 340,
    isModified: _isModified,
    compact: compact,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        _MenuToggle(
          toggleKey: const ValueKey('plan-auto-layout-toggle'),
          label: 'Auto-disposition',
          tooltip: 'Organise automatiquement les boîtes par flux pour limiter les croisements',
          value: autoLayout,
          onChanged: onAutoLayoutChanged,
        ),
        _MenuDropdown<PlanLayoutAlgorithm>(
          dropdownKey: const ValueKey('plan-algorithm-dropdown'),
          label: 'Algorithme',
          tooltip: layoutPlan.algorithm.description,
          value: layoutPlan.algorithm,
          options: {
            for (final algo in PlanLayoutAlgorithm.values)
              algo: algo.shortLabel,
          },
          onChanged: (next) =>
              onLayoutPlanChanged(layoutPlan.withLayout(algorithm: next)),
        ),
        _MenuDropdown<PlanLayoutOrientation>(
          dropdownKey: const ValueKey('plan-orientation-dropdown'),
          label: 'Orientation',
          tooltip: 'Sens de lecture du graphe',
          value: layoutPlan.orientation,
          options: {for (final o in PlanLayoutOrientation.values) o: o.label},
          onChanged: (next) =>
              onLayoutPlanChanged(layoutPlan.withLayout(orientation: next)),
        ),
        _MenuToggle(
          toggleKey: const ValueKey('plan-hub-rail-toggle'),
          label: 'Rail Hubs',
          tooltip: 'Promeut automatiquement les hubs très connectés (≥ 4 liens) en Rails Transverses répartis sur les bords (Haut, Bas, Gauche, Droite)',
          value:
              layoutPlan.autoDetectHubRail ||
              layoutPlan.allHubRailEntityKeys.isNotEmpty,
          onChanged: (v) => onLayoutPlanChanged(
            layoutPlan.copyWith(
              autoDetectHubRail: v,
              hubRailEntityKeys: v
                  ? layoutPlan.hubRailEntityKeys
                  : const <String>{},
              hubRailSides: v
                  ? layoutPlan.hubRailSides
                  : const <String, PlanHubRailSide>{},
              edgeCurveStyle: v
                  ? PlanEdgeCurveStyle.orthogonal
                  : layoutPlan.edgeCurveStyle,
            ),
          ),
        ),
        if (layoutPlan.isNotEmpty)
          Tooltip(
            message: 'Réinitialiser les couloirs IA, tailles par boîte et positions manuelles',
            child: TextButton.icon(
              key: const ValueKey('plan-reset-layout-btn'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: onReset,
              icon: const Icon(Icons.restart_alt_rounded, size: 15),
              label: const Text('Réinit. layout'),
            ),
          ),
      ],
    ),
  );
}

/// Menu « Affichage » : visibilité et style des liens, taille des cartes et
/// conteneurs vides.
class PlanDisplayMenu extends StatelessWidget {
  /// Crée le menu d'affichage.
  const PlanDisplayMenu({
    required this.layoutPlan,
    required this.filters,
    required this.showEdges,
    required this.hideEmptyContainers,
    required this.onShowEdgesChanged,
    required this.onHideEmptyContainersChanged,
    required this.onLayoutPlanChanged,
    required this.onFiltersChanged,
    this.compact = false,
    super.key,
  });

  /// Plan de mise en page courant (porte le style des liens).
  final PlanLayoutPlan layoutPlan;

  /// Filtres courants (portent la visibilité des liens et la taille des cartes).
  final ArchitecturePlanFilter filters;

  /// Vrai si les liens sont affichés.
  final bool showEdges;

  /// Vrai si les conteneurs vides sont masqués.
  final bool hideEmptyContainers;

  /// Affiche ou masque les liens.
  final ValueChanged<bool> onShowEdgesChanged;

  /// Masque ou affiche les conteneurs vides.
  final ValueChanged<bool> onHideEmptyContainersChanged;

  /// Applique un style de liens modifié.
  final ValueChanged<PlanLayoutPlan> onLayoutPlanChanged;

  /// Applique des filtres d'affichage modifiés.
  final ValueChanged<ArchitecturePlanFilter> onFiltersChanged;

  /// Réduit le bouton à son icône.
  final bool compact;

  bool get _hasCurvature =>
      layoutPlan.edgeCurveStyle == PlanEdgeCurveStyle.cubic ||
      layoutPlan.edgeCurveStyle == PlanEdgeCurveStyle.quadratic;

  bool get _isModified =>
      !showEdges ||
      hideEmptyContainers ||
      layoutPlan.edgeLabelsOnHoverOnly ||
      layoutPlan.edgeCurveStyle != PlanEdgeCurveStyle.cubic ||
      (layoutPlan.edgeCurvature - 1.0).abs() >= 0.01 ||
      filters.edgeHoverVisibility != PlanEdgeHoverVisibility.always ||
      filters.cardSizeMode != PlanCardSizeMode.comfortable;

  @override
  Widget build(BuildContext context) => PlanToolbarMenu(
    buttonKey: const ValueKey('plan-display-menu-btn'),
    icon: Icons.visibility_outlined,
    label: 'Affichage',
    tooltip: 'Liens, cartes et conteneurs vides',
    width: 340,
    isModified: _isModified,
    compact: compact,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        _MenuToggle(
          toggleKey: const ValueKey('plan-edges-toggle'),
          label: 'Flux & Relations',
          tooltip: 'Afficher les liens entre les boîtes',
          value: showEdges,
          onChanged: onShowEdgesChanged,
        ),
        if (showEdges) ...[
          _MenuToggle(
            toggleKey: const ValueKey('plan-clean-labels-toggle'),
            label: 'Épuré',
            tooltip: 'Mode épuré : garde les flèches propres et n’affiche les pastilles d’étiquettes qu’au survol ou à la sélection',
            value: layoutPlan.edgeLabelsOnHoverOnly,
            onChanged: (v) => onLayoutPlanChanged(
              layoutPlan.copyWith(edgeLabelsOnHoverOnly: v),
            ),
          ),
          _MenuDropdown<PlanEdgeHoverVisibility>(
            dropdownKey: const ValueKey('plan-edge-hover-mode-dropdown'),
            label: 'Liens',
            tooltip: filters.edgeHoverVisibility.description,
            value: filters.edgeHoverVisibility,
            options: {
              for (final m in PlanEdgeHoverVisibility.values) m: m.shortLabel,
            },
            onChanged: (next) =>
                onFiltersChanged(filters.copyWith(edgeHoverVisibility: next)),
          ),
          _MenuDropdown<PlanEdgeCurveStyle>(
            dropdownKey: const ValueKey('plan-edge-curve-dropdown'),
            label: 'Courbe',
            tooltip: layoutPlan.edgeCurveStyle.description,
            value: layoutPlan.edgeCurveStyle,
            options: {
              for (final st in PlanEdgeCurveStyle.values) st: st.shortLabel,
            },
            onChanged: (next) =>
                onLayoutPlanChanged(layoutPlan.copyWith(edgeCurveStyle: next)),
          ),
          if (_hasCurvature)
            _MenuDropdown<double>(
              dropdownKey: const ValueKey('plan-edge-curvature-dropdown'),
              label: 'Tension',
              tooltip: 'Amplitude / tension des courbes de Bézier',
              value: layoutPlan.edgeCurvature <= 0.7
                  ? 0.5
                  : (layoutPlan.edgeCurvature >= 1.3 ? 1.5 : 1.0),
              options: {0.5: 'Tendue', 1.0: 'Normale', 1.5: 'Ample'},
              onChanged: (next) =>
                  onLayoutPlanChanged(layoutPlan.copyWith(edgeCurvature: next)),
            ),
        ],
        const Divider(height: 8),
        _MenuDropdown<PlanCardSizeMode>(
          dropdownKey: const ValueKey('plan-card-size-dropdown'),
          label: 'Cartes',
          tooltip: filters.cardSizeMode.description,
          value: filters.cardSizeMode,
          options: {
            for (final sz in PlanCardSizeMode.values) sz: sz.shortLabel,
          },
          onChanged: (next) =>
              onFiltersChanged(filters.copyWith(cardSizeMode: next)),
        ),
        _MenuToggle(
          toggleKey: const ValueKey('plan-hide-empty-toggle'),
          label: 'Masquer vides',
          tooltip: 'Masquer les conteneurs sans contenu',
          value: hideEmptyContainers,
          onChanged: onHideEmptyContainersChanged,
        ),
      ],
    ),
  );
}

/// Ligne à cocher d'un menu de réglages.
class _MenuToggle extends StatelessWidget {
  const _MenuToggle({
    required this.toggleKey,
    required this.label,
    required this.tooltip,
    required this.value,
    required this.onChanged,
  });

  final Key toggleKey;
  final String label;
  final String tooltip;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: CheckboxListTile(
      key: toggleKey,
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
      value: value,
      onChanged: (v) => onChanged(v ?? false),
    ),
  );
}

/// Ligne « libellé + liste déroulante » d'un menu de réglages.
class _MenuDropdown<T> extends StatelessWidget {
  const _MenuDropdown({
    required this.dropdownKey,
    required this.label,
    required this.tooltip,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final Key dropdownKey;
  final String label;
  final String tooltip;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            SizedBox(
              width: 100,
              child: Text(label, style: theme.textTheme.bodyMedium),
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<T>(
                    key: dropdownKey,
                    value: value,
                    isDense: true,
                    isExpanded: true,
                    items: [
                      for (final entry in options.entries)
                        DropdownMenuItem<T>(
                          value: entry.key,
                          child: Text(
                            entry.value,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                    ],
                    onChanged: (next) {
                      if (next == null || next == value) return;
                      onChanged(next);
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
