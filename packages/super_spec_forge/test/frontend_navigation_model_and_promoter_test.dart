import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show EditorPageType;
import 'package:super_spec_forge/models/contract_stage.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_vision.dart';
import 'package:super_spec_forge/models/ux/ux_forge_spec.dart';
import 'package:super_spec_forge/models/ux/ux_navigation_spec.dart';
import 'package:super_spec_forge/models/ux/ux_screen_spec.dart';
import 'package:super_spec_forge/services/frontend_design_promoter.dart';
import 'package:super_spec_forge/services/frontend_navigation_diagnostics.dart';

void main() {
  group('FrontendNavigationSpec — modèles & sérialisation', () {
    test('normalise les chemins, extrait :pathParams et fait un aller-retour JSON complet', () {
      expect(
        FrontendRouteSpec.normalizePath('orders//:orderId/lines/'),
        '/orders/:orderId/lines',
      );
      expect(
        FrontendRouteSpec.extractPathParamNames(
          '/tenants/:tenantId/orders/:orderId',
        ),
        <String>['tenantId', 'orderId'],
      );

      final nav = FrontendNavigationSpec(
        shells: <FrontendShellSpec>[
          FrontendShellSpec(
            id: 'sh_main',
            technicalName: 'MainAppShell',
            name: 'Shell principal',
            desktopPattern: UxShellPattern.navigationRail,
            tabletPattern: UxShellPattern.navigationRail,
            mobilePattern: UxShellPattern.tabs,
            persistenceMode: FrontendShellPersistenceMode.indexedStack,
            hasAppBar: true,
            hasBreadcrumbs: true,
            hasGlobalSearch: true,
            hasOfflineBanner: true,
            homeRouteId: 'rt_orders',
            postLoginRouteId: 'rt_orders',
            linkedComponentIds: const <String>['comp_topbar'],
            notes: 'Préserve l’état des onglets.',
          ),
        ],
        routes: <FrontendRouteSpec>[
          FrontendRouteSpec(
            id: 'rt_login',
            technicalName: 'LoginRoute',
            routeName: 'auth.login',
            name: 'Connexion',
            path: '/login',
            isPublic: true,
            showInPrimaryNav: false,
          ),
          FrontendRouteSpec(
            id: 'rt_orders',
            technicalName: 'OrdersListRoute',
            routeName: 'orders.list',
            name: 'Commandes',
            path: '/orders',
            shellId: 'sh_main',
            presentation: FrontendRoutePresentation.shellBranch,
            guardIds: const <String>['gd_auth'],
            params: const <FrontendRouteParamSpec>[
              FrontendRouteParamSpec(
                name: 'page',
                location: FrontendRouteParamLocation.query,
                type: 'int',
                required: false,
                defaultValue: '1',
                validationRule: 'entier >= 1',
                invalidPolicy: FrontendInvalidParamPolicy.fallbackDefault,
              ),
            ],
            states: const <ContractStage, ContractStatus>{
              ContractStage.design: ContractStatus.done,
              ContractStage.validation: ContractStatus.inProgress,
            },
          ),
          FrontendRouteSpec(
            id: 'rt_order_detail',
            technicalName: 'OrderDetailRoute',
            routeName: 'orders.detail',
            name: 'Détail commande',
            path: '/orders/:orderId',
            parentRouteId: 'rt_orders',
            shellId: 'sh_main',
            guardIds: const <String>['gd_auth', 'gd_admin'],
            params: const <FrontendRouteParamSpec>[
              FrontendRouteParamSpec(
                name: 'orderId',
                location: FrontendRouteParamLocation.path,
                type: 'UUID',
                required: true,
                linkedValueObjectName: 'OrderId',
                validationRule: 'UUID v4',
                invalidPolicy: FrontendInvalidParamPolicy.notFound404,
              ),
            ],
          ),
        ],
        guards: <FrontendRouteGuardSpec>[
          FrontendRouteGuardSpec(
            id: 'gd_admin',
            technicalName: 'AdminRbacGuard',
            name: 'Rôle Administrateur',
            kind: FrontendGuardKind.rbacPermission,
            priority: 20,
            reactiveStateSource: 'permissionsState',
            requiredRolesOrPermissions: const <String>['admin'],
            linkedRuleCodes: const <String>['RG-005'],
            failureAction: FrontendGuardFailureAction.forbidden403,
            preserveRedirectParam: false,
          ),
          FrontendRouteGuardSpec(
            id: 'gd_auth',
            technicalName: 'AuthGuard',
            name: 'Authentification',
            kind: FrontendGuardKind.authentication,
            priority: 10,
            reactiveStateSource: 'authSessionState',
            failureAction: FrontendGuardFailureAction.redirect,
            redirectRouteId: 'rt_login',
            preserveRedirectParam: true,
            redirectParamName: 'from',
            enforceInternalRelativeRedirect: true,
          ),
        ],
        deepLinks: <FrontendDeepLinkSpec>[
          FrontendDeepLinkSpec(
            id: 'dl_order',
            name: 'Lien e-mail commande',
            uriPattern: 'https://app.example.com/orders/:id',
            targetRouteId: 'rt_order_detail',
            paramMapping: const <String, String>{'id': 'orderId'},
            unauthenticatedPolicy:
                FrontendDeepLinkUnauthPolicy.preserveAndRedirectLogin,
            fallbackUrl: '/orders',
          ),
        ],
        errorPolicy: const FrontendNavigationErrorPolicy(
          notFoundRouteId: 'rt_orders',
          unauthorizedRedirectRouteId: 'rt_login',
          errorFallbackMessage: 'Erreur inattendue.',
          allowRetryAction: true,
        ),
      );

      final spec = FrontendDesignSpec(navigation: nav);
      spec.validate();

      final restored = FrontendDesignSpec.fromJson(spec.toJson());
      expect(restored, equals(spec));
      // guardsForApplication trie par priorité croissante (P10 avant P20)
      expect(
        restored.navigation.guardsForApplication(null).map((g) => g.id),
        <String>['gd_auth', 'gd_admin'],
      );
    });

    test('rejette les technicalName dupliqués dans la même portée applicative', () {
      final duplicate = FrontendNavigationSpec(
        routes: <FrontendRouteSpec>[
          FrontendRouteSpec(
            id: 'r1',
            technicalName: 'OrdersRoute',
            name: 'Commandes',
            path: '/orders',
            applicationId: 'app_web',
          ),
          FrontendRouteSpec(
            id: 'r2',
            technicalName: 'ordersroute',
            name: 'Commandes bis',
            path: '/orders-2',
            applicationId: 'app_web',
          ),
        ],
      );
      expect(duplicate.validate, throwsFormatException);
    });
  });

  group('FrontendNavigationDiagnostics.analyze', () {
    test('détecte écrans orphelins, :param manquants, route sans guard, boucle redirection et open-redirect', () {
      final spec = FrontendDesignSpec(
        screens: <FrontendScreenDesignSpec>[
          FrontendScreenDesignSpec(
            id: 'scr_orders',
            technicalName: 'OrdersScreen',
            name: 'Commandes',
            routePath: '/orders',
          ),
          FrontendScreenDesignSpec(
            id: 'scr_orphan',
            technicalName: 'OrphanStatsScreen',
            name: 'Statistiques',
            routePath: '/stats',
          ),
        ],
        navigation: FrontendNavigationSpec(
          routes: <FrontendRouteSpec>[
            FrontendRouteSpec(
              id: 'rt_login',
              technicalName: 'LoginRoute',
              name: 'Connexion',
              path: '/login',
              isPublic: true,
              // Erreur volontaire : le guard AuthGuard redirige vers rt_login qui porte AuthGuard !
              guardIds: const <String>['gd_auth'],
            ),
            FrontendRouteSpec(
              id: 'rt_detail',
              technicalName: 'OrderDetailRoute',
              name: 'Détail',
              path: '/orders/:orderId',
              linkedScreenId: 'scr_orders',
              // Non publique et aucun guard + :orderId non déclaré dans params
              isPublic: false,
            ),
          ],
          guards: <FrontendRouteGuardSpec>[
            FrontendRouteGuardSpec(
              id: 'gd_auth',
              technicalName: 'AuthGuard',
              name: 'Auth',
              kind: FrontendGuardKind.authentication,
              failureAction: FrontendGuardFailureAction.redirect,
              redirectRouteId: 'rt_login',
              preserveRedirectParam: true,
              enforceInternalRelativeRedirect: false,
            ),
          ],
          deepLinks: <FrontendDeepLinkSpec>[
            FrontendDeepLinkSpec(
              id: 'dl_broken',
              name: 'Lien cassé',
              uriPattern: '/missing',
              targetRouteId: 'rt_unknown',
            ),
          ],
        ),
      );

      final issues = FrontendNavigationDiagnostics.analyze(spec);
      final codes = issues.map((i) => i.code).toSet();

      expect(codes, contains('screen_without_route'));
      expect(codes, contains('path_param_missing_declaration'));
      expect(codes, contains('unprotected_non_public_route'));
      expect(codes, contains('guard_redirect_loop'));
      expect(codes, contains('guard_open_redirect_risk'));
      expect(codes, contains('broken_deep_link_target'));
    });

    test('une sous-route hérite la protection d’accès de sa route parente', () {
      final spec = FrontendDesignSpec(
        screens: <FrontendScreenDesignSpec>[
          FrontendScreenDesignSpec(
            id: 'scr_parent',
            technicalName: 'OrdersScreen',
            name: 'Commandes',
            routePath: '/orders',
          ),
          FrontendScreenDesignSpec(
            id: 'scr_child',
            technicalName: 'OrderDetailScreen',
            name: 'Détail',
            routePath: '/orders/:orderId',
          ),
        ],
        navigation: FrontendNavigationSpec(
          routes: <FrontendRouteSpec>[
            FrontendRouteSpec(
              id: 'rt_login',
              technicalName: 'LoginRoute',
              name: 'Login',
              path: '/login',
              isPublic: true,
            ),
            FrontendRouteSpec(
              id: 'rt_parent',
              technicalName: 'OrdersRoute',
              name: 'Commandes',
              path: '/orders',
              linkedScreenId: 'scr_parent',
              guardIds: const <String>['gd_auth'],
            ),
            FrontendRouteSpec(
              id: 'rt_child',
              technicalName: 'OrderDetailRoute',
              name: 'Détail',
              path: '/orders/:orderId',
              parentRouteId: 'rt_parent',
              linkedScreenId: 'scr_child',
              params: const <FrontendRouteParamSpec>[
                FrontendRouteParamSpec(
                  name: 'orderId',
                  location: FrontendRouteParamLocation.path,
                  type: 'UUID',
                ),
              ],
            ),
          ],
          guards: <FrontendRouteGuardSpec>[
            FrontendRouteGuardSpec(
              id: 'gd_auth',
              technicalName: 'AuthGuard',
              name: 'Auth',
              kind: FrontendGuardKind.authentication,
              failureAction: FrontendGuardFailureAction.redirect,
              redirectRouteId: 'rt_login',
              enforceInternalRelativeRedirect: true,
            ),
          ],
        ),
      );

      final issues = FrontendNavigationDiagnostics.analyze(spec);
      expect(
        issues.where((i) => i.code == 'unprotected_non_public_route'),
        isEmpty,
      );
      expect(
        issues.where((i) => i.severity == FrontendNavigationDiagnosticSeverity.error),
        isEmpty,
      );
    });
  });

  group('FrontendDesignPromoter — promotion UX → Navigation Design', () {
    test('promeut shell, routes typées avec :pathParams, lien écran et guards Auth/RBAC sans écraser les enrichissements', () {
      final project = SpecForgeProject.fromIdea(
        id: 'proj_nav',
        name: 'ERP Commandes',
        idea: 'Gestion des commandes',
      ).copyWith(
        vision: SpecVision(
          personas: <SpecPersona>[
            SpecPersona(id: 'per_mgr', name: 'Responsable Achats'),
          ],
        ),
        uxSpec: UxForgeSpec(
          navigation: UxNavigationSpec(
            shellPattern: UxShellPattern.sidebar,
            hasAppBar: true,
            hasBreadcrumbs: true,
            hasGlobalSearch: true,
            homeRouteId: 'ux_rt_orders',
            routes: <UxRouteNode>[
              UxRouteNode(
                id: 'ux_rt_orders',
                path: '/orders',
                title: 'Commandes',
                allowedPersonaIds: const <String>['per_mgr'],
                permissionRuleIds: const <String>['RG-010'],
                showInPrimaryNav: true,
              ),
              UxRouteNode(
                id: 'ux_rt_order_detail',
                path: '/orders/:orderId',
                title: 'Détail commande',
                parentRouteId: 'ux_rt_orders',
                allowedPersonaIds: const <String>['per_mgr'],
                permissionRuleIds: const <String>['RG-010'],
                showInPrimaryNav: false,
                pageType: EditorPageType.standard,
              ),
            ],
          ),
          screens: <UxScreenSpec>[
            UxScreenSpec(
              id: 'ux_scr_orders',
              code: 'SCR-001',
              name: 'Liste commandes',
              routeId: 'ux_rt_orders',
            ),
          ],
        ),
      );

      final first = FrontendDesignPromoter.promoteFromProject(
        project: project,
        targetApplicationId: 'app_web',
      );

      expect(first.addedShellsCount, 1);
      expect(first.addedRoutesCount, 2);
      expect(first.addedGuardsCount, 2); // AuthGuard + RbacGuard
      final nav = first.updatedSpec.navigation;
      expect(nav.shells.single.desktopPattern, UxShellPattern.sidebar);
      expect(nav.shells.single.hasGlobalSearch, isTrue);
      expect(nav.shells.single.homeRouteId, isNotEmpty);

      final ordersRoute = nav.routes.firstWhere((r) => r.path == '/orders');
      final detailRoute = nav.routes.firstWhere(
        (r) => r.path == '/orders/:orderId',
      );
      expect(ordersRoute.linkedScreenId, isNotNull);
      expect(detailRoute.parentRouteId, ordersRoute.id);
      expect(detailRoute.pathParams.map((p) => p.name), <String>['orderId']);
      expect(detailRoute.pathParams.single.type, 'UUID');
      expect(ordersRoute.guardIds.length, 2);

      // Enrichissement manuel sur la route puis re-promotion : ne doit pas écraser
      final enriched = first.updatedSpec.copyWith(
        navigation: nav.copyWith(
          routes: <FrontendRouteSpec>[
            for (final r in nav.routes)
              if (r.id == detailRoute.id)
                r.copyWith(
                  notes: 'Notes manuelles architecte',
                  states: const <ContractStage, ContractStatus>{
                    ContractStage.code: ContractStatus.done,
                  },
                )
              else
                r,
          ],
        ),
      );

      final second = FrontendDesignPromoter.promoteFromProject(
        project: project,
        current: enriched,
        targetApplicationId: 'app_web',
      );
      expect(second.addedShellsCount, 0);
      expect(second.addedRoutesCount, 0);
      expect(second.mergedRoutesCount, 2);
      final preserved = second.updatedSpec.navigation.routeById(detailRoute.id)!;
      expect(preserved.notes, 'Notes manuelles architecte');
      expect(preserved.statusOf(ContractStage.code), ContractStatus.done);
    });
  });
}
