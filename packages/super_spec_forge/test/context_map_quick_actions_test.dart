import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/widgets/design/context_map/context_map_wizard_stepper.dart';

void main() {
  test('Catalogue vide : n’affiche pas les actions conditionnelles sans écart', () {
    final emptyCatalog = DomainCatalog();

    final capActions = buildContextMapStageQuickActions(
      stage: ContextMapWizardStage.capabilityMap,
      catalog: emptyCatalog,
      onSendPrompt: (_) {},
    );
    expect(
      capActions.map((a) => a.id),
      isNot(contains('cm-qa-cap-audit-hierarchy')),
    );
    expect(capActions.map((a) => a.id), isNot(contains('cm-qa-cap-maturity')));

    final appActions = buildContextMapStageQuickActions(
      stage: ContextMapWizardStage.applications,
      catalog: emptyCatalog,
      onSendPrompt: (_) {},
    );
    expect(appActions.map((a) => a.id), isNot(contains('cm-qa-app-orphans')));
    expect(
      appActions.map((a) => a.id),
      isNot(contains('cm-qa-app-merge-dups')),
    );
    expect(appActions.map((a) => a.id), contains('cm-qa-app-external-oss'));

    final c4Actions = buildContextMapStageQuickActions(
      stage: ContextMapWizardStage.c4Model,
      catalog: emptyCatalog,
      onSendPrompt: (_) {},
    );
    expect(
      c4Actions.map((a) => a.id),
      isNot(contains('cm-qa-c4-l3-components')),
    );
    expect(c4Actions.map((a) => a.id), contains('cm-qa-c4-actors-ext'));
  });

  test(
    'Catalogue peuplé : expose les actions contextuelles avec compteurs et prompts ciblés sur les 5 étapes',
    () {
      const domain = FunctionalDomain(
        id: 'dom_sales',
        domainCode: 'sales',
        name: 'Ventes',
      );
      final svcLinked = Microservice(
        id: 'svc_orders',
        domainId: 'dom_sales',
        serviceCode: 'orders-api',
        name: 'Orders API',
        capabilities: [
          SystemCapability(
            id: 'fn_order_create',
            code: 'create-order',
            name: 'Création de commande',
          ),
        ],
      );
      const svcOrphan = Microservice(
        id: 'svc_orphan',
        domainId: 'dom_sales',
        serviceCode: 'legacy-batch',
        name: 'Batch Commandes Legacy',
      );
      const svcExternal = Microservice(
        id: 'svc_stripe',
        domainId: 'dom_sales',
        serviceCode: 'stripe-psp',
        name: 'Stripe',
        kind: DomainSystemKind.externalApp,
      );
      final bcOrders = BoundedContext(
        id: 'bc_orders',
        domainId: 'dom_sales',
        code: 'orders',
        name: 'Commandes',
        systemIds: const ['svc_orders'],
        exposedApis: const [
          ExposedApiSpec(
            id: 'api_1',
            name: 'POST /orders',
            endpoint: '/api/v1/orders',
          ),
        ],
      );
      final bcBilling = BoundedContext(
        id: 'bc_billing',
        domainId: 'dom_sales',
        code: 'billing',
        name: 'Facturation',
      );
      final capUnlinked = EnterpriseCapability(
        id: 'ecap_orders',
        code: 'order-management',
        name: 'Gestion des commandes',
        linkedDomainIds: const ['dom_sales'],
      );
      final catalog = DomainCatalog(
        domains: const [domain],
        microservices: [svcLinked, svcOrphan, svcExternal],
        boundedContexts: [bcOrders, bcBilling],
        enterpriseCapabilities: [capUnlinked],
        contextMapRelations: [
          ContextMapRelation(
            id: 'rel_1',
            upstreamContextId: 'bc_orders',
            downstreamContextId: 'bc_billing',
            relationType: DddRelationType.customerSupplier,
          ),
        ],
        c4Architecture: C4ArchitectureSpec(
          containers: const [
            C4ContainerNode(
              id: 'c4_orders_api',
              name: 'Orders API',
              technology: '',
              kind: C4ContainerKind.apiService,
            ),
          ],
          relations: const [
            C4Relation(
              id: 'c4_rel_1',
              sourceId: 'c4_orders_api',
              targetId: 'c4_orders_api',
              label: 'Appelle',
              technology: '',
            ),
          ],
        ),
      );

      final sent = <String>[];

      // Étape 1 : Capability Map
      final capActions = buildContextMapStageQuickActions(
        stage: ContextMapWizardStage.capabilityMap,
        catalog: catalog,
        focusedDomain: domain,
        onSendPrompt: sent.add,
      );
      final alignSyscaps = capActions.firstWhere(
        (a) => a.id == 'cm-qa-cap-align-syscaps',
      );
      expect(alignSyscaps.label, 'Relier aux fonctions (1)');
      expect(
        capActions.firstWhere((a) => a.id == 'cm-qa-cap-align-bc').label,
        'Relier aux BC (1 sans BC)',
      );
      expect(
        capActions.map((a) => a.id),
        containsAll(<String>[
          'cm-qa-cap-audit-hierarchy',
          'cm-qa-cap-maturity',
        ]),
      );

      // Étape 2 : Bounded Contexts (avec BC sélectionné)
      final bcActions = buildContextMapStageQuickActions(
        stage: ContextMapWizardStage.boundedContexts,
        catalog: catalog,
        focusedDomain: domain,
        selectedBoundedContext: bcOrders,
        onSendPrompt: sent.add,
      );
      expect(
        bcActions.firstWhere((a) => a.id == 'cm-qa-bc-ubiquitous').label,
        'Langage ubiquitaire (orders)',
      );
      expect(
        bcActions.firstWhere((a) => a.id == 'cm-qa-bc-align-caps-apps').label,
        'Relier Capabilities & Apps (2)',
      );
      expect(bcActions.map((a) => a.id), contains('cm-qa-bc-boundaries'));

      // Étape 3 : Context Map
      final relActions = buildContextMapStageQuickActions(
        stage: ContextMapWizardStage.contextMap,
        catalog: catalog,
        focusedDomain: domain,
        onSendPrompt: sent.add,
      );
      expect(
        relActions.firstWhere((a) => a.id == 'cm-qa-rel-from-apis').label,
        'Déduire flux des APIs & Events',
      );
      expect(
        relActions.map((a) => a.id),
        containsAll(<String>['cm-qa-rel-risks', 'cm-qa-rel-rationale']),
      );

      // Étape 4 : Applicatifs (1 orphelin interne, Stripe externe exclu)
      final appActions = buildContextMapStageQuickActions(
        stage: ContextMapWizardStage.applications,
        catalog: catalog,
        focusedDomain: domain,
        onSendPrompt: sent.add,
      );
      final orphanAction = appActions.firstWhere(
        (a) => a.id == 'cm-qa-app-orphans',
      );
      expect(orphanAction.label, 'Rattacher 1 orphelin');
      orphanAction.onPressed();
      expect(sent.last, contains('Batch Commandes Legacy'));
      expect(sent.last, isNot(contains('Stripe')));
      expect(
        appActions.map((a) => a.id),
        containsAll(<String>[
          'cm-qa-app-merge-dups',
          'cm-qa-app-cap-matrix',
          'cm-qa-app-external-oss',
        ]),
      );

      // Étape 5 : Modèle C4
      final c4Actions = buildContextMapStageQuickActions(
        stage: ContextMapWizardStage.c4Model,
        catalog: catalog,
        focusedDomain: domain,
        onSendPrompt: sent.add,
      );
      expect(
        c4Actions.firstWhere((a) => a.id == 'cm-qa-c4-l3-components').label,
        'Détailler Composants C4 L3',
      );
      expect(
        c4Actions.firstWhere((a) => a.id == 'cm-qa-c4-tech-security').label,
        'Protocoles & sécurité (2)',
      );
      expect(c4Actions.map((a) => a.id), contains('cm-qa-c4-actors-ext'));
    },
  );
}
