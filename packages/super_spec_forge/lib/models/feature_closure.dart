/// Constat de clôture d'une feature ([FeatureClosureRecord]) : ce qui a été
/// livré, reporté ou abandonné, sur quelle preuve, et ce qui en a découlé.
library;

import 'package:flutter/foundation.dart';

/// Issue d'une clôture.
enum FeatureClosureOutcome {
  /// La feature est en production, en tout ou partie.
  delivered('Livrée'),

  /// La feature est arrêtée avant livraison.
  abandoned('Abandonnée');

  const FeatureClosureOutcome(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Nature d'un élément constaté.
enum ClosureArtifactKind {
  /// Exigence fonctionnelle ou non fonctionnelle.
  requirement('Exigence'),

  /// Règle de gestion.
  businessRule('Règle de gestion'),

  /// Objet métier.
  businessObject('Objet métier'),

  /// Écran.
  screen('Écran');

  const ClosureArtifactKind(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Sort d'un élément à la clôture.
enum ClosureVerdict {
  /// En production.
  delivered('Livré'),

  /// Renvoyé au backlog.
  deferred('Reporté'),

  /// Ne sera pas réalisé.
  abandoned('Abandonné');

  const ClosureVerdict(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Ce qui appuie un verdict.
enum ClosureEvidence {
  /// Décision de l'utilisateur, sans preuve dans l'application.
  none('Confirmé sans preuve'),

  /// L'étape « Livraison » du contrat est terminée.
  contractDelivered('Contrat livré'),

  /// Les tests liés ont réussi.
  testsPassed('Tests réussis'),

  /// L'élément était déjà marqué « Existant » dans le SI.
  alreadyInPlace('Déjà en place');

  const ClosureEvidence(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Alerte relevée sur un domaine applicatif à la clôture.
enum ClosureAlertKind {
  /// Objet livré mais jamais repris dans un domaine.
  notPromoted('Livré, absent des domaines'),

  /// Le domaine et la spécification divergent.
  specDrift('Écart avec le domaine'),

  /// Objet non livré mais présent dans un domaine.
  undeliveredInDomain('Non livré, présent dans un domaine'),

  /// Contrat aussi modifié par un autre projet ou une autre feature en cours.
  sharedContract('Contrat partagé, non marqué livré');

  const ClosureAlertKind(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Verdict rendu sur un élément de la feature.
///
/// Le code et le libellé sont recopiés : le constat reste lisible même si
/// l'élément est ensuite renommé ou supprimé.
@immutable
class ClosureVerdictEntry {
  /// Crée un verdict.
  const ClosureVerdictEntry({
    required this.kind,
    required this.artifactId,
    this.code = '',
    required this.label,
    required this.verdict,
    this.evidence = ClosureEvidence.none,
    this.evidenceDetail = '',
  });

  /// Lit et valide un verdict.
  factory ClosureVerdictEntry.fromJson(Object? raw) {
    final json = _asMap(raw, 'ClosureVerdictEntry');
    final entry = ClosureVerdictEntry(
      kind: _enumFrom(ClosureArtifactKind.values, json['kind'], 'kind'),
      artifactId: _text(json['artifactId']),
      code: _text(json['code']),
      label: _text(json['label']),
      verdict: _enumFrom(ClosureVerdict.values, json['verdict'], 'verdict'),
      evidence: json['evidence'] == null
          ? ClosureEvidence.none
          : _enumFrom(ClosureEvidence.values, json['evidence'], 'evidence'),
      evidenceDetail: _text(json['evidenceDetail']),
    );
    entry.validate();
    return entry;
  }

  /// Nature de l'élément.
  final ClosureArtifactKind kind;

  /// Identifiant de l'élément dans la feature.
  final String artifactId;

  /// Code métier au moment de la clôture (ex. `RG-012`).
  final String code;

  /// Libellé au moment de la clôture.
  final String label;

  /// Sort de l'élément.
  final ClosureVerdict verdict;

  /// Preuve à l'appui du verdict.
  final ClosureEvidence evidence;

  /// Précision sur la preuve (ex. contrat ou tests concernés).
  final String evidenceDetail;

  /// Vérifie les invariants du verdict.
  void validate() {
    if (artifactId.trim().isEmpty || label.trim().isEmpty) {
      throw const FormatException(
        'Un verdict de clôture doit désigner un élément et porter un libellé.',
      );
    }
  }

  /// Retourne une copie modifiée.
  ClosureVerdictEntry copyWith({
    ClosureArtifactKind? kind,
    String? artifactId,
    String? code,
    String? label,
    ClosureVerdict? verdict,
    ClosureEvidence? evidence,
    String? evidenceDetail,
  }) => ClosureVerdictEntry(
    kind: kind ?? this.kind,
    artifactId: artifactId ?? this.artifactId,
    code: code ?? this.code,
    label: label ?? this.label,
    verdict: verdict ?? this.verdict,
    evidence: evidence ?? this.evidence,
    evidenceDetail: evidenceDetail ?? this.evidenceDetail,
  );

  /// Sérialise le verdict.
  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'artifactId': artifactId,
    if (code.isNotEmpty) 'code': code,
    'label': label,
    'verdict': verdict.name,
    if (evidence != ClosureEvidence.none) 'evidence': evidence.name,
    if (evidenceDetail.isNotEmpty) 'evidenceDetail': evidenceDetail,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClosureVerdictEntry &&
          other.kind == kind &&
          other.artifactId == artifactId &&
          other.code == code &&
          other.label == label &&
          other.verdict == verdict &&
          other.evidence == evidence &&
          other.evidenceDetail == evidenceDetail;

  @override
  int get hashCode => Object.hash(
    kind,
    artifactId,
    code,
    label,
    verdict,
    evidence,
    evidenceDetail,
  );
}

/// Alerte acceptée en connaissance de cause à la clôture.
@immutable
class ClosureAcceptedAlert {
  /// Crée une alerte acceptée.
  const ClosureAcceptedAlert({
    required this.kind,
    required this.message,
    this.artifactId = '',
    this.domainId = '',
  });

  /// Lit et valide une alerte acceptée.
  factory ClosureAcceptedAlert.fromJson(Object? raw) {
    final json = _asMap(raw, 'ClosureAcceptedAlert');
    final alert = ClosureAcceptedAlert(
      kind: _enumFrom(ClosureAlertKind.values, json['kind'], 'kind'),
      message: _text(json['message']),
      artifactId: _text(json['artifactId']),
      domainId: _text(json['domainId']),
    );
    alert.validate();
    return alert;
  }

  /// Nature de l'alerte.
  final ClosureAlertKind kind;

  /// Texte affiché lors de l'acceptation.
  final String message;

  /// Élément concerné, ou vide.
  final String artifactId;

  /// Domaine applicatif concerné, ou vide.
  final String domainId;

  /// Vérifie les invariants de l'alerte.
  void validate() {
    if (message.trim().isEmpty) {
      throw const FormatException(
        'Une alerte de clôture acceptée doit porter un message.',
      );
    }
  }

  /// Sérialise l'alerte.
  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'message': message,
    if (artifactId.isNotEmpty) 'artifactId': artifactId,
    if (domainId.isNotEmpty) 'domainId': domainId,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClosureAcceptedAlert &&
          other.kind == kind &&
          other.message == message &&
          other.artifactId == artifactId &&
          other.domainId == domainId;

  @override
  int get hashCode => Object.hash(kind, message, artifactId, domainId);
}

/// Constat enregistré à la clôture d'une feature.
///
/// Une réouverture ne l'efface pas : elle le date ([reopenedAt]), et la clôture
/// suivante ajoute un nouveau constat.
@immutable
class FeatureClosureRecord {
  /// Crée un constat.
  FeatureClosureRecord({
    required this.id,
    required this.outcome,
    required DateTime closedAt,
    this.author = '',
    this.note = '',
    List<ClosureVerdictEntry> entries = const <ClosureVerdictEntry>[],
    List<ClosureAcceptedAlert> acceptedAlerts = const <ClosureAcceptedAlert>[],
    Map<String, String> snapshotIdsByDomain = const <String, String>{},
    List<String> createdRequestIds = const <String>[],
    List<String> resolvedRequestIds = const <String>[],
    DateTime? reopenedAt,
  }) : closedAt = closedAt.toUtc(),
       entries = List<ClosureVerdictEntry>.unmodifiable(entries),
       acceptedAlerts = List<ClosureAcceptedAlert>.unmodifiable(acceptedAlerts),
       snapshotIdsByDomain = Map<String, String>.unmodifiable(
         snapshotIdsByDomain,
       ),
       createdRequestIds = List<String>.unmodifiable(createdRequestIds),
       resolvedRequestIds = List<String>.unmodifiable(resolvedRequestIds),
       reopenedAt = reopenedAt?.toUtc();

  /// Lit et valide un constat.
  factory FeatureClosureRecord.fromJson(Object? raw) {
    final json = _asMap(raw, 'FeatureClosureRecord');
    final closedAt = _date(json['closedAt'], 'closedAt');
    if (closedAt == null) {
      throw const FormatException('FeatureClosureRecord.closedAt est absent.');
    }
    final rawSnapshots = json['snapshotIdsByDomain'];
    final record = FeatureClosureRecord(
      id: _text(json['id']),
      outcome: _enumFrom(
        FeatureClosureOutcome.values,
        json['outcome'],
        'outcome',
      ),
      closedAt: closedAt,
      author: _text(json['author']),
      note: _text(json['note']),
      entries: [
        for (final item in _asList(json['entries'], 'entries'))
          ClosureVerdictEntry.fromJson(item),
      ],
      acceptedAlerts: [
        for (final item in _asList(json['acceptedAlerts'], 'acceptedAlerts'))
          ClosureAcceptedAlert.fromJson(item),
      ],
      snapshotIdsByDomain: <String, String>{
        if (rawSnapshots != null)
          for (final entry in _asMap(
            rawSnapshots,
            'snapshotIdsByDomain',
          ).entries)
            '${entry.key}': '${entry.value}',
      },
      createdRequestIds: [
        for (final id in _asList(json['createdRequestIds'], 'demandes')) '$id',
      ],
      resolvedRequestIds: [
        for (final id in _asList(json['resolvedRequestIds'], 'demandes')) '$id',
      ],
      reopenedAt: _date(json['reopenedAt'], 'reopenedAt'),
    );
    record.validate();
    return record;
  }

  /// Lit la liste des constats d'une feature (absente avant leur apparition).
  static List<FeatureClosureRecord> parseList(Object? raw) => [
    for (final item in _asList(raw, 'closures'))
      FeatureClosureRecord.fromJson(item),
  ];

  /// Identifiant stable du constat.
  final String id;

  /// Issue de la clôture.
  final FeatureClosureOutcome outcome;

  /// Date UTC de la clôture.
  final DateTime closedAt;

  /// Auteur de la clôture.
  final String author;

  /// Note de livraison, ou motif d'un abandon.
  final String note;

  /// Verdict de chaque élément.
  final List<ClosureVerdictEntry> entries;

  /// Alertes acceptées sans être corrigées.
  final List<ClosureAcceptedAlert> acceptedAlerts;

  /// Jalon créé dans chaque domaine touché (`domainId` → `snapshotId`).
  final Map<String, String> snapshotIdsByDomain;

  /// Demandes créées pour les éléments reportés.
  final List<String> createdRequestIds;

  /// Demandes fermées : « Résolue », ou « Rejetée » pour un abandon.
  final List<String> resolvedRequestIds;

  /// Date UTC de réouverture, ou `null` si la clôture est en vigueur.
  final DateTime? reopenedAt;

  /// Vrai si la clôture n'a pas été annulée par une réouverture.
  bool get isInForce => reopenedAt == null;

  /// Éléments ayant reçu [verdict].
  List<ClosureVerdictEntry> entriesOf(ClosureVerdict verdict) => entries
      .where((entry) => entry.verdict == verdict)
      .toList(growable: false);

  /// Vérifie les invariants du constat.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FeatureClosureRecord.id ne peut pas être vide.',
      );
    }
    if (outcome == FeatureClosureOutcome.abandoned && note.trim().isEmpty) {
      throw const FormatException('Un abandon doit être motivé.');
    }
    if (reopenedAt != null && reopenedAt!.isBefore(closedAt)) {
      throw const FormatException(
        'La réouverture ne peut pas précéder la clôture.',
      );
    }
    final seen = <(ClosureArtifactKind, String)>{};
    for (final entry in entries) {
      entry.validate();
      if (!seen.add((entry.kind, entry.artifactId))) {
        throw FormatException(
          'Élément constaté deux fois : ${entry.kind.label} ${entry.artifactId}.',
        );
      }
      if (outcome == FeatureClosureOutcome.abandoned &&
          entry.verdict == ClosureVerdict.delivered) {
        throw FormatException(
          'Une feature abandonnée ne peut pas contenir d’élément livré : ${entry.label}.',
        );
      }
    }
    for (final alert in acceptedAlerts) {
      alert.validate();
    }
  }

  /// Retourne une copie modifiée.
  FeatureClosureRecord copyWith({
    String? id,
    FeatureClosureOutcome? outcome,
    DateTime? closedAt,
    String? author,
    String? note,
    List<ClosureVerdictEntry>? entries,
    List<ClosureAcceptedAlert>? acceptedAlerts,
    Map<String, String>? snapshotIdsByDomain,
    List<String>? createdRequestIds,
    List<String>? resolvedRequestIds,
    DateTime? reopenedAt,
  }) => FeatureClosureRecord(
    id: id ?? this.id,
    outcome: outcome ?? this.outcome,
    closedAt: closedAt ?? this.closedAt,
    author: author ?? this.author,
    note: note ?? this.note,
    entries: entries ?? this.entries,
    acceptedAlerts: acceptedAlerts ?? this.acceptedAlerts,
    snapshotIdsByDomain: snapshotIdsByDomain ?? this.snapshotIdsByDomain,
    createdRequestIds: createdRequestIds ?? this.createdRequestIds,
    resolvedRequestIds: resolvedRequestIds ?? this.resolvedRequestIds,
    reopenedAt: reopenedAt ?? this.reopenedAt,
  );

  /// Sérialise le constat.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'outcome': outcome.name,
    'closedAt': closedAt.toIso8601String(),
    if (author.isNotEmpty) 'author': author,
    if (note.isNotEmpty) 'note': note,
    if (entries.isNotEmpty) 'entries': [for (final e in entries) e.toJson()],
    if (acceptedAlerts.isNotEmpty)
      'acceptedAlerts': [for (final a in acceptedAlerts) a.toJson()],
    if (snapshotIdsByDomain.isNotEmpty)
      'snapshotIdsByDomain': snapshotIdsByDomain,
    if (createdRequestIds.isNotEmpty) 'createdRequestIds': createdRequestIds,
    if (resolvedRequestIds.isNotEmpty) 'resolvedRequestIds': resolvedRequestIds,
    if (reopenedAt != null) 'reopenedAt': reopenedAt!.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FeatureClosureRecord &&
          other.id == id &&
          other.outcome == outcome &&
          other.closedAt == closedAt &&
          other.author == author &&
          other.note == note &&
          listEquals(other.entries, entries) &&
          listEquals(other.acceptedAlerts, acceptedAlerts) &&
          mapEquals(other.snapshotIdsByDomain, snapshotIdsByDomain) &&
          listEquals(other.createdRequestIds, createdRequestIds) &&
          listEquals(other.resolvedRequestIds, resolvedRequestIds) &&
          other.reopenedAt == reopenedAt;

  @override
  int get hashCode => Object.hash(
    id,
    outcome,
    closedAt,
    author,
    note,
    Object.hashAll(entries),
    Object.hashAll(acceptedAlerts),
    Object.hashAllUnordered([
      for (final e in snapshotIdsByDomain.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAll(createdRequestIds),
    Object.hashAll(resolvedRequestIds),
    reopenedAt,
  );
}

String _text(Object? raw) => raw is String ? raw.trim() : '';

Map<dynamic, dynamic> _asMap(Object? raw, String name) => raw is Map
    ? raw
    : throw FormatException('$name doit être un objet JSON.');

List<Object?> _asList(Object? raw, String name) => switch (raw) {
  null => const <Object?>[],
  List<Object?> list => list,
  _ => throw FormatException('$name doit être une liste JSON.'),
};

DateTime? _date(Object? raw, String name) {
  if (raw == null) return null;
  final parsed = raw is String ? DateTime.tryParse(raw) : null;
  return parsed ?? (throw FormatException('Date $name invalide : $raw.'));
}

T _enumFrom<T extends Enum>(List<T> values, Object? raw, String name) =>
    values.where((value) => value.name == raw).firstOrNull ??
    (throw FormatException('Valeur $name inconnue : $raw.'));
