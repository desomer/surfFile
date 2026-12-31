import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('SpecProjectStore v4 — Initiatives/Features & Migration v3', () {
    test(
      'migre automatiquement un projet v3 sur disque (sans dossier initiatives/) vers Initiative principale > Feature initiale',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('ssf_mig_v3_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final sep = Platform.pathSeparator;
        final projDir = Directory('${tempDir.path}${sep}projects${sep}crm-b2b');
        await Directory('${projDir.path}${sep}spec${sep}business_objects')
            .create(recursive: true);
        await Directory('${projDir.path}${sep}chats').create(recursive: true);

        await SpecStorageIo.writeJsonAtomicallyIfChanged(
          File('${projDir.path}${sep}project.json'),
          <String, Object?>{
            'format': SpecProjectStore.manifestFormat,
            'version': 3,
            'id': 'proj_legacy_v3',
            'name': 'CRM B2B Legacy',
            'initialIdea': 'Pipeline commercial B2B',
            'createdAt': '2026-01-10T10:00:00.000Z',
            'updatedAt': '2026-01-10T12:00:00.000Z',
            'currentStage': 'businessObjects',
          },
          nextTmpId: () => 1,
        );

        await SpecStorageIo.writeJsonAtomicallyIfChanged(
          File('${projDir.path}${sep}spec${sep}lexicon.json'),
          <String, Object?>{
            'format': 'super_spec_forge.lexicon',
            'version': 3,
            'data': SpecLexicon(
              terms: [
                LexiconTerm(
                  id: 't_opp',
                  term: 'Opportunité',
                  definition: 'Affaire commerciale qualifiée',
                ),
              ],
            ).toJson(),
          },
          nextTmpId: () => 2,
        );

        await SpecStorageIo.writeJsonAtomicallyIfChanged(
          File(
            '${projDir.path}${sep}spec${sep}business_objects${sep}opportunity.json',
          ),
          <String, Object?>{
            'format': SpecProjectStore.businessObjectFormat,
            'version': 3,
            'data': BusinessObjectSpec(
              id: 'obj_opp',
              name: 'Opportunité',
              technicalName: 'Opportunity',
            ).toJson(),
          },
          nextTmpId: () => 3,
        );

        final store = SpecProjectStore(tempDir);
        final loaded = await store.loadProject('proj_legacy_v3');
        expect(loaded, isNotNull);
        expect(loaded!.initiatives.length, 1);
        expect(loaded.initiatives.single.id, SpecInitiative.defaultInitiativeId);
        expect(loaded.activeFeature.id, SpecFeatureSpec.defaultFeatureId);
        expect(loaded.currentStage, SpecForgeStage.businessObjects);
        expect(loaded.lexicon.terms.single.term, 'Opportunité');
        expect(loaded.businessObjects.single.technicalName, 'Opportunity');
      },
    );

    test(
      'persiste plusieurs initiatives et features dans initiatives/<slug>/features/<slug>/, gère les suppressions et met à jour SpecProjectSummary',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('ssf_port_v4_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final sep = Platform.pathSeparator;
        final store = SpecProjectStore(tempDir);

        final featCatalog = SpecFeatureSpec.create(
          id: 'feat_cat',
          code: 'FEAT-01',
          name: 'Catalogue Produits',
          description: 'Gestion des articles et tarifs',
          targetRelease: 'MVP',
        ).copyWith(
          businessObjects: [
            BusinessObjectSpec(
              id: 'obj_prod',
              name: 'Produit',
              technicalName: 'Product',
            ),
          ],
        );

        final featCheckout = SpecFeatureSpec.create(
          id: 'feat_chk',
          code: 'FEAT-02',
          name: 'Panier & Paiement',
          description: 'Tunnel d’achat et paiement CB',
          targetRelease: 'MVP',
        ).copyWith(
          businessObjects: [
            BusinessObjectSpec(
              id: 'obj_cart',
              name: 'Panier',
              technicalName: 'Cart',
            ),
            BusinessObjectSpec(
              id: 'obj_pay',
              name: 'Paiement',
              technicalName: 'Payment',
            ),
          ],
          businessRules: [
            BusinessRuleSpec(
              id: 'rg_min',
              code: 'RG-010',
              title: 'Montant minimum de commande',
            ),
          ],
          costSpec: CostForgeSpec(
            wbsItems: [
              CostWbsItemSpec(
                id: 'wbs_1',
                code: 'WBS-01',
                title: 'Intégration Stripe',
                discipline: CostDiscipline.backend,
                optimisticDays: 3,
                mostLikelyDays: 5,
                pessimisticDays: 8,
              ),
            ],
          ),
        );

        final featReturns = SpecFeatureSpec.create(
          id: 'feat_ret',
          code: 'FEAT-03',
          name: 'Gestion des retours SAV',
          targetRelease: 'Lot 2',
          priority: RequirementPriority.should,
        );

        final project = SpecForgeProject.fromIdea(
          id: 'proj_shop',
          name: 'OmniShop',
          idea: 'Plateforme e-commerce omnicanale',
        ).copyWith(
          lexicon: SpecLexicon(
            terms: [
              LexiconTerm(id: 't_sku', term: 'SKU', definition: 'Référence article'),
            ],
          ),
          portfolioChatMessages: [
            SpecChatMessage(
              id: 'pf_1',
              isUser: true,
              text: 'Découpe OmniShop en 2 initiatives',
            ),
          ],
          initiatives: [
            SpecInitiative.create(
              id: 'init_vente',
              code: 'INIT-01',
              name: 'Vente en ligne',
              features: [featCatalog, featCheckout],
            ),
            SpecInitiative.create(
              id: 'init_sav',
              code: 'INIT-02',
              name: 'Après-vente',
              priority: RequirementPriority.should,
              features: [featReturns],
            ),
          ],
          activeFeatureId: 'feat_chk',
        );

        await store.saveProject(project);

        final projPath = '${tempDir.path}${sep}projects${sep}omni-shop--projshop';
        expect(
          await File('$projPath${sep}initiatives${sep}_order.json').exists(),
          isTrue,
        );
        expect(
          await File(
            '$projPath${sep}chats${sep}portfolio_chat.json',
          ).exists(),
          isTrue,
        );
        expect(
          await File(
            '$projPath${sep}initiatives${sep}init-01-vente-en-ligne${sep}features${sep}feat-02-panier-paiement${sep}spec${sep}business_objects${sep}payment.json',
          ).exists(),
          isTrue,
        );

        // Vérification du résumé listProjects().
        final summaries = await store.listProjects();
        expect(summaries.length, 1);
        expect(summaries.single.initiativeCount, 2);
        expect(summaries.single.specFeatureCount, 3);
        expect(summaries.single.activeFeatureName, 'Panier & Paiement');
        expect(summaries.single.objectCount, 3);
        expect(summaries.single.ruleCount, 1);

        // Rechargement complet dans une nouvelle instance de store.
        final freshStore = SpecProjectStore(tempDir);
        final reloaded = await freshStore.loadProject('proj_shop');
        expect(reloaded, isNotNull);
        expect(reloaded, equals(project));

        // Suppression de la 2e initiative : son sous-dossier est élagué proprement.
        final withoutSav = reloaded!.copyWith(
          initiatives: [reloaded.initiatives.first],
        );
        await freshStore.saveProject(withoutSav);
        expect(
          await Directory(
            '$projPath${sep}initiatives${sep}init-02-apres-vente',
          ).exists(),
          isFalse,
        );
      },
    );

    test(
      'conserve les chemins du portefeuille et les artefacts des features transférées',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('ssf_stable_move_');
        addTearDown(() => tempDir.delete(recursive: true));
        final sep = Platform.pathSeparator;
        final store = SpecProjectStore(tempDir);
        final moved = SpecFeatureSpec.create(
          id: 'feat_payment',
          code: 'FEAT-01',
          name: 'Paiement',
        ).copyWith(
          businessObjects: [
            BusinessObjectSpec(id: 'obj_payment', name: 'Paiement', technicalName: 'Payment'),
          ],
        );
        final movedWithCollision = SpecFeatureSpec.create(
          id: 'feat_billing',
          code: 'FEAT-02',
          name: 'Facturation',
        );
        final source = SpecInitiative.create(
          id: 'init_source',
          code: 'INIT-01',
          name: 'Source',
          features: [moved, movedWithCollision],
        );
        final resident = SpecFeatureSpec.create(
          id: 'feat_resident',
          code: 'FEAT-03',
          name: 'Clients',
        );
        final target = SpecInitiative.create(
          id: 'init_target',
          code: 'INIT-02',
          name: 'Destination',
          features: [resident],
        );
        final project = SpecForgeProject.fromIdea(idea: 'Portefeuille').copyWith(
          initiatives: [source, target],
          activeFeatureId: moved.id,
        );
        await store.saveProject(project);

        final root = '${tempDir.path}${sep}projects$sep'
            '${(await store.listProjects()).single.folderName}${sep}initiatives';
        final from = '$root${sep}init-01-source';
        final to = '$root${sep}init-02-destination${sep}features';
        final artifact = File(
          '$from${sep}features${sep}feat-01-paiement${sep}spec'
          '${sep}business_objects${sep}payment.json',
        );
        await artifact.rename('${artifact.parent.path}${sep}mon-paiement.json');
        await Directory('$to${sep}feat-03-clients').rename(
          '$to${sep}FEAT-02-FACTURATION',
        );

        final reopened = SpecProjectStore(tempDir);
        final before = (await reopened.loadProject(project.id))!;
        final previous = before.featureById(moved.id)!;
        final updated = before.copyWith(
          initiatives: [
            before.initiatives.last.copyWith(
              code: 'INIT-05',
              name: 'Nouveau libellé',
              features: [
                before.featureById(resident.id)!.copyWith(name: 'Clients renommés'),
                before.featureById(movedWithCollision.id)!.copyWith(name: 'Factures'),
                previous.copyWith(
                  code: 'FEAT-10',
                  name: 'Règlement',
                  businessObjects: [
                    previous.businessObjects.single.copyWith(technicalName: 'Settlement'),
                  ],
                ),
              ],
            ),
          ],
        );
        await reopened.saveProject(updated);
        expect(await Directory(from).exists(), isFalse);
        expect(await Directory('$to${sep}FEAT-02-FACTURATION').exists(), isTrue);
        expect(await Directory('$to${sep}feat-02-facturation__tbilling').exists(), isTrue);
        final movedFile = File(
          '$to${sep}feat-01-paiement${sep}spec'
          '${sep}business_objects${sep}mon-paiement.json',
        );
        expect(await movedFile.exists(), isTrue);
        expect(await movedFile.readAsString(), contains('Settlement'));
        expect(await SpecProjectStore(tempDir).loadProject(project.id), updated);
      },
    );

    test(
      'persiste et recharge disabledSpecStages par feature (multi-features et feature initiale seule)',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('ssf_opt_stages_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
        final store = SpecProjectStore(tempDir);

        // 1. Cas single default feature (persisté dans project.json).
        final single = SpecForgeProject.fromIdea(
          id: 'proj_single_opt',
          name: 'SingleOpt',
          idea: 'Projet simple sans Event Storming',
        ).copyWith(disabledSpecStages: const {SpecForgeStage.eventStorming});
        await store.saveProject(single);

        final reloadedSingle = await SpecProjectStore(
          tempDir,
        ).loadProject('proj_single_opt');
        expect(reloadedSingle, isNotNull);
        expect(
          reloadedSingle!.activeFeature.disabledSpecStages,
          const {SpecForgeStage.eventStorming},
        );

        // 2. Cas multi-features avec choix distincts par feature (persisté dans feature.json).
        final now = DateTime.utc(2026, 6, 1);
        final multi = SpecForgeProject(
          id: 'proj_multi_opt',
          name: 'MultiOpt',
          initialIdea: 'Projet multi-features',
          createdAt: now,
          updatedAt: now,
          initiatives: [
            SpecInitiative(
              id: 'init_core',
              code: 'INIT-01',
              name: 'Core',
              features: [
                SpecFeatureSpec.create(
                  id: 'feat_a',
                  code: 'FEAT-01',
                  name: 'Feature complète',
                ),
                SpecFeatureSpec.create(
                  id: 'feat_b',
                  code: 'FEAT-02',
                  name: 'Feature rapide',
                  disabledSpecStages: const {
                    SpecForgeStage.eventStorming,
                    SpecForgeStage.exampleMapping,
                  },
                ),
              ],
            ),
          ],
          activeFeatureId: 'feat_b',
        );
        await store.saveProject(multi);

        final reloadedMulti = await SpecProjectStore(
          tempDir,
        ).loadProject('proj_multi_opt');
        expect(reloadedMulti, isNotNull);
        expect(reloadedMulti!.featureById('feat_a')!.disabledSpecStages, isEmpty);
        expect(
          reloadedMulti.featureById('feat_b')!.disabledSpecStages,
          const {SpecForgeStage.eventStorming, SpecForgeStage.exampleMapping},
        );
      },
    );

    test(
      'selectActiveFeature utilise le fast-path saveProject (ne réécrit pas les dossiers features), ne déclenche pas de double notifyListeners pour isSaving et recharge fidèlement via Isolate',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('ssf_fastpath_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final store = SpecProjectStore(tempDir);
        final now = DateTime.utc(2026, 7, 1);
        final project = SpecForgeProject(
          id: 'proj_fastpath',
          name: 'Projet Multi-FEAT',
          initialIdea: 'Test fast-path ouverture FEAT',
          createdAt: now,
          updatedAt: now,
          initiatives: [
            for (var i = 0; i < 2; i++)
              SpecInitiative(
                id: 'init_$i',
                code: 'INIT-0${i + 1}',
                name: 'Initiative $i',
                features: [
                  for (var f = 0; f < 3; f++)
                    SpecFeatureSpec(
                      id: 'feat_${i}_$f',
                      code: 'FEAT-0${i * 3 + f + 1}',
                      name: 'Feature $i-$f',
                      vision: SpecVision(ideaSummary: 'Vision $i-$f'),
                    ),
                ],
              ),
          ],
          activeFeatureId: 'feat_0_0',
        );

        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await store.saveProject(project);
        await controller.initialize(restoreLastProject: true);
        expect(controller.project?.activeFeatureId, 'feat_0_0');

        // Vérifie la préservation d'identité des initiatives sur selectFeature.
        final beforeSwitch = controller.project!;
        final orderFile = File(
          '${tempDir.path}${Platform.pathSeparator}projects${Platform.pathSeparator}${(await store.listProjects()).single.folderName}${Platform.pathSeparator}initiatives${Platform.pathSeparator}_order.json',
        );
        expect(await orderFile.exists(), isTrue);
        final orderMtimeBefore = (await orderFile.stat()).modified;

        // Attend un léger délai afin qu'une éventuelle réécriture change le mtime.
        await Future<void>.delayed(const Duration(milliseconds: 25));

        var controllerNotifications = 0;
        var savingChanges = 0;
        controller.addListener(() => controllerNotifications++);
        controller.isSavingListenable.addListener(() => savingChanges++);

        await controller.selectActiveFeature('feat_1_2');

        expect(controller.project?.activeFeatureId, 'feat_1_2');
        expect(
          controller.project!.initiatives.length,
          beforeSwitch.initiatives.length,
        );
        for (var i = 0; i < beforeSwitch.initiatives.length; i++) {
          expect(
            identical(
              beforeSwitch.initiatives[i],
              controller.project!.initiatives[i],
            ),
            isTrue,
          );
        }
        // Une notification pour la feature active et une pour la mise à jour
        // des projets récents ; les transitions isSaving restent séparées.
        expect(controllerNotifications, 2);
        expect(savingChanges, 2);
        // initiatives/_order.json n'a pas été réécrit par selectActiveFeature.
        expect((await orderFile.stat()).modified, orderMtimeBefore);

        // Recharge depuis un store vierge (6 features >= seuil => Isolate.run).
        final reloaded = await SpecProjectStore(
          tempDir,
        ).loadProject('proj_fastpath');
        expect(reloaded, isNotNull);
        expect(reloaded!.activeFeatureId, 'feat_1_2');
        expect(reloaded.totalFeatureCount, 6);
        expect(reloaded.featureById('feat_1_2')!.vision.ideaSummary, 'Vision 1-2');
      },
    );
  });
}
