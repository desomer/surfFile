import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

void main() {
  group('LexiconUsageAnalyzer', () {
    test(
      'analyzeCompanyGlossary recense projets, features et RG sans faux positifs',
      () {
        final glossary = CompanyGlossary(
          terms: [
            CompanyGlossaryTerm(
              id: 'cg_bl',
              term: 'Bon de livraison',
              synonyms: const ['BL'],
              forbiddenTerms: const ['Ticket sortie'],
              technicalNameHint: 'DeliveryNote',
              status: CompanyGlossaryStatus.approved,
            ),
            CompanyGlossaryTerm(
              id: 'cg_cmd',
              term: 'Commande',
              status: CompanyGlossaryStatus.approved,
            ),
            CompanyGlossaryTerm(
              id: 'cg_unused',
              term: 'Conteneur maritime',
              status: CompanyGlossaryStatus.draft,
            ),
          ],
        );

        final blObject = BusinessObjectSpec(
          id: 'obj_bl',
          name: 'Bon de livraison',
          technicalName: 'DeliveryNote',
        );

        final projectA = SpecForgeProject.fromIdea(
          id: 'proj_a',
          name: 'Logistique Entrepôt',
          idea: 'Gestion des expéditions',
        ).copyWith(
          lexicon: SpecLexicon(
            terms: [
              LexiconTerm(id: 'lex_bl', term: 'Bon de livraison'),
            ],
          ),
          initiatives: [
            SpecInitiative(
              id: 'init_1',
              code: 'INIT-1',
              name: 'Expéditions',
              features: [
                SpecFeatureSpec(
                  id: 'feat_a1',
                  code: 'FEAT-01',
                  name: 'Préparation colis',
                  vision: SpecVision(
                    ideaSummary: 'Édition du tableau de bord des commandes.',
                  ),
                  businessObjects: [blObject],
                  businessRules: [
                    BusinessRuleSpec(
                      id: 'rg_a1',
                      code: 'RG-001',
                      title: 'Signature obligatoire',
                      targetObjectIds: const ['obj_bl'],
                      effect: 'Bloquer la clôture sans signature.',
                    ),
                    BusinessRuleSpec(
                      id: 'rg_a2',
                      code: 'RG-002',
                      title: 'Validation des commandes',
                      condition: 'Si le BL est émis',
                      effect: 'Passer la commande à livrée.',
                    ),
                  ],
                ),
                SpecFeatureSpec(
                  id: 'feat_a2',
                  code: 'FEAT-02',
                  name: 'Paramétrage imprimantes',
                  vision: SpecVision(
                    ideaSummary:
                        'Configuration réseau sans mention du mot tableau.',
                  ),
                  businessRules: [
                    BusinessRuleSpec(
                      id: 'rg_a3',
                      code: 'RG-003',
                      title: 'Recommander une imprimante',
                      description: 'Vérifier le pilote.',
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        final projectB = SpecForgeProject.fromIdea(
          id: 'proj_b',
          name: 'Facturation Client',
          idea: 'Suivi factures',
        ).copyWith(
          lexicon: SpecLexicon(
            terms: [
              LexiconTerm(id: 'lex_forb', term: 'Ticket sortie'),
            ],
          ),
          initiatives: [
            SpecInitiative(
              id: 'init_b1',
              code: 'INIT-B1',
              name: 'Factures',
              features: [
                SpecFeatureSpec(
                  id: 'feat_b1',
                  code: 'FEAT-B1',
                  name: 'Facturation sur livraison',
                  businessRules: [
                    BusinessRuleSpec(
                      id: 'rg_b1',
                      code: 'RG-101',
                      title: 'Contrôle commande avant facture',
                      detailedSpec: 'Vérifier le numéro de BL rattaché.',
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        final projectUnused = SpecForgeProject.fromIdea(
          id: 'proj_c',
          name: 'RH Interne',
          idea: 'Gestion des congés',
        );

        final summary = LexiconUsageAnalyzer.analyzeCompanyGlossary(
          glossary: glossary,
          projects: [projectB, projectA, projectUnused],
          activeProjectId: projectA.id,
        );

        // Synthèse globale : proj_a (actif en premier) et proj_b uniquement.
        expect(summary.projectsCount, 2);
        expect(summary.projects.first.projectId, 'proj_a');
        expect(summary.projects.first.isActiveProject, isTrue);
        expect(summary.projects.last.projectId, 'proj_b');
        expect(summary.featuresCount, 2);
        expect(summary.rulesCount, 3);

        // Terme "Bon de livraison" : utilisé dans proj_a (feat_a1: RG-001, RG-002)
        // et proj_b (lexique proscrit + feat_b1: RG-101 via "BL").
        // Note : "tableau" dans feat_a2 ne doit PAS matcher "BL".
        final blUsage = summary.usageForTerm('cg_bl');
        expect(blUsage.projectsCount, 2);
        expect(blUsage.featuresCount, 2);
        expect(blUsage.rulesCount, 3);

        final blProjA = blUsage.projects.firstWhere(
          (p) => p.projectId == 'proj_a',
        );
        expect(blProjA.inProjectLexicon, isTrue);
        expect(blProjA.lexiconMatchKind, CompanyGlossaryMatchKind.exact);
        expect(blProjA.features.single.featureId, 'feat_a1');
        expect(blProjA.features.single.rules.map((r) => r.ruleCode), [
          'RG-001',
          'RG-002',
        ]);

        final blProjB = blUsage.projects.firstWhere(
          (p) => p.projectId == 'proj_b',
        );
        expect(blProjB.inProjectLexicon, isTrue);
        expect(blProjB.lexiconMatchKind, CompanyGlossaryMatchKind.forbidden);
        expect(blProjB.features.single.featureId, 'feat_b1');
        expect(blProjB.features.single.rules.single.ruleCode, 'RG-101');

        // Terme "Commande" : "commandes" (pluriel) matche dans feat_a1 + RG-002 + RG-101,
        // tandis que "Recommander" dans feat_a2/RG-003 ne doit PAS matcher.
        final cmdUsage = summary.usageForTerm('cg_cmd');
        expect(cmdUsage.projectsCount, 2);
        expect(cmdUsage.featuresCount, 2);
        expect(cmdUsage.rulesCount, 2);

        // Terme inutilisé
        final unusedUsage = summary.usageForTerm('cg_unused');
        expect(unusedUsage.isEmpty, isTrue);
      },
    );

    test(
      'analyzeProjectLexicon détecte features, RG et autres projets du workspace',
      () {
        final active = SpecForgeProject.fromIdea(
          id: 'proj_active',
          name: 'CRM Commercial',
          idea: 'Suivi des devis',
        ).copyWith(
          lexicon: SpecLexicon(
            terms: [
              LexiconTerm(id: 't_devis', term: 'Devis'),
              LexiconTerm(id: 't_remise', term: 'Remise exceptionnelle'),
            ],
          ),
          initiatives: [
            SpecInitiative(
              id: 'init_1',
              code: 'INIT-1',
              name: 'Ventes',
              features: [
                SpecFeatureSpec(
                  id: 'f1',
                  code: 'FEAT-01',
                  name: 'Création de devis',
                  businessRules: [
                    BusinessRuleSpec(
                      id: 'rg1',
                      code: 'RG-010',
                      title: 'Validité du devis',
                      effect: 'Expiration après 30 jours.',
                    ),
                  ],
                ),
                SpecFeatureSpec(
                  id: 'f2',
                  code: 'FEAT-02',
                  name: 'Validation tarifaire',
                  status: SpecPortfolioStatus.archived,
                  businessRules: [
                    BusinessRuleSpec(
                      id: 'rg2',
                      code: 'RG-011',
                      title: 'Plafond de remise exceptionnelle',
                      condition: 'Si la remise exceptionnelle dépasse 15%',
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        final siblingProject = SpecForgeProject.fromIdea(
          id: 'proj_erp',
          name: 'ERP Facturation',
          idea: 'Facturation clients',
        ).copyWith(
          lexicon: SpecLexicon(
            terms: [LexiconTerm(id: 'erp_devis', term: 'Devis')],
          ),
        );

        final summary = LexiconUsageAnalyzer.analyzeProjectLexicon(
          activeProject: active,
          workspaceProjects: [active, siblingProject],
        );

        expect(summary.projectsCount, 2);
        expect(summary.featuresCount, 2);
        expect(summary.rulesCount, 2);

        final devisUsage = summary.usageForTerm('t_devis');
        expect(devisUsage.projectsCount, 2);
        expect(devisUsage.featuresCount, 1);
        expect(devisUsage.rulesCount, 1);

        final remiseUsage = summary.usageForTerm('t_remise');
        expect(remiseUsage.projectsCount, 1);
        expect(remiseUsage.featuresCount, 1);
        expect(remiseUsage.projects.single.features.single.isArchived, isTrue);
        expect(
          remiseUsage.projects.single.features.single.rules.single.ruleCode,
          'RG-011',
        );
      },
    );
  });

  group('Widgets Lexiques — affichage Projets, Features et RG', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('lexicon_usage_ui_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets(
      'CompanyGlossaryView affiche la liste des projets, features et RG par terme et en synthèse',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final store = SpecProjectStore(tempDir);
        final projectBeta = SpecForgeProject.fromIdea(
          id: 'proj_beta',
          name: 'Portail Client',
          idea: 'Consultation des factures',
        ).copyWith(
          initiatives: [
            SpecInitiative(
              id: 'init_b',
              code: 'INIT-B',
              name: 'Portail',
              features: [
                SpecFeatureSpec(
                  id: 'feat_b1',
                  code: 'FEAT-B1',
                  name: 'Téléchargement facture',
                  businessRules: [
                    BusinessRuleSpec(
                      id: 'rg_b1',
                      code: 'RG-201',
                      title: 'Accès facture acquittée',
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        late SpecForgeController controller;
        await tester.runAsync(() async {
          controller = SpecForgeController(store: store);
          await store.saveProject(projectBeta);
          await controller.updateCompanyGlossary(
            CompanyGlossary(
              terms: [
                CompanyGlossaryTerm(
                  id: 'cg_facture',
                  term: 'Facture',
                  definition: 'Pièce comptable client.',
                  status: CompanyGlossaryStatus.approved,
                ),
                CompanyGlossaryTerm(
                  id: 'cg_avoir',
                  term: 'Avoir',
                  definition: 'Note de crédit.',
                  status: CompanyGlossaryStatus.draft,
                ),
              ],
            ),
          );
          await controller.createProjectFromIdea(
            name: 'Gestion Facturation',
            idea: 'Émission de facture',
            autoKickoff: false,
          );
          await controller.updateProject(
            controller.project!.copyWith(
              lexicon: SpecLexicon(
                terms: [LexiconTerm(id: 'l_fac', term: 'Facture')],
              ),
              initiatives: [
                SpecInitiative(
                  id: 'init_a',
                  code: 'INIT-A',
                  name: 'Facturation',
                  features: [
                    SpecFeatureSpec(
                      id: 'feat_a1',
                      code: 'FEAT-01',
                      name: 'Émission facture',
                      businessRules: [
                        BusinessRuleSpec(
                          id: 'rg_a1',
                          code: 'RG-001',
                          title: 'Numérotation continue de facture',
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          );
        });
        addTearDown(controller.dispose);

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);

        final loadedInTest = await tester.runAsync(
          () => controller.loadAllWorkspaceProjects(),
        );
        expect(loadedInTest?.length, 2);
        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(body: CompanyGlossaryView(controller: controller)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final summaryCard = find.byKey(
          const ValueKey('company-glossary-usage-summary'),
        );
        expect(summaryCard, findsOneWidget);
        // La carte de synthèse est réduite par défaut (compteurs visibles, détail masqué).
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('2 projets / évolutions'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('Gestion Facturation'),
          ),
          findsNothing,
        );

        // Dépliage au clic sur l'en-tête.
        await tester.tap(
          find.byKey(const ValueKey('company-glossary-usage-summary-toggle')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('Gestion Facturation'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('Portail Client'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('FEAT-01 — Émission facture'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('FEAT-B1 — Téléchargement facture'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('RG-001 · Numérotation continue de facture'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('RG-201 · Accès facture acquittée'),
          ),
          findsOneWidget,
        );

        // En modes Normal (par défaut) et Light, la zone "Utilisé par" par terme est masquée.
        final factureUsage = find.byKey(
          const ValueKey('company-glossary-term-usage-cg_facture'),
        );
        final avoirUsage = find.byKey(
          const ValueKey('company-glossary-term-usage-cg_avoir'),
        );
        expect(factureUsage, findsNothing);
        expect(avoirUsage, findsNothing);

        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(factureUsage, findsNothing);
        expect(avoirUsage, findsNothing);

        // En mode Expert, la zone "Utilisé par" est affichée sur chaque carte de terme.
        prismController.setInfoLevel(SpecForgeInfoLevel.expert);
        await tester.pumpAndSettle();

        expect(factureUsage, findsOneWidget);
        expect(
          find.descendant(
            of: factureUsage,
            matching: find.text('2 projets / évolutions'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: factureUsage,
            matching: find.text('2 features'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: factureUsage, matching: find.text('2 RG')),
          findsOneWidget,
        );

        // Terme "Avoir" inutilisé.
        expect(avoirUsage, findsOneWidget);
        expect(
          find.descendant(
            of: avoirUsage,
            matching: find.text(
              'Aucun projet / évolution, feature ou RG identifié',
            ),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'LexiconEditorView affiche les projets, features et RG et respecte Light / Expert',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final store = SpecProjectStore(tempDir);
        final otherProject = SpecForgeProject.fromIdea(
          id: 'proj_other',
          name: 'Plateforme Partenaire',
          idea: 'Partenariat commercial',
        ).copyWith(
          lexicon: SpecLexicon(
            terms: [LexiconTerm(id: 'other_devis', term: 'Devis')],
          ),
        );

        late SpecForgeController controller;
        await tester.runAsync(() async {
          controller = SpecForgeController(store: store);
          await store.saveProject(otherProject);
          await controller.createProjectFromIdea(
            name: 'Devis Artisans',
            idea: 'Application devis',
            autoKickoff: false,
          );
          await controller.updateProject(
            controller.project!.copyWith(
              lexicon: SpecLexicon(
                terms: [LexiconTerm(id: 'term_devis', term: 'Devis')],
              ),
              initiatives: [
                SpecInitiative(
                  id: 'init_1',
                  code: 'INIT-1',
                  name: 'Chiffrage',
                  features: [
                    SpecFeatureSpec(
                      id: 'feat_1',
                      code: 'FEAT-01',
                      name: 'Édition devis',
                      businessRules: [
                        BusinessRuleSpec(
                          id: 'rg_1',
                          code: 'RG-001',
                          title: 'Durée de validité du devis',
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          );
        });
        addTearDown(controller.dispose);

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);

        final loadedInTest = await tester.runAsync(
          () => controller.loadAllWorkspaceProjects(),
        );
        expect(loadedInTest?.length, 2);
        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(body: LexiconEditorView(controller: controller)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final summaryCard = find.byKey(
          const ValueKey('spec-lexicon-usage-summary'),
        );
        expect(summaryCard, findsOneWidget);
        // La carte de synthèse est réduite par défaut.
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('2 projets / évolutions'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('Devis Artisans'),
          ),
          findsNothing,
        );

        // Dépliage au clic sur l'en-tête.
        await tester.tap(
          find.byKey(const ValueKey('spec-lexicon-usage-summary-toggle')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('Devis Artisans'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('Plateforme Partenaire'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('FEAT-01 — Édition devis'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: summaryCard,
            matching: find.text('RG-001 · Durée de validité du devis'),
          ),
          findsOneWidget,
        );

        // En modes Normal (par défaut) et Light, la zone "Utilisé par" par terme est masquée.
        final termUsage = find.byKey(
          const ValueKey('spec-lexicon-term-usage-term_devis'),
        );
        expect(termUsage, findsNothing);

        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(termUsage, findsNothing);

        // En mode Expert, la zone "Utilisé par" et l'origine exacte du match sur la RG sont affichées.
        prismController.setInfoLevel(SpecForgeInfoLevel.expert);
        await tester.pumpAndSettle();
        expect(termUsage, findsOneWidget);
        expect(
          find.descendant(
            of: termUsage,
            matching: find.text('2 projets / évolutions'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: termUsage, matching: find.text('1 feature')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: termUsage, matching: find.text('1 RG')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: termUsage,
            matching: find.text('RG-001 · Durée de validité du devis [Titre]'),
          ),
          findsOneWidget,
        );
      },
    );

    test(
      'LexiconTermUsage.isUsedInFeature détecte aussi les termes dans impactAnalysis',
      () {
        final project = SpecForgeProject.fromIdea(
          id: 'proj_impact',
          name: 'Logistique',
          idea: 'Expéditions',
        ).copyWith(
          lexicon: SpecLexicon(
            terms: [
              LexiconTerm(id: 't_colis', term: 'Colis'),
              LexiconTerm(id: 't_facture', term: 'Facture'),
            ],
          ),
          initiatives: [
            SpecInitiative(
              id: 'init_1',
              code: 'INIT-1',
              name: 'Transport',
              features: [
                SpecFeatureSpec(
                  id: 'feat_1',
                  code: 'FEAT-01',
                  name: 'Suivi expédition',
                  impactAnalysis: ImpactAnalysisSpec(
                    summary: 'Impact sur le suivi des colis en transit.',
                  ),
                ),
                SpecFeatureSpec(
                  id: 'feat_2',
                  code: 'FEAT-02',
                  name: 'Facturation transport',
                  vision: SpecVision(
                    ideaSummary: 'Émission automatique de facture.',
                  ),
                ),
              ],
            ),
          ],
        );

        final summary = LexiconUsageAnalyzer.analyzeProjectLexicon(
          activeProject: project,
        );
        final colisUsage = summary.usageForTerm('t_colis');
        expect(
          colisUsage.isUsedInFeature(
            projectId: project.id,
            featureId: 'feat_1',
          ),
          isTrue,
        );
        expect(
          colisUsage.usageInFeature(
            projectId: project.id,
            featureId: 'feat_1',
          )?.artifactSources,
          contains('Analyse d’impact'),
        );
        expect(
          colisUsage.isUsedInFeature(
            projectId: project.id,
            featureId: 'feat_2',
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'LexiconEditorView(initialOnlyActiveFeature: true) filtre par défaut sur la feature en cours et reste modifiable',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final store = SpecProjectStore(tempDir);
        late SpecForgeController controller;
        await tester.runAsync(() async {
          controller = SpecForgeController(store: store);
          await controller.createProjectFromIdea(
            name: 'Gestion Commerciale',
            idea: 'Devis et factures',
            autoKickoff: false,
          );
          await controller.updateProject(
            controller.project!.copyWith(
              lexicon: SpecLexicon(
                terms: [
                  LexiconTerm(id: 't_devis', term: 'Devis'),
                  LexiconTerm(id: 't_facture', term: 'Facture'),
                  LexiconTerm(id: 't_palette', term: 'Palette Europe'),
                ],
              ),
              initiatives: [
                SpecInitiative(
                  id: 'init_1',
                  code: 'INIT-1',
                  name: 'Ventes',
                  features: [
                    SpecFeatureSpec(
                      id: 'feat_1',
                      code: 'FEAT-01',
                      name: 'Édition devis',
                      vision: SpecVision(
                        ideaSummary: 'Création rapide d’un devis client.',
                      ),
                    ),
                    SpecFeatureSpec(
                      id: 'feat_2',
                      code: 'FEAT-02',
                      name: 'Facturation',
                      businessRules: [
                        BusinessRuleSpec(
                          id: 'rg_fac',
                          code: 'RG-001',
                          title: 'Numérotation continue de facture',
                        ),
                      ],
                    ),
                    SpecFeatureSpec(
                      id: 'feat_3',
                      code: 'FEAT-03',
                      name: 'Paramétrage imprimantes',
                    ),
                  ],
                ),
              ],
              activeFeatureId: 'feat_1',
            ),
          );
        });
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LexiconEditorView(
                controller: controller,
                initialOnlyActiveFeature: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Filtre actif par défaut : seul « Devis » (utilisé dans FEAT-01) est affiché.
        final chipFinder = find.byKey(
          const ValueKey('spec-lexicon-filter-active-feature'),
        );
        expect(chipFinder, findsOneWidget);
        expect(tester.widget<FilterChip>(chipFinder).selected, isTrue);
        expect(find.text('Utiles dans FEAT-01 (1)'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_devis')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_facture')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_palette')),
          findsNothing,
        );

        // Désactivation du filtre : tous les termes du projet réapparaissent.
        await tester.tap(chipFinder);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(chipFinder).selected, isFalse);
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_devis')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_facture')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_palette')),
          findsOneWidget,
        );

        // Réactivation du filtre et changement de FEAT active -> seul « Facture » est affiché.
        await tester.tap(chipFinder);
        await tester.pumpAndSettle();
        await tester.runAsync(() => controller.selectActiveFeature('feat_2'));
        await tester.pumpAndSettle();
        expect(find.text('Utiles dans FEAT-02 (1)'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_devis')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_facture')),
          findsOneWidget,
        );

        // Feature sans terme détecté : état vide + bouton « Afficher tout le lexique ».
        await tester.runAsync(() => controller.selectActiveFeature('feat_3'));
        await tester.pumpAndSettle();
        expect(find.text('Utiles dans FEAT-03 (0)'), findsOneWidget);
        final showAllBtn = find.byKey(
          const ValueKey('spec-lexicon-show-all-terms'),
        );
        expect(showAllBtn, findsOneWidget);
        await tester.tap(showAllBtn);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(chipFinder).selected, isFalse);
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_palette')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SpecForgeShell active le filtre FEAT par défaut dans le wizard Spec (étape Lexique) mais pas dans le référentiel transverse projet',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final store = SpecProjectStore(tempDir);
        late SpecForgeController controller;
        await tester.runAsync(() async {
          controller = SpecForgeController(store: store);
          await controller.createProjectFromIdea(
            name: 'Portail Logistique',
            idea: 'Suivi colis',
            autoKickoff: false,
          );
          await controller.updateProject(
            controller.project!.copyWith(
              lexicon: SpecLexicon(
                terms: [
                  LexiconTerm(id: 't_colis', term: 'Colis'),
                  LexiconTerm(id: 't_facture', term: 'Facture'),
                ],
              ),
              initiatives: [
                SpecInitiative(
                  id: 'init_1',
                  code: 'INIT-1',
                  name: 'Opérations',
                  features: [
                    SpecFeatureSpec(
                      id: 'feat_1',
                      code: 'FEAT-01',
                      name: 'Suivi colis',
                      currentStage: SpecForgeStage.lexicon,
                      vision: SpecVision(
                        ideaSummary: 'Traçabilité des colis livrés.',
                      ),
                    ),
                    SpecFeatureSpec(
                      id: 'feat_2',
                      code: 'FEAT-02',
                      name: 'Facturation',
                      vision: SpecVision(ideaSummary: 'Édition de facture.'),
                    ),
                  ],
                ),
              ],
              activeFeatureId: 'feat_1',
            ),
          );
        });
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgeShell(menuModeController: classicMenu(), controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Ouvrir le Wizard Spécification (déjà sur l'étape Lexique de FEAT-01).
        await tester.tap(find.byKey(const ValueKey('spec-link-wizard')));
        await tester.pumpAndSettle();

        final wizardChip = find.byKey(
          const ValueKey('spec-lexicon-filter-active-feature'),
        );
        expect(wizardChip, findsOneWidget);
        expect(tester.widget<FilterChip>(wizardChip).selected, isTrue);
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_colis')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_facture')),
          findsNothing,
        );

        // 2. Ouvrir le référentiel transverse « Lexique du projet » : filtre désactivé par défaut.
        await tester.tap(
          find.byKey(const ValueKey('spec-appbar-project-lexicon-btn')),
        );
        await tester.pumpAndSettle();

        final projectLexiconChip = find.byKey(
          const ValueKey('spec-lexicon-filter-active-feature'),
        );
        expect(projectLexiconChip, findsOneWidget);
        expect(tester.widget<FilterChip>(projectLexiconChip).selected, isFalse);
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_colis')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-lexicon-term-card-t_facture')),
          findsOneWidget,
        );
      },
    );

    test(
      'analyzeProjectLexiconAsync (Isolate) produit le même résultat que la version synchrone et analyzeProjectLexiconForActiveFeature cible uniquement la FEAT active',
      () async {
        final terms = <LexiconTerm>[
          for (var i = 0; i < 40; i++)
            LexiconTerm(id: 'term_$i', term: 'NotionMetier$i'),
        ];
        final features = <SpecFeatureSpec>[
          for (var f = 0; f < 6; f++)
            SpecFeatureSpec(
              id: 'feat_$f',
              code: 'FEAT-${(f + 1).toString().padLeft(2, '0')}',
              name: 'Feature $f',
              vision: SpecVision(
                ideaSummary: 'Utilise NotionMetier$f et NotionMetier0.',
              ),
              businessRules: [
                BusinessRuleSpec(
                  id: 'rg_$f',
                  code: 'RG-${(f + 1).toString().padLeft(3, '0')}',
                  title: 'Contrôle NotionMetier$f',
                ),
              ],
            ),
        ];
        final project = SpecForgeProject.fromIdea(
          id: 'proj_perf',
          name: 'Projet Volumineux',
          idea: 'Test de volumétrie',
        ).copyWith(
          lexicon: SpecLexicon(terms: terms),
          initiatives: [
            SpecInitiative(
              id: 'init_perf',
              code: 'INIT-01',
              name: 'Socle',
              features: features,
            ),
          ],
          activeFeatureId: 'feat_2',
        );

        // 40 * 6 = 240 > isolateWorkloadThreshold (150) => exerce Isolate.run.
        final syncSummary = LexiconUsageAnalyzer.analyzeProjectLexicon(
          activeProject: project,
        );
        final asyncSummary = await LexiconUsageAnalyzer.analyzeProjectLexiconAsync(
          activeProject: project,
        );
        expect(asyncSummary, syncSummary);

        final activeOnly =
            LexiconUsageAnalyzer.analyzeProjectLexiconForActiveFeature(
              activeProject: project,
            );
        expect(
          activeOnly
              .usageForTerm('term_2')
              .isUsedInFeature(projectId: project.id, featureId: 'feat_2'),
          isTrue,
        );
        expect(
          activeOnly
              .usageForTerm('term_0')
              .isUsedInFeature(projectId: project.id, featureId: 'feat_2'),
          isTrue,
        );
        expect(
          activeOnly
              .usageForTerm('term_3')
              .isUsedInFeature(projectId: project.id, featureId: 'feat_2'),
          isFalse,
        );
        expect(
          LexiconUsageAnalyzer.isTermUsedInActiveFeature(
            project: project,
            term: terms[2],
          ),
          isTrue,
        );
        expect(
          LexiconUsageAnalyzer.isTermUsedInActiveFeature(
            project: project,
            term: terms[5],
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'LexiconEditorView virtualise les listes > 20 termes et LexiconTermUsageSection replie automatiquement les arbres denses',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final denseUsage = LexiconTermUsage(
          termId: 'term_dense',
          termLabel: 'Commande',
          projects: [
            LexiconProjectUsage(
              projectId: 'proj_1',
              projectName: 'OpenCE',
              isActiveProject: true,
              inProjectLexicon: true,
              features: [
                for (var f = 0; f < 7; f++)
                  LexiconFeatureUsage(
                    initiativeId: 'init_1',
                    initiativeCode: 'INIT-01',
                    initiativeName: 'Socle',
                    featureId: 'feat_$f',
                    featureCode: 'FEAT-0${f + 1}',
                    featureName: 'Feature $f',
                    isArchived: false,
                    rules: [
                      for (var r = 0; r < 10; r++)
                        LexiconRuleUsage(
                          ruleId: 'rg_${f}_$r',
                          ruleCode: 'RG-${f}_$r',
                          ruleTitle: 'Règle $r',
                          active: true,
                        ),
                    ],
                  ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: LexiconTermUsageSection(
                  usage: denseUsage,
                  keyPrefix: 'dense',
                  isExpert: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Au-delà des seuils, l'arbre est replié par défaut.
        expect(find.text('Voir le détail'), findsOneWidget);
        expect(find.text('FEAT-01 — Feature 0'), findsNothing);

        // Dépliage : plafonné à 5 features et 8 RG initiales avec liens "+N".
        await tester.tap(
          find.byKey(const ValueKey('dense-usage-toggle-term_dense')),
        );
        await tester.pumpAndSettle();
        expect(find.text('FEAT-01 — Feature 0'), findsOneWidget);
        expect(find.text('FEAT-06 — Feature 5'), findsNothing);
        expect(find.text('+ 2 autres features…'), findsOneWidget);
        expect(find.text('+2 RG…'), findsNWidgets(5));

        // Vérifie la bascule SliverList sur > 20 termes dans LexiconEditorView.
        final store = SpecProjectStore(tempDir);
        late SpecForgeController controller;
        await tester.runAsync(() async {
          controller = SpecForgeController(store: store);
          await controller.createProjectFromIdea(
            name: 'Grand Lexique',
            idea: 'Projet à 35 termes',
            autoKickoff: false,
          );
          await controller.updateProject(
            controller.project!.copyWith(
              lexicon: SpecLexicon(
                terms: [
                  for (var i = 0; i < 35; i++)
                    LexiconTerm(
                      id: 't_$i',
                      term: 'TermeNum$i',
                      definition: 'Définition du terme $i.',
                    ),
                ],
              ),
            ),
          );
        });
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LexiconEditorView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CustomScrollView), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-lexicon-term-card-t_0')), findsOneWidget);
        // La virtualisation évite de monter immédiatement la 35e carte hors écran.
        expect(find.byKey(const ValueKey('spec-lexicon-term-card-t_34')), findsNothing);
      },
    );
  });
}
