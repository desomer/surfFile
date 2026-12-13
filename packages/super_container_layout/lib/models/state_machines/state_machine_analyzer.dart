/// Analyseur statique de cohérence architecturale des machines à états
/// ([StateMachineAnalyzer]).
///
/// Vérifie les invariants structurels (cibles existantes, gardes et acteurs
/// déclarés, états atteignables) et détecte les anti-patterns front-end tels
/// que les états transitoires non bornés (risque d'écran figé indéfiniment) ou
/// les culs-de-sac non finaux.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../editor_page_config.dart';
import 'state_machine_models.dart';

/// Niveau de sévérité d'un diagnostic d'analyse statique.
enum StateMachineDiagnosticSeverity {
  /// Erreur bloquante empêchant une exécution fiable.
  error('Erreur'),

  /// Avertissement d'architecture (ex. état transitoire sans timeout).
  warning('Avertissement'),

  /// Conseil d'amélioration.
  info('Info');

  /// Construit une sévérité.
  const StateMachineDiagnosticSeverity(this.label);

  /// Libellé français.
  final String label;
}

/// Diagnostic individuel produit par [StateMachineAnalyzer].
@immutable
class StateMachineDiagnostic {
  /// Crée un diagnostic.
  const StateMachineDiagnostic({
    required this.code,
    required this.severity,
    required this.machineId,
    required this.message,
    this.stateId,
    this.event,
    this.suggestion,
  });

  /// Code technique stable (ex. `UNBOUNDED_TRANSIENT_STATE`).
  final String code;

  /// Sévérité du diagnostic.
  final StateMachineDiagnosticSeverity severity;

  /// Identifiant de la machine concernée (ou `routeGuards`).
  final String machineId;

  /// État concerné si applicable.
  final String? stateId;

  /// Événement ou transition concernée si applicable.
  final String? event;

  /// Message explicatif en français.
  final String message;

  /// Suggestion de correction actionnable.
  final String? suggestion;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateMachineDiagnostic &&
          other.code == code &&
          other.severity == severity &&
          other.machineId == machineId &&
          other.stateId == stateId &&
          other.event == event &&
          other.message == message &&
          other.suggestion == suggestion;

  @override
  int get hashCode => Object.hash(
    code,
    severity,
    machineId,
    stateId,
    event,
    message,
    suggestion,
  );
}

/// Analyseur statique des machines à états et des gardes de route.
abstract final class StateMachineAnalyzer {
  /// Analyse une machine à états unique et retourne tous les diagnostics.
  static List<StateMachineDiagnostic> analyzeMachine(
    StateMachineConfig machine,
  ) {
    final issues = <StateMachineDiagnostic>[];
    final allPaths = machine.collectStatePaths();

    if (machine.states.isEmpty) {
      issues.add(
        StateMachineDiagnostic(
          code: 'EMPTY_STATES',
          severity: StateMachineDiagnosticSeverity.error,
          machineId: machine.id,
          message: 'La machine "${machine.id}" ne contient aucun état.',
          suggestion: 'Ajoutez au moins un état initial.',
        ),
      );
      return issues;
    }

    if (machine.type != StateNodeType.parallel &&
        (machine.initial == null || !machine.states.containsKey(machine.initial))) {
      issues.add(
        StateMachineDiagnostic(
          code: 'INVALID_INITIAL_STATE',
          severity: StateMachineDiagnosticSeverity.error,
          machineId: machine.id,
          message:
              'L’état initial "${machine.initial ?? ''}" est absent de la machine.',
          suggestion: 'Sélectionnez un état racine existant comme état initial.',
        ),
      );
    }

    // Parcours des transitions pour vérifier cibles, gardes, acteurs et collecter le graphe d'atteignabilité.
    final adjacency = <String, Set<String>>{};

    void checkTransition(
      String fromPath,
      String eventLabel,
      StateTransitionConfig transition,
    ) {
      if (transition.target != null) {
        final resolved = _resolveTargetPath(
          fromPath,
          transition.target!,
          allPaths,
        );
        if (resolved == null) {
          issues.add(
            StateMachineDiagnostic(
              code: 'UNKNOWN_TARGET',
              severity: StateMachineDiagnosticSeverity.error,
              machineId: machine.id,
              stateId: fromPath,
              event: eventLabel,
              message:
                  'La transition "$eventLabel" depuis "$fromPath" pointe vers un état inconnu "${transition.target}".',
              suggestion: 'Sélectionnez un état cible existant.',
            ),
          );
        } else {
          adjacency.putIfAbsent(fromPath, () => <String>{}).add(resolved);
        }
      }
      if (transition.guard != null &&
          !machine.guards.containsKey(transition.guard) &&
          !_looksLikeInlineExpression(transition.guard!)) {
        issues.add(
          StateMachineDiagnostic(
            code: 'UNKNOWN_GUARD',
            severity: StateMachineDiagnosticSeverity.warning,
            machineId: machine.id,
            stateId: fromPath,
            event: eventLabel,
            message:
                'La garde "${transition.guard}" sur "$fromPath -> $eventLabel" n’est pas déclarée dans le registre des gardes.',
            suggestion:
                'Déclarez "${transition.guard}" dans les gardes de la machine ou saisissez une expression (ex. context.attempts < 3).',
          ),
        );
      }
    }

    void visitNode(String path, StateNodeConfig node) {
      if (node.type == StateNodeType.compound && node.states.isNotEmpty) {
        if (node.initial == null || !node.states.containsKey(node.initial)) {
          issues.add(
            StateMachineDiagnostic(
              code: 'MISSING_COMPOUND_INITIAL',
              severity: StateMachineDiagnosticSeverity.error,
              machineId: machine.id,
              stateId: path,
              message:
                  'L’état composite "$path" ne déclare pas de sous-état initial valide.',
            ),
          );
        } else {
          adjacency
              .putIfAbsent(path, () => <String>{})
              .add('$path.${node.initial}');
        }
      }

      if (node.type == StateNodeType.parallel) {
        for (final childKey in node.states.keys) {
          adjacency.putIfAbsent(path, () => <String>{}).add('$path.$childKey');
        }
      }

      for (final entry in node.on.entries) {
        for (final t in entry.value) {
          checkTransition(path, entry.key, t);
        }
      }
      for (final t in node.always) {
        checkTransition(path, 'always', t);
      }
      for (final entry in node.after.entries) {
        for (final t in entry.value) {
          checkTransition(path, 'after(${entry.key}ms)', t);
        }
      }
      for (final inv in node.invoke) {
        if (!machine.actors.containsKey(inv.src)) {
          issues.add(
            StateMachineDiagnostic(
              code: 'UNKNOWN_ACTOR',
              severity: StateMachineDiagnosticSeverity.warning,
              machineId: machine.id,
              stateId: path,
              message:
                  'L’acteur "${inv.src}" invoqué par "$path" n’est pas déclaré dans les acteurs de la machine.',
              suggestion:
                  'Déclarez l’acteur "${inv.src}" pour le simuler et l’exécuter au runtime.',
            ),
          );
        }
        for (final t in inv.onDone) {
          checkTransition(path, 'invoke(${inv.src}).onDone', t);
        }
        for (final t in inv.onError) {
          checkTransition(path, 'invoke(${inv.src}).onError', t);
        }
      }

      // Anti-pattern clé : état transitoire non borné dans le temps.
      if (node.kind == StateSemanticKind.transient) {
        final hasTimeout = node.after.isNotEmpty;
        final hasCancel = node.on.keys.any(
          (k) =>
              k.toUpperCase().contains('CANCEL') ||
              k.toUpperCase().contains('ABORT') ||
              k.toUpperCase().contains('TIMEOUT'),
        );
        final hasAsyncExit = node.invoke.any(
          (inv) => inv.onDone.isNotEmpty && inv.onError.isNotEmpty,
        );
        if (!hasTimeout && !hasAsyncExit && node.always.isEmpty) {
          issues.add(
            StateMachineDiagnostic(
              code: 'UNBOUNDED_TRANSIENT_STATE',
              severity: StateMachineDiagnosticSeverity.warning,
              machineId: machine.id,
              stateId: path,
              message:
                  'L’état transitoire "$path" n’a ni délai d’expiration (after) ni issue complète (onDone + onError) : risque d’écran bloqué indéfiniment.',
              suggestion:
                  'Ajoutez un timeout `after` (ex. 10000 ms) vers un état d’erreur/timeout et/ou une transition d’annulation.',
            ),
          );
        } else if (!hasTimeout && !hasCancel && node.always.isEmpty) {
          issues.add(
            StateMachineDiagnostic(
              code: 'TRANSIENT_WITHOUT_TIMEOUT',
              severity: StateMachineDiagnosticSeverity.info,
              machineId: machine.id,
              stateId: path,
              message:
                  'L’état transitoire "$path" ne définit pas de timeout explicite (after) ni d’événement CANCEL.',
              suggestion:
                  'Ajoutez un garde-fou `after` pour garantir une sortie bornée en cas de panne réseau.',
            ),
          );
        }
      }

      // Cul-de-sac : état atomique non final sans aucune transition sortante.
      final hasOutgoing =
          node.on.isNotEmpty ||
          node.always.isNotEmpty ||
          node.after.isNotEmpty ||
          node.invoke.any(
            (inv) => inv.onDone.isNotEmpty || inv.onError.isNotEmpty,
          );
      if (node.type == StateNodeType.atomic && !hasOutgoing) {
        issues.add(
          StateMachineDiagnostic(
            code: 'DEAD_END_STATE',
            severity: StateMachineDiagnosticSeverity.info,
            machineId: machine.id,
            stateId: path,
            message:
                'L’état non final "$path" n’a aucune transition sortante.',
            suggestion:
                'Marquez-le comme état `final` ou ajoutez une transition de sortie/retour.',
          ),
        );
      }

      for (final child in node.states.entries) {
        visitNode('$path.${child.key}', child.value);
      }
    }

    for (final entry in machine.states.entries) {
      visitNode(entry.key, entry.value);
    }

    // Atteignabilité depuis l'état initial (ou toutes les régions si parallèle).
    final reachable = <String>{};
    final queue = <String>[];
    if (machine.type == StateNodeType.parallel) {
      queue.addAll(machine.states.keys);
    } else if (machine.initial != null &&
        machine.states.containsKey(machine.initial)) {
      queue.add(machine.initial!);
    }
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      if (!reachable.add(current)) continue;
      final targets = adjacency[current];
      if (targets != null) {
        for (final target in targets) {
          if (!reachable.contains(target)) {
            queue.add(target);
          }
        }
      }
    }

    for (final rootStateId in machine.states.keys) {
      if (!reachable.contains(rootStateId)) {
        issues.add(
          StateMachineDiagnostic(
            code: 'UNREACHABLE_STATE',
            severity: StateMachineDiagnosticSeverity.warning,
            machineId: machine.id,
            stateId: rootStateId,
            message:
                'L’état "$rootStateId" n’est atteignable depuis l’état initial "${machine.initial ?? ''}".',
            suggestion:
                'Reliez cet état par une transition ou supprimez-le s’il est obsolète.',
          ),
        );
      }
    }

    return issues;
  }

  /// Analyse l'ensemble du catalogue (toutes les machines + cohérence des gardes de route).
  static List<StateMachineDiagnostic> analyzeCatalog(
    AppStateMachineCatalog catalog, {
    EditorPageCatalog? pageCatalog,
  }) {
    final issues = <StateMachineDiagnostic>[
      for (final machine in catalog.machines.values)
        ...analyzeMachine(machine),
    ];

    final knownPaths = <String>{
      '/',
      if (pageCatalog != null) ...pageCatalog.pages.map((p) => p.path),
    };

    for (final guard in catalog.routeGuards) {
      final machine = catalog.machines[guard.machineId];
      if (machine == null) {
        issues.add(
          StateMachineDiagnostic(
            code: 'GUARD_UNKNOWN_MACHINE',
            severity: StateMachineDiagnosticSeverity.error,
            machineId: guard.machineId,
            message:
                'La garde "${guard.name}" (${guard.routePattern}) référence une machine introuvable "${guard.machineId}".',
            suggestion: 'Associez une machine existante à cette garde.',
          ),
        );
        continue;
      }

      final statePaths = machine.collectStatePaths();
      for (final state in <String>[
        ...guard.allowStates,
        ...guard.denyStates,
        ...guard.redirectStates,
      ]) {
        if (!statePaths.contains(state)) {
          issues.add(
            StateMachineDiagnostic(
              code: 'GUARD_UNKNOWN_STATE',
              severity: StateMachineDiagnosticSeverity.warning,
              machineId: machine.id,
              stateId: state,
              message:
                  'La garde "${guard.name}" référence un état inexistant "$state" dans "${machine.id}".',
            ),
          );
        }
      }

      if ((guard.redirectStates.isNotEmpty ||
              guard.fallbackDecision == RouteGuardDecision.redirect) &&
          (guard.redirectPath == null || guard.redirectPath!.isEmpty)) {
        issues.add(
          StateMachineDiagnostic(
            code: 'GUARD_MISSING_REDIRECT_PATH',
            severity: StateMachineDiagnosticSeverity.error,
            machineId: machine.id,
            message:
                'La garde "${guard.name}" utilise une décision de redirection sans route cible (`redirectPath`).',
            suggestion: 'Renseignez une route de redirection (ex. /login).',
          ),
        );
      }

      if (pageCatalog != null &&
          !guard.routePattern.contains('*') &&
          !knownPaths.contains(guard.routePattern)) {
        issues.add(
          StateMachineDiagnostic(
            code: 'GUARD_UNKNOWN_ROUTE',
            severity: StateMachineDiagnosticSeverity.info,
            machineId: machine.id,
            message:
                'La route "${guard.routePattern}" de la garde "${guard.name}" n’existe pas encore dans le catalogue de pages.',
          ),
        );
      }
    }

    return issues;
  }

  static String? _resolveTargetPath(
    String fromPath,
    String rawTarget,
    Set<String> allPaths,
  ) {
    final cleaned = rawTarget.startsWith('#')
        ? rawTarget.substring(1)
        : rawTarget;
    if (allPaths.contains(cleaned)) return cleaned;
    final dotIndex = fromPath.lastIndexOf('.');
    if (dotIndex > 0) {
      final sibling = '${fromPath.substring(0, dotIndex)}.$cleaned';
      if (allPaths.contains(sibling)) return sibling;
    }
    final child = '$fromPath.$cleaned';
    if (allPaths.contains(child)) return child;
    return null;
  }

  static bool _looksLikeInlineExpression(String guard) =>
      guard.contains(' ') ||
      guard.contains('==') ||
      guard.contains('!=') ||
      guard.contains('<') ||
      guard.contains('>') ||
      guard.contains('&&') ||
      guard.contains('||') ||
      guard.startsWith('context.') ||
      guard.startsWith('event.') ||
      guard.startsWith('!');
}
