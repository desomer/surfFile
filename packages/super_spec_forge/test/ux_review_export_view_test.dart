import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/ux/ux_forge_spec.dart';
import 'package:super_spec_forge/models/ux/ux_navigation_spec.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/services/ux_super_designer_preview_service.dart';
import 'package:super_spec_forge/widgets/ux_workspace/ux_review_export_view.dart';

void main() {
  testWidgets('review groups deliverables and lists only saved pages', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final workspace = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('ux_review_export_test_'),
    ))!;
    addTearDown(() => workspace.delete(recursive: true));
    final store = SpecProjectStore(workspace);
    final controller = SpecForgeController(
      store: store,
      enableAutoSearchIndex: false,
    );
    addTearDown(controller.dispose);

    final now = DateTime.utc(2026, 12, 31);
    final project = SpecForgeProject(
      id: 'project_ux_review',
      name: 'Projet UX',
      initialIdea: 'Vérifier les pages enregistrées',
      createdAt: now,
      updatedAt: now,
      uxSpec: UxForgeSpec(
        navigation: UxNavigationSpec(
          routes: [
            UxRouteNode(id: 'route_spec', path: '/spec', title: 'Route de spec'),
          ],
        ),
      ),
    );
    await tester.runAsync(() async {
      await store.saveProject(project);
      await controller.openProject(project.id);
    });
    final source = UxSuperDesignerPreviewService.resolveSandboxDirectory(
      workspaceRoot: workspace,
      project: project,
    );

    Future<void> showReview() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 360,
              child: UxReviewExportView(controller: controller),
            ),
          ),
        ),
      ),
    );

    Future<void> showCatalogue(Finder expected) async {
      final tab = find.text('Catalogue exporté');
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(tab);
        final elapsed = Stopwatch()..start();
        while (expected.evaluate().isEmpty &&
            elapsed.elapsed < const Duration(seconds: 5)) {
          const step = Duration(milliseconds: 40);
          await tester.pump(step);
          await Future<void>.delayed(step);
        }
      });
      expect(expected, findsOneWidget);
      await tester.pumpAndSettle();
    }

    await showReview();
    expect(find.byType(Tab), findsNWidgets(3));
    expect(find.textContaining('Cohérence UX'), findsOneWidget);
    await tester.tap(find.text('Livrables'));
    await tester.pumpAndSettle();
    expect(find.text('prompt_super_designer.md'), findsOneWidget);
    final selector = find.byKey(
      const ValueKey('ux-review-deliverable-selector'),
    );
    for (final (choice, copyKey) in [
      (find.textContaining('JSON Schema & Repositories'), 'repos-bundle'),
      (find.text('Spécification UX (.md)'), 'ux-md'),
      (find.text('Charte DESIGN.md'), 'design-md'),
      (find.text('Spécification UX (.json)'), 'ux-json'),
    ]) {
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(choice.last);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('ux-review-copy-$copyKey')), findsOneWidget);
    }
    expect(find.text('prompt_super_designer.md'), findsNothing);

    await showCatalogue(find.textContaining('Aucune maquette enregistrée'));
    expect(await tester.runAsync(source.exists), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());

    await tester.runAsync(() async {
      await SandboxedApplicationStore().createApplication(source, name: 'UX');
      await SandboxedApplicationStore.appearanceStoreFor(source).save(
        const AppearanceCodec().defaults.copyWith(
          pageCatalog: EditorPageCatalog(
            pages: [
              EditorPageConfig(
                id: 'page_retouchee',
                name: 'Facture retouchée',
                path: '/documents/facture-retouchee',
                pageType: EditorPageType.a4Document,
              ),
            ],
          ),
        ),
      );
    });

    await showReview();
    await showCatalogue(find.text('Facture retouchée'));
    expect(find.text('/documents/facture-retouchee'), findsOneWidget);
    expect(find.text('• ${EditorPageType.a4Document.label}'), findsOneWidget);
    expect(find.text('/spec'), findsNothing);
  });
}
