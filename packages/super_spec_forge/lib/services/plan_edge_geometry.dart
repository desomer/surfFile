/// Géométrie des liens du Plan interactif, **partagée** entre le rendu du canvas
/// et la mesure de lisibilité ([PlanEdgeGeometry], [PlanLayoutLink],
/// [PlanLayoutMetrics]) : choix des bords d'ancrage, répartition des ports,
/// contrôles de Bézier, splines passant par des points réservés, puis comptage
/// des croisements et survols sur les tracés réellement dessinés.
///
/// Toute évolution du tracé se fait ici, afin que l'audit et le benchmark
/// restent fidèles à ce que voit l'utilisateur.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Path, Rect, Size;

import '../models/architecture_plan_graph.dart';
import 'plan_channel_router.dart';

/// Bords d'ancrage retenus pour un lien.
typedef PlanEdgeSides = ({
  PlanPortSide srcSide,
  PlanPortSide dstSide,
  bool spansOtherCards,
});

/// Extrémités d'un lien à tracer.
typedef PlanEdgeEnds = ({
  String srcId,
  String dstId,
  Rect srcRect,
  Rect dstRect,
  PlanEdgeSides sides,
  List<Offset> waypoints,
});

/// Lien agrégé entre deux boîtes sœurs : une seule entrée par paire, quel que
/// soit le nombre de relations parallèles ou leur sens.
class PlanLayoutLink {
  /// Crée un lien entre les indices [u] et [v].
  PlanLayoutLink({
    required this.u,
    required this.v,
    this.weight = 1.0,
    this.multiplicity = 1,
  });

  /// Indice de la première boîte.
  final int u;

  /// Indice de la seconde boîte.
  final int v;

  /// Poids cumulé des relations agrégées.
  double weight;

  /// Nombre de relations agrégées.
  int multiplicity;

  /// Vrai si les deux liens ont une boîte en commun.
  bool sharesEndpointWith(PlanLayoutLink other) =>
      u == other.u || u == other.v || v == other.u || v == other.v;
}

/// Mesures de lisibilité d'une disposition.
class PlanLayoutMetrics {
  /// Crée un relevé de mesures.
  const PlanLayoutMetrics({
    this.crossings = 0,
    this.boxOverlaps = 0,
    this.totalLength = 0.0,
    this.crossingPairs = const <String>[],
    this.boxOverlapDetails = const <String>[],
  });

  /// Mesures nulles (aucun lien).
  static const PlanLayoutMetrics zero = PlanLayoutMetrics();

  /// Coût d'un croisement dans tous les scores de disposition.
  static const double crossingCost = 10000.0;

  /// Coût d'un lien passant sur une boîte tierce.
  static const double boxOverlapCost = 6000.0;

  /// Coût par pixel de lien.
  static const double lengthCost = 0.35;

  /// Coût de la place perdue : [content] rapporté à la surface des boîtes.
  /// Occuper 10 % de la surface coûte environ quatre croisements.
  static double emptinessCost(Size content, double cardArea) => cardArea <= 0
      ? 0.0
      : (content.width * content.height / cardArea).clamp(0.0, 25.0) * 4000.0;

  /// Nombre d'intersections entre liens.
  final int crossings;

  /// Nombre de couples (lien, boîte tierce survolée).
  final int boxOverlaps;

  /// Longueur cumulée des tracés.
  final double totalLength;

  /// Jusqu'à 8 exemples de liens qui se croisent.
  final List<String> crossingPairs;

  /// Jusqu'à 8 exemples de survols.
  final List<String> boxOverlapDetails;

  /// Score à minimiser.
  double get cost =>
      crossings * crossingCost +
      boxOverlaps * boxOverlapCost +
      totalLength * lengthCost;
}

/// Fonctions pures de tracé et de mesure des liens du Plan.
abstract final class PlanEdgeGeometry {
  /// Au-delà, le routage A* n'est plus rejoué pour la seule mesure.
  static const int _maxRoutedLinksForMetrics = 160;

  /// Choisit les bords d'ancrage d'un lien entre [src] et [dst]. Si la courbe
  /// naturelle touche des [obstacles], essaie l'autre axe et garde le choix qui
  /// en touche le moins ; [isRouted] indique que le routeur contournera
  /// lui-même les boîtes, l'axe naturel suffit alors.
  static PlanEdgeSides selectSides(
    Rect src,
    Rect dst, {
    List<Rect> obstacles = const <Rect>[],
    bool isRouted = false,
  }) {
    final natural = _naturalSides(src, dst, obstacles);
    if (isRouted || obstacles.isEmpty || natural.spansOtherCards) {
      return natural;
    }
    final d = dst.center - src.center;
    final horizontal = natural.srcSide.isHorizontal;
    final room = horizontal
        ? d.dx.abs() - (src.width + dst.width) * 0.5
        : d.dy.abs() - (src.height + dst.height) * 0.5;
    if (room < 24.0) return natural;
    final PlanEdgeSides other = horizontal
        ? (
            srcSide: d.dx >= 0 ? PlanPortSide.right : PlanPortSide.left,
            dstSide: d.dx >= 0 ? PlanPortSide.left : PlanPortSide.right,
            spansOtherCards: false,
          )
        : (
            srcSide: d.dy >= 0 ? PlanPortSide.bottom : PlanPortSide.top,
            dstSide: d.dy >= 0 ? PlanPortSide.top : PlanPortSide.bottom,
            spansOtherCards: false,
          );
    int hits(PlanEdgeSides sides) {
      final start = portOnSide(src, sides.srcSide, 0.5);
      final end = portOnSide(dst, sides.dstSide, 0.5);
      final c = cubicControls(start: start, end: end, sides: sides);
      final pts = [
        for (final t in _probeTs) cubicAt(start, c.c1, c.c2, end, t),
      ];
      return obstacles.where((o) => pts.any(o.contains)).length;
    }

    final naturalHits = hits(natural);
    return naturalHits > 0 && hits(other) < naturalHits ? other : natural;
  }

  static PlanEdgeSides _naturalSides(Rect src, Rect dst, List<Rect> obstacles) {
    final dx = dst.center.dx - src.center.dx;
    final dy = dst.center.dy - src.center.dy;
    // Passer par-dessus n'a de sens que s'il y a quelque chose à enjamber
    if (dy.abs() < 42.0 &&
        dx.abs() > (src.width + dst.width) * 0.5 &&
        obstacles.any((o) => segmentHitsRect(src.center, dst.center, o))) {
      return (
        srcSide: PlanPortSide.top,
        dstSide: PlanPortSide.top,
        spansOtherCards: true,
      );
    }
    final normX = dx.abs() / math.max(1.0, (src.width + dst.width) * 0.5);
    final normY = dy.abs() / math.max(1.0, (src.height + dst.height) * 0.5);
    if (normX >= normY) {
      return (
        srcSide: dx >= 0 ? PlanPortSide.right : PlanPortSide.left,
        dstSide: dx >= 0 ? PlanPortSide.left : PlanPortSide.right,
        spansOtherCards: false,
      );
    }
    return (
      srcSide: dy >= 0 ? PlanPortSide.bottom : PlanPortSide.top,
      dstSide: dy >= 0 ? PlanPortSide.top : PlanPortSide.bottom,
      spansOtherCards: false,
    );
  }

  /// Bords d'ancrage d'un lien passant par des [waypoints] réservés : chaque
  /// extrémité fait face au point de passage le plus proche.
  static PlanEdgeSides selectSidesVia(
    Rect src,
    Rect dst,
    List<Offset> waypoints, {
    List<Rect> obstacles = const <Rect>[],
    bool isRouted = false,
  }) {
    if (waypoints.isEmpty) {
      return selectSides(src, dst, obstacles: obstacles, isRouted: isRouted);
    }
    return (
      srcSide: _sideFacing(src, waypoints.first),
      dstSide: _sideFacing(dst, waypoints.last),
      spansOtherCards: false,
    );
  }

  static PlanPortSide _sideFacing(Rect box, Offset target) {
    final dx = target.dx - box.center.dx;
    final dy = target.dy - box.center.dy;
    // Écart au bord : positif quand le point est au-delà de la boîte sur cet axe
    final outX = dx.abs() - box.width * 0.5;
    final outY = dy.abs() - box.height * 0.5;
    if (outX > outY) {
      return dx >= 0 ? PlanPortSide.right : PlanPortSide.left;
    }
    return dy >= 0 ? PlanPortSide.bottom : PlanPortSide.top;
  }

  /// Point situé à la fraction [t] du bord [side].
  static Offset portOnSide(Rect rect, PlanPortSide side, double t) =>
      switch (side) {
        PlanPortSide.top => Offset(rect.left + rect.width * t, rect.top),
        PlanPortSide.bottom => Offset(rect.left + rect.width * t, rect.bottom),
        PlanPortSide.left => Offset(rect.left, rect.top + rect.height * t),
        PlanPortSide.right => Offset(rect.right, rect.top + rect.height * t),
      };

  /// Nombre de liens qu'un bord accueille sans qu'ils se touchent presque.
  static int _capacityOf(Rect box, PlanPortSide side) =>
      1 + ((side.isHorizontal ? box.width : box.height) * 0.8 / 64.0).floor();

  /// Déleste les bords encombrés : les liens dont la cible est la plus décalée
  /// sur le côté partent du bord latéral correspondant, s'il a de la place.
  /// Réservé aux tracés confiés au routeur, qui contourne les boîtes.
  static List<PlanEdgeEnds> relieveCrowdedSides(List<PlanEdgeEnds> ends) {
    final sides = [for (final e in ends) e.sides];
    final byPort = <(String, PlanPortSide), List<(int, bool)>>{};
    for (var i = 0; i < ends.length; i++) {
      byPort.putIfAbsent((ends[i].srcId, sides[i].srcSide), () => []).add((
        i,
        true,
      ));
      byPort.putIfAbsent((ends[i].dstId, sides[i].dstSide), () => []).add((
        i,
        false,
      ));
    }
    for (final MapEntry(key: (id, side), value: ports)
        in byPort.entries.toList()) {
      final (firstIndex, firstIsSrc) = ports.first;
      final box = firstIsSrc
          ? ends[firstIndex].srcRect
          : ends[firstIndex].dstRect;
      final capacity = _capacityOf(box, side);
      if (ports.length <= capacity) continue;

      // Décalage signé de la cible au-delà du bord latéral de la boîte
      double lateral((int, bool) port) {
        final other = port.$2 ? ends[port.$1].dstRect : ends[port.$1].srcRect;
        final d = other.center - box.center;
        final along = side.isHorizontal ? d.dx : d.dy;
        final half = (side.isHorizontal ? box.width : box.height) * 0.5;
        return along.abs() <= half + 40.0 ? 0.0 : along;
      }

      final movable =
          [
            for (final p in ports)
              if (ends[p.$1].waypoints.isEmpty && lateral(p) != 0.0) p,
          ]..sort((a, b) {
            final cmp = lateral(b).abs().compareTo(lateral(a).abs());
            return cmp != 0 ? cmp : a.$1.compareTo(b.$1);
          });
      for (final p in movable) {
        if (ports.length <= capacity) break;
        final forward = lateral(p) > 0;
        final target = side.isHorizontal
            ? (forward ? PlanPortSide.right : PlanPortSide.left)
            : (forward ? PlanPortSide.bottom : PlanPortSide.top);
        final targetPorts = byPort.putIfAbsent((id, target), () => []);
        if (targetPorts.length >= _capacityOf(box, target)) continue;
        ports.remove(p);
        targetPorts.add(p);
        final (i, isSrc) = p;
        sides[i] = (
          srcSide: isSrc ? target : sides[i].srcSide,
          dstSide: isSrc ? sides[i].dstSide : target,
          spansOtherCards: false,
        );
      }
    }
    return [
      for (var i = 0; i < ends.length; i++)
        (
          srcId: ends[i].srcId,
          dstId: ends[i].dstId,
          srcRect: ends[i].srcRect,
          dstRect: ends[i].dstRect,
          sides: sides[i],
          waypoints: ends[i].waypoints,
        ),
    ];
  }

  /// Répartit les ports de chaque bord dans l'ordre des positions visées, pour
  /// éviter les croisements au départ des boîtes. Retourne les ancrages
  /// `(start, end)` de chaque lien.
  static List<({Offset start, Offset end})> distributePorts(
    List<PlanEdgeEnds> ends,
  ) {
    final buckets =
        <String, List<({int index, bool isSrc, double sortCoord})>>{};
    for (var i = 0; i < ends.length; i++) {
      final e = ends[i];
      final srcTarget = e.waypoints.isEmpty
          ? e.dstRect.center
          : e.waypoints.first;
      final dstTarget = e.waypoints.isEmpty
          ? e.srcRect.center
          : e.waypoints.last;
      buckets.putIfAbsent('${e.srcId}|${e.sides.srcSide.name}', () => []).add((
        index: i,
        isSrc: true,
        sortCoord: e.sides.srcSide.isHorizontal ? srcTarget.dx : srcTarget.dy,
      ));
      buckets.putIfAbsent('${e.dstId}|${e.sides.dstSide.name}', () => []).add((
        index: i,
        isSrc: false,
        sortCoord: e.sides.dstSide.isHorizontal ? dstTarget.dx : dstTarget.dy,
      ));
    }
    final srcT = List<double>.filled(ends.length, 0.5);
    final dstT = List<double>.filled(ends.length, 0.5);
    for (final bucket in buckets.values) {
      bucket.sort((a, b) => a.sortCoord.compareTo(b.sortCoord));
      final m = bucket.length;
      for (var k = 0; k < m; k++) {
        final margin = m <= 3 ? 0.18 : 0.1;
        final t = m == 1 ? 0.5 : margin + (1 - 2 * margin) * k / (m - 1);
        (bucket[k].isSrc ? srcT : dstT)[bucket[k].index] = t;
      }
    }
    return [
      for (var i = 0; i < ends.length; i++)
        (
          start: portOnSide(ends[i].srcRect, ends[i].sides.srcSide, srcT[i]),
          end: portOnSide(ends[i].dstRect, ends[i].sides.dstSide, dstT[i]),
        ),
    ];
  }

  /// Normale au segment, indépendante du sens source/cible, afin de séparer
  /// les liens parallèles du même côté.
  static Offset canonicalNormal(Offset start, Offset end) {
    final delta = end - start;
    final dist = delta.distance;
    if (dist <= 1) return const Offset(0, -1);
    final flip =
        (start.dx < end.dx || (start.dx == end.dx && start.dy <= end.dy))
        ? 1.0
        : -1.0;
    return Offset((-delta.dy / dist) * flip, (delta.dx / dist) * flip);
  }

  /// Point de la Bézier cubique au paramètre [t].
  static Offset cubicAt(Offset a, Offset c1, Offset c2, Offset b, double t) {
    final mt = 1.0 - t;
    return a * (mt * mt * mt) +
        c1 * (3 * mt * mt * t) +
        c2 * (3 * mt * t * t) +
        b * (t * t * t);
  }

  /// Point de la Bézier quadratique au paramètre [t].
  static Offset quadraticAt(Offset a, Offset c, Offset b, double t) {
    final mt = 1.0 - t;
    return a * (mt * mt) + c * (2 * mt * t) + b * (t * t);
  }

  static const List<double> _probeTs = <double>[
    0.15,
    0.25,
    0.35,
    0.5,
    0.65,
    0.75,
    0.85,
  ];

  /// Points de contrôle de la courbe cubique, décalés si besoin pour éviter les
  /// [obstacles]. À défaut de tracé libre, retient le décalage qui en touche
  /// le moins.
  static ({Offset c1, Offset c2}) cubicControls({
    required Offset start,
    required Offset end,
    required PlanEdgeSides sides,
    double curvature = 1.0,
    int parallelIndex = 0,
    int parallelTotal = 1,
    Offset manualShift = Offset.zero,
    List<Rect> obstacles = const <Rect>[],
  }) {
    final normal = canonicalNormal(start, end);
    var handleLen = ((end - start).distance * 0.36 * curvature).clamp(
      28.0,
      220.0,
    );
    if (sides.spansOtherCards) {
      handleLen = math.max(handleLen, 72.0 * curvature);
    }
    final parallelOffset = parallelTotal > 1
        ? normal * ((parallelIndex - (parallelTotal - 1) / 2.0) * 28.0)
        : Offset.zero;
    final c1 =
        start +
        sides.srcSide.outwardNormal * handleLen +
        parallelOffset +
        manualShift;
    final c2 =
        end +
        sides.dstSide.outwardNormal * handleLen +
        parallelOffset +
        manualShift;
    if (obstacles.isEmpty) return (c1: c1, c2: c2);

    final shift = _bestShift(
      const <double>[0, 78, -78, 148, -148, 216, -216],
      (s) => [
        for (final t in _probeTs)
          cubicAt(start, c1 + normal * s, c2 + normal * s, end, t),
      ],
      obstacles,
    );
    return (c1: c1 + normal * shift, c2: c2 + normal * shift);
  }

  /// Point de contrôle de l'arc quadratique, avec le même évitement que
  /// [cubicControls].
  static Offset quadraticControl({
    required Offset start,
    required Offset end,
    required Rect srcRect,
    required Rect dstRect,
    required PlanEdgeSides sides,
    double curvature = 1.0,
    int parallelIndex = 0,
    int parallelTotal = 1,
    Offset manualShift = Offset.zero,
    List<Rect> obstacles = const <Rect>[],
  }) {
    final normal = canonicalNormal(start, end);
    final mid = (start + end) / 2;
    final slot = parallelIndex - (parallelTotal - 1) / 2.0;
    Offset control;
    if (sides.spansOtherCards) {
      final archLift =
          (58.0 +
              (((srcRect.center.dx - dstRect.center.dx).abs() - 300.0) * 0.12)
                  .clamp(0.0, 96.0)) *
          curvature;
      control = Offset(mid.dx, mid.dy - archLift - slot * 28.0);
    } else if (parallelTotal > 1) {
      control = mid + normal * (slot * 34.0 * curvature);
    } else {
      final offset =
          math.min(36.0, math.max(12.0, (end - start).distance * 0.12)) *
          curvature;
      control = mid + normal * offset;
    }
    control += manualShift;
    if (obstacles.isEmpty) return control;

    Offset shifted(double s) => s == 0 ? control : mid + normal * s;
    return shifted(
      _bestShift(
        const <double>[0, 84, -84, 152, -152, 220, -220],
        (s) => [
          for (final t in _probeTs) quadraticAt(start, shifted(s), end, t),
        ],
        obstacles,
      ),
    );
  }

  static double _bestShift(
    List<double> shifts,
    List<Offset> Function(double shift) sample,
    List<Rect> obstacles,
  ) {
    var best = shifts.first;
    var bestHits = 1 << 30;
    for (final s in shifts) {
      final pts = sample(s);
      var hits = 0;
      for (final r in obstacles) {
        if (pts.any(r.contains)) hits++;
      }
      if (hits < bestHits) {
        bestHits = hits;
        best = s;
      }
      if (hits == 0) break;
    }
    return best;
  }

  /// Segments cubiques d'une courbe lisse passant par [waypoints] : tangente
  /// normale au bord aux extrémités, tangente de Catmull-Rom aux passages.
  static List<({Offset from, Offset c1, Offset c2, Offset to})> splineVia({
    required Offset start,
    required Offset end,
    required List<Offset> waypoints,
    required PlanEdgeSides sides,
  }) {
    final pts = <Offset>[start, ...waypoints, end];
    Offset tangentAt(int i) {
      if (i == 0) return sides.srcSide.outwardNormal;
      if (i == pts.length - 1) return -sides.dstSide.outwardNormal;
      final d = pts[i + 1] - pts[i - 1];
      return d.distance < 1 ? Offset.zero : d / d.distance;
    }

    return [
      for (var i = 0; i < pts.length - 1; i++)
        () {
          final len = (pts[i + 1] - pts[i]).distance * 0.36;
          return (
            from: pts[i],
            c1: pts[i] + tangentAt(i) * len,
            c2: pts[i + 1] - tangentAt(i + 1) * len,
            to: pts[i + 1],
          );
        }(),
    ];
  }

  /// Retire les [waypoints] inutiles d'un lien : seuls restent ceux qui font
  /// contourner une boîte de [obstacles]. Sans cela, un lien long ondule d'une
  /// couche à l'autre alors que la voie est libre. Le tracé simplifié n'est
  /// retenu que s'il ne touche pas plus de boîtes que l'original.
  static List<Offset> simplifyWaypoints({
    required Rect src,
    required Rect dst,
    required List<Offset> waypoints,
    required List<Rect> obstacles,
  }) {
    if (waypoints.isEmpty) return waypoints;
    int hits(List<Offset> via) {
      final sides = selectSidesVia(src, dst, via, obstacles: obstacles);
      final start = portOnSide(src, sides.srcSide, 0.5);
      final end = portOnSide(dst, sides.dstSide, 0.5);
      final List<Offset> line;
      if (via.isEmpty) {
        final c = cubicControls(
          start: start,
          end: end,
          sides: sides,
          obstacles: obstacles,
        );
        line = [
          for (var k = 0; k <= 16; k++) cubicAt(start, c.c1, c.c2, end, k / 16),
        ];
      } else {
        line = [
          start,
          for (final s in splineVia(
            start: start,
            end: end,
            waypoints: via,
            sides: sides,
          ))
            for (var k = 1; k <= 8; k++)
              cubicAt(s.from, s.c1, s.c2, s.to, k / 8),
        ];
      }
      return obstacles.where((o) {
        for (var i = 0; i < line.length - 1; i++) {
          if (segmentHitsRect(line[i], line[i + 1], o)) return true;
        }
        return false;
      }).length;
    }

    final originalHits = hits(waypoints);
    if (hits(const <Offset>[]) <= originalHits) return const <Offset>[];

    // Chemin le plus court en nombre de points, puis en longueur ; deux points
    // consécutifs restent toujours reliables, le chemin existe donc toujours
    final pts = <Offset>[src.center, ...waypoints, dst.center];
    final cost = List<double>.filled(pts.length, double.infinity)..[0] = 0.0;
    final from = List<int>.filled(pts.length, 0);
    for (var b = 1; b < pts.length; b++) {
      for (var a = 0; a < b; a++) {
        if (b - a > 1 &&
            obstacles.any((o) => segmentHitsRect(pts[a], pts[b], o))) {
          continue;
        }
        final candidate = cost[a] + 1e6 + (pts[b] - pts[a]).distance;
        if (candidate < cost[b]) {
          cost[b] = candidate;
          from[b] = a;
        }
      }
    }
    final kept = <Offset>[];
    for (var i = from[pts.length - 1]; i > 0; i = from[i]) {
      kept.insert(0, pts[i]);
    }
    return kept.isNotEmpty && hits(kept) <= originalHits ? kept : waypoints;
  }

  /// Redonne son style de courbe à un [route] orthogonal calculé par le routeur
  /// (liens vers un Rail Hub) : en `cubic` ou `quadratic`, des courbes en S ; en
  /// `straight`, des droites. Chaque segment saute autant de coudes que possible
  /// sans toucher les [obstacles] ; à défaut, il arrondit le coude sur place.
  /// [keepShape] interdit ces raccourcis (tracé ajusté à la main).
  static List<({Offset from, Offset c1, Offset c2, Offset to})> restyleRoute({
    required List<Offset> route,
    required PlanEdgeCurveStyle style,
    required Iterable<Rect> obstacles,
    bool keepShape = false,
  }) {
    // Sommets utiles : sans doublons ni points alignés dans le même sens
    final pts = <Offset>[];
    for (final p in route) {
      if (pts.isNotEmpty && (p - pts.last).distance < 0.5) continue;
      if (pts.length > 1) {
        final a = pts.last - pts[pts.length - 2];
        final b = p - pts.last;
        final cos =
            (a.dx * b.dx + a.dy * b.dy) / (a.distance * b.distance);
        if (cos > 0.9999) pts.removeLast();
      }
      pts.add(p);
    }
    if (pts.length < 2) {
      final a = route.first;
      final b = route.last;
      return [(from: a, c1: a, c2: b, to: b)];
    }

    ({Offset from, Offset c1, Offset c2, Offset to}) line(Offset a, Offset b) =>
        (from: a, c1: a + (b - a) / 3, c2: a + (b - a) * (2 / 3), to: b);
    bool isFree(({Offset from, Offset c1, Offset c2, Offset to}) s) {
      final bounds = _boundsOf([s.from, s.c1, s.c2, s.to]);
      final near = [
        for (final o in obstacles)
          if (_touches(bounds, o)) o,
      ];
      if (near.isEmpty) return true;
      var prev = s.from;
      for (var k = 1; k <= 16; k++) {
        final p = cubicAt(s.from, s.c1, s.c2, s.to, k / 16);
        if (near.any((o) => segmentHitsRect(prev, p, o))) return false;
        prev = p;
      }
      return true;
    }

    final result = <({Offset from, Offset c1, Offset c2, Offset to})>[];
    if (style == PlanEdgeCurveStyle.straight) {
      for (var i = 0; i < pts.length - 1;) {
        var j = keepShape ? i + 1 : pts.length - 1;
        while (j > i + 1 && !isFree(line(pts[i], pts[j]))) {
          j--;
        }
        result.add(line(pts[i], pts[j]));
        i = j;
      }
      return result;
    }

    // Points de passage : les extrémités et le milieu de chaque segment
    // intérieur, où la courbe est tangente au segment
    final last = pts.length - 2;
    Offset direction(int segment) {
      final d = pts[segment + 1] - pts[segment];
      return d / d.distance;
    }

    final anchors = <Offset>[
      pts.first,
      for (var s = 1; s < last; s++) (pts[s] + pts[s + 1]) / 2,
      if (last > 0) pts.last,
    ];
    if (last == 0) return [line(pts.first, pts.last)];

    ({Offset from, Offset c1, Offset c2, Offset to}) sweep(int i, int j) {
      final a = anchors[i];
      final b = anchors[j];
      final d = b - a;
      double reach(Offset tangent) => math.max(
        (d.dx * tangent.dx + d.dy * tangent.dy) * (2 / 3),
        math.min(d.distance * 0.25, 80.0),
      );
      final ta = direction(i);
      final tb = direction(j);
      return (from: a, c1: a + ta * reach(ta), c2: b - tb * reach(tb), to: b);
    }

    for (var i = 0; i < last;) {
      var j = keepShape ? i + 1 : last;
      while (j > i + 1 && !isFree(sweep(i, j))) {
        j--;
      }
      if (j > i + 1) {
        result.add(sweep(i, j));
        i = j;
        continue;
      }
      // Un seul coude : arrondi le plus ample qui ne touche rien
      final a = anchors[i];
      final b = anchors[j];
      final corner = pts[i + 1];
      final wide = (
        from: a,
        c1: a + (corner - a) * (2 / 3),
        c2: b + (corner - b) * (2 / 3),
        to: b,
      );
      if (isFree(wide)) {
        result.add(wide);
      } else {
        final ra = math.min(16.0, (corner - a).distance);
        final rb = math.min(16.0, (corner - b).distance);
        final from = corner - direction(i) * ra;
        final to = corner + direction(j) * rb;
        result
          ..add(line(a, from))
          ..add((
            from: from,
            c1: from + (corner - from) * (2 / 3),
            c2: to + (corner - to) * (2 / 3),
            to: to,
          ))
          ..add(line(to, b));
      }
      i = j;
    }
    return result;
  }

  /// Obstacles d'un lien pour [restyleRoute] : toutes les boîtes, les deux
  /// extrémités étant légèrement rétrécies pour laisser partir le lien.
  static List<Rect> restyleObstacles(
    Map<String, Rect> boxes,
    String srcId,
    String dstId,
  ) => [
    for (final MapEntry(key: id, value: rect) in boxes.entries)
      id == srcId || id == dstId ? rect.deflate(2.0) : rect.inflate(3.0),
  ];

  /// Tracé vectoriel des segments de [splineVia] ou [restyleRoute].
  static Path splinePath(
    List<({Offset from, Offset c1, Offset c2, Offset to})> segments,
  ) {
    final path = Path()..moveTo(segments.first.from.dx, segments.first.from.dy);
    for (final s in segments) {
      path.cubicTo(s.c1.dx, s.c1.dy, s.c2.dx, s.c2.dy, s.to.dx, s.to.dy);
    }
    return path;
  }

  /// Par défaut, toute boîte tierce fait obstacle à un lien.
  static bool _anyThirdBox(PlanLayoutLink link, int box) =>
      box != link.u && box != link.v;

  /// Polyligne approchant la courbe dessinée d'un lien non confié au routeur.
  static List<Offset> _curveLine(
    PlanEdgeEnds e, {
    required Offset start,
    required Offset end,
    required PlanLayoutPlan plan,
    required List<Rect> obstacles,
  }) => switch (plan.edgeCurveStyle) {
      PlanEdgeCurveStyle.straight ||
      PlanEdgeCurveStyle.orthogonal => <Offset>[start, ...e.waypoints, end],
      _ when e.waypoints.isNotEmpty => <Offset>[
        start,
        for (final s in splineVia(
          start: start,
          end: end,
          waypoints: e.waypoints,
          sides: e.sides,
        ))
          for (var k = 1; k <= 6; k++)
            cubicAt(s.from, s.c1, s.c2, s.to, k / 6),
      ],
      PlanEdgeCurveStyle.cubic => () {
        final c = cubicControls(
          start: start,
          end: end,
          sides: e.sides,
          curvature: plan.edgeCurvature,
          obstacles: obstacles,
        );
        return <Offset>[
          for (var k = 0; k <= 12; k++)
            cubicAt(start, c.c1, c.c2, end, k / 12),
        ];
      }(),
      PlanEdgeCurveStyle.quadratic => () {
        final c = quadraticControl(
          start: start,
          end: end,
          srcRect: e.srcRect,
          dstRect: e.dstRect,
          sides: e.sides,
          curvature: plan.edgeCurvature,
          obstacles: obstacles,
        );
        return <Offset>[
          for (var k = 0; k <= 10; k++) quadraticAt(start, c, end, k / 10),
        ];
      }(),
    };

  /// Démêle les liens d'une même boîte qui se croisent : chacun a choisi son
  /// bord seul, alors qu'échanger les bords suffit souvent. Un changement n'est
  /// retenu que s'il réduit les croisements sans faire survoler plus de boîtes.
  /// Les liens [isRouted] sont laissés au routeur ; [obstaclesOf] donne les
  /// boîtes que la courbe d'un lien doit éviter.
  static List<PlanEdgeEnds> uncrossSharedSides(
    List<PlanEdgeEnds> ends, {
    required PlanLayoutPlan plan,
    required bool Function(int index) isRouted,
    required List<Rect> Function(int index) obstaclesOf,
  }) {
    final n = ends.length;
    if (n < 2 || n > _maxRoutedLinksForMetrics) return ends;
    final routed = [for (var i = 0; i < n; i++) isRouted(i)];
    if (routed.every((r) => r)) return ends;
    final obstacles = [
      for (var i = 0; i < n; i++) routed[i] ? const <Rect>[] : obstaclesOf(i),
    ];

    List<Offset> lineOf(PlanEdgeEnds e, ({Offset start, Offset end}) p, int i) =>
        routed[i]
        ? const <Offset>[]
        : _curveLine(
            e,
            start: p.start,
            end: p.end,
            plan: plan,
            obstacles: plan.avoidBoxCrossings && e.waypoints.isEmpty
                ? obstacles[i]
                : const <Rect>[],
          );
    double lengthOf(List<Offset> line) {
      var length = 0.0;
      for (var s = 0; s < line.length - 1; s++) {
        length += (line[s + 1] - line[s]).distance;
      }
      return length;
    }

    // Boîtes touchées, marge comprise ou non : frôler n'est pas survoler
    int overlaps(List<Offset> line, int i, {required bool withMargin}) {
      var count = 0;
      final bounds = _boundsOf(line);
      for (final padded in obstacles[i]) {
        final o = withMargin ? padded : _coreOf(padded.deflate(4.0));
        if (!_touches(bounds, o)) continue;
        for (var s = 0; s < line.length - 1; s++) {
          if (segmentHitsRect(line[s], line[s + 1], o)) {
            count++;
            break;
          }
        }
      }
      return count;
    }

    int crossings(List<Offset> a, Rect boundsA, List<Offset> b, Rect boundsB) {
      if (a.isEmpty || b.isEmpty || !_touches(boundsA, boundsB)) return 0;
      var hits = 0;
      for (var s = 0; s < a.length - 1; s++) {
        for (var t = 0; t < b.length - 1; t++) {
          if (segmentsCross(a[s], a[s + 1], b[t], b[t + 1])) hits++;
        }
      }
      return hits;
    }

    var current = ends;
    var ports = distributePorts(current);
    var lines = [for (var i = 0; i < n; i++) lineOf(current[i], ports[i], i)];
    var bounds = [for (final l in lines) _boundsOf(l)];

    // Bord faisant face à l'autre boîte sur l'axe opposé, si elle le dépasse
    // assez pour que la courbe parte franchement dans cette direction
    PlanPortSide? otherSide(PlanEdgeEnds e, bool atSrc) {
      final box = atSrc ? e.srcRect : e.dstRect;
      final far = atSrc ? e.dstRect : e.srcRect;
      final side = atSrc ? e.sides.srcSide : e.sides.dstSide;
      final d = far.center - box.center;
      if (side.isHorizontal) {
        if (d.dx.abs() < box.width * 0.5 + 24.0) return null;
        return d.dx > 0 ? PlanPortSide.right : PlanPortSide.left;
      }
      if (d.dy.abs() < box.height * 0.5 + 24.0) return null;
      return d.dy > 0 ? PlanPortSide.bottom : PlanPortSide.top;
    }

    PlanEdgeEnds? turned(PlanEdgeEnds e, {bool src = false, bool dst = false}) {
      final newSrc = src ? otherSide(e, true) : e.sides.srcSide;
      final newDst = dst ? otherSide(e, false) : e.sides.dstSide;
      if (newSrc == null || newDst == null) return null;
      return (
        srcId: e.srcId,
        dstId: e.dstId,
        srcRect: e.srcRect,
        dstRect: e.dstRect,
        sides: (srcSide: newSrc, dstSide: newDst, spansOtherCards: false),
        waypoints: e.waypoints,
      );
    }

    bool isMovable(int i) =>
        !routed[i] &&
        current[i].waypoints.isEmpty &&
        !current[i].sides.spansOtherCards;

    // Budget d'essais : ce calcul est rejoué pendant un déplacement à la souris
    var budget = 160;
    bool improvePair(int i, int j) {
      final a = current[i];
      final b = current[j];
      final aAtSrc = a.srcId == b.srcId || a.srcId == b.dstId;
      final aAtDst = a.dstId == b.srcId || a.dstId == b.dstId;
      if (aAtSrc == aAtDst) return false; // aucune boîte commune, ou les deux
      final bAtSrc = b.srcId == (aAtSrc ? a.srcId : a.dstId);
      final aNear = isMovable(i) ? turned(a, src: aAtSrc, dst: aAtDst) : null;
      final bNear = isMovable(j) ? turned(b, src: bAtSrc, dst: !bAtSrc) : null;
      final aFar = isMovable(i) ? turned(a, src: aAtDst, dst: aAtSrc) : null;
      final bFar = isMovable(j) ? turned(b, src: !bAtSrc, dst: bAtSrc) : null;
      final aBoth = isMovable(i) ? turned(a, src: true, dst: true) : null;
      final bBoth = isMovable(j) ? turned(b, src: true, dst: true) : null;
      var bestGain = 3000.0;
      List<PlanEdgeEnds>? bestEnds;
      late List<({Offset start, Offset end})> bestPorts;
      late List<List<Offset>> bestLines;
      late List<Rect> bestBounds;
      for (final (na, nb) in [
        if (aNear != null) (aNear, b),
        if (bNear != null) (a, bNear),
        if (aNear != null && bNear != null) (aNear, bNear),
        if (aFar != null) (aFar, b),
        if (bFar != null) (a, bFar),
        if (aBoth != null) (aBoth, b),
        if (bBoth != null) (a, bBoth),
      ]) {
        if (budget-- <= 0) break;
        final trial = List<PlanEdgeEnds>.of(current);
        trial[i] = na;
        trial[j] = nb;
        final trialPorts = distributePorts(trial);
        final changed = [
          for (var k = 0; k < n; k++)
            if (!routed[k] &&
                (k == i || k == j || trialPorts[k] != ports[k]))
              k,
        ];
        final isChanged = changed.toSet();
        final trialLines = List<List<Offset>>.of(lines);
        final trialBounds = List<Rect>.of(bounds);
        for (final k in changed) {
          trialLines[k] = lineOf(trial[k], trialPorts[k], k);
          trialBounds[k] = _boundsOf(trialLines[k]);
        }
        var gain = 0.0;
        var fewer = 0;
        var moreOverlaps = 0;
        var moreGrazes = 0;
        for (final k in changed) {
          gain +=
              (lengthOf(lines[k]) - lengthOf(trialLines[k])) *
              PlanLayoutMetrics.lengthCost;
          moreOverlaps +=
              overlaps(trialLines[k], k, withMargin: false) -
              overlaps(lines[k], k, withMargin: false);
          moreGrazes +=
              overlaps(trialLines[k], k, withMargin: true) -
              overlaps(lines[k], k, withMargin: true);
          for (var m = 0; m < n; m++) {
            if (m == k || (m < k && isChanged.contains(m))) continue;
            fewer +=
                crossings(lines[k], bounds[k], lines[m], bounds[m]) -
                crossings(
                  trialLines[k],
                  trialBounds[k],
                  trialLines[m],
                  trialBounds[m],
                );
          }
        }
        gain +=
            fewer * PlanLayoutMetrics.crossingCost -
            moreOverlaps * PlanLayoutMetrics.boxOverlapCost;
        if (fewer > 0 &&
            moreOverlaps <= 0 &&
            moreGrazes <= 0 &&
            gain > bestGain) {
          bestGain = gain;
          bestEnds = trial;
          bestPorts = trialPorts;
          bestLines = trialLines;
          bestBounds = trialBounds;
        }
      }
      if (bestEnds == null) return false;
      current = bestEnds;
      ports = bestPorts;
      lines = bestLines;
      bounds = bestBounds;
      return true;
    }

    for (var pass = 0; pass < 3; pass++) {
      var improved = false;
      for (var i = 0; i < n && budget > 0; i++) {
        for (var j = i + 1; j < n && budget > 0; j++) {
          final a = current[i];
          final b = current[j];
          if (a.srcId != b.srcId &&
              a.srcId != b.dstId &&
              a.dstId != b.srcId &&
              a.dstId != b.dstId) {
            continue;
          }
          if (crossings(lines[i], bounds[i], lines[j], bounds[j]) == 0) {
            continue;
          }
          if (improvePair(i, j)) improved = true;
        }
      }
      if (!improved || budget <= 0) break;
    }
    return current;
  }

  /// Polylignes approchant les tracés dessinés pour [links], selon le style de
  /// courbe de [plan]. Un lien par paire de boîtes ; les poignées manuelles
  /// sont ignorées. [isObstacle] exclut les boîtes qui contiennent une extrémité.
  static List<List<Offset>> polylinesFor({
    required List<String> ids,
    required List<Rect> rects,
    required List<PlanLayoutLink> links,
    required PlanLayoutPlan plan,
    Map<String, PlanHubRailSide> hubSidesById =
        const <String, PlanHubRailSide>{},
    Map<String, List<Offset>> waypointsByPair = const <String, List<Offset>>{},
    bool Function(PlanLayoutLink link, int box) isObstacle = _anyThirdBox,
    Set<int> containers = const <int>{},
  }) {
    final avoid = plan.avoidBoxCrossings && rects.length <= 60;
    bool goesToRouter(PlanLayoutLink l) =>
        plan.edgeCurveStyle == PlanEdgeCurveStyle.orthogonal ||
        hubSidesById.containsKey(ids[l.u]) ||
        hubSidesById.containsKey(ids[l.v]);
    List<Rect> obstaclesOf(PlanLayoutLink l) => <Rect>[
      for (var w = 0; w < rects.length; w++)
        if (isObstacle(l, w)) rects[w].inflate(4.0),
    ];
    var ends = <PlanEdgeEnds>[
      for (final l in links)
        () {
          final wps =
              waypointsByPair['${ids[l.u]}->${ids[l.v]}'] ?? const <Offset>[];
          return (
            srcId: ids[l.u],
            dstId: ids[l.v],
            srcRect: rects[l.u],
            dstRect: rects[l.v],
            sides: selectSidesVia(
              rects[l.u],
              rects[l.v],
              wps,
              obstacles: obstaclesOf(l),
              isRouted: goesToRouter(l),
            ),
            waypoints: wps,
          );
        }(),
    ];
    if (plan.edgeCurveStyle == PlanEdgeCurveStyle.orthogonal &&
        hubSidesById.isEmpty) {
      ends = relieveCrowdedSides(ends);
    }
    ends = uncrossSharedSides(
      ends,
      plan: plan,
      isRouted: (i) => goesToRouter(links[i]),
      obstaclesOf: (i) => obstaclesOf(links[i]),
    );
    final ports = distributePorts(ends);
    final canRoute = links.length <= _maxRoutedLinksForMetrics;
    final result = List<List<Offset>>.filled(links.length, const <Offset>[]);
    final routedInputs = <PlanChannelRouteInput>[];
    final routedIndices = <int>[];

    for (var i = 0; i < links.length; i++) {
      final e = ends[i];
      final start = ports[i].start;
      final end = ports[i].end;
      final srcHub = hubSidesById[e.srcId];
      final dstHub = hubSidesById[e.dstId];
      final needsRouter =
          plan.edgeCurveStyle == PlanEdgeCurveStyle.orthogonal ||
          srcHub != null ||
          dstHub != null;
      if (needsRouter && canRoute) {
        routedIndices.add(i);
        routedInputs.add(
          PlanChannelRouteInput(
            key: '${e.srcId}->${e.dstId}',
            srcNodeId: e.srcId,
            dstNodeId: e.dstId,
            srcRect: e.srcRect,
            dstRect: e.dstRect,
            srcSide: e.sides.srcSide,
            dstSide: e.sides.dstSide,
            start: start,
            end: end,
            dummyWaypoints: e.waypoints,
            srcHubRailSide: srcHub,
            dstHubRailSide: dstHub,
          ),
        );
        continue;
      }
      if (needsRouter) {
        result[i] = <Offset>[start, ...e.waypoints, end];
        continue;
      }
      final obstacles = avoid && e.waypoints.isEmpty
          ? obstaclesOf(links[i])
          : const <Rect>[];
      result[i] = _curveLine(
        e,
        start: start,
        end: end,
        plan: plan,
        obstacles: obstacles,
      );
    }

    if (routedInputs.isNotEmpty) {
      final boxes = <String, Rect>{
        for (var i = 0; i < ids.length; i++)
          if (!containers.contains(i)) ids[i]: rects[i],
      };
      final routed = PlanChannelRouter.routeAll(
        inputs: routedInputs,
        obstacleRectsById: boxes,
        containerRects: [for (final i in containers) rects[i]],
        trunkBundling: plan.trunkBundling,
      );
      for (var k = 0; k < routedIndices.length; k++) {
        final route = routed[k].waypoints;
        if (plan.edgeCurveStyle == PlanEdgeCurveStyle.orthogonal) {
          result[routedIndices[k]] = route;
          continue;
        }
        final input = routedInputs[k];
        result[routedIndices[k]] = <Offset>[
          route.first,
          for (final s in restyleRoute(
            route: route,
            style: plan.edgeCurveStyle,
            obstacles: restyleObstacles(
              boxes,
              input.srcNodeId,
              input.dstNodeId,
            ),
          ))
            for (var t = 1; t <= 8; t++)
              cubicAt(s.from, s.c1, s.c2, s.to, t / 8),
        ];
      }
    }
    return result;
  }

  /// Mesure croisements, survols et longueur sur des [polylines] (une par
  /// lien), y compris entre liens partant d'une même boîte.
  static PlanLayoutMetrics measure({
    required List<String> titles,
    required List<Rect> rects,
    required List<PlanLayoutLink> links,
    required List<List<Offset>> polylines,
    bool Function(PlanLayoutLink link, int box) isObstacle = _anyThirdBox,
  }) {
    var crossings = 0;
    var overlaps = 0;
    var length = 0.0;
    final pairs = <String>[];
    final details = <String>[];
    final bounds = <Rect>[for (final p in polylines) _boundsOf(p)];
    String name(PlanLayoutLink l) => '${titles[l.u]} → ${titles[l.v]}';

    for (var i = 0; i < links.length; i++) {
      final line = polylines[i];
      for (var s = 0; s < line.length - 1; s++) {
        length += (line[s + 1] - line[s]).distance;
      }
      for (var w = 0; w < rects.length; w++) {
        if (!isObstacle(links[i], w)) continue;
        final box = _coreOf(rects[w]);
        if (!_touches(bounds[i], box)) continue;
        for (var s = 0; s < line.length - 1; s++) {
          if (segmentHitsRect(line[s], line[s + 1], box)) {
            overlaps++;
            if (details.length < 8) {
              details.add('${name(links[i])} survole ${titles[w]}');
            }
            break;
          }
        }
      }
      for (var j = i + 1; j < links.length; j++) {
        if (!_touches(bounds[i], bounds[j])) continue;
        // Décalage infime : deux tracés symétriques se coupent souvent pile sur
        // un sommet, cas que le test strict ne compte pas. Deux liens d'une même
        // boîte, eux, ont souvent un tronc commun : comparés sans décalage, leur
        // embranchement n'est pas pris pour un croisement.
        final other = links[i].sharesEndpointWith(links[j])
            ? polylines[j]
            : [for (final p in polylines[j]) p + const Offset(.037, .021)];
        var hits = 0;
        for (var s = 0; s < line.length - 1; s++) {
          for (var t = 0; t < other.length - 1; t++) {
            if (segmentsCross(line[s], line[s + 1], other[t], other[t + 1])) {
              hits++;
            }
          }
        }
        if (hits > 0) {
          crossings += hits;
          if (pairs.length < 8) {
            pairs.add('${name(links[i])} croise ${name(links[j])}');
          }
        }
      }
    }
    return PlanLayoutMetrics(
      crossings: crossings,
      boxOverlaps: overlaps,
      totalLength: length,
      crossingPairs: pairs,
      boxOverlapDetails: details,
    );
  }

  /// Boîte sans son pourtour : effleurer un bord n'est pas un survol.
  static Rect _coreOf(Rect box) => Rect.fromCenter(
    center: box.center,
    width: box.width * 0.94,
    height: box.height * 0.94,
  );

  static Rect _boundsOf(List<Offset> pts) {
    var l = double.infinity;
    var t = double.infinity;
    var r = double.negativeInfinity;
    var b = double.negativeInfinity;
    for (final p in pts) {
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      r = math.max(r, p.dx);
      b = math.max(b, p.dy);
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  // `Rect.overlaps` exclut les rectangles plats, or un segment droit en est un
  static bool _touches(Rect a, Rect b) =>
      a.left <= b.right &&
      b.left <= a.right &&
      a.top <= b.bottom &&
      b.top <= a.bottom;

  static double _cross(Offset o, Offset p, Offset q) =>
      (p.dx - o.dx) * (q.dy - o.dy) - (p.dy - o.dy) * (q.dx - o.dx);

  /// Vrai si les segments `[a,b]` et `[c,d]` se coupent strictement.
  static bool segmentsCross(Offset a, Offset b, Offset c, Offset d) {
    const eps = 1e-6;
    final d1 = _cross(c, d, a);
    final d2 = _cross(c, d, b);
    if (!((d1 > eps && d2 < -eps) || (d1 < -eps && d2 > eps))) return false;
    final d3 = _cross(a, b, c);
    final d4 = _cross(a, b, d);
    return (d3 > eps && d4 < -eps) || (d3 < -eps && d4 > eps);
  }

  /// Vrai si le segment `[a,b]` traverse [box] (découpage de Liang-Barsky).
  static bool segmentHitsRect(Offset a, Offset b, Rect box) {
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

    return clip(-dx, a.dx - box.left) &&
        clip(dx, box.right - a.dx) &&
        clip(-dy, a.dy - box.top) &&
        clip(dy, box.bottom - a.dy);
  }
}
