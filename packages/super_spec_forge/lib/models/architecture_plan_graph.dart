/// Modèles immuables du graphe hiérarchique en poupées russes du visualiseur
/// « Plan » façon IcePanel ([ArchitecturePlanGraph], [ArchitecturePlanFilter],
/// [PlanViewProfile], [PlanNode], [PlanEdge], [PlanFlowOverlay]).
library;

import 'package:flutter/foundation.dart';

import 'c4_architecture_spec.dart';
import 'context_map_spec.dart';
import 'domain_catalog.dart';
import 'system_capability.dart';

/// Mode de regroupement racine du visualiseur « Plan ».
enum PlanGroupingMode {
  /// Regroupement par Business Capability Map (Core / Supporting / Generic).
  byCapability(
    'Par Capability Map',
    'Capabilities L1/L2 → Fonctions → Produits → Bounded Contexts → Apps',
  ),

  /// Une boîte par capability L1, avec directement dedans les applications qui
  /// la réalisent. Une application y figure autant de fois que nécessaire.
  byCapabilityApps(
    'Par Capability + Apps',
    'Capabilities L1 → Applications qui les réalisent (doublons possibles)',
  ),

  /// Regroupement par Business Functions et Produits.
  byProduct(
    'Par Fonction & Produit',
    'Fonctions métier → Produits → Bounded Contexts → Apps → Composants',
  ),

  /// Regroupement par domaines applicatifs puis capabilities / Bounded Contexts.
  byDomain(
    'Par Domaine',
    'Domaines applicatifs → Bounded Contexts → Apps → Modèles',
  ),

  /// Vue à plat centrée sur les applications & conteneurs C4 uniques (sans doublon).
  byApplication(
    'Par Application',
    'Applications, conteneurs C4 et acteurs uniques à plat (zéro doublon)',
  );

  /// Construit un mode de regroupement.
  const PlanGroupingMode(this.label, this.description);

  /// Libellé court du sélecteur.
  final String label;

  /// Description affichée en info-bulle.
  final String description;

  /// Vrai si ce mode a son bouton dans la barre du Plan. Les autres s'ouvrent
  /// depuis les vues rapides du menu « Vues » ou l'assistant IA.
  bool get isInToolbar => this != byCapabilityApps;

  /// Désérialise un mode de regroupement (`byCapability` par défaut).
  static PlanGroupingMode fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final mode in values) {
        if (mode.name == trimmed) return mode;
      }
    }
    return PlanGroupingMode.byCapability;
  }
}

/// Direction d'exploration du voisinage autour d'un ou plusieurs pivots (Ego-Graph).
enum PlanNeighborhoodDirection {
  /// Voisins amont (entrants) et aval (sortants).
  both('Amont & Aval', '↔'),

  /// Uniquement les appelants / fournisseurs amont (arêtes entrantes).
  incoming('Amont (Entrants)', '←'),

  /// Uniquement les appelés / consommateurs aval (arêtes sortantes).
  outgoing('Aval (Sortants)', '→');

  /// Construit une direction de voisinage.
  const PlanNeighborhoodDirection(this.label, this.shortSymbol);

  /// Libellé lisible.
  final String label;

  /// Symbole court affiché dans les chips.
  final String shortSymbol;

  /// Désérialise depuis JSON (`both` par défaut).
  static PlanNeighborhoodDirection fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanNeighborhoodDirection.both;
  }
}

/// Comportement visuel des filtres sur le graphe.
enum PlanFilterDisplayMode {
  /// Ne conserve que les éléments correspondant aux filtres.
  isolate('Isoler', 'Masquer les éléments hors filtre'),

  /// Conserve le contexte global en grisé et met en valeur les correspondances.
  highlight('Surligner', 'Garder le contexte global atténué autour des résultats');

  /// Construit un mode d'affichage des filtres.
  const PlanFilterDisplayMode(this.label, this.description);

  /// Libellé court.
  final String label;

  /// Description affichée en info-bulle.
  final String description;

  /// Désérialise depuis JSON (`isolate` par défaut).
  static PlanFilterDisplayMode fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanFilterDisplayMode.isolate;
  }
}

/// Politique de déduplication des éléments partagés entre plusieurs contextes.
enum PlanDeduplicationMode {
  /// Affiche les éléments partagés dans chacun de leurs contextes parents.
  allowDuplicates(
    'Standard',
    'Afficher les éléments partagés dans chaque contexte parent',
  ),

  /// N'instancie chaque application / BC qu'une seule fois avec ses contextes en badge.
  uniqueCanonical(
    'Sans doublon',
    'Chaque application et Bounded Context n’apparaît qu’une seule fois sur le graphe',
  );

  /// Construit une politique de déduplication.
  const PlanDeduplicationMode(this.label, this.description);

  /// Libellé court.
  final String label;

  /// Description affichée en info-bulle.
  final String description;

  /// Désérialise depuis JSON (`allowDuplicates` par défaut).
  static PlanDeduplicationMode fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanDeduplicationMode.allowDuplicates;
  }
}

/// Granularité de remontée (roll-up) des flèches sur le canevas.
enum PlanEdgeRollupLevel {
  /// Résolution automatique selon le palier de zoom courant.
  auto('Automatique', 'Selon le niveau de zoom courant'),

  /// Privilégie les liaisons au niveau Application / Conteneur.
  application('App ↔ App', 'Attacher les flux au niveau applicatif si visible'),

  /// Agrège les flux au niveau Bounded Context.
  boundedContext('BC ↔ BC', 'Remonter les flux au niveau Bounded Context'),

  /// Agrège les flux au niveau des boîtes racines (Domaine / Produit / Capability).
  topContainer(
    'Conteneur racine',
    'Agréger les flux au niveau Domaine / Produit / Capability',
  );

  /// Construit un palier de remontée d'arêtes.
  const PlanEdgeRollupLevel(this.label, this.description);

  /// Libellé court.
  final String label;

  /// Description affichée en info-bulle.
  final String description;

  /// Désérialise depuis JSON (`auto` par défaut).
  static PlanEdgeRollupLevel fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanEdgeRollupLevel.auto;
  }
}

/// Mode de coloration thématique des boîtes sur le canevas du Plan.
enum PlanColorMode {
  /// Coloration par défaut : classification stratégique DDD + nature de boîte.
  strategicDdd(
    'DDD (défaut)',
    'Classification stratégique Core / Supporting / Generic',
  ),

  /// Couleur stable distincte par domaine applicatif.
  domain('Par Domaine', 'Une couleur distincte par domaine applicatif'),

  /// Couleur stable distincte par équipe / squad propriétaire.
  ownerTeam('Par Équipe', 'Une couleur distincte par équipe propriétaire'),

  /// Couleur selon le cycle de vie / maturité.
  maturity('Par Maturité', 'Cible, Existante, En évolution, À décommissionner'),

  /// Carte de chaleur selon le nombre de liaisons actives (couplage).
  couplingHeatmap(
    'Heatmap Couplage',
    'Vert (0–1 flux) → Bleu (2–3) → Ambre (4–6) → Rouge (7+)',
  );

  /// Construit un mode de coloration.
  const PlanColorMode(this.label, this.description);

  /// Libellé court.
  final String label;

  /// Description en info-bulle.
  final String description;

  /// Désérialise depuis JSON (`strategicDdd` par défaut).
  static PlanColorMode fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanColorMode.strategicDdd;
  }
}

/// Règle d'affichage des liens (arêtes & pastilles) au survol des boîtes.
enum PlanEdgeHoverVisibility {
  /// Affiche tous les liens en permanence (comportement par défaut).
  always(
    'Tous',
    'Toujours visibles',
    'Affiche tous les liens en permanence',
  ),

  /// N'affiche les liens que lors du survol de leur boîte d'origine ou de destination.
  onHoverBoth(
    'Survol ↔',
    'Au survol (Origine & Dest.)',
    'N’affiche les liens que lorsqu’on survole leur origine ou leur destination',
  ),

  /// N'affiche les liens sortants que lors du survol de leur boîte d'origine.
  onHoverSource(
    'Survol origine →',
    'Au survol de l’origine',
    'N’affiche les liens sortants que lorsqu’on survole leur boîte d’origine',
  ),

  /// N'affiche les liens entrants que lors du survol de leur boîte de destination.
  onHoverTarget(
    'Survol dest. ←',
    'Au survol de la destination',
    'N’affiche les liens entrants que lorsqu’on survole leur boîte de destination',
  );

  /// Construit un mode de visibilité au survol.
  const PlanEdgeHoverVisibility(
    this.shortLabel,
    this.label,
    this.description,
  );

  /// Libellé compact affiché dans la barre d'outils.
  final String shortLabel;

  /// Libellé complet affiché dans le menu.
  final String label;

  /// Description affichée en info-bulle.
  final String description;

  /// Désérialise depuis JSON (`always` par défaut).
  static PlanEdgeHoverVisibility fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanEdgeHoverVisibility.always;
  }
}

/// Dimensionnement configurable des cartes feuilles sur le canevas du Plan.
enum PlanCardSizeMode {
  /// Cartes compactes (248 px, titre sur 1 ligne) pour les graphes très denses.
  compact(
    'Compact',
    'Compact (248 px)',
    'Cartes denses (248 px), titre sur 1 ligne',
    baseWidth: 248.0,
    titleMaxLines: 1,
    subtitleMaxLines: 1,
    descriptionBonusLines: 0,
  ),

  /// Cartes équilibrées (320 px, titre jusqu'à 2 lignes) : défaut lisible.
  comfortable(
    'Confort',
    'Confort (320 px · 2 lignes)',
    'Cartes lisibles (320 px), titre jusqu’à 2 lignes pour limiter les coupures',
    baseWidth: 320.0,
    titleMaxLines: 2,
    subtitleMaxLines: 2,
    descriptionBonusLines: 1,
  ),

  /// Cartes larges (400 px, titre jusqu'à 3 lignes) pour les titres longs.
  wide(
    'Large',
    'Large (400 px · 3 lignes)',
    'Cartes larges (400 px), titre jusqu’à 3 lignes et descriptions étendues',
    baseWidth: 400.0,
    titleMaxLines: 3,
    subtitleMaxLines: 2,
    descriptionBonusLines: 2,
  ),

  /// Largeur calculée dynamiquement par carte (264–460 px) selon la longueur du texte.
  autoFit(
    'Auto (sans coupure)',
    'Auto (adapté au texte)',
    'Ajuste automatiquement la largeur de chaque carte (264–460 px) pour afficher le texte complet',
    baseWidth: 264.0,
    titleMaxLines: 3,
    subtitleMaxLines: 2,
    descriptionBonusLines: 2,
  );

  /// Construit un mode de dimensionnement des cartes feuilles.
  const PlanCardSizeMode(
    this.shortLabel,
    this.label,
    this.description, {
    required this.baseWidth,
    required this.titleMaxLines,
    required this.subtitleMaxLines,
    required this.descriptionBonusLines,
  });

  /// Libellé court affiché dans la barre d'outils.
  final String shortLabel;

  /// Libellé détaillé affiché dans le menu.
  final String label;

  /// Info-bulle descriptive.
  final String description;

  /// Largeur minimale/cible en pixels.
  final double baseWidth;

  /// Nombre maximal de lignes du titre sur les cartes feuilles.
  final int titleMaxLines;

  /// Nombre maximal de lignes du sous-titre sur les cartes feuilles.
  final int subtitleMaxLines;

  /// Lignes supplémentaires accordées aux descriptions.
  final int descriptionBonusLines;

  /// Désérialise depuis JSON (`comfortable` par défaut).
  static PlanCardSizeMode fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanCardSizeMode.comfortable;
  }
}

/// Orientation globale des couches / couloirs du moteur de mise en page.
enum PlanLayoutOrientation {
  /// Couches empilées verticalement du haut vers le bas (défaut).
  topToBottom(
    'Haut → Bas',
    'Couches empilées verticalement (acteurs en haut, socle en bas)',
  ),

  /// Couloirs disposés horizontalement de gauche à droite (idéal écran large).
  leftToRight(
    'Gauche → Droite',
    'Couloirs de gauche à droite (idéal écran large et flux métier)',
  );

  /// Construit une orientation de mise en page.
  const PlanLayoutOrientation(this.label, this.description);

  /// Libellé court.
  final String label;

  /// Description en info-bulle.
  final String description;

  /// Désérialise depuis JSON (`topToBottom` par défaut).
  static PlanLayoutOrientation fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanLayoutOrientation.topToBottom;
  }
}

/// Style géométrique des courbes de liens entre boîtes du Plan.
enum PlanEdgeCurveStyle {
  /// Courbe de Bézier cubique en S à tangentes perpendiculaires aux bords.
  cubic(
    'Cubique (S)',
    'Bézier cubique (S)',
    'Courbes en S douces avec entrée/sortie perpendiculaire aux bords (recommandé)',
  ),

  /// Courbe de Bézier quadratique classique en arc simple.
  quadratic(
    'Arc',
    'Bézier quadratique (Arc)',
    'Arc simple à un point de contrôle',
  ),

  /// Routage orthogonal à 90° avec coins arrondis (style diagramme d'architecture).
  orthogonal(
    'Orthogonal',
    'Orthogonal arrondi (90°)',
    'Segments horizontaux et verticaux à coudes arrondis',
  ),

  /// Segments droits épurés.
  straight(
    'Droit',
    'Segments droits',
    'Lignes droites directes entre les ports',
  );

  /// Construit un style de courbe de liaison.
  const PlanEdgeCurveStyle(this.shortLabel, this.label, this.description);

  /// Libellé court affiché dans la barre d'outils.
  final String shortLabel;

  /// Libellé complet.
  final String label;

  /// Info-bulle descriptive.
  final String description;

  /// Désérialise depuis JSON (`cubic` par défaut).
  static PlanEdgeCurveStyle fromJson(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      for (final v in values) {
        if (v.name == trimmed) return v;
      }
    }
    return PlanEdgeCurveStyle.cubic;
  }
}

/// Couloir sémantique ordonné proposé par le LLM ou défini dans un profil
/// (ex. « Canaux », « Cœur métier », « Socle & Externes »).
@immutable
class PlanLayoutLane {
  /// Crée un couloir de mise en page.
  PlanLayoutLane({
    required this.title,
    List<String> entityKeys = const <String>[],
  }) : entityKeys = List<String>.unmodifiable(entityKeys);

  /// Intitulé du couloir affiché en arrière-plan sur le canevas.
  final String title;

  /// Clés canoniques ordonnées (`app:...`, `bc:...`, `actor:...`) placées dans ce couloir.
  final List<String> entityKeys;

  /// Sérialise le couloir en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'title': title,
    'entityKeys': entityKeys,
  };

  /// Désérialise un couloir depuis JSON.
  factory PlanLayoutLane.fromJson(Object? raw) {
    if (raw is! Map) {
      return PlanLayoutLane(title: '');
    }
    final rawKeys = raw['entityKeys'];
    return PlanLayoutLane(
      title: (raw['title'] as String?)?.trim() ?? '',
      entityKeys: rawKeys is List
          ? <String>[
              for (final item in rawKeys)
                if (item is String && item.trim().isNotEmpty) item.trim(),
            ]
          : const <String>[],
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlanLayoutLane &&
          other.title == title &&
          listEquals(other.entityKeys, entityKeys);

  @override
  int get hashCode => Object.hash(title, Object.hashAll(entityKeys));
}

/// Décalage manuel `(dx, dy)` appliqué à une boîte déplacée par drag-and-drop.
@immutable
class PlanLayoutOffset {
  /// Crée un décalage relatif `(dx, dy)`.
  const PlanLayoutOffset(this.dx, this.dy);

  /// Décalage horizontal en pixels scène.
  final double dx;

  /// Décalage vertical en pixels scène.
  final double dy;

  /// Sérialise en JSON compact.
  Map<String, Object?> toJson() => <String, Object?>{
    'dx': double.parse(dx.toStringAsFixed(1)),
    'dy': double.parse(dy.toStringAsFixed(1)),
  };

  /// Désérialise depuis JSON.
  static PlanLayoutOffset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final x = raw['dx'];
    final y = raw['dy'];
    if (x is! num || y is! num) return null;
    return PlanLayoutOffset(x.toDouble(), y.toDouble());
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlanLayoutOffset &&
          (other.dx - dx).abs() < 0.05 &&
          (other.dy - dy).abs() < 0.05;

  @override
  int get hashCode => Object.hash(dx.toStringAsFixed(1), dy.toStringAsFixed(1));
}

/// Bord sur lequel ancrer un **Rail Transverse (Bus)** de hub.
enum PlanHubRailSide {
  /// Barre bus horizontale au-dessus des couloirs métier (ex. gouvernance, portail, 2e hub).
  top('Haut', 'Rail Haut'),

  /// Barre bus horizontale sous les couloirs métier (ex. socle technique, IAM, Kafka, RCU).
  bottom('Bas', 'Rail Bas'),

  /// Barre bus verticale à gauche des couloirs métier (ex. points d'entrée, acteurs, BFF).
  left('Gauche', 'Rail Gauche'),

  /// Barre bus verticale à droite des couloirs métier (ex. BI, reporting, archivage, externes).
  right('Droite', 'Rail Droite');

  /// Construit un bord de Rail Hub.
  const PlanHubRailSide(this.label, this.badgeLabel);

  /// Libellé court pour l'UI.
  final String label;

  /// Libellé de badge sur la barre bus.
  final String badgeLabel;

  /// Vrai si la barre bus est horizontale (`top` ou `bottom`).
  bool get isHorizontal => this == top || this == bottom;

  /// Vrai si la barre bus est verticale (`left` ou `right`).
  bool get isVertical => this == left || this == right;

  /// Désérialise un bord depuis une chaîne JSON/outil IA.
  static PlanHubRailSide? tryFromJson(Object? raw) {
    if (raw is! String) return null;
    final norm = raw.trim().toLowerCase();
    return switch (norm) {
      'top' || 'haut' || 'north' => PlanHubRailSide.top,
      'bottom' || 'bas' || 'south' => PlanHubRailSide.bottom,
      'left' || 'gauche' || 'west' => PlanHubRailSide.left,
      'right' || 'droite' || 'east' => PlanHubRailSide.right,
      _ => null,
    };
  }
}

/// Algorithme géométrique de disposition des boîtes dans le Plan interactif du SI.
enum PlanLayoutAlgorithm {
  /// Couloirs orientés ELK + sous-grilles TALA + Dummy Nodes + Rails Hubs 4 bords.
  elkTala(
    'ELK + TALA',
    'ELK + TALA (Couloirs & Rails)',
    'Couloirs métier orientés, sous-grilles équilibrées, Dummy Nodes et Rails Hubs 4 bords',
  ),

  /// Anneaux concentriques radiaux autour du/des pivots ou du cœur SI le plus connecté.
  radial(
    'Radial',
    'Radial / Concentrique',
    'Pivot(s) ou cœur SI au centre et voisins sur anneaux concentriques ordonnés sans croisement',
  ),

  /// Simulation Force-Directed (attraction + répulsion) avec séparation stricte sans chevauchement.
  forceOrganic(
    'Organique',
    'Force-Directed / Clusters',
    'Révèle les îlots fortement couplés sur les graphes maillés ou cycliques sans sens unique',
  ),

  /// Pavage Bento / Plan d'Occupation des Sols (POS) compact optimisé pour un écran 16:9.
  bentoPos(
    'Bento 16:9',
    'Bento / POS 16:9',
    'Regroupe les blocs par affinité en tuiles compactes au ratio 16:9 (idéal COMEX)',
  ),

  /// Grille orthogonale planaire minimisant la distance de Manhattan et les coudes à 90°.
  orthogonalPlanar(
    'Planaire 90°',
    'Grille Planaire Manhattan',
    'Placement libre sur grille 2D minimisant les coudes orthogonaux et les croisements',
  );

  /// Construit un type d'algorithme de mise en page.
  const PlanLayoutAlgorithm(this.shortLabel, this.label, this.description);

  /// Libellé compact pour puces et barre d'outils.
  final String shortLabel;

  /// Libellé complet pour menus et cartes IA.
  final String label;

  /// Description pédagogique du cas d'usage idéal.
  final String description;

  /// Désérialise un algorithme depuis une chaîne JSON ou un argument d'outil IA.
  static PlanLayoutAlgorithm fromJson(Object? raw) {
    if (raw is PlanLayoutAlgorithm) return raw;
    if (raw is! String) return PlanLayoutAlgorithm.elkTala;
    final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_\-]+'), '');
    return switch (norm) {
      'radial' || 'concentric' || 'concentrique' || 'ego' || 'star' =>
        PlanLayoutAlgorithm.radial,
      'forceorganic' ||
      'force' ||
      'organic' ||
      'organique' ||
      'forcedirected' ||
      'clusters' => PlanLayoutAlgorithm.forceOrganic,
      'bentopos' || 'bento' || 'pos' || 'bento169' || 'matrix' || 'osage' =>
        PlanLayoutAlgorithm.bentoPos,
      'orthogonalplanar' ||
      'planar' ||
      'planaire' ||
      'manhattan' ||
      'tsm' ||
      'grid' => PlanLayoutAlgorithm.orthogonalPlanar,
      _ => PlanLayoutAlgorithm.elkTala,
    };
  }
}

/// Ajustements faits à la souris sur une disposition donnée : ils n'ont de sens
/// que pour l'algorithme et l'orientation sur lesquels ils ont été réalisés.
@immutable
class PlanManualAdjustments {
  /// Crée un jeu d'ajustements immuable.
  PlanManualAdjustments({
    Map<String, PlanLayoutOffset> offsets = const <String, PlanLayoutOffset>{},
    Map<String, PlanLayoutOffset> edgeHandles =
        const <String, PlanLayoutOffset>{},
  }) : offsets = Map<String, PlanLayoutOffset>.unmodifiable(offsets),
       edgeHandles = Map<String, PlanLayoutOffset>.unmodifiable(edgeHandles);

  /// Désérialise un jeu d'ajustements.
  factory PlanManualAdjustments.fromJson(Object? raw) => PlanManualAdjustments(
    offsets: raw is Map ? _parseOffsets(raw['offsets']) : const {},
    edgeHandles: raw is Map ? _parseOffsets(raw['edgeHandles']) : const {},
  );

  /// Décalages des boîtes par clé.
  final Map<String, PlanLayoutOffset> offsets;

  /// Décalages des poignées de liens par clé.
  final Map<String, PlanLayoutOffset> edgeHandles;

  /// Vrai si aucun ajustement n'est présent.
  bool get isEmpty => offsets.isEmpty && edgeHandles.isEmpty;

  /// Sérialise en JSON déterministe.
  Map<String, Object?> toJson() => <String, Object?>{
    if (offsets.isNotEmpty) 'offsets': _offsetsToJson(offsets),
    if (edgeHandles.isNotEmpty) 'edgeHandles': _offsetsToJson(edgeHandles),
  };

  static Map<String, PlanLayoutOffset> _parseOffsets(Object? raw) =>
      <String, PlanLayoutOffset>{
        if (raw is Map)
          for (final e in raw.entries)
            if (e.key is String && (e.key as String).trim().isNotEmpty)
              (e.key as String).trim(): ?PlanLayoutOffset.fromJson(e.value),
      };

  static Map<String, Object?> _offsetsToJson(
    Map<String, PlanLayoutOffset> map,
  ) => <String, Object?>{
    for (final k in map.keys.toList()..sort()) k: map[k]!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is PlanManualAdjustments &&
      mapEquals(other.offsets, offsets) &&
      mapEquals(other.edgeHandles, edgeHandles);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered([
      for (final e in offsets.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered([
      for (final e in edgeHandles.entries) Object.hash(e.key, e.value),
    ]),
  );
}

/// Plan de mise en page structuré (hybride IA + ajustements manuels) :
/// algorithme géométrique, orientation, couloirs sémantiques, tailles par boîte,
/// espacements et décalages manuels drag-and-drop, persistant dans [PlanViewProfile].
@immutable
class PlanLayoutPlan {
  /// Crée un plan de mise en page immuable.
  PlanLayoutPlan({
    this.algorithm = PlanLayoutAlgorithm.elkTala,
    this.orientation = PlanLayoutOrientation.topToBottom,
    List<PlanLayoutLane> lanes = const <PlanLayoutLane>[],
    Map<String, PlanCardSizeMode> nodeCardSizes =
        const <String, PlanCardSizeMode>{},
    Map<String, PlanLayoutOffset> manualOffsets =
        const <String, PlanLayoutOffset>{},
    Map<String, PlanLayoutOffset> manualEdgeHandles =
        const <String, PlanLayoutOffset>{},
    Map<String, PlanManualAdjustments> shelvedAdjustments =
        const <String, PlanManualAdjustments>{},
    Set<String> hubRailEntityKeys = const <String>{},
    Map<String, PlanHubRailSide> hubRailSides =
        const <String, PlanHubRailSide>{},
    Set<String> radialCenterEntityKeys = const <String>{},
    this.autoDetectHubRail = false,
    this.trunkBundling = true,
    this.edgeLabelsOnHoverOnly = false,
    this.edgeCurveStyle = PlanEdgeCurveStyle.cubic,
    this.edgeCurvature = 1.0,
    this.colGap,
    this.rowGap,
    this.avoidBoxCrossings = true,
  }) : lanes = List<PlanLayoutLane>.unmodifiable(lanes),
       nodeCardSizes = Map<String, PlanCardSizeMode>.unmodifiable(
         nodeCardSizes,
       ),
       manualOffsets = Map<String, PlanLayoutOffset>.unmodifiable(
         manualOffsets,
       ),
       manualEdgeHandles = Map<String, PlanLayoutOffset>.unmodifiable(
         manualEdgeHandles,
       ),
       shelvedAdjustments = Map<String, PlanManualAdjustments>.unmodifiable(
         shelvedAdjustments,
       ),
       hubRailEntityKeys = Set<String>.unmodifiable(hubRailEntityKeys),
       hubRailSides = Map<String, PlanHubRailSide>.unmodifiable(hubRailSides),
       radialCenterEntityKeys = Set<String>.unmodifiable(
         radialCenterEntityKeys,
       );

  /// Plan vide par défaut (laisse le moteur automatique décider).
  static final PlanLayoutPlan empty = PlanLayoutPlan();

  /// Algorithme géométrique principal (`elkTala`, `radial`, `forceOrganic`, `bentoPos`, `orthogonalPlanar`).
  final PlanLayoutAlgorithm algorithm;

  /// Orientation des couches / couloirs (`Haut → Bas` ou `Gauche → Droite`).
  final PlanLayoutOrientation orientation;

  /// Couloirs sémantiques ordonnés (ou groupes d'affinité pour `bentoPos`).
  final List<PlanLayoutLane> lanes;

  /// Taille de carte spécifique par clé canonique (`app:...` → `wide` / `compact`…).
  final Map<String, PlanCardSizeMode> nodeCardSizes;

  /// Décalages manuels `(dx, dy)` appliqués aux boîtes déplacées à la souris.
  final Map<String, PlanLayoutOffset> manualOffsets;

  /// Décalages manuels `(dx, dy)` des poignées de contrôle de courbes de liens.
  final Map<String, PlanLayoutOffset> manualEdgeHandles;

  /// Ajustements manuels des autres dispositions (`algorithme:orientation`),
  /// rétablis par [withLayout] quand l'utilisateur y revient.
  final Map<String, PlanManualAdjustments> shelvedAdjustments;

  /// Clés canoniques promues en **Rail Transverse (Bus)** (par défaut en bas
  /// si aucun côté explicite n'est précisé dans [hubRailSides]).
  final Set<String> hubRailEntityKeys;

  /// Bord explicite (`top`, `bottom`, `left`, `right`) pour chaque clé canonique
  /// promue en Rail Transverse. Toute clé présente ici est automatiquement
  /// considérée comme Rail Hub.
  final Map<String, PlanHubRailSide> hubRailSides;

  /// Clés canoniques placées au cœur central en mode [PlanLayoutAlgorithm.radial]
  /// (si vide, le moteur choisit automatiquement les pivots actifs ou le hub principal).
  final Set<String> radialCenterEntityKeys;

  /// Ensemble unifié de toutes les clés promues en Rail Hub.
  Set<String> get allHubRailEntityKeys => <String>{
    ...hubRailEntityKeys,
    ...hubRailSides.keys,
  };

  /// Retourne le bord configuré pour [entityKey], ou `null` s'il n'est pas
  /// explicitement promu en Rail Hub (par défaut `bottom` si dans [hubRailEntityKeys]).
  PlanHubRailSide? hubRailSideFor(String entityKey) {
    final explicit = hubRailSides[entityKey];
    if (explicit != null) return explicit;
    if (hubRailEntityKeys.contains(entityKey)) return PlanHubRailSide.bottom;
    return null;
  }

  /// Retourne une copie promouvant [entityKey] sur [side] (ou le retirant si `null`).
  PlanLayoutPlan withHubRailSide(String entityKey, PlanHubRailSide? side) {
    final nextKeys = Set<String>.from(hubRailEntityKeys);
    final nextSides = Map<String, PlanHubRailSide>.from(hubRailSides);
    if (side == null) {
      nextKeys.remove(entityKey);
      nextSides.remove(entityKey);
    } else {
      nextKeys.add(entityKey);
      nextSides[entityKey] = side;
    }
    return copyWith(
      hubRailEntityKeys: nextKeys,
      hubRailSides: nextSides,
    );
  }

  /// Change d'algorithme ou d'orientation en mettant de côté les ajustements
  /// manuels courants, et rétablit ceux déjà faits sur la disposition visée.
  PlanLayoutPlan withLayout({
    PlanLayoutAlgorithm? algorithm,
    PlanLayoutOrientation? orientation,
  }) {
    final nextAlgorithm = algorithm ?? this.algorithm;
    final nextOrientation = orientation ?? this.orientation;
    if (nextAlgorithm == this.algorithm && nextOrientation == this.orientation) {
      return this;
    }
    final current = PlanManualAdjustments(
      offsets: manualOffsets,
      edgeHandles: manualEdgeHandles,
    );
    final shelf = Map<String, PlanManualAdjustments>.of(shelvedAdjustments);
    if (!current.isEmpty) {
      shelf['${this.algorithm.name}:${this.orientation.name}'] = current;
    }
    final restored = shelf.remove(
      '${nextAlgorithm.name}:${nextOrientation.name}',
    );
    return copyWith(
      algorithm: nextAlgorithm,
      orientation: nextOrientation,
      manualOffsets: restored?.offsets ?? const {},
      manualEdgeHandles: restored?.edgeHandles ?? const {},
      shelvedAdjustments: shelf,
    );
  }

  /// Copie sans aucun ajustement fait à la souris.
  PlanLayoutPlan withoutManualAdjustments() =>
      manualOffsets.isEmpty &&
          manualEdgeHandles.isEmpty &&
          shelvedAdjustments.isEmpty
      ? this
      : copyWith(
          manualOffsets: const {},
          manualEdgeHandles: const {},
          shelvedAdjustments: const {},
        );

  /// Si vrai, promeut automatiquement en Rail Transverse les hubs très connectés (≥ 4 liens).
  final bool autoDetectHubRail;

  /// Active le routage en **tronc commun / peigne à 90°** en mode orthogonal.
  final bool trunkBundling;

  /// Mode épuré : masque les pastilles d'étiquettes hors survol / sélection.
  final bool edgeLabelsOnHoverOnly;

  /// Style géométrique des courbes de liens (`cubic`, `quadratic`, `orthogonal`, `straight`).
  final PlanEdgeCurveStyle edgeCurveStyle;

  /// Facteur de courbure / tension des Bézier (`0.4` tendue · `1.0` normale · `1.5` ample).
  final double edgeCurvature;

  /// Espacement horizontal personnalisé optionnel entre boîtes.
  final double? colGap;

  /// Espacement vertical personnalisé optionnel entre rangées/couloirs.
  final double? rowGap;

  /// Routage d'arêtes contournant les boîtes intermédiaires.
  final bool avoidBoxCrossings;

  /// Vrai si le plan change la position des boîtes par rapport au placement
  /// automatique par défaut (et pas seulement l'aspect des liens).
  bool get customizesPlacement =>
      algorithm != PlanLayoutAlgorithm.elkTala ||
      orientation != PlanLayoutOrientation.topToBottom ||
      lanes.isNotEmpty ||
      allHubRailEntityKeys.isNotEmpty ||
      autoDetectHubRail ||
      manualOffsets.isNotEmpty ||
      colGap != null ||
      rowGap != null;

  /// Vrai si aucune personnalisation n'est active.
  bool get isEmpty =>
      algorithm == PlanLayoutAlgorithm.elkTala &&
      orientation == PlanLayoutOrientation.topToBottom &&
      lanes.isEmpty &&
      nodeCardSizes.isEmpty &&
      manualOffsets.isEmpty &&
      manualEdgeHandles.isEmpty &&
      shelvedAdjustments.isEmpty &&
      hubRailEntityKeys.isEmpty &&
      hubRailSides.isEmpty &&
      radialCenterEntityKeys.isEmpty &&
      !autoDetectHubRail &&
      trunkBundling &&
      !edgeLabelsOnHoverOnly &&
      edgeCurveStyle == PlanEdgeCurveStyle.cubic &&
      (edgeCurvature - 1.0).abs() < 0.01 &&
      colGap == null &&
      rowGap == null &&
      avoidBoxCrossings;

  /// Vrai si au moins une personnalisation de mise en page est active.
  bool get isNotEmpty => !isEmpty;

  /// Retourne une copie modifiée du plan de mise en page.
  ///
  /// Changer d'algorithme ou d'orientation sans préciser d'ajustements manuels
  /// passe par [withLayout] : ceux de la disposition quittée sont mis de côté.
  PlanLayoutPlan copyWith({
    PlanLayoutAlgorithm? algorithm,
    PlanLayoutOrientation? orientation,
    List<PlanLayoutLane>? lanes,
    Map<String, PlanCardSizeMode>? nodeCardSizes,
    Map<String, PlanLayoutOffset>? manualOffsets,
    Map<String, PlanLayoutOffset>? manualEdgeHandles,
    Map<String, PlanManualAdjustments>? shelvedAdjustments,
    Set<String>? hubRailEntityKeys,
    Map<String, PlanHubRailSide>? hubRailSides,
    Set<String>? radialCenterEntityKeys,
    bool? autoDetectHubRail,
    bool? trunkBundling,
    bool? edgeLabelsOnHoverOnly,
    PlanEdgeCurveStyle? edgeCurveStyle,
    double? edgeCurvature,
    double? colGap,
    bool clearColGap = false,
    double? rowGap,
    bool clearRowGap = false,
    bool? avoidBoxCrossings,
  }) {
    final changesLayout =
        (algorithm ?? this.algorithm) != this.algorithm ||
        (orientation ?? this.orientation) != this.orientation;
    if (changesLayout &&
        manualOffsets == null &&
        manualEdgeHandles == null &&
        shelvedAdjustments == null) {
      final target = withLayout(algorithm: algorithm, orientation: orientation);
      manualOffsets = target.manualOffsets;
      manualEdgeHandles = target.manualEdgeHandles;
      shelvedAdjustments = target.shelvedAdjustments;
    }
    return PlanLayoutPlan(
      algorithm: algorithm ?? this.algorithm,
      orientation: orientation ?? this.orientation,
      lanes: lanes ?? this.lanes,
      nodeCardSizes: nodeCardSizes ?? this.nodeCardSizes,
      manualOffsets: manualOffsets ?? this.manualOffsets,
      manualEdgeHandles: manualEdgeHandles ?? this.manualEdgeHandles,
      shelvedAdjustments: shelvedAdjustments ?? this.shelvedAdjustments,
      hubRailEntityKeys: hubRailEntityKeys ?? this.hubRailEntityKeys,
      hubRailSides: hubRailSides ?? this.hubRailSides,
      radialCenterEntityKeys:
          radialCenterEntityKeys ?? this.radialCenterEntityKeys,
      autoDetectHubRail: autoDetectHubRail ?? this.autoDetectHubRail,
      trunkBundling: trunkBundling ?? this.trunkBundling,
      edgeLabelsOnHoverOnly:
          edgeLabelsOnHoverOnly ?? this.edgeLabelsOnHoverOnly,
      edgeCurveStyle: edgeCurveStyle ?? this.edgeCurveStyle,
      edgeCurvature: (edgeCurvature ?? this.edgeCurvature).clamp(0.3, 1.8),
      colGap: clearColGap ? null : (colGap ?? this.colGap),
      rowGap: clearRowGap ? null : (rowGap ?? this.rowGap),
      avoidBoxCrossings: avoidBoxCrossings ?? this.avoidBoxCrossings,
    );
  }

  /// Sérialise le plan en JSON compact déterministe.
  Map<String, Object?> toJson() {
    if (isEmpty) return const <String, Object?>{};
    final sortedSizes = <String, String>{};
    for (final k in (nodeCardSizes.keys.toList()..sort())) {
      sortedSizes[k] = nodeCardSizes[k]!.name;
    }
    final sortedOffsets = <String, Object?>{};
    for (final k in (manualOffsets.keys.toList()..sort())) {
      sortedOffsets[k] = manualOffsets[k]!.toJson();
    }
    final sortedEdgeHandles = <String, Object?>{};
    for (final k in (manualEdgeHandles.keys.toList()..sort())) {
      sortedEdgeHandles[k] = manualEdgeHandles[k]!.toJson();
    }
    final sortedHubs = hubRailEntityKeys.toList()..sort();
    final sortedHubSides = <String, String>{};
    for (final k in (hubRailSides.keys.toList()..sort())) {
      sortedHubSides[k] = hubRailSides[k]!.name;
    }
    final sortedRadialCenters = radialCenterEntityKeys.toList()..sort();
    return <String, Object?>{
      if (algorithm != PlanLayoutAlgorithm.elkTala)
        'algorithm': algorithm.name,
      if (orientation != PlanLayoutOrientation.topToBottom)
        'orientation': orientation.name,
      if (lanes.isNotEmpty) 'lanes': [for (final l in lanes) l.toJson()],
      if (sortedSizes.isNotEmpty) 'nodeCardSizes': sortedSizes,
      if (sortedOffsets.isNotEmpty) 'manualOffsets': sortedOffsets,
      if (sortedEdgeHandles.isNotEmpty)
        'manualEdgeHandles': sortedEdgeHandles,
      if (shelvedAdjustments.isNotEmpty)
        'shelvedAdjustments': <String, Object?>{
          for (final k in shelvedAdjustments.keys.toList()..sort())
            k: shelvedAdjustments[k]!.toJson(),
        },
      if (sortedHubs.isNotEmpty) 'hubRailEntityKeys': sortedHubs,
      if (sortedHubSides.isNotEmpty) 'hubRailSides': sortedHubSides,
      if (sortedRadialCenters.isNotEmpty)
        'radialCenterEntityKeys': sortedRadialCenters,
      if (autoDetectHubRail) 'autoDetectHubRail': true,
      if (!trunkBundling) 'trunkBundling': false,
      if (edgeLabelsOnHoverOnly) 'edgeLabelsOnHoverOnly': true,
      if (edgeCurveStyle != PlanEdgeCurveStyle.cubic)
        'edgeCurveStyle': edgeCurveStyle.name,
      if ((edgeCurvature - 1.0).abs() >= 0.01)
        'edgeCurvature': double.parse(edgeCurvature.toStringAsFixed(2)),
      'colGap': ?(colGap != null ? double.parse(colGap!.toStringAsFixed(1)) : null),
      'rowGap': ?(rowGap != null ? double.parse(rowGap!.toStringAsFixed(1)) : null),
      if (!avoidBoxCrossings) 'avoidBoxCrossings': false,
    };
  }

  /// Désérialise un plan depuis JSON.
  factory PlanLayoutPlan.fromJson(Object? raw) {
    if (raw is! Map) return PlanLayoutPlan.empty;
    final lanesRaw = raw['lanes'];
    final lanes = <PlanLayoutLane>[
      if (lanesRaw is List)
        for (final item in lanesRaw)
          if (item is Map) PlanLayoutLane.fromJson(item),
    ];
    final sizesRaw = raw['nodeCardSizes'];
    final sizes = <String, PlanCardSizeMode>{
      if (sizesRaw is Map)
        for (final e in sizesRaw.entries)
          if (e.key is String && (e.key as String).trim().isNotEmpty)
            (e.key as String).trim(): PlanCardSizeMode.fromJson(e.value),
    };
    final offsetsRaw = raw['manualOffsets'];
    final offsets = <String, PlanLayoutOffset>{
      if (offsetsRaw is Map)
        for (final e in offsetsRaw.entries)
          if (e.key is String && (e.key as String).trim().isNotEmpty)
            (e.key as String).trim(): ?PlanLayoutOffset.fromJson(e.value),
    };
    final handlesRaw = raw['manualEdgeHandles'];
    final edgeHandles = <String, PlanLayoutOffset>{
      if (handlesRaw is Map)
        for (final e in handlesRaw.entries)
          if (e.key is String && (e.key as String).trim().isNotEmpty)
            (e.key as String).trim(): ?PlanLayoutOffset.fromJson(e.value),
    };
    final shelvedRaw = raw['shelvedAdjustments'];
    final hubsRaw = raw['hubRailEntityKeys'];
    final hubs = <String>{
      if (hubsRaw is List)
        for (final item in hubsRaw)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    };
    final hubSidesRaw = raw['hubRailSides'];
    final hubSides = <String, PlanHubRailSide>{};
    if (hubSidesRaw is Map) {
      for (final e in hubSidesRaw.entries) {
        if (e.key is String && (e.key as String).trim().isNotEmpty) {
          final parsed = PlanHubRailSide.tryFromJson(e.value);
          if (parsed != null) {
            final key = (e.key as String).trim();
            hubSides[key] = parsed;
            hubs.add(key);
          }
        }
      }
    }
    final radialRaw = raw['radialCenterEntityKeys'];
    final radialCenters = <String>{
      if (radialRaw is List)
        for (final item in radialRaw)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    };
    return PlanLayoutPlan(
      algorithm: PlanLayoutAlgorithm.fromJson(raw['algorithm']),
      orientation: PlanLayoutOrientation.fromJson(raw['orientation']),
      lanes: lanes,
      nodeCardSizes: sizes,
      manualOffsets: offsets,
      manualEdgeHandles: edgeHandles,
      shelvedAdjustments: <String, PlanManualAdjustments>{
        if (shelvedRaw is Map)
          for (final e in shelvedRaw.entries)
            if (e.key is String)
              e.key as String: PlanManualAdjustments.fromJson(e.value),
      },
      hubRailEntityKeys: hubs,
      hubRailSides: hubSides,
      radialCenterEntityKeys: radialCenters,
      autoDetectHubRail: raw['autoDetectHubRail'] == true,
      trunkBundling: raw['trunkBundling'] != false,
      edgeLabelsOnHoverOnly: raw['edgeLabelsOnHoverOnly'] == true,
      edgeCurveStyle: PlanEdgeCurveStyle.fromJson(raw['edgeCurveStyle']),
      edgeCurvature: raw['edgeCurvature'] is num
          ? (raw['edgeCurvature'] as num).toDouble().clamp(0.3, 1.8)
          : 1.0,
      colGap: raw['colGap'] is num ? (raw['colGap'] as num).toDouble() : null,
      rowGap: raw['rowGap'] is num ? (raw['rowGap'] as num).toDouble() : null,
      avoidBoxCrossings: raw['avoidBoxCrossings'] != false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlanLayoutPlan &&
          other.algorithm == algorithm &&
          other.orientation == orientation &&
          listEquals(other.lanes, lanes) &&
          mapEquals(other.nodeCardSizes, nodeCardSizes) &&
          mapEquals(other.manualOffsets, manualOffsets) &&
          mapEquals(other.manualEdgeHandles, manualEdgeHandles) &&
          mapEquals(other.shelvedAdjustments, shelvedAdjustments) &&
          setEquals(other.hubRailEntityKeys, hubRailEntityKeys) &&
          mapEquals(other.hubRailSides, hubRailSides) &&
          setEquals(other.radialCenterEntityKeys, radialCenterEntityKeys) &&
          other.autoDetectHubRail == autoDetectHubRail &&
          other.trunkBundling == trunkBundling &&
          other.edgeLabelsOnHoverOnly == edgeLabelsOnHoverOnly &&
          other.edgeCurveStyle == edgeCurveStyle &&
          (other.edgeCurvature - edgeCurvature).abs() < 0.005 &&
          other.colGap == colGap &&
          other.rowGap == rowGap &&
          other.avoidBoxCrossings == avoidBoxCrossings;

  @override
  int get hashCode => Object.hash(
    algorithm,
    orientation,
    Object.hashAll(lanes),
    Object.hashAllUnordered([
      for (final e in nodeCardSizes.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered([
      for (final e in manualOffsets.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered([
      for (final e in manualEdgeHandles.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered([
      for (final e in shelvedAdjustments.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered(hubRailEntityKeys),
    Object.hashAllUnordered([
      for (final e in hubRailSides.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered(radialCenterEntityKeys),
    autoDetectHubRail,
    trunkBundling,
    edgeLabelsOnHoverOnly,
    edgeCurveStyle,
    edgeCurvature.toStringAsFixed(2),
    colGap,
    rowGap,
    avoidBoxCrossings,
  );
}

/// Profondeur de détail maximale affichée simultanément dans les poupées russes.
enum PlanZoomDepth {
  /// Niveau 1 : Domaines applicatifs & Business Capabilities.
  l1DomainsCapabilities(1, 'L1', 'L1 · Domaines & Cap.'),

  /// Niveau 2 : Bounded Contexts DDD.
  l2BoundedContexts(2, 'L2', 'L2 · Bounded Contexts'),

  /// Niveau 3 : Applications & Conteneurs C4.
  l3Applications(3, 'L3', 'L3 · Applications'),

  /// Niveau 4 : Services, APIs & Cas d’usage.
  l4ServicesApis(4, 'L4', 'L4 · Services & APIs'),

  /// Niveau 5 : Agrégats, Entités, Value Objects & Composants UI.
  l5ComponentsAggregates(5, 'L5', 'L5 · Agrégats & Composants'),

  /// Niveau 6 : Détails complets des cartes (descriptions, métadonnées & attributs).
  l6DetailedSpecs(6, 'L6', 'L6 · Détails & Attributs');

  /// Construit un palier de profondeur.
  const PlanZoomDepth(this.depth, this.shortLabel, this.label);

  /// Profondeur numérique (`1..6`).
  final int depth;

  /// Libellé court (`L1`..`L6`) affiché dans le contrôle de zoom sémantique.
  final String shortLabel;

  /// Libellé court affiché dans la barre d'outils.
  final String label;

  /// Retourne le palier correspondant à [depth] (borné entre `L1` et `L6`).
  static PlanZoomDepth fromDepth(int depth) {
    final clamped = depth.clamp(1, values.length);
    return values[clamped - 1];
  }

  /// Désérialise un palier de profondeur depuis son nom, son libellé court ou son entier.
  static PlanZoomDepth fromJson(Object? raw) {
    if (raw is int) return fromDepth(raw);
    if (raw is num) return fromDepth(raw.round());
    if (raw is String) {
      final trimmed = raw.trim();
      for (final value in values) {
        if (value.name == trimmed ||
            value.shortLabel.toLowerCase() == trimmed.toLowerCase()) {
          return value;
        }
      }
      final parsedInt = int.tryParse(trimmed);
      if (parsedInt != null) return fromDepth(parsedInt);
    }
    return PlanZoomDepth.l1DomainsCapabilities;
  }
}

/// Nature sémantique d'une boîte dans la hiérarchie en poupées russes.
enum PlanNodeKind {
  /// Racine entreprise / workspace.
  enterprise('Entreprise', 'Ent.'),

  /// Domaine applicatif (`FunctionalDomain`).
  domain('Domaine applicatif', 'Domaine'),

  /// Business Capability L1 (`EnterpriseCapability` racine).
  capability('Business Capability', 'Cap.'),

  /// Sous-capability L2 ou `SystemCapability`.
  subCapability('Sous-capability', 'Sous-Cap.'),

  /// Fonction métier (`BusinessFunctionSpec`).
  businessFunction('Fonction métier', 'Fonction'),

  /// Produit numérique (`ProductSpec`).
  product('Produit', 'Produit'),

  /// Bounded Context DDD.
  boundedContext('Bounded Context', 'BC'),

  /// Application, microservice, front, BFF ou système externe / conteneur C4.
  application('Application / Conteneur', 'App'),

  /// Composant C4 Niveau 3 (`C4ComponentNode`).
  c4Component('Composant C4 L3', 'C4 L3'),

  /// Acteur C4 (`Person` / `Person_Ext`).
  actor('Acteur C4', 'Acteur'),

  /// API exposée, événement publié, endpoint entrant ou appel sortant.
  serviceApi('Service / API', 'API'),

  /// Cas d'usage applicatif (`ApplicationUseCaseSpec`) ou Saga.
  useCase('Cas d’usage', 'UC'),

  /// Agrégat racine (`BusinessObjectSpec.aggregateRoot` / couche Domain).
  aggregate('Agrégat', 'Agrégat'),

  /// Entité, modèle ou contrat (`DomainContracts`).
  entity('Entité / Modèle', 'Modèle'),

  /// Value Object (`ValueObjectSpec`).
  valueObject('Value Object', 'VO'),

  /// Composant UI ou écran Frontend (`FrontendDesignSpec`).
  uiComponent('Composant UI', 'UI');

  /// Construit une nature de nœud.
  const PlanNodeKind(this.label, this.shortLabel);

  /// Libellé complet.
  final String label;

  /// Libellé court pour badges.
  final String shortLabel;
}

/// Écran Design cible pour ouvrir l'édition détaillée d'un nœud du Plan.
enum PlanDesignTarget {
  /// Gestion des domaines applicatifs.
  domainManagement('Gestion des domaines'),

  /// Atelier Urbanisation & Context Map (Capability Map, Context Map & C4).
  contextMap('Urbanisation & Context Map'),

  /// Atelier Applicatifs & Services.
  systemsServices('Applicatifs'),

  /// Atelier Modèles & Contrats.
  modelsContracts('Modèles & Contrats'),

  /// Catalogue des Value Objects.
  valueObjects('Value Objects'),

  /// Atelier Cas d'usage & orchestration.
  useCaseOrchestration('Cas d’usage & Sagas'),

  /// Atelier Points d'entrée entrants.
  inboundEntryPoints('Points d’entrée entrants'),

  /// Atelier Mapping sortant (ACL).
  outboundMapping('Mapping sortant'),

  /// Atelier Design System & Composants UI.
  frontDesignSystem('Design System & UI');

  /// Construit une cible de navigation.
  const PlanDesignTarget(this.label);

  /// Libellé du bouton de navigation dans l'inspecteur.
  final String label;
}

/// Nœud hiérarchique du visualiseur « Plan » en poupées russes.
@immutable
class PlanNode {
  /// Crée un nœud immuable de la hiérarchie.
  PlanNode({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.code = '',
    this.description = '',
    required this.depth,
    this.strategicType,
    this.maturity,
    this.ownerTeam = '',
    this.protocolOrTech = '',
    this.systemKind,
    this.c4ContainerKind,
    List<String> badges = const <String>[],
    List<String> attributes = const <String>[],
    this.domainId,
    this.boundedContextId,
    this.serviceId,
    this.capabilityId,
    this.productId,
    this.businessFunctionId,
    Set<String> associatedBoundedContextIds = const <String>{},
    Set<String> associatedCapabilityIds = const <String>{},
    Set<String> associatedProductIds = const <String>{},
    Set<String> associatedBusinessFunctionIds = const <String>{},
    this.canonicalEntityKey,
    List<String> sharedInContexts = const <String>[],
    this.hopDistance,
    this.hopSignedColumn,
    this.isContextNeighbor = false,
    this.isFilterMatch = true,
    this.isProjectImpacted = false,
    this.designTarget,
    this.isVirtual = false,
    this.isUnlinked = false,
    List<PlanNode> children = const <PlanNode>[],
  }) : badges = List<String>.unmodifiable(badges),
       attributes = List<String>.unmodifiable(attributes),
       associatedBoundedContextIds = Set<String>.unmodifiable(
         associatedBoundedContextIds,
       ),
       associatedCapabilityIds = Set<String>.unmodifiable(
         associatedCapabilityIds,
       ),
       associatedProductIds = Set<String>.unmodifiable(associatedProductIds),
       associatedBusinessFunctionIds = Set<String>.unmodifiable(
         associatedBusinessFunctionIds,
       ),
       sharedInContexts = List<String>.unmodifiable(sharedInContexts),
       children = List<PlanNode>.unmodifiable(children);

  /// Identifiant unique stable dans le graphe projeté.
  final String id;

  /// Nature architecturale du nœud.
  final PlanNodeKind kind;

  /// Titre principal affiché sur la boîte.
  final String title;

  /// Sous-titre court (rôle, équipe, protocole ou compteur).
  final String subtitle;

  /// Code technique optionnel (kebab-case / `UC-xxx` / `API`).
  final String code;

  /// Description détaillée affichée dans l'inspecteur.
  final String description;

  /// Profondeur logique dans les poupées russes (`0` = entreprise, `1..5`).
  final int depth;

  /// Classification stratégique DDD si applicable.
  final CapabilityStrategicType? strategicType;

  /// Maturité de capability si applicable.
  final CapabilityMaturity? maturity;

  /// Équipe ou responsable propriétaire.
  final String ownerTeam;

  /// Technologie, protocole ou type de système (ex. `REST`, `Kafka`, `PostgreSQL`).
  final String protocolOrTech;

  /// Catégorie d'urbanisme de l'applicatif si applicable.
  final DomainSystemKind? systemKind;

  /// Catégorie technique du conteneur C4 si applicable.
  final C4ContainerKind? c4ContainerKind;

  /// Étiquettes compactes (statut, protocole, kind…).
  final List<String> badges;

  /// Détails internes (attributs d'agrégat/entité, invariants, étapes…).
  final List<String> attributes;

  /// Identifiant du domaine applicatif associé pour la navigation.
  final String? domainId;

  /// Identifiant du Bounded Context associé.
  final String? boundedContextId;

  /// Identifiant de l'applicatif (`Microservice.id`) associé.
  final String? serviceId;

  /// Identifiant de la Business Capability (`EnterpriseCapability.id`) associée.
  final String? capabilityId;

  /// Identifiant du Produit (`ProductSpec.id`) associé.
  final String? productId;

  /// Identifiant de la Fonction métier (`BusinessFunctionSpec.id`) associée.
  final String? businessFunctionId;

  /// Tous les Bounded Contexts liés à ce nœud (utile en mode plat / dédupliqué).
  final Set<String> associatedBoundedContextIds;

  /// Toutes les Business Capabilities liées à ce nœud.
  final Set<String> associatedCapabilityIds;

  /// Tous les Produits liés à ce nœud.
  final Set<String> associatedProductIds;

  /// Toutes les Fonctions métier liées à ce nœud.
  final Set<String> associatedBusinessFunctionIds;

  /// Clé canonique stable de l'entité (ex. `app:svc_1`, `bc:bc_1`, `c4:c4_1`,
  /// `actor:act_1`, `cap:cap_1`, `prod:prod_1`, `fn:fn_1`, `dom:dom_1`),
  /// indépendante du chemin hiérarchique dans les poupées russes.
  final String? canonicalEntityKey;

  /// Noms des autres contextes parents partageant cette entité (en mode dédupliqué).
  final List<String> sharedInContexts;

  /// Distance en sauts depuis un pivot en mode Ego-Graph (`0` = pivot, `1..3` = voisin,
  /// `-1` = voisin de contexte externe grisé, `null` = hors mode ego-graph).
  final int? hopDistance;

  /// Colonne orientée en mode Ego-Graph (`-3..-1` = amont/entrants, `0` = pivot,
  /// `+1..+3` = aval/sortants) pour la disposition 3 colonnes `Amont ← Pivot → Aval`.
  final int? hopSignedColumn;

  /// Vrai si le nœud est affiché uniquement en tant que voisin direct externe au filtre.
  final bool isContextNeighbor;

  /// Vrai si le nœud satisfait les critères de filtre (faux en mode « Surligner » pour le contexte atténué).
  final bool isFilterMatch;

  /// Vrai si le nœud est impacté par le projet / initiative actif.
  final bool isProjectImpacted;

  /// Cible d'ouverture directe dans les éditeurs Design.
  final PlanDesignTarget? designTarget;

  /// Vrai si le nœud est un regroupement synthétique (ex. « Non rattachés »).
  final bool isVirtual;

  /// Vrai si l'élément est orphelin / non rattaché (capability sans BC, BC sans
  /// applicatif, applicatif interne sans BC, conteneur C4 interne sans BC…).
  final bool isUnlinked;

  /// Enfants imbriqués à l'intérieur de cette poupée russe.
  final List<PlanNode> children;

  /// Enfants affichés au palier [zoomDepth] : ceux dont le niveau ne le dépasse
  /// pas. Les boîtes de premier rang sont toujours visibles.
  List<PlanNode> childrenAt(int zoomDepth) => depth == 0
      ? children
      : <PlanNode>[
          for (final c in children)
            if (c.depth <= zoomDepth) c,
        ];

  /// Vrai si ce nœud se déplie au palier [zoomDepth].
  bool isExpandedAt(int zoomDepth) => depth == 0
      ? children.isNotEmpty
      : children.any((c) => c.depth <= zoomDepth);

  /// Premier palier auquel l'intérieur de ce nœud est visible.
  int get minZoomDepthInside => depth == 0
      ? 1
      : children.isEmpty
      ? depth + 1
      : children.fold(99, (m, c) => c.depth < m ? c.depth : m);

  /// Nombre total de descendants directs et indirects.
  int get totalDescendantsCount {
    var total = children.length;
    for (final child in children) {
      total += child.totalDescendantsCount;
    }
    return total;
  }

  /// Compte les descendants par nature ([PlanNodeKind]).
  Map<PlanNodeKind, int> countDescendantsByKind() {
    final counts = <PlanNodeKind, int>{};
    void visit(PlanNode current) {
      for (final child in current.children) {
        if (!child.isVirtual) {
          counts[child.kind] = (counts[child.kind] ?? 0) + 1;
        }
        visit(child);
      }
    }

    visit(this);
    return counts;
  }
}

/// Nature d'une liaison entre deux boîtes du Plan.
enum PlanEdgeKind {
  /// Relation stratégique DDD (`ContextMapRelation`).
  dddRelation('Relation DDD'),

  /// Dépendance technique (`ContextDependency`).
  dependency('Dépendance'),

  /// Flux C4 (`C4Relation`).
  c4Flow('Flux C4'),

  /// Réalisation ArchiMate (`Application Function` / `Applicatif` → `Business Capability`).
  realization('Réalisation');

  /// Construit un type de liaison.
  const PlanEdgeKind(this.label);

  /// Libellé lisible.
  final String label;
}

/// Liaison orientée ou symétrique entre deux nœuds du Plan.
@immutable
class PlanEdge {
  /// Crée une liaison entre [sourceNodeId] et [targetNodeId].
  const PlanEdge({
    required this.id,
    required this.sourceNodeId,
    required this.targetNodeId,
    required this.kind,
    required this.label,
    this.protocol = '',
    this.relationType,
    this.dependencyMode,
    this.isAsync = false,
    this.isSymmetric = false,
    this.criticality = ContextDependencyCriticality.medium,
    this.description = '',
  });

  /// Identifiant unique de la liaison.
  final String id;

  /// Identifiant du nœud source.
  final String sourceNodeId;

  /// Identifiant du nœud cible.
  final String targetNodeId;

  /// Nature de la liaison.
  final PlanEdgeKind kind;

  /// Étiquette courte affichée sur l'arête.
  final String label;

  /// Protocole ou mode technique.
  final String protocol;

  /// Pattern stratégique DDD pour une relation Context Map (`OHS/PL`, `ACL`…).
  final DddRelationType? relationType;

  /// Mode d'échange technique (`API Synchrone`, `Événement Asynchrone`…).
  final ContextDependencyMode? dependencyMode;

  /// Vrai si le flux est asynchrone (tracé pointillé).
  final bool isAsync;

  /// Vrai si la relation DDD est symétrique (Partnership, Shared Kernel…).
  final bool isSymmetric;

  /// Criticité opérationnelle.
  final ContextDependencyCriticality criticality;

  /// Description complète pour l'inspecteur.
  final String description;
}

/// État immuable des filtres appliqués au visualiseur « Plan ».
///
/// Chaque critère sélectif supporte une sélection multiple (logique OU au sein
/// d'un même filtre, logique ET entre filtres distincts) ainsi qu'un mode
/// d'exclusion (« Sauf… »). Un ensemble vide signifie « Tous » (aucune
/// restriction sur ce critère).
@immutable
class ArchitecturePlanFilter {
  /// Crée un état de filtres pour le Plan d'architecture.
  const ArchitecturePlanFilter({
    this.searchQuery = '',
    this.domainIds = const <String>{},
    this.boundedContextIds = const <String>{},
    this.serviceIds = const <String>{},
    this.capabilityIds = const <String>{},
    this.productIds = const <String>{},
    this.businessFunctionIds = const <String>{},
    this.strategicTypes = const <CapabilityStrategicType>{},
    this.ownerTeams = const <String>{},
    this.maturities = const <CapabilityMaturity>{},
    this.technologies = const <String>{},
    this.relationTypes = const <DddRelationType>{},
    this.dependencyModes = const <ContextDependencyMode>{},
    this.criticalities = const <ContextDependencyCriticality>{},
    this.edgeKinds = const <PlanEdgeKind>{},
    this.systemKinds = const <DomainSystemKind>{},
    this.c4ContainerKinds = const <C4ContainerKind>{},
    this.nodeKinds = const <PlanNodeKind>{},
    this.excludeDomainIds = false,
    this.excludeBoundedContextIds = false,
    this.excludeServiceIds = false,
    this.excludeCapabilityIds = false,
    this.excludeProductIds = false,
    this.excludeBusinessFunctionIds = false,
    this.excludeStrategicTypes = false,
    this.excludeOwnerTeams = false,
    this.excludeMaturities = false,
    this.excludeTechnologies = false,
    this.excludeEdgeKinds = false,
    this.excludeSystemKinds = false,
    this.excludeC4ContainerKinds = false,
    this.excludeNodeKinds = false,
    this.unlinkedOnly = false,
    this.pivotEntityKeys = const <String>{},
    this.neighborhoodHops = 1,
    this.neighborhoodDirection = PlanNeighborhoodDirection.both,
    this.pathSourceEntityKey,
    this.pathTargetEntityKey,
    this.pathMaxHops = 5,
    this.deduplicationMode = PlanDeduplicationMode.allowDuplicates,
    this.displayMode = PlanFilterDisplayMode.isolate,
    this.includeDirectNeighbors = false,
    this.hideIsolatedNodes = false,
    this.minConnections = 0,
    this.isolateActiveFlow = false,
    this.interContainerEdgesOnly = false,
    this.edgeRollupLevel = PlanEdgeRollupLevel.auto,
    this.edgeHoverVisibility = PlanEdgeHoverVisibility.always,
    this.cardSizeMode = PlanCardSizeMode.comfortable,
    this.colorMode = PlanColorMode.strategicDdd,
    this.projectImpactOnly = false,
    this.pinnedEntityKeys = const <String>{},
    this.hiddenEntityKeys = const <String>{},
    this.expandedNeighborKeys = const <String>{},
  });

  /// État sans aucun filtre actif.
  static const ArchitecturePlanFilter empty = ArchitecturePlanFilter();

  /// Requête de recherche libre (nom, code, équipe, technologie, description).
  final String searchQuery;

  /// Identifiants des domaines applicatifs filtrés (vide = tous).
  final Set<String> domainIds;

  /// Identifiants des Bounded Contexts filtrés (vide = tous).
  final Set<String> boundedContextIds;

  /// Identifiants des Applications / Services filtrés (vide = tous).
  final Set<String> serviceIds;

  /// Identifiants des Business Capabilities filtrées (vide = toutes).
  final Set<String> capabilityIds;

  /// Identifiants des Produits filtrés (vide = tous).
  final Set<String> productIds;

  /// Identifiants des Fonctions métier filtrées (vide = toutes).
  final Set<String> businessFunctionIds;

  /// Classifications stratégiques DDD (`Core`, `Supporting`, `Generic`).
  final Set<CapabilityStrategicType> strategicTypes;

  /// Équipes responsables (`ownerTeam`).
  final Set<String> ownerTeams;

  /// Maturités / cycles de vie (`Cible`, `Existante`, `En évolution`, `À décommissionner`).
  final Set<CapabilityMaturity> maturities;

  /// Technologies / stacks / éditeurs (`protocolOrTech` / `vendor`).
  final Set<String> technologies;

  /// Patterns stratégiques DDD de relation (`OHS/PL`, `ACL`, `CS`, `SK`…).
  final Set<DddRelationType> relationTypes;

  /// Modes d'échange techniques (`API Synchrone`, `Événement Asynchrone`, `DB`…).
  final Set<ContextDependencyMode> dependencyModes;

  /// Criticités opérationnelles des relations ou dépendances.
  final Set<ContextDependencyCriticality> criticalities;

  /// Natures de liaisons (`Relation DDD`, `Dépendance`, `Flux C4`, `Réalisation`).
  final Set<PlanEdgeKind> edgeKinds;

  /// Catégories d'urbanisme d'applicatifs (`Front Web`, `BFF`, `Microservice`…).
  final Set<DomainSystemKind> systemKinds;

  /// Catégories techniques de conteneurs C4 (`Web`, `API`, `DB`, `Broker`…).
  final Set<C4ContainerKind> c4ContainerKinds;

  /// Natures de boîtes du Plan (`Capability`, `Bounded Context`, `Application`, `Agrégat`…).
  final Set<PlanNodeKind> nodeKinds;

  /// Si vrai, exclut les [domainIds] sélectionnés (« Sauf… »).
  final bool excludeDomainIds;

  /// Si vrai, exclut les [boundedContextIds] sélectionnés (« Sauf… »).
  final bool excludeBoundedContextIds;

  /// Si vrai, exclut les [serviceIds] sélectionnés (« Sauf… »).
  final bool excludeServiceIds;

  /// Si vrai, exclut les [capabilityIds] sélectionnées (« Sauf… »).
  final bool excludeCapabilityIds;

  /// Si vrai, exclut les [productIds] sélectionnés (« Sauf… »).
  final bool excludeProductIds;

  /// Si vrai, exclut les [businessFunctionIds] sélectionnées (« Sauf… »).
  final bool excludeBusinessFunctionIds;

  /// Si vrai, exclut les [strategicTypes] sélectionnés (« Sauf… »).
  final bool excludeStrategicTypes;

  /// Si vrai, exclut les [ownerTeams] sélectionnées (« Sauf… »).
  final bool excludeOwnerTeams;

  /// Si vrai, exclut les [maturities] sélectionnées (« Sauf… »).
  final bool excludeMaturities;

  /// Si vrai, exclut les [technologies] sélectionnées (« Sauf… »).
  final bool excludeTechnologies;

  /// Si vrai, exclut les [edgeKinds] sélectionnées (« Sauf… »).
  final bool excludeEdgeKinds;

  /// Si vrai, exclut les [systemKinds] sélectionnés (« Sauf… »).
  final bool excludeSystemKinds;

  /// Si vrai, exclut les [c4ContainerKinds] sélectionnés (« Sauf… »).
  final bool excludeC4ContainerKinds;

  /// Si vrai, exclut les [nodeKinds] sélectionnés (« Sauf… »).
  final bool excludeNodeKinds;

  /// N'affiche que les éléments non rattachés / orphelins.
  final bool unlinkedOnly;

  /// Clés canoniques des éléments pivots autour desquels centrer le graphe (Ego-Graph).
  final Set<String> pivotEntityKeys;

  /// Nombre de sauts de voisinage autour des pivots (`0..3`).
  final int neighborhoodHops;

  /// Sens d'exploration autour des pivots (Amont, Aval, ou Les deux).
  final PlanNeighborhoodDirection neighborhoodDirection;

  /// Clé canonique de départ pour la vue « Chemin A → B ».
  final String? pathSourceEntityKey;

  /// Clé canonique d'arrivée pour la vue « Chemin A → B ».
  final String? pathTargetEntityKey;

  /// Longueur maximale des chemins retenus entre source et cible (`1..8`).
  final int pathMaxHops;

  /// Politique de déduplication des éléments partagés entre plusieurs contextes.
  final PlanDeduplicationMode deduplicationMode;

  /// Comportement des filtres : isoler (masquer) ou surligner (griser le contexte).
  final PlanFilterDisplayMode displayMode;

  /// Inclut les voisins directs externes au filtre en style grisé/atténué.
  final bool includeDirectNeighbors;

  /// Masque les boîtes isolées n'ayant aucune liaison active.
  final bool hideIsolatedNodes;

  /// Nombre minimal de liaisons actives requises pour afficher une boîte (`0` = désactivé).
  final int minConnections;

  /// Lorsque un parcours (Flow) est actif, masque les boîtes hors parcours.
  final bool isolateActiveFlow;

  /// Masque les arêtes internes à un même conteneur parent direct.
  final bool interContainerEdgesOnly;

  /// Niveau de remontée (roll-up) privilégié des flèches.
  final PlanEdgeRollupLevel edgeRollupLevel;

  /// Règle d'affichage des liens au survol (tous, origine, destination ou les deux).
  final PlanEdgeHoverVisibility edgeHoverVisibility;

  /// Mode de dimensionnement des cartes feuilles (Compact, Confort, Large, Auto).
  final PlanCardSizeMode cardSizeMode;

  /// Mode de coloration thématique des boîtes (DDD, Domaine, Équipe, Maturité, Heatmap).
  final PlanColorMode colorMode;

  /// Filtre ou surligne uniquement les actifs impactés par le projet actif.
  final bool projectImpactOnly;

  /// Clés canoniques épinglées manuellement (conservées même si hors filtre).
  final Set<String> pinnedEntityKeys;

  /// Clés canoniques masquées manuellement (curation boîte par boîte).
  final Set<String> hiddenEntityKeys;

  /// Clés canoniques dont les voisins directs ont été dépliés incrémentalement.
  final Set<String> expandedNeighborKeys;

  /// Vrai si une recherche textuelle non vide est saisie.
  bool get hasSearch => searchQuery.trim().isNotEmpty;

  /// Vrai si le graphe est centré sur un ou plusieurs pivots (Ego-Graph).
  bool get hasPivotScope => pivotEntityKeys.any((k) => k.trim().isNotEmpty);

  /// Vrai si un mode « Chemin A → B » complet est actif.
  bool get hasPathScope =>
      pathSourceEntityKey != null &&
      pathSourceEntityKey!.trim().isNotEmpty &&
      pathTargetEntityKey != null &&
      pathTargetEntityKey!.trim().isNotEmpty;

  /// Vrai si au moins une curation manuelle (épinglage, masquage ou voisin déplié) est active.
  bool get hasCuration =>
      pinnedEntityKeys.isNotEmpty ||
      hiddenEntityKeys.isNotEmpty ||
      expandedNeighborKeys.isNotEmpty;

  /// Vrai si au moins un filtre portant sur les liaisons (relations/flux) est actif.
  bool get hasEdgeFilter =>
      relationTypes.isNotEmpty ||
      dependencyModes.isNotEmpty ||
      criticalities.isNotEmpty ||
      edgeKinds.isNotEmpty ||
      interContainerEdgesOnly;

  /// Nombre de sélections actives dans les filtres avancés (2e ligne « Plus de filtres »).
  int get advancedActiveCount =>
      capabilityIds.where((id) => id.isNotEmpty).length +
      productIds.where((id) => id.isNotEmpty).length +
      businessFunctionIds.where((id) => id.isNotEmpty).length +
      maturities.length +
      technologies.where((t) => t.trim().isNotEmpty).length +
      relationTypes.length +
      dependencyModes.length +
      criticalities.length +
      edgeKinds.length +
      systemKinds.length +
      c4ContainerKinds.length +
      nodeKinds.length +
      (unlinkedOnly ? 1 : 0) +
      (displayMode != PlanFilterDisplayMode.isolate ? 1 : 0) +
      (includeDirectNeighbors ? 1 : 0) +
      (hideIsolatedNodes ? 1 : 0) +
      (minConnections > 0 ? 1 : 0) +
      (interContainerEdgesOnly ? 1 : 0) +
      (edgeRollupLevel != PlanEdgeRollupLevel.auto ? 1 : 0) +
      (edgeHoverVisibility != PlanEdgeHoverVisibility.always ? 1 : 0) +
      (cardSizeMode != PlanCardSizeMode.comfortable ? 1 : 0) +
      (colorMode != PlanColorMode.strategicDdd ? 1 : 0) +
      (projectImpactOnly ? 1 : 0);

  /// Vrai si au moins un filtre avancé est actif.
  bool get hasAdvancedFilter => advancedActiveCount > 0;

  /// Nombre total de sélections de filtres actives (principaux + focus + avancés).
  int get activeCount =>
      (hasSearch ? 1 : 0) +
      domainIds.where((id) => id.isNotEmpty).length +
      boundedContextIds.where((id) => id.isNotEmpty).length +
      serviceIds.where((id) => id.isNotEmpty).length +
      strategicTypes.length +
      ownerTeams.where((t) => t.trim().isNotEmpty).length +
      (hasPivotScope ? pivotEntityKeys.length : 0) +
      (hasPathScope ? 1 : 0) +
      (deduplicationMode != PlanDeduplicationMode.allowDuplicates ? 1 : 0) +
      (isolateActiveFlow ? 1 : 0) +
      pinnedEntityKeys.length +
      hiddenEntityKeys.length +
      expandedNeighborKeys.length +
      advancedActiveCount;

  /// Vrai si au moins un filtre est actif.
  bool get hasAnyFilter => activeCount > 0;

  /// Extrait la liste triée des équipes / responsables (`ownerTeam`) distincts du [catalog].
  static List<String> availableOwnerTeams(DomainCatalog catalog) {
    final byFold = <String, String>{};
    void collect(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      byFold.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
    }

    for (final cap in catalog.enterpriseCapabilities) {
      collect(cap.ownerTeam);
    }
    for (final bc in catalog.boundedContexts) {
      collect(bc.ownerTeam);
    }
    for (final fn in catalog.businessFunctions) {
      collect(fn.ownerTeam);
    }
    for (final prod in catalog.products) {
      collect(prod.productOwner);
    }
    for (final vs in catalog.valueStreams) {
      collect(vs.ownerTeam);
    }
    for (final proc in catalog.businessProcesses) {
      collect(proc.ownerTeam);
    }
    for (final svc in catalog.microservices) {
      for (final cap in svc.capabilities) {
        collect(cap.owner);
      }
    }
    final list = byFold.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Extrait la liste triée des technologies, protocoles et éditeurs distincts du [catalog].
  static List<String> availableTechnologies(DomainCatalog catalog) {
    final byFold = <String, String>{};
    void collect(String raw) {
      for (final token in raw.split(RegExp(r'[/,·|]+'))) {
        final trimmed = token.trim();
        if (trimmed.length < 2) continue;
        byFold.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
      }
    }

    for (final svc in catalog.microservices) {
      collect(svc.vendor);
    }
    for (final c4 in catalog.c4Architecture.containers) {
      collect(c4.technology);
    }
    for (final comp in catalog.c4Architecture.components) {
      collect(comp.technology);
    }
    for (final dom in catalog.domains) {
      if (dom.techStackId != null) collect(dom.techStackId!);
    }
    final list = byFold.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Retourne une copie cohérente vis-à-vis des entités présentes dans [catalog].
  ArchitecturePlanFilter sanitizedFor(DomainCatalog catalog) {
    final catalogDomainIds = <String>{for (final d in catalog.domains) d.id};
    final validDomainIds = <String>{
      for (final id in domainIds)
        if (catalogDomainIds.contains(id)) id,
    };
    final validBcIds = <String>{
      for (final id in boundedContextIds)
        if (catalog.boundedContexts.any(
          (bc) =>
              bc.id == id &&
              (validDomainIds.isEmpty ||
                  excludeDomainIds ||
                  validDomainIds.contains(bc.domainId)),
        ))
          id,
    };
    final catalogServiceIds = <String>{
      for (final s in catalog.microservices) s.id,
    };
    final validServiceIds = <String>{
      for (final id in serviceIds)
        if (catalogServiceIds.contains(id)) id,
    };
    final catalogCapIds = <String>{
      for (final c in catalog.enterpriseCapabilities) c.id,
    };
    final validCapIds = <String>{
      for (final id in capabilityIds)
        if (catalogCapIds.contains(id)) id,
    };
    final catalogProductIds = <String>{for (final p in catalog.products) p.id};
    final validProductIds = <String>{
      for (final id in productIds)
        if (catalogProductIds.contains(id)) id,
    };
    final catalogFnIds = <String>{
      for (final f in catalog.businessFunctions) f.id,
    };
    final validFnIds = <String>{
      for (final id in businessFunctionIds)
        if (catalogFnIds.contains(id)) id,
    };
    final teamsByFold = <String, String>{
      for (final t in availableOwnerTeams(catalog)) t.toLowerCase(): t,
    };
    final validTeams = <String>{
      for (final t in ownerTeams)
        if (teamsByFold.containsKey(t.trim().toLowerCase()))
          teamsByFold[t.trim().toLowerCase()]!,
    };
    final techsByFold = <String, String>{
      for (final t in availableTechnologies(catalog)) t.toLowerCase(): t,
    };
    final validTechs = <String>{
      for (final t in technologies)
        if (techsByFold.containsKey(t.trim().toLowerCase()))
          techsByFold[t.trim().toLowerCase()]!,
    };

    if (setEquals(validDomainIds, domainIds) &&
        setEquals(validBcIds, boundedContextIds) &&
        setEquals(validServiceIds, serviceIds) &&
        setEquals(validCapIds, capabilityIds) &&
        setEquals(validProductIds, productIds) &&
        setEquals(validFnIds, businessFunctionIds) &&
        setEquals(validTeams, ownerTeams) &&
        setEquals(validTechs, technologies)) {
      return this;
    }
    return copyWith(
      domainIds: validDomainIds,
      boundedContextIds: validBcIds,
      serviceIds: validServiceIds,
      capabilityIds: validCapIds,
      productIds: validProductIds,
      businessFunctionIds: validFnIds,
      ownerTeams: validTeams,
      technologies: validTechs,
    );
  }

  /// Retourne une copie modifiée de l'état des filtres.
  ArchitecturePlanFilter copyWith({
    String? searchQuery,
    Set<String>? domainIds,
    Set<String>? boundedContextIds,
    Set<String>? serviceIds,
    Set<String>? capabilityIds,
    Set<String>? productIds,
    Set<String>? businessFunctionIds,
    Set<CapabilityStrategicType>? strategicTypes,
    Set<String>? ownerTeams,
    Set<CapabilityMaturity>? maturities,
    Set<String>? technologies,
    Set<DddRelationType>? relationTypes,
    Set<ContextDependencyMode>? dependencyModes,
    Set<ContextDependencyCriticality>? criticalities,
    Set<PlanEdgeKind>? edgeKinds,
    Set<DomainSystemKind>? systemKinds,
    Set<C4ContainerKind>? c4ContainerKinds,
    Set<PlanNodeKind>? nodeKinds,
    bool? excludeDomainIds,
    bool? excludeBoundedContextIds,
    bool? excludeServiceIds,
    bool? excludeCapabilityIds,
    bool? excludeProductIds,
    bool? excludeBusinessFunctionIds,
    bool? excludeStrategicTypes,
    bool? excludeOwnerTeams,
    bool? excludeMaturities,
    bool? excludeTechnologies,
    bool? excludeEdgeKinds,
    bool? excludeSystemKinds,
    bool? excludeC4ContainerKinds,
    bool? excludeNodeKinds,
    bool? unlinkedOnly,
    Set<String>? pivotEntityKeys,
    int? neighborhoodHops,
    PlanNeighborhoodDirection? neighborhoodDirection,
    String? pathSourceEntityKey,
    bool clearPathSourceEntityKey = false,
    String? pathTargetEntityKey,
    bool clearPathTargetEntityKey = false,
    int? pathMaxHops,
    PlanDeduplicationMode? deduplicationMode,
    PlanFilterDisplayMode? displayMode,
    bool? includeDirectNeighbors,
    bool? hideIsolatedNodes,
    int? minConnections,
    bool? isolateActiveFlow,
    bool? interContainerEdgesOnly,
    PlanEdgeRollupLevel? edgeRollupLevel,
    PlanEdgeHoverVisibility? edgeHoverVisibility,
    PlanCardSizeMode? cardSizeMode,
    PlanColorMode? colorMode,
    bool? projectImpactOnly,
    Set<String>? pinnedEntityKeys,
    Set<String>? hiddenEntityKeys,
    Set<String>? expandedNeighborKeys,
  }) => ArchitecturePlanFilter(
    searchQuery: searchQuery ?? this.searchQuery,
    domainIds: domainIds != null
        ? Set<String>.unmodifiable(domainIds)
        : this.domainIds,
    boundedContextIds: boundedContextIds != null
        ? Set<String>.unmodifiable(boundedContextIds)
        : this.boundedContextIds,
    serviceIds: serviceIds != null
        ? Set<String>.unmodifiable(serviceIds)
        : this.serviceIds,
    capabilityIds: capabilityIds != null
        ? Set<String>.unmodifiable(capabilityIds)
        : this.capabilityIds,
    productIds: productIds != null
        ? Set<String>.unmodifiable(productIds)
        : this.productIds,
    businessFunctionIds: businessFunctionIds != null
        ? Set<String>.unmodifiable(businessFunctionIds)
        : this.businessFunctionIds,
    strategicTypes: strategicTypes != null
        ? Set<CapabilityStrategicType>.unmodifiable(strategicTypes)
        : this.strategicTypes,
    ownerTeams: ownerTeams != null
        ? Set<String>.unmodifiable(ownerTeams)
        : this.ownerTeams,
    maturities: maturities != null
        ? Set<CapabilityMaturity>.unmodifiable(maturities)
        : this.maturities,
    technologies: technologies != null
        ? Set<String>.unmodifiable(technologies)
        : this.technologies,
    relationTypes: relationTypes != null
        ? Set<DddRelationType>.unmodifiable(relationTypes)
        : this.relationTypes,
    dependencyModes: dependencyModes != null
        ? Set<ContextDependencyMode>.unmodifiable(dependencyModes)
        : this.dependencyModes,
    criticalities: criticalities != null
        ? Set<ContextDependencyCriticality>.unmodifiable(criticalities)
        : this.criticalities,
    edgeKinds: edgeKinds != null
        ? Set<PlanEdgeKind>.unmodifiable(edgeKinds)
        : this.edgeKinds,
    systemKinds: systemKinds != null
        ? Set<DomainSystemKind>.unmodifiable(systemKinds)
        : this.systemKinds,
    c4ContainerKinds: c4ContainerKinds != null
        ? Set<C4ContainerKind>.unmodifiable(c4ContainerKinds)
        : this.c4ContainerKinds,
    nodeKinds: nodeKinds != null
        ? Set<PlanNodeKind>.unmodifiable(nodeKinds)
        : this.nodeKinds,
    excludeDomainIds: excludeDomainIds ?? this.excludeDomainIds,
    excludeBoundedContextIds:
        excludeBoundedContextIds ?? this.excludeBoundedContextIds,
    excludeServiceIds: excludeServiceIds ?? this.excludeServiceIds,
    excludeCapabilityIds: excludeCapabilityIds ?? this.excludeCapabilityIds,
    excludeProductIds: excludeProductIds ?? this.excludeProductIds,
    excludeBusinessFunctionIds:
        excludeBusinessFunctionIds ?? this.excludeBusinessFunctionIds,
    excludeStrategicTypes:
        excludeStrategicTypes ?? this.excludeStrategicTypes,
    excludeOwnerTeams: excludeOwnerTeams ?? this.excludeOwnerTeams,
    excludeMaturities: excludeMaturities ?? this.excludeMaturities,
    excludeTechnologies: excludeTechnologies ?? this.excludeTechnologies,
    excludeEdgeKinds: excludeEdgeKinds ?? this.excludeEdgeKinds,
    excludeSystemKinds: excludeSystemKinds ?? this.excludeSystemKinds,
    excludeC4ContainerKinds:
        excludeC4ContainerKinds ?? this.excludeC4ContainerKinds,
    excludeNodeKinds: excludeNodeKinds ?? this.excludeNodeKinds,
    unlinkedOnly: unlinkedOnly ?? this.unlinkedOnly,
    pivotEntityKeys: pivotEntityKeys != null
        ? Set<String>.unmodifiable(pivotEntityKeys)
        : this.pivotEntityKeys,
    neighborhoodHops: (neighborhoodHops ?? this.neighborhoodHops).clamp(0, 3),
    neighborhoodDirection:
        neighborhoodDirection ?? this.neighborhoodDirection,
    pathSourceEntityKey: clearPathSourceEntityKey
        ? null
        : (pathSourceEntityKey ?? this.pathSourceEntityKey),
    pathTargetEntityKey: clearPathTargetEntityKey
        ? null
        : (pathTargetEntityKey ?? this.pathTargetEntityKey),
    pathMaxHops: (pathMaxHops ?? this.pathMaxHops).clamp(1, 8),
    deduplicationMode: deduplicationMode ?? this.deduplicationMode,
    displayMode: displayMode ?? this.displayMode,
    includeDirectNeighbors:
        includeDirectNeighbors ?? this.includeDirectNeighbors,
    hideIsolatedNodes: hideIsolatedNodes ?? this.hideIsolatedNodes,
    minConnections: (minConnections ?? this.minConnections).clamp(0, 50),
    isolateActiveFlow: isolateActiveFlow ?? this.isolateActiveFlow,
    interContainerEdgesOnly:
        interContainerEdgesOnly ?? this.interContainerEdgesOnly,
    edgeRollupLevel: edgeRollupLevel ?? this.edgeRollupLevel,
    edgeHoverVisibility: edgeHoverVisibility ?? this.edgeHoverVisibility,
    cardSizeMode: cardSizeMode ?? this.cardSizeMode,
    colorMode: colorMode ?? this.colorMode,
    projectImpactOnly: projectImpactOnly ?? this.projectImpactOnly,
    pinnedEntityKeys: pinnedEntityKeys != null
        ? Set<String>.unmodifiable(pinnedEntityKeys)
        : this.pinnedEntityKeys,
    hiddenEntityKeys: hiddenEntityKeys != null
        ? Set<String>.unmodifiable(hiddenEntityKeys)
        : this.hiddenEntityKeys,
    expandedNeighborKeys: expandedNeighborKeys != null
        ? Set<String>.unmodifiable(expandedNeighborKeys)
        : this.expandedNeighborKeys,
  );

  /// Sérialise les filtres actifs en JSON compact déterministe.
  Map<String, Object?> toJson() {
    List<String> sortedStrings(Set<String> items) => items.toList()..sort();
    List<String> sortedEnumNames<T extends Enum>(Set<T> items) =>
        [for (final item in items) item.name]..sort();

    return <String, Object?>{
      if (searchQuery.trim().isNotEmpty) 'searchQuery': searchQuery,
      if (domainIds.isNotEmpty) 'domainIds': sortedStrings(domainIds),
      if (boundedContextIds.isNotEmpty)
        'boundedContextIds': sortedStrings(boundedContextIds),
      if (serviceIds.isNotEmpty) 'serviceIds': sortedStrings(serviceIds),
      if (capabilityIds.isNotEmpty)
        'capabilityIds': sortedStrings(capabilityIds),
      if (productIds.isNotEmpty) 'productIds': sortedStrings(productIds),
      if (businessFunctionIds.isNotEmpty)
        'businessFunctionIds': sortedStrings(businessFunctionIds),
      if (strategicTypes.isNotEmpty)
        'strategicTypes': sortedEnumNames(strategicTypes),
      if (ownerTeams.isNotEmpty) 'ownerTeams': sortedStrings(ownerTeams),
      if (maturities.isNotEmpty) 'maturities': sortedEnumNames(maturities),
      if (technologies.isNotEmpty) 'technologies': sortedStrings(technologies),
      if (relationTypes.isNotEmpty)
        'relationTypes': sortedEnumNames(relationTypes),
      if (dependencyModes.isNotEmpty)
        'dependencyModes': sortedEnumNames(dependencyModes),
      if (criticalities.isNotEmpty)
        'criticalities': sortedEnumNames(criticalities),
      if (edgeKinds.isNotEmpty) 'edgeKinds': sortedEnumNames(edgeKinds),
      if (systemKinds.isNotEmpty) 'systemKinds': sortedEnumNames(systemKinds),
      if (c4ContainerKinds.isNotEmpty)
        'c4ContainerKinds': sortedEnumNames(c4ContainerKinds),
      if (nodeKinds.isNotEmpty) 'nodeKinds': sortedEnumNames(nodeKinds),
      if (excludeDomainIds && domainIds.isNotEmpty) 'excludeDomainIds': true,
      if (excludeBoundedContextIds && boundedContextIds.isNotEmpty)
        'excludeBoundedContextIds': true,
      if (excludeServiceIds && serviceIds.isNotEmpty)
        'excludeServiceIds': true,
      if (excludeCapabilityIds && capabilityIds.isNotEmpty)
        'excludeCapabilityIds': true,
      if (excludeProductIds && productIds.isNotEmpty)
        'excludeProductIds': true,
      if (excludeBusinessFunctionIds && businessFunctionIds.isNotEmpty)
        'excludeBusinessFunctionIds': true,
      if (excludeStrategicTypes && strategicTypes.isNotEmpty)
        'excludeStrategicTypes': true,
      if (excludeOwnerTeams && ownerTeams.isNotEmpty)
        'excludeOwnerTeams': true,
      if (excludeMaturities && maturities.isNotEmpty)
        'excludeMaturities': true,
      if (excludeTechnologies && technologies.isNotEmpty)
        'excludeTechnologies': true,
      if (excludeEdgeKinds && edgeKinds.isNotEmpty) 'excludeEdgeKinds': true,
      if (excludeSystemKinds && systemKinds.isNotEmpty)
        'excludeSystemKinds': true,
      if (excludeC4ContainerKinds && c4ContainerKinds.isNotEmpty)
        'excludeC4ContainerKinds': true,
      if (excludeNodeKinds && nodeKinds.isNotEmpty) 'excludeNodeKinds': true,
      if (unlinkedOnly) 'unlinkedOnly': true,
      if (pivotEntityKeys.isNotEmpty)
        'pivotEntityKeys': sortedStrings(pivotEntityKeys),
      if (pivotEntityKeys.isNotEmpty && neighborhoodHops != 1)
        'neighborhoodHops': neighborhoodHops,
      if (pivotEntityKeys.isNotEmpty &&
          neighborhoodDirection != PlanNeighborhoodDirection.both)
        'neighborhoodDirection': neighborhoodDirection.name,
      if (pathSourceEntityKey != null && pathSourceEntityKey!.trim().isNotEmpty)
        'pathSourceEntityKey': pathSourceEntityKey!.trim(),
      if (pathTargetEntityKey != null && pathTargetEntityKey!.trim().isNotEmpty)
        'pathTargetEntityKey': pathTargetEntityKey!.trim(),
      if (hasPathScope && pathMaxHops != 5) 'pathMaxHops': pathMaxHops,
      if (deduplicationMode != PlanDeduplicationMode.allowDuplicates)
        'deduplicationMode': deduplicationMode.name,
      if (displayMode != PlanFilterDisplayMode.isolate)
        'displayMode': displayMode.name,
      if (includeDirectNeighbors) 'includeDirectNeighbors': true,
      if (hideIsolatedNodes) 'hideIsolatedNodes': true,
      if (minConnections > 0) 'minConnections': minConnections,
      if (isolateActiveFlow) 'isolateActiveFlow': true,
      if (interContainerEdgesOnly) 'interContainerEdgesOnly': true,
      if (edgeRollupLevel != PlanEdgeRollupLevel.auto)
        'edgeRollupLevel': edgeRollupLevel.name,
      if (edgeHoverVisibility != PlanEdgeHoverVisibility.always)
        'edgeHoverVisibility': edgeHoverVisibility.name,
      if (cardSizeMode != PlanCardSizeMode.comfortable)
        'cardSizeMode': cardSizeMode.name,
      if (colorMode != PlanColorMode.strategicDdd)
        'colorMode': colorMode.name,
      if (projectImpactOnly) 'projectImpactOnly': true,
      if (pinnedEntityKeys.isNotEmpty)
        'pinnedEntityKeys': sortedStrings(pinnedEntityKeys),
      if (hiddenEntityKeys.isNotEmpty)
        'hiddenEntityKeys': sortedStrings(hiddenEntityKeys),
      if (expandedNeighborKeys.isNotEmpty)
        'expandedNeighborKeys': sortedStrings(expandedNeighborKeys),
    };
  }

  /// Désérialise un état de filtres depuis JSON (tolérant aux valeurs inconnues).
  factory ArchitecturePlanFilter.fromJson(Object? raw) {
    if (raw is! Map) return ArchitecturePlanFilter.empty;
    Set<String> parseStrings(Object? value) {
      if (value is! List) return const <String>{};
      return Set<String>.unmodifiable({
        for (final item in value)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      });
    }

    Set<T> parseEnums<T extends Enum>(Object? value, List<T> enumValues) {
      if (value is! List) return Set<T>.unmodifiable(<T>{});
      final byName = <String, T>{for (final v in enumValues) v.name: v};
      return Set<T>.unmodifiable({
        for (final item in value)
          if (item is String && byName.containsKey(item.trim()))
            byName[item.trim()]!,
      });
    }

    String? optStr(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    return ArchitecturePlanFilter(
      searchQuery: (raw['searchQuery'] as String?) ?? '',
      domainIds: parseStrings(raw['domainIds']),
      boundedContextIds: parseStrings(raw['boundedContextIds']),
      serviceIds: parseStrings(raw['serviceIds']),
      capabilityIds: parseStrings(raw['capabilityIds']),
      productIds: parseStrings(raw['productIds']),
      businessFunctionIds: parseStrings(raw['businessFunctionIds']),
      strategicTypes: parseEnums(
        raw['strategicTypes'],
        CapabilityStrategicType.values,
      ),
      ownerTeams: parseStrings(raw['ownerTeams']),
      maturities: parseEnums(raw['maturities'], CapabilityMaturity.values),
      technologies: parseStrings(raw['technologies']),
      relationTypes: parseEnums(raw['relationTypes'], DddRelationType.values),
      dependencyModes: parseEnums(
        raw['dependencyModes'],
        ContextDependencyMode.values,
      ),
      criticalities: parseEnums(
        raw['criticalities'],
        ContextDependencyCriticality.values,
      ),
      edgeKinds: parseEnums(raw['edgeKinds'], PlanEdgeKind.values),
      systemKinds: parseEnums(raw['systemKinds'], DomainSystemKind.values),
      c4ContainerKinds: parseEnums(
        raw['c4ContainerKinds'],
        C4ContainerKind.values,
      ),
      nodeKinds: parseEnums(raw['nodeKinds'], PlanNodeKind.values),
      excludeDomainIds: raw['excludeDomainIds'] == true,
      excludeBoundedContextIds: raw['excludeBoundedContextIds'] == true,
      excludeServiceIds: raw['excludeServiceIds'] == true,
      excludeCapabilityIds: raw['excludeCapabilityIds'] == true,
      excludeProductIds: raw['excludeProductIds'] == true,
      excludeBusinessFunctionIds: raw['excludeBusinessFunctionIds'] == true,
      excludeStrategicTypes: raw['excludeStrategicTypes'] == true,
      excludeOwnerTeams: raw['excludeOwnerTeams'] == true,
      excludeMaturities: raw['excludeMaturities'] == true,
      excludeTechnologies: raw['excludeTechnologies'] == true,
      excludeEdgeKinds: raw['excludeEdgeKinds'] == true,
      excludeSystemKinds: raw['excludeSystemKinds'] == true,
      excludeC4ContainerKinds: raw['excludeC4ContainerKinds'] == true,
      excludeNodeKinds: raw['excludeNodeKinds'] == true,
      unlinkedOnly: raw['unlinkedOnly'] == true,
      pivotEntityKeys: parseStrings(raw['pivotEntityKeys']),
      neighborhoodHops: raw['neighborhoodHops'] is num
          ? (raw['neighborhoodHops'] as num).round().clamp(0, 3)
          : 1,
      neighborhoodDirection: PlanNeighborhoodDirection.fromJson(
        raw['neighborhoodDirection'],
      ),
      pathSourceEntityKey: optStr(raw['pathSourceEntityKey']),
      pathTargetEntityKey: optStr(raw['pathTargetEntityKey']),
      pathMaxHops: raw['pathMaxHops'] is num
          ? (raw['pathMaxHops'] as num).round().clamp(1, 8)
          : 5,
      deduplicationMode: PlanDeduplicationMode.fromJson(
        raw['deduplicationMode'],
      ),
      displayMode: PlanFilterDisplayMode.fromJson(raw['displayMode']),
      includeDirectNeighbors: raw['includeDirectNeighbors'] == true,
      hideIsolatedNodes: raw['hideIsolatedNodes'] == true,
      minConnections: raw['minConnections'] is num
          ? (raw['minConnections'] as num).round().clamp(0, 50)
          : 0,
      isolateActiveFlow: raw['isolateActiveFlow'] == true,
      interContainerEdgesOnly: raw['interContainerEdgesOnly'] == true,
      edgeRollupLevel: PlanEdgeRollupLevel.fromJson(raw['edgeRollupLevel']),
      edgeHoverVisibility: PlanEdgeHoverVisibility.fromJson(
        raw['edgeHoverVisibility'],
      ),
      cardSizeMode: PlanCardSizeMode.fromJson(raw['cardSizeMode']),
      colorMode: PlanColorMode.fromJson(raw['colorMode']),
      projectImpactOnly: raw['projectImpactOnly'] == true,
      pinnedEntityKeys: parseStrings(raw['pinnedEntityKeys']),
      hiddenEntityKeys: parseStrings(raw['hiddenEntityKeys']),
      expandedNeighborKeys: parseStrings(raw['expandedNeighborKeys']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArchitecturePlanFilter &&
          other.searchQuery == searchQuery &&
          setEquals(other.domainIds, domainIds) &&
          setEquals(other.boundedContextIds, boundedContextIds) &&
          setEquals(other.serviceIds, serviceIds) &&
          setEquals(other.capabilityIds, capabilityIds) &&
          setEquals(other.productIds, productIds) &&
          setEquals(other.businessFunctionIds, businessFunctionIds) &&
          setEquals(other.strategicTypes, strategicTypes) &&
          setEquals(other.ownerTeams, ownerTeams) &&
          setEquals(other.maturities, maturities) &&
          setEquals(other.technologies, technologies) &&
          setEquals(other.relationTypes, relationTypes) &&
          setEquals(other.dependencyModes, dependencyModes) &&
          setEquals(other.criticalities, criticalities) &&
          setEquals(other.edgeKinds, edgeKinds) &&
          setEquals(other.systemKinds, systemKinds) &&
          setEquals(other.c4ContainerKinds, c4ContainerKinds) &&
          setEquals(other.nodeKinds, nodeKinds) &&
          other.excludeDomainIds == excludeDomainIds &&
          other.excludeBoundedContextIds == excludeBoundedContextIds &&
          other.excludeServiceIds == excludeServiceIds &&
          other.excludeCapabilityIds == excludeCapabilityIds &&
          other.excludeProductIds == excludeProductIds &&
          other.excludeBusinessFunctionIds == excludeBusinessFunctionIds &&
          other.excludeStrategicTypes == excludeStrategicTypes &&
          other.excludeOwnerTeams == excludeOwnerTeams &&
          other.excludeMaturities == excludeMaturities &&
          other.excludeTechnologies == excludeTechnologies &&
          other.excludeEdgeKinds == excludeEdgeKinds &&
          other.excludeSystemKinds == excludeSystemKinds &&
          other.excludeC4ContainerKinds == excludeC4ContainerKinds &&
          other.excludeNodeKinds == excludeNodeKinds &&
          other.unlinkedOnly == unlinkedOnly &&
          setEquals(other.pivotEntityKeys, pivotEntityKeys) &&
          other.neighborhoodHops == neighborhoodHops &&
          other.neighborhoodDirection == neighborhoodDirection &&
          other.pathSourceEntityKey == pathSourceEntityKey &&
          other.pathTargetEntityKey == pathTargetEntityKey &&
          other.pathMaxHops == pathMaxHops &&
          other.deduplicationMode == deduplicationMode &&
          other.displayMode == displayMode &&
          other.includeDirectNeighbors == includeDirectNeighbors &&
          other.hideIsolatedNodes == hideIsolatedNodes &&
          other.minConnections == minConnections &&
          other.isolateActiveFlow == isolateActiveFlow &&
          other.interContainerEdgesOnly == interContainerEdgesOnly &&
          other.edgeRollupLevel == edgeRollupLevel &&
          other.edgeHoverVisibility == edgeHoverVisibility &&
          other.cardSizeMode == cardSizeMode &&
          other.colorMode == colorMode &&
          other.projectImpactOnly == projectImpactOnly &&
          setEquals(other.pinnedEntityKeys, pinnedEntityKeys) &&
          setEquals(other.hiddenEntityKeys, hiddenEntityKeys) &&
          setEquals(other.expandedNeighborKeys, expandedNeighborKeys);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    searchQuery,
    Object.hashAllUnordered(domainIds),
    Object.hashAllUnordered(boundedContextIds),
    Object.hashAllUnordered(serviceIds),
    Object.hashAllUnordered(capabilityIds),
    Object.hashAllUnordered(productIds),
    Object.hashAllUnordered(businessFunctionIds),
    Object.hashAllUnordered(strategicTypes),
    Object.hashAllUnordered(ownerTeams),
    Object.hashAllUnordered(maturities),
    Object.hashAllUnordered(technologies),
    Object.hashAllUnordered(relationTypes),
    Object.hashAllUnordered(dependencyModes),
    Object.hashAllUnordered(criticalities),
    Object.hashAllUnordered(edgeKinds),
    Object.hashAllUnordered(systemKinds),
    Object.hashAllUnordered(c4ContainerKinds),
    Object.hashAllUnordered(nodeKinds),
    excludeDomainIds,
    excludeBoundedContextIds,
    excludeServiceIds,
    excludeCapabilityIds,
    excludeProductIds,
    excludeBusinessFunctionIds,
    excludeStrategicTypes,
    excludeOwnerTeams,
    excludeMaturities,
    excludeTechnologies,
    excludeEdgeKinds,
    excludeSystemKinds,
    excludeC4ContainerKinds,
    excludeNodeKinds,
    unlinkedOnly,
    Object.hashAllUnordered(pivotEntityKeys),
    neighborhoodHops,
    neighborhoodDirection,
    pathSourceEntityKey,
    pathTargetEntityKey,
    pathMaxHops,
    deduplicationMode,
    displayMode,
    includeDirectNeighbors,
    hideIsolatedNodes,
    minConnections,
    isolateActiveFlow,
    interContainerEdgesOnly,
    edgeRollupLevel,
    edgeHoverVisibility,
    cardSizeMode,
    colorMode,
    projectImpactOnly,
    Object.hashAllUnordered(pinnedEntityKeys),
    Object.hashAllUnordered(hiddenEntityKeys),
    Object.hashAllUnordered(expandedNeighborKeys),
  ]);
}

/// Profil de vue sauvegardé pour le visualiseur « Plan » ([ArchitecturePlanView]).
///
/// Capture de manière immuable l'ensemble des réglages de la vue (regroupement,
/// profondeur sémantique, filtres, parcours, focus de drill-down, options
/// d'affichage et niveau de zoom) afin de le réappliquer en un clic et de le
/// partager dans le workspace Git.
@immutable
class PlanViewProfile {
  /// Borne minimale autorisée pour le zoom visuel.
  static const double minZoomScale = 0.25;

  /// Borne maximale autorisée pour le zoom visuel.
  static const double maxZoomScale = 2.80;

  /// Crée un profil de vue du Plan.
  PlanViewProfile({
    required this.id,
    required this.name,
    this.description = '',
    this.groupingMode = PlanGroupingMode.byCapability,
    this.zoomDepth = PlanZoomDepth.l1DomainsCapabilities,
    this.filters = ArchitecturePlanFilter.empty,
    PlanLayoutPlan? layoutPlan,
    this.activeFlowId,
    this.focusNodeId,
    this.showEdges = true,
    this.hideEmptyContainers = false,
    this.inspectorVisible = true,
    this.zoomScale = 1.0,
    this.isDefault = false,
    DateTime? updatedAt,
  }) : layoutPlan = layoutPlan ?? PlanLayoutPlan.empty,
       updatedAt = updatedAt?.toUtc();

  /// Identifiant unique stable du profil.
  final String id;

  /// Nom lisible du profil (ex. `Vue Core L1`, `FinOps Détaillé`).
  final String name;

  /// Description ou contexte d'usage optionnel.
  final String description;

  /// Mode de regroupement racine (`Par Capability Map`, `Par Fonction & Produit`, `Par Domaine`).
  final PlanGroupingMode groupingMode;

  /// Palier de profondeur sémantique (`L1`..`L6`).
  final PlanZoomDepth zoomDepth;

  /// État complet des filtres de la barre de filtres.
  final ArchitecturePlanFilter filters;

  /// Plan de mise en page personnalisé (orientation, couloirs IA, tailles & positions manuelles).
  final PlanLayoutPlan layoutPlan;

  /// Identifiant optionnel du parcours transverse (Flow) activé.
  final String? activeFlowId;

  /// Identifiant optionnel du nœud focalisé (drill-down).
  final String? focusNodeId;

  /// Indique si « Flux & Relations » est activé.
  final bool showEdges;

  /// Indique si « Masquer vides » est activé.
  final bool hideEmptyContainers;

  /// Indique si l'inspecteur latéral est affiché.
  final bool inspectorVisible;

  /// Facteur de zoom visuel (`0.25..2.80`).
  final double zoomScale;

  /// Vrai si ce profil est chargé automatiquement à l'ouverture du Plan.
  final bool isDefault;

  /// Date UTC de dernière modification.
  final DateTime? updatedAt;

  /// Vérifie les invariants du profil.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('L’identifiant du profil de vue est requis.');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('Le nom du profil de vue est requis.');
    }
    if (!zoomScale.isFinite ||
        zoomScale < minZoomScale ||
        zoomScale > maxZoomScale) {
      throw FormatException(
        'Facteur de zoom invalide pour le profil « $name » : $zoomScale',
      );
    }
  }

  /// Indique si ce profil correspond exactement à l'état courant de la vue.
  bool matchesState({
    required PlanGroupingMode groupingMode,
    required PlanZoomDepth zoomDepth,
    required ArchitecturePlanFilter filters,
    PlanLayoutPlan? layoutPlan,
    required String? activeFlowId,
    required String? focusNodeId,
    required bool showEdges,
    required bool hideEmptyContainers,
    required bool inspectorVisible,
    required double zoomScale,
    DomainCatalog? catalog,
  }) {
    final expectedFilters = catalog != null
        ? this.filters.sanitizedFor(catalog)
        : this.filters;
    final actualFilters = catalog != null
        ? filters.sanitizedFor(catalog)
        : filters;
    return this.groupingMode == groupingMode &&
        this.zoomDepth == zoomDepth &&
        expectedFilters == actualFilters &&
        this.layoutPlan == (layoutPlan ?? PlanLayoutPlan.empty) &&
        _normalizeOptId(this.activeFlowId) == _normalizeOptId(activeFlowId) &&
        _normalizeOptId(this.focusNodeId) == _normalizeOptId(focusNodeId) &&
        this.showEdges == showEdges &&
        this.hideEmptyContainers == hideEmptyContainers &&
        this.inspectorVisible == inspectorVisible &&
        (this.zoomScale - zoomScale).abs() < 0.015;
  }

  static String? _normalizeOptId(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Résumé compact lisible des principaux paramètres du profil.
  String get summaryLine {
    final parts = <String>[groupingMode.label, zoomDepth.shortLabel];
    final filterCount = filters.activeCount;
    if (filterCount > 0) {
      parts.add('$filterCount filtre${filterCount > 1 ? 's' : ''}');
    }
    if (activeFlowId != null && activeFlowId!.trim().isNotEmpty) {
      parts.add('Parcours');
    }
    if (focusNodeId != null && focusNodeId!.trim().isNotEmpty) {
      parts.add('Focus');
    }
    if (!showEdges) parts.add('Sans flux');
    if (hideEmptyContainers) parts.add('Sans vides');
    if (layoutPlan.isNotEmpty) parts.add('Mise en page');
    final pct = (zoomScale * 100).round();
    if (pct != 100) parts.add('$pct%');
    return parts.join(' · ');
  }

  /// Retourne une copie modifiée du profil.
  PlanViewProfile copyWith({
    String? id,
    String? name,
    String? description,
    PlanGroupingMode? groupingMode,
    PlanZoomDepth? zoomDepth,
    ArchitecturePlanFilter? filters,
    PlanLayoutPlan? layoutPlan,
    String? activeFlowId,
    bool clearActiveFlowId = false,
    String? focusNodeId,
    bool clearFocusNodeId = false,
    bool? showEdges,
    bool? hideEmptyContainers,
    bool? inspectorVisible,
    double? zoomScale,
    bool? isDefault,
    DateTime? updatedAt,
  }) => PlanViewProfile(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    groupingMode: groupingMode ?? this.groupingMode,
    zoomDepth: zoomDepth ?? this.zoomDepth,
    filters: filters ?? this.filters,
    layoutPlan: layoutPlan ?? this.layoutPlan,
    activeFlowId: clearActiveFlowId
        ? null
        : (activeFlowId ?? this.activeFlowId),
    focusNodeId: clearFocusNodeId ? null : (focusNodeId ?? this.focusNodeId),
    showEdges: showEdges ?? this.showEdges,
    hideEmptyContainers: hideEmptyContainers ?? this.hideEmptyContainers,
    inspectorVisible: inspectorVisible ?? this.inspectorVisible,
    zoomScale: zoomScale ?? this.zoomScale,
    isDefault: isDefault ?? this.isDefault,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Sérialise le profil en JSON déterministe.
  Map<String, Object?> toJson() {
    final filterJson = filters.toJson();
    final layoutJson = layoutPlan.toJson();
    final normFlow = _normalizeOptId(activeFlowId);
    final normFocus = _normalizeOptId(focusNodeId);
    return <String, Object?>{
      'id': id,
      'name': name,
      if (description.trim().isNotEmpty) 'description': description.trim(),
      'groupingMode': groupingMode.name,
      'zoomDepth': zoomDepth.name,
      if (filterJson.isNotEmpty) 'filters': filterJson,
      if (layoutJson.isNotEmpty) 'layoutPlan': layoutJson,
      'activeFlowId': ?normFlow,
      'focusNodeId': ?normFocus,
      'showEdges': showEdges,
      'hideEmptyContainers': hideEmptyContainers,
      'inspectorVisible': inspectorVisible,
      'zoomScale': double.parse(zoomScale.toStringAsFixed(2)),
      if (isDefault) 'isDefault': true,
      if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
    };
  }

  /// Désérialise et valide un profil depuis JSON.
  factory PlanViewProfile.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Profil de vue Plan invalide.');
    }
    final rawZoom = raw['zoomScale'];
    final parsedZoom = rawZoom is num
        ? rawZoom.toDouble().clamp(minZoomScale, maxZoomScale)
        : 1.0;
    final rawDate = raw['updatedAt'];
    final profile = PlanViewProfile(
      id: (raw['id'] as String?)?.trim() ?? '',
      name: (raw['name'] as String?)?.trim() ?? '',
      description: (raw['description'] as String?)?.trim() ?? '',
      groupingMode: PlanGroupingMode.fromJson(raw['groupingMode']),
      zoomDepth: PlanZoomDepth.fromJson(raw['zoomDepth']),
      filters: ArchitecturePlanFilter.fromJson(raw['filters']),
      layoutPlan: PlanLayoutPlan.fromJson(raw['layoutPlan']),
      activeFlowId: _normalizeOptId(raw['activeFlowId'] as String?),
      focusNodeId: _normalizeOptId(raw['focusNodeId'] as String?),
      showEdges: raw['showEdges'] is bool ? raw['showEdges'] as bool : true,
      hideEmptyContainers: raw['hideEmptyContainers'] == true,
      inspectorVisible: raw['inspectorVisible'] is bool
          ? raw['inspectorVisible'] as bool
          : true,
      zoomScale: parsedZoom,
      isDefault: raw['isDefault'] == true,
      updatedAt: rawDate is String ? DateTime.tryParse(rawDate)?.toUtc() : null,
    );
    profile.validate();
    return profile;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlanViewProfile &&
          other.id == id &&
          other.name == name &&
          other.description == description &&
          other.groupingMode == groupingMode &&
          other.zoomDepth == zoomDepth &&
          other.filters == filters &&
          other.layoutPlan == layoutPlan &&
          _normalizeOptId(other.activeFlowId) ==
              _normalizeOptId(activeFlowId) &&
          _normalizeOptId(other.focusNodeId) == _normalizeOptId(focusNodeId) &&
          other.showEdges == showEdges &&
          other.hideEmptyContainers == hideEmptyContainers &&
          other.inspectorVisible == inspectorVisible &&
          (other.zoomScale - zoomScale).abs() < 0.0001 &&
          other.isDefault == isDefault &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    groupingMode,
    zoomDepth,
    filters,
    layoutPlan,
    _normalizeOptId(activeFlowId),
    _normalizeOptId(focusNodeId),
    showEdges,
    hideEmptyContainers,
    inspectorVisible,
    zoomScale.toStringAsFixed(2),
    isDefault,
    updatedAt,
  );
}

/// Étape numérotée d'un parcours transverse (Use Case, Saga ou chaîne C4).
@immutable
class PlanFlowStep {
  /// Crée une étape de parcours.
  const PlanFlowStep({
    required this.stepNumber,
    required this.nodeId,
    required this.label,
    this.detail = '',
  });

  /// Numéro d'ordre (`1..N`).
  final int stepNumber;

  /// Identifiant du [PlanNode] traversé.
  final String nodeId;

  /// Intitulé de l'étape.
  final String label;

  /// Précision technique ou métier affichée dans le bandeau parcours.
  final String detail;
}

/// Calque de parcours transverse superposable sur les poupées russes.
@immutable
class PlanFlowOverlay {
  /// Crée un calque de parcours.
  PlanFlowOverlay({
    required this.id,
    required this.title,
    required this.kindLabel,
    this.domainId,
    this.description = '',
    List<PlanFlowStep> steps = const <PlanFlowStep>[],
  }) : steps = List<PlanFlowStep>.unmodifiable(steps);

  /// Identifiant unique du parcours.
  final String id;

  /// Nom du parcours (Saga, Use Case ou scénario C4).
  final String title;

  /// Catégorie affichée (`Saga`, `Use Case`, `Chaîne C4`).
  final String kindLabel;

  /// Domaine d'origine éventuel.
  final String? domainId;

  /// Description ou objectif métier du parcours.
  final String description;

  /// Étapes ordonnées surlignées sur le graphe.
  final List<PlanFlowStep> steps;

  /// Identifiants des nœuds impliqués dans ce parcours.
  Set<String> get involvedNodeIds => {for (final s in steps) s.nodeId};
}

/// Nombre de voisins entrants et sortants actuellement masqués pour une entité.
@immutable
class PlanNeighborCounts {
  /// Crée un compteur de voisins masqués.
  const PlanNeighborCounts({this.incoming = 0, this.outgoing = 0});

  /// Compteur vide.
  static const PlanNeighborCounts zero = PlanNeighborCounts();

  /// Nombre de voisins amont (entrants) masqués.
  final int incoming;

  /// Nombre de voisins aval (sortants) masqués.
  final int outgoing;

  /// Total des voisins directs masqués.
  int get total => incoming + outgoing;
}

/// Statistiques globales du graphe projeté (avant/après filtres) et compteurs
/// de voisins cachés pour l'exploration incrémentale.
@immutable
class PlanGraphStats {
  /// Crée un bloc de statistiques du graphe.
  PlanGraphStats({
    this.totalApplications = 0,
    this.visibleApplications = 0,
    this.totalBoundedContexts = 0,
    this.visibleBoundedContexts = 0,
    this.totalEdges = 0,
    this.visibleEdges = 0,
    this.pathFound,
    Map<String, PlanNeighborCounts> hiddenNeighborCounts =
        const <String, PlanNeighborCounts>{},
  }) : hiddenNeighborCounts = Map<String, PlanNeighborCounts>.unmodifiable(
         hiddenNeighborCounts,
       );

  /// Statistiques vides par défaut.
  static final PlanGraphStats empty = PlanGraphStats();

  /// Nombre total d'applications / conteneurs C4 uniques dans le catalogue.
  final int totalApplications;

  /// Nombre d'applications / conteneurs C4 visibles après filtrage.
  final int visibleApplications;

  /// Nombre total de Bounded Contexts dans le catalogue.
  final int totalBoundedContexts;

  /// Nombre de Bounded Contexts visibles après filtrage.
  final int visibleBoundedContexts;

  /// Nombre total de liaisons dans le catalogue.
  final int totalEdges;

  /// Nombre de liaisons visibles après filtrage.
  final int visibleEdges;

  /// Résultat d'une recherche « Chemin A → B » (`true` trouvé, `false` introuvable,
  /// `null` hors mode chemin).
  final bool? pathFound;

  /// Voisins directs masqués indexés par `canonicalEntityKey`.
  final Map<String, PlanNeighborCounts> hiddenNeighborCounts;
}

/// Graphe hiérarchique complet prêt à être rendu par `PlanNestedCanvas`.
@immutable
class ArchitecturePlanGraph {
  /// Construit le graphe et indexe ses nœuds et relations parent-enfant.
  ArchitecturePlanGraph({
    required this.root,
    List<PlanEdge> edges = const <PlanEdge>[],
    List<PlanFlowOverlay> flows = const <PlanFlowOverlay>[],
    PlanGraphStats? stats,
  }) : edges = List<PlanEdge>.unmodifiable(edges),
       flows = List<PlanFlowOverlay>.unmodifiable(flows),
       stats = stats ?? PlanGraphStats.empty {
    final nodes = <String, PlanNode>{};
    final parents = <String, String>{};
    final byCanonical = <String, List<PlanNode>>{};
    void index(PlanNode node, String? parentId) {
      nodes[node.id] = node;
      if (parentId != null) {
        parents[node.id] = parentId;
      }
      final cKey = node.canonicalEntityKey;
      if (cKey != null && cKey.isNotEmpty) {
        byCanonical.putIfAbsent(cKey, () => <PlanNode>[]).add(node);
      }
      for (final child in node.children) {
        index(child, node.id);
      }
    }

    index(root, null);
    _nodeIndex = Map<String, PlanNode>.unmodifiable(nodes);
    _parentIndex = Map<String, String>.unmodifiable(parents);
    _canonicalIndex = Map<String, List<PlanNode>>.unmodifiable({
      for (final entry in byCanonical.entries)
        entry.key: List<PlanNode>.unmodifiable(entry.value),
    });
  }

  /// Nœud racine (`Entreprise`).
  final PlanNode root;

  /// Liaisons DDD, dépendances et flux C4 entre nœuds du plan.
  final List<PlanEdge> edges;

  /// Calques de parcours transverses (Sagas & Use Cases).
  final List<PlanFlowOverlay> flows;

  /// Statistiques globales et compteurs de voisins masqués.
  final PlanGraphStats stats;

  late final Map<String, PlanNode> _nodeIndex;
  late final Map<String, String> _parentIndex;
  late final Map<String, List<PlanNode>> _canonicalIndex;

  /// Recherche un nœud par son [id].
  PlanNode? nodeById(String? id) {
    if (id == null) return null;
    return _nodeIndex[id];
  }

  /// Retourne toutes les occurrences d'une entité canonique [canonicalKey].
  List<PlanNode> nodesByCanonicalKey(String? canonicalKey) {
    if (canonicalKey == null || canonicalKey.isEmpty) return const <PlanNode>[];
    return _canonicalIndex[canonicalKey] ?? const <PlanNode>[];
  }

  /// Retourne la première occurrence d'une entité canonique [canonicalKey].
  PlanNode? firstNodeByCanonicalKey(String? canonicalKey) {
    final list = nodesByCanonicalKey(canonicalKey);
    return list.isEmpty ? null : list.first;
  }

  /// Retourne l'ensemble de tous les nœuds indexés dans le graphe.
  Iterable<PlanNode> get allNodes => _nodeIndex.values;

  /// Retourne l'identifiant du parent direct de [nodeId], ou `null` pour la racine.
  String? parentIdOf(String nodeId) => _parentIndex[nodeId];

  /// Retourne le chemin ordonné du nœud racine jusqu'à [nodeId].
  List<PlanNode> breadcrumbsTo(String? nodeId) {
    if (nodeId == null || !_nodeIndex.containsKey(nodeId)) {
      return <PlanNode>[root];
    }
    final path = <PlanNode>[];
    String? cursor = nodeId;
    while (cursor != null) {
      final node = _nodeIndex[cursor];
      if (node == null) break;
      path.add(node);
      cursor = _parentIndex[cursor];
    }
    return path.reversed.toList();
  }

  /// Retourne vrai si [candidateId] est dans le sous-arbre de [ancestorId] (ou égal).
  bool isDescendantOrSelf(String candidateId, String ancestorId) {
    String? cursor = candidateId;
    while (cursor != null) {
      if (cursor == ancestorId) return true;
      cursor = _parentIndex[cursor];
    }
    return false;
  }

  /// Résout l'ancêtre visible le plus proche de [nodeId] parmi [visibleNodeIds],
  /// permettant de remonter les arêtes sur les boîtes englobantes lorsqu'un
  /// enfant est replié (comportement IcePanel).
  String? resolveVisibleEndpoint(
    String nodeId,
    Set<String> visibleNodeIds, {
    String? stopAtRootId,
  }) {
    String? cursor = nodeId;
    while (cursor != null) {
      if (visibleNodeIds.contains(cursor)) {
        return cursor;
      }
      if (cursor == stopAtRootId) break;
      cursor = _parentIndex[cursor];
    }
    return null;
  }
}

/// Instantané immuable de l'état temps réel du visualiseur « Design > Plan
/// interactif du SI » ([ArchitecturePlanView]), consultable par l'IA et le
/// serveur MCP via l'outil `get_interactive_plan_graph`.
@immutable
class ArchitecturePlanViewSnapshot {
  /// Crée un instantané de la vue Plan interactif.
  const ArchitecturePlanViewSnapshot({
    this.isLive = false,
    this.groupingMode = PlanGroupingMode.byCapability,
    this.zoomDepth = PlanZoomDepth.l1DomainsCapabilities,
    this.filters = ArchitecturePlanFilter.empty,
    this.activeFlowId,
    this.focusNodeId,
    this.selectedNodeId,
    this.selectedEdgeId,
    this.showEdges = true,
    this.hideEmptyContainers = false,
    this.inspectorVisible = true,
    this.zoomScale = 1.0,
    this.activeProfileId,
    this.activeProfileName,
    this.isProfileDirty = false,
  });

  /// État par défaut lorsqu'aucune vue Plan n'a encore été ouverte.
  static const ArchitecturePlanViewSnapshot empty =
      ArchitecturePlanViewSnapshot();

  /// Vrai si cet instantané provient d'une vue `ArchitecturePlanView` montée.
  final bool isLive;

  /// Mode de regroupement actif (`Par Capability Map`, `Par Fonction & Produit`, `Par Domaine`).
  final PlanGroupingMode groupingMode;

  /// Palier de profondeur sémantique effectif (`L1`..`L6`).
  final PlanZoomDepth zoomDepth;

  /// Filtres transverses multi-sélection actifs dans `PlanFilterBar`.
  final ArchitecturePlanFilter filters;

  /// Identifiant du parcours transverse (Flow) actuellement surligné.
  final String? activeFlowId;

  /// Identifiant du nœud focalisé en drill-down (`null` = racine Entreprise).
  final String? focusNodeId;

  /// Identifiant du nœud actuellement sélectionné dans l'inspecteur.
  final String? selectedNodeId;

  /// Identifiant de la liaison actuellement sélectionnée dans l'inspecteur.
  final String? selectedEdgeId;

  /// Indique si le calque « Flux & Relations » est actif.
  final bool showEdges;

  /// Indique si l'option « Masquer vides » est active.
  final bool hideEmptyContainers;

  /// Indique si l'inspecteur latéral est affiché.
  final bool inspectorVisible;

  /// Facteur de zoom visuel courant.
  final double zoomScale;

  /// Identifiant du profil de vue sauvegardé actif, le cas échéant.
  final String? activeProfileId;

  /// Nom du profil de vue sauvegardé actif, le cas échéant.
  final String? activeProfileName;

  /// Vrai si le profil actif a été modifié par rapport à sa sauvegarde.
  final bool isProfileDirty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArchitecturePlanViewSnapshot &&
          other.isLive == isLive &&
          other.groupingMode == groupingMode &&
          other.zoomDepth == zoomDepth &&
          other.filters == filters &&
          other.activeFlowId == activeFlowId &&
          other.focusNodeId == focusNodeId &&
          other.selectedNodeId == selectedNodeId &&
          other.selectedEdgeId == selectedEdgeId &&
          other.showEdges == showEdges &&
          other.hideEmptyContainers == hideEmptyContainers &&
          other.inspectorVisible == inspectorVisible &&
          (other.zoomScale - zoomScale).abs() < 0.005 &&
          other.activeProfileId == activeProfileId &&
          other.activeProfileName == activeProfileName &&
          other.isProfileDirty == isProfileDirty;

  @override
  int get hashCode => Object.hash(
    isLive,
    groupingMode,
    zoomDepth,
    filters,
    activeFlowId,
    focusNodeId,
    selectedNodeId,
    selectedEdgeId,
    showEdges,
    hideEmptyContainers,
    inspectorVisible,
    zoomScale.toStringAsFixed(2),
    activeProfileId,
    activeProfileName,
    isProfileDirty,
  );
}
