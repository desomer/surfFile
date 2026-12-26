/// Dimensions des cartes du Plan interactif ([PlanCardProfile]) selon le palier
/// de profondeur, l'échelle et le mode de taille. Partagé par le canvas et par
/// l'audit de lisibilité ([PlanCardProfile.measureNode]), pour que ce dernier
/// raisonne sur les tailles affichées.
library;

import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart' show immutable, mapEquals;

import '../models/architecture_plan_graph.dart';
import 'architecture_plan_auto_layout.dart';

/// Contenu affiché sur les cartes et dimensions qui en découlent.
@immutable
class PlanCardProfile {
  const PlanCardProfile({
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
    if (_isPlainActor(node)) {
      // Juste la place du titre, sur les lignes autorisées
      final perLine = node.title.trim().length / titleMaxLines.clamp(1, 2);
      return (perLine * 7.4 + 92.0).clamp(184.0, 264.0);
    }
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

  /// Acteur sans taille choisie à la main : sa carte ne porte guère que son nom
  /// et reste petite, pour laisser la place aux applications et capabilities.
  bool _isPlainActor(PlanNode node) =>
      node.kind == PlanNodeKind.actor &&
      node.children.isEmpty &&
      !nodeCardSizes.containsKey(node.canonicalEntityKey);

  /// Badges affichés sur [node] ; pour un acteur, sans ceux que le sous-titre
  /// dit déjà (« Externe » sous « Acteur externe »).
  List<String> badgesFor(PlanNode node) {
    final subtitle = node.subtitle.toLowerCase();
    return [
      for (final b in node.badges)
        if (node.kind != PlanNodeKind.actor ||
            !subtitle.contains(b.trim().toLowerCase()))
          b,
    ].take(maxBadges).toList();
  }

  /// Dimensions d'une carte feuille : contenu affiché par ce profil.
  Size leafSizeFor(PlanNode node) {
    final w = leafWidthFor(node);
    var h = _isPlainActor(node) ? 64.0 : 76.0;
    if (titleMaxLines > 1) {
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
          .clamp(1, titleMaxLines);
      h += (titleLines - 1) * 17.0 + 4.0;
      if (node.subtitle.trim().isNotEmpty && subtitleMaxLines > 1) {
        final subCharsPerLine = ((headerAvailW - 56.0) / 6.2).floor().clamp(
          10,
          56,
        );
        final subLines = (node.subtitle.trim().length / subCharsPerLine)
            .ceil()
            .clamp(1, subtitleMaxLines);
        h += (subLines - 1) * 15.0;
      }
    }
    if (showMetadataLine && metadataLineFor(node).isNotEmpty) {
      h += 22.0;
    }
    final shownBadges = badgesFor(node);
    if (shownBadges.isNotEmpty) {
      final badgeChars = shownBadges.fold<int>(0, (s, b) => s + b.length + 3);
      final charsPerRow = ((w - 24) / 7.5).floor().clamp(16, 64);
      final badgeRows = (badgeChars / charsPerRow).ceil().clamp(1, 3);
      h += 6.0 + badgeRows * 24.0;
    }
    if (maxDescriptionLines > 0 && node.description.trim().isNotEmpty) {
      final charsPerLine = ((w - 24) / 6.2).floor().clamp(24, 72);
      final estLines = (node.description.trim().length / charsPerLine)
          .ceil()
          .clamp(1, maxDescriptionLines);
      h += 6.0 + estLines * 16.0;
    }
    if (maxAttributes > 0 && node.attributes.isNotEmpty) {
      final attrCount = math.min(maxAttributes, node.attributes.length);
      h += 6.0 + attrCount * 18.0 + 4.0;
    }
    if (node.children.isNotEmpty) h += 34.0;
    return Size(w, h);
  }

  /// Dimensions de [node] tel qu'affiché : carte feuille, ou conteneur déplié
  /// jusqu'à [maxDisplayDepth] avec ses enfants disposés.
  Size measureNode(PlanNode node, List<PlanEdge> edges) {
    if (!node.isExpandedAt(maxDisplayDepth)) {
      return leafSizeFor(node);
    }
    final content = ArchitecturePlanAutoLayout.layoutChildren(
      children: [
        for (final c in node.childrenAt(maxDisplayDepth))
          PlanLayoutChildSpec(node: c, size: measureNode(c, edges)),
      ],
      edges: edges,
      padLeft: 16.0,
      headerHeight: 56.0,
    ).contentSize;
    return Size(math.max(264.0, content.width + 32.0), content.height + 72.0);
  }

  /// Budget de boîtes affichées avant repli automatique de conteneurs.
  static const int defaultMaxVisibleNodes = 180;

  /// Nombre d'enfants directs affichés avant regroupement dans « +N autres ».
  static const int defaultMaxDirectChildren = 24;

  /// Sépare les [max] enfants de plus haut [score], dans leur ordre d'origine,
  /// de ceux que le canvas regroupe dans la carte « +N autres ».
  static ({List<PlanNode> kept, List<PlanNode> hidden}) splitByPriority(
    List<PlanNode> children, {
    required int max,
    required int Function(PlanNode node) score,
  }) {
    if (children.length <= max) return (kept: children, hidden: const []);
    final order = [for (var i = 0; i < children.length; i++) i]
      ..sort((a, b) {
        final cmp = score(children[b]).compareTo(score(children[a]));
        return cmp != 0 ? cmp : a.compareTo(b);
      });
    final kept = order.take(max).toList()..sort();
    return (
      kept: [for (final i in kept) children[i]],
      hidden: [for (final i in order.skip(max)) children[i]],
    );
  }

  /// Nombre de boîtes affichées sous [node], lui compris.
  int visibleCount(PlanNode node) {
    return node
        .childrenAt(maxDisplayDepth)
        .fold(1, (s, c) => s + visibleCount(c));
  }

  /// Ligne « équipe · technologie », sans répéter le sous-titre.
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

  /// Profil correspondant à une profondeur et une échelle d'affichage.
  factory PlanCardProfile.from({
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
    return PlanCardProfile(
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

  static PlanCardProfile _forDepth(
    PlanZoomDepth zoomDepth, {
    required int focusDepth,
  }) {
    final depth = zoomDepth.depth;
    final showDeepAttrs = focusDepth >= 3;
    return switch (zoomDepth) {
      PlanZoomDepth.l1DomainsCapabilities => PlanCardProfile(
        maxDisplayDepth: depth,
        leafWidth: 248.0,
        maxBadges: 2,
        maxDescriptionLines: 0,
        maxAttributes: showDeepAttrs ? 4 : 0,
        showMetadataLine: false,
      ),
      PlanZoomDepth.l2BoundedContexts => PlanCardProfile(
        maxDisplayDepth: depth,
        leafWidth: 248.0,
        maxBadges: 3,
        maxDescriptionLines: 0,
        maxAttributes: showDeepAttrs ? 4 : 0,
        showMetadataLine: false,
      ),
      PlanZoomDepth.l3Applications => PlanCardProfile(
        maxDisplayDepth: depth,
        leafWidth: 248.0,
        maxBadges: 3,
        maxDescriptionLines: 0,
        maxAttributes: showDeepAttrs ? 4 : 0,
        showMetadataLine: false,
      ),
      PlanZoomDepth.l4ServicesApis => const PlanCardProfile(
        maxDisplayDepth: 4,
        leafWidth: 256.0,
        maxBadges: 3,
        maxDescriptionLines: 2,
        maxAttributes: 4,
        showMetadataLine: false,
      ),
      PlanZoomDepth.l5ComponentsAggregates => const PlanCardProfile(
        maxDisplayDepth: 5,
        leafWidth: 264.0,
        maxBadges: 4,
        maxDescriptionLines: 2,
        maxAttributes: 5,
        showMetadataLine: true,
      ),
      PlanZoomDepth.l6DetailedSpecs => const PlanCardProfile(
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
      other is PlanCardProfile &&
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
