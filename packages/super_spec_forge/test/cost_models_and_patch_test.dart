import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('Modèles Estimation de coût IT, PERT, TCO, AutoSeeder & Exports', () {
    test('CostForgeSpec.empty garde hasContent=false et préserve la rétrocompatibilité JSON', () {
      final project = SpecForgeProject.fromIdea(
        idea: 'Plateforme SaaS de facturation électronique',
        name: 'FacturPro',
        id: 'proj_facturpro',
      );

      expect(project.costSpec, equals(CostForgeSpec.empty));
      expect(project.costSpec.hasContent, isFalse);

      final json = project.toJson();
      expect(json.containsKey('costSpec'), isFalse);

      final reloaded = SpecForgeProject.fromJson(json);
      expect(reloaded.costSpec, equals(CostForgeSpec.empty));
    });

    test('Un gain IA de 90 % est accepté, conservé et appliqué', () async {
      const settings = AiProductivitySettings(
        backendGainPct: 90,
        frontendUxGainPct: 90,
        dataIntegrationGainPct: 90,
        qaTestingGainPct: 90,
        devSecOpsGainPct: 90,
        pmSpecsGainPct: 90,
      );
      final project = SpecForgeProject.fromIdea(
        idea: 'Tester le chiffrage assisté',
        name: 'Projet test',
        id: 'proj_gain_ia',
      ).copyWith(
        costSpec: CostForgeSpec(
          wbsItems: [
            CostWbsItemSpec(
              id: 'wbs_backend',
              title: 'Lot Backend',
            ).withDirectDays(10),
          ],
        ),
      );
      final patched = CostPatchApplier.apply(
        project,
        costPatch: {'aiProductivity': settings.toJson()},
      ).project;
      final reloaded = SpecForgeProject.fromJson(patched.toJson());
      expect(reloaded.costSpec.aiProductivity, settings);
      expect(
        CostCalculator.compute(reloaded.costSpec).fullLot.aiWbsExpectedDays,
        closeTo(1, 1e-6),
      );
      expect(
        () => CostPatchApplier.apply(
          project,
          costPatch: const {
            'aiProductivity': {'backendGainPct': 91},
          },
        ),
        throwsFormatException,
      );

      final registry = SpecForgeToolRegistry.build(
        readProject: () => reloaded,
        toolNames: SpecForgeToolRegistry.costStageToolNames,
      );
      final simulation = await registry.execute(
        VibeToolCall(
          id: 'gain-ia',
          name: 'simulate_cost_scenario',
          arguments: const {'aiGainMultiplier': 2},
        ),
      );
      expect(simulation.isError, isFalse);
      final fullLot = (simulation.data['simulated'] as Map)['fullLot'] as Map;
      expect(fullLot['aiWbsExpectedDays'], 1);
    });

    test('CostWbsItemSpec supporte T-shirt PERT 3 points et charge fixe directe en jours/homme', () {
      final pertItem = CostWbsItemSpec(
        id: 'wbs_1',
        code: 'WBS-001',
        title: 'Moteur de calcul TVA',
        optimisticDays: 2.0,
        mostLikelyDays: 5.0,
        pessimisticDays: 14.0,
      );
      expect(pertItem.isDirectDays, isFalse);
      expect(pertItem.expectedDays, closeTo(6.0, 1e-6));
      expect(pertItem.stdDevDays, closeTo(2.0, 1e-6));

      final directItem = pertItem.withDirectDays(4.5);
      expect(directItem.isDirectDays, isTrue);
      expect(directItem.tshirtSize, CostTShirtSize.custom);
      expect(directItem.expectedDays, closeTo(4.5, 1e-6));
      expect(directItem.stdDevDays, closeTo(0.0, 1e-6));

      final fromShorthand = CostWbsItemSpec.fromJson(const <String, Object?>{
        'id': 'wbs_2',
        'code': 'WBS-002',
        'title': 'Connecteur bancaire',
        'days': 7.5,
      });
      expect(fromShorthand.isDirectDays, isTrue);
      expect(fromShorthand.expectedDays, closeTo(7.5, 1e-6));
    });

    test('CostTShirtSize 2XL et 3XL : defaults, parsing JSON, rétrocompatibilité et costPatch', () {
      expect(
        CostTShirtSize.standardSizes,
        equals(const <CostTShirtSize>[
          CostTShirtSize.xs,
          CostTShirtSize.s,
          CostTShirtSize.m,
          CostTShirtSize.l,
          CostTShirtSize.xl,
          CostTShirtSize.xxl,
          CostTShirtSize.xxxl,
        ]),
      );
      expect(CostTShirtSize.xxl.code, '2XL');
      expect(CostTShirtSize.xxxl.code, '3XL');
      expect(CostTShirtSize.fromJson('2XL'), CostTShirtSize.xxl);
      expect(CostTShirtSize.fromJson('2xl'), CostTShirtSize.xxl);
      expect(CostTShirtSize.fromJson('xxl'), CostTShirtSize.xxl);
      expect(CostTShirtSize.fromJson('3XL'), CostTShirtSize.xxxl);
      expect(CostTShirtSize.fromJson('3xl'), CostTShirtSize.xxxl);
      expect(CostTShirtSize.fromJson('xxxl'), CostTShirtSize.xxxl);

      final default2xl = EnterpriseRateCard.defaults.presetFor(CostTShirtSize.xxl);
      final default3xl = EnterpriseRateCard.defaults.presetFor(CostTShirtSize.xxxl);
      expect(default2xl.optimisticDays, 24.0);
      expect(default2xl.mostLikelyDays, 40.0);
      expect(default2xl.pessimisticDays, 64.0);
      expect(default3xl.optimisticDays, 48.0);
      expect(default3xl.mostLikelyDays, 80.0);
      expect(default3xl.pessimisticDays, 128.0);

      // Rétrocompatibilité : un JSON antérieur contenant XS..XL personnalisés extrapole 2XL et 3XL par doublement
      final legacySpec = CostForgeSpec.fromJson(<String, Object?>{
        'tshirtPresets': <Map<String, Object?>>[
          {'size': 'xs', 'optimisticDays': 0.5, 'mostLikelyDays': 1.0, 'pessimisticDays': 2.0},
          {'size': 's', 'optimisticDays': 1.5, 'mostLikelyDays': 3.0, 'pessimisticDays': 5.0},
          {'size': 'm', 'optimisticDays': 4.0, 'mostLikelyDays': 7.0, 'pessimisticDays': 11.0},
          {'size': 'l', 'optimisticDays': 8.0, 'mostLikelyDays': 14.0, 'pessimisticDays': 22.0},
          {'size': 'xl', 'optimisticDays': 16.0, 'mostLikelyDays': 28.0, 'pessimisticDays': 44.0},
        ],
      });
      expect(legacySpec.tshirtPresets, hasLength(7));
      final extrapolated2xl = legacySpec.presetFor(CostTShirtSize.xxl);
      final extrapolated3xl = legacySpec.presetFor(CostTShirtSize.xxxl);
      expect(extrapolated2xl.optimisticDays, 32.0);
      expect(extrapolated2xl.mostLikelyDays, 56.0);
      expect(extrapolated2xl.pessimisticDays, 88.0);
      expect(extrapolated3xl.optimisticDays, 64.0);
      expect(extrapolated3xl.mostLikelyDays, 112.0);
      expect(extrapolated3xl.pessimisticDays, 176.0);

      // costPatch supporte 2XL / 3XL dans tshirtPresets et wbsItems
      final baseProject = SpecForgeProject.fromIdea(
        idea: 'Core ERP',
        name: 'CoreErp',
        id: 'proj_core_erp',
      );
      final patched = CostPatchApplier.apply(
        baseProject,
        costPatch: const <String, Object?>{
          'tshirtPresets': <Map<String, Object?>>[
            {'size': '2XL', 'optimisticDays': 25.0, 'mostLikelyDays': 42.0, 'pessimisticDays': 70.0},
            {'size': '3XL', 'optimisticDays': 50.0, 'mostLikelyDays': 85.0, 'pessimisticDays': 140.0},
          ],
          'wbsItems': <Map<String, Object?>>[
            {
              'id': 'wbs_big',
              'code': 'WBS-100',
              'title': 'Refonte moteur de facturation',
              'tshirtSize': '2XL',
            },
            {
              'id': 'wbs_huge',
              'code': 'WBS-101',
              'title': 'Migration complète multi-pays',
              'tshirtSize': '3XL',
            },
          ],
        },
      );
      final big = patched.project.costSpec.findWbsItem('WBS-100')!;
      final huge = patched.project.costSpec.findWbsItem('WBS-101')!;
      expect(big.tshirtSize, CostTShirtSize.xxl);
      expect(big.mostLikelyDays, 42.0);
      expect(huge.tshirtSize, CostTShirtSize.xxxl);
      expect(huge.mostLikelyDays, 85.0);
    });

    test('CostCalculator calcule les lots MoSCoW, le gain IA, le Run multi-années et le TCO 1/3/5 ans', () {
      final spec = CostForgeSpec(
        currency: CostCurrency.eur,
        deliveryMode: CostDeliveryMode.inHouse,
        transverseRatios: const TransverseRatioSettings(
          projectManagementPct: 10.0,
          architectureDevOpsPct: 10.0,
          transverseQaPct: 0.0,
          contingencyPct: 10.0,
        ),
        aiProductivity: const AiProductivitySettings(
          enabled: true,
          backendGainPct: 25.0,
          pmSpecsGainPct: 0.0,
          devSecOpsGainPct: 0.0,
        ),
        wbsItems: [
          CostWbsItemSpec(
            id: 'wbs_must',
            code: 'WBS-001',
            title: 'API Commandes',
            discipline: CostDiscipline.backend,
            priority: RequirementPriority.must,
            profileId: 'prof_back',
          ).withDirectDays(20.0),
          CostWbsItemSpec(
            id: 'wbs_should',
            code: 'WBS-002',
            title: 'Reporting avancé',
            discipline: CostDiscipline.backend,
            priority: RequirementPriority.should,
            profileId: 'prof_back',
          ).withDirectDays(12.0),
        ],
        runItems: [
          const CostRunItemSpec(
            id: 'run_cloud',
            code: 'RUN-001',
            name: 'Cluster Kubernetes Prod',
            category: CostRunCategory.cloudInfra,
            environment: CostEnvironmentScope.prod,
            billingCycle: CostBillingCycle.monthly,
            unitCost: 500.0,
            quantity: 1.0,
            annualGrowthPct: 10.0,
          ),
        ],
        riskItems: [
          CostRiskItemSpec(
            id: 'rsk_1',
            code: 'RSK-001',
            title: 'Latence API partenaire',
            probabilityPct: 50.0,
            impactDays: 4.0,
            fixedCostImpact: 1000.0,
            profileId: 'prof_back',
          ),
        ],
      );

      final summary = CostCalculator.compute(spec);
      expect(summary.mvpLot.itemCount, 1);
      expect(summary.v1Lot.itemCount, 2);
      expect(summary.fullLot.classicTotalDays, greaterThan(summary.fullLot.aiTotalDays));
      expect(summary.fullLot.aiSavedDays, greaterThan(0));
      expect(summary.fullLot.aiSavedCost, greaterThan(0));
      expect(summary.monthlyRunYear1, closeTo(500.0, 1e-6));
      expect(summary.yearlyRunYear1, closeTo(6000.0, 1e-6));
      expect(summary.yearlyRunYear2, closeTo(6600.0, 1e-6));
      expect(summary.riskEmvDays, closeTo(2.0, 1e-6));
      expect(summary.tco3Years, greaterThan(summary.tco1Year));
      expect(summary.tco5Years, greaterThan(summary.tco3Years));
    });

    test('CostAutoSeeder, CostPatchApplier et CostMarkdownExporter/CostCsvExporter fonctionnent de bout en bout', () {
      var project = SpecForgeProject.fromIdea(
        idea: 'Portail logistique B2B avec IA prédictive',
        name: 'LogiPulse',
        id: 'proj_logipulse',
      );
      project = project.copyWith(
        cahierDesCharges: SpecCahierDesCharges(
          modules: const [SpecModule(id: 'mod_exp', name: 'Expéditions')],
          functionalRequirements: [
            FunctionalRequirement(
              id: 'ef_1',
              code: 'EF-001',
              title: 'Planifier une tournée',
              moduleId: 'mod_exp',
              priority: RequirementPriority.must,
            ),
            FunctionalRequirement(
              id: 'ef_2',
              code: 'EF-002',
              title: 'Suivre les colis en temps réel',
              moduleId: 'mod_exp',
              priority: RequirementPriority.should,
            ),
          ],
        ),
        eventStorming: EventStormingSpec(
          documents: [
            EventStormDocument(
              id: 'expedition',
              meta: const EventStormMeta(
                domain: 'Logistique',
                boundedContext: 'Expédition',
                date: '2026-11-24',
              ),
              catalog: EventStormCatalog(
                aggregates: const [
                  EventStormCatalogItem(id: 'AGG-COLIS', name: 'Colis'),
                ],
              ),
              flow: [
                EventStormStep(
                  step: 1,
                  command: EventStormCommand(name: 'Expédier le colis'),
                  aggregate: 'AGG-COLIS',
                  domainEvent: EventStormDomainEvent(
                    id: 'EVT-01',
                    name: 'Colis expédié',
                  ),
                  hotspots: const [
                    EventStormHotspot(
                      id: 'HS-01',
                      question: 'Quota API transporteur',
                      severity: EventStormHotspotSeverity.high,
                      owner: 'Architecte',
                      status: EventStormHotspotStatus.open,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );

      final seedRes = CostAutoSeeder.seedFromProject(
        project,
        enterpriseRateCard: EnterpriseRateCard.defaults,
      );
      expect(seedRes.addedWbsCount, greaterThanOrEqualTo(2));
      expect(seedRes.addedRunCount, greaterThan(0));
      expect(seedRes.addedRiskCount, greaterThanOrEqualTo(1));

      project = project.copyWith(costSpec: seedRes.spec);

      // Idempotence : un second appel ne duplique pas les éléments déjà couverts
      final secondSeed = CostAutoSeeder.seedFromProject(project);
      expect(secondSeed.addedWbsCount, 0);
      expect(secondSeed.addedRiskCount, 0);

      // Application d'un costPatch IA
      final patched = CostPatchApplier.apply(
        project,
        costPatch: const <String, Object?>{
          'currency': 'USD',
          'targetUsersCount': 2500,
          'wbsItems': <Map<String, Object?>>[
            {
              'id': 'wbs_sso',
              'code': 'WBS-099',
              'title': 'Intégration SSO SAML',
              'discipline': 'devSecOps',
              'priority': 'must',
              'tshirtSize': 'M',
              'optimisticDays': 2,
              'mostLikelyDays': 4,
              'pessimisticDays': 7,
            },
          ],
        },
      );
      expect(patched.project.costSpec.currency, CostCurrency.usd);
      expect(patched.project.costSpec.targetUsersCount, 2500);
      expect(patched.project.costSpec.findWbsItem('WBS-099'), isNotNull);

      final md = CostMarkdownExporter.export(patched.project);
      expect(md, contains('LogiPulse'));
      expect(md, contains('WBS-099'));
      expect(md, contains('TCO'));

      final csvFiles = CostCsvExporter.exportAllFiles(patched.project);
      expect(csvFiles.keys, containsAll(['cost_summary_tco.csv', 'cost_build_wbs.csv', 'cost_run_opex.csv']));
      expect(csvFiles['cost_build_wbs.csv'], contains('WBS-099'));
    });

    test('CostAutoSeeder.findUncoveredArtifacts recense les écarts avant et après amorçage', () {
      var project = SpecForgeProject.fromIdea(
        idea: 'Gestion des devis',
        name: 'DevisFlow',
        id: 'proj_devis',
      );
      project = project.copyWith(
        cahierDesCharges: SpecCahierDesCharges(
          functionalRequirements: [
            FunctionalRequirement(
              id: 'ef_1',
              code: 'EF-001',
              title: 'Créer un devis',
              priority: RequirementPriority.must,
            ),
          ],
          nonFunctionalRequirements: [
            NonFunctionalRequirement(
              id: 'enf_sec',
              code: 'ENF-001',
              title: 'Chiffrement TLS & AES-256',
              category: NonFunctionalCategory.security,
            ),
          ],
        ),
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_devis',
            name: 'Devis',
            technicalName: 'Devis',
          ),
        ],
        eventStorming: EventStormingSpec(
          documents: [
            EventStormDocument(
              id: 'ventes',
              meta: const EventStormMeta(
                domain: 'Ventes',
                boundedContext: 'Devis',
                date: '2026-11-27',
              ),
              flow: [
                EventStormStep(
                  step: 1,
                  command: EventStormCommand(name: 'Valider le devis'),
                  hotspots: const [
                    EventStormHotspot(
                      id: 'HS-01',
                      question: 'Règle de TVA intracommunautaire',
                      severity: EventStormHotspotSeverity.blocker,
                      status: EventStormHotspotStatus.open,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );

      final beforeGaps = CostAutoSeeder.findUncoveredArtifacts(project);
      expect(beforeGaps.isComplete, isFalse);
      expect(beforeGaps.missingRunBaseline, isTrue);
      expect(beforeGaps.functionalRequirements, hasLength(1));
      expect(beforeGaps.nonFunctionalRequirements, hasLength(1));
      expect(beforeGaps.businessObjects, hasLength(1));
      expect(beforeGaps.eventStormHotspots, hasLength(1));
      expect(beforeGaps.totalUncoveredArtifacts, 4);

      final seeded = CostAutoSeeder.seedFromProject(project);
      final afterGaps = CostAutoSeeder.findUncoveredArtifacts(
        project.copyWith(costSpec: seeded.spec),
      );
      expect(afterGaps.isComplete, isTrue);
      expect(afterGaps.totalUncoveredArtifacts, 0);
      expect(afterGaps.missingRunBaseline, isFalse);
    });

    test('Outils IA FinOps : seed_cost_from_project, run_cost_coherence_audit, simulate_cost_scenario, get_enterprise_rate_card et get_cost_overview', () async {
      var project = SpecForgeProject.fromIdea(
        idea: 'Portail SaaS de gestion de flotte avec assistant IA',
        name: 'FleetAI',
        id: 'proj_fleet_ai',
      );
      project = project.copyWith(
        cahierDesCharges: SpecCahierDesCharges(
          modules: const [SpecModule(id: 'mod_flotte', name: 'Flotte')],
          functionalRequirements: [
            FunctionalRequirement(
              id: 'ef_1',
              code: 'EF-001',
              title: 'Enregistrer un véhicule',
              moduleId: 'mod_flotte',
              priority: RequirementPriority.must,
            ),
            FunctionalRequirement(
              id: 'ef_2',
              code: 'EF-002',
              title: 'Export analytique avancé',
              moduleId: 'mod_flotte',
              priority: RequirementPriority.could,
            ),
          ],
        ),
        eventStorming: EventStormingSpec(
          documents: [
            EventStormDocument(
              id: 'flotte',
              meta: const EventStormMeta(
                domain: 'Flotte',
                boundedContext: 'Véhicules',
                date: '2026-11-27',
              ),
              catalog: EventStormCatalog(
                aggregates: const [
                  EventStormCatalogItem(id: 'AGG-FLOTTE', name: 'Véhicule'),
                ],
              ),
              flow: [
                EventStormStep(
                  step: 1,
                  command: EventStormCommand(name: 'Synchroniser la flotte'),
                  aggregate: 'AGG-FLOTTE',
                  domainEvent: EventStormDomainEvent(
                    id: 'EVT-01',
                    name: 'Flotte synchronisée',
                  ),
                  hotspots: const [
                    EventStormHotspot(
                      id: 'HS-01',
                      question: 'Synchronisation télématique temps réel',
                      severity: EventStormHotspotSeverity.blocker,
                      status: EventStormHotspotStatus.open,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );

      final enterpriseCard = EnterpriseRateCard.defaults.copyWith(
        currency: CostCurrency.chf,
        defaultDeliveryMode: CostDeliveryMode.inHouse,
        profiles: [
          for (final p in EnterpriseRateCard.defaults.profiles)
            if (p.id == 'prof_back')
              p.copyWith(internalDailyRate: 700.0, externalDailyRate: 1100.0)
            else
              p,
        ],
      );

      var updateCount = 0;
      final registry = SpecForgeToolRegistry.build(
        readProject: () => project,
        readEnterpriseRateCard: () => enterpriseCard,
        onUpdateProject: (updated) async {
          updateCount++;
          project = updated;
        },
        toolNames: SpecForgeToolRegistry.costStageToolNames,
      );

      expect(
        registry.declarations.map((d) => d.name),
        containsAll(<String>[
          'get_cost_overview',
          'inspect_cost_item',
          'run_cost_coherence_audit',
          'seed_cost_from_project',
          'simulate_cost_scenario',
          'get_enterprise_rate_card',
          'focus_cost_item',
          'get_example_mapping',
        ]),
      );

      // 1. Prévisualisation dry-run : ne mute pas le projet
      final dryRunRes = await registry.execute(
        VibeToolCall(
          id: 'c1',
          name: 'seed_cost_from_project',
          arguments: const <String, Object?>{'dryRun': true},
        ),
      );
      expect(dryRunRes.isError, isFalse);
      expect(dryRunRes.data['dryRun'], isTrue);
      expect(dryRunRes.data['applied'], isFalse);
      expect(dryRunRes.data['addedWbsCount'], 2);
      expect(dryRunRes.data['addedRiskCount'], 1);
      expect(updateCount, 0);
      expect(project.costSpec.wbsItems, isEmpty);

      // 2. Exécution réelle de l'amorçage non destructif
      final seedRes = await registry.execute(
        VibeToolCall(
          id: 'c2',
          name: 'seed_cost_from_project',
          arguments: const <String, Object?>{'dryRun': false},
        ),
      );
      expect(seedRes.isError, isFalse);
      expect(seedRes.data['applied'], isTrue);
      expect(updateCount, 1);
      expect(project.costSpec.wbsItems, hasLength(2));
      expect(project.costSpec.riskItems, hasLength(1));
      expect(
        SpecForgeToolRegistry.summarizeResult(
          VibeToolCall(id: 'c2', name: 'seed_cost_from_project'),
          seedRes,
        ),
        contains('+2 WBS'),
      );

      // 3. Vérification get_cost_overview (traçabilité + byDiscipline + uncoveredArtifacts)
      final overviewRes = await registry.execute(
        VibeToolCall(id: 'c3', name: 'get_cost_overview'),
      );
      expect(overviewRes.isError, isFalse);
      final wbsList = overviewRes.data['wbsItems'] as List;
      expect(wbsList, hasLength(2));
      expect((wbsList.first as Map)['requirementIds'], isNotEmpty);
      final summary = overviewRes.data['summary'] as Map;
      final fullLot = summary['fullLot'] as Map;
      expect(fullLot['byDiscipline'], isA<Map>());
      expect((fullLot['byDiscipline'] as Map).containsKey('backend'), isTrue);
      final uncovered = overviewRes.data['uncoveredArtifacts'] as Map;
      expect(uncovered['isComplete'], isTrue);

      // 4. Audit de cohérence FinOps filtrable par étape
      project = project.copyWith(
        costSpec: project.costSpec.copyWith(
          runItems: const <CostRunItemSpec>[],
        ),
      );
      final auditRunRes = await registry.execute(
        VibeToolCall(
          id: 'c4',
          name: 'run_cost_coherence_audit',
          arguments: const <String, Object?>{'stage': 'runOpex'},
        ),
      );
      expect(auditRunRes.isError, isFalse);
      expect(auditRunRes.data['stageFilter'], 'runOpex');
      expect((auditRunRes.data['issueCount'] as int), greaterThanOrEqualTo(2));
      expect(
        SpecForgeToolRegistry.summarizeResult(
          VibeToolCall(id: 'c4', name: 'run_cost_coherence_audit'),
          auditRunRes,
        ),
        contains('FinOps'),
      );

      // 5. Simulation « what-if » en lecture seule (ne mute pas le projet)
      final beforeSimSpec = project.costSpec;
      final simRes = await registry.execute(
        VibeToolCall(
          id: 'c5',
          name: 'simulate_cost_scenario',
          arguments: const <String, Object?>{
            'deliveryMode': 'fixedPrice',
            'aiEnabled': false,
            'rateMultiplier': 1.2,
            'excludePriorities': <String>['could'],
          },
        ),
      );
      expect(simRes.isError, isFalse);
      expect(project.costSpec, equals(beforeSimSpec));
      final deltas = simRes.data['deltas'] as Map;
      final simFull = (simRes.data['simulated'] as Map)['fullLot'] as Map;
      expect(simFull['itemCount'], 1);
      expect((deltas['mvpCost'] as Map)['delta'], greaterThan(0));
      expect(
        SpecForgeToolRegistry.summarizeResult(
          VibeToolCall(id: 'c5', name: 'simulate_cost_scenario'),
          simRes,
        ),
        contains('Simulation TCO 3 ans'),
      );

      // 6. Lecture et comparaison de la grille tarifaire d'entreprise
      project = project.copyWith(
        costSpec: project.costSpec.copyWith(
          currency: CostCurrency.eur,
          deliveryMode: CostDeliveryMode.hybrid,
        ),
      );
      final rateCardRes = await registry.execute(
        VibeToolCall(id: 'c6', name: 'get_enterprise_rate_card'),
      );
      expect(rateCardRes.isError, isFalse);
      expect(rateCardRes.data['source'], 'workspace');
      final cmp = rateCardRes.data['projectComparison'] as Map;
      expect(cmp['hasDivergence'], isTrue);
      expect((cmp['currencyDiff'] as Map)['enterprise'], 'CHF');
      expect((cmp['deliveryModeDiff'] as Map)['enterprise'], 'inHouse');
      expect(
        SpecForgeToolRegistry.summarizeResult(
          VibeToolCall(id: 'c6', name: 'get_enterprise_rate_card'),
          rateCardRes,
        ),
        contains('écarts détectés'),
      );

      // 7. Résumés pour get_event_storming & get_example_mapping
      final esRes = await registry.execute(
        VibeToolCall(id: 'c7', name: 'get_event_storming'),
      );
      expect(
        SpecForgeToolRegistry.summarizeResult(
          VibeToolCall(id: 'c7', name: 'get_event_storming'),
          esRes,
        ),
        contains('1 contexte(s)'),
      );
      final emRes = await registry.execute(
        VibeToolCall(id: 'c8', name: 'get_example_mapping'),
      );
      expect(
        SpecForgeToolRegistry.summarizeResult(
          VibeToolCall(id: 'c8', name: 'get_example_mapping'),
          emRes,
        ),
        contains('story(ies)'),
      );
    });
  });

  group('Chiffrage Projet multi-features & Mutualisation des objets métiers', () {
    SpecForgeProject buildMultiFeatureProject({
      bool includeUnitCosts = false,
    }) {
      final now = DateTime.utc(2026, 6, 1);
      final feat1 = SpecFeatureSpec(
        id: 'feat_01',
        code: 'FEAT-01',
        name: 'Simulation & Inscription',
        cahierDesCharges: SpecCahierDesCharges(
          functionalRequirements: [
            FunctionalRequirement(
              id: 'req_simu',
              code: 'EXF-001',
              title: 'Simulation RH initiale',
              priority: RequirementPriority.must,
            ),
          ],
        ),
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_entreprise_f1',
            name: 'Entreprise',
            technicalName: 'Entreprise',
            attributes: [
              BusinessAttribute(
                id: 'attr_siren_1',
                name: 'siren',
                type: BusinessAttributeType.string,
                required: true,
              ),
              BusinessAttribute(
                id: 'attr_rs_1',
                name: 'raisonSociale',
                type: BusinessAttributeType.string,
                required: true,
              ),
            ],
          ),
          BusinessObjectSpec(
            id: 'obj_simu',
            name: 'SimulationRH',
            technicalName: 'SimulationRH',
            attributes: [
              BusinessAttribute(
                id: 'attr_score_1',
                name: 'score',
                type: BusinessAttributeType.number,
                required: true,
              ),
            ],
          ),
        ],
        costSpec: includeUnitCosts
            ? CostForgeSpec(
                wbsItems: [
                  CostWbsItemSpec(
                    id: 'wbs_f1_data',
                    code: 'WBS-001',
                    title: 'Modèle Entreprise',
                    discipline: CostDiscipline.dataModel,
                    priority: RequirementPriority.must,
                    optimisticDays: 2.0,
                    mostLikelyDays: 3.0,
                    pessimisticDays: 5.0,
                    businessObjectIds: const ['obj_entreprise_f1'],
                  ),
                  CostWbsItemSpec(
                    id: 'wbs_f1_back',
                    code: 'WBS-002',
                    title: 'Moteur de simulation RH',
                    discipline: CostDiscipline.backend,
                    priority: RequirementPriority.must,
                    optimisticDays: 3.0,
                    mostLikelyDays: 5.0,
                    pessimisticDays: 8.0,
                    requirementIds: const ['EXF-001'],
                  ),
                ],
                runItems: [
                  CostRunItemSpec(
                    id: 'run_f1_cloud',
                    code: 'RUN-001',
                    name: 'Cloud Production',
                    category: CostRunCategory.cloudInfra,
                    environment: CostEnvironmentScope.prod,
                    unitCost: 200.0,
                  ),
                ],
              )
            : CostForgeSpec.empty,
      );

      final feat2 = SpecFeatureSpec(
        id: 'feat_02',
        code: 'FEAT-02',
        name: 'Compte entreprise & Annuaire',
        cahierDesCharges: SpecCahierDesCharges(
          functionalRequirements: [
            FunctionalRequirement(
              id: 'req_annuaire',
              code: 'EXF-001',
              title: 'Gestion de l’annuaire salariés',
              priority: RequirementPriority.must,
            ),
          ],
        ),
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_entreprise_f2',
            name: 'Entreprise',
            technicalName: 'Entreprise',
            attributes: [
              BusinessAttribute(
                id: 'attr_siren_2',
                name: 'siren',
                type: BusinessAttributeType.string,
                required: true,
              ),
              BusinessAttribute(
                id: 'attr_ape_2',
                name: 'codeApe',
                type: BusinessAttributeType.string,
                required: false,
              ),
            ],
          ),
          BusinessObjectSpec(
            id: 'obj_salarie',
            name: 'Salarié',
            technicalName: 'Salarie',
            attributes: [
              BusinessAttribute(
                id: 'attr_email_2',
                name: 'email',
                type: BusinessAttributeType.string,
                required: true,
              ),
            ],
          ),
        ],
        costSpec: includeUnitCosts
            ? CostForgeSpec(
                wbsItems: [
                  CostWbsItemSpec(
                    id: 'wbs_f2_data_shared',
                    code: 'WBS-001',
                    title: 'Modèle Entreprise (FEAT-02)',
                    discipline: CostDiscipline.dataModel,
                    priority: RequirementPriority.must,
                    optimisticDays: 2.0,
                    mostLikelyDays: 4.0,
                    pessimisticDays: 6.0,
                    businessObjectIds: const ['obj_entreprise_f2'],
                  ),
                  CostWbsItemSpec(
                    id: 'wbs_f2_data_salarie',
                    code: 'WBS-002',
                    title: 'Modèle Salarié',
                    discipline: CostDiscipline.dataModel,
                    priority: RequirementPriority.must,
                    optimisticDays: 1.0,
                    mostLikelyDays: 2.0,
                    pessimisticDays: 4.0,
                    businessObjectIds: const ['obj_salarie'],
                  ),
                  CostWbsItemSpec(
                    id: 'wbs_f2_back',
                    code: 'WBS-003',
                    title: 'API Annuaire Salariés',
                    discipline: CostDiscipline.backend,
                    priority: RequirementPriority.must,
                    optimisticDays: 3.0,
                    mostLikelyDays: 5.0,
                    pessimisticDays: 8.0,
                    requirementIds: const ['EXF-001'],
                  ),
                ],
                runItems: [
                  CostRunItemSpec(
                    id: 'run_f2_cloud',
                    code: 'RUN-001',
                    name: 'Infrastructure Production',
                    category: CostRunCategory.cloudInfra,
                    environment: CostEnvironmentScope.prod,
                    unitCost: 350.0,
                  ),
                ],
              )
            : CostForgeSpec.empty,
      );

      return SpecForgeProject(
        id: 'proj_multi_cost',
        name: 'Plateforme TPE/PME',
        initialIdea: 'Plateforme RH multi-features pour TPE/PME',
        createdAt: now,
        updatedAt: now,
        initiatives: [
          SpecInitiative(
            id: 'init_01',
            code: 'INIT-01',
            name: 'Socle & Onboarding',
            features: [feat1, feat2],
          ),
        ],
        activeFeatureId: 'feat_02',
      );
    }

    test(
      'CostProjectAggregator & CostAutoSeeder.seedWholeProject dédupliquent les objets métiers mutualisés en un seul lot Socle',
      () {
        final project = buildMultiFeatureProject();
        final projection = CostProjectAggregator
            .buildWholeProjectProjectionWithReport(project);

        expect(projection.report.totalScopedFeatures, 2);
        expect(projection.report.rawBusinessObjectDeclarations, 4);
        expect(projection.report.canonicalObjects, hasLength(3));
        expect(projection.report.mutualizedObjects, hasLength(1));
        expect(
          projection.report.mutualizedObjects.single.canonicalObject.name,
          'Entreprise',
        );
        expect(
          projection.report.mutualizedObjects.single.canonicalObject.attributes
              .map((a) => a.name),
          containsAll(<String>['siren', 'raisonSociale', 'codeApe']),
        );
        expect(
          projection.report.mutualizedObjects.single.featureCodes,
          equals(<String>['FEAT-01', 'FEAT-02']),
        );

        final seeded = CostAutoSeeder.seedWholeProject(project);
        final dataLots = seeded.spec.wbsItems
            .where((w) => w.discipline == CostDiscipline.dataModel)
            .toList();
        expect(dataLots, hasLength(3));

        final entrepriseLot = dataLots.firstWhere(
          (w) => w.title.contains('Entreprise'),
        );
        expect(entrepriseLot.isSharedCore, isTrue);
        expect(
          entrepriseLot.featureIds,
          containsAll(<String>['feat_01', 'feat_02']),
        );

        final salarieLot = dataLots.firstWhere(
          (w) => w.title.contains('Salarié'),
        );
        expect(salarieLot.isSharedCore, isFalse);
        expect(salarieLot.featureIds, equals(<String>['feat_02']));

        final breakdown = CostCalculator.computeAllocationBreakdown(
          seeded.spec,
          project,
        );
        expect(breakdown.sharedCore.itemCount, greaterThanOrEqualTo(1));
        expect(breakdown.byFeature, hasLength(2));
        final totalShare =
            breakdown.sharedCore.sharePct +
            breakdown.byFeature.fold<double>(0.0, (s, b) => s + b.sharePct);
        expect(totalShare, closeTo(100.0, 0.1));
      },
    );

    test(
      'CostProjectAggregator.consolidateFromFeatures déduplique les lots Data sur objets mutualisés et le Run partagé (idempotent)',
      () {
        final project = buildMultiFeatureProject(includeUnitCosts: true);
        final result = CostProjectAggregator.consolidateFromFeatures(project);

        expect(result.importedFeatureCount, 2);
        expect(result.mergedDuplicateWbsCount, 1);
        expect(result.deduplicatedBusinessObjectNames, contains('Entreprise'));
        expect(result.savedDaysFromDeduplication, greaterThan(0));
        expect(result.deduplicatedRunCount, 1);
        expect(result.spec.runItems, hasLength(1));
        // Conserve le coût le plus dimensionnant (350 €/mois) sans sommer 200 + 350.
        expect(result.spec.runItems.single.monthlyCost, closeTo(350.0, 0.01));

        // 5 lots bruts -> 4 lots consolidés (le 2e lot Data Entreprise est fusionné).
        expect(result.spec.wbsItems, hasLength(4));
        final entrepriseLot = result.spec.wbsItems.firstWhere(
          (w) => w.discipline == CostDiscipline.dataModel && w.isSharedCore,
        );
        expect(
          entrepriseLot.featureIds,
          containsAll(<String>['feat_01', 'feat_02']),
        );
        // Garde l'effort PERT le plus complet (4.0 nominal de FEAT-02 > 3.0 de FEAT-01).
        expect(entrepriseLot.mostLikelyDays, closeTo(4.0, 0.01));

        // Idempotence : une 2e consolidation ne recrée aucun lot.
        final updatedProject = project.copyWith(projectCostSpec: result.spec);
        final secondPass = CostProjectAggregator.consolidateFromFeatures(
          updatedProject,
        );
        expect(secondPass.addedWbsCount, 0);
        expect(secondPass.spec.wbsItems, hasLength(4));
      },
    );

    test(
      'CostCoherenceAnalyzer détecte COST-OBJECT-DUPLICATED et CostPatchApplier/Exporters supportent le mode Tout le projet',
      () {
        final base = buildMultiFeatureProject();
        final patched = CostPatchApplier.apply(
          base,
          scopeMode: CostWorkspaceScopeMode.wholeProject,
          costPatch: <String, Object?>{
            'wbsItems': <Map<String, Object?>>[
              {
                'id': 'wbs_dup_1',
                'code': 'WBS-001',
                'title': 'Modèle Entreprise A',
                'discipline': 'dataModel',
                'priority': 'must',
                'days': 3.0,
                'businessObjectIds': ['obj_entreprise_f1'],
                'featureIds': ['feat_01'],
                'isSharedCore': true,
              },
              {
                'id': 'wbs_dup_2',
                'code': 'WBS-002',
                'title': 'Modèle Entreprise B',
                'discipline': 'dataModel',
                'priority': 'must',
                'days': 3.0,
                'businessObjectIds': ['Entreprise'],
                'featureIds': ['feat_02'],
              },
            ],
          },
        );
        // Le patch en mode projet n'altère pas le costSpec de la FEAT active.
        expect(patched.project.costSpec.wbsItems, isEmpty);
        expect(patched.project.projectCostSpec.wbsItems, hasLength(2));

        final effective = CostProjectAggregator.resolveEffectiveProject(
          patched.project,
          CostWorkspaceScopeMode.wholeProject,
        );
        final issues = CostCoherenceAnalyzer.analyze(effective);
        expect(
          issues.any((i) => i.code == 'COST-OBJECT-DUPLICATED'),
          isTrue,
        );

        final md = CostMarkdownExporter.export(
          effective,
          rawProject: patched.project,
          scopeMode: CostWorkspaceScopeMode.wholeProject,
        );
        expect(md, contains('Tout le projet'));
        expect(md, contains('Ventilation Build Cible : Socle Mutualisé & Features'));
        expect(md, contains('Entreprise'));

        final csvs = CostCsvExporter.exportAllFiles(
          effective,
          rawProject: patched.project,
          scopeMode: CostWorkspaceScopeMode.wholeProject,
        );
        expect(csvs['cost_build_wbs.csv'], contains('Socle mutualisé'));
        expect(csvs['cost_build_wbs.csv'], contains('Features liées'));
        expect(csvs['cost_summary_tco.csv'], contains('Ventilation Projet'));
      },
    );
  });
}
