import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
    if (_lastActiveId == projectId) _lastActiveId = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async =>
      <SpecProjectSummary>[];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('SuperSpecForgeLandingView & lien à côté de la citation', () {
    testWidgets(
      'affiche le lien à côté de la citation sur Spec, Design, Build, Test, Run et ouvre la landing Flutter',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(store: _MemorySpecProjectStore());
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          SuperSpecForgeApp(
            menuModeController: classicMenu(),
            controller: controller,
            restoreLastProject: false,
            persistThemeSettings: false,
            persistUiScale: false,
            persistPrism: false,
            persistPageVisibility: false,
            persistGeminiApiKey: false,
            persistAiProviderSettings: false,
            persistClaudeApiKey: false,
            persistOpenAiApiKey: false,
          ),
        );
        await tester.pumpAndSettle();

        // Sur Spec : la carte lien est positionnée horizontalement à droite de la citation,
        // sans les raccourcis One-Pager et Playbook.
        final specBanner = find.byKey(const ValueKey('spec-quote-banner'));
        final specLink = find.byKey(const ValueKey('spec-quote-landing-link'));
        expect(specBanner, findsOneWidget);
        expect(specLink, findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-quote-one-pager-link')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('spec-quote-playbook-link')),
          findsNothing,
        );
        expect(
          tester.getTopLeft(specLink).dx,
          greaterThanOrEqualTo(tester.getTopRight(specBanner).dx),
        );

        // Vérifie la présence du lien landing et l'absence de One-Pager/Playbook
        // sur les 4 autres onglets porteurs d'une citation.
        for (final entry
            in <(String label, String linkKey, String onePagerKey, String playbookKey)>[
              (
                'Design',
                'design-quote-landing-link',
                'design-quote-one-pager-link',
                'design-quote-playbook-link',
              ),
              (
                'Build',
                'build-quote-landing-link',
                'build-quote-one-pager-link',
                'build-quote-playbook-link',
              ),
              (
                'Test',
                'test-quote-landing-link',
                'test-quote-one-pager-link',
                'test-quote-playbook-link',
              ),
              (
                'Run',
                'run-quote-landing-link',
                'run-quote-one-pager-link',
                'run-quote-playbook-link',
              ),
            ]) {
          await tester.tap(
            find.descendant(
              of: find.byKey(const ValueKey('spec-forge-nav-rail')),
              matching: find.text(entry.$1),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(ValueKey(entry.$2)), findsOneWidget);
          expect(find.byKey(ValueKey(entry.$3)), findsNothing);
          expect(find.byKey(ValueKey(entry.$4)), findsNothing);
        }

        // Retour sur Spec et ouverture de la landing page depuis le lien.
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('spec-forge-nav-rail')),
            matching: find.text('Spec'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(specLink);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-landing-view')),
          findsOneWidget,
        );
        expect(
          find.text('SpecForge · Présentation produit'),
          findsOneWidget,
        );
        // L'accroche de l'onglet « Découvrir » est affichée par défaut.
        expect(
          find.byKey(const ValueKey('landing-overview-diagram-view')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('landing-hero-section')),
            matching: find.textContaining('IA agentique anarchique'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('landing-hero-section')),
            matching: find.textContaining(
              'de l’idée au Run via une IA experte.',
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('landing-hero-section')),
            matching: find.textContaining('Strata'),
          ),
          findsOneWidget,
        );
        // Bénéfices, workflow idéal et No-Code composent la suite de l'onglet ;
        // l'argumentaire commercial vit désormais dans le dossier marketing.
        for (final key in const <String>[
          'landing-benefits-section',
          'overview-ideal-workflow-ready-gate',
          'nocode-comparison-section',
          'landing-faq-section',
        ]) {
          expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
        }
        expect(
          find.byKey(const ValueKey('landing-30-percent-box')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('landing-open-one-pager-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('landing-open-playbook-btn')),
          findsOneWidget,
        );

        // Retour via le bouton Retour de l'AppBar.
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-landing-view')),
          findsNothing,
        );
        expect(specBanner, findsOneWidget);

        // Réouverture et navigation vers Démarrer un projet via le CTA.
        await tester.tap(specLink);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('landing-hero-primary-cta')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-landing-view')),
          findsNothing,
        );
        expect(find.text('Spec › Nouveau projet / évolution'), findsOneWidget);
      },
    );

    testWidgets(
      'SuperSpecForgeLandingView permet de prévisualiser le Prisme par rôle et d’ouvrir la FAQ',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SuperSpecForgeLandingView(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Sélecteur Prisme interactif.
        final prismSelector = find.byKey(
          const ValueKey('landing-prism-role-selector'),
        );
        await tester.ensureVisible(prismSelector);
        await tester.pumpAndSettle();
        expect(
          find.text('Idéal pour PM, PO, Business Analysts & Sponsors'),
          findsOneWidget,
        );

        await tester.tap(find.text('Prisme Dev'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Idéal pour Tech Leads, Développeurs Backend/Frontend/BFF & QA',
          ),
          findsOneWidget,
        );

        // FAQ dépliable.
        final faqTile = find.byKey(const ValueKey('landing-faq-0'));
        await tester.ensureVisible(faqTile);
        await tester.pumpAndSettle();
        await tester.tap(faqTile);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Non, il se place juste en amont'),
          findsOneWidget,
        );

        expect(find.byKey(const ValueKey('landing-faq-3')), findsOneWidget);
        expect(find.byKey(const ValueKey('landing-faq-4')), findsNothing);
      },
    );

    testWidgets(
      'les liens One-Pager et Playbook ouvrent EXECUTIVE_ONE_PAGER.md et MARKETING_PLAYBOOK.md dans le visualiseur Markdown',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(store: _MemorySpecProjectStore());
        addTearDown(controller.dispose);
        final openedHtmlFiles = <String>[];

        await tester.pumpWidget(
          SuperSpecForgeApp(
            menuModeController: classicMenu(),
            controller: controller,
            restoreLastProject: false,
            persistThemeSettings: false,
            persistUiScale: false,
            persistPrism: false,
            persistPageVisibility: false,
            persistGeminiApiKey: false,
            persistAiProviderSettings: false,
            persistClaudeApiKey: false,
            persistOpenAiApiKey: false,
            markdownViewerSurfaceBuilder: (context, htmlFile, register) {
              openedHtmlFiles.add(htmlFile.path);
              return Container(
                key: const ValueKey('test-md-surface'),
                alignment: Alignment.center,
                child: Text(htmlFile.path),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        Future<void> waitForViewerSurface() async {
          for (var i = 0; i < 40; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)),
            );
            await tester.pump(const Duration(milliseconds: 25));
            if (find
                .byKey(const ValueKey('test-md-surface'))
                .evaluate()
                .isNotEmpty) {
              break;
            }
          }
          await tester.pumpAndSettle();
        }

        // Ouverture de la landing puis clic sur les boutons One-Pager et Playbook intégrés.
        await tester.tap(
          find.byKey(const ValueKey('spec-quote-landing-link')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('landing-open-one-pager-btn')),
        );
        await waitForViewerSurface();
        expect(
          find.text('SpecForge · Plaquette Exécutive (One-Pager)'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('test-md-surface')), findsOneWidget);
        expect(
          openedHtmlFiles.last,
          contains('spec_forge_executive_one_pager'),
        );
        await tester.tap(find.byKey(const ValueKey('spec-md-viewer-close')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('landing-open-playbook-btn')),
        );
        await waitForViewerSurface();
        expect(
          find.text('SpecForge · Dossier Marketing & Sales Playbook'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('test-md-surface')), findsOneWidget);
        expect(
          openedHtmlFiles.last,
          contains('spec_forge_marketing_playbook'),
        );
        await tester.tap(find.byKey(const ValueKey('spec-md-viewer-close')));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'les onglets Présentation et Solution basculent vers le schéma interactif avec zones + SpecForge et carte flottante au survol',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1500, 1020);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SuperSpecForgeLandingView(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Les 4 onglets sont ordonnés et « Découvrir » est actif par défaut.
        final overviewTab = find.byKey(const ValueKey('landing-tab-overview'));
        expect(find.byType(Tab), findsNWidgets(4));
        double previousX = -1;
        for (final tab in const <(String, String)>[
          ('presentation', 'Découvrir'),
          ('solution', 'Workflows'),
          ('checkpoints', 'Contrôle humain'),
          ('overview', 'Architecture'),
        ]) {
          final finder = find.byKey(ValueKey('landing-tab-${tab.$1}'));
          expect(
            find.descendant(of: finder, matching: find.text(tab.$2)),
            findsOneWidget,
          );
          expect(tester.getTopLeft(finder).dx, greaterThan(previousX));
          previousX = tester.getTopLeft(finder).dx;
        }
        expect(
          find.byKey(const ValueKey('landing-hero-section')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('overview-diagram-root')),
          findsNothing,
        );

        // Bascule vers « Architecture » puis vers « Workflows ».
        await tester.tap(overviewTab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('overview-diagram-root')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('landing-hero-section')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('solution-diagram-root')),
          findsNothing,
        );

        // Bascule vers l'onglet Solution.
        final solutionTab = find.byKey(const ValueKey('landing-tab-solution'));
        await tester.ensureVisible(solutionTab);
        await tester.pumpAndSettle();
        await tester.tap(solutionTab);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('solution-diagram-root')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('solution-diagram-legend')),
          findsOneWidget,
        );

        // Vérifie la présence des 3 personas, des blocs du croquis et des zones ajoutées + SpecForge.
        for (final nodeId in const <String>[
          'persona_product',
          'persona_architect',
          'persona_engineer',
          'major_project',
          'spec_process',
          'reverse_spec',
          'business_objects_validation',
          'usecases_flows_validation',
          'cartography_urbanisation',
          'issue_qualification',
          'tasks_prompts_ai',
          'enterprise_refs',
          'ux_workshops',
          'product_interactive_mockups',
          'audit_finops',
          'user_story_wizard',
          'gateway_promotion',
          'adr_openspec',
          'frontend_bff_design',
          'gateway_contracts_prompts',
          'qa_shift_left',
          'run_operations',
          'transverse_agents_mcp',
          'transverse_local_git',
          'transverse_prism_ui',
          'reverse_backend_api',
          'transverse_collab_workshops',
          'transverse_moderation',
          'transverse_si_impact',
        ]) {
          expect(
            find.byKey(ValueKey('solution-node-$nodeId')),
            findsOneWidget,
            reason: 'Le nœud $nodeId doit être présent sur le schéma Solution',
          );
        }

        // Repères visuels "+ SpecForge" présents sur les zones complémentaires ajoutées.
        expect(
          find.byKey(const ValueKey('solution-added-badge-adr_openspec')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('solution-added-badge-qa_shift_left')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('solution-added-badge-product_interactive_mockups'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('solution-added-badge-user_story_wizard')),
          findsOneWidget,
        );

        // Aucun bloc n'en recouvre un autre et tous tiennent dans le canvas.
        final canvasRect = tester.getRect(
          find.byKey(const ValueKey('solution-diagram-canvas')),
        );
        final nodeRects = <String, Rect>{
          for (final node in SpecForgeSolutionCatalog.nodes)
            node.id: tester.getRect(
              find.byKey(ValueKey('solution-node-${node.id}')),
            ),
        };
        for (final a in nodeRects.entries) {
          expect(a.value.bottom, lessThan(canvasRect.bottom), reason: a.key);
          for (final b in nodeRects.entries) {
            if (a.key == b.key) continue;
            expect(
              a.value.overlaps(b.value),
              isFalse,
              reason: '${a.key} recouvre ${b.key}',
            );
          }
        }

        // Chaque bouton reprend le nom d'une page du menu.
        for (final dest in SpecForgeSolutionDestination.values) {
          expect(
            SpecForgeNavSection.locate(dest.pageId),
            isNotNull,
            reason: '${dest.name} ne correspond à aucune page du menu',
          );
        }

        // Le studio de maquettes poussées est référencé sans jamais nommer SuperDesigner.
        for (final node in SpecForgeSolutionCatalog.nodes) {
          final visibleText = [
            node.title,
            node.shortSubtitle,
            node.detailedSummary,
            ...node.capabilities,
            for (final a in node.actions) a.label,
          ].join(' ').toLowerCase();
          expect(
            visibleText.contains('superdesign'),
            isFalse,
            reason: 'Le nœud ${node.id} ne doit pas nommer SuperDesigner',
          );
        }

        // Survol souris sur un bloc du schéma : ouvre la carte flottante détaillée.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);

        final specNodeFinder = find.byKey(
          const ValueKey('solution-node-spec_process'),
        );
        await mouse.moveTo(tester.getCenter(specNodeFinder));
        await tester.pumpAndSettle();

        final popoverFinder = find.byKey(
          const ValueKey('solution-popover-spec_process'),
        );
        expect(popoverFinder, findsOneWidget);
        expect(
          find.descendant(
            of: popoverFinder,
            matching: find.textContaining('Example Mapping 4 couleurs'),
          ),
          findsOneWidget,
        );

        // Pont de survol : déplacer le curseur sur la carte flottante la maintient ouverte.
        await mouse.moveTo(tester.getCenter(popoverFinder));
        await tester.pump(const Duration(milliseconds: 350));
        expect(popoverFinder, findsOneWidget);

        // Quitter la carte vers une zone neutre referme la carte après le délai de grâce.
        await mouse.moveTo(const Offset(4, 4));
        await tester.pump(const Duration(milliseconds: 350));
        expect(popoverFinder, findsNothing);

        // Filtre par persona.
        await tester.tap(find.byKey(const ValueKey('solution-filter-architect')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('solution-filter-all')));
        await tester.pumpAndSettle();

        // Sur un grand écran large, le canvas s'étire sur toute la largeur disponible.
        tester.view.physicalSize = const Size(2200, 1100);
        await tester.pumpAndSettle();
        final canvasSize = tester.getSize(
          find.byKey(const ValueKey('solution-diagram-canvas')),
        );
        expect(canvasSize.width, greaterThan(2000));
      },
    );

    testWidgets(
      'cliquer un raccourci dans la carte flottante Solution navigue vers l’écran SpecForge cible',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(store: _MemorySpecProjectStore());
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          SuperSpecForgeApp(
            menuModeController: classicMenu(),
            controller: controller,
            restoreLastProject: false,
            persistThemeSettings: false,
            persistUiScale: false,
            persistPrism: false,
            persistPageVisibility: false,
            persistGeminiApiKey: false,
            persistAiProviderSettings: false,
            persistClaudeApiKey: false,
            persistOpenAiApiKey: false,
          ),
        );
        await tester.pumpAndSettle();

        // Ouvrir la page de présentation puis l'onglet Solution.
        await tester.tap(find.byKey(const ValueKey('spec-quote-landing-link')));
        await tester.pumpAndSettle();
        final solutionTab = find.byKey(const ValueKey('landing-tab-solution'));
        await tester.ensureVisible(solutionTab);
        await tester.pumpAndSettle();
        await tester.tap(solutionTab);
        await tester.pumpAndSettle();

        // Cliquer sur le bloc ADR & OpenSpec pour épingler sa carte flottante,
        // puis activer le raccourci vers le Registre des ADR.
        await tester.tap(
          find.byKey(const ValueKey('solution-node-adr_openspec')),
        );
        await tester.pumpAndSettle();

        final adrActionBtn = find.byKey(
          const ValueKey('solution-action-adr_openspec-designAdr'),
        );
        expect(adrActionBtn, findsOneWidget);
        await tester.tap(adrActionBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-landing-view')),
          findsNothing,
        );
        expect(
          find.textContaining('Décisions d’architecture (ADR)'),
          findsWidgets,
        );

        // Réouvrir la landing, onglet Solution, puis cliquer le raccourci
        // "Studio de maquettes interactives" sur le bloc Persona Product.
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('spec-forge-nav-rail')),
            matching: find.text('Spec'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('spec-quote-landing-link')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(solutionTab);
        await tester.pumpAndSettle();
        await tester.tap(solutionTab);
        await tester.pumpAndSettle();

        final mockupNode = find.byKey(
          const ValueKey('solution-node-product_interactive_mockups'),
        );
        await tester.ensureVisible(mockupNode);
        await tester.pumpAndSettle();
        await tester.tap(mockupNode);
        await tester.pumpAndSettle();

        final mockupActionBtn = find.byKey(
          const ValueKey(
            'solution-action-product_interactive_mockups-buildFrontNoCode',
          ),
        );
        expect(mockupActionBtn, findsOneWidget);
        await tester.tap(mockupActionBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-landing-view')),
          findsNothing,
        );
        expect(find.textContaining('Front NoCode'), findsWidgets);
      },
    );

    testWidgets(
      'l’onglet Contrôle humain rappelle les risques d’une IA non cadrée puis liste et filtre les 11 jalons humains',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1500, 1020);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SpecForgeSolutionDestination? openedDestination;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SuperSpecForgeLandingView(
                onOpenSolutionDestination: (dest) => openedDestination = dest,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final checkpointsTab = find.byKey(
          const ValueKey('landing-tab-checkpoints'),
        );
        await tester.tap(checkpointsTab);
        await tester.pumpAndSettle();

        final risksBox = find.byKey(
          const ValueKey('checkpoints-ai-risks-section'),
        );
        final listSection = find.byKey(
          const ValueKey('checkpoints-list-section'),
        );
        expect(risksBox, findsOneWidget);
        expect(listSection, findsOneWidget);
        // Le rappel des risques est placé avant la liste des points de contrôle.
        expect(
          tester.getTopLeft(risksBox).dy,
          lessThan(tester.getTopLeft(listSection).dy),
        );
        expect(
          find.descendant(
            of: risksBox,
            matching: find.textContaining('Hallucination fonctionnelle'),
          ),
          findsOneWidget,
        );

        // Les 11 points de contrôle impératifs PC-01..PC-11 sont affichés (dont PC-09 Wizard User Stories).
        for (var i = 1; i <= 11; i++) {
          final code = 'PC-${i.toString().padLeft(2, '0')}';
          expect(find.byKey(ValueKey('checkpoint-card-$code')), findsOneWidget);
        }
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('checkpoint-card-PC-09')),
            matching: find.textContaining('User Stories'),
          ),
          findsWidgets,
        );

        // Filtrage par persona Architecte : masque PC-02 (Product seul) et garde PC-05.
        final archFilter = find.byKey(
          const ValueKey('checkpoints-filter-architect'),
        );
        await tester.ensureVisible(archFilter);
        await tester.pumpAndSettle();
        await tester.tap(archFilter);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('checkpoint-card-PC-02')), findsNothing);
        expect(
          find.byKey(const ValueKey('checkpoint-card-PC-05')),
          findsOneWidget,
        );

        // Raccourci d'action depuis un point de contrôle.
        final pc05Action = find.byKey(const ValueKey('checkpoint-action-PC-05'));
        await tester.ensureVisible(pc05Action);
        await tester.pumpAndSettle();
        await tester.tap(pc05Action);
        await tester.pumpAndSettle();
        expect(
          openedDestination,
          SpecForgeSolutionDestination.designGlossaryGovernance,
        );
      },
    );

    testWidgets(
      'le détail des ateliers de l’onglet Workflows décrit les 8 phases Digital Factory, tous les wizards et étapes dans l’ordre des bonnes pratiques',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1500, 1020);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SpecForgeSolutionDestination? openedDestination;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SuperSpecForgeLandingView(
                onOpenSolutionDestination: (dest) => openedDestination = dest,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('landing-tab-solution')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('solution-diagram-root')),
          findsOneWidget,
        );
        await tester.tap(find.text('Ateliers en détail'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('solution-diagram-root')),
          findsNothing,
        );

        expect(find.byKey(const ValueKey('workshops-hero-banner')), findsOneWidget);

        // Vérifie l'ordre des 8 phases Digital Factory (01..08).
        double previousY = -1;
        for (final phase in SpecForgeAugmentedWorkshopsView.phases) {
          final sectionFinder = find.byKey(
            ValueKey('workshops-phase-section-${phase.id}'),
          );
          expect(sectionFinder, findsOneWidget);
          final currentY = tester.getTopLeft(sectionFinder).dy;
          expect(currentY, greaterThan(previousY));
          previousY = currentY;
        }

        // Vérifie tous les wizards multi-étapes (Spec 9, UX 6, QA 4, Cost 4, Context Map 5)
        // et les ateliers clés.
        for (final workshopId in const <String>[
          'enterprise_repositories',
          'reverse_spec_audit',
          'reverse_backend_api',
          'collab_party_elicitation',
          'remaining_work_moderation',
          'si_impact_review',
          'portfolio_slicing',
          'spec_forge_wizard',
          'ux_forge_wizard',
          'product_interactive_mockups_workshop',
          'qa_forge_wizard',
          'project_audit_360',
          'cost_forge_wizard',
          'user_story_wizard',
          'promote_merge_workshop',
          'context_map_wizard',
          'adr_governance_plan',
          'backend_domain_workshops',
          'usecase_api_acl_workshops',
          'frontend_openspec_workshops',
          'three_amigos_workshop',
          'build_prompts_stacks',
          'run_sre_ishikawa',
        ]) {
          expect(
            find.byKey(ValueKey('workshop-card-$workshopId')),
            findsOneWidget,
            reason: 'L’atelier $workshopId doit être affiché',
          );
        }

        // Vérifie les 9 étapes du Wizard Spec, les 5 étapes du Wizard User Stories
        // et les 5 étapes du Wizard Context Map.
        for (var i = 1; i <= 9; i++) {
          expect(
            find.byKey(ValueKey('workshop-step-spec_forge_wizard-$i')),
            findsOneWidget,
          );
        }
        for (var i = 1; i <= 5; i++) {
          expect(
            find.byKey(ValueKey('workshop-step-user_story_wizard-$i')),
            findsOneWidget,
          );
        }
        for (var i = 1; i <= 5; i++) {
          expect(
            find.byKey(ValueKey('workshop-step-context_map_wizard-$i')),
            findsOneWidget,
          );
        }

        // Filtre par catégorie "Wizard multi-étapes".
        final wizardFilter = find.byKey(
          const ValueKey('workshops-category-wizard'),
        );
        await tester.ensureVisible(wizardFilter);
        await tester.pumpAndSettle();
        await tester.tap(wizardFilter);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('workshop-card-spec_forge_wizard')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('workshop-card-reverse_spec_audit')),
          findsNothing,
        );

        // Filtre par phase "Urbanisation SI & Architecture d'Entreprise" et action.
        await tester.tap(find.byKey(const ValueKey('workshops-category-all')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('workshops-phase-urbanisation_architecture')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('workshops-phase-section-foundations')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('workshop-card-context_map_wizard')),
          findsOneWidget,
        );

        final contextMapAction = find.byKey(
          const ValueKey('workshop-action-context_map_wizard'),
        );
        await tester.ensureVisible(contextMapAction);
        await tester.pumpAndSettle();
        await tester.tap(contextMapAction);
        await tester.pumpAndSettle();
        expect(
          openedDestination,
          SpecForgeSolutionDestination.designContextMap,
        );
      },
    );

    testWidgets(
      'la section No Code de Découvrir compare Code vs No-Code IA et détaille les capacités de SuperDesigner',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1500, 1020);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SpecForgeSolutionDestination? openedDestination;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SuperSpecForgeLandingView(
                onOpenSolutionDestination: (dest) => openedDestination = dest,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Le détail est replié par défaut.
        expect(
          find.byKey(const ValueKey('nocode-capabilities-grid')),
          findsNothing,
        );
        final detailsToggle = find.byKey(
          const ValueKey('nocode-details-toggle'),
        );
        await tester.ensureVisible(detailsToggle);
        await tester.pumpAndSettle();
        await tester.tap(detailsToggle);
        await tester.pumpAndSettle();

        final comparisonSection = find.byKey(
          const ValueKey('nocode-comparison-section'),
        );
        final marketComparisonSection = find.byKey(
          const ValueKey('nocode-market-comparison-section'),
        );
        final capabilitiesGrid = find.byKey(
          const ValueKey('nocode-capabilities-grid'),
        );
        expect(comparisonSection, findsOneWidget);
        expect(marketComparisonSection, findsOneWidget);
        expect(capabilitiesGrid, findsOneWidget);
        expect(
          tester.getTopLeft(marketComparisonSection).dy,
          greaterThan(tester.getTopLeft(comparisonSection).dy),
        );
        expect(
          tester.getTopLeft(capabilitiesGrid).dy,
          greaterThan(tester.getTopLeft(marketComparisonSection).dy),
        );
        expect(
          find.byKey(const ValueKey('nocode-market-pillar-existing_apis')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('nocode-market-pillar-your_databases')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('nocode-market-pillar-self_hosted')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: marketComparisonSection,
            matching: find.textContaining('sans aucun SaaS propriétaire'),
          ),
          findsWidgets,
        );
        expect(
          find.byKey(const ValueKey('nocode-bridge-section')),
          findsOneWidget,
        );

        // Les 9 capacités clés de SuperDesigner sont affichées.
        for (final item in SpecForgeNoCodeView.capabilities) {
          expect(
            find.byKey(ValueKey('nocode-capability-${item.id}')),
            findsOneWidget,
            reason: 'La capacité ${item.id} doit être affichée',
          );
        }

        // Filtrage par catégorie « Données & API ».
        final dataApiFilter = find.byKey(
          const ValueKey('nocode-filter-data_api'),
        );
        await tester.ensureVisible(dataApiFilter);
        await tester.pumpAndSettle();
        await tester.tap(dataApiFilter);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('nocode-capability-http_crud_datasources')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('nocode-capability-vibe_ai_studio')),
          findsNothing,
        );

        // Réinitialisation du filtre et clic sur le raccourci Build › Front NoCode.
        await tester.tap(find.byKey(const ValueKey('nocode-filter-all')));
        await tester.pumpAndSettle();

        final frontNoCodeAction = find.byKey(
          const ValueKey('nocode-action-front-nocode'),
        );
        await tester.ensureVisible(frontNoCodeAction);
        await tester.pumpAndSettle();
        await tester.tap(frontNoCodeAction);
        await tester.pumpAndSettle();
        expect(
          openedDestination,
          SpecForgeSolutionDestination.buildFrontNoCode,
        );

        final usWizardAction = find.byKey(
          const ValueKey('nocode-action-user-story-wizard'),
        );
        await tester.ensureVisible(usWizardAction);
        await tester.pumpAndSettle();
        await tester.tap(usWizardAction);
        await tester.pumpAndSettle();
        expect(
          openedDestination,
          SpecForgeSolutionDestination.specUserStoryWizard,
        );
      },
    );

    testWidgets(
      'la fiche Approche DDD & BDD des Notions de SpecForge explique les approches DDD et BDD appliquées à SpecForge',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1500, 1020);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SpecForgeSolutionDestination? openedDestination;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showSpecForgeNotionsHelpDialog(
                    context,
                    onOpenDestination: (dest) => openedDestination = dest,
                  ),
                  child: const Text('Ouvrir'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ouvrir'));
        await tester.pumpAndSettle();
        final navTile = find.byKey(
          const ValueKey('spec-help-nav-domain-behavior'),
        );
        await tester.ensureVisible(navTile);
        await tester.pumpAndSettle();
        await tester.tap(navTile);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('domain-behavior-hero-banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('domain-behavior-ddd-overview')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('domain-behavior-bdd-overview')),
          findsOneWidget,
        );
        final comparisonSection = find.byKey(
          const ValueKey('domain-behavior-comparison-section'),
        );
        final gofSection = find.byKey(
          const ValueKey('domain-behavior-gof-section'),
        );
        final loopSection = find.byKey(
          const ValueKey('domain-behavior-loop-section'),
        );
        expect(gofSection, findsOneWidget);
        expect(
          find.byKey(const ValueKey('domain-behavior-gof-risks')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('domain-behavior-gof-impact')),
          findsOneWidget,
        );
        expect(loopSection, findsOneWidget);
        expect(
          tester.getTopLeft(gofSection).dy,
          greaterThan(tester.getTopLeft(comparisonSection).dy),
        );
        expect(
          tester.getTopLeft(loopSection).dy,
          greaterThan(tester.getTopLeft(gofSection).dy),
        );

        // Les 9 piliers DDD, BDD et Convergence sont affichés.
        for (final pillar in SpecForgeDomainBehaviorView.pillars) {
          expect(
            find.byKey(ValueKey('domain-behavior-pillar-${pillar.id}')),
            findsOneWidget,
            reason: 'Le pilier ${pillar.id} doit être affiché',
          );
        }

        // Filtrage par approche Behavior-Driven (BDD).
        final bddFilter = find.byKey(
          const ValueKey('domain-behavior-filter-bdd'),
        );
        await tester.ensureVisible(bddFilter);
        await tester.pumpAndSettle();
        await tester.tap(bddFilter);
        await tester.pumpAndSettle();

        expect(
          find.byKey(
            const ValueKey('domain-behavior-pillar-bdd_gherkin_executable'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('domain-behavior-pillar-ddd_ubiquitous_language'),
          ),
          findsNothing,
        );

        // Raccourci d'action vers le Wizard BDD & TDD.
        final qaAction = find.byKey(
          const ValueKey('domain-behavior-action-bdd_gherkin_executable'),
        );
        await tester.ensureVisible(qaAction);
        await tester.pumpAndSettle();
        await tester.tap(qaAction);
        await tester.pumpAndSettle();
        expect(
          openedDestination,
          SpecForgeSolutionDestination.specQaWizard,
        );
        expect(
          find.byKey(const ValueKey('spec-forge-notions-help-dialog')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Découvrir affiche le workflow idéal et Architecture le schéma global, le tooltip détaillé en français au survol et les raccourcis',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1500, 1020);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SpecForgeSolutionDestination? openedDestination;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SuperSpecForgeLandingView(
                onOpenSolutionDestination: (dest) => openedDestination = dest,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Le workflow idéal est déplié par défaut dans « Découvrir ».
        final workflowToggle = find.byKey(
          const ValueKey('overview-ideal-workflow-toggle'),
        );
        await tester.ensureVisible(workflowToggle);
        await tester.pumpAndSettle();

        // Vérifie les 2 phases, le bandeau IA-first, le jalon Prêt, la boucle
        // continue et les 6 étapes du workflow idéal.
        expect(
          find.byKey(const ValueKey('overview-ideal-workflow-ai-ribbon')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('overview-ideal-workflow-phase-foundation')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('overview-ideal-workflow-ready-gate')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('overview-ideal-workflow-phase-delivery')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('overview-ideal-workflow-feedback-loop')),
          findsOneWidget,
        );
        for (final step in SpecForgeIdealWorkflowSchema.steps) {
          expect(
            find.byKey(ValueKey('overview-ideal-workflow-step-${step.id}')),
            findsOneWidget,
            reason: 'L’étape ${step.id} doit être affichée dans le schéma du workflow idéal',
          );
        }

        // Le raccourci d'une étape du workflow idéal ouvre la destination cible.
        final impactWorkflowAction = find.byKey(
          const ValueKey(
            'overview-ideal-workflow-action-detailed_impact_analysis',
          ),
        );
        await tester.ensureVisible(impactWorkflowAction);
        await tester.pumpAndSettle();
        await tester.tap(impactWorkflowAction);
        await tester.pumpAndSettle();
        expect(openedDestination, SpecForgeSolutionDestination.specSiImpact);

        // Le schéma du workflow idéal peut être replié puis redéplié.
        await tester.ensureVisible(workflowToggle);
        await tester.pumpAndSettle();
        await tester.tap(workflowToggle);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('overview-ideal-workflow-ready-gate')),
          findsNothing,
        );
        await tester.tap(workflowToggle);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('overview-ideal-workflow-ready-gate')),
          findsOneWidget,
        );

        // L'onglet « Architecture » porte le schéma global.
        await tester.tap(find.byKey(const ValueKey('landing-tab-overview')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('overview-diagram-root')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('overview-ideal-workflow')),
          findsNothing,
        );
        expect(
          tester
              .getBottomLeft(
                find.byKey(const ValueKey('overview-enterprise-rationale')),
              )
              .dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(const ValueKey('overview-node-miro_icepanel')),
                )
                .dy,
          ),
        );

        // Le bandeau d'explication est replié par défaut puis peut être développé.
        final rationaleToggle = find.byKey(
          const ValueKey('overview-rationale-toggle'),
        );
        await tester.ensureVisible(rationaleToggle);
        await tester.pumpAndSettle();
        await tester.tap(rationaleToggle);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('overview-rationale-architect-hub')),
          findsOneWidget,
        );
        await tester.tap(rationaleToggle);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('overview-rationale-architect-hub')),
          findsNothing,
        );

        // Tous les blocs du catalogue mis à jour sont rendus.
        for (final node in SpecForgeOverviewCatalog.nodes) {
          expect(
            find.byKey(ValueKey('overview-node-${node.id}')),
            findsOneWidget,
            reason: 'Le bloc ${node.id} doit être rendu sur Architecture',
          );
        }
        expect(find.text('Index SQLite local'), findsOneWidget);
        expect(find.text('FTS5 + Vecteurs'), findsOneWidget);
        expect(find.text('Stockage Git-Native'), findsOneWidget);
        expect(find.text('Votre agent IA'), findsOneWidget);
        expect(find.text('Votre agent de Build'), findsOneWidget);

        // Survol souris sur le connecteur MCP haut : ne s'ouvre qu'après le délai configuré.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);

        final mcpNode = find.byKey(const ValueKey('overview-node-mcp_top'));
        await tester.ensureVisible(mcpNode);
        await tester.pumpAndSettle();
        final mcpNodeCenter = tester.getCenter(mcpNode);
        final mcpPopover = find.byKey(const ValueKey('overview-popover-mcp_top'));
        final hoverDelay = SpecForgeOverviewDiagramView.hoverOpenDelay;
        final beforeDelay = Duration(
          milliseconds: (hoverDelay.inMilliseconds * 0.6).round(),
        );

        // Un survol trop court suivi d'une sortie ne doit pas ouvrir le popup.
        await mouse.moveTo(mcpNodeCenter);
        await tester.pump(beforeDelay);
        expect(mcpPopover, findsNothing);
        await mouse.moveTo(const Offset(4, 4));
        await tester.pump(hoverDelay);
        expect(mcpPopover, findsNothing);

        // Un survol maintenu au-delà du délai ouvre la fiche détaillée en français.
        await mouse.moveTo(mcpNodeCenter);
        await tester.pump(beforeDelay);
        expect(mcpPopover, findsNothing);
        await tester.pump(hoverDelay);
        await tester.pumpAndSettle();

        expect(mcpPopover, findsOneWidget);
        expect(
          find.descendant(
            of: mcpPopover,
            matching: find.textContaining('lecture seule activé par défaut'),
          ),
          findsOneWidget,
        );

        // Pont de survol sur la carte flottante puis sortie.
        await mouse.moveTo(tester.getCenter(mcpPopover));
        await tester.pump(const Duration(milliseconds: 350));
        expect(mcpPopover, findsOneWidget);

        await mouse.moveTo(const Offset(4, 4));
        await tester.pump(const Duration(milliseconds: 350));
        expect(mcpPopover, findsNothing);

        // Filtre par catégorie puis réinitialisation.
        await tester.tap(
          find.byKey(const ValueKey('overview-filter-mcp_connector')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('overview-filter-all')));
        await tester.pumpAndSettle();

        // Épinglage au clic sur Stockage Git-Native et clic sur le raccourci Git.
        final gitNode = find.byKey(
          const ValueKey('overview-node-git_traceability'),
        );
        await tester.ensureVisible(gitNode);
        await tester.pumpAndSettle();
        await tester.tap(gitNode);
        await tester.pumpAndSettle();

        final gitPopover = find.byKey(
          const ValueKey('overview-popover-git_traceability'),
        );
        expect(gitPopover, findsOneWidget);
        expect(
          find.descendant(
            of: gitPopover,
            matching: find.textContaining('Pull Requests'),
          ),
          findsOneWidget,
        );

        final gitAction = find.byKey(
          const ValueKey('overview-action-git_traceability-gitWorkspace'),
        );
        expect(gitAction, findsOneWidget);
        await tester.tap(gitAction);
        await tester.pumpAndSettle();
        expect(openedDestination, SpecForgeSolutionDestination.gitWorkspace);

        // Ferme la fiche épinglée et vérifie l'argumentaire Impacts / Similitudes / Coût sous le schéma.
        await tester.tap(
          find.byKey(const ValueKey('overview-popover-close-git_traceability')),
        );
        await tester.pumpAndSettle();

        final impactCostSection = find.byKey(
          const ValueKey('overview-impact-cost-section'),
        );
        expect(impactCostSection, findsOneWidget);
        expect(
          find.byKey(const ValueKey('overview-impact-cost-impacts')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('overview-impact-cost-similarities')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('overview-impact-cost-effort')),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(impactCostSection).dy,
          greaterThan(
            tester
                .getBottomLeft(
                  find.byKey(const ValueKey('overview-node-source_repo_a')),
                )
                .dy,
          ),
        );

        final costCta = find.byKey(const ValueKey('overview-cta-cost'));
        await tester.ensureVisible(costCta);
        await tester.pumpAndSettle();
        await tester.tap(costCta);
        await tester.pumpAndSettle();
        expect(openedDestination, SpecForgeSolutionDestination.specCostWizard);
      },
    );

    testWidgets(
      'cliquer le raccourci MCP dans Architecture ouvre directement l’onglet serveur MCP du shell',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(store: _MemorySpecProjectStore());
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          SuperSpecForgeApp(
            menuModeController: classicMenu(),
            controller: controller,
            restoreLastProject: false,
            persistThemeSettings: false,
            persistUiScale: false,
            persistPrism: false,
            persistPageVisibility: false,
            persistGeminiApiKey: false,
            persistAiProviderSettings: false,
            persistClaudeApiKey: false,
            persistOpenAiApiKey: false,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('spec-quote-landing-link')));
        await tester.pumpAndSettle();

        // Ouvre Architecture puis clique sur le connecteur MCP.
        await tester.tap(find.byKey(const ValueKey('landing-tab-overview')));
        await tester.pumpAndSettle();
        final mcpTopNode = find.byKey(const ValueKey('overview-node-mcp_top'));
        await tester.ensureVisible(mcpTopNode);
        await tester.pumpAndSettle();
        await tester.tap(mcpTopNode);
        await tester.pumpAndSettle();

        final mcpAction = find.byKey(
          const ValueKey('overview-action-mcp_top-mcpServer'),
        );
        expect(mcpAction, findsOneWidget);
        await tester.tap(mcpAction);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-landing-view')),
          findsNothing,
        );
        expect(find.textContaining('Serveur MCP'), findsWidgets);
      },
    );

    testWidgets(
      'le schéma du workflow idéal reste sans erreur de mise en page sur largeur étroite',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(700, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SuperSpecForgeLandingView(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('overview-ideal-workflow')),
          findsOneWidget,
        );
        final workflowToggle = find.byKey(
          const ValueKey('overview-ideal-workflow-toggle'),
        );
        await tester.ensureVisible(workflowToggle);
        await tester.pumpAndSettle();
        for (final step in SpecForgeIdealWorkflowSchema.steps) {
          expect(
            find.byKey(ValueKey('overview-ideal-workflow-step-${step.id}')),
            findsOneWidget,
          );
        }
      },
    );
  });
}
