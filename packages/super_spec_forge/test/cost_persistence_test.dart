import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('Persistance modulaire Git-friendly du volet Coûts IT & Grille TJM Entreprise', () {
    test('EnterpriseRateCardStore sauvegarde, recharge et encode/décode proprement la grille TJM', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_rate_card_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = EnterpriseRateCardStore(tempDir);
      expect(await store.load(), equals(EnterpriseRateCard.defaults));

      final customCard = EnterpriseRateCard.defaults.copyWith(
        currency: CostCurrency.chf,
        hoursPerDay: 8.0,
        defaultDeliveryMode: CostDeliveryMode.timeAndMaterials,
        notes: 'Grille Suisse 2026',
      );
      await store.save(customCard);

      final reloaded = await store.load();
      expect(reloaded, equals(customCard));

      final exported = EnterpriseRateCardStore.encodePrettyJson(customCard);
      expect(EnterpriseRateCardStore.decodeJsonString(exported), equals(customCard));
    });

    testWidgets(
      'EnterpriseRateCardStore.load se termine sous temps simulé quand le fichier est absent',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync('ssf_rate_fake_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        EnterpriseRateCard? loaded;
        EnterpriseRateCardStore(tempDir).load().then((card) => loaded = card);
        await tester.pump();

        expect(loaded, equals(EnterpriseRateCard.defaults));
      },
    );

    test('SpecProjectStore persiste cost/assumptions.json, wbs/, run/, risks/, coherence_issues.json et chats/cost_*.json', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_cost_pers_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = SpecProjectStore(tempDir);
      final baseProject = SpecForgeProject.fromIdea(
        idea: 'ERP industriel modulaire',
        name: 'IndusFlow',
        id: 'proj_indus',
      );
      await store.saveProject(baseProject);

      final sep = Platform.pathSeparator;
      final projectsRoot = Directory('${tempDir.path}${sep}projects');
      final projectDir = projectsRoot.listSync().whereType<Directory>().single;
      final costDir = Directory('${projectDir.path}${sep}cost');
      expect(await costDir.exists(), isFalse);

      final richCost = CostForgeSpec(
        currentStage: CostForgeStage.buildWbs,
        currency: CostCurrency.eur,
        hoursPerDay: 8.0,
        deliveryMode: CostDeliveryMode.fixedPrice,
        targetUsersCount: 500,
        assumptionsNotes: 'Forfait incluant garantie 3 mois',
        wbsItems: [
          CostWbsItemSpec(
            id: 'wbs_a',
            code: 'WBS-001',
            title: 'Gestion des ordres de fabrication',
            discipline: CostDiscipline.backend,
            priority: RequirementPriority.must,
            profileId: 'prof_back',
            optimisticDays: 5,
            mostLikelyDays: 8,
            pessimisticDays: 14,
          ),
        ],
        runItems: const [
          CostRunItemSpec(
            id: 'run_a',
            code: 'RUN-001',
            name: 'Hébergement Cloud Prod',
            category: CostRunCategory.cloudInfra,
            environment: CostEnvironmentScope.prod,
            billingCycle: CostBillingCycle.monthly,
            unitCost: 420.0,
          ),
        ],
        riskItems: [
          CostRiskItemSpec(
            id: 'rsk_a',
            code: 'RSK-001',
            title: 'Interopérabilité automate atelier',
            probabilityPct: 40,
            impactDays: 6,
            mitigation: 'POC protocole OPC-UA dès le sprint 0',
          ),
        ],
        coherenceIssues: const [
          CostCoherenceIssue(
            id: 'iss_cost_1',
            severity: CoherenceSeverity.warning,
            stage: CostForgeStage.runOpex,
            code: 'COST-AI-HINT',
            title: 'Prévoir environnement de pré-production',
            description: 'Aucun poste staging dédié.',
            source: 'ai',
          ),
        ],
        stageStates: <CostForgeStage, CostStageState>{
          CostForgeStage.rateCardAssumptions: CostStageState(
            stage: CostForgeStage.rateCardAssumptions,
            status: SpecStageStatus.validated,
            stageSummary: 'TJM validés.',
            messages: [
              SpecChatMessage(
                id: 'cmsg_1',
                isUser: true,
                text: 'Calibre le forfait.',
              ),
            ],
          ),
        },
      );

      final updatedProject = baseProject.copyWith(costSpec: richCost);
      await store.saveProject(updatedProject);

      expect(await File('${costDir.path}${sep}assumptions.json').exists(), isTrue);
      expect(await Directory('${costDir.path}${sep}wbs').exists(), isTrue);
      expect(await Directory('${costDir.path}${sep}run').exists(), isTrue);
      expect(await Directory('${costDir.path}${sep}risks').exists(), isTrue);
      expect(await File('${costDir.path}${sep}coherence_issues.json').exists(), isTrue);

      final summaries = await store.listProjects();
      expect(summaries.single.wbsItemCount, 1);
      expect(summaries.single.runItemCount, 1);
      expect(summaries.single.currentCostStage, CostForgeStage.buildWbs);

      final reloaded = await store.loadProject(updatedProject.id);
      expect(reloaded, isNotNull);
      expect(reloaded!.costSpec, equals(richCost));
    });

    test(
      'SpecProjectStore persiste project_cost/ et chats/project_cost_*.json séparément des costSpec par FEAT',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'spec_forge_project_cost_test_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
        final projectStore = SpecProjectStore(tempDir);
        final now = DateTime.utc(2026, 6, 10, 12, 0);
        final unitCostFeat1 = CostForgeSpec(
          wbsItems: [
            CostWbsItemSpec(
              id: 'wbs_unit_f1',
              code: 'WBS-001',
              title: 'Lot spécifique FEAT-01',
              discipline: CostDiscipline.backend,
              priority: RequirementPriority.must,
              optimisticDays: 2.0,
              mostLikelyDays: 3.0,
              pessimisticDays: 5.0,
            ),
          ],
        );
        final projectCost = CostForgeSpec(
          currentStage: CostForgeStage.buildWbs,
          currency: CostCurrency.eur,
          targetUsersCount: 500,
          wbsItems: [
            CostWbsItemSpec(
              id: 'wbs_proj_socle',
              code: 'WBS-001',
              title: 'Socle Data Entreprise',
              discipline: CostDiscipline.dataModel,
              priority: RequirementPriority.must,
              optimisticDays: 3.0,
              mostLikelyDays: 5.0,
              pessimisticDays: 8.0,
              businessObjectIds: const ['obj_entreprise'],
              featureIds: const ['feat_01', 'feat_02'],
              isSharedCore: true,
              origin: 'seed',
            ),
          ],
          runItems: [
            CostRunItemSpec(
              id: 'run_proj_prod',
              code: 'RUN-001',
              name: 'Cluster Production Mutualisé',
              category: CostRunCategory.cloudInfra,
              environment: CostEnvironmentScope.prod,
              unitCost: 420.0,
            ),
          ],
          riskItems: [
            CostRiskItemSpec(
              id: 'rsk_proj_01',
              code: 'RSK-001',
              title: 'Risque migration données',
              probabilityPct: 40.0,
              impactDays: 5.0,
              featureIds: const ['feat_01', 'feat_02'],
            ),
          ],
          stageStates: {
            CostForgeStage.buildWbs: CostStageState(
              stage: CostForgeStage.buildWbs,
              status: SpecStageStatus.inProgress,
              messages: [
                SpecChatMessage(
                  id: 'pmsg_1',
                  isUser: true,
                  text: 'Chiffre tout le projet sans doublonner Entreprise.',
                ),
              ],
            ),
          },
        );

        final multiProject = SpecForgeProject(
          id: 'proj_multi_persist',
          name: 'Suite Multi-FEAT',
          initialIdea: 'Application multi-features avec coût projet',
          createdAt: now,
          updatedAt: now,
          projectCostSpec: projectCost,
          initiatives: [
            SpecInitiative(
              id: 'init_01',
              code: 'INIT-01',
              name: 'Initiative 1',
              features: [
                SpecFeatureSpec(
                  id: 'feat_01',
                  code: 'FEAT-01',
                  name: 'Feature 1',
                  costSpec: unitCostFeat1,
                ),
                SpecFeatureSpec(
                  id: 'feat_02',
                  code: 'FEAT-02',
                  name: 'Feature 2',
                ),
              ],
            ),
          ],
          activeFeatureId: 'feat_01',
        );

        await projectStore.saveProject(multiProject);

        final sep = Platform.pathSeparator;
        final projectsRoot = Directory('${tempDir.path}${sep}projects');
        final projDir = projectsRoot.listSync().whereType<Directory>().single;
        expect(
          File('${projDir.path}${sep}project_cost${sep}assumptions.json')
              .existsSync(),
          isTrue,
        );
        expect(
          Directory('${projDir.path}${sep}project_cost${sep}wbs').existsSync(),
          isTrue,
        );
        expect(
          File('${projDir.path}${sep}chats${sep}project_cost_buildWbs.json')
              .existsSync(),
          isTrue,
        );

        final reloaded = await projectStore.loadProject('proj_multi_persist');
        expect(reloaded, isNotNull);
        expect(reloaded!.projectCostSpec, equals(projectCost));
        expect(
          reloaded.projectCostSpec.wbsItems.single.isSharedCore,
          isTrue,
        );
        expect(
          reloaded.projectCostSpec.wbsItems.single.featureIds,
          equals(<String>['feat_01', 'feat_02']),
        );
        expect(
          reloaded.featureById('feat_01')!.costSpec,
          equals(unitCostFeat1),
        );
        expect(reloaded.featureById('feat_02')!.costSpec.hasContent, isFalse);

        final wbsDir = Directory('${projDir.path}${sep}project_cost${sep}wbs');
        final originalPath = wbsDir.listSync().whereType<File>()
            .singleWhere((file) => !file.path.endsWith('${sep}_order.json'))
            .path;
        final updatedCost = projectCost.copyWith(
          wbsItems: [
            projectCost.wbsItems.single.copyWith(code: 'WBS-090', title: 'Socle renommé'),
          ],
        );
        await SpecProjectStore(tempDir).saveProject(
          reloaded.copyWith(projectCostSpec: updatedCost),
        );
        expect(
          wbsDir.listSync().whereType<File>()
              .where((file) => !file.path.endsWith('${sep}_order.json'))
              .map((file) => file.path),
          [originalPath],
        );
        expect(
          (await SpecProjectStore(tempDir).loadProject(multiProject.id))!.projectCostSpec,
          updatedCost,
        );
      },
    );
  });
}
