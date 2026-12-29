/// Modèles immuables d'un bundle JSON d'audit de reverse engineering
/// (`index.json`, `bounded-contexts/*.json`, `bdd/*.json`) et du plan
/// d'import éditable vers un projet SuperSpecForge ([ReverseSpecBundle],
/// [ReverseSpecImportPlan], [ReverseSpecImportOptions]).
library;

import 'package:flutter/foundation.dart';

import 'business_object_spec.dart';
import 'reverse_design_backend_bundle.dart';
import 'spec_cahier_des_charges.dart';

/// Métadonnées d'audit extraites de `index.json` (ou d'un export v1).
@immutable
class ReverseSpecAuditMeta {
  /// Construit les métadonnées d'audit.
  ReverseSpecAuditMeta({
    this.repository = '',
    this.revision = '',
    this.outputDirectory = 'reverse-spec',
    this.status = 'partial',
    this.executionMode = 'multiAgent',
    this.summary = '',
    this.generatedAt = '',
    List<String> nextSteps = const <String>[],
  }) : nextSteps = List<String>.unmodifiable(nextSteps);

  /// Dépôt audité.
  final String repository;

  /// Révision / branche inspectée.
  final String revision;

  /// Dossier de sortie des fichiers JSON.
  final String outputDirectory;

  /// Statut global (`complete`, `partial`, `blocked`).
  final String status;

  /// Mode d'exécution (`multiAgent`, `sequential`).
  final String executionMode;

  /// Synthèse métier produite par l'audit.
  final String summary;

  /// Date de l'audit (ISO 8601), si connue.
  final String generatedAt;

  /// Prochaines étapes recommandées.
  final List<String> nextSteps;

  /// Désérialise depuis le bloc `audit` d'un fichier JSON d'audit.
  factory ReverseSpecAuditMeta.fromJson(Object? raw, {String generatedAt = ''}) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    return ReverseSpecAuditMeta(
      repository: _str(map['repository']),
      revision: _str(map['revision']),
      outputDirectory: _str(map['outputDirectory']).isEmpty
          ? 'reverse-spec'
          : _str(map['outputDirectory']),
      status: _str(map['status']).isEmpty ? 'partial' : _str(map['status']),
      executionMode: _str(map['executionMode']).isEmpty
          ? 'multiAgent'
          : _str(map['executionMode']),
      summary: _str(map['summary']),
      generatedAt: generatedAt,
      nextSteps: _strList(map['nextSteps']),
    );
  }
}

/// Entrée de domaine organisationnel issue de l'audit.
@immutable
class ReverseSpecDomain {
  /// Construit un domaine audité.
  const ReverseSpecDomain({
    required this.id,
    required this.name,
    this.description = '',
  });

  /// Identifiant stable (`dom-...`).
  final String id;

  /// Nom du domaine.
  final String name;

  /// Description synthétique.
  final String description;

  /// Désérialise depuis JSON.
  factory ReverseSpecDomain.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecDomain(
      id: _str(map['id']).isEmpty ? 'dom_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Domaine' : name,
      description: _str(map['description']),
    );
  }
}

/// Preuve source traçable issue de l'audit (`evidence[]`).
@immutable
class ReverseSpecEvidence {
  /// Construit une preuve source.
  const ReverseSpecEvidence({
    required this.id,
    required this.path,
    this.symbol = '',
    this.startLine = 0,
    this.endLine = 0,
    this.kind = 'implementation',
    this.summary = '',
  });

  /// Identifiant (`ev-...`).
  final String id;

  /// Chemin relatif au dépôt.
  final String path;

  /// Symbole (classe, méthode, fonction) si connu.
  final String symbol;

  /// Ligne de début.
  final int startLine;

  /// Ligne de fin.
  final int endLine;

  /// Nature (`implementation`, `test`, `documentation`, `configuration`).
  final String kind;

  /// Résumé court de ce que prouve ce passage.
  final String summary;

  /// Format concis `path:start-end (symbol)` adapté aux badges et Markdown.
  String get compactRef {
    final linePart = startLine > 0
        ? (endLine >= startLine && endLine != startLine
              ? ':$startLine-$endLine'
              : ':$startLine')
        : '';
    final symPart = symbol.isNotEmpty ? ' ($symbol)' : '';
    return '$path$linePart$symPart';
  }

  /// Désérialise depuis JSON.
  factory ReverseSpecEvidence.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final path = _str(map['path']);
    final id = _str(map['id']).isEmpty
        ? 'ev_${path.hashCode.abs()}'
        : _str(map['id']);
    return ReverseSpecEvidence(
      id: id,
      path: path,
      symbol: _str(map['symbol']),
      startLine: map['startLine'] is num ? (map['startLine'] as num).toInt() : 0,
      endLine: map['endLine'] is num ? (map['endLine'] as num).toInt() : 0,
      kind: _str(map['kind']).isEmpty ? 'implementation' : _str(map['kind']),
      summary: _str(map['summary']),
    );
  }
}

/// Zone de couverture d'audit (`coverage[]`).
@immutable
class ReverseSpecCoverageEntry {
  /// Construit une entrée de couverture.
  const ReverseSpecCoverageEntry({
    required this.path,
    required this.status,
    this.reason = '',
    this.boundedContextId = '',
  });

  /// Chemin ou zone inspectée/exclue.
  final String path;

  /// Statut (`inspected`, `partial`, `notInspected`, `excluded`).
  final String status;

  /// Raison ou commentaire.
  final String reason;

  /// Bounded Context associé (optionnel).
  final String boundedContextId;

  /// Normalise les variantes de statut de couverture vers le jeu canonique.
  static String normalizeStatus(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'inspected';
    final lower = trimmed.toLowerCase();
    if (lower == 'partiallyinspected' || lower == 'partially_inspected') {
      return 'partial';
    }
    if (lower == 'not_inspected' || lower == 'notinspected') {
      return 'notInspected';
    }
    return trimmed;
  }

  /// Désérialise depuis JSON.
  factory ReverseSpecCoverageEntry.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    return ReverseSpecCoverageEntry(
      path: _str(map['path']),
      status: normalizeStatus(_str(map['status'])),
      reason: _str(map['reason']),
      boundedContextId: _str(map['boundedContextId']),
    );
  }
}

/// API synchrone exposée par un Bounded Context (`boundedContexts[].exposedApis[]`).
@immutable
class ReverseSpecExposedApi {
  /// Construit une API exposée.
  ReverseSpecExposedApi({
    required this.id,
    required this.name,
    this.protocol = 'REST',
    this.endpoint = '',
    this.systemId = '',
    this.description = '',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`api-...`).
  final String id;

  /// Nom lisible.
  final String name;

  /// Protocole (`REST`, `GraphQL`, `http`, `cli_command`…).
  final String protocol;

  /// Endpoint ou commande.
  final String endpoint;

  /// Système exposant l'API.
  final String systemId;

  /// Description éventuelle.
  final String description;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecExposedApi.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    final endpoint = _str(map['endpoint']).isNotEmpty
        ? _str(map['endpoint'])
        : _str(map['path']);
    return ReverseSpecExposedApi(
      id: _str(map['id']).isEmpty
          ? 'api_${(name + endpoint).hashCode.abs()}'
          : _str(map['id']),
      name: name.isEmpty ? (endpoint.isEmpty ? 'API' : endpoint) : name,
      protocol: _str(map['protocol']).isNotEmpty
          ? _str(map['protocol'])
          : (_str(map['kind']).isEmpty ? 'REST' : _str(map['kind'])),
      endpoint: endpoint,
      systemId: _str(map['systemId']),
      description: _str(map['description']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Relation stratégique DDD inter-contextes (`contextMapRelations[]`).
@immutable
class ReverseSpecContextMapRelation {
  /// Construit une relation Context Map DDD.
  ReverseSpecContextMapRelation({
    required this.id,
    required this.upstreamContextId,
    required this.downstreamContextId,
    required this.relationType,
    this.dependencyMode = '',
    List<String> consumedApiIds = const <String>[],
    List<String> consumedEventIds = const <String>[],
    this.description = '',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : consumedApiIds = List<String>.unmodifiable(consumedApiIds),
       consumedEventIds = List<String>.unmodifiable(consumedEventIds),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`rel-...`).
  final String id;

  /// Bounded Context fournisseur (Upstream).
  final String upstreamContextId;

  /// Bounded Context consommateur (Downstream).
  final String downstreamContextId;

  /// Pattern DDD (`customerSupplier`, `antiCorruptionLayer`, `sharedKernel`…).
  final String relationType;

  /// Mode d'intégration (`syncApi`, `asyncEvent`, `sharedDatabase`…).
  final String dependencyMode;

  /// APIs consommées.
  final List<String> consumedApiIds;

  /// Événements consommés.
  final List<String> consumedEventIds;

  /// Description de la relation.
  final String description;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecContextMapRelation.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final up = _str(map['upstreamContextId']);
    final down = _str(map['downstreamContextId']);
    return ReverseSpecContextMapRelation(
      id: _str(map['id']).isEmpty
          ? 'rel_${(up + down).hashCode.abs()}'
          : _str(map['id']),
      upstreamContextId: up,
      downstreamContextId: down,
      relationType: _str(map['relationType']).isEmpty
          ? 'customerSupplier'
          : _str(map['relationType']),
      dependencyMode: _str(map['dependencyMode']),
      consumedApiIds: _strList(map['consumedApiIds']),
      consumedEventIds: _strList(map['consumedEventIds']),
      description: _str(map['description']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Dépendance technique inter-contextes ou externe (`dependencies[]`).
@immutable
class ReverseSpecDependency {
  /// Construit une dépendance technique.
  ReverseSpecDependency({
    required this.id,
    this.sourceContextId = '',
    this.sourceSystemId = '',
    this.targetContextId = '',
    this.targetSystemId = '',
    this.mode = 'syncApi',
    this.protocol = '',
    this.criticality = 'high',
    this.contractOrEvent = '',
    this.description = '',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`dep-...`).
  final String id;

  /// Contexte source.
  final String sourceContextId;

  /// Système source.
  final String sourceSystemId;

  /// Contexte cible (peut être vide pour un système externe).
  final String targetContextId;

  /// Système cible.
  final String targetSystemId;

  /// Mode (`syncApi`, `asyncEvent`, `sharedDatabase`, `batchFile`, `librarySdk`).
  final String mode;

  /// Protocole (`HTTPS / REST`, `MySQL`, `AMQP`…).
  final String protocol;

  /// Criticité (`critical`, `high`, `medium`, `low`).
  final String criticality;

  /// Contrat ou événement échangé.
  final String contractOrEvent;

  /// Description.
  final String description;

  /// Certitude.
  final String assessment;

  /// Preuves source.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecDependency.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final s = _str(map['sourceContextId']) + _str(map['sourceSystemId']);
    final t = _str(map['targetContextId']) + _str(map['targetSystemId']);
    return ReverseSpecDependency(
      id: _str(map['id']).isEmpty
          ? 'dep_${(s + t).hashCode.abs()}'
          : _str(map['id']),
      sourceContextId: _str(map['sourceContextId']),
      sourceSystemId: _str(map['sourceSystemId']),
      targetContextId: _str(map['targetContextId']),
      targetSystemId: _str(map['targetSystemId']),
      mode: _str(map['mode']).isEmpty ? 'syncApi' : _str(map['mode']),
      protocol: _str(map['protocol']),
      criticality: _str(map['criticality']).isEmpty
          ? 'high'
          : _str(map['criticality']),
      contractOrEvent: _str(map['contractOrEvent']),
      description: _str(map['description']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Référence inter-contextes consignée dans un fichier de contexte (`crossContextReferences[]`).
@immutable
class ReverseSpecCrossContextRef {
  /// Construit une référence inter-contextes.
  ReverseSpecCrossContextRef({
    required this.targetBoundedContextId,
    this.relationshipType = '',
    this.direction = '',
    this.description = '',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Contexte voisin référencé.
  final String targetBoundedContextId;

  /// Type de lien (`customerSupplier`, `sharedDatabase`, etc.).
  final String relationshipType;

  /// Direction éventuelle (`upstream`, `downstream`, `outbound`, `inbound`).
  final String direction;

  /// Description synthétique.
  final String description;

  /// Certitude.
  final String assessment;

  /// Preuves source.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON (tolère `relationshipType` ou `relationship`).
  factory ReverseSpecCrossContextRef.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    return ReverseSpecCrossContextRef(
      targetBoundedContextId: _str(map['targetBoundedContextId']).isNotEmpty
          ? _str(map['targetBoundedContextId'])
          : _str(map['boundedContextId']),
      relationshipType: _str(map['relationshipType']).isNotEmpty
          ? _str(map['relationshipType'])
          : _str(map['relationship']),
      direction: _str(map['direction']),
      description: _str(map['description']).isNotEmpty
          ? _str(map['description'])
          : _str(map['integrationMechanism']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Acteur C4 extrait de `index.json -> c4Model.actors[]`.
@immutable
class ReverseSpecC4Actor {
  /// Construit un acteur C4.
  const ReverseSpecC4Actor({
    required this.id,
    required this.name,
    this.description = '',
    this.isExternal = true,
  });

  /// Identifiant (`actor-...`).
  final String id;

  /// Nom lisible.
  final String name;

  /// Description.
  final String description;

  /// Vrai si externe.
  final bool isExternal;

  /// Désérialise depuis JSON.
  factory ReverseSpecC4Actor.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecC4Actor(
      id: _str(map['id']).isEmpty
          ? 'actor_${name.hashCode.abs()}'
          : _str(map['id']),
      name: name.isEmpty ? 'Acteur' : name,
      description: _str(map['description']),
      isExternal: map['isExternal'] != false,
    );
  }
}

/// Conteneur C4 extrait de `index.json -> c4Model.containers[]`.
@immutable
class ReverseSpecC4Container {
  /// Construit un conteneur C4.
  ReverseSpecC4Container({
    required this.id,
    required this.name,
    this.technology = '',
    this.kind = 'apiService',
    this.boundedContextId = '',
    this.systemId = '',
    this.description = '',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`c4-...`).
  final String id;

  /// Nom du conteneur.
  final String name;

  /// Stack technique.
  final String technology;

  /// Kind C4 (`webApp`, `apiService`, `database`, `externalSystem`…).
  final String kind;

  /// Bounded Context associé.
  final String boundedContextId;

  /// Système associé.
  final String systemId;

  /// Description.
  final String description;

  /// Certitude.
  final String assessment;

  /// Preuves.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecC4Container.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecC4Container(
      id: _str(map['id']).isEmpty
          ? 'c4_${name.hashCode.abs()}'
          : _str(map['id']),
      name: name.isEmpty ? 'Conteneur' : name,
      technology: _str(map['technology']),
      kind: _str(map['kind']).isEmpty ? 'apiService' : _str(map['kind']),
      boundedContextId: _str(map['boundedContextId']),
      systemId: _str(map['systemId']),
      description: _str(map['description']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Relation C4 extraite de `index.json -> c4Model.relations[]`.
@immutable
class ReverseSpecC4Relation {
  /// Construit une relation C4.
  const ReverseSpecC4Relation({
    required this.id,
    required this.sourceId,
    required this.targetId,
    required this.label,
    this.technology = '',
    this.isAsync = false,
  });

  /// Identifiant (`c4rel-...`).
  final String id;

  /// Identifiant du nœud source.
  final String sourceId;

  /// Identifiant du nœud cible.
  final String targetId;

  /// Libellé de l'interaction.
  final String label;

  /// Protocole / technologie.
  final String technology;

  /// Asynchrone si `true`.
  final bool isAsync;

  /// Désérialise depuis JSON.
  factory ReverseSpecC4Relation.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final s = _str(map['sourceId']);
    final t = _str(map['targetId']);
    final label = _str(map['label']);
    return ReverseSpecC4Relation(
      id: _str(map['id']).isEmpty
          ? 'c4rel_${(s + t + label).hashCode.abs()}'
          : _str(map['id']),
      sourceId: s,
      targetId: t,
      label: label.isEmpty ? 'Interagit avec' : label,
      technology: _str(map['technology']),
      isAsync: map['isAsync'] == true,
    );
  }
}

/// Projection C4 complète issue de `index.json -> c4Model`.
@immutable
class ReverseSpecC4Model {
  /// Construit un modèle C4.
  ReverseSpecC4Model({
    List<ReverseSpecC4Actor> actors = const <ReverseSpecC4Actor>[],
    List<ReverseSpecC4Container> containers = const <ReverseSpecC4Container>[],
    List<ReverseSpecC4Relation> relations = const <ReverseSpecC4Relation>[],
  }) : actors = List<ReverseSpecC4Actor>.unmodifiable(actors),
       containers = List<ReverseSpecC4Container>.unmodifiable(containers),
       relations = List<ReverseSpecC4Relation>.unmodifiable(relations);

  /// Modèle C4 vide.
  static final ReverseSpecC4Model empty = ReverseSpecC4Model();

  /// Acteurs C4.
  final List<ReverseSpecC4Actor> actors;

  /// Conteneurs C4.
  final List<ReverseSpecC4Container> containers;

  /// Relations C4.
  final List<ReverseSpecC4Relation> relations;

  /// Vrai si aucune donnée C4 n'est présente.
  bool get isEmpty => actors.isEmpty && containers.isEmpty && relations.isEmpty;

  /// Désérialise depuis JSON.
  factory ReverseSpecC4Model.fromJson(Object? raw) {
    if (raw is! Map) return ReverseSpecC4Model.empty;
    return ReverseSpecC4Model(
      actors: _parseList(raw['actors'], ReverseSpecC4Actor.fromJson),
      containers: _parseList(
        raw['containers'],
        ReverseSpecC4Container.fromJson,
      ),
      relations: _parseList(raw['relations'], ReverseSpecC4Relation.fromJson),
    );
  }
}

/// Relation structurée sur un objet métier (`businessObjects[].relations[]`).
@immutable
class ReverseSpecObjectRelation {
  /// Construit une relation d'objet métier.
  const ReverseSpecObjectRelation({
    required this.targetObjectId,
    this.type = 'hasMany',
    this.description = '',
    this.attribute = '',
    this.name = '',
    this.cardinality = '',
    this.required = false,
  });

  /// Identifiant de l'objet cible (`obj-...`).
  final String targetObjectId;

  /// Type de relation (`belongsTo`, `hasMany`, `oneToOne`, `manyToMany`).
  final String type;

  /// Description métier.
  final String description;

  /// Attribut de l'objet source qui porte ce lien (ex. `billing`), si connu.
  final String attribute;

  /// Nom du lien côté source (ex. `client`), si connu.
  final String name;

  /// Cardinalité déclarée (`oneToOne`, `0:1`, `1:N`…) ; prioritaire sur [type].
  final String cardinality;

  /// Vrai si l'objet source ne peut exister sans ce lien.
  final bool required;

  /// Vrai si l'audit précise la cardinalité, par [cardinality] ou [type].
  bool get hasCardinality =>
      cardinality.trim().isNotEmpty || type.trim().isNotEmpty;

  /// Cardinalité vue de l'objet source. `belongsTo` et `N:1` ne désignent
  /// qu'une cible : ils équivalent à [BusinessRelationCardinality.oneToOne].
  BusinessRelationCardinality get resolvedCardinality {
    final raw = cardinality.trim().isNotEmpty ? cardinality : type;
    final norm = raw
        .toLowerCase()
        .replaceAll('..', ':')
        .replaceAll('*', 'n')
        .replaceAll(RegExp(r'[^a-z0-9:]+'), '');
    if (const {'n:m', 'm:n', 'n:n'}.contains(norm) ||
        norm.contains('manytomany')) {
      return BusinessRelationCardinality.manyToMany;
    }
    if (const {'0:1', '1:1', 'n:1', '1'}.contains(norm) ||
        const [
          'belongsto',
          'onetoone',
          'hasone',
          'manytoone',
          'zerotoone',
          'zeroorone',
        ].any(norm.contains)) {
      return BusinessRelationCardinality.oneToOne;
    }
    return BusinessRelationCardinality.oneToMany;
  }

  /// Vrai si le lien désigne plusieurs cibles.
  bool get isMany =>
      resolvedCardinality != BusinessRelationCardinality.oneToOne;
}

/// Objet technique Backend volontairement absent des objets métier Spec.
@immutable
class ReverseSpecObjectExclusion {
  /// Construit une exclusion justifiée.
  const ReverseSpecObjectExclusion({
    required this.technicalName,
    this.reason = '',
  });

  /// Désérialise depuis JSON.
  factory ReverseSpecObjectExclusion.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    return ReverseSpecObjectExclusion(
      technicalName: _str(map['technicalName']),
      reason: _str(map['reason']),
    );
  }

  /// Nom technique du modèle Backend écarté.
  final String technicalName;

  /// Justification métier de l'exclusion.
  final String reason;
}

/// Résumé d'un Bounded Context découvert dans l'audit.
@immutable
class ReverseSpecBoundedContext {
  /// Construit un Bounded Context audité.
  ReverseSpecBoundedContext({
    required this.id,
    required this.slug,
    required this.name,
    this.description = '',
    this.ownerTeam = '',
    this.strategicType = '',
    List<String> domainIds = const <String>[],
    List<String> systemIds = const <String>[],
    List<String> capabilityIds = const <String>[],
    List<ReverseSpecExposedApi> exposedApis = const <ReverseSpecExposedApi>[],
    List<String> publishedEventIds = const <String>[],
    this.contextFilePath = '',
    this.bddFilePath = '',
    this.status = 'partial',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : domainIds = List<String>.unmodifiable(domainIds),
       systemIds = List<String>.unmodifiable(systemIds),
       capabilityIds = List<String>.unmodifiable(capabilityIds),
       exposedApis = List<ReverseSpecExposedApi>.unmodifiable(exposedApis),
       publishedEventIds = List<String>.unmodifiable(publishedEventIds),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`bc-...`).
  final String id;

  /// Slug déterministe utilisé pour les noms de fichiers.
  final String slug;

  /// Nom lisible du Bounded Context.
  final String name;

  /// Description de la frontière métier.
  final String description;

  /// Équipe propriétaire prouvée (optionnel).
  final String ownerTeam;

  /// Classification stratégique (`core`, `supporting`, `generic` ou vide).
  final String strategicType;

  /// Domaines organisationnels rattachés.
  final List<String> domainIds;

  /// Systèmes / applicatifs rattachés.
  final List<String> systemIds;

  /// Capacités macro rattachées.
  final List<String> capabilityIds;

  /// APIs synchrones exposées.
  final List<ReverseSpecExposedApi> exposedApis;

  /// Événements publiés par ce contexte.
  final List<String> publishedEventIds;

  /// Chemin relatif du fichier détaillé `bounded-contexts/<slug>.json`.
  final String contextFilePath;

  /// Chemin relatif du fichier BDD `bdd/<slug>.bdd.json`.
  final String bddFilePath;

  /// Statut d'inspection du contexte.
  final String status;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecBoundedContext.fromJson(
    Object? raw, {
    String fallbackPath = '',
    String fallbackBddPath = '',
    String fallbackStatus = 'partial',
  }) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    final id = _str(map['id']).isEmpty
        ? 'bc_${name.hashCode.abs()}'
        : _str(map['id']);
    final rawSlug = _str(map['slug']);
    final slug = rawSlug.isNotEmpty ? rawSlug : _slugify(name.isEmpty ? id : name);
    return ReverseSpecBoundedContext(
      id: id,
      slug: slug,
      name: name.isEmpty ? id : name,
      description: _str(map['description']),
      ownerTeam: _str(map['ownerTeam']),
      strategicType: _str(map['strategicType']),
      domainIds: _strList(map['domainIds']),
      systemIds: _strList(map['systemIds']),
      capabilityIds: _strList(map['capabilityIds']),
      exposedApis: _parseList(
        map['exposedApis'],
        ReverseSpecExposedApi.fromJson,
      ),
      publishedEventIds: _strList(map['publishedEventIds']),
      contextFilePath: _str(map['contextFilePath']).isNotEmpty
          ? _str(map['contextFilePath'])
          : fallbackPath,
      bddFilePath: _str(map['bddFilePath']).isNotEmpty
          ? _str(map['bddFilePath'])
          : fallbackBddPath,
      status: _str(map['status']).isNotEmpty ? _str(map['status']) : fallbackStatus,
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Initiative détectée dans l'audit.
@immutable
class ReverseSpecInitiative {
  /// Construit une initiative auditée.
  ReverseSpecInitiative({
    required this.id,
    required this.name,
    this.description = '',
    List<String> domainIds = const <String>[],
  }) : domainIds = List<String>.unmodifiable(domainIds);

  /// Identifiant stable (`init-...`).
  final String id;

  /// Intitulé de l'initiative.
  final String name;

  /// Description produit.
  final String description;

  /// Domaines rattachés.
  final List<String> domainIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecInitiative.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecInitiative(
      id: _str(map['id']).isEmpty ? 'init_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Initiative' : name,
      description: _str(map['description']),
      domainIds: _strList(map['domainIds']),
    );
  }
}

/// Feature détectée dans l'audit d'un Bounded Context.
@immutable
class ReverseSpecFeature {
  /// Construit une feature auditée.
  ReverseSpecFeature({
    required this.id,
    required this.name,
    this.initiativeId = '',
    this.description = '',
    List<String> domainIds = const <String>[],
    List<String> personaIds = const <String>[],
    List<String> capabilityIds = const <String>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : domainIds = List<String>.unmodifiable(domainIds),
       personaIds = List<String>.unmodifiable(personaIds),
       capabilityIds = List<String>.unmodifiable(capabilityIds),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`feat-...`).
  final String id;

  /// Nom fonctionnel.
  final String name;

  /// Initiative parente éventuelle.
  final String initiativeId;

  /// Résultat utilisateur constaté.
  final String description;

  /// Domaines associés.
  final List<String> domainIds;

  /// Personas concernés.
  final List<String> personaIds;

  /// Capacités macro associées.
  final List<String> capabilityIds;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecFeature.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecFeature(
      id: _str(map['id']).isEmpty ? 'feat_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Feature' : name,
      initiativeId: _str(map['initiativeId']),
      description: _str(map['description']),
      domainIds: _strList(map['domainIds']),
      personaIds: _strList(map['personaIds']),
      capabilityIds: _strList(map['capabilityIds']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Persona identifié dans l'audit.
@immutable
class ReverseSpecPersona {
  /// Construit un persona audité.
  ReverseSpecPersona({
    required this.id,
    required this.name,
    this.description = '',
    List<String> roleIds = const <String>[],
    List<String> goals = const <String>[],
    List<String> painPoints = const <String>[],
    this.assessment = 'inferred',
    List<String> evidenceIds = const <String>[],
  }) : roleIds = List<String>.unmodifiable(roleIds),
       goals = List<String>.unmodifiable(goals),
       painPoints = List<String>.unmodifiable(painPoints),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`persona-...`).
  final String id;

  /// Nom du persona.
  final String name;

  /// Responsabilités constatées.
  final String description;

  /// Rôles d'habilitation associés.
  final List<String> roleIds;

  /// Objectifs prouvés.
  final List<String> goals;

  /// Difficultés constatées.
  final List<String> painPoints;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecPersona.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecPersona(
      id: _str(map['id']).isEmpty
          ? 'persona_${name.hashCode.abs()}'
          : _str(map['id']),
      name: name.isEmpty ? 'Acteur' : name,
      description: _str(map['description']),
      roleIds: _strList(map['roleIds']),
      goals: _strList(map['goals']),
      painPoints: _strList(map['painPoints']),
      assessment: _str(map['assessment']).isEmpty
          ? 'inferred'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Rôle d'habilitation identifié dans l'audit.
@immutable
class ReverseSpecRole {
  /// Construit un rôle audité.
  ReverseSpecRole({
    required this.id,
    required this.name,
    this.description = '',
    List<String> permissions = const <String>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : permissions = List<String>.unmodifiable(permissions),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`role-...`).
  final String id;

  /// Libellé du rôle.
  final String name;

  /// Périmètre d'habilitation.
  final String description;

  /// Permissions observées.
  final List<String> permissions;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecRole.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecRole(
      id: _str(map['id']).isEmpty ? 'role_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Rôle' : name,
      description: _str(map['description']),
      permissions: _strList(map['permissions']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Business Capability macro (couche Strategy ArchiMate, L1/L2) identifiée dans `index.json`.
@immutable
class ReverseSpecCapability {
  /// Construit une Business Capability auditée.
  ReverseSpecCapability({
    required this.id,
    required this.name,
    this.code = '',
    this.description = '',
    this.parentCapabilityId,
    this.strategicType = '',
    this.ownerTeam = '',
    List<String> domainIds = const <String>[],
    List<String> boundedContextIds = const <String>[],
    this.assessment = 'inferred',
    List<String> evidenceIds = const <String>[],
  }) : domainIds = List<String>.unmodifiable(domainIds),
       boundedContextIds = List<String>.unmodifiable(boundedContextIds),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`cap-...`).
  final String id;

  /// Code canonique optionnel en kebab-case.
  final String code;

  /// Nom nominal de la Business Capability (sans verbe d'action ni nom d'app).
  final String name;

  /// Description métier.
  final String description;

  /// Identifiant de la Business Capability parente L1 (null pour une L1).
  final String? parentCapabilityId;

  /// Classification stratégique DDD (`core`, `supporting`, `generic` ou vide).
  final String strategicType;

  /// Équipe propriétaire si prouvée (vide si non renseignée).
  final String ownerTeam;

  /// Domaines rattachés.
  final List<String> domainIds;

  /// Bounded Contexts rattachés.
  final List<String> boundedContextIds;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecCapability.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    final rawParent = _str(map['parentCapabilityId']);
    return ReverseSpecCapability(
      id: _str(map['id']).isEmpty ? 'cap_${name.hashCode.abs()}' : _str(map['id']),
      code: _str(map['code']),
      name: name.isEmpty ? 'Business Capability' : name,
      description: _str(map['description']),
      parentCapabilityId: rawParent.isEmpty ? null : rawParent,
      strategicType: _str(map['strategicType']),
      ownerTeam: _str(map['ownerTeam']),
      domainIds: _strList(map['domainIds']),
      boundedContextIds: _strList(map['boundedContextIds']),
      assessment: _str(map['assessment']).isEmpty
          ? 'inferred'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Sous-fonction applicative (ArchiMate Application Function L2) portée par un applicatif.
@immutable
class ReverseSpecApplicationSubFunction {
  /// Construit une sous-fonction applicative auditée.
  ReverseSpecApplicationSubFunction({
    required this.id,
    required this.name,
    this.code = '',
    this.description = '',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`appfn-...`).
  final String id;

  /// Code kebab-case optionnel.
  final String code;

  /// Libellé de la sous-fonction applicative.
  final String name;

  /// Description technique / fonctionnelle observée dans le code.
  final String description;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecApplicationSubFunction.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecApplicationSubFunction(
      id: _str(map['id']).isEmpty
          ? 'appfn_sub_${name.hashCode.abs()}'
          : _str(map['id']),
      code: _str(map['code']),
      name: name.isEmpty ? 'Sous-fonction applicative' : name,
      description: _str(map['description']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Fonction applicative (ArchiMate Application Function L1) portée par un
/// `Application Component` (`systemId`) et réalisant une ou plusieurs Business Capabilities.
@immutable
class ReverseSpecApplicationFunction {
  /// Construit une fonction applicative auditée.
  ReverseSpecApplicationFunction({
    required this.id,
    required this.name,
    this.code = '',
    this.description = '',
    this.systemId = '',
    this.parentFunctionId,
    List<String> realizedCapabilityIds = const <String>[],
    List<ReverseSpecApplicationSubFunction> subFunctions =
        const <ReverseSpecApplicationSubFunction>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : realizedCapabilityIds = List<String>.unmodifiable(realizedCapabilityIds),
       subFunctions = List<ReverseSpecApplicationSubFunction>.unmodifiable(
         subFunctions,
       ),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`appfn-...`).
  final String id;

  /// Code kebab-case optionnel.
  final String code;

  /// Nom de la fonction applicative.
  final String name;

  /// Description fonctionnelle / technique dans l'applicatif.
  final String description;

  /// Identifiant de l'applicatif porteur (`sys-...`).
  final String systemId;

  /// Identifiant optionnel d'une fonction applicative parente (L1) si déclarée à plat.
  final String? parentFunctionId;

  /// Identifiants des Business Capabilities réalisées (relation ArchiMate Realization).
  final List<String> realizedCapabilityIds;

  /// Sous-fonctions applicatives imbriquées (L2).
  final List<ReverseSpecApplicationSubFunction> subFunctions;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecApplicationFunction.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    final rawParent = _str(map['parentFunctionId']);
    final realized = <String>[
      ..._strList(map['realizedCapabilityIds']),
      if (_str(map['capabilityId']).isNotEmpty) _str(map['capabilityId']),
    ];
    return ReverseSpecApplicationFunction(
      id: _str(map['id']).isEmpty
          ? 'appfn_${name.hashCode.abs()}'
          : _str(map['id']),
      code: _str(map['code']),
      name: name.isEmpty ? 'Fonction applicative' : name,
      description: _str(map['description']),
      systemId: _str(map['systemId']),
      parentFunctionId: rawParent.isEmpty ? null : rawParent,
      realizedCapabilityIds: realized,
      subFunctions: _parseList(
        map['subFunctions'],
        ReverseSpecApplicationSubFunction.fromJson,
      ),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Lit le détail d'un attribut d'audit, ou `null` s'il est inexploitable.
///
/// Une contrainte invalide ne fait perdre que les contraintes.
BusinessAttribute? _parseAttributeDetail(Map<Object?, Object?> raw) {
  Map<String, Object?> normalize(Map<Object?, Object?> source) {
    final map = <String, Object?>{
      for (final entry in source.entries) '${entry.key}': entry.value,
    };
    String firstOf(List<String> keys) =>
        keys.map((k) => _str(map[k])).where((v) => v.isNotEmpty).firstOrNull ??
        '';
    final reference = firstOf(const [
      'referenceObjectId',
      'referenceObject',
      'targetObjectId',
    ]);
    final valueObject = firstOf(const ['valueObjectId', 'valueObject']);
    final enumValues = map['enumValues'] is List
        ? map['enumValues'] as List
        : const <Object?>[];
    final children = [
      if (map['children'] is List)
        for (final child in map['children'] as List)
          if (child is Map &&
              BusinessAttribute.isValidDslIdentifier(_str(child['name'])))
            normalize(child),
    ];
    final schema = <String, Object?>{
      if (map['schemaConstraints'] is Map)
        for (final entry in (map['schemaConstraints'] as Map).entries)
          '${entry.key}': entry.value,
      if (map['examples'] is List) 'examples': map['examples'],
      if (map['x-mask'] is String) 'x-mask': map['x-mask'],
    };
    return <String, Object?>{
      ...map,
      'type': _str(map['type']).isNotEmpty
          ? map['type']
          : (reference.isNotEmpty
                ? 'reference'
                : (valueObject.isNotEmpty
                      ? 'vo'
                      : (children.isNotEmpty
                            ? 'object'
                            : (enumValues.isNotEmpty ? 'enum' : 'string')))),
      'referenceObjectId': reference,
      'valueObjectId': valueObject,
      'enumValues': [for (final value in enumValues) '$value'],
      'description': firstOf(const ['description', 'title']),
      'schemaConstraints': schema,
      'children': children,
    };
  }

  final map = normalize(raw)..['name'] = 'attribut';
  try {
    return BusinessAttribute.fromJson(map);
  } on Object {
    try {
      return BusinessAttribute.fromJson({
        ...map,
        'schemaConstraints': const <String, Object?>{},
        'children': const <Object?>[],
        'constraints': map['constraints'] is String ? map['constraints'] : '',
      });
    } on Object {
      return null;
    }
  }
}

/// Objet métier nommé découvert dans l'audit.
@immutable
class ReverseSpecBusinessObject {
  /// Construit un objet métier audité.
  ReverseSpecBusinessObject({
    required this.id,
    required this.name,
    List<String> technicalNames = const <String>[],
    this.kind = '',
    this.description = '',
    this.standaloneReason = '',
    List<String> domainIds = const <String>[],
    List<String> attributes = const <String>[],
    Map<String, BusinessAttribute> attributeDetails =
        const <String, BusinessAttribute>{},
    List<String> lifecycleStates = const <String>[],
    Map<String, LifecycleState> stateDetails = const <String, LifecycleState>{},
    List<LifecycleTransition> lifecycleTransitions =
        const <LifecycleTransition>[],
    List<ReverseSpecObjectRelation> relations =
        const <ReverseSpecObjectRelation>[],
    List<String> relationNotes = const <String>[],
    List<String> invariants = const <String>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : technicalNames = List<String>.unmodifiable(technicalNames),
       domainIds = List<String>.unmodifiable(domainIds),
       attributes = List<String>.unmodifiable(attributes),
       attributeDetails = Map<String, BusinessAttribute>.unmodifiable(
         attributeDetails,
       ),
       lifecycleStates = List<String>.unmodifiable(lifecycleStates),
       stateDetails = Map<String, LifecycleState>.unmodifiable(stateDetails),
       lifecycleTransitions = List<LifecycleTransition>.unmodifiable(
         lifecycleTransitions,
       ),
       relations = List<ReverseSpecObjectRelation>.unmodifiable(relations),
       relationNotes = List<String>.unmodifiable(relationNotes),
       invariants = List<String>.unmodifiable(invariants),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`obj-...`).
  final String id;

  /// Nom métier en français.
  final String name;

  /// Noms techniques exacts dans le code.
  final List<String> technicalNames;

  /// Nature DDD (`aggregateRoot`, `aggregate`, `entity`, `valueObject`, etc.).
  final String kind;

  /// Description et justification des regroupements.
  final String description;

  /// Raison de garder un objet nommé qui ne remplit aucun critère.
  final String standaloneReason;

  /// Domaines associés.
  final List<String> domainIds;

  /// Attributs observés (`attributes` ou `keyAttributes`).
  final List<String> attributes;

  /// Type, description, contraintes et sous-champs des attributs que l'audit
  /// décrit par un objet plutôt que par un simple nom.
  ///
  /// `referenceObjectId` peut contenir un `id` d'objet (`obj-*`) ou un nom
  /// technique.
  final Map<String, BusinessAttribute> attributeDetails;

  /// États du cycle de vie (`lifecycleStates` ou `states`).
  final List<String> lifecycleStates;

  /// Libellé, description et nature (initial, final) des états que l'audit
  /// décrit par un objet, par nom.
  final Map<String, LifecycleState> stateDetails;

  /// Changements d'état observés dans le code. Les états y sont cités par leur
  /// nom ou leur libellé.
  final List<LifecycleTransition> lifecycleTransitions;

  /// Relations structurées vers d'autres objets métier.
  final List<ReverseSpecObjectRelation> relations;

  /// Notes textuelles de relations non structurées.
  final List<String> relationNotes;

  /// Invariants métier portés par l'objet.
  final List<String> invariants;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées.
  final List<String> evidenceIds;

  /// Vrai si l'audit classe cet objet comme Value Object.
  bool get isValueObject {
    final norm = kind.toLowerCase().replaceAll(RegExp(r'[^a-z]+'), '');
    return norm.contains('valueobject') || norm == 'vo';
  }

  /// Vrai si cet objet est identifié comme Aggregate Root (par défaut `true` sauf si explicitement `entity`/`valueObject`).
  bool get isAggregateRoot {
    final norm = kind.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
    if (norm.isEmpty) return true;
    if (norm.contains('valueobject') || norm == 'vo' || norm == 'entity') {
      return false;
    }
    return true;
  }

  /// Désérialise depuis JSON en absorbant les variantes `attributes`/`keyAttributes`,
  /// `lifecycleStates`/`states`, `relations`/`relationships`, `kind`/`dddType`/`objectType`.
  factory ReverseSpecBusinessObject.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    final attrs = <String>[];
    final details = <String, BusinessAttribute>{};
    final seenAttrs = <String>{};
    for (final key in const <String>['attributes', 'keyAttributes']) {
      final rawList = map[key];
      if (rawList is List) {
        for (final item in rawList) {
          final attrName = item is String
              ? item.trim()
              : (item is Map ? _str(item['name']) : '');
          if (attrName.isNotEmpty && seenAttrs.add(attrName)) {
            attrs.add(attrName);
            if (item is Map) {
              if (_parseAttributeDetail(item) case final detail?) {
                details[attrName] = detail;
              }
            }
          }
        }
      }
    }

    final states = <String>[];
    final stateDetails = <String, LifecycleState>{};
    final seenStates = <String>{};
    for (final key in const <String>['lifecycleStates', 'states']) {
      final rawList = map[key];
      if (rawList is List) {
        for (final item in rawList) {
          final label = item is String
              ? item.trim()
              : (item is Map ? _str(item['name'] ?? item['label']) : '');
          if (label.isNotEmpty && seenStates.add(label.toLowerCase())) {
            states.add(label);
            if (item is Map) {
              stateDetails[label] = LifecycleState(
                name: label,
                label: _str(item['label']),
                isInitial: item['isInitial'] == true,
                isTerminal: item['isTerminal'] == true,
                description: _str(item['description']),
              );
            }
          }
        }
      }
    }

    final transitions = <LifecycleTransition>[];
    if (map['lifecycleTransitions'] case final List<Object?> rawList) {
      for (final item in rawList.whereType<Map<Object?, Object?>>()) {
        final from = _str(item['fromState'] ?? item['from']);
        final to = _str(item['toState'] ?? item['to']);
        if (from.isEmpty || to.isEmpty) continue;
        transitions.add(
          LifecycleTransition(
            id: _str(item['id']),
            fromState: from,
            toState: to,
            trigger: _str(item['trigger']),
            guardSummary: _str(item['guardSummary'] ?? item['guard']),
          ),
        );
      }
    }

    final structuredRels = <ReverseSpecObjectRelation>[];
    final textRels = <String>[];
    for (final key in const <String>['relations', 'relationships']) {
      final rawList = map[key];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is String && item.trim().isNotEmpty) {
            textRels.add(item.trim());
          } else if (item is Map) {
            final target = _str(
              item['targetObjectId'] ?? item['targetId'] ?? item['target'],
            );
            final desc = _str(item['description']);
            if (target.isNotEmpty) {
              structuredRels.add(
                ReverseSpecObjectRelation(
                  targetObjectId: target,
                  type: _str(item['type']),
                  cardinality: _str(item['cardinality']),
                  name: _str(item['name']),
                  required: item['required'] == true,
                  description: desc,
                  attribute: _str(item['attribute']),
                ),
              );
            } else if (desc.isNotEmpty) {
              textRels.add(desc);
            }
          }
        }
      }
    }

    final resolvedKind = _str(map['kind']).isNotEmpty
        ? _str(map['kind'])
        : (_str(map['dddType']).isNotEmpty
              ? _str(map['dddType'])
              : _str(map['objectType']));

    return ReverseSpecBusinessObject(
      id: _str(map['id']).isEmpty ? 'obj_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Objet métier' : name,
      technicalNames: _strList(map['technicalNames']),
      kind: resolvedKind,
      description: _str(map['description']),
      standaloneReason: _str(map['standaloneReason']),
      domainIds: _strList(map['domainIds']),
      attributes: attrs,
      attributeDetails: details,
      lifecycleStates: states,
      stateDetails: stateDetails,
      lifecycleTransitions: transitions,
      relations: structuredRels,
      relationNotes: textRels,
      invariants: _strList(map['invariants']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Règle de gestion macro ou micro découverte dans l'audit.
@immutable
class ReverseSpecBusinessRule {
  /// Construit une règle de gestion auditée.
  ReverseSpecBusinessRule({
    required this.id,
    required this.code,
    required this.title,
    this.level = 'micro',
    this.parentRuleId = '',
    this.category = 'validation',
    this.description = '',
    this.trigger = '',
    this.condition = '',
    this.effect = '',
    this.errorMessage = '',
    this.enforcement = '',
    List<String> targetObjectIds = const <String>[],
    List<String> targetAttributes = const <String>[],
    List<String> featureIds = const <String>[],
    List<String> boundedContextIds = const <String>[],
    List<String> examples = const <String>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : targetObjectIds = List<String>.unmodifiable(targetObjectIds),
       targetAttributes = List<String>.unmodifiable(targetAttributes),
       featureIds = List<String>.unmodifiable(featureIds),
       boundedContextIds = List<String>.unmodifiable(boundedContextIds),
       examples = List<String>.unmodifiable(examples),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`rg-...`).
  final String id;

  /// Code lisible (`RG-001`…).
  final String code;

  /// Titre de la règle.
  final String title;

  /// Niveau (`macro` ou `micro`).
  final String level;

  /// Règle macro parente éventuelle.
  final String parentRuleId;

  /// Catégorie (`validation`, `calculation`, `stateTransition`, `permission`, `trigger`).
  final String category;

  /// Explication métier.
  final String description;

  /// Déclencheur (`Quand ...`).
  final String trigger;

  /// Condition (`Si ...`).
  final String condition;

  /// Effet (`Alors ...`).
  final String effect;

  /// Message d'erreur éventuel.
  final String errorMessage;

  /// Précision d'application technique (`enforcement`, optionnel).
  final String enforcement;

  /// Identifiants d'objets métier ciblés.
  final List<String> targetObjectIds;

  /// Attributs ciblés (ex. `Order.ownerId`).
  final List<String> targetAttributes;

  /// Features associées.
  final List<String> featureIds;

  /// Bounded Contexts associés (utile pour `macroBusinessRules` dans `index.json`).
  final List<String> boundedContextIds;

  /// Exemples formatés lisiblement.
  final List<String> examples;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecBusinessRule.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final rawId = _str(map['id']);
    final code = _str(map['code']).isEmpty ? 'RG' : _str(map['code']);
    final description = _str(map['description']);
    final trigger = _str(map['trigger']);
    final condition = _str(map['condition']);
    final effect = _str(map['effect']);
    final errorMessage = _str(map['errorMessage']);

    final title = _resolveTitle(
      map: map,
      id: rawId,
      code: code,
      description: description,
      trigger: trigger,
      condition: condition,
      effect: effect,
      errorMessage: errorMessage,
    );
    final id = rawId.isEmpty ? 'rg_${title.hashCode.abs()}' : rawId;
    final formattedExamples = <String>[];
    final rawExamples = map['examples'];
    if (rawExamples is List) {
      for (final item in rawExamples) {
        if (item is String && item.trim().isNotEmpty) {
          formattedExamples.add(item.trim());
        } else if (item is Map) {
          final given = _str(item['given']);
          final when = _str(item['when']);
          final then = _str(item['then']);
          final parts = <String>[
            if (given.isNotEmpty) 'Étant donné $given',
            if (when.isNotEmpty) 'Quand $when',
            if (then.isNotEmpty) 'Alors $then',
          ];
          if (parts.isNotEmpty) {
            formattedExamples.add(parts.join(' · '));
          }
        }
      }
    }
    final bcIds = <String>[
      ..._strList(map['boundedContextIds']),
      if (_str(map['boundedContextId']).isNotEmpty)
        _str(map['boundedContextId']),
    ];
    return ReverseSpecBusinessRule(
      id: id,
      code: code,
      title: title,
      level: _str(map['level']).isEmpty ? 'micro' : _str(map['level']),
      parentRuleId: _str(map['parentRuleId']),
      category: _str(map['category']).isEmpty ? 'validation' : _str(map['category']),
      description: description,
      trigger: trigger,
      condition: condition,
      effect: effect,
      errorMessage: errorMessage,
      enforcement: _str(map['enforcement']),
      targetObjectIds: _strList(map['targetObjectIds']),
      targetAttributes: _strList(map['targetAttributes']),
      featureIds: _strList(map['featureIds']),
      boundedContextIds: bcIds,
      examples: formattedExamples,
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }

  static final RegExp _slugLikePattern = RegExp(r'^[A-Za-z0-9]+(?:[-_][A-Za-z0-9]+)+$');

  static bool _isTechnicalSlugOrId(
    String value, {
    required String id,
    required String code,
  }) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return true;
    final lower = trimmed.toLowerCase();
    if (id.isNotEmpty && lower == id.trim().toLowerCase()) return true;
    if (code.isNotEmpty && lower == code.trim().toLowerCase()) return true;
    if (!trimmed.contains(' ') && _slugLikePattern.hasMatch(trimmed)) {
      return true;
    }
    return false;
  }

  static String _summarizeSentenceToTitle(String rawText) {
    final normalized = rawText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return '';
    // Prendre la première phrase si elle comporte au moins 3 mots.
    final sentenceMatch = RegExp(r'^(.+?)(?:[.!?](?:\s|$)|$)').firstMatch(
      normalized,
    );
    var candidate = (sentenceMatch?.group(1) ?? normalized).trim();
    var words = candidate.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length < 3 && normalized.length > candidate.length) {
      words = normalized.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    }
    const maxWords = 20;
    const maxChars = 150;
    var truncated = false;
    if (words.length > maxWords) {
      words = words.take(maxWords).toList();
      truncated = true;
    }
    candidate = words.join(' ').replaceFirst(RegExp(r'[,;:\s]+$'), '');
    if (candidate.length > maxChars) {
      final cut = candidate.substring(0, maxChars);
      final lastSpace = cut.lastIndexOf(' ');
      candidate = (lastSpace > 20 ? cut.substring(0, lastSpace) : cut).trim();
      truncated = true;
    }
    if (truncated && !candidate.endsWith('…')) {
      candidate = '$candidate…';
    }
    return candidate;
  }

  static String _resolveTitle({
    required Map<Object?, Object?> map,
    required String id,
    required String code,
    required String description,
    required String trigger,
    required String condition,
    required String effect,
    required String errorMessage,
  }) {
    for (final key in const <String>[
      'title',
      'name',
      'label',
      'statement',
      'rule',
      'summary',
    ]) {
      final candidate = _str(map[key]);
      if (!_isTechnicalSlugOrId(candidate, id: id, code: code)) {
        return candidate;
      }
    }

    for (final prose in <String>[
      description,
      if (trigger.isNotEmpty && effect.isNotEmpty) '$trigger : $effect',
      if (condition.isNotEmpty && effect.isNotEmpty) 'Si $condition : $effect',
      effect,
      condition,
      trigger,
      errorMessage,
    ]) {
      final summarized = _summarizeSentenceToTitle(prose);
      if (!_isTechnicalSlugOrId(summarized, id: id, code: code)) {
        return summarized;
      }
    }

    if (id.isNotEmpty) return id;
    return code.isNotEmpty ? code : 'Règle de gestion';
  }
}

/// Événement de domaine découvert dans l'audit.
@immutable
class ReverseSpecDomainEvent {
  /// Construit un événement de domaine audité.
  ReverseSpecDomainEvent({
    required this.id,
    required this.boundedContextId,
    required this.name,
    this.description = '',
    List<String> data = const <String>[],
    List<String> businessObjectIds = const <String>[],
    List<String> featureIds = const <String>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : data = List<String>.unmodifiable(data),
       businessObjectIds = List<String>.unmodifiable(businessObjectIds),
       featureIds = List<String>.unmodifiable(featureIds),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`evt-...`).
  final String id;

  /// Bounded Context propriétaire.
  final String boundedContextId;

  /// Fait accompli au passé composé.
  final String name;

  /// Description explicative éventuelle.
  final String description;

  /// Attributs métier utiles.
  final List<String> data;

  /// Objets métier associés.
  final List<String> businessObjectIds;

  /// Features associées.
  final List<String> featureIds;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON (absorbe `data` en `List` ou `String`, `payload`/`payloadFields`, `aggregateId`/`businessObjectId`/`domainObjectId`).
  factory ReverseSpecDomainEvent.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    var description = _str(map['description']);
    final dataFields = <String>[];
    final rawData = map['data'];
    if (rawData is List) {
      dataFields.addAll(_strList(rawData));
    } else if (rawData is String && rawData.trim().isNotEmpty) {
      if (description.isEmpty) description = rawData.trim();
    }
    if (dataFields.isEmpty) {
      for (final key in const <String>['payloadFields', 'payload']) {
        final v = map[key];
        if (v is List) {
          dataFields.addAll(_strList(v));
        } else if (v is Map) {
          dataFields.addAll(v.keys.map((k) => '$k'));
        }
      }
    }
    final boIds = <String>{
      ..._strList(map['businessObjectIds']),
      for (final k in const <String>[
        'aggregateId',
        'businessObjectId',
        'domainObjectId',
        'producerObjectId',
      ])
        if (_str(map[k]).isNotEmpty) _str(map[k]),
    }.toList(growable: false);

    return ReverseSpecDomainEvent(
      id: _str(map['id']).isEmpty ? 'evt_${name.hashCode.abs()}' : _str(map['id']),
      boundedContextId: _str(map['boundedContextId']),
      name: name.isEmpty ? 'Événement métier' : name,
      description: description,
      data: dataFields,
      businessObjectIds: boIds,
      featureIds: _strList(map['featureIds']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Étape d'un flux Event Storming léger extrait de l'audit.
@immutable
class ReverseSpecEventStormStep {
  /// Construit une étape de flux Event Storming léger.
  ReverseSpecEventStormStep({
    required this.step,
    required this.commandName,
    this.policyName = '',
    List<String> inputFields = const <String>[],
    this.actorType = '',
    this.actorId = '',
    this.actorName = '',
    this.aggregateObjectId = '',
    this.externalSystemId = '',
    List<String> triggeredByEventIds = const <String>[],
    List<String> emittedEventIds = const <String>[],
    List<String> emittedEventLabels = const <String>[],
    List<String> businessRuleIds = const <String>[],
    this.noEventReason = '',
    this.notes = '',
    List<String> openQuestionIds = const <String>[],
  }) : inputFields = List<String>.unmodifiable(inputFields),
       triggeredByEventIds = List<String>.unmodifiable(triggeredByEventIds),
       emittedEventIds = List<String>.unmodifiable(emittedEventIds),
       emittedEventLabels = List<String>.unmodifiable(emittedEventLabels),
       businessRuleIds = List<String>.unmodifiable(businessRuleIds),
       openQuestionIds = List<String>.unmodifiable(openQuestionIds);

  /// Numéro d'ordre dans le flux.
  final int step;

  /// Nom de la commande à l'infinitif.
  final String commandName;

  /// Politique réactive éventuelle précédant la commande (dialecte post-it).
  final String policyName;

  /// Champs d'entrée de la commande.
  final List<String> inputFields;

  /// Type d'acteur (`persona`, `role`, `system`, `timer`).
  final String actorType;

  /// Identifiant d'acteur dans le contexte.
  final String actorId;

  /// Nom éventuel (notamment pour `timer`).
  final String actorName;

  /// Identifiant de l'agrégat cible (`obj-...`).
  final String aggregateObjectId;

  /// Identifiant d'un système externe (`sys-...`).
  final String externalSystemId;

  /// Événements déclencheurs.
  final List<String> triggeredByEventIds;

  /// Événements émis (identifiants `evt-...`).
  final List<String> emittedEventIds;

  /// Libellés d'événements émis de secours (si le sous-agent n'a fourni qu'un label).
  final List<String> emittedEventLabels;

  /// Règles métier appliquées.
  final List<String> businessRuleIds;

  /// Raison d'absence d'événement éventuelle.
  final String noEventReason;

  /// Notes éventuelles issues du flux.
  final String notes;

  /// Questions ouvertes rattachées.
  final List<String> openQuestionIds;

  /// Désérialise depuis JSON (absorbe dialecte canonique + dialecte clés courtes `order`/`roleId`/`aggregateId`/`eventIds`/`ruleIds` + `actor` en `String`).
  factory ReverseSpecEventStormStep.fromJson(
    Object? raw,
    int fallbackStep, {
    String fallbackActorId = '',
  }) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final rawCmd = map['command'];
    final cmdMap = rawCmd is Map ? rawCmd : const <Object?, Object?>{};
    final cmdName = rawCmd is String
        ? rawCmd.trim()
        : (_str(cmdMap['name']).isNotEmpty
              ? _str(cmdMap['name'])
              : _str(map['label']));

    final rawActor = map['actor'];
    var actorType = '';
    var actorId = '';
    var actorName = '';
    if (rawActor is Map) {
      actorType = _str(rawActor['type']);
      actorId = _str(rawActor['id']);
      actorName = _str(rawActor['name']);
    } else if (rawActor is String && rawActor.trim().isNotEmpty) {
      actorId = rawActor.trim();
      actorType = _inferActorTypeFromId(actorId);
    } else if (_str(map['roleId']).isNotEmpty) {
      actorId = _str(map['roleId']);
      actorType = 'role';
    } else if (fallbackActorId.isNotEmpty) {
      actorId = fallbackActorId;
      actorType = _inferActorTypeFromId(fallbackActorId);
    }

    final rawStepNum = map['step'] ?? map['order'];
    final aggregateId = _str(map['aggregateObjectId']).isNotEmpty
        ? _str(map['aggregateObjectId'])
        : (_str(map['aggregateId']).isNotEmpty
              ? _str(map['aggregateId'])
              : (_strList(map['businessObjectIds']).isNotEmpty
                    ? _strList(map['businessObjectIds']).first
                    : ''));
    final extSysId = _str(map['externalSystemId']).isNotEmpty
        ? _str(map['externalSystemId'])
        : _str(map['systemId']);
    final emitted = <String>[
      ..._strList(map['emittedEventIds']),
      ..._strList(map['eventIds']),
      if (_str(map['domainEventId']).isNotEmpty) _str(map['domainEventId']),
    ];
    final rules = <String>[
      ..._strList(map['businessRuleIds']),
      ..._strList(map['ruleIds']),
    ];

    return ReverseSpecEventStormStep(
      step: rawStepNum is num ? rawStepNum.toInt() : fallbackStep,
      commandName: cmdName.isEmpty ? 'Exécuter l’action' : cmdName,
      inputFields: _strList(cmdMap['inputFields']),
      actorType: actorType,
      actorId: actorId,
      actorName: actorName,
      aggregateObjectId: aggregateId,
      externalSystemId: extSysId,
      triggeredByEventIds: _strList(map['triggeredByEventIds']),
      emittedEventIds: emitted.toSet().toList(growable: false),
      businessRuleIds: rules.toSet().toList(growable: false),
      noEventReason: _str(map['noEventReason']),
      notes: _str(map['notes']),
      openQuestionIds: _strList(map['openQuestionIds']),
    );
  }
}

/// Flux Event Storming léger appartenant à un Bounded Context.
@immutable
class ReverseSpecEventStormFlow {
  /// Construit un flux Event Storming léger.
  ReverseSpecEventStormFlow({
    required this.id,
    required this.name,
    this.description = '',
    List<String> featureIds = const <String>[],
    List<ReverseSpecEventStormStep> steps = const <ReverseSpecEventStormStep>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : featureIds = List<String>.unmodifiable(featureIds),
       steps = List<ReverseSpecEventStormStep>.unmodifiable(steps),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant du flux (`flow-...`).
  final String id;

  /// Nom du parcours.
  final String name;

  /// Description éventuelle du flux.
  final String description;

  /// Features rattachées.
  final List<String> featureIds;

  /// Étapes ordonnées du flux (normalisées depuis les 3 dialectes).
  final List<ReverseSpecEventStormStep> steps;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON en normalisant les 3 dialectes réels d'Event Storming :
  /// canonique, clés courtes, et post-it par étape (`kind`/`type`: command/policy/event).
  factory ReverseSpecEventStormFlow.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    final rawSteps = map['steps'] is List ? map['steps'] as List : const <Object?>[];

    final flowActors = <String>[
      ..._strList(map['actorPersonaIds']),
      ..._strList(map['actorRoleIds']),
      ..._strList(map['actorIds']),
      if (_str(map['actorRoleId']).isNotEmpty) _str(map['actorRoleId']),
    ];
    final defaultActorId = flowActors.isNotEmpty ? flowActors.first : '';

    final isPostItDialect =
        rawSteps.isNotEmpty &&
        rawSteps.every(
          (item) =>
              item is Map &&
              (_str(item['kind']).isNotEmpty || _str(item['type']).isNotEmpty) &&
              item['command'] == null,
        );

    final normalizedSteps = isPostItDialect
        ? _foldPostItSteps(rawSteps, defaultActorId: defaultActorId)
        : <ReverseSpecEventStormStep>[
            for (var i = 0; i < rawSteps.length; i++)
              ReverseSpecEventStormStep.fromJson(
                rawSteps[i],
                i + 1,
                fallbackActorId: defaultActorId,
              ),
          ];

    return ReverseSpecEventStormFlow(
      id: _str(map['id']).isEmpty ? 'flow_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Parcours métier' : name,
      description: _str(map['description']),
      featureIds: _strList(map['featureIds']),
      steps: normalizedSteps,
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }

  /// Regroupe chronologiquement le dialecte « 1 post-it par étape » (`command`/`policy`/`event`)
  /// en vraies étapes `policy? + command → emittedEvent(s)`.
  static List<ReverseSpecEventStormStep> _foldPostItSteps(
    List<Object?> rawSteps, {
    required String defaultActorId,
  }) {
    final result = <ReverseSpecEventStormStep>[];
    String? pendingCommand;
    var pendingPolicy = '';
    var pendingAggId = '';
    var pendingSystemId = '';
    var pendingNotes = '';
    final pendingRules = <String>{};
    final pendingEvents = <String>[];
    final pendingEventLabels = <String>[];
    final pendingTriggers = <String>[];
    String? lastEmittedEventId;

    void flush() {
      if (pendingCommand == null && pendingPolicy.isEmpty && pendingEvents.isEmpty && pendingEventLabels.isEmpty) {
        return;
      }
      final effectiveCmd = (pendingCommand != null && pendingCommand!.isNotEmpty)
          ? pendingCommand!
          : (pendingPolicy.isNotEmpty
                ? pendingPolicy
                : (pendingEventLabels.isNotEmpty
                      ? 'Déclencher ${pendingEventLabels.first}'
                      : 'Exécuter l’étape'));
      result.add(
        ReverseSpecEventStormStep(
          step: result.length + 1,
          commandName: effectiveCmd,
          policyName:
              (pendingCommand != null && pendingPolicy.isNotEmpty) ? pendingPolicy : '',
          actorType: defaultActorId.isNotEmpty
              ? _inferActorTypeFromId(defaultActorId)
              : '',
          actorId: defaultActorId,
          aggregateObjectId: pendingAggId,
          externalSystemId: pendingSystemId,
          triggeredByEventIds: List<String>.from(pendingTriggers),
          emittedEventIds: pendingEvents.toSet().toList(growable: false),
          emittedEventLabels: List<String>.from(pendingEventLabels),
          businessRuleIds: pendingRules.toList(growable: false),
          notes: pendingNotes,
        ),
      );
      if (pendingEvents.isNotEmpty) {
        lastEmittedEventId = pendingEvents.last;
      }
      pendingCommand = null;
      pendingPolicy = '';
      pendingAggId = '';
      pendingSystemId = '';
      pendingNotes = '';
      pendingRules.clear();
      pendingEvents.clear();
      pendingEventLabels.clear();
      pendingTriggers.clear();
    }

    for (final raw in rawSteps) {
      if (raw is! Map) continue;
      final kind = (_str(raw['kind']).isNotEmpty
              ? _str(raw['kind'])
              : _str(raw['type']))
          .toLowerCase();
      final label = _str(raw['label']).isNotEmpty
          ? _str(raw['label'])
          : _str(raw['name']);
      final refId = _str(raw['refId']);
      final domainEventId = _str(raw['domainEventId']);
      final sysId = _str(raw['systemId']);
      final notes = _str(raw['notes']);
      final boIds = _strList(raw['businessObjectIds']);
      final ruleIds = <String>[
        ..._strList(raw['businessRuleIds']),
        ..._strList(raw['ruleIds']),
      ];

      if (kind == 'event' || kind == 'domain_event') {
        final evId = domainEventId.isNotEmpty
            ? domainEventId
            : (refId.startsWith('evt-') ? refId : '');
        if (evId.isNotEmpty) {
          pendingEvents.add(evId);
        } else if (label.isNotEmpty) {
          pendingEventLabels.add(label);
        }
        if (sysId.isNotEmpty && pendingSystemId.isEmpty) {
          pendingSystemId = sysId;
        }
        if (notes.isNotEmpty && pendingNotes.isEmpty) pendingNotes = notes;
        if (pendingCommand != null || pendingPolicy.isNotEmpty) {
          flush();
        }
      } else if (kind == 'policy') {
        if (pendingCommand != null &&
            (pendingEvents.isNotEmpty || pendingEventLabels.isNotEmpty)) {
          flush();
        } else if (pendingCommand != null) {
          flush();
        }
        pendingPolicy = label;
        if (lastEmittedEventId != null) {
          pendingTriggers.add(lastEmittedEventId!);
        }
        if (refId.startsWith('rg-')) pendingRules.add(refId);
        if (refId.startsWith('obj-') && pendingAggId.isEmpty) {
          pendingAggId = refId;
        }
        pendingRules.addAll(ruleIds);
        if (sysId.isNotEmpty) pendingSystemId = sysId;
        if (notes.isNotEmpty) pendingNotes = notes;
      } else {
        // command ou autre action métier
        if (pendingCommand != null) {
          flush();
        }
        pendingCommand = label.isNotEmpty ? label : 'Exécuter l’action';
        if (lastEmittedEventId != null && pendingTriggers.isEmpty) {
          pendingTriggers.add(lastEmittedEventId!);
        }
        if (refId.startsWith('obj-') && pendingAggId.isEmpty) {
          pendingAggId = refId;
        } else if (boIds.isNotEmpty && pendingAggId.isEmpty) {
          pendingAggId = boIds.first;
        }
        if (refId.startsWith('rg-')) pendingRules.add(refId);
        pendingRules.addAll(ruleIds);
        if (sysId.isNotEmpty) pendingSystemId = sysId;
        if (notes.isNotEmpty) pendingNotes = notes;
      }
    }
    flush();
    return result;
  }
}

/// Système ou applicatif recensé dans l'audit.
@immutable
class ReverseSpecSystem {
  /// Construit un système audité.
  ReverseSpecSystem({
    required this.id,
    required this.name,
    this.code = '',
    this.kind = '',
    this.description = '',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`sys-...`).
  final String id;

  /// Code canonique en kebab-case (repris de `existingSystems` lorsqu'il existe).
  final String code;

  /// Nom du système.
  final String name;

  /// Type (`microservice`, `webFront`, `externalApp`…).
  final String kind;

  /// Description de la responsabilité.
  final String description;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecSystem.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    final code = _str(map['code']).isNotEmpty
        ? _str(map['code'])
        : _str(map['serviceCode']);
    return ReverseSpecSystem(
      id: _str(map['id']).isEmpty ? 'sys_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Système' : name,
      code: code,
      kind: _str(map['kind']),
      description: _str(map['description']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Question ouverte consignée lors de l'audit.
@immutable
class ReverseSpecOpenQuestion {
  /// Construit une question ouverte auditée.
  ReverseSpecOpenQuestion({
    required this.id,
    required this.question,
    this.impact = '',
    this.context = '',
    this.rationale = '',
    List<String> relatedIds = const <String>[],
    List<String> evidenceIds = const <String>[],
  }) : relatedIds = List<String>.unmodifiable(relatedIds),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`q-...`).
  final String id;

  /// Formulation de la question.
  final String question;

  /// Impact métier ou technique relevé.
  final String impact;

  /// Contexte complémentaire.
  final String context;

  /// Justification / origine de la question.
  final String rationale;

  /// Identifiants d'artefacts liés.
  final List<String> relatedIds;

  /// Preuves source associées.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecOpenQuestion.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final q = _str(map['question']);
    return ReverseSpecOpenQuestion(
      id: _str(map['id']).isEmpty ? 'q_${q.hashCode.abs()}' : _str(map['id']),
      question: q.isEmpty ? 'Point à clarifier' : q,
      impact: _str(map['impact']),
      context: _str(map['context']),
      rationale: _str(map['rationale']),
      relatedIds: _strList(map['relatedIds']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Contenu détaillé d'un fichier `bounded-contexts/<slug-bc>.json`.
@immutable
class ReverseSpecContextFile {
  /// Construit un fichier de contexte audité.
  ReverseSpecContextFile({
    required this.boundedContextId,
    required this.slug,
    required this.sourcePath,
    this.status = 'partial',
    this.summary = '',
    List<ReverseSpecDomain> domains = const <ReverseSpecDomain>[],
    List<ReverseSpecSystem> systems = const <ReverseSpecSystem>[],
    List<ReverseSpecInitiative> initiatives = const <ReverseSpecInitiative>[],
    List<ReverseSpecFeature> features = const <ReverseSpecFeature>[],
    List<ReverseSpecPersona> personas = const <ReverseSpecPersona>[],
    List<ReverseSpecRole> roles = const <ReverseSpecRole>[],
    List<ReverseSpecCapability> capabilities = const <ReverseSpecCapability>[],
    List<ReverseSpecApplicationFunction> applicationFunctions =
        const <ReverseSpecApplicationFunction>[],
    List<ReverseSpecBusinessObject> businessObjects =
        const <ReverseSpecBusinessObject>[],
    List<ReverseSpecBusinessRule> businessRules =
        const <ReverseSpecBusinessRule>[],
    List<ReverseSpecDomainEvent> domainEvents = const <ReverseSpecDomainEvent>[],
    List<ReverseSpecEventStormFlow> eventStormFlows =
        const <ReverseSpecEventStormFlow>[],
    List<ReverseSpecEvidence> evidence = const <ReverseSpecEvidence>[],
    List<ReverseSpecCoverageEntry> coverage = const <ReverseSpecCoverageEntry>[],
    List<ReverseSpecCrossContextRef> crossContextReferences =
        const <ReverseSpecCrossContextRef>[],
    List<ReverseSpecOpenQuestion> openQuestions =
        const <ReverseSpecOpenQuestion>[],
  }) : domains = List<ReverseSpecDomain>.unmodifiable(domains),
       systems = List<ReverseSpecSystem>.unmodifiable(systems),
       initiatives = List<ReverseSpecInitiative>.unmodifiable(initiatives),
       features = List<ReverseSpecFeature>.unmodifiable(features),
       personas = List<ReverseSpecPersona>.unmodifiable(personas),
       roles = List<ReverseSpecRole>.unmodifiable(roles),
       capabilities = List<ReverseSpecCapability>.unmodifiable(capabilities),
       applicationFunctions = List<ReverseSpecApplicationFunction>.unmodifiable(
         applicationFunctions,
       ),
       businessObjects = List<ReverseSpecBusinessObject>.unmodifiable(
         businessObjects,
       ),
       businessRules = List<ReverseSpecBusinessRule>.unmodifiable(businessRules),
       domainEvents = List<ReverseSpecDomainEvent>.unmodifiable(domainEvents),
       eventStormFlows = List<ReverseSpecEventStormFlow>.unmodifiable(
         eventStormFlows,
       ),
       evidence = List<ReverseSpecEvidence>.unmodifiable(evidence),
       coverage = List<ReverseSpecCoverageEntry>.unmodifiable(coverage),
       crossContextReferences = List<ReverseSpecCrossContextRef>.unmodifiable(
         crossContextReferences,
       ),
       openQuestions = List<ReverseSpecOpenQuestion>.unmodifiable(openQuestions);

  /// Identifiant du Bounded Context.
  final String boundedContextId;

  /// Slug du Bounded Context.
  final String slug;

  /// Chemin source du fichier chargé.
  final String sourcePath;

  /// Statut d'audit de ce contexte.
  final String status;

  /// Synthèse de l'audit pour ce contexte.
  final String summary;

  /// Domaines référencés.
  final List<ReverseSpecDomain> domains;

  /// Systèmes référencés.
  final List<ReverseSpecSystem> systems;

  /// Initiatives associées.
  final List<ReverseSpecInitiative> initiatives;

  /// Features détaillées.
  final List<ReverseSpecFeature> features;

  /// Personas.
  final List<ReverseSpecPersona> personas;

  /// Rôles d'habilitation.
  final List<ReverseSpecRole> roles;

  /// Business Capabilities référencées (si présentes dans le contexte).
  final List<ReverseSpecCapability> capabilities;

  /// Fonctions applicatives (ArchiMate Application Functions) portées par les applicatifs du contexte.
  final List<ReverseSpecApplicationFunction> applicationFunctions;

  /// Objets métier nommés.
  final List<ReverseSpecBusinessObject> businessObjects;

  /// Règles de gestion macro et micro.
  final List<ReverseSpecBusinessRule> businessRules;

  /// Événements de domaine.
  final List<ReverseSpecDomainEvent> domainEvents;

  /// Flux Event Storming légers aplatis sur le contexte.
  final List<ReverseSpecEventStormFlow> eventStormFlows;

  /// Preuves source locales au contexte.
  final List<ReverseSpecEvidence> evidence;

  /// Couverture d'audit locale au contexte.
  final List<ReverseSpecCoverageEntry> coverage;

  /// Références explicites vers les contextes voisins.
  final List<ReverseSpecCrossContextRef> crossContextReferences;

  /// Questions ouvertes.
  final List<ReverseSpecOpenQuestion> openQuestions;

  /// Désérialise depuis le JSON d'un fichier `bounded-contexts/<slug>.json`.
  factory ReverseSpecContextFile.fromJson(
    Map<String, dynamic> map, {
    required String sourcePath,
    String fallbackBcId = '',
    String fallbackSlug = '',
  }) {
    final audit = map['audit'] is Map
        ? map['audit'] as Map
        : const <Object?, Object?>{};
    final bcs = map['boundedContexts'] is List
        ? map['boundedContexts'] as List
        : const <Object?>[];
    final firstBc = bcs.isNotEmpty && bcs.first is Map
        ? bcs.first as Map
        : const <Object?, Object?>{};
    final bcId = _str(audit['boundedContextId']).isNotEmpty
        ? _str(audit['boundedContextId'])
        : (_str(firstBc['id']).isNotEmpty ? _str(firstBc['id']) : fallbackBcId);
    final slug = _str(audit['slug']).isNotEmpty
        ? _str(audit['slug'])
        : (_str(firstBc['slug']).isNotEmpty
              ? _str(firstBc['slug'])
              : (fallbackSlug.isNotEmpty ? fallbackSlug : _slugify(bcId)));

    final flows = <ReverseSpecEventStormFlow>[];
    final rawEsList = map['eventStormings'];
    if (rawEsList is List) {
      for (final rawEs in rawEsList) {
        if (rawEs is Map && rawEs['flows'] is List) {
          for (final rawFlow in rawEs['flows'] as List) {
            flows.add(ReverseSpecEventStormFlow.fromJson(rawFlow));
          }
        }
      }
    }

    return ReverseSpecContextFile(
      boundedContextId: bcId,
      slug: slug,
      sourcePath: sourcePath,
      status: _str(audit['status']).isEmpty ? 'partial' : _str(audit['status']),
      summary: _str(audit['summary']),
      domains: _parseList(map['domains'], ReverseSpecDomain.fromJson),
      systems: _parseList(map['systems'], ReverseSpecSystem.fromJson),
      initiatives: _parseList(map['initiatives'], ReverseSpecInitiative.fromJson),
      features: _parseList(map['features'], ReverseSpecFeature.fromJson),
      personas: _parseList(map['personas'], ReverseSpecPersona.fromJson),
      roles: _parseList(map['roles'], ReverseSpecRole.fromJson),
      capabilities: _parseList(
        map['capabilities'],
        ReverseSpecCapability.fromJson,
      ),
      applicationFunctions: _parseList(
        map['applicationFunctions'],
        ReverseSpecApplicationFunction.fromJson,
      ),
      businessObjects: _parseList(
        map['businessObjects'],
        ReverseSpecBusinessObject.fromJson,
      ),
      businessRules: _parseList(
        map['businessRules'],
        ReverseSpecBusinessRule.fromJson,
      ),
      domainEvents: _parseList(
        map['domainEvents'],
        ReverseSpecDomainEvent.fromJson,
      ),
      eventStormFlows: flows,
      evidence: _parseList(map['evidence'], ReverseSpecEvidence.fromJson),
      coverage: _parseList(map['coverage'], ReverseSpecCoverageEntry.fromJson),
      crossContextReferences: _parseList(
        map['crossContextReferences'],
        ReverseSpecCrossContextRef.fromJson,
      ),
      openQuestions: _parseList(
        map['openQuestions'],
        ReverseSpecOpenQuestion.fromJson,
      ),
    );
  }
}

/// Terme du glossaire métier BDD (`bdd/glossary.json`).
@immutable
class ReverseSpecGlossaryTerm {
  /// Construit un terme de glossaire BDD.
  ReverseSpecGlossaryTerm({
    required this.id,
    required this.kind,
    required this.term,
    required this.codeTerm,
    this.definition = '',
    this.discoveryOrder = 0,
    List<String> boundedContextIds = const <String>[],
    List<String> aliasesFoundInCode = const <String>[],
  }) : boundedContextIds = List<String>.unmodifiable(boundedContextIds),
       aliasesFoundInCode = List<String>.unmodifiable(aliasesFoundInCode);

  /// Identifiant (`term-...`).
  final String id;

  /// Nature (`concept` ou `action`).
  final String kind;

  /// Terme métier unique en français.
  final String term;

  /// Terme anglais unique utilisé dans le code.
  final String codeTerm;

  /// Définition distinctive (1-2 phrases).
  final String definition;

  /// Ordre de découverte métier.
  final int discoveryOrder;

  /// Bounded Contexts utilisant ce terme.
  final List<String> boundedContextIds;

  /// Alias techniques rencontrés dans le code.
  final List<String> aliasesFoundInCode;

  /// Désérialise depuis JSON.
  factory ReverseSpecGlossaryTerm.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final term = _str(map['term']);
    return ReverseSpecGlossaryTerm(
      id: _str(map['id']).isEmpty ? 'term_${term.hashCode.abs()}' : _str(map['id']),
      kind: _str(map['kind']).isEmpty ? 'concept' : _str(map['kind']),
      term: term.isEmpty ? 'Terme' : term,
      codeTerm: _str(map['codeTerm']),
      definition: _str(map['definition']),
      discoveryOrder: map['discoveryOrder'] is num
          ? (map['discoveryOrder'] as num).toInt()
          : 0,
      boundedContextIds: _strList(map['boundedContextIds']),
      aliasesFoundInCode: _strList(map['aliasesFoundInCode']),
    );
  }
}

/// Étape BDD atomique d'un scénario (`bdd/<slug-bc>.bdd.json`).
@immutable
class ReverseSpecBddStep {
  /// Construit une étape BDD.
  ReverseSpecBddStep({
    required this.keyword,
    required this.text,
    this.stepCatalogId = '',
    Map<String, Object?> arguments = const <String, Object?>{},
  }) : arguments = Map<String, Object?>.unmodifiable(arguments);

  /// Mot-clé (`GIVEN`, `WHEN`, `THEN`, `AND`, `BUT`).
  final String keyword;

  /// Phrase instanciée complète.
  final String text;

  /// Identifiant dans `bdd/step-catalog.json`.
  final String stepCatalogId;

  /// Arguments concrets de l'étape (ex. `{"orderId": "CMD-01", "quantite": 2}`).
  final Map<String, Object?> arguments;

  /// Désérialise depuis JSON.
  factory ReverseSpecBddStep.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final rawArgs = map['arguments'];
    final args = <String, Object?>{};
    if (rawArgs is Map) {
      for (final entry in rawArgs.entries) {
        final k = '${entry.key}'.trim();
        if (k.isNotEmpty) args[k] = entry.value;
      }
    }
    return ReverseSpecBddStep(
      keyword: _str(map['keyword']).isEmpty ? 'GIVEN' : _str(map['keyword']),
      text: _str(map['text']),
      stepCatalogId: _str(map['stepCatalogId']),
      arguments: args,
    );
  }
}

/// Scénario BDD vérifiable d'une exigence (`bdd/<slug-bc>.bdd.json`).
@immutable
class ReverseSpecBddScenario {
  /// Construit un scénario BDD.
  ReverseSpecBddScenario({
    required this.id,
    required this.name,
    this.category = 'nominal',
    List<String> businessRuleIds = const <String>[],
    List<String> fixtureIds = const <String>[],
    List<ReverseSpecBddStep> steps = const <ReverseSpecBddStep>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : businessRuleIds = List<String>.unmodifiable(businessRuleIds),
       fixtureIds = List<String>.unmodifiable(fixtureIds),
       steps = List<ReverseSpecBddStep>.unmodifiable(steps),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`scn-...`).
  final String id;

  /// Nom court et stable du scénario.
  final String name;

  /// Catégorie (`empty`, `nominal`, `edge`, `refusal`, `error`).
  final String category;

  /// Règles métier vérifiées.
  final List<String> businessRuleIds;

  /// Jeux du même fichier à utiliser (`fix-...`).
  final List<String> fixtureIds;

  /// Étapes ordonnées `GIVEN`/`WHEN`/`THEN`.
  final List<ReverseSpecBddStep> steps;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecBddScenario.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecBddScenario(
      id: _str(map['id']).isEmpty ? 'scn_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Scénario' : name,
      category: _str(map['category']).isEmpty ? 'nominal' : _str(map['category']),
      businessRuleIds: _strList(map['businessRuleIds']),
      fixtureIds: _strList(map['fixtureIds']),
      steps: _parseList(map['steps'], ReverseSpecBddStep.fromJson),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Exigence comportementale BDD (`bdd/<slug-bc>.bdd.json`).
@immutable
class ReverseSpecBddRequirement {
  /// Construit une exigence BDD.
  ReverseSpecBddRequirement({
    required this.id,
    required this.name,
    this.statement = '',
    List<String> featureIds = const <String>[],
    List<String> businessRuleIds = const <String>[],
    List<String> businessObjectIds = const <String>[],
    List<ReverseSpecBddScenario> scenarios = const <ReverseSpecBddScenario>[],
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : featureIds = List<String>.unmodifiable(featureIds),
       businessRuleIds = List<String>.unmodifiable(businessRuleIds),
       businessObjectIds = List<String>.unmodifiable(businessObjectIds),
       scenarios = List<ReverseSpecBddScenario>.unmodifiable(scenarios),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`req-...`).
  final String id;

  /// Titre de l'exigence.
  final String name;

  /// Énoncé comportemental (`DOIT`/`SHALL`/`MUST`, sans détail UI).
  final String statement;

  /// Features liées.
  final List<String> featureIds;

  /// Règles métier liées.
  final List<String> businessRuleIds;

  /// Objets métier liés.
  final List<String> businessObjectIds;

  /// Scénarios vérifiables prouvant l'exigence.
  final List<ReverseSpecBddScenario> scenarios;

  /// Certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecBddRequirement.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecBddRequirement(
      id: _str(map['id']).isEmpty ? 'req_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Exigence' : name,
      statement: _str(map['statement']),
      featureIds: _strList(map['featureIds']),
      businessRuleIds: _strList(map['businessRuleIds']),
      businessObjectIds: _strList(map['businessObjectIds']),
      scenarios: _parseList(map['scenarios'], ReverseSpecBddScenario.fromJson),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Capacité comportementale BDD regroupant des exigences (`bdd/<slug-bc>.bdd.json`).
@immutable
class ReverseSpecBddCapability {
  /// Construit une capacité BDD.
  ReverseSpecBddCapability({
    required this.id,
    this.capabilityId = '',
    required this.name,
    this.description = '',
    List<ReverseSpecBddRequirement> requirements =
        const <ReverseSpecBddRequirement>[],
  }) : requirements = List<ReverseSpecBddRequirement>.unmodifiable(requirements);

  /// Identifiant local de la capacité BDD.
  final String id;

  /// Référence vers la capacité macro (`cap-...`).
  final String capabilityId;

  /// Nom de la capacité.
  final String name;

  /// Description fonctionnelle.
  final String description;

  /// Exigences détenues par cette capacité.
  final List<ReverseSpecBddRequirement> requirements;

  /// Désérialise depuis JSON.
  factory ReverseSpecBddCapability.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecBddCapability(
      id: _str(map['id']).isEmpty
          ? 'bdd_cap_${name.hashCode.abs()}'
          : _str(map['id']),
      capabilityId: _str(map['capabilityId']),
      name: name.isEmpty ? 'Capacité' : name,
      description: _str(map['description']),
      requirements: _parseList(
        map['requirements'],
        ReverseSpecBddRequirement.fromJson,
      ),
    );
  }
}

/// Cas de test unitaire relevé ou proposé par l'audit (`tddSuites[].cases[]`).
@immutable
class ReverseSpecTddCase {
  /// Construit un cas de test audité.
  ReverseSpecTddCase({
    required this.id,
    required this.title,
    this.status = '',
    this.arrange = '',
    this.act = '',
    this.outcomeKind = '',
    this.assertExpected = '',
    this.expectedErrorMessage = '',
    this.fixtureId = '',
    List<String> businessRuleIds = const <String>[],
    List<String> requirementIds = const <String>[],
    List<String> evidenceIds = const <String>[],
  }) : businessRuleIds = List<String>.unmodifiable(businessRuleIds),
       requirementIds = List<String>.unmodifiable(requirementIds),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`tc-...`).
  final String id;

  /// Comportement unitaire vérifié.
  final String title;

  /// `existing` (test présent dans le dépôt) ou `missing` (à écrire).
  final String status;

  /// Préparation du contexte.
  final String arrange;

  /// Opération testée.
  final String act;

  /// Nature du résultat (`returnsValue`, `rejectsWithError`…).
  final String outcomeKind;

  /// Résultat exact vérifié.
  final String assertExpected;

  /// Message ou code d'erreur attendu en cas de rejet.
  final String expectedErrorMessage;

  /// Jeu du même fichier à utiliser (`fix-...`).
  final String fixtureId;

  /// Règles métier vérifiées.
  final List<String> businessRuleIds;

  /// Exigences BDD vérifiées (`req-...`).
  final List<String> requirementIds;

  /// Preuves : le test existant, ou le code qui reste à tester.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecTddCase.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final title = _str(map['title']).isEmpty
        ? _str(map['name'])
        : _str(map['title']);
    return ReverseSpecTddCase(
      id: _str(map['id']).isEmpty ? 'tc_${title.hashCode.abs()}' : _str(map['id']),
      title: title.isEmpty ? 'Cas de test' : title,
      status: _str(map['status']).toLowerCase(),
      arrange: _str(map['arrange']),
      act: _str(map['act']),
      outcomeKind: _str(map['outcomeKind']),
      assertExpected: _str(map['assertExpected']),
      expectedErrorMessage: _str(map['expectedErrorMessage']),
      fixtureId: _str(map['fixtureId']),
      businessRuleIds: _strList(map['businessRuleIds']),
      requirementIds: _strList(map['requirementIds']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Jeu de données relevé dans le dépôt (`bdd/<slug-bc>.bdd.json -> fixtures[]`).
@immutable
class ReverseSpecFixture {
  /// Construit un jeu de données audité.
  ReverseSpecFixture({
    required this.id,
    required this.name,
    this.kind = '',
    this.completeness = '',
    this.businessObjectId = '',
    this.description = '',
    this.expectedValid = true,
    this.expectedErrorMessage = '',
    this.assessment = 'observed',
    Map<String, Object?> payload = const <String, Object?>{},
    List<String> businessRuleIds = const <String>[],
    List<String> featureIds = const <String>[],
    List<String> evidenceIds = const <String>[],
  }) : payload = Map<String, Object?>.unmodifiable(payload),
       businessRuleIds = List<String>.unmodifiable(businessRuleIds),
       featureIds = List<String>.unmodifiable(featureIds),
       evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant (`fix-...`).
  final String id;

  /// Situation représentée.
  final String name;

  /// Nature (`nominal`, `boundary`, `invalid`, `permission`, `lifecycle`).
  final String kind;

  /// `complete` (enregistrement entier) ou `partial`.
  final String completeness;

  /// Objet métier représenté (`obj-...`).
  final String businessObjectId;

  /// Particularité du jeu.
  final String description;

  /// Vrai si le système accepte ces données.
  final bool expectedValid;

  /// Message ou code d'erreur attendu en cas de refus.
  final String expectedErrorMessage;

  /// Niveau de certitude.
  final String assessment;

  /// Données exactes.
  final Map<String, Object?> payload;

  /// Règles exercées.
  final List<String> businessRuleIds;

  /// Features qui utilisent le jeu.
  final List<String> featureIds;

  /// Preuves : le fichier de données ou de test.
  final List<String> evidenceIds;

  /// Désérialise depuis JSON.
  factory ReverseSpecFixture.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']).isEmpty
        ? _str(map['title'])
        : _str(map['name']);
    final payload = map['payload'];
    return ReverseSpecFixture(
      id: _str(map['id']).isEmpty
          ? 'fix_${name.hashCode.abs()}'
          : _str(map['id']),
      name: name.isEmpty ? 'Jeu d’essai' : name,
      kind: _str(map['kind']),
      completeness: _str(map['completeness']).toLowerCase(),
      businessObjectId: _str(map['businessObjectId']),
      description: _str(map['description']),
      expectedValid: map['expectedValid'] != false,
      expectedErrorMessage: _str(map['expectedErrorMessage']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      payload: payload is Map
          ? {for (final e in payload.entries) '${e.key}': e.value}
          : const <String, Object?>{},
      businessRuleIds: _strList(map['businessRuleIds']),
      featureIds: _strList(map['featureIds']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Suite de tests unitaires auditée (`bdd/<slug-bc>.bdd.json -> tddSuites[]`).
@immutable
class ReverseSpecTddSuite {
  /// Construit une suite de tests auditée.
  ReverseSpecTddSuite({
    required this.id,
    required this.name,
    this.layer = '',
    this.targetObjectId = '',
    this.description = '',
    List<String> featureIds = const <String>[],
    List<ReverseSpecTddCase> cases = const <ReverseSpecTddCase>[],
  }) : featureIds = List<String>.unmodifiable(featureIds),
       cases = List<ReverseSpecTddCase>.unmodifiable(cases);

  /// Identifiant (`tdd-...`).
  final String id;

  /// Nom de l'unité testée.
  final String name;

  /// Nature testée (`calculationFormula`, `domainValidation`, `stateMachine`…).
  final String layer;

  /// Objet métier visé (`obj-...`).
  final String targetObjectId;

  /// Périmètre de la suite.
  final String description;

  /// Features qui portent la suite.
  final List<String> featureIds;

  /// Cas de test, dans l'ordre d'écriture conseillé.
  final List<ReverseSpecTddCase> cases;

  /// Désérialise depuis JSON.
  factory ReverseSpecTddSuite.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    return ReverseSpecTddSuite(
      id: _str(map['id']).isEmpty ? 'tdd_${name.hashCode.abs()}' : _str(map['id']),
      name: name.isEmpty ? 'Suite TDD' : name,
      layer: _str(map['layer']),
      targetObjectId: _str(map['targetObjectId']),
      description: _str(map['description']),
      featureIds: _strList(map['featureIds']),
      cases: _parseList(map['cases'], ReverseSpecTddCase.fromJson),
    );
  }
}

/// Fichier BDD complet d'un Bounded Context (`bdd/<slug-bc>.bdd.json`).
@immutable
class ReverseSpecBddFile {
  /// Construit un fichier BDD chargé.
  ReverseSpecBddFile({
    required this.boundedContextId,
    required this.slug,
    required this.sourcePath,
    List<ReverseSpecBddCapability> capabilities =
        const <ReverseSpecBddCapability>[],
    List<ReverseSpecTddSuite> tddSuites = const <ReverseSpecTddSuite>[],
    List<ReverseSpecFixture> fixtures = const <ReverseSpecFixture>[],
    List<ReverseSpecEvidence> evidence = const <ReverseSpecEvidence>[],
    List<ReverseSpecOpenQuestion> openQuestions =
        const <ReverseSpecOpenQuestion>[],
  }) : capabilities = List<ReverseSpecBddCapability>.unmodifiable(capabilities),
       tddSuites = List<ReverseSpecTddSuite>.unmodifiable(tddSuites),
       fixtures = List<ReverseSpecFixture>.unmodifiable(fixtures),
       evidence = List<ReverseSpecEvidence>.unmodifiable(evidence),
       openQuestions = List<ReverseSpecOpenQuestion>.unmodifiable(openQuestions);

  /// Identifiant du Bounded Context associé.
  final String boundedContextId;

  /// Slug du contexte.
  final String slug;

  /// Chemin source du fichier chargé.
  final String sourcePath;

  /// Capacités et leurs exigences/scénarios BDD.
  final List<ReverseSpecBddCapability> capabilities;

  /// Suites de tests unitaires existantes ou à écrire.
  final List<ReverseSpecTddSuite> tddSuites;

  /// Jeux de données relevés dans les tests du dépôt.
  final List<ReverseSpecFixture> fixtures;

  /// Preuves locales au fichier BDD.
  final List<ReverseSpecEvidence> evidence;

  /// Questions ouvertes BDD (comportements, refus ou limites non prouvés).
  final List<ReverseSpecOpenQuestion> openQuestions;

  /// Nombre total d'exigences dans ce fichier BDD.
  int get requirementsCount => capabilities.fold<int>(
    0,
    (sum, cap) => sum + cap.requirements.length,
  );

  /// Nombre total de cas de test unitaires dans ce fichier.
  int get tddCasesCount =>
      tddSuites.fold<int>(0, (sum, suite) => sum + suite.cases.length);

  /// Nombre total de scénarios dans ce fichier BDD.
  int get scenariosCount => capabilities.fold<int>(
    0,
    (sum, cap) => sum +
        cap.requirements.fold<int>(0, (rSum, req) => rSum + req.scenarios.length),
  );

  /// Désérialise depuis JSON.
  factory ReverseSpecBddFile.fromJson(
    Map<String, dynamic> map, {
    required String sourcePath,
    String fallbackBcId = '',
    String fallbackSlug = '',
  }) {
    final audit = map['audit'] is Map
        ? map['audit'] as Map
        : const <Object?, Object?>{};
    final bcId = _str(audit['boundedContextId']).isNotEmpty
        ? _str(audit['boundedContextId'])
        : fallbackBcId;
    final slug = _str(audit['slug']).isNotEmpty
        ? _str(audit['slug'])
        : (fallbackSlug.isNotEmpty ? fallbackSlug : _slugify(bcId));
    return ReverseSpecBddFile(
      boundedContextId: bcId,
      slug: slug,
      sourcePath: sourcePath,
      capabilities: _parseList(
        map['capabilities'],
        ReverseSpecBddCapability.fromJson,
      ),
      tddSuites: _parseList(map['tddSuites'], ReverseSpecTddSuite.fromJson),
      fixtures: _parseList(map['fixtures'], ReverseSpecFixture.fromJson),
      evidence: _parseList(map['evidence'], ReverseSpecEvidence.fromJson),
      openQuestions: _parseList(
        map['openQuestions'],
        ReverseSpecOpenQuestion.fromJson,
      ),
    );
  }
}

/// Entrée du catalogue d'étapes BDD (`bdd/step-catalog.json`).
@immutable
class ReverseSpecStepCatalogEntry {
  /// Construit une entrée de catalogue d'étapes auditée.
  ReverseSpecStepCatalogEntry({
    required this.id,
    required this.keyword,
    required this.pattern,
    List<String> glossaryTermIds = const <String>[],
    List<String> boundedContextIds = const <String>[],
    List<String> consideredExistingStepIds = const <String>[],
    this.notes = '',
  }) : glossaryTermIds = List<String>.unmodifiable(glossaryTermIds),
       boundedContextIds = List<String>.unmodifiable(boundedContextIds),
       consideredExistingStepIds = List<String>.unmodifiable(
         consideredExistingStepIds,
       );

  /// Identifiant (`step-...`).
  final String id;

  /// Mot-clé canonique (`GIVEN`, `WHEN`, `THEN`).
  final String keyword;

  /// Phrase paramétrée réutilisable.
  final String pattern;

  /// Termes du glossaire employés.
  final List<String> glossaryTermIds;

  /// Bounded Contexts utilisant cette étape.
  final List<String> boundedContextIds;

  /// Étapes existantes envisagées avant création.
  final List<String> consideredExistingStepIds;

  /// Note descriptive.
  final String notes;

  /// Désérialise depuis JSON.
  factory ReverseSpecStepCatalogEntry.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final pattern = _str(map['pattern']);
    return ReverseSpecStepCatalogEntry(
      id: _str(map['id']).isEmpty
          ? 'step_${pattern.hashCode.abs()}'
          : _str(map['id']),
      keyword: _str(map['keyword']).isEmpty ? 'GIVEN' : _str(map['keyword']),
      pattern: pattern.isEmpty ? 'étape réutilisable' : pattern,
      glossaryTermIds: _strList(map['glossaryTermIds']),
      boundedContextIds: _strList(map['boundedContextIds']),
      consideredExistingStepIds: _strList(map['consideredExistingStepIds']),
      notes: _str(map['notes']),
    );
  }
}

/// Bundle complet chargé depuis un dossier d'audit de reverse engineering.
@immutable
class ReverseSpecBundle {
  /// Construit un bundle complet prêt pour la sélection et l'import.
  ReverseSpecBundle({
    required this.sourceLocation,
    required this.audit,
    List<ReverseSpecDomain> domains = const <ReverseSpecDomain>[],
    List<ReverseSpecBoundedContext> boundedContexts =
        const <ReverseSpecBoundedContext>[],
    List<ReverseSpecSystem> systems = const <ReverseSpecSystem>[],
    List<ReverseSpecInitiative> initiatives = const <ReverseSpecInitiative>[],
    List<ReverseSpecCapability> capabilities = const <ReverseSpecCapability>[],
    List<ReverseSpecPersona> personas = const <ReverseSpecPersona>[],
    List<ReverseSpecRole> roles = const <ReverseSpecRole>[],
    List<ReverseSpecBusinessRule> macroBusinessRules =
        const <ReverseSpecBusinessRule>[],
    Map<String, ReverseSpecContextFile> contextFilesByBcId =
        const <String, ReverseSpecContextFile>{},
    Map<String, ReverseSpecBddFile> bddFilesByBcId =
        const <String, ReverseSpecBddFile>{},
    List<ReverseSpecGlossaryTerm> glossaryTerms =
        const <ReverseSpecGlossaryTerm>[],
    List<ReverseSpecOpenQuestion> glossaryOpenQuestions =
        const <ReverseSpecOpenQuestion>[],
    List<ReverseSpecOpenQuestion> openQuestions =
        const <ReverseSpecOpenQuestion>[],
    List<ReverseSpecStepCatalogEntry> stepCatalogEntries =
        const <ReverseSpecStepCatalogEntry>[],
    Map<String, ReverseSpecEvidence> evidenceById =
        const <String, ReverseSpecEvidence>{},
    List<ReverseSpecCoverageEntry> coverage = const <ReverseSpecCoverageEntry>[],
    List<ReverseSpecContextMapRelation> contextMapRelations =
        const <ReverseSpecContextMapRelation>[],
    List<ReverseSpecDependency> dependencies = const <ReverseSpecDependency>[],
    List<ReverseSpecCrossContextFlow> crossContextFlows =
        const <ReverseSpecCrossContextFlow>[],
    ReverseSpecC4Model? c4Model,
    List<ReverseSpecObjectExclusion> objectExclusions =
        const <ReverseSpecObjectExclusion>[],
    this.backend,
    this.backendNote = '',
    List<String> warnings = const <String>[],
  }) : objectExclusions = List<ReverseSpecObjectExclusion>.unmodifiable(
         objectExclusions,
       ),
       domains = List<ReverseSpecDomain>.unmodifiable(domains),
       boundedContexts = List<ReverseSpecBoundedContext>.unmodifiable(
         boundedContexts,
       ),
       systems = List<ReverseSpecSystem>.unmodifiable(systems),
       initiatives = List<ReverseSpecInitiative>.unmodifiable(initiatives),
       capabilities = List<ReverseSpecCapability>.unmodifiable(capabilities),
       personas = List<ReverseSpecPersona>.unmodifiable(personas),
       roles = List<ReverseSpecRole>.unmodifiable(roles),
       macroBusinessRules = List<ReverseSpecBusinessRule>.unmodifiable(
         macroBusinessRules,
       ),
       contextFilesByBcId = Map<String, ReverseSpecContextFile>.unmodifiable(
         contextFilesByBcId,
       ),
       bddFilesByBcId = Map<String, ReverseSpecBddFile>.unmodifiable(
         bddFilesByBcId,
       ),
       glossaryTerms = List<ReverseSpecGlossaryTerm>.unmodifiable(glossaryTerms),
       glossaryOpenQuestions = List<ReverseSpecOpenQuestion>.unmodifiable(
         glossaryOpenQuestions,
       ),
       openQuestions = List<ReverseSpecOpenQuestion>.unmodifiable(openQuestions),
       stepCatalogEntries = List<ReverseSpecStepCatalogEntry>.unmodifiable(
         stepCatalogEntries,
       ),
       evidenceById = Map<String, ReverseSpecEvidence>.unmodifiable(
         evidenceById,
       ),
       coverage = List<ReverseSpecCoverageEntry>.unmodifiable(coverage),
       contextMapRelations = List<ReverseSpecContextMapRelation>.unmodifiable(
         contextMapRelations,
       ),
       dependencies = List<ReverseSpecDependency>.unmodifiable(dependencies),
       crossContextFlows = List<ReverseSpecCrossContextFlow>.unmodifiable(
         crossContextFlows,
       ),
       c4Model = c4Model ?? ReverseSpecC4Model.empty,
       warnings = List<String>.unmodifiable(warnings);

  /// Audit Reverse Design Backend du même dépôt, utilisé pour compléter types,
  /// descriptions et contraintes des attributs.
  final ReverseDesignBackendBundle? backend;

  /// Raison pour laquelle [backend] est absent, si elle mérite d'être signalée.
  final String backendNote;

  /// Modèles Backend écartés des objets métier, avec leur justification.
  final List<ReverseSpecObjectExclusion> objectExclusions;

  /// Emplacement source affiché à l'utilisateur (dossier ou libellé).
  final String sourceLocation;

  /// Métadonnées d'audit issues de `index.json`.
  final ReverseSpecAuditMeta audit;

  /// Domaines organisationnels.
  final List<ReverseSpecDomain> domains;

  /// Bounded Contexts recensés.
  final List<ReverseSpecBoundedContext> boundedContexts;

  /// Systèmes / applicatifs globaux.
  final List<ReverseSpecSystem> systems;

  /// Initiatives globales.
  final List<ReverseSpecInitiative> initiatives;

  /// Capacités macro globales.
  final List<ReverseSpecCapability> capabilities;

  /// Personas globaux.
  final List<ReverseSpecPersona> personas;

  /// Rôles globaux.
  final List<ReverseSpecRole> roles;

  /// RG macro transverses issues de `index.json`.
  final List<ReverseSpecBusinessRule> macroBusinessRules;

  /// Fichiers détaillés chargés par `boundedContextId`.
  final Map<String, ReverseSpecContextFile> contextFilesByBcId;

  /// Fichiers BDD chargés par `boundedContextId`.
  final Map<String, ReverseSpecBddFile> bddFilesByBcId;

  /// Termes du glossaire métier BDD (`bdd/glossary.json`).
  final List<ReverseSpecGlossaryTerm> glossaryTerms;

  /// Questions ouvertes / conflits de vocabulaire issus de `bdd/glossary.json`.
  final List<ReverseSpecOpenQuestion> glossaryOpenQuestions;

  /// Questions ouvertes transverses issues de `index.json`.
  final List<ReverseSpecOpenQuestion> openQuestions;

  /// Entrées du catalogue d'étapes BDD (`bdd/step-catalog.json`).
  final List<ReverseSpecStepCatalogEntry> stepCatalogEntries;

  /// Index global consolidé de toutes les preuves source (`ev-...`).
  final Map<String, ReverseSpecEvidence> evidenceById;

  /// Couverture d'audit (`inspected` / `excluded` / `notInspected`).
  final List<ReverseSpecCoverageEntry> coverage;

  /// Relations Context Map DDD (`index.json -> contextMapRelations`).
  final List<ReverseSpecContextMapRelation> contextMapRelations;

  /// Dépendances techniques (`index.json -> dependencies`).
  final List<ReverseSpecDependency> dependencies;

  /// Flux Event Storming / couplages inter-contextes (`index.json -> crossContextFlows`).
  final List<ReverseSpecCrossContextFlow> crossContextFlows;

  /// Modèle C4 global (`index.json -> c4Model`).
  final ReverseSpecC4Model c4Model;

  /// Nombre d'étapes réutilisables recensées dans `bdd/step-catalog.json`.
  int get stepCatalogCount => stepCatalogEntries.length;

  /// Avertissements non bloquants rencontrés au chargement.
  final List<String> warnings;

  /// Formate les références concises (`path:start-end (symbol)`) résolues pour [evidenceIds].
  List<String> resolveEvidenceRefs(List<String> evidenceIds) => [
    for (final id in evidenceIds)
      if (evidenceById[id] case final ev?) ev.compactRef,
  ];

  /// Features qui portent [suite], à défaut celles des règles qu'elle vérifie.
  Set<String> featureIdsOfTddSuite(ReverseSpecTddSuite suite) {
    if (suite.featureIds.isNotEmpty) return suite.featureIds.toSet();
    return _featureIdsOfRules({
      for (final testCase in suite.cases) ...testCase.businessRuleIds,
    });
  }

  /// Features qui utilisent [fixture], à défaut celles des règles exercées.
  Set<String> featureIdsOfFixture(ReverseSpecFixture fixture) =>
      fixture.featureIds.isNotEmpty
      ? fixture.featureIds.toSet()
      : _featureIdsOfRules(fixture.businessRuleIds.toSet());

  Set<String> _featureIdsOfRules(Set<String> ruleIds) => <String>{
    for (final ctx in contextFilesByBcId.values)
      for (final rule in ctx.businessRules)
        if (ruleIds.contains(rule.id)) ...rule.featureIds,
  };

  /// Première preuve de nature `test` citée par [testCase], s'il y en a une.
  ReverseSpecEvidence? testEvidenceOf(ReverseSpecTddCase testCase) => testCase
      .evidenceIds
      .map((id) => evidenceById[id])
      .nonNulls
      .where((evidence) => evidence.kind == 'test')
      .firstOrNull;

  /// Retourne les identifiants de Bounded Contexts voisins liés aux [selectedBcIds]
  /// (via `contextMapRelations`, `dependencies` ou `crossContextReferences`) qui
  /// ne figurent pas encore dans [selectedBcIds].
  Set<String> missingNeighborBcIdsFor(Set<String> selectedBcIds) {
    final knownBcIds = {for (final bc in boundedContexts) bc.id};
    final missing = <String>{};
    for (final rel in contextMapRelations) {
      if (selectedBcIds.contains(rel.upstreamContextId) &&
          knownBcIds.contains(rel.downstreamContextId) &&
          !selectedBcIds.contains(rel.downstreamContextId)) {
        missing.add(rel.downstreamContextId);
      }
      if (selectedBcIds.contains(rel.downstreamContextId) &&
          knownBcIds.contains(rel.upstreamContextId) &&
          !selectedBcIds.contains(rel.upstreamContextId)) {
        missing.add(rel.upstreamContextId);
      }
    }
    for (final flow in crossContextFlows) {
      if (selectedBcIds.contains(flow.sourceContextId) &&
          knownBcIds.contains(flow.targetContextId) &&
          !selectedBcIds.contains(flow.targetContextId)) {
        missing.add(flow.targetContextId);
      }
      if (selectedBcIds.contains(flow.targetContextId) &&
          knownBcIds.contains(flow.sourceContextId) &&
          !selectedBcIds.contains(flow.sourceContextId)) {
        missing.add(flow.sourceContextId);
      }
    }
    for (final bcId in selectedBcIds) {
      final ctx = contextFilesByBcId[bcId];
      if (ctx == null) continue;
      for (final ref in ctx.crossContextReferences) {
        if (knownBcIds.contains(ref.targetBoundedContextId) &&
            !selectedBcIds.contains(ref.targetBoundedContextId)) {
          missing.add(ref.targetBoundedContextId);
        }
      }
    }
    return missing;
  }

  /// Nombre total dédupliqué de questions ouvertes sur l'ensemble du bundle
  /// (`index.json`, `bounded-contexts/*.json`, `bdd/glossary.json`, `bdd/*.bdd.json`).
  int get totalOpenQuestionsCount {
    final ids = <String>{
      for (final q in openQuestions) q.id,
      for (final q in glossaryOpenQuestions) q.id,
      for (final ctx in contextFilesByBcId.values)
        for (final q in ctx.openQuestions) q.id,
      for (final bdd in bddFilesByBcId.values)
        for (final q in bdd.openQuestions) q.id,
    };
    return ids.length;
  }

  /// Nombre dédupliqué de questions ouvertes rattachées au Bounded Context [bcId].
  int openQuestionsCountForBc(String bcId) {
    final ids = <String>{};
    final ctx = contextFilesByBcId[bcId];
    if (ctx != null) {
      for (final q in ctx.openQuestions) {
        ids.add(q.id);
      }
    }
    final bdd = bddFilesByBcId[bcId];
    if (bdd != null) {
      for (final q in bdd.openQuestions) {
        ids.add(q.id);
      }
    }
    final localArtifactIds = <String>{
      bcId,
      if (ctx != null) ...[
        for (final o in ctx.businessObjects) o.id,
        for (final r in ctx.businessRules) r.id,
        for (final f in ctx.features) f.id,
        for (final e in ctx.domainEvents) e.id,
      ],
    };
    for (final q in openQuestions) {
      if (q.relatedIds.any(localArtifactIds.contains)) {
        ids.add(q.id);
      }
    }
    return ids.length;
  }

  /// Recherche un Bounded Context par son identifiant.
  ReverseSpecBoundedContext? boundedContextById(String id) {
    for (final bc in boundedContexts) {
      if (bc.id == id) return bc;
    }
    return null;
  }

  /// Nom du premier domaine associé à [bc], ou chaîne vide.
  String primaryDomainNameFor(ReverseSpecBoundedContext bc) {
    for (final domId in bc.domainIds) {
      for (final d in domains) {
        if (d.id == domId) return d.name;
      }
    }
    final ctxFile = contextFilesByBcId[bc.id];
    if (ctxFile != null && ctxFile.domains.isNotEmpty) {
      return ctxFile.domains.first.name;
    }
    return '';
  }
}

/// Flux ou couplage inter-contextes issu de `index.json -> crossContextFlows`.
@immutable
class ReverseSpecCrossContextFlow {
  /// Construit un flux inter-contextes audité.
  ReverseSpecCrossContextFlow({
    required this.id,
    required this.name,
    this.sourceContextId = '',
    this.triggerEventId = '',
    this.targetContextId = '',
    this.targetCommand = '',
    this.policy = '',
    this.description = '',
    this.assessment = 'observed',
    List<String> evidenceIds = const <String>[],
  }) : evidenceIds = List<String>.unmodifiable(evidenceIds);

  /// Identifiant stable (`ccflow-...`).
  final String id;

  /// Libellé métier du flux inter-contextes.
  final String name;

  /// Identifiant du Bounded Context source.
  final String sourceContextId;

  /// Identifiant de l'événement déclencheur éventuel.
  final String triggerEventId;

  /// Identifiant du Bounded Context cible.
  final String targetContextId;

  /// Commande ou action exécutée côté cible.
  final String targetCommand;

  /// Politique métier / règle d'intégration liant source et cible.
  final String policy;

  /// Description explicative du couplage.
  final String description;

  /// Niveau de certitude (`observed`, `inferred`, `documentedOnly`).
  final String assessment;

  /// Preuves source associées (`ev-...`).
  final List<String> evidenceIds;

  /// Désérialise un flux inter-contextes depuis JSON.
  factory ReverseSpecCrossContextFlow.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final name = _str(map['name']);
    final id = _str(map['id']).isNotEmpty
        ? _str(map['id'])
        : 'ccflow-${name.hashCode.abs()}';
    return ReverseSpecCrossContextFlow(
      id: id,
      name: name.isNotEmpty ? name : id,
      sourceContextId: _str(map['sourceContextId']),
      triggerEventId: _str(map['triggerEventId']),
      targetContextId: _str(map['targetContextId']),
      targetCommand: _str(map['targetCommand']),
      policy: _str(map['policy']),
      description: _str(map['description']),
      assessment: _str(map['assessment']).isEmpty
          ? 'observed'
          : _str(map['assessment']),
      evidenceIds: _strList(map['evidenceIds']),
    );
  }
}

/// Options contrôlant quels ateliers d'initialisation du projet sont alimentés
/// lors de l'import Reverse Spec.
@immutable
class ReverseSpecImportOptions {
  /// Construit les options d'import (tous les ateliers actifs par défaut,
  /// sauf [importInboundEndpoints] qui reste opt-in).
  const ReverseSpecImportOptions({
    this.createNewProject = true,
    this.importVision = true,
    this.importLexicon = true,
    this.importSpecifications = true,
    this.importEventStorming = true,
    this.importImpactAnalysis = true,
    this.importBusinessObjects = true,
    this.importOpenQuestions = true,
    this.importBusinessRules = true,
    this.importQaFixtures = true,
    this.importBddGherkin = true,
    this.importTddSuites = true,
    this.importDesignCatalog = true,
    this.importInboundEndpoints = false,
    this.acceptedAuditRuleKeys = const <String>{},
  });

  /// Si `true`, crée un nouveau projet ; sinon fusionne dans le projet actif.
  final bool createNewProject;

  /// Alimenter l'étape 1 (Vision & Acteurs).
  final bool importVision;

  /// Alimenter l'étape 2 (Lexique métier partagé au niveau projet).
  final bool importLexicon;

  /// Alimenter l'étape 3 (Cahier des charges : modules, exigences `EXF` & Use Cases).
  final bool importSpecifications;

  /// Alimenter l'étape 4 (Event Storming DSL v1.0).
  final bool importEventStorming;

  /// Alimenter l'étape 5 (Recherche d'impact & dépendances).
  final bool importImpactAnalysis;

  /// Alimenter l'étape 6 (Objets métier).
  final bool importBusinessObjects;

  /// Alimenter l'étape 7 (Example Mapping : règles, exemples & questions ouvertes)
  /// et les `ambiguousTerms` du Lexique (questions du glossaire).
  final bool importOpenQuestions;

  /// Alimenter l'étape 8 (Règles de gestion).
  final bool importBusinessRules;

  /// Alimenter l'étape QA 1 (Fixtures de test `FIX-xxx` depuis les arguments BDD).
  final bool importQaFixtures;

  /// Alimenter le Wizard BDD / Gherkin (QA étape 2 + catalogue d'étapes).
  final bool importBddGherkin;

  /// Alimenter l'étape QA 3 (Suites TDD existantes et à écrire).
  final bool importTddSuites;

  /// Fusionner de manière non destructive l'urbanisme (Domaines, Bounded Contexts,
  /// Context Map DDD, Dépendances, Applicatifs, Capabilities, Modèle C4) dans
  /// le Catalogue Design (`DomainCatalog`).
  final bool importDesignCatalog;

  /// Pré-remplir de manière opt-in l'éditeur « Endpoints entrants »
  /// (`DomainInboundEndpoints`) à partir des routes REST recensées dans
  /// `exposedApis` (décoché par défaut ; ne remplace jamais une route existante).
  final bool importInboundEndpoints;

  /// Règles divergentes pour lesquelles l'utilisateur prend la version de
  /// l'audit. Propre à un import : jamais mémorisé pour un rejeu.
  final Set<String> acceptedAuditRuleKeys;

  /// Options mémorisées avec le chemin disque pour un rejeu à l'identique.
  Map<String, Object?> toReplayOptions() => <String, Object?>{
    'createNewProject': createNewProject,
    'importVision': importVision,
    'importLexicon': importLexicon,
    'importSpecifications': importSpecifications,
    'importEventStorming': importEventStorming,
    'importImpactAnalysis': importImpactAnalysis,
    'importBusinessObjects': importBusinessObjects,
    'importOpenQuestions': importOpenQuestions,
    'importBusinessRules': importBusinessRules,
    'importQaFixtures': importQaFixtures,
    'importBddGherkin': importBddGherkin,
    'importTddSuites': importTddSuites,
    'importDesignCatalog': importDesignCatalog,
    'importInboundEndpoints': importInboundEndpoints,
  };

  /// Retourne une copie modifiée.
  ReverseSpecImportOptions copyWith({
    bool? createNewProject,
    bool? importVision,
    bool? importLexicon,
    bool? importSpecifications,
    bool? importEventStorming,
    bool? importImpactAnalysis,
    bool? importBusinessObjects,
    bool? importOpenQuestions,
    bool? importBusinessRules,
    bool? importQaFixtures,
    bool? importBddGherkin,
    bool? importTddSuites,
    bool? importDesignCatalog,
    bool? importInboundEndpoints,
    Set<String>? acceptedAuditRuleKeys,
  }) => ReverseSpecImportOptions(
    createNewProject: createNewProject ?? this.createNewProject,
    importVision: importVision ?? this.importVision,
    importLexicon: importLexicon ?? this.importLexicon,
    importSpecifications: importSpecifications ?? this.importSpecifications,
    importEventStorming: importEventStorming ?? this.importEventStorming,
    importImpactAnalysis: importImpactAnalysis ?? this.importImpactAnalysis,
    importBusinessObjects: importBusinessObjects ?? this.importBusinessObjects,
    importOpenQuestions: importOpenQuestions ?? this.importOpenQuestions,
    importBusinessRules: importBusinessRules ?? this.importBusinessRules,
    importQaFixtures: importQaFixtures ?? this.importQaFixtures,
    importBddGherkin: importBddGherkin ?? this.importBddGherkin,
    importTddSuites: importTddSuites ?? this.importTddSuites,
    importDesignCatalog: importDesignCatalog ?? this.importDesignCatalog,
    importInboundEndpoints:
        importInboundEndpoints ?? this.importInboundEndpoints,
    acceptedAuditRuleKeys: acceptedAuditRuleKeys ?? this.acceptedAuditRuleKeys,
  );
}

/// Feature planifiée dans le plan d'import avant génération du projet.
@immutable
class ReverseSpecFeaturePlan {
  /// Construit une feature planifiée.
  ReverseSpecFeaturePlan({
    required this.id,
    required this.code,
    required this.name,
    this.description = '',
    this.targetRelease = 'MVP',
    this.priority = RequirementPriority.must,
    List<String> boundedContextIds = const <String>[],
    List<String> sourceFeatureIds = const <String>[],
  }) : boundedContextIds = List<String>.unmodifiable(boundedContextIds),
       sourceFeatureIds = List<String>.unmodifiable(sourceFeatureIds);

  /// Identifiant stable temporaire dans le plan.
  final String id;

  /// Code court (`FEAT-01`…).
  final String code;

  /// Nom lisible de la feature.
  final String name;

  /// Description fonctionnelle.
  final String description;

  /// Jalon cible (`MVP`, `Lot 1`…).
  final String targetRelease;

  /// Priorité MoSCoW.
  final RequirementPriority priority;

  /// Identifiants des Bounded Contexts couverts par cette feature.
  final List<String> boundedContextIds;

  /// Identifiants des features d'audit (`feat-...`) explicitement rattachées.
  final List<String> sourceFeatureIds;

  /// Retourne une copie modifiée.
  ReverseSpecFeaturePlan copyWith({
    String? id,
    String? code,
    String? name,
    String? description,
    String? targetRelease,
    RequirementPriority? priority,
    List<String>? boundedContextIds,
    List<String>? sourceFeatureIds,
  }) => ReverseSpecFeaturePlan(
    id: id ?? this.id,
    code: code ?? this.code,
    name: name ?? this.name,
    description: description ?? this.description,
    targetRelease: targetRelease ?? this.targetRelease,
    priority: priority ?? this.priority,
    boundedContextIds: boundedContextIds ?? this.boundedContextIds,
    sourceFeatureIds: sourceFeatureIds ?? this.sourceFeatureIds,
  );
}

/// Initiative planifiée regroupant une ou plusieurs [ReverseSpecFeaturePlan].
@immutable
class ReverseSpecInitiativePlan {
  /// Construit une initiative planifiée.
  ReverseSpecInitiativePlan({
    required this.id,
    required this.code,
    required this.name,
    this.description = '',
    this.priority = RequirementPriority.must,
    List<String> boundedContextIds = const <String>[],
    List<ReverseSpecFeaturePlan> features = const <ReverseSpecFeaturePlan>[],
  }) : boundedContextIds = List<String>.unmodifiable(boundedContextIds),
       features = List<ReverseSpecFeaturePlan>.unmodifiable(features);

  /// Identifiant stable temporaire dans le plan.
  final String id;

  /// Code court (`INIT-01`…).
  final String code;

  /// Intitulé de l'initiative.
  final String name;

  /// Objectif produit.
  final String description;

  /// Priorité MoSCoW.
  final RequirementPriority priority;

  /// Bounded Contexts rattachés à cette initiative.
  final List<String> boundedContextIds;

  /// Features appartenant à cette initiative.
  final List<ReverseSpecFeaturePlan> features;

  /// Retourne une copie modifiée.
  ReverseSpecInitiativePlan copyWith({
    String? id,
    String? code,
    String? name,
    String? description,
    RequirementPriority? priority,
    List<String>? boundedContextIds,
    List<ReverseSpecFeaturePlan>? features,
  }) => ReverseSpecInitiativePlan(
    id: id ?? this.id,
    code: code ?? this.code,
    name: name ?? this.name,
    description: description ?? this.description,
    priority: priority ?? this.priority,
    boundedContextIds: boundedContextIds ?? this.boundedContextIds,
    features: features ?? this.features,
  );
}

/// Plan complet d'import éditable (déterministe ou affiné par IA) avant création
/// ou enrichissement du projet SuperSpecForge.
@immutable
class ReverseSpecImportPlan {
  /// Construit un plan d'import immuable.
  ReverseSpecImportPlan({
    required this.projectName,
    this.projectSummary = '',
    Set<String> selectedBoundedContextIds = const <String>{},
    List<ReverseSpecInitiativePlan> initiatives =
        const <ReverseSpecInitiativePlan>[],
    this.aiSummary = '',
  }) : selectedBoundedContextIds = Set<String>.unmodifiable(
         selectedBoundedContextIds,
       ),
       initiatives = List<ReverseSpecInitiativePlan>.unmodifiable(initiatives);

  /// Nom du projet cible.
  final String projectName;

  /// Synthèse / idée initiale du projet cible.
  final String projectSummary;

  /// Identifiants des Bounded Contexts retenus pour l'import.
  final Set<String> selectedBoundedContextIds;

  /// Initiatives et features planifiées.
  final List<ReverseSpecInitiativePlan> initiatives;

  /// Dernier commentaire de structuration produit par l'assistant IA.
  final String aiSummary;

  /// Nombre total de features planifiées sur toutes les initiatives.
  int get totalFeaturesCount =>
      initiatives.fold<int>(0, (sum, init) => sum + init.features.length);

  /// Retourne une copie modifiée.
  ReverseSpecImportPlan copyWith({
    String? projectName,
    String? projectSummary,
    Set<String>? selectedBoundedContextIds,
    List<ReverseSpecInitiativePlan>? initiatives,
    String? aiSummary,
  }) => ReverseSpecImportPlan(
    projectName: projectName ?? this.projectName,
    projectSummary: projectSummary ?? this.projectSummary,
    selectedBoundedContextIds:
        selectedBoundedContextIds ?? this.selectedBoundedContextIds,
    initiatives: initiatives ?? this.initiatives,
    aiSummary: aiSummary ?? this.aiSummary,
  );
}

String _str(Object? raw) => raw is String ? raw.trim() : '';

List<String> _strList(Object? raw) {
  if (raw is! List) return const <String>[];
  return [
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}

List<T> _parseList<T>(Object? raw, T Function(Object? item) parser) {
  if (raw is! List) return <T>[];
  return [for (final item in raw) parser(item)];
}

String _inferActorTypeFromId(String id) {
  final lower = id.trim().toLowerCase();
  if (lower.startsWith('role-')) return 'role';
  if (lower.startsWith('sys-')) return 'system';
  if (lower.contains('cron') || lower.contains('timer')) return 'timer';
  return 'persona';
}

String _slugify(String raw) {
  final lower = raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[àáâãäå]'), 'a')
      .replaceAll(RegExp(r'[ç]'), 'c')
      .replaceAll(RegExp(r'[èéêë]'), 'e')
      .replaceAll(RegExp(r'[ìíîï]'), 'i')
      .replaceAll(RegExp(r'[ñ]'), 'n')
      .replaceAll(RegExp(r'[òóôõö]'), 'o')
      .replaceAll(RegExp(r'[ùúûü]'), 'u')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return lower.isEmpty ? 'contexte' : lower;
}
