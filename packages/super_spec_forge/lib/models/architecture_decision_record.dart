/// Modèles immuables des Architecture Decision Records ([AdrCatalog],
/// [ArchitectureDecisionRecord], [AdrOptionConsidered], [AdrStatus],
/// [AdrScope], [AdrKind], [AdrCategory], [AdrSortOrder]).
library;

import 'package:flutter/foundation.dart';

import 'build_tech_stack_profile.dart';
import 'domain_catalog.dart';

List<String> _dedupeStrings(Iterable<String> items) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in items) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) continue;
    if (seen.add(trimmed)) {
      out.add(trimmed);
    }
  }
  return out;
}

List<String> _readStringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return _dedupeStrings([
    for (final item in raw)
      if (item is String) item,
  ]);
}

BuildTechStackSection? _parseBuildTechStackSection(Object? raw) {
  if (raw is BuildTechStackSection) return raw;
  if (raw is! String) return null;
  final norm = raw.trim().toLowerCase();
  if (norm.isEmpty) return null;
  for (final section in BuildTechStackSection.values) {
    if (section.name.toLowerCase() == norm ||
        section.slug.toLowerCase() == norm ||
        section.label.toLowerCase() == norm) {
      return section;
    }
  }
  return switch (norm) {
    'domaine' => BuildTechStackSection.domain,
    'usecase' ||
    'usecases' ||
    'use_case' ||
    'usecase_saga' ||
    'use-case' ||
    'saga' ||
    'application' => BuildTechStackSection.useCaseSaga,
    'persistance' || 'database' || 'repository' => BuildTechStackSection.persistence,
    'bff_contracts' || 'contracts' || 'viewmodels' => BuildTechStackSection.bffContracts,
    'bff_orchestration' || 'agregation' || 'agrégation' || 'orchestration' =>
      BuildTechStackSection.bffOrchestration,
    'bff_downstream' || 'downstream' => BuildTechStackSection.bffDownstream,
    'bff_auth_session' || 'auth' || 'session' || 'cache' =>
      BuildTechStackSection.bffAuthSession,
    'front_data' || 'data' => BuildTechStackSection.frontData,
    'front_state' || 'state' || 'providers' || 'riverpod' || 'store' =>
      BuildTechStackSection.frontState,
    'front_presentation' || 'presentation' || 'ui' || 'screens' || 'widgets' =>
      BuildTechStackSection.frontPresentation,
    'front_navigation' || 'navigation' || 'routing' || 'router' =>
      BuildTechStackSection.frontNavigation,
    'front_platform' || 'platform' || 'native' || 'offline' =>
      BuildTechStackSection.frontPlatform,
    'devtools' || 'dev_tools' => BuildTechStackSection.devTools,
    'checkintegration' ||
    'check_integration' ||
    'integration' => BuildTechStackSection.checkIntegration,
    _ => null,
  };
}

List<BuildTechStackSection> _normalizeBuildLayers(
  Iterable<BuildTechStackSection> layers,
) {
  final selected = layers.toSet();
  if (selected.isEmpty) return const <BuildTechStackSection>[];
  return List<BuildTechStackSection>.unmodifiable([
    for (final section in BuildTechStackSection.values)
      if (selected.contains(section)) section,
  ]);
}

List<BuildTechStackSection> _readBuildLayers(Object? raw) {
  if (raw is! List) return const <BuildTechStackSection>[];
  final parsed = <BuildTechStackSection>[];
  for (final item in raw) {
    final section = _parseBuildTechStackSection(item);
    if (section != null) parsed.add(section);
  }
  return _normalizeBuildLayers(parsed);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Statut du cycle de vie d'un Architecture Decision Record (ADR).
enum AdrStatus {
  /// Décision proposée en attente de validation ou d'arbitrage.
  proposed('Proposé'),

  /// Décision officiellement acceptée et contraignante pour le design et le build.
  accepted('Accepté'),

  /// Option ou proposition rejetée (conservée pour mémoire).
  rejected('Rejeté'),

  /// Décision devenue obsolète sans successeur direct désigné.
  deprecated('Déprécié'),

  /// Décision remplacée par un ADR plus récent.
  superseded('Remplacé');

  /// Construit un statut d'ADR.
  const AdrStatus(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Indique si cet ADR fait autorité et doit être injecté dans les prompts IA.
  bool get isBinding => this == AdrStatus.accepted;

  /// Désérialise un statut depuis JSON (avec repli sur [proposed]).
  static AdrStatus fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final status in values) {
        if (status.name.toLowerCase() == norm ||
            status.label.toLowerCase() == norm) {
          return status;
        }
      }
      switch (norm) {
        case 'propose':
        case 'draft':
        case 'brouillon':
          return AdrStatus.proposed;
        case 'accepte':
        case 'approved':
        case 'valide':
          return AdrStatus.accepted;
        case 'rejete':
        case 'declined':
          return AdrStatus.rejected;
        case 'deprecie':
        case 'obsolete':
          return AdrStatus.deprecated;
        case 'remplace':
        case 'superseded_by':
          return AdrStatus.superseded;
      }
    }
    return AdrStatus.proposed;
  }
}

/// Portée d'application d'un ADR.
enum AdrScope {
  /// Décision transverse à l'ensemble du workspace et de ses domaines.
  workspace('Transverse (Workspace)'),

  /// Décision spécifique à un domaine applicatif (Bounded Context).
  domain('Domaine applicatif');

  /// Construit une portée d'ADR.
  const AdrScope(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise une portée depuis JSON.
  static AdrScope fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final scope in values) {
        if (scope.name.toLowerCase() == norm ||
            scope.label.toLowerCase() == norm) {
          return scope;
        }
      }
      if (norm == 'transverse' || norm == 'global') {
        return AdrScope.workspace;
      }
    }
    return AdrScope.workspace;
  }
}

/// Nature d'application d'un ADR (fonctionnel/design ou technique Build).
enum AdrKind {
  /// Décision fonctionnelle / métier / système injectée dans les agents IA Design
  /// et dans les couches métier Build (`Domain`, `UseCase / Saga`).
  functional('Fonctionnel'),

  /// Décision technique Build filtrée par stack technique et couches hexagonales.
  build('Build');

  /// Construit une nature d'ADR.
  const AdrKind(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise une nature d'ADR depuis JSON (avec repli sur [functional]).
  static AdrKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final kind in values) {
        if (kind.name.toLowerCase() == norm ||
            kind.label.toLowerCase() == norm) {
          return kind;
        }
      }
      switch (norm) {
        case 'fonctionnel':
        case 'functional':
        case 'design':
        case 'metier':
        case 'métier':
          return AdrKind.functional;
        case 'build':
        case 'technique':
        case 'technical':
        case 'implementation':
        case 'implémentation':
          return AdrKind.build;
      }
    }
    return AdrKind.functional;
  }
}

/// Catégorie thématique d'un ADR.
enum AdrCategory {
  /// Architecture globale, découpage modulaire, Bounded Contexts, patterns DDD.
  architecture('Architecture'),

  /// Intégration inter-services, messaging, API, Sagas, webhooks.
  integration('Intégration & Flux'),

  /// Modélisation des données, persistance, stockage, cohérence.
  data('Données & Persistance'),

  /// Authentification, autorisation, chiffrement, conformité.
  security('Sécurité'),

  /// Déploiement, observabilité, cloud, résilience, exploitation.
  infrastructure('Infrastructure & Ops'),

  /// Architecture front-end, UX technique, état client.
  frontend('Front-end & UX'),

  /// Choix de langages, frameworks, bibliothèques et stacks.
  stack('Stack & Outils'),

  /// Conventions d'équipe, gouvernance, qualité et processus.
  governance('Gouvernance');

  /// Construit une catégorie d'ADR.
  const AdrCategory(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise une catégorie depuis JSON (repli sur [architecture]).
  static AdrCategory fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final cat in values) {
        if (cat.name.toLowerCase() == norm || cat.label.toLowerCase() == norm) {
          return cat;
        }
      }
      switch (norm) {
        case 'messaging':
        case 'flux':
        case 'api':
          return AdrCategory.integration;
        case 'donnees':
        case 'persistence':
        case 'database':
          return AdrCategory.data;
        case 'securite':
        case 'auth':
          return AdrCategory.security;
        case 'infra':
        case 'ops':
        case 'cloud':
          return AdrCategory.infrastructure;
        case 'ui':
        case 'ux':
          return AdrCategory.frontend;
        case 'tooling':
        case 'framework':
          return AdrCategory.stack;
        case 'gouvernance':
          return AdrCategory.governance;
      }
    }
    return AdrCategory.architecture;
  }
}

/// Critère de tri d'une liste d'[ArchitectureDecisionRecord].
enum AdrSortOrder {
  /// Décisions les plus récentes en premier (par date puis numéro décroissant).
  newestFirst('Plus récents d’abord'),

  /// Décisions les plus anciennes en premier (par date puis numéro croissant).
  oldestFirst('Plus anciens d’abord'),

  /// Dernière modification la plus récente en premier.
  recentlyUpdated('Modifiés récemment'),

  /// Ordre alphabétique croissant sur le titre.
  titleAsc('Titre (A → Z)');

  /// Construit un critère de tri ADR.
  const AdrSortOrder(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Nature de l'impact envisagé d'un ADR sur un système ou service existant.
enum AdrSystemImpactType {
  /// Modification de code, de contrat API, de schéma ou de comportement.
  modification('Modification / Évolution'),

  /// Nouvelle intégration (connecteur, webhook, topic, appel API).
  integration('Nouvelle intégration'),

  /// Migration technique ou refactoring structurant.
  migration('Migration / Refactoring'),

  /// Remplacement progressif ou décommissionnement.
  decommission('Décommissionnement'),

  /// Changement de configuration, variables d'environnement ou infrastructure.
  configuration('Configuration / Infra'),

  /// Système analysé et confirmé sans impact (rétrocompatibilité vérifiée).
  noChange('Vérifié sans impact');

  /// Construit un type d'impact système.
  const AdrSystemImpactType(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise un type d'impact depuis JSON.
  static AdrSystemImpactType fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final t in values) {
        if (t.name.toLowerCase() == norm || t.label.toLowerCase() == norm) {
          return t;
        }
      }
      switch (norm) {
        case 'modif':
        case 'evolution':
        case 'update':
          return AdrSystemImpactType.modification;
        case 'new_integration':
        case 'connect':
          return AdrSystemImpactType.integration;
        case 'refactor':
        case 'refactoring':
          return AdrSystemImpactType.migration;
        case 'retire':
        case 'remove':
        case 'deprecate':
          return AdrSystemImpactType.decommission;
        case 'config':
        case 'infra':
          return AdrSystemImpactType.configuration;
        case 'none':
        case 'no_change':
        case 'sans_impact':
          return AdrSystemImpactType.noChange;
      }
    }
    return AdrSystemImpactType.modification;
  }
}

/// Niveau de criticité d'un impact envisagé sur un système ou service existant.
enum AdrImpactSeverity {
  /// Impact mineur ou localisé.
  low('Faible'),

  /// Impact significatif nécessitant une coordination standard.
  medium('Modéré'),

  /// Impact majeur sur les contrats, données ou SLA.
  high('Élevé'),

  /// Impact critique à fort risque opérationnel ou de rupture.
  critical('Critique');

  /// Construit un niveau de criticité.
  const AdrImpactSeverity(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise une criticité depuis JSON.
  static AdrImpactSeverity fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final s in values) {
        if (s.name.toLowerCase() == norm || s.label.toLowerCase() == norm) {
          return s;
        }
      }
      switch (norm) {
        case 'faible':
        case 'minor':
          return AdrImpactSeverity.low;
        case 'modere':
        case 'moderate':
          return AdrImpactSeverity.medium;
        case 'eleve':
        case 'major':
          return AdrImpactSeverity.high;
        case 'critique':
        case 'blocker':
          return AdrImpactSeverity.critical;
      }
    }
    return AdrImpactSeverity.medium;
  }
}

/// Impact envisagé d'un ADR sur un système ou service existant du workspace.
@immutable
class AdrSystemImpact {
  /// Construit un impact système immuable.
  AdrSystemImpact({
    required this.systemId,
    String? domainId,
    this.systemLabel = '',
    this.impactType = AdrSystemImpactType.modification,
    this.severity = AdrImpactSeverity.medium,
    this.breakingChange = false,
    this.summary = '',
    List<String> requiredActions = const <String>[],
  }) : domainId = domainId != null && domainId.trim().isNotEmpty
           ? domainId.trim()
           : null,
       requiredActions = List<String>.unmodifiable(
         _dedupeStrings(requiredActions),
       );

  /// Identifiant du système/service ([Microservice.id]) ciblé.
  final String systemId;

  /// Identifiant optionnel du domaine propriétaire du système impacté.
  final String? domainId;

  /// Libellé de repli si le système n'est plus dans le catalogue ou est externe.
  final String systemLabel;

  /// Nature de l'impact envisagé.
  final AdrSystemImpactType impactType;

  /// Niveau de criticité de l'impact.
  final AdrImpactSeverity severity;

  /// Indique si l'impact introduit une rupture de contrat ou une indisponibilité.
  final bool breakingChange;

  /// Description détaillée de l'impact envisagé sur ce système/service.
  final String summary;

  /// Actions techniques ou prérequis attendus sur ce système/service.
  final List<String> requiredActions;

  /// Vérifie les invariants de l'impact.
  void validate() {
    if (systemId.trim().isEmpty && systemLabel.trim().isEmpty) {
      throw const FormatException(
        'AdrSystemImpact.systemId ou systemLabel est requis.',
      );
    }
  }

  /// Copie modifiée.
  AdrSystemImpact copyWith({
    String? systemId,
    String? domainId,
    bool clearDomainId = false,
    String? systemLabel,
    AdrSystemImpactType? impactType,
    AdrImpactSeverity? severity,
    bool? breakingChange,
    String? summary,
    List<String>? requiredActions,
  }) => AdrSystemImpact(
    systemId: systemId ?? this.systemId,
    domainId: clearDomainId ? null : (domainId ?? this.domainId),
    systemLabel: systemLabel ?? this.systemLabel,
    impactType: impactType ?? this.impactType,
    severity: severity ?? this.severity,
    breakingChange: breakingChange ?? this.breakingChange,
    summary: summary ?? this.summary,
    requiredActions: requiredActions ?? this.requiredActions,
  );

  /// Sérialise l'impact en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'systemId': systemId,
    if (domainId != null) 'domainId': domainId,
    if (systemLabel.trim().isNotEmpty) 'systemLabel': systemLabel.trim(),
    'impactType': impactType.name,
    'severity': severity.name,
    'breakingChange': breakingChange,
    if (summary.trim().isNotEmpty) 'summary': summary.trim(),
    if (requiredActions.isNotEmpty) 'requiredActions': requiredActions,
  };

  /// Désérialise un impact système depuis JSON.
  factory AdrSystemImpact.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('AdrSystemImpact invalide.');
    }
    final item = AdrSystemImpact(
      systemId: (raw['systemId'] as String? ?? '').trim(),
      domainId: raw['domainId'] as String?,
      systemLabel: (raw['systemLabel'] as String? ?? '').trim(),
      impactType: AdrSystemImpactType.fromJson(raw['impactType']),
      severity: AdrImpactSeverity.fromJson(raw['severity']),
      breakingChange: raw['breakingChange'] as bool? ?? false,
      summary: (raw['summary'] as String? ?? '').trim(),
      requiredActions: _readStringList(raw['requiredActions']),
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdrSystemImpact &&
          other.systemId == systemId &&
          other.domainId == domainId &&
          other.systemLabel == systemLabel &&
          other.impactType == impactType &&
          other.severity == severity &&
          other.breakingChange == breakingChange &&
          other.summary == summary &&
          _listEquals(other.requiredActions, requiredActions);

  @override
  int get hashCode => Object.hash(
    systemId,
    domainId,
    systemLabel,
    impactType,
    severity,
    breakingChange,
    summary,
    Object.hashAll(requiredActions),
  );
}

/// Étape concrète du plan d'action ou de migration d'un ADR.
@immutable
class AdrImplementationStep {
  /// Construit une étape de mise en œuvre.
  const AdrImplementationStep({
    required this.title,
    this.done = false,
    this.owner = '',
  });

  /// Libellé de l'action à réaliser.
  final String title;

  /// Indique si l'étape est achevée.
  final bool done;

  /// Responsable ou équipe assignée (optionnel).
  final String owner;

  /// Vérifie les invariants de l'étape.
  void validate() {
    if (title.trim().isEmpty) {
      throw const FormatException(
        'AdrImplementationStep.title ne peut pas être vide.',
      );
    }
  }

  /// Copie modifiée.
  AdrImplementationStep copyWith({
    String? title,
    bool? done,
    String? owner,
  }) => AdrImplementationStep(
    title: title ?? this.title,
    done: done ?? this.done,
    owner: owner ?? this.owner,
  );

  /// Sérialise l'étape en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'title': title.trim(),
    'done': done,
    if (owner.trim().isNotEmpty) 'owner': owner.trim(),
  };

  /// Désérialise une étape depuis JSON.
  factory AdrImplementationStep.fromJson(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      return AdrImplementationStep(title: raw.trim());
    }
    if (raw is! Map) {
      throw const FormatException('AdrImplementationStep invalide.');
    }
    final item = AdrImplementationStep(
      title: (raw['title'] as String? ?? raw['label'] as String? ?? '').trim(),
      done: raw['done'] as bool? ?? false,
      owner: (raw['owner'] as String? ?? '').trim(),
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdrImplementationStep &&
          other.title == title &&
          other.done == done &&
          other.owner == owner;

  @override
  int get hashCode => Object.hash(title, done, owner);
}

/// Synthèse d'impact FinOps (CAPEX / OPEX) associée à un ADR.
@immutable
class AdrCostImpact {
  /// Construit une estimation synthétique de coût pour un ADR.
  const AdrCostImpact({
    this.buildEffortDelta = '',
    this.monthlyRunDelta = '',
    this.summary = '',
  });

  /// Impact sur la charge de construction (ex. `+8 j/h`, `-15 % Build`).
  final String buildEffortDelta;

  /// Impact sur le coût récurrent d'exploitation (ex. `+120 EUR/mois`, `Neutre`).
  final String monthlyRunDelta;

  /// Commentaire ou justification financière.
  final String summary;

  /// Indique si aucun champ financier n'est renseigné.
  bool get isEmpty =>
      buildEffortDelta.trim().isEmpty &&
      monthlyRunDelta.trim().isEmpty &&
      summary.trim().isEmpty;

  /// Copie modifiée.
  AdrCostImpact copyWith({
    String? buildEffortDelta,
    String? monthlyRunDelta,
    String? summary,
  }) => AdrCostImpact(
    buildEffortDelta: buildEffortDelta ?? this.buildEffortDelta,
    monthlyRunDelta: monthlyRunDelta ?? this.monthlyRunDelta,
    summary: summary ?? this.summary,
  );

  /// Sérialise l'impact financier en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (buildEffortDelta.trim().isNotEmpty)
      'buildEffortDelta': buildEffortDelta.trim(),
    if (monthlyRunDelta.trim().isNotEmpty)
      'monthlyRunDelta': monthlyRunDelta.trim(),
    if (summary.trim().isNotEmpty) 'summary': summary.trim(),
  };

  /// Désérialise depuis JSON.
  factory AdrCostImpact.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('AdrCostImpact invalide.');
    }
    return AdrCostImpact(
      buildEffortDelta: (raw['buildEffortDelta'] as String? ?? '').trim(),
      monthlyRunDelta: (raw['monthlyRunDelta'] as String? ?? '').trim(),
      summary: (raw['summary'] as String? ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdrCostImpact &&
          other.buildEffortDelta == buildEffortDelta &&
          other.monthlyRunDelta == monthlyRunDelta &&
          other.summary == summary;

  @override
  int get hashCode =>
      Object.hash(buildEffortDelta, monthlyRunDelta, summary);
}

/// Attribut qualité ISO 25010 / architecture évalué dans un ADR.
enum AdrQualityAttribute {
  performance('Performance & Latence'),
  security('Sécurité'),
  reliability('Fiabilité & Résilience'),
  maintainability('Maintenabilité'),
  scalability('Scalabilité'),
  observability('Observabilité'),
  cost('Efficience Coût');

  /// Construit un attribut qualité.
  const AdrQualityAttribute(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise un attribut qualité depuis JSON.
  static AdrQualityAttribute fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final a in values) {
        if (a.name.toLowerCase() == norm || a.label.toLowerCase() == norm) {
          return a;
        }
      }
      switch (norm) {
        case 'perf':
        case 'latence':
          return AdrQualityAttribute.performance;
        case 'securite':
          return AdrQualityAttribute.security;
        case 'resilience':
        case 'fiabilite':
        case 'availability':
          return AdrQualityAttribute.reliability;
        case 'maintenabilite':
          return AdrQualityAttribute.maintainability;
        case 'scalabilite':
          return AdrQualityAttribute.scalability;
        case 'observabilite':
          return AdrQualityAttribute.observability;
        case 'cout':
        case 'finops':
          return AdrQualityAttribute.cost;
      }
    }
    return AdrQualityAttribute.maintainability;
  }
}

/// Sens de variation d'un attribut qualité suite à la décision.
enum AdrQualityDirection {
  improved('Amélioré'),
  neutral('Neutre'),
  degraded('Dégradé');

  /// Construit une direction d'impact qualité.
  const AdrQualityDirection(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise depuis JSON.
  static AdrQualityDirection fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final d in values) {
        if (d.name.toLowerCase() == norm || d.label.toLowerCase() == norm) {
          return d;
        }
      }
      if (norm == 'ameliore' || norm == 'positive' || norm == 'up') {
        return AdrQualityDirection.improved;
      }
      if (norm == 'degrade' || norm == 'negative' || norm == 'down') {
        return AdrQualityDirection.degraded;
      }
    }
    return AdrQualityDirection.neutral;
  }
}

/// Impact d'un ADR sur un axe qualité donné.
@immutable
class AdrQualityImpact {
  /// Construit un impact sur un attribut qualité.
  const AdrQualityImpact({
    required this.attribute,
    this.direction = AdrQualityDirection.improved,
    this.notes = '',
  });

  /// Attribut qualité ciblé.
  final AdrQualityAttribute attribute;

  /// Sens d'évolution.
  final AdrQualityDirection direction;

  /// Justification ou détail chiffré.
  final String notes;

  /// Copie modifiée.
  AdrQualityImpact copyWith({
    AdrQualityAttribute? attribute,
    AdrQualityDirection? direction,
    String? notes,
  }) => AdrQualityImpact(
    attribute: attribute ?? this.attribute,
    direction: direction ?? this.direction,
    notes: notes ?? this.notes,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'attribute': attribute.name,
    'direction': direction.name,
    if (notes.trim().isNotEmpty) 'notes': notes.trim(),
  };

  /// Désérialise depuis JSON.
  factory AdrQualityImpact.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('AdrQualityImpact invalide.');
    }
    return AdrQualityImpact(
      attribute: AdrQualityAttribute.fromJson(raw['attribute']),
      direction: AdrQualityDirection.fromJson(raw['direction']),
      notes: (raw['notes'] as String? ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdrQualityImpact &&
          other.attribute == attribute &&
          other.direction == direction &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(attribute, direction, notes);
}

/// Option envisagée lors d'un arbitrage architectural MADR.
@immutable
class AdrOptionConsidered {
  /// Construit une option d'architecture comparée.
  AdrOptionConsidered({
    required this.title,
    this.description = '',
    List<String> pros = const <String>[],
    List<String> cons = const <String>[],
    this.isChosen = false,
  }) : pros = List<String>.unmodifiable(_dedupeStrings(pros)),
       cons = List<String>.unmodifiable(_dedupeStrings(cons));

  /// Nom court de l'option envisagée.
  final String title;

  /// Résumé de l'option ou de son principe de mise en œuvre.
  final String description;

  /// Avantages identifiés.
  final List<String> pros;

  /// Inconvénients, coûts ou limites identifiés.
  final List<String> cons;

  /// Indique si cette option est celle retenue dans la décision.
  final bool isChosen;

  /// Vérifie les invariants de l'option.
  void validate() {
    if (title.trim().isEmpty) {
      throw const FormatException(
        'AdrOptionConsidered.title ne peut pas être vide.',
      );
    }
  }

  /// Copie modifiée.
  AdrOptionConsidered copyWith({
    String? title,
    String? description,
    List<String>? pros,
    List<String>? cons,
    bool? isChosen,
  }) => AdrOptionConsidered(
    title: title ?? this.title,
    description: description ?? this.description,
    pros: pros ?? this.pros,
    cons: cons ?? this.cons,
    isChosen: isChosen ?? this.isChosen,
  );

  /// Sérialise l'option en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'title': title,
    if (description.trim().isNotEmpty) 'description': description.trim(),
    if (pros.isNotEmpty) 'pros': pros,
    if (cons.isNotEmpty) 'cons': cons,
    'isChosen': isChosen,
  };

  /// Désérialise une option depuis JSON.
  factory AdrOptionConsidered.fromJson(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      return AdrOptionConsidered(title: raw.trim());
    }
    if (raw is! Map) {
      throw const FormatException('AdrOptionConsidered invalide.');
    }
    final item = AdrOptionConsidered(
      title: (raw['title'] as String? ?? raw['name'] as String? ?? '').trim(),
      description: (raw['description'] as String? ?? '').trim(),
      pros: _readStringList(raw['pros']),
      cons: _readStringList(raw['cons']),
      isChosen: raw['isChosen'] as bool? ?? false,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdrOptionConsidered &&
          other.title == title &&
          other.description == description &&
          _listEquals(other.pros, pros) &&
          _listEquals(other.cons, cons) &&
          other.isChosen == isChosen;

  @override
  int get hashCode => Object.hash(
    title,
    description,
    Object.hashAll(pros),
    Object.hashAll(cons),
    isChosen,
  );
}

/// Fiche immuable d'un Architecture Decision Record (format MADR enrichi).
@immutable
class ArchitectureDecisionRecord {
  /// Couches hexagonales métier recevant les ADR de nature [AdrKind.functional].
  static const Set<BuildTechStackSection> functionalBuildLayers =
      <BuildTechStackSection>{
        BuildTechStackSection.domain,
        BuildTechStackSection.useCaseSaga,
      };

  /// Désérialise une liste de couches hexagonales Build (`name`, `slug` ou `label`).
  static List<BuildTechStackSection> parseBuildLayers(Object? raw) =>
      _readBuildLayers(raw);

  /// Construit un ADR immuable.
  ArchitectureDecisionRecord({
    required this.id,
    required this.number,
    required this.title,
    this.status = AdrStatus.proposed,
    this.scope = AdrScope.workspace,
    String? domainId,
    this.kind = AdrKind.functional,
    this.category = AdrCategory.architecture,
    this.context = '',
    this.decision = '',
    List<AdrOptionConsidered> optionsConsidered = const <AdrOptionConsidered>[],
    List<String> positiveConsequences = const <String>[],
    List<String> negativeConsequences = const <String>[],
    List<String> risks = const <String>[],
    String? supersededById,
    List<String> supersedesIds = const <String>[],
    List<String> linkedServiceIds = const <String>[],
    List<String> linkedBoundedContextIds = const <String>[],
    List<String> linkedCapabilityIds = const <String>[],
    List<String> linkedContractIds = const <String>[],
    List<String> linkedValueObjectIds = const <String>[],
    List<String> linkedUseCaseIds = const <String>[],
    List<String> linkedSagaIds = const <String>[],
    String? techStackId,
    List<BuildTechStackSection> buildLayers = const <BuildTechStackSection>[],
    List<String> linkedSpecRefs = const <String>[],
    List<AdrSystemImpact> systemImpacts = const <AdrSystemImpact>[],
    List<String> decisionDrivers = const <String>[],
    String mermaidDiagram = '',
    DateTime? reviewDate,
    String reviewTrigger = '',
    List<String> enforcementRules = const <String>[],
    List<String> verificationCriteria = const <String>[],
    List<AdrImplementationStep> implementationSteps =
        const <AdrImplementationStep>[],
    AdrCostImpact? costImpact,
    List<AdrQualityImpact> qualityImpacts = const <AdrQualityImpact>[],
    List<String> tags = const <String>[],
    List<String> deciders = const <String>[],
    DateTime? decidedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : domainId = scope == AdrScope.domain && domainId != null && domainId.trim().isNotEmpty
           ? domainId.trim()
           : null,
       optionsConsidered = List<AdrOptionConsidered>.unmodifiable(
         optionsConsidered,
       ),
       positiveConsequences = List<String>.unmodifiable(
         _dedupeStrings(positiveConsequences),
       ),
       negativeConsequences = List<String>.unmodifiable(
         _dedupeStrings(negativeConsequences),
       ),
       risks = List<String>.unmodifiable(_dedupeStrings(risks)),
       supersededById =
           supersededById != null && supersededById.trim().isNotEmpty
           ? supersededById.trim()
           : null,
       supersedesIds = List<String>.unmodifiable(_dedupeStrings(supersedesIds)),
       linkedServiceIds = List<String>.unmodifiable(
         _dedupeStrings(linkedServiceIds),
       ),
       linkedBoundedContextIds = List<String>.unmodifiable(
         _dedupeStrings(linkedBoundedContextIds),
       ),
       linkedCapabilityIds = List<String>.unmodifiable(
         _dedupeStrings(linkedCapabilityIds),
       ),
       linkedContractIds = List<String>.unmodifiable(
         _dedupeStrings(linkedContractIds),
       ),
       linkedValueObjectIds = List<String>.unmodifiable(
         _dedupeStrings(linkedValueObjectIds),
       ),
       linkedUseCaseIds = List<String>.unmodifiable(
         _dedupeStrings(linkedUseCaseIds),
       ),
       linkedSagaIds = List<String>.unmodifiable(_dedupeStrings(linkedSagaIds)),
       techStackId = kind == AdrKind.build &&
               techStackId != null &&
               techStackId.trim().isNotEmpty
           ? techStackId.trim()
           : null,
       buildLayers = kind == AdrKind.build
           ? _normalizeBuildLayers(buildLayers)
           : const <BuildTechStackSection>[],
       linkedSpecRefs = List<String>.unmodifiable(
         _dedupeStrings(linkedSpecRefs),
       ),
       systemImpacts = List<AdrSystemImpact>.unmodifiable(systemImpacts),
       decisionDrivers = List<String>.unmodifiable(
         _dedupeStrings(decisionDrivers),
       ),
       mermaidDiagram = mermaidDiagram.trim(),
       reviewDate = reviewDate?.toUtc(),
       reviewTrigger = reviewTrigger.trim(),
       enforcementRules = List<String>.unmodifiable(
         _dedupeStrings(enforcementRules),
       ),
       verificationCriteria = List<String>.unmodifiable(
         _dedupeStrings(verificationCriteria),
       ),
       implementationSteps = List<AdrImplementationStep>.unmodifiable(
         implementationSteps,
       ),
       costImpact = (costImpact != null && !costImpact.isEmpty)
           ? costImpact
           : null,
       qualityImpacts = List<AdrQualityImpact>.unmodifiable(qualityImpacts),
       tags = List<String>.unmodifiable(_dedupeStrings(tags)),
       deciders = List<String>.unmodifiable(_dedupeStrings(deciders)),
       decidedAt = decidedAt?.toUtc(),
       createdAt = createdAt?.toUtc(),
       updatedAt = updatedAt?.toUtc();

  /// Identifiant technique stable (ex. `adr_xxx`).
  final String id;

  /// Numéro séquentiel de l'ADR (`>= 1`, affiché en `ADR-0001`).
  final int number;

  /// Titre synthétique de la décision.
  final String title;

  /// Statut du cycle de vie ([AdrStatus]).
  final AdrStatus status;

  /// Portée d'application ([AdrScope.workspace] ou [AdrScope.domain]).
  final AdrScope scope;

  /// Identifiant du domaine ciblé lorsque [scope] vaut [AdrScope.domain].
  final String? domainId;

  /// Nature d'application de l'ADR ([AdrKind.functional] ou [AdrKind.build]).
  final AdrKind kind;

  /// Catégorie architecturale.
  final AdrCategory category;

  /// Contexte, problème posé et forces / contraintes en présence.
  final String context;

  /// Décision retenue et principes directeurs associés.
  final String decision;

  /// Options envisagées et comparaison pour/contre.
  final List<AdrOptionConsidered> optionsConsidered;

  /// Conséquences positives attendues.
  final List<String> positiveConsequences;

  /// Compromis, coûts ou conséquences négatives acceptées.
  final List<String> negativeConsequences;

  /// Risques identifiés et mesures d'atténuation.
  final List<String> risks;

  /// Identifiant de l'ADR qui remplace celui-ci lorsque [status] vaut [AdrStatus.superseded].
  final String? supersededById;

  /// Identifiants des ADR antérieurs remplacés par celui-ci.
  final List<String> supersedesIds;

  /// Systèmes/services ([Microservice.id]) impactés.
  final List<String> linkedServiceIds;

  /// Bounded Contexts (`BoundedContext.id`) concernés par la décision.
  final List<String> linkedBoundedContextIds;

  /// Business Capabilities (`EnterpriseCapability.id`) concernées par la décision.
  final List<String> linkedCapabilityIds;

  /// Modèles ou contrats ([DomainContracts]) impactés.
  final List<String> linkedContractIds;

  /// Value Objects ([ValueObjectSpec.id]) concernés ou imposés.
  final List<String> linkedValueObjectIds;

  /// Cas d'usage ([ApplicationUseCaseSpec.id]) impactés.
  final List<String> linkedUseCaseIds;

  /// Sagas ([OrchestrationSagaSpec.id]) impactées.
  final List<String> linkedSagaIds;

  /// Stack technique ([BuildTechStackProfile.id]) concernée lorsque [kind]
  /// vaut [AdrKind.build] (`null` = aucune stack associée).
  final String? techStackId;

  /// Couches hexagonales ciblées lorsque [kind] vaut [AdrKind.build]
  /// (vide = aucune couche associée).
  final List<BuildTechStackSection> buildLayers;

  /// Références Spec associées (`EXF-xxx`, `NFR-xxx`, `RG-xxx`, `JRN-xxx`).
  final List<String> linkedSpecRefs;

  /// Impacts envisagés sur les systèmes et services existants du workspace.
  final List<AdrSystemImpact> systemImpacts;

  /// Critères de décision / forces ayant pesé dans l'arbitrage.
  final List<String> decisionDrivers;

  /// Diagramme Mermaid illustrant la décision (architecture, flux, séquence).
  final String mermaidDiagram;

  /// Date cible optionnelle de réévaluation de la décision.
  final DateTime? reviewDate;

  /// Condition / déclencheur de révision (ex. seuil de trafic ou jalon).
  final String reviewTrigger;

  /// Règles d'application impératives injectées dans les prompts Build.
  final List<String> enforcementRules;

  /// Critères de vérification / Fitness Functions (tests d'architecture, QA,Perf).
  final List<String> verificationCriteria;

  /// Plan d'action ou de migration associé à l'ADR.
  final List<AdrImplementationStep> implementationSteps;

  /// Estimation synthétique d'impact FinOps (CAPEX / OPEX).
  final AdrCostImpact? costImpact;

  /// Impacts évalués sur les attributs qualité.
  final List<AdrQualityImpact> qualityImpacts;

  /// Mots-clés libres.
  final List<String> tags;

  /// Décideurs ou rôles impliqués (ex. `Architecte SI`, `Tech Lead Backend`).
  final List<String> deciders;

  /// Date UTC de validation/décision.
  final DateTime? decidedAt;

  /// Date UTC de création.
  final DateTime? createdAt;

  /// Date UTC de dernière modification.
  final DateTime? updatedAt;

  /// Code normalisé `ADR-0001`.
  String get code => AdrCatalog.formatCode(number);

  /// Date de référence principale pour le tri chronologique ([createdAt],
  /// à défaut [decidedAt], sinon [updatedAt]).
  DateTime? get referenceDate => createdAt ?? decidedAt ?? updatedAt;

  /// Compare deux ADR du plus récent au plus ancien (par [referenceDate]
  /// décroissante, avec repli déterministe sur [number] décroissant).
  static int compareNewestFirst(
    ArchitectureDecisionRecord a,
    ArchitectureDecisionRecord b,
  ) {
    final da = a.referenceDate;
    final db = b.referenceDate;
    if (da == null && db == null) {
      return b.number.compareTo(a.number);
    }
    if (da == null) return 1;
    if (db == null) return -1;
    final cmp = db.compareTo(da);
    return cmp != 0 ? cmp : b.number.compareTo(a.number);
  }

  /// Compare deux ADR selon [order].
  static int compareBySortOrder(
    ArchitectureDecisionRecord a,
    ArchitectureDecisionRecord b, [
    AdrSortOrder order = AdrSortOrder.newestFirst,
  ]) {
    switch (order) {
      case AdrSortOrder.newestFirst:
        return compareNewestFirst(a, b);
      case AdrSortOrder.oldestFirst:
        return compareNewestFirst(b, a);
      case AdrSortOrder.recentlyUpdated:
        final da = a.updatedAt ?? a.decidedAt ?? a.createdAt;
        final db = b.updatedAt ?? b.decidedAt ?? b.createdAt;
        if (da == null && db == null) {
          return b.number.compareTo(a.number);
        }
        if (da == null) return 1;
        if (db == null) return -1;
        final cmp = db.compareTo(da);
        return cmp != 0 ? cmp : b.number.compareTo(a.number);
      case AdrSortOrder.titleAsc:
        final cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return cmp != 0 ? cmp : b.number.compareTo(a.number);
    }
  }

  /// Ensemble unifié des identifiants de systèmes/services ciblés par cet ADR
  /// (fusion de [linkedServiceIds] et [systemImpacts]).
  Set<String> get allImpactedServiceIds => <String>{
    ...linkedServiceIds,
    for (final impact in systemImpacts)
      if (impact.systemId.trim().isNotEmpty) impact.systemId.trim(),
  };

  /// Indique si cet ADR cible ou impacte le système/service [serviceId].
  bool impactsSystem(String serviceId) {
    final trimmed = serviceId.trim();
    if (trimmed.isEmpty) return false;
    return linkedServiceIds.contains(trimmed) ||
        systemImpacts.any((i) => i.systemId == trimmed);
  }

  /// Indique si cet ADR concerne explicitement le Bounded Context [boundedContextId].
  bool impactsBoundedContext(String boundedContextId) {
    final trimmed = boundedContextId.trim();
    if (trimmed.isEmpty) return false;
    return linkedBoundedContextIds.contains(trimmed);
  }

  /// Indique si cet ADR concerne explicitement la Business Capability [capabilityId].
  bool impactsCapability(String capabilityId) {
    final trimmed = capabilityId.trim();
    if (trimmed.isEmpty) return false;
    return linkedCapabilityIds.contains(trimmed);
  }

  /// Indique si la date de révision est échue (pour un ADR encore actif).
  bool isReviewOverdue([DateTime? reference]) {
    if (reviewDate == null) return false;
    if (status == AdrStatus.superseded ||
        status == AdrStatus.deprecated ||
        status == AdrStatus.rejected) {
      return false;
    }
    final now = (reference ?? DateTime.now()).toUtc();
    return reviewDate!.isBefore(now);
  }

  /// Indique si cet ADR s'applique à [targetDomainId] (soit transverse, soit rattaché au domaine).
  bool appliesToDomain(String? targetDomainId) {
    if (scope == AdrScope.workspace) return true;
    if (targetDomainId == null || targetDomainId.trim().isEmpty) return false;
    return domainId == targetDomainId.trim();
  }

  bool _matchesDomainScope(
    String? targetDomainId, {
    bool includeWorkspace = true,
  }) {
    if (includeWorkspace && scope == AdrScope.workspace) return true;
    if (targetDomainId == null || targetDomainId.trim().isEmpty) return false;
    return scope == AdrScope.domain && domainId == targetDomainId.trim();
  }

  /// Indique si cet ADR doit être injecté dans les prompts IA de l'espace
  /// Design pour [targetDomainId] (uniquement les ADR [AdrStatus.accepted] de
  /// nature [AdrKind.functional]).
  bool appliesToDesign(
    String? targetDomainId, {
    bool includeWorkspace = true,
  }) =>
      status.isBinding &&
      kind == AdrKind.functional &&
      _matchesDomainScope(targetDomainId, includeWorkspace: includeWorkspace);

  /// Indique si cet ADR doit être injecté dans un prompt IA Build ciblant
  /// [domainId], la couche hexagonale [section] et la stack [techStackId].
  ///
  /// - [AdrKind.functional] : uniquement sur les couches métier
  ///   ([functionalBuildLayers] : `Domain`, `UseCase / Saga`).
  /// - [AdrKind.build] : uniquement si une stack correspondant à [techStackId]
  ///   ET la couche [section] sont associées à l'ADR (si stack ou couches vides,
  ///   aucune stack / aucune couche n'est ciblée).
  bool appliesToBuildPrompt({
    required String? domainId,
    required BuildTechStackSection section,
    String? techStackId,
    bool includeWorkspace = true,
  }) {
    if (!status.isBinding) return false;
    if (!_matchesDomainScope(domainId, includeWorkspace: includeWorkspace)) {
      return false;
    }
    if (kind == AdrKind.functional) {
      return functionalBuildLayers.contains(section);
    }
    final adrStack = this.techStackId;
    final promptStack = techStackId?.trim();
    if (adrStack == null || adrStack.isEmpty) return false;
    if (promptStack == null || promptStack.isEmpty || adrStack != promptStack) {
      return false;
    }
    return buildLayers.contains(section);
  }

  /// Indique si [query] correspond au code, titre, contexte, décision, impacts, tags ou références.
  bool matchesQuery(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    return code.toLowerCase().contains(needle) ||
        title.toLowerCase().contains(needle) ||
        context.toLowerCase().contains(needle) ||
        decision.toLowerCase().contains(needle) ||
        kind.label.toLowerCase().contains(needle) ||
        category.label.toLowerCase().contains(needle) ||
        status.label.toLowerCase().contains(needle) ||
        buildLayers.any(
          (l) =>
              l.label.toLowerCase().contains(needle) ||
              l.slug.toLowerCase().contains(needle),
        ) ||
        decisionDrivers.any((d) => d.toLowerCase().contains(needle)) ||
        enforcementRules.any((r) => r.toLowerCase().contains(needle)) ||
        systemImpacts.any(
          (i) =>
              i.systemLabel.toLowerCase().contains(needle) ||
              i.summary.toLowerCase().contains(needle),
        ) ||
        tags.any((t) => t.toLowerCase().contains(needle)) ||
        linkedSpecRefs.any((r) => r.toLowerCase().contains(needle)) ||
        deciders.any((d) => d.toLowerCase().contains(needle));
  }

  /// Vérifie les invariants de l'ADR.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'ArchitectureDecisionRecord.id ne peut pas être vide.',
      );
    }
    if (number < 1) {
      throw const FormatException(
        'ArchitectureDecisionRecord.number doit être >= 1.',
      );
    }
    if (title.trim().length < 2 || title.trim().length > 255) {
      throw const FormatException(
        'Le titre de l’ADR doit contenir entre 2 et 255 caractères.',
      );
    }
    if (scope == AdrScope.domain && (domainId == null || domainId!.isEmpty)) {
      throw const FormatException(
        'Un ADR de portée « Domaine applicatif » doit référencer un domainId.',
      );
    }
    for (final option in optionsConsidered) {
      option.validate();
    }
    for (final impact in systemImpacts) {
      impact.validate();
    }
    for (final step in implementationSteps) {
      step.validate();
    }
  }

  /// Copie modifiée.
  ArchitectureDecisionRecord copyWith({
    String? id,
    int? number,
    String? title,
    AdrStatus? status,
    AdrScope? scope,
    String? domainId,
    bool clearDomainId = false,
    AdrKind? kind,
    AdrCategory? category,
    String? context,
    String? decision,
    List<AdrOptionConsidered>? optionsConsidered,
    List<String>? positiveConsequences,
    List<String>? negativeConsequences,
    List<String>? risks,
    String? supersededById,
    bool clearSupersededById = false,
    List<String>? supersedesIds,
    List<String>? linkedServiceIds,
    List<String>? linkedBoundedContextIds,
    List<String>? linkedCapabilityIds,
    List<String>? linkedContractIds,
    List<String>? linkedValueObjectIds,
    List<String>? linkedUseCaseIds,
    List<String>? linkedSagaIds,
    String? techStackId,
    bool clearTechStackId = false,
    List<BuildTechStackSection>? buildLayers,
    List<String>? linkedSpecRefs,
    List<AdrSystemImpact>? systemImpacts,
    List<String>? decisionDrivers,
    String? mermaidDiagram,
    DateTime? reviewDate,
    bool clearReviewDate = false,
    String? reviewTrigger,
    List<String>? enforcementRules,
    List<String>? verificationCriteria,
    List<AdrImplementationStep>? implementationSteps,
    AdrCostImpact? costImpact,
    bool clearCostImpact = false,
    List<AdrQualityImpact>? qualityImpacts,
    List<String>? tags,
    List<String>? deciders,
    DateTime? decidedAt,
    bool clearDecidedAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    final nextScope = scope ?? this.scope;
    final nextDomainId = nextScope == AdrScope.workspace
        ? null
        : (clearDomainId ? null : (domainId ?? this.domainId));
    final nextKind = kind ?? this.kind;
    final nextTechStackId = nextKind == AdrKind.functional
        ? null
        : (clearTechStackId ? null : (techStackId ?? this.techStackId));
    final nextBuildLayers = nextKind == AdrKind.functional
        ? const <BuildTechStackSection>[]
        : (buildLayers ?? this.buildLayers);
    return ArchitectureDecisionRecord(
      id: id ?? this.id,
      number: number ?? this.number,
      title: title ?? this.title,
      status: status ?? this.status,
      scope: nextScope,
      domainId: nextDomainId,
      kind: nextKind,
      category: category ?? this.category,
      context: context ?? this.context,
      decision: decision ?? this.decision,
      optionsConsidered: optionsConsidered ?? this.optionsConsidered,
      positiveConsequences: positiveConsequences ?? this.positiveConsequences,
      negativeConsequences: negativeConsequences ?? this.negativeConsequences,
      risks: risks ?? this.risks,
      supersededById: clearSupersededById
          ? null
          : (supersededById ?? this.supersededById),
      supersedesIds: supersedesIds ?? this.supersedesIds,
      linkedServiceIds: linkedServiceIds ?? this.linkedServiceIds,
      linkedBoundedContextIds:
          linkedBoundedContextIds ?? this.linkedBoundedContextIds,
      linkedCapabilityIds: linkedCapabilityIds ?? this.linkedCapabilityIds,
      linkedContractIds: linkedContractIds ?? this.linkedContractIds,
      linkedValueObjectIds: linkedValueObjectIds ?? this.linkedValueObjectIds,
      linkedUseCaseIds: linkedUseCaseIds ?? this.linkedUseCaseIds,
      linkedSagaIds: linkedSagaIds ?? this.linkedSagaIds,
      techStackId: nextTechStackId,
      buildLayers: nextBuildLayers,
      linkedSpecRefs: linkedSpecRefs ?? this.linkedSpecRefs,
      systemImpacts: systemImpacts ?? this.systemImpacts,
      decisionDrivers: decisionDrivers ?? this.decisionDrivers,
      mermaidDiagram: mermaidDiagram ?? this.mermaidDiagram,
      reviewDate: clearReviewDate ? null : (reviewDate ?? this.reviewDate),
      reviewTrigger: reviewTrigger ?? this.reviewTrigger,
      enforcementRules: enforcementRules ?? this.enforcementRules,
      verificationCriteria: verificationCriteria ?? this.verificationCriteria,
      implementationSteps: implementationSteps ?? this.implementationSteps,
      costImpact: clearCostImpact ? null : (costImpact ?? this.costImpact),
      qualityImpacts: qualityImpacts ?? this.qualityImpacts,
      tags: tags ?? this.tags,
      deciders: deciders ?? this.deciders,
      decidedAt: clearDecidedAt ? null : (decidedAt ?? this.decidedAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Sérialise l'ADR en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'number': number,
    'title': title,
    'status': status.name,
    'scope': scope.name,
    if (domainId != null) 'domainId': domainId,
    'kind': kind.name,
    'category': category.name,
    'context': context,
    'decision': decision,
    if (optionsConsidered.isNotEmpty)
      'optionsConsidered': [for (final o in optionsConsidered) o.toJson()],
    if (positiveConsequences.isNotEmpty)
      'positiveConsequences': positiveConsequences,
    if (negativeConsequences.isNotEmpty)
      'negativeConsequences': negativeConsequences,
    if (risks.isNotEmpty) 'risks': risks,
    if (supersededById != null) 'supersededById': supersededById,
    if (supersedesIds.isNotEmpty) 'supersedesIds': supersedesIds,
    if (linkedServiceIds.isNotEmpty) 'linkedServiceIds': linkedServiceIds,
    if (linkedBoundedContextIds.isNotEmpty)
      'linkedBoundedContextIds': linkedBoundedContextIds,
    if (linkedCapabilityIds.isNotEmpty)
      'linkedCapabilityIds': linkedCapabilityIds,
    if (linkedContractIds.isNotEmpty) 'linkedContractIds': linkedContractIds,
    if (linkedValueObjectIds.isNotEmpty)
      'linkedValueObjectIds': linkedValueObjectIds,
    if (linkedUseCaseIds.isNotEmpty) 'linkedUseCaseIds': linkedUseCaseIds,
    if (linkedSagaIds.isNotEmpty) 'linkedSagaIds': linkedSagaIds,
    if (kind == AdrKind.build && techStackId != null)
      'techStackId': techStackId,
    if (kind == AdrKind.build && buildLayers.isNotEmpty)
      'buildLayers': [for (final layer in buildLayers) layer.name],
    if (linkedSpecRefs.isNotEmpty) 'linkedSpecRefs': linkedSpecRefs,
    if (systemImpacts.isNotEmpty)
      'systemImpacts': [for (final i in systemImpacts) i.toJson()],
    if (decisionDrivers.isNotEmpty) 'decisionDrivers': decisionDrivers,
    if (mermaidDiagram.isNotEmpty) 'mermaidDiagram': mermaidDiagram,
    if (reviewDate != null) 'reviewDate': reviewDate!.toIso8601String(),
    if (reviewTrigger.isNotEmpty) 'reviewTrigger': reviewTrigger,
    if (enforcementRules.isNotEmpty) 'enforcementRules': enforcementRules,
    if (verificationCriteria.isNotEmpty)
      'verificationCriteria': verificationCriteria,
    if (implementationSteps.isNotEmpty)
      'implementationSteps': [for (final s in implementationSteps) s.toJson()],
    if (costImpact != null) 'costImpact': costImpact!.toJson(),
    if (qualityImpacts.isNotEmpty)
      'qualityImpacts': [for (final q in qualityImpacts) q.toJson()],
    if (tags.isNotEmpty) 'tags': tags,
    if (deciders.isNotEmpty) 'deciders': deciders,
    if (decidedAt != null) 'decidedAt': decidedAt!.toIso8601String(),
    if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
  };

  /// Désérialise un ADR depuis JSON.
  factory ArchitectureDecisionRecord.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('ArchitectureDecisionRecord invalide.');
    }
    final rawScope = AdrScope.fromJson(raw['scope']);
    final rawDomainId = (raw['domainId'] as String?)?.trim();
    final effectiveScope =
        raw['scope'] == null && rawDomainId != null && rawDomainId.isNotEmpty
        ? AdrScope.domain
        : rawScope;
    final parsedBuildLayers = _readBuildLayers(raw['buildLayers']);
    final effectiveKind = raw['kind'] != null
        ? AdrKind.fromJson(raw['kind'])
        : (parsedBuildLayers.isNotEmpty ? AdrKind.build : AdrKind.functional);
    final rawOptions = raw['optionsConsidered'];
    final rawSystemImpacts = raw['systemImpacts'];
    final rawSteps = raw['implementationSteps'];
    final rawCostImpact = raw['costImpact'];
    final rawQualityImpacts = raw['qualityImpacts'];
    final item = ArchitectureDecisionRecord(
      id: (raw['id'] as String? ?? '').trim(),
      number: (raw['number'] as num?)?.toInt() ?? 1,
      title: (raw['title'] as String? ?? '').trim(),
      status: AdrStatus.fromJson(raw['status']),
      scope: effectiveScope,
      domainId: rawDomainId,
      kind: effectiveKind,
      category: AdrCategory.fromJson(raw['category']),
      context: (raw['context'] as String? ?? '').trim(),
      decision: (raw['decision'] as String? ?? '').trim(),
      optionsConsidered: rawOptions is List
          ? [for (final opt in rawOptions) AdrOptionConsidered.fromJson(opt)]
          : const <AdrOptionConsidered>[],
      positiveConsequences: _readStringList(raw['positiveConsequences']),
      negativeConsequences: _readStringList(raw['negativeConsequences']),
      risks: _readStringList(raw['risks']),
      supersededById: raw['supersededById'] as String?,
      supersedesIds: _readStringList(raw['supersedesIds']),
      linkedServiceIds: _readStringList(raw['linkedServiceIds']),
      linkedBoundedContextIds: _readStringList(raw['linkedBoundedContextIds']),
      linkedCapabilityIds: _readStringList(raw['linkedCapabilityIds']),
      linkedContractIds: _readStringList(raw['linkedContractIds']),
      linkedValueObjectIds: _readStringList(raw['linkedValueObjectIds']),
      linkedUseCaseIds: _readStringList(raw['linkedUseCaseIds']),
      linkedSagaIds: _readStringList(raw['linkedSagaIds']),
      techStackId: raw['techStackId'] as String?,
      buildLayers: parsedBuildLayers,
      linkedSpecRefs: _readStringList(raw['linkedSpecRefs']),
      systemImpacts: rawSystemImpacts is List
          ? [for (final imp in rawSystemImpacts) AdrSystemImpact.fromJson(imp)]
          : const <AdrSystemImpact>[],
      decisionDrivers: _readStringList(raw['decisionDrivers']),
      mermaidDiagram: (raw['mermaidDiagram'] as String? ?? '').trim(),
      reviewDate: _parseDate(raw['reviewDate']),
      reviewTrigger: (raw['reviewTrigger'] as String? ?? '').trim(),
      enforcementRules: _readStringList(raw['enforcementRules']),
      verificationCriteria: _readStringList(raw['verificationCriteria']),
      implementationSteps: rawSteps is List
          ? [for (final st in rawSteps) AdrImplementationStep.fromJson(st)]
          : const <AdrImplementationStep>[],
      costImpact: rawCostImpact is Map
          ? AdrCostImpact.fromJson(rawCostImpact)
          : null,
      qualityImpacts: rawQualityImpacts is List
          ? [for (final q in rawQualityImpacts) AdrQualityImpact.fromJson(q)]
          : const <AdrQualityImpact>[],
      tags: _readStringList(raw['tags']),
      deciders: _readStringList(raw['deciders']),
      decidedAt: _parseDate(raw['decidedAt']),
      createdAt: _parseDate(raw['createdAt']),
      updatedAt: _parseDate(raw['updatedAt']),
    );
    item.validate();
    return item;
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim())?.toUtc();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArchitectureDecisionRecord &&
          other.id == id &&
          other.number == number &&
          other.title == title &&
          other.status == status &&
          other.scope == scope &&
          other.domainId == domainId &&
          other.kind == kind &&
          other.category == category &&
          other.context == context &&
          other.decision == decision &&
          _listEquals(other.optionsConsidered, optionsConsidered) &&
          _listEquals(other.positiveConsequences, positiveConsequences) &&
          _listEquals(other.negativeConsequences, negativeConsequences) &&
          _listEquals(other.risks, risks) &&
          other.supersededById == supersededById &&
          _listEquals(other.supersedesIds, supersedesIds) &&
          _listEquals(other.linkedServiceIds, linkedServiceIds) &&
          _listEquals(other.linkedBoundedContextIds, linkedBoundedContextIds) &&
          _listEquals(other.linkedCapabilityIds, linkedCapabilityIds) &&
          _listEquals(other.linkedContractIds, linkedContractIds) &&
          _listEquals(other.linkedValueObjectIds, linkedValueObjectIds) &&
          _listEquals(other.linkedUseCaseIds, linkedUseCaseIds) &&
          _listEquals(other.linkedSagaIds, linkedSagaIds) &&
          other.techStackId == techStackId &&
          _listEquals(other.buildLayers, buildLayers) &&
          _listEquals(other.linkedSpecRefs, linkedSpecRefs) &&
          _listEquals(other.systemImpacts, systemImpacts) &&
          _listEquals(other.decisionDrivers, decisionDrivers) &&
          other.mermaidDiagram == mermaidDiagram &&
          other.reviewDate == reviewDate &&
          other.reviewTrigger == reviewTrigger &&
          _listEquals(other.enforcementRules, enforcementRules) &&
          _listEquals(other.verificationCriteria, verificationCriteria) &&
          _listEquals(other.implementationSteps, implementationSteps) &&
          other.costImpact == costImpact &&
          _listEquals(other.qualityImpacts, qualityImpacts) &&
          _listEquals(other.tags, tags) &&
          _listEquals(other.deciders, deciders) &&
          other.decidedAt == decidedAt &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hashAll([
    id,
    number,
    title,
    status,
    scope,
    domainId,
    kind,
    category,
    context,
    decision,
    Object.hashAll(optionsConsidered),
    Object.hashAll(positiveConsequences),
    Object.hashAll(negativeConsequences),
    Object.hashAll(risks),
    supersededById,
    Object.hashAll(supersedesIds),
    Object.hashAll(linkedServiceIds),
    Object.hashAll(linkedBoundedContextIds),
    Object.hashAll(linkedCapabilityIds),
    Object.hashAll(linkedContractIds),
    Object.hashAll(linkedValueObjectIds),
    Object.hashAll(linkedUseCaseIds),
    Object.hashAll(linkedSagaIds),
    techStackId,
    Object.hashAll(buildLayers),
    Object.hashAll(linkedSpecRefs),
    Object.hashAll(systemImpacts),
    Object.hashAll(decisionDrivers),
    mermaidDiagram,
    reviewDate,
    reviewTrigger,
    Object.hashAll(enforcementRules),
    Object.hashAll(verificationCriteria),
    Object.hashAll(implementationSteps),
    costImpact,
    Object.hashAll(qualityImpacts),
    Object.hashAll(tags),
    Object.hashAll(deciders),
    decidedAt,
    createdAt,
    updatedAt,
  ]);
}

/// Catalogue workspace des Architecture Decision Records ([AdrCatalog]).
@immutable
class AdrCatalog {
  /// Construit un catalogue d'ADR.
  AdrCatalog({
    List<ArchitectureDecisionRecord> records =
        const <ArchitectureDecisionRecord>[],
    DateTime? updatedAt,
  }) : records = List<ArchitectureDecisionRecord>.unmodifiable(
         [...records]..sort((a, b) => a.number.compareTo(b.number)),
       ),
       updatedAt = updatedAt?.toUtc();

  /// Catalogue vide par défaut.
  static final AdrCatalog empty = AdrCatalog();

  /// Formate un numéro séquentiel en code `ADR-0001`.
  static String formatCode(int number) =>
      'ADR-${number.toString().padLeft(4, '0')}';

  /// Liste ordonnée des ADR du workspace.
  final List<ArchitectureDecisionRecord> records;

  /// Horodatage UTC de dernière modification.
  final DateTime? updatedAt;

  /// Indique si le catalogue ne contient aucun ADR.
  bool get isEmpty => records.isEmpty;

  /// Prochain numéro séquentiel disponible (`>= 1`).
  int get nextNumber {
    var maxNumber = 0;
    for (final r in records) {
      if (r.number > maxNumber) maxNumber = r.number;
    }
    return maxNumber + 1;
  }

  /// Retourne l'ADR portant [id], ou `null`.
  ArchitectureDecisionRecord? recordById(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    final trimmed = id.trim();
    for (final r in records) {
      if (r.id == trimmed) return r;
    }
    return null;
  }

  /// Recherche un ADR par identifiant (`adr_xxx`), code (`ADR-0001` ou `1`)
  /// ou titre (correspondance exacte insensible à la casse, puis sous-chaîne).
  ArchitectureDecisionRecord? findRecord(String? idOrCodeOrTitle) {
    if (idOrCodeOrTitle == null) return null;
    final trimmed = idOrCodeOrTitle.trim();
    if (trimmed.isEmpty) return null;
    final byId = recordById(trimmed);
    if (byId != null) return byId;

    final lower = trimmed.toLowerCase();
    for (final r in records) {
      if (r.code.toLowerCase() == lower) return r;
    }

    final numMatch = RegExp(r'^(?:adr[-_\s]*)?0*(\d+)$', caseSensitive: false)
        .firstMatch(trimmed);
    if (numMatch != null) {
      final parsedNumber = int.tryParse(numMatch.group(1)!);
      if (parsedNumber != null) {
        for (final r in records) {
          if (r.number == parsedNumber) return r;
        }
      }
    }

    for (final r in records) {
      if (r.title.toLowerCase() == lower) return r;
    }
    for (final r in records) {
      if (r.title.toLowerCase().contains(lower)) return r;
    }
    return null;
  }

  /// Retourne les ADR triés selon [order] (les plus récents d'abord par défaut).
  List<ArchitectureDecisionRecord> sortedRecords([
    AdrSortOrder order = AdrSortOrder.newestFirst,
  ]) => [...records]
    ..sort((a, b) => ArchitectureDecisionRecord.compareBySortOrder(a, b, order));

  /// Retourne les ADR du plus récent au plus ancien.
  List<ArchitectureDecisionRecord> get recordsNewestFirst => sortedRecords();

  /// Retourne les ADR transverses (portée workspace).
  List<ArchitectureDecisionRecord> get workspaceWide => [
    for (final r in records)
      if (r.scope == AdrScope.workspace) r,
  ];

  /// Retourne les ADR rattachés au domaine [domainId].
  List<ArchitectureDecisionRecord> forDomain(String domainId) => [
    for (final r in records)
      if (r.scope == AdrScope.domain && r.domainId == domainId) r,
  ];

  /// Retourne tous les ADR qui ciblent ou impactent le système/service [systemId].
  List<ArchitectureDecisionRecord> forSystem(String systemId) => [
    for (final r in records)
      if (r.impactsSystem(systemId)) r,
  ];

  /// Retourne tous les ADR qui concernent le Bounded Context [boundedContextId]
  /// (soit directement via [ArchitectureDecisionRecord.linkedBoundedContextIds],
  /// soit indirectement via un applicatif du contexte si [serviceIds] est fourni).
  List<ArchitectureDecisionRecord> forBoundedContext(
    String boundedContextId, {
    Iterable<String> serviceIds = const <String>[],
  }) {
    final trimmed = boundedContextId.trim();
    if (trimmed.isEmpty) return const <ArchitectureDecisionRecord>[];
    final svcSet = <String>{
      for (final id in serviceIds)
        if (id.trim().isNotEmpty) id.trim(),
    };
    return [
      for (final r in records)
        if (r.impactsBoundedContext(trimmed) ||
            (svcSet.isNotEmpty && svcSet.any(r.impactsSystem)))
          r,
    ];
  }

  /// Retourne tous les ADR qui concernent la Business Capability [capabilityId]
  /// (soit directement via [ArchitectureDecisionRecord.linkedCapabilityIds],
  /// soit indirectement via un Bounded Context réalisant la capability si
  /// [boundedContextIds] est fourni).
  List<ArchitectureDecisionRecord> forCapability(
    String capabilityId, {
    Iterable<String> boundedContextIds = const <String>[],
  }) {
    final trimmed = capabilityId.trim();
    if (trimmed.isEmpty) return const <ArchitectureDecisionRecord>[];
    final bcSet = <String>{
      for (final id in boundedContextIds)
        if (id.trim().isNotEmpty) id.trim(),
    };
    return [
      for (final r in records)
        if (r.impactsCapability(trimmed) ||
            (bcSet.isNotEmpty && bcSet.any(r.impactsBoundedContext)))
          r,
    ];
  }

  /// Retourne les ADR [AdrStatus.accepted] applicables au domaine [domainId]
  /// (décisions transverses workspace + décisions propres au domaine),
  /// éventuellement filtrés par [kind].
  List<ArchitectureDecisionRecord> acceptedForDomain(
    String? domainId, {
    bool includeWorkspace = true,
    AdrKind? kind,
  }) => [
    for (final r in records)
      if (r.status.isBinding &&
          (kind == null || r.kind == kind) &&
          ((includeWorkspace && r.scope == AdrScope.workspace) ||
              (domainId != null &&
                  domainId.trim().isNotEmpty &&
                  r.scope == AdrScope.domain &&
                  r.domainId == domainId.trim())))
        r,
  ];

  /// Retourne les ADR [AdrStatus.accepted] applicables aux prompts IA de
  /// l'espace Design pour [domainId] (uniquement les ADR [AdrKind.functional]).
  List<ArchitectureDecisionRecord> acceptedForDesign(
    String? domainId, {
    bool includeWorkspace = true,
  }) => [
    for (final r in records)
      if (r.appliesToDesign(domainId, includeWorkspace: includeWorkspace)) r,
  ];

  /// Retourne les ADR [AdrStatus.accepted] applicables à un prompt IA Build
  /// ciblant [domainId], la couche hexagonale [section] et la stack [techStackId].
  List<ArchitectureDecisionRecord> acceptedForBuildPrompt({
    required String? domainId,
    required BuildTechStackSection section,
    String? techStackId,
    bool includeWorkspace = true,
  }) => [
    for (final r in records)
      if (r.appliesToBuildPrompt(
        domainId: domainId,
        section: section,
        techStackId: techStackId,
        includeWorkspace: includeWorkspace,
      ))
        r,
  ];

  /// Formate un bloc de contraintes concis des ADR [AdrStatus.accepted] à
  /// injecter dans les prompts IA Design et Build.
  ///
  /// - Si [buildSection] est fourni : filtrage fin Build via
  ///   [acceptedForBuildPrompt] (fonctionnels uniquement sur `Domain` /
  ///   `UseCase / Saga`, Build uniquement si stack et couche correspondent).
  /// - Sinon, si [forDesign] vaut `true` : filtrage Design via
  ///   [acceptedForDesign] (uniquement les ADR [AdrKind.functional]).
  /// - Sinon : tous les ADR acceptés applicables au domaine via
  ///   [acceptedForDomain].
  String formatPromptConstraintsSection({
    String? domainId,
    DomainCatalog? catalog,
    bool includeWorkspace = true,
    bool forDesign = false,
    BuildTechStackSection? buildSection,
    String? techStackId,
    String heading =
        'DÉCISIONS D’ARCHITECTURE ACTIVES (ADR ACCEPTÉS — CONTRAINTES IMPÉRATIVES)',
  }) {
    final applicable = buildSection != null
        ? acceptedForBuildPrompt(
            domainId: domainId,
            section: buildSection,
            techStackId: techStackId,
            includeWorkspace: includeWorkspace,
          )
        : (forDesign
              ? acceptedForDesign(
                  domainId,
                  includeWorkspace: includeWorkspace,
                )
              : acceptedForDomain(
                  domainId,
                  includeWorkspace: includeWorkspace,
                ));
    if (applicable.isEmpty) return '';
    final domainNames = <String, String>{
      if (catalog != null)
        for (final d in catalog.domains) d.id: d.name,
    };
    final serviceById = <String, Microservice>{
      if (catalog != null)
        for (final s in catalog.microservices) s.id: s,
    };
    final stackById = <String, BuildTechStackProfile>{
      if (catalog != null)
        for (final s in catalog.techStacks) s.id: s,
    };
    final buf = StringBuffer()
      ..writeln('$heading :')
      ..writeln(
        'Respecte strictement ces décisions déjà validées (ne propose aucune alternative contradictoire sauf demande explicite de remplacement) :',
      );
    for (final adr in applicable) {
      final scopeLabel = adr.scope == AdrScope.workspace
          ? 'Transverse'
          : 'Domaine applicatif ${domainNames[adr.domainId] ?? adr.domainId ?? ''}';
      final badges = <String>[
        scopeLabel,
        adr.kind.label,
        if (adr.kind == AdrKind.build && adr.techStackId != null)
          'Stack ${stackById[adr.techStackId]?.name ?? adr.techStackId}',
        if (adr.kind == AdrKind.build && adr.buildLayers.isNotEmpty)
          'Couches : ${adr.buildLayers.map((l) => l.label).join(', ')}',
        adr.category.label,
      ];
      buf.writeln('- **${adr.code} · ${adr.title}** [${badges.join(' · ')}]');
      if (adr.decision.trim().isNotEmpty) {
        buf.writeln('  - Décision : ${adr.decision.trim()}');
      }
      if (adr.decisionDrivers.isNotEmpty) {
        buf.writeln(
          '  - Critères directeurs : ${adr.decisionDrivers.join(' ; ')}',
        );
      }
      if (adr.enforcementRules.isNotEmpty) {
        buf.writeln(
          '  - Règles d’application impératives : ${adr.enforcementRules.join(' ; ')}',
        );
      }
      if (adr.verificationCriteria.isNotEmpty) {
        buf.writeln(
          '  - Critères de vérification : ${adr.verificationCriteria.join(' ; ')}',
        );
      }
      if (adr.systemImpacts.isNotEmpty) {
        buf.writeln('  - Impacts sur applicatifs existants :');
        for (final imp in adr.systemImpacts) {
          final svc = serviceById[imp.systemId];
          final svcName = svc != null
              ? '${svc.name} (`${svc.serviceCode}`)'
              : (imp.systemLabel.isNotEmpty ? imp.systemLabel : imp.systemId);
          buf.writeln(
            '    * $svcName [${imp.impactType.label} · ${imp.severity.label}'
            '${imp.breakingChange ? ' · BREAKING' : ''}]'
            '${imp.summary.isEmpty ? '' : ' : ${imp.summary}'}',
          );
        }
      }
      if (adr.context.trim().isNotEmpty) {
        buf.writeln('  - Contexte : ${adr.context.trim()}');
      }
      if (adr.positiveConsequences.isNotEmpty) {
        buf.writeln(
          '  - Bénéfices attendus : ${adr.positiveConsequences.join(' ; ')}',
        );
      }
      if (adr.negativeConsequences.isNotEmpty) {
        buf.writeln(
          '  - Contraintes / compromis : ${adr.negativeConsequences.join(' ; ')}',
        );
      }
    }
    return buf.toString().trimRight();
  }

  /// Vérifie la cohérence globale du catalogue (IDs et numéros uniques).
  void validate() {
    final ids = <String>{};
    final numbers = <int>{};
    for (final record in records) {
      record.validate();
      if (!ids.add(record.id)) {
        throw FormatException('ID d’ADR dupliqué : ${record.id}');
      }
      if (!numbers.add(record.number)) {
        throw FormatException('Numéro d’ADR dupliqué : ${record.code}');
      }
    }
  }

  /// Copie modifiée.
  AdrCatalog copyWith({
    List<ArchitectureDecisionRecord>? records,
    DateTime? updatedAt,
  }) => AdrCatalog(
    records: records ?? this.records,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Sérialise le catalogue en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'records': [for (final r in records) r.toJson()],
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
  };

  /// Désérialise un catalogue depuis JSON.
  factory AdrCatalog.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('AdrCatalog invalide.');
    }
    final rawRecords = raw['records'];
    final catalog = AdrCatalog(
      records: rawRecords is List
          ? [
              for (final item in rawRecords)
                ArchitectureDecisionRecord.fromJson(item),
            ]
          : const <ArchitectureDecisionRecord>[],
      updatedAt: ArchitectureDecisionRecord._parseDate(raw['updatedAt']),
    );
    catalog.validate();
    return catalog;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdrCatalog &&
          _listEquals(other.records, records) &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(Object.hashAll(records), updatedAt);
}
