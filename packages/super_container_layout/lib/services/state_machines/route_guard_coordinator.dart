/// Coordinateur des gardes de navigation ([RouteGuardCoordinator]) articulant
/// les transitions d'écran avec les machines à états applicatives
/// ([AppStateMachineRuntime]).
///
/// Implémente le pipeline complet en 3 phases :
/// 1. `canDeactivate` : intercepte le départ de la route courante (ex. formulaire
///    modifié mémorisant `pendingTarget` dans le contexte de la machine) ;
/// 2. `canActivate` : vérifie les droits d'accès à la route cible (autoriser,
///    bloquer ou rediriger vers `/login?returnUrl=...`) ;
/// 3. `resolve` : suspend la fin de la transition jusqu'à la résolution des
///    données critiques (avec gestion de timeout et annulation).
///
/// Empêche toute navigation concurrente tant qu'une garde asynchrone est en
/// attente (`isPendingNavigation`) et reste strictement non bloquant en mode édition.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier, immutable;

import '../../models/state_machines/state_machine_models.dart';
import 'app_state_machine_runtime.dart';

/// Résultat rendu par [RouteGuardCoordinator.evaluateNavigation].
@immutable
class RouteGuardEvaluationResult {
  /// Crée un résultat d'évaluation de garde.
  const RouteGuardEvaluationResult({
    required this.decision,
    required this.targetPath,
    this.redirectLocation,
    this.triggeredGuardId,
    this.reason,
  });

  /// Décision finale (`allow`, `deny` ou `redirect`).
  final RouteGuardDecision decision;

  /// Chemin initialement demandé.
  final String targetPath;

  /// Destination de redirection (avec éventuel `?returnUrl=...`) si [decision] vaut `redirect`.
  final String? redirectLocation;

  /// Identifiant de la garde ayant tranché (ou `null` si aucune garde ne s'appliquait).
  final String? triggeredGuardId;

  /// Explication lisible pour diagnostics ou retour utilisateur.
  final String? reason;

  /// `true` si la navigation vers [targetPath] peut se poursuivre.
  bool get isAllowed => decision == RouteGuardDecision.allow;

  /// `true` si la navigation est redirigée vers [redirectLocation].
  bool get isRedirected =>
      decision == RouteGuardDecision.redirect &&
      redirectLocation != null &&
      redirectLocation!.isNotEmpty;
}

/// Entrée horodatée du journal des gardes de navigation évaluées.
@immutable
class RouteGuardHistoryRecord {
  /// Crée une entrée d'historique de garde de navigation.
  const RouteGuardHistoryRecord({
    required this.timestamp,
    required this.guardName,
    required this.fromPath,
    required this.targetPath,
    required this.decision,
    required this.origin,
    this.guardId,
    this.phase,
    this.machineId,
    this.redirectLocation,
    this.reason,
  });

  /// Horodatage de l'évaluation de la garde.
  final DateTime timestamp;

  /// Identifiant technique de la garde (ou `null` pour un verrou global).
  final String? guardId;

  /// Nom lisible de la garde déclenchée.
  final String guardName;

  /// Phase du cycle de vie (`canActivate`, `canDeactivate`, `resolve`).
  final RouteGuardPhase? phase;

  /// Identifiant de la machine associée.
  final String? machineId;

  /// Route de départ.
  final String fromPath;

  /// Route cible demandée.
  final String targetPath;

  /// Décision rendue (`allow`, `deny`, `redirect`).
  final RouteGuardDecision decision;

  /// Route de redirection effective si [decision] vaut `redirect`.
  final String? redirectLocation;

  /// Action à l'origine de la tentative de navigation (ex. `Composant "btn" (onTap → goToPage /dashboard)`).
  final String origin;

  /// Détail complémentaire (ex. timeout, concurrence, machine introuvable).
  final String? reason;
}

/// Coordinateur d'évaluation des gardes de route reliées aux machines à états.
class RouteGuardCoordinator extends ChangeNotifier {
  /// Crée un coordinateur connecté à [runtime].
  RouteGuardCoordinator({
    required this.runtime,
    this.isEditMode,
    this.maxHistoryEntries = 200,
  });

  /// Moteur runtime exécutant les machines à états.
  final AppStateMachineRuntime runtime;

  /// Prédicat optionnel indiquant si le mode édition est actif (bypass total).
  final bool Function()? isEditMode;

  /// Nombre maximal d'entrées conservées dans [history].
  final int maxHistoryEntries;

  bool _isPending = false;
  String? _pendingTargetPath;
  Completer<RouteGuardDecision>? _activeDecisionCompleter;
  final List<RouteGuardHistoryRecord> _history = <RouteGuardHistoryRecord>[];

  /// Indique si une garde asynchrone est en cours de résolution (verrou anti-concurrence).
  bool get isPendingNavigation => _isPending;

  /// Chemin de la destination en attente de résolution, ou `null`.
  String? get pendingTargetPath => _pendingTargetPath;

  /// Journal horodaté (du plus ancien au plus récent) des gardes lancées.
  List<RouteGuardHistoryRecord> get history =>
      List<RouteGuardHistoryRecord>.unmodifiable(_history);

  /// Efface le journal des gardes évaluées.
  void clearHistory() {
    if (_history.isEmpty) return;
    _history.clear();
    notifyListeners();
  }

  void _recordGuardHistory(RouteGuardHistoryRecord record) {
    _history.add(record);
    if (_history.length > maxHistoryEntries) {
      _history.removeRange(0, _history.length - maxHistoryEntries);
    }
    notifyListeners();
  }

  /// Annule explicitement la garde asynchrone en cours (renvoie `deny`).
  void cancelPendingNavigation() {
    final completer = _activeDecisionCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(RouteGuardDecision.deny);
    }
  }

  /// Évalue séquentiellement `canDeactivate` (sur [fromPath], si [evaluateDeactivate]
  /// est vrai), puis `canActivate` et `resolve` (sur [targetPath]).
  Future<RouteGuardEvaluationResult> evaluateNavigation({
    required String fromPath,
    required String targetPath,
    String? origin,
    bool evaluateDeactivate = true,
  }) async {
    final cleanFrom = _normalizePath(fromPath);
    final cleanTarget = _normalizePath(targetPath);
    final resolvedOrigin =
        (origin != null && origin.trim().isNotEmpty)
        ? origin.trim()
        : 'Navigation $cleanFrom → $cleanTarget';

    // En mode édition, ne jamais bloquer la navigation du concepteur.
    if (isEditMode?.call() == true) {
      return RouteGuardEvaluationResult(
        decision: RouteGuardDecision.allow,
        targetPath: cleanTarget,
      );
    }

    final guards = runtime.catalog.routeGuards
        .where((g) => g.enabled)
        .toList(growable: false);
    if (guards.isEmpty) {
      return RouteGuardEvaluationResult(
        decision: RouteGuardDecision.allow,
        targetPath: cleanTarget,
      );
    }

    // Protection contre les navigations concurrentes pendant une garde asynchrone.
    if (_isPending) {
      final reason =
          'Une transition de navigation est déjà en attente vers "$_pendingTargetPath".';
      _recordGuardHistory(
        RouteGuardHistoryRecord(
          timestamp: DateTime.now(),
          guardName: 'Verrou anti-concurrence',
          fromPath: cleanFrom,
          targetPath: cleanTarget,
          decision: RouteGuardDecision.deny,
          origin: resolvedOrigin,
          reason: reason,
        ),
      );
      return RouteGuardEvaluationResult(
        decision: RouteGuardDecision.deny,
        targetPath: cleanTarget,
        reason: reason,
      );
    }

    _isPending = true;
    _pendingTargetPath = cleanTarget;
    notifyListeners();

    try {
      // 1. Gardes de sortie (canDeactivate) sur l'écran courant.
      if (evaluateDeactivate) {
        for (final guard in guards) {
          if (guard.phase != RouteGuardPhase.canDeactivate) continue;
          if (!guard.matchesPath(cleanFrom)) continue;
          final result = await _evaluateSingleGuard(
            guard,
            fromPath: cleanFrom,
            targetPath: cleanTarget,
            origin: resolvedOrigin,
          );
          if (!result.isAllowed) return result;
        }
      }

      // 2. Gardes d'entrée (canActivate) sur l'écran cible.
      for (final guard in guards) {
        if (guard.phase != RouteGuardPhase.canActivate) continue;
        if (!guard.matchesPath(cleanTarget)) continue;
        // Évite les boucles de redirection sur la propre route de redirection de la garde.
        if (guard.redirectPath != null &&
            _normalizePath(guard.redirectPath!) == cleanTarget) {
          continue;
        }
        final result = await _evaluateSingleGuard(
          guard,
          fromPath: cleanFrom,
          targetPath: cleanTarget,
          origin: resolvedOrigin,
        );
        if (!result.isAllowed) return result;
      }

      // 3. Gardes de résolution (resolve) sur l'écran cible.
      for (final guard in guards) {
        if (guard.phase != RouteGuardPhase.resolve) continue;
        if (!guard.matchesPath(cleanTarget)) continue;
        final result = await _evaluateSingleGuard(
          guard,
          fromPath: cleanFrom,
          targetPath: cleanTarget,
          origin: resolvedOrigin,
        );
        if (!result.isAllowed) return result;
      }

      return RouteGuardEvaluationResult(
        decision: RouteGuardDecision.allow,
        targetPath: cleanTarget,
      );
    } finally {
      _isPending = false;
      _pendingTargetPath = null;
      _activeDecisionCompleter = null;
      notifyListeners();
    }
  }

  Future<RouteGuardEvaluationResult> _evaluateSingleGuard(
    RouteGuardBinding guard, {
    required String fromPath,
    required String targetPath,
    required String origin,
  }) async {
    RouteGuardEvaluationResult finalize(
      RouteGuardDecision decision, {
      String? reason,
    }) {
      final result = _buildResult(
        guard,
        decision,
        targetPath: targetPath,
        reason: reason,
      );
      _recordGuardHistory(
        RouteGuardHistoryRecord(
          timestamp: DateTime.now(),
          guardId: guard.id,
          guardName: guard.name,
          phase: guard.phase,
          machineId: guard.machineId,
          fromPath: fromPath,
          targetPath: targetPath,
          decision: result.decision,
          redirectLocation: result.redirectLocation,
          origin: origin,
          reason: reason,
        ),
      );
      return result;
    }

    final interpreter = runtime.interpreterFor(guard.machineId);
    if (interpreter == null) {
      return finalize(
        guard.fallbackDecision,
        reason: 'Machine "${guard.machineId}" introuvable.',
      );
    }

    // Mémorise pendingTarget / returnUrl dans le contexte de la machine si la clé existe.
    final ctxPatch = <String, Object?>{};
    if (interpreter.snapshot.context.containsKey('pendingTarget')) {
      ctxPatch['pendingTarget'] = targetPath;
    }
    if (interpreter.snapshot.context.containsKey('returnUrl') &&
        guard.phase == RouteGuardPhase.canActivate) {
      ctxPatch['returnUrl'] = targetPath;
    }
    if (ctxPatch.isNotEmpty) {
      interpreter.patchContext(ctxPatch);
    }

    // Mode synchrone : décision immédiate d'après l'état actif.
    if (guard.triggerEvent == null || guard.triggerEvent!.isEmpty) {
      final immediate = _decisionForStates(
        guard,
        interpreter.snapshot.activeStates,
      );
      return finalize(immediate ?? guard.fallbackDecision);
    }

    // Si déjà dans un état d'autorisation sans besoin de déclencher (ex. formulaire `clean`), autorise directement.
    final preDecision = _decisionForStates(
      guard,
      interpreter.snapshot.activeStates,
    );
    if (guard.phase == RouteGuardPhase.canDeactivate &&
        preDecision == RouteGuardDecision.allow) {
      return finalize(RouteGuardDecision.allow);
    }

    // Mode asynchrone : envoie triggerEvent et attend une issue terminale ou timeout.
    interpreter.send(
      guard.triggerEvent!,
      payload: <String, Object?>{
        'fromPath': fromPath,
        'targetPath': targetPath,
      },
      origin: 'Garde "${guard.name}" (${guard.phase.jsonName}) ← $origin',
    );

    final afterSend = _decisionForStates(
      guard,
      interpreter.snapshot.activeStates,
    );
    if (afterSend != null) {
      return finalize(afterSend);
    }

    final completer = Completer<RouteGuardDecision>();
    _activeDecisionCompleter = completer;

    void onMachineUpdate() {
      if (completer.isCompleted) return;
      final decided = _decisionForStates(
        guard,
        interpreter.snapshot.activeStates,
      );
      if (decided != null) {
        completer.complete(decided);
      }
    }

    interpreter.addListener(onMachineUpdate);
    var timedOut = false;
    Timer? timer;
    if (guard.timeoutMs > 0) {
      timer = Timer(Duration(milliseconds: guard.timeoutMs), () {
        if (!completer.isCompleted) {
          timedOut = true;
          completer.complete(guard.fallbackDecision);
        }
      });
    }

    try {
      final decision = await completer.future;
      return finalize(
        decision,
        reason: timedOut ? 'Expiration timeout (${guard.timeoutMs}ms).' : null,
      );
    } finally {
      timer?.cancel();
      interpreter.removeListener(onMachineUpdate);
    }
  }

  RouteGuardDecision? _decisionForStates(
    RouteGuardBinding guard,
    Set<String> activeStates,
  ) {
    if (guard.allowStates.any(activeStates.contains)) {
      return RouteGuardDecision.allow;
    }
    if (guard.redirectStates.any(activeStates.contains)) {
      return RouteGuardDecision.redirect;
    }
    if (guard.denyStates.any(activeStates.contains)) {
      return RouteGuardDecision.deny;
    }
    return null;
  }

  RouteGuardEvaluationResult _buildResult(
    RouteGuardBinding guard,
    RouteGuardDecision decision, {
    required String targetPath,
    String? reason,
  }) {
    String? redirectLocation;
    if (decision == RouteGuardDecision.redirect &&
        guard.redirectPath != null &&
        guard.redirectPath!.isNotEmpty) {
      final baseUri = Uri.tryParse(guard.redirectPath!);
      if (baseUri != null && guard.appendReturnUrl) {
        final params = Map<String, String>.of(baseUri.queryParameters);
        params['returnUrl'] = targetPath;
        redirectLocation = baseUri.replace(queryParameters: params).toString();
      } else {
        redirectLocation = guard.redirectPath;
      }
    }
    return RouteGuardEvaluationResult(
      decision: decision,
      targetPath: targetPath,
      redirectLocation: redirectLocation,
      triggeredGuardId: guard.id,
      reason: reason,
    );
  }

  static String _normalizePath(String raw) {
    final uri = Uri.tryParse(raw.trim());
    final path = uri?.path ?? raw.trim();
    if (path.isEmpty) return '/';
    return path;
  }
}
