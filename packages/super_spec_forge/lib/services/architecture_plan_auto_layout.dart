/// Moteur d'auto-disposition intelligente pour les conteneurs en poupées russes
/// du visualiseur « Plan » ([ArchitecturePlanAutoLayout]) : projection des
/// arêtes entre sous-arbres frères, découpage en couches sémantiques et
/// topologiques (acteurs en haut, flux amont → aval au centre, externes/puits
/// et isolés en bas), minimisation des croisements de type Sugiyama + recherche
/// locale, et alignement horizontal PAVA compatible avec des boîtes de tailles
/// variables.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import '../models/architecture_plan_graph.dart';
import '../models/c4_architecture_spec.dart';
import '../models/system_capability.dart';

/// Zone visuelle d'arrière-plan d'un couloir sémantique nommé (`PlanLayoutLane`).
class PlanLaneBackdrop {
  /// Crée une zone de couloir.
  const PlanLaneBackdrop({required this.title, required this.rect});

  /// Titre du couloir (ex. « Canaux », « Cœur métier »).
  final String title;

  /// Rectangle englobant en coordonnées relatives au conteneur parent.
  final Rect rect;
}

/// Enfant mesuré soumis au placement au sein d'un conteneur du Plan.
class PlanLayoutChildSpec {
  /// Crée la spécification de placement d'un enfant.
  const PlanLayoutChildSpec({
    required this.node,
    required this.size,
  });

  /// Nœud architectural.
  final PlanNode node;

  /// Dimensions déjà mesurées (feuille ou conteneur imbriqué).
  final Size size;
}

/// Mesure comparative d'un [PlanLayoutAlgorithm] sur le graphe courant
/// (utilisée par `audit_plan_readability` et le Chat Layout IA).
class PlanAlgorithmBenchmark {
  /// Crée une entrée de benchmark d'algorithme.
  const PlanAlgorithmBenchmark({
    required this.algorithm,
    required this.crossingCount,
    required this.boxOverlapCount,
    required this.totalEdgeLength,
    required this.contentSize,
    this.topologyBonus = 0.0,
  });

  /// Algorithme évalué.
  final PlanLayoutAlgorithm algorithm;

  /// Nombre exact de croisements 2D entre liens.
  final int crossingCount;

  /// Nombre exact de survols de liens au-dessus de boîtes intermédiaires.
  final int boxOverlapCount;

  /// Longueur cumulée des liens entre boîtes.
  final double totalEdgeLength;

  /// Dimensions englobantes résultantes.
  final Size contentSize;

  /// Bonus topologique négatif lorsqu'un algorithme correspond naturellement
  /// à la structure du graphe (ex. `radial` en mode centré pivot).
  final double topologyBonus;

  /// Ratio largeur / hauteur (`1.78` ≈ écran 16:9).
  double get aspectRatio =>
      contentSize.height > 1.0 ? contentSize.width / contentSize.height : 1.0;

  /// Score composite à minimiser (croisements > survols > longueur + ratio 16:9).
  double get compositeScore {
    final arPenalty = ((aspectRatio - 1.75).abs() * 420.0).clamp(0.0, 2400.0);
    return crossingCount * 10000.0 +
        boxOverlapCount * 3500.0 +
        totalEdgeLength * 0.35 +
        arPenalty +
        topologyBonus;
  }

  /// Sérialise l'entrée pour le retour JSON de `audit_plan_readability`.
  Map<String, Object?> toJson() => <String, Object?>{
    'algorithm': algorithm.name,
    'label': algorithm.label,
    'crossingCount': crossingCount,
    'boxOverlapCount': boxOverlapCount,
    'totalEdgeLength': totalEdgeLength.round(),
    'width': contentSize.width.round(),
    'height': contentSize.height.round(),
    'aspectRatio': double.parse(aspectRatio.toStringAsFixed(2)),
    'idealUseCase': algorithm.description,
  };
}

/// Résultat du placement optimisé des enfants directs d'un conteneur du Plan.
class PlanContainerLayoutResult {
  /// Crée un résultat de placement pour un conteneur.
  const PlanContainerLayoutResult({
    required this.childOffsets,
    required this.contentSize,
    required this.usedSmartLayout,
    required this.crossingCount,
    this.boxOverlapCount = 0,
    this.laneBackdrops = const <PlanLaneBackdrop>[],
    this.crossingPairs = const <String>[],
    this.boxOverlapDetails = const <String>[],
    this.hubRailNodeIds = const <String>{},
    this.hubRailSidesByNodeId = const <String, PlanHubRailSide>{},
    this.childSizeOverrides = const <int, Size>{},
    this.dummyWaypointsByPair = const <String, List<Offset>>{},
    this.totalEdgeLength = 0.0,
  });

  /// Décalages `(dx, dy)` relatifs à l'origine du conteneur, dans l'ordre des
  /// enfants d'entrée.
  final List<Offset> childOffsets;

  /// Dimensions englobantes de la zone de contenu (hors en-tête et marges).
  final Size contentSize;

  /// Indique si le placement par couches/flux a été appliqué (`false` si grille
  /// compacte de repli en l'absence d'arêtes entre frères).
  final bool usedSmartLayout;

  /// Nombre exact de croisements géométriques 2D entre arêtes projetées.
  final int crossingCount;

  /// Nombre exact de survols d'arêtes au-dessus de boîtes intermédiaires.
  final int boxOverlapCount;

  /// Bandes visuelles de couloirs sémantiques (non vide lorsqu'un `PlanLayoutPlan`
  /// à couloirs est appliqué).
  final List<PlanLaneBackdrop> laneBackdrops;

  /// Jusqu'à 8 paires concrètes d'arêtes qui se croisent encore (retournées au LLM).
  final List<String> crossingPairs;

  /// Jusqu'à 8 exemples concrets de liens qui survolent une boîte intermédiaire.
  final List<String> boxOverlapDetails;

  /// Identifiants des enfants promus en Rail Transverse (Haut, Bas, Gauche ou Droite).
  final Set<String> hubRailNodeIds;

  /// Bord assigné à chaque Rail Hub (par identifiant de nœud).
  final Map<String, PlanHubRailSide> hubRailSidesByNodeId;

  /// Surcharges de dimensions (ex. pleine largeur pour les Rails Hubs).
  final Map<int, Size> childSizeOverrides;

  /// Points de passage réservés (Dummy Nodes) par paire `"srcNodeId->dstNodeId"`.
  final Map<String, List<Offset>> dummyWaypointsByPair;

  /// Longueur cumulée des segments d'arêtes (indicateur secondaire de compacité).
  final double totalEdgeLength;
}

class _SiblingEdge {
  _SiblingEdge({
    required this.u,
    required this.v,
    required this.weight,
    required this.multiplicity,
  });

  final int u;
  final int v;
  double weight;
  int multiplicity;
}

class _VarPavaBlock {
  _VarPavaBlock({
    required this.start,
    required this.end,
    required this.weightedSum,
    required this.totalWeight,
  });

  int start;
  int end;
  double weightedSum;
  double totalWeight;

  double get average => totalWeight > 0 ? weightedSum / totalWeight : 0.0;
}

/// Moteur pur de disposition intelligente des boîtes d'un conteneur du Plan.
abstract final class ArchitecturePlanAutoLayout {
  static const double _smartColGap = 44.0;
  static const double _smartRowGap = 78.0;
  static const double _isolatedGap = 24.0;
  static const double _compactGap = 18.0;

  /// Calcule les positions `(dx, dy)` des [children] d'un conteneur du Plan,
  /// en projetant les [edges] (et un éventuel [activeFlow]) sur les sous-arbres
  /// de chaque enfant.
  static PlanContainerLayoutResult layoutChildren({
    required List<PlanLayoutChildSpec> children,
    required List<PlanEdge> edges,
    PlanFlowOverlay? activeFlow,
    required double padLeft,
    required double headerHeight,
    int maxNodesPerLayer = 5,
    PlanLayoutOrientation orientation = PlanLayoutOrientation.topToBottom,
    double? colGapOverride,
    double? rowGapOverride,
  }) {
    final count = children.length;
    if (count == 0) {
      return const PlanContainerLayoutResult(
        childOffsets: <Offset>[],
        contentSize: Size.zero,
        usedSmartLayout: false,
        crossingCount: 0,
      );
    }
    if (count == 1) {
      return PlanContainerLayoutResult(
        childOffsets: <Offset>[Offset(padLeft, headerHeight)],
        contentSize: children.first.size,
        usedSmartLayout: false,
        crossingCount: 0,
      );
    }

    // 1. Indexation des sous-arbres -> indice d'enfant direct
    final childIndexByNodeId = <String, int>{};
    for (var i = 0; i < count; i++) {
      _indexSubtree(children[i].node, i, childIndexByNodeId);
    }

    // 2. Projection des arêtes et du parcours actif sur les frères
    final edgeMap = <String, _SiblingEdge>{};
    final directedWeights = <int, Map<int, double>>{
      for (var i = 0; i < count; i++) i: <int, double>{},
    };
    final inWeight = List<double>.filled(count, 0.0);
    final outWeight = List<double>.filled(count, 0.0);

    void registerEdge(
      int from,
      int to,
      double weight, {
      bool directed = true,
    }) {
      if (from == to) return;
      final a = math.min(from, to);
      final b = math.max(from, to);
      final key = '$a|$b';
      final existing = edgeMap[key];
      if (existing != null) {
        existing.weight += weight;
        existing.multiplicity += 1;
      } else {
        edgeMap[key] = _SiblingEdge(
          u: a,
          v: b,
          weight: weight,
          multiplicity: 1,
        );
      }
      if (directed) {
        directedWeights[from]![to] =
            (directedWeights[from]![to] ?? 0.0) + weight;
        outWeight[from] += weight;
        inWeight[to] += weight;
      }
    }

    for (final edge in edges) {
      final srcIdx = childIndexByNodeId[edge.sourceNodeId];
      final dstIdx = childIndexByNodeId[edge.targetNodeId];
      if (srcIdx == null || dstIdx == null || srcIdx == dstIdx) continue;
      final baseWeight = switch (edge.kind) {
        PlanEdgeKind.dddRelation => 2.0,
        PlanEdgeKind.c4Flow => 1.5,
        PlanEdgeKind.dependency => 1.2,
        PlanEdgeKind.realization => 1.0,
      };
      registerEdge(
        srcIdx,
        dstIdx,
        baseWeight,
        directed: !edge.isSymmetric,
      );
    }

    if (activeFlow != null && activeFlow.steps.length >= 2) {
      for (var i = 0; i < activeFlow.steps.length - 1; i++) {
        final aIdx = childIndexByNodeId[activeFlow.steps[i].nodeId];
        final bIdx = childIndexByNodeId[activeFlow.steps[i + 1].nodeId];
        if (aIdx == null || bIdx == null || aIdx == bIdx) continue;
        registerEdge(aIdx, bIdx, 3.0, directed: true);
      }
    }

    final siblingEdges = edgeMap.values.toList();
    if (siblingEdges.isEmpty) {
      return _layoutCompactGrid(
        children: children,
        padLeft: padLeft,
        headerHeight: headerHeight,
      );
    }

    // 3. Adjacence non orientée pondérée
    final adj = <int, Map<int, double>>{
      for (var i = 0; i < count; i++) i: <int, double>{},
    };
    for (final e in siblingEdges) {
      adj[e.u]![e.v] = (adj[e.u]![e.v] ?? 0.0) + e.weight;
      adj[e.v]![e.u] = (adj[e.v]![e.u] ?? 0.0) + e.weight;
    }

    // 4. Séparation nœuds connectés vs isolés
    final connected = <int>[];
    final isolated = <int>[];
    for (var i = 0; i < count; i++) {
      if (adj[i]!.isEmpty) {
        isolated.add(i);
      } else {
        connected.add(i);
      }
    }

    // 5. Attribution des couches sémantiques & topologiques aux nœuds connectés
    final baseLayers = _assignLayers(
      connected: connected,
      children: children,
      directedWeights: directedWeights,
      inWeight: inWeight,
      outWeight: outWeight,
      maxNodesPerLayer: maxNodesPerLayer,
    );

    final layerOf = <int, int>{};
    for (var l = 0; l < baseLayers.length; l++) {
      for (final idx in baseLayers[l]) {
        layerOf[idx] = l;
      }
    }

    // 6. Optimisation des ordres intra-couches (Sugiyama + recherche locale)
    final startA = _initialClusteredOrder(
      baseLayers: baseLayers,
      adj: adj,
      inWeight: inWeight,
      reverseBfs: false,
    );
    final startB = _initialClusteredOrder(
      baseLayers: baseLayers,
      adj: adj,
      inWeight: inWeight,
      reverseBfs: true,
    );
    final optA = _optimizeLayerOrders(
      initialLayers: startA,
      layerOf: layerOf,
      adj: adj,
      edges: siblingEdges,
      startFromBottom: false,
    );
    final optB = _optimizeLayerOrders(
      initialLayers: startB,
      layerOf: layerOf,
      adj: adj,
      edges: siblingEdges,
      startFromBottom: true,
    );

    final bestLayers =
        _layerOrderCost(optA, layerOf, siblingEdges) <=
            _layerOrderCost(optB, layerOf, siblingEdges)
        ? optA
        : optB;

    // 7. Coordonnées Y des couches connectées
    final layerTops = <double>[];
    final layerHeights = <double>[];
    var currentY = headerHeight;
    for (var l = 0; l < bestLayers.length; l++) {
      final h = bestLayers[l].fold<double>(
        0.0,
        (m, idx) => math.max(m, children[idx].size.height),
      );
      layerTops.add(currentY);
      layerHeights.add(h);
      currentY += h + _smartRowGap;
    }

    // 8. Alignement horizontal PAVA à largeurs variables + raffinement 2D
    var centers = _assignVariableHorizontalCoordinates(
      layers: bestLayers,
      children: children,
      adj: adj,
      layerOf: layerOf,
      layerTops: layerTops,
      layerHeights: layerHeights,
      padLeft: padLeft,
    );

    final refinedLayers = _cloneLayers(bestLayers);
    var bestGeoScore = _geometricScore(
      centers: centers,
      edges: siblingEdges,
      layerOf: layerOf,
      children: children,
    );
    for (var pass = 0; pass < 3; pass++) {
      var improved = false;
      for (var l = 0; l < refinedLayers.length; l++) {
        final layer = refinedLayers[l];
        if (layer.length < 2) continue;
        for (var j = 0; j < layer.length - 1; j++) {
          final tmp = layer[j];
          layer[j] = layer[j + 1];
          layer[j + 1] = tmp;

          final candidate = _assignVariableHorizontalCoordinates(
            layers: refinedLayers,
            children: children,
            adj: adj,
            layerOf: layerOf,
            layerTops: layerTops,
            layerHeights: layerHeights,
            padLeft: padLeft,
          );
          final score = _geometricScore(
            centers: candidate,
            edges: siblingEdges,
            layerOf: layerOf,
            children: children,
          );
          if (score + 1e-6 < bestGeoScore) {
            bestGeoScore = score;
            centers = candidate;
            improved = true;
          } else {
            layer[j + 1] = layer[j];
            layer[j] = tmp;
          }
        }
      }
      if (!improved) break;
    }

    // 9. Mode Gauche → Droite : chaque couche raffinée devient une colonne verticale
    if (orientation == PlanLayoutOrientation.leftToRight) {
      final effectiveColGap = colGapOverride ?? _smartColGap;
      final effectiveRowGap = rowGapOverride ?? _smartRowGap;
      final colHeights = <double>[];
      final colWidths = <double>[];
      var maxColH = 0.0;
      for (final layer in refinedLayers) {
        var w = 0.0;
        var h = 0.0;
        for (var k = 0; k < layer.length; k++) {
          final sz = children[layer[k]].size;
          w = math.max(w, sz.width);
          h += sz.height + (k > 0 ? effectiveColGap : 0.0);
        }
        colWidths.add(w);
        colHeights.add(h);
        maxColH = math.max(maxColH, h);
      }
      final offsets = List<Offset>.filled(count, Offset.zero);
      final finalCenters = <int, Offset>{};
      var x = padLeft;
      var maxRight = padLeft;
      var maxBottom = headerHeight;
      for (var l = 0; l < refinedLayers.length; l++) {
        final colW = colWidths[l];
        var y = headerHeight + (maxColH - colHeights[l]) / 2.0;
        for (final idx in refinedLayers[l]) {
          final sz = children[idx].size;
          final left = (x + (colW - sz.width) / 2.0).roundToDouble();
          final top = y.roundToDouble();
          offsets[idx] = Offset(left, top);
          finalCenters[idx] = Offset(left + sz.width / 2, top + sz.height / 2);
          maxRight = math.max(maxRight, left + sz.width);
          maxBottom = math.max(maxBottom, top + sz.height);
          y += sz.height + effectiveColGap;
        }
        x += colW + effectiveRowGap;
      }
      if (isolated.isNotEmpty) {
        var isoY = maxBottom + (_smartRowGap * 0.7).roundToDouble();
        var isoX = padLeft;
        var rowH = 0.0;
        final maxLineW = math.max(920.0, maxRight - padLeft);
        for (final idx in isolated) {
          final sz = children[idx].size;
          if (isoX > padLeft && (isoX - padLeft) + sz.width > maxLineW) {
            isoX = padLeft;
            isoY += rowH + _isolatedGap;
            rowH = 0.0;
          }
          offsets[idx] = Offset(isoX, isoY);
          maxRight = math.max(maxRight, isoX + sz.width);
          maxBottom = math.max(maxBottom, isoY + sz.height);
          isoX += sz.width + _isolatedGap;
          rowH = math.max(rowH, sz.height);
        }
      }
      final metrics = _computeLayoutMetrics(
        children: children,
        centers: finalCenters,
        edges: siblingEdges,
      );
      return PlanContainerLayoutResult(
        childOffsets: offsets,
        contentSize: Size(
          math.max(0.0, maxRight - padLeft),
          math.max(0.0, maxBottom - headerHeight),
        ),
        usedSmartLayout: true,
        crossingCount: metrics.crossings,
        boxOverlapCount: metrics.boxOverlaps,
        crossingPairs: metrics.crossingPairs,
        boxOverlapDetails: metrics.boxOverlapDetails,
        totalEdgeLength: metrics.totalLength,
      );
    }

    // 9b. Normalisation horizontale (minLeft == padLeft)
    var minLeft = double.infinity;
    var maxRight = 0.0;
    for (final entry in centers.entries) {
      final w = children[entry.key].size.width;
      final left = entry.value.dx - w / 2;
      if (left < minLeft) minLeft = left;
    }
    final shiftX = minLeft.isFinite ? (padLeft - minLeft) : 0.0;

    final offsets = List<Offset>.filled(count, Offset.zero);
    final finalCenters = <int, Offset>{};
    var maxBottom = headerHeight;

    for (var l = 0; l < refinedLayers.length; l++) {
      final top = layerTops[l];
      for (final idx in refinedLayers[l]) {
        final size = children[idx].size;
        final left = (centers[idx]!.dx + shiftX - size.width / 2).roundToDouble();
        offsets[idx] = Offset(left, top);
        finalCenters[idx] = Offset(left + size.width / 2, top + size.height / 2);
        maxRight = math.max(maxRight, left + size.width);
        maxBottom = math.max(maxBottom, top + size.height);
      }
    }

    // 10. Placement compact des nœuds isolés en bas (aucune flèche ne les traverse)
    if (isolated.isNotEmpty) {
      final isoStartY = maxBottom + (_smartRowGap * 0.7).roundToDouble();
      final isoCols = isolated.length <= 1
          ? 1
          : (isolated.length <= 4
                ? 2
                : math.min(maxNodesPerLayer, math.max(3, (isolated.length / 2).ceil())));
      final isoRows = (isolated.length / isoCols).ceil();
      final colWidths = List<double>.filled(isoCols, 0.0);
      final rowHeights = List<double>.filled(isoRows, 0.0);
      for (var k = 0; k < isolated.length; k++) {
        final c = k % isoCols;
        final r = k ~/ isoCols;
        final sz = children[isolated[k]].size;
        colWidths[c] = math.max(colWidths[c], sz.width);
        rowHeights[r] = math.max(rowHeights[r], sz.height);
      }
      final colXs = List<double>.filled(isoCols, padLeft);
      for (var c = 1; c < isoCols; c++) {
        colXs[c] = colXs[c - 1] + colWidths[c - 1] + _isolatedGap;
      }
      final rowYs = List<double>.filled(isoRows, isoStartY);
      for (var r = 1; r < isoRows; r++) {
        rowYs[r] = rowYs[r - 1] + rowHeights[r - 1] + _isolatedGap;
      }
      for (var k = 0; k < isolated.length; k++) {
        final idx = isolated[k];
        final left = colXs[k % isoCols];
        final top = rowYs[k ~/ isoCols];
        offsets[idx] = Offset(left, top);
        maxRight = math.max(maxRight, left + children[idx].size.width);
        maxBottom = math.max(maxBottom, top + children[idx].size.height);
      }
    }

    final metrics = _computeLayoutMetrics(
      children: children,
      centers: finalCenters,
      edges: siblingEdges,
    );

    return PlanContainerLayoutResult(
      childOffsets: offsets,
      contentSize: Size(
        math.max(0.0, maxRight - padLeft),
        math.max(0.0, maxBottom - headerHeight),
      ),
      usedSmartLayout: true,
      crossingCount: metrics.crossings,
      boxOverlapCount: metrics.boxOverlaps,
      crossingPairs: metrics.crossingPairs,
      boxOverlapDetails: metrics.boxOverlapDetails,
      totalEdgeLength: metrics.totalLength,
    );
  }

  /// Met en page les [children] selon un [PlanLayoutPlan] structuré (couloirs
  /// sémantiques IA, orientation, espacements, polissage local des croisements
  /// et décalages manuels drag-and-drop). Garantit 0 chevauchement entre boîtes
  /// avant décalages manuels et retourne le nombre exact de croisements 2D.
  static PlanContainerLayoutResult layoutWithPlan({
    required List<PlanLayoutChildSpec> children,
    required List<PlanEdge> edges,
    required PlanLayoutPlan plan,
    PlanFlowOverlay? activeFlow,
    double padLeft = 16.0,
    double headerHeight = 56.0,
    bool polishAdjacentSwaps = true,
  }) {
    final n = children.length;
    if (n == 0) {
      return const PlanContainerLayoutResult(
        childOffsets: <Offset>[],
        contentSize: Size.zero,
        usedSmartLayout: false,
        crossingCount: 0,
      );
    }

    // Si algorithme ELK+TALA par défaut sans couloir personnalisé ni rail hub : déléguer à layoutChildren
    if (plan.algorithm == PlanLayoutAlgorithm.elkTala &&
        plan.lanes.isEmpty &&
        plan.allHubRailEntityKeys.isEmpty &&
        !plan.autoDetectHubRail) {
      final base = layoutChildren(
        children: children,
        edges: edges,
        activeFlow: activeFlow,
        padLeft: padLeft,
        headerHeight: headerHeight,
        orientation: plan.orientation,
        colGapOverride: plan.colGap,
        rowGapOverride: plan.rowGap,
      );
      return _applyManualOffsets(
        base: base,
        children: children,
        edges: edges,
        manualOffsets: plan.manualOffsets,
        padLeft: padLeft,
        headerHeight: headerHeight,
      );
    }

    // 1. Projeter les arêtes entre frères pour le polissage, les dummy nodes et les hubs
    final nodeToChild = <String, int>{};
    for (var i = 0; i < n; i++) {
      _indexSubtree(children[i].node, i, nodeToChild);
    }
    final edgeMap = <String, _SiblingEdge>{};
    final degree = List<int>.filled(n, 0);
    final inDegAll = List<int>.filled(n, 0);
    final outDegAll = List<int>.filled(n, 0);
    for (final e in edges) {
      final u = nodeToChild[e.sourceNodeId];
      final v = nodeToChild[e.targetNodeId];
      if (u == null || v == null || u == v) continue;
      final key = '$u->$v';
      final existing = edgeMap[key];
      if (existing == null) {
        edgeMap[key] = _SiblingEdge(u: u, v: v, weight: 1.0, multiplicity: 1);
        degree[u]++;
        degree[v]++;
        outDegAll[u]++;
        inDegAll[v]++;
      } else {
        existing.weight += 1.0;
        existing.multiplicity += 1;
      }
    }
    final siblingEdges = edgeMap.values.toList();

    // 1b. Identifier les Hubs promus en Rail Transverse et assigner leur bord (haut/bas/gauche/droite)
    final allHubKeys = plan.allHubRailEntityKeys;
    final hubRailSet = <int>{};
    final hubSideByIdx = <int, PlanHubRailSide>{};
    final usedHubSides = <PlanHubRailSide>{};
    for (var i = 0; i < n; i++) {
      final ck = children[i].node.canonicalEntityKey;
      final id = children[i].node.id;
      if ((ck != null && allHubKeys.contains(ck)) || allHubKeys.contains(id)) {
        hubRailSet.add(i);
        final explicit =
            (ck != null ? plan.hubRailSides[ck] : null) ??
            plan.hubRailSides[id];
        if (explicit != null) {
          hubSideByIdx[i] = explicit;
          usedHubSides.add(explicit);
        }
      }
    }
    if (plan.autoDetectHubRail && n >= 5) {
      final candidates = <int>[
        for (var i = 0; i < n; i++)
          if (!hubRailSet.contains(i) && degree[i] >= 4) i,
      ]..sort((a, b) => degree[b].compareTo(degree[a]));
      for (final idx in candidates.take(2)) {
        if (hubRailSet.length < math.max(1, n - 2)) {
          hubRailSet.add(idx);
        }
      }
    }
    final hubRailIndices = hubRailSet.toList()..sort();
    for (final idx in hubRailIndices) {
      if (hubSideByIdx.containsKey(idx)) continue;
      final inc = inDegAll[idx];
      final out = outDegAll[idx];
      final PlanHubRailSide chosen;
      if (out >= 3 &&
          out >= inc * 2 &&
          !usedHubSides.contains(PlanHubRailSide.left)) {
        chosen = PlanHubRailSide.left;
      } else if (inc >= 3 &&
          inc >= out * 2 &&
          !usedHubSides.contains(PlanHubRailSide.right)) {
        chosen = PlanHubRailSide.right;
      } else if (!usedHubSides.contains(PlanHubRailSide.bottom)) {
        chosen = PlanHubRailSide.bottom;
      } else if (!usedHubSides.contains(PlanHubRailSide.top)) {
        chosen = PlanHubRailSide.top;
      } else {
        chosen = PlanHubRailSide.bottom;
      }
      hubSideByIdx[idx] = chosen;
      usedHubSides.add(chosen);
    }
    final topRails = <int>[
      for (final idx in hubRailIndices)
        if (hubSideByIdx[idx] == PlanHubRailSide.top) idx,
    ];
    final bottomRails = <int>[
      for (final idx in hubRailIndices)
        if (hubSideByIdx[idx] == PlanHubRailSide.bottom) idx,
    ];
    final leftRails = <int>[
      for (final idx in hubRailIndices)
        if (hubSideByIdx[idx] == PlanHubRailSide.left) idx,
    ];
    final rightRails = <int>[
      for (final idx in hubRailIndices)
        if (hubSideByIdx[idx] == PlanHubRailSide.right) idx,
    ];

    // Arêtes entre nœuds réguliers (hors Rails Hubs)
    final regularEdges = <_SiblingEdge>[
      for (final e in siblingEdges)
        if (!hubRailSet.contains(e.u) && !hubRailSet.contains(e.v)) e,
    ];

    // Dispatch vers les algorithmes alternatifs (Radial, Force-Directed, Bento 16:9, Planaire 90°)
    if (plan.algorithm != PlanLayoutAlgorithm.elkTala) {
      final regulars = <int>[
        for (var i = 0; i < n; i++)
          if (!hubRailSet.contains(i)) i,
      ];
      final interior = switch (plan.algorithm) {
        PlanLayoutAlgorithm.radial => _layoutRadialInterior(
          children: children,
          regulars: regulars,
          regularEdges: regularEdges,
          degree: degree,
          plan: plan,
          padLeft: padLeft,
          headerHeight: headerHeight,
        ),
        PlanLayoutAlgorithm.forceOrganic => _layoutForceOrganicInterior(
          children: children,
          regulars: regulars,
          regularEdges: regularEdges,
          degree: degree,
          plan: plan,
          padLeft: padLeft,
          headerHeight: headerHeight,
        ),
        PlanLayoutAlgorithm.bentoPos => _layoutBentoPosInterior(
          children: children,
          regulars: regulars,
          regularEdges: regularEdges,
          inDegAll: inDegAll,
          outDegAll: outDegAll,
          plan: plan,
          padLeft: padLeft,
          headerHeight: headerHeight,
        ),
        PlanLayoutAlgorithm.orthogonalPlanar => _layoutOrthogonalPlanarInterior(
          children: children,
          regulars: regulars,
          regularEdges: regularEdges,
          degree: degree,
          plan: plan,
          padLeft: padLeft,
          headerHeight: headerHeight,
        ),
        PlanLayoutAlgorithm.elkTala => throw StateError('Unreachable'),
      };

      final framed = _frameInteriorWithHubRails(
        n: n,
        offsets: interior.offsets,
        centers: interior.centers,
        backdrops: interior.backdrops,
        dummyWaypoints: <String, List<Offset>>{},
        maxRight: interior.maxRight,
        maxBottom: interior.maxBottom,
        padLeft: padLeft,
        headerHeight: headerHeight,
        hubRailIndices: hubRailIndices,
        hubRailSet: hubRailSet,
        topRails: topRails,
        bottomRails: bottomRails,
        leftRails: leftRails,
        rightRails: rightRails,
      );
      final metrics = _computeLayoutMetrics(
        children: children,
        centers: framed.centers,
        edges: regularEdges,
      );
      final baseAlt = PlanContainerLayoutResult(
        childOffsets: framed.offsets,
        contentSize: Size(
          math.max(0.0, framed.maxRight - padLeft),
          math.max(0.0, framed.maxBottom - headerHeight),
        ),
        usedSmartLayout: true,
        crossingCount: metrics.crossings,
        boxOverlapCount: metrics.boxOverlaps,
        laneBackdrops: framed.backdrops,
        crossingPairs: metrics.crossingPairs,
        boxOverlapDetails: metrics.boxOverlapDetails,
        hubRailNodeIds: <String>{
          for (final idx in hubRailIndices) children[idx].node.id,
        },
        hubRailSidesByNodeId: <String, PlanHubRailSide>{
          for (final idx in hubRailIndices)
            children[idx].node.id: hubSideByIdx[idx] ?? PlanHubRailSide.bottom,
        },
        childSizeOverrides: framed.sizeOverrides,
        totalEdgeLength: metrics.totalLength,
      );
      return _applyManualOffsets(
        base: baseAlt,
        children: children,
        edges: edges,
        manualOffsets: plan.manualOffsets,
        padLeft: padLeft,
        headerHeight: headerHeight,
      );
    }

    // 2. Assigner les enfants réguliers à leurs couloirs (ou auto-couches si lanes vide)
    final idxByCanonical = <String, int>{};
    final idxById = <String, int>{};
    for (var i = 0; i < n; i++) {
      idxById[children[i].node.id] = i;
      final ck = children[i].node.canonicalEntityKey;
      if (ck != null && ck.isNotEmpty) {
        idxByCanonical[ck] = i;
      }
    }

    final placed = <int>{...hubRailSet};
    final laneTitles = <String>[];
    final laneGroups = <List<int>>[];

    if (plan.lanes.isNotEmpty) {
      for (final lane in plan.lanes) {
        final group = <int>[];
        for (final rawKey in lane.entityKeys) {
          final idx = idxByCanonical[rawKey] ?? idxById[rawKey];
          if (idx != null && placed.add(idx)) {
            group.add(idx);
          }
        }
        if (group.isNotEmpty) {
          laneTitles.add(lane.title.trim());
          laneGroups.add(group);
        }
      }
      final leftovers = <int>[
        for (var i = 0; i < n; i++)
          if (!placed.contains(i)) i,
      ];
      if (leftovers.isNotEmpty) {
        laneTitles.add('Autres');
        laneGroups.add(leftovers);
      }
    } else {
      // Pas de couloirs explicites mais Rail Hubs actifs : répartir les boîtes restantes
      // en couches propres selon leur degré entrant/sortant
      final regulars = <int>[
        for (var i = 0; i < n; i++)
          if (!hubRailSet.contains(i)) i,
      ];
      final inDeg = <int, int>{for (final i in regulars) i: 0};
      final outDeg = <int, int>{for (final i in regulars) i: 0};
      for (final e in siblingEdges) {
        if (hubRailSet.contains(e.u) || hubRailSet.contains(e.v)) continue;
        outDeg[e.u] = (outDeg[e.u] ?? 0) + 1;
        inDeg[e.v] = (inDeg[e.v] ?? 0) + 1;
      }
      final actors = <int>[];
      final sources = <int>[];
      final middle = <int>[];
      final sinks = <int>[];
      for (final i in regulars) {
        if (children[i].node.kind == PlanNodeKind.actor) {
          actors.add(i);
        } else if ((inDeg[i] ?? 0) == 0 && (outDeg[i] ?? 0) > 0) {
          sources.add(i);
        } else if ((outDeg[i] ?? 0) == 0 && (inDeg[i] ?? 0) > 0) {
          sinks.add(i);
        } else {
          middle.add(i);
        }
      }
      if (actors.isNotEmpty) {
        laneTitles.add('Acteurs');
        laneGroups.add(actors);
      }
      if (sources.isNotEmpty) {
        laneTitles.add('Entrées');
        laneGroups.add(sources);
      }
      if (middle.isNotEmpty) {
        laneTitles.add('Cœur métier');
        laneGroups.add(middle);
      }
      if (sinks.isNotEmpty) {
        laneTitles.add('Sorties & Socle');
        laneGroups.add(sinks);
      }
    }

    final itemGap = plan.colGap ?? 36.0;
    final laneGap = plan.rowGap ?? 78.0;
    const lanePad = 14.0;
    const laneTitleH = 26.0;
    const dummySlotThickness = 22.0;

    // 2b. Calcul des Dummy Nodes (couloirs réservés pour arêtes sautant >= 2 couloirs)
    final laneOfNode = <int, int>{};
    for (var l = 0; l < laneGroups.length; l++) {
      for (final idx in laneGroups[l]) {
        laneOfNode[idx] = l;
      }
    }
    final multiLaneEdges = <_SiblingEdge>[];
    final dummyCountPerLane = List<int>.filled(laneGroups.length, 0);
    final dummySlotIndexByEdgeAndLane = <String, int>{};
    for (var ei = 0; ei < regularEdges.length; ei++) {
      final e = regularEdges[ei];
      final lu = laneOfNode[e.u];
      final lv = laneOfNode[e.v];
      if (lu == null || lv == null || (lu - lv).abs() < 2) continue;
      multiLaneEdges.add(e);
      final lo = math.min(lu, lv);
      final hi = math.max(lu, lv);
      for (var l = lo + 1; l < hi; l++) {
        dummySlotIndexByEdgeAndLane['${e.u}->${e.v}|$l'] =
            dummyCountPerLane[l]++;
      }
    }

    ({
      List<Offset> offsets,
      Map<int, Offset> centers,
      List<PlanLaneBackdrop> backdrops,
      Map<int, Size> sizeOverrides,
      Map<String, List<Offset>> dummyWaypoints,
      double maxRight,
      double maxBottom,
    }) placeLanes(List<List<int>> groups) {
      final offsets = List<Offset>.filled(n, Offset.zero);
      final centers = <int, Offset>{};
      final backdrops = <PlanLaneBackdrop>[];
      final sizeOverrides = <int, Size>{};
      final dummyWaypoints = <String, List<Offset>>{};
      var maxRight = padLeft;
      var maxBottom = headerHeight;

      if (plan.orientation == PlanLayoutOrientation.leftToRight) {
        // Couloirs en colonnes verticales de gauche à droite + bande Dummy Nodes en haut
        // + grille locale façon TALA (2 à 3 sous-colonnes équilibrées dès >= 5 cartes)
        const maxPerSubCol = 4;
        final subColGap = math.max(itemGap, 44.0);
        final laneSubCols = <List<List<int>>>[];
        final laneSubColW = <List<double>>[];
        final laneSubColH = <List<double>>[];
        final colW = <double>[];
        final colH = <double>[];
        final dummyBandH = <double>[];
        var tallest = 0.0;
        for (var l = 0; l < groups.length; l++) {
          final g = groups[l];
          final dBand = dummyCountPerLane[l] * dummySlotThickness;
          dummyBandH.add(dBand);

          final subColCount = g.length > maxPerSubCol
              ? (g.length / maxPerSubCol).ceil().clamp(2, 3)
              : 1;
          final perCol = (g.length / subColCount).ceil();
          final subCols = <List<int>>[];
          for (var c = 0; c < subColCount; c++) {
            final start = c * perCol;
            if (start >= g.length) break;
            final end = math.min(g.length, start + perCol);
            subCols.add(g.sublist(start, end));
          }
          laneSubCols.add(subCols);

          final scWidths = <double>[];
          final scHeights = <double>[];
          var totalW = 0.0;
          var maxSubH = 0.0;
          for (var c = 0; c < subCols.length; c++) {
            var sw = 0.0;
            var sh = 0.0;
            for (var k = 0; k < subCols[c].length; k++) {
              final sz = children[subCols[c][k]].size;
              sw = math.max(sw, sz.width);
              sh += sz.height + (k > 0 ? itemGap : 0.0);
            }
            scWidths.add(sw);
            scHeights.add(sh);
            totalW += sw + (c > 0 ? subColGap : 0.0);
            maxSubH = math.max(maxSubH, sh);
          }
          laneSubColW.add(scWidths);
          laneSubColH.add(scHeights);

          final totalH =
              dBand + (dBand > 0 && maxSubH > 0 ? itemGap : 0.0) + maxSubH;
          colW.add(totalW);
          colH.add(totalH);
          tallest = math.max(tallest, totalH);
        }

        final laneCenterX = List<double>.filled(groups.length, padLeft);
        final laneTopY = List<double>.filled(groups.length, headerHeight);
        var x = padLeft;
        for (var l = 0; l < groups.length; l++) {
          final innerW = colW[l];
          final boxX = x + lanePad;
          laneCenterX[l] = boxX + innerW / 2.0;
          laneTopY[l] = headerHeight + laneTitleH + lanePad;
          final subCols = laneSubCols[l];
          final scWidths = laneSubColW[l];
          final scHeights = laneSubColH[l];
          final contentTopY =
              laneTopY[l] +
              dummyBandH[l] +
              (dummyBandH[l] > 0 ? itemGap : 0.0);
          final availGridH = math.max(
            0.0,
            tallest -
                dummyBandH[l] -
                (dummyBandH[l] > 0 ? itemGap : 0.0),
          );

          var curX = boxX;
          for (var c = 0; c < subCols.length; c++) {
            final sw = scWidths[c];
            final sh = scHeights[c];
            var y = contentTopY + (availGridH - sh) / 2.0;
            for (final idx in subCols[c]) {
              final sz = children[idx].size;
              final left = (curX + (sw - sz.width) / 2.0).roundToDouble();
              final top = y.roundToDouble();
              offsets[idx] = Offset(left, top);
              centers[idx] = Offset(left + sz.width / 2, top + sz.height / 2);
              y += sz.height + itemGap;
            }
            curX += sw + subColGap;
          }

          final laneRect = Rect.fromLTWH(
            x,
            headerHeight,
            innerW + lanePad * 2,
            laneTitleH + tallest + lanePad * 2,
          );
          if (laneTitles[l].isNotEmpty) {
            backdrops.add(
              PlanLaneBackdrop(title: laneTitles[l], rect: laneRect),
            );
          }
          maxRight = math.max(maxRight, laneRect.right);
          maxBottom = math.max(maxBottom, laneRect.bottom);
          x = laneRect.right + laneGap;
        }

        for (final e in multiLaneEdges) {
          final lu = laneOfNode[e.u]!;
          final lv = laneOfNode[e.v]!;
          final step = lv > lu ? 1 : -1;
          final pts = <Offset>[];
          for (var l = lu + step; l != lv; l += step) {
            final slot = dummySlotIndexByEdgeAndLane['${e.u}->${e.v}|$l'] ?? 0;
            final wy = laneTopY[l] + slot * dummySlotThickness + 10.0;
            pts.add(Offset(laneCenterX[l], wy));
          }
          if (pts.isNotEmpty) {
            dummyWaypoints['${children[e.u].node.id}->${children[e.v].node.id}'] =
                pts;
          }
        }
      } else {
        // Couloirs en rangées horizontales de haut en bas + bande Dummy Nodes à gauche
        // + grille locale façon TALA (2 à 3 sous-rangées équilibrées dès >= 6 cartes)
        const maxPerSubRow = 5;
        final subRowGap = math.max(itemGap, 44.0);
        final laneSubRows = <List<List<int>>>[];
        final laneSubRowW = <List<double>>[];
        final laneSubRowH = <List<double>>[];
        final rowW = <double>[];
        final rowH = <double>[];
        final dummyBandW = <double>[];
        var widest = 0.0;
        for (var l = 0; l < groups.length; l++) {
          final g = groups[l];
          final dBand = dummyCountPerLane[l] * dummySlotThickness;
          dummyBandW.add(dBand);

          final subRowCount = g.length > maxPerSubRow
              ? (g.length / maxPerSubRow).ceil().clamp(2, 3)
              : 1;
          final perRow = (g.length / subRowCount).ceil();
          final subRows = <List<int>>[];
          for (var r = 0; r < subRowCount; r++) {
            final start = r * perRow;
            if (start >= g.length) break;
            final end = math.min(g.length, start + perRow);
            subRows.add(g.sublist(start, end));
          }
          laneSubRows.add(subRows);

          final srWidths = <double>[];
          final srHeights = <double>[];
          var maxSubW = 0.0;
          var totalH = 0.0;
          for (var r = 0; r < subRows.length; r++) {
            var sw = 0.0;
            var sh = 0.0;
            for (var k = 0; k < subRows[r].length; k++) {
              final sz = children[subRows[r][k]].size;
              sw += sz.width + (k > 0 ? itemGap : 0.0);
              sh = math.max(sh, sz.height);
            }
            srWidths.add(sw);
            srHeights.add(sh);
            maxSubW = math.max(maxSubW, sw);
            totalH += sh + (r > 0 ? subRowGap : 0.0);
          }
          laneSubRowW.add(srWidths);
          laneSubRowH.add(srHeights);

          final totalW =
              dBand + (dBand > 0 && maxSubW > 0 ? itemGap : 0.0) + maxSubW;
          rowW.add(totalW);
          rowH.add(totalH);
          widest = math.max(widest, totalW);
        }

        final laneCenterY = List<double>.filled(groups.length, headerHeight);
        var y = headerHeight;
        for (var l = 0; l < groups.length; l++) {
          final innerH = rowH[l];
          final boxTop = y + laneTitleH + lanePad;
          laneCenterY[l] = boxTop + innerH / 2.0;
          final subRows = laneSubRows[l];
          final srWidths = laneSubRowW[l];
          final srHeights = laneSubRowH[l];
          final contentLeftX =
              padLeft +
              lanePad +
              dummyBandW[l] +
              (dummyBandW[l] > 0 ? itemGap : 0.0);
          final availGridW = math.max(
            0.0,
            widest - dummyBandW[l] - (dummyBandW[l] > 0 ? itemGap : 0.0),
          );

          var curY = boxTop;
          for (var r = 0; r < subRows.length; r++) {
            final sw = srWidths[r];
            final sh = srHeights[r];
            var x = contentLeftX + (availGridW - sw) / 2.0;
            for (final idx in subRows[r]) {
              final sz = children[idx].size;
              final left = x.roundToDouble();
              final top = (curY + (sh - sz.height) / 2.0).roundToDouble();
              offsets[idx] = Offset(left, top);
              centers[idx] = Offset(left + sz.width / 2, top + sz.height / 2);
              x += sz.width + itemGap;
            }
            curY += sh + subRowGap;
          }

          final laneRect = Rect.fromLTWH(
            padLeft,
            y,
            widest + lanePad * 2,
            laneTitleH + innerH + lanePad * 2,
          );
          if (laneTitles[l].isNotEmpty) {
            backdrops.add(
              PlanLaneBackdrop(title: laneTitles[l], rect: laneRect),
            );
          }
          maxRight = math.max(maxRight, laneRect.right);
          maxBottom = math.max(maxBottom, laneRect.bottom);
          y = laneRect.bottom + laneGap;
        }

        for (final e in multiLaneEdges) {
          final lu = laneOfNode[e.u]!;
          final lv = laneOfNode[e.v]!;
          final step = lv > lu ? 1 : -1;
          final pts = <Offset>[];
          for (var l = lu + step; l != lv; l += step) {
            final slot = dummySlotIndexByEdgeAndLane['${e.u}->${e.v}|$l'] ?? 0;
            final wx = padLeft + lanePad + slot * dummySlotThickness + 10.0;
            pts.add(Offset(wx, laneCenterY[l]));
          }
          if (pts.isNotEmpty) {
            dummyWaypoints['${children[e.u].node.id}->${children[e.v].node.id}'] =
                pts;
          }
        }
      }

      // 2c. Encadrement par les Rails Hubs Transverses sur les 4 bords (Haut, Bas, Gauche, Droite)
      if (hubRailIndices.isNotEmpty) {
        const hRailHeight = 58.0;
        const vRailWidth = 68.0;
        const railGap = 16.0;
        const railMargin = 50.0;

        final leftShift = leftRails.isEmpty
            ? 0.0
            : leftRails.length * vRailWidth +
                  (leftRails.length - 1) * railGap +
                  railMargin;
        final topShift = topRails.isEmpty
            ? 0.0
            : topRails.length * hRailHeight +
                  (topRails.length - 1) * railGap +
                  railMargin;

        final mainW = math.max(520.0, maxRight - padLeft);
        final mainH = math.max(220.0, maxBottom - headerHeight);
        final mainLeft = (padLeft + leftShift).roundToDouble();
        final mainTop = (headerHeight + topShift).roundToDouble();

        if (leftShift > 0 || topShift > 0) {
          final delta = Offset(leftShift.roundToDouble(), topShift.roundToDouble());
          for (var i = 0; i < n; i++) {
            if (hubRailSet.contains(i)) continue;
            offsets[i] = offsets[i] + delta;
            if (centers.containsKey(i)) {
              centers[i] = centers[i]! + delta;
            }
          }
          for (var b = 0; b < backdrops.length; b++) {
            backdrops[b] = PlanLaneBackdrop(
              title: backdrops[b].title,
              rect: backdrops[b].rect.shift(delta),
            );
          }
          for (final entry in dummyWaypoints.entries.toList()) {
            dummyWaypoints[entry.key] = [
              for (final p in entry.value) p + delta,
            ];
          }
        }

        maxRight = math.max(padLeft, mainLeft + mainW);
        maxBottom = math.max(headerHeight, mainTop + mainH);

        // Rails HAUT (barres horizontales au-dessus de la zone métier)
        var topY = headerHeight.roundToDouble();
        for (final idx in topRails) {
          final sz = Size(mainW, hRailHeight);
          sizeOverrides[idx] = sz;
          offsets[idx] = Offset(mainLeft, topY);
          centers[idx] = Offset(mainLeft + mainW / 2, topY + hRailHeight / 2);
          maxRight = math.max(maxRight, mainLeft + mainW);
          maxBottom = math.max(maxBottom, topY + hRailHeight);
          topY += hRailHeight + railGap;
        }

        // Rails BAS (barres horizontales sous la zone métier)
        var bottomY = (mainTop + mainH + railMargin).roundToDouble();
        for (final idx in bottomRails) {
          final sz = Size(mainW, hRailHeight);
          sizeOverrides[idx] = sz;
          offsets[idx] = Offset(mainLeft, bottomY);
          centers[idx] = Offset(
            mainLeft + mainW / 2,
            bottomY + hRailHeight / 2,
          );
          maxRight = math.max(maxRight, mainLeft + mainW);
          maxBottom = math.max(maxBottom, bottomY + hRailHeight);
          bottomY += hRailHeight + railGap;
        }

        // Rails GAUCHE (barres verticales à gauche de la zone métier)
        var leftX = padLeft.roundToDouble();
        for (final idx in leftRails) {
          final sz = Size(vRailWidth, mainH);
          sizeOverrides[idx] = sz;
          offsets[idx] = Offset(leftX, mainTop);
          centers[idx] = Offset(leftX + vRailWidth / 2, mainTop + mainH / 2);
          maxRight = math.max(maxRight, leftX + vRailWidth);
          maxBottom = math.max(maxBottom, mainTop + mainH);
          leftX += vRailWidth + railGap;
        }

        // Rails DROITE (barres verticales à droite de la zone métier)
        var rightX = (mainLeft + mainW + railMargin).roundToDouble();
        for (final idx in rightRails) {
          final sz = Size(vRailWidth, mainH);
          sizeOverrides[idx] = sz;
          offsets[idx] = Offset(rightX, mainTop);
          centers[idx] = Offset(rightX + vRailWidth / 2, mainTop + mainH / 2);
          maxRight = math.max(maxRight, rightX + vRailWidth);
          maxBottom = math.max(maxBottom, mainTop + mainH);
          rightX += vRailWidth + railGap;
        }
      }

      return (
        offsets: offsets,
        centers: centers,
        backdrops: backdrops,
        sizeOverrides: sizeOverrides,
        dummyWaypoints: dummyWaypoints,
        maxRight: maxRight,
        maxBottom: maxBottom,
      );
    }

    // 3. Polissage local optionnel par permutations adjacentes intra-couloir
    // (minimise conjointement les croisements lien/lien, les survols lien/boîte et la longueur)
    final routedViaDummyPairs = <String>{
      for (final e in multiLaneEdges) '${e.u}->${e.v}',
    };
    final scoredEdges = <_SiblingEdge>[
      for (final e in regularEdges)
        if (!routedViaDummyPairs.contains('${e.u}->${e.v}')) e,
    ];

    if (polishAdjacentSwaps && scoredEdges.isNotEmpty) {
      double compositeScore(
        ({
          int crossings,
          int boxOverlaps,
          List<String> crossingPairs,
          List<String> boxOverlapDetails,
          double totalLength,
        }) m,
      ) => m.crossings * 10000.0 + m.boxOverlaps * 3500.0 + m.totalLength;

      var bestPlaced = placeLanes(laneGroups);
      var bestScore = compositeScore(
        _computeLayoutMetrics(
          children: children,
          centers: bestPlaced.centers,
          edges: scoredEdges,
        ),
      );
      for (var pass = 0; pass < 3; pass++) {
        var improved = false;
        for (final g in laneGroups) {
          for (var i = 0; i < g.length - 1; i++) {
            final tmp = g[i];
            g[i] = g[i + 1];
            g[i + 1] = tmp;
            final candidate = placeLanes(laneGroups);
            final candScore = compositeScore(
              _computeLayoutMetrics(
                children: children,
                centers: candidate.centers,
                edges: scoredEdges,
              ),
            );
            if (candScore + 2.0 < bestScore) {
              bestPlaced = candidate;
              bestScore = candScore;
              improved = true;
            } else {
              // Rétablir
              g[i + 1] = g[i];
              g[i] = tmp;
            }
          }
        }
        if (!improved) break;
      }
    }

    final placedFinal = placeLanes(laneGroups);
    final metrics = _computeLayoutMetrics(
      children: children,
      centers: placedFinal.centers,
      edges: scoredEdges,
    );

    final hubRailNodeIds = <String>{
      for (final idx in hubRailIndices) children[idx].node.id,
    };
    final hubRailSidesByNodeId = <String, PlanHubRailSide>{
      for (final idx in hubRailIndices)
        children[idx].node.id: hubSideByIdx[idx] ?? PlanHubRailSide.bottom,
    };

    final baseResult = PlanContainerLayoutResult(
      childOffsets: placedFinal.offsets,
      contentSize: Size(
        math.max(0.0, placedFinal.maxRight - padLeft),
        math.max(0.0, placedFinal.maxBottom - headerHeight),
      ),
      usedSmartLayout: true,
      crossingCount: metrics.crossings,
      boxOverlapCount: metrics.boxOverlaps,
      laneBackdrops: placedFinal.backdrops,
      crossingPairs: metrics.crossingPairs,
      boxOverlapDetails: metrics.boxOverlapDetails,
      hubRailNodeIds: hubRailNodeIds,
      hubRailSidesByNodeId: hubRailSidesByNodeId,
      childSizeOverrides: placedFinal.sizeOverrides,
      dummyWaypointsByPair: placedFinal.dummyWaypoints,
      totalEdgeLength: metrics.totalLength,
    );

    return _applyManualOffsets(
      base: baseResult,
      children: children,
      edges: edges,
      manualOffsets: plan.manualOffsets,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
  }

  /// Évalue et compare les 5 [PlanLayoutAlgorithm] sur [children] et [edges],
  /// triés du meilleur au moins bon score composite (croisements, survols,
  /// ratio 16:9 et adéquation topologique).
  static List<PlanAlgorithmBenchmark> benchmarkAlgorithms({
    required List<PlanLayoutChildSpec> children,
    required List<PlanEdge> edges,
    PlanLayoutPlan? basePlan,
    bool hasPivotScope = false,
  }) {
    final seed = basePlan ??
        PlanLayoutPlan(
          orientation: PlanLayoutOrientation.leftToRight,
          autoDetectHubRail: children.length >= 7,
        );
    final density = children.length > 1
        ? edges.length / children.length
        : 0.0;
    final results = <PlanAlgorithmBenchmark>[];
    for (final algo in PlanLayoutAlgorithm.values) {
      final candidatePlan = seed.copyWith(
        algorithm: algo,
        autoDetectHubRail: algo == PlanLayoutAlgorithm.elkTala
            ? (seed.autoDetectHubRail || children.length >= 8)
            : seed.autoDetectHubRail,
      );
      final laid = layoutWithPlan(
        children: children,
        edges: edges,
        plan: candidatePlan,
        polishAdjacentSwaps: true,
      );
      final double bonus = switch (algo) {
        PlanLayoutAlgorithm.radial => hasPivotScope ? -4500.0 : 0.0,
        PlanLayoutAlgorithm.bentoPos => density < 0.75 ? -2500.0 : 0.0,
        PlanLayoutAlgorithm.forceOrganic => density >= 2.2 ? -1800.0 : 0.0,
        PlanLayoutAlgorithm.orthogonalPlanar =>
          (density >= 1.3 && density < 2.4) ? -1200.0 : 0.0,
        PlanLayoutAlgorithm.elkTala =>
          (!hasPivotScope && density >= 0.6 && density < 2.2) ? -1500.0 : 0.0,
      };
      results.add(
        PlanAlgorithmBenchmark(
          algorithm: algo,
          crossingCount: laid.crossingCount,
          boxOverlapCount: laid.boxOverlapCount,
          totalEdgeLength: laid.totalEdgeLength,
          contentSize: laid.contentSize,
          topologyBonus: bonus,
        ),
      );
    }
    results.sort((a, b) => a.compositeScore.compareTo(b.compositeScore));
    return results;
  }

  static ({
    List<Offset> offsets,
    Map<int, Offset> centers,
    List<PlanLaneBackdrop> backdrops,
    Map<int, Size> sizeOverrides,
    Map<String, List<Offset>> dummyWaypoints,
    double maxRight,
    double maxBottom,
  })
  _frameInteriorWithHubRails({
    required int n,
    required List<Offset> offsets,
    required Map<int, Offset> centers,
    required List<PlanLaneBackdrop> backdrops,
    required Map<String, List<Offset>> dummyWaypoints,
    required double maxRight,
    required double maxBottom,
    required double padLeft,
    required double headerHeight,
    required List<int> hubRailIndices,
    required Set<int> hubRailSet,
    required List<int> topRails,
    required List<int> bottomRails,
    required List<int> leftRails,
    required List<int> rightRails,
  }) {
    final sizeOverrides = <int, Size>{};
    if (hubRailIndices.isEmpty) {
      return (
        offsets: offsets,
        centers: centers,
        backdrops: backdrops,
        sizeOverrides: sizeOverrides,
        dummyWaypoints: dummyWaypoints,
        maxRight: maxRight,
        maxBottom: maxBottom,
      );
    }

    const hRailHeight = 58.0;
    const vRailWidth = 68.0;
    const railGap = 16.0;
    const railMargin = 50.0;

    final leftShift = leftRails.isEmpty
        ? 0.0
        : leftRails.length * vRailWidth +
              (leftRails.length - 1) * railGap +
              railMargin;
    final topShift = topRails.isEmpty
        ? 0.0
        : topRails.length * hRailHeight +
              (topRails.length - 1) * railGap +
              railMargin;

    final mainW = math.max(520.0, maxRight - padLeft);
    final mainH = math.max(220.0, maxBottom - headerHeight);
    final mainLeft = (padLeft + leftShift).roundToDouble();
    final mainTop = (headerHeight + topShift).roundToDouble();

    final outOffsets = List<Offset>.from(offsets);
    final outCenters = Map<int, Offset>.from(centers);
    final outBackdrops = List<PlanLaneBackdrop>.from(backdrops);
    final outDummy = <String, List<Offset>>{
      for (final e in dummyWaypoints.entries) e.key: List<Offset>.from(e.value),
    };

    if (leftShift > 0 || topShift > 0) {
      final delta = Offset(
        leftShift.roundToDouble(),
        topShift.roundToDouble(),
      );
      for (var i = 0; i < n; i++) {
        if (hubRailSet.contains(i)) continue;
        outOffsets[i] = outOffsets[i] + delta;
        if (outCenters.containsKey(i)) {
          outCenters[i] = outCenters[i]! + delta;
        }
      }
      for (var b = 0; b < outBackdrops.length; b++) {
        outBackdrops[b] = PlanLaneBackdrop(
          title: outBackdrops[b].title,
          rect: outBackdrops[b].rect.shift(delta),
        );
      }
      for (final entry in outDummy.entries.toList()) {
        outDummy[entry.key] = [for (final p in entry.value) p + delta];
      }
    }

    var nextMaxRight = math.max(padLeft, mainLeft + mainW);
    var nextMaxBottom = math.max(headerHeight, mainTop + mainH);

    var topY = headerHeight.roundToDouble();
    for (final idx in topRails) {
      final sz = Size(mainW, hRailHeight);
      sizeOverrides[idx] = sz;
      outOffsets[idx] = Offset(mainLeft, topY);
      outCenters[idx] = Offset(mainLeft + mainW / 2, topY + hRailHeight / 2);
      nextMaxRight = math.max(nextMaxRight, mainLeft + mainW);
      nextMaxBottom = math.max(nextMaxBottom, topY + hRailHeight);
      topY += hRailHeight + railGap;
    }

    var bottomY = (mainTop + mainH + railMargin).roundToDouble();
    for (final idx in bottomRails) {
      final sz = Size(mainW, hRailHeight);
      sizeOverrides[idx] = sz;
      outOffsets[idx] = Offset(mainLeft, bottomY);
      outCenters[idx] = Offset(
        mainLeft + mainW / 2,
        bottomY + hRailHeight / 2,
      );
      nextMaxRight = math.max(nextMaxRight, mainLeft + mainW);
      nextMaxBottom = math.max(nextMaxBottom, bottomY + hRailHeight);
      bottomY += hRailHeight + railGap;
    }

    var leftX = padLeft.roundToDouble();
    for (final idx in leftRails) {
      final sz = Size(vRailWidth, mainH);
      sizeOverrides[idx] = sz;
      outOffsets[idx] = Offset(leftX, mainTop);
      outCenters[idx] = Offset(leftX + vRailWidth / 2, mainTop + mainH / 2);
      nextMaxRight = math.max(nextMaxRight, leftX + vRailWidth);
      nextMaxBottom = math.max(nextMaxBottom, mainTop + mainH);
      leftX += vRailWidth + railGap;
    }

    var rightX = (mainLeft + mainW + railMargin).roundToDouble();
    for (final idx in rightRails) {
      final sz = Size(vRailWidth, mainH);
      sizeOverrides[idx] = sz;
      outOffsets[idx] = Offset(rightX, mainTop);
      outCenters[idx] = Offset(rightX + vRailWidth / 2, mainTop + mainH / 2);
      nextMaxRight = math.max(nextMaxRight, rightX + vRailWidth);
      nextMaxBottom = math.max(nextMaxBottom, mainTop + mainH);
      rightX += vRailWidth + railGap;
    }

    return (
      offsets: outOffsets,
      centers: outCenters,
      backdrops: outBackdrops,
      sizeOverrides: sizeOverrides,
      dummyWaypoints: outDummy,
      maxRight: nextMaxRight,
      maxBottom: nextMaxBottom,
    );
  }

  /// Séparation déterministe sans collision entre boîtes rectangulaires, puis
  /// recalage à `(padLeft, headerHeight)`.
  static ({
    List<Offset> offsets,
    Map<int, Offset> centers,
    double maxRight,
    double maxBottom,
  })
  _finalizeSeparatedCenters({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required Map<int, Offset> rawCenters,
    required double gap,
    required double padLeft,
    required double headerHeight,
  }) {
    final n = children.length;
    final offsets = List<Offset>.filled(n, Offset.zero);
    final centers = <int, Offset>{};
    if (regulars.isEmpty) {
      return (
        offsets: offsets,
        centers: centers,
        maxRight: padLeft,
        maxBottom: headerHeight,
      );
    }

    final work = <int, Offset>{
      for (final idx in regulars) idx: rawCenters[idx] ?? Offset.zero,
    };

    for (var iter = 0; iter < 50; iter++) {
      var moved = false;
      for (var a = 0; a < regulars.length; a++) {
        final ia = regulars[a];
        final szA = children[ia].size;
        for (var b = a + 1; b < regulars.length; b++) {
          final ib = regulars[b];
          final szB = children[ib].size;
          final reqX = (szA.width + szB.width) * 0.5 + gap;
          final reqY = (szA.height + szB.height) * 0.5 + gap;
          final ca = work[ia]!;
          final cb = work[ib]!;
          final dx = cb.dx - ca.dx;
          final dy = cb.dy - ca.dy;
          if (dx.abs() >= reqX || dy.abs() >= reqY) continue;

          final penX = reqX - dx.abs();
          final penY = reqY - dy.abs();
          if (penX / reqX <= penY / reqY) {
            final dir = dx == 0 ? (ia < ib ? 1.0 : -1.0) : (dx > 0 ? 1.0 : -1.0);
            final push = (penX * 0.5 + 0.5) * dir;
            work[ia] = Offset(ca.dx - push, ca.dy);
            work[ib] = Offset(cb.dx + push, cb.dy);
          } else {
            final dir = dy == 0 ? (ia < ib ? 1.0 : -1.0) : (dy > 0 ? 1.0 : -1.0);
            final push = (penY * 0.5 + 0.5) * dir;
            work[ia] = Offset(ca.dx, ca.dy - push);
            work[ib] = Offset(cb.dx, cb.dy + push);
          }
          moved = true;
        }
      }
      if (!moved) break;
    }

    var minLeft = double.infinity;
    var minTop = double.infinity;
    for (final idx in regulars) {
      final c = work[idx]!;
      final sz = children[idx].size;
      minLeft = math.min(minLeft, c.dx - sz.width * 0.5);
      minTop = math.min(minTop, c.dy - sz.height * 0.5);
    }

    final shiftX = padLeft - minLeft;
    final shiftY = headerHeight - minTop;
    var maxRight = padLeft;
    var maxBottom = headerHeight;
    for (final idx in regulars) {
      final c = work[idx]!;
      final sz = children[idx].size;
      final left = (c.dx - sz.width * 0.5 + shiftX).roundToDouble();
      final top = (c.dy - sz.height * 0.5 + shiftY).roundToDouble();
      offsets[idx] = Offset(left, top);
      centers[idx] = Offset(left + sz.width * 0.5, top + sz.height * 0.5);
      maxRight = math.max(maxRight, left + sz.width);
      maxBottom = math.max(maxBottom, top + sz.height);
    }

    return (
      offsets: offsets,
      centers: centers,
      maxRight: maxRight,
      maxBottom: maxBottom,
    );
  }

  /// Algorithme 2 : **Radial / Anneaux concentriques** autour des pivots ou du
  /// hub principal, avec tri angulaire barycentrique anti-croisement.
  static ({
    List<Offset> offsets,
    Map<int, Offset> centers,
    List<PlanLaneBackdrop> backdrops,
    double maxRight,
    double maxBottom,
  })
  _layoutRadialInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<_SiblingEdge> regularEdges,
    required List<int> degree,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
  }) {
    if (regulars.isEmpty) {
      return (
        offsets: List<Offset>.filled(children.length, Offset.zero),
        centers: <int, Offset>{},
        backdrops: const <PlanLaneBackdrop>[],
        maxRight: padLeft,
        maxBottom: headerHeight,
      );
    }

    final adj = <int, Set<int>>{for (final i in regulars) i: <int>{}};
    for (final e in regularEdges) {
      if (adj.containsKey(e.u) && adj.containsKey(e.v)) {
        adj[e.u]!.add(e.v);
        adj[e.v]!.add(e.u);
      }
    }

    // Sélection du cœur central (Ring 0)
    final centerNodes = <int>[];
    for (final idx in regulars) {
      final ck = children[idx].node.canonicalEntityKey;
      final id = children[idx].node.id;
      if ((ck != null && plan.radialCenterEntityKeys.contains(ck)) ||
          plan.radialCenterEntityKeys.contains(id)) {
        centerNodes.add(idx);
      }
    }
    if (centerNodes.isEmpty) {
      for (final idx in regulars) {
        if (children[idx].node.hopDistance == 0) {
          centerNodes.add(idx);
        }
      }
    }
    if (centerNodes.isEmpty) {
      final sortedByDeg = List<int>.from(regulars)
        ..sort((a, b) => degree[b].compareTo(degree[a]));
      centerNodes.add(sortedByDeg.first);
    }

    // BFS concentrique depuis Ring 0
    final ringOf = <int, int>{};
    final queue = <int>[];
    for (final c in centerNodes) {
      ringOf[c] = 0;
      queue.add(c);
    }
    var head = 0;
    var maxRing = 0;
    while (head < queue.length) {
      final u = queue[head++];
      final ru = ringOf[u]!;
      for (final v in adj[u]!) {
        if (!ringOf.containsKey(v)) {
          ringOf[v] = ru + 1;
          maxRing = math.max(maxRing, ru + 1);
          queue.add(v);
        }
      }
    }
    final disconnected = <int>[
      for (final idx in regulars)
        if (!ringOf.containsKey(idx)) idx,
    ];
    if (disconnected.isNotEmpty) {
      maxRing = maxRing + 1;
      for (final idx in disconnected) {
        ringOf[idx] = maxRing;
      }
    }

    final rings = List<List<int>>.generate(maxRing + 1, (_) => <int>[]);
    for (final idx in regulars) {
      rings[ringOf[idx]!].add(idx);
    }

    final itemGap = plan.colGap ?? 34.0;
    final ringGap = plan.rowGap ?? 78.0;
    final rawCenters = <int, Offset>{};
    final angleOf = <int, double>{};

    // Placement du cœur (Ring 0)
    final r0 = rings[0];
    if (r0.length == 1) {
      rawCenters[r0.first] = Offset.zero;
      angleOf[r0.first] = 0.0;
    } else {
      var totalW = 0.0;
      for (var i = 0; i < r0.length; i++) {
        totalW += children[r0[i]].size.width + (i > 0 ? itemGap : 0.0);
      }
      var curX = -totalW * 0.5;
      for (var i = 0; i < r0.length; i++) {
        final idx = r0[i];
        final w = children[idx].size.width;
        final cx = curX + w * 0.5;
        rawCenters[idx] = Offset(cx, 0.0);
        angleOf[idx] = (2 * math.pi * i) / r0.length;
        curX += w + itemGap;
      }
    }

    var prevRy = r0
            .map((i) => children[i].size.height)
            .fold<double>(0.0, math.max) *
        0.5;

    for (var r = 1; r < rings.length; r++) {
      final group = rings[r];
      if (group.isEmpty) continue;

      List<int> ordered;
      if (r == 1) {
        // Chaînage glouton par voisinage pour regrouper les frères connectés sur l'anneau 1
        final rem = Set<int>.from(group);
        ordered = <int>[];
        while (rem.isNotEmpty) {
          int next;
          if (ordered.isEmpty) {
            next = rem.reduce((a, b) => degree[a] >= degree[b] ? a : b);
          } else {
            final last = ordered.last;
            final connected = rem.where((cand) => adj[last]!.contains(cand));
            next = connected.isNotEmpty
                ? connected.reduce((a, b) => degree[a] >= degree[b] ? a : b)
                : rem.reduce((a, b) => degree[a] >= degree[b] ? a : b);
          }
          rem.remove(next);
          ordered.add(next);
        }
      } else {
        // Moyenne circulaire des angles des voisins déjà placés
        final targetAngles = <int, double>{};
        for (var k = 0; k < group.length; k++) {
          final u = group[k];
          var sumSin = 0.0;
          var sumCos = 0.0;
          var count = 0;
          for (final nb in adj[u]!) {
            final a = angleOf[nb];
            if (a != null) {
              sumSin += math.sin(a);
              sumCos += math.cos(a);
              count++;
            }
          }
          targetAngles[u] = count > 0
              ? math.atan2(sumSin, sumCos)
              : -math.pi + (2 * math.pi * k) / group.length;
        }
        ordered = List<int>.from(group)
          ..sort((a, b) => targetAngles[a]!.compareTo(targetAngles[b]!));
      }

      final k = ordered.length;
      final maxW = ordered
          .map((i) => children[i].size.width)
          .fold<double>(260.0, math.max);
      final maxH = ordered
          .map((i) => children[i].size.height)
          .fold<double>(96.0, math.max);
      final chordNeed = k * (math.max(maxW * 0.62, maxH) + itemGap);
      final minRyCircum = chordNeed / (2 * math.pi * 1.22);
      final ry = math.max(prevRy + maxH + ringGap, minRyCircum);
      final rx = ry * 1.42;

      for (var i = 0; i < k; i++) {
        final theta = -math.pi * 0.5 + (2 * math.pi * i) / k;
        final idx = ordered[i];
        angleOf[idx] = theta;
        rawCenters[idx] = Offset(rx * math.cos(theta), ry * math.sin(theta));
      }
      prevRy = ry + maxH * 0.5;
    }

    final separated = _finalizeSeparatedCenters(
      children: children,
      regulars: regulars,
      rawCenters: rawCenters,
      gap: math.max(24.0, itemGap * 0.8),
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
    return (
      offsets: separated.offsets,
      centers: separated.centers,
      backdrops: const <PlanLaneBackdrop>[],
      maxRight: separated.maxRight,
      maxBottom: separated.maxBottom,
    );
  }

  /// Algorithme 3 : **Organique / Force-Directed** déterministe avec répulsion
  /// anisotrope adaptée à la largeur des cartes et séparation stricte 0 collision.
  static ({
    List<Offset> offsets,
    Map<int, Offset> centers,
    List<PlanLaneBackdrop> backdrops,
    double maxRight,
    double maxBottom,
  })
  _layoutForceOrganicInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<_SiblingEdge> regularEdges,
    required List<int> degree,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
  }) {
    if (regulars.isEmpty) {
      return (
        offsets: List<Offset>.filled(children.length, Offset.zero),
        centers: <int, Offset>{},
        backdrops: const <PlanLaneBackdrop>[],
        maxRight: padLeft,
        maxBottom: headerHeight,
      );
    }

    final itemGap = plan.colGap ?? 36.0;
    final avgW =
        regulars.fold<double>(0.0, (s, i) => s + children[i].size.width) /
        regulars.length;
    final avgH =
        regulars.fold<double>(0.0, (s, i) => s + children[i].size.height) /
        regulars.length;
    final idealLen = math.max(260.0, avgW * 1.15 + itemGap);

    // Initialisation déterministe en spirale d'or (hubs au centre, sans Random)
    final sorted = List<int>.from(regulars)
      ..sort((a, b) {
        final cmp = degree[b].compareTo(degree[a]);
        return cmp != 0 ? cmp : a.compareTo(b);
      });
    final pos = <int, Offset>{};
    const goldenAngle = 2.399963229728653;
    for (var k = 0; k < sorted.length; k++) {
      final r = k == 0 ? 0.0 : idealLen * 0.68 * math.sqrt(k);
      final theta = k * goldenAngle;
      pos[sorted[k]] = Offset(
        r * 1.35 * math.cos(theta),
        r * math.sin(theta),
      );
    }

    final regSet = regulars.toSet();
    final activeEdges = <_SiblingEdge>[
      for (final e in regularEdges)
        if (regSet.contains(e.u) && regSet.contains(e.v)) e,
    ];

    const iterations = 72;
    final initTemp = idealLen * 1.6;
    for (var it = 0; it < iterations; it++) {
      final disp = <int, Offset>{for (final i in regulars) i: Offset.zero};
      final temp = initTemp * (1.0 - it / iterations) * (1.0 - it / (iterations * 1.25));

      // Répulsion anisotrope tenant compte du ratio largeur/hauteur des boîtes
      for (var a = 0; a < regulars.length; a++) {
        final u = regulars[a];
        final pu = pos[u]!;
        for (var b = a + 1; b < regulars.length; b++) {
          final v = regulars[b];
          final pv = pos[v]!;
          var dx = pu.dx - pv.dx;
          var dy = pu.dy - pv.dy;
          if (dx.abs() < 0.1 && dy.abs() < 0.1) {
            dx = (u < v ? -1.0 : 1.0);
            dy = 0.5;
          }
          final normDx = dx / (avgW / math.max(1.0, avgH));
          final dist = math.max(12.0, math.sqrt(normDx * normDx + dy * dy));
          final force = (idealLen * idealLen) / dist;
          final fx = (dx / dist) * force * 1.18;
          final fy = (dy / dist) * force;
          disp[u] = disp[u]! + Offset(fx, fy);
          disp[v] = disp[v]! - Offset(fx, fy);
        }
      }

      // Attraction sur les arêtes
      for (final e in activeEdges) {
        final pu = pos[e.u]!;
        final pv = pos[e.v]!;
        final delta = pv - pu;
        final dist = math.max(8.0, delta.distance);
        final force = (dist * dist) / idealLen * (0.75 + 0.25 * e.weight);
        final step = (delta / dist) * force;
        disp[e.u] = disp[e.u]! + step;
        disp[e.v] = disp[e.v]! - step;
      }

      // Gravité douce vers l'origine pour garder les îlots déconnectés cohésifs
      for (final u in regulars) {
        final pu = pos[u]!;
        final d = disp[u]! - Offset(pu.dx * 0.045, pu.dy * 0.065);
        final mag = d.distance;
        if (mag > 0.1) {
          final limited = d * (math.min(mag, temp) / mag);
          pos[u] = pu + limited;
        }
      }
    }

    final separated = _finalizeSeparatedCenters(
      children: children,
      regulars: regulars,
      rawCenters: pos,
      gap: math.max(28.0, itemGap * 0.85),
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
    return (
      offsets: separated.offsets,
      centers: separated.centers,
      backdrops: const <PlanLaneBackdrop>[],
      maxRight: separated.maxRight,
      maxBottom: separated.maxBottom,
    );
  }

  /// Algorithme 4 : **Bento / POS 16:9** (inspiré de `Graphviz osage`) :
  /// regroupe les blocs par affinité en tuiles nommées compactes mises en page
  /// au ratio d'écran 16:9.
  static ({
    List<Offset> offsets,
    Map<int, Offset> centers,
    List<PlanLaneBackdrop> backdrops,
    double maxRight,
    double maxBottom,
  })
  _layoutBentoPosInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<_SiblingEdge> regularEdges,
    required List<int> inDegAll,
    required List<int> outDegAll,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
  }) {
    final n = children.length;
    final offsets = List<Offset>.filled(n, Offset.zero);
    final centers = <int, Offset>{};
    final backdrops = <PlanLaneBackdrop>[];
    if (regulars.isEmpty) {
      return (
        offsets: offsets,
        centers: centers,
        backdrops: backdrops,
        maxRight: padLeft,
        maxBottom: headerHeight,
      );
    }

    final idxByCanonical = <String, int>{};
    final idxById = <String, int>{};
    for (final idx in regulars) {
      idxById[children[idx].node.id] = idx;
      final ck = children[idx].node.canonicalEntityKey;
      if (ck != null && ck.isNotEmpty) idxByCanonical[ck] = idx;
    }

    final tileTitles = <String>[];
    final tileGroups = <List<int>>[];
    if (plan.lanes.isNotEmpty) {
      final used = <int>{};
      for (final lane in plan.lanes) {
        final g = <int>[];
        for (final key in lane.entityKeys) {
          final idx = idxByCanonical[key] ?? idxById[key];
          if (idx != null && used.add(idx)) g.add(idx);
        }
        if (g.isNotEmpty) {
          tileTitles.add(lane.title.trim());
          tileGroups.add(g);
        }
      }
      final rem = <int>[
        for (final idx in regulars)
          if (!used.contains(idx)) idx,
      ];
      if (rem.isNotEmpty) {
        tileTitles.add('Autres');
        tileGroups.add(rem);
      }
    } else {
      // Regroupement automatique par affinité métier/technique
      final buckets = <String, List<int>>{};
      final labels = <String, String>{};
      final distinctDomains = {
        for (final i in regulars)
          if (children[i].node.domainId != null &&
              children[i].node.domainId!.isNotEmpty)
            children[i].node.domainId!,
      };
      final distinctTeams = {
        for (final i in regulars)
          if (children[i].node.ownerTeam.trim().isNotEmpty)
            children[i].node.ownerTeam.trim(),
      };

      for (final idx in regulars) {
        final node = children[idx].node;
        String bucketKey;
        String bucketLabel;
        if (node.kind == PlanNodeKind.actor) {
          bucketKey = '__actors__';
          bucketLabel = 'Acteurs & Canaux';
        } else if (distinctTeams.length >= 2 &&
            distinctTeams.length <= 7 &&
            node.ownerTeam.trim().isNotEmpty) {
          bucketKey = 'team:${node.ownerTeam.trim()}';
          bucketLabel = node.ownerTeam.trim();
        } else if (distinctDomains.length >= 2 &&
            node.domainId != null &&
            node.domainId!.isNotEmpty) {
          bucketKey = 'dom:${node.domainId}';
          bucketLabel = node.strategicType != null
              ? '${node.strategicType!.label} · ${node.kind.label}'
              : 'Domaine · ${node.domainId}';
        } else if (node.systemKind != null) {
          bucketKey = 'sys:${node.systemKind!.name}';
          bucketLabel = node.systemKind!.label;
        } else {
          bucketKey = 'kind:${node.kind.name}';
          bucketLabel = node.kind.label;
        }
        buckets.putIfAbsent(bucketKey, () => <int>[]).add(idx);
        labels.putIfAbsent(bucketKey, () => bucketLabel);
      }

      // Ordonner les tuiles d'amont vers aval
      final keys = buckets.keys.toList()
        ..sort((a, b) {
          if (a == '__actors__') return -1;
          if (b == '__actors__') return 1;
          double flowScore(List<int> g) =>
              g.fold<double>(0.0, (s, i) => s + (outDegAll[i] - inDegAll[i])) /
              math.max(1, g.length);
          return flowScore(buckets[b]!).compareTo(flowScore(buckets[a]!));
        });
      for (final k in keys) {
        tileTitles.add(labels[k]!);
        tileGroups.add(buckets[k]!);
      }
    }

    final itemGap = math.min(plan.colGap ?? 24.0, 28.0);
    final tileGap = math.min(plan.rowGap ?? 36.0, 44.0);
    const tilePad = 14.0;
    const tileTitleH = 26.0;

    // Mesurer chaque tuile Bento en sous-grille équilibrée
    final tileSizes = <Size>[];
    final tileLocalOffsets = <List<Offset>>[];
    var totalArea = 0.0;
    var maxTileW = 0.0;

    for (var t = 0; t < tileGroups.length; t++) {
      final g = List<int>.from(tileGroups[t])
        ..sort(
          (a, b) => (outDegAll[b] - inDegAll[b]).compareTo(
            outDegAll[a] - inDegAll[a],
          ),
        );
      tileGroups[t] = g;
      final m = g.length;
      final cols = m <= 1 ? 1 : math.sqrt(m * 1.15).ceil().clamp(1, 4);
      final rows = (m / cols).ceil();
      final colW = List<double>.filled(cols, 0.0);
      final rowH = List<double>.filled(rows, 0.0);
      for (var k = 0; k < m; k++) {
        final sz = children[g[k]].size;
        colW[k % cols] = math.max(colW[k % cols], sz.width);
        rowH[k ~/ cols] = math.max(rowH[k ~/ cols], sz.height);
      }
      final colX = List<double>.filled(cols, tilePad);
      for (var c = 1; c < cols; c++) {
        colX[c] = colX[c - 1] + colW[c - 1] + itemGap;
      }
      final rowY = List<double>.filled(rows, tileTitleH + tilePad);
      for (var r = 1; r < rows; r++) {
        rowY[r] = rowY[r - 1] + rowH[r - 1] + itemGap;
      }
      final locals = <Offset>[];
      for (var k = 0; k < m; k++) {
        final c = k % cols;
        final r = k ~/ cols;
        final sz = children[g[k]].size;
        locals.add(
          Offset(
            colX[c] + (colW[c] - sz.width) * 0.5,
            rowY[r] + (rowH[r] - sz.height) * 0.5,
          ),
        );
      }
      final innerW =
          colW.fold<double>(0.0, (a, b) => a + b) +
          math.max(0, cols - 1) * itemGap;
      final innerH =
          rowH.fold<double>(0.0, (a, b) => a + b) +
          math.max(0, rows - 1) * itemGap;
      final sz = Size(
        innerW + tilePad * 2,
        tileTitleH + innerH + tilePad * 2,
      );
      tileSizes.add(sz);
      tileLocalOffsets.add(locals);
      maxTileW = math.max(maxTileW, sz.width);
      totalArea += (sz.width + tileGap) * (sz.height + tileGap);
    }

    // Shelf-packing ciblant un ratio global 16:9
    final targetWidth = math.max(
      maxTileW,
      math.sqrt(totalArea * (16.0 / 9.0)),
    );
    var curX = padLeft;
    var curY = headerHeight;
    var shelfH = 0.0;
    var maxRight = padLeft;
    var maxBottom = headerHeight;

    for (var t = 0; t < tileGroups.length; t++) {
      final tSz = tileSizes[t];
      if (curX > padLeft && curX - padLeft + tSz.width > targetWidth * 1.12) {
        curX = padLeft;
        curY += shelfH + tileGap;
        shelfH = 0.0;
      }
      final tileOrigin = Offset(curX.roundToDouble(), curY.roundToDouble());
      final tileRect = tileOrigin & tSz;
      if (tileTitles[t].isNotEmpty) {
        backdrops.add(PlanLaneBackdrop(title: tileTitles[t], rect: tileRect));
      }
      final g = tileGroups[t];
      final locals = tileLocalOffsets[t];
      for (var k = 0; k < g.length; k++) {
        final idx = g[k];
        final sz = children[idx].size;
        final pos = Offset(
          (tileOrigin.dx + locals[k].dx).roundToDouble(),
          (tileOrigin.dy + locals[k].dy).roundToDouble(),
        );
        offsets[idx] = pos;
        centers[idx] = Offset(pos.dx + sz.width * 0.5, pos.dy + sz.height * 0.5);
      }
      shelfH = math.max(shelfH, tSz.height);
      curX += tSz.width + tileGap;
      maxRight = math.max(maxRight, tileRect.right);
      maxBottom = math.max(maxBottom, tileRect.bottom);
    }

    return (
      offsets: offsets,
      centers: centers,
      backdrops: backdrops,
      maxRight: maxRight,
      maxBottom: maxBottom,
    );
  }

  /// Algorithme 5 : **Grille Planaire Orthogonale (Manhattan)** :
  /// place librement les blocs sur une grille 2D aérée en minimisant les
  /// distances de Manhattan, les blocages colinéaires et les croisements.
  static ({
    List<Offset> offsets,
    Map<int, Offset> centers,
    List<PlanLaneBackdrop> backdrops,
    double maxRight,
    double maxBottom,
  })
  _layoutOrthogonalPlanarInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<_SiblingEdge> regularEdges,
    required List<int> degree,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
  }) {
    final n = children.length;
    final offsets = List<Offset>.filled(n, Offset.zero);
    final centers = <int, Offset>{};
    if (regulars.isEmpty) {
      return (
        offsets: offsets,
        centers: centers,
        backdrops: const <PlanLaneBackdrop>[],
        maxRight: padLeft,
        maxBottom: headerHeight,
      );
    }

    final m = regulars.length;
    final cols = math.max(2, math.sqrt(m * 1.45).ceil());
    final rows = math.max(2, ((m + math.max(1, m ~/ 4)) / cols).ceil());

    final adjWeight = <int, Map<int, double>>{
      for (final i in regulars) i: <int, double>{},
    };
    for (final e in regularEdges) {
      if (adjWeight.containsKey(e.u) && adjWeight.containsKey(e.v)) {
        adjWeight[e.u]![e.v] = (adjWeight[e.u]![e.v] ?? 0.0) + e.weight;
        adjWeight[e.v]![e.u] = (adjWeight[e.v]![e.u] ?? 0.0) + e.weight;
      }
    }

    // Ordre de placement glouton en partant du hub principal puis par connexité maximale
    final unplaced = Set<int>.from(regulars);
    final order = <int>[];
    while (unplaced.isNotEmpty) {
      int best;
      if (order.isEmpty) {
        best = unplaced.reduce((a, b) => degree[a] >= degree[b] ? a : b);
      } else {
        best = unplaced.first;
        var bestScore = -1.0;
        for (final cand in unplaced) {
          var conn = 0.0;
          for (final placed in order) {
            conn += adjWeight[cand]![placed] ?? 0.0;
          }
          final sc = conn * 100.0 + degree[cand];
          if (sc > bestScore) {
            bestScore = sc;
            best = cand;
          }
        }
      }
      unplaced.remove(best);
      order.add(best);
    }

    final cellOfNode = <int, (int, int)>{};
    final occupied = <(int, int), int>{};

    double cellPenaltyForNode(int u, (int, int) cell) {
      var cost = 0.0;
      var hasPlacedNeighbor = false;
      for (final entry in adjWeight[u]!.entries) {
        final nbCell = cellOfNode[entry.key];
        if (nbCell == null) continue;
        hasPlacedNeighbor = true;
        final w = entry.value;
        final dx = (cell.$1 - nbCell.$1).abs();
        final dy = (cell.$2 - nbCell.$2).abs();
        cost += w * (dx + dy);
        // Bonus d'alignement orthogonal direct (0 coude) s'il n'y a pas d'obstacle entre les deux
        if (dx == 0 && dy > 0) {
          final lo = math.min(cell.$2, nbCell.$2);
          final hi = math.max(cell.$2, nbCell.$2);
          var blocked = false;
          for (var y = lo + 1; y < hi; y++) {
            if (occupied.containsKey((cell.$1, y))) {
              blocked = true;
              break;
            }
          }
          cost += blocked ? 6.0 * w : -0.35 * w;
        } else if (dy == 0 && dx > 0) {
          final lo = math.min(cell.$1, nbCell.$1);
          final hi = math.max(cell.$1, nbCell.$1);
          var blocked = false;
          for (var x = lo + 1; x < hi; x++) {
            if (occupied.containsKey((x, cell.$2))) {
              blocked = true;
              break;
            }
          }
          cost += blocked ? 6.0 * w : -0.35 * w;
        }
      }
      if (!hasPlacedNeighbor) {
        // Garde les composants déconnectés proches du centre de la grille
        cost +=
            (cell.$1 - (cols - 1) * 0.5).abs() +
            (cell.$2 - (rows - 1) * 0.5).abs();
      }
      return cost;
    }

    for (var k = 0; k < order.length; k++) {
      final u = order[k];
      if (k == 0) {
        final centerCell = (cols ~/ 2, rows ~/ 2);
        cellOfNode[u] = centerCell;
        occupied[centerCell] = u;
        continue;
      }
      (int, int)? bestCell;
      var bestCost = double.infinity;
      for (var gy = 0; gy < rows; gy++) {
        for (var gx = 0; gx < cols; gx++) {
          final cell = (gx, gy);
          if (occupied.containsKey(cell)) continue;
          final c = cellPenaltyForNode(u, cell);
          if (c < bestCost) {
            bestCost = c;
            bestCell = cell;
          }
        }
      }
      bestCell ??= (k % cols, k ~/ cols);
      cellOfNode[u] = bestCell;
      occupied[bestCell] = u;
    }

    // Passe d'échanges locaux 2-opt sur la grille pour réduire encore distances & blocages
    for (var pass = 0; pass < 3; pass++) {
      var improved = false;
      for (var a = 0; a < regulars.length; a++) {
        final u = regulars[a];
        for (var b = a + 1; b < regulars.length; b++) {
          final v = regulars[b];
          final cu = cellOfNode[u]!;
          final cv = cellOfNode[v]!;
          final before = cellPenaltyForNode(u, cu) + cellPenaltyForNode(v, cv);
          occupied[cu] = v;
          occupied[cv] = u;
          cellOfNode[u] = cv;
          cellOfNode[v] = cu;
          final after = cellPenaltyForNode(u, cv) + cellPenaltyForNode(v, cu);
          if (after + 0.25 < before) {
            improved = true;
          } else {
            occupied[cu] = u;
            occupied[cv] = v;
            cellOfNode[u] = cu;
            cellOfNode[v] = cv;
          }
        }
      }
      if (!improved) break;
    }

    // Compactage des colonnes/lignes entièrement vides
    final usedCols =
        {for (final c in cellOfNode.values) c.$1}.toList()..sort();
    final usedRows =
        {for (final c in cellOfNode.values) c.$2}.toList()..sort();
    final colRemap = <int, int>{
      for (var i = 0; i < usedCols.length; i++) usedCols[i]: i,
    };
    final rowRemap = <int, int>{
      for (var i = 0; i < usedRows.length; i++) usedRows[i]: i,
    };

    final colW = List<double>.filled(usedCols.length, 0.0);
    final rowH = List<double>.filled(usedRows.length, 0.0);
    for (final idx in regulars) {
      final cell = cellOfNode[idx]!;
      final ci = colRemap[cell.$1]!;
      final ri = rowRemap[cell.$2]!;
      final sz = children[idx].size;
      colW[ci] = math.max(colW[ci], sz.width);
      rowH[ri] = math.max(rowH[ri], sz.height);
    }

    final colGap = plan.colGap ?? 54.0;
    final rowGap = plan.rowGap ?? 62.0;
    final colX = List<double>.filled(usedCols.length, padLeft);
    for (var c = 1; c < usedCols.length; c++) {
      colX[c] = colX[c - 1] + colW[c - 1] + colGap;
    }
    final rowY = List<double>.filled(usedRows.length, headerHeight);
    for (var r = 1; r < usedRows.length; r++) {
      rowY[r] = rowY[r - 1] + rowH[r - 1] + rowGap;
    }

    var maxRight = padLeft;
    var maxBottom = headerHeight;
    for (final idx in regulars) {
      final cell = cellOfNode[idx]!;
      final ci = colRemap[cell.$1]!;
      final ri = rowRemap[cell.$2]!;
      final sz = children[idx].size;
      final left = (colX[ci] + (colW[ci] - sz.width) * 0.5).roundToDouble();
      final top = (rowY[ri] + (rowH[ri] - sz.height) * 0.5).roundToDouble();
      offsets[idx] = Offset(left, top);
      centers[idx] = Offset(left + sz.width * 0.5, top + sz.height * 0.5);
      maxRight = math.max(maxRight, left + sz.width);
      maxBottom = math.max(maxBottom, top + sz.height);
    }

    return (
      offsets: offsets,
      centers: centers,
      backdrops: const <PlanLaneBackdrop>[],
      maxRight: maxRight,
      maxBottom: maxBottom,
    );
  }

  static PlanContainerLayoutResult _applyManualOffsets({
    required PlanContainerLayoutResult base,
    required List<PlanLayoutChildSpec> children,
    required List<PlanEdge> edges,
    required Map<String, PlanLayoutOffset> manualOffsets,
    required double padLeft,
    required double headerHeight,
  }) {
    if (manualOffsets.isEmpty || children.isEmpty) return base;
    var anyApplied = false;
    final adjusted = List<Offset>.from(base.childOffsets);
    var minX = double.infinity;
    var minY = double.infinity;

    for (var i = 0; i < children.length; i++) {
      final cKey = children[i].node.canonicalEntityKey;
      final delta =
          (cKey != null ? manualOffsets[cKey] : null) ??
          manualOffsets[children[i].node.id];
      if (delta != null && (delta.dx != 0 || delta.dy != 0)) {
        adjusted[i] = adjusted[i] + Offset(delta.dx, delta.dy);
        anyApplied = true;
      }
      minX = math.min(minX, adjusted[i].dx);
      minY = math.min(minY, adjusted[i].dy);
    }
    if (!anyApplied) return base;

    final shiftX = minX < padLeft ? (padLeft - minX) : 0.0;
    final shiftY = minY < headerHeight ? (headerHeight - minY) : 0.0;
    var maxRight = padLeft;
    var maxBottom = headerHeight;
    final centers = <int, Offset>{};
    for (var i = 0; i < children.length; i++) {
      adjusted[i] = adjusted[i] + Offset(shiftX, shiftY);
      final sz = base.childSizeOverrides[i] ?? children[i].size;
      centers[i] = Offset(
        adjusted[i].dx + sz.width / 2,
        adjusted[i].dy + sz.height / 2,
      );
      maxRight = math.max(maxRight, adjusted[i].dx + sz.width);
      maxBottom = math.max(maxBottom, adjusted[i].dy + sz.height);
    }
    final shiftedBackdrops = <PlanLaneBackdrop>[
      for (final b in base.laneBackdrops)
        PlanLaneBackdrop(
          title: b.title,
          rect: b.rect.shift(Offset(shiftX, shiftY)),
        ),
    ];

    final nodeToChild = <String, int>{};
    for (var i = 0; i < children.length; i++) {
      _indexSubtree(children[i].node, i, nodeToChild);
    }
    final edgeMap = <String, _SiblingEdge>{};
    for (final e in edges) {
      final u = nodeToChild[e.sourceNodeId];
      final v = nodeToChild[e.targetNodeId];
      if (u == null || v == null || u == v) continue;
      final key = '$u->$v';
      final existing = edgeMap[key];
      if (existing == null) {
        edgeMap[key] = _SiblingEdge(u: u, v: v, weight: 1.0, multiplicity: 1);
      } else {
        existing.multiplicity += 1;
      }
    }
    final metrics = _computeLayoutMetrics(
      children: children,
      centers: centers,
      edges: edgeMap.values.toList(),
    );

    return PlanContainerLayoutResult(
      childOffsets: adjusted,
      contentSize: Size(
        math.max(0.0, maxRight - padLeft),
        math.max(0.0, maxBottom - headerHeight),
      ),
      usedSmartLayout: base.usedSmartLayout,
      crossingCount: metrics.crossings,
      boxOverlapCount: metrics.boxOverlaps,
      laneBackdrops: shiftedBackdrops,
      crossingPairs: metrics.crossingPairs,
      boxOverlapDetails: metrics.boxOverlapDetails,
      hubRailNodeIds: base.hubRailNodeIds,
      hubRailSidesByNodeId: base.hubRailSidesByNodeId,
      childSizeOverrides: base.childSizeOverrides,
      dummyWaypointsByPair: {
        for (final e in base.dummyWaypointsByPair.entries)
          e.key: [for (final p in e.value) p + Offset(shiftX, shiftY)],
      },
      totalEdgeLength: metrics.totalLength,
    );
  }

  static ({
    int crossings,
    int boxOverlaps,
    List<String> crossingPairs,
    List<String> boxOverlapDetails,
    double totalLength,
  })
  _computeLayoutMetrics({
    required List<PlanLayoutChildSpec> children,
    required Map<int, Offset> centers,
    required List<_SiblingEdge> edges,
  }) {
    var totalCrossings = 0;
    var totalBoxOverlaps = 0;
    var totalLength = 0.0;
    final pairs = <String>[];
    final overlapDetails = <String>[];

    for (final e in edges) {
      final a = centers[e.u];
      final b = centers[e.v];
      if (a == null || b == null) continue;
      totalLength += (b - a).distance * e.multiplicity;
      for (final entry in centers.entries) {
        final w = entry.key;
        if (w == e.u || w == e.v) continue;
        final sz = children[w].size;
        if (_segmentIntersectsBox(
          a,
          b,
          entry.value,
          sz.width * 0.46,
          sz.height * 0.46,
        )) {
          totalBoxOverlaps += e.multiplicity;
          if (overlapDetails.length < 8) {
            overlapDetails.add(
              '${children[e.u].node.title} → ${children[e.v].node.title} '
              'survole ${children[w].node.title}',
            );
          }
        }
      }
    }

    for (var i = 0; i < edges.length; i++) {
      final e1 = edges[i];
      final a = centers[e1.u];
      final b = centers[e1.v];
      if (a == null || b == null) continue;
      for (var j = i + 1; j < edges.length; j++) {
        final e2 = edges[j];
        if (e1.u == e2.u || e1.u == e2.v || e1.v == e2.u || e1.v == e2.v) {
          continue;
        }
        final c = centers[e2.u];
        final d = centers[e2.v];
        if (c == null || d == null) continue;
        if (_segmentsProperlyIntersect(a, b, c, d)) {
          totalCrossings += e1.multiplicity * e2.multiplicity;
          if (pairs.length < 8) {
            pairs.add(
              '${children[e1.u].node.title} → ${children[e1.v].node.title} '
              'croise ${children[e2.u].node.title} → ${children[e2.v].node.title}',
            );
          }
        }
      }
    }

    return (
      crossings: totalCrossings,
      boxOverlaps: totalBoxOverlaps,
      crossingPairs: pairs,
      boxOverlapDetails: overlapDetails,
      totalLength: totalLength,
    );
  }

  static void _indexSubtree(
    PlanNode node,
    int childIdx,
    Map<String, int> out,
  ) {
    out[node.id] = childIdx;
    for (final child in node.children) {
      _indexSubtree(child, childIdx, out);
    }
  }

  static PlanContainerLayoutResult _layoutCompactGrid({
    required List<PlanLayoutChildSpec> children,
    required double padLeft,
    required double headerHeight,
  }) {
    final count = children.length;
    final cols = count <= 1 ? 1 : (count <= 4 ? 2 : (count <= 9 ? 3 : 4));
    final rows = (count / cols).ceil();
    final colWidths = List<double>.filled(cols, 0.0);
    final rowHeights = List<double>.filled(rows, 0.0);

    for (var i = 0; i < count; i++) {
      final c = i % cols;
      final r = i ~/ cols;
      colWidths[c] = math.max(colWidths[c], children[i].size.width);
      rowHeights[r] = math.max(rowHeights[r], children[i].size.height);
    }

    final colXs = List<double>.filled(cols, padLeft);
    for (var c = 1; c < cols; c++) {
      colXs[c] = colXs[c - 1] + colWidths[c - 1] + _compactGap;
    }
    final rowYs = List<double>.filled(rows, headerHeight);
    for (var r = 1; r < rows; r++) {
      rowYs[r] = rowYs[r - 1] + rowHeights[r - 1] + _compactGap;
    }

    final offsets = <Offset>[
      for (var i = 0; i < count; i++) Offset(colXs[i % cols], rowYs[i ~/ cols]),
    ];
    final contentWidth =
        colWidths.fold<double>(0.0, (s, w) => s + w) +
        (cols - 1) * _compactGap;
    final contentHeight =
        rowHeights.fold<double>(0.0, (s, h) => s + h) +
        (rows - 1) * _compactGap;

    return PlanContainerLayoutResult(
      childOffsets: offsets,
      contentSize: Size(contentWidth, contentHeight),
      usedSmartLayout: false,
      crossingCount: 0,
    );
  }

  static bool _isExternalSink(PlanNode node) =>
      node.systemKind?.isExternal == true ||
      node.c4ContainerKind == C4ContainerKind.externalSystem;

  /// Découpe les nœuds connectés en couches ordonnées du haut vers le bas :
  /// 1) Acteurs (haut),
  /// 2) Couches métier / techniques selon le graphe orienté (plus long chemin
  ///    dans un DAG acyclisé) ou par classification stratégique,
  /// 3) Systèmes externes / puits purs (bas).
  static List<List<int>> _assignLayers({
    required List<int> connected,
    required List<PlanLayoutChildSpec> children,
    required Map<int, Map<int, double>> directedWeights,
    required List<double> inWeight,
    required List<double> outWeight,
    required int maxNodesPerLayer,
  }) {
    final actors = <int>[];
    final externalSinks = <int>[];
    final middle = <int>[];

    for (final idx in connected) {
      final node = children[idx].node;
      if (node.kind == PlanNodeKind.actor) {
        actors.add(idx);
      } else if (_isExternalSink(node)) {
        externalSinks.add(idx);
      } else {
        middle.add(idx);
      }
    }

    final layers = <List<int>>[];

    if (actors.isNotEmpty) {
      layers.addAll(
        _splitWideLayer(
          actors,
          maxPerLayer: math.max(maxNodesPerLayer + 1, 6),
          directedWeights: directedWeights,
          targetLayerSet: middle.toSet(),
        ),
      );
    }

    if (middle.isNotEmpty) {
      final middleSet = middle.toSet();
      final middleDirected = <int, Set<int>>{
        for (final i in middle) i: <int>{},
      };
      var directedCount = 0;
      for (final u in middle) {
        for (final entry in directedWeights[u]!.entries) {
          final v = entry.key;
          if (!middleSet.contains(v)) continue;
          final rev = directedWeights[v]?[u] ?? 0.0;
          if (entry.value > rev || (entry.value == rev && u < v)) {
            middleDirected[u]!.add(v);
            directedCount++;
          }
        }
      }

      if (directedCount > 0) {
        // 1. Ordonnancement acyclique glouton (heuristique Eades-Lin-Smyth)
        final topoOrder = _greedyAcyclicOrder(
          nodes: middle,
          outAdj: middleDirected,
          children: children,
          inWeight: inWeight,
          outWeight: outWeight,
        );
        final posInOrder = <int, int>{
          for (var i = 0; i < topoOrder.length; i++) topoOrder[i]: i,
        };

        // 2. Calcul du plus long chemin sur les arêtes avant uniquement (DAG)
        final rank = <int, int>{for (final u in middle) u: 0};
        for (final u in topoOrder) {
          for (final v in middleDirected[u]!) {
            if (posInOrder[u]! < posInOrder[v]!) {
              final next = rank[u]! + 1;
              if (next > rank[v]!) rank[v] = next;
            }
          }
        }

        // 3. Promotion vers la couche la plus proche des successeurs pour raccourcir les arêtes
        final maxRank = rank.values.fold<int>(0, math.max);
        for (var i = topoOrder.length - 1; i >= 0; i--) {
          final u = topoOrder[i];
          var minSucc = maxRank + 1;
          for (final v in middleDirected[u]!) {
            if (posInOrder[u]! < posInOrder[v]!) {
              if (rank[v]! < minSucc) minSucc = rank[v]!;
            }
          }
          if (minSucc <= maxRank && minSucc - 1 > rank[u]!) {
            // Ne pousse vers le bas que si le nœud n'est pas relié aux acteurs du haut
            final linkedToActor = actors.any(
              (a) =>
                  (directedWeights[a]?[u] ?? 0.0) > 0 ||
                  (directedWeights[u]?[a] ?? 0.0) > 0,
            );
            if (!linkedToActor) {
              rank[u] = minSucc - 1;
            }
          }
        }

        final byRank = <int, List<int>>{};
        for (final u in topoOrder) {
          byRank.putIfAbsent(rank[u]!, () => <int>[]).add(u);
        }
        final sortedRanks = byRank.keys.toList()..sort();
        for (var rIdx = 0; rIdx < sortedRanks.length; rIdx++) {
          final bucket = byRank[sortedRanks[rIdx]]!;
          final nextTargets = rIdx + 1 < sortedRanks.length
              ? byRank[sortedRanks[rIdx + 1]]!.toSet()
              : externalSinks.toSet();
          layers.addAll(
            _splitWideLayer(
              bucket,
              maxPerLayer: maxNodesPerLayer,
              directedWeights: directedWeights,
              targetLayerSet: nextTargets,
            ),
          );
        }
      } else {
        // Pas d'arêtes orientées internes : regrouper par classification stratégique
        final core = <int>[];
        final supporting = <int>[];
        final generic = <int>[];
        final other = <int>[];
        for (final u in middle) {
          switch (children[u].node.strategicType) {
            case CapabilityStrategicType.core:
              core.add(u);
            case CapabilityStrategicType.supporting:
              supporting.add(u);
            case CapabilityStrategicType.generic:
              generic.add(u);
            case null:
              other.add(u);
          }
        }
        for (final group in [core, supporting, generic, other]) {
          if (group.isEmpty) continue;
          layers.addAll(
            _splitWideLayer(
              group,
              maxPerLayer: maxNodesPerLayer,
              directedWeights: directedWeights,
              targetLayerSet: externalSinks.toSet(),
            ),
          );
        }
      }
    }

    if (externalSinks.isNotEmpty) {
      layers.addAll(
        _splitWideLayer(
          externalSinks,
          maxPerLayer: math.max(maxNodesPerLayer + 1, 6),
          directedWeights: directedWeights,
          targetLayerSet: const <int>{},
        ),
      );
    }

    return layers;
  }

  /// Heuristique gloutonne pour ordonner un graphe potentiellement cyclique en
  /// minimisant les arêtes arrière (sources en tête, puits en fin).
  static List<int> _greedyAcyclicOrder({
    required List<int> nodes,
    required Map<int, Set<int>> outAdj,
    required List<PlanLayoutChildSpec> children,
    required List<double> inWeight,
    required List<double> outWeight,
  }) {
    final remaining = nodes.toSet();
    final left = <int>[];
    final right = <int>[];

    int strategicBias(int idx) => switch (children[idx].node.strategicType) {
      CapabilityStrategicType.core => 0,
      CapabilityStrategicType.supporting => 1,
      CapabilityStrategicType.generic => 2,
      null => 1,
    };

    while (remaining.isNotEmpty) {
      var progressed = true;
      while (progressed && remaining.isNotEmpty) {
        progressed = false;
        // Sinks (degré sortant 0 dans le sous-graphe restant)
        final sinks = <int>[
          for (final u in remaining)
            if (outAdj[u]!.every((v) => !remaining.contains(v))) u,
        ]..sort((a, b) => strategicBias(a).compareTo(strategicBias(b)));
        if (sinks.isNotEmpty) {
          for (final s in sinks) {
            remaining.remove(s);
            right.add(s);
          }
          progressed = true;
        }
        // Sources (degré entrant 0 dans le sous-graphe restant)
        final sources = <int>[
          for (final u in remaining)
            if (remaining.every((p) => !outAdj[p]!.contains(u))) u,
        ]..sort((a, b) => strategicBias(a).compareTo(strategicBias(b)));
        if (sources.isNotEmpty) {
          for (final s in sources) {
            remaining.remove(s);
            left.add(s);
          }
          progressed = true;
        }
      }

      if (remaining.isNotEmpty) {
        // Casse le cycle en choisissant le nœud au plus fort bilan (sortant - entrant)
        int? best;
        var bestDiff = -1e9;
        for (final u in remaining) {
          final outDeg = outAdj[u]!.where(remaining.contains).length;
          final inDeg = remaining.where((p) => outAdj[p]!.contains(u)).length;
          final diff =
              (outDeg - inDeg) * 10.0 +
              (outWeight[u] - inWeight[u]) -
              strategicBias(u) * 2.0;
          if (best == null || diff > bestDiff) {
            best = u;
            bestDiff = diff;
          }
        }
        remaining.remove(best!);
        left.add(best);
      }
    }

    return <int>[...left, ...right.reversed];
  }

  /// Découpe une couche trop large en sous-rangées équilibrées, en plaçant sur
  /// la sous-rangée inférieure les nœuds les plus reliés à la couche suivante.
  static List<List<int>> _splitWideLayer(
    List<int> bucket, {
    required int maxPerLayer,
    required Map<int, Map<int, double>> directedWeights,
    required Set<int> targetLayerSet,
  }) {
    if (bucket.length <= maxPerLayer) return <List<int>>[List<int>.from(bucket)];
    final subRowCount = (bucket.length / maxPerLayer).ceil();
    final perRow = (bucket.length / subRowCount).ceil();

    final sorted = List<int>.from(bucket);
    if (targetLayerSet.isNotEmpty) {
      double downPull(int u) {
        var s = 0.0;
        for (final t in targetLayerSet) {
          s += directedWeights[u]?[t] ?? 0.0;
          s += directedWeights[t]?[u] ?? 0.0;
        }
        return s;
      }

      sorted.sort((a, b) => downPull(a).compareTo(downPull(b)));
    }

    final result = <List<int>>[];
    for (var start = 0; start < sorted.length; start += perRow) {
      result.add(
        sorted.sublist(start, math.min(sorted.length, start + perRow)),
      );
    }
    return result;
  }

  static List<List<int>> _initialClusteredOrder({
    required List<List<int>> baseLayers,
    required Map<int, Map<int, double>> adj,
    required List<double> inWeight,
    required bool reverseBfs,
  }) {
    final all = <int>[for (final l in baseLayers) ...l];
    final visited = <int>{};
    final components = <List<int>>[];

    for (final start in all) {
      if (!visited.add(start)) continue;
      final comp = <int>[];
      final queue = <int>[start];
      var head = 0;
      while (head < queue.length) {
        final curr = queue[head++];
        comp.add(curr);
        final neighbors = adj[curr]!.entries.toList()
          ..sort((a, b) {
            final cmp = b.value.compareTo(a.value);
            return cmp != 0 ? cmp : a.key.compareTo(b.key);
          });
        for (final n in neighbors) {
          if (visited.add(n.key)) queue.add(n.key);
        }
      }
      components.add(comp);
    }

    components.sort((a, b) {
      final cmp = b.length.compareTo(a.length);
      return cmp != 0 ? cmp : a.first.compareTo(b.first);
    });

    final rank = <int, int>{};
    var nextRank = 0;
    for (final comp in components) {
      if (comp.length == 1) {
        rank[comp.first] = nextRank++;
        continue;
      }
      final seeds = List<int>.from(comp)
        ..sort((a, b) {
          final inCmp = inWeight[a].compareTo(inWeight[b]);
          if (inCmp != 0) return inCmp;
          final degCmp = adj[a]!.length.compareTo(adj[b]!.length);
          if (degCmp != 0) return degCmp;
          return reverseBfs ? b.compareTo(a) : a.compareTo(b);
        });
      final root = seeds.first;
      final seen = <int>{root};
      final order = <int>[root];
      var i = 0;
      while (i < order.length) {
        final curr = order[i++];
        final neighbors = adj[curr]!.entries.toList()
          ..sort((a, b) {
            final cmp = b.value.compareTo(a.value);
            return cmp != 0
                ? cmp
                : (reverseBfs
                      ? b.key.compareTo(a.key)
                      : a.key.compareTo(b.key));
          });
        for (final n in neighbors) {
          if (seen.add(n.key)) order.add(n.key);
        }
      }
      for (final u in order) {
        rank[u] = nextRank++;
      }
    }

    return [
      for (final layer in baseLayers)
        List<int>.from(layer)
          ..sort((a, b) => (rank[a] ?? 0).compareTo(rank[b] ?? 0)),
    ];
  }

  static List<List<int>> _optimizeLayerOrders({
    required List<List<int>> initialLayers,
    required Map<int, int> layerOf,
    required Map<int, Map<int, double>> adj,
    required List<_SiblingEdge> edges,
    required bool startFromBottom,
  }) {
    final layers = _cloneLayers(initialLayers);
    if (edges.isEmpty) return layers;

    var best = _cloneLayers(layers);
    var bestCost = _layerOrderCost(best, layerOf, edges);

    // Phase A : Balayages barycentriques avant / arrière
    final totalNodes = layers.fold<int>(0, (s, l) => s + l.length);
    final sweepCount = totalNodes > 50 ? 4 : 8;
    for (var sweep = 0; sweep < sweepCount; sweep++) {
      final forward = startFromBottom ? sweep.isOdd : sweep.isEven;
      if (forward) {
        for (var l = 1; l < layers.length; l++) {
          _sortLayerByBarycenter(
            layers: layers,
            targetLayer: l,
            adj: adj,
            layerOf: layerOf,
            preferUpper: true,
          );
        }
      } else {
        for (var l = layers.length - 2; l >= 0; l--) {
          _sortLayerByBarycenter(
            layers: layers,
            targetLayer: l,
            adj: adj,
            layerOf: layerOf,
            preferUpper: false,
          );
        }
      }
      final c = _layerOrderCost(layers, layerOf, edges);
      if (c + 1e-6 < bestCost) {
        bestCost = c;
        best = _cloneLayers(layers);
      }
    }

    // Phase B : Recherche locale bornée selon la taille du graphe
    if (totalNodes > 60 || edges.length > 140) {
      return best;
    }
    final allowQuadraticSearch = totalNodes <= 36 && edges.length <= 70;
    final maxLocalIters = allowQuadraticSearch ? 10 : 2;
    final working = _cloneLayers(best);
    var currentCost = bestCost;
    for (var iter = 0; iter < maxLocalIters; iter++) {
      var improved = false;

      for (var l = 0; l < working.length; l++) {
        final layer = working[l];
        if (layer.length < 2) continue;
        for (var j = 0; j < layer.length - 1; j++) {
          final tmp = layer[j];
          layer[j] = layer[j + 1];
          layer[j + 1] = tmp;
          final c = _layerOrderCost(working, layerOf, edges);
          if (c + 1e-6 < currentCost) {
            currentCost = c;
            improved = true;
          } else {
            layer[j + 1] = layer[j];
            layer[j] = tmp;
          }
        }
      }

      if (allowQuadraticSearch) {
        for (var l = 0; l < working.length; l++) {
          final layer = working[l];
          if (layer.length < 3 || layer.length > 24) continue;
          for (var a = 0; a < layer.length; a++) {
            for (var b = a + 2; b < layer.length; b++) {
              final tmp = layer[a];
              layer[a] = layer[b];
              layer[b] = tmp;
              final c = _layerOrderCost(working, layerOf, edges);
              if (c + 1e-6 < currentCost) {
                currentCost = c;
                improved = true;
              } else {
                layer[b] = layer[a];
                layer[a] = tmp;
              }
            }
          }
        }

        for (var l = 0; l < working.length; l++) {
          final layer = working[l];
          if (layer.length < 3 || layer.length > 24) continue;
          for (var idx = 0; idx < layer.length; idx++) {
            final item = layer.removeAt(idx);
            var bestPos = idx;
            var bestLocal = currentCost;
            for (var pos = 0; pos <= layer.length; pos++) {
              if (pos == idx) continue;
              layer.insert(pos, item);
              final c = _layerOrderCost(working, layerOf, edges);
              if (c + 1e-6 < bestLocal) {
                bestLocal = c;
                bestPos = pos;
              }
              layer.removeAt(pos);
            }
            layer.insert(bestPos, item);
            if (bestPos != idx) {
              currentCost = bestLocal;
              improved = true;
            }
          }
        }
      }

      if (!improved) break;
    }

    return working;
  }

  static void _sortLayerByBarycenter({
    required List<List<int>> layers,
    required int targetLayer,
    required Map<int, Map<int, double>> adj,
    required Map<int, int> layerOf,
    required bool preferUpper,
  }) {
    final layer = layers[targetLayer];
    if (layer.length < 2) return;

    final normPos = <int, double>{};
    for (var l = 0; l < layers.length; l++) {
      final len = layers[l].length;
      for (var i = 0; i < len; i++) {
        normPos[layers[l][i]] = (i + 0.5) / len;
      }
    }

    final scores = <int, double>{};
    for (var i = 0; i < layer.length; i++) {
      final node = layer[i];
      final fallback = (i + 0.5) / layer.length;
      var num = 0.0;
      var den = 0.0;
      for (final entry in adj[node]!.entries) {
        final other = entry.key;
        final otherLayer = layerOf[other];
        if (otherLayer == null) continue;
        final dist = (otherLayer - targetLayer).abs();
        double factor;
        if (dist == 0) {
          factor = 0.35;
        } else if ((preferUpper && otherLayer < targetLayer) ||
            (!preferUpper && otherLayer > targetLayer)) {
          factor = dist == 1 ? 1.0 : 0.65;
        } else {
          factor = 0.25;
        }
        final w = entry.value * factor;
        num += (normPos[other] ?? fallback) * w;
        den += w;
      }
      scores[node] = den > 0 ? num / den : fallback;
    }

    final indexMap = <int, int>{
      for (var i = 0; i < layer.length; i++) layer[i]: i,
    };
    layer.sort((a, b) {
      final cmp = scores[a]!.compareTo(scores[b]!);
      return cmp != 0 ? cmp : indexMap[a]!.compareTo(indexMap[b]!);
    });
  }

  static double _layerOrderCost(
    List<List<int>> layers,
    Map<int, int> layerOf,
    List<_SiblingEdge> edges,
  ) {
    final normX = <int, double>{};
    final rankInLayer = <int, int>{};
    for (var l = 0; l < layers.length; l++) {
      final len = layers[l].length;
      for (var i = 0; i < len; i++) {
        final idx = layers[l][i];
        normX[idx] = (i + 0.5) / len;
        rankInLayer[idx] = i;
      }
    }

    final pts = <int, Offset>{
      for (final entry in normX.entries)
        entry.key: Offset(entry.value, layerOf[entry.key]!.toDouble()),
    };

    var cost = 0.0;
    for (var i = 0; i < edges.length; i++) {
      final e1 = edges[i];
      final a = pts[e1.u];
      final b = pts[e1.v];
      if (a == null || b == null) continue;
      for (var j = i + 1; j < edges.length; j++) {
        final e2 = edges[j];
        if (e1.u == e2.u || e1.u == e2.v || e1.v == e2.u || e1.v == e2.v) {
          continue;
        }
        final c = pts[e2.u];
        final d = pts[e2.v];
        if (c == null || d == null) continue;
        if (_segmentsProperlyIntersect(a, b, c, d)) {
          cost += 1000.0 * e1.multiplicity * e2.multiplicity;
        }
      }
    }

    for (final e in edges) {
      final lu = layerOf[e.u];
      final lv = layerOf[e.v];
      if (lu == null || lv == null) continue;
      final xu = normX[e.u]!;
      final xv = normX[e.v]!;
      cost += 15.0 * (xu - xv).abs() * e.weight;

      if (lu == lv) {
        final span = (rankInLayer[e.u]! - rankInLayer[e.v]!).abs();
        if (span > 1) {
          cost += 250.0 * (span - 1) * e.weight;
        }
      } else {
        final lowL = math.min(lu, lv);
        final highL = math.max(lu, lv);
        if (highL - lowL >= 2) {
          final xLow = lu < lv ? xu : xv;
          final xHigh = lu < lv ? xv : xu;
          for (var midL = lowL + 1; midL < highL; midL++) {
            final t = (midL - lowL) / (highL - lowL);
            final xAtMid = xLow + (xHigh - xLow) * t;
            final midLayer = layers[midL];
            final halfW = 0.42 / math.max(1, midLayer.length);
            for (final w in midLayer) {
              if ((xAtMid - normX[w]!).abs() < halfW) {
                cost += 400.0 * e.multiplicity;
              }
            }
          }
        }
      }
    }

    return cost;
  }

  /// Aligne horizontalement les boîtes de largeurs potentiellement hétérogènes
  /// via balayages barycentriques et projection PAVA à espacements variables.
  static Map<int, Offset> _assignVariableHorizontalCoordinates({
    required List<List<int>> layers,
    required List<PlanLayoutChildSpec> children,
    required Map<int, Map<int, double>> adj,
    required Map<int, int> layerOf,
    required List<double> layerTops,
    required List<double> layerHeights,
    required double padLeft,
  }) {
    double layerWidth(List<int> layer) {
      if (layer.isEmpty) return 0.0;
      var w = 0.0;
      for (final idx in layer) {
        w += children[idx].size.width;
      }
      return w + (layer.length - 1) * _smartColGap;
    }

    var maxWidth = 0.0;
    for (final layer in layers) {
      maxWidth = math.max(maxWidth, layerWidth(layer));
    }

    final centerX = <int, double>{};
    final centerY = <int, double>{};
    for (var l = 0; l < layers.length; l++) {
      final layer = layers[l];
      final w = layerWidth(layer);
      var cursorX = padLeft + (maxWidth - w) / 2;
      final cy = layerTops[l] + layerHeights[l] / 2;
      for (final idx in layer) {
        final nodeW = children[idx].size.width;
        centerX[idx] = cursorX + nodeW / 2;
        centerY[idx] = cy;
        cursorX += nodeW + _smartColGap;
      }
    }

    for (var pass = 0; pass < 10; pass++) {
      final forward = pass.isEven;
      final startL = forward ? 0 : layers.length - 1;
      final endL = forward ? layers.length : -1;
      final deltaL = forward ? 1 : -1;

      for (var l = startL; l != endL; l += deltaL) {
        final layer = layers[l];
        if (layer.length <= 1) {
          if (layer.length == 1) {
            final idx = layer.first;
            var sumX = 0.0;
            var sumW = 0.0;
            for (final entry in adj[idx]!.entries) {
              final otherLayer = layerOf[entry.key];
              if (otherLayer == null || otherLayer == l) continue;
              final w = entry.value / (otherLayer - l).abs();
              sumX += centerX[entry.key]! * w;
              sumW += w;
            }
            if (sumW > 0) centerX[idx] = sumX / sumW;
          }
          continue;
        }

        final ideals = <double>[];
        final weights = <double>[];
        final shifts = List<double>.filled(layer.length, 0.0);
        for (var i = 0; i < layer.length; i++) {
          final idx = layer[i];
          if (i > 0) {
            final prevW = children[layer[i - 1]].size.width;
            final currW = children[idx].size.width;
            shifts[i] = shifts[i - 1] + prevW / 2 + _smartColGap + currW / 2;
          }
          var sumX = 0.0;
          var sumW = 0.0;
          for (final entry in adj[idx]!.entries) {
            final otherLayer = layerOf[entry.key];
            if (otherLayer == null || otherLayer == l) continue;
            final w = entry.value / (otherLayer - l).abs();
            sumX += centerX[entry.key]! * w;
            sumW += w;
          }
          if (sumW > 0) {
            ideals.add(sumX / sumW);
            weights.add(sumW);
          } else {
            ideals.add(centerX[idx]!);
            weights.add(0.05);
          }
        }

        final projected = _projectVariablePava(
          ideals: ideals,
          weights: weights,
          shifts: shifts,
        );
        for (var i = 0; i < layer.length; i++) {
          centerX[layer[i]] = projected[i];
        }
      }
    }

    return <int, Offset>{
      for (final idx in centerX.keys) idx: Offset(centerX[idx]!, centerY[idx]!),
    };
  }

  static List<double> _projectVariablePava({
    required List<double> ideals,
    required List<double> weights,
    required List<double> shifts,
  }) {
    final n = ideals.length;
    if (n <= 1) return List<double>.from(ideals);

    final blocks = <_VarPavaBlock>[];
    for (var i = 0; i < n; i++) {
      final shifted = ideals[i] - shifts[i];
      final w = weights[i] > 0 ? weights[i] : 0.05;
      blocks.add(
        _VarPavaBlock(
          start: i,
          end: i,
          weightedSum: shifted * w,
          totalWeight: w,
        ),
      );
      while (blocks.length >= 2 &&
          blocks[blocks.length - 2].average > blocks.last.average) {
        final right = blocks.removeLast();
        final left = blocks.last;
        left.end = right.end;
        left.weightedSum += right.weightedSum;
        left.totalWeight += right.totalWeight;
      }
    }

    final result = List<double>.filled(n, 0.0);
    for (final block in blocks) {
      final avg = block.average;
      for (var i = block.start; i <= block.end; i++) {
        result[i] = avg + shifts[i];
      }
    }
    return result;
  }

  static double _geometricScore({
    required Map<int, Offset> centers,
    required List<_SiblingEdge> edges,
    required Map<int, int> layerOf,
    required List<PlanLayoutChildSpec> children,
  }) {
    final crossings = _countGeometricCrossings(centers: centers, edges: edges);
    var score = crossings * 10000.0;

    for (final e in edges) {
      final a = centers[e.u];
      final b = centers[e.v];
      if (a == null || b == null) continue;
      final dx = (a.dx - b.dx).abs();
      final dy = (a.dy - b.dy).abs();
      score += math.sqrt(dx * dx + dy * dy) * 0.25 * e.weight;

      final lu = layerOf[e.u]!;
      final lv = layerOf[e.v]!;
      if (lu == lv || (lu - lv).abs() >= 2) {
        for (final entry in centers.entries) {
          final idx = entry.key;
          if (idx == e.u || idx == e.v) continue;
          final sz = children[idx].size;
          if (_segmentIntersectsBox(
            a,
            b,
            entry.value,
            sz.width * 0.44,
            sz.height * 0.44,
          )) {
            score += 3500.0 * e.multiplicity;
          }
        }
      }
    }
    return score;
  }

  static int _countGeometricCrossings({
    required Map<int, Offset> centers,
    required List<_SiblingEdge> edges,
  }) {
    var total = 0;
    for (var i = 0; i < edges.length; i++) {
      final e1 = edges[i];
      final a = centers[e1.u];
      final b = centers[e1.v];
      if (a == null || b == null) continue;
      for (var j = i + 1; j < edges.length; j++) {
        final e2 = edges[j];
        if (e1.u == e2.u || e1.u == e2.v || e1.v == e2.u || e1.v == e2.v) {
          continue;
        }
        final c = centers[e2.u];
        final d = centers[e2.v];
        if (c == null || d == null) continue;
        if (_segmentsProperlyIntersect(a, b, c, d)) {
          total += e1.multiplicity * e2.multiplicity;
        }
      }
    }
    return total;
  }

  static bool _segmentsProperlyIntersect(
    Offset a,
    Offset b,
    Offset c,
    Offset d,
  ) {
    const eps = 1e-6;
    final d1 = _cross(c, d, a);
    final d2 = _cross(c, d, b);
    final d3 = _cross(a, b, c);
    final d4 = _cross(a, b, d);
    return ((d1 > eps && d2 < -eps) || (d1 < -eps && d2 > eps)) &&
        ((d3 > eps && d4 < -eps) || (d3 < -eps && d4 > eps));
  }

  static double _cross(Offset o, Offset p, Offset q) =>
      (p.dx - o.dx) * (q.dy - o.dy) - (p.dy - o.dy) * (q.dx - o.dx);

  static bool _segmentIntersectsBox(
    Offset a,
    Offset b,
    Offset center,
    double halfW,
    double halfH,
  ) {
    final minX = center.dx - halfW;
    final maxX = center.dx + halfW;
    final minY = center.dy - halfH;
    final maxY = center.dy + halfH;

    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    var t0 = 0.0;
    var t1 = 1.0;

    bool clip(double p, double q) {
      if (p.abs() < 1e-9) return q >= 0;
      final r = q / p;
      if (p < 0) {
        if (r > t1) return false;
        if (r > t0) t0 = r;
      } else {
        if (r < t0) return false;
        if (r < t1) t1 = r;
      }
      return true;
    }

    return clip(-dx, a.dx - minX) &&
        clip(dx, maxX - a.dx) &&
        clip(-dy, a.dy - minY) &&
        clip(dy, maxY - a.dy) &&
        t0 <= t1;
  }

  static List<List<int>> _cloneLayers(List<List<int>> layers) => [
    for (final l in layers) List<int>.from(l),
  ];
}
