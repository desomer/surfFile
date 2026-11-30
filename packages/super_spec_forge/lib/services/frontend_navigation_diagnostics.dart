/// Analyseur statique pur de cohérence pour la spécification de navigation
/// Frontend d'un domaine ([FrontendNavigationDiagnostics]) : écrans orphelins,
/// références cassées, paramètres d'URL manquants, routes non protégées,
/// boucles de redirection et risques d'open-redirect.
library;

import 'package:flutter/foundation.dart';

import '../models/frontend_design_spec.dart';

/// Niveau de gravité d'un diagnostic de navigation Frontend.
enum FrontendNavigationDiagnosticSeverity {
  /// Incohérence bloquante (référence cassée, boucle de redirection).
  error('Erreur'),

  /// Risque fonctionnel ou de sécurité à corriger (route sans guard, open-redirect).
  warning('Avertissement'),

  /// Suggestion de complétude (route feuille sans écran lié).
  info('Info');

  /// Construit un niveau de gravité de diagnostic.
  const FrontendNavigationDiagnosticSeverity(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Diagnostic unitaire immuable issu de [FrontendNavigationDiagnostics.analyze].
@immutable
class FrontendNavigationDiagnostic {
  /// Construit un diagnostic de navigation immuable.
  const FrontendNavigationDiagnostic({
    required this.code,
    required this.severity,
    required this.message,
    this.targetId = '',
    this.tabIndex = 0,
  });

  /// Code machine stable du diagnostic (ex. `guard_redirect_loop`).
  final String code;

  /// Niveau de gravité (`error`, `warning`, `info`).
  final FrontendNavigationDiagnosticSeverity severity;

  /// Message explicite en français affiché dans le bandeau de diagnostics.
  final String message;

  /// Identifiant optionnel de l'élément concerné (shell, route, guard, deep link, écran).
  final String targetId;

  /// Index de l'onglet de l'atelier (0=Shells, 1=Routes, 2=Guards, 3=DeepLinks/Erreurs).
  final int tabIndex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendNavigationDiagnostic &&
          other.code == code &&
          other.severity == severity &&
          other.message == message &&
          other.targetId == targetId &&
          other.tabIndex == tabIndex;

  @override
  int get hashCode => Object.hash(code, severity, message, targetId, tabIndex);
}

/// Moteur pur d'analyse de cohérence entre écrans, shells, routes, guards,
/// deep links et politique d'erreur d'un [FrontendDesignSpec].
abstract final class FrontendNavigationDiagnostics {
  /// Analyse la cohérence de la navigation dans [spec] pour la portée
  /// applicative [targetApplicationId] (`null` = vue globale tous fronts).
  static List<FrontendNavigationDiagnostic> analyze(
    FrontendDesignSpec spec, {
    String? targetApplicationId,
  }) {
    final nav = spec.navigation;
    final screens = spec.screensForApplication(targetApplicationId);
    final shells = nav.shellsForApplication(targetApplicationId);
    final routes = nav.routesForApplication(targetApplicationId);
    final guards = nav.guardsForApplication(targetApplicationId);
    final deepLinks = nav.deepLinksForApplication(targetApplicationId);

    final issues = <FrontendNavigationDiagnostic>[];

    final allScreenIds = <String>{for (final s in spec.screens) s.id};
    final allShellIds = <String>{for (final s in nav.shells) s.id};
    final allRouteById = <String, FrontendRouteSpec>{
      for (final r in nav.routes) r.id: r,
    };
    final allGuardById = <String, FrontendRouteGuardSpec>{
      for (final g in nav.guards) g.id: g,
    };

    final childParentIds = <String>{
      for (final r in routes)
        if (r.parentRouteId.isNotEmpty) r.parentRouteId,
    };

    // 1. Vérification des références des shells.
    for (final shell in shells) {
      if (shell.homeRouteId.isNotEmpty &&
          !allRouteById.containsKey(shell.homeRouteId)) {
        issues.add(
          FrontendNavigationDiagnostic(
            code: 'broken_shell_home_route',
            severity: FrontendNavigationDiagnosticSeverity.error,
            message:
                'Shell « ${shell.technicalName} » : route d’accueil « ${shell.homeRouteId} » introuvable.',
            targetId: shell.id,
            tabIndex: 0,
          ),
        );
      }
      if (shell.postLoginRouteId.isNotEmpty &&
          !allRouteById.containsKey(shell.postLoginRouteId)) {
        issues.add(
          FrontendNavigationDiagnostic(
            code: 'broken_shell_post_login_route',
            severity: FrontendNavigationDiagnosticSeverity.error,
            message:
                'Shell « ${shell.technicalName} » : route post-login « ${shell.postLoginRouteId} » introuvable.',
            targetId: shell.id,
            tabIndex: 0,
          ),
        );
      }
    }

    // 2. Vérification des routes.
    final linkedScreenIds = <String>{};
    final routePathsLower = <String>{};
    for (final route in routes) {
      routePathsLower.add(route.path.toLowerCase());

      if (route.linkedScreenId != null && route.linkedScreenId!.isNotEmpty) {
        if (!allScreenIds.contains(route.linkedScreenId)) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'broken_screen_ref',
              severity: FrontendNavigationDiagnosticSeverity.error,
              message:
                  'Route « ${route.technicalName} » (${route.path}) : écran lié « ${route.linkedScreenId} » introuvable.',
              targetId: route.id,
              tabIndex: 1,
            ),
          );
        } else {
          linkedScreenIds.add(route.linkedScreenId!);
        }
      } else if (!childParentIds.contains(route.id)) {
        issues.add(
          FrontendNavigationDiagnostic(
            code: 'route_without_screen',
            severity: FrontendNavigationDiagnosticSeverity.info,
            message:
                'Route « ${route.technicalName} » (${route.path}) n’est reliée à aucun écran conçu.',
            targetId: route.id,
            tabIndex: 1,
          ),
        );
      }

      if (route.shellId != null &&
          route.shellId!.isNotEmpty &&
          !allShellIds.contains(route.shellId)) {
        issues.add(
          FrontendNavigationDiagnostic(
            code: 'broken_shell_ref',
            severity: FrontendNavigationDiagnosticSeverity.error,
            message:
                'Route « ${route.technicalName} » : shell « ${route.shellId} » introuvable.',
            targetId: route.id,
            tabIndex: 1,
          ),
        );
      }

      if (route.parentRouteId.isNotEmpty) {
        if (route.parentRouteId == route.id) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'parent_route_self_cycle',
              severity: FrontendNavigationDiagnosticSeverity.error,
              message:
                  'Route « ${route.technicalName} » référence sa propre route comme parente.',
              targetId: route.id,
              tabIndex: 1,
            ),
          );
        } else if (!allRouteById.containsKey(route.parentRouteId)) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'broken_parent_route_ref',
              severity: FrontendNavigationDiagnosticSeverity.error,
              message:
                  'Route « ${route.technicalName} » : route parente « ${route.parentRouteId} » introuvable.',
              targetId: route.id,
              tabIndex: 1,
            ),
          );
        }
      }

      // Cohérence :pathParam vs params déclarés.
      final pathTokens = FrontendRouteSpec.extractPathParamNames(route.path);
      final declaredPathParams = <String>{
        for (final p in route.pathParams) p.name,
      };
      for (final token in pathTokens) {
        if (!declaredPathParams.contains(token)) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'path_param_missing_declaration',
              severity: FrontendNavigationDiagnosticSeverity.warning,
              message:
                  'Route « ${route.technicalName} » (${route.path}) : segment dynamique « :$token » non déclaré dans les paramètres.',
              targetId: route.id,
              tabIndex: 1,
            ),
          );
        }
      }
      final pathTokenSet = pathTokens.toSet();
      for (final declared in declaredPathParams) {
        if (!pathTokenSet.contains(declared)) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'declared_path_param_unused',
              severity: FrontendNavigationDiagnosticSeverity.warning,
              message:
                  'Route « ${route.technicalName} » (${route.path}) : paramètre path « $declared » absent du chemin.',
              targetId: route.id,
              tabIndex: 1,
            ),
          );
        }
      }

      // Guards cassés & couverture d'accès.
      for (final gid in route.guardIds) {
        if (!allGuardById.containsKey(gid)) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'broken_guard_ref',
              severity: FrontendNavigationDiagnosticSeverity.error,
              message:
                  'Route « ${route.technicalName} » : guard « $gid » introuvable.',
              targetId: route.id,
              tabIndex: 2,
            ),
          );
        }
      }

      if (!route.isPublic &&
          !_hasAccessProtectionInHierarchy(
            route,
            allRouteById: allRouteById,
            allGuardById: allGuardById,
          )) {
        issues.add(
          FrontendNavigationDiagnostic(
            code: 'unprotected_non_public_route',
            severity: FrontendNavigationDiagnosticSeverity.warning,
            message:
                'Route non publique « ${route.technicalName} » (${route.path}) sans guard d’authentification ni RBAC.',
            targetId: route.id,
            tabIndex: 2,
          ),
        );
      }
    }

    // 3. Écrans conçus sans route associée.
    if (routes.isNotEmpty) {
      for (final screen in screens) {
        final matchedById = linkedScreenIds.contains(screen.id);
        final matchedByPath =
            screen.routePath.isNotEmpty &&
            routePathsLower.contains(screen.routePath.toLowerCase());
        if (!matchedById && !matchedByPath) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'screen_without_route',
              severity: FrontendNavigationDiagnosticSeverity.warning,
              message:
                  'Écran « ${screen.technicalName} » (${screen.routePath.isEmpty ? 'sans chemin' : screen.routePath}) n’est relié à aucune route.',
              targetId: screen.id,
              tabIndex: 1,
            ),
          );
        }
      }
    }

    // 4. Vérification des guards (cible de redirection, boucle, open-redirect).
    for (final guard in guards) {
      if (guard.failureAction == FrontendGuardFailureAction.redirect) {
        if (guard.redirectRouteId.isEmpty) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'guard_missing_redirect_target',
              severity: FrontendNavigationDiagnosticSeverity.error,
              message:
                  'Guard « ${guard.technicalName} » (Redirection) n’a pas de route de redirection définie.',
              targetId: guard.id,
              tabIndex: 2,
            ),
          );
        } else {
          final targetRoute = allRouteById[guard.redirectRouteId];
          if (targetRoute == null) {
            issues.add(
              FrontendNavigationDiagnostic(
                code: 'guard_missing_redirect_target',
                severity: FrontendNavigationDiagnosticSeverity.error,
                message:
                    'Guard « ${guard.technicalName} » : route de redirection « ${guard.redirectRouteId} » introuvable.',
                targetId: guard.id,
                tabIndex: 2,
              ),
            );
          } else if (_guardCausesRedirectLoop(
            guard,
            targetRoute,
            allRouteById: allRouteById,
            allGuardById: allGuardById,
          )) {
            issues.add(
              FrontendNavigationDiagnostic(
                code: 'guard_redirect_loop',
                severity: FrontendNavigationDiagnosticSeverity.error,
                message:
                    'Boucle de redirection détectée sur le guard « ${guard.technicalName} » vers « ${targetRoute.path} ».',
                targetId: guard.id,
                tabIndex: 2,
              ),
            );
          }
        }

        if (guard.preserveRedirectParam &&
            !guard.enforceInternalRelativeRedirect) {
          issues.add(
            FrontendNavigationDiagnostic(
              code: 'guard_open_redirect_risk',
              severity: FrontendNavigationDiagnosticSeverity.warning,
              message:
                  'Guard « ${guard.technicalName} » préserve la destination (?${guard.redirectParamName}=) sans protection anti-open-redirect.',
              targetId: guard.id,
              tabIndex: 2,
            ),
          );
        }
      }
    }

    // 5. Deep links & politique d'erreur.
    for (final link in deepLinks) {
      if (link.targetRouteId.isEmpty ||
          !allRouteById.containsKey(link.targetRouteId)) {
        issues.add(
          FrontendNavigationDiagnostic(
            code: 'broken_deep_link_target',
            severity: FrontendNavigationDiagnosticSeverity.error,
            message:
                'Deep link « ${link.name} » (${link.uriPattern}) : route cible introuvable.',
            targetId: link.id,
            tabIndex: 3,
          ),
        );
      }
    }

    final policy = nav.errorPolicy;
    void checkErrorRef(String routeId, String label) {
      if (routeId.isNotEmpty && !allRouteById.containsKey(routeId)) {
        issues.add(
          FrontendNavigationDiagnostic(
            code: 'broken_error_policy_ref',
            severity: FrontendNavigationDiagnosticSeverity.error,
            message:
                'Politique d’erreur ($label) : route « $routeId » introuvable.',
            targetId: routeId,
            tabIndex: 3,
          ),
        );
      }
    }

    checkErrorRef(policy.notFoundRouteId, '404');
    checkErrorRef(policy.forbiddenRouteId, '403');
    checkErrorRef(policy.unauthorizedRedirectRouteId, '401');

    issues.sort((a, b) => a.severity.index.compareTo(b.severity.index));
    return List<FrontendNavigationDiagnostic>.unmodifiable(issues);
  }

  static bool _hasAccessProtectionInHierarchy(
    FrontendRouteSpec route, {
    required Map<String, FrontendRouteSpec> allRouteById,
    required Map<String, FrontendRouteGuardSpec> allGuardById,
  }) {
    final visited = <String>{};
    FrontendRouteSpec? current = route;
    while (current != null && visited.add(current.id)) {
      for (final gid in current.guardIds) {
        final guard = allGuardById[gid];
        if (guard != null && guard.kind.protectsAccess) {
          return true;
        }
      }
      current = current.parentRouteId.isEmpty
          ? null
          : allRouteById[current.parentRouteId];
    }
    return false;
  }

  static bool _guardCausesRedirectLoop(
    FrontendRouteGuardSpec startGuard,
    FrontendRouteSpec initialTarget, {
    required Map<String, FrontendRouteSpec> allRouteById,
    required Map<String, FrontendRouteGuardSpec> allGuardById,
  }) {
    final visitedRouteIds = <String>{};
    final queue = <FrontendRouteSpec>[initialTarget];
    while (queue.isNotEmpty) {
      final route = queue.removeAt(0);
      if (!visitedRouteIds.add(route.id)) continue;
      if (route.guardIds.contains(startGuard.id)) {
        return true;
      }
      for (final gid in route.guardIds) {
        final nextGuard = allGuardById[gid];
        if (nextGuard == null ||
            nextGuard.failureAction != FrontendGuardFailureAction.redirect ||
            nextGuard.redirectRouteId.isEmpty) {
          continue;
        }
        final nextTarget = allRouteById[nextGuard.redirectRouteId];
        if (nextTarget != null) {
          if (nextTarget.id == initialTarget.id ||
              nextTarget.guardIds.contains(startGuard.id)) {
            return true;
          }
          queue.add(nextTarget);
        }
      }
    }
    return false;
  }
}
