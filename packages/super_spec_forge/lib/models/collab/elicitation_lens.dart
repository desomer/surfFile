/// Catalogue immuable des lentilles d'Advanced Elicitation ([ElicitationLens],
/// [ElicitationLensCategory], [ElicitationCatalog]).
///
/// Fournit 10 lentilles expertes de challenge (Red Team, Pre-Mortem,
/// Edge-Case Hunter, First Principles, Avocat du Diable, STRIDE/Sécurité,
/// Résilience Jour 2, 5 Pourquoi, Conflits parties prenantes, Ambiguity Killer)
/// ainsi que les lentilles personnalisées créées par l'utilisateur.
library;

import 'package:flutter/foundation.dart';

import 'workshop_collab_target.dart';

/// Catégorie fonctionnelle d'une lentille d'élicitation avancée.
enum ElicitationLensCategory {
  /// Challenge critique, remise en question et détection de biais.
  adversarial('Critique & Risques'),

  /// Exploration des cas limites, ambiguïtés et solidité métier.
  precision('Précision & Cas limites'),

  /// Exigences non fonctionnelles, sécurité, production et résilience.
  nonFunctional('Sécurité & Jour 2'),

  /// Cadrage, simplification et arbitrage des parties prenantes.
  strategy('Stratégie & Arbitrage');

  /// Construit une catégorie de lentille.
  const ElicitationLensCategory(this.label);

  /// Libellé français affiché en regroupement / badge.
  final String label;

  /// Désérialise depuis JSON.
  static ElicitationLensCategory fromJson(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.name.toLowerCase() == norm ||
            value.label.toLowerCase() == norm) {
          return value;
        }
      }
    }
    return ElicitationLensCategory.adversarial;
  }
}

/// Lentille structurée d'Advanced Elicitation injectable dans une séance de
/// challenge ciblé ou en cadre directeur d'un Party Mode.
@immutable
class ElicitationLens {
  /// Crée une lentille d'élicitation immuable.
  const ElicitationLens({
    required this.id,
    required this.name,
    required this.shortLabel,
    required this.category,
    required this.description,
    required this.promptDirective,
    this.iconId = 'psychology',
    this.isCustom = false,
  });

  /// Identifiant stable (ex. `red_team`, `pre_mortem`, `custom_...`).
  final String id;

  /// Nom complet affiché sur les cartes et dans les rapports.
  final String name;

  /// Libellé compact affiché dans les puces et menus rapides.
  final String shortLabel;

  /// Famille de challenge.
  final ElicitationLensCategory category;

  /// Description concise expliquant ce que la lentille détecte.
  final String description;

  /// Consigne méthodologique détaillée transmise à l'agent IA.
  final String promptDirective;

  /// Identifiant d'icône symbolique résolu par l'UI.
  final String iconId;

  /// Indique si la lentille a été créée localement par l'utilisateur.
  final bool isCustom;

  /// Valide les invariants de la lentille.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de lentille requis.');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('Nom de lentille requis.');
    }
    if (promptDirective.trim().isEmpty) {
      throw const FormatException('Consigne méthodologique de lentille requise.');
    }
  }

  /// Retourne une copie modifiée.
  ElicitationLens copyWith({
    String? id,
    String? name,
    String? shortLabel,
    ElicitationLensCategory? category,
    String? description,
    String? promptDirective,
    String? iconId,
    bool? isCustom,
  }) => ElicitationLens(
    id: id ?? this.id,
    name: name ?? this.name,
    shortLabel: shortLabel ?? this.shortLabel,
    category: category ?? this.category,
    description: description ?? this.description,
    promptDirective: promptDirective ?? this.promptDirective,
    iconId: iconId ?? this.iconId,
    isCustom: isCustom ?? this.isCustom,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'shortLabel': shortLabel,
    'category': category.name,
    'description': description,
    'promptDirective': promptDirective,
    'iconId': iconId,
    if (isCustom) 'isCustom': true,
  };

  /// Désérialise depuis JSON.
  factory ElicitationLens.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Lentille d’élicitation JSON invalide.');
    }
    final name = (raw['name'] as String? ?? '').trim();
    final shortLabel = (raw['shortLabel'] as String? ?? '').trim();
    return ElicitationLens(
      id: (raw['id'] as String? ?? '').trim(),
      name: name,
      shortLabel: shortLabel.isEmpty ? name : shortLabel,
      category: ElicitationLensCategory.fromJson(raw['category']),
      description: (raw['description'] as String? ?? '').trim(),
      promptDirective: (raw['promptDirective'] as String? ?? '').trim(),
      iconId: (raw['iconId'] as String? ?? 'psychology').trim(),
      isCustom: raw['isCustom'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ElicitationLens &&
          other.id == id &&
          other.name == name &&
          other.shortLabel == shortLabel &&
          other.category == category &&
          other.description == description &&
          other.promptDirective == promptDirective &&
          other.iconId == iconId &&
          other.isCustom == isCustom;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    shortLabel,
    category,
    description,
    promptDirective,
    iconId,
    isCustom,
  );
}

/// Catalogue officiel des 10 lentilles d'Advanced Elicitation et des
/// recommandations contextuelles par [SpecWorkshopKind].
abstract final class ElicitationCatalog {
  /// Identifiant canonique de la lentille Red Team.
  static const String redTeamId = 'red_team';

  /// Identifiant canonique de la lentille Pre-Mortem.
  static const String preMortemId = 'pre_mortem';

  /// Identifiant canonique de la lentille Edge-Case Hunter.
  static const String edgeCasesId = 'edge_cases';

  /// Identifiant canonique de la lentille First Principles.
  static const String firstPrinciplesId = 'first_principles';

  /// Identifiant canonique de la lentille Avocat du Diable.
  static const String devilsAdvocateId = 'devils_advocate';

  /// Identifiant canonique de la lentille Sécurité STRIDE.
  static const String securityStrideId = 'security_stride';

  /// Identifiant canonique de la lentille Résilience Jour 2.
  static const String day2ResilienceId = 'day2_resilience';

  /// Identifiant canonique de la lentille 5 Pourquoi.
  static const String fiveWhysId = 'five_whys';

  /// Identifiant canonique de la lentille Conflits parties prenantes.
  static const String stakeholderConflictsId = 'stakeholder_conflicts';

  /// Identifiant canonique de la lentille Ambiguity Killer.
  static const String ambiguityKillerId = 'ambiguity_killer';

  /// Ensemble ordonné des 10 lentilles intégrées.
  static const List<ElicitationLens> defaultLenses = <ElicitationLens>[
    ElicitationLens(
      id: redTeamId,
      name: 'Red Team · Critique adversariale',
      shortLabel: 'Red Team',
      category: ElicitationLensCategory.adversarial,
      description:
          'Attaque les hypothèses implicites, failles logiques et contradictions avec les ADR, règles métier ou contrats existants.',
      promptDirective:
          'Adopte une posture Red Team rigoureuse et bienveillante mais sans complaisance : cherche les hypothèses non prouvées, les contradictions internes entre exigences/règles/contrats/ADR, les angles morts architecturaux ou fonctionnels et les zones où le design actuel peut casser.',
      iconId: 'red_team',
    ),
    ElicitationLens(
      id: preMortemId,
      name: 'Pre-Mortem · Échec en prod à J+90',
      shortLabel: 'Pre-Mortem',
      category: ElicitationLensCategory.adversarial,
      description:
          'Suppose que le projet a échoué 3 mois après sa mise en production et remonte les causes racines concrètes évitables dès aujourd’hui.',
      promptDirective:
          'Imagine que nous sommes 90 jours après la mise en production et que cette fonctionnalité / architecture a provoqué un incident majeur, un rejet utilisateurs ou un dérapage budgétaire. Remonte les 4 à 6 causes racines les plus probables ancrées dans les artefacts actuels, et propose des garde-fous concrets à intégrer dès maintenant.',
      iconId: 'pre_mortem',
    ),
    ElicitationLens(
      id: edgeCasesId,
      name: 'Edge-Case Hunter · Cas limites & États non nominaux',
      shortLabel: 'Cas limites',
      category: ElicitationLensCategory.precision,
      description:
          'Traque valeurs aux bornes, états vides/erreurs/chargement, accès concurrents, idempotence, doubles soumissions et droits limites.',
      promptDirective:
          'Passe systématiquement l’artefact au crible des cas limites : valeurs nulles/vides/extrêmes, formats invalides, fuseaux horaires/arrondis, concurrence/double-clic/idempotence, transitions d’état interdites, états UI vides/erreur/partiels, timeouts et permissions aux bornes.',
      iconId: 'edge_cases',
    ),
    ElicitationLens(
      id: ambiguityKillerId,
      name: 'Ambiguity Killer · Prêt pour Build IA',
      shortLabel: 'Anti-ambiguïté',
      category: ElicitationLensCategory.precision,
      description:
          'Traque toute formulation floue (« rapide », « géré automatiquement », « si besoin ») qui pousserait un agent de code à halluciner.',
      promptDirective:
          'Détecte chaque formulation vague, implicite ou non vérifiable (« rapide », « intuitif », « si nécessaire », « géré automatiquement », absence de bornes, règles incomplètes, contrats imprécis) qui forcerait un développeur ou un agent IA à combler le vide. Propose une reformulation précise, mesurable et testable.',
      iconId: 'ambiguity',
    ),
    ElicitationLens(
      id: firstPrinciplesId,
      name: 'First Principles · Simplification radicale',
      shortLabel: 'First Principles',
      category: ElicitationLensCategory.strategy,
      description:
          'Démonte l’over-engineering, les abstractions prématurées et les exigences superflues pour revenir au problème métier essentiel.',
      promptDirective:
          'Applique le raisonnement par Premiers Principes : identifie les complexités accidentelles, couches/options/attributs superflus ou sur-conceptions prématurées, distingue l’indispensable du « nice-to-have » et propose comment livrer 80 % de la valeur avec la moitié de la complexité.',
      iconId: 'first_principles',
    ),
    ElicitationLens(
      id: devilsAdvocateId,
      name: 'Avocat du Diable · Contre-argumentaire',
      shortLabel: 'Avocat du Diable',
      category: ElicitationLensCategory.adversarial,
      description:
          'Défend systématiquement l’option inverse ou le statu quo afin de tester la solidité réelle d’une décision ou d’un périmètre.',
      promptDirective:
          'Défends avec des arguments solides l’alternative opposée (ou le statu quo / solution plus simple / autre découpage). Mets en évidence les coûts cachés, biais de confirmation et compromis sous-estimés, puis indique ce qui doit être démontré pour trancher sereinement.',
      iconId: 'devils_advocate',
    ),
    ElicitationLens(
      id: securityStrideId,
      name: 'Stress-Test Sécurité & Conformité (STRIDE / PII)',
      shortLabel: 'Sécurité / PII',
      category: ElicitationLensCategory.nonFunctional,
      description:
          'Passe l’atelier au prisme STRIDE, BOLA/IDOR, fuite PII dans les logs, RGPD, secrets, traçabilité et contrôle d’accès.',
      promptDirective:
          'Audite les artefacts actuels sous l’angle AppSec & Conformité (STRIDE : Spoofing, Tampering, Repudiation, Information Disclosure, DoS, Elevation of Privilege ; BOLA/IDOR ; données personnelles PII/RGPD ; rétention/masquage ; piste d’audit ; validation des entrées). Cite les faiblesses concrètes et mesures à ajouter.',
      iconId: 'security',
    ),
    ElicitationLens(
      id: day2ResilienceId,
      name: 'Stress-Test Jour 2 · Scalabilité, Perf & Rollback',
      shortLabel: 'Jour 2 / Prod',
      category: ElicitationLensCategory.nonFunctional,
      description:
          'Évalue la tenue en production : latence P99, N+1, dégradation gracieuse, observabilité, compensations Saga et migration sans coupure.',
      promptDirective:
          'Examine ce qui se passera en exploitation (Day 2) : pics de charge, goulots N+1, gestion des pannes partielles / timeouts / retry / DLQ, compensations transactionnelles, compatibilité ascendante des schémas/API, plan de rollback, métriques/alertes SLO et coûts Cloud/IA.',
      iconId: 'resilience',
    ),
    ElicitationLens(
      id: fiveWhysId,
      name: '5 Pourquoi · Analyse causale profonde',
      shortLabel: '5 Pourquoi',
      category: ElicitationLensCategory.strategy,
      description:
          'Creuse sous les symptômes et solutions prématurées pour isoler le problème métier racine et éviter de résoudre le mauvais sujet.',
      promptDirective:
          'Applique la méthode des 5 Pourquoi sur les besoins, exigences ou problèmes formulés : débusque les solutions déguisées en besoins, remonte aux causes racines métier/opérationnelles et vérifie que les livrables actuels traitent bien la cause plutôt que le symptôme.',
      iconId: 'five_whys',
    ),
    ElicitationLens(
      id: stakeholderConflictsId,
      name: 'Conflits de parties prenantes & Arbitrages',
      shortLabel: 'Parties prenantes',
      category: ElicitationLensCategory.strategy,
      description:
          'Confronte les objectifs contradictoires entre utilisateurs finaux, métier, support, conformité, ops et finance.',
      promptDirective:
          'Identifie les tensions et conflits d’intérêts latents entre les personas et équipes (vitesse vs conformité, flexibilité vs simplicité, autonomie vs contrôle, coût vs résilience). Explicite les arbitrages manquants et propose des options de compromis claires.',
      iconId: 'stakeholders',
    ),
  ];

  /// Retourne une lentille intégrée par [id], ou `null`.
  static ElicitationLens? byId(
    String id, {
    List<ElicitationLens> customLenses = const <ElicitationLens>[],
  }) {
    for (final lens in defaultLenses) {
      if (lens.id == id) return lens;
    }
    for (final lens in customLenses) {
      if (lens.id == id) return lens;
    }
    return null;
  }

  /// Retourne les identifiants des 3 lentilles les plus pertinentes pour [kind].
  static List<String> recommendedIdsFor(SpecWorkshopKind kind) => switch (kind) {
    SpecWorkshopKind.specVision ||
    SpecWorkshopKind.portfolio => const <String>[
      fiveWhysId,
      firstPrinciplesId,
      stakeholderConflictsId,
    ],
    SpecWorkshopKind.specLexicon ||
    SpecWorkshopKind.glossary ||
    SpecWorkshopKind.glossaryGovernance => const <String>[
      ambiguityKillerId,
      stakeholderConflictsId,
      redTeamId,
    ],
    SpecWorkshopKind.specSpecifications ||
    SpecWorkshopKind.specBusinessRules ||
    SpecWorkshopKind.businessRuleDetail => const <String>[
      ambiguityKillerId,
      edgeCasesId,
      redTeamId,
    ],
    SpecWorkshopKind.specEventStorming ||
    SpecWorkshopKind.specImpactAnalysis => const <String>[
      preMortemId,
      edgeCasesId,
      day2ResilienceId,
    ],
    SpecWorkshopKind.specBusinessObjects ||
    SpecWorkshopKind.domainModel ||
    SpecWorkshopKind.domainLayer ||
    SpecWorkshopKind.valueObjects => const <String>[
      edgeCasesId,
      ambiguityKillerId,
      firstPrinciplesId,
    ],
    SpecWorkshopKind.specExampleMapping ||
    SpecWorkshopKind.qa => const <String>[
      edgeCasesId,
      securityStrideId,
      ambiguityKillerId,
    ],
    SpecWorkshopKind.specReviewExport ||
    SpecWorkshopKind.projectAudit => const <String>[
      redTeamId,
      preMortemId,
      ambiguityKillerId,
    ],
    SpecWorkshopKind.securityDesign => const <String>[
      securityStrideId,
      redTeamId,
      edgeCasesId,
    ],
    SpecWorkshopKind.ux ||
    SpecWorkshopKind.frontendDesign => const <String>[
      edgeCasesId,
      firstPrinciplesId,
      stakeholderConflictsId,
    ],
    SpecWorkshopKind.cost => const <String>[
      preMortemId,
      firstPrinciplesId,
      devilsAdvocateId,
    ],
    SpecWorkshopKind.adr => const <String>[
      devilsAdvocateId,
      preMortemId,
      day2ResilienceId,
    ],
    SpecWorkshopKind.contextMap ||
    SpecWorkshopKind.domainManagement ||
    SpecWorkshopKind.systemsServices ||
    SpecWorkshopKind.systemCapabilities => const <String>[
      redTeamId,
      day2ResilienceId,
      firstPrinciplesId,
    ],
    SpecWorkshopKind.useCaseOrchestration ||
    SpecWorkshopKind.inboundEndpoints ||
    SpecWorkshopKind.outboundMappings => const <String>[
      day2ResilienceId,
      securityStrideId,
      edgeCasesId,
    ],
    SpecWorkshopKind.runRequests ||
    SpecWorkshopKind.userStorySlicing => const <String>[
      ambiguityKillerId,
      edgeCasesId,
      firstPrinciplesId,
    ],
    SpecWorkshopKind.runTasks => const <String>[
      preMortemId,
      day2ResilienceId,
      securityStrideId,
    ],
    SpecWorkshopKind.globalQuestion ||
    SpecWorkshopKind.projectSearch => const <String>[
      redTeamId,
      preMortemId,
      ambiguityKillerId,
    ],
  };

  /// Retourne les lentilles recommandées pour [kind].
  static List<ElicitationLens> recommendedFor(
    SpecWorkshopKind kind, {
    List<String>? overrideIds,
    List<ElicitationLens> customLenses = const <ElicitationLens>[],
  }) {
    final ids = overrideIds ?? recommendedIdsFor(kind);
    final result = <ElicitationLens>[];
    for (final id in ids) {
      final lens = byId(id, customLenses: customLenses);
      if (lens != null) result.add(lens);
    }
    return List<ElicitationLens>.unmodifiable(result);
  }
}
