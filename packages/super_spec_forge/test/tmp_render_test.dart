// ignore_for_file: type=lint
library;
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'menu_navigation.dart';
const String _referenceGestionCommandesYaml = '''
# yaml-language-server: \$schema=./es-dsl.schema.json
event_storming:
  dsl_version: "1.0"

  meta:
    domain: "E-Commerce"
    bounded_context: "Gestion des commandes"
    format: "process_modeling"
    date: "2026-11-24"
    facilitator: "Product Owner"

  catalog:
    actors:
      - id: "ACT-CLIENT"
        name: "Client"
        type: "human"
    aggregates:
      - id: "AGG-COMMANDE"
        name: "Commande"
      - id: "AGG-STOCK"
        name: "StockProduit"
      - id: "AGG-EXPEDITION"
        name: "Expédition"
    external_systems:
      - id: "EXT-STRIPE"
        name: "Stripe"
      - id: "EXT-EMAIL"
        name: "Service Notification Email"

  flow:
    - step: 1
      backlog:
        epic: "EPIC-01"
        story: "US-101"
      read_model:
        name: "Écran récapitulatif panier"
        source_events: ["EVT-00"]
        fields: ["lignes_panier", "montant_ttc", "adresse_livraison"]
      actor: "ACT-CLIENT"
      command:
        name: "Valider le panier"
        payload: ["panier_id", "mode_paiement_id"]
      aggregate: "AGG-COMMANDE"
      domain_event:
        id: "EVT-01"
        name: "Panier validé"
        data: ["commande_id", "client_id", "articles", "montant_ttc"]
      hotspots:
        - id: "HS-01"
          question: "Appliquer le code promo avant ou après le calcul des frais de port ?"
          severity: "high"
          owner: "PO + Métier Pricing"
          status: "open"

    - step: 2
      backlog:
        epic: "EPIC-01"
        story: "US-102"
      triggered_by: "EVT-01"
      policy:
        name: "Déclencher l'encaissement"
        rule: "Quand Panier validé, alors Demander le paiement"
      command:
        name: "Demander le paiement"
        payload: ["commande_id", "montant_ttc", "mode_paiement_id"]
      external_system: "EXT-STRIPE"
      outcomes:
        - condition: "Autorisation bancaire accordée"
          is_error: false
          domain_event:
            id: "EVT-02A"
            name: "Commande payée"
            data: ["commande_id", "transaction_id"]
        - condition: "Fonds insuffisants ou carte expirée"
          is_error: true
          domain_event:
            id: "EVT-02B"
            name: "Paiement refusé"
            data: ["commande_id", "motif_refus"]

    - step: 3
      backlog:
        epic: "EPIC-02"
        story: "US-201"
      triggered_by: "EVT-02A"
      policy:
        name: "Allouer les articles"
        rule: "Quand Commande payée, alors Réserver le stock"
      command:
        name: "Réserver le stock"
        payload: ["commande_id", "articles"]
      aggregate: "AGG-STOCK"
      outcomes:
        - condition: "Quantité disponible en entrepôt"
          is_error: false
          domain_event:
            id: "EVT-03A"
            name: "Stock réservé"
            data: ["commande_id", "entrepot_id"]
        - condition: "Stock épuisé entre la validation et le paiement"
          is_error: true
          domain_event:
            id: "EVT-03B"
            name: "Rupture de stock détectée"
            data: ["commande_id", "articles_manquants"]

    - step: 4
      backlog:
        epic: "EPIC-01"
        story: "US-103"
      triggered_by: "EVT-02A"
      policy:
        name: "Confirmer l'achat au client"
        rule: "Quand Commande payée, alors Envoyer le reçu"
      command:
        name: "Envoyer l'email de confirmation"
        payload: ["commande_id", "client_id", "transaction_id"]
      external_system: "EXT-EMAIL"
      domain_event:
        id: "EVT-04"
        name: "Confirmation envoyée"
        data: ["commande_id", "email_id"]

    - step: 5
      backlog:
        epic: "EPIC-02"
        story: "US-202"
      triggered_by:
        all_of: ["EVT-03A", "EVT-04"]
      policy:
        name: "Libérer pour la logistique"
        rule: "Quand Stock réservé ET Confirmation envoyée, alors Créer le bon d'expédition"
      command:
        name: "Créer le bon d'expédition"
        payload: ["commande_id", "entrepot_id"]
      aggregate: "AGG-EXPEDITION"
      domain_event:
        id: "EVT-05"
        name: "Bon d'expédition créé"
        data: ["commande_id", "bon_id"]

    - step: 6
      backlog:
        epic: "EPIC-01"
        story: "US-104"
      triggered_by:
        any_of: ["EVT-02B", "EVT-03B"]
      policy:
        name: "Clôturer les commandes en échec"
        rule: "Quand Paiement refusé OU Rupture de stock détectée, alors Annuler la commande"
      command:
        name: "Annuler la commande"
        payload: ["commande_id", "motif"]
      aggregate: "AGG-COMMANDE"
      domain_event:
        id: "EVT-06"
        name: "Commande annulée"
        data: ["commande_id", "motif_annulation"]
''';
DomainCatalog _buildRichCatalog() {
  final contracts = DomainContracts.parse(
    'models:\n  Order: model\n',
  );
  final orderNode = contracts.groups.first.children.first;
  final enrichedContracts = contracts.withDomainLayer(
    orderNode.id,
    layer: HexagonalDomainLayerSpec(
      invariants: [
        DomainInvariantSpec(
          id: 'inv_1',
          title: 'Montant positif',
          description: 'Le total de commande doit être strictement positif.',
          rules: const ['total > 0'],
          associatedMethods: const ['validatePositiveTotal(total)'],
        ),
      ],
      persistencePolicy: DomainPersistencePolicySpec(
        repositoryPortName: 'OrderRepository',
        portMethods: [
          DomainRepositoryMethodSpec(
            id: 'pm_1',
            name: 'findById',
            title: 'Recherche par ID',
            associatedMethods: const ['findById(id)'],
          ),
        ],
      ),
    ),
  );

  final inbound = DomainInboundEndpoints.parse(
    'orders:\n  POST /api/v1/orders:\n  SUBSCRIBE orders.created:\n',
  );
  final outbound = DomainOutboundMappings.parse(
    'stripe:\n  POST /v1/payment_intents:\n',
  );
  final outCall = outbound.calls.first;
  final enrichedOutbound = outbound.withDetails(
    outCall.id,
    outbound.detailsFor(outCall.id).copyWith(
          title: 'Créer intention Stripe',
          targetServiceId: 'svc_stripe',
          outboundPortName: 'PaymentGatewayPort',
          outboundPortMethod: 'createIntent',
          requestMappings: [
            OutboundFieldMappingRule(
              id: 'rm_1',
              sourcePath: 'totalAmount',
              targetPath: 'body.amount',
            ),
          ],
        ),
  );

  final useCases = UseCaseOrchestrationSpec(
    useCases: [
      ApplicationUseCaseSpec(
        id: 'uc_create_order',
        code: 'UC-001',
        name: 'CreateOrder',
        title: 'Créer une commande',
        boundedContext: 'ordering',
        cqrsType: UseCaseCqrsType.command,
        targetAggregate: 'Order',
        inboundPort: 'CreateOrderUseCase',
        outboundPorts: const ['OrderRepository', 'PaymentGatewayPort'],
        emittedEvents: const ['OrderCreated'],
      ),
    ],
    sagas: [
      OrchestrationSagaSpec(
        id: 'saga_checkout',
        code: 'SAGA-001',
        name: 'OrderCheckoutSaga',
        title: 'Orchestration Checkout',
        boundedContexts: const ['ordering', 'billing'],
        triggerEventOrCommand: 'OrderCreated',
      ),
    ],
  );

  final frontend = FrontendDesignSpec(
    components: [
      FrontendUiComponentSpec(
        id: 'cmp_price',
        technicalName: 'PriceBadge',
        name: 'Badge Prix',
        atomicLevel: FrontendAtomicLevel.atom,
      ),
    ],
    screens: [
      FrontendScreenDesignSpec(
        id: 'fscr_orders',
        code: 'SCR-001',
        technicalName: 'OrdersListScreen',
        name: 'Liste des commandes',
        routePath: '/orders',
      ),
    ],
    navigation: FrontendNavigationSpec(
      routes: [
        FrontendRouteSpec(
          id: 'frt_broken',
          technicalName: 'OrderDetailRoute',
          name: 'Détail commande',
          path: '/orders/:id',
          linkedScreenId: 'missing_screen_id',
        ),
      ],
    ),
  );

  return DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_sales',
        domainCode: 'sales',
        name: 'Ventes',
        contracts: enrichedContracts,
        inboundEndpoints: inbound,
        outboundMappings: enrichedOutbound,
        useCaseOrchestration: useCases,
        frontendDesign: frontend,
        valueObjects: [
          ValueObjectSpec(
            id: 'vo_order_num',
            technicalName: 'OrderNumber',
            name: 'Numéro de commande',
            kind: ValueObjectKind.scalar,
            category: 'Identifiant',
          ),
        ],
      ),
      FunctionalDomain(
        id: 'dom_billing',
        domainCode: 'billing',
        name: 'Facturation',
      ),
    ],
    environments: [
      LogicalEnvironment(
        id: 'env_prod',
        domainId: 'dom_sales',
        environmentCode: 'prod',
        name: 'Production',
        status: LogicalEnvironmentStatus.active,
      ),
    ],
    microservices: [
      Microservice(
        id: 'svc_orders',
        domainId: 'dom_sales',
        serviceCode: 'order-service',
        name: 'Order Service',
        kind: DomainSystemKind.microservice,
      ),
      Microservice(
        id: 'svc_stripe',
        domainId: 'dom_sales',
        serviceCode: 'stripe-psp',
        name: 'Stripe PSP',
        kind: DomainSystemKind.externalApp,
        vendor: 'Stripe',
      ),
    ],
    sharedValueObjects: [
      ValueObjectSpec(
        id: 'vo_money',
        technicalName: 'Money',
        name: 'Montant monétaire',
        kind: ValueObjectKind.composite,
        category: 'Finance',
        fields: [
          BusinessAttribute(
            id: 'f_amount',
            name: 'amount',
            type: BusinessAttributeType.number,
          ),
          BusinessAttribute(
            id: 'f_currency',
            name: 'currency',
            type: BusinessAttributeType.string,
          ),
        ],
      ),
    ],
    enterpriseCapabilities: [
      EnterpriseCapability(
        id: 'ecap_orders',
        code: 'order-management',
        name: 'Gestion des commandes',
        strategicType: CapabilityStrategicType.core,
        maturity: CapabilityMaturity.existing,
        ownerTeam: 'Squad Checkout',
        linkedDomainIds: const ['dom_sales'],
        linkedBoundedContextIds: const ['bc_ordering'],
      ),
      EnterpriseCapability(
        id: 'ecap_returns',
        code: 'returns-management',
        name: 'Gestion des retours',
        parentCapabilityId: 'ecap_orders',
        strategicType: CapabilityStrategicType.supporting,
        maturity: CapabilityMaturity.target,
      ),
    ],
    boundedContexts: [
      BoundedContext(
        id: 'bc_ordering',
        domainId: 'dom_sales',
        code: 'ordering',
        name: 'Commandes',
        ownerTeam: 'Squad Checkout',
        strategicType: CapabilityStrategicType.core,
        systemIds: const ['svc_orders'],
        capabilityIds: const ['ecap_orders'],
        exposedApis: const [
          ExposedApiSpec(
            id: 'api_orders',
            name: 'Orders API',
            endpoint: '/api/v1/orders',
          ),
        ],
        publishedEvents: [
          PublishedEventSpec(
            id: 'ev_order_created',
            name: 'OrderCreated',
            channel: 'orders.created',
          ),
        ],
      ),
      BoundedContext(
        id: 'bc_billing',
        domainId: 'dom_billing',
        code: 'billing',
        name: 'Facturation',
        strategicType: CapabilityStrategicType.supporting,
      ),
    ],
    contextMapRelations: [
      ContextMapRelation(
        id: 'rel_1',
        upstreamContextId: 'bc_billing',
        downstreamContextId: 'bc_ordering',
        relationType: DddRelationType.conformist,
        dependencyMode: ContextDependencyMode.sharedDatabase,
        criticality: ContextDependencyCriticality.high,
      ),
    ],
    contextDependencies: [
      const ContextDependency(
        id: 'dep_ab',
        sourceContextId: 'bc_ordering',
        targetContextId: 'bc_billing',
        mode: ContextDependencyMode.syncApi,
        criticality: ContextDependencyCriticality.critical,
        protocol: 'REST',
      ),
      const ContextDependency(
        id: 'dep_ba',
        sourceContextId: 'bc_billing',
        targetContextId: 'bc_ordering',
        mode: ContextDependencyMode.syncApi,
        criticality: ContextDependencyCriticality.medium,
        protocol: 'REST',
      ),
      const ContextDependency(
        id: 'dep_stripe',
        sourceContextId: 'bc_ordering',
        targetSystemId: 'svc_stripe',
        mode: ContextDependencyMode.syncApi,
        criticality: ContextDependencyCriticality.high,
        protocol: 'HTTPS',
      ),
    ],
    c4Architecture: C4ArchitectureSpec(
      actors: const [
        C4Actor(id: 'act_client', name: 'Client Web', isExternal: true),
      ],
      containers: const [
        C4ContainerNode(
          id: 'c4_orders',
          name: 'Orders API',
          technology: 'NestJS',
          kind: C4ContainerKind.apiService,
          boundedContextId: 'bc_ordering',
          linkedMicroserviceId: 'svc_orders',
        ),
      ],
      relations: const [
        C4Relation(
          id: 'c4r_1',
          sourceId: 'act_client',
          targetId: 'c4_orders',
          label: 'Passe une commande',
          technology: 'HTTPS',
        ),
      ],
    ),
  );
}
SpecForgeProject _buildRichBusinessAndUxProject() {
  final base = SpecForgeProject.fromIdea(
    idea: 'Plateforme B2B de gestion des commandes et contrôles d’encours',
    name: 'OrderFlow QA',
    id: 'proj_orderflow_qa',
  );
  return base.copyWith(
    lexicon: SpecLexicon(
      terms: [
        LexiconTerm(
          id: 'term_cmd',
          term: 'Commande client',
          definition: 'Engagement ferme de livraison de marchandises.',
          synonyms: const ['Ordre client'],
          domain: 'Ventes',
        ),
      ],
      conventions: const ['Montants HT en EUR'],
    ),
    vision: base.vision.copyWith(
      problemStatement: 'Erreurs d’encours et régressions lors des mises en production',
      objectives: const ['Zéro commande validée au-delà du plafond'],
      personas: [
        SpecPersona(
          id: 'persona_adv',
          name: 'Gestionnaire ADV',
          role: 'Contrôle et valide les commandes B2B',
          goals: const ['Valider rapidement sous contrôle encours'],
          painPoints: const ['Calculs manuels sujets aux erreurs'],
        ),
      ],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      modules: const [
        SpecModule(
          id: 'mod_ventes',
          name: 'Administration des ventes',
          description: 'Validation et cycle de vie des commandes',
        ),
      ],
      functionalRequirements: [
        FunctionalRequirement(
          id: 'req_exf_001',
          code: 'EXF-001',
          title: 'Valider une commande client sous plafond',
          moduleId: 'mod_ventes',
          priority: RequirementPriority.must,
          actorIds: const ['persona_adv'],
          acceptanceCriteria: const [
            'Vérifie le plafond d’encours client',
            'Passe le statut à validee',
          ],
        ),
        FunctionalRequirement(
          id: 'req_exf_002',
          code: 'EXF-002',
          title: 'Exporter le récapitulatif des rejets',
          moduleId: 'mod_ventes',
          priority: RequirementPriority.should,
          actorIds: const ['persona_adv'],
          acceptanceCriteria: const ['Génère un relevé horodaté'],
        ),
      ],
      useCases: [
        UseCaseSpec(
          id: 'uc_valider_cmd',
          title: 'Validation commande B2B',
          actorId: 'persona_adv',
          preconditions: const ['Commande au statut brouillon'],
          mainFlow: const [
            'Ouvrir la commande en attente',
            'Contrôler l’encours et valider',
          ],
          alternativeFlows: const [
            'Encours dépassé : blocage avec motif RG-001',
          ],
          postconditions: const ['Statut passé à validee'],
        ),
      ],
      nonFunctionalRequirements: const [
        NonFunctionalRequirement(
          id: 'nfr_001',
          code: 'ENF-001',
          category: NonFunctionalCategory.performance,
          title: 'Validation unitaire < 50 ms',
          targetMetric: 'p95 < 50 ms',
        ),
      ],
    ),
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_client',
        name: 'Client',
        technicalName: 'Client',
        description: 'Compte client B2B avec plafond d’encours',
        attributes: [
          BusinessAttribute(
            id: 'attr_cli_raison',
            name: 'raisonSociale',
            type: BusinessAttributeType.string,
            required: true,
            schemaConstraints: JsonSchemaConstraints(minLength: 3),
          ),
          BusinessAttribute(
            id: 'attr_cli_plafond',
            name: 'plafondEncours',
            type: BusinessAttributeType.number,
            required: true,
            schemaConstraints: JsonSchemaConstraints(minimum: 0),
          ),
        ],
      ),
      BusinessObjectSpec(
        id: 'obj_commande',
        name: 'Commande',
        technicalName: 'Commande',
        description: 'Commande B2B soumise à validation ADV',
        attributes: [
          BusinessAttribute(
            id: 'attr_cmd_num',
            name: 'numero',
            type: BusinessAttributeType.string,
            required: true,
            unique: true,
            schemaConstraints: JsonSchemaConstraints(
              minLength: 5,
              examples: const ['CMD-2026-001'],
            ),
          ),
          BusinessAttribute(
            id: 'attr_cmd_montant',
            name: 'montantHt',
            type: BusinessAttributeType.number,
            required: true,
            schemaConstraints: JsonSchemaConstraints(
              exclusiveMinimum: 0,
              maximum: 100000,
            ),
          ),
          BusinessAttribute(
            id: 'attr_cmd_statut',
            name: 'statut',
            type: BusinessAttributeType.enumeration,
            required: true,
            enumValues: const ['brouillon', 'validee'],
          ),
          BusinessAttribute(
            id: 'attr_cmd_lignes',
            name: 'lignes',
            type: BusinessAttributeType.object,
            isArray: true,
            estimatedMaxRows: 80,
            children: [
              BusinessAttribute(
                id: 'attr_lig_sku',
                name: 'codeArticle',
                type: BusinessAttributeType.string,
                required: true,
              ),
              BusinessAttribute(
                id: 'attr_lig_qte',
                name: 'quantite',
                type: BusinessAttributeType.integer,
                required: true,
                schemaConstraints: JsonSchemaConstraints(minimum: 1),
              ),
            ],
          ),
        ],
        relations: const [
          BusinessRelation(
            id: 'rel_cmd_client',
            name: 'client',
            targetObjectId: 'obj_client',
            cardinality: BusinessRelationCardinality.oneToOne,
            description: 'Client donneur d’ordre',
            required: true,
          ),
        ],
        lifecycleStates: const [
          LifecycleState(
            name: 'brouillon',
            label: 'Brouillon',
            isInitial: true,
          ),
          LifecycleState(
            name: 'validee',
            label: 'Validée',
            isTerminal: true,
          ),
        ],
        lifecycleTransitions: const [
          LifecycleTransition(
            id: 'tr_cmd_valider',
            fromState: 'brouillon',
            toState: 'validee',
            trigger: 'Validation ADV',
            guardSummary: 'Encours autorisé',
          ),
        ],
      ),
    ],
    businessRules: [
      BusinessRuleSpec(
        id: 'rule_rg_001',
        code: 'RG-001',
        title: 'Plafond encours client',
        category: BusinessRuleCategory.validation,
        priority: BusinessRulePriority.critical,
        targetObjectIds: const ['obj_commande', 'obj_client'],
        targetAttributes: const ['Commande.montantHt', 'Client.plafondEncours'],
        trigger: 'Validation d’une commande brouillon',
        condition: 'encoursActuel + montantHt <= plafondEncours',
        effect: 'Autoriser le passage au statut validee',
        errorMessage: 'Plafond d’encours client dépassé (RG-001).',
      ),
      BusinessRuleSpec(
        id: 'rule_rg_002',
        code: 'RG-002',
        title: 'Quantité de ligne strictement positive',
        category: BusinessRuleCategory.calculation,
        targetObjectIds: const ['obj_commande'],
        targetAttributes: const ['Commande.lignes.quantite'],
        condition: 'quantite >= 1',
        effect: 'Calculer le total HT de la ligne',
        errorMessage: 'La quantité commandée doit être au moins égale à 1.',
      ),
    ],
    uxSpec: UxForgeSpec(
      currentStage: UxForgeStage.screenBlueprints,
      journeys: [
        UxJourneySpec(
          id: 'jrn_valider',
          code: 'JRN-001',
          name: 'Validation commande ADV',
          personaId: 'persona_adv',
          useCaseIds: const ['uc_valider_cmd'],
          requirementIds: const ['EXF-001'],
          trigger: 'Nouvelle commande reçue',
          goal: 'Valider la commande conforme',
          steps: const [
            UxJourneyStep(
              id: 'jst_1',
              order: 1,
              title: 'Contrôle commande',
              actorAction: 'Sélectionne la commande et clique sur Valider',
              systemResponse: 'Passe la commande au statut Validée',
              targetRouteId: 'route_commandes',
            ),
          ],
        ),
      ],
      navigation: UxNavigationSpec(
        homeRouteId: 'route_commandes',
        routes: [
          UxRouteNode(
            id: 'route_commandes',
            path: '/commandes',
            title: 'Commandes',
            moduleId: 'mod_ventes',
          ),
          UxRouteNode(
            id: 'route_audit',
            path: '/audit-rejets',
            title: 'Audit des rejets',
            moduleId: 'mod_ventes',
          ),
        ],
      ),
      screens: [
        UxScreenSpec(
          id: 'scr_commandes',
          code: 'SCR-001',
          name: 'Poste Commandes ADV',
          routeId: 'route_commandes',
          pattern: UxScreenPattern.masterDetail,
          primaryObjectId: 'obj_commande',
          actions: [
            UxScreenAction(
              id: 'act_valider',
              label: 'Valider',
              hierarchy: UxActionHierarchy.primary,
              businessRuleIds: const ['RG-001'],
            ),
          ],
        ),
        UxScreenSpec(
          id: 'scr_audit',
          code: 'SCR-002',
          name: 'Journal des rejets encours',
          routeId: 'route_audit',
          pattern: UxScreenPattern.tableExplorer,
        ),
      ],
    ),
  );
}
SpecForgeProject _impactProject() {
  final now = DateTime(2026, 5, 1);

  final feat1 = SpecFeatureSpec(
    id: 'feat_auth',
    code: 'FEAT-01',
    name: 'Authentification sans mot de passe',
    impactAnalysis: ImpactAnalysisSpec(
      summary: 'Impact majeur sur le service IAM existant.',
      findings: <ImpactFindingSpec>[
        ImpactFindingSpec(
          id: 'imp_iam_f1',
          code: 'IMP-001',
          targetKind: ImpactTargetKind.service,
          targetId: 'svc_iam',
          targetCode: 'iam-service',
          targetName: 'IAM Service',
          targetDomainId: 'dom_sec',
          targetDomainName: 'Sécurité',
          impactLevel: ImpactLevel.high,
          actionType: ImpactActionType.modify,
          similarityScore: 88,
          matchedTerms: const <String>['OTP', 'Token'],
          rationale: 'Ajout du flux Magic Link et révocation de session.',
          proposedChanges: 'Ajouter endpoint POST /auth/magic-link.',
          linkedRequirementIds: const <String>['EXF-001'],
          status: ImpactDecisionStatus.proposed,
        ),
        ImpactFindingSpec(
          id: 'imp_dom_sec_f1',
          code: 'IMP-002',
          targetKind: ImpactTargetKind.domain,
          targetId: 'dom_sec',
          targetCode: 'security',
          targetName: 'Sécurité & Identité',
          impactLevel: ImpactLevel.medium,
          actionType: ImpactActionType.extend,
          similarityScore: 76,
          rationale: 'Extension des politiques de session.',
          status: ImpactDecisionStatus.accepted,
        ),
      ],
      similarities: <ArchitectureSimilaritySpec>[
        ArchitectureSimilaritySpec(
          id: 'sim_1',
          code: 'SIM-001',
          title: 'Réutilisation du pattern OIDC existant',
          category: ArchitectureSimilarityCategory.integrationPattern,
          sourceLabel: 'Portail Client',
          similarityScore: 82,
          similarityDescription: 'Même cinématique de jetons courts.',
          designRecommendation: 'Partager la librairie JWT existante.',
          status: ImpactDecisionStatus.proposed,
        ),
      ],
      risks: const <String>[
        'Risque de couplage fort avec le fournisseur SMTP pour les Magic Links',
      ],
    ),
  );

  final feat2 = SpecFeatureSpec(
    id: 'feat_billing',
    code: 'FEAT-02',
    name: 'Facturation TPE/PME',
    disabledSpecStages: const <SpecForgeStage>{SpecForgeStage.impactAnalysis},
    impactAnalysis: ImpactAnalysisSpec(
      findings: <ImpactFindingSpec>[
        ImpactFindingSpec(
          id: 'imp_iam_f2',
          code: 'IMP-001',
          targetKind: ImpactTargetKind.service,
          targetId: 'svc_iam',
          targetCode: 'iam-service',
          targetName: 'IAM Service',
          targetDomainId: 'dom_sec',
          targetDomainName: 'Sécurité',
          impactLevel: ImpactLevel.medium,
          actionType: ImpactActionType.integrate,
          similarityScore: 72,
          rationale: 'Vérification des rôles facturation par organisation.',
          proposedChanges: 'Consommer les claims RBAC organisationnels.',
          status: ImpactDecisionStatus.accepted,
        ),
        ImpactFindingSpec(
          id: 'imp_invoice_obj',
          code: 'IMP-002',
          targetKind: ImpactTargetKind.businessObject,
          targetId: 'obj_invoice',
          targetCode: 'Invoice',
          targetName: 'Facture',
          targetDomainId: 'dom_billing',
          targetDomainName: 'Facturation',
          impactLevel: ImpactLevel.low,
          actionType: ImpactActionType.reuse,
          similarityScore: 65,
          rationale: 'Réutilisation de la structure Facture.',
          status: ImpactDecisionStatus.rejected,
        ),
      ],
      risks: const <String>[
        'Synchronisation des numéros de facture séquentiels en multi-tenant',
      ],
    ),
  );

  final feat3 = SpecFeatureSpec(
    id: 'feat_empty',
    code: 'FEAT-03',
    name: 'Tableau de bord accueil',
  );

  return SpecForgeProject(
    id: 'proj_si_impact',
    name: 'Plateforme TPE-PME',
    initialIdea: 'Plateforme de gestion TPE/PME',
    initiatives: <SpecInitiative>[
      SpecInitiative(
        id: 'init_1',
        code: 'INIT-01',
        name: 'Socle & Facturation',
        features: <SpecFeatureSpec>[feat1, feat2, feat3],
      ),
    ],
    activeFeatureId: feat1.id,
    createdAt: now,
    updatedAt: now,
  );
}

QaForgeSpec _qa() {
      final fixtureNominal = QaFixtureSpec(
        id: 'fix_cmd_ok',
        code: 'FIX-001',
        name: 'Commande nominale sous plafond',
        kind: QaFixtureKind.nominal,
        businessObjectId: 'obj_commande',
        personaId: 'persona_adv',
        businessRuleIds: const ['RG-001', 'RG-002'],
        description: 'Commande valide avec 2 lignes et encours respecté.',
        payload: <String, Object?>{
          'numero': 'CMD-2026-001',
          'montantHt': 4200.50,
          'statut': 'brouillon',
          'horodatage': DateTime.utc(2026, 11, 22, 9, 15),
          'lignes': <Map<String, Object?>>[
            {'codeArticle': 'SKU-100', 'quantite': 4},
          ],
        },
        expectedValid: true,
      );

      final fixtureInvalid = QaFixtureSpec(
        id: 'fix_cmd_ko_encours',
        code: 'FIX-002',
        name: 'Commande dépassant le plafond client',
        kind: QaFixtureKind.invalid,
        businessObjectId: 'obj_commande',
        personaId: 'persona_adv',
        businessRuleIds: const ['RG-001'],
        description: 'Montant HT supérieur au plafond autorisé.',
        payload: const <String, Object?>{
          'numero': 'CMD-2026-002',
          'montantHt': 25000,
          'statut': 'brouillon',
        },
        expectedValid: false,
        expectedErrorHint: 'Plafond d’encours client dépassé (RG-001).',
      );

      final scenarioNominal = GherkinScenarioSpec(
        id: 'scn_valider_ok',
        code: 'SCN-001',
        title: 'Validation nominale d’une commande sous plafond',
        tags: const ['smoke', '@@rg 001', '@smoke'],
        steps: [
          GherkinStep(
            id: 'st_1',
            keyword: GherkinStepKeyword.given,
            text: 'une commande brouillon conforme issue de FIX-001',
            dataTable: const [
              ['numero', 'montantHt'],
              ['CMD-2026-001', '4200.50'],
            ],
          ),
          GherkinStep(
            id: 'st_2',
            keyword: GherkinStepKeyword.when,
            text: 'le gestionnaire ADV valide la commande sur SCR-001',
          ),
          GherkinStep(
            id: 'st_3',
            keyword: GherkinStepKeyword.then,
            text: 'la commande passe au statut "validee"',
            docString: '{"statut":"validee"}',
          ),
        ],
        requirementIds: const ['EXF-001'],
        useCaseIds: const ['uc_valider_cmd'],
        businessRuleIds: const ['RG-001'],
        journeyIds: const ['JRN-001'],
        screenIds: const ['SCR-001'],
        fixtureIds: const ['FIX-001'],
      );

      final scenarioOutline = GherkinScenarioSpec(
        id: 'scn_outline_encours',
        code: 'SCN-002',
        title: 'Contrôle paramétré du plafond d’encours',
        isOutline: true,
        tags: const ['@outline', '@rg-001'],
        steps: [
          GherkinStep(
            id: 'ost_1',
            keyword: GherkinStepKeyword.given,
            text: 'un client avec plafond <plafond_eur> EUR',
          ),
          GherkinStep(
            id: 'ost_2',
            keyword: GherkinStepKeyword.when,
            text: 'il soumet une commande de lignes :',
            dataTable: const [
              ['article', 'montant'],
              ['<code_sku>', '<montant_cmd>'],
            ],
          ),
          GherkinStep(
            id: 'ost_3',
            keyword: GherkinStepKeyword.then,
            text: 'la décision retournée est "<decision>"',
            docString: '{"motif": "<motif_attendu>"}',
          ),
        ],
        examples: GherkinExamplesTable(
          headers: const [
            'plafond_eur',
            'code_sku',
            'montant_cmd',
            'decision',
            'motif_attendu',
          ],
          rows: const [
            ['10000', 'SKU-1', '4200', 'validee', 'OK'],
            ['10000', 'SKU-2', '15000', 'rejetee', 'RG-001'],
          ],
        ),
        businessRuleIds: const ['RG-001'],
        fixtureIds: const ['FIX-001', 'FIX-002'],
      );

      final feature = GherkinFeatureSpec(
        id: 'feat_validation_cmd',
        code: 'BDD-001',
        title: 'Validation des commandes clients B2B',
        moduleId: 'mod_ventes',
        personaId: 'persona_adv',
        narrative:
            'En tant que Gestionnaire ADV\nJe veux contrôler le plafond d’encours\nAfin d’éviter tout impayé',
        tags: const ['ventes', '@b2b'],
        backgroundSteps: [
          GherkinStep(
            id: 'bg_1',
            keyword: GherkinStepKeyword.given,
            text: 'le référentiel client B2B est initialisé',
          ),
        ],
        scenarios: [scenarioNominal, scenarioOutline],
      );

      final tddSuite = TddTestSuiteSpec(
        id: 'tdd_encours_suite',
        code: 'TDD-001',
        name: 'Validation plafond encours & calcul lignes',
        layer: TddTargetLayer.domainValidation,
        targetObjectId: 'obj_commande',
        moduleId: 'mod_ventes',
        description: 'Progression Red -> Green -> Refactor sur RG-001 et RG-002.',
        cases: [
          TddTestCaseSpec(
            id: 'tc_1',
            code: 'TC-001',
            order: 1,
            title: 'Autorise la validation lorsque encours + montant <= plafond',
            fixtureId: 'FIX-001',
            arrange: 'Charger FIX-001 avec plafond client = 10 000 EUR',
            act: 'commandeValidator.validate(commande, client)',
            outcomeKind: TddExpectedOutcomeKind.mutatesState,
            assertExpected: 'statut == "validee" sans erreur',
            businessRuleIds: const ['RG-001'],
            requirementIds: const ['EXF-001'],
            screenIds: const ['SCR-001'],
          ),
          TddTestCaseSpec(
            id: 'tc_2',
            code: 'TC-002',
            order: 2,
            title: 'Rejette la validation lorsque encours + montant > plafond',
            fixtureId: 'FIX-002',
            arrange: 'Charger FIX-002 avec montantHt = 25 000 EUR > plafond 10 000 EUR',
            act: 'commandeValidator.validate(commande, client)',
            outcomeKind: TddExpectedOutcomeKind.rejectsWithError,
            assertExpected: 'statut reste "brouillon"',
            expectedErrorMessage: 'Plafond d’encours client dépassé (RG-001).',
            businessRuleIds: const ['RG-001'],
            requirementIds: const ['EXF-001'],
          ),
        ],
      );

      const coherenceIssue = QaCoherenceIssue(
        id: 'qa_coh_1',
        severity: CoherenceSeverity.warning,
        stage: QaForgeStage.qaReviewExport,
        code: 'COH-QA-COV-001',
        title: 'Exigence EXF-002 non couverte',
        description: 'Aucun scénario ne couvre l’export des rejets.',
        targetRef: 'EXF-002',
        suggestion: 'Ajouter un scénario Gherkin dédié à EXF-002.',
        source: 'local',
      );

      final qaSpec = QaForgeSpec(
        currentStage: QaForgeStage.tddSuites,
        gherkinLanguage: GherkinKeywordLanguage.en,
        fixtures: [fixtureNominal, fixtureInvalid],
        features: [feature],
        tddSuites: [tddSuite],
        stageStates: {
          QaForgeStage.testFixtures: QaStageState(
            stage: QaForgeStage.testFixtures,
            status: SpecStageStatus.validated,
            stageSummary: '2 fixtures validées.',
            readyToAdvance: true,
            messages: [
              SpecChatMessage(
                id: 'qa_m1',
                isUser: true,
                text: 'Prépare les fixtures d’encours.',
              ),
            ],
          ),
        },
        coherenceIssues: const [coherenceIssue],
      );


  return qaSpec;
}
SpecForgeProject _full() {
  var p = _buildRichBusinessAndUxProject();
  p = SpecPatchApplier.apply(p, {
    'exampleMappings': [
      {
        'id': 'em_1', 'code': 'EM-001', 'title': 'Remise sur commande', 'targetObjectId': 'obj_commande',
        'useCaseId': 'uc_valider_cmd', 'requirementIds': ['EXF-001'],
        'rules': [
          {
            'id': 'emr_1', 'title': 'Remise 10 % dès 500 EUR', 'category': 'calculation', 'targetObjectIds': ['obj_commande'],
            'examples': [
              {'id': 'ex_1', 'title': 'Au seuil 500 EUR', 'kind': 'boundary', 'given': 'Commande 500 EUR', 'when': 'Validation', 'then': 'Remise 10%', 'inputValues': {'montantHt': 500}, 'expectedOutcome': {'remise': 50}},
            ],
          },
        ],
        'questions': [{'id': 'emq_1', 'question': 'Cumulable avec code promo ?', 'impact': 'Ajoute un champ', 'resolved': false}],
      },
    ],
  }).project;
  p = p.copyWith(
    eventStorming: EventStormingSpec(documents: [
      EventStormingDslCodec.fromYaml(_referenceGestionCommandesYaml, idHint: 'gestion-commandes'),
    ]),
    qaSpec: _qa(),
  );
  final imp = _impactProject();
  final others = imp.initiatives.single.features;
  final first = p.activeFeature.copyWith(impactAnalysis: others.first.impactAnalysis);
  p = p.copyWith(initiatives: [
    p.activeInitiative.copyWith(features: [
      first,
      others[1].copyWith(status: SpecPortfolioStatus.delivered),
      others[2],
    ]),
  ]);
  final seeded = CostAutoSeeder.seedFromProject(p).spec;
  return p.copyWith(costSpec: seeded, projectCostSpec: CostAutoSeeder.seedWholeProject(p).spec);
}

RunCatalog _run() {
  final scope = RunTaskScope(level: RunTaskScopeLevel.service, domainIds: ['dom_sales'], environmentIds: ['env_prod'], serviceIds: ['svc_orders'], itLayers: [ItScopeLayer.backend]);
  return RunCatalog(
    tasks: [
      RunRecurringTask(id: 't1', code: 'RUN-001', title: 'Vérifier les sauvegardes', description: 'Restauration mensuelle à blanc.', scope: scope),
      RunRecurringTask(id: 't2', code: 'RUN-002', title: 'Renouveler les certificats TLS', priority: RunTaskPriority.high, scope: scope),
    ],
    requests: [
      for (final (i, t) in RunRequestType.values.indexed)
        RunRequest(
          id: 'r$i', code: 'REQ-00${i + 1}', title: '${t.label} sur Order Service', description: 'Description de la demande ${i + 1}.',
          type: t, status: RunRequestStatus.values[i],
          impact: RunRequestImpact(business: RunImpactLevel.values[i % 4], technical: RunImpactLevel.values[(i + 1) % 4]),
          risk: RunRequestLevel.values[i % 3], requester: 'Support', tags: const ['prod'], scope: scope,
        ),
    ],
  );
}

void main() {
  testWidgets('rendu', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Future<void> font(String family, List<String> paths) async {
      final loader = FontLoader(family);
      for (final p in paths) {
        loader.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
      }
      await loader.load();
    }
    await font('Roboto', ['C:/Windows/Fonts/segoeui.ttf', 'C:/Windows/Fonts/segoeuib.ttf', 'C:/Windows/Fonts/seguisb.ttf']);
    await font('MaterialIcons', ['C:/dev/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf']);
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final root = Directory('C:/Users/gauth/AppData/Local/Temp/claude/s/442526141009/scratchpad/ws');
    if (root.existsSync()) root.deleteSync(recursive: true);
    root.createSync(recursive: true);
    late SpecForgeController controller;
    await tester.runAsync(() async {
      final store = SpecProjectStore(root);
      await store.saveProject(_impactProject());
      final full = _full();
      await store.saveProject(full);
      await store.setLastActiveProjectId(full.id);
      await DomainCatalogStore(root).save(DomainCatalog.fromJson(_buildRichCatalog().toJson()));
      await RunCatalogStore(root).saveCatalog(_run());
      await AdrCatalogStore(root).saveCatalog(AdrCatalog(records: [
        ArchitectureDecisionRecord(id: 'adr1', number: 1, title: 'Utiliser un bus d’événements', status: AdrStatus.accepted, context: 'Plusieurs services échangent des commandes.', decision: 'Publier les événements sur Kafka.', positiveConsequences: const ['Découplage'], negativeConsequences: const ['Exploitation plus lourde'], risks: const ['Ordre des messages'], optionsConsidered: [AdrOptionConsidered(title: 'Kafka', pros: const ['Débit'], isChosen: true), AdrOptionConsidered(title: 'REST', cons: const ['Couplage'])]),
        ArchitectureDecisionRecord(id: 'adr2', number: 2, title: 'Isoler la facturation', context: 'Règles fiscales propres.', decision: 'Créer un service dédié.'),
      ]));
      await CompanyGlossaryStore(root).saveGlossary(CompanyGlossary(terms: [
        CompanyGlossaryTerm(id: 'g1', term: 'Commande', definition: 'Engagement ferme du client.', synonyms: const ['Ordre'], forbiddenTerms: const ['Achat'], domain: 'Ventes', owner: 'ADV', status: CompanyGlossaryStatus.approved),
        CompanyGlossaryTerm(id: 'g2', term: 'Encours', definition: 'Montant dû non réglé.', domain: 'Finance'),
      ], conventions: const ['Montants HT en EUR']));
      await GlossaryGovernanceStore(root).saveCatalog(GlossaryGovernanceCatalog(rules: [
        GlossaryToxicSynonymRule(id: 'gr1', canonicalTerm: 'Commande', toxicSynonyms: const ['Achat', 'Ordre'], rationale: 'Un seul mot par concept.'),
      ]));
      controller = SpecForgeController(store: store, useInMemorySearchIndex: true, enableAutoSearchIndex: false);
      await controller.initialize();
    });
    addTearDown(controller.dispose);
    debugPrint('PROJET ${controller.project?.name} domaines=${controller.domainCatalog.domains.length}');
    final boundary = GlobalKey();
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
      }
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpWidget(RepaintBoundary(key: boundary, child: SuperSpecForgeApp(controller: controller)));
    await settle();
    Future<void> shot(String name) async {
      Object? e;
      while ((e = tester.takeException()) != null) {
        debugPrint('EXC $name ${e.toString().split('\n').first}');
      }
      await tester.runAsync(() async {
        final image = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 0.625);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('C:/Users/gauth/AppData/Local/Temp/claude/s/442526141009/scratchpad/shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
    Future<void> tabs(String base) async {
      final count = find.byType(Tab).evaluate().length;
      for (var t = 1; t < count && t < 6; t++) {
        final tab = find.byType(Tab);
        if (tab.evaluate().length <= t) break;
        await tester.tap(tab.at(t), warnIfMissed: false);
        await settle();
        await shot('$base-t$t');
      }
    }
    for (final b in [Brightness.values.byName(File('C:/Users/gauth/AppData/Local/Temp/claude/s/442526141009/scratchpad/theme.txt').readAsStringSync().trim())]) {
      final full = b == Brightness.dark;
      tester.platformDispatcher.platformBrightnessTestValue = b;
      await settle();
      var n = 10;
      for (final section in SpecForgeNavSection.values) {
        if (section == SpecForgeNavSection.help) continue;
        if (full && section != SpecForgeNavSection.home) {
          openMenuSection(tester, section);
          await settle();
          await shot('${b.name}-${n++}-_${section.name}');
        }
        for (final page in section.pages) {
          if (page.id.startsWith('git')) continue;
          openMenuPage(tester, page.id);
          await settle();
          final base = '${b.name}-${n++}-${page.id}';
          if (full || page.id == 'architecture_plan' || page.id == 'user_story_wizard') await shot(base);
          Future<void> stages<T>(List<T> values, Future<void> Function(T) go) async {
            for (final (i, v) in values.indexed) {
              go(v).ignore();
              await settle();
              await shot('$base-s${i + 1}');
            }
          }
          switch (page.id) {
            case 'wizard': await stages(SpecForgeStage.values, (v) => controller.goToStage(v));
            case 'ux_wizard': await stages(UxForgeStage.values, (v) => controller.goToUxStage(v));
            case 'qa_wizard': await stages(QaForgeStage.values, (v) => controller.goToQaStage(v));
            case 'cost_wizard': await stages(CostForgeStage.values, (v) => controller.goToCostStage(v));
            default: await tabs(base);
          }
        }
      }
    }
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    await tester.pumpWidget(const SizedBox());
    await settle();
  }, timeout: const Timeout(Duration(seconds: 110)));
}
