/// Interpréteur Statechart XState v5 pur et testable ([StateMachineInterpreter]).
///
/// Exécute une [StateMachineConfig] en garantissant :
/// - l'invariant strict d'état unique par région (les événements non prévus dans
///   l'état actif sont ignorés, éliminant les doubles soumissions) ;
/// - la gestion des états atomiques, composites (`compound`), parallèles
///   (`parallel`) et finaux (`final`) ;
/// - la planification et l'annulation automatique des timers `after` à la sortie
///   d'un état ;
/// - la gestion des acteurs asynchrones `invoke` avec jeton de génération
///   (*stale token*) afin qu'une réponse tardive après sortie ou annulation soit
///   systématiquement ignorée ;
/// - un mode simulation permettant de déclencher manuellement `onDone`, `onError`
///   ou l'expiration d'un timer `after`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show ChangeNotifier, immutable, listEquals, setEquals;

import '../../models/state_machines/state_machine_models.dart';

/// Signature d'évaluation personnalisée d'une garde.
typedef StateGuardEvaluatorCallback =
    bool Function(
      String guardRef,
      StateGuardDefinition? definition,
      Map<String, Object?> context,
      StateMachineEvent event,
    );

/// Signature d'exécution d'une action hors `assign` (navigation, UI, bus, JS…).
typedef StateActionExecutorCallback =
    void Function(
      StateActionConfig action,
      Map<String, Object?> context,
      StateMachineEvent event,
    );

/// Signature d'exécution d'un acteur asynchrone (`invoke`).
typedef StateActorRunnerCallback =
    Future<Map<String, Object?>> Function(
      StateInvokeConfig invoke,
      StateActorDefinition? definition,
      Map<String, Object?> context,
      StateMachineEvent triggerEvent,
    );

/// Événement envoyé à un [StateMachineInterpreter].
@immutable
class StateMachineEvent {
  /// Crée un événement typé avec payload et origine optionnels.
  StateMachineEvent(
    String type, {
    Map<String, Object?> payload = const <String, Object?>{},
    this.origin,
  }) : type = type.trim(),
       payload = Map<String, Object?>.unmodifiable(payload);

  /// Nom de l'événement (ex. `SUBMIT_LOGIN`, `CANCEL_TRANSITION`).
  final String type;

  /// Données associées à l'événement.
  final Map<String, Object?> payload;

  /// Action ou source à l'origine de cet événement (ex. `Composant "btn" (onTap → sendStateEvent)`).
  final String? origin;

  @override
  String toString() => payload.isEmpty ? type : '$type($payload)';
}

/// Information sur un timer `after` actuellement armé.
@immutable
class ActiveTimerInfo {
  /// Crée une fiche de timer actif.
  const ActiveTimerInfo({
    required this.statePath,
    required this.delayMs,
    required this.startedAt,
  });

  /// Chemin de l'état propriétaire du timer.
  final String statePath;

  /// Durée configurée en millisecondes.
  final int delayMs;

  /// Horodatage de démarrage.
  final DateTime startedAt;
}

/// Information sur une invocation asynchrone (`invoke`) en cours.
@immutable
class ActiveInvocationInfo {
  /// Crée une fiche d'invocation active.
  const ActiveInvocationInfo({
    required this.token,
    required this.statePath,
    required this.invokeId,
    required this.src,
    required this.startedAt,
  });

  /// Jeton monotone garantissant l'invalidation des réponses tardives.
  final int token;

  /// Chemin de l'état propriétaire de l'invocation.
  final String statePath;

  /// Identifiant local de l'invocation.
  final String invokeId;

  /// Nom de l'acteur invoqué.
  final String src;

  /// Horodatage de démarrage.
  final DateTime startedAt;
}

/// Entrée du journal des transitions exécutées par l'interpréteur.
@immutable
class StateTransitionRecord {
  /// Crée un enregistrement de transition.
  const StateTransitionRecord({
    required this.timestamp,
    required this.eventType,
    required this.fromStates,
    required this.toStates,
    required this.accepted,
    this.guard,
    this.origin,
    this.note,
  });

  /// Horodatage de l'événement.
  final DateTime timestamp;

  /// Nom de l'événement (ou `after(...)`, `always`, `done.invoke...`).
  final String eventType;

  /// États actifs avant l'événement.
  final Set<String> fromStates;

  /// États actifs après l'événement.
  final Set<String> toStates;

  /// `true` si une transition a été franchie, `false` si l'événement a été ignoré.
  final bool accepted;

  /// Garde évaluée si présente.
  final String? guard;

  /// Action ou source ayant déclenché cet événement / changement d'état.
  final String? origin;

  /// Information complémentaire (ex. « Événement ignoré » ou « Réponse tardive ignorée »).
  final String? note;
}

/// Instantané immuable de l'état courant d'une machine à états.
@immutable
class StateMachineSnapshot {
  /// Crée un instantané.
  StateMachineSnapshot({
    required this.machineId,
    required Set<String> activeStates,
    required Map<String, Object?> context,
    required Set<String> tags,
    required this.isTransient,
    required this.isFinal,
    required List<ActiveTimerInfo> activeTimers,
    required List<ActiveInvocationInfo> activeInvocations,
    required List<StateTransitionRecord> history,
    this.blockingMessage,
    this.cancellable = false,
  }) : activeStates = Set<String>.unmodifiable(activeStates),
       context = Map<String, Object?>.unmodifiable(context),
       tags = Set<String>.unmodifiable(tags),
       activeTimers = List<ActiveTimerInfo>.unmodifiable(activeTimers),
       activeInvocations = List<ActiveInvocationInfo>.unmodifiable(
         activeInvocations,
       ),
       history = List<StateTransitionRecord>.unmodifiable(history);

  /// Identifiant de la machine.
  final String machineId;

  /// Ensemble des chemins d'états actifs (racines et descendants actifs).
  final Set<String> activeStates;

  /// Copie immuable du `context` courant.
  final Map<String, Object?> context;

  /// Ensemble des `tags` agrégés des états actifs.
  final Set<String> tags;

  /// `true` si au moins un état actif est de nature [StateSemanticKind.transient].
  final bool isTransient;

  /// `true` si tous les états feuilles actifs sont de type [StateNodeType.finalNode].
  final bool isFinal;

  /// Timers `after` actuellement armés.
  final List<ActiveTimerInfo> activeTimers;

  /// Invocations asynchrones actuellement en vol.
  final List<ActiveInvocationInfo> activeInvocations;

  /// Historique borné des transitions récentes.
  final List<StateTransitionRecord> history;

  /// Message d'attente de l'état transitoire actif, si défini.
  final String? blockingMessage;

  /// Indique si l'état actif autorise l'annulation.
  final bool cancellable;

  /// Vérifie si la machine se trouve actuellement dans [statePath] (exact ou ancêtre).
  bool matches(String statePath) {
    final clean = statePath.trim();
    if (clean.isEmpty) return false;
    return activeStates.contains(clean);
  }

  /// Vérifie si un état actif porte l'étiquette [tag].
  bool hasTag(String tag) => tags.contains(tag.trim());

  /// Retourne les feuilles actives (les chemins les plus spécifiques).
  Set<String> get leafStates => <String>{
    for (final state in activeStates)
      if (!activeStates.any(
        (other) => other != state && other.startsWith('$state.'),
      ))
        state,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateMachineSnapshot &&
          other.machineId == machineId &&
          setEquals(other.activeStates, activeStates) &&
          setEquals(other.tags, tags) &&
          other.isTransient == isTransient &&
          other.isFinal == isFinal &&
          other.blockingMessage == blockingMessage &&
          other.cancellable == cancellable &&
          listEquals(other.activeTimers, activeTimers) &&
          listEquals(other.activeInvocations, activeInvocations) &&
          other.history.length == history.length;

  @override
  int get hashCode => Object.hash(
    machineId,
    Object.hashAllUnordered(activeStates),
    Object.hashAllUnordered(tags),
    isTransient,
    isFinal,
    blockingMessage,
    cancellable,
    history.length,
  );
}

class _ActiveTimerEntry {
  _ActiveTimerEntry({
    required this.info,
    required this.timer,
    required this.transitions,
  });

  final ActiveTimerInfo info;
  final Timer? timer;
  final List<StateTransitionConfig> transitions;
}

class _ActiveInvokeEntry {
  _ActiveInvokeEntry({
    required this.info,
    required this.config,
  });

  final ActiveInvocationInfo info;
  final StateInvokeConfig config;
  Timer? timer;
}

/// Interpréteur d'exécution d'une [StateMachineConfig].
class StateMachineInterpreter extends ChangeNotifier {
  /// Crée un interpréteur pour [config].
  ///
  /// En [manualAsyncMode] (`true` dans le simulateur), les acteurs `invoke` et
  /// les timers `after` peuvent être pilotés manuellement (ou déclenchés automatiquement
  /// selon [autoStartTimers]).
  StateMachineInterpreter(
    this.config, {
    this.guardEvaluator,
    this.actionExecutor,
    this.actorRunner,
    this.manualAsyncMode = false,
    this.autoStartTimers = true,
    this.maxHistoryEntries = 100,
    bool autoStart = true,
  }) : _context = Map<String, Object?>.of(config.context) {
    if (autoStart) {
      start();
    }
  }

  /// Nombre maximal de transitions `always` enchaînées par pas (garde anti-boucle).
  static const int maxAlwaysSteps = 16;

  /// Configuration immuable exécutée.
  final StateMachineConfig config;

  /// Évaluateur externe optionnel de gardes (repository, composant, JS).
  final StateGuardEvaluatorCallback? guardEvaluator;

  /// Exécuteur externe optionnel d'actions hors `assign`.
  final StateActionExecutorCallback? actionExecutor;

  /// Exécuteur externe optionnel d'acteurs asynchrones (`invoke`).
  final StateActorRunnerCallback? actorRunner;

  /// Lorsque `true` (simulateur), les `invoke` restent en attente jusqu'à
  /// appel explicite de [resolveInvocation] / [rejectInvocation].
  final bool manualAsyncMode;

  /// Contrôle si les timers `after` démarrent réellement en arrière-plan.
  final bool autoStartTimers;

  /// Taille maximale de l'historique conservé.
  final int maxHistoryEntries;

  final Set<String> _activeStates = <String>{};
  final Map<String, Object?> _context;
  final List<_ActiveTimerEntry> _activeTimers = <_ActiveTimerEntry>[];
  final List<_ActiveInvokeEntry> _activeInvocations = <_ActiveInvokeEntry>[];
  final List<StateTransitionRecord> _history = <StateTransitionRecord>[];

  int _nextToken = 1;
  bool _started = false;
  bool _disposed = false;
  late StateMachineSnapshot _snapshot = _buildSnapshot();

  /// Instantané courant de la machine.
  StateMachineSnapshot get snapshot => _snapshot;

  /// Indique si la machine a été démarrée.
  bool get isStarted => _started;

  /// Liste les noms d'événements déclarés sur les états actuellement actifs.
  List<String> get availableEvents {
    final events = <String>{};
    for (final path in _activeStates) {
      final node = _nodeAt(path);
      if (node != null) {
        events.addAll(node.on.keys);
      }
    }
    final sorted = events.toList()..sort();
    return sorted;
  }

  /// Démarre la machine à partir de son état initial (ou de toutes ses régions parallèles).
  void start() {
    if (_disposed || _started) return;
    _started = true;
    final initEvent = StateMachineEvent('xstate.init');
    if (config.type == StateNodeType.parallel) {
      for (final regionId in config.states.keys) {
        _enterState(regionId, initEvent);
      }
    } else if (config.initial != null &&
        config.states.containsKey(config.initial)) {
      _enterState(config.initial!, initEvent);
    }
    _evaluateAlwaysTransitions(initEvent);
    _commitSnapshot();
  }

  /// Réinitialise complètement la machine à son état initial et à son `context` d'origine.
  void reset() {
    if (_disposed) return;
    _cancelAllTimers();
    _activeInvocations.clear();
    _activeStates.clear();
    _context
      ..clear()
      ..addAll(config.context);
    _history.clear();
    _started = false;
    start();
  }

  /// Efface le journal des transitions sans modifier l'état courant ni le contexte.
  void clearHistory() {
    if (_disposed || _history.isEmpty) return;
    _history.clear();
    _commitSnapshot();
  }

  /// Envoie un événement à la machine et retourne `true` si une transition a été franchie.
  bool send(
    String eventType, {
    Map<String, Object?> payload = const <String, Object?>{},
    String? origin,
  }) {
    if (_disposed || !_started) return false;
    final event = StateMachineEvent(
      eventType,
      payload: payload,
      origin: origin,
    );
    if (event.type.isEmpty) return false;

    final before = Set<String>.of(_activeStates);

    // Recherche la transition correspondante en partant des états feuilles vers leurs ancêtres.
    final orderedStates = _activeStates.toList()
      ..sort((a, b) => b.split('.').length.compareTo(a.split('.').length));

    for (final statePath in orderedStates) {
      final node = _nodeAt(statePath);
      if (node == null) continue;
      final candidates = node.on[event.type];
      if (candidates == null || candidates.isEmpty) continue;

      final selected = _pickTransition(candidates, event);
      if (selected != null) {
        _applyTransition(
          fromStatePath: statePath,
          transition: selected,
          event: event,
          eventLabel: event.type,
          beforeStates: before,
        );
        return true;
      }
    }

    // Événement non prévu ou garde refusée : ignoré sans casser l'état courant.
    _recordHistory(
      StateTransitionRecord(
        timestamp: DateTime.now(),
        eventType: event.type,
        fromStates: before,
        toStates: Set<String>.of(_activeStates),
        accepted: false,
        origin: origin,
        note: 'Événement ignoré dans l’état actif.',
      ),
    );
    _commitSnapshot();
    return false;
  }

  /// Résout manuellement (mode simulation ou tests) une invocation active par [token] ou [invokeId].
  bool resolveInvocation({
    int? token,
    String? invokeId,
    Map<String, Object?> output = const <String, Object?>{},
    String? origin,
  }) {
    if (_disposed || !_started) return false;
    final entry = _findActiveInvocation(token: token, invokeId: invokeId);
    if (entry == null) return false;
    return _completeInvocation(
      entry.info.token,
      output: output,
      origin: origin,
    );
  }

  /// Rejette manuellement (mode simulation ou tests) une invocation active par [token] ou [invokeId].
  bool rejectInvocation({
    int? token,
    String? invokeId,
    String errorMessage = 'Erreur simulée',
    String? origin,
  }) {
    if (_disposed || !_started) return false;
    final entry = _findActiveInvocation(token: token, invokeId: invokeId);
    if (entry == null) return false;
    return _failInvocation(
      entry.info.token,
      errorMessage: errorMessage,
      origin: origin,
    );
  }

  /// Déclenche immédiatement un timer `after` actif (utile dans le simulateur et les tests).
  bool triggerTimerNow({String? statePath, int? delayMs, String? origin}) {
    if (_disposed || !_started) return false;
    _ActiveTimerEntry? target;
    for (final entry in _activeTimers) {
      final matchState = statePath == null || entry.info.statePath == statePath;
      final matchDelay = delayMs == null || entry.info.delayMs == delayMs;
      if (matchState && matchDelay) {
        target = entry;
        break;
      }
    }
    if (target == null) return false;
    return _fireTimer(target, origin: origin);
  }

  /// Met à jour manuellement une clé du `context` (utilitaire simulateur / coordinateur de gardes).
  void patchContext(Map<String, Object?> patch) {
    if (_disposed || patch.isEmpty) return;
    _context.addAll(patch);
    _commitSnapshot();
  }

  _ActiveInvokeEntry? _findActiveInvocation({int? token, String? invokeId}) {
    for (final entry in _activeInvocations) {
      if (token != null && entry.info.token == token) return entry;
      if (invokeId != null && entry.info.invokeId == invokeId) return entry;
    }
    return null;
  }

  bool _completeInvocation(
    int token, {
    required Map<String, Object?> output,
    String? origin,
  }) {
    if (_disposed) return false;
    final idx = _activeInvocations.indexWhere((e) => e.info.token == token);
    if (idx < 0) {
      // Stale token : l'état a déjà été quitté ou annulé -> ignorer la réponse tardive !
      _recordHistory(
        StateTransitionRecord(
          timestamp: DateTime.now(),
          eventType: 'done.invoke.#$token',
          fromStates: Set<String>.of(_activeStates),
          toStates: Set<String>.of(_activeStates),
          accepted: false,
          origin: origin ?? 'Acteur invoke (#$token)',
          note: 'Réponse asynchrone tardive ignorée (stale token #$token).',
        ),
      );
      _commitSnapshot();
      return false;
    }

    final entry = _activeInvocations.removeAt(idx);
    final event = StateMachineEvent(
      'done.invoke.${entry.info.invokeId}',
      payload: output,
      origin: origin ?? 'Acteur invoke "${entry.info.src}" (onDone)',
    );
    final before = Set<String>.of(_activeStates);
    final selected = _pickTransition(entry.config.onDone, event);
    if (selected != null) {
      _applyTransition(
        fromStatePath: entry.info.statePath,
        transition: selected,
        event: event,
        eventLabel: 'onDone(${entry.info.src})',
        beforeStates: before,
      );
      return true;
    }
    _commitSnapshot();
    return false;
  }

  bool _failInvocation(
    int token, {
    required String errorMessage,
    String? origin,
  }) {
    if (_disposed) return false;
    final idx = _activeInvocations.indexWhere((e) => e.info.token == token);
    if (idx < 0) {
      _recordHistory(
        StateTransitionRecord(
          timestamp: DateTime.now(),
          eventType: 'error.execution.#$token',
          fromStates: Set<String>.of(_activeStates),
          toStates: Set<String>.of(_activeStates),
          accepted: false,
          origin: origin ?? 'Acteur invoke (#$token)',
          note: 'Erreur asynchrone tardive ignorée (stale token #$token).',
        ),
      );
      _commitSnapshot();
      return false;
    }

    final entry = _activeInvocations.removeAt(idx);
    final event = StateMachineEvent(
      'error.execution.${entry.info.invokeId}',
      payload: <String, Object?>{'error': errorMessage},
      origin: origin ?? 'Acteur invoke "${entry.info.src}" (onError)',
    );
    final before = Set<String>.of(_activeStates);
    final selected = _pickTransition(entry.config.onError, event);
    if (selected != null) {
      _applyTransition(
        fromStatePath: entry.info.statePath,
        transition: selected,
        event: event,
        eventLabel: 'onError(${entry.info.src})',
        beforeStates: before,
      );
      return true;
    }
    _commitSnapshot();
    return false;
  }

  bool _fireTimer(_ActiveTimerEntry entry, {String? origin}) {
    if (_disposed) return false;
    if (!_activeTimers.contains(entry)) return false;
    entry.timer?.cancel();
    _activeTimers.remove(entry);

    final eventLabel = 'after(${entry.info.delayMs}ms)';
    final event = StateMachineEvent(
      'xstate.after.${entry.info.delayMs}.${entry.info.statePath}',
      origin:
          origin ?? 'Timer after(${entry.info.delayMs}ms) sur ${entry.info.statePath}',
    );
    final before = Set<String>.of(_activeStates);
    final selected = _pickTransition(entry.transitions, event);
    if (selected != null) {
      _applyTransition(
        fromStatePath: entry.info.statePath,
        transition: selected,
        event: event,
        eventLabel: eventLabel,
        beforeStates: before,
      );
      return true;
    }
    _commitSnapshot();
    return false;
  }

  void _applyTransition({
    required String fromStatePath,
    required StateTransitionConfig transition,
    required StateMachineEvent event,
    required String eventLabel,
    required Set<String> beforeStates,
  }) {
    final targetPath = transition.target == null
        ? null
        : _resolveTargetPath(fromStatePath, transition.target!);

    if (targetPath == null) {
      // Transition interne : exécute uniquement les actions sans sortir/entrer.
      _runActions(transition.actions, event);
    } else if (targetPath == fromStatePath && !transition.reenter) {
      _runActions(transition.actions, event);
    } else {
      final lca = _lowestCommonAncestor(fromStatePath, targetPath);
      final toExit = _statesToExit(fromStatePath, lca);
      for (final statePath in toExit) {
        _exitState(statePath, event);
      }
      _runActions(transition.actions, event);
      _enterPath(targetPath, lca: lca, event: event);
    }

    _recordHistory(
      StateTransitionRecord(
        timestamp: DateTime.now(),
        eventType: eventLabel,
        fromStates: beforeStates,
        toStates: Set<String>.of(_activeStates),
        accepted: true,
        guard: transition.guard,
        origin: event.origin,
      ),
    );

    _evaluateAlwaysTransitions(event);
    _commitSnapshot();
  }

  void _evaluateAlwaysTransitions(StateMachineEvent triggerEvent) {
    var steps = 0;
    while (steps < maxAlwaysSteps) {
      var transitioned = false;
      final ordered = _activeStates.toList()
        ..sort((a, b) => b.split('.').length.compareTo(a.split('.').length));

      for (final statePath in ordered) {
        final node = _nodeAt(statePath);
        if (node == null || node.always.isEmpty) continue;
        final selected = _pickTransition(node.always, triggerEvent);
        if (selected == null || selected.target == null) continue;

        final targetPath = _resolveTargetPath(statePath, selected.target!);
        if (targetPath == null) continue;
        final before = Set<String>.of(_activeStates);
        final lca = _lowestCommonAncestor(statePath, targetPath);
        for (final ex in _statesToExit(statePath, lca)) {
          _exitState(ex, triggerEvent);
        }
        _runActions(selected.actions, triggerEvent);
        _enterPath(targetPath, lca: lca, event: triggerEvent);
        _recordHistory(
          StateTransitionRecord(
            timestamp: DateTime.now(),
            eventType: 'always',
            fromStates: before,
            toStates: Set<String>.of(_activeStates),
            accepted: true,
            guard: selected.guard,
            origin: triggerEvent.origin != null
                ? 'Transition automatique always ← ${triggerEvent.origin}'
                : 'Transition automatique (always)',
          ),
        );
        transitioned = true;
        steps++;
        break;
      }

      if (!transitioned) break;
    }
  }

  void _enterPath(
    String targetPath, {
    required String? lca,
    required StateMachineEvent event,
  }) {
    final segments = targetPath.split('.');
    final startDepth = lca == null ? 0 : lca.split('.').length;
    var current = lca ?? '';
    for (var i = startDepth; i < segments.length; i++) {
      current = current.isEmpty ? segments[i] : '$current.${segments[i]}';
      if (!_activeStates.contains(current)) {
        _enterSingleNode(current, event, enterDescendants: i == segments.length - 1);
      }
    }
  }

  void _enterState(String statePath, StateMachineEvent event) {
    _enterSingleNode(statePath, event, enterDescendants: true);
  }

  void _enterSingleNode(
    String statePath,
    StateMachineEvent event, {
    required bool enterDescendants,
  }) {
    final node = _nodeAt(statePath);
    if (node == null) return;
    _activeStates.add(statePath);
    _runActions(node.entry, event);

    // Armer les timers `after`.
    for (final entry in node.after.entries) {
      final info = ActiveTimerInfo(
        statePath: statePath,
        delayMs: entry.key,
        startedAt: DateTime.now(),
      );
      late final _ActiveTimerEntry timerEntry;
      final timer = autoStartTimers
          ? Timer(Duration(milliseconds: entry.key), () => _fireTimer(timerEntry))
          : null;
      timerEntry = _ActiveTimerEntry(
        info: info,
        timer: timer,
        transitions: entry.value,
      );
      _activeTimers.add(timerEntry);
    }

    // Démarrer les acteurs `invoke`.
    for (final inv in node.invoke) {
      final token = _nextToken++;
      final info = ActiveInvocationInfo(
        token: token,
        statePath: statePath,
        invokeId: inv.id,
        src: inv.src,
        startedAt: DateTime.now(),
      );
      final entry = _ActiveInvokeEntry(info: info, config: inv);
      _activeInvocations.add(entry);
      if (!manualAsyncMode) {
        _launchActor(entry, event);
      }
    }

    if (!enterDescendants) return;

    if (node.type == StateNodeType.compound &&
        node.initial != null &&
        node.states.containsKey(node.initial)) {
      _enterState('$statePath.${node.initial}', event);
    } else if (node.type == StateNodeType.parallel) {
      for (final regionId in node.states.keys) {
        _enterState('$statePath.$regionId', event);
      }
    }
  }

  void _launchActor(
    _ActiveInvokeEntry entry,
    StateMachineEvent triggerEvent,
  ) {
    final token = entry.info.token;
    final inv = entry.config;
    final actorDef = config.actors[inv.src];
    if (actorRunner != null) {
      final future = actorRunner!(
        inv,
        actorDef,
        Map<String, Object?>.unmodifiable(_context),
        triggerEvent,
      );
      unawaited(
        future.then(
          (output) {
            _completeInvocation(token, output: output);
          },
          onError: (Object error, StackTrace _) {
            _failInvocation(token, errorMessage: error.toString());
          },
        ),
      );
      return;
    }

    if (actorDef != null && actorDef.kind == StateActorKind.delayMock) {
      entry.timer = Timer(Duration(milliseconds: actorDef.delayMs), () {
        if (actorDef.mockShouldFail) {
          _failInvocation(
            token,
            errorMessage: actorDef.mockErrorMessage.isNotEmpty
                ? actorDef.mockErrorMessage
                : 'Échec simulé de ${actorDef.id}',
          );
        } else {
          _completeInvocation(token, output: actorDef.mockOutput);
        }
      });
    }
  }

  void _exitState(String statePath, StateMachineEvent event) {
    final node = _nodeAt(statePath);
    if (node == null) return;

    // Annule immédiatement tous les timers `after` liés à cet état.
    final timersToCancel = _activeTimers
        .where((e) => e.info.statePath == statePath)
        .toList(growable: false);
    for (final entry in timersToCancel) {
      entry.timer?.cancel();
      _activeTimers.remove(entry);
    }

    // Annule et invalide immédiatement les invocations en cours.
    final invsToCancel = _activeInvocations
        .where((e) => e.info.statePath == statePath)
        .toList(growable: false);
    for (final entry in invsToCancel) {
      entry.timer?.cancel();
      _activeInvocations.remove(entry);
    }

    _runActions(node.exit, event);
    _activeStates.remove(statePath);
  }

  void _runActions(List<StateActionConfig> actions, StateMachineEvent event) {
    for (final action in actions) {
      if (action.type == StateActionKind.assign) {
        final values = action.params['values'];
        if (values is Map) {
          for (final entry in values.entries) {
            final key = entry.key.toString();
            _context[key] = _resolveAssignedValue(entry.value, event);
          }
        }
        continue;
      }
      actionExecutor?.call(
        action,
        Map<String, Object?>.unmodifiable(_context),
        event,
      );
    }
  }

  Object? _resolveAssignedValue(Object? rawValue, StateMachineEvent event) {
    if (rawValue is String) {
      final trimmed = rawValue.trim();
      if (trimmed.startsWith('event.')) {
        final path = trimmed.substring('event.'.length);
        return _readNestedPath(event.payload, path);
      }
      if (trimmed.startsWith('context.')) {
        final path = trimmed.substring('context.'.length);
        return _readNestedPath(_context, path);
      }
    }
    return rawValue;
  }

  StateTransitionConfig? _pickTransition(
    List<StateTransitionConfig> candidates,
    StateMachineEvent event,
  ) {
    for (final candidate in candidates) {
      if (candidate.guard == null) return candidate;
      if (_evaluateGuard(candidate.guard!, event)) return candidate;
    }
    return null;
  }

  bool _evaluateGuard(String guardRef, StateMachineEvent event) {
    final def = config.guards[guardRef];
    if (guardEvaluator != null) {
      return guardEvaluator!(
        guardRef,
        def,
        Map<String, Object?>.unmodifiable(_context),
        event,
      );
    }
    final expr = (def != null && def.expression.isNotEmpty)
        ? def.expression
        : guardRef;
    return evaluateGuardExpression(expr, _context, event);
  }

  /// Évalue une expression de garde simple sur `context` et `event`
  /// (`==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`, accès pointé).
  static bool evaluateGuardExpression(
    String expression,
    Map<String, Object?> context,
    StateMachineEvent event,
  ) {
    final expr = expression.trim();
    if (expr.isEmpty) return true;
    if (expr == 'true') return true;
    if (expr == 'false') return false;

    if (expr.contains('||')) {
      return expr
          .split('||')
          .any((part) => evaluateGuardExpression(part, context, event));
    }
    if (expr.contains('&&')) {
      return expr
          .split('&&')
          .every((part) => evaluateGuardExpression(part, context, event));
    }
    if (expr.startsWith('!')) {
      return !evaluateGuardExpression(expr.substring(1), context, event);
    }

    for (final op in const <String>['===', '!==', '==', '!=', '<=', '>=', '<', '>']) {
      final idx = expr.indexOf(op);
      if (idx <= 0) continue;
      final leftRaw = expr.substring(0, idx).trim();
      final rightRaw = expr.substring(idx + op.length).trim();
      final left = _resolveOperand(leftRaw, context, event);
      final right = _resolveOperand(rightRaw, context, event);
      return switch (op) {
        '===' || '==' => left == right || '$left' == '$right',
        '!==' || '!=' => left != right && '$left' != '$right',
        '<' => _compareNum(left, right, (a, b) => a < b),
        '<=' => _compareNum(left, right, (a, b) => a <= b),
        '>' => _compareNum(left, right, (a, b) => a > b),
        '>=' => _compareNum(left, right, (a, b) => a >= b),
        _ => false,
      };
    }

    final val = _resolveOperand(expr, context, event);
    if (val is bool) return val;
    if (val is num) return val != 0;
    if (val is String) return val.isNotEmpty && val.toLowerCase() != 'false';
    return val != null;
  }

  static bool _compareNum(
    Object? left,
    Object? right,
    bool Function(num, num) compare,
  ) {
    final l = left is num ? left : num.tryParse(left?.toString() ?? '');
    final r = right is num ? right : num.tryParse(right?.toString() ?? '');
    if (l == null || r == null) return false;
    return compare(l, r);
  }

  static Object? _resolveOperand(
    String raw,
    Map<String, Object?> context,
    StateMachineEvent event,
  ) {
    final trimmed = raw.trim();
    if (trimmed == 'true') return true;
    if (trimmed == 'false') return false;
    if (trimmed == 'null') return null;
    if ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
        (trimmed.startsWith("'") && trimmed.endsWith("'"))) {
      return trimmed.substring(1, trimmed.length - 1);
    }
    final number = num.tryParse(trimmed);
    if (number != null) return number;
    if (trimmed.startsWith('context.')) {
      return _readNestedPath(context, trimmed.substring('context.'.length));
    }
    if (trimmed.startsWith('event.')) {
      return _readNestedPath(event.payload, trimmed.substring('event.'.length));
    }
    if (context.containsKey(trimmed)) return context[trimmed];
    return trimmed;
  }

  static Object? _readNestedPath(Map<String, Object?> root, String path) {
    Object? current = root;
    for (final segment in path.split('.')) {
      if (current is Map && current.containsKey(segment)) {
        current = current[segment];
      } else {
        return null;
      }
    }
    return current;
  }

  StateNodeConfig? _nodeAt(String path) {
    final segments = path.split('.');
    var map = config.states;
    StateNodeConfig? current;
    for (final seg in segments) {
      current = map[seg];
      if (current == null) return null;
      map = current.states;
    }
    return current;
  }

  String? _resolveTargetPath(String fromPath, String rawTarget) {
    final cleaned = rawTarget.startsWith('#')
        ? rawTarget.substring(1)
        : rawTarget;
    if (_nodeAt(cleaned) != null) return cleaned;
    final dotIndex = fromPath.lastIndexOf('.');
    if (dotIndex > 0) {
      final sibling = '${fromPath.substring(0, dotIndex)}.$cleaned';
      if (_nodeAt(sibling) != null) return sibling;
    }
    final child = '$fromPath.$cleaned';
    if (_nodeAt(child) != null) return child;
    return null;
  }

  String? _lowestCommonAncestor(String a, String b) {
    final segA = a.split('.');
    final segB = b.split('.');
    final common = <String>[];
    final len = segA.length < segB.length ? segA.length : segB.length;
    for (var i = 0; i < len - 1; i++) {
      if (segA[i] == segB[i]) {
        common.add(segA[i]);
      } else {
        break;
      }
    }
    return common.isEmpty ? null : common.join('.');
  }

  List<String> _statesToExit(String fromPath, String? lca) {
    final exited = <String>[];
    final prefix = lca == null ? null : '$lca.';
    for (final state in _activeStates) {
      final isUnderLca = lca == null || state.startsWith(prefix!);
      final sameBranch = lca == null
          ? (config.type != StateNodeType.parallel ||
                state.split('.').first == fromPath.split('.').first)
          : isUnderLca;
      if (sameBranch) {
        exited.add(state);
      }
    }
    // Sortie des feuilles vers les ancêtres (ordre SCXML standard).
    exited.sort((a, b) => b.split('.').length.compareTo(a.split('.').length));
    return exited;
  }

  void _recordHistory(StateTransitionRecord record) {
    _history.add(record);
    if (_history.length > maxHistoryEntries) {
      _history.removeRange(0, _history.length - maxHistoryEntries);
    }
  }

  StateMachineSnapshot _buildSnapshot() {
    final tags = <String>{};
    var isTransient = false;
    String? blockingMessage;
    var cancellable = false;

    for (final statePath in _activeStates) {
      final node = _nodeAt(statePath);
      if (node == null) continue;
      tags.addAll(node.tags);
      if (node.kind == StateSemanticKind.transient ||
          node.kind == StateSemanticKind.confirming) {
        isTransient = true;
        blockingMessage ??= node.blockingMessage;
        if (node.cancellable) cancellable = true;
      }
    }

    final leaves = <String>[
      for (final state in _activeStates)
        if (!_activeStates.any(
          (other) => other != state && other.startsWith('$state.'),
        ))
          state,
    ];
    final isFinal =
        leaves.isNotEmpty &&
        leaves.every((path) => _nodeAt(path)?.type == StateNodeType.finalNode);

    return StateMachineSnapshot(
      machineId: config.id,
      activeStates: _activeStates,
      context: _context,
      tags: tags,
      isTransient: isTransient,
      isFinal: isFinal,
      activeTimers: <ActiveTimerInfo>[
        for (final entry in _activeTimers) entry.info,
      ],
      activeInvocations: <ActiveInvocationInfo>[
        for (final entry in _activeInvocations) entry.info,
      ],
      history: _history,
      blockingMessage: blockingMessage,
      cancellable: cancellable,
    );
  }

  void _commitSnapshot() {
    _snapshot = _buildSnapshot();
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _cancelAllTimers() {
    for (final entry in _activeTimers) {
      entry.timer?.cancel();
    }
    _activeTimers.clear();
    for (final entry in _activeInvocations) {
      entry.timer?.cancel();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelAllTimers();
    _activeInvocations.clear();
    super.dispose();
  }
}
