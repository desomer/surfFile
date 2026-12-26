/// Algorithme d'auto-disposition intelligente du graphe Context Map
/// ([ContextMapAutoLayout]) : placement en couches stratégiques, séparation des
/// applications externes dédiées au Core, minimisation des croisements de type
/// Sugiyama (barycentre multi-passes + recherche locale) et alignement
/// horizontal optimal sans chevauchement (régression isotonique PAVA).
library;

import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../models/context_map_spec.dart';
import '../models/system_capability.dart';

/// Résultat immuable du calcul d'auto-disposition d'un graphe Context Map.
class ContextMapLayoutResult {
  /// Crée un résultat de disposition.
  const ContextMapLayoutResult({
    required this.bcPositions,
    required this.extPositions,
    required this.crossingCount,
  });

  /// Coordonnées `(left, top)` calculées par identifiant de [BoundedContext].
  final Map<String, Offset> bcPositions;

  /// Coordonnées `(left, top)` calculées par identifiant de système externe.
  final Map<String, Offset> extPositions;

  /// Nombre exact de croisements géométriques 2D d'arêtes dans la disposition finale.
  final int crossingCount;
}

class _LayoutNode {
  _LayoutNode({
    required this.key,
    required this.rawId,
    required this.isExternal,
    required this.width,
    required this.height,
    this.strategicType,
  });

  final String key;
  final String rawId;
  final bool isExternal;
  final double width;
  final double height;
  final CapabilityStrategicType? strategicType;
}

class _AggregatedEdge {
  _AggregatedEdge({
    required this.u,
    required this.v,
    required this.weight,
    required this.multiplicity,
  });

  final String u;
  final String v;
  double weight;
  int multiplicity;
}

class _PavaBlock {
  _PavaBlock({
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

/// Moteur pur de calcul d'auto-disposition réduisant les croisements du graphe
/// Context Map (Bounded Contexts + systèmes / applicatifs externes).
abstract final class ContextMapAutoLayout {
  static const double _marginLeft = 60.0;
  static const double _marginTop = 48.0;
  static const double _bcHorizontalGap = 110.0;
  static const double _extHorizontalGap = 56.0;
  static const double _bcVerticalGap = 175.0;
  static const double _extVerticalGap = 155.0;

  /// Calcule les positions optimisées des [boundedContexts] et
  /// [externalSystemIds] reliés par [relations] et [dependencies].
  static ContextMapLayoutResult compute({
    required List<BoundedContext> boundedContexts,
    required List<String> externalSystemIds,
    required List<ContextMapRelation> relations,
    required List<ContextDependency> dependencies,
    double bcWidth = 230.0,
    double bcHeight = 112.0,
    double extWidth = 190.0,
    double extHeight = 76.0,
  }) {
    if (boundedContexts.isEmpty && externalSystemIds.isEmpty) {
      return const ContextMapLayoutResult(
        bcPositions: <String, Offset>{},
        extPositions: <String, Offset>{},
        crossingCount: 0,
      );
    }

    // 1. Construction des nœuds et des arêtes agrégées
    final nodes = <String, _LayoutNode>{};
    for (final bc in boundedContexts) {
      final key = _bcKey(bc.id);
      nodes[key] = _LayoutNode(
        key: key,
        rawId: bc.id,
        isExternal: false,
        width: bcWidth,
        height: bcHeight,
        strategicType: bc.strategicType,
      );
    }
    final uniqueExtIds = <String>{...externalSystemIds}.toList();
    for (final extId in uniqueExtIds) {
      final key = _extKey(extId);
      nodes[key] = _LayoutNode(
        key: key,
        rawId: extId,
        isExternal: true,
        width: extWidth,
        height: extHeight,
      );
    }

    final edgeMap = <String, _AggregatedEdge>{};
    final directedOut = <String, Set<String>>{
      for (final k in nodes.keys) k: <String>{},
    };
    final inDegree = <String, int>{for (final k in nodes.keys) k: 0};

    void addEdge(String a, String b, double weight, {bool directed = false}) {
      if (a == b || !nodes.containsKey(a) || !nodes.containsKey(b)) return;
      final first = a.compareTo(b) <= 0 ? a : b;
      final second = a.compareTo(b) <= 0 ? b : a;
      final pairKey = '$first|$second';
      final existing = edgeMap[pairKey];
      if (existing != null) {
        existing.weight += weight;
        existing.multiplicity += 1;
      } else {
        edgeMap[pairKey] = _AggregatedEdge(
          u: first,
          v: second,
          weight: weight,
          multiplicity: 1,
        );
      }
      if (directed) {
        if (directedOut[a]!.add(b)) {
          inDegree[b] = (inDegree[b] ?? 0) + 1;
        }
      }
    }

    for (final rel in relations) {
      addEdge(
        _bcKey(rel.upstreamContextId),
        _bcKey(rel.downstreamContextId),
        2.0,
        directed: !rel.relationType.isSymmetric,
      );
    }
    for (final dep in dependencies) {
      final src = _bcKey(dep.sourceContextId);
      if (dep.targetContextId != null) {
        addEdge(src, _bcKey(dep.targetContextId!), 1.5, directed: true);
      } else if (dep.targetSystemId != null) {
        addEdge(src, _extKey(dep.targetSystemId!), 1.0, directed: true);
      }
    }

    final edges = edgeMap.values.toList();
    final adj = <String, Map<String, double>>{
      for (final k in nodes.keys) k: <String, double>{},
    };
    for (final e in edges) {
      adj[e.u]![e.v] = (adj[e.u]![e.v] ?? 0.0) + e.weight;
      adj[e.v]![e.u] = (adj[e.v]![e.u] ?? 0.0) + e.weight;
    }

    // 2. Attribution des couches (bandes horizontales)
    final bcTiers = <CapabilityStrategicType, List<String>>{
      for (final type in CapabilityStrategicType.values) type: <String>[],
    };
    for (final bc in boundedContexts) {
      bcTiers[bc.strategicType]!.add(_bcKey(bc.id));
    }
    final nonEmptyTiers = [
      for (final type in CapabilityStrategicType.values)
        if (bcTiers[type]!.isNotEmpty) type,
    ];

    final extTop = <String>[];
    final extBottom = <String>[];
    if (nonEmptyTiers.length >= 2) {
      final topTier = nonEmptyTiers.first;
      for (final extId in uniqueExtIds) {
        final key = _extKey(extId);
        final neighbors = adj[key]!.keys.toList();
        final allTop =
            neighbors.isNotEmpty &&
            neighbors.every(
              (n) => !nodes[n]!.isExternal && nodes[n]!.strategicType == topTier,
            );
        if (allTop) {
          extTop.add(key);
        } else {
          extBottom.add(key);
        }
      }
    } else {
      for (final extId in uniqueExtIds) {
        extBottom.add(_extKey(extId));
      }
    }

    final baseLayers = <List<String>>[
      if (extTop.isNotEmpty) extTop,
      for (final tier in nonEmptyTiers) bcTiers[tier]!,
      if (extBottom.isNotEmpty) extBottom,
    ];

    final layerOf = <String, int>{};
    for (var l = 0; l < baseLayers.length; l++) {
      for (final nodeKey in baseLayers[l]) {
        layerOf[nodeKey] = l;
      }
    }

    // 3. Deux stratégies d'initialisation + optimisation Sugiyama / locale
    final startA = _buildInitialClusteredOrder(
      baseLayers: baseLayers,
      adj: adj,
      inDegree: inDegree,
      reverseBfs: false,
    );
    final startB = _buildInitialClusteredOrder(
      baseLayers: baseLayers,
      adj: adj,
      inDegree: inDegree,
      reverseBfs: true,
    );

    final optA = _optimizeLayerOrders(
      initialLayers: startA,
      layerOf: layerOf,
      adj: adj,
      edges: edges,
      startFromBottom: false,
    );
    final optB = _optimizeLayerOrders(
      initialLayers: startB,
      layerOf: layerOf,
      adj: adj,
      edges: edges,
      startFromBottom: true,
    );

    final costA = _layerOrderCost(optA, layerOf, edges);
    final costB = _layerOrderCost(optB, layerOf, edges);
    final bestLayers = costA <= costB ? optA : optB;

    // 4. Calcul des coordonnées Y de chaque couche
    final layerTops = <double>[];
    var currentY = _marginTop;
    for (var l = 0; l < bestLayers.length; l++) {
      layerTops.add(currentY);
      if (l + 1 < bestLayers.length) {
        final thisIsExt = nodes[bestLayers[l].first]!.isExternal;
        final nextIsExt = nodes[bestLayers[l + 1].first]!.isExternal;
        final rowHeight = thisIsExt ? extHeight : bcHeight;
        final gap = (thisIsExt || nextIsExt) ? _extVerticalGap : _bcVerticalGap;
        currentY += rowHeight + gap;
      }
    }

    // 5. Assignation des coordonnées X via alignement barycentrique + PAVA
    var centers = _assignHorizontalCoordinates(
      layers: bestLayers,
      nodes: nodes,
      adj: adj,
      layerOf: layerOf,
      layerTops: layerTops,
    );

    // 6. Raffinement géométrique final sur les coordonnées 2D réelles
    final refinedLayers = [for (final l in bestLayers) List<String>.from(l)];
    var bestGeoScore = _geometricScore(
      centers: centers,
      edges: edges,
      layerOf: layerOf,
      nodes: nodes,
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

          final candidateCenters = _assignHorizontalCoordinates(
            layers: refinedLayers,
            nodes: nodes,
            adj: adj,
            layerOf: layerOf,
            layerTops: layerTops,
          );
          final candidateScore = _geometricScore(
            centers: candidateCenters,
            edges: edges,
            layerOf: layerOf,
            nodes: nodes,
          );
          if (candidateScore + 1e-6 < bestGeoScore) {
            bestGeoScore = candidateScore;
            centers = candidateCenters;
            improved = true;
          } else {
            layer[j + 1] = layer[j];
            layer[j] = tmp;
          }
        }
      }
      if (!improved) break;
    }

    // 7. Normalisation des marges (left >= _marginLeft, top >= _marginTop)
    var minLeft = double.infinity;
    for (final entry in centers.entries) {
      final n = nodes[entry.key]!;
      final left = entry.value.dx - n.width / 2;
      if (left < minLeft) minLeft = left;
    }
    final shiftX = minLeft.isFinite ? (_marginLeft - minLeft) : 0.0;

    final bcPositions = <String, Offset>{};
    final extPositions = <String, Offset>{};
    final finalCenters = <String, Offset>{};

    for (final entry in centers.entries) {
      final n = nodes[entry.key]!;
      final left = (entry.value.dx + shiftX - n.width / 2).clamp(16.0, 9800.0);
      final top = (entry.value.dy - n.height / 2).clamp(16.0, 5800.0);
      final pos = Offset(left.roundToDouble(), top.roundToDouble());
      finalCenters[entry.key] = Offset(
        pos.dx + n.width / 2,
        pos.dy + n.height / 2,
      );
      if (n.isExternal) {
        extPositions[n.rawId] = pos;
      } else {
        bcPositions[n.rawId] = pos;
      }
    }

    final crossings = _countGeometricCrossings(
      centers: finalCenters,
      edges: edges,
    );

    return ContextMapLayoutResult(
      bcPositions: bcPositions,
      extPositions: extPositions,
      crossingCount: crossings,
    );
  }

  /// Compte le nombre exact de croisements géométriques 2D entre arêtes non adjacentes.
  static int _countGeometricCrossings({
    required Map<String, Offset> centers,
    required List<_AggregatedEdge> edges,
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

  static String _bcKey(String id) => 'bc:$id';
  static String _extKey(String id) => 'ext:$id';

  static List<List<String>> _buildInitialClusteredOrder({
    required List<List<String>> baseLayers,
    required Map<String, Map<String, double>> adj,
    required Map<String, int> inDegree,
    required bool reverseBfs,
  }) {
    final allNodes = <String>[
      for (final layer in baseLayers) ...layer,
    ];
    final visited = <String>{};
    final components = <List<String>>[];

    for (final start in allNodes) {
      if (!visited.add(start)) continue;
      final comp = <String>[];
      final queue = <String>[start];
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
          if (visited.add(n.key)) {
            queue.add(n.key);
          }
        }
      }
      components.add(comp);
    }

    // Les grandes composantes d'abord, puis les nœuds isolés en fin de ligne
    components.sort((a, b) {
      final cmp = b.length.compareTo(a.length);
      if (cmp != 0) return cmp;
      return a.first.compareTo(b.first);
    });

    final globalRank = <String, int>{};
    var nextRank = 0;
    for (final comp in components) {
      if (comp.length == 1) {
        globalRank[comp.first] = nextRank++;
        continue;
      }
      // Choisir un nœud périphérique (faible degré entrant/total) comme racine de chaîne
      final sortedSeeds = List<String>.from(comp)
        ..sort((a, b) {
          final inCmp = (inDegree[a] ?? 0).compareTo(inDegree[b] ?? 0);
          if (inCmp != 0) return inCmp;
          final degCmp = adj[a]!.length.compareTo(adj[b]!.length);
          if (degCmp != 0) return degCmp;
          return reverseBfs ? b.compareTo(a) : a.compareTo(b);
        });
      final root = sortedSeeds.first;
      final seen = <String>{root};
      final order = <String>[root];
      var idx = 0;
      while (idx < order.length) {
        final curr = order[idx++];
        final neighbors = adj[curr]!.entries.toList()
          ..sort((a, b) {
            final cmp = b.value.compareTo(a.value);
            if (cmp != 0) return cmp;
            return reverseBfs ? b.key.compareTo(a.key) : a.key.compareTo(b.key);
          });
        for (final n in neighbors) {
          if (seen.add(n.key)) {
            order.add(n.key);
          }
        }
      }
      for (final node in order) {
        globalRank[node] = nextRank++;
      }
    }

    return [
      for (final layer in baseLayers)
        List<String>.from(layer)
          ..sort((a, b) => (globalRank[a] ?? 0).compareTo(globalRank[b] ?? 0)),
    ];
  }

  static List<List<String>> _optimizeLayerOrders({
    required List<List<String>> initialLayers,
    required Map<String, int> layerOf,
    required Map<String, Map<String, double>> adj,
    required List<_AggregatedEdge> edges,
    required bool startFromBottom,
  }) {
    final layers = [for (final l in initialLayers) List<String>.from(l)];
    if (edges.isEmpty) return layers;

    var best = _cloneLayers(layers);
    var bestCost = _layerOrderCost(best, layerOf, edges);

    // Phase A : Balayages barycentriques avant / arrière (Sugiyama)
    for (var sweep = 0; sweep < 8; sweep++) {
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
      final cost = _layerOrderCost(layers, layerOf, edges);
      if (cost + 1e-6 < bestCost) {
        bestCost = cost;
        best = _cloneLayers(layers);
      }
    }

    // Phase B : Recherche locale (transpositions, swaps par paires, réinsertions)
    final working = _cloneLayers(best);
    var currentCost = bestCost;

    for (var iter = 0; iter < 12; iter++) {
      var improved = false;

      // 1. Transpositions adjacentes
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

      // 2. Swaps par paires (pour les couches de taille raisonnable)
      for (var l = 0; l < working.length; l++) {
        final layer = working[l];
        if (layer.length < 3 || layer.length > 26) continue;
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

      // 3. Réinsertion au meilleur emplacement dans la couche
      for (var l = 0; l < working.length; l++) {
        final layer = working[l];
        if (layer.length < 3 || layer.length > 26) continue;
        for (var idx = 0; idx < layer.length; idx++) {
          final item = layer.removeAt(idx);
          var bestPos = idx;
          var bestLocalCost = currentCost;
          for (var pos = 0; pos <= layer.length; pos++) {
            if (pos == idx) continue;
            layer.insert(pos, item);
            final c = _layerOrderCost(working, layerOf, edges);
            if (c + 1e-6 < bestLocalCost) {
              bestLocalCost = c;
              bestPos = pos;
            }
            layer.removeAt(pos);
          }
          layer.insert(bestPos, item);
          if (bestPos != idx) {
            currentCost = bestLocalCost;
            improved = true;
          }
        }
      }

      if (!improved) break;
    }

    return working;
  }

  static void _sortLayerByBarycenter({
    required List<List<String>> layers,
    required int targetLayer,
    required Map<String, Map<String, double>> adj,
    required Map<String, int> layerOf,
    required bool preferUpper,
  }) {
    final layer = layers[targetLayer];
    if (layer.length < 2) return;

    final normPos = <String, double>{};
    for (var l = 0; l < layers.length; l++) {
      final len = layers[l].length;
      for (var i = 0; i < len; i++) {
        normPos[layers[l][i]] = (i + 0.5) / len;
      }
    }

    final scores = <String, double>{};
    for (var i = 0; i < layer.length; i++) {
      final node = layer[i];
      final currentNorm = (i + 0.5) / layer.length;
      var num = 0.0;
      var den = 0.0;
      for (final entry in adj[node]!.entries) {
        final other = entry.key;
        final otherLayer = layerOf[other];
        if (otherLayer == null) continue;
        final dist = (otherLayer - targetLayer).abs();
        double layerFactor;
        if (dist == 0) {
          layerFactor = 0.35;
        } else if ((preferUpper && otherLayer < targetLayer) ||
            (!preferUpper && otherLayer > targetLayer)) {
          layerFactor = dist == 1 ? 1.0 : 0.7;
        } else {
          layerFactor = 0.25;
        }
        final w = entry.value * layerFactor;
        num += (normPos[other] ?? currentNorm) * w;
        den += w;
      }
      scores[node] = den > 0 ? (num / den) : currentNorm;
    }

    final indexMap = <String, int>{
      for (var i = 0; i < layer.length; i++) layer[i]: i,
    };
    layer.sort((a, b) {
      final cmp = scores[a]!.compareTo(scores[b]!);
      if (cmp != 0) return cmp;
      return indexMap[a]!.compareTo(indexMap[b]!);
    });
  }

  /// Fonction objectif discrète combinant :
  /// 1) croisements exacts 2D en coordonnées normalisées (poids 1000),
  /// 2) traversées de nœuds intermédiaires par des arêtes longues (poids 400),
  /// 3) sauts intra-couche au-dessus de cartes intermédiaires (poids 250),
  /// 4) longueur horizontale totale pondérée (poids 15).
  static double _layerOrderCost(
    List<List<String>> layers,
    Map<String, int> layerOf,
    List<_AggregatedEdge> edges,
  ) {
    final normX = <String, double>{};
    final rankInLayer = <String, int>{};
    for (var l = 0; l < layers.length; l++) {
      final len = layers[l].length;
      for (var i = 0; i < len; i++) {
        final key = layers[l][i];
        normX[key] = (i + 0.5) / len;
        rankInLayer[key] = i;
      }
    }

    final pts = <String, Offset>{
      for (final entry in normX.entries)
        entry.key: Offset(entry.value, layerOf[entry.key]!.toDouble()),
    };

    var cost = 0.0;

    // 1. Croisements d'arêtes 2D (inclut toutes les paires inter-couches & sauts de couches)
    for (var i = 0; i < edges.length; i++) {
      final e1 = edges[i];
      final a = pts[e1.u]!;
      final b = pts[e1.v]!;
      for (var j = i + 1; j < edges.length; j++) {
        final e2 = edges[j];
        if (e1.u == e2.u || e1.u == e2.v || e1.v == e2.u || e1.v == e2.v) {
          continue;
        }
        final c = pts[e2.u]!;
        final d = pts[e2.v]!;
        if (_segmentsProperlyIntersect(a, b, c, d)) {
          cost += 1000.0 * e1.multiplicity * e2.multiplicity;
        }
      }
    }

    // 2. Arêtes intra-couche (sauts de cartes) + traversées de couches intermédiaires + longueur
    for (final e in edges) {
      final lu = layerOf[e.u]!;
      final lv = layerOf[e.v]!;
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
            final halfWidth = 0.42 / math.max(1, midLayer.length);
            for (final w in midLayer) {
              if ((xAtMid - normX[w]!).abs() < halfWidth) {
                cost += 400.0 * e.multiplicity;
              }
            }
          }
        }
      }
    }

    return cost;
  }

  /// Calcule des coordonnées horizontales continues (centres X) alignant chaque
  /// nœud sur le barycentre de ses voisins d'autres couches, sous contrainte
  /// stricte d'ordre et d'espacement minimal (algorithme PAVA).
  static Map<String, Offset> _assignHorizontalCoordinates({
    required List<List<String>> layers,
    required Map<String, _LayoutNode> nodes,
    required Map<String, Map<String, double>> adj,
    required Map<String, int> layerOf,
    required List<double> layerTops,
  }) {
    double minStepForLayer(List<String> layer) {
      if (layer.isEmpty) return 240.0;
      final first = nodes[layer.first]!;
      return first.width +
          (first.isExternal ? _extHorizontalGap : _bcHorizontalGap);
    }

    // Largeur de la couche la plus large pour centrage initial
    var maxSpan = 0.0;
    for (final layer in layers) {
      if (layer.isEmpty) continue;
      final step = minStepForLayer(layer);
      final span = (layer.length - 1) * step + nodes[layer.first]!.width;
      if (span > maxSpan) maxSpan = span;
    }

    final centerX = <String, double>{};
    final centerY = <String, double>{};
    for (var l = 0; l < layers.length; l++) {
      final layer = layers[l];
      if (layer.isEmpty) continue;
      final step = minStepForLayer(layer);
      final nodeW = nodes[layer.first]!.width;
      final nodeH = nodes[layer.first]!.height;
      final span = (layer.length - 1) * step + nodeW;
      final startX = _marginLeft + (maxSpan - span) / 2 + nodeW / 2;
      final cy = layerTops[l] + nodeH / 2;
      for (var i = 0; i < layer.length; i++) {
        centerX[layer[i]] = startX + i * step;
        centerY[layer[i]] = cy;
      }
    }

    // 10 passes d'alignement (descendantes et ascendantes) avec projection PAVA
    for (var pass = 0; pass < 10; pass++) {
      final forward = pass.isEven;
      final startL = forward ? 0 : layers.length - 1;
      final endL = forward ? layers.length : -1;
      final deltaL = forward ? 1 : -1;

      for (var l = startL; l != endL; l += deltaL) {
        final layer = layers[l];
        if (layer.isEmpty) continue;
        final step = minStepForLayer(layer);

        final ideals = <double>[];
        final weights = <double>[];
        for (final nodeKey in layer) {
          var sumX = 0.0;
          var sumW = 0.0;
          for (final entry in adj[nodeKey]!.entries) {
            final other = entry.key;
            final otherLayer = layerOf[other];
            if (otherLayer == null || otherLayer == l) continue;
            final layerDist = (otherLayer - l).abs();
            final w = entry.value / layerDist;
            sumX += centerX[other]! * w;
            sumW += w;
          }
          if (sumW > 0) {
            ideals.add(sumX / sumW);
            weights.add(sumW);
          } else {
            ideals.add(centerX[nodeKey]!);
            weights.add(0.05);
          }
        }

        final projected = _projectMonotonicPava(
          ideals: ideals,
          weights: weights,
          minGap: step,
        );
        for (var i = 0; i < layer.length; i++) {
          centerX[layer[i]] = projected[i];
        }
      }
    }

    return <String, Offset>{
      for (final key in centerX.keys) key: Offset(centerX[key]!, centerY[key]!),
    };
  }

  /// Projection L2-optimale sur `{ x : x[i+1] - x[i] >= minGap }` via PAVA
  /// (Pool Adjacent Violators Algorithm).
  static List<double> _projectMonotonicPava({
    required List<double> ideals,
    required List<double> weights,
    required double minGap,
  }) {
    final n = ideals.length;
    if (n <= 1) return List<double>.from(ideals);

    final blocks = <_PavaBlock>[];
    for (var i = 0; i < n; i++) {
      final shifted = ideals[i] - i * minGap;
      final w = weights[i] > 0 ? weights[i] : 0.05;
      blocks.add(
        _PavaBlock(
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
        result[i] = avg + i * minGap;
      }
    }
    return result;
  }

  static double _geometricScore({
    required Map<String, Offset> centers,
    required List<_AggregatedEdge> edges,
    required Map<String, int> layerOf,
    required Map<String, _LayoutNode> nodes,
  }) {
    final crossings = _countGeometricCrossings(centers: centers, edges: edges);
    var score = crossings * 10000.0;

    for (final e in edges) {
      final a = centers[e.u]!;
      final b = centers[e.v]!;
      final dx = (a.dx - b.dx).abs();
      final dy = (a.dy - b.dy).abs();
      score += math.sqrt(dx * dx + dy * dy) * 0.25 * e.weight;

      // Pénalité si un segment traverse le rectangle d'une carte non extrémité
      final lu = layerOf[e.u]!;
      final lv = layerOf[e.v]!;
      if (lu == lv || (lu - lv).abs() >= 2) {
        for (final entry in nodes.entries) {
          final key = entry.key;
          if (key == e.u || key == e.v) continue;
          final c = centers[key]!;
          final n = entry.value;
          if (_segmentIntersectsBox(a, b, c, n.width * 0.45, n.height * 0.45)) {
            score += 3500.0 * e.multiplicity;
          }
        }
      }
    }
    return score;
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

  /// Test Liang-Barsky rapide d'intersection segment / boîte centrée en [center].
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

  static List<List<String>> _cloneLayers(List<List<String>> layers) => [
    for (final l in layers) List<String>.from(l),
  ];
}
