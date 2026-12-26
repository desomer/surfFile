/// Routeur orthogonal sans collision sur **grille de gouttières libres (A*)**
/// avec pistes parallèles dédiées, tronc commun en peigne à 90°, passages par
/// Dummy Nodes et branchements propres sur Rails Hubs Transverses
/// ([PlanChannelRouter], [PlanChannelRouteInput], [PlanChannelRouteOutput]).
///
/// Principe (façon ELK / Lucidchart / Draw.io) :
/// 1. Extrait toutes les coordonnées X et Y des **couloirs vides (gouttières)**
///    entre les boîtes et sur le pourtour du graphe.
/// 2. Connecte chaque port source/cible à sa gouttière libre la plus proche
///    via un court raccord perpendiculaire.
/// 3. Cherche le chemin orthogonal optimal par **A* sur grille de gouttières**
///    avec coût de distance + pénalité de coude (favorise les lignes droites) +
///    pénalité de congestion (étale naturellement les câbles) + interdiction
///    stricte de traverser toute boîte obstacle.
/// 4. Sépare les câbles partageant une même gouttière sur des **pistes
///    parallèles dédiées** (`7 px` d'écart) pour éviter les paquets superposés.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Path, Rect;

import '../models/architecture_plan_graph.dart' show PlanHubRailSide;

/// Côté d'ancrage d'un port sur le bord d'une boîte.
enum PlanPortSide {
  /// Bord supérieur.
  top,

  /// Bord droit.
  right,

  /// Bord inférieur.
  bottom,

  /// Bord gauche.
  left;

  /// Vrai si le bord est horizontal (`top` ou `bottom`).
  bool get isHorizontal => this == top || this == bottom;

  /// Vecteur normal sortant unitaire du bord.
  Offset get outwardNormal => switch (this) {
    PlanPortSide.top => const Offset(0, -1),
    PlanPortSide.right => const Offset(1, 0),
    PlanPortSide.bottom => const Offset(0, 1),
    PlanPortSide.left => const Offset(-1, 0),
  };
}

/// Spécification d'une arête à router dans [PlanChannelRouter].
class PlanChannelRouteInput {
  /// Crée une demande de routage pour une arête.
  const PlanChannelRouteInput({
    required this.key,
    required this.srcNodeId,
    required this.dstNodeId,
    required this.srcRect,
    required this.dstRect,
    required this.srcSide,
    required this.dstSide,
    required this.start,
    required this.end,
    this.dummyWaypoints = const <Offset>[],
    this.manualShift = Offset.zero,
    bool isSrcHubRail = false,
    bool isDstHubRail = false,
    PlanHubRailSide? srcHubRailSide,
    PlanHubRailSide? dstHubRailSide,
  }) : srcHubRailSide =
           srcHubRailSide ?? (isSrcHubRail ? PlanHubRailSide.bottom : null),
       dstHubRailSide =
           dstHubRailSide ?? (isDstHubRail ? PlanHubRailSide.bottom : null);

  /// Clé stable de l'arête.
  final String key;

  /// Identifiant du nœud source.
  final String srcNodeId;

  /// Identifiant du nœud cible.
  final String dstNodeId;

  /// Rectangle de la boîte source.
  final Rect srcRect;

  /// Rectangle de la boîte cible.
  final Rect dstRect;

  /// Bord de sortie.
  final PlanPortSide srcSide;

  /// Bord d'entrée.
  final PlanPortSide dstSide;

  /// Point d'ancrage source.
  final Offset start;

  /// Point d'ancrage cible.
  final Offset end;

  /// Points de passage réservés (Dummy Nodes) dans les couloirs intermédiaires.
  final List<Offset> dummyWaypoints;

  /// Décalage manuel éventuel de la poignée de courbe.
  final Offset manualShift;

  /// Bord du Rail Hub source si la source est un Rail Transverse (`null` sinon).
  final PlanHubRailSide? srcHubRailSide;

  /// Bord du Rail Hub cible si la cible est un Rail Transverse (`null` sinon).
  final PlanHubRailSide? dstHubRailSide;

  /// Vrai si la source est un Rail Hub Transverse.
  bool get isSrcHubRail => srcHubRailSide != null;

  /// Vrai si la cible est un Rail Hub Transverse.
  bool get isDstHubRail => dstHubRailSide != null;
}

/// Résultat géométrique du routage orthogonal pour une arête.
class PlanChannelRouteOutput {
  /// Crée le résultat routé d'une arête.
  const PlanChannelRouteOutput({
    required this.path,
    required this.waypoints,
    required this.start,
    required this.end,
    required this.arrowFrom,
    required this.midPoint,
    this.junctionPoints = const <Offset>[],
  });

  /// Tracé vectoriel orthogonal à coins arrondis.
  final Path path;

  /// Sommets de la polyligne orthogonale.
  final List<Offset> waypoints;

  /// Point de départ effectif (peut être regroupé sur le port du tronc commun).
  final Offset start;

  /// Point d'arrivée effectif (ex. branchement vertical exact sur un Rail Hub).
  final Offset end;

  /// Avant-dernier point de la polyligne orientant la pointe de flèche.
  final Offset arrowFrom;

  /// Point médian libre pour placer la pastille d'étiquette et la poignée.
  final Offset midPoint;

  /// Points de dérivation (pastilles de jonction) d'un tronc commun en peigne.
  final List<Offset> junctionPoints;
}

/// Routeur orthogonal déterministe sur grille de gouttières libres (A*),
/// garantissant l'évitement strict des boîtes obstacles, le tronc commun en
/// peigne à 90° et l'étalement sur pistes parallèles dédiées.
abstract final class PlanChannelRouter {
  static const double _trackSpacing = 7.0;
  static const double _cornerRadius = 8.0;
  static const double _outerMargin = 26.0;
  static const double _boxInflate = 5.0;
  static const double _turnPenalty = 48.0;
  static const double _congestionPenalty = 42.0;

  /// Route l'ensemble des [inputs] sans traverser les [obstacleRectsById],
  /// avec pistes parallèles dédiées et tronc commun en peigne lorsque
  /// [trunkBundling] est actif. Les liens contournent les [containerRects]
  /// (conteneurs dépliés) étrangers à leurs deux extrémités quand c'est possible.
  static List<PlanChannelRouteOutput> routeAll({
    required List<PlanChannelRouteInput> inputs,
    required Map<String, Rect> obstacleRectsById,
    List<Rect> containerRects = const <Rect>[],
    bool trunkBundling = true,
  }) {
    if (inputs.isEmpty) return const <PlanChannelRouteOutput>[];

    // 1. Construction de la grille globale de gouttières libres (X et Y)
    final allBoxRects = obstacleRectsById.values.toList();
    final boxGrid = _GutterGrid.build(allBoxRects);
    // Des couloirs longent aussi l'extérieur des conteneurs dépliés
    final grid = containerRects.isEmpty
        ? boxGrid
        : _GutterGrid(
            xs: _mergeSortedCoords(boxGrid.xs, [
              for (final r in containerRects) ...[r.left - 12, r.right + 12],
            ]),
            ys: _mergeSortedCoords(boxGrid.ys, [
              for (final r in containerRects) ...[r.top - 12, r.bottom + 12],
            ]),
          );
    final titleRects = <Rect>[
      for (final r in containerRects)
        Rect.fromLTWH(r.left, r.top, r.width, _containerTitleHeight),
    ];
    List<Rect> foreignTo(PlanChannelRouteInput inp) => <Rect>[
      for (final r in containerRects)
        if (!r.contains(inp.srcRect.center) && !r.contains(inp.dstRect.center))
          r,
    ];

    // 2. Identification des groupes de tronc commun (même source, même côté, >= 2 cibles adjacentes)
    final trunkGroupKeyByIdx = <int, String>{};
    final trunkMembers = <String, List<int>>{};
    if (trunkBundling) {
      for (var i = 0; i < inputs.length; i++) {
        final inp = inputs[i];
        if (inp.isSrcHubRail ||
            inp.isDstHubRail ||
            inp.manualShift != Offset.zero) {
          continue;
        }
        final isFacing =
            (inp.srcSide == PlanPortSide.right &&
                inp.dstSide == PlanPortSide.left) ||
            (inp.srcSide == PlanPortSide.left &&
                inp.dstSide == PlanPortSide.right) ||
            (inp.srcSide == PlanPortSide.bottom &&
                inp.dstSide == PlanPortSide.top) ||
            (inp.srcSide == PlanPortSide.top &&
                inp.dstSide == PlanPortSide.bottom);
        if (!isFacing) continue;
        // Vérifier que les boîtes sont bien adjacentes (aucun obstacle dans le canal direct)
        final isVert = !inp.srcSide.isHorizontal;
        final midC = isVert
            ? (inp.start.dx + inp.end.dx) * 0.5
            : (inp.start.dy + inp.end.dy) * 0.5;
        final obs = <Rect>[
          ..._obstaclesFor(obstacleRectsById, inp.srcNodeId, inp.dstNodeId),
          ...foreignTo(inp),
        ];
        final clearDirect = isVert
            ? !_horizontalHitsAny(inp.start.dx, midC, inp.start.dy, obs) &&
                !_horizontalHitsAny(midC, inp.end.dx, inp.end.dy, obs) &&
                !_verticalHitsAny(midC, inp.start.dy, inp.end.dy, obs)
            : !_verticalHitsAny(inp.start.dx, inp.start.dy, midC, obs) &&
                !_verticalHitsAny(inp.end.dx, midC, inp.end.dy, obs) &&
                !_horizontalHitsAny(inp.start.dx, inp.end.dx, midC, [
                  ...obs,
                  ...titleRects,
                ]);
        if (!clearDirect) continue;
        final gk = '${inp.srcNodeId}|${inp.srcSide.name}|${inp.dstSide.name}';
        trunkGroupKeyByIdx[i] = gk;
        trunkMembers.putIfAbsent(gk, () => <int>[]).add(i);
      }
      trunkMembers.removeWhere((_, members) => members.length < 2);
    }

    // 3. Routage ordonné (arêtes courtes d'abord, puis longues, puis Rails Hubs)
    // afin que les liens courts occupent les pistes directes et les longs contournent proprement.
    final order = List<int>.generate(inputs.length, (i) => i)
      ..sort((a, b) {
        final ia = inputs[a];
        final ib = inputs[b];
        final ha = (ia.isSrcHubRail || ia.isDstHubRail) ? 1 : 0;
        final hb = (ib.isSrcHubRail || ib.isDstHubRail) ? 1 : 0;
        if (ha != hb) return ha.compareTo(hb);
        final da = (ia.end - ia.start).distanceSquared;
        final db = (ib.end - ib.start).distanceSquared;
        return da.compareTo(db);
      });

    // Compteur d'occupation de chaque segment de gouttière (pour congestion A* & séparation de pistes)
    final segmentUsage = <String, int>{};
    final rawPathsByIdx = List<List<Offset>?>.filled(inputs.length, null);
    final junctionsByIdx = List<List<Offset>>.filled(
      inputs.length,
      const <Offset>[],
    );
    final trunkChannelByKey = <String, double>{};

    for (final idx in order) {
      final inp = inputs[idx];
      final obs = _obstaclesFor(obstacleRectsById, inp.srcNodeId, inp.dstNodeId);

      // Cas 1 : Membre d'un tronc commun en peigne à 90° (canal direct libre)
      final trunkKey = trunkGroupKeyByIdx[idx];
      if (trunkKey != null && trunkMembers.containsKey(trunkKey)) {
        final effectiveStart = _centerPortOnSide(inp.srcRect, inp.srcSide);
        final isVert = !inp.srcSide.isHorizontal;
        final baseChannel = trunkChannelByKey.putIfAbsent(trunkKey, () {
          final rawMid = isVert
              ? (effectiveStart.dx + inp.end.dx) * 0.5
              : (effectiveStart.dy + inp.end.dy) * 0.5;
          final slotKey = 'trunk:${isVert ? 'V' : 'H'}:${(rawMid / 48).round()}';
          final used = segmentUsage[slotKey] ?? 0;
          segmentUsage[slotKey] = used + 1;
          final shift = _signedSpiralOffset(used) * _trackSpacing;
          return rawMid + shift;
        });

        final p1 = isVert
            ? Offset(baseChannel, effectiveStart.dy)
            : Offset(effectiveStart.dx, baseChannel);
        final p2 = isVert
            ? Offset(baseChannel, inp.end.dy)
            : Offset(inp.end.dx, baseChannel);
        rawPathsByIdx[idx] = <Offset>[effectiveStart, p1, p2, inp.end];
        if ((isVert
                ? (effectiveStart.dy - inp.end.dy).abs()
                : (effectiveStart.dx - inp.end.dx).abs()) >
            4.0) {
          junctionsByIdx[idx] = <Offset>[p1];
        }
        continue;
      }

      // Cas 2 : Connexion entre une boîte métier et un Rail Hub Transverse
      // (haut/bas/gauche/droite). Si les deux extrémités sont des Rails Hubs,
      // on délègue au Cas 3 (A* complet sur grille de gouttières).
      if (inp.isDstHubRail != inp.isSrcHubRail) {
        final allObstacles = <Rect>[
          for (final r in obstacleRectsById.values) r.inflate(_boxInflate),
        ];
        rawPathsByIdx[idx] = _routeHubRailViaGrid(
          inp: inp,
          grid: grid,
          obstacles: obs,
          allObstacles: allObstacles,
          segmentUsage: segmentUsage,
        );
        continue;
      }

      // Cas 3 : Routage A* garanti sans collision sur la grille de gouttières libres
      // (toutes les boîtes, y compris src et dst, sont obstacles entre startStub et endStub)
      final allObstacles = <Rect>[
        for (final r in obstacleRectsById.values) r.inflate(_boxInflate),
      ];
      rawPathsByIdx[idx] = _routeViaGutterAStar(
        inp: inp,
        grid: grid,
        rawBoxes: allBoxRects,
        foreignContainers: foreignTo(inp),
        titleRects: titleRects,
        otherObstacles: obs,
        allObstacles: allObstacles,
        segmentUsage: segmentUsage,
      );
    }

    // 3b. Passe globale de nudging centré façon libavoid :
    // sépare et centre uniformément tous les câbles orthogonaux parallèles qui
    // partagent la même gouttière libre (avec tri topologique anti-croisement aux coudes
    // et préservation des troncs communs fusionnés).
    _nudgeParallelCorridors(
      inputs: inputs,
      rawPathsByIdx: rawPathsByIdx,
      junctionsByIdx: junctionsByIdx,
      trunkGroupKeyByIdx: trunkGroupKeyByIdx,
      activeTrunkKeys: trunkMembers.keys.toSet(),
      obstacleRectsById: obstacleRectsById,
    );

    // 4. Finalisation vectorielle (coins arrondis, flèches, pastilles)
    final outputs = <PlanChannelRouteOutput>[];
    for (var i = 0; i < inputs.length; i++) {
      final pts = rawPathsByIdx[i] ?? <Offset>[inputs[i].start, inputs[i].end];
      final obs = _obstaclesFor(
        obstacleRectsById,
        inputs[i].srcNodeId,
        inputs[i].dstNodeId,
      );
      outputs.add(
        _finalizePolyline(
          pts,
          obstacles: obs,
          junctionPoints: junctionsByIdx[i],
        ),
      );
    }
    return outputs;
  }

  /// Passe globale de *nudging* centré (inspirée de *libavoid*) :
  /// regroupe les segments intérieurs parallèles superposés dans chaque couloir
  /// vertical puis horizontal, les ordonne pour minimiser les croisements aux
  /// coudes et les répartit au centre de la largeur libre de la gouttière.
  static void _nudgeParallelCorridors({
    required List<PlanChannelRouteInput> inputs,
    required List<List<Offset>?> rawPathsByIdx,
    required List<List<Offset>> junctionsByIdx,
    required Map<int, String> trunkGroupKeyByIdx,
    required Set<String> activeTrunkKeys,
    required Map<String, Rect> obstacleRectsById,
  }) {
    for (var i = 0; i < rawPathsByIdx.length; i++) {
      final pts = rawPathsByIdx[i];
      if (pts != null && pts.length >= 2) {
        rawPathsByIdx[i] = _simplifyOrthogonal(pts);
      }
    }
    final allRawBoxes = obstacleRectsById.values.toList();
    _nudgeAxis(
      isVertical: true,
      inputs: inputs,
      rawPathsByIdx: rawPathsByIdx,
      junctionsByIdx: junctionsByIdx,
      trunkGroupKeyByIdx: trunkGroupKeyByIdx,
      activeTrunkKeys: activeTrunkKeys,
      obstacleRectsById: obstacleRectsById,
      allRawBoxes: allRawBoxes,
    );
    _nudgeAxis(
      isVertical: false,
      inputs: inputs,
      rawPathsByIdx: rawPathsByIdx,
      junctionsByIdx: junctionsByIdx,
      trunkGroupKeyByIdx: trunkGroupKeyByIdx,
      activeTrunkKeys: activeTrunkKeys,
      obstacleRectsById: obstacleRectsById,
      allRawBoxes: allRawBoxes,
    );
  }

  static void _nudgeAxis({
    required bool isVertical,
    required List<PlanChannelRouteInput> inputs,
    required List<List<Offset>?> rawPathsByIdx,
    required List<List<Offset>> junctionsByIdx,
    required Map<int, String> trunkGroupKeyByIdx,
    required Set<String> activeTrunkKeys,
    required Map<String, Rect> obstacleRectsById,
    required List<Rect> allRawBoxes,
  }) {
    // 1. Collecter tous les segments intérieurs déplaçables (index 1 .. len-3),
    // en fusionnant les membres d'un même tronc commun sous un seul groupe.
    final tracksByBundle = <String, _NudgeTrack>{};
    for (var i = 0; i < inputs.length; i++) {
      if (inputs[i].manualShift != Offset.zero) continue;
      final pts = rawPathsByIdx[i];
      if (pts == null || pts.length < 4) continue;
      final tk = trunkGroupKeyByIdx[i];
      final isTrunkMember = tk != null && activeTrunkKeys.contains(tk);

      for (var s = 1; s <= pts.length - 3; s++) {
        final a = pts[s];
        final b = pts[s + 1];
        final matchesAxis = isVertical
            ? (a.dx - b.dx).abs() < 0.5 && (a.dy - b.dy).abs() > 2.0
            : (a.dy - b.dy).abs() < 0.5 && (a.dx - b.dx).abs() > 2.0;
        if (!matchesAxis) continue;

        final coord = isVertical ? a.dx : a.dy;
        final lo = isVertical ? math.min(a.dy, b.dy) : math.min(a.dx, b.dx);
        final hi = isVertical ? math.max(a.dy, b.dy) : math.max(a.dx, b.dx);
        final prev = pts[s - 1];
        final next = pts[s + 2];
        final enterSide = isVertical
            ? (prev.dx < a.dx ? -1 : 1)
            : (prev.dy < a.dy ? -1 : 1);
        final exitSide = isVertical
            ? (next.dx < b.dx ? -1 : 1)
            : (next.dy < b.dy ? -1 : 1);

        final bundleKey = isTrunkMember
            ? 'trunk:$tk:${(coord / 3.0).round()}'
            : 'edge:$i:$s';
        final existing = tracksByBundle[bundleKey];
        if (existing == null) {
          tracksByBundle[bundleKey] = _NudgeTrack(
            coord: coord,
            lo: lo,
            hi: hi,
            turnBias: enterSide + exitSide,
            anchorSpan: isVertical
                ? (enterSide < 0 ? a.dy : b.dy)
                : (enterSide < 0 ? a.dx : b.dx),
            members: [(edgeIdx: i, segIdx: s)],
          );
        } else {
          existing.lo = math.min(existing.lo, lo);
          existing.hi = math.max(existing.hi, hi);
          existing.members.add((edgeIdx: i, segIdx: s));
        }
      }
    }

    final tracks = tracksByBundle.values.toList();
    if (tracks.length < 2) return;

    // 2. Partitionner en composantes connexes de pistes qui se chevauchent dans la même gouttière
    final visited = List<bool>.filled(tracks.length, false);
    for (var i = 0; i < tracks.length; i++) {
      if (visited[i]) continue;
      final cluster = <_NudgeTrack>[];
      final queue = <int>[i];
      visited[i] = true;
      while (queue.isNotEmpty) {
        final cur = queue.removeLast();
        final tCur = tracks[cur];
        cluster.add(tCur);
        for (var j = 0; j < tracks.length; j++) {
          if (visited[j]) continue;
          final tOther = tracks[j];
          if ((tCur.coord - tOther.coord).abs() > 5.0) continue;
          final overlapsSpan =
              math.min(tCur.hi, tOther.hi) > math.max(tCur.lo, tOther.lo) - 2.0;
          if (overlapsSpan) {
            visited[j] = true;
            queue.add(j);
          }
        }
      }
      if (cluster.length < 2) continue;

      // 3. Mesurer la largeur libre exacte du couloir entre boîtes voisines
      var meanCoord = 0.0;
      var minSpan = double.infinity;
      var maxSpan = double.negativeInfinity;
      for (final t in cluster) {
        meanCoord += t.coord;
        minSpan = math.min(minSpan, t.lo);
        maxSpan = math.max(maxSpan, t.hi);
      }
      meanCoord /= cluster.length;

      var corridorLo = double.negativeInfinity;
      var corridorHi = double.infinity;
      for (final r in allRawBoxes) {
        final spanOverlaps = isVertical
            ? (r.bottom > minSpan - 2.0 && r.top < maxSpan + 2.0)
            : (r.right > minSpan - 2.0 && r.left < maxSpan + 2.0);
        if (!spanOverlaps) continue;
        final boxMin = isVertical ? r.left : r.top;
        final boxMax = isVertical ? r.right : r.bottom;
        if (boxMax <= meanCoord + 1.5) {
          corridorLo = math.max(corridorLo, boxMax);
        } else if (boxMin >= meanCoord - 1.5) {
          corridorHi = math.min(corridorHi, boxMin);
        }
      }
      if (!corridorLo.isFinite) corridorLo = meanCoord - 34.0;
      if (!corridorHi.isFinite) corridorHi = meanCoord + 34.0;
      // Plafonner un couloir très large pour garder les câbles groupés autour de l'axe naturel
      const maxBandHalf = 56.0;
      corridorLo = math.max(corridorLo, meanCoord - maxBandHalf);
      corridorHi = math.min(corridorHi, meanCoord + maxBandHalf);

      const corridorPad = 9.0;
      final usable = corridorHi - corridorLo - corridorPad * 2;
      if (usable < 6.0) continue;

      final k = cluster.length;
      final step = (usable / math.max(1, k - 1)).clamp(4.5, 9.5).toDouble();
      final totalWidth = (k - 1) * step;
      final minCenter = corridorLo + corridorPad + totalWidth * 0.5;
      final maxCenter = corridorHi - corridorPad - totalWidth * 0.5;
      final center = ((corridorLo + corridorHi) * 0.5)
          .clamp(math.min(minCenter, maxCenter), math.max(minCenter, maxCenter))
          .toDouble();

      // 4. Tri topologique anti-croisement aux coudes (gauche -> centre -> droite)
      cluster.sort((a, b) {
        final cmpBias = a.turnBias.compareTo(b.turnBias);
        if (cmpBias != 0) return cmpBias;
        return a.anchorSpan.compareTo(b.anchorSpan);
      });

      // 5. Appliquer les nouvelles coordonnées uniquement si 0 collision garantie
      for (var r = 0; r < k; r++) {
        final track = cluster[r];
        final target = (center + (r - (k - 1) * 0.5) * step).roundToDouble();
        if ((target - track.coord).abs() < 0.5) continue;

        var allSafe = true;
        for (final m in track.members) {
          final inp = inputs[m.edgeIdx];
          final pts = rawPathsByIdx[m.edgeIdx]!;
          final obs = _obstaclesFor(
            obstacleRectsById,
            inp.srcNodeId,
            inp.dstNodeId,
          );
          final pPrev = pts[m.segIdx - 1];
          final pA = pts[m.segIdx];
          final pB = pts[m.segIdx + 1];
          final pNext = pts[m.segIdx + 2];
          if (isVertical) {
            if (_verticalHitsAny(target, pA.dy, pB.dy, obs) ||
                _horizontalHitsAny(pPrev.dx, target, pA.dy, obs) ||
                _horizontalHitsAny(target, pNext.dx, pB.dy, obs)) {
              allSafe = false;
              break;
            }
          } else {
            if (_horizontalHitsAny(pA.dx, pB.dx, target, obs) ||
                _verticalHitsAny(pA.dx, pPrev.dy, target, obs) ||
                _verticalHitsAny(pB.dx, target, pNext.dy, obs)) {
              allSafe = false;
              break;
            }
          }
        }
        if (!allSafe) continue;

        for (final m in track.members) {
          final pts = rawPathsByIdx[m.edgeIdx]!;
          final oldA = pts[m.segIdx];
          final oldB = pts[m.segIdx + 1];
          pts[m.segIdx] = isVertical
              ? Offset(target, oldA.dy)
              : Offset(oldA.dx, target);
          pts[m.segIdx + 1] = isVertical
              ? Offset(target, oldB.dy)
              : Offset(oldB.dx, target);

          final jps = junctionsByIdx[m.edgeIdx];
          if (jps.isNotEmpty) {
            junctionsByIdx[m.edgeIdx] = <Offset>[
              for (final jp in jps)
                if (isVertical && (jp.dx - oldA.dx).abs() < 0.5)
                  Offset(target, jp.dy)
                else if (!isVertical && (jp.dy - oldA.dy).abs() < 0.5)
                  Offset(jp.dx, target)
                else
                  jp,
            ];
          }
        }
      }
    }
  }

  static List<Rect> _obstaclesFor(
    Map<String, Rect> obstacleRectsById,
    String srcId,
    String dstId,
  ) => <Rect>[
    for (final e in obstacleRectsById.entries)
      if (e.key != srcId && e.key != dstId) e.value.inflate(_boxInflate),
  ];

  static double _signedSpiralOffset(int index) {
    if (index == 0) return 0.0;
    final mag = (index + 1) ~/ 2;
    return index.isOdd ? mag.toDouble() : -mag.toDouble();
  }

  static Offset _centerPortOnSide(Rect rect, PlanPortSide side) =>
      switch (side) {
        PlanPortSide.top => Offset(rect.center.dx, rect.top),
        PlanPortSide.bottom => Offset(rect.center.dx, rect.bottom),
        PlanPortSide.left => Offset(rect.left, rect.center.dy),
        PlanPortSide.right => Offset(rect.right, rect.center.dy),
      };

  static List<Offset> _routeHubRailViaGrid({
    required PlanChannelRouteInput inp,
    required _GutterGrid grid,
    required List<Rect> obstacles,
    required List<Rect> allObstacles,
    required Map<String, int> segmentUsage,
  }) {
    final boxRect = inp.isDstHubRail ? inp.srcRect : inp.dstRect;
    final railRect = inp.isDstHubRail ? inp.dstRect : inp.srcRect;
    final railSide =
        (inp.isDstHubRail ? inp.dstHubRailSide : inp.srcHubRailSide) ??
        (railRect.width >= railRect.height
            ? PlanHubRailSide.bottom
            : PlanHubRailSide.left);

    if (railSide.isVertical) {
      return _routeVerticalHubRailViaGrid(
        inp: inp,
        boxRect: boxRect,
        railRect: railRect,
        grid: grid,
        obstacles: obstacles,
        allObstacles: allObstacles,
        segmentUsage: segmentUsage,
      );
    }

    final boxIsAbove = boxRect.center.dy <= railRect.center.dy;
    final railEdgeY = boxIsAbove ? railRect.top : railRect.bottom;

    // 1. Essayer une liaison verticale directe si la boîte recouvre horizontalement le rail
    final overlapLeft = math.max(boxRect.left + 14.0, railRect.left + 16.0);
    final overlapRight = math.min(boxRect.right - 14.0, railRect.right - 16.0);
    final boxEdgeY = boxIsAbove ? boxRect.bottom : boxRect.top;
    if (overlapLeft <= overlapRight) {
      final directX = (boxRect.center.dx + inp.manualShift.dx)
          .clamp(overlapLeft, overlapRight)
          .toDouble();
      if (!_verticalHitsAny(directX, boxEdgeY, railEdgeY, obstacles)) {
        final slotKey = 'railV:${(directX / 18).round()}';
        final used = segmentUsage[slotKey] ?? 0;
        segmentUsage[slotKey] = used + 1;
        final shiftedX = (directX + _signedSpiralOffset(used) * _trackSpacing)
            .clamp(overlapLeft, overlapRight)
            .toDouble();
        if (!_verticalHitsAny(shiftedX, boxEdgeY, railEdgeY, obstacles)) {
          final fwd = <Offset>[
            Offset(shiftedX, boxEdgeY),
            Offset(shiftedX, railEdgeY),
          ];
          return inp.isDstHubRail ? fwd : fwd.reversed.toList();
        }
      }
    }

    // 2. Sinon : trouver la gouttière verticale libre la plus proche entre la boîte et le rail !
    final bestGutterX = _findClearVerticalGutter(
      preferredX: boxRect.center.dx + inp.manualShift.dx,
      boxRect: boxRect,
      railRect: railRect,
      startY: boxRect.center.dy,
      endY: railEdgeY,
      grid: grid,
      obstacles: obstacles,
      segmentUsage: segmentUsage,
    );

    if (bestGutterX != null) {
      final exitRight = bestGutterX >= boxRect.center.dx;
      final exitAnchor = Offset(
        exitRight ? boxRect.right : boxRect.left,
        boxRect.center.dy,
      );
      if (!_horizontalHitsAny(
        exitAnchor.dx,
        bestGutterX,
        exitAnchor.dy,
        obstacles,
      )) {
        // Gouttière strictement à l'extérieur gauche ou droite du Rail Hub :
        // entrée horizontale propre à 90° DE L'EXTÉRIEUR VERS L'INTÉRIEUR dans le flanc.
        if (bestGutterX <= railRect.left - 10.0 ||
            bestGutterX >= railRect.right + 10.0) {
          final enterLeft = bestGutterX <= railRect.left - 10.0;
          final sideKey =
              'railSide:${inp.isDstHubRail ? inp.dstNodeId : inp.srcNodeId}:${enterLeft ? 'L' : 'R'}';
          final usedSide = segmentUsage[sideKey] ?? 0;
          segmentUsage[sideKey] = usedSide + 1;
          final tapY =
              (railRect.center.dy + _signedSpiralOffset(usedSide) * 8.0)
                  .clamp(railRect.top + 12.0, railRect.bottom - 12.0)
                  .toDouble();
          final railSideAnchor = Offset(
            enterLeft ? railRect.left : railRect.right,
            tapY,
          );
          final fwd = <Offset>[
            exitAnchor,
            Offset(bestGutterX, exitAnchor.dy),
            Offset(bestGutterX, tapY),
            railSideAnchor,
          ];
          return inp.isDstHubRail ? fwd : fwd.reversed.toList();
        }

        // Gouttière située à l'aplomb du Rail Hub (loin des coins) :
        // entrée verticale directe à 90° sur la grande face haut/bas.
        final fwd = <Offset>[
          exitAnchor,
          Offset(bestGutterX, exitAnchor.dy),
          Offset(bestGutterX, railEdgeY),
        ];
        return inp.isDstHubRail ? fwd : fwd.reversed.toList();
      }
    }

    // 3. Repli ultime : A* complet sur grille de gouttières vers le bord du Rail
    final fallbackX = (bestGutterX ?? boxRect.center.dx)
        .clamp(railRect.left + 20.0, railRect.right - 20.0)
        .toDouble();
    final exitRight = fallbackX >= boxRect.center.dx;
    final exitAnchor = Offset(
      exitRight ? boxRect.right : boxRect.left,
      boxRect.center.dy,
    );
    final syntheticTarget = Offset(fallbackX, railEdgeY);
    final synthetic = PlanChannelRouteInput(
      key: inp.key,
      srcNodeId: inp.srcNodeId,
      dstNodeId: inp.dstNodeId,
      srcRect: inp.srcRect,
      dstRect: inp.dstRect,
      srcSide: inp.isDstHubRail
          ? (exitRight ? PlanPortSide.right : PlanPortSide.left)
          : (boxIsAbove ? PlanPortSide.top : PlanPortSide.bottom),
      dstSide: inp.isDstHubRail
          ? (boxIsAbove ? PlanPortSide.top : PlanPortSide.bottom)
          : (exitRight ? PlanPortSide.right : PlanPortSide.left),
      start: inp.isDstHubRail ? exitAnchor : syntheticTarget,
      end: inp.isDstHubRail ? syntheticTarget : exitAnchor,
      manualShift: inp.manualShift,
    );
    return _routeViaGutterAStar(
      inp: synthetic,
      grid: grid,
      rawBoxes: allObstacles.map((r) => r.deflate(_boxInflate)).toList(),
      foreignContainers: const <Rect>[],
      otherObstacles: obstacles,
      allObstacles: allObstacles,
      segmentUsage: segmentUsage,
    );
  }

  /// Symétrique exact de [_routeHubRailViaGrid] pour les Rails Hubs verticaux
  /// (`left` ou `right`) : branchement horizontal direct ou transit par une
  /// gouttière horizontale libre avec entrée stricte à 90°.
  static List<Offset> _routeVerticalHubRailViaGrid({
    required PlanChannelRouteInput inp,
    required Rect boxRect,
    required Rect railRect,
    required _GutterGrid grid,
    required List<Rect> obstacles,
    required List<Rect> allObstacles,
    required Map<String, int> segmentUsage,
  }) {
    final boxIsLeft = boxRect.center.dx <= railRect.center.dx;
    final railEdgeX = boxIsLeft ? railRect.left : railRect.right;
    final boxEdgeX = boxIsLeft ? boxRect.right : boxRect.left;

    // 1. Liaison horizontale directe si la boîte recouvre verticalement le rail
    final overlapTop = math.max(boxRect.top + 14.0, railRect.top + 16.0);
    final overlapBottom = math.min(
      boxRect.bottom - 14.0,
      railRect.bottom - 16.0,
    );
    if (overlapTop <= overlapBottom) {
      final directY = (boxRect.center.dy + inp.manualShift.dy)
          .clamp(overlapTop, overlapBottom)
          .toDouble();
      if (!_horizontalHitsAny(boxEdgeX, railEdgeX, directY, obstacles)) {
        final slotKey = 'railH:${(directY / 18).round()}';
        final used = segmentUsage[slotKey] ?? 0;
        segmentUsage[slotKey] = used + 1;
        final shiftedY = (directY + _signedSpiralOffset(used) * _trackSpacing)
            .clamp(overlapTop, overlapBottom)
            .toDouble();
        if (!_horizontalHitsAny(boxEdgeX, railEdgeX, shiftedY, obstacles)) {
          final fwd = <Offset>[
            Offset(boxEdgeX, shiftedY),
            Offset(railEdgeX, shiftedY),
          ];
          return inp.isDstHubRail ? fwd : fwd.reversed.toList();
        }
      }
    }

    // 2. Gouttière horizontale libre la plus proche entre la boîte et le rail vertical
    final bestGutterY = _findClearHorizontalGutter(
      preferredY: boxRect.center.dy + inp.manualShift.dy,
      boxRect: boxRect,
      railRect: railRect,
      startX: boxRect.center.dx,
      endX: railEdgeX,
      grid: grid,
      obstacles: obstacles,
      segmentUsage: segmentUsage,
    );

    if (bestGutterY != null) {
      final exitDown = bestGutterY >= boxRect.center.dy;
      final exitAnchor = Offset(
        boxRect.center.dx,
        exitDown ? boxRect.bottom : boxRect.top,
      );
      if (!_verticalHitsAny(
        exitAnchor.dx,
        exitAnchor.dy,
        bestGutterY,
        obstacles,
      )) {
        // Gouttière strictement au-dessus ou au-dessous du rail vertical :
        // entrée verticale propre à 90° DE L'EXTÉRIEUR VERS L'INTÉRIEUR.
        if (bestGutterY <= railRect.top - 10.0 ||
            bestGutterY >= railRect.bottom + 10.0) {
          final enterTop = bestGutterY <= railRect.top - 10.0;
          final endKey =
              'railEnd:${inp.isDstHubRail ? inp.dstNodeId : inp.srcNodeId}:${enterTop ? 'T' : 'B'}';
          final usedEnd = segmentUsage[endKey] ?? 0;
          segmentUsage[endKey] = usedEnd + 1;
          final tapX =
              (railRect.center.dx + _signedSpiralOffset(usedEnd) * 8.0)
                  .clamp(railRect.left + 12.0, railRect.right - 12.0)
                  .toDouble();
          final railEndAnchor = Offset(
            tapX,
            enterTop ? railRect.top : railRect.bottom,
          );
          final fwd = <Offset>[
            exitAnchor,
            Offset(exitAnchor.dx, bestGutterY),
            Offset(tapX, bestGutterY),
            railEndAnchor,
          ];
          return inp.isDstHubRail ? fwd : fwd.reversed.toList();
        }

        // Gouttière face au rail vertical (loin des coins) : entrée horizontale directe à 90°
        final fwd = <Offset>[
          exitAnchor,
          Offset(exitAnchor.dx, bestGutterY),
          Offset(railEdgeX, bestGutterY),
        ];
        return inp.isDstHubRail ? fwd : fwd.reversed.toList();
      }
    }

    // 3. Repli ultime : A* complet sur grille de gouttières vers le bord du rail vertical
    final fallbackY = (bestGutterY ?? boxRect.center.dy)
        .clamp(railRect.top + 20.0, railRect.bottom - 20.0)
        .toDouble();
    final exitDown = fallbackY >= boxRect.center.dy;
    final exitAnchor = Offset(
      boxRect.center.dx,
      exitDown ? boxRect.bottom : boxRect.top,
    );
    final syntheticTarget = Offset(railEdgeX, fallbackY);
    final synthetic = PlanChannelRouteInput(
      key: inp.key,
      srcNodeId: inp.srcNodeId,
      dstNodeId: inp.dstNodeId,
      srcRect: inp.srcRect,
      dstRect: inp.dstRect,
      srcSide: inp.isDstHubRail
          ? (exitDown ? PlanPortSide.bottom : PlanPortSide.top)
          : (boxIsLeft ? PlanPortSide.left : PlanPortSide.right),
      dstSide: inp.isDstHubRail
          ? (boxIsLeft ? PlanPortSide.left : PlanPortSide.right)
          : (exitDown ? PlanPortSide.bottom : PlanPortSide.top),
      start: inp.isDstHubRail ? exitAnchor : syntheticTarget,
      end: inp.isDstHubRail ? syntheticTarget : exitAnchor,
      manualShift: inp.manualShift,
    );
    return _routeViaGutterAStar(
      inp: synthetic,
      grid: grid,
      rawBoxes: allObstacles.map((r) => r.deflate(_boxInflate)).toList(),
      foreignContainers: const <Rect>[],
      otherObstacles: obstacles,
      allObstacles: allObstacles,
      segmentUsage: segmentUsage,
    );
  }

  static double? _findClearHorizontalGutter({
    required double preferredY,
    required Rect boxRect,
    required Rect railRect,
    required double startX,
    required double endX,
    required _GutterGrid grid,
    required List<Rect> obstacles,
    required Map<String, int> segmentUsage,
  }) {
    final innerMin = railRect.top + 18.0;
    final innerMax = railRect.bottom - 18.0;
    final outerMin = railRect.top - 14.0;
    final outerMax = railRect.bottom + 14.0;

    final inner = <double>[];
    final outer = <double>[];
    for (final gy in grid.ys) {
      if (gy >= boxRect.top && gy <= boxRect.bottom) continue;
      if (gy >= innerMin && gy <= innerMax) {
        inner.add(gy);
      } else if (gy <= outerMin || gy >= outerMax) {
        outer.add(gy);
      }
      // Zone morte autour des coins [outerMin..innerMin] et [innerMax..outerMax] ignorée !
    }
    inner.sort((a, b) => (a - preferredY).abs().compareTo((b - preferredY).abs()));
    outer.sort((a, b) => (a - preferredY).abs().compareTo((b - preferredY).abs()));

    double? tryPick(List<double> list, bool isInner) {
      for (final gy in list) {
        final exitY = gy >= boxRect.center.dy ? boxRect.bottom : boxRect.top;
        if (_verticalHitsAny(boxRect.center.dx, exitY, gy, obstacles)) {
          continue;
        }
        final targetX = isInner ? endX : railRect.center.dx;
        if (_horizontalHitsAny(startX, targetX, gy, obstacles)) continue;
        final slotKey = 'railHGutter:${(gy / 24).round()}';
        final used = segmentUsage[slotKey] ?? 0;
        segmentUsage[slotKey] = used + 1;
        final shifted = gy + _signedSpiralOffset(used) * _trackSpacing;
        final shiftedInRange = isInner
            ? (shifted >= innerMin && shifted <= innerMax)
            : (shifted <= outerMin || shifted >= outerMax);
        if (shiftedInRange &&
            !_verticalHitsAny(boxRect.center.dx, exitY, shifted, obstacles) &&
            !_horizontalHitsAny(startX, targetX, shifted, obstacles)) {
          return shifted;
        }
        return gy;
      }
      return null;
    }

    return tryPick(inner, true) ?? tryPick(outer, false);
  }

  static double? _findClearVerticalGutter({
    required double preferredX,
    required Rect boxRect,
    required Rect railRect,
    required double startY,
    required double endY,
    required _GutterGrid grid,
    required List<Rect> obstacles,
    required Map<String, int> segmentUsage,
  }) {
    final innerMin = railRect.left + 18.0;
    final innerMax = railRect.right - 18.0;
    final outerMin = railRect.left - 14.0;
    final outerMax = railRect.right + 14.0;

    final inner = <double>[];
    final outer = <double>[];
    for (final gx in grid.xs) {
      if (gx >= boxRect.left && gx <= boxRect.right) continue;
      if (gx >= innerMin && gx <= innerMax) {
        inner.add(gx);
      } else if (gx <= outerMin || gx >= outerMax) {
        outer.add(gx);
      }
      // Zone morte autour des coins [outerMin..innerMin] et [innerMax..outerMax] ignorée !
    }
    inner.sort((a, b) => (a - preferredX).abs().compareTo((b - preferredX).abs()));
    outer.sort((a, b) => (a - preferredX).abs().compareTo((b - preferredX).abs()));

    double? tryPick(List<double> list, bool isInner) {
      for (final gx in list) {
        final exitX = gx >= boxRect.center.dx ? boxRect.right : boxRect.left;
        if (_horizontalHitsAny(exitX, gx, boxRect.center.dy, obstacles)) {
          continue;
        }
        final targetY = isInner ? endY : railRect.center.dy;
        if (_verticalHitsAny(gx, startY, targetY, obstacles)) continue;
        final slotKey = 'railGutter:${(gx / 24).round()}';
        final used = segmentUsage[slotKey] ?? 0;
        segmentUsage[slotKey] = used + 1;
        final shifted = gx + _signedSpiralOffset(used) * _trackSpacing;
        final shiftedInRange = isInner
            ? (shifted >= innerMin && shifted <= innerMax)
            : (shifted <= outerMin || shifted >= outerMax);
        if (shiftedInRange &&
            !_horizontalHitsAny(exitX, shifted, boxRect.center.dy, obstacles) &&
            !_verticalHitsAny(shifted, startY, targetY, obstacles)) {
          return shifted;
        }
        return gx;
      }
      return null;
    }

    return tryPick(inner, true) ?? tryPick(outer, false);
  }

  static const double _stubLength = 18.0;
  static const double _crossedBoxPenalty = 3000.0;
  static const double _containerTitleHeight = 48.0;

  /// Longueur du segment sortant d'un port : jamais plus de la moitié de
  /// l'espace libre devant lui, sinon il finirait dans la boîte voisine.
  static double _stubFor(Offset port, PlanPortSide side, List<Rect> boxes) {
    var free = double.infinity;
    for (final r in boxes) {
      final aligned = side.isHorizontal
          ? port.dx > r.left - _boxInflate && port.dx < r.right + _boxInflate
          : port.dy > r.top - _boxInflate && port.dy < r.bottom + _boxInflate;
      if (!aligned) continue;
      final distance = switch (side) {
        PlanPortSide.top => port.dy - r.bottom,
        PlanPortSide.bottom => r.top - port.dy,
        PlanPortSide.left => port.dx - r.right,
        PlanPortSide.right => r.left - port.dx,
      };
      if (distance >= 0) free = math.min(free, distance);
    }
    return (free * 0.5).clamp(_boxInflate + 0.5, _stubLength);
  }

  static List<Offset> _routeViaGutterAStar({
    required PlanChannelRouteInput inp,
    required _GutterGrid grid,
    required List<Rect> rawBoxes,
    required List<Rect> foreignContainers,
    required List<Rect> otherObstacles,
    List<Rect> titleRects = const <Rect>[],
    required List<Rect> allObstacles,
    required Map<String, int> segmentUsage,
  }) {
    final start = inp.start;
    final end = inp.end;
    final startStub =
        start +
        inp.srcSide.outwardNormal * _stubFor(start, inp.srcSide, rawBoxes);
    final endStub =
        end + inp.dstSide.outwardNormal * _stubFor(end, inp.dstSide, rawBoxes);
    final shortcutObstacles = <Rect>[...allObstacles, ...foreignContainers];

    // Raccourci rapide : si le raccord direct en Z (1 coude central entre startStub et endStub)
    // est 100 % libre (y compris hors srcRect/dstRect) et sans décalage manuel, on l'utilise !
    if (inp.manualShift == Offset.zero) {
      if (!inp.srcSide.isHorizontal && !inp.dstSide.isHorizontal) {
        final rawMidX = (startStub.dx + endStub.dx) * 0.5;
        final chKey = 'V:${(rawMidX / 48).round()}';
        final used = segmentUsage[chKey] ?? 0;
        final candX = rawMidX + _signedSpiralOffset(used) * _trackSpacing;
        // Vérifier que candX reste bien du côté sortant des deux ports (pas de retour sur boîte)
        final validSrcSide = inp.srcSide == PlanPortSide.right
            ? candX >= startStub.dx - 1.0
            : candX <= startStub.dx + 1.0;
        final validDstSide = inp.dstSide == PlanPortSide.left
            ? candX <= endStub.dx + 1.0
            : candX >= endStub.dx - 1.0;
        if (validSrcSide &&
            validDstSide &&
            !_horizontalHitsAny(startStub.dx, candX, start.dy, shortcutObstacles) &&
            !_verticalHitsAny(candX, start.dy, end.dy, shortcutObstacles) &&
            !_horizontalHitsAny(candX, endStub.dx, end.dy, shortcutObstacles)) {
          segmentUsage[chKey] = used + 1;
          return <Offset>[
            start,
            Offset(candX, start.dy),
            Offset(candX, end.dy),
            end,
          ];
        }
      } else if (inp.srcSide.isHorizontal && inp.dstSide.isHorizontal) {
        final rawMidY = (startStub.dy + endStub.dy) * 0.5;
        final chKey = 'H:${(rawMidY / 48).round()}';
        final used = segmentUsage[chKey] ?? 0;
        final candY = rawMidY + _signedSpiralOffset(used) * _trackSpacing;
        final validSrcSide = inp.srcSide == PlanPortSide.bottom
            ? candY >= startStub.dy - 1.0
            : candY <= startStub.dy + 1.0;
        final validDstSide = inp.dstSide == PlanPortSide.top
            ? candY <= endStub.dy + 1.0
            : candY >= endStub.dy - 1.0;
        if (validSrcSide &&
            validDstSide &&
            !_verticalHitsAny(start.dx, startStub.dy, candY, shortcutObstacles) &&
            !_horizontalHitsAny(start.dx, end.dx, candY, shortcutObstacles) &&
            !_horizontalHitsAny(start.dx, end.dx, candY, titleRects) &&
            !_verticalHitsAny(end.dx, candY, endStub.dy, shortcutObstacles)) {
          segmentUsage[chKey] = used + 1;
          return <Offset>[
            start,
            Offset(start.dx, candY),
            Offset(end.dx, candY),
            end,
          ];
        }
      }
    }

    // Grille de gouttières enrichie uniquement avec les coordonnées des STUBS
    // extérieurs (startStub / endStub) — jamais avec les bordures brutes des boîtes !
    final xs = _mergeSortedCoords(grid.xs, <double>[
      startStub.dx,
      endStub.dx,
      for (final wp in inp.dummyWaypoints) wp.dx,
      if (inp.manualShift != Offset.zero)
        (startStub.dx + endStub.dx) * 0.5 + inp.manualShift.dx,
    ]);
    final ys = _mergeSortedCoords(grid.ys, <double>[
      startStub.dy,
      endStub.dy,
      for (final wp in inp.dummyWaypoints) wp.dy,
      if (inp.manualShift != Offset.zero)
        (startStub.dy + endStub.dy) * 0.5 + inp.manualShift.dy,
    ]);

    final startXi = _closestIndex(xs, startStub.dx);
    final startYi = _closestIndex(ys, startStub.dy);
    final endXi = _closestIndex(xs, endStub.dx);
    final endYi = _closestIndex(ys, endStub.dy);

    // A* avec TOUTES les boîtes (y compris srcRect et dstRect) comme obstacles :
    // garantit que le tracé reste toujours à au moins _boxInflate px de toute bordure
    // et entre/sort strictement à 90° via startStub et endStub !
    final pathCells =
        _runManhattanAStar(
          xs: xs,
          ys: ys,
          startXi: startXi,
          startYi: startYi,
          endXi: endXi,
          endYi: endYi,
          initialDir: inp.srcSide.isHorizontal ? 1 : 0,
          obstacles: allObstacles,
          foreignContainers: foreignContainers,
          titleRects: titleRects,
          segmentUsage: segmentUsage,
        ) ??
        // Repli tolérant (boîtes collées ou superposées après un déplacement
        // manuel) : traverser une boîte devient très coûteux, pas impossible
        _runManhattanAStar(
          xs: xs,
          ys: ys,
          startXi: startXi,
          startYi: startYi,
          endXi: endXi,
          endYi: endYi,
          initialDir: inp.srcSide.isHorizontal ? 1 : 0,
          obstacles: otherObstacles,
          foreignContainers: foreignContainers,
          titleRects: titleRects,
          segmentUsage: segmentUsage,
          crossingBoxCost: _crossedBoxPenalty,
        );

    if (pathCells == null || pathCells.isEmpty) {
      final safeTop = grid.ys.first;
      return <Offset>[
        start,
        startStub,
        Offset(startStub.dx, safeTop),
        Offset(endStub.dx, safeTop),
        endStub,
        end,
      ];
    }

    // Construction du chemin complet : start -> startStub -> [cellules A*] -> endStub -> end
    final pts = <Offset>[start, startStub];
    for (var i = 0; i < pathCells.length; i++) {
      final c = pathCells[i];
      final cellPt = Offset(xs[c.$1], ys[c.$2]);
      final prev = pts.last;
      // Garantit que la transition startStub -> cell[0] reste strictement orthogonale
      if ((prev.dx - cellPt.dx).abs() > 0.5 &&
          (prev.dy - cellPt.dy).abs() > 0.5) {
        pts.add(
          inp.srcSide.isHorizontal
              ? Offset(cellPt.dx, prev.dy)
              : Offset(prev.dx, cellPt.dy),
        );
      }
      pts.add(cellPt);
      if (i + 1 < pathCells.length) {
        final nxt = pathCells[i + 1];
        final segKey = _gridSegKey(xs, ys, c.$1, c.$2, nxt.$1, nxt.$2);
        segmentUsage[segKey] = (segmentUsage[segKey] ?? 0) + 1;
      }
    }
    final lastBeforeStub = pts.last;
    if ((lastBeforeStub.dx - endStub.dx).abs() > 0.5 &&
        (lastBeforeStub.dy - endStub.dy).abs() > 0.5) {
      pts.add(
        inp.dstSide.isHorizontal
            ? Offset(endStub.dx, lastBeforeStub.dy)
            : Offset(lastBeforeStub.dx, endStub.dy),
      );
    }
    pts.add(endStub);
    pts.add(end);

    if (inp.manualShift != Offset.zero && pts.length > 4) {
      for (var i = 2; i < pts.length - 2; i++) {
        pts[i] = pts[i] + inp.manualShift;
      }
    }

    return _simplifyOrthogonal(pts);
  }

  static int _closestIndex(List<double> sorted, double value) {
    var best = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < sorted.length; i++) {
      final d = (sorted[i] - value).abs();
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    return best;
  }

  static List<double> _mergeSortedCoords(
    List<double> base,
    List<double> extra,
  ) {
    final all = <double>[...base, ...extra]..sort();
    final merged = <double>[];
    for (final v in all) {
      if (merged.isEmpty || (v - merged.last).abs() > 3.0) {
        merged.add(v);
      }
    }
    return merged;
  }

  static String _gridSegKey(
    List<double> xs,
    List<double> ys,
    int x1,
    int y1,
    int x2,
    int y2,
  ) {
    if (x1 == x2) {
      final lo = math.min(y1, y2);
      final hi = math.max(y1, y2);
      return 'V:${(xs[x1] / 12).round()}:${(ys[lo] / 24).round()}-${(ys[hi] / 24).round()}';
    }
    final lo = math.min(x1, x2);
    final hi = math.max(x1, x2);
    return 'H:${(ys[y1] / 12).round()}:${(xs[lo] / 24).round()}-${(xs[hi] / 24).round()}';
  }

  /// A* sur grille orthogonale avec état `(xi, yi, dir)` (dir: 0 = horiz, 1 = vert).
  static List<(int, int)>? _runManhattanAStar({
    required List<double> xs,
    required List<double> ys,
    required int startXi,
    required int startYi,
    required int endXi,
    required int endYi,
    required int initialDir,
    required List<Rect> obstacles,
    required Map<String, int> segmentUsage,
    List<Rect> foreignContainers = const <Rect>[],
    List<Rect> titleRects = const <Rect>[],
    double? crossingBoxCost,
  }) {
    final nx = xs.length;
    final ny = ys.length;
    if (nx == 0 || ny == 0) return null;

    int stateId(int xi, int yi, int dir) => ((yi * nx) + xi) * 2 + dir;

    final gScore = <int, double>{};
    final parent = <int, int>{};
    final closed = <int>{};

    // File de priorité légère par min-heap
    final open = _MinHeap();
    final endX = xs[endXi];
    final endY = ys[endYi];

    final s0 = stateId(startXi, startYi, initialDir);
    gScore[s0] = 0.0;
    open.push(
      s0,
      (xs[startXi] - endX).abs() + (ys[startYi] - endY).abs(),
    );

    int? goalState;
    var iterations = 0;
    // Assez pour visiter tout état une fois : une recherche écourtée ferait
    // passer le lien à travers les boîtes
    final maxIterations = nx * ny * 4;

    while (open.isNotEmpty && iterations++ < maxIterations) {
      final cur = open.pop();
      if (!closed.add(cur)) continue;

      final dir = cur & 1;
      final cell = cur >> 1;
      final xi = cell % nx;
      final yi = cell ~/ nx;

      if (xi == endXi && yi == endYi) {
        goalState = cur;
        break;
      }

      final curG = gScore[cur]!;
      const deltas = <(int, int, int)>[
        (1, 0, 0),
        (-1, 0, 0),
        (0, 1, 1),
        (0, -1, 1),
      ];

      for (final d in deltas) {
        final nxi = xi + d.$1;
        final nyi = yi + d.$2;
        if (nxi < 0 || nxi >= nx || nyi < 0 || nyi >= ny) continue;

        final ndir = d.$3;
        final nxtState = stateId(nxi, nyi, ndir);
        if (closed.contains(nxtState)) continue;

        // Interdiction stricte de traverser toute boîte obstacle
        final blocked = ndir == 0
            ? _horizontalHitsAny(xs[xi], xs[nxi], ys[yi], obstacles)
            : _verticalHitsAny(xs[xi], ys[yi], ys[nyi], obstacles);
        if (blocked && crossingBoxCost == null) continue;

        final stepDist = ndir == 0
            ? (xs[nxi] - xs[xi]).abs()
            : (ys[nyi] - ys[yi]).abs();
        final turnCost = ndir != dir ? _turnPenalty : 0.0;
        final segKey = _gridSegKey(xs, ys, xi, yi, nxi, nyi);
        final congCost = (segmentUsage[segKey] ?? 0) * _congestionPenalty;

        final crossesForeign =
            foreignContainers.isNotEmpty &&
            (ndir == 0
                ? _horizontalHitsAny(xs[xi], xs[nxi], ys[yi], foreignContainers)
                : _verticalHitsAny(xs[xi], ys[yi], ys[nyi], foreignContainers));

        // Couper un titre à la verticale est inévitable pour entrer par le haut ;
        // le barrer sur sa longueur, non
        final strikesTitle =
            ndir == 0 &&
            titleRects.isNotEmpty &&
            _horizontalHitsAny(xs[xi], xs[nxi], ys[yi], titleRects);

        final tentG =
            curG +
            stepDist * (crossesForeign ? 3.0 : 1.0) +
            (strikesTitle ? stepDist * 4.0 : 0.0) +
            turnCost +
            congCost +
            (blocked ? crossingBoxCost! : 0.0);
        final existingG = gScore[nxtState];
        if (existingG == null || tentG < existingG) {
          gScore[nxtState] = tentG;
          parent[nxtState] = cur;
          final h = (xs[nxi] - endX).abs() + (ys[nyi] - endY).abs();
          open.push(nxtState, tentG + h);
        }
      }
    }

    if (goalState == null) return null;

    final reversed = <(int, int)>[];
    int? cursor = goalState;
    while (cursor != null) {
      final cell = cursor >> 1;
      reversed.add((cell % nx, cell ~/ nx));
      cursor = parent[cursor];
    }
    return reversed.reversed.toList();
  }

  static List<Offset> _simplifyOrthogonal(List<Offset> raw) {
    final dedup = <Offset>[];
    for (final p in raw) {
      if (dedup.isEmpty || (p - dedup.last).distance > 0.5) {
        dedup.add(p);
      }
    }
    if (dedup.length <= 2) return dedup;
    final out = <Offset>[dedup.first];
    for (var i = 1; i < dedup.length - 1; i++) {
      final a = out.last;
      final b = dedup[i];
      final c = dedup[i + 1];
      final sameX = (a.dx - b.dx).abs() < 0.5 && (b.dx - c.dx).abs() < 0.5;
      final sameY = (a.dy - b.dy).abs() < 0.5 && (b.dy - c.dy).abs() < 0.5;
      if (sameX || sameY) continue;
      out.add(b);
    }
    out.add(dedup.last);
    return out;
  }

  static bool _verticalHitsAny(
    double x,
    double y1,
    double y2,
    List<Rect> obstacles,
  ) {
    final lo = math.min(y1, y2) + 0.5;
    final hi = math.max(y1, y2) - 0.5;
    if (hi <= lo) return false;
    for (final r in obstacles) {
      if (x > r.left && x < r.right && hi > r.top && lo < r.bottom) {
        return true;
      }
    }
    return false;
  }

  static bool _horizontalHitsAny(
    double x1,
    double x2,
    double y,
    List<Rect> obstacles,
  ) {
    final lo = math.min(x1, x2) + 0.5;
    final hi = math.max(x1, x2) - 0.5;
    if (hi <= lo) return false;
    for (final r in obstacles) {
      if (y > r.top && y < r.bottom && hi > r.left && lo < r.right) {
        return true;
      }
    }
    return false;
  }

  static PlanChannelRouteOutput _finalizePolyline(
    List<Offset> rawPts, {
    required List<Rect> obstacles,
    List<Offset> junctionPoints = const <Offset>[],
  }) {
    final pts = _simplifyOrthogonal(rawPts);
    if (pts.length < 2) {
      final fallback = rawPts.isNotEmpty ? rawPts.first : Offset.zero;
      final path = Path()..moveTo(fallback.dx, fallback.dy);
      return PlanChannelRouteOutput(
        path: path,
        waypoints: [fallback, fallback],
        start: fallback,
        end: fallback,
        arrowFrom: fallback,
        midPoint: fallback,
      );
    }

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length - 1; i++) {
      final prev = pts[i - 1];
      final curr = pts[i];
      final next = pts[i + 1];
      final v1 = curr - prev;
      final v2 = next - curr;
      final d1 = v1.distance;
      final d2 = v2.distance;
      if (d1 < 1.0 || d2 < 1.0) {
        path.lineTo(curr.dx, curr.dy);
        continue;
      }
      final r = math.min(_cornerRadius, math.min(d1, d2) * 0.45);
      final pBefore = curr - (v1 / d1) * r;
      final pAfter = curr + (v2 / d2) * r;
      path
        ..lineTo(pBefore.dx, pBefore.dy)
        ..quadraticBezierTo(curr.dx, curr.dy, pAfter.dx, pAfter.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);

    // Choisit le plus long segment libre (hors boîtes) pour poser la pastille proprement
    var bestMid = Offset(
      (pts.first.dx + pts.last.dx) * 0.5,
      (pts.first.dy + pts.last.dy) * 0.5,
    );
    var bestScore = -1.0;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final len = (b - a).distance;
      final mid = Offset((a.dx + b.dx) * 0.5, (a.dy + b.dy) * 0.5);
      final insideBox = obstacles.any((r) => r.contains(mid));
      final score = insideBox ? len * 0.1 : len;
      if (score > bestScore) {
        bestScore = score;
        bestMid = mid;
      }
    }

    return PlanChannelRouteOutput(
      path: path,
      waypoints: pts,
      start: pts.first,
      end: pts.last,
      arrowFrom: pts[pts.length - 2],
      midPoint: bestMid,
      junctionPoints: junctionPoints,
    );
  }
}

/// Piste orthogonale candidate au nudging centré (un segment intérieur ou un tronc commun).
class _NudgeTrack {
  _NudgeTrack({
    required this.coord,
    required this.lo,
    required this.hi,
    required this.turnBias,
    required this.anchorSpan,
    required this.members,
  });

  final double coord;
  double lo;
  double hi;
  final int turnBias;
  final double anchorSpan;
  final List<({int edgeIdx, int segIdx})> members;
}

/// Grille de gouttières libres (X et Y) extraite des intervalles vides entre boîtes.
class _GutterGrid {
  const _GutterGrid({required this.xs, required this.ys});

  final List<double> xs;
  final List<double> ys;

  factory _GutterGrid.build(List<Rect> rects) {
    if (rects.isEmpty) {
      return const _GutterGrid(xs: <double>[0.0], ys: <double>[0.0]);
    }
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;
    final xEdges = <double>[];
    final yEdges = <double>[];

    for (final r in rects) {
      if (r.left < minX) minX = r.left;
      if (r.right > maxX) maxX = r.right;
      if (r.top < minY) minY = r.top;
      if (r.bottom > maxY) maxY = r.bottom;
      xEdges.add(r.left);
      xEdges.add(r.right);
      yEdges.add(r.top);
      yEdges.add(r.bottom);
    }

    List<double> extractGutters(
      List<double> edges,
      double minBound,
      double maxBound,
    ) {
      edges.sort();
      final out = <double>[
        minBound - PlanChannelRouter._outerMargin,
        maxBound + PlanChannelRouter._outerMargin,
      ];
      for (var i = 0; i < edges.length - 1; i++) {
        final gap = edges[i + 1] - edges[i];
        if (gap >= 10.0) {
          out.add((edges[i] + edges[i + 1]) * 0.5);
        }
      }
      out.sort();
      final dedup = <double>[];
      for (final v in out) {
        if (dedup.isEmpty || (v - dedup.last).abs() > 8.0) {
          dedup.add(v);
        }
      }
      return dedup;
    }

    return _GutterGrid(
      xs: extractGutters(xEdges, minX, maxX),
      ys: extractGutters(yEdges, minY, maxY),
    );
  }
}

/// Tas binaire minimal léger pour l'algorithme A*.
class _MinHeap {
  final List<(int, double)> _items = <(int, double)>[];

  bool get isNotEmpty => _items.isNotEmpty;

  void push(int node, double priority) {
    _items.add((node, priority));
    var i = _items.length - 1;
    while (i > 0) {
      final p = (i - 1) >> 1;
      if (_items[p].$2 <= _items[i].$2) break;
      final tmp = _items[p];
      _items[p] = _items[i];
      _items[i] = tmp;
      i = p;
    }
  }

  int pop() {
    final top = _items.first.$1;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      var i = 0;
      final len = _items.length;
      while (true) {
        final l = (i << 1) + 1;
        final r = l + 1;
        var smallest = i;
        if (l < len && _items[l].$2 < _items[smallest].$2) smallest = l;
        if (r < len && _items[r].$2 < _items[smallest].$2) smallest = r;
        if (smallest == i) break;
        final tmp = _items[i];
        _items[i] = _items[smallest];
        _items[smallest] = tmp;
        i = smallest;
      }
    }
    return top;
  }
}

