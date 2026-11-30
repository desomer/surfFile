import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeQuestioningLevel;
import 'package:super_spec_forge/ai/frontend_design_ai.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/build_design_item.dart';
import 'package:super_spec_forge/models/build_tech_stack_profile.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/business_rule_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_contracts.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/models/ux/ux_forge_spec.dart';
import 'package:super_spec_forge/models/ux/ux_journey_spec.dart';
import 'package:super_spec_forge/models/ux/ux_navigation_spec.dart';
import 'package:super_spec_forge/models/ux/ux_screen_spec.dart';
import 'package:super_spec_forge/models/value_object_spec.dart';
import 'package:super_spec_forge/services/exporters/build_hexa_prompt_generator.dart';
import 'package:yaml/yaml.dart';

void main() {
  group('FrontendDesignAiAgent', () {
    test('buildTurnPrompt inclut contrats/VOs, portée Microservice Front, ADR fonctionnels acceptés (sans ADR Build-only) et contexte UxForgeSpec', () {
      var contracts = DomainContracts.parse(
        'models:\n'
        '  CustomerOrder: model\n'
        'dto:\n'
        '  OrderSummaryReadModel: xresponsedto\n',
      );
      final orderEntry = contracts.groups
          .expand((g) => g.children)
          .firstWhere((n) => n.name == 'CustomerOrder');
      contracts = contracts.withModel(
        orderEntry.id,
        object: BusinessObjectSpec(
          id: orderEntry.id,
          name: 'Commande client',
          technicalName: 'CustomerOrder',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'a_ref',
              name: 'orderRef',
              type: BusinessAttributeType.valueObject,
              valueObjectId: 'OrderReference',
              required: true,
            ),
            BusinessAttribute(
              id: 'a_email',
              name: 'buyerEmail',
              type: BusinessAttributeType.valueObject,
              valueObjectId: 'EmailAddress',
              required: true,
            ),
          ],
        ),
      );

      final domainVo = ValueObjectSpec(
        id: 'vo_order_ref',
        technicalName: 'OrderReference',
        name: 'Référence commande',
        primitiveType: BusinessAttributeType.string,
      );
      final sharedVo = ValueObjectSpec(
        id: 'vo_shared_email',
        technicalName: 'EmailAddress',
        name: 'Adresse courriel',
        primitiveType: BusinessAttributeType.email,
      );

      final domain = FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
        description: 'Gestion du cycle de commande B2B.',
        contracts: contracts,
        valueObjects: <ValueObjectSpec>[domainVo],
      );

      const webApp = Microservice(
        id: 'svc_orders_web',
        domainId: 'dom_orders',
        serviceCode: 'orders-web-portal',
        name: 'Portail Commandes Web',
        kind: DomainSystemKind.webFront,
        techStackId: BuildTechStackProfile.defaultFrontTsNuxtId,
        description: 'SPA de gestion commerciale',
      );
      const bffService = Microservice(
        id: 'svc_orders_bff',
        domainId: 'dom_orders',
        serviceCode: 'orders-bff',
        name: 'BFF Commandes',
        kind: DomainSystemKind.bff,
      );

      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[domain],
        microservices: const <Microservice>[webApp, bffService],
        sharedValueObjects: <ValueObjectSpec>[sharedVo],
      );

      final adrCatalog = AdrCatalog(
        records: <ArchitectureDecisionRecord>[
          ArchitectureDecisionRecord(
            id: 'adr_func_money',
            number: 1,
            title: 'Saisie des montants exclusivement en devise explicite',
            status: AdrStatus.accepted,
            scope: AdrScope.domain,
            domainId: domain.id,
            kind: AdrKind.functional,
            category: AdrCategory.frontend,
            decision: 'Toujours afficher le code devise ISO 4217 à côté des montants.',
          ),
          ArchitectureDecisionRecord(
            id: 'adr_build_only_nuxt',
            number: 2,
            title: 'Stores Pinia strictement scopés par feature Nuxt',
            status: AdrStatus.accepted,
            scope: AdrScope.domain,
            domainId: domain.id,
            kind: AdrKind.build,
            techStackId: BuildTechStackProfile.defaultFrontTsNuxtId,
            buildLayers: const <BuildTechStackSection>[
              BuildTechStackSection.frontState,
            ],
            decision: 'Un store Pinia dédié par sous-dossier state/.',
          ),
          ArchitectureDecisionRecord(
            id: 'adr_proposed_ignored',
            number: 3,
            title: 'Option thème expérimental non validée',
            status: AdrStatus.proposed,
            scope: AdrScope.workspace,
            kind: AdrKind.functional,
          ),
        ],
      );

      final activeProject =
          SpecForgeProject.fromIdea(
            id: 'proj_ux_ctx',
            name: 'Refonte B2B',
            idea: 'Optimiser la saisie des commandes.',
          ).copyWith(
            businessRules: <BusinessRuleSpec>[
              BusinessRuleSpec(
                id: 'r_5',
                code: 'RG-005',
                title: 'Plafond d’encours client vérifié avant soumission',
                errorMessage: 'Plafond d’encours dépassé.',
              ),
            ],
            uxSpec: UxForgeSpec(
              journeys: <UxJourneySpec>[
                UxJourneySpec(
                  id: 'jrn_fast_order',
                  code: 'JRN-001',
                  name: 'Prise de commande express',
                  steps: const <UxJourneyStep>[
                    UxJourneyStep(
                      id: 'st_1',
                      order: 1,
                      title: 'Recherche client et saisie lignes',
                      targetRouteId: 'route_orders_list',
                    ),
                  ],
                ),
              ],
              navigation: UxNavigationSpec(
                visualTheme: const UxVisualThemeSeed(
                  accentHex: '#2563EB',
                  themeMode: 'light',
                  fontFamily: 'Inter',
                ),
                routes: <UxRouteNode>[
                  UxRouteNode(
                    id: 'route_orders_list',
                    path: '/orders',
                    title: 'Commandes B2B',
                  ),
                ],
              ),
              screens: <UxScreenSpec>[
                UxScreenSpec(
                  id: 'ux_scr_orders',
                  code: 'SCR-001',
                  name: 'Explorateur Commandes',
                  routeId: 'route_orders_list',
                  pattern: UxScreenPattern.masterDetail,
                ),
              ],
            ),
          );

      final prompt = FrontendDesignAiAgent.buildTurnPrompt(
        catalog: catalog,
        domain: domain,
        mode: FrontendDesignWorkspaceMode.screensAndForms,
        targetApplicationId: webApp.id,
        history: <SpecChatMessage>[
          SpecChatMessage(
            id: 'h_1',
            isUser: true,
            text: 'Prépare l’explorateur des commandes.',
          ),
        ],
        userInput: 'Ajoute le formulaire de filtrage avancé.',
        modelPreferences: BusinessObjectModelPreferences.defaults,
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        activeProject: activeProject,
        adrCatalog: adrCatalog,
      );

      // Contrats & Value Objects (Domaine + Shared Kernel).
      expect(prompt, contains('CustomerOrder'));
      expect(prompt, contains('OrderSummaryReadModel'));
      expect(prompt, contains('VO(OrderReference)'));
      expect(prompt, contains('[Domaine] OrderReference'));
      expect(prompt, contains('[Shared Kernel] EmailAddress'));

      // Portée applicative Front & BFF du domaine.
      expect(prompt, contains('Portail Commandes Web'));
      expect(prompt, contains('orders-web-portal'));
      expect(prompt, contains('svc_orders_web'));
      expect(prompt, contains('BFF Commandes'));

      // ADR fonctionnels acceptés inclus ; ADR Build-only et ADR proposés exclus.
      expect(prompt, contains('ADR-0001'));
      expect(
        prompt,
        contains('Saisie des montants exclusivement en devise explicite'),
      );
      expect(prompt, isNot(contains('ADR-0002')));
      expect(prompt, isNot(contains('Stores Pinia strictement scopés')));
      expect(prompt, isNot(contains('ADR-0003')));

      // Contexte UxForgeSpec & règles métier actives du projet ouvert.
      expect(prompt, contains('Refonte B2B'));
      expect(prompt, contains('RG-005'));
      expect(prompt, contains('JRN-001 Prise de commande express'));
      expect(prompt, contains('route_orders_list:/orders'));
      expect(prompt, contains('Explorateur Commandes'));
    });

    test('applyPatch fusionne partiellement tokens (avec figmaLibraryUrl), upsert/met à jour/supprime composants et écrans, normalise PascalCase ASCII et préserve states & mockups', () {
      const compMockup = FrontendMockupSnapshot(
        id: 'm_comp_1',
        label: 'Badge Figma capture',
        relativePath: 'domains/mockups/badge-1.png',
      );
      const scrMockup = FrontendMockupSnapshot(
        id: 'm_scr_1',
        label: 'Explorer capture',
        relativePath: 'domains/mockups/explorer-1.png',
      );

      final initialSpec = FrontendDesignSpec(
        tokens: FrontendDesignTokensSpec(
          primaryHex: '#3F51B5',
          secondaryHex: '#0F766E',
          neutralHex: '#64748B',
          fontFamily: 'Inter',
          spacingUnitPx: 8,
          conventions: const <String>['Grille 8px initiale'],
        ),
        components: <FrontendUiComponentSpec>[
          FrontendUiComponentSpec(
            id: 'comp_existing_badge',
            technicalName: 'OrderStatusBadge',
            name: 'Badge statut',
            atomicLevel: FrontendAtomicLevel.atom,
            applicationId: 'svc_orders_web',
            states: const <ContractStage, ContractStatus>{
              ContractStage.design: ContractStatus.done,
              ContractStage.validation: ContractStatus.done,
            },
            mockups: const <FrontendMockupSnapshot>[compMockup],
          ),
          FrontendUiComponentSpec(
            id: 'comp_obsolete',
            technicalName: 'LegacyAlertBox',
            name: 'Ancienne alerte',
            applicationId: 'svc_orders_web',
          ),
        ],
        screens: <FrontendScreenDesignSpec>[
          FrontendScreenDesignSpec(
            id: 'scr_existing_explorer',
            code: 'SCR-001',
            technicalName: 'OrdersExplorerScreen',
            name: 'Explorateur commandes',
            routePath: '/orders',
            applicationId: 'svc_orders_web',
            sourceUxScreenId: 'ux_scr_orders',
            states: const <ContractStage, ContractStatus>{
              ContractStage.design: ContractStatus.done,
              ContractStage.code: ContractStatus.inProgress,
            },
            mockups: const <FrontendMockupSnapshot>[scrMockup],
          ),
          FrontendScreenDesignSpec(
            id: 'scr_obsolete',
            technicalName: 'DeprecatedOrdersScreen',
            name: 'Écran obsolète',
            routePath: '/old-orders',
            applicationId: 'svc_orders_web',
          ),
        ],
      );

      final patchResult = FrontendDesignAiAgent.applyPatch(
        current: initialSpec,
        defaultApplicationId: 'svc_orders_web',
        patch: <String, Object?>{
          'tokens': <String, Object?>{
            'primaryHex': '#e11d48',
            'wcagLevel': 'AAA',
            'visualThemeOverview': 'Esthétique éditoriale claire, accent unique.',
            'uxRules': 'Un seul CTA primaire par vue.',
            'accessibilityRules': 'Contraste AAA >= 7:1 et focus 2px.',
            'responsiveConventions': 'Mobile 1 colonne, Desktop Master-Detail.',
            'layoutPrinciples': 'Max-width 1280px, grille 8px.',
            'depthAndElevation': 'Surfaces plates + 1 niveau d’ombre au survol.',
            'interactionStatesAndMotion': 'Transitions 150ms, prefers-reduced-motion.',
            'dosAndDonts': 'Do: tokens uniquement. Don’t: aucun hex en dur.',
            'voiceAndMicrocopy': 'Ton direct orienté action.',
            'knownGaps': 'Mode sombre reporté en V2.',
            'colorTokens': <String, Object?>{'surface': '#FFFFFF'},
            'spacingTokens': <String, Object?>{'md': '16px'},
            'radiusTokens': <String, Object?>{'md': '14px', 'full': '9999px'},
            'typographyTokens': <String, Object?>{'heading': '20px / 600'},
            'figmaLibraryUrl': 'https://www.figma.com/design/DsLibKey42/Corporate-DS?node-id=3-9',
          },
          'removeComponentIds': <Object?>['comp_obsolete'],
          'upsertComponents': <Object?>[
            <String, Object?>{
              // Mise à jour par correspondance technicalName + portée sans repasser id/states/mockups.
              'technicalName': 'OrderStatusBadge',
              'name': 'Badge de statut enrichi',
              'version': 'v1.1.0',
              'props': <Object?>[
                <String, Object?>{
                  'name': 'status',
                  'type': 'OrderStatus',
                  'required': true,
                },
              ],
              'variants': <Object?>['draft', 'validated'],
              'emittedEvents': <Object?>['onSelected'],
              'testKeyPattern': 'order_status_badge_{id}',
              'figmaUrl':
                  'www.figma.com/design/DsLibKey42/Corporate-DS?node-id=18-24',
            },
            <String, Object?>{
              // Nouveau composant avec nom accentué à sanitiser en PascalCase ASCII.
              'technicalName': 'Carte récapitulatif d’échéance !',
              'name': 'Carte récapitulatif d’échéance',
              'atomicLevel': 'organisme',
            },
          ],
          'removeScreenIds': <Object?>['scr_obsolete'],
          'upsertScreens': <Object?>[
            <String, Object?>{
              // Mise à jour par code SCR-001 sans repasser states/mockups/sourceUxScreenId.
              'code': 'SCR-001',
              'name': 'Explorateur avancé des commandes',
              'slots': <Object?>[
                <String, Object?>{
                  'id': 'slot_badge_preview',
                  'zone': 'center',
                  'title': 'Liste avec badge statut',
                  'componentId': 'OrderStatusBadge',
                  'boundContractName': 'OrderSummaryReadModel',
                  'testKey': 'orders_explorer_table',
                },
              ],
              'formFields': <Object?>[
                <String, Object?>{
                  'name': 'searchEmail',
                  'label': 'Courriel client',
                  'controlType': 'email',
                  'required': false,
                  'linkedRuleCode': 'RG-001',
                  'linkedValueObjectName': 'EmailAddress',
                },
              ],
              'loadingState': 'Skeleton 6 lignes',
              'emptyState': 'Aucun résultat',
              'errorState': 'Erreur réseau + Réessayer',
              'figmaUrl': 'https://www.figma.com/file/AppScreens77/Web?node-id=200%3A15',
            },
            <String, Object?>{
              // Nouvel écran avec nom accentué sans technicalName explicite.
              'name': 'Édition détaillée — Facture électronique',
              'routePath': 'invoices/electronic-edit/',
              'pattern': 'form',
            },
          ],
        },
      );

      expect(patchResult.hasChanges, isTrue);
      expect(patchResult.tokensUpdated, isTrue);
      expect(patchResult.upsertedComponentsCount, 2);
      expect(patchResult.removedComponentsCount, 1);
      expect(patchResult.upsertedScreensCount, 2);
      expect(patchResult.removedScreensCount, 1);

      final updated = patchResult.updatedSpec;

      // Fusion partielle des tokens : champs modifiés + préservation des champs omis.
      expect(updated.tokens.primaryHex, '#E11D48');
      expect(updated.tokens.secondaryHex, '#0F766E');
      expect(updated.tokens.fontFamily, 'Inter');
      expect(updated.tokens.spacingUnitPx, 8);
      expect(updated.tokens.wcagLevel, 'AAA');
      expect(
        updated.tokens.conventions,
        equals(const <String>['Grille 8px initiale']),
      );
      expect(
        updated.tokens.visualThemeOverview,
        'Esthétique éditoriale claire, accent unique.',
      );
      expect(updated.tokens.uxRules, 'Un seul CTA primaire par vue.');
      expect(
        updated.tokens.accessibilityRules,
        'Contraste AAA >= 7:1 et focus 2px.',
      );
      expect(
        updated.tokens.responsiveConventions,
        'Mobile 1 colonne, Desktop Master-Detail.',
      );
      expect(updated.tokens.layoutPrinciples, 'Max-width 1280px, grille 8px.');
      expect(
        updated.tokens.depthAndElevation,
        'Surfaces plates + 1 niveau d’ombre au survol.',
      );
      expect(
        updated.tokens.interactionStatesAndMotion,
        'Transitions 150ms, prefers-reduced-motion.',
      );
      expect(
        updated.tokens.dosAndDonts,
        'Do: tokens uniquement. Don’t: aucun hex en dur.',
      );
      expect(updated.tokens.voiceAndMicrocopy, 'Ton direct orienté action.');
      expect(updated.tokens.knownGaps, 'Mode sombre reporté en V2.');
      expect(updated.tokens.colorTokens['surface'], '#FFFFFF');
      expect(updated.tokens.spacingTokens['md'], '16px');
      expect(updated.tokens.radiusTokens['full'], '9999px');
      expect(updated.tokens.typographyTokens['heading'], '20px / 600');
      expect(updated.tokens.figmaLibrary, isNotNull);
      expect(updated.tokens.figmaLibrary!.fileKey, 'DsLibKey42');
      expect(updated.tokens.figmaLibrary!.nodeId, '3:9');

      // Composants : suppression effective, mise à jour avec préservation states/mockups, et PascalCase ASCII.
      expect(updated.componentById('comp_obsolete'), isNull);
      expect(updated.components, hasLength(2));

      final updatedBadge = updated.componentById('comp_existing_badge')!;
      expect(updatedBadge.version, '1.1.0');
      expect(updatedBadge.props.single.name, 'status');
      expect(updatedBadge.figmaRef, isNotNull);
      expect(updatedBadge.figmaRef!.fileKey, 'DsLibKey42');
      expect(updatedBadge.figmaRef!.nodeId, '18:24');
      expect(
        updatedBadge.statusOf(ContractStage.validation),
        ContractStatus.done,
      );
      expect(
        updatedBadge.mockups,
        equals(const <FrontendMockupSnapshot>[compMockup]),
      );

      final createdComp = updated.components.firstWhere(
        (c) => c.id != 'comp_existing_badge',
      );
      expect(createdComp.technicalName, 'CarteRecapitulatifDEcheance');
      expect(createdComp.atomicLevel, FrontendAtomicLevel.organism);
      expect(createdComp.applicationId, 'svc_orders_web');

      // Écrans : suppression, résolution de componentId par technicalName, préservation states/mockups et PascalCase ASCII.
      expect(updated.screenById('scr_obsolete'), isNull);
      expect(updated.screens, hasLength(2));

      final updatedExplorer = updated.screenById('scr_existing_explorer')!;
      expect(updatedExplorer.sourceUxScreenId, 'ux_scr_orders');
      expect(updatedExplorer.slots.single.componentId, 'comp_existing_badge');
      expect(updatedExplorer.figmaRef, isNotNull);
      expect(updatedExplorer.figmaRef!.fileKey, 'AppScreens77');
      expect(updatedExplorer.figmaRef!.nodeId, '200:15');
      expect(
        updatedExplorer.statusOf(ContractStage.code),
        ContractStatus.inProgress,
      );
      expect(
        updatedExplorer.mockups,
        equals(const <FrontendMockupSnapshot>[scrMockup]),
      );

      final createdScreen = updated.screens.firstWhere(
        (s) => s.id != 'scr_existing_explorer',
      );
      expect(
        createdScreen.technicalName,
        'EditionDetailleeFactureElectronique',
      );
      expect(createdScreen.routePath, '/invoices/electronic-edit');
      expect(createdScreen.applicationId, 'svc_orders_web');
    });
  });

  group('BuildDomainDesignItems & BuildHexaPromptGenerator (Frontend + Figma MCP)', () {
    ({
      DomainCatalog catalog,
      FunctionalDomain domain,
      Microservice webService,
      Microservice mobileService,
    })
    buildFrontendFixture() {
      const compMockup = FrontendMockupSnapshot(
        id: 'mock_comp_card',
        label: 'Maquette OrderSummaryCard',
        relativePath: 'domains/mockups/order-summary-card-99aa.png',
      );
      const scrMockup = FrontendMockupSnapshot(
        id: 'mock_scr_checkout',
        label: 'Maquette Checkout Desktop',
        relativePath: 'domains/mockups/order-checkout-screen-88bb.png',
      );

      final frontendSpec = FrontendDesignSpec(
        tokens: FrontendDesignTokensSpec(
          primaryHex: '#2563EB',
          secondaryHex: '#0D9488',
          neutralHex: '#475569',
          themeMode: 'system',
          surfaceStyle: 'material',
          fontFamily: 'Plus Jakarta Sans',
          monoFontFamily: 'JetBrains Mono',
          spacingUnitPx: 8,
          borderRadiusPx: 12.0,
          density: UxDensityProfile.compact,
          wcagLevel: 'AA',
          figmaLibrary: FigmaNodeReference.fromUrl(
            'https://www.figma.com/design/FigmaLib01/Design-Tokens?node-id=2-4',
            frameName: 'Tokens & Palette',
            status: FigmaSyncStatus.readyForDev,
          ),
          conventions: const <String>[
            'Aucun hexadécimal codé en dur hors thème',
          ],
        ),
        components: <FrontendUiComponentSpec>[
          FrontendUiComponentSpec(
            id: 'comp_shared_price',
            technicalName: 'PriceAmountTag',
            name: 'Étiquette montant formaté',
            description: 'Affiche un montant Money aligné en chasse fixe.',
            atomicLevel: FrontendAtomicLevel.atom,
            // applicationId null => partagé entre tous les fronts du domaine.
            version: '1.0.0',
            props: const <FrontendComponentProp>[
              FrontendComponentProp(
                name: 'amount',
                type: 'Money',
                required: true,
                description: 'Montant immuable à formater',
              ),
            ],
            variants: const <String>['regular', 'emphasized'],
            emittedEvents: const <String>['onCopied'],
            testKeyPattern: 'price_amount_tag_{id}',
            accessibilityNotes: 'Annonce vocale complète montant + devise.',
            figmaRef: FigmaNodeReference.fromUrl(
              'https://www.figma.com/design/FigmaLib01/Design-Tokens?node-id=12-34',
              frameName: 'Atom / PriceAmountTag',
              status: FigmaSyncStatus.readyForDev,
            ),
            mockups: const <FrontendMockupSnapshot>[compMockup],
          ),
          FrontendUiComponentSpec(
            id: 'comp_web_only_grid',
            technicalName: 'OrdersDesktopGrid',
            name: 'Grille commandes Web',
            atomicLevel: FrontendAtomicLevel.organism,
            applicationId: 'svc_front_web',
            version: '1.1.0',
            props: const <FrontendComponentProp>[
              FrontendComponentProp(
                name: 'rows',
                type: 'List<OrderRowVm>',
                required: true,
              ),
            ],
            emittedEvents: const <String>['onRowActivated'],
            testKeyPattern: 'orders_desktop_grid_{section}',
          ),
          FrontendUiComponentSpec(
            id: 'comp_mobile_only_scanner',
            technicalName: 'BarcodeScannerSheet',
            name: 'Feuille scan code-barres Mobile',
            atomicLevel: FrontendAtomicLevel.organism,
            applicationId: 'svc_front_mobile',
            version: '0.2.0',
          ),
        ],
        screens: <FrontendScreenDesignSpec>[
          FrontendScreenDesignSpec(
            id: 'scr_shared_help',
            code: 'SCR-099',
            technicalName: 'OrderPolicyNoticeView',
            name: 'Conditions générales de commande',
            routePath: '/orders/policy',
            pattern: UxScreenPattern.documentA4,
            version: '1.0.0',
          ),
          FrontendScreenDesignSpec(
            id: 'scr_web_checkout',
            code: 'SCR-001',
            technicalName: 'OrderCheckoutScreen',
            name: 'Validation de commande Web',
            routePath: '/orders/checkout',
            applicationId: 'svc_front_web',
            pattern: UxScreenPattern.form,
            version: '1.2.0',
            slots: const <FrontendScreenSlotSpec>[
              FrontendScreenSlotSpec(
                id: 'slot_summary_total',
                zone: UxLayoutZoneName.east,
                title: 'Récapitulatif total TTC',
                componentId: 'comp_shared_price',
                boundContractName: 'OrderCheckoutSummaryDto',
                testKey: 'checkout_summary_total_slot',
              ),
              FrontendScreenSlotSpec(
                id: 'slot_lines_grid',
                zone: UxLayoutZoneName.center,
                title: 'Lignes du panier',
                componentId: 'comp_web_only_grid',
                boundContractName: 'OrderLineReadModel',
                testKey: 'checkout_lines_grid_slot',
              ),
            ],
            formFields: const <FrontendFormFieldSpec>[
              FrontendFormFieldSpec(
                name: 'billingEmail',
                label: 'Courriel de facturation',
                controlType: 'email',
                required: true,
                validationRule: 'Format RFC 5322 vérifié à la saisie',
                linkedRuleCode: 'RG-010',
                linkedValueObjectName: 'EmailAddress',
              ),
            ],
            loadingState: 'Skeleton sur le récapitulatif et la grille panier',
            emptyState: 'Panier vide — bouton Retour au catalogue',
            errorState: 'Alerte de validation avec bouton Réessayer',
            responsiveNotes: 'Panneau total replié en bas sous 1024px.',
            figmaRef: FigmaNodeReference.fromUrl(
              'https://www.figma.com/design/FigmaApp02/Checkout-Web?node-id=77-88',
              frameName: 'Checkout / Desktop',
              status: FigmaSyncStatus.readyForDev,
            ),
            mockups: const <FrontendMockupSnapshot>[scrMockup],
          ),
          FrontendScreenDesignSpec(
            id: 'scr_mobile_scan',
            code: 'SCR-050',
            technicalName: 'MobileQuickScanScreen',
            name: 'Scan express Mobile',
            routePath: '/mobile/scan',
            applicationId: 'svc_front_mobile',
            pattern: UxScreenPattern.custom,
          ),
        ],
      );

      final domain = FunctionalDomain(
        id: 'dom_checkout',
        domainCode: 'checkout',
        name: 'Checkout & Panier',
        techStackId: BuildTechStackProfile.defaultFrontTsNuxtId,
        frontendDesign: frontendSpec,
      );

      const webService = Microservice(
        id: 'svc_front_web',
        domainId: 'dom_checkout',
        serviceCode: 'checkout-web',
        name: 'Portail Checkout Web',
        kind: DomainSystemKind.webFront,
        techStackId: BuildTechStackProfile.defaultFrontTsNuxtId,
      );
      const mobileService = Microservice(
        id: 'svc_front_mobile',
        domainId: 'dom_checkout',
        serviceCode: 'checkout-mobile',
        name: 'App Checkout Mobile',
        kind: DomainSystemKind.mobileApp,
        techStackId: BuildTechStackProfile.defaultFrontFlutterRiverpodId,
      );

      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[domain],
        microservices: const <Microservice>[webService, mobileService],
      );

      return (
        catalog: catalog,
        domain: domain,
        webService: webService,
        mobileService: mobileService,
      );
    }

    test('projette uiComponent et frontScreen filtrés par targetApplicationId (partagés null inclus, autre Front exclu)', () {
      final fixture = buildFrontendFixture();

      final webProjection = BuildDomainDesignItems.fromDomain(
        fixture.domain,
        catalog: fixture.catalog,
        targetApplicationId: fixture.webService.id,
      );
      expect(
        webProjection.uiComponents.map((i) => i.name).toList(),
        equals(<String>['PriceAmountTag', 'OrdersDesktopGrid']),
      );
      expect(
        webProjection.frontScreens.map((i) => i.name).toList(),
        equals(<String>['OrderPolicyNoticeView', 'OrderCheckoutScreen']),
      );
      expect(
        webProjection.uiComponents
            .firstWhere((i) => i.name == 'PriceAmountTag')
            .secondaryBadge,
        'Figma · Prêt pour dev',
      );

      final mobileProjection = BuildDomainDesignItems.fromDomain(
        fixture.domain,
        catalog: fixture.catalog,
        targetApplicationId: fixture.mobileService.id,
      );
      expect(
        mobileProjection.uiComponents.map((i) => i.name).toList(),
        equals(<String>['PriceAmountTag', 'BarcodeScannerSheet']),
      );
      expect(
        mobileProjection.frontScreens.map((i) => i.name).toList(),
        equals(<String>['OrderPolicyNoticeView', 'MobileQuickScanScreen']),
      );

      final globalProjection = BuildDomainDesignItems.fromDomain(
        fixture.domain,
        catalog: fixture.catalog,
      );
      expect(globalProjection.uiComponents, hasLength(3));
      expect(globalProjection.frontScreens, hasLength(3));
    });

    test('génère les prompts individuels uiComponent/frontScreen avec en-têtes YAML valides et enrichit frontPresentation + boilerplate avec Figma MCP', () {
      final fixture = buildFrontendFixture();
      final webProjection = BuildDomainDesignItems.fromDomain(
        fixture.domain,
        catalog: fixture.catalog,
        targetApplicationId: fixture.webService.id,
      );

      final priceCompItem = webProjection.uiComponents.firstWhere(
        (i) => i.id == 'comp_shared_price',
      );
      final checkoutScreenItem = webProjection.frontScreens.firstWhere(
        (i) => i.id == 'scr_web_checkout',
      );

      expect(
        BuildHexaPromptGenerator.kindFor(
          BuildDesignItemKind.uiComponent,
          BuildTechStackSection.frontPresentation,
          BuildHexaPromptRole.implementation,
        ),
        'ui-component-front-presentation-implementation',
      );
      expect(
        BuildHexaPromptGenerator.kindFor(
          BuildDesignItemKind.frontScreen,
          BuildTechStackSection.frontPresentation,
          BuildHexaPromptRole.implementation,
        ),
        'front-screen-front-presentation-implementation',
      );

      final groups = BuildHexaPromptGenerator.generateGroups(
        domain: fixture.domain,
        selectedItems: <BuildDesignItem>[priceCompItem, checkoutScreenItem],
        catalog: fixture.catalog,
        techStack: BuildTechStackProfile.frontTsNuxtPreset,
        targetService: fixture.webService,
        referenceDate: DateTime.utc(2026, 11, 29),
      );

      // 1. Prompts individuels uiComponent (Implémentation + Test unitaire).
      final compGroup = groups.firstWhere(
        (g) => g.item?.id == priceCompItem.id,
      );
      expect(compGroup.prompts, hasLength(2));
      final compImpl = compGroup.prompts.firstWhere(
        (p) => p.role == BuildHexaPromptRole.implementation,
      );
      final compTest = compGroup.prompts.firstWhere(
        (p) => p.role == BuildHexaPromptRole.unitTest,
      );

      final compImplYaml = loadYaml(
        BuildHexaPromptGenerator.extractYamlHeader(compImpl.promptMarkdown)!,
      ) as YamlMap;
      expect(
        compImplYaml['kind'],
        'ui-component-front-presentation-implementation',
      );
      expect(compImplYaml['domain'], 'checkout');
      expect(
        (compImplYaml['generation'] as YamlMap)['artifactType'],
        'ui-component',
      );

      final compTestYaml = loadYaml(
        BuildHexaPromptGenerator.extractYamlHeader(compTest.promptMarkdown)!,
      ) as YamlMap;
      expect(compTestYaml['kind'], 'ui-component-front-presentation-unit-test');
      expect(compImpl.promptMarkdown, contains('price_amount_tag_{id}'));
      expect(compImpl.promptMarkdown, contains('onCopied'));
      expect(compImpl.promptMarkdown, contains('12:34'));
      expect(
        compImpl.promptMarkdown,
        contains('domains/mockups/order-summary-card-99aa.png'),
      );

      // 2. Prompts individuels frontScreen (Implémentation + Test unitaire).
      final screenGroup = groups.firstWhere(
        (g) => g.item?.id == checkoutScreenItem.id,
      );
      expect(screenGroup.prompts, hasLength(2));
      final screenImpl = screenGroup.prompts.firstWhere(
        (p) => p.role == BuildHexaPromptRole.implementation,
      );
      final screenTest = screenGroup.prompts.firstWhere(
        (p) => p.role == BuildHexaPromptRole.unitTest,
      );

      final screenImplYaml = loadYaml(
        BuildHexaPromptGenerator.extractYamlHeader(screenImpl.promptMarkdown)!,
      ) as YamlMap;
      expect(
        screenImplYaml['kind'],
        'front-screen-front-presentation-implementation',
      );
      expect(
        (screenImplYaml['generation'] as YamlMap)['routePath'],
        '/orders/checkout',
      );

      final screenTestYaml = loadYaml(
        BuildHexaPromptGenerator.extractYamlHeader(screenTest.promptMarkdown)!,
      ) as YamlMap;
      expect(
        screenTestYaml['kind'],
        'front-screen-front-presentation-unit-test',
      );
      expect(
        screenImpl.promptMarkdown,
        contains('checkout_summary_total_slot'),
      );
      expect(screenImpl.promptMarkdown, contains('RG-010'));
      expect(screenImpl.promptMarkdown, contains('EmailAddress'));
      expect(screenImpl.promptMarkdown, contains('77:88'));
      expect(
        screenImpl.promptMarkdown,
        contains('domains/mockups/order-checkout-screen-88bb.png'),
      );

      // 3. Groupe autonome frontPresentation enrichi (tokens, composants, écrans, 4 états, Figma MCP) et filtré par applicationId.
      final frontPresGroup = groups.firstWhere(
        (g) => g.standaloneSection == BuildTechStackSection.frontPresentation,
      );
      final presImplMd = frontPresGroup.prompts
          .firstWhere((p) => p.role == BuildHexaPromptRole.implementation)
          .promptMarkdown;

      expect(presImplMd, contains('#2563EB'));
      expect(presImplMd, contains('Plus Jakarta Sans'));
      expect(presImplMd, contains('PriceAmountTag'));
      expect(presImplMd, contains('price_amount_tag_{id}'));
      expect(presImplMd, contains('OrdersDesktopGrid'));
      expect(presImplMd, contains('OrderCheckoutScreen'));
      expect(presImplMd, contains('checkout_lines_grid_slot'));
      expect(presImplMd, contains('billingEmail'));
      expect(
        presImplMd,
        contains('Skeleton sur le récapitulatif et la grille panier'),
      );
      expect(presImplMd, contains('Panier vide — bouton Retour au catalogue'));
      expect(
        presImplMd,
        contains('Alerte de validation avec bouton Réessayer'),
      );
      // Éléments exclusifs de l'application Mobile exclus du prompt Web.
      expect(presImplMd, isNot(contains('BarcodeScannerSheet')));
      expect(presImplMd, isNot(contains('MobileQuickScanScreen')));

      // Section structurée Figma MCP & Maquettes.
      expect(
        presImplMd,
        contains('### Références Figma & Maquettes (compatible Figma MCP)'),
      );
      expect(presImplMd, contains('get_figma_data'));
      expect(presImplMd, contains('get_design_context'));
      expect(presImplMd, contains('fileKey : `FigmaLib01`'));
      expect(presImplMd, contains('nodeId : `12:34`'));
      expect(presImplMd, contains('fileKey : `FigmaApp02`'));
      expect(presImplMd, contains('nodeId : `77:88`'));
      expect(presImplMd, contains('Prêt pour dev'));
      expect(
        presImplMd,
        contains('domains/mockups/order-summary-card-99aa.png'),
      );
      expect(
        presImplMd,
        contains('domains/mockups/order-checkout-screen-88bb.png'),
      );

      // 4. Groupe autonome boilerplate Frontend enrichi avec tokens et bibliothèque Figma MCP.
      final boilerplateGroup = groups.firstWhere(
        (g) => g.standaloneSection == BuildTechStackSection.boilerplate,
      );
      final boilerImplMd = boilerplateGroup.prompts
          .firstWhere((p) => p.role == BuildHexaPromptRole.implementation)
          .promptMarkdown;

      expect(boilerImplMd, contains('## Design System & Tokens Frontend'));
      expect(boilerImplMd, contains('#2563EB'));
      expect(boilerImplMd, contains('WCAG AA'));
      expect(boilerImplMd, contains('fileKey : `FigmaLib01`'));
      expect(boilerImplMd, contains('nodeId : `2:4`'));
      expect(boilerImplMd, contains('get_figma_data'));
      expect(boilerImplMd, contains('get_design_context'));
    });
  });
}
