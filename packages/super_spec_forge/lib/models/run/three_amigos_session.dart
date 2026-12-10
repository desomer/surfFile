/// Modèles immuables d'atelier collaboratif multi-agents « Three Amigos »
/// ([ThreeAmigosParticipant], [ThreeAmigosCatalog], [ThreeAmigosTurn],
/// [ThreeAmigosProposedSubtask], [ThreeAmigosSplitParentAction],
/// [ThreeAmigosSplitTicketDraft], [ThreeAmigosSplitProposal],
/// [ThreeAmigosBriefProposal], [ThreeAmigosSession]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show AiUsageMetrics, VibeAskUserRequest;

/// Sections applicables d'une [ThreeAmigosBriefProposal] sur une `RunRequest`.
abstract final class ThreeAmigosProposalSection {
  /// Titre proposé.
  static const String title = 'title';

  /// Description enrichie du brief.
  static const String description = 'description';

  /// Critères d'acceptation / de résolution.
  static const String acceptanceCriteria = 'acceptanceCriteria';

  /// Notes de triage et arbitrages issus de la table ronde.
  static const String triageNotes = 'triageNotes';

  /// Qualification croisée (type, impact business/technique, complexité, risque, SLA).
  static const String qualification = 'qualification';

  /// Sous-tâches / checklist proposées.
  static const String subtasks = 'subtasks';

  /// Étiquettes proposées.
  static const String tags = 'tags';

  /// Périmètre SI proposé (domaines, environnements, services, couches IT).
  static const String scope = 'scope';

  /// Détails contextuels typés (`typeDetails`).
  static const String typeDetails = 'typeDetails';

  /// Toutes les sections disponibles dans l'ordre d'affichage.
  static const List<String> allOrdered = <String>[
    title,
    description,
    acceptanceCriteria,
    triageNotes,
    qualification,
    subtasks,
    tags,
    scope,
    typeDetails,
  ];
}

/// Définition d'un intervenant (persona IA) d'une session Three Amigos.
@immutable
class ThreeAmigosParticipant {
  /// Crée un intervenant Three Amigos.
  const ThreeAmigosParticipant({
    required this.id,
    required this.name,
    required this.role,
    required this.focusPrompt,
    this.iconId = 'person',
    this.isDefault = false,
    this.isCustom = false,
  });

  /// Identifiant stable (ex. `po`, `dev`, `qa`, `custom_...`).
  final String id;

  /// Nom court affiché sur les cartes et badges (ex. `Product Owner`).
  final String name;

  /// Rôle court / discipline (ex. `Produit & Valeur`).
  final String role;

  /// Angle d'analyse injecté dans le prompt système de cet agent.
  final String focusPrompt;

  /// Identifiant d'icône symbolique utilisé par l'UI.
  final String iconId;

  /// Indique si cet intervenant fait partie du trio classique coché par défaut.
  final bool isDefault;

  /// Indique si l'intervenant a été ajouté manuellement par l'utilisateur.
  final bool isCustom;

  /// Copie modifiée.
  ThreeAmigosParticipant copyWith({
    String? id,
    String? name,
    String? role,
    String? focusPrompt,
    String? iconId,
    bool? isDefault,
    bool? isCustom,
  }) => ThreeAmigosParticipant(
    id: id ?? this.id,
    name: name ?? this.name,
    role: role ?? this.role,
    focusPrompt: focusPrompt ?? this.focusPrompt,
    iconId: iconId ?? this.iconId,
    isDefault: isDefault ?? this.isDefault,
    isCustom: isCustom ?? this.isCustom,
  );

  /// Valide les invariants.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant d’intervenant Three Amigos requis.');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('Nom d’intervenant Three Amigos requis.');
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'role': role,
    'focusPrompt': focusPrompt,
    'iconId': iconId,
    if (isDefault) 'isDefault': true,
    if (isCustom) 'isCustom': true,
  };

  /// Désérialise depuis JSON.
  factory ThreeAmigosParticipant.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Intervenant Three Amigos JSON invalide.');
    }
    return ThreeAmigosParticipant(
      id: (raw['id'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      role: (raw['role'] as String? ?? '').trim(),
      focusPrompt: (raw['focusPrompt'] as String? ?? '').trim(),
      iconId: (raw['iconId'] as String? ?? 'person').trim(),
      isDefault: raw['isDefault'] == true,
      isCustom: raw['isCustom'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThreeAmigosParticipant &&
      other.id == id &&
      other.name == name &&
      other.role == role &&
      other.focusPrompt == focusPrompt &&
      other.iconId == iconId &&
      other.isDefault == isDefault &&
      other.isCustom == isCustom;

  @override
  int get hashCode =>
      Object.hash(id, name, role, focusPrompt, iconId, isDefault, isCustom);
}

/// Catalogue des intervenants Three Amigos prédéfinis (9 profils dont le trio
/// classique Product Owner, Tech Lead / Dev et QA cochés par défaut).
abstract final class ThreeAmigosCatalog {
  /// Liste complète des intervenants proposés dans l'atelier.
  static const List<ThreeAmigosParticipant> defaultParticipants =
      <ThreeAmigosParticipant>[
        ThreeAmigosParticipant(
          id: 'po',
          name: 'Product Owner',
          role: 'Produit & Valeur métier',
          focusPrompt:
              'Clarifie la valeur métier, les utilisateurs cibles, le périmètre MVP vs hors-périmètre, les règles métier prioritaires et les critères de succès mesurables.',
          iconId: 'product',
          isDefault: true,
        ),
        ThreeAmigosParticipant(
          id: 'dev',
          name: 'Tech Lead / Développeur',
          role: 'Conception & Implémentation',
          focusPrompt:
              'Évalue la faisabilité technique, les composants/services impactés, le découpage en sous-tâches concrètes, les dépendances techniques, la dette et la complexité d’implémentation.',
          iconId: 'dev',
          isDefault: true,
        ),
        ThreeAmigosParticipant(
          id: 'qa',
          name: 'QA / Testeur',
          role: 'Qualité, Cas limites & Scénarios',
          focusPrompt:
              'Identifie les ambiguïtés, les cas limites, les scénarios d’acceptation vérifiables (Given/When/Then), les risques de régression et la stratégie de tests/données.',
          iconId: 'qa',
          isDefault: true,
        ),
        ThreeAmigosParticipant(
          id: 'architect',
          name: 'Architecte SI / Domaine',
          role: 'Urbanisation, Contrats & ADR',
          focusPrompt:
              'Vérifie l’alignement avec les bounded contexts, les contrats API/événements, le couplage inter-services, la stratégie de migration et la nécessité éventuelle d’un ADR.',
          iconId: 'architect',
        ),
        ThreeAmigosParticipant(
          id: 'ux',
          name: 'UX / Product Designer',
          role: 'Parcours, Ergonomie & Accessibilité',
          focusPrompt:
              'Analyse les parcours utilisateurs, les écrans impactés, les états vides/erreurs/chargement, la clarté des libellés et les exigences d’accessibilité.',
          iconId: 'ux',
        ),
        ThreeAmigosParticipant(
          id: 'security',
          name: 'Sécurité / AppSec',
          role: 'Habilitations, PII & Conformité',
          focusPrompt:
              'Traque les risques de sécurité, l’authentification/autorisation, les données personnelles (PII/RGPD), la validation des entrées, les secrets et les garde-fous d’audit.',
          iconId: 'security',
        ),
        ThreeAmigosParticipant(
          id: 'sre',
          name: 'SRE / Ops & FinOps',
          role: 'Résilience, Observabilité & Coûts',
          focusPrompt:
              'Examine les impacts de production : SLA/SLO, latence, montée en charge, logs/métriques/alertes, plan de déploiement/rollback et maîtrise des coûts d’exploitation.',
          iconId: 'sre',
        ),
        ThreeAmigosParticipant(
          id: 'data_ai',
          name: 'Data / IA',
          role: 'Données, Évaluation & Garde-fous IA',
          focusPrompt:
              'Évalue la qualité et la gouvernance des données, les métriques d’évaluation, les biais, la validation humaine (Human-in-the-loop) et le suivi des modèles/prompts.',
          iconId: 'ai',
        ),
        ThreeAmigosParticipant(
          id: 'business',
          name: 'Métier / Conformité',
          role: 'Processus opérationnels & Réglementaire',
          focusPrompt:
              'Apporte la vision terrain des équipes opérationnelles, les contraintes réglementaires/contractuelles, les impacts sur les processus existants et la conduite du changement.',
          iconId: 'business',
        ),
      ];

  /// Trio classique présélectionné à l'ouverture d'une nouvelle session.
  static List<ThreeAmigosParticipant> get initialSelection =>
      defaultParticipants.where((p) => p.isDefault).toList(growable: false);
}

/// Prise de parole horodatée lors d'une session Three Amigos (agent IA, note
/// humaine ou synthèse Facilitateur).
@immutable
class ThreeAmigosTurn {
  /// Crée un tour de discussion Three Amigos.
  ThreeAmigosTurn({
    required this.id,
    required this.roundNumber,
    required this.participantId,
    required this.participantName,
    required this.participantRole,
    required this.message,
    this.iconId = 'person',
    this.isHumanNote = false,
    this.isSynthesis = false,
    List<String> keyPoints = const <String>[],
    List<String> openQuestions = const <String>[],
    List<String> risksIdentified = const <String>[],
    this.askUser,
    Map<String, Object?>? askUserAnswers,
    this.askUserDismissed = false,
    this.askUserUsedDefaults = false,
    this.askUserRequestedMore = false,
    this.usage,
    DateTime? timestamp,
  }) : keyPoints = List<String>.unmodifiable(keyPoints),
       openQuestions = List<String>.unmodifiable(openQuestions),
       risksIdentified = List<String>.unmodifiable(risksIdentified),
       askUserAnswers = askUserAnswers == null
           ? null
           : Map<String, Object?>.unmodifiable(askUserAnswers),
       timestamp = (timestamp ?? DateTime.now()).toUtc();

  /// Identifiant unique du tour.
  final String id;

  /// Numéro de tour de table (`1`, `2`, ...).
  final int roundNumber;

  /// Identifiant de l'intervenant (`po`, `dev`, `human`, `facilitator`, ...).
  final String participantId;

  /// Nom affiché de l'intervenant.
  final String participantName;

  /// Rôle affiché de l'intervenant.
  final String participantRole;

  /// Identifiant d'icône symbolique.
  final String iconId;

  /// Indique une précision/réponse injectée par l'utilisateur entre deux tours.
  final bool isHumanNote;

  /// Indique le tour final de synthèse du Facilitateur.
  final bool isSynthesis;

  /// Contribution principale en Markdown / texte structuré.
  final String message;

  /// Points clés apportés lors de ce tour.
  final List<String> keyPoints;

  /// Questions ouvertes ou zones d'ombre soulevées.
  final List<String> openQuestions;

  /// Risques ou points de vigilance détectés.
  final List<String> risksIdentified;

  /// Questionnaire interactif structuré posé par cet agent (intervenant ou Facilitateur).
  final VibeAskUserRequest? askUser;

  /// Réponses soumises par l'utilisateur au questionnaire [askUser].
  final Map<String, Object?>? askUserAnswers;

  /// Indique si le questionnaire [askUser] a été ignoré (valeurs par défaut).
  final bool askUserDismissed;

  /// Indique si les valeurs par défaut ont été appliquées pour [askUser].
  final bool askUserUsedDefaults;

  /// Indique si l'utilisateur a demandé des questions complémentaires (« + de questions »).
  final bool askUserRequestedMore;

  /// Indique si un questionnaire [askUser] est actuellement en attente de réponse.
  bool get hasPendingAskUser =>
      askUser != null && askUserAnswers == null && !askUserDismissed;

  /// Métriques d'usage tokens / coût IA optionnelles.
  final AiUsageMetrics? usage;

  /// Horodatage UTC.
  final DateTime timestamp;

  /// Copie modifiée.
  ThreeAmigosTurn copyWith({
    String? id,
    int? roundNumber,
    String? participantId,
    String? participantName,
    String? participantRole,
    String? iconId,
    bool? isHumanNote,
    bool? isSynthesis,
    String? message,
    List<String>? keyPoints,
    List<String>? openQuestions,
    List<String>? risksIdentified,
    VibeAskUserRequest? askUser,
    bool clearAskUser = false,
    Map<String, Object?>? askUserAnswers,
    bool clearAskUserAnswers = false,
    bool? askUserDismissed,
    bool? askUserUsedDefaults,
    bool? askUserRequestedMore,
    AiUsageMetrics? usage,
    DateTime? timestamp,
  }) => ThreeAmigosTurn(
    id: id ?? this.id,
    roundNumber: roundNumber ?? this.roundNumber,
    participantId: participantId ?? this.participantId,
    participantName: participantName ?? this.participantName,
    participantRole: participantRole ?? this.participantRole,
    iconId: iconId ?? this.iconId,
    isHumanNote: isHumanNote ?? this.isHumanNote,
    isSynthesis: isSynthesis ?? this.isSynthesis,
    message: message ?? this.message,
    keyPoints: keyPoints ?? this.keyPoints,
    openQuestions: openQuestions ?? this.openQuestions,
    risksIdentified: risksIdentified ?? this.risksIdentified,
    askUser: clearAskUser ? null : (askUser ?? this.askUser),
    askUserAnswers: clearAskUserAnswers
        ? null
        : (askUserAnswers ?? this.askUserAnswers),
    askUserDismissed: askUserDismissed ?? this.askUserDismissed,
    askUserUsedDefaults: askUserUsedDefaults ?? this.askUserUsedDefaults,
    askUserRequestedMore: askUserRequestedMore ?? this.askUserRequestedMore,
    usage: usage ?? this.usage,
    timestamp: timestamp ?? this.timestamp,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'roundNumber': roundNumber,
    'participantId': participantId,
    'participantName': participantName,
    'participantRole': participantRole,
    'iconId': iconId,
    if (isHumanNote) 'isHumanNote': true,
    if (isSynthesis) 'isSynthesis': true,
    'message': message,
    if (keyPoints.isNotEmpty) 'keyPoints': keyPoints,
    if (openQuestions.isNotEmpty) 'openQuestions': openQuestions,
    if (risksIdentified.isNotEmpty) 'risksIdentified': risksIdentified,
    if (askUser != null) 'askUser': askUser!.toJson(),
    if (askUserAnswers != null) 'askUserAnswers': askUserAnswers,
    if (askUserDismissed) 'askUserDismissed': true,
    if (askUserUsedDefaults) 'askUserUsedDefaults': true,
    if (askUserRequestedMore) 'askUserRequestedMore': true,
    if (usage != null) 'usage': usage!.toJson(),
    'timestamp': timestamp.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory ThreeAmigosTurn.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Tour Three Amigos JSON invalide.');
    }
    final parsedAskUser = VibeAskUserRequest.tryFromJson(raw['askUser']);
    final rawAnswers = raw['askUserAnswers'];
    return ThreeAmigosTurn(
      id: (raw['id'] as String? ?? '').trim(),
      roundNumber: raw['roundNumber'] is int ? raw['roundNumber'] as int : 1,
      participantId: (raw['participantId'] as String? ?? '').trim(),
      participantName: (raw['participantName'] as String? ?? '').trim(),
      participantRole: (raw['participantRole'] as String? ?? '').trim(),
      iconId: (raw['iconId'] as String? ?? 'person').trim(),
      isHumanNote: raw['isHumanNote'] == true,
      isSynthesis: raw['isSynthesis'] == true,
      message: (raw['message'] as String? ?? '').trim(),
      keyPoints: _stringList(raw['keyPoints']),
      openQuestions: _stringList(raw['openQuestions']),
      risksIdentified: _stringList(raw['risksIdentified']),
      askUser: parsedAskUser,
      askUserAnswers: rawAnswers is Map
          ? <String, Object?>{
              for (final e in rawAnswers.entries) e.key.toString(): e.value,
            }
          : null,
      askUserDismissed: raw['askUserDismissed'] == true,
      askUserUsedDefaults: raw['askUserUsedDefaults'] == true,
      askUserRequestedMore: raw['askUserRequestedMore'] == true,
      usage: AiUsageMetrics.tryFromJson(raw['usage']),
      timestamp: _parseDate(raw['timestamp']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThreeAmigosTurn &&
      other.id == id &&
      other.roundNumber == roundNumber &&
      other.participantId == participantId &&
      other.participantName == participantName &&
      other.participantRole == participantRole &&
      other.iconId == iconId &&
      other.isHumanNote == isHumanNote &&
      other.isSynthesis == isSynthesis &&
      other.message == message &&
      listEquals(other.keyPoints, keyPoints) &&
      listEquals(other.openQuestions, openQuestions) &&
      listEquals(other.risksIdentified, risksIdentified) &&
      other.askUser == askUser &&
      _deepEquals(other.askUserAnswers, askUserAnswers) &&
      other.askUserDismissed == askUserDismissed &&
      other.askUserUsedDefaults == askUserUsedDefaults &&
      other.askUserRequestedMore == askUserRequestedMore &&
      other.usage == usage &&
      other.timestamp == timestamp;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    roundNumber,
    participantId,
    participantName,
    participantRole,
    iconId,
    isHumanNote,
    isSynthesis,
    message,
    Object.hashAll(keyPoints),
    Object.hashAll(openQuestions),
    Object.hashAll(risksIdentified),
    askUser,
    askUserAnswers?.length,
    askUserDismissed,
    askUserUsedDefaults,
    askUserRequestedMore,
    usage,
    timestamp,
  ]);
}

/// Sous-tâche proposée par la synthèse Three Amigos.
@immutable
class ThreeAmigosProposedSubtask {
  /// Crée une sous-tâche proposée.
  const ThreeAmigosProposedSubtask({required this.title, this.owner = ''});

  /// Libellé de la sous-tâche.
  final String title;

  /// Rôle / propriétaire suggéré.
  final String owner;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'title': title,
    if (owner.trim().isNotEmpty) 'owner': owner.trim(),
  };

  /// Désérialise depuis JSON.
  factory ThreeAmigosProposedSubtask.fromJson(Object? raw) {
    if (raw is String) {
      return ThreeAmigosProposedSubtask(title: raw.trim());
    }
    if (raw is! Map) {
      return const ThreeAmigosProposedSubtask(title: '');
    }
    return ThreeAmigosProposedSubtask(
      title: (raw['title'] as String? ?? '').trim(),
      owner: (raw['owner'] as String? ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThreeAmigosProposedSubtask &&
      other.title == title &&
      other.owner == owner;

  @override
  int get hashCode => Object.hash(title, owner);
}

/// Action à appliquer sur le ticket d'origine lors d'un découpage en plusieurs
/// tickets proposé par l'atelier Three Amigos.
enum ThreeAmigosSplitParentAction {
  /// Le ticket d'origine reste ouvert en ticket chapeau / coordinateur.
  keepAsUmbrella(
    'Conserver en chapeau',
    'Le ticket d’origine reste ouvert comme coordinateur relié aux tickets créés.',
  ),

  /// Le ticket d'origine passe en statut « Planifiée ».
  markPlanned(
    'Passer en Planifiée',
    'Le ticket d’origine passe en statut « Planifiée » et référence les tickets issus du découpage.',
  ),

  /// Le ticket d'origine est clos (« Rejetée ») car remplacé par les tickets créés.
  closeAsSplit(
    'Clore (remplacé)',
    'Le ticket d’origine est clos en statut « Rejetée » car entièrement remplacé par les tickets créés.',
  );

  /// Crée une action parent de découpage.
  const ThreeAmigosSplitParentAction(this.label, this.description);

  /// Libellé court affiché dans le sélecteur UI.
  final String label;

  /// Description explicative affichée en aide.
  final String description;

  /// Désérialise depuis JSON (tolérant aux variantes).
  static ThreeAmigosSplitParentAction fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      for (final value in values) {
        if (value.name.toLowerCase() == norm) return value;
      }
      if (norm == 'planned' || norm == 'planifiee' || norm == 'planifier') {
        return ThreeAmigosSplitParentAction.markPlanned;
      }
      if (norm == 'close' ||
          norm == 'closed' ||
          norm == 'reject' ||
          norm == 'rejected' ||
          norm == 'replace' ||
          norm == 'replaced' ||
          norm == 'clore') {
        return ThreeAmigosSplitParentAction.closeAsSplit;
      }
    }
    return ThreeAmigosSplitParentAction.keepAsUmbrella;
  }
}

/// Brouillon d'un sous-ticket autonome proposé lors d'un découpage Three Amigos.
@immutable
class ThreeAmigosSplitTicketDraft {
  /// Crée un brouillon de ticket issu du découpage.
  ThreeAmigosSplitTicketDraft({
    required this.tempId,
    required this.title,
    this.rationale = '',
    this.description = '',
    this.acceptanceCriteria = '',
    this.triageNotes = '',
    this.typeName,
    this.businessImpact,
    this.technicalImpact,
    this.complexity,
    this.risk,
    this.ownerRole = '',
    List<String> tags = const <String>[],
    List<ThreeAmigosProposedSubtask> subtasks =
        const <ThreeAmigosProposedSubtask>[],
    Map<String, Object?>? scopeJson,
    List<String> dependsOn = const <String>[],
  }) : tags = List<String>.unmodifiable(tags),
       subtasks = List<ThreeAmigosProposedSubtask>.unmodifiable(subtasks),
       scopeJson = scopeJson == null
           ? null
           : Map<String, Object?>.unmodifiable(scopeJson),
       dependsOn = List<String>.unmodifiable(dependsOn);

  /// Identifiant local stable au sein du découpage (ex. `split_1`) utilisé par [dependsOn].
  final String tempId;

  /// Titre autonome du ticket proposé.
  final String title;

  /// Justification courte de l'isolement de ce ticket (domaine, couche, incrément).
  final String rationale;

  /// Brief complet du ticket proposé.
  final String description;

  /// Critères d'acceptation vérifiables du ticket proposé.
  final String acceptanceCriteria;

  /// Notes de triage / risques propres à ce ticket.
  final String triageNotes;

  /// Nom du `RunRequestType` suggéré (optionnel, hérite du parent si absent).
  final String? typeName;

  /// Impact business suggéré (`low|medium|high|critical`).
  final String? businessImpact;

  /// Impact technique suggéré (`low|medium|high|critical`).
  final String? technicalImpact;

  /// Complexité suggérée (`low|medium|high`).
  final String? complexity;

  /// Risque suggéré (`low|medium|high`).
  final String? risk;

  /// Rôle / équipe propriétaire suggéré.
  final String ownerRole;

  /// Étiquettes suggérées pour ce ticket.
  final List<String> tags;

  /// Sous-tâches propres à ce ticket.
  final List<ThreeAmigosProposedSubtask> subtasks;

  /// Périmètre SI ciblé au format JSON `RunTaskScope`.
  final Map<String, Object?>? scopeJson;

  /// Identifiants [tempId] des autres tickets proposés dont celui-ci dépend (bloqué par).
  final List<String> dependsOn;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'tempId': tempId,
    'title': title,
    if (rationale.isNotEmpty) 'rationale': rationale,
    if (description.isNotEmpty) 'description': description,
    if (acceptanceCriteria.isNotEmpty)
      'acceptanceCriteria': acceptanceCriteria,
    if (triageNotes.isNotEmpty) 'triageNotes': triageNotes,
    if (typeName != null && typeName!.isNotEmpty) 'type': typeName,
    if (businessImpact != null || technicalImpact != null)
      'impact': <String, Object?>{
        if (businessImpact != null) 'business': businessImpact,
        if (technicalImpact != null) 'technical': technicalImpact,
      },
    if (complexity != null && complexity!.isNotEmpty) 'complexity': complexity,
    if (risk != null && risk!.isNotEmpty) 'risk': risk,
    if (ownerRole.isNotEmpty) 'ownerRole': ownerRole,
    if (tags.isNotEmpty) 'tags': tags,
    if (subtasks.isNotEmpty)
      'subtasks': [for (final s in subtasks) s.toJson()],
    if (scopeJson != null && scopeJson!.isNotEmpty) 'scope': scopeJson,
    if (dependsOn.isNotEmpty) 'dependsOn': dependsOn,
  };

  /// Désérialise depuis JSON.
  factory ThreeAmigosSplitTicketDraft.fromJson(
    Object? raw, {
    int fallbackIndex = 1,
  }) {
    if (raw is! Map) {
      return ThreeAmigosSplitTicketDraft(
        tempId: 'split_$fallbackIndex',
        title: '',
      );
    }
    String? optStr(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    final rawImpact = raw['impact'];
    String? businessImpact = optStr(raw['businessImpact']);
    String? technicalImpact = optStr(raw['technicalImpact']);
    if (rawImpact is Map) {
      businessImpact ??= optStr(rawImpact['business']);
      technicalImpact ??= optStr(rawImpact['technical']);
    }
    final rawSubtasks = raw['subtasks'] as List? ?? const <Object?>[];
    final parsedSubtasks = <ThreeAmigosProposedSubtask>[
      for (final item in rawSubtasks)
        if (ThreeAmigosProposedSubtask.fromJson(item).title.isNotEmpty)
          ThreeAmigosProposedSubtask.fromJson(item),
    ];
    final rawScope = raw['scope'];
    final tempId =
        optStr(raw['tempId']) ?? optStr(raw['id']) ?? 'split_$fallbackIndex';

    return ThreeAmigosSplitTicketDraft(
      tempId: tempId,
      title: (raw['title'] as String? ?? '').trim(),
      rationale: (raw['rationale'] as String? ?? '').trim(),
      description: (raw['description'] as String? ?? '').trim(),
      acceptanceCriteria: (raw['acceptanceCriteria'] as String? ?? '').trim(),
      triageNotes: (raw['triageNotes'] as String? ?? '').trim(),
      typeName: optStr(raw['type']),
      businessImpact: businessImpact,
      technicalImpact: technicalImpact,
      complexity: optStr(raw['complexity']),
      risk: optStr(raw['risk']),
      ownerRole: (raw['ownerRole'] as String? ?? '').trim(),
      tags: _stringList(raw['tags']),
      subtasks: parsedSubtasks,
      scopeJson: rawScope is Map
          ? <String, Object?>{
              for (final e in rawScope.entries) e.key.toString(): e.value,
            }
          : null,
      dependsOn: _stringList(raw['dependsOn']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThreeAmigosSplitTicketDraft &&
      other.tempId == tempId &&
      other.title == title &&
      other.rationale == rationale &&
      other.description == description &&
      other.acceptanceCriteria == acceptanceCriteria &&
      other.triageNotes == triageNotes &&
      other.typeName == typeName &&
      other.businessImpact == businessImpact &&
      other.technicalImpact == technicalImpact &&
      other.complexity == complexity &&
      other.risk == risk &&
      other.ownerRole == ownerRole &&
      listEquals(other.tags, tags) &&
      listEquals(other.subtasks, subtasks) &&
      _deepEquals(other.scopeJson, scopeJson) &&
      listEquals(other.dependsOn, dependsOn);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    tempId,
    title,
    rationale,
    description,
    acceptanceCriteria,
    triageNotes,
    typeName,
    businessImpact,
    technicalImpact,
    complexity,
    risk,
    ownerRole,
    Object.hashAll(tags),
    Object.hashAll(subtasks),
    scopeJson?.length,
    Object.hashAll(dependsOn),
  ]);
}

/// Recommandation structurée de découpage d'un ticket en plusieurs tickets
/// autonomes (ex. multi-domaines ou complexité élevée) produite par le
/// Facilitateur Three Amigos.
@immutable
class ThreeAmigosSplitProposal {
  /// Crée une proposition de découpage multi-tickets.
  ThreeAmigosSplitProposal({
    this.recommended = false,
    this.rationale = '',
    List<String> triggers = const <String>[],
    this.suggestedParentAction = ThreeAmigosSplitParentAction.keepAsUmbrella,
    List<ThreeAmigosSplitTicketDraft> tickets =
        const <ThreeAmigosSplitTicketDraft>[],
  }) : triggers = List<String>.unmodifiable(triggers),
       tickets = List<ThreeAmigosSplitTicketDraft>.unmodifiable(tickets);

  /// Indique si le Facilitateur recommande explicitement le découpage.
  final bool recommended;

  /// Justification synthétique du découpage recommandé.
  final String rationale;

  /// Déclencheurs identifiés (ex. `multi_domains`, `high_complexity`, `independent_deliverables`).
  final List<String> triggers;

  /// Action suggérée pour le ticket d'origine lors de l'application du découpage.
  final ThreeAmigosSplitParentAction suggestedParentAction;

  /// Liste ordonnée des tickets autonomes proposés.
  final List<ThreeAmigosSplitTicketDraft> tickets;

  /// Indique si la proposition est actionnable (recommandée avec au moins 2 tickets valides).
  bool get isActionable => recommended && tickets.length >= 2;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'recommended': recommended,
    if (rationale.isNotEmpty) 'rationale': rationale,
    if (triggers.isNotEmpty) 'triggers': triggers,
    'suggestedParentAction': suggestedParentAction.name,
    if (tickets.isNotEmpty)
      'tickets': [for (final t in tickets) t.toJson()],
  };

  /// Désérialise depuis JSON (`null` si l'objet est absent ou vide).
  static ThreeAmigosSplitProposal? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawTickets = raw['tickets'] as List? ?? const <Object?>[];
    final parsedTickets = <ThreeAmigosSplitTicketDraft>[];
    final seenTempIds = <String>{};
    for (var i = 0; i < rawTickets.length; i++) {
      final draft = ThreeAmigosSplitTicketDraft.fromJson(
        rawTickets[i],
        fallbackIndex: i + 1,
      );
      if (draft.title.isEmpty) continue;
      var effectiveId = draft.tempId;
      if (!seenTempIds.add(effectiveId)) {
        effectiveId = 'split_${parsedTickets.length + 1}';
        seenTempIds.add(effectiveId);
      }
      parsedTickets.add(
        effectiveId == draft.tempId
            ? draft
            : ThreeAmigosSplitTicketDraft(
                tempId: effectiveId,
                title: draft.title,
                rationale: draft.rationale,
                description: draft.description,
                acceptanceCriteria: draft.acceptanceCriteria,
                triageNotes: draft.triageNotes,
                typeName: draft.typeName,
                businessImpact: draft.businessImpact,
                technicalImpact: draft.technicalImpact,
                complexity: draft.complexity,
                risk: draft.risk,
                ownerRole: draft.ownerRole,
                tags: draft.tags,
                subtasks: draft.subtasks,
                scopeJson: draft.scopeJson,
                dependsOn: draft.dependsOn,
              ),
      );
    }
    final recommended = raw['recommended'] == true;
    final rationale = (raw['rationale'] as String? ?? '').trim();
    final triggers = _stringList(raw['triggers']);
    if (!recommended && parsedTickets.isEmpty && rationale.isEmpty) {
      return null;
    }
    return ThreeAmigosSplitProposal(
      recommended: recommended,
      rationale: rationale,
      triggers: triggers,
      suggestedParentAction: ThreeAmigosSplitParentAction.fromJson(
        raw['suggestedParentAction'],
      ),
      tickets: parsedTickets,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThreeAmigosSplitProposal &&
      other.recommended == recommended &&
      other.rationale == rationale &&
      listEquals(other.triggers, triggers) &&
      other.suggestedParentAction == suggestedParentAction &&
      listEquals(other.tickets, tickets);

  @override
  int get hashCode => Object.hash(
    recommended,
    rationale,
    Object.hashAll(triggers),
    suggestedParentAction,
    Object.hashAll(tickets),
  );
}

/// Proposition consolidée d'enrichissement du brief d'un ticket produite par le
/// Facilitateur Three Amigos avant validation et application par l'utilisateur.
@immutable
class ThreeAmigosBriefProposal {
  /// Crée une proposition d'enrichissement du brief.
  ThreeAmigosBriefProposal({
    this.summary = '',
    this.title,
    this.description,
    this.acceptanceCriteria,
    this.triageNotes,
    this.typeName,
    this.businessImpact,
    this.technicalImpact,
    this.complexity,
    this.risk,
    this.slaTargetHours,
    List<String> tags = const <String>[],
    List<ThreeAmigosProposedSubtask> subtasks =
        const <ThreeAmigosProposedSubtask>[],
    Map<String, Object?>? scopeJson,
    Map<String, Object?>? typeDetailsJson,
    List<String> openQuestions = const <String>[],
    this.splitProposal,
  }) : tags = List<String>.unmodifiable(tags),
       subtasks = List<ThreeAmigosProposedSubtask>.unmodifiable(subtasks),
       scopeJson = scopeJson == null
           ? null
           : Map<String, Object?>.unmodifiable(scopeJson),
       typeDetailsJson = typeDetailsJson == null
           ? null
           : Map<String, Object?>.unmodifiable(typeDetailsJson),
       openQuestions = List<String>.unmodifiable(openQuestions);

  /// Synthèse exécutive de la session Three Amigos.
  final String summary;

  /// Titre affiné optionnel.
  final String? title;

  /// Description complète enrichie du brief.
  final String? description;

  /// Critères d'acceptation / scénarios consolidés.
  final String? acceptanceCriteria;

  /// Notes de triage, arbitrages et risques consolidés.
  final String? triageNotes;

  /// Nom du `RunRequestType` suggéré (optionnel).
  final String? typeName;

  /// Impact business suggéré (`low|medium|high|critical`).
  final String? businessImpact;

  /// Impact technique suggéré (`low|medium|high|critical`).
  final String? technicalImpact;

  /// Complexité suggérée (`low|medium|high`).
  final String? complexity;

  /// Risque suggéré (`low|medium|high`).
  final String? risk;

  /// Cible SLA suggérée en heures (optionnel).
  final int? slaTargetHours;

  /// Étiquettes suggérées à fusionner.
  final List<String> tags;

  /// Sous-tâches concrètes suggérées.
  final List<ThreeAmigosProposedSubtask> subtasks;

  /// Périmètre SI suggéré au format JSON `RunTaskScope`.
  final Map<String, Object?>? scopeJson;

  /// Détails contextuels suggérés au format JSON `RunRequestTypeDetails`.
  final Map<String, Object?>? typeDetailsJson;

  /// Questions restant en suspens après la session.
  final List<String> openQuestions;

  /// Recommandation optionnelle de découpage en plusieurs tickets autonomes.
  final ThreeAmigosSplitProposal? splitProposal;

  /// Indique si le Facilitateur recommande un découpage actionnable (≥ 2 tickets).
  bool get hasSplitRecommendation =>
      splitProposal != null && splitProposal!.isActionable;

  /// Indique si la proposition contient au moins une modification de qualification.
  bool get hasQualificationChanges =>
      (typeName != null && typeName!.trim().isNotEmpty) ||
      (businessImpact != null && businessImpact!.trim().isNotEmpty) ||
      (technicalImpact != null && technicalImpact!.trim().isNotEmpty) ||
      (complexity != null && complexity!.trim().isNotEmpty) ||
      (risk != null && risk!.trim().isNotEmpty) ||
      (slaTargetHours != null && slaTargetHours! > 0);

  /// Ensemble des identifiants de [ThreeAmigosProposalSection] présents dans cette proposition.
  Set<String> get availableSections => <String>{
    if (title != null && title!.trim().isNotEmpty)
      ThreeAmigosProposalSection.title,
    if (description != null && description!.trim().isNotEmpty)
      ThreeAmigosProposalSection.description,
    if (acceptanceCriteria != null && acceptanceCriteria!.trim().isNotEmpty)
      ThreeAmigosProposalSection.acceptanceCriteria,
    if (triageNotes != null && triageNotes!.trim().isNotEmpty)
      ThreeAmigosProposalSection.triageNotes,
    if (hasQualificationChanges) ThreeAmigosProposalSection.qualification,
    if (subtasks.isNotEmpty) ThreeAmigosProposalSection.subtasks,
    if (tags.isNotEmpty) ThreeAmigosProposalSection.tags,
    if (scopeJson != null && scopeJson!.isNotEmpty)
      ThreeAmigosProposalSection.scope,
    if (typeDetailsJson != null && typeDetailsJson!.isNotEmpty)
      ThreeAmigosProposalSection.typeDetails,
  };

  /// Indique si la proposition contient au moins une section ou un découpage applicable.
  bool get hasChanges => availableSections.isNotEmpty || hasSplitRecommendation;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (summary.isNotEmpty) 'summary': summary,
    if (title != null && title!.isNotEmpty) 'title': title,
    if (description != null && description!.isNotEmpty)
      'description': description,
    if (acceptanceCriteria != null && acceptanceCriteria!.isNotEmpty)
      'acceptanceCriteria': acceptanceCriteria,
    if (triageNotes != null && triageNotes!.isNotEmpty)
      'triageNotes': triageNotes,
    if (typeName != null && typeName!.isNotEmpty) 'type': typeName,
    if (businessImpact != null || technicalImpact != null)
      'impact': <String, Object?>{
        if (businessImpact != null) 'business': businessImpact,
        if (technicalImpact != null) 'technical': technicalImpact,
      },
    if (complexity != null && complexity!.isNotEmpty) 'complexity': complexity,
    if (risk != null && risk!.isNotEmpty) 'risk': risk,
    if (slaTargetHours != null && slaTargetHours! > 0)
      'slaTargetHours': slaTargetHours,
    if (tags.isNotEmpty) 'tags': tags,
    if (subtasks.isNotEmpty)
      'subtasks': [for (final s in subtasks) s.toJson()],
    if (scopeJson != null && scopeJson!.isNotEmpty) 'scope': scopeJson,
    if (typeDetailsJson != null && typeDetailsJson!.isNotEmpty)
      'typeDetails': typeDetailsJson,
    if (openQuestions.isNotEmpty) 'openQuestions': openQuestions,
    if (splitProposal != null) 'splitProposal': splitProposal!.toJson(),
  };

  /// Désérialise depuis JSON.
  factory ThreeAmigosBriefProposal.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Proposition Three Amigos JSON invalide.');
    }
    String? optStr(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    final rawImpact = raw['impact'];
    String? businessImpact = optStr(raw['businessImpact']);
    String? technicalImpact = optStr(raw['technicalImpact']);
    if (rawImpact is Map) {
      businessImpact ??= optStr(rawImpact['business']);
      technicalImpact ??= optStr(rawImpact['technical']);
    }
    final rawSubtasks = raw['subtasks'] as List? ?? const <Object?>[];
    final parsedSubtasks = <ThreeAmigosProposedSubtask>[
      for (final item in rawSubtasks)
        if (ThreeAmigosProposedSubtask.fromJson(item).title.isNotEmpty)
          ThreeAmigosProposedSubtask.fromJson(item),
    ];
    final rawScope = raw['scope'];
    final rawTypeDetails = raw['typeDetails'];
    final rawSla = raw['slaTargetHours'];
    final slaHours = rawSla is num && rawSla.round() > 0 ? rawSla.round() : null;

    return ThreeAmigosBriefProposal(
      summary: (raw['summary'] as String? ?? '').trim(),
      title: optStr(raw['title']),
      description: optStr(raw['description']),
      acceptanceCriteria: optStr(raw['acceptanceCriteria']),
      triageNotes: optStr(raw['triageNotes']),
      typeName: optStr(raw['type']),
      businessImpact: businessImpact,
      technicalImpact: technicalImpact,
      complexity: optStr(raw['complexity']),
      risk: optStr(raw['risk']),
      slaTargetHours: slaHours,
      tags: _stringList(raw['tags']),
      subtasks: parsedSubtasks,
      scopeJson: rawScope is Map
          ? <String, Object?>{
              for (final e in rawScope.entries) e.key.toString(): e.value,
            }
          : null,
      typeDetailsJson: rawTypeDetails is Map
          ? <String, Object?>{
              for (final e in rawTypeDetails.entries) e.key.toString(): e.value,
            }
          : null,
      openQuestions: _stringList(raw['openQuestions']),
      splitProposal: ThreeAmigosSplitProposal.tryFromJson(
        raw['splitProposal'],
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThreeAmigosBriefProposal &&
      other.summary == summary &&
      other.title == title &&
      other.description == description &&
      other.acceptanceCriteria == acceptanceCriteria &&
      other.triageNotes == triageNotes &&
      other.typeName == typeName &&
      other.businessImpact == businessImpact &&
      other.technicalImpact == technicalImpact &&
      other.complexity == complexity &&
      other.risk == risk &&
      other.slaTargetHours == slaTargetHours &&
      listEquals(other.tags, tags) &&
      listEquals(other.subtasks, subtasks) &&
      _deepEquals(other.scopeJson, scopeJson) &&
      _deepEquals(other.typeDetailsJson, typeDetailsJson) &&
      listEquals(other.openQuestions, openQuestions) &&
      other.splitProposal == splitProposal;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    summary,
    title,
    description,
    acceptanceCriteria,
    triageNotes,
    typeName,
    businessImpact,
    technicalImpact,
    complexity,
    risk,
    slaTargetHours,
    Object.hashAll(tags),
    Object.hashAll(subtasks),
    scopeJson?.length,
    typeDetailsJson?.length,
    Object.hashAll(openQuestions),
    splitProposal,
  ]);
}

/// Session persistée d'un atelier « Three Amigos » attachée à une `RunRequest`.
@immutable
class ThreeAmigosSession {
  /// Crée une session Three Amigos.
  ThreeAmigosSession({
    required this.id,
    required List<ThreeAmigosParticipant> participants,
    this.roundsCount = 1,
    this.goalNotes = '',
    this.allowInteractiveQuestions = true,
    this.pausedAtRound,
    this.pausedAtParticipantIndex,
    List<ThreeAmigosTurn> turns = const <ThreeAmigosTurn>[],
    this.proposal,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? appliedAt,
    DateTime? splitAppliedAt,
    List<String> createdSplitRequestIds = const <String>[],
    List<String> codebaseLabels = const <String>[],
  }) : participants = List<ThreeAmigosParticipant>.unmodifiable(participants),
       turns = List<ThreeAmigosTurn>.unmodifiable(turns),
       createdAt = (createdAt ?? DateTime.now()).toUtc(),
       updatedAt = (updatedAt ?? DateTime.now()).toUtc(),
       appliedAt = appliedAt?.toUtc(),
       splitAppliedAt = splitAppliedAt?.toUtc(),
       createdSplitRequestIds = List<String>.unmodifiable(
         createdSplitRequestIds,
       ),
       codebaseLabels = List<String>.unmodifiable(codebaseLabels);

  /// Identifiant unique de la session (`amigos_...`).
  final String id;

  /// Intervenants sélectionnés dans l'ordre de passage.
  final List<ThreeAmigosParticipant> participants;

  /// Nombre de tours de table exécutés ou configurés.
  final int roundsCount;

  /// Consigne ou objectif libre précisé avant le lancement.
  final String goalNotes;

  /// Autorise les intervenants et le Facilitateur à poser des questionnaires
  /// interactifs (`askUser`) à l'utilisateur en cas d'ambiguïté bloquante.
  final bool allowInteractiveQuestions;

  /// Numéro de round où la table ronde est en pause en attente d'une réponse
  /// utilisateur à un intervenant (`null` si la table ronde n'est pas en pause).
  final int? pausedAtRound;

  /// Index dans [participants] de l'intervenant ayant mis la table ronde en
  /// pause via `askUser` (`null` si non en pause ou si question du Facilitateur).
  final int? pausedAtParticipantIndex;

  /// Historique ordonné des tours de parole (intervenants, notes humaines, synthèse).
  final List<ThreeAmigosTurn> turns;

  /// Proposition consolidée d'enrichissement du brief issue du Facilitateur.
  final ThreeAmigosBriefProposal? proposal;

  /// Date UTC de création.
  final DateTime createdAt;

  /// Date UTC de dernière mise à jour.
  final DateTime updatedAt;

  /// Date UTC de dernière application au ticket (`null` si pas encore appliquée).
  final DateTime? appliedAt;

  /// Date UTC de dernière exécution du découpage multi-tickets (`null` si aucun découpage appliqué).
  final DateTime? splitAppliedAt;

  /// Identifiants des tickets (`RunRequest.id`) créés depuis cette session par découpage.
  final List<String> createdSplitRequestIds;

  /// Libellés non sensibles des dossiers de code source consultés durant la
  /// session (sans chemin absolu machine, compatible partage Git).
  final List<String> codebaseLabels;

  /// Indique si la proposition a déjà été appliquée au ticket.
  bool get isApplied => appliedAt != null;

  /// Indique si un découpage multi-tickets a déjà été exécuté sur cette session.
  bool get isSplitApplied =>
      splitAppliedAt != null && createdSplitRequestIds.isNotEmpty;

  /// Dernier tour possédant un questionnaire `askUser` en attente de réponse, ou `null`.
  ThreeAmigosTurn? get pendingAskUserTurn {
    for (var i = turns.length - 1; i >= 0; i--) {
      if (turns[i].hasPendingAskUser) return turns[i];
    }
    return null;
  }

  /// Indique si au moins un questionnaire `askUser` attend une réponse humaine.
  bool get hasPendingAskUser => pendingAskUserTurn != null;

  /// Indique si la table ronde est en pause au milieu d'un tour pour attendre une réponse.
  bool get isPausedMidRound =>
      pausedAtRound != null &&
      pausedAtParticipantIndex != null &&
      hasPendingAskUser;

  /// Numéro du dernier round présent dans [turns].
  int get latestRoundNumber => turns.isEmpty
      ? 0
      : turns.map((t) => t.roundNumber).reduce((a, b) => a > b ? a : b);

  /// Copie modifiée.
  ThreeAmigosSession copyWith({
    String? id,
    List<ThreeAmigosParticipant>? participants,
    int? roundsCount,
    String? goalNotes,
    bool? allowInteractiveQuestions,
    int? pausedAtRound,
    int? pausedAtParticipantIndex,
    bool clearPause = false,
    List<ThreeAmigosTurn>? turns,
    ThreeAmigosBriefProposal? proposal,
    bool clearProposal = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? appliedAt,
    bool clearAppliedAt = false,
    DateTime? splitAppliedAt,
    bool clearSplitAppliedAt = false,
    List<String>? createdSplitRequestIds,
    List<String>? codebaseLabels,
  }) => ThreeAmigosSession(
    id: id ?? this.id,
    participants: participants ?? this.participants,
    roundsCount: roundsCount ?? this.roundsCount,
    goalNotes: goalNotes ?? this.goalNotes,
    allowInteractiveQuestions:
        allowInteractiveQuestions ?? this.allowInteractiveQuestions,
    pausedAtRound: clearPause ? null : (pausedAtRound ?? this.pausedAtRound),
    pausedAtParticipantIndex: clearPause
        ? null
        : (pausedAtParticipantIndex ?? this.pausedAtParticipantIndex),
    turns: turns ?? this.turns,
    proposal: clearProposal ? null : (proposal ?? this.proposal),
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    appliedAt: clearAppliedAt ? null : (appliedAt ?? this.appliedAt),
    splitAppliedAt: clearSplitAppliedAt
        ? null
        : (splitAppliedAt ?? this.splitAppliedAt),
    createdSplitRequestIds:
        createdSplitRequestIds ?? this.createdSplitRequestIds,
    codebaseLabels: codebaseLabels ?? this.codebaseLabels,
  );

  /// Valide les invariants de la session.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de session Three Amigos requis.');
    }
    if (participants.isEmpty) {
      throw const FormatException(
        'Une session Three Amigos doit contenir au moins un intervenant.',
      );
    }
    for (final p in participants) {
      p.validate();
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'participants': [for (final p in participants) p.toJson()],
    'roundsCount': roundsCount,
    if (goalNotes.trim().isNotEmpty) 'goalNotes': goalNotes.trim(),
    if (!allowInteractiveQuestions) 'allowInteractiveQuestions': false,
    if (pausedAtRound != null) 'pausedAtRound': pausedAtRound,
    if (pausedAtParticipantIndex != null)
      'pausedAtParticipantIndex': pausedAtParticipantIndex,
    if (turns.isNotEmpty) 'turns': [for (final t in turns) t.toJson()],
    if (proposal != null) 'proposal': proposal!.toJson(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    if (appliedAt != null) 'appliedAt': appliedAt!.toUtc().toIso8601String(),
    if (splitAppliedAt != null)
      'splitAppliedAt': splitAppliedAt!.toUtc().toIso8601String(),
    if (createdSplitRequestIds.isNotEmpty)
      'createdSplitRequestIds': createdSplitRequestIds,
    if (codebaseLabels.isNotEmpty) 'codebaseLabels': codebaseLabels,
  };

  /// Désérialise depuis JSON.
  factory ThreeAmigosSession.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Session Three Amigos JSON invalide.');
    }
    final rawParticipants = raw['participants'] as List? ?? const <Object?>[];
    final rawTurns = raw['turns'] as List? ?? const <Object?>[];
    final createdAt = _parseDate(raw['createdAt']);
    final updatedAt = _parseDate(raw['updatedAt'], fallback: createdAt);
    final rawAppliedAt = raw['appliedAt'];
    final appliedAt = rawAppliedAt is String && rawAppliedAt.trim().isNotEmpty
        ? DateTime.tryParse(rawAppliedAt)?.toUtc()
        : null;
    final rawSplitAppliedAt = raw['splitAppliedAt'];
    final splitAppliedAt =
        rawSplitAppliedAt is String && rawSplitAppliedAt.trim().isNotEmpty
        ? DateTime.tryParse(rawSplitAppliedAt)?.toUtc()
        : null;
    final rawProposal = raw['proposal'];

    return ThreeAmigosSession(
      id: (raw['id'] as String? ?? '').trim(),
      participants: [
        for (final item in rawParticipants)
          if (item is Map) ThreeAmigosParticipant.fromJson(item),
      ],
      roundsCount: raw['roundsCount'] is int ? raw['roundsCount'] as int : 1,
      goalNotes: (raw['goalNotes'] as String? ?? '').trim(),
      allowInteractiveQuestions: raw['allowInteractiveQuestions'] != false,
      pausedAtRound: raw['pausedAtRound'] is int
          ? raw['pausedAtRound'] as int
          : null,
      pausedAtParticipantIndex: raw['pausedAtParticipantIndex'] is int
          ? raw['pausedAtParticipantIndex'] as int
          : null,
      turns: [
        for (final item in rawTurns)
          if (item is Map) ThreeAmigosTurn.fromJson(item),
      ],
      proposal: rawProposal is Map
          ? ThreeAmigosBriefProposal.fromJson(rawProposal)
          : null,
      createdAt: createdAt,
      updatedAt: updatedAt,
      appliedAt: appliedAt,
      splitAppliedAt: splitAppliedAt,
      createdSplitRequestIds: _stringList(raw['createdSplitRequestIds']),
      codebaseLabels: _stringList(raw['codebaseLabels']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThreeAmigosSession &&
      other.id == id &&
      listEquals(other.participants, participants) &&
      other.roundsCount == roundsCount &&
      other.goalNotes == goalNotes &&
      other.allowInteractiveQuestions == allowInteractiveQuestions &&
      other.pausedAtRound == pausedAtRound &&
      other.pausedAtParticipantIndex == pausedAtParticipantIndex &&
      listEquals(other.turns, turns) &&
      other.proposal == proposal &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.appliedAt == appliedAt &&
      other.splitAppliedAt == splitAppliedAt &&
      listEquals(other.createdSplitRequestIds, createdSplitRequestIds) &&
      listEquals(other.codebaseLabels, codebaseLabels);

  @override
  int get hashCode => Object.hash(
    id,
    Object.hashAll(participants),
    roundsCount,
    goalNotes,
    allowInteractiveQuestions,
    pausedAtRound,
    pausedAtParticipantIndex,
    Object.hashAll(turns),
    proposal,
    createdAt,
    updatedAt,
    appliedAt,
    splitAppliedAt,
    Object.hashAll(createdSplitRequestIds),
    Object.hashAll(codebaseLabels),
  );
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return [
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}

DateTime _parseDate(Object? raw, {DateTime? fallback}) {
  if (raw is String && raw.trim().isNotEmpty) {
    final parsed = DateTime.tryParse(raw)?.toUtc();
    if (parsed != null) return parsed;
  }
  return (fallback ?? DateTime.now()).toUtc();
}

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
