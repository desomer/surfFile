import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 12, 2, 18, 0);

  DomainCatalog buildCatalog() => DomainCatalog(
    domains: const [
      FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
        description: 'Gestion complète du cycle de commande client.',
      ),
      FunctionalDomain(
        id: 'dom_billing',
        domainCode: 'billing',
        name: 'Facturation',
      ),
    ],
    microservices: [
      Microservice(
        id: 'svc_orders',
        domainId: 'dom_orders',
        serviceCode: 'order-service',
        name: 'Service Commandes',
        kind: DomainSystemKind.microservice,
        description: 'Orchestre la création et le suivi des commandes.',
        capabilities: [
          SystemCapability(
            id: 'cap_lifecycle',
            code: 'cycle-vie-commande',
            name: 'Cycle de vie commande',
            description: 'Création, confirmation et annulation.',
            strategicType: CapabilityStrategicType.core,
            maturity: CapabilityMaturity.existing,
            owner: 'Squad Commandes',
            linkedSystemIds: const ['svc_stripe'],
            subCapabilities: [
              SystemSubCapability(
                id: 'sub_confirm',
                code: 'confirmation-commande',
                name: 'Confirmation de commande',
                strategicType: CapabilityStrategicType.core,
                maturity: CapabilityMaturity.existing,
                owner: 'Squad Commandes',
                linkedSystemIds: const ['svc_stripe'],
              ),
            ],
          ),
        ],
      ),
      const Microservice(
        id: 'svc_stripe',
        domainId: 'dom_orders',
        serviceCode: 'stripe-psp',
        name: 'Stripe Paiement',
        kind: DomainSystemKind.externalApp,
        vendor: 'Stripe',
      ),
      const Microservice(
        id: 'svc_billing',
        domainId: 'dom_billing',
        serviceCode: 'invoice-service',
        name: 'Service Factures',
        kind: DomainSystemKind.microservice,
      ),
    ],
  );

  group('SystemCapability & DomainCatalog models', () {
    test('round-trip JSON et rétrocompatibilité Microservice sans capabilities', () {
      final catalog = buildCatalog();
      catalog.validate();

      final roundTripped = DomainCatalog.fromJson(catalog.toJson());
      expect(roundTripped.microservices.length, 3);
      final orders = roundTripped.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(orders.capabilities.length, 1);
      expect(orders.capabilities.single.strategicType, CapabilityStrategicType.core);
      expect(orders.capabilities.single.maturity, CapabilityMaturity.existing);
      expect(orders.capabilities.single.owner, 'Squad Commandes');
      expect(orders.capabilities.single.linkedSystemIds, ['svc_stripe']);
      expect(orders.totalSubCapabilitiesCount, 1);

      // Rétrocompatibilité d'un JSON legacy sans champs capabilities/capabilitiesChat
      final legacy = Microservice.fromJson(<String, Object?>{
        'id': 'svc_legacy',
        'domainId': 'dom_orders',
        'serviceCode': 'legacy-svc',
        'name': 'Service Legacy',
      });
      expect(legacy.capabilities, isEmpty);
      expect(legacy.capabilitiesChat, isEmpty);
      expect(legacy.toJson().containsKey('capabilities'), isFalse);
    });

    test('valide unicité des codes et intégrité référentielle linkedSystemIds', () {
      expect(
        () => SystemCapability(
          id: 'cap_1',
          code: 'cap-one',
          name: 'Cap One',
          subCapabilities: [
            SystemSubCapability(id: 's1', code: 'dup-code', name: 'Sub 1'),
            SystemSubCapability(id: 's2', code: 'dup-code', name: 'Sub 2'),
          ],
        ).validate(),
        throwsFormatException,
      );

      // Référence inter-domaine refusée par DomainCatalog.validate()
      final invalidCatalog = buildCatalog().copyWith(
        microservices: [
          for (final s in buildCatalog().microservices)
            if (s.id == 'svc_orders')
              s.copyWith(
                capabilities: [
                  SystemCapability(
                    id: 'cap_bad',
                    code: 'cap-bad',
                    name: 'Cap Bad',
                    linkedSystemIds: const ['svc_billing'],
                  ),
                ],
              )
            else
              s,
        ],
      );
      expect(invalidCatalog.validate, throwsFormatException);
    });

    test('microservicesWithout et SystemsServicesAiAgent nettoient linkedSystemIds et préservent capabilities', () {
      final catalog = buildCatalog();

      // Mise à jour via SystemsServicesAiAgent.applyPatch doit préserver les capabilities
      final updated = SystemsServicesAiAgent.applyPatch(
        catalog,
        domainId: 'dom_orders',
        now: fixedNow,
        patch: <String, Object?>{
          'systems': [
            <String, Object?>{
              'serviceCode': 'order-service',
              'name': 'Service Commandes V2',
              'kind': 'microservice',
            },
          ],
        },
      );
      final ordersAfterUpdate = updated.catalog.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(ordersAfterUpdate.name, 'Service Commandes V2');
      expect(ordersAfterUpdate.capabilities.length, 1);

      // Suppression de stripe-psp nettoie les linkedSystemIds sans casser validate()
      final afterRemove = SystemsServicesAiAgent.applyPatch(
        updated.catalog,
        domainId: 'dom_orders',
        now: fixedNow,
        patch: <String, Object?>{
          'removeSystems': ['stripe-psp'],
        },
      );
      afterRemove.catalog.validate();
      final ordersAfterRemove = afterRemove.catalog.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(ordersAfterRemove.capabilities.single.linkedSystemIds, isEmpty);
      expect(
        ordersAfterRemove.capabilities.single.subCapabilities.single.linkedSystemIds,
        isEmpty,
      );
    });
  });

  group('SystemCapabilitiesAiAgent', () {
    test('applyPatch fusionne capabilities, sous-capabilities et résout linkedSystemIds par serviceCode', () {
      final catalog = buildCatalog();
      final result = SystemCapabilitiesAiAgent.applyPatch(
        catalog,
        domainId: 'dom_orders',
        serviceId: 'svc_orders',
        now: fixedNow,
        patch: <String, Object?>{
          'capabilities': [
            <String, Object?>{
              'code': 'cycle-vie-commande',
              'maturity': 'evolving',
              'subCapabilities': [
                <String, Object?>{
                  'code': 'annulation-commande',
                  'name': 'Annulation de commande',
                  'strategicType': 'supporting',
                  'maturity': 'target',
                  'linkedSystemIds': ['stripe-psp'],
                },
              ],
            },
            <String, Object?>{
              'code': 'suivi-expedition',
              'name': 'Suivi expédition',
              'strategicType': 'supporting',
              'maturity': 'target',
              'owner': 'Squad Logistique',
              'subCapabilities': [
                <String, Object?>{
                  'code': 'notifications-statut',
                  'name': 'Notifications statut',
                  'strategicType': 'generic',
                },
              ],
            },
          ],
        },
      );

      expect(result.hasChanges, isTrue);
      expect(result.addedCapabilities, 1);
      expect(result.updatedCapabilities, 1);
      expect(result.addedSubCapabilities, 2);

      final orders = result.catalog.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(orders.capabilities.length, 2);
      final lifecycle = orders.capabilities.firstWhere(
        (c) => c.code == 'cycle-vie-commande',
      );
      expect(lifecycle.maturity, CapabilityMaturity.evolving);
      // L'ancienne sous-capability est conservée et la nouvelle est ajoutée
      expect(lifecycle.subCapabilities.length, 2);
      final cancelSub = lifecycle.subCapabilities.firstWhere(
        (s) => s.code == 'annulation-commande',
      );
      expect(cancelSub.linkedSystemIds, ['svc_stripe']);

      // Suppression ciblée d'une sous-capability
      final afterSubRemove = SystemCapabilitiesAiAgent.applyPatch(
        result.catalog,
        domainId: 'dom_orders',
        serviceId: 'svc_orders',
        now: fixedNow,
        patch: <String, Object?>{
          'removeSubCapabilities': [
            <String, Object?>{
              'capability': 'cycle-vie-commande',
              'subCapability': 'annulation-commande',
            },
          ],
        },
      );
      expect(afterSubRemove.removedSubCapabilities, 1);
      final lifecycleAfter = afterSubRemove.catalog.microservices
          .firstWhere((s) => s.id == 'svc_orders')
          .capabilities
          .firstWhere((c) => c.code == 'cycle-vie-commande');
      expect(lifecycleAfter.subCapabilities.length, 1);
    });

    test('parseDiscoveryResponse distingue create/update et applyProposals n’applique que la sélection', () {
      final catalog = buildCatalog();
      final rawJson = jsonEncode(<String, Object?>{
        'message': 'Voici 2 propositions structurées pour Service Commandes.',
        'proposals': [
          <String, Object?>{
            'code': 'cycle-vie-commande',
            'name': 'Cycle de vie commande',
            'strategicType': 'core',
            'maturity': 'existing',
            'rationale': 'Enrichissement du cycle existant avec la gestion des retours.',
            'subCapabilities': [
              <String, Object?>{
                'code': 'gestion-retours',
                'name': 'Gestion des retours',
                'strategicType': 'supporting',
                'maturity': 'target',
                'linkedSystemIds': ['stripe-psp'],
                'rationale': 'Nécessaire pour les remboursements post-livraison.',
              },
            ],
          },
          <String, Object?>{
            'code': 'anti-fraude',
            'name': 'Scoring anti-fraude',
            'strategicType': 'generic',
            'maturity': 'target',
            'owner': 'Squad Risque',
            'rationale': 'Protège les commandes de montant élevé.',
            'subCapabilities': [],
          },
        ],
      });

      final discovery = SystemCapabilitiesAiAgent.parseDiscoveryResponse(
        rawJson,
        catalog: catalog,
        domainId: 'dom_orders',
        serviceId: 'svc_orders',
      );
      expect(discovery.proposals.length, 2);
      expect(discovery.proposals[0].action, CapabilityProposalAction.update);
      expect(
        discovery.proposals[0].subCapabilityProposals.single.action,
        CapabilityProposalAction.create,
      );
      expect(
        discovery.proposals[0].subCapabilityProposals.single.subCapability.linkedSystemIds,
        ['svc_stripe'],
      );
      expect(discovery.proposals[1].action, CapabilityProposalAction.create);

      // L'utilisateur ne retient que la première proposition
      final applied = SystemCapabilitiesAiAgent.applyProposals(
        catalog,
        domainId: 'dom_orders',
        serviceId: 'svc_orders',
        selectedProposals: [discovery.proposals.first],
        now: fixedNow,
      );
      final orders = applied.catalog.microservices.firstWhere(
        (s) => s.id == 'svc_orders',
      );
      expect(orders.capabilities.length, 1);
      expect(orders.capabilities.single.subCapabilities.length, 2);
      expect(
        orders.capabilities.single.subCapabilities.any(
          (s) => s.code == 'gestion-retours',
        ),
        isTrue,
      );
    });
  });

  group('SpecForgeToolRegistry — tools Systèmes, Services & Capabilities', () {
    test(
      'list_domain_systems_and_capabilities et inspect_system_capabilities fonctionnent sans projet Spec actif',
      () async {
        final catalog = buildCatalog();
        final registry = SpecForgeToolRegistry.build(
          readProject: () => null,
          readDomainCatalog: () => catalog,
          toolNames: SpecForgeToolRegistry.systemsCapabilitiesToolNames,
        );

        final listCall = VibeToolCall(
          id: 't1',
          name: 'list_domain_systems_and_capabilities',
          arguments: const <String, Object?>{
            'domainCodeOrId': 'orders',
            'strategicType': 'core',
          },
        );
        final listRes = await registry.execute(listCall);
        expect(listRes.isError, isFalse);
        expect(listRes.data['domainCount'], 1);
        expect(listRes.data['systemCount'], 1);
        expect(listRes.data['capabilityCount'], 1);
        expect(listRes.data['subCapabilityCount'], 1);
        expect(
          SpecForgeToolRegistry.summarizeResult(listCall, listRes),
          '1 système(s), 1 cap. (1 sous-cap.) dans 1 domaine(s)',
        );

        final inspectCall = VibeToolCall(
          id: 't2',
          name: 'inspect_system_capabilities',
          arguments: const <String, Object?>{'serviceIdOrCode': 'order-service'},
        );
        final inspectRes = await registry.execute(inspectCall);
        expect(inspectRes.isError, isFalse);
        final sys = inspectRes.data['system'] as Map<String, Object?>;
        expect(sys['serviceCode'], 'order-service');
        final caps = inspectRes.data['capabilities'] as List<Object?>;
        expect(caps.length, 1);
        final firstCap = caps.single as Map<String, Object?>;
        final linked = firstCap['linkedSystems'] as List<Object?>;
        expect(
          (linked.single as Map<String, Object?>)['serviceCode'],
          'stripe-psp',
        );
        expect(
          SpecForgeToolRegistry.summarizeResult(inspectCall, inspectRes),
          'Service Commandes (1 cap., 1 sous-cap.)',
        );

        final missingRes = await registry.execute(
          VibeToolCall(
            id: 't3',
            name: 'inspect_system_capabilities',
            arguments: const <String, Object?>{'serviceIdOrCode': 'inexistant'},
          ),
        );
        expect(missingRes.isError, isTrue);
      },
    );
  });

  group('Liens RG & Use Cases sur Fonctions applicatives (modèle, résolveur & IA)', () {
    DomainCatalog buildCatalogWithDesignArtifacts({
      required BusinessRuleSpec promotedRule,
      required BusinessRuleSpec designOnlyRule,
    }) {
      var contracts = DomainContracts.empty.patch(
        'models:\n  Commande: model\n',
      );
      final entry = contracts.groups.first.children.first;
      contracts = contracts.withBusinessRules(entry.id, [
        promotedRule,
        designOnlyRule,
      ]);

      return DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom_orders',
            domainCode: 'orders',
            name: 'Commandes',
            contracts: contracts,
            useCaseOrchestration: UseCaseOrchestrationSpec(
              useCases: [
                ApplicationUseCaseSpec(
                  id: 'uc_create_order',
                  code: 'UC-001',
                  name: 'CreateOrder',
                  title: 'Créer une commande',
                  serviceId: 'svc_orders',
                ),
                ApplicationUseCaseSpec(
                  id: 'uc_cancel_order',
                  code: 'UC-002',
                  name: 'CancelOrder',
                  title: 'Annuler une commande',
                ),
              ],
            ),
          ),
        ],
        microservices: [
          Microservice(
            id: 'svc_orders',
            domainId: 'dom_orders',
            serviceCode: 'order-service',
            name: 'Service Commandes',
            capabilities: [
              SystemCapability(
                id: 'cap_lifecycle',
                code: 'cycle-vie-commande',
                name: 'Cycle de vie commande',
                subCapabilities: [
                  SystemSubCapability(
                    id: 'sub_create',
                    code: 'creation-commande',
                    name: 'Création de commande',
                    linkedBusinessRuleIds: const ['rg_1'],
                    linkedUseCaseIds: const ['uc_create_order'],
                  ),
                  SystemSubCapability(
                    id: 'sub_cancel',
                    code: 'annulation-commande',
                    name: 'Annulation de commande',
                    linkedBusinessRuleIds: const ['rg_2'],
                    linkedUseCaseIds: const ['uc_cancel_order'],
                  ),
                ],
              ),
              SystemCapability(
                id: 'cap_audit',
                code: 'audit-commandes',
                name: 'Audit des commandes',
                linkedBusinessRuleIds: const ['rg_design_only'],
                linkedUseCaseIds: const ['uc_cancel_order'],
              ),
            ],
          ),
        ],
      );
    }

    test('round-trip JSON et agrégation L1/L2 des linkedBusinessRuleIds et linkedUseCaseIds', () {
      final promotedRule = BusinessRuleSpec(
        id: 'rg_1',
        code: 'RG-001',
        title: 'Montant positif',
      );
      final designOnlyRule = BusinessRuleSpec(
        id: 'rg_design_only',
        code: 'RG-099',
        title: 'Audit horodaté',
      );
      final catalog = buildCatalogWithDesignArtifacts(
        promotedRule: promotedRule,
        designOnlyRule: designOnlyRule,
      );

      final roundTripped = DomainCatalog.fromJson(catalog.toJson());
      final svc = roundTripped.microservices.single;
      final lifecycle = svc.capabilities.firstWhere(
        (c) => c.id == 'cap_lifecycle',
      );
      expect(lifecycle.hasSubCapabilities, isTrue);
      expect(lifecycle.linkedBusinessRuleIds, isEmpty);
      expect(lifecycle.aggregatedBusinessRuleIds, ['rg_1', 'rg_2']);
      expect(lifecycle.aggregatedUseCaseIds, [
        'uc_create_order',
        'uc_cancel_order',
      ]);

      final auditCap = svc.capabilities.firstWhere((c) => c.id == 'cap_audit');
      expect(auditCap.hasSubCapabilities, isFalse);
      expect(auditCap.linkedBusinessRuleIds, ['rg_design_only']);
      expect(auditCap.linkedUseCaseIds, ['uc_cancel_order']);
    });

    test('CapabilityLinksResolver rassemble toutes les RG (promues, non promues, Design-only) et Use Cases', () {
      final promotedRule = BusinessRuleSpec(
        id: 'rg_1',
        code: 'RG-001',
        title: 'Montant positif',
      );
      final unpromotedRule = BusinessRuleSpec(
        id: 'rg_2',
        code: 'RG-002',
        title: 'Délai annulation 24h',
      );
      final otherProjectRule = BusinessRuleSpec(
        id: 'rg_3',
        code: 'RG-003',
        title: 'Plafond fidélité',
      );
      final designOnlyRule = BusinessRuleSpec(
        id: 'rg_design_only',
        code: 'RG-099',
        title: 'Audit horodaté',
      );

      final catalog = buildCatalogWithDesignArtifacts(
        promotedRule: promotedRule,
        designOnlyRule: designOnlyRule,
      );
      final projectA = SpecForgeProject.fromIdea(
        id: 'proj_a',
        name: 'Projet Commandes',
        idea: 'Commandes',
      ).copyWith(businessRules: [promotedRule, unpromotedRule]);
      final projectB = SpecForgeProject.fromIdea(
        id: 'proj_b',
        name: 'Projet Fidélité',
        idea: 'Fidélité',
      ).copyWith(businessRules: [otherProjectRule]);

      final resolved = CapabilityLinksResolver.build(
        catalog: catalog,
        domain: catalog.domains.single,
        service: catalog.microservices.single,
        activeProject: projectA,
        workspaceProjects: [projectA, projectB],
      );

      expect(resolved.businessRules.length, 4);
      expect(resolved.promotedRulesCount, 2);
      expect(resolved.unpromotedRulesCount, 2);

      final r1 = resolved.ruleById('rg_1')!;
      expect(r1.isPromoted, isTrue);
      expect(r1.specProjectId, 'proj_a');
      expect(r1.promotedLocations.single.entryName, 'Commande');

      final r2 = resolved.ruleById('rg_2')!;
      expect(r2.isPromoted, isFalse);
      expect(r2.specProjectId, 'proj_a');

      final r3 = resolved.ruleById('rg_3')!;
      expect(r3.isPromoted, isFalse);
      expect(r3.specProjectId, 'proj_b');

      final rDesign = resolved.ruleById('rg_design_only')!;
      expect(rDesign.isPromoted, isTrue);
      expect(rDesign.hasSpecOrigin, isFalse);

      expect(resolved.useCases.length, 2);
      expect(resolved.useCases.first.useCase.id, 'uc_create_order');
    });

    test('SystemCapabilitiesAiAgent injecte RG/UC dans le prompt et résout les liens sur L2 et L1 sans L2', () {
      final promotedRule = BusinessRuleSpec(
        id: 'rg_1',
        code: 'RG-001',
        title: 'Montant positif',
      );
      final unpromotedRule = BusinessRuleSpec(
        id: 'rg_2',
        code: 'RG-002',
        title: 'Délai annulation 24h',
      );
      final designOnlyRule = BusinessRuleSpec(
        id: 'rg_design_only',
        code: 'RG-099',
        title: 'Audit horodaté',
      );
      final catalog = buildCatalogWithDesignArtifacts(
        promotedRule: promotedRule,
        designOnlyRule: designOnlyRule,
      );
      final project = SpecForgeProject.fromIdea(
        id: 'proj_a',
        name: 'Projet Commandes',
        idea: 'Commandes',
      ).copyWith(businessRules: [promotedRule, unpromotedRule]);

      final prompt = SystemCapabilitiesAiAgent.buildTurnPrompt(
        domain: catalog.domains.single,
        service: catalog.microservices.single,
        catalog: catalog,
        history: const [],
        userInput: 'Relie les RG et Use Cases pertinents.',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        activeProject: project,
        workspaceProjects: [project],
      );
      expect(prompt, contains('UC-001'));
      expect(prompt, contains('RG-001'));
      expect(prompt, contains('[Promue'));
      expect(prompt, contains('[Non promue'));

      // applyPatch résout par code et par id, et ignore les références inventées
      final patched = SystemCapabilitiesAiAgent.applyPatch(
        catalog,
        domainId: 'dom_orders',
        serviceId: 'svc_orders',
        activeProject: project,
        workspaceProjects: [project],
        now: fixedNow,
        patch: <String, Object?>{
          'capabilities': [
            <String, Object?>{
              'code': 'cycle-vie-commande',
              'subCapabilities': [
                <String, Object?>{
                  'code': 'creation-commande',
                  'linkedBusinessRuleIds': ['RG-001', 'rg_2', 'RG-INVENTEE'],
                  'linkedUseCaseIds': ['UC-001', 'UC-INVENTE'],
                },
              ],
            },
            <String, Object?>{
              'code': 'audit-commandes',
              'linkedBusinessRuleIds': ['RG-099'],
              'linkedUseCaseIds': ['CancelOrder'],
            },
          ],
        },
      );

      final svc = patched.catalog.microservices.single;
      final subCreate = svc.capabilities
          .firstWhere((c) => c.code == 'cycle-vie-commande')
          .subCapabilities
          .firstWhere((s) => s.code == 'creation-commande');
      expect(subCreate.linkedBusinessRuleIds, ['rg_1', 'rg_2']);
      expect(subCreate.linkedUseCaseIds, ['uc_create_order']);

      final auditCap = svc.capabilities.firstWhere(
        (c) => c.code == 'audit-commandes',
      );
      expect(auditCap.linkedBusinessRuleIds, ['rg_design_only']);
      expect(auditCap.linkedUseCaseIds, ['uc_cancel_order']);

      // parseDiscoveryResponse + applyProposals conservent aussi les liens
      final discovery = SystemCapabilitiesAiAgent.parseDiscoveryResponse(
        jsonEncode(<String, Object?>{
          'message': 'Proposition avec liens RG & UC.',
          'proposals': [
            <String, Object?>{
              'code': 'facturation-auto',
              'name': 'Facturation automatique',
              'strategicType': 'supporting',
              'maturity': 'target',
              'linkedBusinessRuleIds': ['RG-002'],
              'linkedUseCaseIds': ['UC-002'],
              'rationale': 'Couvre la règle RG-002.',
              'subCapabilities': [],
            },
          ],
        }),
        catalog: catalog,
        domainId: 'dom_orders',
        serviceId: 'svc_orders',
        activeProject: project,
        workspaceProjects: [project],
      );
      expect(
        discovery.proposals.single.capability.linkedBusinessRuleIds,
        ['rg_2'],
      );
      expect(
        discovery.proposals.single.capability.linkedUseCaseIds,
        ['uc_cancel_order'],
      );

      final applied = SystemCapabilitiesAiAgent.applyProposals(
        catalog,
        domainId: 'dom_orders',
        serviceId: 'svc_orders',
        selectedProposals: discovery.proposals,
        activeProject: project,
        workspaceProjects: [project],
        now: fixedNow,
      );
      final factCap = applied.catalog.microservices.single.capabilities
          .firstWhere((c) => c.code == 'facturation-auto');
      expect(factCap.linkedBusinessRuleIds, ['rg_2']);
      expect(factCap.linkedUseCaseIds, ['uc_cancel_order']);
    });
  });
}
