/// Modèles immuables de l'étape 5 : **Recherche d'impact & Similitudes d'architecture**
/// ([ImpactAnalysisSpec], [ImpactFindingSpec], [ArchitectureSimilaritySpec]).
library;

import 'package:flutter/foundation.dart';

/// Catégorie d'actif existant impacté par la feature en cours de spécification.
enum ImpactTargetKind {
  /// Domaine applicatif (Bounded Context) du catalogue Design.
  domain('Domaine applicatif', 'Domaines applicatifs', 'DOM'),

  /// Applicatif (microservice, BFF, front, app externe, outil open-source).
  service('Applicatif', 'Applicatifs', 'SVC'),

  /// Capacité ou sous-capacité métier/technique portée par un service.
  capability('Capacité', 'Capacités', 'CAP'),

  /// Objet métier existant (modèle Design, Value Object ou objet d'une autre feature).
  businessObject('Objet métier', 'Objets métiers', 'OBJ');

  /// Construit une catégorie de cible d'impact.
  const ImpactTargetKind(this.label, this.pluralLabel, this.shortCode);

  /// Libellé singulier affiché dans les badges et formulaires.
  final String label;

  /// Libellé pluriel affiché dans les filtres et synthèses.
  final String pluralLabel;

  /// Code court de 3 lettres.
  final String shortCode;

  /// Désérialise une catégorie de cible d'impact depuis JSON.
  static ImpactTargetKind fromJson(Object? raw) {
    if (raw is ImpactTargetKind) return raw;
    if (raw is String) {
      final trimmed = raw.trim();
      for (final value in values) {
        if (value.name == trimmed) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
      switch (norm) {
        case 'domain':
        case 'domaine':
        case 'domaine_applicatif':
        case 'dom':
        case 'bounded_context':
          return ImpactTargetKind.domain;
        case 'service':
        case 'microservice':
        case 'system':
        case 'systeme':
        case 'système':
        case 'applicatif':
        case 'applicatifs':
        case 'svc':
          return ImpactTargetKind.service;
        case 'capability':
        case 'capacite':
        case 'capacité':
        case 'sub_capability':
        case 'cap':
          return ImpactTargetKind.capability;
        case 'businessobject':
        case 'business_object':
        case 'objet_metier':
        case 'objet_métier':
        case 'model':
        case 'entity':
        case 'obj':
          return ImpactTargetKind.businessObject;
      }
    }
    return ImpactTargetKind.businessObject;
  }
}

/// Niveau d'impact estimé sur un actif existant.
enum ImpactLevel {
  /// Impact fort / structurant (modification majeure, couplage fort ou risque cassant).
  high('Fort'),

  /// Impact modéré (extension additive ou intégration notable).
  medium('Moyen'),

  /// Impact faible ou consultatif (réutilisation directe sans modification).
  low('Faible');

  /// Construit un niveau d'impact.
  const ImpactLevel(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise un niveau d'impact depuis JSON.
  static ImpactLevel fromJson(Object? raw) {
    if (raw is ImpactLevel) return raw;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.name == norm || value.label.toLowerCase() == norm) {
          return value;
        }
      }
      switch (norm) {
        case 'fort':
        case 'critical':
        case 'critique':
        case 'eleve':
        case 'élevé':
          return ImpactLevel.high;
        case 'moyen':
        case 'moderate':
        case 'modere':
        case 'modéré':
          return ImpactLevel.medium;
        case 'faible':
        case 'minor':
        case 'mineur':
          return ImpactLevel.low;
      }
    }
    return ImpactLevel.medium;
  }
}

/// Action recommandée vis-à-vis d'un actif existant impacté.
enum ImpactActionType {
  /// Réutiliser l'actif existant tel quel sans modification structurelle.
  reuse('Réutiliser tel quel'),

  /// Étendre l'actif existant de manière additive et rétrocompatible.
  extend('Étendre (additif)'),

  /// Modifier ou faire évoluer l'actif existant (attention aux impacts aval).
  modify('Modifier / Adapter'),

  /// Intégrer ou consommer l'actif existant via API, événement ou ACL.
  integrate('Intégrer / Consommer'),

  /// Créer un nouvel actif distinct en s'inspirant du design de l'existant.
  createNew('Créer nouveau (inspiré de)');

  /// Construit un type d'action d'impact.
  const ImpactActionType(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise un type d'action depuis JSON.
  static ImpactActionType fromJson(Object? raw) {
    if (raw is ImpactActionType) return raw;
    if (raw is String) {
      final trimmed = raw.trim();
      for (final value in values) {
        if (value.name == trimmed) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
      switch (norm) {
        case 'reuse':
        case 'reutiliser':
        case 'réutiliser':
          return ImpactActionType.reuse;
        case 'extend':
        case 'etendre':
        case 'étendre':
        case 'enrich':
          return ImpactActionType.extend;
        case 'modify':
        case 'modifier':
        case 'adapt':
        case 'adapter':
        case 'update':
          return ImpactActionType.modify;
        case 'integrate':
        case 'integrer':
        case 'intégrer':
        case 'consume':
        case 'depend':
          return ImpactActionType.integrate;
        case 'createnew':
        case 'create_new':
        case 'create':
        case 'new':
        case 'creer':
        case 'créer':
          return ImpactActionType.createNew;
      }
    }
    return ImpactActionType.extend;
  }
}

/// Statut de décision de l'utilisateur sur un impact ou une similitude proposée.
enum ImpactDecisionStatus {
  /// Proposition en attente de revue utilisateur.
  proposed('Proposé'),

  /// Impact ou similitude validée et retenue pour le design.
  accepted('Validé'),

  /// Proposition écartée / non retenue.
  rejected('Écarté');

  /// Construit un statut de décision.
  const ImpactDecisionStatus(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise un statut de décision depuis JSON.
  static ImpactDecisionStatus fromJson(Object? raw) {
    if (raw is ImpactDecisionStatus) return raw;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.name == norm || value.label.toLowerCase() == norm) {
          return value;
        }
      }
      switch (norm) {
        case 'valide':
        case 'validé':
        case 'approved':
        case 'validated':
          return ImpactDecisionStatus.accepted;
        case 'ecarte':
        case 'écarté':
        case 'dismissed':
        case 'ignored':
          return ImpactDecisionStatus.rejected;
      }
    }
    return ImpactDecisionStatus.proposed;
  }
}

/// Axe de similitude dans le design d'architecture.
enum ArchitectureSimilarityCategory {
  /// Alignement de frontière de domaine / Bounded Context.
  domainBoundary('Frontière de domaine'),

  /// Topologie de services (BFF, front, microservice, app externe, outil open-source).
  serviceTopology('Topologie de services'),

  /// Mutualisation ou réutilisation d'une capacité / sous-capacité existante.
  capabilityReuse('Mutualisation de capacité'),

  /// Similitude de modèle de données, d'objets métiers ou de Value Objects.
  dataModel('Modèle de données & Objets'),

  /// Pattern d'intégration (endpoints entrants, ACL sortante, événements, Saga / orchestration).
  integrationPattern('Intégration / Événements & API'),

  /// Pattern transverse / socle (sécurité, audit, gouvernance, Shared Kernel).
  crossCutting('Transverse / Socle');

  /// Construit une catégorie de similitude architecturale.
  const ArchitectureSimilarityCategory(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise une catégorie de similitude depuis JSON.
  static ArchitectureSimilarityCategory fromJson(Object? raw) {
    if (raw is ArchitectureSimilarityCategory) return raw;
    if (raw is String) {
      final trimmed = raw.trim();
      for (final value in values) {
        if (value.name == trimmed) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
      switch (norm) {
        case 'domainboundary':
        case 'domain_boundary':
        case 'domain':
        case 'bounded_context':
          return ArchitectureSimilarityCategory.domainBoundary;
        case 'servicetopology':
        case 'service_topology':
        case 'service':
        case 'topology':
          return ArchitectureSimilarityCategory.serviceTopology;
        case 'capabilityreuse':
        case 'capability_reuse':
        case 'capability':
          return ArchitectureSimilarityCategory.capabilityReuse;
        case 'datamodel':
        case 'data_model':
        case 'model':
        case 'business_object':
          return ArchitectureSimilarityCategory.dataModel;
        case 'integrationpattern':
        case 'integration_pattern':
        case 'integration':
        case 'events':
        case 'api':
          return ArchitectureSimilarityCategory.integrationPattern;
        case 'crosscutting':
        case 'cross_cutting':
        case 'transverse':
        case 'shared':
          return ArchitectureSimilarityCategory.crossCutting;
      }
    }
    return ArchitectureSimilarityCategory.dataModel;
  }
}

List<String> _cleanStrings(Iterable<Object?>? raw) {
  if (raw == null) return const <String>[];
  final seen = <String>{};
  final result = <String>[];
  for (final item in raw) {
    if (item is String) {
      final trimmed = item.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
  }
  return List<String>.unmodifiable(result);
}

int _clampScore(Object? raw, {int fallback = 50}) {
  if (raw is int) return raw.clamp(0, 100);
  if (raw is num) return raw.round().clamp(0, 100);
  if (raw is String) {
    final parsed = int.tryParse(raw.trim().replaceAll('%', ''));
    if (parsed != null) return parsed.clamp(0, 100);
  }
  return fallback;
}

/// Constat unitaire d'impact sur un domaine, service, capacité ou objet métier existant.
@immutable
class ImpactFindingSpec {
  /// Construit un constat d'impact immuable.
  ImpactFindingSpec({
    required this.id,
    this.code = '',
    required this.targetKind,
    this.targetId = '',
    this.targetCode = '',
    required this.targetName,
    this.targetDomainId = '',
    this.targetDomainName = '',
    this.sourceScope = 'design',
    this.impactLevel = ImpactLevel.medium,
    this.actionType = ImpactActionType.extend,
    int similarityScore = 50,
    List<String> matchedTerms = const <String>[],
    this.rationale = '',
    this.proposedChanges = '',
    List<String> linkedRequirementIds = const <String>[],
    this.status = ImpactDecisionStatus.proposed,
    this.autoDetected = false,
  }) : similarityScore = similarityScore.clamp(0, 100),
       matchedTerms = List<String>.unmodifiable(
         matchedTerms
             .map((e) => e.trim())
             .where((e) => e.isNotEmpty)
             .toSet()
             .toList(),
       ),
       linkedRequirementIds = List<String>.unmodifiable(
         linkedRequirementIds
             .map((e) => e.trim())
             .where((e) => e.isNotEmpty)
             .toSet()
             .toList(),
       );

  /// Identifiant unique stable du constat d'impact.
  final String id;

  /// Code métier court (ex. `IMP-001`).
  final String code;

  /// Type d'actif existant impacté (`domain`, `service`, `capability`, `businessObject`).
  final ImpactTargetKind targetKind;

  /// Identifiant technique de l'actif existant dans le catalogue Design ou une feature sœur.
  final String targetId;

  /// Code canonique ou nom technique de l'actif existant (`domainCode`, `serviceCode`, `technicalName`…).
  final String targetCode;

  /// Nom affiché de l'actif existant.
  final String targetName;

  /// Identifiant optionnel du domaine parent dans le catalogue Design.
  final String targetDomainId;

  /// Libellé du domaine parent ou de la feature source (ex. `Facturation`, `FEAT-01 · Clients`).
  final String targetDomainName;

  /// Origine de l'actif (`design`, `feature`, `workspace`).
  final String sourceScope;

  /// Niveau d'impact estimé (`high`, `medium`, `low`).
  final ImpactLevel impactLevel;

  /// Action recommandée (`reuse`, `extend`, `modify`, `integrate`, `createNew`).
  final ImpactActionType actionType;

  /// Indice de similitude / pertinence (`0..100`).
  final int similarityScore;

  /// Mots-clés, concepts ou agrégats ayant déclenché la correspondance.
  final List<String> matchedTerms;

  /// Justification métier/technique de l'impact détecté.
  final String rationale;

  /// Évolution, adaptation ou intégration recommandée.
  final String proposedChanges;

  /// Codes ou identifiants d'exigences (`EXF-xxx`), capacités fonctionnelles ou agrégats (`AGG-xxx`) reliés.
  final List<String> linkedRequirementIds;

  /// Décision utilisateur (`proposed`, `accepted`, `rejected`).
  final ImpactDecisionStatus status;

  /// Indique si le constat provient du moteur déterministe local.
  final bool autoDetected;

  /// Vrai pour un impact fort encore à arbitrer.
  bool get awaitsDecision =>
      impactLevel == ImpactLevel.high &&
      status == ImpactDecisionStatus.proposed;

  /// Vérifie les invariants du constat d'impact.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('ImpactFindingSpec.id requis.');
    }
    if (targetName.trim().isEmpty) {
      throw const FormatException('ImpactFindingSpec.targetName requis.');
    }
  }

  /// Retourne une copie modifiée du constat d'impact.
  ImpactFindingSpec copyWith({
    String? id,
    String? code,
    ImpactTargetKind? targetKind,
    String? targetId,
    String? targetCode,
    String? targetName,
    String? targetDomainId,
    String? targetDomainName,
    String? sourceScope,
    ImpactLevel? impactLevel,
    ImpactActionType? actionType,
    int? similarityScore,
    List<String>? matchedTerms,
    String? rationale,
    String? proposedChanges,
    List<String>? linkedRequirementIds,
    ImpactDecisionStatus? status,
    bool? autoDetected,
  }) => ImpactFindingSpec(
    id: id ?? this.id,
    code: code ?? this.code,
    targetKind: targetKind ?? this.targetKind,
    targetId: targetId ?? this.targetId,
    targetCode: targetCode ?? this.targetCode,
    targetName: targetName ?? this.targetName,
    targetDomainId: targetDomainId ?? this.targetDomainId,
    targetDomainName: targetDomainName ?? this.targetDomainName,
    sourceScope: sourceScope ?? this.sourceScope,
    impactLevel: impactLevel ?? this.impactLevel,
    actionType: actionType ?? this.actionType,
    similarityScore: similarityScore ?? this.similarityScore,
    matchedTerms: matchedTerms ?? this.matchedTerms,
    rationale: rationale ?? this.rationale,
    proposedChanges: proposedChanges ?? this.proposedChanges,
    linkedRequirementIds: linkedRequirementIds ?? this.linkedRequirementIds,
    status: status ?? this.status,
    autoDetected: autoDetected ?? this.autoDetected,
  );

  /// Sérialise le constat en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (code.isNotEmpty) 'code': code,
    'targetKind': targetKind.name,
    if (targetId.isNotEmpty) 'targetId': targetId,
    if (targetCode.isNotEmpty) 'targetCode': targetCode,
    'targetName': targetName,
    if (targetDomainId.isNotEmpty) 'targetDomainId': targetDomainId,
    if (targetDomainName.isNotEmpty) 'targetDomainName': targetDomainName,
    if (sourceScope.isNotEmpty) 'sourceScope': sourceScope,
    'impactLevel': impactLevel.name,
    'actionType': actionType.name,
    'similarityScore': similarityScore,
    if (matchedTerms.isNotEmpty) 'matchedTerms': matchedTerms,
    if (rationale.isNotEmpty) 'rationale': rationale,
    if (proposedChanges.isNotEmpty) 'proposedChanges': proposedChanges,
    if (linkedRequirementIds.isNotEmpty)
      'linkedRequirementIds': linkedRequirementIds,
    'status': status.name,
    if (autoDetected) 'autoDetected': true,
  };

  /// Désérialise un constat depuis JSON.
  factory ImpactFindingSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('ImpactFindingSpec invalide.');
    }
    final id = (raw['id'] as String?)?.trim() ?? '';
    final targetName =
        (raw['targetName'] as String?)?.trim() ??
        (raw['name'] as String?)?.trim() ??
        '';
    final item = ImpactFindingSpec(
      id: id,
      code: (raw['code'] as String?)?.trim() ?? '',
      targetKind: ImpactTargetKind.fromJson(raw['targetKind'] ?? raw['kind']),
      targetId: (raw['targetId'] as String?)?.trim() ?? '',
      targetCode: (raw['targetCode'] as String?)?.trim() ?? '',
      targetName: targetName,
      targetDomainId: (raw['targetDomainId'] as String?)?.trim() ?? '',
      targetDomainName: (raw['targetDomainName'] as String?)?.trim() ?? '',
      sourceScope: (raw['sourceScope'] as String?)?.trim() ?? 'design',
      impactLevel: ImpactLevel.fromJson(raw['impactLevel'] ?? raw['severity']),
      actionType: ImpactActionType.fromJson(raw['actionType'] ?? raw['action']),
      similarityScore: _clampScore(raw['similarityScore']),
      matchedTerms: _cleanStrings(raw['matchedTerms'] as Iterable<Object?>?),
      rationale: (raw['rationale'] as String?)?.trim() ?? '',
      proposedChanges: (raw['proposedChanges'] as String?)?.trim() ?? '',
      linkedRequirementIds: _cleanStrings(
        raw['linkedRequirementIds'] as Iterable<Object?>?,
      ),
      status: ImpactDecisionStatus.fromJson(raw['status']),
      autoDetected: raw['autoDetected'] == true,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ImpactFindingSpec &&
          other.id == id &&
          other.code == code &&
          other.targetKind == targetKind &&
          other.targetId == targetId &&
          other.targetCode == targetCode &&
          other.targetName == targetName &&
          other.targetDomainId == targetDomainId &&
          other.targetDomainName == targetDomainName &&
          other.sourceScope == sourceScope &&
          other.impactLevel == impactLevel &&
          other.actionType == actionType &&
          other.similarityScore == similarityScore &&
          listEquals(other.matchedTerms, matchedTerms) &&
          other.rationale == rationale &&
          other.proposedChanges == proposedChanges &&
          listEquals(other.linkedRequirementIds, linkedRequirementIds) &&
          other.status == status &&
          other.autoDetected == autoDetected;

  @override
  int get hashCode => Object.hash(
    id,
    code,
    targetKind,
    targetId,
    targetCode,
    targetName,
    targetDomainId,
    targetDomainName,
    sourceScope,
    impactLevel,
    actionType,
    similarityScore,
    Object.hashAll(matchedTerms),
    rationale,
    proposedChanges,
    Object.hashAll(linkedRequirementIds),
    status,
    autoDetected,
  );
}

/// Proposition de similitude dans le design d'architecture basée sur l'existant.
@immutable
class ArchitectureSimilaritySpec {
  /// Construit une proposition de similitude architecturale immuable.
  ArchitectureSimilaritySpec({
    required this.id,
    this.code = '',
    required this.title,
    this.category = ArchitectureSimilarityCategory.dataModel,
    this.sourceLabel = '',
    this.sourceDomainId = '',
    int similarityScore = 60,
    this.similarityDescription = '',
    this.designRecommendation = '',
    List<String> reusableElements = const <String>[],
    this.tradeoffs = '',
    this.status = ImpactDecisionStatus.proposed,
    this.autoDetected = false,
  }) : similarityScore = similarityScore.clamp(0, 100),
       reusableElements = List<String>.unmodifiable(
         reusableElements
             .map((e) => e.trim())
             .where((e) => e.isNotEmpty)
             .toSet()
             .toList(),
       );

  /// Identifiant unique stable de la similitude.
  final String id;

  /// Code métier court (ex. `SIM-001`).
  final String code;

  /// Titre synthétique de la similitude d'architecture proposée.
  final String title;

  /// Axe architectural concerné.
  final ArchitectureSimilarityCategory category;

  /// Référence source (domaine, service, capacité, objet ou feature de référence).
  final String sourceLabel;

  /// Identifiant optionnel du domaine Design de référence.
  final String sourceDomainId;

  /// Indice de similitude (`0..100`).
  final int similarityScore;

  /// Explication des points communs fonctionnels ou structurels observés.
  final String similarityDescription;

  /// Recommandation concrète de design d'architecture à appliquer.
  final String designRecommendation;

  /// Liste des briques réutilisables ou à reproduire (domaines, services, capacités, objets, VO, patterns).
  final List<String> reusableElements;

  /// Points de vigilance, risques de couplage ou compromis à arbitrer.
  final String tradeoffs;

  /// Décision utilisateur (`proposed`, `accepted`, `rejected`).
  final ImpactDecisionStatus status;

  /// Indique si la proposition provient du moteur déterministe local.
  final bool autoDetected;

  /// Vérifie les invariants de la similitude architecturale.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('ArchitectureSimilaritySpec.id requis.');
    }
    if (title.trim().isEmpty) {
      throw const FormatException('ArchitectureSimilaritySpec.title requis.');
    }
  }

  /// Retourne une copie modifiée.
  ArchitectureSimilaritySpec copyWith({
    String? id,
    String? code,
    String? title,
    ArchitectureSimilarityCategory? category,
    String? sourceLabel,
    String? sourceDomainId,
    int? similarityScore,
    String? similarityDescription,
    String? designRecommendation,
    List<String>? reusableElements,
    String? tradeoffs,
    ImpactDecisionStatus? status,
    bool? autoDetected,
  }) => ArchitectureSimilaritySpec(
    id: id ?? this.id,
    code: code ?? this.code,
    title: title ?? this.title,
    category: category ?? this.category,
    sourceLabel: sourceLabel ?? this.sourceLabel,
    sourceDomainId: sourceDomainId ?? this.sourceDomainId,
    similarityScore: similarityScore ?? this.similarityScore,
    similarityDescription: similarityDescription ?? this.similarityDescription,
    designRecommendation: designRecommendation ?? this.designRecommendation,
    reusableElements: reusableElements ?? this.reusableElements,
    tradeoffs: tradeoffs ?? this.tradeoffs,
    status: status ?? this.status,
    autoDetected: autoDetected ?? this.autoDetected,
  );

  /// Sérialise la similitude en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (code.isNotEmpty) 'code': code,
    'title': title,
    'category': category.name,
    if (sourceLabel.isNotEmpty) 'sourceLabel': sourceLabel,
    if (sourceDomainId.isNotEmpty) 'sourceDomainId': sourceDomainId,
    'similarityScore': similarityScore,
    if (similarityDescription.isNotEmpty)
      'similarityDescription': similarityDescription,
    if (designRecommendation.isNotEmpty)
      'designRecommendation': designRecommendation,
    if (reusableElements.isNotEmpty) 'reusableElements': reusableElements,
    if (tradeoffs.isNotEmpty) 'tradeoffs': tradeoffs,
    'status': status.name,
    if (autoDetected) 'autoDetected': true,
  };

  /// Désérialise une similitude depuis JSON.
  factory ArchitectureSimilaritySpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('ArchitectureSimilaritySpec invalide.');
    }
    final item = ArchitectureSimilaritySpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      code: (raw['code'] as String?)?.trim() ?? '',
      title: (raw['title'] as String?)?.trim() ?? '',
      category: ArchitectureSimilarityCategory.fromJson(raw['category']),
      sourceLabel: (raw['sourceLabel'] as String?)?.trim() ?? '',
      sourceDomainId: (raw['sourceDomainId'] as String?)?.trim() ?? '',
      similarityScore: _clampScore(raw['similarityScore'], fallback: 60),
      similarityDescription:
          (raw['similarityDescription'] as String?)?.trim() ?? '',
      designRecommendation:
          (raw['designRecommendation'] as String?)?.trim() ?? '',
      reusableElements: _cleanStrings(
        raw['reusableElements'] as Iterable<Object?>?,
      ),
      tradeoffs: (raw['tradeoffs'] as String?)?.trim() ?? '',
      status: ImpactDecisionStatus.fromJson(raw['status']),
      autoDetected: raw['autoDetected'] == true,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArchitectureSimilaritySpec &&
          other.id == id &&
          other.code == code &&
          other.title == title &&
          other.category == category &&
          other.sourceLabel == sourceLabel &&
          other.sourceDomainId == sourceDomainId &&
          other.similarityScore == similarityScore &&
          other.similarityDescription == similarityDescription &&
          other.designRecommendation == designRecommendation &&
          listEquals(other.reusableElements, reusableElements) &&
          other.tradeoffs == tradeoffs &&
          other.status == status &&
          other.autoDetected == autoDetected;

  @override
  int get hashCode => Object.hash(
    id,
    code,
    title,
    category,
    sourceLabel,
    sourceDomainId,
    similarityScore,
    similarityDescription,
    designRecommendation,
    Object.hashAll(reusableElements),
    tradeoffs,
    status,
    autoDetected,
  );
}

/// Livrable complet de l'étape 5 (**Recherche d'impact & Similitudes d'architecture**).
@immutable
class ImpactAnalysisSpec {
  /// Construit un livrable immuable de recherche d'impact.
  ImpactAnalysisSpec({
    this.summary = '',
    List<ImpactFindingSpec> findings = const <ImpactFindingSpec>[],
    List<ArchitectureSimilaritySpec> similarities =
        const <ArchitectureSimilaritySpec>[],
    List<String> risks = const <String>[],
    this.lastAnalyzedAt,
  }) : findings = List<ImpactFindingSpec>.unmodifiable(findings),
       similarities = List<ArchitectureSimilaritySpec>.unmodifiable(
         similarities,
       ),
       risks = List<String>.unmodifiable(
         risks
             .map((e) => e.trim())
             .where((e) => e.isNotEmpty)
             .toSet()
             .toList(),
       );

  /// Instance vide par défaut.
  static final ImpactAnalysisSpec empty = ImpactAnalysisSpec();

  /// Synthèse globale d'architecture et de stratégie de réutilisation / impact.
  final String summary;

  /// Liste ordonnée des impacts identifiés sur les domaines, services, capacités et objets métiers existants.
  final List<ImpactFindingSpec> findings;

  /// Propositions de similitudes dans le design d'architecture.
  final List<ArchitectureSimilaritySpec> similarities;

  /// Risques d'architecture, couplages ou points de vigilance transverses.
  final List<String> risks;

  /// Horodatage UTC de la dernière analyse automatique exécutée.
  final DateTime? lastAnalyzedAt;

  /// Vrai si aucune donnée d'analyse d'impact n'est encore renseignée.
  bool get isEmpty =>
      summary.trim().isEmpty &&
      findings.isEmpty &&
      similarities.isEmpty &&
      risks.isEmpty;

  /// Vrai dès qu'un constat, une similitude, un risque ou une synthèse existe.
  bool get hasContent => !isEmpty;

  /// Nombre total d'éléments structurés (constats d'impact + similitudes d'architecture).
  int get totalItemCount => findings.length + similarities.length;

  /// Filtre les constats par catégorie de cible.
  List<ImpactFindingSpec> findingsByKind(ImpactTargetKind kind) => [
    for (final f in findings)
      if (f.targetKind == kind) f,
  ];

  /// Constats validés par l'utilisateur.
  List<ImpactFindingSpec> get acceptedFindings => [
    for (final f in findings)
      if (f.status == ImpactDecisionStatus.accepted) f,
  ];

  /// Similitudes validées par l'utilisateur.
  List<ArchitectureSimilaritySpec> get acceptedSimilarities => [
    for (final s in similarities)
      if (s.status == ImpactDecisionStatus.accepted) s,
  ];

  /// Vérifie les invariants de l'analyse d'impact.
  void validate() {
    final findingIds = <String>{};
    for (final f in findings) {
      f.validate();
      if (!findingIds.add(f.id)) {
        throw FormatException('Identifiant d’impact dupliqué : ${f.id}');
      }
    }
    final simIds = <String>{};
    for (final s in similarities) {
      s.validate();
      if (!simIds.add(s.id)) {
        throw FormatException('Identifiant de similitude dupliqué : ${s.id}');
      }
    }
  }

  /// Retourne une copie modifiée de l'analyse d'impact.
  ImpactAnalysisSpec copyWith({
    String? summary,
    List<ImpactFindingSpec>? findings,
    List<ArchitectureSimilaritySpec>? similarities,
    List<String>? risks,
    DateTime? lastAnalyzedAt,
    bool clearLastAnalyzedAt = false,
  }) => ImpactAnalysisSpec(
    summary: summary ?? this.summary,
    findings: findings ?? this.findings,
    similarities: similarities ?? this.similarities,
    risks: risks ?? this.risks,
    lastAnalyzedAt: clearLastAnalyzedAt
        ? null
        : (lastAnalyzedAt ?? this.lastAnalyzedAt),
  );

  /// Sérialise l'analyse d'impact en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (summary.trim().isNotEmpty) 'summary': summary.trim(),
    if (findings.isNotEmpty)
      'findings': [for (final f in findings) f.toJson()],
    if (similarities.isNotEmpty)
      'similarities': [for (final s in similarities) s.toJson()],
    if (risks.isNotEmpty) 'risks': risks,
    if (lastAnalyzedAt != null)
      'lastAnalyzedAt': lastAnalyzedAt!.toUtc().toIso8601String(),
  };

  /// Désérialise une analyse d'impact depuis JSON.
  factory ImpactAnalysisSpec.fromJson(Object? raw) {
    if (raw == null) return empty;
    if (raw is! Map) {
      throw const FormatException('ImpactAnalysisSpec invalide.');
    }
    final rawFindings = raw['findings'];
    final rawSimilarities = raw['similarities'];
    final rawDate = raw['lastAnalyzedAt'];
    final item = ImpactAnalysisSpec(
      summary: (raw['summary'] as String?)?.trim() ?? '',
      findings: rawFindings is List
          ? [for (final f in rawFindings) ImpactFindingSpec.fromJson(f)]
          : const <ImpactFindingSpec>[],
      similarities: rawSimilarities is List
          ? [
              for (final s in rawSimilarities)
                ArchitectureSimilaritySpec.fromJson(s),
            ]
          : const <ArchitectureSimilaritySpec>[],
      risks: _cleanStrings(raw['risks'] as Iterable<Object?>?),
      lastAnalyzedAt: rawDate is String && rawDate.trim().isNotEmpty
          ? DateTime.tryParse(rawDate.trim())?.toUtc()
          : null,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ImpactAnalysisSpec &&
          other.summary == summary &&
          listEquals(other.findings, findings) &&
          listEquals(other.similarities, similarities) &&
          listEquals(other.risks, risks) &&
          other.lastAnalyzedAt == lastAnalyzedAt;

  @override
  int get hashCode => Object.hash(
    summary,
    Object.hashAll(findings),
    Object.hashAll(similarities),
    Object.hashAll(risks),
    lastAnalyzedAt,
  );
}
