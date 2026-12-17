/// Modèles immuables du graphe hiérarchique en poupées russes du visualiseur
/// « Plan » façon IcePanel ([ArchitecturePlanGraph], [PlanNode], [PlanEdge],
/// [PlanFlowOverlay]).
library;

import 'package:flutter/foundation.dart';

import 'context_map_spec.dart';
import 'system_capability.dart';

/// Mode de regroupement racine du visualiseur « Plan ».
enum PlanGroupingMode {
  /// Regroupement par Business Capability Map (Core / Supporting / Generic).
  byCapability(
    'Par Capability Map',
    'Capabilities L1/L2 → Fonctions → Produits → Bounded Contexts → Apps',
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
  );

  /// Construit un mode de regroupement.
  const PlanGroupingMode(this.label, this.description);

  /// Libellé court du sélecteur.
  final String label;

  /// Description affichée en info-bulle.
  final String description;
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

  /// Atelier Urbanisme & Cartographie SI (Capability Map, Context Map & C4).
  contextMap('Urbanisme & Cartographie SI'),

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
    List<String> badges = const <String>[],
    List<String> attributes = const <String>[],
    this.domainId,
    this.boundedContextId,
    this.serviceId,
    this.designTarget,
    this.isVirtual = false,
    List<PlanNode> children = const <PlanNode>[],
  }) : badges = List<String>.unmodifiable(badges),
       attributes = List<String>.unmodifiable(attributes),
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

  /// Cible d'ouverture directe dans les éditeurs Design.
  final PlanDesignTarget? designTarget;

  /// Vrai si le nœud est un regroupement synthétique (ex. « Non rattachés »).
  final bool isVirtual;

  /// Enfants imbriqués à l'intérieur de cette poupée russe.
  final List<PlanNode> children;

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
  c4Flow('Flux C4');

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

  /// Vrai si le flux est asynchrone (tracé pointillé).
  final bool isAsync;

  /// Vrai si la relation DDD est symétrique (Partnership, Shared Kernel…).
  final bool isSymmetric;

  /// Criticité opérationnelle.
  final ContextDependencyCriticality criticality;

  /// Description complète pour l'inspecteur.
  final String description;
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

/// Graphe hiérarchique complet prêt à être rendu par `PlanNestedCanvas`.
@immutable
class ArchitecturePlanGraph {
  /// Construit le graphe et indexe ses nœuds et relations parent-enfant.
  ArchitecturePlanGraph({
    required this.root,
    List<PlanEdge> edges = const <PlanEdge>[],
    List<PlanFlowOverlay> flows = const <PlanFlowOverlay>[],
  }) : edges = List<PlanEdge>.unmodifiable(edges),
       flows = List<PlanFlowOverlay>.unmodifiable(flows) {
    final nodes = <String, PlanNode>{};
    final parents = <String, String>{};
    void index(PlanNode node, String? parentId) {
      nodes[node.id] = node;
      if (parentId != null) {
        parents[node.id] = parentId;
      }
      for (final child in node.children) {
        index(child, node.id);
      }
    }

    index(root, null);
    _nodeIndex = Map<String, PlanNode>.unmodifiable(nodes);
    _parentIndex = Map<String, String>.unmodifiable(parents);
  }

  /// Nœud racine (`Entreprise`).
  final PlanNode root;

  /// Liaisons DDD, dépendances et flux C4 entre nœuds du plan.
  final List<PlanEdge> edges;

  /// Calques de parcours transverses (Sagas & Use Cases).
  final List<PlanFlowOverlay> flows;

  late final Map<String, PlanNode> _nodeIndex;
  late final Map<String, String> _parentIndex;

  /// Recherche un nœud par son [id].
  PlanNode? nodeById(String? id) {
    if (id == null) return null;
    return _nodeIndex[id];
  }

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
