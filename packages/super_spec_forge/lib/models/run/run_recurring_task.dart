/// Modèles immuables de gestion des tâches récurrentes Run, de leur usage,
/// de leur scope et de leurs actions organisées en diagramme d'Ishikawa IT
/// ([RunRecurringTask], [RunCatalog]).
library;

import 'package:flutter/foundation.dart';

import 'run_request.dart';

/// Cadence d'exécution d'une tâche récurrente Run.
enum RunTaskCadence {
  /// Exécution continue ou déclenchée par flux temps réel.
  continuous('Continu'),

  /// Exécution toutes les heures.
  hourly('Horaire'),

  /// Exécution quotidienne.
  daily('Quotidienne'),

  /// Exécution hebdomadaire.
  weekly('Hebdomadaire'),

  /// Exécution mensuelle.
  monthly('Mensuelle'),

  /// Exécution trimestrielle.
  quarterly('Trimestrielle'),

  /// Exécution déclenchée sur incident ou alerte.
  onIncident('Sur incident');

  /// Construit une cadence.
  const RunTaskCadence(this.label);

  /// Libellé français affiché dans l'UI.
  final String label;

  /// Désérialise une cadence depuis JSON.
  static RunTaskCadence fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return RunTaskCadence.weekly;
  }
}

/// Niveau de priorité opérationnelle d'une tâche récurrente.
enum RunTaskPriority {
  /// Critique (P1).
  critical('Critique (P1)', 'P1'),

  /// Haute (P2).
  high('Haute (P2)', 'P2'),

  /// Normale (P3).
  medium('Normale (P3)', 'P3'),

  /// Basse (P4).
  low('Basse (P4)', 'P4');

  /// Construit une priorité.
  const RunTaskPriority(this.label, this.shortLabel);

  /// Libellé complet.
  final String label;

  /// Libellé court (badge).
  final String shortLabel;

  /// Désérialise une priorité depuis JSON.
  static RunTaskPriority fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return RunTaskPriority.medium;
  }
}

/// Catégorie d'usage d'une tâche récurrente en exploitation IT.
enum RunTaskUsageKind {
  /// Prévention proactive des pannes et incidents.
  incidentPrevention('Prévention d’incidents', 'Préventif'),

  /// Maintenance, purge et hygiène technique.
  maintenance('Maintenance & hygiène', 'Maintenance'),

  /// Supervision, contrôle des SLO et audit technique.
  monitoringAudit('Supervision & audit SLO', 'Supervision'),

  /// Sécurité, rotation de secrets, certificats et conformité.
  securityCompliance('Sécurité & conformité', 'Sécurité'),

  /// Maîtrise de la capacité, performance et coûts FinOps.
  capacityFinOps('Capacité & FinOps', 'FinOps'),

  /// Sauvegardes, réplication et exercices PRA/PCA.
  backupRecovery('Sauvegarde & PRA/PCA', 'Résilience');

  /// Construit un usage métier/IT.
  const RunTaskUsageKind(this.label, this.shortLabel);

  /// Libellé complet de l'usage.
  final String label;

  /// Libellé compact affiché en badge.
  final String shortLabel;

  /// Désérialise un type d'usage depuis JSON.
  static RunTaskUsageKind fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return RunTaskUsageKind.incidentPrevention;
  }
}

/// Mode d'exécution d'une tâche récurrente.
enum RunTaskExecutionMode {
  /// Exécution humaine guidée par runbook.
  manual('Manuel'),

  /// Exécution assistée par script ou validation humaine.
  semiAutomated('Semi-automatisé'),

  /// Exécution automatisée (CronJob, pipeline, opérateur).
  automated('Automatisé');

  /// Construit un mode d'exécution.
  const RunTaskExecutionMode(this.label);

  /// Libellé affiché dans l'interface.
  final String label;

  /// Désérialise un mode d'exécution depuis JSON.
  static RunTaskExecutionMode fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return RunTaskExecutionMode.semiAutomated;
  }
}

/// Caractérisation complète de l'usage d'une tâche récurrente Run.
@immutable
class RunTaskUsage {
  /// Crée une fiche d'usage.
  const RunTaskUsage({
    this.kind = RunTaskUsageKind.incidentPrevention,
    this.purposeSummary = '',
    this.expectedOutcome = '',
    this.executionMode = RunTaskExecutionMode.semiAutomated,
    this.estimatedDurationMinutes = 15,
    this.ownerRole = 'SRE / Ops',
    this.executionCount = 0,
    this.lastExecutedAt,
    this.lastExecutionNotes = '',
  });

  /// Valeur par défaut.
  static const RunTaskUsage empty = RunTaskUsage();

  /// Catégorie principale d'usage.
  final RunTaskUsageKind kind;

  /// À quoi sert la tâche et quels incidents elle évite.
  final String purposeSummary;

  /// Résultat attendu / critère de conformité en sortie.
  final String expectedOutcome;

  /// Degré d'automatisation.
  final RunTaskExecutionMode executionMode;

  /// Durée moyenne estimée en minutes.
  final int estimatedDurationMinutes;

  /// Rôle ou équipe responsable de l'exécution.
  final String ownerRole;

  /// Nombre d'exécutions enregistrées.
  final int executionCount;

  /// Date UTC de dernière exécution consignée.
  final DateTime? lastExecutedAt;

  /// Compte-rendu succinct de la dernière exécution.
  final String lastExecutionNotes;

  /// Copie modifiée.
  RunTaskUsage copyWith({
    RunTaskUsageKind? kind,
    String? purposeSummary,
    String? expectedOutcome,
    RunTaskExecutionMode? executionMode,
    int? estimatedDurationMinutes,
    String? ownerRole,
    int? executionCount,
    DateTime? lastExecutedAt,
    bool clearLastExecutedAt = false,
    String? lastExecutionNotes,
  }) => RunTaskUsage(
    kind: kind ?? this.kind,
    purposeSummary: purposeSummary ?? this.purposeSummary,
    expectedOutcome: expectedOutcome ?? this.expectedOutcome,
    executionMode: executionMode ?? this.executionMode,
    estimatedDurationMinutes:
        estimatedDurationMinutes ?? this.estimatedDurationMinutes,
    ownerRole: ownerRole ?? this.ownerRole,
    executionCount: executionCount ?? this.executionCount,
    lastExecutedAt: clearLastExecutedAt
        ? null
        : (lastExecutedAt ?? this.lastExecutedAt),
    lastExecutionNotes: lastExecutionNotes ?? this.lastExecutionNotes,
  );

  /// Valide les invariants numériques.
  void validate() {
    if (estimatedDurationMinutes < 0) {
      throw const FormatException(
        'La durée estimée d’une tâche Run doit être positive ou nulle.',
      );
    }
    if (executionCount < 0) {
      throw const FormatException(
        'Le compteur d’exécutions d’une tâche Run doit être positif ou nul.',
      );
    }
  }

  /// Sérialise l'usage en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'purposeSummary': purposeSummary,
    'expectedOutcome': expectedOutcome,
    'executionMode': executionMode.name,
    'estimatedDurationMinutes': estimatedDurationMinutes,
    'ownerRole': ownerRole,
    'executionCount': executionCount,
    'lastExecutedAt': lastExecutedAt?.toUtc().toIso8601String(),
    'lastExecutionNotes': lastExecutionNotes,
  };

  /// Désérialise depuis JSON.
  factory RunTaskUsage.fromJson(Object? raw) {
    if (raw is! Map) return RunTaskUsage.empty;
    final rawDate = raw['lastExecutedAt'];
    final parsedDuration = raw['estimatedDurationMinutes'];
    final parsedCount = raw['executionCount'];
    return RunTaskUsage(
      kind: RunTaskUsageKind.fromJson(raw['kind']),
      purposeSummary: (raw['purposeSummary'] as String? ?? '').trim(),
      expectedOutcome: (raw['expectedOutcome'] as String? ?? '').trim(),
      executionMode: RunTaskExecutionMode.fromJson(raw['executionMode']),
      estimatedDurationMinutes: parsedDuration is int
          ? parsedDuration.clamp(0, 100000)
          : 15,
      ownerRole: (raw['ownerRole'] as String? ?? 'SRE / Ops').trim(),
      executionCount: parsedCount is int ? parsedCount.clamp(0, 10000000) : 0,
      lastExecutedAt: rawDate is String && rawDate.trim().isNotEmpty
          ? DateTime.tryParse(rawDate)?.toUtc()
          : null,
      lastExecutionNotes: (raw['lastExecutionNotes'] as String? ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunTaskUsage &&
      other.kind == kind &&
      other.purposeSummary == purposeSummary &&
      other.expectedOutcome == expectedOutcome &&
      other.executionMode == executionMode &&
      other.estimatedDurationMinutes == estimatedDurationMinutes &&
      other.ownerRole == ownerRole &&
      other.executionCount == executionCount &&
      other.lastExecutedAt == lastExecutedAt &&
      other.lastExecutionNotes == lastExecutionNotes;

  @override
  int get hashCode => Object.hash(
    kind,
    purposeSummary,
    expectedOutcome,
    executionMode,
    estimatedDurationMinutes,
    ownerRole,
    executionCount,
    lastExecutedAt,
    lastExecutionNotes,
  );
}

/// Niveau de portée organisationnelle/technique d'une tâche Run.
enum RunTaskScopeLevel {
  /// Plateforme entière / transverse.
  global('Transverse / Plateforme', 'Transverse'),

  /// Ciblage par domaines fonctionnels.
  domain('Domaine(s) fonctionnel(s)', 'Domaine'),

  /// Ciblage par environnements logiques.
  environment('Environnement(s)', 'Environnement'),

  /// Ciblage par applicatifs / microservices.
  service('Applicatif(s) / Service(s)', 'Service');

  /// Construit un niveau de scope.
  const RunTaskScopeLevel(this.label, this.shortLabel);

  /// Libellé complet.
  final String label;

  /// Libellé compact.
  final String shortLabel;

  /// Désérialise depuis JSON.
  static RunTaskScopeLevel fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return RunTaskScopeLevel.global;
  }
}

/// Couches techniques IT couvertes par le scope d'une tâche récurrente.
enum ItScopeLayer {
  /// Serveurs, VM, Kubernetes, Cloud.
  infrastructure('Infra & Cloud'),

  /// DNS, Load Balancer, TLS, Pare-feu.
  network('Réseau, DNS & TLS'),

  /// Bases relationnelles, NoSQL, sauvegardes.
  database('Bases de données'),

  /// Brokers, queues, topics, dead-letter.
  messaging('Files & Messaging'),

  /// API REST/gRPC, workers, BFF.
  backend('API & Backend'),

  /// Applications Web et Mobiles.
  frontend('Front Web / Mobile'),

  /// IAM, secrets, certificats, WAF.
  security('Sécurité & IAM'),

  /// Journaux, métriques, traces, alertes.
  observability('Logs & Observabilité');

  /// Construit une couche IT.
  const ItScopeLayer(this.label);

  /// Libellé affiché en puce.
  final String label;

  /// Désérialise depuis JSON.
  static ItScopeLayer? fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return null;
  }
}

/// Définition du périmètre (scope) d'application d'une tâche Run.
@immutable
class RunTaskScope {
  /// Crée un scope.
  RunTaskScope({
    this.level = RunTaskScopeLevel.global,
    List<String> domainIds = const <String>[],
    List<String> environmentIds = const <String>[],
    List<String> serviceIds = const <String>[],
    List<ItScopeLayer> itLayers = const <ItScopeLayer>[],
    this.scopeNotes = '',
  }) : domainIds = List<String>.unmodifiable(domainIds),
       environmentIds = List<String>.unmodifiable(environmentIds),
       serviceIds = List<String>.unmodifiable(serviceIds),
       itLayers = List<ItScopeLayer>.unmodifiable(itLayers);

  /// Scope transverse par défaut.
  static final RunTaskScope empty = RunTaskScope();

  /// Niveau principal de ciblage.
  final RunTaskScopeLevel level;

  /// Identifiants de domaines ciblés dans le `DomainCatalog`.
  final List<String> domainIds;

  /// Identifiants d'environnements ciblés dans le `DomainCatalog`.
  final List<String> environmentIds;

  /// Identifiants de microservices/applicatifs ciblés dans le `DomainCatalog`.
  final List<String> serviceIds;

  /// Couches techniques IT concernées.
  final List<ItScopeLayer> itLayers;

  /// Précisions libres (région cloud, cluster, tenant, plage horaire).
  final String scopeNotes;

  /// Copie modifiée.
  RunTaskScope copyWith({
    RunTaskScopeLevel? level,
    List<String>? domainIds,
    List<String>? environmentIds,
    List<String>? serviceIds,
    List<ItScopeLayer>? itLayers,
    String? scopeNotes,
  }) => RunTaskScope(
    level: level ?? this.level,
    domainIds: domainIds ?? this.domainIds,
    environmentIds: environmentIds ?? this.environmentIds,
    serviceIds: serviceIds ?? this.serviceIds,
    itLayers: itLayers ?? this.itLayers,
    scopeNotes: scopeNotes ?? this.scopeNotes,
  );

  /// Sérialise le scope en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'level': level.name,
    'domainIds': domainIds,
    'environmentIds': environmentIds,
    'serviceIds': serviceIds,
    'itLayers': [for (final layer in itLayers) layer.name],
    'scopeNotes': scopeNotes,
  };

  /// Désérialise depuis JSON.
  factory RunTaskScope.fromJson(Object? raw) {
    if (raw is! Map) return RunTaskScope.empty;
    return RunTaskScope(
      level: RunTaskScopeLevel.fromJson(raw['level']),
      domainIds: _stringList(raw['domainIds']),
      environmentIds: _stringList(raw['environmentIds']),
      serviceIds: _stringList(raw['serviceIds']),
      itLayers: [
        for (final item in (raw['itLayers'] as List? ?? const <Object?>[]))
          ?ItScopeLayer.fromJson(item),
      ],
      scopeNotes: (raw['scopeNotes'] as String? ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunTaskScope &&
      other.level == level &&
      listEquals(other.domainIds, domainIds) &&
      listEquals(other.environmentIds, environmentIds) &&
      listEquals(other.serviceIds, serviceIds) &&
      listEquals(other.itLayers, itLayers) &&
      other.scopeNotes == scopeNotes;

  @override
  int get hashCode => Object.hash(
    level,
    Object.hashAll(domainIds),
    Object.hashAll(environmentIds),
    Object.hashAll(serviceIds),
    Object.hashAll(itLayers),
    scopeNotes,
  );
}

/// Les 6 branches du diagramme d'Ishikawa adaptées aux problèmes informatiques.
enum ItIshikawaCategory {
  /// Infrastructure, matériel, cloud, conteneurs et réseau.
  infrastructure(
    'Infra & Réseau',
    'CPU, RAM, disque, Kubernetes, DNS, TLS, latence réseau',
  ),

  /// Code applicatif, runtime, mémoire et concurrence.
  software(
    'Logiciel & Code',
    'Bugs, fuites mémoire, deadlocks, timeouts, régressions',
  ),

  /// Bases de données, stockage, caches et files de messages.
  data(
    'Données & Stockage',
    'BDD, verrous, requêtes lentes, index, queues, cache',
  ),

  /// Configuration, variables d'environnement, certificats et déploiement.
  configuration(
    'Config & Déploiement',
    'Env vars, secrets, certificats, feature flags, CI/CD',
  ),

  /// Dépendances externes, quotas, authentification et sécurité.
  dependenciesSecurity(
    'Dépendances & Sécurité',
    'API tierces, quotas, IAM, tokens, vulnérabilités',
  ),

  /// Exploitation, observabilité, runbooks et facteur humain.
  operationsHuman(
    'Exploitation & Humain',
    'Alertes, runbooks, astreinte, erreurs de manip., capacité',
  );

  /// Construit une branche Ishikawa IT.
  const ItIshikawaCategory(this.label, this.hint);

  /// Libellé affiché sur l'arête du poisson.
  final String label;

  /// Exemples de causes IT typiques de la branche.
  final String hint;

  /// Désérialise une catégorie Ishikawa IT depuis JSON.
  static ItIshikawaCategory fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return ItIshikawaCategory.infrastructure;
  }
}

/// Nature d'une action rattachée à une branche du diagramme d'Ishikawa IT.
enum ItIshikawaActionKind {
  /// Vérification, inspection de logs/métriques, diagnostic sans effet de bord.
  diagnostic('Diagnostic', 'Check / Diagnostic'),

  /// Action corrective immédiate en cas de symptôme détecté.
  remediation('Remédiation', 'Fix / Mitigation'),

  /// Garde-fou, automatisation ou action préventive durable.
  prevention('Prévention', 'Prévention / Garde-fou');

  /// Construit une nature d'action.
  const ItIshikawaActionKind(this.shortLabel, this.label);

  /// Libellé court pour badge.
  final String shortLabel;

  /// Libellé complet.
  final String label;

  /// Désérialise depuis JSON.
  static ItIshikawaActionKind fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return ItIshikawaActionKind.diagnostic;
  }
}

/// Niveau de risque d'exécution d'une action informatique en production.
enum ItIshikawaActionRisk {
  /// Action non destructive (lecture seule, check).
  safe('Sûr (lecture)'),

  /// Action avec impact modéré (purge cache, bascule trafic).
  moderate('Impact modéré'),

  /// Action sensible (restart, rollback, failover).
  high('Sensible (prod)');

  /// Construit un niveau de risque.
  const ItIshikawaActionRisk(this.label);

  /// Libellé affiché.
  final String label;

  /// Désérialise depuis JSON.
  static ItIshikawaActionRisk fromJson(Object? raw) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    return ItIshikawaActionRisk.safe;
  }
}

/// Nœud d'action possible sur une arête du diagramme d'Ishikawa IT.
@immutable
class ItIshikawaActionNode {
  /// Crée une action liée à une cause informatique probable.
  const ItIshikawaActionNode({
    required this.id,
    required this.category,
    required this.cause,
    required this.actionTitle,
    this.actionKind = ItIshikawaActionKind.diagnostic,
    this.risk = ItIshikawaActionRisk.safe,
    this.commandOrProcedure = '',
    this.automated = false,
  });

  /// Identifiant unique du nœud.
  final String id;

  /// Branche IT (arête d'Ishikawa) de rattachement.
  final ItIshikawaCategory category;

  /// Cause ou symptôme informatique identifié sur cette branche.
  final String cause;

  /// Intitulé de l'action possible à mener.
  final String actionTitle;

  /// Type d'action (Diagnostic, Remédiation ou Prévention).
  final ItIshikawaActionKind actionKind;

  /// Niveau de risque opérationnel de l'action.
  final ItIshikawaActionRisk risk;

  /// Commande CLI, requête PromQL/SQL ou procédure opératoire associée.
  final String commandOrProcedure;

  /// Indique si l'action est scriptée/automatisée.
  final bool automated;

  /// Copie modifiée.
  ItIshikawaActionNode copyWith({
    String? id,
    ItIshikawaCategory? category,
    String? cause,
    String? actionTitle,
    ItIshikawaActionKind? actionKind,
    ItIshikawaActionRisk? risk,
    String? commandOrProcedure,
    bool? automated,
  }) => ItIshikawaActionNode(
    id: id ?? this.id,
    category: category ?? this.category,
    cause: cause ?? this.cause,
    actionTitle: actionTitle ?? this.actionTitle,
    actionKind: actionKind ?? this.actionKind,
    risk: risk ?? this.risk,
    commandOrProcedure: commandOrProcedure ?? this.commandOrProcedure,
    automated: automated ?? this.automated,
  );

  /// Valide le nœud.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant d’action Ishikawa requis.');
    }
    if (actionTitle.trim().isEmpty) {
      throw const FormatException('L’intitulé de l’action Ishikawa est requis.');
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'category': category.name,
    'cause': cause,
    'actionTitle': actionTitle,
    'actionKind': actionKind.name,
    'risk': risk.name,
    'commandOrProcedure': commandOrProcedure,
    'automated': automated,
  };

  /// Désérialise depuis JSON.
  factory ItIshikawaActionNode.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Nœud Ishikawa JSON invalide.');
    }
    return ItIshikawaActionNode(
      id: (raw['id'] as String? ?? '').trim(),
      category: ItIshikawaCategory.fromJson(raw['category']),
      cause: (raw['cause'] as String? ?? '').trim(),
      actionTitle: (raw['actionTitle'] as String? ?? '').trim(),
      actionKind: ItIshikawaActionKind.fromJson(raw['actionKind']),
      risk: ItIshikawaActionRisk.fromJson(raw['risk']),
      commandOrProcedure: (raw['commandOrProcedure'] as String? ?? '').trim(),
      automated: raw['automated'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ItIshikawaActionNode &&
      other.id == id &&
      other.category == category &&
      other.cause == cause &&
      other.actionTitle == actionTitle &&
      other.actionKind == actionKind &&
      other.risk == risk &&
      other.commandOrProcedure == commandOrProcedure &&
      other.automated == automated;

  @override
  int get hashCode => Object.hash(
    id,
    category,
    cause,
    actionTitle,
    actionKind,
    risk,
    commandOrProcedure,
    automated,
  );
}

/// Diagramme d'Ishikawa adapté aux problèmes informatiques et actions possibles.
@immutable
class ItIshikawaDiagram {
  /// Crée un diagramme Ishikawa IT.
  ItIshikawaDiagram({
    this.problemEffect = '',
    List<ItIshikawaActionNode> nodes = const <ItIshikawaActionNode>[],
  }) : nodes = List<ItIshikawaActionNode>.unmodifiable(nodes);

  /// Diagramme vide.
  static final ItIshikawaDiagram empty = ItIshikawaDiagram();

  /// Problème ou incident informatique redouté (tête du poisson).
  final String problemEffect;

  /// Actions possibles rattachées aux 6 branches IT.
  final List<ItIshikawaActionNode> nodes;

  /// Retourne les actions appartenant à [category].
  List<ItIshikawaActionNode> nodesFor(ItIshikawaCategory category) =>
      List<ItIshikawaActionNode>.unmodifiable(
        nodes.where((node) => node.category == category),
      );

  /// Copie modifiée.
  ItIshikawaDiagram copyWith({
    String? problemEffect,
    List<ItIshikawaActionNode>? nodes,
  }) => ItIshikawaDiagram(
    problemEffect: problemEffect ?? this.problemEffect,
    nodes: nodes ?? this.nodes,
  );

  /// Valide l'ensemble des nœuds.
  void validate() {
    final ids = <String>{};
    for (final node in nodes) {
      node.validate();
      if (!ids.add(node.id)) {
        throw FormatException('Doublon d’action Ishikawa : ${node.id}');
      }
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'problemEffect': problemEffect,
    'nodes': [for (final node in nodes) node.toJson()],
  };

  /// Désérialise depuis JSON.
  factory ItIshikawaDiagram.fromJson(Object? raw) {
    if (raw is! Map) return ItIshikawaDiagram.empty;
    final rawNodes = raw['nodes'] as List? ?? const <Object?>[];
    return ItIshikawaDiagram(
      problemEffect: (raw['problemEffect'] as String? ?? '').trim(),
      nodes: [for (final item in rawNodes) ItIshikawaActionNode.fromJson(item)],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ItIshikawaDiagram &&
      other.problemEffect == problemEffect &&
      listEquals(other.nodes, nodes);

  @override
  int get hashCode => Object.hash(problemEffect, Object.hashAll(nodes));
}

/// Tâche récurrente d'exploitation Run avec usage, scope et diagramme d'Ishikawa IT.
@immutable
class RunRecurringTask {
  /// Crée une tâche récurrente Run.
  RunRecurringTask({
    required this.id,
    required this.code,
    required this.title,
    this.description = '',
    this.cadence = RunTaskCadence.weekly,
    this.scheduleExpression = '',
    this.priority = RunTaskPriority.medium,
    this.enabled = true,
    this.usage = RunTaskUsage.empty,
    RunTaskScope? scope,
    ItIshikawaDiagram? ishikawa,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : scope = scope ?? RunTaskScope.empty,
       ishikawa = ishikawa ?? ItIshikawaDiagram.empty,
       createdAt = (createdAt ?? DateTime.now()).toUtc(),
       updatedAt = (updatedAt ?? DateTime.now()).toUtc();

  /// Identifiant technique unique.
  final String id;

  /// Code lisible (ex. `RUN-001`).
  final String code;

  /// Titre court de la tâche récurrente.
  final String title;

  /// Description opérationnelle détaillée.
  final String description;

  /// Fréquence d'exécution.
  final RunTaskCadence cadence;

  /// Expression horaire / cron lisible (ex. `Tous les lundis 08:00`).
  final String scheduleExpression;

  /// Priorité opérationnelle.
  final RunTaskPriority priority;

  /// Indique si la tâche est active ou en pause.
  final bool enabled;

  /// Fiche d'usage (finalité, mode, durée, rôle, compteur d'exécutions).
  final RunTaskUsage usage;

  /// Périmètre d'application (transverse, domaines, environnements, services, couches IT).
  final RunTaskScope scope;

  /// Arbre d'actions possibles structuré en diagramme d'Ishikawa IT.
  final ItIshikawaDiagram ishikawa;

  /// Date de création UTC.
  final DateTime createdAt;

  /// Date de dernière modification UTC.
  final DateTime updatedAt;

  /// Libellé combiné `[code] title`.
  String get displayLabel =>
      code.trim().isEmpty ? title : '${code.trim()} · $title';

  /// Copie modifiée.
  RunRecurringTask copyWith({
    String? id,
    String? code,
    String? title,
    String? description,
    RunTaskCadence? cadence,
    String? scheduleExpression,
    RunTaskPriority? priority,
    bool? enabled,
    RunTaskUsage? usage,
    RunTaskScope? scope,
    ItIshikawaDiagram? ishikawa,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => RunRecurringTask(
    id: id ?? this.id,
    code: code ?? this.code,
    title: title ?? this.title,
    description: description ?? this.description,
    cadence: cadence ?? this.cadence,
    scheduleExpression: scheduleExpression ?? this.scheduleExpression,
    priority: priority ?? this.priority,
    enabled: enabled ?? this.enabled,
    usage: usage ?? this.usage,
    scope: scope ?? this.scope,
    ishikawa: ishikawa ?? this.ishikawa,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Valide les invariants métier.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de tâche Run requis.');
    }
    if (title.trim().isEmpty) {
      throw const FormatException('Le titre de la tâche Run est requis.');
    }
    usage.validate();
    ishikawa.validate();
  }

  /// Sérialise la tâche en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'code': code,
    'title': title,
    'description': description,
    'cadence': cadence.name,
    'scheduleExpression': scheduleExpression,
    'priority': priority.name,
    'enabled': enabled,
    'usage': usage.toJson(),
    'scope': scope.toJson(),
    'ishikawa': ishikawa.toJson(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory RunRecurringTask.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Tâche Run JSON invalide.');
    }
    final now = DateTime.now().toUtc();
    DateTime parseDate(Object? v) =>
        v is String && v.trim().isNotEmpty
            ? (DateTime.tryParse(v)?.toUtc() ?? now)
            : now;
    return RunRecurringTask(
      id: (raw['id'] as String? ?? '').trim(),
      code: (raw['code'] as String? ?? '').trim(),
      title: (raw['title'] as String? ?? '').trim(),
      description: (raw['description'] as String? ?? '').trim(),
      cadence: RunTaskCadence.fromJson(raw['cadence']),
      scheduleExpression: (raw['scheduleExpression'] as String? ?? '').trim(),
      priority: RunTaskPriority.fromJson(raw['priority']),
      enabled: raw['enabled'] != false,
      usage: RunTaskUsage.fromJson(raw['usage']),
      scope: RunTaskScope.fromJson(raw['scope']),
      ishikawa: ItIshikawaDiagram.fromJson(raw['ishikawa']),
      createdAt: parseDate(raw['createdAt']),
      updatedAt: parseDate(raw['updatedAt']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRecurringTask &&
      other.id == id &&
      other.code == code &&
      other.title == title &&
      other.description == description &&
      other.cadence == cadence &&
      other.scheduleExpression == scheduleExpression &&
      other.priority == priority &&
      other.enabled == enabled &&
      other.usage == usage &&
      other.scope == scope &&
      other.ishikawa == ishikawa &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    code,
    title,
    description,
    cadence,
    scheduleExpression,
    priority,
    enabled,
    usage,
    scope,
    ishikawa,
    createdAt,
    updatedAt,
  );
}

/// Catalogue workspace des tâches récurrentes et des demandes Run ([RunCatalog]).
@immutable
class RunCatalog {
  /// Limites WIP Kanban par défaut (Triage = 5, En cours = 3).
  static const Map<RunRequestStatus, int> defaultKanbanWipLimits =
      <RunRequestStatus, int>{
        RunRequestStatus.triage: 5,
        RunRequestStatus.inProgress: 3,
      };

  /// Crée un catalogue Run.
  RunCatalog({
    List<RunRecurringTask> tasks = const <RunRecurringTask>[],
    List<RunRequest> requests = const <RunRequest>[],
    Map<RunRequestStatus, int>? kanbanWipLimits,
    List<RunRequestSavedView> savedViews = const <RunRequestSavedView>[],
    this.updatedAt,
  }) : tasks = List<RunRecurringTask>.unmodifiable(tasks),
       requests = List<RunRequest>.unmodifiable(requests),
       kanbanWipLimits = Map<RunRequestStatus, int>.unmodifiable(
         kanbanWipLimits ?? defaultKanbanWipLimits,
       ),
       savedViews = List<RunRequestSavedView>.unmodifiable(savedViews);

  /// Catalogue vide.
  static final RunCatalog empty = RunCatalog();

  /// Tâches récurrentes enregistrées dans le workspace.
  final List<RunRecurringTask> tasks;

  /// Demandes Run qualifiées enregistrées dans le workspace.
  final List<RunRequest> requests;

  /// Limites WIP (Work In Progress) par colonne Kanban (`> 0` = limite active).
  final Map<RunRequestStatus, int> kanbanWipLimits;

  /// Vues de filtres personnalisées sauvegardées par l'utilisateur.
  final List<RunRequestSavedView> savedViews;

  /// Date UTC de dernière mise à jour du catalogue.
  final DateTime? updatedAt;

  /// Vrai lorsqu'aucune tâche ni demande n'est enregistrée.
  bool get isEmpty => tasks.isEmpty && requests.isEmpty;

  /// Nombre total d'actions Ishikawa définies sur l'ensemble des tâches.
  int get totalIshikawaActionsCount =>
      tasks.fold<int>(0, (sum, task) => sum + task.ishikawa.nodes.length);

  /// Nombre de tâches actives.
  int get activeTasksCount => tasks.where((task) => task.enabled).length;

  /// Nombre de demandes ouvertes (hors `resolved` et `rejected`).
  int get openRequestsCount =>
      requests.where((request) => request.status.isOpen).length;

  /// Retourne la limite WIP configurée pour [status] (`null` si illimitée).
  int? wipLimitFor(RunRequestStatus status) {
    final limit = kanbanWipLimits[status];
    return (limit != null && limit > 0) ? limit : null;
  }

  /// Retourne une tâche par [id], ou `null`.
  RunRecurringTask? taskById(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  /// Retourne une demande par [id], ou `null`.
  RunRequest? requestById(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    for (final request in requests) {
      if (request.id == id) return request;
    }
    return null;
  }

  /// Retourne toutes les relations typées impliquant [requestId] (sortantes et inverses).
  List<({RunRequestLinkKind kind, RunRequest other, bool isIncoming})>
  resolvedRelationsFor(String requestId) {
    final source = requestById(requestId);
    if (source == null) return const [];
    final out = <({RunRequestLinkKind kind, RunRequest other, bool isIncoming})>[];
    final seen = <String>{};

    for (final rel in source.links.relations) {
      final target = requestById(rel.targetRequestId);
      if (target == null || target.id == requestId) continue;
      final key = '${rel.kind.name}:${target.id}';
      if (seen.add(key)) {
        out.add((kind: rel.kind, other: target, isIncoming: false));
      }
    }
    for (final candidate in requests) {
      if (candidate.id == requestId) continue;
      for (final rel in candidate.links.relations) {
        if (rel.targetRequestId != requestId) continue;
        final inverseKind = rel.kind.inverse;
        final key = '${inverseKind.name}:${candidate.id}';
        if (seen.add(key)) {
          out.add((kind: inverseKind, other: candidate, isIncoming: true));
        }
      }
    }
    return out;
  }

  /// Indique si [request] est actuellement bloquée par au moins une autre demande ouverte.
  bool isRequestBlocked(RunRequest request) {
    for (final rel in resolvedRelationsFor(request.id)) {
      if (rel.kind == RunRequestLinkKind.isBlockedBy && rel.other.status.isOpen) {
        return true;
      }
    }
    return false;
  }

  /// Calcule le prochain code `RUN-XXX` non utilisé.
  String nextCode() {
    var maxNum = 0;
    final regex = RegExp(r'^RUN-(\d+)$', caseSensitive: false);
    for (final task in tasks) {
      final match = regex.firstMatch(task.code.trim());
      if (match != null) {
        final numVal = int.tryParse(match.group(1) ?? '');
        if (numVal != null && numVal > maxNum) {
          maxNum = numVal;
        }
      }
    }
    final next = maxNum + 1;
    return 'RUN-${next.toString().padLeft(3, '0')}';
  }

  /// Calcule le prochain code `REQ-XXX` non utilisé.
  String nextRequestCode() {
    var maxNum = 0;
    final regex = RegExp(r'^REQ-(\d+)$', caseSensitive: false);
    for (final request in requests) {
      final match = regex.firstMatch(request.code.trim());
      if (match != null) {
        final numVal = int.tryParse(match.group(1) ?? '');
        if (numVal != null && numVal > maxNum) {
          maxNum = numVal;
        }
      }
    }
    final next = maxNum + 1;
    return 'REQ-${next.toString().padLeft(3, '0')}';
  }

  /// Retourne un nouveau catalogue avec [task] ajoutée ou mise à jour.
  RunCatalog upsertTask(RunRecurringTask task) {
    final nextTasks = List<RunRecurringTask>.from(tasks);
    final idx = nextTasks.indexWhere((item) => item.id == task.id);
    if (idx >= 0) {
      nextTasks[idx] = task;
    } else {
      nextTasks.add(task);
    }
    return RunCatalog(
      tasks: nextTasks,
      requests: requests,
      kanbanWipLimits: kanbanWipLimits,
      savedViews: savedViews,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Retourne un nouveau catalogue sans la tâche [taskId].
  RunCatalog deleteTask(String taskId) => RunCatalog(
    tasks: tasks.where((item) => item.id != taskId).toList(),
    requests: requests,
    kanbanWipLimits: kanbanWipLimits,
    savedViews: savedViews,
    updatedAt: DateTime.now().toUtc(),
  );

  /// Retourne un nouveau catalogue avec [request] ajoutée ou mise à jour.
  RunCatalog upsertRequest(RunRequest request) {
    final nextRequests = List<RunRequest>.from(requests);
    final idx = nextRequests.indexWhere((item) => item.id == request.id);
    if (idx >= 0) {
      nextRequests[idx] = request;
    } else {
      nextRequests.add(request);
    }
    return RunCatalog(
      tasks: tasks,
      requests: nextRequests,
      kanbanWipLimits: kanbanWipLimits,
      savedViews: savedViews,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Retourne un nouveau catalogue sans la demande [requestId] (et nettoie les liens orphelins).
  RunCatalog deleteRequest(String requestId) {
    final remaining = <RunRequest>[];
    for (final item in requests) {
      if (item.id == requestId) continue;
      final cleanedRelations = item.links.relations
          .where((r) => r.targetRequestId != requestId)
          .toList();
      remaining.add(
        cleanedRelations.length == item.links.relations.length
            ? item
            : item.copyWith(
                links: item.links.copyWith(relations: cleanedRelations),
              ),
      );
    }
    return RunCatalog(
      tasks: tasks,
      requests: remaining,
      kanbanWipLimits: kanbanWipLimits,
      savedViews: savedViews,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Retourne un nouveau catalogue avec les limites WIP Kanban mises à jour.
  RunCatalog withKanbanWipLimits(Map<RunRequestStatus, int> limits) =>
      RunCatalog(
        tasks: tasks,
        requests: requests,
        kanbanWipLimits: <RunRequestStatus, int>{
          for (final e in limits.entries)
            if (e.value > 0) e.key: e.value,
        },
        savedViews: savedViews,
        updatedAt: DateTime.now().toUtc(),
      );

  /// Retourne un nouveau catalogue avec la vue sauvegardée [view] ajoutée ou mise à jour.
  RunCatalog upsertSavedView(RunRequestSavedView view) {
    view.validate();
    final nextViews = List<RunRequestSavedView>.from(savedViews);
    final idx = nextViews.indexWhere((v) => v.id == view.id);
    if (idx >= 0) {
      nextViews[idx] = view;
    } else {
      nextViews.add(view);
    }
    return RunCatalog(
      tasks: tasks,
      requests: requests,
      kanbanWipLimits: kanbanWipLimits,
      savedViews: nextViews,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Retourne un nouveau catalogue sans la vue sauvegardée [viewId].
  RunCatalog deleteSavedView(String viewId) => RunCatalog(
    tasks: tasks,
    requests: requests,
    kanbanWipLimits: kanbanWipLimits,
    savedViews: savedViews.where((v) => v.id != viewId).toList(),
    updatedAt: DateTime.now().toUtc(),
  );

  /// Valide les invariants du catalogue.
  void validate() {
    final taskIds = <String>{};
    for (final task in tasks) {
      task.validate();
      if (!taskIds.add(task.id)) {
        throw FormatException('Doublon d’identifiant de tâche Run : ${task.id}');
      }
    }
    final requestIds = <String>{};
    for (final request in requests) {
      request.validate();
      if (!requestIds.add(request.id)) {
        throw FormatException(
          'Doublon d’identifiant de demande Run : ${request.id}',
        );
      }
    }
    final viewIds = <String>{};
    for (final view in savedViews) {
      view.validate();
      if (!viewIds.add(view.id)) {
        throw FormatException(
          'Doublon d’identifiant de vue sauvegardée : ${view.id}',
        );
      }
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'tasks': [for (final task in tasks) task.toJson()],
    'requests': [for (final request in requests) request.toJson()],
    'kanbanWipLimits': <String, int>{
      for (final e in kanbanWipLimits.entries) e.key.name: e.value,
    },
    if (savedViews.isNotEmpty)
      'savedViews': [for (final v in savedViews) v.toJson()],
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory RunCatalog.fromJson(Object? raw) {
    if (raw is! Map) return RunCatalog.empty;
    final rawTasks = raw['tasks'] as List? ?? const <Object?>[];
    final rawRequests = raw['requests'] as List? ?? const <Object?>[];
    final rawViews = raw['savedViews'] as List? ?? const <Object?>[];
    final rawUpdatedAt = raw['updatedAt'];
    return RunCatalog(
      tasks: [for (final item in rawTasks) RunRecurringTask.fromJson(item)],
      requests: [for (final item in rawRequests) RunRequest.fromJson(item)],
      kanbanWipLimits: parseWipLimits(raw['kanbanWipLimits']),
      savedViews: [
        for (final item in rawViews)
          if (item is Map) RunRequestSavedView.fromJson(item),
      ],
      updatedAt: rawUpdatedAt is String && rawUpdatedAt.trim().isNotEmpty
          ? DateTime.tryParse(rawUpdatedAt)?.toUtc()
          : null,
    );
  }

  /// Parse une map JSON de limites WIP (retourne `null` si absent pour utiliser les valeurs par défaut).
  static Map<RunRequestStatus, int>? parseWipLimits(Object? raw) {
    if (raw is! Map) return null;
    final result = <RunRequestStatus, int>{};
    for (final entry in raw.entries) {
      if (entry.key is! String) continue;
      final limit = entry.value;
      if (limit is int && limit > 0) {
        result[RunRequestStatus.fromJson(entry.key)] = limit;
      }
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      other is RunCatalog &&
      listEquals(other.tasks, tasks) &&
      listEquals(other.requests, requests) &&
      mapEquals(other.kanbanWipLimits, kanbanWipLimits) &&
      listEquals(other.savedViews, savedViews) &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(tasks),
    Object.hashAll(requests),
    Object.hashAllUnordered(kanbanWipLimits.entries),
    Object.hashAll(savedViews),
    updatedAt,
  );
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return [
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}
