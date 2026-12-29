/// Dernier résultat connu d'un test relié à un cas TDD ou à un scénario BDD
/// ([QaTestRun]), relevé dans un rapport d'exécution.
library;

import 'package:flutter/foundation.dart';

/// Issue du dernier lancement d'un test.
enum QaTestStatus {
  /// Le test est passé.
  passed('Réussi'),

  /// Le test a échoué.
  failed('En échec'),

  /// Le test a été ignoré par l'outil de test.
  skipped('Ignoré');

  const QaTestStatus(this.label);

  /// Libellé français.
  final String label;
}

/// Résultat du dernier lancement d'un test.
@immutable
class QaTestRun {
  /// Crée un résultat daté.
  QaTestRun({
    required this.status,
    required DateTime ranAt,
    this.testName = '',
    this.message = '',
    this.source = '',
  }) : ranAt = ranAt.toUtc();

  /// Issue du test.
  final QaTestStatus status;

  /// Date du lancement.
  final DateTime ranAt;

  /// Nom du test dans le rapport.
  final String testName;

  /// Début du message d'échec (vide sinon).
  final String message;

  /// Rapport d'où vient le résultat.
  final String source;

  /// Sérialise le résultat.
  Map<String, Object?> toJson() => <String, Object?>{
    'status': status.name,
    'ranAt': ranAt.toIso8601String(),
    if (testName.isNotEmpty) 'testName': testName,
    if (message.isNotEmpty) 'message': message,
    if (source.isNotEmpty) 'source': source,
  };

  /// Lit un résultat, ou `null` s'il est incomplet.
  static QaTestRun? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final status = QaTestStatus.values
        .where((s) => s.name == raw['status'])
        .firstOrNull;
    final ranAt = DateTime.tryParse('${raw['ranAt'] ?? ''}');
    if (status == null || ranAt == null) return null;
    String text(String key) => raw[key] is String ? raw[key] as String : '';
    return QaTestRun(
      status: status,
      ranAt: ranAt,
      testName: text('testName'),
      message: text('message'),
      source: text('source'),
    );
  }

  /// Lit une table de résultats en ignorant les entrées illisibles.
  static Map<String, QaTestRun> mapFromJson(Object? raw) => {
    if (raw is Map)
      for (final MapEntry(:key, :value) in raw.entries)
        '$key': ?tryFromJson(value),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QaTestRun &&
          other.status == status &&
          other.ranAt == ranAt &&
          other.testName == testName &&
          other.message == message &&
          other.source == source;

  @override
  int get hashCode => Object.hash(status, ranAt, testName, message, source);
}
