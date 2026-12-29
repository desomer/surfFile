/// File d'attente des imports Reverse Spec demandés par MCP et soumis à la
/// décision de l'utilisateur ([ReverseImportApprovalController]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/reverse_spec_bundle.dart';
import '../models/spec_forge_project.dart';

/// État d'une demande d'import.
enum ReverseImportApprovalStatus {
  /// En attente de la décision de l'utilisateur.
  pending,

  /// Acceptée ; l'import est en cours ou terminé.
  accepted,

  /// Refusée par l'utilisateur.
  rejected,

  /// Annulée faute de réponse, ou parce que SpecForge s'est fermé.
  expired,

  /// Remplacée par une demande plus récente du même audit.
  superseded,
}

/// Demande d'import présentée à l'utilisateur.
class ReverseImportApprovalTicket {
  ReverseImportApprovalTicket._({
    required this.id,
    required this.bundle,
    required this.plan,
    required this.options,
    required this.existingProject,
    required this.expiresAt,
    required this._onAccepted,
  });

  /// Identifiant communiqué au client MCP (`approvalId`).
  final String id;

  /// Audit à importer, tel que l'utilisateur le voit.
  final ReverseSpecBundle bundle;

  /// Plan d'import proposé.
  final ReverseSpecImportPlan plan;

  /// Options d'import demandées.
  final ReverseSpecImportOptions options;

  /// Projet enrichi, ou `null` pour un nouveau projet.
  final SpecForgeProject? existingProject;

  /// Heure à laquelle la demande est annulée sans réponse.
  final DateTime expiresAt;

  final Future<Map<String, Object?>> Function(ReverseSpecImportOptions options)
  _onAccepted;
  final Completer<ReverseImportApprovalOutcome> _outcome =
      Completer<ReverseImportApprovalOutcome>();
  Timer? _expiry;
  ReverseImportApprovalStatus _status = ReverseImportApprovalStatus.pending;

  /// État courant.
  ReverseImportApprovalStatus get status => _status;

  /// Issue de la demande, une fois l'import terminé ou écarté.
  Future<ReverseImportApprovalOutcome> get outcome => _outcome.future;

  String get _key => '${bundle.sourceLocation}|${bundle.audit.repository}';
}

/// Issue d'une demande d'import.
@immutable
class ReverseImportApprovalOutcome {
  /// Construit une issue.
  const ReverseImportApprovalOutcome({
    required this.status,
    this.comment = '',
    this.data = const <String, Object?>{},
    this.error,
  });

  /// Décision prise.
  final ReverseImportApprovalStatus status;

  /// Commentaire laissé par l'utilisateur en refusant.
  final String comment;

  /// Résultat de l'import accepté.
  final Map<String, Object?> data;

  /// Erreur survenue pendant l'import accepté.
  final Object? error;
}

/// Suspend les imports demandés par MCP jusqu'à la décision de l'utilisateur.
///
/// Un client MCP n'attend pas indéfiniment une réponse : [waitFor] rend la main
/// après [replyDelay] et la demande reste ouverte jusqu'à [timeout].
class ReverseImportApprovalController extends ChangeNotifier {
  /// Construit la file d'attente.
  ReverseImportApprovalController({
    this.timeout = const Duration(minutes: 10),
    this.replyDelay = const Duration(seconds: 25),
  });

  /// Délai au-delà duquel une demande sans réponse est annulée.
  final Duration timeout;

  /// Attente maximale d'un appel MCP avant de rendre la main.
  final Duration replyDelay;

  static const int _maxFinished = 20;

  Future<void> _lastWrite = Future<void>.value();

  /// Exécute [action] une fois terminées les écritures déjà demandées.
  ///
  /// Un outil lit le catalogue, le modifie puis l'enregistre : deux exécutions
  /// simultanées partiraient du même état et la dernière effacerait l'autre.
  /// Ne pas imbriquer deux appels : le second attendrait le premier.
  Future<T> runExclusive<T>(Future<T> Function() action) {
    final result = _lastWrite.then((_) => action());
    _lastWrite = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  final List<ReverseImportApprovalTicket> _tickets =
      <ReverseImportApprovalTicket>[];
  int _hosts = 0;
  int _sequence = 0;
  bool _disposed = false;

  /// Vrai si une fenêtre SpecForge peut présenter les demandes.
  bool get hasHost => _hosts > 0;

  /// Déclare une fenêtre capable de présenter les demandes.
  void attachHost() => _hosts++;

  /// Retire une fenêtre. Sans fenêtre, les demandes en attente sont annulées.
  void detachHost() {
    if (_hosts > 0) _hosts--;
    if (_hosts == 0) _expireAll();
  }

  /// Demande à présenter à l'utilisateur, la plus ancienne d'abord.
  ReverseImportApprovalTicket? get current => _tickets
      .where((t) => t._status == ReverseImportApprovalStatus.pending)
      .firstOrNull;

  /// Demande d'identifiant [id], en cours ou récente.
  ReverseImportApprovalTicket? find(String id) =>
      _tickets.where((t) => t.id == id).firstOrNull;

  /// Soumet un import. [onAccepted] n'est exécuté que si l'utilisateur accepte.
  ReverseImportApprovalTicket submit({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan plan,
    required ReverseSpecImportOptions options,
    required SpecForgeProject? existingProject,
    required Future<Map<String, Object?>> Function(
      ReverseSpecImportOptions options,
    )
    onAccepted,
  }) {
    if (!hasHost) {
      throw StateError('Aucune fenêtre SpecForge ne peut afficher la demande.');
    }
    final ticket = ReverseImportApprovalTicket._(
      id: 'approval_${DateTime.now().microsecondsSinceEpoch}_${++_sequence}',
      bundle: bundle,
      plan: plan,
      options: options,
      existingProject: existingProject,
      expiresAt: DateTime.now().add(timeout),
      onAccepted: onAccepted,
    );
    for (final other in _tickets.toList()) {
      if (other._status == ReverseImportApprovalStatus.pending &&
          other._key == ticket._key) {
        _close(other, ReverseImportApprovalStatus.superseded);
      }
    }
    ticket._expiry = Timer(
      timeout,
      () => _close(ticket, ReverseImportApprovalStatus.expired),
    );
    _tickets.add(ticket);
    while (_tickets.length > _maxFinished) {
      final index = _tickets.indexWhere((t) => t._outcome.isCompleted);
      if (index < 0) break;
      _tickets.removeAt(index);
    }
    notifyListeners();
    return ticket;
  }

  /// Issue de [ticket], ou `null` si elle n'est pas connue après [replyDelay].
  Future<ReverseImportApprovalOutcome?> waitFor(
    ReverseImportApprovalTicket ticket,
  ) => ticket.outcome
      .then<ReverseImportApprovalOutcome?>((outcome) => outcome)
      .timeout(replyDelay, onTimeout: () => null);

  /// Accepte la demande [id] et lance l'import, avec [options] si
  /// l'utilisateur les a ajustées (arbitrage des règles).
  Future<ReverseImportApprovalOutcome?> accept(
    String id, {
    ReverseSpecImportOptions? options,
  }) async {
    final ticket = find(id);
    if (ticket == null ||
        ticket._status != ReverseImportApprovalStatus.pending) {
      return null;
    }
    ticket._status = ReverseImportApprovalStatus.accepted;
    ticket._expiry?.cancel();
    notifyListeners();
    ReverseImportApprovalOutcome outcome;
    try {
      outcome = ReverseImportApprovalOutcome(
        status: ReverseImportApprovalStatus.accepted,
        data: await runExclusive(
          () => ticket._onAccepted(options ?? ticket.options),
        ),
      );
    } on Object catch (error) {
      outcome = ReverseImportApprovalOutcome(
        status: ReverseImportApprovalStatus.accepted,
        error: error,
      );
    }
    ticket._outcome.complete(outcome);
    return outcome;
  }

  /// Refuse la demande [id] ; [comment] est transmis au client MCP.
  void reject(String id, {String comment = ''}) {
    final ticket = find(id);
    if (ticket == null) return;
    _close(
      ticket,
      ReverseImportApprovalStatus.rejected,
      comment: comment.trim(),
    );
  }

  void _close(
    ReverseImportApprovalTicket ticket,
    ReverseImportApprovalStatus status, {
    String comment = '',
  }) {
    if (ticket._status != ReverseImportApprovalStatus.pending) return;
    ticket._status = status;
    ticket._expiry?.cancel();
    ticket._outcome.complete(
      ReverseImportApprovalOutcome(status: status, comment: comment),
    );
    if (!_disposed) notifyListeners();
  }

  void _expireAll() {
    for (final ticket in _tickets.toList()) {
      _close(ticket, ReverseImportApprovalStatus.expired);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _expireAll();
    super.dispose();
  }
}
