/// Préréglages rapides (« Lenses ») et bouton popover de la barre d'outils du
/// Plan interactif du SI ([PlanLensPreset], [PlanLensesButton]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/system_capability.dart';

/// Définition immuable d'une vue préréglée (« Lens ») applicable en 1 clic.
@immutable
class PlanLensPreset {
  /// Crée un préréglage de vue.
  const PlanLensPreset({
    required this.id,
    required this.label,
    required this.description,
    required this.icon,
    required this.groupingMode,
    required this.zoomDepth,
    required this.filter,
    this.showEdges = true,
    this.hideEmptyContainers = false,
  });

  /// Identifiant stable du préréglage.
  final String id;

  /// Nom court affiché dans le menu.
  final String label;

  /// Description concise de l'intention architecturale.
  final String description;

  /// Icône illustrative.
  final IconData icon;

  /// Mode de regroupement appliqué.
  final PlanGroupingMode groupingMode;

  /// Palier sémantique appliqué.
  final PlanZoomDepth zoomDepth;

  /// Filtres appliqués.
  final ArchitecturePlanFilter filter;

  /// Indique si les liaisons sont affichées.
  final bool showEdges;

  /// Indique si les conteneurs vides sont masqués.
  final bool hideEmptyContainers;

  /// Préréglages métier intégrés prêts à l'emploi.
  static const List<PlanLensPreset> builtIn = <PlanLensPreset>[
    PlanLensPreset(
      id: 'app_landscape',
      label: 'Paysage applicatif (sans doublon)',
      description:
          'Toutes les applications & conteneurs C4 uniques à plat avec leurs flux',
      icon: Icons.apps_rounded,
      groupingMode: PlanGroupingMode.byApplication,
      zoomDepth: PlanZoomDepth.l3Applications,
      filter: ArchitecturePlanFilter(
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
      ),
    ),
    PlanLensPreset(
      id: 'strategic_core',
      label: 'Macro stratégique · Core',
      description:
          'Business Capabilities et Bounded Contexts Core avec voisins directs en contexte',
      icon: Icons.stars_rounded,
      groupingMode: PlanGroupingMode.byCapability,
      zoomDepth: PlanZoomDepth.l2BoundedContexts,
      filter: ArchitecturePlanFilter(
        strategicTypes: <CapabilityStrategicType>{
          CapabilityStrategicType.core,
        },
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
        includeDirectNeighbors: true,
      ),
      hideEmptyContainers: true,
    ),
    PlanLensPreset(
      id: 'event_driven',
      label: 'Architecture événementielle (Async)',
      description:
          'Flux asynchrones uniquement, applications uniques et sans boîtes isolées',
      icon: Icons.bolt_rounded,
      groupingMode: PlanGroupingMode.byApplication,
      zoomDepth: PlanZoomDepth.l3Applications,
      filter: ArchitecturePlanFilter(
        dependencyModes: <ContextDependencyMode>{
          ContextDependencyMode.asyncEvent,
        },
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
        hideIsolatedNodes: true,
      ),
    ),
    PlanLensPreset(
      id: 'front_bff_api',
      label: 'Fronts & BFF ↔ Backends',
      description:
          'Chaîne d’exposition Web / Mobile → BFF / Gateway → Microservices (hors externes & BDD)',
      icon: Icons.devices_other_rounded,
      groupingMode: PlanGroupingMode.byApplication,
      zoomDepth: PlanZoomDepth.l3Applications,
      filter: ArchitecturePlanFilter(
        systemKinds: <DomainSystemKind>{
          DomainSystemKind.webFront,
          DomainSystemKind.mobileApp,
          DomainSystemKind.bff,
          DomainSystemKind.messaging,
          DomainSystemKind.microservice,
        },
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
      ),
    ),
    PlanLensPreset(
      id: 'critical_deps',
      label: 'Dépendances critiques & risques',
      description:
          'Liaisons de criticité Haute ou Critique, sans doublon ni boîtes isolées',
      icon: Icons.warning_amber_rounded,
      groupingMode: PlanGroupingMode.byProduct,
      zoomDepth: PlanZoomDepth.l3Applications,
      filter: ArchitecturePlanFilter(
        criticalities: <ContextDependencyCriticality>{
          ContextDependencyCriticality.critical,
          ContextDependencyCriticality.high,
        },
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
        hideIsolatedNodes: true,
      ),
      hideEmptyContainers: true,
    ),
    PlanLensPreset(
      id: 'coupling_hubs',
      label: 'Hubs & points de couplage (≥ 3 flux)',
      description:
          'Identifie les applications les plus connectées (points centraux / SPOF)',
      icon: Icons.hub_outlined,
      groupingMode: PlanGroupingMode.byApplication,
      zoomDepth: PlanZoomDepth.l3Applications,
      filter: ArchitecturePlanFilter(
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
        minConnections: 3,
      ),
    ),
    PlanLensPreset(
      id: 'hygiene_audit',
      label: 'Audit & Hygiène SI (Orphelins)',
      description:
          'Capabilities sans BC, BC sans app et applicatifs internes non rattachés',
      icon: Icons.link_off_rounded,
      groupingMode: PlanGroupingMode.byDomain,
      zoomDepth: PlanZoomDepth.l3Applications,
      filter: ArchitecturePlanFilter(unlinkedOnly: true),
      showEdges: false,
    ),
  ];
}

/// Bouton compact ouvrant le menu des préréglages rapides « Vues rapides ».
class PlanLensesButton extends StatefulWidget {
  /// Crée le bouton des vues rapides.
  const PlanLensesButton({
    required this.onApplyLens,
    required this.onResetStandard,
    super.key,
  });

  /// Applique le préréglage choisi.
  final ValueChanged<PlanLensPreset> onApplyLens;

  /// Réinitialise la vue sur l'état standard.
  final VoidCallback onResetStandard;

  @override
  State<PlanLensesButton> createState() => _PlanLensesButtonState();
}

class _PlanLensesButtonState extends State<PlanLensesButton> {
  final MenuController _menuController = MenuController();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(vertical: 6),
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
          width: 340,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Row(
              children: [
                Icon(Icons.auto_awesome_mosaic_outlined,
                    size: 15, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Vues rapides (Lenses)',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () {
                    _menuController.close();
                    widget.onResetStandard();
                  },
                  child: const Text('Vue standard'),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        for (final preset in PlanLensPreset.builtIn)
          SizedBox(
            width: 340,
            child: InkWell(
              key: ValueKey('plan-lens-${preset.id}'),
              onTap: () {
                _menuController.close();
                widget.onApplyLens(preset);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Icon(preset.icon, size: 15, color: colors.primary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            preset.label,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            preset.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      builder: (context, controller, _) {
        return Tooltip(
          message: 'Appliquer un préréglage de vue en 1 clic',
          child: OutlinedButton.icon(
            key: const ValueKey('plan-lenses-btn'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: () {
              if (controller.isOpen) {
                controller.close();
              } else {
                controller.open();
              }
            },
            icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 15),
            label: const Text('Lenses'),
          ),
        );
      },
    );
  }
}
