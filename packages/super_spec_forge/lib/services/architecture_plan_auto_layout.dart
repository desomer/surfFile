/// Moteur d'auto-disposition des conteneurs en poupées russes du visualiseur
/// « Plan » ([ArchitecturePlanAutoLayout]).
///
/// Chaque disposition suit le même déroulé :
/// 1. projection des arêtes sur les boîtes sœurs (un lien par paire) ;
/// 2. mise à part des Rails Hubs et des boîtes sans lien ;
/// 3. placement des boîtes reliées par l'algorithme choisi ;
/// 4. échanges anti-croisement communs ([PlanLayoutOptimizer]) ;
/// 5. bande compacte des boîtes sans lien, rails, puis décalages manuels.
///
/// La mesure ([PlanLayoutMetrics]) porte sur les tracés réellement dessinés et
/// n'est calculée qu'à la demande.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/foundation.dart' show listEquals;

import '../models/architecture_plan_graph.dart';
import '../models/c4_architecture_spec.dart';
import '../models/system_capability.dart';
import 'plan_edge_geometry.dart';
import 'plan_layout_optimizer.dart';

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
  const PlanLayoutChildSpec({required this.node, required this.size});

  /// Nœud architectural.
  final PlanNode node;

  /// Dimensions déjà mesurées (feuille ou conteneur imbriqué).
  final Size size;

  /// Clé stable entre deux filtrages (clé canonique, sinon identifiant).
  String get stableKey => node.canonicalEntityKey ?? node.id;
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
    this.autoDetectHubRail = false,
    this.cardArea = 0.0,
  });

  /// Algorithme évalué.
  final PlanLayoutAlgorithm algorithm;

  /// Nombre de croisements entre liens, tels que dessinés.
  final int crossingCount;

  /// Nombre de passages de liens sur une boîte tierce, tels que dessinés.
  final int boxOverlapCount;

  /// Longueur cumulée des liens entre boîtes.
  final double totalEdgeLength;

  /// Dimensions englobantes résultantes.
  final Size contentSize;

  /// Bonus topologique négatif lorsqu'un algorithme correspond naturellement
  /// à la structure du graphe (ex. `radial` en mode centré pivot).
  final double topologyBonus;

  /// Réglage de détection automatique des Rails Hubs ayant donné ces mesures.
  final bool autoDetectHubRail;

  /// Surface cumulée des boîtes, pour évaluer la place perdue.
  final double cardArea;

  /// Ratio largeur / hauteur (`1.78` ≈ écran 16:9).
  double get aspectRatio =>
      contentSize.height > 1.0 ? contentSize.width / contentSize.height : 1.0;

  /// Score composite à minimiser (croisements > survols > longueur + ratio 16:9).
  double get compositeScore {
    final arPenalty = ((aspectRatio - 1.75).abs() * 420.0).clamp(0.0, 2400.0);
    return PlanLayoutMetrics(
          crossings: crossingCount,
          boxOverlaps: boxOverlapCount,
          totalLength: totalEdgeLength,
        ).cost +
        PlanLayoutMetrics.emptinessCost(contentSize, cardArea) +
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
    'autoDetectHubRail': autoDetectHubRail,
    'idealUseCase': algorithm.description,
  };
}

/// Résultat du placement optimisé des enfants directs d'un conteneur du Plan.
class PlanContainerLayoutResult {
  /// Crée un résultat de placement pour un conteneur. [measure] n'est appelé
  /// qu'à la première lecture d'une mesure.
  PlanContainerLayoutResult({
    required this.childOffsets,
    required this.contentSize,
    required this.usedSmartLayout,
    this._measure,
    this.laneBackdrops = const <PlanLaneBackdrop>[],
    this.hubRailNodeIds = const <String>{},
    this.hubRailSidesByNodeId = const <String, PlanHubRailSide>{},
    this.childSizeOverrides = const <int, Size>{},
    this.dummyWaypointsByPair = const <String, List<Offset>>{},
    this.baseCentersByKey = const <String, Offset>{},
  });

  final PlanLayoutMetrics Function()? _measure;

  /// Mesures de lisibilité sur les tracés réellement dessinés.
  late final PlanLayoutMetrics metrics =
      _measure?.call() ?? PlanLayoutMetrics.zero;

  /// Décalages `(dx, dy)` relatifs à l'origine du conteneur, dans l'ordre des
  /// enfants d'entrée.
  final List<Offset> childOffsets;

  /// Dimensions englobantes de la zone de contenu (hors en-tête et marges).
  final Size contentSize;

  /// Indique si le placement par couches/flux a été appliqué (`false` si grille
  /// compacte de repli en l'absence d'arêtes entre frères).
  final bool usedSmartLayout;

  /// Nombre de croisements entre liens.
  int get crossingCount => metrics.crossings;

  /// Nombre de passages de liens sur une boîte tierce.
  int get boxOverlapCount => metrics.boxOverlaps;

  /// Bandes visuelles de couloirs sémantiques (non vide lorsqu'un `PlanLayoutPlan`
  /// à couloirs est appliqué).
  final List<PlanLaneBackdrop> laneBackdrops;

  /// Jusqu'à 8 paires concrètes d'arêtes qui se croisent encore (retournées au LLM).
  List<String> get crossingPairs => metrics.crossingPairs;

  /// Jusqu'à 8 exemples concrets de liens qui survolent une boîte intermédiaire.
  List<String> get boxOverlapDetails => metrics.boxOverlapDetails;

  /// Identifiants des enfants promus en Rail Transverse (Haut, Bas, Gauche ou Droite).
  final Set<String> hubRailNodeIds;

  /// Bord assigné à chaque Rail Hub (par identifiant de nœud).
  final Map<String, PlanHubRailSide> hubRailSidesByNodeId;

  /// Surcharges de dimensions (ex. pleine largeur pour les Rails Hubs).
  final Map<int, Size> childSizeOverrides;

  /// Points de passage réservés (Dummy Nodes) par paire `"srcNodeId->dstNodeId"`,
  /// dans les deux sens.
  final Map<String, List<Offset>> dummyWaypointsByPair;

  /// Centres avant décalages manuels, par [PlanLayoutChildSpec.stableKey] :
  /// point de départ du placement suivant pour garder la vue stable.
  final Map<String, Offset> baseCentersByKey;

  /// Longueur cumulée des liens (indicateur secondaire de compacité).
  double get totalEdgeLength => metrics.totalLength;
}

/// Placement intermédiaire des boîtes hors Rails Hubs.
class _Interior {
  _Interior({
    required this.offsets,
    required this.centers,
    required this.maxRight,
    required this.maxBottom,
    List<PlanLaneBackdrop>? backdrops,
    Map<String, List<Offset>>? waypoints,
  }) : backdrops = backdrops ?? <PlanLaneBackdrop>[],
       waypoints = waypoints ?? <String, List<Offset>>{};

  final List<Offset> offsets;
  final Map<int, Offset> centers;
  final List<PlanLaneBackdrop> backdrops;
  final Map<String, List<Offset>> waypoints;
  double maxRight;
  double maxBottom;
}

/// Arêtes du graphe ramenées aux enfants directs d'un conteneur.
class _Projection {
  _Projection._(int count)
    : directed = <int, Map<int, double>>{
        for (var i = 0; i < count; i++) i: <int, double>{},
      },
      inDegree = List<int>.filled(count, 0),
      outDegree = List<int>.filled(count, 0);

  factory _Projection.of(
    List<PlanLayoutChildSpec> children,
    List<PlanEdge> edges,
    PlanFlowOverlay? activeFlow,
  ) {
    final childOf = <String, int>{};
    void index(PlanNode node, int i) {
      childOf[node.id] = i;
      for (final c in node.children) {
        index(c, i);
      }
    }

    for (var i = 0; i < children.length; i++) {
      index(children[i].node, i);
    }

    final p = _Projection._(children.length);
    final byPair = <(int, int), PlanLayoutLink>{};
    void add(int from, int to, double weight, {required bool directed}) {
      final key = from < to ? (from, to) : (to, from);
      final link = byPair[key];
      if (link == null) {
        byPair[key] = PlanLayoutLink(u: key.$1, v: key.$2, weight: weight);
      } else {
        link.weight += weight;
        link.multiplicity += 1;
      }
      if (directed) {
        p.directed[from]![to] = (p.directed[from]![to] ?? 0.0) + weight;
      }
    }

    final seen = <(int, int)>{};
    for (final e in edges) {
      final u = childOf[e.sourceNodeId];
      final v = childOf[e.targetNodeId];
      if (u == null || v == null || u == v) continue;
      add(u, v, switch (e.kind) {
        PlanEdgeKind.dddRelation => 2.0,
        PlanEdgeKind.c4Flow => 1.5,
        PlanEdgeKind.dependency => 1.2,
        PlanEdgeKind.realization => 1.0,
      }, directed: !e.isSymmetric);
      if (seen.add((u, v))) {
        p.outDegree[u]++;
        p.inDegree[v]++;
      }
    }
    p.drawnLinks = byPair.values.toList();

    if (activeFlow != null) {
      for (var i = 0; i < activeFlow.steps.length - 1; i++) {
        final a = childOf[activeFlow.steps[i].nodeId];
        final b = childOf[activeFlow.steps[i + 1].nodeId];
        if (a == null || b == null || a == b) continue;
        add(a, b, 3.0, directed: true);
      }
    }
    p.links = byPair.values.toList();
    return p;
  }

  /// Liens guidant le placement (relations et parcours actif).
  late final List<PlanLayoutLink> links;

  /// Liens dessinés, seuls mesurés.
  late final List<PlanLayoutLink> drawnLinks;

  final Map<int, Map<int, double>> directed;
  final List<int> inDegree;
  final List<int> outDegree;

  int degree(int i) => inDegree[i] + outDegree[i];
}

/// Disposition mémorisée, hors décalages manuels.
class _MemoEntry {
  _MemoEntry({
    required this.children,
    required this.edges,
    required this.plan,
    required this.activeFlow,
    required this.previous,
    required this.padLeft,
    required this.headerHeight,
    required this.polish,
    required this.result,
  });

  final List<PlanLayoutChildSpec> children;
  final List<PlanEdge> edges;
  final PlanLayoutPlan plan;
  final PlanFlowOverlay? activeFlow;
  final Map<String, Offset>? previous;
  final double padLeft;
  final double headerHeight;
  final bool polish;
  final PlanContainerLayoutResult result;

  bool matches(_MemoEntry o) {
    if (!identical(edges, o.edges) ||
        !identical(activeFlow, o.activeFlow) ||
        !identical(previous, o.previous) ||
        padLeft != o.padLeft ||
        headerHeight != o.headerHeight ||
        polish != o.polish ||
        children.length != o.children.length ||
        plan != o.plan) {
      return false;
    }
    for (var i = 0; i < children.length; i++) {
      if (!identical(children[i].node, o.children[i].node) ||
          children[i].size != o.children[i].size) {
        return false;
      }
    }
    return true;
  }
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

/// Coût d'un ordre de couches, avec les liens rangés une fois pour toutes par
/// intervalle entre couches voisines.
class _LayerOrderCost {
  _LayerOrderCost(
    List<PlanLayoutLink> segments,
    Map<int, int> layerOf,
    int layerCount,
    int nodeCount,
  ) : _between = List.generate(layerCount, (_) => <(int, int)>[]),
      _pos = List<int>.filled(nodeCount, 0),
      _norm = List<double>.filled(nodeCount, 0.0),
      _segments = segments {
    for (final s in segments) {
      final lu = layerOf[s.u]!;
      final lv = layerOf[s.v]!;
      if (lu == lv) {
        _sameLayer.add(s);
      } else if ((lu - lv).abs() == 1) {
        _between[math.min(lu, lv)].add(lu < lv ? (s.u, s.v) : (s.v, s.u));
      }
    }
  }

  final List<PlanLayoutLink> _segments;
  final List<List<(int, int)>> _between;
  final List<PlanLayoutLink> _sameLayer = <PlanLayoutLink>[];
  final List<int> _pos;
  final List<double> _norm;

  double of(List<List<int>> layers) {
    for (final layer in layers) {
      for (var i = 0; i < layer.length; i++) {
        _pos[layer[i]] = i;
        _norm[layer[i]] = (i + 0.5) / layer.length;
      }
    }
    var cost = 0.0;
    for (final bucket in _between) {
      for (var i = 0; i < bucket.length; i++) {
        final (u1, l1) = bucket[i];
        for (var j = i + 1; j < bucket.length; j++) {
          final (u2, l2) = bucket[j];
          if ((_pos[u1] - _pos[u2]) * (_pos[l1] - _pos[l2]) < 0) cost += 1000.0;
        }
      }
    }
    for (final s in _segments) {
      cost += 15.0 * (_norm[s.u] - _norm[s.v]).abs() * s.weight;
    }
    for (final s in _sameLayer) {
      final span = (_pos[s.u] - _pos[s.v]).abs();
      if (span > 1) cost += 250.0 * (span - 1) * s.weight;
    }
    return cost;
  }
}

/// Positions d'un graphe en couches, dans le repère haut → bas.
typedef _PlacedLayers = ({
  Map<int, Offset> centers,
  List<double> tops,
  List<double> heights,
  bool isWarm,
});

/// Graphe en couches dont chaque lien long est découpé en maillons par des
/// points de passage (taille vide), un par couche traversée.
class _LayeredGraph {
  _LayeredGraph(
    List<List<int>> base,
    List<PlanLayoutLink> links,
    List<Size> cardSizes,
    List<double> cardInWeight,
  ) : layers = [for (final l in base) List<int>.of(l)],
      sizes = List<Size>.of(cardSizes),
      inWeight = List<double>.of(cardInWeight) {
    var memberCount = 0;
    for (var l = 0; l < layers.length; l++) {
      memberCount += layers[l].length;
      for (final idx in layers[l]) {
        layerOf[idx] = l;
      }
    }
    int span(PlanLayoutLink l) => (layerOf[l.u]! - layerOf[l.v]!).abs();
    // Budget servi aux liens courts d'abord, pour ne pas élargir démesurément
    // un graphe dense
    var budget = math.max(60, memberCount * 3);
    final sorted = List<PlanLayoutLink>.of(links)
      ..sort((a, b) {
        final cmp = span(a).compareTo(span(b));
        if (cmp != 0) return cmp;
        final u = a.u.compareTo(b.u);
        return u != 0 ? u : a.v.compareTo(b.v);
      });
    for (final link in sorted) {
      final needed = span(link) - 1;
      if (needed <= 0 || needed > budget) {
        segments.add(link);
        continue;
      }
      budget -= needed;
      final step = layerOf[link.v]! > layerOf[link.u]! ? 1 : -1;
      final chain = <int>[];
      var from = link.u;
      for (var l = layerOf[link.u]! + step; l != layerOf[link.v]!; l += step) {
        final dummy = sizes.length;
        sizes.add(const Size(20.0, 0.0));
        inWeight.add(link.weight);
        layers[l].add(dummy);
        layerOf[dummy] = l;
        // Un maillon entre deux passages pèse plus lourd : il reste droit
        segments.add(
          PlanLayoutLink(
            u: from,
            v: dummy,
            weight: link.weight * (chain.isEmpty ? 2.0 : 6.0),
          ),
        );
        chain.add(dummy);
        from = dummy;
      }
      segments.add(
        PlanLayoutLink(u: from, v: link.v, weight: link.weight * 2.0),
      );
      chains.add((link, chain));
    }
    for (final idx in layerOf.keys) {
      adj[idx] = <int, double>{};
    }
    for (final s in segments) {
      adj[s.u]![s.v] = (adj[s.u]![s.v] ?? 0.0) + s.weight;
      adj[s.v]![s.u] = (adj[s.v]![s.u] ?? 0.0) + s.weight;
    }
  }

  final List<List<int>> layers;
  final List<Size> sizes;
  final List<double> inWeight;
  final Map<int, int> layerOf = <int, int>{};
  final List<PlanLayoutLink> segments = <PlanLayoutLink>[];
  final List<(PlanLayoutLink, List<int>)> chains =
      <(PlanLayoutLink, List<int>)>[];
  final Map<int, Map<int, double>> adj = <int, Map<int, double>>{};

  late final _LayerOrderCost orderCost = _LayerOrderCost(
    segments,
    layerOf,
    layers.length,
    sizes.length,
  );
}

/// Moteur pur de disposition intelligente des boîtes d'un conteneur du Plan.
abstract final class ArchitecturePlanAutoLayout {
  static const double _smartColGap = 44.0;
  static const double _smartRowGap = 78.0;
  static const double _isolatedGap = 24.0;
  static const double _compactGap = 30.0;

  static const int _memoCapacity = 6;
  static final List<_MemoEntry> _memo = <_MemoEntry>[];

  /// Calcule les positions `(dx, dy)` des [children] d'un conteneur du Plan par
  /// couches orientées, en projetant les [edges] (et un éventuel [activeFlow])
  /// sur les sous-arbres de chaque enfant.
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
    Map<String, Offset>? previousCenters,
  }) {
    final projection = _Projection.of(children, edges, activeFlow);
    final plan = PlanLayoutPlan(
      orientation: orientation,
      colGap: colGapOverride,
      rowGap: rowGapOverride,
    );
    return _buildResult(
      children: children,
      interior: _layoutInterior(
        children: children,
        regulars: [for (var i = 0; i < children.length; i++) i],
        projection: projection,
        plan: plan,
        padLeft: padLeft,
        headerHeight: headerHeight,
        previous: previousCenters,
        maxNodesPerLayer: maxNodesPerLayer,
      ),
      projection: projection,
      plan: plan,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
  }

  /// Met en page les [children] selon un [PlanLayoutPlan] structuré (algorithme,
  /// couloirs sémantiques IA, Rails Hubs, orientation, espacements et décalages
  /// manuels drag-and-drop). Garantit 0 chevauchement entre boîtes avant
  /// décalages manuels.
  ///
  /// [previousCenters] (voir [PlanContainerLayoutResult.baseCentersByKey]) sert
  /// de point de départ aux algorithmes ELK et Organique, pour que la vue bouge
  /// peu quand le graphe change légèrement.
  static PlanContainerLayoutResult layoutWithPlan({
    required List<PlanLayoutChildSpec> children,
    required List<PlanEdge> edges,
    required PlanLayoutPlan plan,
    PlanFlowOverlay? activeFlow,
    double padLeft = 16.0,
    double headerHeight = 56.0,
    bool polishAdjacentSwaps = true,
    Map<String, Offset>? previousCenters,
  }) {
    // Les déplacements à la souris ne changent pas la disposition de base : elle
    // est mémorisée pour rester fluide pendant le glisser-déposer.
    final basePlan = plan.withoutManualAdjustments();
    final probe = _MemoEntry(
      children: children,
      edges: edges,
      plan: basePlan,
      activeFlow: activeFlow,
      previous: previousCenters,
      padLeft: padLeft,
      headerHeight: headerHeight,
      polish: polishAdjacentSwaps,
      result: PlanContainerLayoutResult(
        childOffsets: const <Offset>[],
        contentSize: Size.zero,
        usedSmartLayout: false,
      ),
    );
    PlanContainerLayoutResult? base;
    for (final entry in _memo) {
      if (entry.matches(probe)) {
        base = entry.result;
        break;
      }
    }
    final projection = _Projection.of(children, edges, activeFlow);
    if (base == null) {
      base = _computeBase(
        children: children,
        projection: projection,
        plan: basePlan,
        padLeft: padLeft,
        headerHeight: headerHeight,
        polish: polishAdjacentSwaps,
        previous: previousCenters,
      );
      if (_memo.length >= _memoCapacity) _memo.removeAt(0);
      _memo.add(
        _MemoEntry(
          children: List<PlanLayoutChildSpec>.of(children),
          edges: edges,
          plan: basePlan,
          activeFlow: activeFlow,
          previous: previousCenters,
          padLeft: padLeft,
          headerHeight: headerHeight,
          polish: polishAdjacentSwaps,
          result: base,
        ),
      );
    }
    return _applyManualOffsets(
      base: base,
      children: children,
      projection: projection,
      plan: plan,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
  }

  /// Vrai si les boîtes portent une colonne amont/aval (vue centrée sur un
  /// pivot ou chemin A→B).
  static bool hasSignedColumns(List<PlanLayoutChildSpec> children) =>
      children.length >= 2 &&
      children.any((c) => c.node.hopSignedColumn != null);

  /// Dispose les [children] en colonnes Amont ← Pivot(s) → Aval, sans
  /// optimisation : l'ordre des colonnes porte le sens de lecture.
  static PlanContainerLayoutResult layoutSignedColumns({
    required List<PlanLayoutChildSpec> children,
    required List<PlanEdge> edges,
    required PlanLayoutPlan plan,
    double padLeft = 16.0,
    double headerHeight = 56.0,
  }) {
    const colGap = 72.0;
    const rowGap = 20.0;
    final columns = <int, List<int>>{};
    for (var i = 0; i < children.length; i++) {
      columns
          .putIfAbsent(children[i].node.hopSignedColumn ?? 0, () => <int>[])
          .add(i);
    }
    double heightOf(List<int> column) =>
        column.fold<double>(0.0, (h, i) => h + children[i].size.height) +
        (column.length - 1) * rowGap;
    final tallest = columns.values.map(heightOf).fold<double>(0.0, math.max);
    final interior = _Interior(
      offsets: List<Offset>.filled(children.length, Offset.zero),
      centers: <int, Offset>{},
      maxRight: padLeft,
      maxBottom: headerHeight + tallest,
    );
    var x = padLeft;
    for (final col in columns.keys.toList()..sort()) {
      final column = columns[col]!;
      final width = column.fold<double>(
        0.0,
        (w, i) => math.max(w, children[i].size.width),
      );
      var y = headerHeight + (tallest - heightOf(column)) / 2.0;
      for (final i in column) {
        final sz = children[i].size;
        interior.offsets[i] = Offset(x + (width - sz.width) / 2.0, y);
        interior.centers[i] = Offset(x + width / 2.0, y + sz.height / 2.0);
        y += sz.height + rowGap;
      }
      interior.maxRight = x + width;
      x += width + colGap;
    }
    return _buildResult(
      children: children,
      interior: interior,
      projection: _Projection.of(children, edges, null),
      plan: plan,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
  }

  static PlanContainerLayoutResult _computeBase({
    required List<PlanLayoutChildSpec> children,
    required _Projection projection,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
    required bool polish,
    required Map<String, Offset>? previous,
  }) {
    final sides = _resolveHubRails(children, projection, plan);
    final regulars = <int>[
      for (var i = 0; i < children.length; i++)
        if (!sides.containsKey(i)) i,
    ];
    final interior =
        plan.algorithm == PlanLayoutAlgorithm.elkTala && plan.lanes.isNotEmpty
        ? _layoutLanesInterior(
            children: children,
            regulars: regulars,
            links: _linksWithin(projection.links, regulars),
            plan: plan,
            padLeft: padLeft,
            headerHeight: headerHeight,
            polish: polish,
          )
        : _layoutInterior(
            children: children,
            regulars: regulars,
            projection: projection,
            plan: plan,
            padLeft: padLeft,
            headerHeight: headerHeight,
            previous: previous,
            hubSides: sides,
          );
    return _buildResult(
      children: children,
      interior: interior,
      projection: projection,
      plan: plan,
      padLeft: padLeft,
      headerHeight: headerHeight,
      hubSides: sides,
    );
  }

  static List<PlanLayoutLink> _linksWithin(
    List<PlanLayoutLink> links,
    List<int> members,
  ) {
    final set = members.toSet();
    return [
      for (final l in links)
        if (set.contains(l.u) && set.contains(l.v)) l,
    ];
  }

  /// Identifie les hubs promus en Rail Transverse et le bord de chacun.
  static Map<int, PlanHubRailSide> _resolveHubRails(
    List<PlanLayoutChildSpec> children,
    _Projection projection,
    PlanLayoutPlan plan,
  ) {
    final n = children.length;
    final keys = plan.allHubRailEntityKeys;
    final hubs = <int>{};
    final sides = <int, PlanHubRailSide>{};
    for (var i = 0; i < n; i++) {
      final ck = children[i].node.canonicalEntityKey;
      final id = children[i].node.id;
      if ((ck != null && keys.contains(ck)) || keys.contains(id)) {
        hubs.add(i);
        final explicit =
            (ck != null ? plan.hubRailSides[ck] : null) ??
            plan.hubRailSides[id];
        if (explicit != null) sides[i] = explicit;
      }
    }
    if (plan.autoDetectHubRail && n >= 5) {
      final candidates =
          <int>[
            for (var i = 0; i < n; i++)
              if (!hubs.contains(i) && projection.degree(i) >= 4) i,
          ]..sort((a, b) {
            final cmp = projection.degree(b).compareTo(projection.degree(a));
            return cmp != 0 ? cmp : a.compareTo(b);
          });
      for (final idx in candidates.take(2)) {
        if (hubs.length < math.max(1, n - 2)) hubs.add(idx);
      }
    }
    final used = sides.values.toSet();
    for (final idx in hubs.toList()..sort()) {
      if (sides.containsKey(idx)) continue;
      final inc = projection.inDegree[idx];
      final out = projection.outDegree[idx];
      final PlanHubRailSide chosen;
      if (out >= 3 && out >= inc * 2 && !used.contains(PlanHubRailSide.left)) {
        chosen = PlanHubRailSide.left;
      } else if (inc >= 3 &&
          inc >= out * 2 &&
          !used.contains(PlanHubRailSide.right)) {
        chosen = PlanHubRailSide.right;
      } else if (!used.contains(PlanHubRailSide.bottom)) {
        chosen = PlanHubRailSide.bottom;
      } else if (!used.contains(PlanHubRailSide.top)) {
        chosen = PlanHubRailSide.top;
      } else {
        chosen = PlanHubRailSide.bottom;
      }
      sides[idx] = chosen;
      used.add(chosen);
    }
    return sides;
  }

  /// Place les [regulars] avec l'algorithme de [plan], les boîtes sans lien
  /// étant rangées à part en bande compacte.
  static _Interior _layoutInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required _Projection projection,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
    required Map<String, Offset>? previous,
    Map<int, PlanHubRailSide> hubSides = const <int, PlanHubRailSide>{},
    int maxNodesPerLayer = 5,
  }) {
    final links = _linksWithin(projection.links, regulars);
    if (plan.algorithm == PlanLayoutAlgorithm.bentoPos && regulars.isNotEmpty) {
      return _layoutBentoPosInterior(
        children: children,
        regulars: regulars,
        regularEdges: links,
        inDegAll: projection.inDegree,
        outDegAll: projection.outDegree,
        plan: plan,
        padLeft: padLeft,
        headerHeight: headerHeight,
      );
    }
    if (links.isEmpty) {
      return _layoutCompactGrid(
        children: children,
        members: regulars,
        padLeft: padLeft,
        headerHeight: headerHeight,
      );
    }
    final linkedSet = <int>{
      for (final l in links) ...[l.u, l.v],
    };
    final linked = <int>[
      for (final i in regulars)
        if (linkedSet.contains(i)) i,
    ];
    final interior = switch (plan.algorithm) {
      PlanLayoutAlgorithm.radial => _layoutRadialInterior(
        children: children,
        regulars: linked,
        regularEdges: links,
        projection: projection,
        plan: plan,
        padLeft: padLeft,
        headerHeight: headerHeight,
      ),
      PlanLayoutAlgorithm.forceOrganic => _layoutForceOrganicInterior(
        children: children,
        regulars: linked,
        links: links,
        plan: plan,
        padLeft: padLeft,
        headerHeight: headerHeight,
        previous: previous,
      ),
      PlanLayoutAlgorithm.orthogonalPlanar => _layoutOrthogonalPlanarInterior(
        children: children,
        regulars: linked,
        regularEdges: links,
        projection: projection,
        plan: plan,
        padLeft: padLeft,
        headerHeight: headerHeight,
      ),
      PlanLayoutAlgorithm.elkTala ||
      PlanLayoutAlgorithm.bentoPos => _layoutLayeredInterior(
        children: children,
        members: linked,
        links: links,
        projection: projection,
        hubSides: hubSides,
        plan: plan,
        padLeft: padLeft,
        headerHeight: headerHeight,
        previous: previous,
        maxNodesPerLayer: maxNodesPerLayer,
      ),
    };
    _appendIsolatedBand(
      interior: interior,
      isolated: [
        for (final i in regulars)
          if (!linkedSet.contains(i)) i,
      ],
      children: children,
      padLeft: padLeft,
    );
    return interior;
  }

  /// Range les boîtes sans lien sous le graphe, où aucune flèche ne passe.
  static void _appendIsolatedBand({
    required _Interior interior,
    required List<int> isolated,
    required List<PlanLayoutChildSpec> children,
    required double padLeft,
  }) {
    if (isolated.isEmpty) return;
    var area = 0.0;
    for (final idx in isolated) {
      final sz = children[idx].size;
      area += (sz.width + _isolatedGap) * (sz.height + _isolatedGap);
    }
    final lineWidth = math.max(
      interior.maxRight - padLeft,
      math.sqrt(area * 16.0 / 9.0),
    );
    var x = padLeft;
    var y = interior.maxBottom + (_smartRowGap * 0.7).roundToDouble();
    var rowH = 0.0;
    for (final idx in isolated) {
      final sz = children[idx].size;
      if (x > padLeft && x - padLeft + sz.width > lineWidth) {
        x = padLeft;
        y += rowH + _isolatedGap;
        rowH = 0.0;
      }
      interior.offsets[idx] = Offset(x, y);
      interior.centers[idx] = Offset(x + sz.width / 2, y + sz.height / 2);
      interior.maxRight = math.max(interior.maxRight, x + sz.width);
      interior.maxBottom = math.max(interior.maxBottom, y + sz.height);
      x += sz.width + _isolatedGap;
      rowH = math.max(rowH, sz.height);
    }
  }

  /// Cale des centres libres à `(padLeft, headerHeight)`.
  static _Interior _interiorFromCenters({
    required Map<int, Offset> raw,
    required List<PlanLayoutChildSpec> children,
    required double padLeft,
    required double headerHeight,
  }) {
    var minLeft = double.infinity;
    var minTop = double.infinity;
    raw.forEach((idx, c) {
      minLeft = math.min(minLeft, c.dx - children[idx].size.width * 0.5);
      minTop = math.min(minTop, c.dy - children[idx].size.height * 0.5);
    });
    final result = _Interior(
      offsets: List<Offset>.filled(children.length, Offset.zero),
      centers: <int, Offset>{},
      maxRight: padLeft,
      maxBottom: headerHeight,
    );
    raw.forEach((idx, c) {
      final sz = children[idx].size;
      final topLeft = Offset(
        (c.dx - sz.width * 0.5 - minLeft + padLeft).roundToDouble(),
        (c.dy - sz.height * 0.5 - minTop + headerHeight).roundToDouble(),
      );
      result.offsets[idx] = topLeft;
      result.centers[idx] = topLeft + Offset(sz.width * 0.5, sz.height * 0.5);
      result.maxRight = math.max(result.maxRight, topLeft.dx + sz.width);
      result.maxBottom = math.max(result.maxBottom, topLeft.dy + sz.height);
    });
    return result;
  }

  static PlanContainerLayoutResult _buildResult({
    required List<PlanLayoutChildSpec> children,
    required _Interior interior,
    required _Projection projection,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
    Map<int, PlanHubRailSide> hubSides = const <int, PlanHubRailSide>{},
  }) {
    final overrides = _frameWithHubRails(
      interior: interior,
      hubSides: hubSides,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
    final sidesById = <String, PlanHubRailSide>{
      for (final e in hubSides.entries) children[e.key].node.id: e.value,
    };
    return PlanContainerLayoutResult(
      childOffsets: interior.offsets,
      contentSize: Size(
        math.max(0.0, interior.maxRight - padLeft),
        math.max(0.0, interior.maxBottom - headerHeight),
      ),
      usedSmartLayout:
          projection.links.isNotEmpty ||
          hubSides.isNotEmpty ||
          plan.lanes.isNotEmpty ||
          plan.algorithm != PlanLayoutAlgorithm.elkTala,
      measure: () => _measureDrawn(
        children: children,
        offsets: interior.offsets,
        overrides: overrides,
        projection: projection,
        plan: plan,
        hubSidesById: sidesById,
        waypoints: interior.waypoints,
      ),
      laneBackdrops: interior.backdrops,
      hubRailNodeIds: sidesById.keys.toSet(),
      hubRailSidesByNodeId: sidesById,
      childSizeOverrides: overrides,
      dummyWaypointsByPair: interior.waypoints,
      baseCentersByKey: <String, Offset>{
        for (final e in interior.centers.entries)
          children[e.key].stableKey: e.value,
      },
    );
  }

  static PlanLayoutMetrics _measureDrawn({
    required List<PlanLayoutChildSpec> children,
    required List<Offset> offsets,
    required Map<int, Size> overrides,
    required _Projection projection,
    required PlanLayoutPlan plan,
    required Map<String, PlanHubRailSide> hubSidesById,
    required Map<String, List<Offset>> waypoints,
  }) {
    if (projection.drawnLinks.isEmpty) return PlanLayoutMetrics.zero;
    final rects = <Rect>[
      for (var i = 0; i < children.length; i++)
        offsets[i] & (overrides[i] ?? children[i].size),
    ];
    return PlanEdgeGeometry.measure(
      titles: [for (final c in children) c.node.title],
      rects: rects,
      links: projection.drawnLinks,
      polylines: PlanEdgeGeometry.polylinesFor(
        ids: [for (final c in children) c.node.id],
        rects: rects,
        links: projection.drawnLinks,
        plan: plan,
        hubSidesById: hubSidesById,
        waypointsByPair: waypoints,
      ),
    );
  }

  static void _addWaypoints(
    Map<String, List<Offset>> into,
    PlanNode from,
    PlanNode to,
    List<Offset> points,
  ) {
    into['${from.id}->${to.id}'] = points;
    into['${to.id}->${from.id}'] = points.reversed.toList();
  }

  /// Évalue les 5 [PlanLayoutAlgorithm] sur [children] et [edges], triés du
  /// meilleur au moins bon score composite.
  ///
  /// Les décalages manuels de [basePlan] sont ignorés : ils ne valent que pour
  /// l'algorithme sur lequel ils ont été faits. Sauf rails choisis à la main,
  /// ELK est essayé avec et sans Rails Hubs automatiques, et la meilleure
  /// variante est retenue. [curveStyleFor] précise le style de liens qui
  /// accompagnera chaque algorithme (par défaut celui de [basePlan]).
  /// [measureScene] mesure la scène entière, liens entre boîtes imbriquées
  /// compris ; sans lui, seuls les liens entre [children] comptent.
  static List<PlanAlgorithmBenchmark> benchmarkAlgorithms({
    required List<PlanLayoutChildSpec> children,
    required List<PlanEdge> edges,
    PlanLayoutPlan? basePlan,
    bool hasPivotScope = false,
    PlanEdgeCurveStyle Function(PlanLayoutAlgorithm algorithm)? curveStyleFor,
    PlanLayoutMetrics Function(PlanLayoutPlan plan)? measureScene,
  }) {
    final seed =
        (basePlan ??
                PlanLayoutPlan(orientation: PlanLayoutOrientation.leftToRight))
            .withoutManualAdjustments();
    final density = children.length > 1 ? edges.length / children.length : 0.0;

    PlanAlgorithmBenchmark run(PlanLayoutAlgorithm algo, bool autoRails) {
      final plan = seed.copyWith(
        algorithm: algo,
        autoDetectHubRail: autoRails,
        edgeCurveStyle: curveStyleFor?.call(algo),
      );
      final laid = layoutWithPlan(children: children, edges: edges, plan: plan);
      final metrics = measureScene?.call(plan) ?? laid.metrics;
      return PlanAlgorithmBenchmark(
        algorithm: algo,
        crossingCount: metrics.crossings,
        boxOverlapCount: metrics.boxOverlaps,
        totalEdgeLength: metrics.totalLength,
        contentSize: laid.contentSize,
        autoDetectHubRail: autoRails,
        cardArea: children.fold(
          0.0,
          (a, c) => a + c.size.width * c.size.height,
        ),
        topologyBonus: switch (algo) {
          // Autour d'un pivot, des anneaux aérés valent deux croisements
          PlanLayoutAlgorithm.radial =>
            hasPivotScope ? -2 * PlanLayoutMetrics.crossingCost : 0.0,
          PlanLayoutAlgorithm.bentoPos => density < 0.75 ? -2500.0 : 0.0,
          PlanLayoutAlgorithm.forceOrganic => density >= 2.2 ? -1800.0 : 0.0,
          PlanLayoutAlgorithm.orthogonalPlanar =>
            (density >= 1.3 && density < 2.4) ? -1200.0 : 0.0,
          PlanLayoutAlgorithm.elkTala =>
            (!hasPivotScope && density >= 0.6 && density < 2.2) ? -1500.0 : 0.0,
        },
      );
    }

    final results = <PlanAlgorithmBenchmark>[];
    for (final algo in PlanLayoutAlgorithm.values) {
      var best = run(algo, seed.autoDetectHubRail);
      if (algo == PlanLayoutAlgorithm.elkTala &&
          seed.allHubRailEntityKeys.isEmpty) {
        final other = run(algo, !seed.autoDetectHubRail);
        if (other.compositeScore < best.compositeScore) best = other;
      }
      results.add(best);
    }
    results.sort((a, b) => a.compositeScore.compareTo(b.compositeScore));
    return results;
  }

  /// Encadre [interior] par les Rails Hubs sur les 4 bords et retourne leurs
  /// dimensions.
  static Map<int, Size> _frameWithHubRails({
    required _Interior interior,
    required Map<int, PlanHubRailSide> hubSides,
    required double padLeft,
    required double headerHeight,
  }) {
    if (hubSides.isEmpty) return const <int, Size>{};
    const hRailHeight = 58.0;
    const vRailWidth = 68.0;
    const railGap = 16.0;
    const railMargin = 50.0;

    final ordered = hubSides.keys.toList()..sort();
    List<int> on(PlanHubRailSide side) => [
      for (final idx in ordered)
        if (hubSides[idx] == side) idx,
    ];
    double thickness(int count, double each) =>
        count == 0 ? 0.0 : count * each + (count - 1) * railGap + railMargin;

    final delta = Offset(
      thickness(on(PlanHubRailSide.left).length, vRailWidth),
      thickness(on(PlanHubRailSide.top).length, hRailHeight),
    );
    final main =
        (Offset(padLeft, headerHeight) + delta) &
        Size(
          math.max(520.0, interior.maxRight - padLeft),
          math.max(220.0, interior.maxBottom - headerHeight),
        );

    if (delta != Offset.zero) {
      for (final idx in interior.centers.keys.toList()) {
        interior.offsets[idx] += delta;
        interior.centers[idx] = interior.centers[idx]! + delta;
      }
      for (var b = 0; b < interior.backdrops.length; b++) {
        interior.backdrops[b] = PlanLaneBackdrop(
          title: interior.backdrops[b].title,
          rect: interior.backdrops[b].rect.shift(delta),
        );
      }
      interior.waypoints.updateAll(
        (_, pts) => [for (final p in pts) p + delta],
      );
    }
    interior.maxRight = main.right;
    interior.maxBottom = main.bottom;

    final overrides = <int, Size>{};
    void place(int idx, Rect rect) {
      overrides[idx] = rect.size;
      interior.offsets[idx] = rect.topLeft;
      interior.centers[idx] = rect.center;
      interior.maxRight = math.max(interior.maxRight, rect.right);
      interior.maxBottom = math.max(interior.maxBottom, rect.bottom);
    }

    for (final (k, idx) in on(PlanHubRailSide.top).indexed) {
      final y = headerHeight + k * (hRailHeight + railGap);
      place(idx, Rect.fromLTWH(main.left, y, main.width, hRailHeight));
    }
    for (final (k, idx) in on(PlanHubRailSide.bottom).indexed) {
      final y = main.bottom + railMargin + k * (hRailHeight + railGap);
      place(idx, Rect.fromLTWH(main.left, y, main.width, hRailHeight));
    }
    for (final (k, idx) in on(PlanHubRailSide.left).indexed) {
      final x = padLeft + k * (vRailWidth + railGap);
      place(idx, Rect.fromLTWH(x, main.top, vRailWidth, main.height));
    }
    for (final (k, idx) in on(PlanHubRailSide.right).indexed) {
      final x = main.right + railMargin + k * (vRailWidth + railGap);
      place(idx, Rect.fromLTWH(x, main.top, vRailWidth, main.height));
    }
    return overrides;
  }

  /// Écarte les boîtes qui se chevauchent. Si la relaxation ne converge pas,
  /// chaque boîte encore en conflit descend jusqu'à un emplacement libre.
  static void _separate({
    required Map<int, Offset> centers,
    required List<PlanLayoutChildSpec> children,
    required double gap,
  }) {
    final ids = centers.keys.toList()..sort();
    for (var iter = 0; iter < 120; iter++) {
      var moved = false;
      for (var a = 0; a < ids.length; a++) {
        final ia = ids[a];
        final szA = children[ia].size;
        for (var b = a + 1; b < ids.length; b++) {
          final ib = ids[b];
          final szB = children[ib].size;
          final reqX = (szA.width + szB.width) * 0.5 + gap;
          final reqY = (szA.height + szB.height) * 0.5 + gap;
          final d = centers[ib]! - centers[ia]!;
          if (d.dx.abs() >= reqX || d.dy.abs() >= reqY) continue;
          final penX = reqX - d.dx.abs();
          final penY = reqY - d.dy.abs();
          final push = penX / reqX <= penY / reqY
              ? Offset((penX * 0.5 + 0.5) * (d.dx >= 0 ? 1.0 : -1.0), 0.0)
              : Offset(0.0, (penY * 0.5 + 0.5) * (d.dy >= 0 ? 1.0 : -1.0));
          centers[ia] = centers[ia]! - push;
          centers[ib] = centers[ib]! + push;
          moved = true;
        }
      }
      if (!moved) return;
    }

    ids.sort((a, b) {
      final cmp = centers[a]!.dy.compareTo(centers[b]!.dy);
      return cmp != 0 ? cmp : a.compareTo(b);
    });
    for (var k = 1; k < ids.length; k++) {
      final own = children[ids[k]].size;
      var settled = false;
      while (!settled) {
        settled = true;
        for (var p = 0; p < k; p++) {
          final other = children[ids[p]].size;
          final c = centers[ids[k]]!;
          final o = centers[ids[p]]!;
          final reqY = (own.height + other.height) * 0.5 + gap;
          if ((c.dx - o.dx).abs() < (own.width + other.width) * 0.5 + gap &&
              (c.dy - o.dy).abs() < reqY - 1e-6) {
            centers[ids[k]] = Offset(c.dx, o.dy + reqY);
            settled = false;
          }
        }
      }
    }
  }

  /// Algorithme 1 : **couches orientées** (Sugiyama) dans les deux sens. Un
  /// lien sautant des couches y réserve un passage, retourné en `waypoints`.
  ///
  /// Le calcul se fait toujours de haut en bas ; Gauche → Droite transpose les
  /// tailles en entrée et les positions en sortie.
  static _Interior _layoutLayeredInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> members,
    required List<PlanLayoutLink> links,
    required _Projection projection,
    required Map<int, PlanHubRailSide> hubSides,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
    required Map<String, Offset>? previous,
    required int maxNodesPerLayer,
  }) {
    final directed = projection.directed;
    final n = children.length;
    final flip = plan.orientation == PlanLayoutOrientation.leftToRight;

    final memberSet = members.toSet();
    final inWeight = List<double>.filled(n, 0.0);
    final outWeight = List<double>.filled(n, 0.0);
    for (final u in members) {
      directed[u]!.forEach((v, w) {
        if (!memberSet.contains(v)) return;
        outWeight[u] += w;
        inWeight[v] += w;
      });
    }
    final assigned = _assignLayers(
      connected: members,
      children: children,
      directedWeights: directed,
      inWeight: inWeight,
      outWeight: outWeight,
      maxNodesPerLayer: maxNodesPerLayer,
    );
    final cardSizes = <Size>[
      for (final c in children) flip ? c.size.flipped : c.size,
    ];
    final graph = _LayeredGraph(assigned, links, cardSizes, inWeight);
    // Le meilleur ordre théorique n'est pas toujours le plus lisible une fois
    // les courbes tracées : les finalistes sont départagés sur leur dessin.
    _Interior? best;
    var bestScore = double.infinity;
    final finalists = _placeLayeredGraph(
      graph: graph,
      children: children,
      previous: previous,
      vertical: flip,
      colGap: plan.colGap ?? _smartColGap,
      rowGap: plan.rowGap ?? _smartRowGap,
    );
    for (final placed in finalists) {
      final interior = _layeredInterior(
        graph: graph,
        placed: placed,
        members: members,
        children: children,
        flip: flip,
        padLeft: padLeft,
        headerHeight: headerHeight,
      );
      if (finalists.length == 1) return interior;
      final score =
          _drawnCost(
            interior: interior,
            children: children,
            projection: projection,
            plan: plan,
            hubSides: hubSides,
          ) -
          (placed.isWarm ? PlanLayoutMetrics.crossingCost : 0.0);
      if (score + 1.0 < bestScore) {
        best = interior;
        bestScore = score;
      }
    }
    return best!;
  }

  /// Coût d'un placement partiel, mesuré sur les tracés dessinés une fois les
  /// Rails Hubs ajoutés autour. [interior] n'est pas modifié.
  static double _drawnCost({
    required _Interior interior,
    required List<PlanLayoutChildSpec> children,
    required _Projection projection,
    required PlanLayoutPlan plan,
    required Map<int, PlanHubRailSide> hubSides,
  }) {
    final framed = _Interior(
      offsets: List<Offset>.of(interior.offsets),
      centers: Map<int, Offset>.of(interior.centers),
      waypoints: Map<String, List<Offset>>.of(interior.waypoints),
      maxRight: interior.maxRight,
      maxBottom: interior.maxBottom,
    );
    final overrides = _frameWithHubRails(
      interior: framed,
      hubSides: hubSides,
      padLeft: 0.0,
      headerHeight: 0.0,
    );
    final placed = framed.centers.keys.toList();
    final local = <int, int>{for (final (k, i) in placed.indexed) i: k};
    final rects = [
      for (final i in placed)
        framed.offsets[i] & (overrides[i] ?? children[i].size),
    ];
    final links = [
      for (final l in projection.drawnLinks)
        if (local.containsKey(l.u) && local.containsKey(l.v))
          PlanLayoutLink(u: local[l.u]!, v: local[l.v]!),
    ];
    return PlanEdgeGeometry.measure(
      titles: [for (final i in placed) children[i].node.title],
      rects: rects,
      links: links,
      polylines: PlanEdgeGeometry.polylinesFor(
        ids: [for (final i in placed) children[i].node.id],
        rects: rects,
        links: links,
        plan: plan,
        hubSidesById: {
          for (final e in hubSides.entries) children[e.key].node.id: e.value,
        },
        waypointsByPair: framed.waypoints,
      ),
    ).cost;
  }

  /// Tend chaque lien long comme un fil : dans chaque couche, ses abscisses
  /// d'entrée et de sortie glissent vers la droite qui joint les points voisins,
  /// sans quitter le passage libre entre les cartes ni doubler un autre lien.
  /// Sans cela, le lien oscille d'une couche à l'autre.
  static Map<int, (double, double)> _straightPassages(
    _LayeredGraph graph,
    _PlacedLayers placed,
  ) {
    const cardGap = 18.0;
    const linkGap = 12.0;
    final centers = placed.centers;
    final isDummy = <int>{for (final (_, chain) in graph.chains) ...chain};
    final x = <int, List<double>>{
      for (final d in isDummy) d: [centers[d]!.dx, centers[d]!.dx],
    };
    final before = <int, int>{};
    final after = <int, int>{};
    for (final layer in graph.layers) {
      final row = [
        for (final i in layer)
          if (centers.containsKey(i)) i,
      ]..sort((a, b) => centers[a]!.dx.compareTo(centers[b]!.dx));
      for (var k = 1; k < row.length; k++) {
        before[row[k]] = row[k - 1];
        after[row[k - 1]] = row[k];
      }
    }
    // Position limite imposée par le voisin de gauche (-1) ou de droite (+1)
    double limit(int? neighbor, int side, int sign) {
      if (neighbor == null) return sign * double.infinity;
      final own = x[neighbor];
      if (own != null) return own[side] - sign * linkGap;
      return centers[neighbor]!.dx -
          sign * (graph.sizes[neighbor].width * 0.5 + cardGap);
    }

    for (var pass = 0; pass < 80; pass++) {
      var moved = 0.0;
      for (final (link, chain) in graph.chains) {
        final down = graph.layerOf[link.v]! > graph.layerOf[link.u]!;
        final first = down ? 0 : 1;
        // Points du lien dans l'ordre de parcours : (passage, côté)
        final stops = [
          for (final d in chain) ...[(d, first), (d, 1 - first)],
        ];
        Offset at(int k, double near) {
          if (k < 0 || k >= stops.length) {
            final box = k < 0 ? link.u : link.v;
            final c = centers[box]!;
            final size = graph.sizes[box];
            final towardsBottom = (k < 0) == down;
            // Le lien peut partir d'un peu n'importe où sur le bord
            return Offset(
              near.clamp(c.dx - size.width * 0.3, c.dx + size.width * 0.3),
              c.dy + size.height * (towardsBottom ? 0.5 : -0.5),
            );
          }
          final (d, side) = stops[k];
          final l = graph.layerOf[d]!;
          return Offset(
            x[d]![side],
            placed.tops[l] + (side == 0 ? 0.0 : placed.heights[l]),
          );
        }

        for (var k = 0; k < stops.length; k++) {
          final (d, side) = stops[k];
          final here = at(k, 0.0);
          final a = at(k - 1, here.dx);
          final b = at(k + 1, here.dx);
          final span = b.dy - a.dy;
          final t = span.abs() < 0.1 ? 0.5 : (here.dy - a.dy) / span;
          final target = a.dx + (b.dx - a.dx) * t;
          final low = limit(before[d], side, -1);
          final high = limit(after[d], side, 1);
          // Passage trop étroit pour les marges : on n'y touche pas
          if (low > high) continue;
          final next = target.clamp(low, high).toDouble();
          moved = math.max(moved, (next - here.dx).abs());
          x[d]![side] = next;
        }
      }
      if (moved < 0.5) break;
    }
    return {for (final e in x.entries) e.key: (e.value[0], e.value[1])};
  }

  /// Convertit un graphe en couches placé en positions du conteneur.
  static _Interior _layeredInterior({
    required _LayeredGraph graph,
    required _PlacedLayers placed,
    required List<int> members,
    required List<PlanLayoutChildSpec> children,
    required bool flip,
    required double padLeft,
    required double headerHeight,
  }) {
    final (:centers, tops: layerTops, heights: layerHeights, isWarm: _) =
        placed;
    final layerOf = graph.layerOf;
    final chains = graph.chains;

    Offset oriented(Offset p) => flip ? Offset(p.dy, p.dx) : p;
    final raw = <int, Offset>{
      for (final idx in members) idx: oriented(centers[idx]!),
    };
    final interior = _interiorFromCenters(
      raw: raw,
      children: children,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
    final shift = interior.centers[members.first]! - raw[members.first]!;
    Rect boxOf(int i) => interior.offsets[i] & children[i].size;
    final passages = _straightPassages(graph, placed);
    for (final (link, chain) in chains) {
      final down = layerOf[link.v]! > layerOf[link.u]!;
      final pts = <Offset>[];
      for (final dummy in chain) {
        final l = layerOf[dummy]!;
        final (entry, exit) = passages[dummy]!;
        final top = Offset(entry, layerTops[l]);
        final bottom = Offset(exit, layerTops[l] + layerHeights[l]);
        pts.addAll(down ? [top, bottom] : [bottom, top]);
      }
      final kept = PlanEdgeGeometry.simplifyWaypoints(
        src: boxOf(link.u),
        dst: boxOf(link.v),
        waypoints: [for (final p in pts) oriented(p) + shift],
        obstacles: [
          for (final i in members)
            if (i != link.u && i != link.v) boxOf(i).inflate(8.0),
        ],
      );
      if (kept.isEmpty) continue;
      _addWaypoints(
        interior.waypoints,
        children[link.u].node,
        children[link.v].node,
        kept,
      );
      for (final q in kept) {
        interior.maxRight = math.max(interior.maxRight, q.dx + 12.0);
        interior.maxBottom = math.max(interior.maxBottom, q.dy);
      }
    }
    _shiftIntoFrame(interior, padLeft, headerHeight);
    return interior;
  }

  /// Ordonne les couches de [graph] depuis plusieurs départs et place les
  /// quelques meilleurs ordres distincts.
  static List<_PlacedLayers> _placeLayeredGraph({
    required _LayeredGraph graph,
    required List<PlanLayoutChildSpec> children,
    required Map<String, Offset>? previous,
    required bool vertical,
    required double colGap,
    required double rowGap,
  }) {
    final layers = graph.layers;
    final layerOf = graph.layerOf;
    final sizes = graph.sizes;
    final segments = graph.segments;
    final chains = graph.chains;
    final adj = graph.adj;
    final orderCost = graph.orderCost;

    List<List<int>> optimized(List<List<int>> start, bool fromBottom) =>
        _optimizeLayerOrders(
          initialLayers: start,
          layerOf: layerOf,
          adj: adj,
          cost: orderCost,
          linkCount: segments.length,
          startFromBottom: fromBottom,
        );
    final orders = <({List<List<int>> layers, double cost, bool isWarm})>[];
    void consider(List<List<int>> start, bool fromBottom, {bool warm = false}) {
      final layers = optimized(start, fromBottom);
      orders.add((layers: layers, cost: orderCost.of(layers), isWarm: warm));
    }

    for (final reverse in const [false, true]) {
      consider(
        _initialClusteredOrder(
          baseLayers: layers,
          adj: adj,
          inWeight: graph.inWeight,
          reverseBfs: reverse,
        ),
        reverse,
      );
    }
    // La recherche locale dépend beaucoup de son départ : on en essaie d'autres,
    // mélangés de façon reproductible, tant que le graphe reste modeste
    final isModest = segments.length <= 90;
    if (isModest) {
      for (var seed = 1; seed <= 12; seed++) {
        final random = math.Random(seed);
        consider([
          for (final layer in layers) List<int>.of(layer)..shuffle(random),
        ], seed.isOdd);
      }
    }
    final warm = _orderFromPrevious(
      layers: layers,
      chains: chains,
      children: children,
      previous: previous,
      vertical: vertical,
    );
    if (warm != null) consider(warm, false, warm: true);
    // À coût égal, l'ordre déjà affiché passe devant
    orders.sort((a, b) {
      final cmp = a.cost.compareTo(b.cost);
      return cmp != 0 ? cmp : (a.isWarm ? 0 : 1).compareTo(b.isWarm ? 0 : 1);
    });
    final finalists = <({List<List<int>> layers, double cost, bool isWarm})>[];
    for (final o in orders) {
      final isKnown = finalists.any(
        (f) =>
            Iterable<int>.generate(f.layers.length)
                .every((l) => listEquals(f.layers[l], o.layers[l])),
      );
      if (!isKnown && (o.isWarm || finalists.length < (isModest ? 5 : 1))) {
        finalists.add(o);
      }
    }

    final layerTops = <double>[];
    final layerHeights = <double>[];
    var y = 0.0;
    for (final layer in layers) {
      final h = layer.fold<double>(
        0.0,
        (m, idx) => math.max(m, sizes[idx].height),
      );
      layerTops.add(y);
      layerHeights.add(h);
      y += h + rowGap;
    }

    _PlacedLayers finish(List<List<int>> order, bool isWarm) {
      Map<int, Offset> place() => _assignVariableHorizontalCoordinates(
        layers: order,
        sizes: sizes,
        adj: adj,
        layerOf: layerOf,
        layerTops: layerTops,
        layerHeights: layerHeights,
        gap: colGap,
      );
      var centers = place();

      // Raffinement sur la géométrie réelle, réservé aux graphes de taille modérée
      if (sizes.length <= 120 && segments.length <= 160) {
        double score(Map<int, Offset> c) => PlanLayoutOptimizer.straightCost(
          centers: c,
          sizes: sizes,
          links: segments,
        );
        var bestScore = score(centers);
        for (var pass = 0; pass < 3; pass++) {
          var improved = false;
          for (final layer in order) {
            for (var j = 0; j < layer.length - 1; j++) {
              final tmp = layer[j];
              layer[j] = layer[j + 1];
              layer[j + 1] = tmp;
              final candidate = place();
              final s = score(candidate);
              if (s + 1.0 < bestScore) {
                bestScore = s;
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
      }
      return (
        centers: centers,
        tops: layerTops,
        heights: layerHeights,
        isWarm: isWarm,
      );
    }

    return [for (final f in finalists) finish(f.layers, f.isWarm)];
  }

  /// Décale le contenu si un point de passage déborde à gauche ou en haut.
  static void _shiftIntoFrame(
    _Interior interior,
    double padLeft,
    double headerHeight,
  ) {
    var dx = 0.0;
    var dy = 0.0;
    for (final pts in interior.waypoints.values) {
      for (final p in pts) {
        dx = math.max(dx, padLeft + 12.0 - p.dx);
        dy = math.max(dy, headerHeight - p.dy);
      }
    }
    if (dx <= 0 && dy <= 0) return;
    final delta = Offset(dx.ceilToDouble(), dy.ceilToDouble());
    for (final idx in interior.centers.keys.toList()) {
      interior.offsets[idx] += delta;
      interior.centers[idx] = interior.centers[idx]! + delta;
    }
    interior.waypoints.updateAll((_, pts) => [for (final p in pts) p + delta]);
    interior.maxRight += delta.dx;
    interior.maxBottom += delta.dy;
  }

  /// Ordre de couches reprenant les positions précédentes, ou `null` si moins
  /// de la moitié des boîtes étaient déjà affichées.
  static List<List<int>>? _orderFromPrevious({
    required List<List<int>> layers,
    required List<(PlanLayoutLink, List<int>)> chains,
    required List<PlanLayoutChildSpec> children,
    required Map<String, Offset>? previous,
    required bool vertical,
  }) {
    if (previous == null || previous.isEmpty) return null;
    final at = <int, double>{};
    var total = 0;
    for (final layer in layers) {
      for (final idx in layer) {
        if (idx >= children.length) continue;
        total++;
        final p = previous[children[idx].stableKey];
        if (p != null) at[idx] = vertical ? p.dy : p.dx;
      }
    }
    if (at.length * 2 < total) return null;
    for (final (link, chain) in chains) {
      final a = at[link.u];
      final b = at[link.v];
      if (a == null || b == null) continue;
      for (var k = 0; k < chain.length; k++) {
        at[chain[k]] = a + (b - a) * (k + 1) / (chain.length + 1);
      }
    }
    final mid = at.values.reduce((a, b) => a + b) / at.length;
    return [
      for (final layer in layers)
        List<int>.of(layer)..sort((a, b) {
          final cmp = (at[a] ?? mid).compareTo(at[b] ?? mid);
          return cmp != 0 ? cmp : a.compareTo(b);
        }),
    ];
  }

  /// Algorithme 3 : **Organique / Force-Directed** déterministe. Chaque îlot
  /// connexe est simulé séparément depuis plusieurs départs, puis les îlots
  /// sont rangés au format 16:9.
  static _Interior _layoutForceOrganicInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<PlanLayoutLink> links,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
    required Map<String, Offset>? previous,
  }) {
    final adj = <int, Set<int>>{for (final i in regulars) i: <int>{}};
    for (final l in links) {
      adj[l.u]!.add(l.v);
      adj[l.v]!.add(l.u);
    }
    final sizes = <Size>[for (final c in children) c.size];
    final gapX = plan.colGap ?? 90.0;
    final gapY = plan.rowGap ?? 90.0;

    final seen = <int>{};
    final blocks = <({Map<int, Offset> centers, Rect bounds})>[];
    for (final start in regulars) {
      if (!seen.add(start)) continue;
      final island = <int>[start];
      for (var head = 0; head < island.length; head++) {
        for (final v in adj[island[head]]!) {
          if (seen.add(v)) island.add(v);
        }
      }
      final centers = _layoutIsland(
        island: island,
        adj: adj,
        links: _linksWithin(links, island),
        children: children,
        sizes: sizes,
        gapX: gapX,
        gapY: gapY,
        previous: previous,
      );
      blocks.add((centers: centers, bounds: _boundsOf(centers, sizes)));
    }

    // Étagères du plus haut au plus bas îlot
    const blockGap = 72.0;
    blocks.sort((a, b) => b.bounds.height.compareTo(a.bounds.height));
    var area = 0.0;
    var widest = 0.0;
    for (final b in blocks) {
      area += (b.bounds.width + blockGap) * (b.bounds.height + blockGap);
      widest = math.max(widest, b.bounds.width);
    }
    final shelfWidth = math.max(widest, math.sqrt(area * 16.0 / 9.0) * 1.1);
    final all = <int, Offset>{};
    var x = 0.0;
    var y = 0.0;
    var shelfH = 0.0;
    for (final b in blocks) {
      if (x > 0 && x + b.bounds.width > shelfWidth) {
        x = 0.0;
        y += shelfH + blockGap;
        shelfH = 0.0;
      }
      final delta = Offset(x, y) - b.bounds.topLeft;
      b.centers.forEach((idx, c) => all[idx] = c + delta);
      x += b.bounds.width + blockGap;
      shelfH = math.max(shelfH, b.bounds.height);
    }
    return _interiorFromCenters(
      raw: all,
      children: children,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
  }

  static Rect _boundsOf(Map<int, Offset> centers, List<Size> sizes) {
    Rect? box;
    centers.forEach((i, c) {
      final own = Rect.fromCenter(
        center: c,
        width: sizes[i].width,
        height: sizes[i].height,
      );
      box = box?.expandToInclude(own) ?? own;
    });
    return box ?? Rect.zero;
  }

  static Map<int, Offset> _layoutIsland({
    required List<int> island,
    required Map<int, Set<int>> adj,
    required List<PlanLayoutLink> links,
    required List<PlanLayoutChildSpec> children,
    required List<Size> sizes,
    required double gapX,
    required double gapY,
    required Map<String, Offset>? previous,
  }) {
    final m = island.length;
    var avgW = 0.0;
    var avgH = 0.0;
    for (final i in island) {
      avgW += sizes[i].width / m;
      avgH += sizes[i].height / m;
    }
    // La simulation est isotrope dans un repère où les cartes, plus larges que
    // hautes, sont ramenées à peu près au carré ; `sx` y convertit les abscisses.
    final sx = ((avgW + gapX) / (avgH + gapY)).clamp(1.0, 2.0);
    final ideal = math.max((avgW + gapX) / sx, avgH + gapY);

    Map<int, Offset> settle(
      Map<int, Offset> pos, {
      required double heat,
      double gravity = 0.3,
    }) {
      const iterations = 140;
      for (var it = 0; it < iterations; it++) {
        final temp = ideal * heat * (1.0 - it / iterations) + 0.5;
        final force = <int, Offset>{for (final i in island) i: Offset.zero};
        for (var a = 0; a < m; a++) {
          final u = island[a];
          for (var b = a + 1; b < m; b++) {
            final v = island[b];
            var d = pos[u]! - pos[v]!;
            if (d.distance < 0.1) d = Offset(u < v ? -1.0 : 1.0, 0.5);
            final push = d * (ideal * ideal / d.distanceSquared);
            force[u] = force[u]! + push;
            force[v] = force[v]! - push;
          }
        }
        for (final l in links) {
          final d = pos[l.v]! - pos[l.u]!;
          final pull = d * (d.distance / ideal);
          force[l.u] = force[l.u]! + pull;
          force[l.v] = force[l.v]! - pull;
        }
        for (final i in island) {
          final f = force[i]! - pos[i]! * gravity;
          final mag = f.distance;
          if (mag > 0.01) pos[i] = pos[i]! + f * (math.min(mag, temp) / mag);
        }
      }
      // Grand axe de l'îlot à l'horizontale : en diagonale, il laisserait deux
      // coins vides. Un départ tiède (vue déjà affichée) garde son orientation.
      if (heat >= 1.0) {
        final mean = pos.values.reduce((a, b) => a + b) / m.toDouble();
        var xx = 0.0;
        var yy = 0.0;
        var xy = 0.0;
        for (final p in pos.values) {
          final d = p - mean;
          xx += d.dx * d.dx;
          yy += d.dy * d.dy;
          xy += d.dx * d.dy;
        }
        final angle = 0.5 * math.atan2(2 * xy, xx - yy);
        final cos = math.cos(angle);
        final sin = math.sin(angle);
        pos.updateAll((_, p) {
          final d = p - mean;
          return Offset(d.dx * cos + d.dy * sin, d.dy * cos - d.dx * sin);
        });
      }
      final centers = <int, Offset>{
        for (final i in island) i: Offset(pos[i]!.dx * sx, pos[i]!.dy),
      };
      _separate(
        centers: centers,
        children: children,
        gap: math.min(gapX, gapY) * 0.5,
      );
      PlanLayoutOptimizer.improve(
        centers: centers,
        sizes: sizes,
        links: links,
        groups: [island],
        minGap: 24.0,
      );
      return centers;
    }

    // Lisibilité des liens, mais aussi place perdue : un îlot étiré oblige à
    // dézoomer jusqu'à rendre les cartes illisibles.
    final cardArea = island.fold<double>(
      0.0,
      (a, i) => a + sizes[i].width * sizes[i].height,
    );
    double cost(Map<int, Offset> c) {
      final box = _boundsOf(c, sizes);
      return PlanLayoutOptimizer.straightCost(
            centers: c,
            sizes: sizes,
            links: links,
          ) +
          PlanLayoutMetrics.emptinessCost(box.size, cardArea) +
          (box.width / box.height - 16.0 / 9.0).abs() * 3000.0;
    }

    final byDegree = List<int>.of(island)
      ..sort((a, b) {
        final cmp = adj[b]!.length.compareTo(adj[a]!.length);
        return cmp != 0 ? cmp : a.compareTo(b);
      });
    final starts = <Map<int, Offset>>[
      // Spirale, hubs au centre
      {
        for (final (k, i) in byDegree.indexed)
          i: Offset.fromDirection(
            k * 2.399963229728653,
            ideal * 0.8 * math.sqrt(k),
          ),
      },
      // Cercle, dans l'ordre de parcours du voisinage
      {
        for (final (k, i) in island.indexed)
          i: Offset.fromDirection(
            2 * math.pi * k / m,
            ideal * m / (2 * math.pi),
          ),
      },
      // Spirale, dans l'ordre de parcours du voisinage
      {
        for (final (k, i) in island.indexed)
          i: Offset.fromDirection(
            k * 2.399963229728653,
            ideal * 0.8 * math.sqrt(k),
          ),
      },
    ];
    var best = <int, Offset>{};
    var bestCost = double.infinity;
    for (final (start, gravity) in [
      (starts[0], 0.3),
      if (m <= 60) (starts[2], 0.8),
      if (m <= 30) ...[(starts[1], 0.3), (starts[0], 1.5)],
    ]) {
      final candidate = settle(
        Map<int, Offset>.of(start),
        heat: 1.2,
        gravity: gravity,
      );
      final c = cost(candidate);
      if (c + 1.0 < bestCost) {
        best = candidate;
        bestCost = c;
      }
    }

    // Resserrement progressif, tant qu'il ne coûte pas plus en lisibilité que
    // ce qu'il rend en place
    for (var step = 0; step < 16; step++) {
      var improved = false;
      for (final (kx, ky) in const [(0.88, 0.88), (0.88, 1.0), (1.0, 0.88)]) {
        final candidate = <int, Offset>{
          for (final e in best.entries)
            e.key: Offset(e.value.dx * kx, e.value.dy * ky),
        };
        _separate(
          centers: candidate,
          children: children,
          gap: math.min(gapX, gapY) * 0.5,
        );
        final c = cost(candidate);
        if (c + 1.0 < bestCost) {
          best = candidate;
          bestCost = c;
          improved = true;
          break;
        }
      }
      if (!improved) break;
    }

    final known = <int, Offset>{
      for (final i in island) i: ?previous?[children[i].stableKey],
    };
    if (known.length * 2 >= m && known.isNotEmpty) {
      final origin =
          known.values.reduce((a, b) => a + b) / known.length.toDouble();
      final pos = <int, Offset>{
        for (final e in known.entries)
          e.key: Offset((e.value.dx - origin.dx) / sx, e.value.dy - origin.dy),
      };
      for (final (k, i) in island.indexed) {
        if (pos.containsKey(i)) continue;
        // Nouvelle boîte : à côté de ses voisines déjà placées
        final near = [for (final v in adj[i]!) ?pos[v]];
        final anchor = near.isEmpty
            ? Offset.zero
            : near.reduce((a, b) => a + b) / near.length.toDouble();
        pos[i] = anchor + Offset.fromDirection(k * 2.4, ideal * 0.6);
      }
      final Map<int, Offset> candidate;
      if (known.length == m) {
        // Rien de nouveau à placer : les boîtes restent où elles étaient
        candidate = <int, Offset>{
          for (final e in known.entries) e.key: e.value - origin,
        };
        _separate(centers: candidate, children: children, gap: 24.0);
      } else {
        candidate = settle(pos, heat: 0.15);
      }
      if (cost(candidate) < bestCost + PlanLayoutMetrics.crossingCost * 2) {
        return candidate;
      }
    }
    return best;
  }

  /// Couloirs sémantiques imposés par le plan (IA ou utilisateur), avec
  /// sous-grilles équilibrées et bandes réservées aux liens longs.
  static _Interior _layoutLanesInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<PlanLayoutLink> links,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
    required bool polish,
  }) {
    final n = children.length;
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

    final hubs = <int>{for (var i = 0; i < n; i++) i}..removeAll(regulars);
    final placed = <int>{...hubs};
    final laneTitles = <String>[];
    final laneGroups = <List<int>>[];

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
      for (final i in regulars)
        if (!placed.contains(i)) i,
    ];
    if (leftovers.isNotEmpty) {
      laneTitles.add('Autres');
      laneGroups.add(leftovers);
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
    final multiLaneEdges = <PlanLayoutLink>[];
    final dummyCountPerLane = List<int>.filled(laneGroups.length, 0);
    final dummySlotIndexByEdgeAndLane = <String, int>{};
    for (var ei = 0; ei < links.length; ei++) {
      final e = links[ei];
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

    _Interior placeLanes(List<List<int>> groups) {
      final offsets = List<Offset>.filled(n, Offset.zero);
      final centers = <int, Offset>{};
      final backdrops = <PlanLaneBackdrop>[];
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
              laneTopY[l] + dummyBandH[l] + (dummyBandH[l] > 0 ? itemGap : 0.0);
          final availGridH = math.max(
            0.0,
            tallest - dummyBandH[l] - (dummyBandH[l] > 0 ? itemGap : 0.0),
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
            _addWaypoints(
              dummyWaypoints,
              children[e.u].node,
              children[e.v].node,
              pts,
            );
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
            _addWaypoints(
              dummyWaypoints,
              children[e.u].node,
              children[e.v].node,
              pts,
            );
          }
        }
      }

      return _Interior(
        offsets: offsets,
        centers: centers,
        backdrops: backdrops,
        waypoints: dummyWaypoints,
        maxRight: maxRight,
        maxBottom: maxBottom,
      );
    }

    // Permutations au sein d'un couloir. Les liens passant par une bande
    // réservée ne traversent aucune boîte : ils n'entrent pas dans le score.
    final scored = <PlanLayoutLink>[
      for (final l in links)
        if (!multiLaneEdges.contains(l)) l,
    ];
    var best = placeLanes(laneGroups);
    if (!polish || scored.isEmpty) return best;

    final sizes = <Size>[for (final c in children) c.size];
    double cost(_Interior layout) => PlanLayoutOptimizer.straightCost(
      centers: layout.centers,
      sizes: sizes,
      links: scored,
    );
    var bestCost = cost(best);
    final tryAllPairs = regulars.length <= 40 && scored.length <= 80;
    for (var pass = 0; pass < 4; pass++) {
      var improved = false;
      for (final g in laneGroups) {
        for (var i = 0; i < g.length - 1; i++) {
          final last = tryAllPairs ? g.length - 1 : i + 1;
          for (var j = i + 1; j <= last; j++) {
            final tmp = g[i];
            g[i] = g[j];
            g[j] = tmp;
            final candidate = placeLanes(laneGroups);
            final c = cost(candidate);
            if (c + 2.0 < bestCost) {
              best = candidate;
              bestCost = c;
              improved = true;
            } else {
              g[j] = g[i];
              g[i] = tmp;
            }
          }
        }
      }
      if (!improved) break;
    }
    return best;
  }

  /// Algorithme 2 : **Radial / Anneaux concentriques** autour des pivots ou du
  /// hub principal, avec tri angulaire barycentrique anti-croisement.
  static _Interior _layoutRadialInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<PlanLayoutLink> regularEdges,
    required _Projection projection,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
  }) {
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
        ..sort((a, b) => projection.degree(b).compareTo(projection.degree(a)));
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

    var prevRy =
        r0.map((i) => children[i].size.height).fold<double>(0.0, math.max) *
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
            next = rem.reduce(
              (a, b) => projection.degree(a) >= projection.degree(b) ? a : b,
            );
          } else {
            final last = ordered.last;
            final connected = rem.where((cand) => adj[last]!.contains(cand));
            next = connected.isNotEmpty
                ? connected.reduce(
                    (a, b) =>
                        projection.degree(a) >= projection.degree(b) ? a : b,
                  )
                : rem.reduce(
                    (a, b) =>
                        projection.degree(a) >= projection.degree(b) ? a : b,
                  );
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

    final gap = math.max(24.0, itemGap * 0.8);
    _separate(centers: rawCenters, children: children, gap: gap);
    PlanLayoutOptimizer.improve(
      centers: rawCenters,
      sizes: [for (final c in children) c.size],
      links: regularEdges,
      groups: rings,
      minGap: gap,
    );
    return _interiorFromCenters(
      raw: rawCenters,
      children: children,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
  }

  /// Algorithme 4 : **Bento / POS 16:9** (inspiré de `Graphviz osage`) :
  /// regroupe les blocs par affinité en tuiles nommées compactes mises en page
  /// au ratio d'écran 16:9.
  static _Interior _layoutBentoPosInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<PlanLayoutLink> regularEdges,
    required List<int> inDegAll,
    required List<int> outDegAll,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
  }) {
    final n = children.length;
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
      final sz = Size(innerW + tilePad * 2, tileTitleH + innerH + tilePad * 2);
      tileSizes.add(sz);
      tileLocalOffsets.add(locals);
      maxTileW = math.max(maxTileW, sz.width);
      totalArea += (sz.width + tileGap) * (sz.height + tileGap);
    }

    // Shelf-packing ciblant un ratio global 16:9
    final targetWidth = math.max(maxTileW, math.sqrt(totalArea * (16.0 / 9.0)));
    final tileRects = List<Rect>.filled(tileGroups.length, Rect.zero);
    _Interior packTiles(List<int> order) {
      final offsets = List<Offset>.filled(n, Offset.zero);
      final centers = <int, Offset>{};
      final backdrops = <PlanLaneBackdrop>[];
      var curX = padLeft;
      var curY = headerHeight;
      var shelfH = 0.0;
      var maxRight = padLeft;
      var maxBottom = headerHeight;

      for (final t in order) {
        final tSz = tileSizes[t];
        if (curX > padLeft && curX - padLeft + tSz.width > targetWidth * 1.12) {
          curX = padLeft;
          curY += shelfH + tileGap;
          shelfH = 0.0;
        }
        final tileOrigin = Offset(curX.roundToDouble(), curY.roundToDouble());
        final tileRect = tileOrigin & tSz;
        tileRects[t] = tileRect;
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
          centers[idx] = Offset(
            pos.dx + sz.width * 0.5,
            pos.dy + sz.height * 0.5,
          );
        }
        shelfH = math.max(shelfH, tSz.height);
        curX += tSz.width + tileGap;
        maxRight = math.max(maxRight, tileRect.right);
        maxBottom = math.max(maxBottom, tileRect.bottom);
      }

      return _Interior(
        offsets: offsets,
        centers: centers,
        backdrops: backdrops,
        maxRight: maxRight,
        maxBottom: maxBottom,
      );
    }

    // Ordre des tuiles, puis des cartes au sein de chaque tuile
    final order = [for (var t = 0; t < tileGroups.length; t++) t];
    var best = packTiles(order);
    if (regularEdges.isEmpty) return best;
    final sizes = <Size>[for (final c in children) c.size];
    double cost(_Interior layout) => PlanLayoutOptimizer.straightCost(
      centers: layout.centers,
      sizes: sizes,
      links: regularEdges,
    );
    if (order.length <= 14 && regularEdges.length <= 160) {
      var bestCost = cost(best);
      for (var pass = 0; pass < 4; pass++) {
        var improved = false;
        for (var a = 0; a < order.length; a++) {
          for (var b = a + 1; b < order.length; b++) {
            final tmp = order[a];
            order[a] = order[b];
            order[b] = tmp;
            final candidate = packTiles(order);
            final c = cost(candidate);
            if (c + 1.0 < bestCost) {
              best = candidate;
              bestCost = c;
              improved = true;
            } else {
              order[b] = order[a];
              order[a] = tmp;
            }
          }
        }
        if (!improved) break;
      }
      packTiles(order);
    }
    PlanLayoutOptimizer.improve(
      centers: best.centers,
      sizes: sizes,
      links: regularEdges,
      groups: tileGroups,
      bounds: tileRects,
      minGap: math.min(itemGap, 16.0) * 0.5,
    );
    best.centers.forEach((idx, c) {
      best.offsets[idx] =
          c - Offset(sizes[idx].width * 0.5, sizes[idx].height * 0.5);
    });
    return best;
  }

  /// Algorithme 5 : **Grille Planaire Orthogonale (Manhattan)** :
  /// place librement les blocs sur une grille 2D aérée en minimisant les
  /// distances de Manhattan, les blocages colinéaires et les croisements.
  static _Interior _layoutOrthogonalPlanarInterior({
    required List<PlanLayoutChildSpec> children,
    required List<int> regulars,
    required List<PlanLayoutLink> regularEdges,
    required _Projection projection,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
  }) {
    final centers = <int, Offset>{};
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
        best = unplaced.reduce(
          (a, b) => projection.degree(a) >= projection.degree(b) ? a : b,
        );
      } else {
        best = unplaced.first;
        var bestScore = -1.0;
        for (final cand in unplaced) {
          var conn = 0.0;
          for (final placed in order) {
            conn += adjWeight[cand]![placed] ?? 0.0;
          }
          final sc = conn * 100.0 + projection.degree(cand);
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

    final colGap = plan.colGap ?? 54.0;
    final rowGap = plan.rowGap ?? 62.0;

    // Échanges anti-croisement sur une grille à pas constant, cellules vides
    // comprises ; colonnes et rangées sont ensuite ajustées à leur contenu.
    final pitchX =
        regulars.fold<double>(
          0,
          (m, i) => math.max(m, children[i].size.width),
        ) +
        colGap;
    final pitchY =
        regulars.fold<double>(
          0,
          (m, i) => math.max(m, children[i].size.height),
        ) +
        rowGap;
    Offset cellCenter((int, int) c) => Offset(c.$1 * pitchX, c.$2 * pitchY);
    final gridCenters = <int, Offset>{
      for (final i in regulars) i: cellCenter(cellOfNode[i]!),
    };
    PlanLayoutOptimizer.improve(
      centers: gridCenters,
      sizes: [for (final c in children) c.size],
      links: regularEdges,
      groups: [regulars],
      freeSlots: [
        for (var gy = 0; gy < rows; gy++)
          for (var gx = 0; gx < cols; gx++)
            if (!occupied.containsKey((gx, gy))) cellCenter((gx, gy)),
      ],
      minGap: 0.0,
    );
    gridCenters.forEach((i, c) {
      cellOfNode[i] = ((c.dx / pitchX).round(), (c.dy / pitchY).round());
    });

    // Compactage des colonnes/lignes entièrement vides
    final usedCols = {for (final c in cellOfNode.values) c.$1}.toList()..sort();
    final usedRows = {for (final c in cellOfNode.values) c.$2}.toList()..sort();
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

    final colX = List<double>.filled(usedCols.length, padLeft);
    for (var c = 1; c < usedCols.length; c++) {
      colX[c] = colX[c - 1] + colW[c - 1] + colGap;
    }
    final rowY = List<double>.filled(usedRows.length, headerHeight);
    for (var r = 1; r < usedRows.length; r++) {
      rowY[r] = rowY[r - 1] + rowH[r - 1] + rowGap;
    }

    for (final idx in regulars) {
      final ci = colRemap[cellOfNode[idx]!.$1]!;
      final ri = rowRemap[cellOfNode[idx]!.$2]!;
      centers[idx] = Offset(
        colX[ci] + colW[ci] * 0.5,
        rowY[ri] + rowH[ri] * 0.5,
      );
    }
    return _interiorFromCenters(
      raw: centers,
      children: children,
      padLeft: padLeft,
      headerHeight: headerHeight,
    );
  }

  static PlanContainerLayoutResult _applyManualOffsets({
    required PlanContainerLayoutResult base,
    required List<PlanLayoutChildSpec> children,
    required _Projection projection,
    required PlanLayoutPlan plan,
    required double padLeft,
    required double headerHeight,
  }) {
    if (plan.manualOffsets.isEmpty) return base;
    final adjusted = List<Offset>.of(base.childOffsets);
    final movedIds = <String>{};
    var minX = double.infinity;
    var minY = double.infinity;
    for (var i = 0; i < children.length; i++) {
      final node = children[i].node;
      final delta =
          plan.manualOffsets[node.canonicalEntityKey] ??
          plan.manualOffsets[node.id];
      if (delta != null && (delta.dx != 0 || delta.dy != 0)) {
        adjusted[i] += Offset(delta.dx, delta.dy);
        movedIds.add(node.id);
      }
      minX = math.min(minX, adjusted[i].dx);
      minY = math.min(minY, adjusted[i].dy);
    }
    if (movedIds.isEmpty) return base;

    final shift = Offset(
      math.max(0.0, padLeft - minX),
      math.max(0.0, headerHeight - minY),
    );
    var maxRight = padLeft;
    var maxBottom = headerHeight;
    for (var i = 0; i < children.length; i++) {
      adjusted[i] += shift;
      final sz = base.childSizeOverrides[i] ?? children[i].size;
      maxRight = math.max(maxRight, adjusted[i].dx + sz.width);
      maxBottom = math.max(maxBottom, adjusted[i].dy + sz.height);
    }
    // Le passage réservé à un lien ne vaut plus si l'une de ses boîtes a bougé
    final waypoints = <String, List<Offset>>{
      for (final e in base.dummyWaypointsByPair.entries)
        if (!e.key.split('->').any(movedIds.contains))
          e.key: [for (final p in e.value) p + shift],
    };

    return PlanContainerLayoutResult(
      childOffsets: adjusted,
      contentSize: Size(
        math.max(0.0, maxRight - padLeft),
        math.max(0.0, maxBottom - headerHeight),
      ),
      usedSmartLayout: base.usedSmartLayout,
      measure: () => _measureDrawn(
        children: children,
        offsets: adjusted,
        overrides: base.childSizeOverrides,
        projection: projection,
        plan: plan,
        hubSidesById: base.hubRailSidesByNodeId,
        waypoints: waypoints,
      ),
      laneBackdrops: [
        for (final b in base.laneBackdrops)
          PlanLaneBackdrop(title: b.title, rect: b.rect.shift(shift)),
      ],
      hubRailNodeIds: base.hubRailNodeIds,
      hubRailSidesByNodeId: base.hubRailSidesByNodeId,
      childSizeOverrides: base.childSizeOverrides,
      dummyWaypointsByPair: waypoints,
      baseCentersByKey: base.baseCentersByKey,
    );
  }

  static _Interior _layoutCompactGrid({
    required List<PlanLayoutChildSpec> children,
    required List<int> members,
    required double padLeft,
    required double headerHeight,
  }) {
    final count = members.length;
    final cols = count <= 1 ? 1 : (count <= 4 ? 2 : (count <= 9 ? 3 : 4));
    final result = _Interior(
      offsets: List<Offset>.filled(children.length, Offset.zero),
      centers: <int, Offset>{},
      maxRight: padLeft,
      maxBottom: headerHeight,
    );
    final colWidths = List<double>.filled(cols, 0.0);
    for (var k = 0; k < count; k++) {
      colWidths[k % cols] = math.max(
        colWidths[k % cols],
        children[members[k]].size.width,
      );
    }
    var y = headerHeight;
    for (var start = 0; start < count; start += cols) {
      var x = padLeft;
      var rowH = 0.0;
      for (var k = start; k < math.min(count, start + cols); k++) {
        final idx = members[k];
        final sz = children[idx].size;
        result.offsets[idx] = Offset(x, y);
        result.centers[idx] = Offset(x + sz.width / 2, y + sz.height / 2);
        result.maxRight = math.max(result.maxRight, x + sz.width);
        result.maxBottom = math.max(result.maxBottom, y + sz.height);
        x += colWidths[k - start] + _compactGap;
        rowH = math.max(rowH, sz.height);
      }
      y += rowH + _compactGap;
    }
    return result;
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
    if (bucket.length <= maxPerLayer) {
      return <List<int>>[List<int>.from(bucket)];
    }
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
    required _LayerOrderCost cost,
    required int linkCount,
    required bool startFromBottom,
  }) {
    final layers = _cloneLayers(initialLayers);
    var best = _cloneLayers(layers);
    var bestCost = cost.of(best);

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
      final c = cost.of(layers);
      if (c + 1e-6 < bestCost) {
        bestCost = c;
        best = _cloneLayers(layers);
      }
    }

    // Phase B : Recherche locale bornée selon la taille du graphe
    if (totalNodes > 160 || linkCount > 320) {
      return best;
    }
    final allowQuadraticSearch = totalNodes <= 70 && linkCount <= 120;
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
          final c = cost.of(working);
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
              final c = cost.of(working);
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
              final c = cost.of(working);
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

  /// Aligne horizontalement les boîtes de largeurs potentiellement hétérogènes
  /// via balayages barycentriques et projection PAVA à espacements variables.
  static Map<int, Offset> _assignVariableHorizontalCoordinates({
    required List<List<int>> layers,
    required List<Size> sizes,
    required Map<int, Map<int, double>> adj,
    required Map<int, int> layerOf,
    required List<double> layerTops,
    required List<double> layerHeights,
    required double gap,
  }) {
    double layerWidth(List<int> layer) {
      if (layer.isEmpty) return 0.0;
      var w = 0.0;
      for (final idx in layer) {
        w += sizes[idx].width;
      }
      return w + (layer.length - 1) * gap;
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
      var cursorX = (maxWidth - w) / 2;
      final cy = layerTops[l] + layerHeights[l] / 2;
      for (final idx in layer) {
        final nodeW = sizes[idx].width;
        centerX[idx] = cursorX + nodeW / 2;
        centerY[idx] = cy;
        cursorX += nodeW + gap;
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
            final prevW = sizes[layer[i - 1]].width;
            final currW = sizes[idx].width;
            shifts[i] = shifts[i - 1] + prevW / 2 + gap + currW / 2;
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

  static List<List<int>> _cloneLayers(List<List<int>> layers) => [
    for (final l in layers) List<int>.from(l),
  ];
}
