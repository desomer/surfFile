/// Modèles immuables de revue, d'audit transversal et de jalon Go/No-Go à l'échelle
/// d'un projet complet ([ProjectAuditSpec], [ProjectAuditFinding], [ProjectAuditDecision],
/// [SecurityWaiver]).
library;

import 'package:flutter/foundation.dart';

import 'spec_screens_scope.dart';
import 'security_design_finding.dart';
import 'spec_coherence_issue.dart';
import 'spec_stage_chat.dart';

/// Décision de jalon qualité enregistrée à l'issue de la revue & audit projet
/// avant le passage à l'estimation de coût IT.
enum ProjectAuditDecision {
  /// Revue non encore statuée.
  pending('À statuer'),

  /// Spécifications validées et prêtes pour le chiffrage IT.
  go('Go — Prêt pour chiffrage'),

  /// Passage autorisé avec réserves documentées à lever en parallèle.
  goWithReserves('Go sous réserve'),

  /// Corrections bloquantes requises avant le chiffrage IT.
  noGo('No-Go — Corrections requises');

  /// Construit une décision de jalon d'audit projet.
  const ProjectAuditDecision(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Libellé court adapté aux badges et sous-titres compacts.
  String get shortLabel => switch (this) {
    ProjectAuditDecision.pending => 'À statuer',
    ProjectAuditDecision.go => 'Go',
    ProjectAuditDecision.goWithReserves => 'Go sous réserve',
    ProjectAuditDecision.noGo => 'No-Go',
  };

  /// Résout un [ProjectAuditDecision] depuis une valeur JSON.
  static ProjectAuditDecision fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      for (final value in ProjectAuditDecision.values) {
        final nameNorm = value.name.toLowerCase();
        if (nameNorm == norm ||
            value.shortLabel.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '') ==
                norm ||
            value.label.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '') ==
                norm) {
          return value;
        }
      }
    }
    return ProjectAuditDecision.pending;
  }
}

/// Catégorie fonctionnelle d'un constat relevé lors de l'audit projet 360°.
enum ProjectAuditCategory {
  /// Cohérence de la spécification métier (cadrage, cahier des charges, objets, règles).
  spec('Spec Métier'),

  /// Cohérence UX & Parcours (parcours, navigation, écrans).
  ux('UX & Parcours'),

  /// Couverture et cohérence QA BDD / Gherkin & TDD.
  qa('BDD / TDD'),

  /// Lexique métier partagé et glossaire d'entreprise.
  lexicon('Lexique & Glossaire'),

  /// Gouvernance inter-features (objets partagés, divergences, doublons portefeuille).
  crossFeature('Inter-features'),

  /// Dérive éventuelle entre la Spec et les domaines déjà promus dans Design.
  designDrift('Dérive Design'),

  /// Constat transversal produit par l'agent Auditeur Projet IA.
  aiReview('Audit IA');

  /// Construit une catégorie d'audit projet.
  const ProjectAuditCategory(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Résout une [ProjectAuditCategory] depuis une chaîne JSON.
  static ProjectAuditCategory fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      for (final value in ProjectAuditCategory.values) {
        if (value.name.toLowerCase() == norm ||
            value.label.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '') ==
                norm) {
          return value;
        }
      }
      if (norm == 'bdd' || norm == 'tdd' || norm == 'gherkin') {
        return ProjectAuditCategory.qa;
      }
      if (norm == 'design' || norm == 'drift') {
        return ProjectAuditCategory.designDrift;
      }
      if (norm == 'portfolio' || norm == 'interfeatures') {
        return ProjectAuditCategory.crossFeature;
      }
      if (norm == 'ai' || norm == 'ia') {
        return ProjectAuditCategory.aiReview;
      }
    }
    return ProjectAuditCategory.aiReview;
  }
}

/// Constat unitaire d'audit projet (déterministe ou généré par l'IA Auditeur Projet),
/// avec coordonnées optionnelles permettant de sauter directement vers la feature,
/// l'étape de wizard, le lexique ou le domaine Design concerné.
@immutable
class ProjectAuditFinding {
  /// Construit un constat d'audit projet immuable.
  const ProjectAuditFinding({
    required this.id,
    required this.severity,
    required this.category,
    required this.code,
    required this.title,
    required this.description,
    this.suggestion = '',
    this.source = 'local',
    this.featureId = '',
    this.featureCode = '',
    this.featureName = '',
    this.targetWizard = '',
    this.targetStageName = '',
    this.targetDomainId = '',
    this.targetRef = '',
    this.acknowledged = false,
  });

  /// Identifiant unique stable du constat.
  final String id;

  /// Niveau de gravité (`error`, `warning`, `info`).
  final CoherenceSeverity severity;

  /// Catégorie fonctionnelle du constat.
  final ProjectAuditCategory category;

  /// Code court du contrôle (ex. `COH-RG-001`, `AUD-IA-001`, `AUD-XFEAT-001`).
  final String code;

  /// Intitulé concis du constat.
  final String title;

  /// Description détaillée du problème ou risque relevé.
  final String description;

  /// Piste corrective concrète.
  final String suggestion;

  /// Origine de la détection (`local` ou `ai`).
  final String source;

  /// Identifiant de la feature concernée (vide si constat de niveau projet).
  final String featureId;

  /// Code court de la feature concernée (ex. `FEAT-01`).
  final String featureCode;

  /// Nom lisible de la feature concernée.
  final String featureName;

  /// Cible de navigation (`spec`, `ux`, `qa`, `lexicon`, `design`, `initiatives` ou vide).
  final String targetWizard;

  /// Nom d'enum de l'étape cible dans le wizard concerné (ex. `businessObjects`, `screenBlueprints`).
  final String targetStageName;

  /// Identifiant de domaine Design cible (lorsque [targetWizard] == `'design'`).
  final String targetDomainId;

  /// Référence métier associée (ex. `RG-001`, `EXF-002`, `SCR-001`, `Order`).
  final String targetRef;

  /// Indique si le constat a été acquitté / levé par l'équipe.
  final bool acknowledged;

  /// Vrai si le constat provient d'une analyse IA.
  bool get isAi => source == 'ai';

  /// Vrai si le constat dispose d'une cible de navigation directe.
  bool get canJumpToTarget => targetWizard.trim().isNotEmpty;

  /// Libellé compact de la feature associée (ou vide si constat transversal projet).
  String get featureDisplayLabel {
    final codeTrim = featureCode.trim();
    final nameTrim = featureName.trim();
    if (codeTrim.isNotEmpty && nameTrim.isNotEmpty) {
      return '$codeTrim · $nameTrim';
    }
    return codeTrim.isNotEmpty ? codeTrim : nameTrim;
  }

  /// Valide les invariants minimaux du constat.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'ProjectAuditFinding.id ne peut pas être vide.',
      );
    }
    if (title.trim().isEmpty) {
      throw const FormatException(
        'ProjectAuditFinding.title ne peut pas être vide.',
      );
    }
  }

  /// Retourne une copie modifiée de ce constat.
  ProjectAuditFinding copyWith({
    String? id,
    CoherenceSeverity? severity,
    ProjectAuditCategory? category,
    String? code,
    String? title,
    String? description,
    String? suggestion,
    String? source,
    String? featureId,
    String? featureCode,
    String? featureName,
    String? targetWizard,
    String? targetStageName,
    String? targetDomainId,
    String? targetRef,
    bool? acknowledged,
  }) => ProjectAuditFinding(
    id: id ?? this.id,
    severity: severity ?? this.severity,
    category: category ?? this.category,
    code: code ?? this.code,
    title: title ?? this.title,
    description: description ?? this.description,
    suggestion: suggestion ?? this.suggestion,
    source: source ?? this.source,
    featureId: featureId ?? this.featureId,
    featureCode: featureCode ?? this.featureCode,
    featureName: featureName ?? this.featureName,
    targetWizard: targetWizard ?? this.targetWizard,
    targetStageName: targetStageName ?? this.targetStageName,
    targetDomainId: targetDomainId ?? this.targetDomainId,
    targetRef: targetRef ?? this.targetRef,
    acknowledged: acknowledged ?? this.acknowledged,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'severity': severity.name,
    'category': category.name,
    'code': code,
    'title': title,
    'description': description,
    if (suggestion.isNotEmpty) 'suggestion': suggestion,
    'source': source,
    if (featureId.isNotEmpty) 'featureId': featureId,
    if (featureCode.isNotEmpty) 'featureCode': featureCode,
    if (featureName.isNotEmpty) 'featureName': featureName,
    if (targetWizard.isNotEmpty) 'targetWizard': targetWizard,
    if (targetStageName.isNotEmpty) 'targetStageName': targetStageName,
    if (targetDomainId.isNotEmpty) 'targetDomainId': targetDomainId,
    if (targetRef.isNotEmpty) 'targetRef': targetRef,
    if (acknowledged) 'acknowledged': true,
  };

  /// Désérialise depuis JSON.
  factory ProjectAuditFinding.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'ProjectAuditFinding doit être un objet JSON.',
      );
    }
    final title = (raw['title'] as String?)?.trim() ?? 'Constat d’audit';
    final rawId = (raw['id'] as String?)?.trim() ?? '';
    return ProjectAuditFinding(
      id: rawId.isEmpty ? 'aud_${title.hashCode.abs()}' : rawId,
      severity: CoherenceSeverity.fromJson(raw['severity']),
      category: ProjectAuditCategory.fromJson(raw['category']),
      code: (raw['code'] as String?)?.trim().isNotEmpty == true
          ? (raw['code'] as String).trim()
          : 'AUD-IA',
      title: title,
      description: (raw['description'] as String?)?.trim() ?? '',
      suggestion: (raw['suggestion'] as String?)?.trim() ?? '',
      source: (raw['source'] as String?)?.trim().isNotEmpty == true
          ? (raw['source'] as String).trim()
          : 'ai',
      featureId: (raw['featureId'] as String?)?.trim() ?? '',
      featureCode: (raw['featureCode'] as String?)?.trim() ?? '',
      featureName: (raw['featureName'] as String?)?.trim() ?? '',
      targetWizard: (raw['targetWizard'] as String?)?.trim() ?? '',
      targetStageName: (raw['targetStageName'] as String?)?.trim() ?? '',
      targetDomainId: (raw['targetDomainId'] as String?)?.trim() ?? '',
      targetRef: (raw['targetRef'] as String?)?.trim() ?? '',
      acknowledged: raw['acknowledged'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectAuditFinding &&
          other.id == id &&
          other.severity == severity &&
          other.category == category &&
          other.code == code &&
          other.title == title &&
          other.description == description &&
          other.suggestion == suggestion &&
          other.source == source &&
          other.featureId == featureId &&
          other.featureCode == featureCode &&
          other.featureName == featureName &&
          other.targetWizard == targetWizard &&
          other.targetStageName == targetStageName &&
          other.targetDomainId == targetDomainId &&
          other.targetRef == targetRef &&
          other.acknowledged == acknowledged;

  @override
  int get hashCode => Object.hash(
    id,
    severity,
    category,
    code,
    title,
    description,
    suggestion,
    source,
    featureId,
    featureCode,
    featureName,
    targetWizard,
    targetStageName,
    targetDomainId,
    targetRef,
    acknowledged,
  );
}

/// Dérogation assumée à un contrôle « Sécurité by design ».
@immutable
class SecurityWaiver {
  /// Crée une dérogation motivée par [reason].
  const SecurityWaiver({required this.reason, required this.decidedAt});

  /// Justification saisie par l'équipe.
  final String reason;

  /// Horodatage UTC de la décision.
  final DateTime decidedAt;

  /// Vérifie que la dérogation est justifiée.
  void validate() {
    if (reason.trim().isEmpty) {
      throw const FormatException(
        'Une dérogation de sécurité doit être justifiée.',
      );
    }
  }

  /// Retourne une copie modifiée.
  SecurityWaiver copyWith({String? reason, DateTime? decidedAt}) =>
      SecurityWaiver(
        reason: reason ?? this.reason,
        decidedAt: decidedAt ?? this.decidedAt,
      );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'reason': reason,
    'decidedAt': decidedAt.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON, ou `null` si la justification ou la date manque.
  static SecurityWaiver? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final reason = raw['reason'];
    final rawDate = raw['decidedAt'];
    final date = rawDate is String ? DateTime.tryParse(rawDate) : null;
    if (reason is! String || reason.trim().isEmpty || date == null) return null;
    return SecurityWaiver(reason: reason.trim(), decidedAt: date.toUtc());
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SecurityWaiver &&
          other.reason == reason &&
          other.decidedAt == decidedAt;

  @override
  int get hashCode => Object.hash(reason, decidedAt);
}

/// État persistant de l'étape « Revue & Audit projet » rattaché à un [SpecForgeProject].
@immutable
class ProjectAuditSpec {
  /// Construit un état immuable de revue & audit projet.
  ProjectAuditSpec({
    this.decision = ProjectAuditDecision.pending,
    this.decisionSummary = '',
    this.reviewerName = '',
    this.reviewedAt,
    this.screensScope = SpecScreensScope.undecided,
    List<ProjectAuditFinding> aiFindings = const <ProjectAuditFinding>[],
    Set<String> acknowledgedFindingIds = const <String>{},
    Map<String, SecurityWaiver> securityWaivers =
        const <String, SecurityWaiver>{},
    List<SecurityDesignFinding> securityFindings =
        const <SecurityDesignFinding>[],
    List<SpecChatMessage> securityChatMessages = const <SpecChatMessage>[],
    List<SpecChatMessage> chatMessages = const <SpecChatMessage>[],
  }) : aiFindings = List<ProjectAuditFinding>.unmodifiable(aiFindings),
       acknowledgedFindingIds = Set<String>.unmodifiable(
         acknowledgedFindingIds,
       ),
       securityWaivers = Map<String, SecurityWaiver>.unmodifiable(
         securityWaivers,
       ),
       securityFindings = List<SecurityDesignFinding>.unmodifiable(
         securityFindings,
       ),
       securityChatMessages = List<SpecChatMessage>.unmodifiable(
         securityChatMessages,
       ),
       chatMessages = List<SpecChatMessage>.unmodifiable(chatMessages);

  /// Instance vide par défaut.
  static final ProjectAuditSpec empty = ProjectAuditSpec();

  /// Décision de jalon enregistrée (`pending`, `go`, `goWithReserves`, `noGo`).
  final ProjectAuditDecision decision;

  /// Motivation, réserves ou synthèse de la revue projet.
  final String decisionSummary;

  /// Nom du valideur / sponsor ou comité ayant statué.
  final String reviewerName;

  /// Horodatage UTC de la dernière revue ou mise à jour de décision.
  final DateTime? reviewedAt;

  /// Périmètre déclaré des écrans et parcours.
  final SpecScreensScope screensScope;

  /// Constats transversaux persistés par l'agent Auditeur Projet IA.
  final List<ProjectAuditFinding> aiFindings;

  /// Identifiants des constats (déterministes ou IA) acquittés par l'équipe.
  final Set<String> acknowledgedFindingIds;

  /// Dérogations de sécurité, indexées par nom de contrôle.
  final Map<String, SecurityWaiver> securityWaivers;

  /// Failles de conception relevées par l'IA de la page Sécurité by design.
  final List<SecurityDesignFinding> securityFindings;

  /// Conversation de la page Sécurité by design.
  final List<SpecChatMessage> securityChatMessages;

  /// Historique des échanges avec l'agent IA Auditeur Projet.
  final List<SpecChatMessage> chatMessages;

  /// Vrai dès qu'au moins une décision, un constat IA, un acquittement ou un échange existe.
  bool get hasContent =>
      decision != ProjectAuditDecision.pending ||
      decisionSummary.trim().isNotEmpty ||
      reviewerName.trim().isNotEmpty ||
      reviewedAt != null ||
      screensScope != SpecScreensScope.undecided ||
      aiFindings.isNotEmpty ||
      acknowledgedFindingIds.isNotEmpty ||
      securityWaivers.isNotEmpty ||
      securityFindings.isNotEmpty ||
      securityChatMessages.isNotEmpty ||
      chatMessages.isNotEmpty;

  /// Valide l'intégrité des constats persistés.
  void validate() {
    final seenIds = <String>{};
    for (final finding in aiFindings) {
      finding.validate();
      if (!seenIds.add(finding.id)) {
        throw FormatException('Constat d’audit IA dupliqué : ${finding.id}');
      }
    }
    for (final waiver in securityWaivers.values) {
      waiver.validate();
    }
    final flawIds = <String>{};
    for (final finding in securityFindings) {
      finding.validate();
      if (!flawIds.add(finding.id)) {
        throw FormatException(
          'Faille de conception dupliquée : ${finding.id}',
        );
      }
    }
  }

  /// Retourne une copie modifiée.
  ProjectAuditSpec copyWith({
    ProjectAuditDecision? decision,
    String? decisionSummary,
    String? reviewerName,
    DateTime? reviewedAt,
    bool clearReviewedAt = false,
    SpecScreensScope? screensScope,
    List<ProjectAuditFinding>? aiFindings,
    Set<String>? acknowledgedFindingIds,
    Map<String, SecurityWaiver>? securityWaivers,
    List<SecurityDesignFinding>? securityFindings,
    List<SpecChatMessage>? securityChatMessages,
    List<SpecChatMessage>? chatMessages,
  }) => ProjectAuditSpec(
    decision: decision ?? this.decision,
    decisionSummary: decisionSummary ?? this.decisionSummary,
    reviewerName: reviewerName ?? this.reviewerName,
    reviewedAt: clearReviewedAt ? null : (reviewedAt ?? this.reviewedAt),
    screensScope: screensScope ?? this.screensScope,
    aiFindings: aiFindings ?? this.aiFindings,
    acknowledgedFindingIds:
        acknowledgedFindingIds ?? this.acknowledgedFindingIds,
    securityWaivers: securityWaivers ?? this.securityWaivers,
    securityFindings: securityFindings ?? this.securityFindings,
    securityChatMessages: securityChatMessages ?? this.securityChatMessages,
    chatMessages: chatMessages ?? this.chatMessages,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'decision': decision.name,
    if (decisionSummary.isNotEmpty) 'decisionSummary': decisionSummary,
    if (reviewerName.isNotEmpty) 'reviewerName': reviewerName,
    if (reviewedAt != null) 'reviewedAt': reviewedAt!.toUtc().toIso8601String(),
    if (screensScope != SpecScreensScope.undecided)
      'screensScope': screensScope.name,
    if (aiFindings.isNotEmpty)
      'aiFindings': [for (final f in aiFindings) f.toJson()],
    if (acknowledgedFindingIds.isNotEmpty)
      'acknowledgedFindingIds': acknowledgedFindingIds.toList()..sort(),
    if (securityWaivers.isNotEmpty)
      'securityWaivers': {
        for (final id in securityWaivers.keys.toList()..sort())
          id: securityWaivers[id]!.toJson(),
      },
    if (securityFindings.isNotEmpty)
      'securityFindings': [for (final f in securityFindings) f.toJson()],
    if (securityChatMessages.isNotEmpty)
      'securityChatMessages': [
        for (final m in securityChatMessages) m.toJson(),
      ],
    if (chatMessages.isNotEmpty)
      'chatMessages': [for (final m in chatMessages) m.toJson()],
  };

  /// Désérialise depuis JSON (retourne [ProjectAuditSpec.empty] si `null`).
  factory ProjectAuditSpec.fromJson(Object? raw) {
    if (raw == null) return ProjectAuditSpec.empty;
    if (raw is! Map) {
      throw const FormatException('ProjectAuditSpec doit être un objet JSON.');
    }
    final rawReviewedAt = raw['reviewedAt'];
    final reviewedAt = rawReviewedAt is String && rawReviewedAt.trim().isNotEmpty
        ? DateTime.tryParse(rawReviewedAt)?.toUtc()
        : null;
    final rawAck = raw['acknowledgedFindingIds'];
    final ackIds = <String>{
      if (rawAck is List)
        for (final item in rawAck)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    };
    final rawWaivers = raw['securityWaivers'];
    final waivers = <String, SecurityWaiver>{};
    if (rawWaivers is Map) {
      for (final entry in rawWaivers.entries) {
        final waiver = SecurityWaiver.tryFromJson(entry.value);
        if (waiver != null) waivers['${entry.key}'] = waiver;
      }
    }
    return ProjectAuditSpec(
      decision: ProjectAuditDecision.fromJson(raw['decision']),
      decisionSummary: (raw['decisionSummary'] as String?)?.trim() ?? '',
      reviewerName: (raw['reviewerName'] as String?)?.trim() ?? '',
      reviewedAt: reviewedAt,
      screensScope: SpecScreensScope.fromJson(raw['screensScope']),
      aiFindings: <ProjectAuditFinding>[
        if (raw['aiFindings'] is List)
          for (final item in raw['aiFindings'] as List)
            ProjectAuditFinding.fromJson(item),
      ],
      acknowledgedFindingIds: ackIds,
      securityWaivers: waivers,
      securityFindings: <SecurityDesignFinding>[
        if (raw['securityFindings'] is List)
          for (final item in raw['securityFindings'] as List)
            SecurityDesignFinding.fromJson(item),
      ],
      securityChatMessages: <SpecChatMessage>[
        if (raw['securityChatMessages'] is List)
          for (final item in raw['securityChatMessages'] as List)
            SpecChatMessage.fromJson(item),
      ],
      chatMessages: <SpecChatMessage>[
        if (raw['chatMessages'] is List)
          for (final item in raw['chatMessages'] as List)
            SpecChatMessage.fromJson(item),
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectAuditSpec &&
          other.decision == decision &&
          other.decisionSummary == decisionSummary &&
          other.reviewerName == reviewerName &&
          other.reviewedAt == reviewedAt &&
          other.screensScope == screensScope &&
          listEquals(other.aiFindings, aiFindings) &&
          setEquals(other.acknowledgedFindingIds, acknowledgedFindingIds) &&
          mapEquals(other.securityWaivers, securityWaivers) &&
          listEquals(other.securityFindings, securityFindings) &&
          listEquals(other.securityChatMessages, securityChatMessages) &&
          listEquals(other.chatMessages, chatMessages);

  @override
  int get hashCode => Object.hash(
    decision,
    decisionSummary,
    reviewerName,
    reviewedAt,
    screensScope,
    Object.hashAll(aiFindings),
    Object.hashAllUnordered(acknowledgedFindingIds),
    Object.hashAllUnordered([
      for (final e in securityWaivers.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAll(securityFindings),
    Object.hashAll(securityChatMessages),
    Object.hashAll(chatMessages),
  );
}
