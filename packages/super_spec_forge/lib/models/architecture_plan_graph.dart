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
    this.systemKind,
    this.c4ContainerKind,
    List<String> badges = const <String>[],
    List<String> attributes = const <String>[],
    this.domainId,
    this.boundedContextId,
    this.serviceId,
    this.designTarget,
    this.isVirtual = false,
    this.isUnlinked = false,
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

  /// Cible d'ouverture directe dans les éditeurs Design.
  final PlanDesignTarget? designTarget;

  /// Vrai si le nœud est un regroupement synthétique (ex. « Non rattachés »).
  final bool isVirtual;

  /// Vrai si l'élément est orphelin / non rattaché (capability sans BC, BC sans
  /// applicatif, applicatif interne sans BC, conteneur C4 interne sans BC…).
  final bool isUnlinked;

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
/// d'un même filtre, logique ET entre filtres distincts). Un ensemble vide
/// signifie « Tous » (aucune restriction sur ce critère).
@immutable
class ArchitecturePlanFilter {
  /// Crée un état de filtres pour le Plan d'architecture.
  const ArchitecturePlanFilter({
    this.searchQuery = '',
    this.domainIds = const <String>{},
    this.boundedContextIds = const <String>{},
    this.strategicTypes = const <CapabilityStrategicType>{},
    this.ownerTeams = const <String>{},
    this.maturities = const <CapabilityMaturity>{},
    this.relationTypes = const <DddRelationType>{},
    this.dependencyModes = const <ContextDependencyMode>{},
    this.criticalities = const <ContextDependencyCriticality>{},
    this.systemKinds = const <DomainSystemKind>{},
    this.c4ContainerKinds = const <C4ContainerKind>{},
    this.nodeKinds = const <PlanNodeKind>{},
    this.unlinkedOnly = false,
  });

  /// État sans aucun filtre actif.
  static const ArchitecturePlanFilter empty = ArchitecturePlanFilter();

  /// Requête de recherche libre (nom, code, équipe, technologie, description).
  final String searchQuery;

  /// Identifiants des domaines applicatifs filtrés (vide = tous).
  final Set<String> domainIds;

  /// Identifiants des Bounded Contexts filtrés (vide = tous).
  final Set<String> boundedContextIds;

  /// Classifications stratégiques DDD (`Core`, `Supporting`, `Generic`).
  final Set<CapabilityStrategicType> strategicTypes;

  /// Équipes responsables (`ownerTeam`).
  final Set<String> ownerTeams;

  /// Maturités / cycles de vie (`Cible`, `Existante`, `En évolution`, `À décommissionner`).
  final Set<CapabilityMaturity> maturities;

  /// Patterns stratégiques DDD de relation (`OHS/PL`, `ACL`, `CS`, `SK`…).
  final Set<DddRelationType> relationTypes;

  /// Modes d'échange techniques (`API Synchrone`, `Événement Asynchrone`, `DB`…).
  final Set<ContextDependencyMode> dependencyModes;

  /// Criticités opérationnelles des relations ou dépendances.
  final Set<ContextDependencyCriticality> criticalities;

  /// Catégories d'urbanisme d'applicatifs (`Front Web`, `BFF`, `Microservice`…).
  final Set<DomainSystemKind> systemKinds;

  /// Catégories techniques de conteneurs C4 (`Web`, `API`, `DB`, `Broker`…).
  final Set<C4ContainerKind> c4ContainerKinds;

  /// Natures de boîtes du Plan (`Capability`, `Bounded Context`, `Application`, `Agrégat`…).
  final Set<PlanNodeKind> nodeKinds;

  /// N'affiche que les éléments non rattachés / orphelins.
  final bool unlinkedOnly;

  /// Vrai si une recherche textuelle non vide est saisie.
  bool get hasSearch => searchQuery.trim().isNotEmpty;

  /// Vrai si au moins un filtre portant sur les liaisons (relations/flux) est actif.
  bool get hasEdgeFilter =>
      relationTypes.isNotEmpty ||
      dependencyModes.isNotEmpty ||
      criticalities.isNotEmpty;

  /// Nombre de sélections actives dans les filtres avancés (2e ligne « Plus de filtres »).
  int get advancedActiveCount =>
      maturities.length +
      relationTypes.length +
      dependencyModes.length +
      criticalities.length +
      systemKinds.length +
      c4ContainerKinds.length +
      nodeKinds.length +
      (unlinkedOnly ? 1 : 0);

  /// Vrai si au moins un filtre avancé est actif.
  bool get hasAdvancedFilter => advancedActiveCount > 0;

  /// Nombre total de sélections de filtres actives (principaux + avancés).
  int get activeCount =>
      (hasSearch ? 1 : 0) +
      domainIds.where((id) => id.isNotEmpty).length +
      boundedContextIds.where((id) => id.isNotEmpty).length +
      strategicTypes.length +
      ownerTeams.where((t) => t.trim().isNotEmpty).length +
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
              (validDomainIds.isEmpty || validDomainIds.contains(bc.domainId)),
        ))
          id,
    };
    final teamsByFold = <String, String>{
      for (final t in availableOwnerTeams(catalog)) t.toLowerCase(): t,
    };
    final validTeams = <String>{
      for (final t in ownerTeams)
        if (teamsByFold.containsKey(t.trim().toLowerCase()))
          teamsByFold[t.trim().toLowerCase()]!,
    };
    if (setEquals(validDomainIds, domainIds) &&
        setEquals(validBcIds, boundedContextIds) &&
        setEquals(validTeams, ownerTeams)) {
      return this;
    }
    return copyWith(
      domainIds: validDomainIds,
      boundedContextIds: validBcIds,
      ownerTeams: validTeams,
    );
  }

  /// Retourne une copie modifiée de l'état des filtres.
  ArchitecturePlanFilter copyWith({
    String? searchQuery,
    Set<String>? domainIds,
    Set<String>? boundedContextIds,
    Set<CapabilityStrategicType>? strategicTypes,
    Set<String>? ownerTeams,
    Set<CapabilityMaturity>? maturities,
    Set<DddRelationType>? relationTypes,
    Set<ContextDependencyMode>? dependencyModes,
    Set<ContextDependencyCriticality>? criticalities,
    Set<DomainSystemKind>? systemKinds,
    Set<C4ContainerKind>? c4ContainerKinds,
    Set<PlanNodeKind>? nodeKinds,
    bool? unlinkedOnly,
  }) => ArchitecturePlanFilter(
    searchQuery: searchQuery ?? this.searchQuery,
    domainIds: domainIds != null
        ? Set<String>.unmodifiable(domainIds)
        : this.domainIds,
    boundedContextIds: boundedContextIds != null
        ? Set<String>.unmodifiable(boundedContextIds)
        : this.boundedContextIds,
    strategicTypes: strategicTypes != null
        ? Set<CapabilityStrategicType>.unmodifiable(strategicTypes)
        : this.strategicTypes,
    ownerTeams: ownerTeams != null
        ? Set<String>.unmodifiable(ownerTeams)
        : this.ownerTeams,
    maturities: maturities != null
        ? Set<CapabilityMaturity>.unmodifiable(maturities)
        : this.maturities,
    relationTypes: relationTypes != null
        ? Set<DddRelationType>.unmodifiable(relationTypes)
        : this.relationTypes,
    dependencyModes: dependencyModes != null
        ? Set<ContextDependencyMode>.unmodifiable(dependencyModes)
        : this.dependencyModes,
    criticalities: criticalities != null
        ? Set<ContextDependencyCriticality>.unmodifiable(criticalities)
        : this.criticalities,
    systemKinds: systemKinds != null
        ? Set<DomainSystemKind>.unmodifiable(systemKinds)
        : this.systemKinds,
    c4ContainerKinds: c4ContainerKinds != null
        ? Set<C4ContainerKind>.unmodifiable(c4ContainerKinds)
        : this.c4ContainerKinds,
    nodeKinds: nodeKinds != null
        ? Set<PlanNodeKind>.unmodifiable(nodeKinds)
        : this.nodeKinds,
    unlinkedOnly: unlinkedOnly ?? this.unlinkedOnly,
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
      if (strategicTypes.isNotEmpty)
        'strategicTypes': sortedEnumNames(strategicTypes),
      if (ownerTeams.isNotEmpty) 'ownerTeams': sortedStrings(ownerTeams),
      if (maturities.isNotEmpty) 'maturities': sortedEnumNames(maturities),
      if (relationTypes.isNotEmpty)
        'relationTypes': sortedEnumNames(relationTypes),
      if (dependencyModes.isNotEmpty)
        'dependencyModes': sortedEnumNames(dependencyModes),
      if (criticalities.isNotEmpty)
        'criticalities': sortedEnumNames(criticalities),
      if (systemKinds.isNotEmpty) 'systemKinds': sortedEnumNames(systemKinds),
      if (c4ContainerKinds.isNotEmpty)
        'c4ContainerKinds': sortedEnumNames(c4ContainerKinds),
      if (nodeKinds.isNotEmpty) 'nodeKinds': sortedEnumNames(nodeKinds),
      if (unlinkedOnly) 'unlinkedOnly': true,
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

    return ArchitecturePlanFilter(
      searchQuery: (raw['searchQuery'] as String?) ?? '',
      domainIds: parseStrings(raw['domainIds']),
      boundedContextIds: parseStrings(raw['boundedContextIds']),
      strategicTypes: parseEnums(
        raw['strategicTypes'],
        CapabilityStrategicType.values,
      ),
      ownerTeams: parseStrings(raw['ownerTeams']),
      maturities: parseEnums(raw['maturities'], CapabilityMaturity.values),
      relationTypes: parseEnums(raw['relationTypes'], DddRelationType.values),
      dependencyModes: parseEnums(
        raw['dependencyModes'],
        ContextDependencyMode.values,
      ),
      criticalities: parseEnums(
        raw['criticalities'],
        ContextDependencyCriticality.values,
      ),
      systemKinds: parseEnums(raw['systemKinds'], DomainSystemKind.values),
      c4ContainerKinds: parseEnums(
        raw['c4ContainerKinds'],
        C4ContainerKind.values,
      ),
      nodeKinds: parseEnums(raw['nodeKinds'], PlanNodeKind.values),
      unlinkedOnly: raw['unlinkedOnly'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArchitecturePlanFilter &&
          other.searchQuery == searchQuery &&
          setEquals(other.domainIds, domainIds) &&
          setEquals(other.boundedContextIds, boundedContextIds) &&
          setEquals(other.strategicTypes, strategicTypes) &&
          setEquals(other.ownerTeams, ownerTeams) &&
          setEquals(other.maturities, maturities) &&
          setEquals(other.relationTypes, relationTypes) &&
          setEquals(other.dependencyModes, dependencyModes) &&
          setEquals(other.criticalities, criticalities) &&
          setEquals(other.systemKinds, systemKinds) &&
          setEquals(other.c4ContainerKinds, c4ContainerKinds) &&
          setEquals(other.nodeKinds, nodeKinds) &&
          other.unlinkedOnly == unlinkedOnly;

  @override
  int get hashCode => Object.hash(
    searchQuery,
    Object.hashAllUnordered(domainIds),
    Object.hashAllUnordered(boundedContextIds),
    Object.hashAllUnordered(strategicTypes),
    Object.hashAllUnordered(ownerTeams),
    Object.hashAllUnordered(maturities),
    Object.hashAllUnordered(relationTypes),
    Object.hashAllUnordered(dependencyModes),
    Object.hashAllUnordered(criticalities),
    Object.hashAllUnordered(systemKinds),
    Object.hashAllUnordered(c4ContainerKinds),
    Object.hashAllUnordered(nodeKinds),
    unlinkedOnly,
  );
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
    this.activeFlowId,
    this.focusNodeId,
    this.showEdges = true,
    this.hideEmptyContainers = false,
    this.inspectorVisible = true,
    this.zoomScale = 1.0,
    this.isDefault = false,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt?.toUtc();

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
    final normFlow = _normalizeOptId(activeFlowId);
    final normFocus = _normalizeOptId(focusNodeId);
    return <String, Object?>{
      'id': id,
      'name': name,
      if (description.trim().isNotEmpty) 'description': description.trim(),
      'groupingMode': groupingMode.name,
      'zoomDepth': zoomDepth.name,
      if (filterJson.isNotEmpty) 'filters': filterJson,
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
