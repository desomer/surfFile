/// Canevas interactif en poupées russes façon IcePanel ([PlanNestedCanvas]) :
/// disposition hiérarchique récursive, zoom visuel ±10 % à la molette avec
/// enrichissement progressif du détail, zoom sémantique pur (`L1`..`L6`, texte
/// à taille fixe) via `Ctrl + molette`, drill-down par double-clic, tracé des
/// relations DDD/C4 et calque de parcours numérotés.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable, mapEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/system_capability.dart';
import '../../../services/architecture_plan_auto_layout.dart';
import '../../../services/plan_channel_router.dart';
import '../../spec_forge_tooltip.dart';
import '../context_map/capability_map_tab.dart' show strategicTypeColor;
import '../context_map/context_map_canvas_tab.dart' show criticalityColor;
import 'plan_minimap_overlay.dart';

const List<Color> _planCategoricalPalette = <Color>[
  Color(0xFF4F46E5), // Indigo
  Color(0xFF0D9488), // Teal
  Color(0xFFD97706), // Amber
  Color(0xFFDB2777), // Pink
  Color(0xFF2563EB), // Blue
  Color(0xFF7C3AED), // Violet
  Color(0xFF059669), // Emerald
  Color(0xFFEA580C), // Orange
  Color(0xFF0891B2), // Cyan
  Color(0xFF9333EA), // Purple
];

Color _stableCategoricalColor(String key, Color fallback) {
  final norm = key.trim().toLowerCase();
  if (norm.isEmpty) return fallback;
  var hash = 0;
  for (final unit in norm.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return _planCategoricalPalette[hash % _planCategoricalPalette.length];
}

/// Couleur sémantique d'un nœud selon sa nature, sa classification stratégique
/// et le mode de coloration thématique [colorMode].
Color planNodeAccentColor(
  PlanNode node,
  ColorScheme colors, {
  PlanColorMode colorMode = PlanColorMode.strategicDdd,
  int connectionCount = 0,
}) {
  if (node.kind == PlanNodeKind.enterprise) return colors.primary;
  switch (colorMode) {
    case PlanColorMode.domain:
      if (node.domainId != null && node.domainId!.isNotEmpty) {
        return _stableCategoricalColor(node.domainId!, colors.primary);
      }
    case PlanColorMode.ownerTeam:
      if (node.ownerTeam.trim().isNotEmpty) {
        return _stableCategoricalColor(node.ownerTeam, colors.secondary);
      }
      return colors.outline;
    case PlanColorMode.maturity:
      if (node.maturity != null) {
        return switch (node.maturity!) {
          CapabilityMaturity.target => Colors.blue.shade600,
          CapabilityMaturity.existing => Colors.green.shade600,
          CapabilityMaturity.evolving => Colors.amber.shade700,
          CapabilityMaturity.decommissioning => Colors.red.shade600,
        };
      }
      return colors.outline;
    case PlanColorMode.couplingHeatmap:
      if (connectionCount >= 7) return Colors.red.shade600;
      if (connectionCount >= 4) return Colors.amber.shade700;
      if (connectionCount >= 2) return Colors.blue.shade600;
      return Colors.green.shade600;
    case PlanColorMode.strategicDdd:
      break;
  }
  if (node.strategicType != null) {
    return strategicTypeColor(node.strategicType!, colors);
  }
  return switch (node.kind) {
    PlanNodeKind.enterprise => colors.primary,
    PlanNodeKind.domain => colors.primary,
    PlanNodeKind.capability => colors.primary,
    PlanNodeKind.subCapability => colors.tertiary,
    PlanNodeKind.businessFunction => Colors.deepPurple.shade500,
    PlanNodeKind.product => Colors.blue.shade700,
    PlanNodeKind.boundedContext => colors.secondary,
    PlanNodeKind.application => Colors.indigo.shade600,
    PlanNodeKind.c4Component => Colors.teal.shade600,
    PlanNodeKind.actor => Colors.teal.shade700,
    PlanNodeKind.serviceApi => Colors.cyan.shade700,
    PlanNodeKind.useCase => Colors.deepPurple.shade600,
    PlanNodeKind.aggregate => Colors.deepOrange.shade700,
    PlanNodeKind.entity => Colors.brown.shade600,
    PlanNodeKind.valueObject => Colors.amber.shade800,
    PlanNodeKind.uiComponent => Colors.pink.shade600,
  };
}

/// Icône représentative d'un type de nœud du Plan.
IconData planNodeIcon(PlanNodeKind kind) => switch (kind) {
  PlanNodeKind.enterprise => Icons.corporate_fare_rounded,
  PlanNodeKind.domain => Icons.domain_rounded,
  PlanNodeKind.capability => Icons.grid_view_rounded,
  PlanNodeKind.subCapability => Icons.widgets_outlined,
  PlanNodeKind.businessFunction => Icons.category_outlined,
  PlanNodeKind.product => Icons.inventory_2_outlined,
  PlanNodeKind.boundedContext => Icons.account_tree_rounded,
  PlanNodeKind.application => Icons.apps_rounded,
  PlanNodeKind.c4Component => Icons.extension_outlined,
  PlanNodeKind.actor => Icons.person_outline_rounded,
  PlanNodeKind.serviceApi => Icons.api_rounded,
  PlanNodeKind.useCase => Icons.check_circle_outline_rounded,
  PlanNodeKind.aggregate => Icons.hexagon_outlined,
  PlanNodeKind.entity => Icons.data_object_rounded,
  PlanNodeKind.valueObject => Icons.diamond_outlined,
  PlanNodeKind.uiComponent => Icons.dashboard_customize_outlined,
};

String _truncateTooltipText(String raw, {int maxChars = 260}) {
  final trimmed = raw.trim();
  if (trimmed.length <= maxChars) return trimmed;
  return '${trimmed.substring(0, maxChars - 1).trimRight()}…';
}

/// Placement calculé d'une info-bulle de boîte en mode liens au survol pour
/// éviter de recouvrir les flèches et pastilles qui apparaissent autour d'elle.
@immutable
class PlanTooltipPlacement {
  /// Crée une configuration de placement d'info-bulle.
  const PlanTooltipPlacement({
    required this.preferBelow,
    required this.verticalOffset,
    required this.waitDuration,
  });

  /// Vrai si l'info-bulle doit s'afficher sous la boîte, faux au-dessus.
  final bool preferBelow;

  /// Décalage vertical en pixels écran depuis le centre de la boîte.
  final double verticalOffset;

  /// Délai avant apparition de l'info-bulle.
  final Duration waitDuration;
}

/// Calcule le côté libre (au-dessus ou en dessous) d'une boîte [boxRect] vis-à-vis
/// des points d'ancrage et pastilles [linkPoints] des liens affichés au survol.
PlanTooltipPlacement computePlanTooltipPlacement({
  required Rect boxRect,
  required List<Offset> linkPoints,
  required double currentScale,
}) {
  final halfH = (boxRect.height * 0.5 * currentScale).clamp(18.0, 140.0);
  final verticalOffset = halfH + 14.0;

  if (linkPoints.isEmpty) {
    return PlanTooltipPlacement(
      preferBelow: true,
      verticalOffset: verticalOffset,
      waitDuration: const Duration(milliseconds: 300),
    );
  }

  final cy = boxRect.center.dy;
  final cx = boxRect.center.dx;
  var aboveScore = 0.0;
  var belowScore = 0.0;

  for (final pt in linkPoints) {
    final dy = pt.dy - cy;
    // Les liens situés dans le couloir horizontal de la tooltip (≈ ±220 px)
    // pèsent davantage que les liens très excentrés latéralement.
    final horizontalProximity = (pt.dx - cx).abs() <= 220.0 ? 2.0 : 1.0;
    if (dy < -4.0) {
      aboveScore += horizontalProximity;
    } else if (dy > 4.0) {
      belowScore += horizontalProximity;
    }
  }

  // Place la tooltip du côté ayant le MOINS de liens/pastilles (par défaut au-dessus
  // si égalité pour dégager le bas souvent occupé par les liens descendants).
  final preferBelow = aboveScore > belowScore;
  return PlanTooltipPlacement(
    preferBelow: preferBelow,
    verticalOffset: verticalOffset,
    waitDuration: const Duration(milliseconds: 650),
  );
}

/// Construit le corps d'info-bulle détaillé d'une boîte [node] du Plan.
String planNodeTooltipMessage(
  PlanNode node, {
  List<PlanFlowStep> flowSteps = const <PlanFlowStep>[],
}) {
  final lines = <String>[];

  final code = node.code.trim();
  lines.add(code.isNotEmpty ? '${node.kind.label} · $code' : node.kind.label);

  final subtitle = node.subtitle.trim();
  final subLower = subtitle.toLowerCase();
  if (subtitle.isNotEmpty && subLower != node.kind.label.toLowerCase()) {
    lines.add(subtitle);
  }

  final metaParts = <String>[];
  final owner = node.ownerTeam.trim();
  if (owner.isNotEmpty && !subLower.contains(owner.toLowerCase())) {
    metaParts.add('Équipe : $owner');
  }
  final tech = node.protocolOrTech.trim();
  if (tech.isNotEmpty && !subLower.contains(tech.toLowerCase())) {
    metaParts.add(tech);
  }
  if (metaParts.isNotEmpty) {
    lines.add(metaParts.join(' · '));
  }

  final extraBadges = <String>[
    for (final raw in node.badges)
      if (raw.trim().isNotEmpty &&
          !subLower.contains(raw.trim().toLowerCase()) &&
          raw.trim().toLowerCase() != node.kind.label.toLowerCase() &&
          raw.trim().toLowerCase() != node.kind.shortLabel.toLowerCase())
        raw.trim(),
  ];
  if (extraBadges.isNotEmpty) {
    lines.add(extraBadges.join(' · '));
  }

  final description = node.description.trim();
  if (description.isNotEmpty) {
    lines.add(_truncateTooltipText(description));
  }

  if (node.attributes.isNotEmpty) {
    const maxShown = 4;
    for (final attr in node.attributes.take(maxShown)) {
      lines.add('• $attr');
    }
    if (node.attributes.length > maxShown) {
      final remaining = node.attributes.length - maxShown;
      lines.add('… (+$remaining autre${remaining > 1 ? 's' : ''})');
    }
  }

  if (node.children.isNotEmpty) {
    final counts = node.countDescendantsByKind();
    if (counts.isNotEmpty) {
      final summary = counts.entries
          .map((e) => '${e.value} ${e.key.shortLabel}')
          .join(' · ');
      lines.add('Contenu : $summary');
    } else {
      lines.add('Contenu : ${node.children.length} élément(s)');
    }
  }

  if (node.sharedInContexts.isNotEmpty) {
    lines.add('Contextes : ${node.sharedInContexts.join(', ')}');
  }

  if (node.hopDistance != null) {
    lines.add(
      node.hopDistance == 0
          ? 'Élément pivot (centre du graphe)'
          : (node.hopDistance! < 0
                ? 'Voisin direct (contexte externe)'
                : 'Distance du pivot : ${node.hopDistance} saut${node.hopDistance! > 1 ? 's' : ''}'),
    );
  }

  if (flowSteps.isNotEmpty) {
    for (final step in flowSteps) {
      final detail = step.detail.trim();
      lines.add(
        detail.isNotEmpty
            ? 'Parcours #${step.stepNumber} : ${step.label} — $detail'
            : 'Parcours #${step.stepNumber} : ${step.label}',
      );
    }
  }

  return lines.join('\n');
}

/// Construit le corps d'info-bulle détaillé d'une liaison [edge] du Plan.
String planEdgeTooltipMessage(PlanEdge edge, ArchitecturePlanGraph graph) {
  final lines = <String>[];

  final metaParts = <String>[edge.kind.label];
  if (edge.relationType != null) {
    metaParts.add(
      '${edge.relationType!.shortCode} (${edge.relationType!.label})',
    );
  }
  if (edge.dependencyMode != null) {
    metaParts.add(edge.dependencyMode!.label);
  } else if (edge.isAsync) {
    metaParts.add('Asynchrone');
  }
  final protocol = edge.protocol.trim();
  if (protocol.isNotEmpty) {
    metaParts.add(protocol);
  }
  lines.add(metaParts.join(' · '));

  final srcTitle = graph.nodeById(edge.sourceNodeId)?.title ?? edge.sourceNodeId;
  final dstTitle = graph.nodeById(edge.targetNodeId)?.title ?? edge.targetNodeId;
  final arrow = edge.isSymmetric ? '↔' : '→';
  lines.add('$srcTitle $arrow $dstTitle');

  if (edge.kind == PlanEdgeKind.dddRelation ||
      edge.kind == PlanEdgeKind.dependency ||
      edge.criticality != ContextDependencyCriticality.medium) {
    lines.add('Criticité : ${edge.criticality.label}');
  }

  final description = edge.description.trim();
  if (description.isNotEmpty) {
    lines.add(_truncateTooltipText(description));
  }

  return lines.join('\n');
}

/// Retourne le libellé pluriel compact d'un faisceau d'arêtes parallèles [edges].
String planAggregatedEdgeLabel(List<PlanEdge> edges) {
  final count = edges.length;
  if (count <= 1) {
    return edges.isEmpty ? '' : edges.first.label;
  }
  final kinds = edges.map((e) => e.kind).toSet();
  if (kinds.length == 1) {
    return switch (kinds.first) {
      PlanEdgeKind.realization => '$count Réalisations',
      PlanEdgeKind.c4Flow => '$count Flux C4',
      PlanEdgeKind.dddRelation => '$count Relations DDD',
      PlanEdgeKind.dependency => '$count Dépendances',
    };
  }
  return '$count liaisons';
}

/// Construit le corps d'info-bulle détaillé d'un faisceau d'arêtes parallèles.
String planAggregatedEdgeTooltipMessage(
  List<PlanEdge> edges,
  ArchitecturePlanGraph graph, {
  String? fallbackSrcTitle,
  String? fallbackDstTitle,
}) {
  if (edges.isEmpty) return '';
  if (edges.length == 1) return planEdgeTooltipMessage(edges.first, graph);

  final first = edges.first;
  final srcTitle =
      fallbackSrcTitle ??
      graph.nodeById(first.sourceNodeId)?.title ??
      first.sourceNodeId;
  final dstTitle =
      fallbackDstTitle ??
      graph.nodeById(first.targetNodeId)?.title ??
      first.targetNodeId;
  final arrow = edges.every((e) => e.isSymmetric) ? '↔' : '→';

  final lines = <String>['$srcTitle $arrow $dstTitle'];
  const maxListed = 8;
  for (final e in edges.take(maxListed)) {
    final protocol = e.protocol.trim();
    final suffix = protocol.isNotEmpty ? ' ($protocol)' : '';
    lines.add('• ${e.label}$suffix');
  }
  if (edges.length > maxListed) {
    final rem = edges.length - maxListed;
    lines.add('… (+$rem autre${rem > 1 ? 's' : ''})');
  }
  lines.add('Cliquez sur la pastille pour inspecter une liaison.');
  return lines.join('\n');
}

/// Canevas zoomable et panoramique affichant le sous-arbre [focusNode] sous
/// forme de poupées russes imbriquées :
/// - molette seule : zoom visuel ±10 % centré sur la boîte survolée, révélant
///   progressivement plus de détail ;
/// - `Ctrl + molette` : zoom sémantique sur les paliers [PlanZoomDepth]
///   (`L1`..`L6`) sans modifier l'échelle optique des textes.
class PlanNestedCanvas extends StatefulWidget {
  /// Budget maximal par défaut de boîtes simultanément dépliées avant repli
  /// intelligent (modifiable ou levable via le bandeau du canevas).
  static const int defaultMaxVisibleNodes = 180;

  /// Nombre maximal par défaut d'enfants directs affichés dans un même
  /// conteneur avant regroupement dans une carte synthétique « +N autres ».
  static const int defaultMaxDirectChildren = 24;

  /// Nombre maximal par défaut de pastilles d'arêtes affichées simultanément
  /// hors mode focus (au-delà, les pastilles se concentrent sur la sélection).
  static const int defaultMaxVisibleEdgePills = 80;

  /// Crée le canevas interactif du Plan.
  const PlanNestedCanvas({
    required this.graph,
    required this.focusNode,
    required this.zoomDepth,
    required this.minZoomDepth,
    required this.transformationController,
    required this.selectedNodeId,
    required this.selectedEdgeId,
    required this.activeFlow,
    required this.showEdges,
    required this.onZoomDepthChanged,
    required this.onSelectNode,
    required this.onSelectEdge,
    required this.onDrillDownNode,
    this.autoLayout = true,
    this.zoomScale = 1.0,
    this.maxVisibleNodes = defaultMaxVisibleNodes,
    this.maxDirectChildren = defaultMaxDirectChildren,
    this.maxVisibleEdgePills = defaultMaxVisibleEdgePills,
    this.edgeRollupLevel = PlanEdgeRollupLevel.auto,
    this.edgeHoverVisibility = PlanEdgeHoverVisibility.always,
    this.cardSizeMode = PlanCardSizeMode.comfortable,
    this.colorMode = PlanColorMode.strategicDdd,
    this.layoutPlan,
    this.enableBoxDrag = false,
    this.onNodeDragged,
    this.onEdgeHandleDragged,
    this.onEdgeHandleReset,
    this.pinnedEntityKeys = const <String>{},
    this.onCenterOnNode,
    this.onTogglePinNode,
    this.onHideNode,
    this.onExpandNodeNeighbors,
    this.onSetPathSource,
    this.onSetPathTarget,
    super.key,
  });

  /// Graphe complet projeté.
  final ArchitecturePlanGraph graph;

  /// Nœud racine affiché dans le viewport (racine Entreprise ou nœud zoomé).
  final PlanNode focusNode;

  /// Palier courant de zoom sémantique (`L1`..`L6`).
  final PlanZoomDepth zoomDepth;

  /// Profondeur minimale atteignable depuis [focusNode] (`1..6`).
  final int minZoomDepth;

  /// Contrôleur `InteractiveViewer` piloté par la molette et la barre d'outils.
  final TransformationController transformationController;

  /// Identifiant du nœud actuellement sélectionné dans l'inspecteur.
  final String? selectedNodeId;

  /// Identifiant de la liaison sélectionnée dans l'inspecteur.
  final String? selectedEdgeId;

  /// Calque de parcours transverse actif, ou `null`.
  final PlanFlowOverlay? activeFlow;

  /// Indique si les flèches de relations DDD / dépendances / C4 sont visibles.
  final bool showEdges;

  /// Active l'auto-disposition intelligente minimisant les croisements.
  final bool autoLayout;

  /// Facteur de zoom visuel courant (`0.25..2.80`).
  final double zoomScale;

  /// Budget maximal de boîtes dépliées avant repli intelligent (`null` = illimité).
  final int? maxVisibleNodes;

  /// Nombre maximal d'enfants directs par conteneur avant carte `+N autres` (`null` = illimité).
  final int? maxDirectChildren;

  /// Seuil au-delà duquel les pastilles d'arêtes passent automatiquement en mode focus.
  final int maxVisibleEdgePills;

  /// Callback invoqué lors d'un changement de palier sémantique (`Ctrl + molette`).
  final ValueChanged<PlanZoomDepth> onZoomDepthChanged;

  /// Callback de sélection d'un nœud.
  final ValueChanged<PlanNode> onSelectNode;

  /// Callback de sélection d'une relation.
  final ValueChanged<PlanEdge> onSelectEdge;

  /// Callback de plongée (drill-down) dans une boîte contenant des enfants.
  final ValueChanged<PlanNode> onDrillDownNode;

  /// Granularité de remontée (roll-up) privilégiée des flèches.
  final PlanEdgeRollupLevel edgeRollupLevel;

  /// Règle d'affichage des liens au survol (tous, origine, destination ou les deux).
  final PlanEdgeHoverVisibility edgeHoverVisibility;

  /// Mode de dimensionnement des cartes feuilles (Compact, Confort, Large, Auto).
  final PlanCardSizeMode cardSizeMode;

  /// Mode de coloration thématique des boîtes.
  final PlanColorMode colorMode;

  /// Plan de mise en page structuré (orientation, couloirs IA, tailles & positions manuelles).
  final PlanLayoutPlan? layoutPlan;

  /// Plan effectif (repli sur [PlanLayoutPlan.empty] si omis).
  PlanLayoutPlan get effectiveLayoutPlan => layoutPlan ?? PlanLayoutPlan.empty;

  /// Active le déplacement manuel des boîtes à la souris (drag-and-drop).
  final bool enableBoxDrag;

  /// Callback appelé lors du déplacement manuel d'une boîte (delta en pixels scène).
  final void Function(PlanNode node, Offset sceneDelta)? onNodeDragged;

  /// Callback appelé lors du glissement de la poignée de courbure d'un lien.
  final void Function(String handleKey, Offset sceneDelta)? onEdgeHandleDragged;

  /// Callback appelé lors d'un double-clic sur une poignée de lien pour la réinitialiser.
  final ValueChanged<String>? onEdgeHandleReset;

  /// Ensemble des clés canoniques épinglées manuellement.
  final Set<String> pinnedEntityKeys;

  /// Centre le graphe (Ego-Graph sans doublon) autour du nœud choisi.
  final ValueChanged<PlanNode>? onCenterOnNode;

  /// Épingle ou désépingle le nœud choisi.
  final ValueChanged<PlanNode>? onTogglePinNode;

  /// Masque le nœud choisi.
  final ValueChanged<PlanNode>? onHideNode;

  /// Déplie les voisins masqués du nœud choisi.
  final ValueChanged<PlanNode>? onExpandNodeNeighbors;

  /// Définit le nœud comme départ (A) d'un chemin A → B.
  final ValueChanged<PlanNode>? onSetPathSource;

  /// Définit le nœud comme arrivée (B) d'un chemin A → B.
  final ValueChanged<PlanNode>? onSetPathTarget;

  @override
  State<PlanNestedCanvas> createState() => PlanNestedCanvasState();
}

/// État public de [PlanNestedCanvas] exposant l'ancrage de translation lors
/// des changements de palier sémantique depuis la barre d'outils.
class PlanNestedCanvasState extends State<PlanNestedCanvas> {
  static const double _simplifiedLodScaleThreshold = 0.52;
  static const double _hideEdgePillsScaleThreshold = 0.45;
  static const int _simplifiedLodBoxThreshold = 120;

  String? _lastTappedNodeId;
  DateTime? _lastTapTime;
  final ValueNotifier<String?> _hoveredNodeNotifier = ValueNotifier<String?>(
    null,
  );
  double _scrollDeltaAccumulator = 0.0;
  DateTime? _lastScrollTime;

  // Garde-fous de densité & modes d'optimisation interactifs
  bool _bypassLimits = false;
  bool _focusEdgesOnly = false;
  final Set<String> _expandedOverflowContainers = <String>{};
  int _overflowGeneration = 0;

  // Caches de layout et d'arêtes résolues
  _PlanLayoutResult? _lastLayout;
  ArchitecturePlanGraph? _cachedGraph;
  String? _cachedFocusId;
  _PlanDetailProfile? _cachedProfile;
  bool? _cachedAutoLayout;
  PlanLayoutPlan? _cachedLayoutPlan;
  String? _cachedFlowId;
  bool? _cachedBypassLimits;
  int? _cachedMaxVisibleNodes;
  int? _cachedMaxDirectChildren;
  int? _cachedOverflowGeneration;

  List<_RenderedEdge>? _cachedRenderedEdges;
  _PlanLayoutResult? _cachedEdgesLayout;
  bool? _cachedEdgesBypass;
  PlanEdgeRollupLevel? _cachedEdgesRollup;
  PlanLayoutPlan? _cachedEdgesPlan;
  int _cachedAggregatedEdgeCount = 0;

  // Virtualisation spatiale (viewport culling) avec hystérésis
  Size? _viewportSize;
  Rect? _culledSceneRect;
  double _culledScale = 1.0;
  bool _didInitialCenter = false;
  bool _minimapExpanded = false;
  bool _isDraggingInteractiveItem = false;
  final GlobalKey _exportBoundaryKey = GlobalKey();

  /// Clé du `RepaintBoundary` englobant la scène pour l'export PNG HD.
  GlobalKey get exportBoundaryKey => _exportBoundaryKey;

  @override
  void initState() {
    super.initState();
    widget.transformationController.addListener(_onTransformChanged);
  }

  @override
  void didUpdateWidget(covariant PlanNestedCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transformationController != widget.transformationController) {
      oldWidget.transformationController.removeListener(_onTransformChanged);
      widget.transformationController.addListener(_onTransformChanged);
    }
    if (oldWidget.focusNode.id != widget.focusNode.id ||
        !identical(oldWidget.graph, widget.graph)) {
      if (_expandedOverflowContainers.isNotEmpty) {
        _expandedOverflowContainers.clear();
        _overflowGeneration++;
      }
      _culledSceneRect = null;
    }
  }

  @override
  void dispose() {
    widget.transformationController.removeListener(_onTransformChanged);
    _hoveredNodeNotifier.dispose();
    super.dispose();
  }

  Rect? _computeViewportSceneRect(Size? size, {double marginFactor = 1.0}) {
    if (size == null || size.width <= 0 || size.height <= 0) return null;
    final matrix = widget.transformationController.value;
    final scale = matrix.getMaxScaleOnAxis().clamp(0.1, 10.0);
    final topLeft = widget.transformationController.toScene(Offset.zero);
    final bottomRight = widget.transformationController.toScene(
      Offset(size.width, size.height),
    );
    final raw = Rect.fromPoints(topLeft, bottomRight);
    if (marginFactor <= 0.0) return raw;
    final margin = ((260.0 / scale) * marginFactor).clamp(160.0, 560.0);
    return raw.inflate(margin);
  }

  void _onTransformChanged() {
    final size = _viewportSize;
    if (size == null || size.isEmpty) return;
    final scale = widget.transformationController.value.getMaxScaleOnAxis();
    final rawViewport = _computeViewportSceneRect(size, marginFactor: 0.0);
    if (rawViewport == null) return;

    final prevCulled = _culledSceneRect;
    final lodChanged =
        (scale < _simplifiedLodScaleThreshold) !=
            (_culledScale < _simplifiedLodScaleThreshold) ||
        (scale < _hideEdgePillsScaleThreshold) !=
            (_culledScale < _hideEdgePillsScaleThreshold);
    final scaleShifted =
        _culledScale > 0 && ((scale - _culledScale).abs() / _culledScale) > 0.14;

    final escapedMargin =
        prevCulled == null ||
        rawViewport.left < prevCulled.left ||
        rawViewport.top < prevCulled.top ||
        rawViewport.right > prevCulled.right ||
        rawViewport.bottom > prevCulled.bottom;

    if (escapedMargin || lodChanged || scaleShifted) {
      final nextCulled = _computeViewportSceneRect(size);
      if (mounted) {
        setState(() {
          _culledSceneRect = nextCulled;
          _culledScale = scale;
        });
      }
    }
  }

  _PlanLayoutResult _computeLayoutForProfile(_PlanDetailProfile profile) {
    final plan = widget.effectiveLayoutPlan;
    final edges = widget.autoLayout || plan.isNotEmpty
        ? widget.graph.edges
        : const <PlanEdge>[];
    final flow = widget.autoLayout ? widget.activeFlow : null;
    return _PlanLayoutEngine.compute(
      root: widget.focusNode,
      maxDisplayDepth: profile.maxDisplayDepth,
      profile: profile,
      edges: edges,
      allEdgesForPriority: widget.graph.edges,
      activeFlow: flow,
      autoLayout: widget.autoLayout,
      layoutPlan: plan,
      selectedNodeId: widget.selectedNodeId,
      maxVisibleNodes: _bypassLimits ? null : widget.maxVisibleNodes,
      maxDirectChildren: _bypassLimits ? null : widget.maxDirectChildren,
      expandedOverflowContainers: _expandedOverflowContainers,
    );
  }

  _PlanLayoutResult _getOrComputeLayout(_PlanDetailProfile profile) {
    final plan = widget.effectiveLayoutPlan;
    if (_lastLayout != null &&
        identical(_cachedGraph, widget.graph) &&
        _cachedFocusId == widget.focusNode.id &&
        _cachedProfile == profile &&
        _cachedAutoLayout == widget.autoLayout &&
        _cachedLayoutPlan == plan &&
        _cachedFlowId == widget.activeFlow?.id &&
        _cachedBypassLimits == _bypassLimits &&
        _cachedMaxVisibleNodes == widget.maxVisibleNodes &&
        _cachedMaxDirectChildren == widget.maxDirectChildren &&
        _cachedOverflowGeneration == _overflowGeneration) {
      return _lastLayout!;
    }
    final computed = _computeLayoutForProfile(profile);
    _lastLayout = computed;
    _cachedGraph = widget.graph;
    _cachedFocusId = widget.focusNode.id;
    _cachedProfile = profile;
    _cachedAutoLayout = widget.autoLayout;
    _cachedLayoutPlan = plan;
    _cachedFlowId = widget.activeFlow?.id;
    _cachedBypassLimits = _bypassLimits;
    _cachedMaxVisibleNodes = widget.maxVisibleNodes;
    _cachedMaxDirectChildren = widget.maxDirectChildren;
    _cachedOverflowGeneration = _overflowGeneration;
    return computed;
  }

  List<_RenderedEdge> _getOrResolveVisibleEdges(_PlanLayoutResult layout) {
    final plan = widget.effectiveLayoutPlan;
    if (_cachedRenderedEdges != null &&
        identical(_cachedEdgesLayout, layout) &&
        _cachedEdgesBypass == _bypassLimits &&
        _cachedEdgesRollup == widget.edgeRollupLevel &&
        _cachedEdgesPlan == plan) {
      return _cachedRenderedEdges!;
    }
    final visibleNodeIds = layout.nodeRects.keys.toSet();
    final resolved = _resolveVisibleEdges(
      visibleNodeIds: visibleNodeIds,
      layout: layout,
    );
    _cachedRenderedEdges = resolved.edges;
    _cachedAggregatedEdgeCount = resolved.aggregatedSourceCount;
    _cachedEdgesLayout = layout;
    _cachedEdgesBypass = _bypassLimits;
    _cachedEdgesRollup = widget.edgeRollupLevel;
    _cachedEdgesPlan = plan;
    return resolved.edges;
  }

  Future<void> _showNodeContextMenu(
    BuildContext menuContext,
    Offset globalPosition,
    PlanNode node,
  ) async {
    final cKey = node.canonicalEntityKey;
    if (cKey == null || cKey.isEmpty) return;
    Tooltip.dismissAllToolTips();
    final overlay =
        Overlay.of(menuContext).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final isPinned = widget.pinnedEntityKeys.contains(cKey);
    final hiddenNb = widget.graph.stats.hiddenNeighborCounts[cKey];

    final action = await showMenu<String>(
      context: menuContext,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: <PopupMenuEntry<String>>[
        if (widget.onCenterOnNode != null)
          const PopupMenuItem<String>(
            value: 'center',
            child: Row(
              children: [
                Icon(Icons.my_location_rounded, size: 16),
                SizedBox(width: 8),
                Text('Centrer le graphe ici (±1 saut, sans doublon)'),
              ],
            ),
          ),
        if (widget.onExpandNodeNeighbors != null &&
            hiddenNb != null &&
            hiddenNb.total > 0)
          PopupMenuItem<String>(
            value: 'expand_neighbors',
            child: Row(
              children: [
                const Icon(Icons.hub_outlined, size: 16),
                const SizedBox(width: 8),
                Text(
                  'Déplier +${hiddenNb.total} voisin${hiddenNb.total > 1 ? 's' : ''} masqué${hiddenNb.total > 1 ? 's' : ''}',
                ),
              ],
            ),
          ),
        if (widget.onSetPathSource != null || widget.onSetPathTarget != null)
          const PopupMenuDivider(),
        if (widget.onSetPathSource != null)
          const PopupMenuItem<String>(
            value: 'path_src',
            child: Row(
              children: [
                Icon(Icons.logout_rounded, size: 16),
                SizedBox(width: 8),
                Text('Départ de chemin (A → …)'),
              ],
            ),
          ),
        if (widget.onSetPathTarget != null)
          const PopupMenuItem<String>(
            value: 'path_dst',
            child: Row(
              children: [
                Icon(Icons.login_rounded, size: 16),
                SizedBox(width: 8),
                Text('Arrivée de chemin (… → B)'),
              ],
            ),
          ),
        if (widget.onTogglePinNode != null || widget.onHideNode != null)
          const PopupMenuDivider(),
        if (widget.onTogglePinNode != null)
          PopupMenuItem<String>(
            value: 'pin',
            child: Row(
              children: [
                Icon(
                  isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(isPinned ? 'Désépingler' : 'Épingler (toujours visible)'),
              ],
            ),
          ),
        if (widget.onHideNode != null)
          const PopupMenuItem<String>(
            value: 'hide',
            child: Row(
              children: [
                Icon(Icons.visibility_off_outlined, size: 16),
                SizedBox(width: 8),
                Text('Masquer cette boîte'),
              ],
            ),
          ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'center':
        widget.onCenterOnNode?.call(node);
      case 'expand_neighbors':
        widget.onExpandNodeNeighbors?.call(node);
      case 'path_src':
        widget.onSetPathSource?.call(node);
      case 'path_dst':
        widget.onSetPathTarget?.call(node);
      case 'pin':
        widget.onTogglePinNode?.call(node);
      case 'hide':
        widget.onHideNode?.call(node);
    }
  }

  _LayoutBox? _findHoveredBox(
    Offset viewportPosition,
    _PlanLayoutResult layout,
  ) {
    final scenePoint = widget.transformationController.toScene(
      viewportPosition,
    );
    for (var i = layout.orderedBoxes.length - 1; i >= 0; i--) {
      final box = layout.orderedBoxes[i];
      if (box.node.id == widget.focusNode.id) continue;
      if (box.rect.contains(scenePoint)) {
        return box;
      }
    }
    return null;
  }

  void _updateHoveredNode(Offset viewportPosition, _PlanLayoutResult layout) {
    final nextId = _findHoveredBox(viewportPosition, layout)?.node.id;
    if (nextId != _hoveredNodeNotifier.value) {
      _hoveredNodeNotifier.value = nextId;
    }
  }

  /// Recentre le graphe courant dans le viewport à l'échelle [targetScale]
  /// (par défaut `1.0`). Si le graphe est plus petit que le viewport sur un
  /// axe, il est centré sur cet axe ; sinon son bord supérieur/gauche est
  /// aligné proprement avec une marge de confort.
  void centerContentInViewport({double? targetScale, Size? viewportSize}) {
    final vp = viewportSize ?? _viewportSize;
    final layout = _lastLayout;
    final scale = (targetScale ?? 1.0).clamp(0.25, 2.80);
    if (vp == null || vp.isEmpty || layout == null) {
      widget.transformationController.value = (scale - 1.0).abs() < 0.001
          ? Matrix4.identity()
          : Matrix4.diagonal3Values(scale, scale, scale);
      return;
    }

    final contentRect =
        layout.nodeRects[widget.focusNode.id] ??
        Rect.fromLTWH(0, 0, layout.canvasSize.width, layout.canvasSize.height);
    final scaledW = contentRect.width * scale;
    final scaledH = contentRect.height * scale;

    final tx = scaledW < vp.width
        ? (vp.width - scaledW) / 2.0 - contentRect.left * scale
        : 24.0 - contentRect.left * scale;
    final ty = scaledH < vp.height
        ? (vp.height - scaledH) / 2.0 - contentRect.top * scale
        : 24.0 - contentRect.top * scale;

    widget.transformationController.value =
        Matrix4.diagonal3Values(scale, scale, scale)
          ..setTranslationRaw(tx, ty, 0.0);
  }

  /// Calcule l'échelle optimale (`0.25..1.0`) pour afficher intégralement le
  /// graphe dans le viewport et le centre proprement (« Ajuster à l'écran »).
  void fitContentToViewport({Size? viewportSize}) {
    final vp = viewportSize ?? _viewportSize;
    final layout = _lastLayout;
    if (vp == null || vp.isEmpty || layout == null) {
      centerContentInViewport(targetScale: 1.0, viewportSize: vp);
      return;
    }
    final contentRect =
        layout.nodeRects[widget.focusNode.id] ??
        Rect.fromLTWH(0, 0, layout.canvasSize.width, layout.canvasSize.height);
    if (contentRect.width <= 0 || contentRect.height <= 0) {
      centerContentInViewport(targetScale: 1.0, viewportSize: vp);
      return;
    }
    const padding = 36.0;
    final availW = math.max(120.0, vp.width - padding * 2);
    final availH = math.max(120.0, vp.height - padding * 2);
    final fitScale = math
        .min(availW / contentRect.width, availH / contentRect.height)
        .clamp(0.25, 1.0);
    centerContentInViewport(targetScale: fitScale, viewportSize: vp);
  }

  /// Recalcule la translation (à l'échelle optique courante) avant un passage à
  /// [nextDepth] afin de maintenir [preferredNodeId] (ou le centre du viewport)
  /// stable à l'écran.
  void anchorTranslationForZoom(
    PlanZoomDepth nextDepth, {
    String? preferredNodeId,
    Size? viewportSize,
  }) {
    final oldLayout = _lastLayout;
    if (oldLayout == null) return;
    final currentScale = widget.transformationController.value
        .getMaxScaleOnAxis();
    final nextProfile = _PlanDetailProfile.from(
      zoomDepth: nextDepth,
      focusDepth: widget.focusNode.depth,
      zoomScale: currentScale,
      cardSizeMode: widget.cardSizeMode,
    );
    final nextLayout = _computeLayoutForProfile(nextProfile);

    if (preferredNodeId != null &&
        oldLayout.nodeRects.containsKey(preferredNodeId)) {
      _applyNodeAnchorTransform(
        anchorNodeId: preferredNodeId,
        targetScale: currentScale,
        oldLayout: oldLayout,
        nextLayout: nextLayout,
      );
      return;
    }

    if (viewportSize != null &&
        viewportSize.width > 0 &&
        viewportSize.height > 0) {
      _applyProportionalAnchorTransform(
        viewportAnchor: Offset(
          viewportSize.width / 2,
          viewportSize.height / 2,
        ),
        targetScale: currentScale,
        oldLayout: oldLayout,
        nextLayout: nextLayout,
      );
    }
  }

  void _applyNodeAnchorTransform({
    required String anchorNodeId,
    required double targetScale,
    required _PlanLayoutResult oldLayout,
    required _PlanLayoutResult nextLayout,
  }) {
    final oldRect = oldLayout.nodeRects[anchorNodeId];
    if (oldRect == null) return;
    final nextVisibleIds = nextLayout.nodeRects.keys.toSet();
    final resolvedNextId =
        widget.graph.resolveVisibleEndpoint(
          anchorNodeId,
          nextVisibleIds,
          stopAtRootId: widget.focusNode.id,
        ) ??
        widget.focusNode.id;
    final nextRect = nextLayout.nodeRects[resolvedNextId];
    if (nextRect == null) return;

    final matrix = widget.transformationController.value;
    final oldCenterViewport = MatrixUtils.transformPoint(
      matrix,
      oldRect.center,
    );
    final newTx = oldCenterViewport.dx - nextRect.center.dx * targetScale;
    final newTy = oldCenterViewport.dy - nextRect.center.dy * targetScale;
    widget.transformationController.value =
        Matrix4.diagonal3Values(targetScale, targetScale, targetScale)
          ..setTranslationRaw(newTx, newTy, 0.0);
  }

  void _applyProportionalAnchorTransform({
    required Offset viewportAnchor,
    required double targetScale,
    required _PlanLayoutResult oldLayout,
    required _PlanLayoutResult nextLayout,
  }) {
    final oldScene = widget.transformationController.toScene(viewportAnchor);
    final rx = oldLayout.canvasSize.width > 0
        ? oldScene.dx / oldLayout.canvasSize.width
        : 0.5;
    final ry = oldLayout.canvasSize.height > 0
        ? oldScene.dy / oldLayout.canvasSize.height
        : 0.5;
    final nextScene = Offset(
      rx * nextLayout.canvasSize.width,
      ry * nextLayout.canvasSize.height,
    );
    final newTx = viewportAnchor.dx - nextScene.dx * targetScale;
    final newTy = viewportAnchor.dy - nextScene.dy * targetScale;
    widget.transformationController.value =
        Matrix4.diagonal3Values(targetScale, targetScale, targetScale)
          ..setTranslationRaw(newTx, newTy, 0.0);
  }

  void _handlePointerSignal(
    PointerSignalEvent event,
    _PlanLayoutResult layout,
  ) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0.0) return;

    Tooltip.dismissAllToolTips();
    if (HardwareKeyboard.instance.isControlPressed) {
      _handleSemanticScroll(event, layout);
    } else {
      _handleVisualScroll(event, layout);
    }
  }

  void _handleSemanticScroll(
    PointerScrollEvent event,
    _PlanLayoutResult layout,
  ) {
    final now = DateTime.now();
    if (_lastScrollTime != null &&
        now.difference(_lastScrollTime!) > const Duration(milliseconds: 350)) {
      _scrollDeltaAccumulator = 0.0;
    }
    _lastScrollTime = now;
    _scrollDeltaAccumulator += -event.scrollDelta.dy;

    const stepThreshold = 100.0;
    if (_scrollDeltaAccumulator.abs() < stepThreshold) return;

    final step = _scrollDeltaAccumulator > 0 ? 1 : -1;
    _scrollDeltaAccumulator = 0.0;

    final targetDepthValue = (widget.zoomDepth.depth + step).clamp(
      widget.minZoomDepth,
      PlanZoomDepth.values.length,
    );
    final nextDepth = PlanZoomDepth.fromDepth(targetDepthValue);
    if (nextDepth == widget.zoomDepth) return;

    final currentScale = widget.transformationController.value
        .getMaxScaleOnAxis();
    final nextProfile = _PlanDetailProfile.from(
      zoomDepth: nextDepth,
      focusDepth: widget.focusNode.depth,
      zoomScale: currentScale,
      cardSizeMode: widget.cardSizeMode,
    );
    final nextLayout = _computeLayoutForProfile(nextProfile);

    final hoveredBox = _findHoveredBox(event.localPosition, layout);
    if (hoveredBox != null) {
      if (_hoveredNodeNotifier.value != hoveredBox.node.id) {
        _hoveredNodeNotifier.value = hoveredBox.node.id;
      }
      _applyNodeAnchorTransform(
        anchorNodeId: hoveredBox.node.id,
        targetScale: currentScale,
        oldLayout: layout,
        nextLayout: nextLayout,
      );
    } else {
      _applyProportionalAnchorTransform(
        viewportAnchor: event.localPosition,
        targetScale: currentScale,
        oldLayout: layout,
        nextLayout: nextLayout,
      );
    }

    widget.onZoomDepthChanged(nextDepth);
  }

  void _handleVisualScroll(
    PointerScrollEvent event,
    _PlanLayoutResult layout,
  ) {
    // Pas exact de ±10 % par cran standard de molette (120 px).
    final notches = (-event.scrollDelta.dy / 120.0).clamp(-2.0, 2.0);
    final matrix = widget.transformationController.value;
    final currentScale = matrix.getMaxScaleOnAxis();
    final nextScale = (currentScale + notches * 0.10).clamp(0.25, 2.80);
    if ((nextScale - currentScale).abs() < 0.0001) return;

    final currentProfile = _PlanDetailProfile.from(
      zoomDepth: widget.zoomDepth,
      focusDepth: widget.focusNode.depth,
      zoomScale: currentScale,
      cardSizeMode: widget.cardSizeMode,
    );
    final nextProfile = _PlanDetailProfile.from(
      zoomDepth: widget.zoomDepth,
      focusDepth: widget.focusNode.depth,
      zoomScale: nextScale,
      cardSizeMode: widget.cardSizeMode,
    );

    final hoveredBox = _findHoveredBox(event.localPosition, layout);
    if (hoveredBox != null && _hoveredNodeNotifier.value != hoveredBox.node.id) {
      _hoveredNodeNotifier.value = hoveredBox.node.id;
    }

    if (nextProfile != currentProfile) {
      final nextLayout = _computeLayoutForProfile(nextProfile);
      if (hoveredBox != null) {
        _applyNodeAnchorTransform(
          anchorNodeId: hoveredBox.node.id,
          targetScale: nextScale,
          oldLayout: layout,
          nextLayout: nextLayout,
        );
      } else {
        _applyProportionalAnchorTransform(
          viewportAnchor: event.localPosition,
          targetScale: nextScale,
          oldLayout: layout,
          nextLayout: nextLayout,
        );
      }
      return;
    }

    final Offset focalScene;
    final Offset focalViewport;
    if (hoveredBox != null) {
      focalScene = hoveredBox.rect.center;
      focalViewport = MatrixUtils.transformPoint(matrix, focalScene);
    } else {
      focalViewport = event.localPosition;
      focalScene = widget.transformationController.toScene(focalViewport);
    }

    final newTx = focalViewport.dx - focalScene.dx * nextScale;
    final newTy = focalViewport.dy - focalScene.dy * nextScale;
    widget.transformationController.value =
        Matrix4.diagonal3Values(nextScale, nextScale, nextScale)
          ..setTranslationRaw(newTx, newTy, 0.0);
  }

  void _handleNodeTap(PlanNode node, _PlanLayoutResult layout) {
    final overflowParentId = layout.overflowCardToParentId[node.id];
    if (overflowParentId != null) {
      Tooltip.dismissAllToolTips();
      setState(() {
        _expandedOverflowContainers.add(overflowParentId);
        _overflowGeneration++;
      });
      return;
    }

    final now = DateTime.now();
    final isDoubleClick =
        _lastTappedNodeId == node.id &&
        _lastTapTime != null &&
        now.difference(_lastTapTime!) < const Duration(milliseconds: 350);
    if (isDoubleClick && node.children.isNotEmpty) {
      _lastTappedNodeId = null;
      _lastTapTime = null;
      widget.onDrillDownNode(node);
      return;
    }
    _lastTappedNodeId = node.id;
    _lastTapTime = now;
    widget.onSelectNode(node);
  }

  Future<void> _handleEdgePillTap(
    BuildContext pillContext,
    _RenderedEdge re,
  ) async {
    if (!re.isAggregated) {
      widget.onSelectEdge(re.edge);
      return;
    }
    Tooltip.dismissAllToolTips();
    final renderBox = pillContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(pillContext).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlay == null) {
      widget.onSelectEdge(re.edge);
      return;
    }
    final topLeft = renderBox.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = renderBox.localToGlobal(
      renderBox.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    final picked = await showMenu<PlanEdge>(
      context: pillContext,
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 380),
      position: RelativeRect.fromRect(
        Rect.fromPoints(topLeft, bottomRight),
        Offset.zero & overlay.size,
      ),
      items: [
        for (final edge in re.edges)
          PopupMenuItem<PlanEdge>(
            value: edge,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  edge.isAsync
                      ? Icons.bolt_rounded
                      : Icons.compare_arrows_rounded,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    edge.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    if (picked != null && mounted) {
      widget.onSelectEdge(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final focusNode = widget.focusNode;
    final graph = widget.graph;
    final activeFlow = widget.activeFlow;
    final showEdges = widget.showEdges;
    final selectedNodeId = widget.selectedNodeId;
    final selectedEdgeId = widget.selectedEdgeId;

    if (focusNode.children.isEmpty && focusNode.depth == 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.layers_clear_outlined, size: 44, color: colors.outline),
              const SizedBox(height: 12),
              Text(
                'Aucun élément d’architecture à cartographier',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'Ajoutez des domaines applicatifs, capabilities, Bounded Contexts, applicatifs ou modèles dans l’espace Design pour visualiser les poupées russes.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final profile = _PlanDetailProfile.from(
      zoomDepth: widget.zoomDepth,
      focusDepth: focusNode.depth,
      zoomScale: widget.zoomScale,
      cardSizeMode: widget.cardSizeMode,
      nodeCardSizes: widget.effectiveLayoutPlan.nodeCardSizes,
    );

    final layout = _getOrComputeLayout(profile);
    final renderedEdges = showEdges
        ? _getOrResolveVisibleEdges(layout)
        : const <_RenderedEdge>[];

    final visibleNodeIds = layout.nodeRects.keys.toSet();
    final flowStepByNode = <String, List<PlanFlowStep>>{};
    final flowHighlightIds = <String>{};
    if (activeFlow != null) {
      for (final step in activeFlow.steps) {
        final resolved = graph.resolveVisibleEndpoint(
          step.nodeId,
          visibleNodeIds,
          stopAtRootId: focusNode.id,
        );
        if (resolved != null) {
          flowHighlightIds.add(resolved);
          flowStepByNode
              .putIfAbsent(resolved, () => <PlanFlowStep>[])
              .add(step);
        }
      }
    }

    return Container(
      key: const ValueKey('plan-nested-canvas'),
      color: colors.surfaceContainerLowest,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final nextViewport = constraints.biggest;
          if (_viewportSize != nextViewport) {
            _viewportSize = nextViewport;
            _culledSceneRect = _computeViewportSceneRect(nextViewport);
            _culledScale = widget.transformationController.value
                .getMaxScaleOnAxis();
            if (!_didInitialCenter &&
                !nextViewport.isEmpty &&
                widget.transformationController.value.isIdentity()) {
              _didInitialCenter = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                if (widget.transformationController.value.isIdentity()) {
                  centerContentInViewport(viewportSize: _viewportSize);
                }
              });
            }
          }
          final visibleSceneRect =
              _culledSceneRect ?? _computeViewportSceneRect(nextViewport);
          final currentScale = widget.transformationController.value
              .getMaxScaleOnAxis();

          // Viewport culling : ne monter que les boîtes intersectant la zone visible
          final culledBoxes = visibleSceneRect == null
              ? layout.orderedBoxes
              : <_LayoutBox>[
                  for (final box in layout.orderedBoxes)
                    if (box.rect.overlaps(visibleSceneRect) ||
                        box.node.id == focusNode.id ||
                        box.node.id == selectedNodeId)
                      box,
                ];

          final isSimplifiedLod =
              currentScale < _simplifiedLodScaleThreshold ||
              culledBoxes.length > _simplifiedLodBoxThreshold;
          final hidePillsByZoom = currentScale < _hideEdgePillsScaleThreshold;

          // Mode focus-flux (manuel ou automatique si trop de pastilles)
          final autoFocusEdgePills =
              !_bypassLimits &&
              renderedEdges.length > widget.maxVisibleEdgePills;
          final focusEdgesActive = _focusEdgesOnly || autoFocusEdgePills;

          bool isEdgeFocused(_RenderedEdge re) {
            if (selectedEdgeId != null && re.containsEdgeId(selectedEdgeId)) {
              return true;
            }
            if (selectedNodeId != null &&
                (re.srcNodeId == selectedNodeId ||
                    re.dstNodeId == selectedNodeId)) {
              return true;
            }
            if (activeFlow != null &&
                flowHighlightIds.contains(re.srcNodeId) &&
                flowHighlightIds.contains(re.dstNodeId)) {
              return true;
            }
            return false;
          }

          final hasEdgeFocusTarget =
              selectedNodeId != null ||
              selectedEdgeId != null ||
              activeFlow != null;

          final isHoverEdgeMode =
              widget.edgeHoverVisibility != PlanEdgeHoverVisibility.always;

          final pillCandidates = !showEdges || hidePillsByZoom
              ? const <_RenderedEdge>[]
              : (isHoverEdgeMode
                    ? renderedEdges
                    : (focusEdgesActive && hasEdgeFocusTarget
                          ? <_RenderedEdge>[
                              for (final re in renderedEdges)
                                if (isEdgeFocused(re)) re,
                            ]
                          : (autoFocusEdgePills
                                ? renderedEdges
                                      .take(widget.maxVisibleEdgePills)
                                      .toList()
                                : renderedEdges)));

          bool matchesHoverVisibility(_RenderedEdge re, String? hoveredId) {
            final mode = widget.edgeHoverVisibility;
            if (mode == PlanEdgeHoverVisibility.always) return true;
            if (selectedEdgeId != null && re.containsEdgeId(selectedEdgeId)) {
              return true;
            }
            final activeId = hoveredId ?? selectedNodeId;
            if (activeId == null || activeId == focusNode.id) return false;
            final hitSrc =
                re.srcNodeId == activeId ||
                graph.isDescendantOrSelf(re.srcNodeId, activeId);
            final hitDst =
                re.dstNodeId == activeId ||
                graph.isDescendantOrSelf(re.dstNodeId, activeId);
            return switch (mode) {
              PlanEdgeHoverVisibility.always => true,
              PlanEdgeHoverVisibility.onHoverSource =>
                hitSrc || (re.isSymmetric && hitDst),
              PlanEdgeHoverVisibility.onHoverTarget =>
                hitDst || (re.isSymmetric && hitSrc),
              PlanEdgeHoverVisibility.onHoverBoth => hitSrc || hitDst,
            };
          }

          final visiblePillEdges = visibleSceneRect == null
              ? pillCandidates
              : <_RenderedEdge>[
                  for (final re in pillCandidates)
                    if (visibleSceneRect.contains(re.labelCenter) ||
                        (selectedEdgeId != null &&
                            re.containsEdgeId(selectedEdgeId)))
                      re,
                ];

          final showBudgetBanner =
              layout.isBudgetLimited ||
              _bypassLimits ||
              autoFocusEdgePills ||
              _focusEdgesOnly ||
              _expandedOverflowContainers.isNotEmpty ||
              (showEdges && renderedEdges.length > 24);

          final edgeCountByNode = <String, int>{};
          for (final re in renderedEdges) {
            edgeCountByNode[re.srcNodeId] =
                (edgeCountByNode[re.srcNodeId] ?? 0) + re.edges.length;
            edgeCountByNode[re.dstNodeId] =
                (edgeCountByNode[re.dstNodeId] ?? 0) + re.edges.length;
          }

          final dimmedNodeIds = <String>{
            for (final box in layout.orderedBoxes)
              if (box.node.id != focusNode.id &&
                  (!box.node.isFilterMatch || box.node.isContextNeighbor))
                box.node.id,
          };

          final minimapBoxes = <PlanMinimapBox>[
            for (final box in layout.orderedBoxes)
              if (box.node.id != focusNode.id)
                PlanMinimapBox(
                  rect: box.rect,
                  color: planNodeAccentColor(
                    box.node,
                    colors,
                    colorMode: widget.colorMode,
                    connectionCount: edgeCountByNode[box.node.id] ?? 0,
                  ),
                  isPivot: box.node.hopDistance == 0,
                  isSelected: box.node.id == selectedNodeId,
                  isDimmed: dimmedNodeIds.contains(box.node.id),
                ),
          ];

          return Stack(
            children: [
              Positioned.fill(
                child: MouseRegion(
                  onHover: (event) =>
                      _updateHoveredNode(event.localPosition, layout),
                  onExit: (_) {
                    if (_hoveredNodeNotifier.value != null) {
                      _hoveredNodeNotifier.value = null;
                    }
                  },
                  child: Listener(
                    onPointerSignal: (event) =>
                        _handlePointerSignal(event, layout),
                    child: InteractiveViewer(
                      transformationController: widget.transformationController,
                      constrained: false,
                      boundaryMargin: const EdgeInsets.all(double.infinity),
                      minScale: 0.25,
                      maxScale: 2.8,
                      panEnabled: !_isDraggingInteractiveItem,
                      scaleEnabled: false,
                      onInteractionStart: (_) => Tooltip.dismissAllToolTips(),
                      child: RepaintBoundary(
                        key: _exportBoundaryKey,
                        child: SizedBox(
                          width: layout.canvasSize.width,
                          height: layout.canvasSize.height,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              // Fond subtil en grille pointillée (dessiné uniquement dans le viewport)
                              Positioned.fill(
                                child: RepaintBoundary(
                                  child: CustomPaint(
                                    painter: _PlanGridBackgroundPainter(
                                      dotColor: colors.outlineVariant
                                          .withValues(alpha: 0.35),
                                      visibleSceneRect: visibleSceneRect,
                                    ),
                                  ),
                                ),
                              ),

                              // Boîte racine focalisée (ex. Entreprise) dessinée EN PREMIER
                              // afin que les bandes de couloirs IA restent visibles par-dessus
                              for (final box in culledBoxes)
                                if (box.node.id == focusNode.id)
                                  Positioned(
                                    left: box.rect.left,
                                    top: box.rect.top,
                                    width: box.rect.width,
                                    height: box.rect.height,
                                    child: _PlanDollCard(
                                      node: box.node,
                                      isContainer: box.isExpandedContainer,
                                      isFocusRoot: true,
                                      isSelected: box.node.id == selectedNodeId,
                                      isHovered: false,
                                      simplifiedLod: isSimplifiedLod,
                                      flowSteps:
                                          flowStepByNode[box.node.id] ??
                                          const [],
                                      isDimmed: false,
                                      detailProfile: profile,
                                      onTap: () =>
                                          _handleNodeTap(box.node, layout),
                                    ),
                                  ),

                              // Bandes visuelles des couloirs sémantiques IA (par-dessus la racine, sous les boîtes)
                              for (final lane in layout.laneBackdrops)
                                Positioned(
                                  left: lane.rect.left,
                                  top: lane.rect.top,
                                  width: lane.rect.width,
                                  height: lane.rect.height,
                                  child: IgnorePointer(
                                    child: Container(
                                      key: ValueKey(
                                        'plan-lane-backdrop-${lane.title}',
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.primaryContainer
                                            .withValues(alpha: 0.09),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: colors.primary.withValues(
                                            alpha: 0.28,
                                          ),
                                          width: 1.0,
                                        ),
                                      ),
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        6,
                                        12,
                                        6,
                                      ),
                                      alignment: Alignment.topLeft,
                                      child: Text(
                                        lane.title.toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.6,
                                              color: colors.primary.withValues(
                                                alpha: 0.9,
                                              ),
                                            ),
                                      ),
                                    ),
                                  ),
                                ),

                              // Boîtes imbriquées visibles (hors racine déjà montée)
                              for (final box in culledBoxes)
                                if (box.node.id != focusNode.id)
                                  Positioned(
                                  left: box.rect.left,
                                  top: box.rect.top,
                                  width: box.rect.width,
                                  height: box.rect.height,
                                  child: _PlanNodeHoverAdapter(
                                    nodeId: box.node.id,
                                    hoveredNodeNotifier: _hoveredNodeNotifier,
                                    builder: (cardCtx, isHovered) {
                                      final cKey = box.node.canonicalEntityKey;
                                      final isOverflow = layout
                                          .overflowCardToParentId
                                          .containsKey(box.node.id);
                                      final hiddenNb =
                                          cKey != null &&
                                              !isOverflow &&
                                              box.node.id != focusNode.id
                                          ? graph
                                                .stats
                                                .hiddenNeighborCounts[cKey]
                                          : null;
                                      final flowDimmed =
                                          activeFlow != null &&
                                          box.node.id != focusNode.id &&
                                          !flowHighlightIds.contains(
                                            box.node.id,
                                          ) &&
                                          !_hasHighlightedDescendant(
                                            box.node,
                                            flowHighlightIds,
                                            layout.nodeRects,
                                          );
                                      final filterDimmed = dimmedNodeIds
                                          .contains(box.node.id);
                                      PlanTooltipPlacement? tooltipPlacement;
                                      if (showEdges &&
                                          isHoverEdgeMode &&
                                          box.node.id != focusNode.id &&
                                          !isOverflow) {
                                        final pts = <Offset>[];
                                        for (final re in renderedEdges) {
                                          if (!matchesHoverVisibility(
                                            re,
                                            box.node.id,
                                          )) {
                                            continue;
                                          }
                                          pts.add(re.labelCenter);
                                          pts.add(
                                            re.srcNodeId == box.node.id
                                                ? re.end
                                                : re.start,
                                          );
                                        }
                                        tooltipPlacement =
                                            computePlanTooltipPlacement(
                                              boxRect: box.rect,
                                              linkPoints: pts,
                                              currentScale: currentScale,
                                            );
                                      }
                                      final card = _PlanDollCard(
                                        node: box.node,
                                        isContainer: box.isExpandedContainer,
                                        hubRailSide:
                                            layout.hubRailSidesByNodeId[
                                                box.node.id],
                                        isFocusRoot:
                                            box.node.id == focusNode.id,
                                        isSelected:
                                            box.node.id == selectedNodeId,
                                        isHovered: isHovered,
                                        isOverflowCard: isOverflow,
                                        isPinned:
                                            cKey != null &&
                                            widget.pinnedEntityKeys.contains(
                                              cKey,
                                            ),
                                        colorMode: widget.colorMode,
                                        connectionCount:
                                            edgeCountByNode[box.node.id] ?? 0,
                                        hiddenNeighborCount:
                                            hiddenNb?.total ?? 0,
                                        simplifiedLod: isSimplifiedLod,
                                        flowSteps:
                                            flowStepByNode[box.node.id] ??
                                            const [],
                                        isDimmed: flowDimmed || filterDimmed,
                                        detailProfile: profile,
                                        tooltipPlacement: tooltipPlacement,
                                        onTap: () =>
                                            _handleNodeTap(box.node, layout),
                                        onSecondaryTapUp:
                                            cKey != null &&
                                                !isOverflow &&
                                                box.node.id != focusNode.id
                                            ? (details) =>
                                                  _showNodeContextMenu(
                                                    cardCtx,
                                                    details.globalPosition,
                                                    box.node,
                                                  )
                                            : null,
                                        onExpandNeighbors:
                                            widget.onExpandNodeNeighbors !=
                                                    null &&
                                                hiddenNb != null &&
                                                hiddenNb.total > 0
                                            ? () => widget
                                                  .onExpandNodeNeighbors!(
                                                  box.node,
                                                )
                                            : null,
                                        onDrillDown:
                                            box.node.children.isNotEmpty &&
                                                box.node.id != focusNode.id &&
                                                !isOverflow
                                            ? () => widget.onDrillDownNode(
                                                box.node,
                                              )
                                            : null,
                                      );
                                      if (widget.enableBoxDrag &&
                                          widget.onNodeDragged != null &&
                                          box.node.id != focusNode.id &&
                                          !isOverflow) {
                                        return MouseRegion(
                                          cursor: SystemMouseCursors.grab,
                                          child: Listener(
                                            behavior: HitTestBehavior.opaque,
                                            onPointerDown: (_) => setState(
                                              () => _isDraggingInteractiveItem =
                                                  true,
                                            ),
                                            onPointerMove: (event) {
                                              if (!_isDraggingInteractiveItem) {
                                                return;
                                              }
                                              final scale = currentScale
                                                  .clamp(0.25, 2.80);
                                              widget.onNodeDragged!(
                                                box.node,
                                                event.delta / scale,
                                              );
                                            },
                                            onPointerUp: (_) => setState(
                                              () => _isDraggingInteractiveItem =
                                                  false,
                                            ),
                                            onPointerCancel: (_) => setState(
                                              () => _isDraggingInteractiveItem =
                                                  false,
                                            ),
                                            child: card,
                                          ),
                                        );
                                      }
                                      return card;
                                    },
                                  ),
                                ),

                              // Calque réactif au survol pour flèches & pastilles d'arêtes
                              // (ne reconstruit pas les boîtes : 60 FPS fluide au survol)
                              if (showEdges || activeFlow != null)
                                Positioned.fill(
                                  child: ValueListenableBuilder<String?>(
                                    valueListenable: _hoveredNodeNotifier,
                                    builder: (context, hoveredId, _) {
                                      final paintedEdges = showEdges
                                          ? (isHoverEdgeMode
                                                ? <_RenderedEdge>[
                                                    for (final re
                                                        in renderedEdges)
                                                      if (matchesHoverVisibility(
                                                        re,
                                                        hoveredId,
                                                      ))
                                                        re,
                                                  ]
                                                : renderedEdges)
                                          : const <_RenderedEdge>[];
                                      final cleanLabelsMode = widget
                                          .effectiveLayoutPlan
                                          .edgeLabelsOnHoverOnly;
                                      bool matchesCleanLabel(
                                        _RenderedEdge re,
                                        String? hid,
                                      ) {
                                        if (!cleanLabelsMode) return true;
                                        if (selectedEdgeId != null &&
                                            re.containsEdgeId(selectedEdgeId)) {
                                          return true;
                                        }
                                        final active = hid ?? selectedNodeId;
                                        if (active == null ||
                                            active == focusNode.id) {
                                          return false;
                                        }
                                        return re.srcNodeId == active ||
                                            re.dstNodeId == active ||
                                            graph.isDescendantOrSelf(
                                              re.srcNodeId,
                                              active,
                                            ) ||
                                            graph.isDescendantOrSelf(
                                              re.dstNodeId,
                                              active,
                                            );
                                      }

                                      final shownPills =
                                          (isHoverEdgeMode || cleanLabelsMode)
                                          ? <_RenderedEdge>[
                                              for (final re in visiblePillEdges)
                                                if ((!isHoverEdgeMode ||
                                                        matchesHoverVisibility(
                                                          re,
                                                          hoveredId,
                                                        )) &&
                                                    matchesCleanLabel(
                                                      re,
                                                      hoveredId,
                                                    ))
                                                  re,
                                            ]
                                          : visiblePillEdges;

                                      return Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Positioned.fill(
                                            child: IgnorePointer(
                                              child: RepaintBoundary(
                                                child: CustomPaint(
                                                  painter: _PlanEdgesPainter(
                                                    edges: paintedEdges,
                                                    selectedEdgeId:
                                                        selectedEdgeId,
                                                    selectedNodeId:
                                                        selectedNodeId,
                                                    dimUnfocusedEdges:
                                                        !isHoverEdgeMode &&
                                                        focusEdgesActive &&
                                                        hasEdgeFocusTarget,
                                                    dimmedNodeIds:
                                                        dimmedNodeIds,
                                                    activeFlow: activeFlow,
                                                    flowHighlightIds:
                                                        flowHighlightIds,
                                                    nodeRects: layout.nodeRects,
                                                    visibleSceneRect:
                                                        visibleSceneRect,
                                                    graph: graph,
                                                    focusRootId: focusNode.id,
                                                    colors: colors,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          for (final re in shownPills)
                                            Positioned(
                                              left: re.labelCenter.dx - 54,
                                              top: re.labelCenter.dy - 11,
                                              width: 108,
                                              height: 22,
                                              child: Opacity(
                                                opacity:
                                                    (dimmedNodeIds.contains(
                                                              re.srcNodeId,
                                                            ) ||
                                                            dimmedNodeIds
                                                                .contains(
                                                                  re.dstNodeId,
                                                                )) &&
                                                        !(selectedEdgeId !=
                                                                null &&
                                                            re.containsEdgeId(
                                                              selectedEdgeId,
                                                            ))
                                                    ? 0.25
                                                    : 1.0,
                                                child: Center(
                                                  child: Builder(
                                                    builder: (pillContext) {
                                                      final isEdgeSelected =
                                                          selectedEdgeId !=
                                                              null &&
                                                          re.containsEdgeId(
                                                            selectedEdgeId,
                                                          );
                                                      final tooltipTitle =
                                                          re.isAggregated
                                                          ? re.pillLabel
                                                          : (re.edge.label
                                                                    .trim()
                                                                    .isNotEmpty
                                                                ? re.edge.label
                                                                      .trim()
                                                                : re
                                                                      .edge
                                                                      .kind
                                                                      .label);
                                                      final tooltipMessage =
                                                          re.isAggregated
                                                          ? planAggregatedEdgeTooltipMessage(
                                                              re.edges,
                                                              graph,
                                                              fallbackSrcTitle:
                                                                  graph
                                                                      .nodeById(
                                                                        re.srcNodeId,
                                                                      )
                                                                      ?.title,
                                                              fallbackDstTitle:
                                                                  graph
                                                                      .nodeById(
                                                                        re.dstNodeId,
                                                                      )
                                                                      ?.title,
                                                            )
                                                          : planEdgeTooltipMessage(
                                                              re.edge,
                                                              graph,
                                                            );
                                                      return SpecForgeTooltip(
                                                        key: ValueKey(
                                                          'plan-edge-tooltip-${re.edge.id}',
                                                        ),
                                                        title: tooltipTitle,
                                                        message: tooltipMessage,
                                                        icon: re.isAggregated
                                                            ? Icons.hub_outlined
                                                            : (re.isAsync
                                                                  ? Icons
                                                                        .bolt_rounded
                                                                  : Icons
                                                                        .compare_arrows_rounded),
                                                        accentColor:
                                                            criticalityColor(
                                                              re.criticality,
                                                              colors,
                                                            ),
                                                        maxWidth: 420,
                                                        waitDuration:
                                                            const Duration(
                                                              milliseconds: 250,
                                                            ),
                                                        child: InkWell(
                                                          key: ValueKey(
                                                            'plan-edge-${re.edge.id}',
                                                          ),
                                                          onTap: () =>
                                                              _handleEdgePillTap(
                                                                pillContext,
                                                                re,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                10,
                                                              ),
                                                          child: Container(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 6,
                                                                  vertical: 2,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color:
                                                                  isEdgeSelected
                                                                  ? colors
                                                                        .primaryContainer
                                                                  : (re.isAggregated
                                                                        ? colors
                                                                              .secondaryContainer
                                                                              .withValues(
                                                                                alpha:
                                                                                    0.96,
                                                                              )
                                                                        : colors
                                                                              .surface
                                                                              .withValues(
                                                                                alpha:
                                                                                    0.94,
                                                                              )),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    10,
                                                                  ),
                                                              border: Border.all(
                                                                color:
                                                                    isEdgeSelected
                                                                    ? colors
                                                                          .primary
                                                                    : criticalityColor(
                                                                        re.criticality,
                                                                        colors,
                                                                      ).withValues(
                                                                        alpha:
                                                                            0.65,
                                                                      ),
                                                                width:
                                                                    isEdgeSelected
                                                                    ? 1.5
                                                                    : (re.isAggregated
                                                                          ? 1.3
                                                                          : 1),
                                                              ),
                                                            ),
                                                            child: Text(
                                                              re.pillLabel,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: theme
                                                                  .textTheme
                                                                  .labelSmall
                                                                  ?.copyWith(
                                                                    fontSize:
                                                                        10,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    color:
                                                                        isEdgeSelected
                                                                        ? colors
                                                                              .onPrimaryContainer
                                                                        : (re.isAggregated
                                                                              ? colors
                                                                                    .onSecondaryContainer
                                                                              : colors
                                                                                    .onSurface),
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ),
                                              ),
                                            ),
                                          // Poignées déplaçables sur les courbes (lien sélectionné ou mode Déplacer)
                                          if (widget.onEdgeHandleDragged != null)
                                            for (final re in paintedEdges)
                                              if (widget.enableBoxDrag ||
                                                  (selectedEdgeId != null &&
                                                      re.containsEdgeId(
                                                        selectedEdgeId,
                                                      )))
                                                Positioned(
                                                  left:
                                                      re.handlePosition.dx - 10,
                                                  top:
                                                      re.handlePosition.dy - 26,
                                                  width: 20,
                                                  height: 20,
                                                  child: Tooltip(
                                                    message:
                                                        'Glisser pour ajuster la courbe (double-clic pour réinitialiser)',
                                                    child: MouseRegion(
                                                      cursor: SystemMouseCursors
                                                          .grab,
                                                      child: Listener(
                                                        behavior:
                                                            HitTestBehavior
                                                                .opaque,
                                                        onPointerDown: (_) =>
                                                            setState(
                                                              () =>
                                                                  _isDraggingInteractiveItem =
                                                                      true,
                                                            ),
                                                        onPointerMove: (e) {
                                                          if (!_isDraggingInteractiveItem) {
                                                            return;
                                                          }
                                                          final scale =
                                                              currentScale
                                                                  .clamp(
                                                                    0.25,
                                                                    2.80,
                                                                  );
                                                          widget
                                                              .onEdgeHandleDragged!(
                                                            re.handleKey,
                                                            e.delta / scale,
                                                          );
                                                        },
                                                        onPointerUp: (_) =>
                                                            setState(
                                                              () =>
                                                                  _isDraggingInteractiveItem =
                                                                      false,
                                                            ),
                                                        onPointerCancel: (_) =>
                                                            setState(
                                                              () =>
                                                                  _isDraggingInteractiveItem =
                                                                      false,
                                                            ),
                                                        child: GestureDetector(
                                                          key: ValueKey(
                                                            'plan-edge-handle-${re.edge.id}',
                                                          ),
                                                          behavior:
                                                              HitTestBehavior
                                                                  .opaque,
                                                          onDoubleTap: () => widget
                                                              .onEdgeHandleReset
                                                              ?.call(
                                                                re.handleKey,
                                                              ),
                                                          child: Center(
                                                            child: Container(
                                                              width: 12,
                                                              height: 12,
                                                              decoration:
                                                                  BoxDecoration(
                                                                    color:
                                                                        re.hasManualHandle
                                                                        ? colors
                                                                              .tertiary
                                                                        : colors
                                                                              .primary,
                                                                    shape: BoxShape
                                                                        .circle,
                                                                    border:
                                                                        Border.all(
                                                                          color: colors
                                                                              .surface,
                                                                          width:
                                                                              2,
                                                                        ),
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              if (showEdges && isHoverEdgeMode)
                Positioned(
                  top: 12,
                  left: 14,
                  child: Material(
                    key: const ValueKey('plan-edge-hover-hint'),
                    color: colors.surfaceContainerHigh.withValues(alpha: 0.92),
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: colors.primary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.ads_click_rounded,
                            size: 13,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${widget.edgeHoverVisibility.label} · survolez une boîte',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              if (widget.colorMode != PlanColorMode.strategicDdd)
                Positioned(
                  top: 12,
                  right: 14,
                  child: _PlanColorLegendChip(colorMode: widget.colorMode),
                ),

              if (minimapBoxes.length >= 2)
                Positioned(
                  right: 14,
                  bottom: 14,
                  child: PlanMinimapOverlay(
                    canvasSize: layout.canvasSize,
                    boxes: minimapBoxes,
                    viewportSize: _viewportSize,
                    transformationController: widget.transformationController,
                    isExpanded: _minimapExpanded,
                    onToggleExpanded: () =>
                        setState(() => _minimapExpanded = !_minimapExpanded),
                  ),
                ),

              if (showBudgetBanner)
                Positioned(
                  left: 14,
                  bottom: 14,
                  child: _PlanDensityBanner(
                    visibleNodeCount: layout.orderedBoxes.length,
                    totalUnconstrainedNodes: layout.totalUnconstrainedNodes,
                    isBudgetLimited: layout.isBudgetLimited,
                    bypassLimits: _bypassLimits,
                    aggregatedEdgeCount: _cachedAggregatedEdgeCount,
                    edgePillsLimited: autoFocusEdgePills,
                    focusEdgesOnly: _focusEdgesOnly,
                    showFocusToggle: showEdges && renderedEdges.length > 24,
                    isSimplifiedLod: isSimplifiedLod,
                    onToggleBypassLimits: () {
                      Tooltip.dismissAllToolTips();
                      setState(() {
                        _bypassLimits = !_bypassLimits;
                        if (!_bypassLimits) {
                          _expandedOverflowContainers.clear();
                          _overflowGeneration++;
                        }
                      });
                    },
                    onToggleFocusEdges: () {
                      setState(() => _focusEdgesOnly = !_focusEdgesOnly);
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  bool _hasHighlightedDescendant(
    PlanNode node,
    Set<String> flowHighlightIds,
    Map<String, Rect> visibleRects,
  ) {
    for (final child in node.children) {
      if (visibleRects.containsKey(child.id) &&
          (flowHighlightIds.contains(child.id) ||
              _hasHighlightedDescendant(child, flowHighlightIds, visibleRects))) {
        return true;
      }
    }
    return false;
  }

  ({List<_RenderedEdge> edges, int aggregatedSourceCount})
  _resolveVisibleEdges({
    required Set<String> visibleNodeIds,
    required _PlanLayoutResult layout,
  }) {
    final rawCandidates =
        <({PlanEdge edge, String src, String dst, String groupKey})>[];
    final seenPairs = <String>{};
    final focusNode = widget.focusNode;
    final graph = widget.graph;

    String? resolveWithRollup(String rawNodeId) {
      final resolved = graph.resolveVisibleEndpoint(
        rawNodeId,
        visibleNodeIds,
        stopAtRootId: focusNode.id,
      );
      if (resolved == null) return null;
      final rollup = widget.edgeRollupLevel;
      if (rollup == PlanEdgeRollupLevel.auto ||
          rollup == PlanEdgeRollupLevel.application) {
        return resolved;
      }
      String? cursor = resolved;
      String? topCandidate = resolved;
      while (cursor != null && cursor != focusNode.id) {
        final node = graph.nodeById(cursor);
        if (node == null) break;
        if (rollup == PlanEdgeRollupLevel.boundedContext &&
            node.kind == PlanNodeKind.boundedContext &&
            visibleNodeIds.contains(cursor)) {
          return cursor;
        }
        if (rollup == PlanEdgeRollupLevel.topContainer &&
            graph.parentIdOf(cursor) == focusNode.id &&
            visibleNodeIds.contains(cursor)) {
          topCandidate = cursor;
        }
        cursor = graph.parentIdOf(cursor);
      }
      return rollup == PlanEdgeRollupLevel.topContainer
          ? topCandidate
          : resolved;
    }

    for (final edge in graph.edges) {
      final src = resolveWithRollup(edge.sourceNodeId);
      final dst = resolveWithRollup(edge.targetNodeId);
      if (src == null || dst == null || src == dst) continue;
      if (graph.isDescendantOrSelf(src, dst) ||
          graph.isDescendantOrSelf(dst, src)) {
        continue;
      }
      if (!layout.nodeRects.containsKey(src) ||
          !layout.nodeRects.containsKey(dst)) {
        continue;
      }

      final dedupKey = '$src->$dst::${edge.label}';
      if (!seenPairs.add(dedupKey)) continue;

      final groupKey = edge.isSymmetric
          ? (src.compareTo(dst) <= 0 ? 'sym|$src|$dst' : 'sym|$dst|$src')
          : 'dir|$src->$dst';
      rawCandidates.add((edge: edge, src: src, dst: dst, groupKey: groupKey));
    }

    // Regroupement des arêtes parallèles entre mêmes boîtes
    final grouped = <String, List<({PlanEdge edge, String src, String dst})>>{};
    for (final item in rawCandidates) {
      grouped
          .putIfAbsent(
            item.groupKey,
            () => <({PlanEdge edge, String src, String dst})>[],
          )
          .add((edge: item.edge, src: item.src, dst: item.dst));
    }

    final aggregateThreshold = _bypassLimits
        ? 1 << 30
        : (rawCandidates.length > 24 ? 2 : 3);
    final entries =
        <({List<PlanEdge> edges, String src, String dst, String pairKey})>[];
    var aggregatedSourceCount = 0;

    for (final group in grouped.values) {
      final src = group.first.src;
      final dst = group.first.dst;
      final pairKey = src.compareTo(dst) <= 0 ? '$src|$dst' : '$dst|$src';
      if (group.length >= aggregateThreshold) {
        aggregatedSourceCount += group.length;
        entries.add((
          edges: [for (final g in group) g.edge],
          src: src,
          dst: dst,
          pairKey: pairKey,
        ));
      } else {
        for (final g in group) {
          entries.add((
            edges: <PlanEdge>[g.edge],
            src: g.src,
            dst: g.dst,
            pairKey: pairKey,
          ));
        }
      }
    }

    final plan = widget.effectiveLayoutPlan;
    final curveStyle = plan.edgeCurveStyle;
    final curvature = plan.edgeCurvature;

    // 1. Sélection des bords d'ancrage (top / right / bottom / left) pour chaque arête
    final edgeSides = <({
      _BoxPortSide srcSide,
      _BoxPortSide dstSide,
      bool spansOtherCards,
    })>[];
    for (final item in entries) {
      final srcRect = layout.nodeRects[item.src]!;
      final dstRect = layout.nodeRects[item.dst]!;
      final dx = dstRect.center.dx - srcRect.center.dx;
      final dy = dstRect.center.dy - srcRect.center.dy;
      final isSameRow = dy.abs() < 42.0;
      final spansOtherCards =
          isSameRow &&
          dx.abs() > math.max(srcRect.width, dstRect.width) + 60.0;

      final _BoxPortSide srcSide;
      final _BoxPortSide dstSide;
      if (spansOtherCards) {
        srcSide = _BoxPortSide.top;
        dstSide = _BoxPortSide.top;
      } else {
        final normX = dx.abs() / math.max(1.0, (srcRect.width + dstRect.width) * 0.5);
        final normY = dy.abs() / math.max(1.0, (srcRect.height + dstRect.height) * 0.5);
        if (normX >= normY) {
          srcSide = dx >= 0 ? _BoxPortSide.right : _BoxPortSide.left;
          dstSide = dx >= 0 ? _BoxPortSide.left : _BoxPortSide.right;
        } else {
          srcSide = dy >= 0 ? _BoxPortSide.bottom : _BoxPortSide.top;
          dstSide = dy >= 0 ? _BoxPortSide.top : _BoxPortSide.bottom;
        }
      }
      edgeSides.add((
        srcSide: srcSide,
        dstSide: dstSide,
        spansOtherCards: spansOtherCards,
      ));
    }

    // 2. Répartition ordonnée des ports sur chaque bord (triés par position cible → 0 croisement au départ)
    final portBuckets =
        <String, List<({int entryIdx, bool isSrc, double sortCoord})>>{};
    for (var i = 0; i < entries.length; i++) {
      final item = entries[i];
      final sides = edgeSides[i];
      final srcRect = layout.nodeRects[item.src]!;
      final dstRect = layout.nodeRects[item.dst]!;
      final srcSort = sides.srcSide.isHorizontal
          ? dstRect.center.dx
          : dstRect.center.dy;
      final dstSort = sides.dstSide.isHorizontal
          ? srcRect.center.dx
          : srcRect.center.dy;
      portBuckets
          .putIfAbsent('${item.src}|${sides.srcSide.name}', () => [])
          .add((entryIdx: i, isSrc: true, sortCoord: srcSort));
      portBuckets
          .putIfAbsent('${item.dst}|${sides.dstSide.name}', () => [])
          .add((entryIdx: i, isSrc: false, sortCoord: dstSort));
    }

    final srcPortT = List<double>.filled(entries.length, 0.5);
    final dstPortT = List<double>.filled(entries.length, 0.5);
    for (final bucket in portBuckets.values) {
      bucket.sort((a, b) => a.sortCoord.compareTo(b.sortCoord));
      final m = bucket.length;
      for (var k = 0; k < m; k++) {
        final t = m == 1 ? 0.5 : 0.18 + (0.64 * k / (m - 1));
        final slot = bucket[k];
        if (slot.isSrc) {
          srcPortT[slot.entryIdx] = t;
        } else {
          dstPortT[slot.entryIdx] = t;
        }
      }
    }

    // 3. Pré-calcul par lots via PlanChannelRouter pour les arêtes orthogonales,
    // les branchements sur Rail Hub Transverse et les passages Dummy Nodes
    final obstacleRectsById = <String, Rect>{
      for (final b in layout.orderedBoxes)
        if (b.node.id != focusNode.id && !b.isExpandedContainer)
          b.node.id: b.rect,
    };
    final channelInputs = <PlanChannelRouteInput>[];
    final channelEntryIndices = <int>[];
    final startByEntry = List<Offset>.filled(entries.length, Offset.zero);
    final endByEntry = List<Offset>.filled(entries.length, Offset.zero);
    final handleKeyByEntry = List<String>.filled(entries.length, '');

    PlanPortSide toPortSide(_BoxPortSide s) => switch (s) {
      _BoxPortSide.top => PlanPortSide.top,
      _BoxPortSide.right => PlanPortSide.right,
      _BoxPortSide.bottom => PlanPortSide.bottom,
      _BoxPortSide.left => PlanPortSide.left,
    };

    for (var i = 0; i < entries.length; i++) {
      final item = entries[i];
      final sides = edgeSides[i];
      final srcRect = layout.nodeRects[item.src]!;
      final dstRect = layout.nodeRects[item.dst]!;
      final start = _portOnSide(srcRect, sides.srcSide, srcPortT[i]);
      final end = _portOnSide(dstRect, sides.dstSide, dstPortT[i]);
      startByEntry[i] = start;
      endByEntry[i] = end;
      final handleKey = item.edges.length == 1
          ? item.edges.first.id
          : '${item.src}->${item.dst}';
      handleKeyByEntry[i] = handleKey;

      final srcHubSide = layout.hubRailSidesByNodeId[item.src];
      final dstHubSide = layout.hubRailSidesByNodeId[item.dst];
      final isSrcHub = srcHubSide != null || layout.hubRailNodeIds.contains(item.src);
      final isDstHub = dstHubSide != null || layout.hubRailNodeIds.contains(item.dst);
      final dummyWps =
          layout.dummyWaypointsByPair['${item.src}->${item.dst}'] ??
          const <Offset>[];
      final useChannelRouter =
          curveStyle == PlanEdgeCurveStyle.orthogonal ||
          isSrcHub ||
          isDstHub ||
          dummyWps.isNotEmpty;
      if (useChannelRouter) {
        final md = plan.manualEdgeHandles[handleKey];
        channelEntryIndices.add(i);
        channelInputs.add(
          PlanChannelRouteInput(
            key: handleKey,
            srcNodeId: item.src,
            dstNodeId: item.dst,
            srcRect: srcRect,
            dstRect: dstRect,
            srcSide: toPortSide(sides.srcSide),
            dstSide: toPortSide(sides.dstSide),
            start: start,
            end: end,
            dummyWaypoints: dummyWps,
            manualShift: md != null ? Offset(md.dx, md.dy) : Offset.zero,
            isSrcHubRail: isSrcHub,
            isDstHubRail: isDstHub,
            srcHubRailSide: srcHubSide,
            dstHubRailSide: dstHubSide,
          ),
        );
      }
    }

    final routedByEntryIdx = <int, PlanChannelRouteOutput>{};
    if (channelInputs.isNotEmpty) {
      final routedList = PlanChannelRouter.routeAll(
        inputs: channelInputs,
        obstacleRectsById: obstacleRectsById,
        trunkBundling: plan.trunkBundling,
      );
      for (var k = 0; k < channelEntryIndices.length; k++) {
        routedByEntryIdx[channelEntryIndices[k]] = routedList[k];
      }
    }

    final pairTotals = <String, int>{};
    for (final item in entries) {
      pairTotals[item.pairKey] = (pairTotals[item.pairKey] ?? 0) + 1;
    }
    final pairSeen = <String, int>{};
    final placedLabelRects = <Rect>[];
    final result = <_RenderedEdge>[];

    for (var i = 0; i < entries.length; i++) {
      final item = entries[i];
      final sides = edgeSides[i];
      final srcRect = layout.nodeRects[item.src]!;
      final dstRect = layout.nodeRects[item.dst]!;
      final total = pairTotals[item.pairKey]!;
      final idx = pairSeen[item.pairKey] ?? 0;
      pairSeen[item.pairKey] = idx + 1;

      var start = startByEntry[i];
      var end = endByEntry[i];
      final mid = Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2);
      final delta = end - start;
      final dist = delta.distance;

      // Normale canonique (indépendante du sens src/dst) pour séparer les arêtes parallèles
      final flip =
          (start.dx < end.dx || (start.dx == end.dx && start.dy <= end.dy))
          ? 1.0
          : -1.0;
      final canonicalNormal = dist > 1
          ? Offset((-delta.dy / dist) * flip, (delta.dx / dist) * flip)
          : const Offset(0, -1);

      final handleKey = handleKeyByEntry[i];
      final manualDelta = plan.manualEdgeHandles[handleKey];
      final manualShift = manualDelta != null
          ? Offset(manualDelta.dx, manualDelta.dy)
          : Offset.zero;

      final obstacleRects =
          (plan.avoidBoxCrossings &&
              manualDelta == null &&
              layout.orderedBoxes.length <= 60)
          ? <Rect>[
              for (final b in layout.orderedBoxes)
                if (b.node.id != focusNode.id &&
                    b.node.id != item.src &&
                    b.node.id != item.dst &&
                    !b.isExpandedContainer &&
                    !graph.isDescendantOrSelf(item.src, b.node.id) &&
                    !graph.isDescendantOrSelf(item.dst, b.node.id))
                  b.rect.inflate(4.0),
            ]
          : const <Rect>[];

      late final Path solidPath;
      late final Offset arrowFrom;
      late final Offset curveMid;
      late final Offset handlePos;
      var junctionPts = const <Offset>[];
      final boundPoints = <Offset>[start, end];

      final channelRouted = routedByEntryIdx[i];
      if (channelRouted != null) {
        solidPath = channelRouted.path;
        start = channelRouted.start;
        end = channelRouted.end;
        arrowFrom = channelRouted.arrowFrom;
        curveMid = channelRouted.midPoint;
        handlePos = channelRouted.midPoint;
        junctionPts = channelRouted.junctionPoints;
        boundPoints
          ..clear()
          ..addAll(channelRouted.waypoints);
      } else {
        switch (curveStyle) {
          case PlanEdgeCurveStyle.cubic:
            final srcDir = sides.srcSide.outwardNormal;
            final dstDir = sides.dstSide.outwardNormal;
            var handleLen = (dist * 0.36 * curvature).clamp(28.0, 220.0);
            if (sides.spansOtherCards) {
              handleLen = math.max(handleLen, 72.0 * curvature);
            }
            final parallelOffset = total > 1
                ? canonicalNormal * ((idx - (total - 1) / 2.0) * 28.0)
                : Offset.zero;
            var c1 = start + srcDir * handleLen + parallelOffset + manualShift;
            var c2 = end + dstDir * handleLen + parallelOffset + manualShift;

            Offset evalCubic(Offset p1, Offset p2, double t) {
              final mt = 1.0 - t;
              return Offset(
                mt * mt * mt * start.dx +
                    3 * mt * mt * t * p1.dx +
                    3 * mt * t * t * p2.dx +
                    t * t * t * end.dx,
                mt * mt * mt * start.dy +
                    3 * mt * mt * t * p1.dy +
                    3 * mt * t * t * p2.dy +
                    t * t * t * end.dy,
              );
            }

            if (obstacleRects.isNotEmpty) {
              bool hits(Offset p1, Offset p2) {
                for (final t in const <double>[0.25, 0.5, 0.75]) {
                  final pt = evalCubic(p1, p2, t);
                  if (obstacleRects.any((r) => r.contains(pt))) return true;
                }
                return false;
              }

              if (hits(c1, c2)) {
                for (final shift in const <double>[
                  78.0,
                  -78.0,
                  148.0,
                  -148.0,
                  216.0,
                  -216.0,
                ]) {
                  final shiftVec = canonicalNormal * shift;
                  final cand1 = c1 + shiftVec;
                  final cand2 = c2 + shiftVec;
                  if (!hits(cand1, cand2)) {
                    c1 = cand1;
                    c2 = cand2;
                    break;
                  }
                }
              }
            }

            solidPath = Path()
              ..moveTo(start.dx, start.dy)
              ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
            arrowFrom = c2;
            curveMid = evalCubic(c1, c2, 0.5);
            handlePos = curveMid;
            boundPoints.addAll(<Offset>[c1, c2]);

          case PlanEdgeCurveStyle.quadratic:
            Offset control;
            if (sides.spansOtherCards) {
              final archLift =
                  (58.0 +
                          (((srcRect.center.dx - dstRect.center.dx).abs() -
                                      300.0) *
                                  0.12)
                              .clamp(0.0, 96.0)) *
                      curvature;
              final parallelShift = total <= 1
                  ? 0.0
                  : (idx - (total - 1) / 2.0) * 28.0;
              control = Offset(mid.dx, mid.dy - archLift - parallelShift);
            } else if (total > 1) {
              final spread = (idx - (total - 1) / 2.0) * 34.0 * curvature;
              control = mid + canonicalNormal * spread;
            } else {
              final curveOffset =
                  math.min(36.0, math.max(12.0, dist * 0.12)) * curvature;
              control = mid + canonicalNormal * curveOffset;
            }
            control = control + manualShift;

            if (obstacleRects.isNotEmpty) {
              bool hits(Offset ctrl) {
                for (final t in const <double>[0.25, 0.5, 0.75]) {
                  final mt = 1.0 - t;
                  final pt = Offset(
                    mt * mt * start.dx + 2 * mt * t * ctrl.dx + t * t * end.dx,
                    mt * mt * start.dy + 2 * mt * t * ctrl.dy + t * t * end.dy,
                  );
                  if (obstacleRects.any((r) => r.contains(pt))) return true;
                }
                return false;
              }

              if (hits(control)) {
                for (final shift in const <double>[
                  84.0,
                  -84.0,
                  152.0,
                  -152.0,
                  220.0,
                  -220.0,
                ]) {
                  final candidate = mid + canonicalNormal * shift;
                  if (!hits(candidate)) {
                    control = candidate;
                    break;
                  }
                }
              }
            }

            solidPath = Path()
              ..moveTo(start.dx, start.dy)
              ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
            arrowFrom = control;
            curveMid = Offset(
              0.25 * start.dx + 0.5 * control.dx + 0.25 * end.dx,
              0.25 * start.dy + 0.5 * control.dy + 0.25 * end.dy,
            );
            handlePos = curveMid;
            boundPoints.add(control);

          case PlanEdgeCurveStyle.orthogonal:
            // Géré ci-dessus par PlanChannelRouter
            solidPath = Path()
              ..moveTo(start.dx, start.dy)
              ..lineTo(end.dx, end.dy);
            arrowFrom = start;
            curveMid = mid;
            handlePos = mid;

          case PlanEdgeCurveStyle.straight:
            if (manualDelta != null) {
              final ctrl = mid + manualShift;
              solidPath = Path()
                ..moveTo(start.dx, start.dy)
                ..quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);
              arrowFrom = ctrl;
              curveMid = Offset(
                0.25 * start.dx + 0.5 * ctrl.dx + 0.25 * end.dx,
                0.25 * start.dy + 0.5 * ctrl.dy + 0.25 * end.dy,
              );
              handlePos = curveMid;
              boundPoints.add(ctrl);
            } else {
              solidPath = Path()
                ..moveTo(start.dx, start.dy)
                ..lineTo(end.dx, end.dy);
              arrowFrom = start;
              curveMid = mid;
              handlePos = mid;
            }
        }
      }

      var labelCenter = curveMid;

      // Évite la superposition directe entre pastilles d'arêtes voisines
      const labelW = 108.0;
      const labelH = 22.0;
      Rect rectAt(Offset c) =>
          Rect.fromCenter(center: c, width: labelW, height: labelH);
      bool collides(Rect r) => placedLabelRects.any((p) => p.overlaps(r));
      if (collides(rectAt(labelCenter))) {
        const offsets = <double>[24.0, -24.0, 48.0, -48.0, 72.0, -72.0];
        for (final dy in offsets) {
          final candidate = Offset(labelCenter.dx, labelCenter.dy + dy);
          if (!collides(rectAt(candidate))) {
            labelCenter = candidate;
            break;
          }
        }
      }
      placedLabelRects.add(rectAt(labelCenter));

      result.add(
        _RenderedEdge.build(
          edges: item.edges,
          srcNodeId: item.src,
          dstNodeId: item.dst,
          start: start,
          end: end,
          arrowFrom: arrowFrom,
          labelCenter: labelCenter,
          handlePosition: handlePos,
          handleKey: handleKey,
          hasManualHandle: manualDelta != null,
          solidPath: solidPath,
          boundPoints: boundPoints,
          junctionPoints: junctionPts,
        ),
      );
    }
    return (edges: result, aggregatedSourceCount: aggregatedSourceCount);
  }
}

enum _BoxPortSide {
  top,
  right,
  bottom,
  left;

  bool get isHorizontal => this == top || this == bottom;

  Offset get outwardNormal => switch (this) {
    _BoxPortSide.top => const Offset(0, -1),
    _BoxPortSide.right => const Offset(1, 0),
    _BoxPortSide.bottom => const Offset(0, 1),
    _BoxPortSide.left => const Offset(-1, 0),
  };
}

Offset _portOnSide(Rect rect, _BoxPortSide side, double t) => switch (side) {
  _BoxPortSide.top => Offset(rect.left + rect.width * t, rect.top),
  _BoxPortSide.bottom => Offset(rect.left + rect.width * t, rect.bottom),
  _BoxPortSide.left => Offset(rect.left, rect.top + rect.height * t),
  _BoxPortSide.right => Offset(rect.right, rect.top + rect.height * t),
};

Offset _planEdgeAnchor(Rect rect, Offset towards) {
  final c = rect.center;
  final dx = towards.dx - c.dx;
  final dy = towards.dy - c.dy;
  if (dx.abs() < 0.001 && dy.abs() < 0.001) return c;
  final sx = dx == 0 ? double.infinity : (rect.width / 2) / dx.abs();
  final sy = dy == 0 ? double.infinity : (rect.height / 2) / dy.abs();
  final t = math.min(sx, sy);
  return Offset(c.dx + dx * t, c.dy + dy * t);
}

class _PlanDetailProfile {
  const _PlanDetailProfile({
    required this.maxDisplayDepth,
    required this.leafWidth,
    required this.maxBadges,
    required this.maxDescriptionLines,
    required this.maxAttributes,
    required this.showMetadataLine,
    this.cardSizeMode = PlanCardSizeMode.comfortable,
    this.nodeCardSizes = const <String, PlanCardSizeMode>{},
  });

  final int maxDisplayDepth;
  final double leafWidth;
  final int maxBadges;
  final int maxDescriptionLines;
  final int maxAttributes;
  final bool showMetadataLine;
  final PlanCardSizeMode cardSizeMode;
  final Map<String, PlanCardSizeMode> nodeCardSizes;

  int get titleMaxLines => cardSizeMode.titleMaxLines;
  int get subtitleMaxLines => cardSizeMode.subtitleMaxLines;

  PlanCardSizeMode effectiveCardSizeFor(PlanNode node) {
    final ck = node.canonicalEntityKey;
    if (ck != null && nodeCardSizes.containsKey(ck)) {
      return nodeCardSizes[ck]!;
    }
    return cardSizeMode;
  }

  /// Calcule la largeur effective d'une carte feuille [node] selon [cardSizeMode]
  /// ou la taille personnalisée par nœud ([nodeCardSizes]).
  double leafWidthFor(PlanNode node) {
    final mode = effectiveCardSizeFor(node);
    switch (mode) {
      case PlanCardSizeMode.compact:
        return leafWidth;
      case PlanCardSizeMode.comfortable:
        return math.max(leafWidth, PlanCardSizeMode.comfortable.baseWidth);
      case PlanCardSizeMode.wide:
        return math.max(leafWidth, PlanCardSizeMode.wide.baseWidth);
      case PlanCardSizeMode.autoFit:
        // Estime la largeur idéale pour éviter la coupure du titre & sous-titre
        // (icône + padding + bouton drill + badges d'état éventuels)
        final extraPills =
            (node.isProjectImpacted ? 52.0 : 0.0) +
            (node.hopDistance != null ? 48.0 : 0.0) +
            (node.children.isNotEmpty ? 30.0 : 0.0);
        final titleNeeded = node.title.trim().length * 7.6 + 96.0 + extraPills;
        final subtitleNeeded =
            node.subtitle.trim().length * 6.4 +
            node.kind.shortLabel.length * 6.4 +
            96.0;
        final target = math.max(titleNeeded, subtitleNeeded);
        return target.clamp(math.max(leafWidth, 264.0), 460.0);
    }
  }

  factory _PlanDetailProfile.from({
    required PlanZoomDepth zoomDepth,
    required int focusDepth,
    double zoomScale = 1.0,
    PlanCardSizeMode cardSizeMode = PlanCardSizeMode.comfortable,
    Map<String, PlanCardSizeMode> nodeCardSizes =
        const <String, PlanCardSizeMode>{},
  }) {
    final visualDepthBonus = zoomScale >= 2.10
        ? 2
        : (zoomScale >= 1.55 ? 1 : 0);
    final effectiveDepth = PlanZoomDepth.fromDepth(
      zoomDepth.depth + visualDepthBonus,
    );
    final base = _forDepth(effectiveDepth, focusDepth: focusDepth);
    final baseDesc = zoomScale >= 1.15
        ? math.max(base.maxDescriptionLines, 2)
        : base.maxDescriptionLines;
    final adjustedDesc = baseDesc > 0
        ? baseDesc + cardSizeMode.descriptionBonusLines
        : 0;
    return _PlanDetailProfile(
      maxDisplayDepth: base.maxDisplayDepth,
      leafWidth: base.leafWidth,
      maxBadges: base.maxBadges,
      maxDescriptionLines: adjustedDesc,
      maxAttributes: zoomScale >= 1.15
          ? math.max(base.maxAttributes, 4)
          : base.maxAttributes,
      showMetadataLine: base.showMetadataLine,
      cardSizeMode: cardSizeMode,
      nodeCardSizes: nodeCardSizes,
    );
  }

  static _PlanDetailProfile _forDepth(
    PlanZoomDepth zoomDepth, {
    required int focusDepth,
  }) {
    final depth = zoomDepth.depth;
    final showDeepAttrs = focusDepth >= 3;
    return switch (zoomDepth) {
      PlanZoomDepth.l1DomainsCapabilities => _PlanDetailProfile(
        maxDisplayDepth: depth,
        leafWidth: 248.0,
        maxBadges: 2,
        maxDescriptionLines: 0,
        maxAttributes: showDeepAttrs ? 4 : 0,
        showMetadataLine: false,
      ),
      PlanZoomDepth.l2BoundedContexts => _PlanDetailProfile(
        maxDisplayDepth: depth,
        leafWidth: 248.0,
        maxBadges: 3,
        maxDescriptionLines: 0,
        maxAttributes: showDeepAttrs ? 4 : 0,
        showMetadataLine: false,
      ),
      PlanZoomDepth.l3Applications => _PlanDetailProfile(
        maxDisplayDepth: depth,
        leafWidth: 248.0,
        maxBadges: 3,
        maxDescriptionLines: 0,
        maxAttributes: showDeepAttrs ? 4 : 0,
        showMetadataLine: false,
      ),
      PlanZoomDepth.l4ServicesApis => const _PlanDetailProfile(
        maxDisplayDepth: 4,
        leafWidth: 256.0,
        maxBadges: 3,
        maxDescriptionLines: 2,
        maxAttributes: 4,
        showMetadataLine: false,
      ),
      PlanZoomDepth.l5ComponentsAggregates => const _PlanDetailProfile(
        maxDisplayDepth: 5,
        leafWidth: 264.0,
        maxBadges: 4,
        maxDescriptionLines: 2,
        maxAttributes: 5,
        showMetadataLine: true,
      ),
      PlanZoomDepth.l6DetailedSpecs => const _PlanDetailProfile(
        maxDisplayDepth: 6,
        leafWidth: 292.0,
        maxBadges: 6,
        maxDescriptionLines: 3,
        maxAttributes: 8,
        showMetadataLine: true,
      ),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is _PlanDetailProfile &&
      other.maxDisplayDepth == maxDisplayDepth &&
      other.leafWidth == leafWidth &&
      other.maxBadges == maxBadges &&
      other.maxDescriptionLines == maxDescriptionLines &&
      other.maxAttributes == maxAttributes &&
      other.showMetadataLine == showMetadataLine &&
      other.cardSizeMode == cardSizeMode &&
      mapEquals(other.nodeCardSizes, nodeCardSizes);

  @override
  int get hashCode => Object.hash(
    maxDisplayDepth,
    leafWidth,
    maxBadges,
    maxDescriptionLines,
    maxAttributes,
    showMetadataLine,
    cardSizeMode,
    Object.hashAllUnordered([
      for (final e in nodeCardSizes.entries) Object.hash(e.key, e.value),
    ]),
  );
}

class _PlanNodeHoverAdapter extends StatefulWidget {
  const _PlanNodeHoverAdapter({
    required this.nodeId,
    required this.hoveredNodeNotifier,
    required this.builder,
  });

  final String nodeId;
  final ValueListenable<String?> hoveredNodeNotifier;
  final Widget Function(BuildContext context, bool isHovered) builder;

  @override
  State<_PlanNodeHoverAdapter> createState() => _PlanNodeHoverAdapterState();
}

class _PlanNodeHoverAdapterState extends State<_PlanNodeHoverAdapter> {
  late bool _isHovered;

  @override
  void initState() {
    super.initState();
    _isHovered = widget.hoveredNodeNotifier.value == widget.nodeId;
    widget.hoveredNodeNotifier.addListener(_onHoverChanged);
  }

  @override
  void didUpdateWidget(covariant _PlanNodeHoverAdapter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hoveredNodeNotifier != widget.hoveredNodeNotifier) {
      oldWidget.hoveredNodeNotifier.removeListener(_onHoverChanged);
      widget.hoveredNodeNotifier.addListener(_onHoverChanged);
    }
    final next = widget.hoveredNodeNotifier.value == widget.nodeId;
    if (next != _isHovered) {
      _isHovered = next;
    }
  }

  @override
  void dispose() {
    widget.hoveredNodeNotifier.removeListener(_onHoverChanged);
    super.dispose();
  }

  void _onHoverChanged() {
    final next = widget.hoveredNodeNotifier.value == widget.nodeId;
    if (next != _isHovered && mounted) {
      setState(() => _isHovered = next);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _isHovered);
}

class _PlanDensityBanner extends StatelessWidget {
  const _PlanDensityBanner({
    required this.visibleNodeCount,
    required this.totalUnconstrainedNodes,
    required this.isBudgetLimited,
    required this.bypassLimits,
    required this.aggregatedEdgeCount,
    required this.edgePillsLimited,
    required this.focusEdgesOnly,
    required this.showFocusToggle,
    required this.isSimplifiedLod,
    required this.onToggleBypassLimits,
    required this.onToggleFocusEdges,
  });

  final int visibleNodeCount;
  final int totalUnconstrainedNodes;
  final bool isBudgetLimited;
  final bool bypassLimits;
  final int aggregatedEdgeCount;
  final bool edgePillsLimited;
  final bool focusEdgesOnly;
  final bool showFocusToggle;
  final bool isSimplifiedLod;
  final VoidCallback onToggleBypassLimits;
  final VoidCallback onToggleFocusEdges;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final parts = <String>[];
    if (isBudgetLimited) {
      parts.add('$visibleNodeCount / $totalUnconstrainedNodes boîtes');
    } else if (bypassLimits) {
      parts.add('Mode complet ($visibleNodeCount boîtes)');
    } else {
      parts.add('$visibleNodeCount boîtes');
    }
    if (aggregatedEdgeCount > 0) {
      parts.add('faisceaux regroupés');
    }
    if (edgePillsLimited) {
      parts.add('pastilles au focus');
    }
    if (isSimplifiedLod) {
      parts.add('rendu allégé');
    }

    return Material(
      key: const ValueKey('plan-canvas-budget-banner'),
      color: colors.surfaceContainerHigh.withValues(alpha: 0.94),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isBudgetLimited || edgePillsLimited
                  ? Icons.speed_rounded
                  : Icons.tune_rounded,
              size: 14,
              color: isBudgetLimited || edgePillsLimited
                  ? colors.primary
                  : colors.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              parts.join(' · '),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
            if (showFocusToggle) ...[
              const SizedBox(width: 8),
              InkWell(
                key: const ValueKey('plan-canvas-focus-edges-btn'),
                onTap: onToggleFocusEdges,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: focusEdgesOnly
                        ? colors.primaryContainer
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    focusEdgesOnly ? 'Tous les flux' : 'Focus flux',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: focusEdgesOnly
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
            if (isBudgetLimited || bypassLimits || edgePillsLimited) ...[
              const SizedBox(width: 8),
              InkWell(
                key: const ValueKey('plan-canvas-toggle-limits-btn'),
                onTap: onToggleBypassLimits,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    bypassLimits ? 'Optimiser' : 'Tout afficher',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanDollCard extends StatelessWidget {
  const _PlanDollCard({
    required this.node,
    required this.isContainer,
    required this.isFocusRoot,
    required this.isSelected,
    required this.isHovered,
    required this.flowSteps,
    required this.isDimmed,
    required this.detailProfile,
    required this.onTap,
    this.hubRailSide,
    this.isOverflowCard = false,
    this.isPinned = false,
    this.colorMode = PlanColorMode.strategicDdd,
    this.connectionCount = 0,
    this.hiddenNeighborCount = 0,
    this.simplifiedLod = false,
    this.tooltipPlacement,
    this.onDrillDown,
    this.onSecondaryTapUp,
    this.onExpandNeighbors,
  });

  final PlanNode node;
  final bool isContainer;
  final bool isFocusRoot;
  final bool isSelected;
  final bool isHovered;
  final PlanHubRailSide? hubRailSide;
  final bool isOverflowCard;
  final bool isPinned;
  final PlanColorMode colorMode;
  final int connectionCount;
  final int hiddenNeighborCount;
  final bool simplifiedLod;
  final List<PlanFlowStep> flowSteps;
  final bool isDimmed;
  final _PlanDetailProfile detailProfile;
  final PlanTooltipPlacement? tooltipPlacement;
  final VoidCallback onTap;
  final VoidCallback? onDrillDown;
  final GestureTapUpCallback? onSecondaryTapUp;
  final VoidCallback? onExpandNeighbors;

  static String metadataLineFor(PlanNode node) {
    final parts = <String>[];
    final subLower = node.subtitle.toLowerCase();
    final owner = node.ownerTeam.trim();
    if (owner.isNotEmpty && !subLower.contains(owner.toLowerCase())) {
      parts.add(owner);
    }
    final tech = node.protocolOrTech.trim();
    if (tech.isNotEmpty && !subLower.contains(tech.toLowerCase())) {
      parts.add(tech);
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = isOverflowCard
        ? colors.primary
        : planNodeAccentColor(
            node,
            colors,
            colorMode: colorMode,
            connectionCount: connectionCount,
          );
    final hasFlowStep = flowSteps.isNotEmpty;
    final isPivot = node.hopDistance == 0;

    final borderColor = isSelected || isPivot
        ? colors.primary
        : (hasFlowStep
              ? colors.tertiary
              : (isHovered
                    ? accent
                    : (isContainer
                          ? accent.withValues(alpha: 0.55)
                          : accent.withValues(alpha: 0.45))));
    final borderWidth = isSelected || hasFlowStep || isPivot
        ? 2.2
        : (isHovered ? 1.9 : 1.25);

    final bgColor = isOverflowCard
        ? colors.primaryContainer.withValues(alpha: 0.35)
        : (isContainer
              ? Color.alphaBlend(
                  accent.withValues(alpha: isFocusRoot ? 0.03 : 0.06),
                  colors.surfaceContainerLow,
                )
              : Color.alphaBlend(
                  accent.withValues(alpha: 0.08),
                  colors.surface,
                ));

    Widget wrapWithNodeTooltip(Widget child) => SpecForgeTooltip(
      key: ValueKey('plan-node-tooltip-${node.id}'),
      title: node.title,
      message: planNodeTooltipMessage(node, flowSteps: flowSteps),
      icon: isOverflowCard ? Icons.unfold_more_rounded : planNodeIcon(node.kind),
      accentColor: accent,
      maxWidth: 420,
      preferBelow: tooltipPlacement?.preferBelow,
      verticalOffset: tooltipPlacement?.verticalOffset,
      waitDuration:
          tooltipPlacement?.waitDuration ?? const Duration(milliseconds: 250),
      child: child,
    );

    // Style dédié « Rail Transverse (Bus) » (horizontal Haut/Bas ou vertical Gauche/Droite)
    final railSide = hubRailSide;
    if (railSide != null && !isContainer) {
      final Widget railContent;
      if (railSide.isVertical) {
        railContent = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          child: Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(Icons.hub_outlined, size: 16, color: accent),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Center(
                  child: RotatedBox(
                    quarterTurns: railSide == PlanHubRailSide.left ? 3 : 1,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(
                              node.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _MiniTag(text: railSide.badgeLabel, color: accent),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (connectionCount > 0) ...[
                const SizedBox(height: 8),
                _MiniTag(text: '$connectionCount', color: colors.primary),
              ],
            ],
          ),
        );
      } else {
        railContent = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(Icons.hub_outlined, size: 16, color: accent),
              ),
              const SizedBox(width: 10),
              Text(
                node.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              _MiniTag(
                text: '${railSide.badgeLabel} · Bus',
                color: accent,
              ),
              if (node.subtitle.isNotEmpty) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    node.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (connectionCount > 0)
                _MiniTag(
                  text: '$connectionCount connexions',
                  color: colors.primary,
                ),
            ],
          ),
        );
      }
      final railBody = InkWell(
        key: ValueKey('plan-node-${node.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: railContent,
      );
      final railMaterial = Material(
        key: ValueKey('plan-hub-rail-${node.id}'),
        color: Color.alphaBlend(
          accent.withValues(alpha: 0.12),
          colors.surfaceContainerHigh,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isSelected ? colors.primary : accent.withValues(alpha: 0.75),
            width: isSelected ? 2.4 : 1.8,
          ),
        ),
        elevation: isSelected ? 4 : 2,
        child: onSecondaryTapUp != null
            ? GestureDetector(
                behavior: HitTestBehavior.translucent,
                onSecondaryTapUp: onSecondaryTapUp,
                child: wrapWithNodeTooltip(railBody),
              )
            : wrapWithNodeTooltip(railBody),
      );
      return isDimmed ? Opacity(opacity: 0.34, child: railMaterial) : railMaterial;
    }

    // Mode LOD allégé (fort dézoom ou canevas très dense) : évite Material/InkWell/badges
    if (simplifiedLod && !isContainer) {
      final lodCard = GestureDetector(
        key: ValueKey('plan-node-${node.id}'),
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(
                  isOverflowCard
                      ? Icons.unfold_more_rounded
                      : planNodeIcon(node.kind),
                  size: 14,
                  color: accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    node.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                if (hasFlowStep) ...[
                  const SizedBox(width: 4),
                  Text(
                    flowSteps.map((s) => '#${s.stepNumber}').join(' '),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: colors.tertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
      final withTooltip = wrapWithNodeTooltip(lodCard);
      return isDimmed ? Opacity(opacity: 0.34, child: withTooltip) : withTooltip;
    }

    Widget buildDrillDownButton() => Tooltip(
      message: 'Zoomer dans « ${node.title} »',
      child: IconButton(
        key: ValueKey('plan-drill-${node.id}'),
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 26, height: 26),
        iconSize: 16,
        onPressed: onDrillDown,
        icon: Icon(Icons.zoom_in_rounded, color: colors.primary),
      ),
    );

    final multiLineHeader = !isContainer && detailProfile.titleMaxLines > 1;
    final headerInfo = Row(
      crossAxisAlignment: multiLineHeader
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            isOverflowCard
                ? Icons.unfold_more_rounded
                : planNodeIcon(node.kind),
            size: 14,
            color: accent,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (multiLineHeader) ...[
                Text(
                  node.title,
                  maxLines: detailProfile.titleMaxLines,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    height: 1.22,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isOverflowCard) ...[
                      _MiniTag(text: node.kind.shortLabel, color: accent),
                      const SizedBox(width: 6),
                    ],
                    if (node.subtitle.isNotEmpty)
                      Expanded(
                        child: Text(
                          node.subtitle,
                          maxLines: detailProfile.subtitleMaxLines,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            height: 1.25,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ] else ...[
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        node.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: isContainer ? 13 : 12.5,
                        ),
                      ),
                    ),
                    if (!isOverflowCard) ...[
                      const SizedBox(width: 6),
                      _MiniTag(text: node.kind.shortLabel, color: accent),
                    ],
                  ],
                ),
                if (node.subtitle.isNotEmpty)
                  Text(
                    node.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (isPinned) ...[
          const SizedBox(width: 4),
          Icon(Icons.push_pin_rounded, size: 13, color: colors.tertiary),
        ],
        if (node.isProjectImpacted && !isOverflowCard) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.amber.shade700.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Colors.amber.shade700.withValues(alpha: 0.6),
              ),
            ),
            child: Text(
              'Projet',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: Colors.amber.shade800,
              ),
            ),
          ),
        ],
        if (node.hopDistance != null && !isOverflowCard) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: isPivot
                  ? colors.primary
                  : (node.hopDistance! < 0
                        ? colors.surfaceContainerHighest
                        : colors.secondaryContainer),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              isPivot
                  ? 'Pivot'
                  : (node.hopDistance! < 0
                        ? 'Voisin'
                        : 'N+${node.hopDistance}'),
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: isPivot
                    ? colors.onPrimary
                    : (node.hopDistance! < 0
                          ? colors.onSurfaceVariant
                          : colors.onSecondaryContainer),
              ),
            ),
          ),
        ],
        if (hiddenNeighborCount > 0 &&
            onExpandNeighbors != null &&
            (isHovered || isSelected)) ...[
          const SizedBox(width: 4),
          Tooltip(
            message:
                'Déplier +$hiddenNeighborCount voisin${hiddenNeighborCount > 1 ? 's' : ''} masqué${hiddenNeighborCount > 1 ? 's' : ''}',
            child: InkWell(
              key: ValueKey('plan-expand-neighbors-${node.id}'),
              onTap: onExpandNeighbors,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.6),
                  ),
                ),
                child: Text(
                  '+$hiddenNeighborCount',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ],
        if (hasFlowStep) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.tertiary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              flowSteps.map((s) => '#${s.stepNumber}').join(' '),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: colors.onTertiary,
              ),
            ),
          ),
        ],
      ],
    );

    final inkWell = InkWell(
      key: ValueKey('plan-node-${node.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(isContainer ? 14 : 10),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          isContainer ? 9 : 10,
          10,
          isContainer ? 8 : 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: isContainer
                      ? wrapWithNodeTooltip(headerInfo)
                      : headerInfo,
                ),
                if (onDrillDown != null) ...[
                  const SizedBox(width: 2),
                  if (isContainer)
                    buildDrillDownButton()
                  else
                    const SizedBox(width: 26, height: 26),
                ],
              ],
            ),

            if (!isContainer)
              Expanded(
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (detailProfile.showMetadataLine &&
                            metadataLineFor(node).isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            metadataLineFor(node),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: colors.primary,
                            ),
                          ),
                        ],
                        if (node.badges.isNotEmpty &&
                            detailProfile.maxBadges > 0) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              for (final b in node.badges.take(
                                detailProfile.maxBadges,
                              ))
                                _MiniTag(text: b, color: colors.secondary),
                            ],
                          ),
                        ],
                        if (detailProfile.maxDescriptionLines > 0 &&
                            node.description.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            node.description.trim(),
                            maxLines: detailProfile.maxDescriptionLines,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 10.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (detailProfile.maxAttributes > 0 &&
                            node.attributes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          for (final attr in node.attributes.take(
                            detailProfile.maxAttributes,
                          ))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                '• $attr',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 10.5,
                                  fontFamily: 'monospace',
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                        if (node.children.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest
                                  .withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.layers_outlined,
                                  size: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    _summarizeChildren(node),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall
                                        ?.copyWith(
                                          fontSize: 10.5,
                                          color: colors.onSurfaceVariant,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final Widget cardBody;
    if (isContainer) {
      cardBody = inkWell;
    } else if (onDrillDown != null) {
      cardBody = Stack(
        children: [
          Positioned.fill(child: wrapWithNodeTooltip(inkWell)),
          Positioned(
            top: node.subtitle.isNotEmpty ? 14 : 10,
            right: 10,
            child: buildDrillDownButton(),
          ),
        ],
      );
    } else {
      cardBody = wrapWithNodeTooltip(inkWell);
    }

    final material = Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isContainer ? 14 : 10),
        side: BorderSide(color: borderColor, width: borderWidth),
      ),
      elevation: isSelected || isPivot ? 4 : (isContainer ? 0 : 1),
      child: onSecondaryTapUp != null
          ? GestureDetector(
              behavior: HitTestBehavior.translucent,
              onSecondaryTapUp: onSecondaryTapUp,
              child: cardBody,
            )
          : cardBody,
    );

    return isDimmed ? Opacity(opacity: 0.34, child: material) : material;
  }

  static String _summarizeChildren(PlanNode node) {
    final counts = node.countDescendantsByKind();
    if (counts.isEmpty) return '${node.children.length} élément(s)';
    final parts = <String>[];
    for (final entry in counts.entries.take(3)) {
      parts.add('${entry.value} ${entry.key.shortLabel}');
    }
    return parts.join(' · ');
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _LayoutBox {
  const _LayoutBox({
    required this.node,
    required this.rect,
    required this.isExpandedContainer,
  });

  final PlanNode node;
  final Rect rect;
  final bool isExpandedContainer;
}

class _PlanLayoutResult {
  const _PlanLayoutResult({
    required this.canvasSize,
    required this.orderedBoxes,
    required this.nodeRects,
    this.laneBackdrops = const <PlanLaneBackdrop>[],
    this.hubRailNodeIds = const <String>{},
    this.hubRailSidesByNodeId = const <String, PlanHubRailSide>{},
    this.dummyWaypointsByPair = const <String, List<Offset>>{},
    this.overflowCardToParentId = const <String, String>{},
    this.totalUnconstrainedNodes = 0,
    this.collapsedByBudgetCount = 0,
    this.truncatedSiblingCount = 0,
  });

  final Size canvasSize;
  final List<_LayoutBox> orderedBoxes;
  final Map<String, Rect> nodeRects;
  final List<PlanLaneBackdrop> laneBackdrops;
  final Set<String> hubRailNodeIds;
  final Map<String, PlanHubRailSide> hubRailSidesByNodeId;
  final Map<String, List<Offset>> dummyWaypointsByPair;
  final Map<String, String> overflowCardToParentId;
  final int totalUnconstrainedNodes;
  final int collapsedByBudgetCount;
  final int truncatedSiblingCount;

  bool get isBudgetLimited =>
      collapsedByBudgetCount > 0 || truncatedSiblingCount > 0;
}

class _MeasuredSubtree {
  const _MeasuredSubtree({
    required this.node,
    required this.size,
    required this.isExpandedContainer,
    required this.childOffsets,
    required this.children,
    this.laneBackdrops = const <PlanLaneBackdrop>[],
    this.hubRailNodeIds = const <String>{},
    this.hubRailSidesByNodeId = const <String, PlanHubRailSide>{},
    this.dummyWaypointsByPair = const <String, List<Offset>>{},
  });

  final PlanNode node;
  final Size size;
  final bool isExpandedContainer;
  final List<Offset> childOffsets;
  final List<_MeasuredSubtree> children;
  final List<PlanLaneBackdrop> laneBackdrops;
  final Set<String> hubRailNodeIds;
  final Map<String, PlanHubRailSide> hubRailSidesByNodeId;
  final Map<String, List<Offset>> dummyWaypointsByPair;
}

class _PlanLayoutEngine {
  static const double _margin = 36.0;
  static const double _gap = 18.0;
  static const double _headerHeight = 56.0;
  static const double _padSide = 16.0;
  static const double _padBottom = 16.0;
  static const String _overflowPrefix = '__plan_overflow__';

  static _PlanLayoutResult compute({
    required PlanNode root,
    required int maxDisplayDepth,
    required _PlanDetailProfile profile,
    List<PlanEdge> edges = const <PlanEdge>[],
    List<PlanEdge> allEdgesForPriority = const <PlanEdge>[],
    PlanFlowOverlay? activeFlow,
    bool autoLayout = true,
    PlanLayoutPlan? layoutPlan,
    String? selectedNodeId,
    int? maxVisibleNodes,
    int? maxDirectChildren,
    Set<String> expandedOverflowContainers = const <String>{},
  }) {
    final totalUnconstrained = _countUnconstrained(root, maxDisplayDepth);
    final priorityEdges = allEdgesForPriority.isNotEmpty
        ? allEdgesForPriority
        : edges;
    final edgeDegree = <String, int>{};
    for (final e in priorityEdges) {
      edgeDegree[e.sourceNodeId] = (edgeDegree[e.sourceNodeId] ?? 0) + 1;
      edgeDegree[e.targetNodeId] = (edgeDegree[e.targetNodeId] ?? 0) + 1;
    }
    final flowNodeIds = <String>{
      if (activeFlow != null)
        for (final step in activeFlow.steps) step.nodeId,
    };

    // Pré-indexe les ancêtres des nœuds prioritaires (sélection & parcours)
    final priorityAncestorIds = <String>{};
    bool markPriorityAncestors(PlanNode current) {
      var hit =
          current.id == selectedNodeId || flowNodeIds.contains(current.id);
      for (final child in current.children) {
        if (markPriorityAncestors(child)) {
          hit = true;
        }
      }
      if (hit) priorityAncestorIds.add(current.id);
      return hit;
    }

    if (selectedNodeId != null || flowNodeIds.isNotEmpty) {
      markPriorityAncestors(root);
    }

    final effectiveChildrenCache = <String, List<PlanNode>>{};
    final overflowCardToParentId = <String, String>{};
    var truncatedSiblingCount = 0;

    List<PlanNode> effectiveChildrenOf(PlanNode parent) {
      return effectiveChildrenCache.putIfAbsent(parent.id, () {
        if (maxDirectChildren == null ||
            parent.children.length <= maxDirectChildren ||
            expandedOverflowContainers.contains(parent.id)) {
          return parent.children;
        }
        final scored = <({PlanNode node, int originalIndex, int score})>[];
        for (var i = 0; i < parent.children.length; i++) {
          final child = parent.children[i];
          var score = 0;
          if (child.id == selectedNodeId ||
              priorityAncestorIds.contains(child.id)) {
            score += 10000;
          }
          if (flowNodeIds.contains(child.id)) {
            score += 5000;
          }
          score += (edgeDegree[child.id] ?? 0) * 10;
          scored.add((node: child, originalIndex: i, score: score));
        }
        scored.sort((a, b) {
          final cmp = b.score.compareTo(a.score);
          return cmp != 0 ? cmp : a.originalIndex.compareTo(b.originalIndex);
        });
        final kept = scored.take(maxDirectChildren).toList()
          ..sort((a, b) => a.originalIndex.compareTo(b.originalIndex));
        final hidden = scored.skip(maxDirectChildren).map((s) => s.node).toList();
        truncatedSiblingCount += hidden.length;

        final overflowId = '$_overflowPrefix${parent.id}';
        overflowCardToParentId[overflowId] = parent.id;
        final previewNames = hidden
            .take(10)
            .map((n) => '• ${n.title}')
            .join('\n');
        final extraSuffix = hidden.length > 10
            ? '\n… (+${hidden.length - 10})'
            : '';
        final overflowNode = PlanNode(
          id: overflowId,
          kind: parent.children.first.kind,
          title: '+${hidden.length} autre${hidden.length > 1 ? 's' : ''}',
          subtitle: 'Dans « ${parent.title} » · Cliquer pour afficher',
          description: '$previewNames$extraSuffix',
          depth: parent.depth + 1,
          isVirtual: true,
        );
        return <PlanNode>[for (final k in kept) k.node, overflowNode];
      });
    }

    // Planification d'expansion sous budget maxVisibleNodes (BFS prioritaire)
    Set<String>? allowedExpandedIds;
    var collapsedByBudgetCount = 0;

    if (maxVisibleNodes != null && totalUnconstrained > maxVisibleNodes) {
      allowedExpandedIds = <String>{};
      var visibleCount = 1;
      var currentLayer = <PlanNode>[];
      if (root.children.isNotEmpty && root.depth < maxDisplayDepth) {
        allowedExpandedIds.add(root.id);
        final rootChildren = effectiveChildrenOf(root);
        visibleCount += rootChildren.length;
        for (final c in rootChildren) {
          if (c.children.isNotEmpty && c.depth < maxDisplayDepth) {
            currentLayer.add(c);
          }
        }
      }

      while (currentLayer.isNotEmpty) {
        currentLayer.sort((a, b) {
          final pa = priorityAncestorIds.contains(a.id) ? 0 : 1;
          final pb = priorityAncestorIds.contains(b.id) ? 0 : 1;
          if (pa != pb) return pa.compareTo(pb);
          return a.children.length.compareTo(b.children.length);
        });
        final nextLayer = <PlanNode>[];
        for (final container in currentLayer) {
          final effChildren = effectiveChildrenOf(container);
          if (visibleCount + effChildren.length <= maxVisibleNodes) {
            allowedExpandedIds.add(container.id);
            visibleCount += effChildren.length;
            for (final child in effChildren) {
              if (child.children.isNotEmpty && child.depth < maxDisplayDepth) {
                nextLayer.add(child);
              }
            }
          } else {
            collapsedByBudgetCount +=
                _countUnconstrained(container, maxDisplayDepth) - 1;
          }
        }
        currentLayer = nextLayer;
      }
    }

    final effectivePlan = layoutPlan ?? PlanLayoutPlan.empty;
    final measured = _measure(
      root,
      maxDisplayDepth: maxDisplayDepth,
      profile: profile,
      edges: edges,
      activeFlow: activeFlow,
      autoLayout: autoLayout,
      rootLayoutPlan: effectivePlan,
      isRootCall: true,
      allowedExpandedIds: allowedExpandedIds,
      effectiveChildrenOf: effectiveChildrenOf,
    );

    final orderedBoxes = <_LayoutBox>[];
    final nodeRects = <String, Rect>{};
    final allBackdrops = <PlanLaneBackdrop>[];
    final allHubRails = <String>{};
    final allHubRailSides = <String, PlanHubRailSide>{};
    final allDummyWps = <String, List<Offset>>{};

    void place(_MeasuredSubtree item, Offset origin) {
      final rect = Rect.fromLTWH(
        origin.dx,
        origin.dy,
        item.size.width,
        item.size.height,
      );
      orderedBoxes.add(
        _LayoutBox(
          node: item.node,
          rect: rect,
          isExpandedContainer: item.isExpandedContainer,
        ),
      );
      nodeRects[item.node.id] = rect;
      allHubRails.addAll(item.hubRailNodeIds);
      allHubRailSides.addAll(item.hubRailSidesByNodeId);
      for (final b in item.laneBackdrops) {
        allBackdrops.add(
          PlanLaneBackdrop(title: b.title, rect: b.rect.shift(origin)),
        );
      }
      for (final e in item.dummyWaypointsByPair.entries) {
        allDummyWps[e.key] = [for (final p in e.value) p + origin];
      }
      for (var i = 0; i < item.children.length; i++) {
        place(item.children[i], origin + item.childOffsets[i]);
      }
    }

    place(measured, const Offset(_margin, _margin));
    final canvasSize = Size(
      math.max(920, measured.size.width + _margin * 2),
      math.max(620, measured.size.height + _margin * 2),
    );
    return _PlanLayoutResult(
      canvasSize: canvasSize,
      orderedBoxes: orderedBoxes,
      nodeRects: nodeRects,
      laneBackdrops: allBackdrops,
      hubRailNodeIds: allHubRails,
      hubRailSidesByNodeId: allHubRailSides,
      dummyWaypointsByPair: allDummyWps,
      overflowCardToParentId: overflowCardToParentId,
      totalUnconstrainedNodes: totalUnconstrained,
      collapsedByBudgetCount: collapsedByBudgetCount,
      truncatedSiblingCount: truncatedSiblingCount,
    );
  }

  static int _countUnconstrained(PlanNode node, int maxDisplayDepth) {
    var count = 1;
    if (node.children.isNotEmpty && node.depth < maxDisplayDepth) {
      for (final child in node.children) {
        count += _countUnconstrained(child, maxDisplayDepth);
      }
    }
    return count;
  }

  static _MeasuredSubtree _measure(
    PlanNode node, {
    required int maxDisplayDepth,
    required _PlanDetailProfile profile,
    required List<PlanEdge> edges,
    required PlanFlowOverlay? activeFlow,
    required bool autoLayout,
    required PlanLayoutPlan rootLayoutPlan,
    required bool isRootCall,
    required Set<String>? allowedExpandedIds,
    required List<PlanNode> Function(PlanNode) effectiveChildrenOf,
  }) {
    final expand =
        node.children.isNotEmpty &&
        node.depth < maxDisplayDepth &&
        (allowedExpandedIds == null || allowedExpandedIds.contains(node.id));
    if (!expand) {
      final w = profile.leafWidthFor(node);
      var h = 76.0;
      if (profile.titleMaxLines > 1) {
        final headerAvailW = math.max(
          90.0,
          w -
              76.0 -
              (node.children.isNotEmpty ? 28.0 : 0.0) -
              (node.isProjectImpacted ? 46.0 : 0.0) -
              (node.hopDistance != null ? 44.0 : 0.0),
        );
        final titleCharsPerLine = (headerAvailW / 7.2).floor().clamp(12, 64);
        final titleLines = (node.title.trim().length / titleCharsPerLine)
            .ceil()
            .clamp(1, profile.titleMaxLines);
        h += (titleLines - 1) * 17.0 + 4.0;
        if (node.subtitle.trim().isNotEmpty && profile.subtitleMaxLines > 1) {
          final subCharsPerLine = ((headerAvailW - 56.0) / 6.2)
              .floor()
              .clamp(10, 56);
          final subLines = (node.subtitle.trim().length / subCharsPerLine)
              .ceil()
              .clamp(1, profile.subtitleMaxLines);
          h += (subLines - 1) * 15.0;
        }
      }
      if (profile.showMetadataLine &&
          _PlanDollCard.metadataLineFor(node).isNotEmpty) {
        h += 22.0;
      }
      if (node.badges.isNotEmpty && profile.maxBadges > 0) {
        final shownBadges = node.badges.take(profile.maxBadges);
        final badgeChars = shownBadges.fold<int>(
          0,
          (s, b) => s + b.length + 3,
        );
        final charsPerRow = ((w - 24) / 7.5).floor().clamp(16, 64);
        final badgeRows = (badgeChars / charsPerRow).ceil().clamp(1, 3);
        h += 6.0 + badgeRows * 24.0;
      }
      if (profile.maxDescriptionLines > 0 &&
          node.description.trim().isNotEmpty) {
        final charsPerLine = ((w - 24) / 6.2).floor().clamp(24, 72);
        final estLines = (node.description.trim().length / charsPerLine)
            .ceil()
            .clamp(1, profile.maxDescriptionLines);
        h += 6.0 + estLines * 16.0;
      }
      if (profile.maxAttributes > 0 && node.attributes.isNotEmpty) {
        final attrCount = math.min(
          profile.maxAttributes,
          node.attributes.length,
        );
        h += 6.0 + attrCount * 18.0 + 4.0;
      }
      if (node.children.isNotEmpty) h += 34.0;
      return _MeasuredSubtree(
        node: node,
        size: Size(w, h),
        isExpandedContainer: false,
        childOffsets: const <Offset>[],
        children: const <_MeasuredSubtree>[],
      );
    }

    final effChildren = effectiveChildrenOf(node);
    final measuredChildren = <_MeasuredSubtree>[
      for (final child in effChildren)
        _measure(
          child,
          maxDisplayDepth: maxDisplayDepth,
          profile: profile,
          edges: edges,
          activeFlow: activeFlow,
          autoLayout: autoLayout,
          rootLayoutPlan: rootLayoutPlan,
          isRootCall: false,
          allowedExpandedIds: allowedExpandedIds,
          effectiveChildrenOf: effectiveChildrenOf,
        ),
    ];

    // Plan de mise en page personnalisé (algorithme alternatif, couloirs IA, Rails Hubs, orientation Gauche→Droite ou décalages manuels)
    if (isRootCall &&
        (rootLayoutPlan.algorithm != PlanLayoutAlgorithm.elkTala ||
            rootLayoutPlan.lanes.isNotEmpty ||
            rootLayoutPlan.allHubRailEntityKeys.isNotEmpty ||
            rootLayoutPlan.autoDetectHubRail ||
            rootLayoutPlan.manualOffsets.isNotEmpty ||
            rootLayoutPlan.orientation != PlanLayoutOrientation.topToBottom ||
            rootLayoutPlan.colGap != null ||
            rootLayoutPlan.rowGap != null)) {
      final planned = ArchitecturePlanAutoLayout.layoutWithPlan(
        children: [
          for (final mc in measuredChildren)
            PlanLayoutChildSpec(node: mc.node, size: mc.size),
        ],
        edges: edges,
        plan: rootLayoutPlan,
        activeFlow: activeFlow,
        padLeft: _padSide,
        headerHeight: _headerHeight,
      );
      final adjustedChildren = <_MeasuredSubtree>[
        for (var i = 0; i < measuredChildren.length; i++)
          planned.childSizeOverrides.containsKey(i)
              ? _MeasuredSubtree(
                  node: measuredChildren[i].node,
                  size: planned.childSizeOverrides[i]!,
                  isExpandedContainer: false,
                  childOffsets: const <Offset>[],
                  children: const <_MeasuredSubtree>[],
                )
              : measuredChildren[i],
      ];
      return _MeasuredSubtree(
        node: node,
        size: Size(
          math.max(264.0, planned.contentSize.width + _padSide * 2),
          _headerHeight + planned.contentSize.height + _padBottom,
        ),
        isExpandedContainer: true,
        childOffsets: planned.childOffsets,
        children: adjustedChildren,
        laneBackdrops: planned.laneBackdrops,
        hubRailNodeIds: planned.hubRailNodeIds,
        hubRailSidesByNodeId: planned.hubRailSidesByNodeId,
        dummyWaypointsByPair: planned.dummyWaypointsByPair,
      );
    }

    // Disposition orientée 3+ colonnes (Amont ← Pivot(s) → Aval) en mode Ego-Graph ou Chemin A→B
    final hasSignedColumns =
        measuredChildren.length >= 2 &&
        measuredChildren.any((mc) => mc.node.hopSignedColumn != null);
    if (hasSignedColumns) {
      final colBuckets = <int, List<int>>{};
      for (var i = 0; i < measuredChildren.length; i++) {
        final col = measuredChildren[i].node.hopSignedColumn ?? 0;
        colBuckets.putIfAbsent(col, () => <int>[]).add(i);
      }
      final sortedCols = colBuckets.keys.toList()..sort();
      const colGap = 72.0;
      const rowGap = 20.0;

      final colWidths = <int, double>{};
      final colHeights = <int, double>{};
      var maxColHeight = 0.0;
      for (final col in sortedCols) {
        final indices = colBuckets[col]!;
        var w = 0.0;
        var h = 0.0;
        for (var k = 0; k < indices.length; k++) {
          final sz = measuredChildren[indices[k]].size;
          w = math.max(w, sz.width);
          h += sz.height + (k > 0 ? rowGap : 0.0);
        }
        colWidths[col] = w;
        colHeights[col] = h;
        maxColHeight = math.max(maxColHeight, h);
      }

      final offsets = List<Offset>.filled(measuredChildren.length, Offset.zero);
      var x = _padSide;
      for (final col in sortedCols) {
        final indices = colBuckets[col]!;
        final colW = colWidths[col]!;
        final colH = colHeights[col]!;
        var y = _headerHeight + (maxColHeight - colH) / 2.0;
        for (final idx in indices) {
          final sz = measuredChildren[idx].size;
          offsets[idx] = Offset(x + (colW - sz.width) / 2.0, y);
          y += sz.height + rowGap;
        }
        x += colW + colGap;
      }

      final totalWidth = math.max(264.0, x - colGap + _padSide);
      final totalHeight = _headerHeight + maxColHeight + _padBottom;
      return _MeasuredSubtree(
        node: node,
        size: Size(totalWidth, totalHeight),
        isExpandedContainer: true,
        childOffsets: offsets,
        children: measuredChildren,
      );
    }

    if (autoLayout && (edges.isNotEmpty || activeFlow != null)) {
      final smart = ArchitecturePlanAutoLayout.layoutChildren(
        children: [
          for (final mc in measuredChildren)
            PlanLayoutChildSpec(node: mc.node, size: mc.size),
        ],
        edges: edges,
        activeFlow: activeFlow,
        padLeft: _padSide,
        headerHeight: _headerHeight,
      );
      return _MeasuredSubtree(
        node: node,
        size: Size(
          math.max(264.0, smart.contentSize.width + _padSide * 2),
          _headerHeight + smart.contentSize.height + _padBottom,
        ),
        isExpandedContainer: true,
        childOffsets: smart.childOffsets,
        children: measuredChildren,
      );
    }

    final count = measuredChildren.length;
    final cols = count <= 1 ? 1 : (count <= 4 ? 2 : (count <= 9 ? 3 : 4));

    final rowCount = (count / cols).ceil();
    final colWidths = List<double>.filled(cols, 0);
    final rowHeights = List<double>.filled(rowCount, 0);

    for (var i = 0; i < count; i++) {
      final col = i % cols;
      final row = i ~/ cols;
      colWidths[col] = math.max(colWidths[col], measuredChildren[i].size.width);
      rowHeights[row] = math.max(
        rowHeights[row],
        measuredChildren[i].size.height,
      );
    }

    final colXs = List<double>.filled(cols, _padSide);
    for (var c = 1; c < cols; c++) {
      colXs[c] = colXs[c - 1] + colWidths[c - 1] + _gap;
    }
    final rowYs = List<double>.filled(rowCount, _headerHeight);
    for (var r = 1; r < rowCount; r++) {
      rowYs[r] = rowYs[r - 1] + rowHeights[r - 1] + _gap;
    }

    final childOffsets = <Offset>[
      for (var i = 0; i < count; i++) Offset(colXs[i % cols], rowYs[i ~/ cols]),
    ];

    final contentWidth =
        colWidths.fold<double>(0, (s, w) => s + w) + (cols - 1) * _gap;
    final contentHeight =
        rowHeights.fold<double>(0, (s, h) => s + h) + (rowCount - 1) * _gap;

    return _MeasuredSubtree(
      node: node,
      size: Size(
        math.max(264.0, contentWidth + _padSide * 2),
        _headerHeight + contentHeight + _padBottom,
      ),
      isExpandedContainer: true,
      childOffsets: childOffsets,
      children: measuredChildren,
    );
  }
}

class _RenderedEdge {
  const _RenderedEdge({
    required this.edges,
    required this.srcNodeId,
    required this.dstNodeId,
    required this.pillLabel,
    required this.criticality,
    required this.isAsync,
    required this.isSymmetric,
    required this.start,
    required this.end,
    required this.arrowFrom,
    required this.labelCenter,
    required this.handlePosition,
    required this.handleKey,
    required this.hasManualHandle,
    required this.solidPath,
    required this.dashedPath,
    required this.bounds,
    this.junctionPoints = const <Offset>[],
  });

  factory _RenderedEdge.build({
    required List<PlanEdge> edges,
    required String srcNodeId,
    required String dstNodeId,
    required Offset start,
    required Offset end,
    required Offset arrowFrom,
    required Offset labelCenter,
    required Offset handlePosition,
    required String handleKey,
    required bool hasManualHandle,
    required Path solidPath,
    required List<Offset> boundPoints,
    List<Offset> junctionPoints = const <Offset>[],
  }) {
    final isAsync = edges.every((e) => e.isAsync);
    final isSymmetric = edges.every((e) => e.isSymmetric);
    final criticality = _highestCriticality(edges);
    final dashedPath = isAsync ? _buildDashedPath(solidPath) : null;

    var minX = start.dx;
    var maxX = start.dx;
    var minY = start.dy;
    var maxY = start.dy;
    for (final pt in boundPoints) {
      if (pt.dx < minX) minX = pt.dx;
      if (pt.dx > maxX) maxX = pt.dx;
      if (pt.dy < minY) minY = pt.dy;
      if (pt.dy > maxY) maxY = pt.dy;
    }

    return _RenderedEdge(
      edges: List<PlanEdge>.unmodifiable(edges),
      srcNodeId: srcNodeId,
      dstNodeId: dstNodeId,
      pillLabel: planAggregatedEdgeLabel(edges),
      criticality: criticality,
      isAsync: isAsync,
      isSymmetric: isSymmetric,
      start: start,
      end: end,
      arrowFrom: arrowFrom,
      labelCenter: labelCenter,
      handlePosition: handlePosition,
      handleKey: handleKey,
      hasManualHandle: hasManualHandle,
      solidPath: solidPath,
      dashedPath: dashedPath,
      bounds: Rect.fromLTRB(minX - 18.0, minY - 18.0, maxX + 18.0, maxY + 18.0),
      junctionPoints: List<Offset>.unmodifiable(junctionPoints),
    );
  }

  final List<PlanEdge> edges;
  final String srcNodeId;
  final String dstNodeId;
  final String pillLabel;
  final ContextDependencyCriticality criticality;
  final bool isAsync;
  final bool isSymmetric;
  final Offset start;
  final Offset end;
  final Offset arrowFrom;
  final Offset labelCenter;
  final Offset handlePosition;
  final String handleKey;
  final bool hasManualHandle;
  final Path solidPath;
  final Path? dashedPath;
  final Rect bounds;
  final List<Offset> junctionPoints;

  PlanEdge get edge => edges.first;
  bool get isAggregated => edges.length > 1;

  bool containsEdgeId(String? id) {
    if (id == null) return false;
    for (final e in edges) {
      if (e.id == id) return true;
    }
    return false;
  }

  static ContextDependencyCriticality _highestCriticality(
    List<PlanEdge> edges,
  ) {
    var best = edges.first.criticality;
    int rank(ContextDependencyCriticality c) => switch (c) {
      ContextDependencyCriticality.critical => 4,
      ContextDependencyCriticality.high => 3,
      ContextDependencyCriticality.medium => 2,
      ContextDependencyCriticality.low => 1,
    };
    for (var i = 1; i < edges.length; i++) {
      if (rank(edges[i].criticality) > rank(best)) {
        best = edges[i].criticality;
      }
    }
    return best;
  }

  static Path _buildDashedPath(Path source) {
    const dash = 7.0;
    const gap = 5.0;
    final out = Path();
    for (final metric in source.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + dash, metric.length);
        out.addPath(metric.extractPath(dist, next), Offset.zero);
        dist += dash + gap;
      }
    }
    return out;
  }
}

class _PlanGridBackgroundPainter extends CustomPainter {
  const _PlanGridBackgroundPainter({
    required this.dotColor,
    this.visibleSceneRect,
  });

  final Color dotColor;
  final Rect? visibleSceneRect;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 28.0;
    final minX = visibleSceneRect != null
        ? math.max(step, (visibleSceneRect!.left / step).floor() * step)
        : step;
    final maxX = visibleSceneRect != null
        ? math.min(size.width, visibleSceneRect!.right + step)
        : size.width;
    final minY = visibleSceneRect != null
        ? math.max(step, (visibleSceneRect!.top / step).floor() * step)
        : step;
    final maxY = visibleSceneRect != null
        ? math.min(size.height, visibleSceneRect!.bottom + step)
        : size.height;

    final points = <Offset>[];
    for (var x = minX; x < maxX; x += step) {
      for (var y = minY; y < maxY; y += step) {
        points.add(Offset(x, y));
      }
    }
    if (points.isEmpty) return;

    final paint = Paint()
      ..color = dotColor
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPoints(ui.PointMode.points, points, paint);
  }

  @override
  bool shouldRepaint(covariant _PlanGridBackgroundPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor ||
      oldDelegate.visibleSceneRect != visibleSceneRect;
}

class _PlanEdgesPainter extends CustomPainter {
  const _PlanEdgesPainter({
    required this.edges,
    required this.selectedEdgeId,
    required this.selectedNodeId,
    required this.dimUnfocusedEdges,
    required this.dimmedNodeIds,
    required this.activeFlow,
    required this.flowHighlightIds,
    required this.nodeRects,
    required this.visibleSceneRect,
    required this.graph,
    required this.focusRootId,
    required this.colors,
  });

  final List<_RenderedEdge> edges;
  final String? selectedEdgeId;
  final String? selectedNodeId;
  final bool dimUnfocusedEdges;
  final Set<String> dimmedNodeIds;
  final PlanFlowOverlay? activeFlow;
  final Set<String> flowHighlightIds;
  final Map<String, Rect> nodeRects;
  final Rect? visibleSceneRect;
  final ArchitecturePlanGraph graph;
  final String focusRootId;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    for (final item in edges) {
      if (visibleSceneRect != null &&
          !item.bounds.overlaps(visibleSceneRect!)) {
        continue;
      }
      final isSelected = item.containsEdgeId(selectedEdgeId);
      final isFocused =
          isSelected ||
          (selectedNodeId != null &&
              (item.srcNodeId == selectedNodeId ||
                  item.dstNodeId == selectedNodeId)) ||
          (activeFlow != null &&
              flowHighlightIds.contains(item.srcNodeId) &&
              flowHighlightIds.contains(item.dstNodeId));
      final endpointDimmed =
          dimmedNodeIds.contains(item.srcNodeId) ||
          dimmedNodeIds.contains(item.dstNodeId);
      final isDimmedEdge =
          !isSelected &&
          ((dimUnfocusedEdges && !isFocused) || endpointDimmed);

      final baseColor = isSelected
          ? colors.primary
          : criticalityColor(item.criticality, colors);
      final alpha = isSelected ? 0.95 : (isDimmedEdge ? 0.14 : 0.65);
      final strokeWidth = isSelected
          ? 2.4
          : (item.isAggregated ? 2.1 : 1.5);
      final paint = Paint()
        ..color = baseColor.withValues(alpha: alpha)
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke;

      canvas.drawPath(item.dashedPath ?? item.solidPath, paint);

      // Points de jonction du tronc commun en peigne à 90°
      if (item.junctionPoints.isNotEmpty) {
        final dotPaint = Paint()
          ..color = baseColor.withValues(alpha: isDimmedEdge ? 0.25 : 0.85)
          ..style = PaintingStyle.fill;
        for (final jp in item.junctionPoints) {
          canvas.drawCircle(jp, 3.2, dotPaint);
        }
      }

      if (!item.isSymmetric) {
        _drawArrowHead(
          canvas,
          item.arrowFrom,
          item.end,
          baseColor.withValues(alpha: isDimmedEdge ? 0.22 : 1.0),
        );
      }
    }

    if (activeFlow != null && activeFlow!.steps.length >= 2) {
      final flowPaint = Paint()
        ..color = colors.tertiary
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke;
      final visibleIds = nodeRects.keys.toSet();
      for (var i = 0; i < activeFlow!.steps.length - 1; i++) {
        final aId = graph.resolveVisibleEndpoint(
          activeFlow!.steps[i].nodeId,
          visibleIds,
          stopAtRootId: focusRootId,
        );
        final bId = graph.resolveVisibleEndpoint(
          activeFlow!.steps[i + 1].nodeId,
          visibleIds,
          stopAtRootId: focusRootId,
        );
        if (aId == null || bId == null || aId == bId) continue;
        final rA = nodeRects[aId];
        final rB = nodeRects[bId];
        if (rA == null || rB == null) continue;
        final start = _planEdgeAnchor(rA, rB.center);
        final end = _planEdgeAnchor(rB, rA.center);
        final ctrl = Offset(
          (start.dx + end.dx) / 2,
          (start.dy + end.dy) / 2 - 28,
        );
        final path = Path()
          ..moveTo(start.dx, start.dy)
          ..quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);
        canvas.drawPath(path, flowPaint);
        _drawArrowHead(canvas, ctrl, end, colors.tertiary);
      }
    }
  }

  static void _drawArrowHead(
    Canvas canvas,
    Offset from,
    Offset tip,
    Color color,
  ) {
    final angle = math.atan2(tip.dy - from.dy, tip.dx - from.dx);
    const arrowLen = 9.0;
    const spread = 0.45;
    final p1 = Offset(
      tip.dx - arrowLen * math.cos(angle - spread),
      tip.dy - arrowLen * math.sin(angle - spread),
    );
    final p2 = Offset(
      tip.dx - arrowLen * math.cos(angle + spread),
      tip.dy - arrowLen * math.sin(angle + spread),
    );
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _PlanEdgesPainter oldDelegate) =>
      oldDelegate.edges != edges ||
      oldDelegate.selectedEdgeId != selectedEdgeId ||
      oldDelegate.selectedNodeId != selectedNodeId ||
      oldDelegate.dimUnfocusedEdges != dimUnfocusedEdges ||
      oldDelegate.dimmedNodeIds != dimmedNodeIds ||
      oldDelegate.activeFlow != activeFlow ||
      oldDelegate.nodeRects != nodeRects ||
      oldDelegate.visibleSceneRect != visibleSceneRect;
}

class _PlanColorLegendChip extends StatelessWidget {
  const _PlanColorLegendChip({required this.colorMode});

  final PlanColorMode colorMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final entries = switch (colorMode) {
      PlanColorMode.couplingHeatmap => <(Color, String)>[
        (Colors.green.shade600, '0–1 flux'),
        (Colors.blue.shade600, '2–3'),
        (Colors.amber.shade700, '4–6'),
        (Colors.red.shade600, '7+ (Hub)'),
      ],
      PlanColorMode.maturity => <(Color, String)>[
        (Colors.blue.shade600, 'Cible'),
        (Colors.green.shade600, 'Existante'),
        (Colors.amber.shade700, 'En évolution'),
        (Colors.red.shade600, 'Décom.'),
      ],
      PlanColorMode.domain => <(Color, String)>[
        (colors.primary, 'Couleur par Domaine'),
      ],
      PlanColorMode.ownerTeam => <(Color, String)>[
        (colors.secondary, 'Couleur par Équipe'),
      ],
      PlanColorMode.strategicDdd => const <(Color, String)>[],
    };

    return Material(
      key: const ValueKey('plan-color-legend'),
      color: colors.surfaceContainerHigh.withValues(alpha: 0.92),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              colorMode.label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final e in entries)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: e.$1,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    e.$2,
                    style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
