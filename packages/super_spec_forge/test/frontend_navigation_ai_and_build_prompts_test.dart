import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeQuestioningLevel;
import 'package:super_spec_forge/ai/frontend_design_ai.dart';
import 'package:super_spec_forge/models/build_design_item.dart';
import 'package:super_spec_forge/models/build_tech_stack_profile.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/contract_stage.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/services/exporters/build_hexa_prompt_generator.dart';

void main() {
  group('FrontendDesignAiAgent — mode navigationAndGuards', () {
    test('applyPatch crée et relie shells, guards, routes, deep links et errorPolicy par technicalName', () {
      final base = FrontendDesignSpec(
        screens: <FrontendScreenDesignSpec>[
          FrontendScreenDesignSpec(
            id: 'scr_order_detail',
            technicalName: 'OrderDetailScreen',
            name: 'Détail commande',
            routePath: '/orders/:orderId',
            applicationId: 'app_web',
          ),
        ],
      );

      final result = FrontendDesignAiAgent.applyPatch(
        current: base,
        defaultApplicationId: 'app_web',
        patch: <String, Object?>{
          'upsertShells': <Object?>[
            <String, Object?>{
              'technicalName': 'MainAppShell',
              'name': 'Shell principal',
              'desktopPattern': 'navigationRail',
              'mobilePattern': 'tabs',
              'persistenceMode': 'indexedStack',
              'homeRouteId': 'OrderDetailRoute',
            },
          ],
          'upsertGuards': <Object?>[
            <String, Object?>{
              'technicalName': 'AuthGuard',
              'name': 'Authentification requise',
              'kind': 'authentication',
              'priority': 10,
              'reactiveStateSource': 'authSessionState',
              'failureAction': 'redirect',
              'redirectRouteId': 'LoginRoute',
              'preserveRedirectParam': true,
              'redirectParamName': 'from',
              'enforceInternalRelativeRedirect': true,
            },
          ],
          'upsertRoutes': <Object?>[
            <String, Object?>{
              'technicalName': 'LoginRoute',
              'name': 'Connexion',
              'path': '/login',
              'isPublic': true,
              'showInPrimaryNav': false,
            },
            <String, Object?>{
              'technicalName': 'OrderDetailRoute',
              'routeName': 'orders.detail',
              'name': 'Détail commande',
              'path': '/orders/:orderId',
              'linkedScreenId': 'OrderDetailScreen',
              'shellId': 'MainAppShell',
              'guardIds': <String>['AuthGuard'],
              'params': <Object?>[
                <String, Object?>{
                  'name': 'orderId',
                  'location': 'path',
                  'type': 'UUID',
                  'required': true,
                  'linkedValueObjectName': 'OrderId',
                  'invalidPolicy': 'notFound404',
                },
              ],
            },
          ],
          'upsertDeepLinks': <Object?>[
            <String, Object?>{
              'name': 'Lien commande',
              'uriPattern': 'https://app.example.com/orders/:orderId',
              'targetRouteId': 'OrderDetailRoute',
              'unauthenticatedPolicy': 'preserveAndRedirectLogin',
            },
          ],
          'errorPolicy': <String, Object?>{
            'unauthorizedRedirectRouteId': 'LoginRoute',
            'errorFallbackMessage': 'Page introuvable.',
            'allowRetryAction': true,
          },
        },
      );

      expect(result.hasChanges, isTrue);
      expect(result.upsertedShellsCount, 1);
      expect(result.upsertedGuardsCount, 1);
      expect(result.upsertedRoutesCount, 2);
      expect(result.upsertedDeepLinksCount, 1);
      expect(result.errorPolicyUpdated, isTrue);

      final nav = result.updatedSpec.navigation;
      final shell = nav.shells.single;
      final loginRoute = nav.routes.firstWhere(
        (r) => r.technicalName == 'LoginRoute',
      );
      final detailRoute = nav.routes.firstWhere(
        (r) => r.technicalName == 'OrderDetailRoute',
      );
      final authGuard = nav.guards.single;

      expect(shell.homeRouteId, detailRoute.id);
      expect(detailRoute.shellId, shell.id);
      expect(detailRoute.linkedScreenId, 'scr_order_detail');
      expect(detailRoute.guardIds, <String>[authGuard.id]);
      expect(authGuard.redirectRouteId, loginRoute.id);
      expect(nav.deepLinks.single.targetRouteId, detailRoute.id);
      expect(nav.errorPolicy.unauthorizedRedirectRouteId, loginRoute.id);
    });

    test('buildTurnPrompt inclut le snapshot navigation JSON en mode navigationAndGuards', () {
      final domain = FunctionalDomain(
        id: 'dom_orders',
        name: 'Commandes',
        domainCode: 'orders',
        frontendDesign: FrontendDesignSpec(
          navigation: FrontendNavigationSpec(
            routes: <FrontendRouteSpec>[
              FrontendRouteSpec(
                id: 'rt_1',
                technicalName: 'OrdersListRoute',
                name: 'Liste commandes',
                path: '/orders',
              ),
            ],
          ),
        ),
      );
      final catalog = DomainCatalog(domains: <FunctionalDomain>[domain]);

      final prompt = FrontendDesignAiAgent.buildTurnPrompt(
        catalog: catalog,
        domain: domain,
        mode: FrontendDesignWorkspaceMode.navigationAndGuards,
        history: const <SpecChatMessage>[],
        userInput: 'Ajoute les guards',
        modelPreferences: BusinessObjectModelPreferences.defaults,
        questioningLevel: VibeQuestioningLevel.balanced,
        afterAskUserReply: false,
      );

      expect(prompt, contains('NAVIGATION, SHELL & GUARDS'));
      expect(prompt, contains('OrdersListRoute'));
      expect(prompt, contains('"navigation"'));
    });
  });

  group('BuildDomainDesignItems & BuildHexaPromptGenerator — frontRoute & frontGuard', () {
    FunctionalDomain buildNavigationDomain() => FunctionalDomain(
      id: 'dom_orders',
      name: 'Commandes',
      domainCode: 'orders',
      frontendDesign: FrontendDesignSpec(
        screens: <FrontendScreenDesignSpec>[
          FrontendScreenDesignSpec(
            id: 'scr_orders',
            technicalName: 'OrdersListScreen',
            name: 'Liste des commandes',
            routePath: '/orders',
          ),
        ],
        navigation: FrontendNavigationSpec(
          shells: <FrontendShellSpec>[
            FrontendShellSpec(
              id: 'sh_main',
              technicalName: 'MainAppShell',
              name: 'Shell principal',
              homeRouteId: 'rt_orders',
            ),
          ],
          routes: <FrontendRouteSpec>[
            FrontendRouteSpec(
              id: 'rt_orders',
              technicalName: 'OrdersListRoute',
              routeName: 'orders.list',
              name: 'Liste des commandes',
              path: '/orders',
              linkedScreenId: 'scr_orders',
              shellId: 'sh_main',
              guardIds: const <String>['gd_auth'],
              states: const <ContractStage, ContractStatus>{
                ContractStage.design: ContractStatus.done,
              },
            ),
            FrontendRouteSpec(
              id: 'rt_mobile_only',
              technicalName: 'MobileScannerRoute',
              name: 'Scanner mobile',
              path: '/scan',
              applicationId: 'app_mobile',
            ),
          ],
          guards: <FrontendRouteGuardSpec>[
            FrontendRouteGuardSpec(
              id: 'gd_auth',
              technicalName: 'AuthGuard',
              name: 'Authentification',
              kind: FrontendGuardKind.authentication,
              priority: 10,
              reactiveStateSource: 'authSessionState',
              failureAction: FrontendGuardFailureAction.redirect,
              redirectRouteId: 'rt_orders',
              enforceInternalRelativeRedirect: true,
            ),
          ],
          deepLinks: <FrontendDeepLinkSpec>[
            FrontendDeepLinkSpec(
              id: 'dl_orders',
              name: 'Lien commandes',
              uriPattern: 'https://app.example.com/orders',
              targetRouteId: 'rt_orders',
            ),
          ],
        ),
      ),
    );

    test('projette frontRoute et frontGuard filtrés par targetApplicationId', () {
      final domain = buildNavigationDomain();
      final webItems = BuildDomainDesignItems.fromDomain(
        domain,
        targetApplicationId: 'app_web',
      );
      expect(webItems.frontRoutes.map((i) => i.name), <String>[
        'OrdersListRoute',
      ]);
      expect(webItems.frontGuards.map((i) => i.name), <String>['AuthGuard']);

      final mobileItems = BuildDomainDesignItems.fromDomain(
        domain,
        targetApplicationId: 'app_mobile',
      );
      expect(mobileItems.frontRoutes.map((i) => i.name), <String>[
        'OrdersListRoute',
        'MobileScannerRoute',
      ]);
    });

    test('génère les prompts individuels Route/Guard et enrichit Front · Navigation (Flutter & Nuxt)', () {
      final domain = buildNavigationDomain();
      final projection = BuildDomainDesignItems.fromDomain(domain);
      final selected = <BuildDesignItem>[
        projection.frontRoutes.first,
        projection.frontGuards.first,
      ];

      for (final stack in <BuildTechStackProfile>[
        BuildTechStackProfile.frontFlutterRiverpodPreset,
        BuildTechStackProfile.frontTsNuxtPreset,
      ]) {
        final groups = BuildHexaPromptGenerator.generateGroups(
          domain: domain,
          selectedItems: selected,
          techStack: stack,
          referenceDate: DateTime.utc(2026, 6, 1),
        );

        final routeGroup = groups.firstWhere(
          (g) => g.item?.kind == BuildDesignItemKind.frontRoute,
        );
        expect(routeGroup.prompts.length, 2);
        expect(
          routeGroup.prompts.first.promptMarkdown,
          contains('kind: front-route-front-navigation-implementation'),
        );
        expect(
          routeGroup.prompts.first.promptMarkdown,
          contains('OrdersListRoute'),
        );

        final guardGroup = groups.firstWhere(
          (g) => g.item?.kind == BuildDesignItemKind.frontGuard,
        );
        expect(guardGroup.prompts.length, 2);
        expect(
          guardGroup.prompts.first.promptMarkdown,
          contains('kind: front-guard-front-navigation-implementation'),
        );
        expect(
          guardGroup.prompts.last.promptMarkdown,
          contains('anti-open-redirect'),
        );

        final navSectionGroup = groups.firstWhere(
          (g) =>
              g.item == null &&
              g.prompts.any(
                (p) => p.section == BuildTechStackSection.frontNavigation,
              ),
        );
        final implMd = navSectionGroup.prompts
            .firstWhere((p) => p.role == BuildHexaPromptRole.implementation)
            .promptMarkdown;
        final tuMd = navSectionGroup.prompts
            .firstWhere((p) => p.role == BuildHexaPromptRole.unitTest)
            .promptMarkdown;

        expect(
          implMd,
          contains('## Conception Navigation, Shell & Guards du domaine'),
        );
        expect(implMd, contains('MainAppShell'));
        expect(implMd, contains('OrdersListRoute'));
        expect(implMd, contains('AuthGuard'));
        expect(implMd, contains('https://app.example.com/orders'));
        expect(tuMd, contains('Checklist de Tests Navigation dérivée'));
      }
    });
  });
}
