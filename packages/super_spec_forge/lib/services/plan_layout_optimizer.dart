/// Passe d'optimisation commune aux algorithmes de disposition du Plan
/// ([PlanLayoutOptimizer]) : échange les boîtes deux à deux (ou les déplace
/// vers un emplacement libre) tant que croisements, survols et longueur
/// baissent, sans jamais créer de chevauchement ni sortir un élément de son
/// groupe (tuile, anneau, îlot…).
library;

import 'dart:ui' show Offset, Rect, Size;

import 'plan_edge_geometry.dart';

/// Recherche locale déterministe par échanges, à évaluation incrémentale.
abstract final class PlanLayoutOptimizer {
  /// Plafond d'opérations élémentaires : borne le temps sur les gros graphes
  /// sans dépendre de l'horloge (résultat identique d'une machine à l'autre).
  static const int defaultMaxOps = 12000000;

  /// Coût d'une disposition en approchant chaque lien par une droite.
  static double straightCost({
    required Map<int, Offset> centers,
    required List<Size> sizes,
    required List<PlanLayoutLink> links,
  }) => _Search(centers, sizes, links).totalCost();

  /// Améliore [centers] sur place. Seules les boîtes d'un même groupe de
  /// [groups] s'échangent ; [freeSlots] liste des emplacements vides
  /// accessibles à toutes. [bounds] confine chaque groupe à un rectangle.
  static void improve({
    required Map<int, Offset> centers,
    required List<Size> sizes,
    required List<PlanLayoutLink> links,
    required List<List<int>> groups,
    List<Offset> freeSlots = const <Offset>[],
    List<Rect>? bounds,
    double minGap = 16.0,
    int maxOps = defaultMaxOps,
  }) {
    if (links.isEmpty) return;
    final search = _Search(centers, sizes, links);
    final slots = List<Offset>.of(freeSlots);

    for (var pass = 0; pass < 8; pass++) {
      var improved = false;
      for (var g = 0; g < groups.length; g++) {
        final group = groups[g];
        final area = bounds?[g];
        for (var a = 0; a < group.length; a++) {
          final i = group[a];
          for (var b = a + 1; b < group.length; b++) {
            if (search.ops > maxOps) return;
            final j = group[b];
            final pi = centers[i]!;
            final pj = centers[j]!;
            final before = search.localCost(i, j);
            centers[i] = pj;
            centers[j] = pi;
            final fits =
                sizes[i] == sizes[j] ||
                (search.isFree(i, minGap, area) &&
                    search.isFree(j, minGap, area));
            if (fits && search.localCost(i, j) + 1.0 < before) {
              improved = true;
            } else {
              centers[i] = pi;
              centers[j] = pj;
            }
          }
          for (var s = 0; s < slots.length; s++) {
            if (search.ops > maxOps) return;
            final from = centers[i]!;
            final before = search.localCost(i, i);
            centers[i] = slots[s];
            if (search.isFree(i, minGap, area) &&
                search.localCost(i, i) + 1.0 < before) {
              slots[s] = from;
              improved = true;
            } else {
              centers[i] = from;
            }
          }
        }
      }
      if (!improved) return;
    }
  }
}

class _Search {
  _Search(this.centers, this.sizes, this.links)
    : _incident = <int, List<int>>{} {
    for (var e = 0; e < links.length; e++) {
      _incident.putIfAbsent(links[e].u, () => <int>[]).add(e);
      _incident.putIfAbsent(links[e].v, () => <int>[]).add(e);
    }
    // Taille vide = point de passage réservé, jamais un obstacle
    _nodes = [
      for (final i in centers.keys)
        if (!sizes[i].isEmpty) i,
    ];
    _touched = List<bool>.filled(links.length, false);
  }

  final Map<int, Offset> centers;
  final List<Size> sizes;
  final List<PlanLayoutLink> links;
  final Map<int, List<int>> _incident;
  late final List<int> _nodes;
  late final List<bool> _touched;
  int ops = 0;

  Rect _box(int i, [double inflate = 0.0]) => Rect.fromCenter(
    center: centers[i]!,
    width: sizes[i].width + inflate,
    height: sizes[i].height + inflate,
  );

  bool isFree(int i, double gap, Rect? area) {
    final own = _box(i);
    if (area != null &&
        (own.left < area.left ||
            own.right > area.right ||
            own.top < area.top ||
            own.bottom > area.bottom)) {
      return false;
    }
    for (final w in _nodes) {
      if (w != i && own.overlaps(_box(w, gap * 2))) return false;
    }
    return true;
  }

  bool _hits(int e, int w) {
    final l = links[e];
    if (w == l.u || w == l.v) return false;
    return PlanEdgeGeometry.segmentHitsRect(
      centers[l.u]!,
      centers[l.v]!,
      _box(w),
    );
  }

  bool _crosses(int e, int f) =>
      !links[e].sharesEndpointWith(links[f]) &&
      PlanEdgeGeometry.segmentsCross(
        centers[links[e].u]!,
        centers[links[e].v]!,
        centers[links[f].u]!,
        centers[links[f].v]!,
      );

  /// Part du coût qui dépend de la position des boîtes [i] et [j].
  double localCost(int i, int j) {
    final own = <int>[...?_incident[i]];
    for (final e in own) {
      _touched[e] = true;
    }
    if (j != i) {
      for (final e in _incident[j] ?? const <int>[]) {
        if (!_touched[e]) {
          _touched[e] = true;
          own.add(e);
        }
      }
    }
    var crossings = 0;
    var overlaps = 0;
    var length = 0.0;
    for (var k = 0; k < own.length; k++) {
      final e = own[k];
      length += (centers[links[e].u]! - centers[links[e].v]!).distance;
      for (final w in _nodes) {
        if (_hits(e, w)) overlaps++;
      }
      for (var f = 0; f < links.length; f++) {
        if (!_touched[f] && _crosses(e, f)) crossings++;
      }
      for (var m = k + 1; m < own.length; m++) {
        if (_crosses(e, own[m])) crossings++;
      }
    }
    for (var f = 0; f < links.length; f++) {
      if (_touched[f]) continue;
      if (_hits(f, i)) overlaps++;
      if (j != i && _hits(f, j)) overlaps++;
    }
    for (final e in own) {
      _touched[e] = false;
    }
    ops += own.length * (links.length + _nodes.length) + links.length * 2;
    return PlanLayoutMetrics(
      crossings: crossings,
      boxOverlaps: overlaps,
      totalLength: length,
    ).cost;
  }

  double totalCost() {
    var crossings = 0;
    var overlaps = 0;
    var length = 0.0;
    for (var e = 0; e < links.length; e++) {
      length += (centers[links[e].u]! - centers[links[e].v]!).distance;
      for (final w in _nodes) {
        if (_hits(e, w)) overlaps++;
      }
      for (var f = e + 1; f < links.length; f++) {
        if (_crosses(e, f)) crossings++;
      }
    }
    return PlanLayoutMetrics(
      crossings: crossings,
      boxOverlaps: overlaps,
      totalLength: length,
    ).cost;
  }
}
