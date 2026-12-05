import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_designer/super_designer.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

SpecForgeProject _buildTwoFeaturesUxProject() {
  final now = DateTime.utc(2026, 4, 20, 12);

  final feat01 = SpecFeatureSpec(
    id: 'feat_01',
    code: 'FEAT-01',
    name: 'Référentiel Clients',
    description: 'Gestion des fiches clients B2B et contacts.',
    vision: SpecVision(
      ideaSummary: 'Centraliser le référentiel clients.',
      personas: [
        SpecPersona(
          id: 'p_commercial',
          name: 'Commercial',
          role: 'Gère son portefeuille clients',
        ),
      ],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      modules: const [SpecModule(id: 'mod_crm', name: 'CRM Clients')],
    ),
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_client',
        name: 'Client',
        technicalName: 'Client',
        aggregateRoot: true,
        attributes: [
          BusinessAttribute(
            id: 'attr_cli_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
          ),
          BusinessAttribute(
            id: 'attr_cli_raison',
            name: 'raisonSociale',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      ),
    ],
    uxSpec: UxForgeSpec(
      currentStage: UxForgeStage.screenBlueprints,
      journeys: [
        UxJourneySpec(
          id: 'jrn_cli',
          code: 'JRN-001',
          name: 'Création fiche client',
          personaId: 'p_commercial',
          steps: const [
            UxJourneyStep(
              id: 's1',
              order: 1,
              title: 'Ouvrir liste clients',
              targetRouteId: 'route_clients',
            ),
          ],
        ),
      ],
      navigation: UxNavigationSpec(
        homeRouteId: 'route_clients',
        visualTheme: UxVisualThemeSeed(accentHex: '#0F766E'),
        routes: [
          UxRouteNode(
            id: 'route_clients',
            path: '/clients',
            title: 'Annuaire Clients',
            moduleId: 'mod_crm',
          ),
        ],
      ),
      screens: [
        UxScreenSpec(
          id: 'scr_clients',
          code: 'SCR-001',
          name: 'Annuaire des clients',
          routeId: 'route_clients',
          pattern: UxScreenPattern.masterDetail,
          primaryObjectId: 'obj_client',
        ),
      ],
      documents: [
        UxDocumentSpec(
          id: 'doc_fiche_client',
          code: 'DOC-001',
          name: 'Fiche synthétique client',
          defaultFileName: 'fiche_client.pdf',
          primaryObjectId: 'obj_client',
        ),
      ],
    ),
  );

  final feat02 = SpecFeatureSpec(
    id: 'feat_02',
    code: 'FEAT-02',
    name: 'Facturation & Relances',
    description: 'Émission des factures mensuelles et suivi des encaissements.',
    targetRelease: 'Lot 2',
    vision: SpecVision(
      ideaSummary: 'Automatiser la facturation récurrente.',
      personas: [
        SpecPersona(
          id: 'p_comptable',
          name: 'Comptable',
          role: 'Émet et rapproche les factures',
        ),
      ],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      modules: const [SpecModule(id: 'mod_billing', name: 'Facturation')],
    ),
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_facture',
        name: 'Facture',
        technicalName: 'Facture',
        aggregateRoot: true,
        attributes: [
          BusinessAttribute(
            id: 'attr_fac_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
          ),
          BusinessAttribute(
            id: 'attr_fac_montant',
            name: 'montantTtc',
            type: BusinessAttributeType.number,
            required: true,
          ),
        ],
      ),
    ],
    uxSpec: UxForgeSpec(currentStage: UxForgeStage.screenBlueprints),
  );

  return SpecForgeProject(
    id: 'proj_erp_multi_feat',
    name: 'ERP Commercial Global',
    initialIdea: 'Plateforme ERP complète couvrant CRM, stock, RH et finance.',
    createdAt: now,
    updatedAt: now,
    activeFeatureId: 'feat_02',
    initiatives: [
      SpecInitiative(
        id: 'init_01',
        code: 'INIT-01',
        name: 'Socle Commercial & Finance',
        features: [feat01, feat02],
      ),
    ],
  );
}

void main() {
  group('UX Feature active vs Tout le projet', () {
    test(
      'UxPromptBuilder injecte explicitement la FEAT active, son périmètre et le résumé UX des features sœurs',
      () {
        final project = _buildTwoFeaturesUxProject();

        final kickoff = UxPromptBuilder.buildStageKickoffPrompt(
          project,
          UxForgeStage.screenBlueprints,
        );
        expect(kickoff, contains('FEAT-02 · Facturation & Relances'));
        expect(kickoff, contains('INIT-01 · Socle Commercial & Finance'));
        expect(
          kickoff,
          contains(
            'Émission des factures mensuelles et suivi des encaissements.',
          ),
        );

        final turnPrompt = UxPromptBuilder.buildTurnPrompt(
          project: project,
          stage: UxForgeStage.screenBlueprints,
          userInput: 'Propose les écrans de cette feature.',
          questioningLevel: VibeQuestioningLevel.none,
          afterAskUserReply: false,
        );
        expect(
          turnPrompt,
          contains('PÉRIMÈTRE DE LA FEATURE ACTIVE & COHÉRENCE INTER-FEATURES'),
        );
        expect(turnPrompt, contains('FEAT-02 · Facturation & Relances'));
        expect(turnPrompt, contains('FEAT-01 · Référentiel Clients'));
        expect(turnPrompt, contains('/clients (Annuaire Clients)'));
        expect(turnPrompt, contains('#0F766E'));
        // Continuité de numérotation inter-features après JRN-001 / SCR-001 / DOC-001.
        expect(turnPrompt, contains('JRN-002'));
        expect(turnPrompt, contains('SCR-002'));
        expect(turnPrompt, contains('DOC-002'));
      },
    );

    test(
      'UxProjectAggregator consolide Tout le projet sans collision et route les écritures vers la bonne FEAT',
      () {
        var project = _buildTwoFeaturesUxProject();
        // Ajoutons aussi sur FEAT-02 une route /clients distincte attachée à un écran
        // pour vérifier la désambiguïsation automatique des chemins non modaux.
        project = project.copyWith(
          uxSpec: UxForgeSpec(
            currentStage: UxForgeStage.screenBlueprints,
            navigation: UxNavigationSpec(
              routes: [
                UxRouteNode(
                  id: 'route_factures',
                  path: '/clients',
                  title: 'Facturation par client',
                ),
              ],
            ),
            screens: [
              UxScreenSpec(
                id: 'scr_factures',
                code: 'SCR-002',
                name: 'Pilotage des factures',
                routeId: 'route_factures',
                primaryObjectId: 'obj_facture',
              ),
            ],
          ),
        );

        final projectionResult =
            UxProjectAggregator.buildWholeProjectProjectionWithOwnership(
              project,
            );
        final projected = projectionResult.projectedProject;
        // La projection consolidée doit passer intégralement validate().
        expect(() => projected.validate(), returnsNormally);
        expect(projected.uxSpec.screens, hasLength(2));
        expect(projected.uxSpec.journeys, hasLength(1));
        expect(projected.uxSpec.documents, hasLength(1));
        expect(projected.businessObjects, hasLength(2));
        expect(
          projectionResult.ownershipMap.ownerOfScreen('scr_clients')?.featureId,
          'feat_01',
        );
        expect(
          projectionResult.ownershipMap
              .ownerOfScreen('scr_factures')
              ?.featureId,
          'feat_02',
        );

        // Modifions l'écran de FEAT-01 ET ajoutons un nouvel écran depuis la vue consolidée
        // alors que FEAT-02 est la feature active :
        final updatedConsolidatedScreens = <UxScreenSpec>[
          for (final s in projected.uxSpec.screens)
            if (s.id == 'scr_clients')
              s.copyWith(name: 'Annuaire Clients B2B Consolidé')
            else
              s,
          UxScreenSpec(
            id: 'scr_relances_new',
            code: 'SCR-003',
            name: 'Relances impayés',
            primaryObjectId: 'obj_facture',
          ),
        ];
        final routed = UxProjectAggregator.applyConsolidatedUxSpecToProject(
          originalProject: project,
          updatedConsolidatedUx: projected.uxSpec.copyWith(
            screens: updatedConsolidatedScreens,
          ),
        );
        expect(() => routed.validate(), returnsNormally);

        final updatedFeat01 = routed.featureById('feat_01')!;
        final updatedFeat02 = routed.featureById('feat_02')!;
        expect(updatedFeat01.uxSpec.screens, hasLength(1));
        expect(
          updatedFeat01.uxSpec.screens.single.name,
          'Annuaire Clients B2B Consolidé',
        );
        // Le nouvel écran créé en vue Tout le projet est rattaché à la FEAT active (FEAT-02) !
        expect(
          updatedFeat02.uxSpec.screens.map((s) => s.id),
          containsAll(<String>['scr_factures', 'scr_relances_new']),
        );
      },
    );

    testWidgets(
      'Wizard UX UI : bascule FEAT en cours ↔ Tout le projet, badges FEAT-xx, changement AppBar et preview SuperDesigner consolidée',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues(const <String, Object>{});
        late Directory tempDir;
        late SpecForgeController controller;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp(
            'spec_ux_feat_scope_test_',
          );
          final store = SpecProjectStore(tempDir);
          final project = _buildTwoFeaturesUxProject();
          await store.saveProject(project);
          controller = SpecForgeController(
            store: store,
            aiService: const GeminiSpecAiService(),
          );
          await controller.openProject(project.id);
        });
        addTearDown(() async {
          controller.dispose();
          await tester.runAsync(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        });

        await tester.pumpWidget(
          SuperSpecForgeApp(controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        // Entrée dans le Wizard UX (FEAT-02 active par défaut, vide d'écrans).
        await tester.tap(find.byKey(const ValueKey('spec-link-ux_wizard')));
        await tester.pumpAndSettle();

        // Le sélecteur de portée UX est présent et positionné sur FEAT-02.
        expect(
          find.byKey(const ValueKey('ux-scope-mode-selector')),
          findsOneWidget,
        );
        expect(controller.uxScopeMode, UxWorkspaceScopeMode.activeFeature);
        expect(
          find.textContaining('Cible active : FEAT-02 · Facturation & Relances'),
          findsOneWidget,
        );
        // La bannière signale que 1 écran existe dans les autres features du projet.
        expect(
          find.byKey(const ValueKey('ux-sibling-items-hint-banner')),
          findsOneWidget,
        );
        expect(find.text('Annuaire des clients'), findsNothing);

        // Bascule en mode « Tout le projet » via le bouton du sélecteur UX.
        await tester.tap(
          find.byKey(const ValueKey('ux-scope-mode-whole-project-btn')),
        );
        await tester.pumpAndSettle();

        expect(controller.uxScopeMode, UxWorkspaceScopeMode.wholeProject);
        // L'écran de FEAT-01 est maintenant affiché avec son badge propriétaire FEAT-01 !
        expect(find.text('Annuaire des clients'), findsWidgets);
        expect(
          find.byKey(const ValueKey('ux-screen-feat-badge-scr_clients')),
          findsOneWidget,
        );

        // Ajoutons un écran à FEAT-02 puis vérifions la preview SuperDesigner consolidée vs FEAT seule.
        await tester.runAsync(() async {
          final currentFeat02 = controller.project!.activeFeature;
          final withFeat02Screen = controller.project!.copyWith(
            uxSpec: currentFeat02.uxSpec.copyWith(
              navigation: UxNavigationSpec(
                routes: [
                  UxRouteNode(
                    id: 'route_factures',
                    path: '/factures',
                    title: 'Factures émises',
                  ),
                ],
              ),
              screens: [
                UxScreenSpec(
                  id: 'scr_factures',
                  code: 'SCR-002',
                  name: 'Suivi des factures',
                  routeId: 'route_factures',
                  primaryObjectId: 'obj_facture',
                ),
              ],
            ),
          );
          await controller.updateProject(withFeat02Screen);
        });
        await tester.pumpAndSettle();

        // En mode Tout le projet, les 2 écrans (FEAT-01 et FEAT-02) sont visibles simultanément.
        expect(find.text('Annuaire des clients'), findsWidgets);
        expect(find.text('Suivi des factures'), findsWidgets);

        // Vérifions que la preview SuperDesigner en mode wholeProject provisionne bien les 2 pages et 2 repos,
        // tandis qu'en mode FEAT seule elle ne provisionne que la FEAT active !
        await tester.runAsync(() async {
          final rawProj = controller.project!;
          final targetScreen = rawProj.activeFeature.uxSpec.screens.single;

          final featOnlySession =
              await UxSuperDesignerPreviewService.prepareSession(
                workspaceRoot: tempDir,
                project: rawProj,
                screen: targetScreen,
                scope: UxSuperDesignerPreviewScope.fullApp,
                wholeProject: false,
              );
          expect(
            featOnlySession.applicationDirectory.path,
            contains('feat-02'),
          );

          final wholeProjSession =
              await UxSuperDesignerPreviewService.prepareSession(
                workspaceRoot: tempDir,
                project: rawProj,
                screen: targetScreen,
                scope: UxSuperDesignerPreviewScope.fullApp,
                wholeProject: true,
              );
          expect(
            wholeProjSession.applicationDirectory.path,
            contains('_whole_project'),
          );
          final registry = createSuperDesignerRegistry();
          final appStore = SandboxedApplicationStore.appearanceStoreFor(
            wholeProjSession.applicationDirectory,
            registry: registry,
          );
          final repoStore = SandboxedApplicationStore.repositoryStoreFor(
            wholeProjSession.applicationDirectory,
          );
          try {
            final loadedAppearance = await appStore.load();
            final paths = loadedAppearance.pageCatalog.pages
                .map((p) => p.path)
                .toList();
            expect(paths, containsAll(<String>['/clients', '/factures']));
            final catalog = await repoStore.catalog();
            expect(catalog.length, greaterThanOrEqualTo(2));
          } finally {
            repoStore.dispose();
            registry.dispose();
          }
        });

        // Retour au mode « FEAT en cours » : seul l'écran de FEAT-02 reste affiché.
        await tester.tap(
          find.byKey(const ValueKey('ux-scope-mode-active-feature-btn')),
        );
        await tester.pumpAndSettle();
        expect(controller.uxScopeMode, UxWorkspaceScopeMode.activeFeature);
        expect(find.text('Suivi des factures'), findsWidgets);
        expect(find.text('Annuaire des clients'), findsNothing);

        // Changement de FEAT active vers FEAT-01 (comme via le menu FEAT de l'AppBar) :
        // la vue UX bascule immédiatement sur les livrables de FEAT-01 !
        await tester.runAsync(() => controller.selectActiveFeature('feat_01'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Cible active : FEAT-01 · Référentiel Clients'),
          findsOneWidget,
        );
        expect(find.text('Annuaire des clients'), findsWidgets);
        expect(find.text('Suivi des factures'), findsNothing);
      },
    );
  });
}
