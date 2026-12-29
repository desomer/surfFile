import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  group('Validation d’étape conditionnée au contenu réel (Modèles)', () {
    test(
      'SpecForgeProject : naviguer sur des étapes vides ne les valide jamais, même avec ideaSummary auto-rempli',
      () {
        var project = SpecForgeProject.fromIdea(
          idea: 'Suivi de chantier pour artisans',
          name: 'ChantierPro',
        );

        expect(project.hasStageContent(SpecForgeStage.vision), isFalse);
        expect(project.isStageValidated(SpecForgeStage.vision), isFalse);

        // Parcours complet des étapes 1 -> 9 sans contenu réel.
        for (final stage in SpecForgeStage.values.skip(1)) {
          final previous = project.currentStage;
          project = project.moveToStage(stage, validateCurrentStage: true);
          expect(project.currentStage, stage);
          expect(
            project.stageStateFor(previous).status,
            isNot(SpecStageStatus.validated),
            reason: 'L’étape vide ${previous.name} ne doit pas être validée.',
          );
          expect(project.isStageValidated(previous), isFalse);
        }

        // Ajout d’un contenu réel au Cadrage (objectif) puis avance -> validé.
        project = project
            .moveToStage(SpecForgeStage.vision)
            .copyWith(
              vision: project.vision.copyWith(
                objectives: const ['Réduire de 30% les retards de facturation'],
              ),
            );
        expect(project.hasStageContent(SpecForgeStage.vision), isTrue);

        project = project.moveToStage(
          SpecForgeStage.lexicon,
          validateCurrentStage: true,
        );
        expect(
          project.stageStateFor(SpecForgeStage.vision).status,
          SpecStageStatus.validated,
        );
        expect(project.isStageValidated(SpecForgeStage.vision), isTrue);

        // Si le contenu est supprimé ultérieurement, isStageValidated repasse à false
        // et moveToStage rétrograde le statut en inProgress.
        project = project
            .moveToStage(SpecForgeStage.vision)
            .copyWith(
              vision: SpecVision(ideaSummary: project.initialIdea),
            );
        expect(project.isStageValidated(SpecForgeStage.vision), isFalse);

        project = project.moveToStage(
          SpecForgeStage.lexicon,
          validateCurrentStage: true,
        );
        expect(
          project.stageStateFor(SpecForgeStage.vision).status,
          SpecStageStatus.inProgress,
        );
      },
    );

    test(
      'UxForgeSpec : exige un contenu réel par étape avant validation',
      () {
        var ux = UxForgeSpec.empty;

        ux = ux.moveToStage(
          UxForgeStage.iaNavigation,
          validateCurrentStage: true,
        );
        expect(
          ux.stageStateFor(UxForgeStage.userJourneys).status,
          isNot(SpecStageStatus.validated),
        );
        expect(ux.isStageValidated(UxForgeStage.userJourneys), isFalse);

        ux = ux
            .moveToStage(UxForgeStage.userJourneys)
            .copyWith(
              journeys: [
                UxJourneySpec(
                  id: 'jrn_1',
                  code: 'JRN-001',
                  name: 'Création de devis',
                ),
              ],
            )
            .moveToStage(
              UxForgeStage.iaNavigation,
              validateCurrentStage: true,
            );
        expect(
          ux.stageStateFor(UxForgeStage.userJourneys).status,
          SpecStageStatus.validated,
        );
        expect(ux.isStageValidated(UxForgeStage.userJourneys), isTrue);

        // Étape 2 vide -> passer à l'étape 3 ne valide pas l'étape 2.
        ux = ux.moveToStage(
          UxForgeStage.screenBlueprints,
          validateCurrentStage: true,
        );
        expect(
          ux.stageStateFor(UxForgeStage.iaNavigation).status,
          isNot(SpecStageStatus.validated),
        );
      },
    );

    test(
      'QaForgeSpec : exige un contenu réel par étape avant validation',
      () {
        var qa = QaForgeSpec.empty;

        qa = qa.moveToStage(
          QaForgeStage.gherkinFeatures,
          validateCurrentStage: true,
        );
        expect(
          qa.stageStateFor(QaForgeStage.testFixtures).status,
          isNot(SpecStageStatus.validated),
        );
        expect(qa.isStageValidated(QaForgeStage.testFixtures), isFalse);

        qa = qa
            .moveToStage(QaForgeStage.testFixtures)
            .copyWith(
              fixtures: [
                QaFixtureSpec(
                  id: 'fix_1',
                  code: 'FIX-001',
                  name: 'Commande nominale',
                ),
              ],
            )
            .moveToStage(
              QaForgeStage.gherkinFeatures,
              validateCurrentStage: true,
            );
        expect(
          qa.stageStateFor(QaForgeStage.testFixtures).status,
          SpecStageStatus.validated,
        );
        expect(qa.isStageValidated(QaForgeStage.testFixtures), isTrue);
      },
    );

    test(
      'CostForgeSpec : valeurs par défaut TJM ne valident pas l’étape 1 ; un vrai contenu oui',
      () {
        var cost = CostForgeSpec.empty;

        expect(cost.hasStageContent(CostForgeStage.rateCardAssumptions), isFalse);
        cost = cost.moveToStage(
          CostForgeStage.buildWbs,
          validateCurrentStage: true,
        );
        expect(
          cost.stageStateFor(CostForgeStage.rateCardAssumptions).status,
          isNot(SpecStageStatus.validated),
        );
        expect(
          cost.isStageValidated(CostForgeStage.rateCardAssumptions),
          isFalse,
        );

        // Personnalisation d'une hypothèse -> étape 1 validable.
        cost = cost
            .moveToStage(CostForgeStage.rateCardAssumptions)
            .copyWith(assumptionsNotes: 'TJM négociés Q4 2026')
            .moveToStage(
              CostForgeStage.buildWbs,
              validateCurrentStage: true,
            );
        expect(
          cost.stageStateFor(CostForgeStage.rateCardAssumptions).status,
          SpecStageStatus.validated,
        );
        expect(
          cost.isStageValidated(CostForgeStage.rateCardAssumptions),
          isTrue,
        );

        // Étape 2 vide -> passer à l'étape 3 ne valide pas buildWbs.
        cost = cost.moveToStage(
          CostForgeStage.runOpex,
          validateCurrentStage: true,
        );
        expect(
          cost.stageStateFor(CostForgeStage.buildWbs).status,
          isNot(SpecStageStatus.validated),
        );
      },
    );
  });

  group('Rendu visuel des 4 steppers : jamais « terminé » sans contenu', () {
    testWidgets(
      'SpecWizardStepper : changer d’étape sans contenu n’affiche aucune coche ; un contenu affiche la coche',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var project = SpecForgeProject.fromIdea(
          idea: 'Gestion des factures',
          name: 'FactuPro',
        );
        // Simule aussi un ancien projet persisté avec statut validated sur une étape vide.
        project = project.withStageState(
          project
              .stageStateFor(SpecForgeStage.specifications)
              .copyWith(status: SpecStageStatus.validated),
        );

        late StateSetter setHostState;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return SpecWizardStepper(
                    project: project,
                    onSelectStage: (stage) => setState(() {
                      project = project.moveToStage(
                        stage,
                        validateCurrentStage:
                            stage.index > project.currentStage.index,
                      );
                    }),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Même persistée en validated, l’étape specifications vide n’affiche pas de coche.
        expect(find.byIcon(Icons.check_rounded), findsNothing);

        // Clic sur l’étape 2 (Lexique) puis l’étape 3 (Cahier des charges) sans contenu.
        await tester.tap(
          find.byKey(const ValueKey('spec-step-tile-lexicon')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-step-tile-specifications')),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.check_rounded), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('spec-step-tile-vision')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );

        // Ajout d’un terme au Lexique, puis passage à l’étape suivante -> coche visible sur Lexique.
        setHostState(() {
          project = project
              .moveToStage(SpecForgeStage.lexicon)
              .copyWith(
                lexicon: SpecLexicon(
                  terms: [
                    LexiconTerm(
                      id: 'term_facture',
                      term: 'Facture',
                      definition: 'Document comptable émis au client.',
                    ),
                  ],
                ),
              );
        });
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('spec-step-tile-specifications')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('spec-step-tile-lexicon')),
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'UxWizardStepper, QaWizardStepper et CostWizardStepper : pas de coche sans contenu, coche avec contenu',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 480));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var project = SpecForgeProject.fromIdea(
          idea: 'Portail client',
          name: 'ClientHub',
        );

        late StateSetter setHostState;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return Column(
                    children: [
                      UxWizardStepper(
                        project: project,
                        onSelectStage: (stage) => setState(() {
                          project = project.copyWith(
                            uxSpec: project.uxSpec.moveToStage(
                              stage,
                              validateCurrentStage:
                                  stage.index > project.uxSpec.currentStage.index,
                            ),
                          );
                        }),
                      ),
                      QaWizardStepper(
                        project: project,
                        onSelectStage: (stage) => setState(() {
                          project = project.copyWith(
                            qaSpec: project.qaSpec.moveToStage(
                              stage,
                              validateCurrentStage:
                                  stage.index > project.qaSpec.currentStage.index,
                            ),
                          );
                        }),
                      ),
                      CostWizardStepper(
                        project: project,
                        onSelectStage: (stage) => setState(() {
                          project = project.copyWith(
                            costSpec: project.costSpec.moveToStage(
                              stage,
                              validateCurrentStage:
                                  stage.index >
                                  project.costSpec.currentStage.index,
                            ),
                          );
                        }),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Navigation avant sur les 3 steppers alors que les étapes 1 sont vides.
        await tester.tap(
          find.byKey(const ValueKey('ux-step-tile-iaNavigation')),
        );
        await tester.tap(
          find.byKey(const ValueKey('qa-step-tile-gherkinFeatures')),
        );
        await tester.tap(
          find.byKey(const ValueKey('cost-step-buildWbs')),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.check_rounded), findsNothing);

        // Ajout d’un contenu réel sur l’étape 1 de chaque wizard puis navigation vers l’étape 2.
        setHostState(() {
          project = project.copyWith(
            uxSpec: project.uxSpec
                .moveToStage(UxForgeStage.userJourneys)
                .copyWith(
                  journeys: [
                    UxJourneySpec(
                      id: 'jrn_login',
                      code: 'JRN-001',
                      name: 'Connexion',
                    ),
                  ],
                ),
            qaSpec: project.qaSpec
                .moveToStage(QaForgeStage.testFixtures)
                .copyWith(
                  fixtures: [
                    QaFixtureSpec(
                      id: 'fix_login',
                      code: 'FIX-001',
                      name: 'Compte actif',
                    ),
                  ],
                ),
            costSpec: project.costSpec
                .moveToStage(CostForgeStage.rateCardAssumptions)
                .copyWith(assumptionsNotes: 'Hypothèses validées'),
          );
        });
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('ux-step-tile-iaNavigation')),
        );
        await tester.tap(
          find.byKey(const ValueKey('qa-step-tile-gherkinFeatures')),
        );
        await tester.tap(
          find.byKey(const ValueKey('cost-step-buildWbs')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('ux-step-tile-userJourneys')),
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('qa-step-tile-testFixtures')),
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('cost-step-rateCardAssumptions')),
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'QaWizardStepper : bordure verte et coche sur les étapes terminées, active comprise',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final base = SpecForgeProject.fromIdea(
          idea: 'Portail client',
          name: 'ClientHub',
        );
        var qa = base.qaSpec
            .copyWith(
              fixtures: [
                QaFixtureSpec(
                  id: 'fix_login',
                  code: 'FIX-001',
                  name: 'Compte actif',
                ),
              ],
            )
            .moveToStage(
              QaForgeStage.gherkinFeatures,
              validateCurrentStage: true,
            );

        Future<void> pumpStepper() => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: QaWizardStepper(
                project: base.copyWith(qaSpec: qa),
                onSelectStage: (_) {},
              ),
            ),
          ),
        );
        BorderSide borderOf(QaForgeStage stage) {
          final card = tester.widget<Container>(
            find.byKey(ValueKey('qa-step-card-${stage.name}')),
          );
          return ((card.decoration! as BoxDecoration).border! as Border).top;
        }

        // Étape terminée non active : verte ; étape active non terminée : non.
        await pumpStepper();
        expect(borderOf(QaForgeStage.testFixtures).color, Colors.green.shade600);
        expect(borderOf(QaForgeStage.testFixtures).width, 1.5);
        expect(
          borderOf(QaForgeStage.gherkinFeatures).color,
          isNot(Colors.green.shade600),
        );

        // Retour sur l’étape terminée : bordure renforcée et coche conservée.
        qa = qa.copyWith(currentStage: QaForgeStage.testFixtures);
        await pumpStepper();
        expect(borderOf(QaForgeStage.testFixtures).color, Colors.green.shade600);
        expect(borderOf(QaForgeStage.testFixtures).width, 2.0);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('qa-step-tile-testFixtures')),
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'UxWizardStepper : bordure verte et coche sur les étapes terminées, active comprise',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final base = SpecForgeProject.fromIdea(
          idea: 'Portail client',
          name: 'ClientHub',
        );
        var ux = base.uxSpec
            .copyWith(
              journeys: [
                UxJourneySpec(
                  id: 'jrn_login',
                  code: 'JRN-001',
                  name: 'Connexion',
                ),
              ],
            )
            .moveToStage(
              UxForgeStage.iaNavigation,
              validateCurrentStage: true,
            );

        Future<void> pumpStepper() => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UxWizardStepper(
                project: base.copyWith(uxSpec: ux),
                onSelectStage: (_) {},
              ),
            ),
          ),
        );
        BorderSide borderOf(UxForgeStage stage) {
          final card = tester.widget<Container>(
            find.byKey(ValueKey('ux-step-card-${stage.name}')),
          );
          return ((card.decoration! as BoxDecoration).border! as Border).top;
        }

        // Étape terminée non active : verte ; étape active non terminée : non.
        await pumpStepper();
        expect(borderOf(UxForgeStage.userJourneys).color, Colors.green.shade600);
        expect(borderOf(UxForgeStage.userJourneys).width, 1.5);
        expect(
          borderOf(UxForgeStage.iaNavigation).color,
          isNot(Colors.green.shade600),
        );

        // Retour sur l’étape terminée : bordure renforcée et coche conservée.
        ux = ux.copyWith(currentStage: UxForgeStage.userJourneys);
        await pumpStepper();
        expect(borderOf(UxForgeStage.userJourneys).color, Colors.green.shade600);
        expect(borderOf(UxForgeStage.userJourneys).width, 2.0);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('ux-step-tile-userJourneys')),
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
      },
    );
  });
}
