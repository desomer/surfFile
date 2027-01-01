import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  late Directory root;
  late Directory wsA;
  late SpecForgeController controller;

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> settleIo(WidgetTester tester, {bool Function()? until}) async {
    for (var i = 0; i < (until == null ? 10 : 200); i++) {
      if (until?.call() ?? false) break;
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> pumpDialog(
    WidgetTester tester, {
    Size size = const Size(1200, 900),
    String? picked,
    ValueChanged<bool>? onClosed,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      root = await Directory.systemTemp.createTemp('ssf_ws_dialog_');
      final sep = Platform.pathSeparator;
      wsA = Directory('${root.path}${sep}alpha');
      final wsB = Directory('${root.path}${sep}beta');
      final wsC = Directory('${root.path}${sep}gamma');
      controller = SpecForgeController(
        workspaceStore: SpecWorkspaceStore(
          fallbackRootDirectory: wsA,
          usePreferences: true,
        ),
      );
      await controller.initialize(restoreLastProject: false);
      await controller.createWorkspace(wsC, name: 'Gamma');
      await controller.createWorkspace(wsB, name: 'Beta');
      await wsC.delete(recursive: true);
    });
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await tester.runAsync(() => root.delete(recursive: true));
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final changed = await SpecWorkspaceSelectorDialog.show(
                  context,
                  controller: controller,
                  pickDirectory: (_) async => picked,
                );
                onClosed?.call(changed);
              },
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await settleIo(tester);
  }

  int indexOf(String name) =>
      controller.recentWorkspaces.indexWhere((e) => e.name == name);

  testWidgets('une carte récente ouvre son workspace et ferme la fenêtre', (
    tester,
  ) async {
    bool? changed;
    await pumpDialog(tester, onClosed: (value) => changed = value);
    final index = controller.recentWorkspaces.indexWhere(
      (e) => e.path == wsA.path,
    );
    // Le workspace actif n'est pas répété parmi les récents.
    expect(key('workspace-recent-tile-${indexOf('Beta')}'), findsNothing);
    await tester.tap(key('workspace-recent-tile-$index'));
    await settleIo(tester, until: () => changed != null);
    expect(changed, isTrue);
    expect(controller.workspaceDirectory.path, wsA.path);
  });

  testWidgets('un dossier introuvable ne s’ouvre pas', (tester) async {
    await pumpDialog(tester);
    expect(find.text('Dossier introuvable'), findsOneWidget);
    await tester.tap(key('workspace-recent-tile-${indexOf('Gamma')}'));
    await settleIo(tester);
    expect(key('workspace-selector-dialog'), findsOneWidget);
    expect(controller.workspaceMetadata?.name, 'Beta');
  });

  testWidgets('un dossier non vide peut devenir un workspace', (tester) async {
    bool? changed;
    await pumpDialog(tester, onClosed: (value) => changed = value);
    final other = Directory('${root.path}${Platform.pathSeparator}autre');
    await tester.runAsync(() async {
      await other.create();
      await File('${other.path}/notes.txt').writeAsString('x');
    });
    await tester.tap(key('workspace-choice-open'));
    await settleIo(tester);
    await tester.enterText(key('workspace-open-path-field'), other.path);
    await tester.tap(key('workspace-open-submit-btn'));
    await settleIo(tester);
    expect(changed, isNull);
    // La confirmation vise le dossier refusé, pas ce qui est saisi depuis.
    await tester.enterText(key('workspace-open-path-field'), root.path);
    await tester.ensureVisible(key('workspace-confirm-init-nonempty'));
    await tester.tap(key('workspace-confirm-init-nonempty'));
    await settleIo(tester, until: () => changed != null);
    expect(changed, isTrue);
    expect(controller.workspaceDirectory.path, other.path);
  });

  testWidgets('tient sur une fenêtre étroite', (tester) async {
    await pumpDialog(tester, size: const Size(480, 800));
    for (final choice in ['open', 'create']) {
      await tester.ensureVisible(key('workspace-choice-$choice'));
      await tester.tap(key('workspace-choice-$choice'));
      await settleIo(tester);
      expect(tester.takeException(), isNull);
    }
  });
}
