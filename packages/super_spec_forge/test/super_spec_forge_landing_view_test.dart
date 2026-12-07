import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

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

        // Sur Spec : la carte lien est positionnée horizontalement à droite de la citation.
        final specBanner = find.byKey(const ValueKey('spec-quote-banner'));
        final specLink = find.byKey(const ValueKey('spec-quote-landing-link'));
        final specOnePagerLink = find.byKey(
          const ValueKey('spec-quote-one-pager-link'),
        );
        final specPlaybookLink = find.byKey(
          const ValueKey('spec-quote-playbook-link'),
        );
        expect(specBanner, findsOneWidget);
        expect(specLink, findsOneWidget);
        expect(specOnePagerLink, findsOneWidget);
        expect(specPlaybookLink, findsOneWidget);
        expect(
          tester.getTopLeft(specLink).dx,
          greaterThanOrEqualTo(tester.getTopRight(specBanner).dx),
        );

        // Vérifie la présence des 3 liens sur les 4 autres onglets porteurs d'une citation.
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
          expect(find.byKey(ValueKey(entry.$3)), findsOneWidget);
          expect(find.byKey(ValueKey(entry.$4)), findsOneWidget);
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
        expect(
          find.byKey(const ValueKey('landing-hero-section')),
          findsOneWidget,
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

        // Clic sur One-Pager à côté de la citation.
        await tester.tap(
          find.byKey(const ValueKey('spec-quote-one-pager-link')),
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

        // Clic sur Playbook à côté de la citation.
        await tester.tap(
          find.byKey(const ValueKey('spec-quote-playbook-link')),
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

        // Ouverture de la landing puis clic sur le bouton One-Pager intégré.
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
        await tester.tap(find.byKey(const ValueKey('spec-md-viewer-close')));
        await tester.pumpAndSettle();
      },
    );
  });
}
