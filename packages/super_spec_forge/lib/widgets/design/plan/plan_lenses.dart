/// Vues prêtes à l'emploi (« Lenses ») du Plan interactif du SI, proposées dans la
/// fenêtre « Vues » ([PlanLensPreset]).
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
      id: 'capability_apps',
      label: 'Capabilities & leurs applications',
      description: 'Une boîte par capability L1 avec les applications qui la réalisent (doublons possibles)',
      icon: Icons.grid_view_rounded,
      groupingMode: PlanGroupingMode.byCapabilityApps,
      zoomDepth: PlanZoomDepth.l3Applications,
      filter: ArchitecturePlanFilter.empty,
    ),
    PlanLensPreset(
      id: 'app_landscape',
      label: 'Paysage applicatif (sans doublon)',
      description: 'Toutes les applications & conteneurs C4 uniques à plat avec leurs flux',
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
      description: 'Business Capabilities et Bounded Contexts Core avec voisins directs en contexte',
      icon: Icons.stars_rounded,
      groupingMode: PlanGroupingMode.byCapability,
      zoomDepth: PlanZoomDepth.l2BoundedContexts,
      filter: ArchitecturePlanFilter(
        strategicTypes: <CapabilityStrategicType>{CapabilityStrategicType.core},
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
        includeDirectNeighbors: true,
      ),
      hideEmptyContainers: true,
    ),
    PlanLensPreset(
      id: 'event_driven',
      label: 'Architecture événementielle (Async)',
      description: 'Flux asynchrones uniquement, applications uniques et sans boîtes isolées',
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
      description: 'Chaîne d’exposition Web / Mobile → BFF / Gateway → Microservices (hors externes & BDD)',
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
      description: 'Liaisons de criticité Haute ou Critique, sans doublon ni boîtes isolées',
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
      description: 'Identifie les applications les plus connectées (points centraux / SPOF)',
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
      description: 'Capabilities sans BC, BC sans app et applicatifs internes non rattachés',
      icon: Icons.link_off_rounded,
      groupingMode: PlanGroupingMode.byDomain,
      zoomDepth: PlanZoomDepth.l3Applications,
      filter: ArchitecturePlanFilter(unlinkedOnly: true),
      showEdges: false,
    ),
  ];
}
